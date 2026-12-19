function [plan, report] = epochAnchorFold(migratedStructs, epochIndex, bathAnchors)
%EPOCHANCHORFOLD Re-point the documents a bath or a presentation anchored "during
%   the session" at the time of the `epoch` did2.convert.epochMint minted for
%   the SAME (session, epoch-id string) PAIR, on v1's epoch clock.
%
%   [PLAN, REPORT] = ndi.migrate.internal.epochAnchorFold(MIGRATEDSTRUCTS,
%   EPOCHINDEX, BATHANCHORS)
%
%     MIGRATEDSTRUCTS  cell of migrated document body STRUCTS (the caller does
%                      the toStruct(); this function touches no did2 class, no
%                      schema and no database, so it is unit-testable on plain
%                      structs).
%     EPOCHINDEX       struct array {session_id, local_identifier,
%                      epoch_document_id} -- exactly
%                      `result.epoch_mint.epoch_index`.
%     BATHANCHORS      struct array {anchor_id, session_id, epoch_string,
%                      epoch_clock, document_ids, v1_body}: one row per bath
%                      (ndi.migrate.internal.stimulusBathToBath) and per
%                      stimulus presentation
%                      (ndi.migrate.internal.presentationEpochAnchors).
%                      `anchor_id` is the session's one shared time
%                      (did2.convert.sessionTime) the row's documents name;
%                      `document_ids` are those documents. An optional
%                      `clock_owner_id` names the device whose clock the
%                      row states (a presentation's stimulator's
%                      acquisition system): when the epoch holds several
%                      times on the clock, that device's is taken.
%
%     PLAN             struct array, one entry per re-pointed document:
%                      {source_id, body, epoch_document_id, clock,
%                       clock_tolerance_seconds}. `body` is the document with
%                      its `time_reference_id` edge moved, its id PRESERVED.
%     REPORT           the instrument. Every field is defined before a single
%                      document is read, so "did not run" and "ran and found
%                      nothing" are different readings of the same struct.
%
%   ONLY THE TIME MODEL'S SHAPE (did-schema #306, #449; Waltham-Data-Science/
%   did-schema#569). did-schema `main` holds one time class, `time_reference`
%   (Decided by Jess Haley, 2026-11-30 [one time reference class], replacing
%   `absolute_time_reference` and `relative_time_reference`), and every time
%   writer writes it directly ([each time writer writes the new shape],
%   2026-12-02). This fold used to also rebuild a pass-1
%   `epoch_bounded_reference` into a `relative_time_reference`
%   (rebuildAsRelativeReference) and move a "during the session"
%   `relative_time_reference` onto the epoch (reanchor). Both wrote a nested
%   `relative_time_reference` block of a retired class, and neither ran on the
%   time-model path: with both made to raise an error (throwaway branch
%   claude/probe-anchor-writers-569, 1fec1239), the end-to-end run 49827000211
%   had 830 passed and 0 failed with no hit, and the assemblers run 49830683203 and
%   the test suite run 49826995690 reached them only from the hand-built
%   fixtures of TestEpochAnchorFold, TestPresentationEpochAnchors and
%   TestTimeModelAnchorFold. Nothing writes an `epoch_bounded_reference`
%   (neither NDI-matlab nor DID-matlab constructs one; NDI's v1 templates on
%   `main` hold no such class), and on a schema that declares the time model
%   the bath and presentation anchors are the session's shared
%   `time_reference`, which is never moved. Both were removed.
%
%   THE KEY IS THE PAIR (session id, epoch-id string). NEVER THE STRING.
%   This pass does not re-derive the epoch mapping. It consumes the index
%   epochMint publishes, whose key is already the pair: an `epochid.epochid`
%   string is reused across sessions (`t00070` restarts in every session
%   directory), so grouping on the string alone would fuse epochs belonging to
%   different sessions. pairKey is epochMint's own key, copied.
%
%   WHAT IT REFUSES, AND WHY EVERY REFUSAL IS COUNTED
%   A refused row leaves its documents on the session's time, as they were
%   minted, and is counted by reason:
%     * no epoch-id string                        refused_no_epoch_string
%     * no session id                             refused_no_session_id
%     * the (session, string) pair is not in the  refused_no_epoch_document
%       index (discovery mode: a subset batch
%       need not hold the session document)
%     * the clock is 'no_time' / 'inherited' /    refused_clock_no_time /
%       one this pass does not know               _inherited / _unknown
%     * the epoch holds no one time on the clock  refused_no_epoch_time, or
%                                                 carried_no_epoch_time (see
%                                                 THE TIME MODEL below)
%     * the row's anchor is not a `time_reference` refused_anchor_not_a_time
%       document in the batch, or the row names
%       no documents
%   so anchors_seen = anchors_planned + refused_total, with no third bucket.
%
%   THE CLOCK DE-ENCODING (CHANGE 4 of the signed time-reference walkthrough)
%   Nine did_v1 clocktypes become four terms plus an explicit tolerance
%   (clockTerm). The five seconds of the approx_ clocks is in a docstring in
%   NDI (+ndi/+time/clocktype.m), not in any field, so it is transcribed; the
%   epoch time chosen carries that `clock_tolerance`.
%
%   See also: ndi.migrate.local, ndi.migrate.internal.stimulusBathToBath,
%   ndi.migrate.internal.presentationEpochAnchors, did2.convert.epochMint,
%   did2.convert.sessionTime, did2.convert.epochTime.

arguments
    migratedStructs cell
    epochIndex struct = struct('session_id', {}, 'local_identifier', {}, ...
                               'epoch_document_id', {})
    bathAnchors struct = struct('anchor_id', {}, 'session_id', {}, ...
                                'epoch_string', {}, 'epoch_clock', {})
end
% THE TIME MODEL (did-schema #449, #306; ndi.migrate.local's second pass on a
% schema that declares it, did2.convert.timeModel). The "during the session"
% anchor a bath or a presentation was given is then the session's ONE shared
% time (did2.convert.sessionTime, [shared times have content-derived ids]),
% so it is never moved: the documents that name it (BATHANCHORS' optional
% `document_ids`) are re-pointed instead, at the epoch's time on v1's
% epoch_clock -- the time_reference framed by the epoch entity minted for
% the (session, epoch string) pair whose reading is on that clock (and whose
% clock_tolerance is the approx_ 5 s when v1's clock was approx_). Decided
% by Jess Haley, 2026-12-02 [a bath on an epoch names the epoch's time on
% its clock] (R4); a presentation is re-pointed the same way ([presentation
% anchored to its epoch], 2026-10-27, which this keeps in the time model's
% terms). A row with no clock names the epoch's "during" time (no reading;
% [an epoch-only statement names the epoch's during time], R1). PLAN then
% holds each changed document, its id preserved, under source_id. When the
% epoch holds no one such time the documents are left on the session's time
% and counted (refused_no_epoch_time), except a row with a `v1_body`, which
% REPORT.carry lists {bath_id (the v1 id), v1_class, document_ids, v1_body,
% row, note} and ndi.migrate.local carries whole as v1 in place of its
% documents (carried_no_epoch_time):
%   a stimulus_bath under carry-157: R4, "with no such time the bath is
%     carried as v1 under carry-157";
%   a stimulus_presentation under carry-196: Decided by Jess Haley,
%     2026-12-03 [a presentation with no epoch time on its clock is
%     carried], the same way, never left on the session's time.
% A row with no v1 body is left on the session's time and counted.
%
% MANY ONSETS ARE DATA (Decided by Jess Haley, 2026-11-30 [many onsets are
% data], did-schema did_v2_go_forward_class_audit.md; tracked in
% Waltham-Data-Science/did-schema#306): "a statement with many timed
% occurrences (e.g. 300 stimulus presentations) has one time covering the
% whole run, and the occurrences' onsets are its data, in a data body, as
% offsets from that time's start". v1 wrote a presentation's onsets and
% offsets as raw readings of the stimulator's epoch clock
% (+ndi/+app/+stimulus/decoder.m, readtimeseriesepoch; nothing subtracted),
% and ndi.migrate.internal.stimulusPresentationToItem writes them unchanged as
% the `onset time` (EMPTY:0000368) / `offset time` (EMPTY:0000369)
% covariates, before the presentation has its epoch's time. So the
% subtraction is done HERE, where that time is known: a document the time
% model re-points at an epoch's time on a device clock (seconds, start = v1
% t0_t1(1), did2.convert.epochTime 'StartSeconds') has each onset and offset
% covariate value replaced by (value - start). Its values are left as they
% are, and counted by why, when the time it ends up naming has no start (a
% "during" time), when the start is a date (Proposed, not decided: whether a
% date-clock bin holds datenums is not verified), when it is not re-pointed
% (refused, carried as v1, or not handed to the fold), or when a value is
% not a number. REPORT.onsets is that instrument; its denominator is every
% inspected document carrying an onset or offset covariate, and
%   documents_with_onset_covariates = shifted + start_zero + unshifted_*.

% DENOMINATOR FIRST, AND UNCONDITIONALLY.
report = struct( ...
    'documents_inspected',            numel(migratedStructs), ...
    'documents_unreadable',           0, ...
    'epoch_index_rows',               numel(epochIndex), ...
    'epoch_index_pairs_usable',       0, ...
    'anchors_seen',                   0, ...
    'bath_anchors_handed_over',       numel(bathAnchors), ...
    'bath_anchors_seen',              0, ...
    'anchors_planned',                0, ...
    'planned_without_clock',          0, ...
    'clock_tolerance_applied',        0, ...
    'time_chosen_by_clock_owner',     0, ...  % several times on the clock; the row's owner's taken
    'refused_no_epoch_string',        0, ...
    'refused_no_session_id',          0, ...
    'refused_no_epoch_document',      0, ...
    'refused_clock_no_time',          0, ...
    'refused_clock_inherited',        0, ...
    'refused_clock_unknown',          0, ...
    'refused_anchor_not_a_time',      0, ...
    'refused_no_epoch_time',          0, ...
    'carried_no_epoch_time',          0, ...
    'repointed_documents',            0, ...
    'carry',                          struct('bath_id', {}, 'v1_class', {}, ...
                                          'document_ids', {}, 'v1_body', {}, ...
                                          'row', {}, 'note', {}), ...
    'refused_total',                  0, ...
    'onsets',                         onsetReport(), ...
    'changed',                        false);

plan = struct('source_id', {}, 'body', {}, 'epoch_document_id', {}, ...
    'clock', {}, 'clock_tolerance_seconds', {});

if isempty(migratedStructs)
    return;
end

% --- index the epochs by the PAIR -----------------------------------------
% Built from epochMint's own rows, so the key here cannot drift from the key
% that minted them.
epochByPair = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:numel(epochIndex)
    sid = charOf(epochIndex(k), 'session_id');
    lid = charOf(epochIndex(k), 'local_identifier');
    epochDocumentId = charOf(epochIndex(k), 'epoch_document_id');
    if isempty(sid) || isempty(lid) || isempty(epochDocumentId)
        continue;   % half a key names no epoch
    end
    key = pairKey(sid, lid);
    if isKey(epochByPair, key)
        continue;
    end
    epochByPair(key) = epochDocumentId;
end
report.epoch_index_pairs_usable = double(epochByPair.Count);

% --- the denominator's unreadable part --------------------------------------
for k = 1:numel(migratedStructs)
    b = migratedStructs{k};
    if ~isstruct(b) || ~isscalar(b)
        report.documents_unreadable = report.documents_unreadable + 1;
    end
end

% --- the time model: re-point the documents that name the session's time -
[plan, report, timeModelRows, onsetSeen] = repointOnEpochTimes(plan, report, ...
    migratedStructs, bathAnchors, epochByPair);
report.onsets = onsetsNotRepointed(report.onsets, migratedStructs, onsetSeen);

% --- a row the time model could not read: its anchor is not a time_reference
% in the batch, or it names no documents. Seen and refused, never moved.
for k = 1:numel(bathAnchors)
    if timeModelRows(k); continue; end
    report.anchors_seen = report.anchors_seen + 1;
    report.bath_anchors_seen = report.bath_anchors_seen + 1;
    report.refused_anchor_not_a_time = report.refused_anchor_not_a_time + 1;
end

report.anchors_planned = numel(plan);
report.refused_total = report.refused_no_epoch_string ...
    + report.refused_no_session_id ...
    + report.refused_no_epoch_document ...
    + report.refused_clock_no_time ...
    + report.refused_clock_inherited ...
    + report.refused_clock_unknown ...
    + report.refused_anchor_not_a_time ...
    + report.refused_no_epoch_time ...
    + report.carried_no_epoch_time;   % not re-pointed: carried as v1 instead
report.changed = report.anchors_planned > 0;
end

% ===================== the time model =====================================

function [plan, report, isTm, onsetSeen] = repointOnEpochTimes(plan, report, structs, rows, epochByPair)
% see THE TIME MODEL and MANY ONSETS ARE DATA in the header
isTm = false(1, numel(rows));
onsetSeen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
if isempty(rows) || ~isfield(rows, 'document_ids')
    return;
end
byId = containers.Map('KeyType', 'char', 'ValueType', 'double');
timesOf = containers.Map('KeyType', 'char', 'ValueType', 'any');   % epoch -> struct array
for k = 1:numel(structs)
    b = structs{k};
    if ~isstruct(b) || ~isscalar(b); continue; end
    id = baseField(b, 'id');
    if isempty(id); continue; end
    byId(id) = k;
    if ~strcmp(classNameOf(b), 'time_reference'); continue; end
    r = ndi.v2.timeClock(b);
    if ~strcmp(r.shape, 'new') || ~isscalar(r.onto); continue; end
    tol = 0;
    ct = ndi.v2.blockOf(b, 'time_reference', 'clock_tolerance', []);   % either layout
    if isstruct(ct) && isfield(ct, 'seconds') && ~isempty(ct.seconds); tol = double(ct.seconds); end
    clk = '';
    if r.ok; clk = clockTerm(r.clock); end   % the bare clock: the tolerance is matched apart
    t0 = [];
    if r.ok; t0 = r.t0; end
    e = struct('id', id, 'clock', clk, 'reading', r.reading, 'tol', tol, 't0', {t0}, ...
        'owner', char(r.owner));
    if isKey(timesOf, r.onto{1}); timesOf(r.onto{1}) = [timesOf(r.onto{1}), e];
    else; timesOf(r.onto{1}) = e; end
end
changed = containers.Map('KeyType', 'char', 'ValueType', 'any');
epochOf = containers.Map('KeyType', 'char', 'ValueType', 'any');   % epoch time -> {epoch, clock, tol}
for k = 1:numel(rows)
    a = rows(k);
    anchorId = charOf(a, 'anchor_id');
    if isempty(a.document_ids) || ~isKey(byId, anchorId) ...
            || ~strcmp(classNameOf(structs{byId(anchorId)}), 'time_reference')
        continue;   % counted as refused_anchor_not_a_time by the caller
    end
    isTm(k) = true;
    report.anchors_seen = report.anchors_seen + 1;
    report.bath_anchors_seen = report.bath_anchors_seen + 1;
    rowIds = reshape(cellstr(a.document_ids), 1, []);
    epochString = charOf(a, 'epoch_string');
    sessionId = charOf(a, 'session_id');
    if isempty(epochString)
        report.refused_no_epoch_string = report.refused_no_epoch_string + 1;
        [report.onsets, onsetSeen] = onsetsLeft(report.onsets, onsetSeen, ...
            rowIds, structs, byId, 'unshifted_refused');
        continue;
    end
    if isempty(sessionId)
        report.refused_no_session_id = report.refused_no_session_id + 1;
        [report.onsets, onsetSeen] = onsetsLeft(report.onsets, onsetSeen, ...
            rowIds, structs, byId, 'unshifted_refused');
        continue;
    end
    key = pairKey(sessionId, epochString);
    if ~isKey(epochByPair, key)
        report.refused_no_epoch_document = report.refused_no_epoch_document + 1;
        [report.onsets, onsetSeen] = onsetsLeft(report.onsets, onsetSeen, ...
            rowIds, structs, byId, 'unshifted_refused');
        continue;
    end
    [clockName, toleranceSeconds, verdict] = clockTerm(charOf(a, 'epoch_clock'));
    if ~strcmp(verdict, 'ok')
        [report.onsets, onsetSeen] = onsetsLeft(report.onsets, onsetSeen, ...
            rowIds, structs, byId, 'unshifted_refused');
    end
    switch verdict
        case 'no_time'
            report.refused_clock_no_time = report.refused_clock_no_time + 1;
            continue;
        case 'inherited'
            report.refused_clock_inherited = report.refused_clock_inherited + 1;
            continue;
        case 'unknown'
            report.refused_clock_unknown = report.refused_clock_unknown + 1;
            continue;
    end
    epochDocId = epochByPair(key);
    hit = {};
    if isKey(timesOf, epochDocId)
        cand = timesOf(epochDocId);
        if isempty(clockName)
            sel = ~[cand.reading];
        else
            sel = strcmp({cand.clock}, clockName) & [cand.tol] == toleranceSeconds;
        end
        hit = unique({cand(sel).id});
        % [device clocks on one epoch] (Jess Haley, 2026-10-26, did-schema
        % did_v2_go_forward_class_audit.md): an epoch read by several
        % acquisition systems holds one time per system on a device clock,
        % each owned by that system's device ([a rig's clock belongs to its
        % device]). A row that names whose clock it states (CLOCK_OWNER_ID:
        % a presentation's stimulator's acquisition system,
        % ndi.migrate.internal.presentationEpochAnchors) takes that device's
        % time when the clock alone names several; when none of them is that
        % device's, the row is handled as before (no one time).
        owner = charOf(a, 'clock_owner_id');
        if numel(hit) > 1 && ~isempty(owner)
            mine = unique({cand(sel & strcmp({cand.owner}, owner)).id});
            if isscalar(mine)
                hit = mine;
                report.time_chosen_by_clock_owner = report.time_chosen_by_clock_owner + 1;
            end
        end
    end
    if ~isscalar(hit)
        v1 = [];
        if isfield(a, 'v1_body'); v1 = a.v1_body; end
        if isstruct(v1) && isscalar(v1) && ~isempty(ndi.document.idOf(v1))
            % no one such time: carried whole as v1, a bath ([a bath on an
            % epoch names the epoch's time on its clock], R4) or a
            % presentation ([a presentation with no epoch time on its clock
            % is carried], 2026-12-03)
            v1class = classNameOf(v1);
            if strcmp(v1class, 'stimulus_presentation')
                % carry-register: carry-196
                carryRow = 'carry-196';
                tag = 'a presentation with no epoch time on its clock is carried';
            else
                % carry-register: carry-157
                carryRow = 'carry-157';
                tag = 'a bath on an epoch names the epoch''s time on its clock';
            end
            report.carried_no_epoch_time = report.carried_no_epoch_time + 1;
            [report.onsets, onsetSeen] = onsetsLeft(report.onsets, onsetSeen, ...
                rowIds, structs, byId, 'unshifted_carried');
            report.carry(end+1) = struct('bath_id', char(ndi.document.idOf(v1)), 'v1_class', v1class, ...
                'document_ids', {reshape(cellstr(a.document_ids), 1, [])}, 'v1_body', v1, ...
                'row', carryRow, 'note', sprintf(['[%s] needs_mapping: epoch "%s" ' ...
                'has no one time on its clock %s ([%s])'], carryRow, epochString, ...
                charOf(a, 'epoch_clock'), tag));
        else
            report.refused_no_epoch_time = report.refused_no_epoch_time + 1;
            [report.onsets, onsetSeen] = onsetsLeft(report.onsets, onsetSeen, ...
                rowIds, structs, byId, 'unshifted_refused');
        end
        continue;
    end
    if isempty(clockName)
        report.planned_without_clock = report.planned_without_clock + 1;
    end
    if toleranceSeconds > 0
        report.clock_tolerance_applied = report.clock_tolerance_applied + 1;
    end
    ids = rowIds;
    hitTime = cand(strcmp({cand.id}, hit{1}));
    for j = 1:numel(ids)
        if isKey(changed, ids{j})
            b = changed(ids{j});
        elseif isKey(byId, ids{j})
            b = structs{byId(ids{j})};
        else
            continue;
        end
        [b, did] = renameEdge(b, 'time_reference_id', anchorId, hit{1});
        if did
            % [many onsets are data]: offsets from the start of the time it
            % now names
            if ~isKey(onsetSeen, ids{j})
                [b, outcome] = onsetsFromStart(b, hitTime(1));
                if ~isempty(outcome)
                    onsetSeen(ids{j}) = true;
                    report.onsets.(outcome) = report.onsets.(outcome) + 1;
                    if strcmp(outcome, 'shifted')
                        report.onsets.shifted_ids{end+1} = ids{j};
                    end
                end
            end
            changed(ids{j}) = b;
        end
    end
    epochOf(hit{1}) = {epochDocId, clockName, toleranceSeconds};
end
keys = changed.keys;
for j = 1:numel(keys)
    b = changed(keys{j});
    info = {'', '', 0};
    t = ndi.vintage.edgeTargets(b, 'time_reference_id');
    if ~isempty(t) && isKey(epochOf, t{1}); info = epochOf(t{1}); end
    plan(end+1) = struct('source_id', keys{j}, 'body', b, 'epoch_document_id', info{1}, ...
        'clock', info{2}, 'clock_tolerance_seconds', info{3}); %#ok<AGROW>
end
report.repointed_documents = numel(keys);
end

% ===================== many onsets are data ===============================

function r = onsetReport()
% REPORT.onsets, every counter defined before a document is read (see MANY
% ONSETS ARE DATA in the header)
r = struct( ...
    'documents_with_onset_covariates', 0, ...  % the denominator
    'shifted',                         0, ...  % values now (value - start), start ~= 0
    'start_zero',                      0, ...  % start 0: values already offsets, untouched
    'unshifted_no_start',              0, ...  % the time named has no start ("during")
    'unshifted_date_clock',            0, ...  % the start is a date (Proposed, not decided)
    'unshifted_unreadable',            0, ...  % a value is not a number
    'unshifted_refused',               0, ...  % its row was refused; left on the session's time
    'unshifted_carried',               0, ...  % carried as v1 (carry-196 / carry-157)
    'unshifted_not_repointed',         0, ...  % no time-model row re-pointed it
    'unshifted_refold_reverted',       0, ...  % filled by ndi.migrate.local: the re-fold quarantined
    'shifted_ids',                     {{}});
end

function [r, seen] = onsetsLeft(r, seen, ids, structs, byId, why)
% Count the documents of a row that is not re-pointed, under WHY, when they
% carry an onset or offset covariate (each document once).
for j = 1:numel(ids)
    if isKey(seen, ids{j}) || ~isKey(byId, ids{j}); continue; end
    if ~hasOnsetCovariate(structs{byId(ids{j})}); continue; end
    seen(ids{j}) = true;
    r.(why) = r.(why) + 1;
end
end

function r = onsetsNotRepointed(r, structs, seen)
% The denominator, and the documents no time-model row reached.
for k = 1:numel(structs)
    b = structs{k};
    if ~isstruct(b) || ~isscalar(b) || ~hasOnsetCovariate(b); continue; end
    r.documents_with_onset_covariates = r.documents_with_onset_covariates + 1;
    id = baseField(b, 'id');
    if isempty(id) || ~isKey(seen, id)
        r.unshifted_not_repointed = r.unshifted_not_repointed + 1;
    end
end
end

function [b, outcome] = onsetsFromStart(b, t)
% B with its onset and offset covariates made offsets from the start of T
% (one entry of repointOnEpochTimes's times: clock, reading, t0). OUTCOME is
% '' when B carries no such covariate, else the REPORT.onsets counter.
outcome = '';
if ~hasOnsetCovariate(b); return; end
if ~t.reading || isempty(t.t0) || ~isnumeric(t.t0) || ~isscalar(t.t0) || ~isfinite(t.t0)
    outcome = 'unshifted_no_start';
    return;
end
if ~any(strcmp(t.clock, {'dev_local_time', 'dev_global_time'}))
    % a date start (exp_global_time, utc). Proposed (not decided): offset
    % seconds = (onset - start datenum) * 86400, once it is verified that a
    % date-clock presentation_time.bin holds datenums
    outcome = 'unshifted_date_clock';
    return;
end
covs0 = ndi.v2.blockOf(b, 'data', 'covariates', []);   % either layout
covs = covs0;
wasCell = iscell(covs);
if ~wasCell; covs = num2cell(covs); end
for k = 1:numel(covs)
    if ~isOnsetCovariate(covs{k}); continue; end
    if ~valuesReadable(covs{k})
        outcome = 'unshifted_unreadable';
        return;   % B unchanged: all or none
    end
end
start = double(t.t0);
if start == 0
    outcome = 'start_zero';
    return;
end
for k = 1:numel(covs)
    c = covs{k};
    if ~isOnsetCovariate(c); continue; end
    if isfield(c, 'numeric') && ~isempty(c.numeric)
        c.numeric = double(c.numeric) - start;
    end
    if isfield(c, 'quantity') && isstruct(c.quantity) && isfield(c.quantity, 'value') ...
            && ~isempty(c.quantity.value)
        c.quantity.value = double(c.quantity.value) - start;   % the old numeric shape
    end
    covs{k} = c;
end
if wasCell
    b = ndi.v2.setBlockField(b, 'data', 'covariates', covs);   % either layout
else
    b = ndi.v2.setBlockField(b, 'data', 'covariates', reshape([covs{:}], size(covs0)));
end
outcome = 'shifted';
end

function tf = hasOnsetCovariate(b)
tf = false;
if ~isstruct(b) || ~isscalar(b)
    return;
end
covs = ndi.v2.blockOf(b, 'data', 'covariates', []);   % either layout
if isempty(covs)
    return;
end
if ~iscell(covs)
    if ~isstruct(covs); return; end
    covs = num2cell(covs);
end
for k = 1:numel(covs)
    if isOnsetCovariate(covs{k}); tf = true; return; end
end
end

function tf = isOnsetCovariate(c)
% EMPTY:0000368 'onset time' / EMPTY:0000369 'offset time' ([onset and offset
% terms]), by node, else by name; and 'setup start time' / 'shutdown end
% time', by name, node or not ([presentation setup and events placed] and
% [terms owed by today's decisions] (2), (3), Jess Haley, 2026-12-11: the
% presentation's v1 stimopen / stimclose, raw readings of the same clock as
% its onsets, so they are shifted with them; their nodes are still to be
% minted)
tf = false;
setupNames = {'setup start time', 'shutdown end time'};
if ~isstruct(c) || ~isscalar(c) || ~isfield(c, 'variable'); return; end
v = c.variable;
if iscell(v) && ~isempty(v); v = v{1}; end
if isstruct(v) && ~isempty(v)
    v = v(1);
    if isfield(v, 'name') && ~isempty(v.name) && any(strcmp(char(v.name), setupNames))
        tf = true;
        return;
    end
    if isfield(v, 'node') && ~isempty(v.node)
        tf = any(strcmp(char(v.node), {'EMPTY:0000368', 'EMPTY:0000369'}));
        return;
    end
    if isfield(v, 'name') && ~isempty(v.name)
        tf = any(strcmp(char(v.name), {'onset time', 'offset time'}));
    end
elseif ischar(v) || (isstring(v) && isscalar(v))
    tf = any(strcmp(char(v), [{'onset time', 'offset time'}, setupNames]));
end
end

function tf = valuesReadable(c)
% the covariate's values are numbers, in the new shape's `numeric` or the old
% shape's `quantity.value`, and in no other form
tf = false;
n = [];
if isfield(c, 'numeric'); n = c.numeric; end
if isempty(n) && isfield(c, 'quantity') && isstruct(c.quantity) && isfield(c.quantity, 'value')
    n = c.quantity.value;
end
if isempty(n) || ~isnumeric(n) || ~isreal(n); return; end
others = {'origin', 'spacing', 'count', 'term', 'text', 'logical', 'matrix', 'key'};
for k = 1:numel(others)
    if isfield(c, others{k}) && ~isempty(c.(others{k})); return; end
end
tf = true;
end

function [b, did] = renameEdge(b, name, from, to)
% B with its NAME edge(s) that point at FROM pointed at TO
did = false;
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
d = b.depends_on;
wasCell = iscell(d);
if isstruct(d); d = num2cell(d); end
for k = 1:numel(d)
    e = d{k};
    if ~isstruct(e) || ~isfield(e, 'name') || ~strcmp(char(e.name), name); continue; end
    for f = {'document_id', 'value'}
        if isfield(e, f{1}) && strcmp(char(e.(f{1})), from)
            e.(f{1}) = to;
            did = true;
        end
    end
    d{k} = e;
end
if ~wasCell
    d = [d{:}];
end
b.depends_on = d;
end

% ===================== vocabulary =========================================

function [clockName, toleranceSeconds, verdict] = clockTerm(raw)
%CLOCKTERM did_v1's nine clocktypes -> the four signed terms + a tolerance.
%   CHANGE 4 of the signed walkthrough. The `approx_` prefix is mode-in-a-name
%   (T13) hiding a NUMBER in a docstring (T14); it de-encodes to data rather
%   than folding into a boolean, which would lose the five seconds.
verdict = 'ok';
toleranceSeconds = 0;
clockName = '';
raw = char(raw);
if isempty(raw)
    % epoch_clock is mustBeNonEmpty on the source class, so a validated document
    % cannot get here. If one does, fold WITHOUT a clock rather than refuse:
    % there is no timeline stated, and inventing one would be the invented-field
    % pattern. Counted as planned_without_clock. Handled BEFORE the switch --
    % switching on a 0x0 char is a shape this code should not have to rely on.
    return;
end
switch raw
    case {'utc', 'dev_local_time', 'dev_global_time', 'exp_global_time'}
        clockName = raw;
    case 'approx_utc'
        clockName = 'utc';              toleranceSeconds = 5;
    case 'approx_dev_global_time'
        clockName = 'dev_global_time';  toleranceSeconds = 5;
    case 'approx_exp_global_time'
        clockName = 'exp_global_time';  toleranceSeconds = 5;
    case 'no_time'
        verdict = 'no_time';
    case 'inherited'
        verdict = 'inherited';
    otherwise
        verdict = 'unknown';
end
end

% ===================== body helpers =======================================

function key = pairKey(sessionId, epochString)
%PAIRKEY The mint key, length-prefixed so no separator can be forged.
%   CHARACTER-FOR-CHARACTER did2.convert.epochMint's own pairKey (its line 535).
%   The map built here is local, so it need only be self-consistent -- but a key
%   that differs from the minting key by even a separator is exactly the kind of
%   near-miss that reads as "the epoch is missing" forever, so it is copied
%   rather than reinvented. epochMint's note, which applies unchanged:
%   `[sessionId '|' epochString]` would let a session id ending in '|' collide
%   with another pair; cheap to prevent, expensive to notice.
key = sprintf('%d:%s|%s', numel(sessionId), sessionId, epochString);
end

function name = classNameOf(b)
name = '';
if isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'class_name')
    name = char(b.document_class.class_name);
end
end

function v = baseField(b, name)
% the root's field in either layout (ndi.v2.rootField: `base.<name>` nested,
% top-level flat; did-schema #414)
v = '';
x = ndi.v2.rootField(b, name, []);
if isempty(x)
    return;
end
if ischar(x) || (isstring(x) && isscalar(x))
    v = char(x);
end
end

function v = charOf(s, name)
v = '';
if isstruct(s) && isfield(s, name)
    raw = s.(name);
    if ischar(raw) || (isstring(raw) && isscalar(raw))
        v = char(raw);
    end
end
end
