function [sheets, report] = epochRows(epochs, varargin)
%EPOCHROWS The rows a new recording epoch writes in a v2 session, as writer sheets.
%
%   [SHEETS, REPORT] = ndi.v2.writer.epochRows(EPOCHS, 'Name', value, ...)
%   turns the recording epochs EPOCHS into the rows of the writer
%   templates that hold an epoch's final v2 shape, as migration writes an
%   epoch (DID-matlab did2.convert.epochMint and resolveEpochProbemap): NDI's
%   epoch maker is a row builder feeding the v2 writer ([the makers are row
%   builders], Jess Haley, 2026-12-31; [ingest writes v2 directly],
%   2026-11-17: "the epoch and its recording observation"; VH-Lab/NDI-matlab
%   #1264, #1270):
%
%     epochs        entity rows of type recording epoch, keyed by session +
%                   local_identifier ([recording epochs are keyed by
%                   session], Jess Haley, 2026-12-27); the `session` column
%                   writes the epoch's isPartOf its session
%     times         time_reference rows, each framed by the epoch:
%                   "during the epoch", the epoch's time with no reading
%                   (did2.convert.epochDuringTime), which the epoch's
%                   statements name; and one per clock the epoch keeps
%                   ([an epoch keeps a time per clock]; did2.convert.
%                   epochTime): dev_local_time in seconds, origin the epoch
%                   and clock owner the rig ([epoch device-clock reading]);
%                   utc and exp_global_time as a date-time (utc with zone
%                   Z), clock owner the rig ([a date reading keeps its clock
%                   owner]); an approx_ clock with clock_tolerance 5 s. Every
%                   one with origin relation "happens during" (RO:0002092,
%                   did2.convert.originRelation('within'))
%     recordings    one `observation` per probe of the epoch ([ingest
%                   observation per probe], Jess Haley, 2026-11-01), of the
%                   value kind and variable of the probe's type
%                   (did2.convert.recordingModality, recordingVariable, the
%                   table migration reads), about the probe's subject, made
%                   with the probe (`instrument`) on the rig
%                   (`acquisition_system_id`), its method the recording or
%                   imaging mode of the type where one is decided
%                   (did2.convert.elementRecordingMode), timed by "during
%                   the epoch"; its value is the epoch's files, one
%                   opaque_body each, recorded where they are and shared by
%                   the epoch's recording observations ([epoch files as data
%                   bodies], 2026-10-21: "an opaque_body per epoch file by
%                   location ..., shared by the electrodes recorded in it"):
%                   the rows list them in `@location`, with each file's
%                   format in `@format` ([a file takes its rig file kind's
%                   format], Jess Haley, 2026-12-27)
%     stimulations  one `manipulation` (value kind term) per stimulator of
%                   the epoch, about its subject, made with it on the rig,
%                   timed by "during the epoch": variable and term the
%                   device kind of its type, else SNOMEDCT:36645008
%                   "Stimulator" (resolveEpochProbemap mkManipulation; [no
%                   stimulator manipulation on a carried row], Jess Haley,
%                   2026-11-30). No body: the files are the recordings'
%
%     ingested data  with an epoch's `ingest` (ndi.v2.ingest.epochData),
%                   the native v2 ingest (VH-Lab/NDI-matlab#1270; [ingest
%                   writes v2 directly], Jess Haley, 2026-11-17; [V2 ingest
%                   is one sampled body per channel group], 2026-10-29;
%                   [ingested archives are sampled bodies], 2026-11-01): one
%                   `sampled_body` per channel group, in the shape NDI's
%                   second pass writes (ndi.migrate.internal.
%                   ingestedArchiveBodies sampledFromOpaque), given in the
%                   rows' `@data` (ndi.v2.writer.sampledData 'Files'):
%                     ai groups   owned by the recording observations of the
%                                 probes wired to a channel of the group
%                                 (their devicestring); by every recording
%                                 of the epoch when none is ([ingest
%                                 observation per probe], 2026-11-01: "a
%                                 channel-group body holding channels of
%                                 more than one probe is shared by the
%                                 probes recorded in it")
%                     ax, ao, di, do groups  owned by one observation each
%                                 ([non-specimen channel groups get their
%                                 own owner]), variable the channel type,
%                                 about the probe wired to the group (one
%                                 probe), else the rig's device; an ao
%                                 group whose one wired probe has a subject
%                                 is a manipulation of that subject with
%                                 the probe (DID-matlab
%                                 did2.convert.resolveEpochProbemap
%                                 groupOwner)
%                     event, marker and text channels  one observation each
%                                 ([event channels are time-valued
%                                 observations], [event channel variable
%                                 terms], [event channel observes its
%                                 wired device]), its channel type and
%                                 number a condition
%                   An unevenly spaced time channel is a standalone `time`
%                   value each group it times keys to ([uneven time is a
%                   keyed time value]). No v1 ingested document is written
%                   ([ingest writes no v1 ingested document]).
%
%   Not written here: the probes (ndi.v2.writer.probeRows), and the rig
%   setup's epoch group and the probes' wirings (ndi.v2.writer.wiringRows).
%
%   A time's `origin_id` names its epoch as '@entity:<the epoch row's
%   label>', and a statement's `time_reference_id` its time as
%   '@time:<the time row's label>', until ndi.v2.writer.nameEntities and
%   ndi.v2.writer.nameTimes give them the ids (an origin, and a statement's
%   time, are named by id).
%
%   EPOCHS is a struct array with the fields
%     session  the session's local identifier
%     epoch    the epoch's local identifier (its v1 epoch id)
%     rig_id   the document id of the rig's device entity (the rig whose
%              files the epoch is; [acquisition system is a device entity])
%     times    struct array clock, t0, t1: each clock the epoch keeps.
%              dev_local_time in seconds; utc, exp_global_time (and their
%              approx_ forms) as ISO 8601 text (did2.convert.isoOfDatenum
%              gives it from v1's datenum)
%     files    struct array path, format: the epoch's files, each placed
%              under its rig file kind (an absolute path; the kind's format
%              CURIE)
%     probes   struct array probe (the probe's local identifier,
%              '<name> | <reference>', in the epoch's session), type (its
%              v1 type), subject (the subject's local identifier; or
%              subject_id, its document id); optional devicestring (its
%              epochprobemap device string, 'intan1:ai1-4': the channels
%              it is wired to, read only with `ingest`)
%     ingest   optional: the epoch's data, ndi.v2.ingest.epochData's D
%              (blank: the epoch's data is not ingested by this call)
%
%   Options (each the table migration reads, given for tests):
%     'Modality'        @(type) [ENTRIES, DISPOSITION] (default
%                       @did2.convert.recordingModality)
%     'Variable'        @(name) term (default @did2.convert.recordingVariable)
%     'Mode'            @(type) term or [] (default
%                       @did2.convert.elementRecordingMode)
%     'StimulatorTerm'  @(type) term (default: did2.convert.elementDeviceKind,
%                       else SNOMEDCT:36645008 "Stimulator")
%     'Part'            the label refusals name (default 'epochs')
%
%   SHEETS is a struct: `epochs` and `times` (each with `main`), and
%   `recordings` and `stimulations`, struct arrays, one per template: a
%   recording's `valueKind`, `variable` (a term) and `main`; a stimulation's
%   `term` and `main`. ndi.v2.writer.epochParts gives them their templates.
%
%   REPORT (the denominator first):
%     rows          the epochs given
%     files         the files given (every epoch's)
%     epochs, times, recordings, stimulations   the rows of each
%     channel_groups, event_channels, group_owners   with `ingest`: the
%                   channel groups and event channels given, and the owner
%                   observations written for them
%     unwritten     struct array epoch, what, item, reason: what an epoch
%                   holds that no row writes, each listed, never dropped in
%                   silence ([epoch sync commits without a preview], Jess
%                   Haley, 2026-12-27: "as long as it reports everything it
%                   could not place ... and writes none of those"): a clock that is
%                   not placed (dev_global_time, no_time, any other: as
%                   did2.convert.epochTime), a probe whose type has no
%                   decided modality, a probe with no subject, files no
%                   recording observation holds
%     refusals      ndi.v2.writer.refusal entries (a missing field, an epoch
%                   given twice, a probe given twice with two types); with
%                   any refusal the sheets are empty
%
%   Plain code: no database and no schema (with the options given, no
%   DID-matlab either).
%
%   See also ndi.v2.writer.epochParts, ndi.v2.writer.probeRows,
%   ndi.v2.writer.wiringRows, ndi.v2.writer.epochSync.

p = inputParser;
p.addParameter('Modality', []);
p.addParameter('Variable', []);
p.addParameter('Mode', []);
p.addParameter('StimulatorTerm', []);
p.addParameter('Part', 'epochs');
p.parse(varargin{:});
o = p.Results;
label = char(o.Part);
modality = o.Modality;
if isempty(modality), modality = @(t) did2.convert.recordingModality(t); end
variableOf = o.Variable;
if isempty(variableOf), variableOf = @(n) did2.convert.recordingVariable(n); end
modeOf = o.Mode;
if isempty(modeOf), modeOf = @(t) did2.convert.elementRecordingMode(t); end
stimTerm = o.StimulatorTerm;
if isempty(stimTerm), stimTerm = @stimulatorTerm; end

report = struct('rows', 0, 'files', 0, 'epochs', 0, 'times', 0, 'recordings', 0, 'stimulations', 0, ...
    'channel_groups', 0, 'event_channels', 0, 'group_owners', 0, ...
    'unwritten', struct('epoch', {}, 'what', {}, 'item', {}, 'reason', {}), ...
    'refusals', ndi.v2.writer.refusal());
sheets = emptySheets();
if isempty(epochs)
    return;
end
epochs = reshape(epochs, 1, []);
report.rows = numel(epochs);
for need = {'session', 'epoch', 'rig_id', 'times', 'files', 'probes'}
    if ~isfield(epochs, need{1})
        report.refusals(end+1) = ndi.v2.writer.refusal(label, 0, 'epochs', need{1}, '', ...
            'missing column', sprintf('The epochs have no "%s" field.', need{1}));
    end
end
if ~isempty(report.refusals)
    return;
end
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
recIndex = containers.Map('KeyType', 'char', 'ValueType', 'double');
stimIndex = containers.Map('KeyType', 'char', 'ValueType', 'double');
recordings = struct('valueKind', {}, 'variable', {}, 'main', {});
owners = emptyOwners();
stimulations = struct('term', {}, 'main', {});
nTime = 0;
for e = 1:numel(epochs)
    x = epochs(e);
    session = cellText(x.session);
    epoch = cellText(x.epoch);
    rig = cellText(x.rig_id);
    bad = false;
    for c = {'session', session; 'epoch', epoch; 'rig_id', rig}'
        if isempty(c{2})
            report.refusals(end+1) = ndi.v2.writer.refusal(label, e, 'epochs', c{1}, '', 'missing', ...
                sprintf('Epoch %d gives no %s.', e, c{1}));
            bad = true;
        end
    end
    if bad
        continue;
    end
    key = [session char(0) epoch];
    if isKey(seen, key)
        report.refusals(end+1) = ndi.v2.writer.refusal(label, e, 'epochs', 'epoch', epoch, 'duplicate', ...
            sprintf('Epoch "%s" of session "%s" is given twice.', epoch, session));
        continue;
    end
    seen(key) = true;
    files = asStructs(x.files);
    report.files = report.files + numel(files);
    eLabel = sprintf('e%d', e);
    sheets.epochs.main.cells(end+1, :) = {eLabel, epoch, session};
    % "during the epoch": the time the epoch's statements name
    nTime = nTime + 1;
    duringLabel = sprintf('t%d', nTime);
    sheets.times.main.cells(end+1, :) = timeRow(duringLabel, epoch, session, '', '', [], [], '', '', '', '', []);
    % one time per clock the epoch keeps
    times = asStructs(x.times);
    for k = 1:numel(times)
        [row, why] = clockRow(times(k), epoch, session, eLabel, rig);
        if ~isempty(why)
            report.unwritten(end+1) = struct('epoch', epoch, 'what', 'clock', ...
                'item', cellText(times(k).clock), 'reason', why);
            continue;
        end
        nTime = nTime + 1;
        row{1} = sprintf('t%d', nTime);
        sheets.times.main.cells(end+1, :) = row;
    end
    % one statement per probe
    paths = cellfun(@cellText, {files.path}, 'UniformOutput', false);
    formats = cellfun(@cellText, {files.format}, 'UniformOutput', false);
    probes = asStructs(x.probes);
    done = containers.Map('KeyType', 'char', 'ValueType', 'char');
    nRecordings = 0;
    made = struct('probe', {}, 'sheet', {}, 'row', {}, 'subject', {}, 'subjectCol', {}, ...
        'devicestring', {});   % the epoch's recording rows, for its ingested data
    for k = 1:numel(probes)
        q = probes(k);
        probe = cellText(q.probe);
        type = cellText(q.type);
        if isempty(probe)
            report.refusals(end+1) = ndi.v2.writer.refusal(label, e, 'probes', 'probe', '', 'missing', ...
                sprintf('Epoch "%s": probe %d gives no local identifier.', epoch, k));
            continue;
        end
        if isKey(done, probe)
            if ~strcmp(done(probe), type)
                report.refusals(end+1) = ndi.v2.writer.refusal(label, e, 'probes', 'type', type, ...
                    'disagree', sprintf(['Epoch "%s": probe "%s" is given as type "%s" and "%s": ' ...
                    'one probe has one type.'], epoch, probe, done(probe), type));
            end
            continue;   % [probe in several rows is one wiring]: one observation
        end
        done(probe) = type;
        [subjCol, subj] = subjectOf(q);
        if isempty(subj)
            report.unwritten(end+1) = struct('epoch', epoch, 'what', 'probe', 'item', probe, ...
                'reason', 'it names no subject: the observation is about its subject, never guessed');
            continue;
        end
        [entries, disposition] = modality(type);
        switch disposition
            case 'recording'
                en = entries(1);
                vterm = variableOf(en.variable);
                vterm = struct('node', char(vterm.node), 'name', char(vterm.name));
                rk = [char(en.mixin) '|' vterm.node];
                if ~isKey(recIndex, rk)
                    recordings(end+1) = struct('valueKind', char(en.mixin), 'variable', vterm, ...
                        'main', sheet('main', recordingColumns())); %#ok<AGROW>
                    recIndex(rk) = numel(recordings);
                end
                at = recIndex(rk);
                mode = modeOf(type);
                mNode = '';
                mName = '';
                if isstruct(mode) && ~isempty(mode)
                    mNode = char(mode.node);
                    mName = char(mode.name);
                end
                row = {sprintf('r%d', report.recordings + 1), '', '', probe, session, rig, ...
                    mNode, mName, ['@time:' duringLabel], {}, {}, {}};
                row{strcmp(recordingColumns(), subjCol)} = subj;
                if ~isempty(paths)
                    row{end-2} = paths;
                    row{end-1} = formats;
                end
                recordings(at).main.cells(end+1, :) = row;
                made(end+1) = struct('probe', probe, 'sheet', at, ...
                    'row', size(recordings(at).main.cells, 1), 'subject', subj, ...
                    'subjectCol', subjCol, 'devicestring', fieldText(q, 'devicestring')); %#ok<AGROW>
                report.recordings = report.recordings + 1;
                nRecordings = nRecordings + 1;
            case 'stimulator'
                t = stimTerm(type);
                t = struct('node', char(t.node), 'name', char(t.name));
                if ~isKey(stimIndex, t.node)
                    stimulations(end+1) = struct('term', t, 'main', sheet('main', stimulationColumns())); %#ok<AGROW>
                    stimIndex(t.node) = numel(stimulations);
                end
                at = stimIndex(t.node);
                row = {sprintf('s%d', report.stimulations + 1), '', '', probe, session, rig, ...
                    ['@time:' duringLabel], t.node, t.name};
                row{strcmp(stimulationColumns(), subjCol)} = subj;
                stimulations(at).main.cells(end+1, :) = row;
                report.stimulations = report.stimulations + 1;
                made(end+1) = struct('probe', probe, 'sheet', 0, 'row', 0, 'subject', subj, ...
                    'subjectCol', subjCol, 'devicestring', fieldText(q, 'devicestring')); %#ok<AGROW>
            otherwise
                report.unwritten(end+1) = struct('epoch', epoch, 'what', 'probe', 'item', probe, ...
                    'reason', sprintf(['its type "%s" has no decided recording modality ' ...
                    '(did2.convert.recordingModality): migration writes nothing for such a row'], type));
        end
    end
    if isfield(x, 'ingest') && isstruct(x.ingest) && ~isempty(x.ingest)
        [recordings, owners, report] = ingestRows(x.ingest, recordings, owners, made, report, ...
            epoch, session, rig, duringLabel);
    end
    if nRecordings == 0 && ~isempty(paths)
        for k = 1:numel(paths)
            report.unwritten(end+1) = struct('epoch', epoch, 'what', 'file', 'item', paths{k}, ...
                'reason', 'no recording observation of the epoch holds it (a body needs an owner)');
        end
    end
end
if ~isempty(report.refusals)
    sheets = emptySheets();
    report.unwritten = report.unwritten([]);
    report.recordings = 0;
    report.stimulations = 0;
    return;
end
sheets.recordings = recordings;
sheets.stimulations = stimulations;
sheets.owners = owners;
report.epochs = size(sheets.epochs.main.cells, 1);
report.times = size(sheets.times.main.cells, 1);
end

% ---------------------------------------------------------------------------

function s = emptySheets()
s.epochs.main = sheet('main', {'@row', 'local_identifier', 'session'});
s.times.main = sheet('main', timeColumns());
s.recordings = struct('valueKind', {}, 'variable', {}, 'main', {});
s.stimulations = struct('term', {}, 'main', {});
s.owners = emptyOwners();
end

function s = emptyOwners()
% the observations (and ao manipulations) that own an ingested epoch's
% non-recording channel groups and its event channels: one template per
% class, value kind and variable; `main` and its `conditions`
s = struct('className', {}, 'valueKind', {}, 'variable', {}, 'main', {}, 'conditions', {});
end

function c = timeColumns()
c = {'@row', 'frame', 'frame_session', 'origin_relation.name', 'origin_id', 'clock_owner_id', ...
    'value.start.seconds', 'value.end.seconds', 'value.start.datetime', 'value.start.zone', ...
    'value.end.datetime', 'value.end.zone', 'clock_tolerance.seconds'};
end

function c = recordingColumns()
c = {'@row', 'entity', 'entity_id', 'instrument', 'instrument_session', 'acquisition_system_id', ...
    'method.term.node', 'method.term.name', 'time_reference_id', '@location', '@format', '@data'};
end

function c = ownerColumns()
c = {'@row', 'entity', 'entity_id', 'entity_session', 'instrument', 'instrument_session', ...
    'acquisition_system_id', 'time_reference_id', '@data'};
end

function c = stimulationColumns()
c = {'@row', 'entity', 'entity_id', 'instrument', 'instrument_session', 'acquisition_system_id', ...
    'time_reference_id', 'term.node', 'term.name'};
end

function row = timeRow(at, epoch, session, origin, owner, s0, s1, d0, z0, d1, z1, tol)
row = {at, epoch, session, 'happens during', origin, owner, s0, s1, d0, z0, d1, z1, tol};
end

function [row, why] = clockRow(t, epoch, session, eLabel, rig)
% one clock's time, as did2.convert.epochTime writes it ([] and WHY when
% it is not placed)
row = {};
why = '';
clk = cellText(t.clock);
tol = [];
if startsWith(clk, 'approx_')
    clk = clk(8:end);
    tol = 5;   % NDI +ndi/+time/clocktype.m: "within 5 seconds"
end
switch clk
    case 'dev_local_time'
        if ~isnumeric(t.t0) || ~isnumeric(t.t1) || ~isscalar(t.t0) || ~isscalar(t.t1) ...
                || ~isfinite(t.t0) || ~isfinite(t.t1) || t.t1 < t.t0
            why = 'no_time: its t0_t1 is not two finite seconds in order';
            return;
        end
        row = timeRow('', epoch, session, ['@entity:' eLabel], rig, double(t.t0), double(t.t1), ...
            '', '', '', '', tol);
    case {'utc', 'exp_global_time'}
        a = cellText(t.t0);
        b = cellText(t.t1);
        if isempty(a) || isempty(b)
            why = 'no_time: a date clock needs its start and end as ISO 8601 text';
            return;
        end
        zone = '';
        if strcmp(clk, 'utc'), zone = 'Z'; end
        row = timeRow('', epoch, session, '', rig, [], [], a, zone, b, zone, tol);
    case 'dev_global_time'
        why = 'dev_global_time: not written until its unit is measured ([dev_global_time unit is measured])';
    case {'', 'no_time'}
        why = 'no_time';
    otherwise
        why = sprintf('clock_not_placed: "%s" is not a clock the time model places', clk);
end
end

function [col, value] = subjectOf(q)
% the subject's column and value: its local identifier, else its id
col = 'entity';
value = '';
if isfield(q, 'subject')
    value = cellText(q.subject);
end
if isempty(value) && isfield(q, 'subject_id')
    col = 'entity_id';
    value = cellText(q.subject_id);
end
end

function t = stimulatorTerm(type)
% resolveEpochProbemap stimulatorManipulationTerm: the type's registered
% device kind, else SNOMEDCT:36645008 "Stimulator"
t = did2.convert.elementDeviceKind(type);
if isempty(t)
    t = struct('node', 'SNOMEDCT:36645008', 'name', 'Stimulator');
end
end

function s = asStructs(v)
if isempty(v)
    s = struct('clock', {}, 't0', {}, 't1', {}, 'path', {}, 'format', {}, 'probe', {}, 'type', {});
    return;
end
if istable(v)
    v = table2struct(v);
end
if iscell(v)
    v = [v{:}];
end
s = reshape(v, 1, []);
end

function s = sheet(name, cols)
s = struct('name', name, 'columns', {cols}, 'cells', {cell(0, numel(cols))});
end

function t = fieldText(q, f)
t = '';
if isfield(q, f)
    t = cellText(q.(f));
end
end

function t = cellText(v)
if isstring(v)
    v = char(v);
end
if isnumeric(v) && isscalar(v) && ~isnan(v)
    v = sprintf('%.15g', v);
end
if ~ischar(v)
    v = '';
end
t = strtrim(v);
end

% ---------------------------------------------------------------------------
% the native v2 ingest (VH-Lab/NDI-matlab#1270)

function [recordings, owners, report] = ingestRows(D, recordings, owners, made, report, ...
    epoch, session, rig, duringLabel)
% the rows that hold an epoch's ingested data D (ndi.v2.ingest.epochData):
% each channel group's sampled_body in its owners' `@data`, and the owner
% observations of the groups and event channels no recording holds
[types, abbrev] = ndi.daq.reader.mfdaq.channel_types();
wired = wiredChannels(made, epoch);
for w = 1:numel(wired.problems)
    report.unwritten(end+1) = wired.problems(w);
end
recs = made([made.sheet] > 0);
for g = 1:numel(D.groups)
    G = D.groups(g);
    report.channel_groups = report.channel_groups + 1;
    pre = abbrev{strcmp(types, G.type)};
    [data, why] = groupData(D, G, pre, session, epoch);
    if ~isempty(why)
        report.unwritten(end+1) = struct('epoch', epoch, 'what', 'channel group', ...
            'item', G.series, 'reason', why);
        continue;
    end
    probes = wiredProbes(wired, pre, G.numbers);
    if strcmp(pre, 'ai')
        % the recordings of the probes wired in the group, else every
        % recording of the epoch (as migration's first pass gives every ai
        % body to all the epoch's recordings)
        own = recs(ismember({recs.probe}, probes));
        if isempty(own)
            own = recs;
        end
        if isempty(own)
            report.unwritten(end+1) = struct('epoch', epoch, 'what', 'channel group', ...
                'item', G.series, 'reason', ['the epoch has no recording observation to own it ' ...
                '(a body needs an owner)']);
            continue;
        end
        for k = 1:numel(own)
            c = find(strcmp(recordings(own(k).sheet).main.columns, '@data'), 1);
            cur = recordings(own(k).sheet).main.cells{own(k).row, c};
            recordings(own(k).sheet).main.cells{own(k).row, c} = [cur, {data}];
        end
        continue;
    end
    % [non-specimen channel groups get their own owner]
    [entity, entityCol, instrument, className] = groupOwnerOf(pre, probes, made, rig);
    valueKind = 'voltage';
    if any(strcmp(pre, {'di', 'do'}))
        valueKind = 'logical';
    end
    [owners, at] = ownerSheet(owners, className, valueKind, channelTerm(pre));
    row = ownerRow(owners(at), report, entityCol, entity, session, instrument, rig, ...
        duringLabel, {data});
    owners(at).main.cells(end+1, :) = row;
    report.group_owners = report.group_owners + 1;
end
% [event channels are time-valued observations]
for k = 1:numel(D.events)
    ev = D.events(k);
    report.event_channels = report.event_channels + 1;
    pre = abbrev{strcmp(types, ev.type)};
    [data, kind, variable] = eventData(D, ev, session, epoch);
    probes = wiredProbes(wired, pre, ev.number);
    entity = rig;
    entityCol = 'entity_id';
    if isscalar(probes)
        entity = probes{1};   % [event channel observes its wired device]
        entityCol = 'entity';
    end
    [owners, at] = ownerSheet(owners, 'observation', kind, variable);
    rowLabel = sprintf('o%d', report.group_owners + report.event_channels);
    row = ownerRow(owners(at), report, entityCol, entity, session, '', rig, duringLabel, {data});
    row{1} = rowLabel;
    owners(at).main.cells(end+1, :) = row;
    % its channel type and number ([channel list rows get v2 homes])
    owners(at).conditions.cells(end+1, :) = {rowLabel, 1, channelTerm(pre).node, ev.number};
end
end

function W = wiredChannels(made, epoch)
% each probe's wired channels, from its device string ('intan1:ai1-4;di1')
W = struct('probe', {{}}, 'prefix', {{}}, 'number', [], ...
    'problems', struct('epoch', {}, 'what', {}, 'item', {}, 'reason', {}));
for k = 1:numel(made)
    ds = made(k).devicestring;
    if isempty(ds)
        continue;
    end
    try
        d = ndi.daq.daqsystemstring(ds);
    catch err
        W.problems(end+1) = struct('epoch', epoch, 'what', 'wiring', 'item', made(k).probe, ...
            'reason', sprintf('its device string "%s" is not read (%s)', ds, err.message));
        continue;
    end
    ct = cellstr(d.channeltype);
    cl = double(d.channellist);
    for c = 1:numel(cl)
        W.probe{end+1} = made(k).probe;
        W.prefix{end+1} = ct{min(c, numel(ct))};
        W.number(end+1) = cl(c);
    end
end
end

function probes = wiredProbes(W, pre, numbers)
hit = strcmp(W.prefix, pre) & ismember(W.number, numbers);
probes = unique(W.probe(hit));
end

function [entity, entityCol, instrument, className] = groupOwnerOf(pre, probes, made, rig)
% the owner of a non-recording channel group: about the one probe wired to
% it, else the rig's device; an ao group whose one wired probe has a
% subject is a manipulation of the subject with the probe (DID-matlab
% did2.convert.resolveEpochProbemap groupOwner)
entity = rig;
entityCol = 'entity_id';
instrument = '';
className = 'observation';
if ~isscalar(probes)
    return;
end
entity = probes{1};
entityCol = 'entity';
if strcmp(pre, 'ao')
    m = made(strcmp({made.probe}, probes{1}));
    if ~isempty(m) && ~isempty(m(1).subject) && strcmp(m(1).subjectCol, 'entity')
        className = 'manipulation';
        instrument = probes{1};
        entity = m(1).subject;
    end
end
end

function [owners, at] = ownerSheet(owners, className, valueKind, variable)
at = find(strcmp({owners.className}, className) & strcmp({owners.valueKind}, valueKind) & ...
    arrayfun(@(o) strcmp(o.variable.node, variable.node), owners), 1);
if isempty(at)
    owners(end+1) = struct('className', className, 'valueKind', valueKind, 'variable', variable, ...
        'main', sheet('main', ownerColumns()), ...
        'conditions', sheet('conditions', {'@row', '@index', 'variable.node', 'count'}));
    at = numel(owners);
end
end

function row = ownerRow(o, report, entityCol, entity, session, instrument, rig, duringLabel, data)
cols = o.main.columns;
row = cell(1, numel(cols));
row(:) = {''};
row{strcmp(cols, '@row')} = sprintf('o%d', report.group_owners + report.event_channels + 1);
row{strcmp(cols, entityCol)} = entity;
if strcmp(entityCol, 'entity') && isempty(instrument)
    row{strcmp(cols, 'entity_session')} = session;   % a probe of the session
end
if ~isempty(instrument)
    row{strcmp(cols, 'instrument')} = instrument;
    row{strcmp(cols, 'instrument_session')} = session;
end
row{strcmp(cols, 'acquisition_system_id')} = rig;
row{strcmp(cols, 'time_reference_id')} = ['@time:' duringLabel];
row{strcmp(cols, '@data')} = data;
end

function t = channelTerm(pre)
% the channel type's term (ndi.vintage.channelTypes; labels as did-schema's
% term registry writes them)
T = ndi.vintage.channelTypes();
labels = {'ai', 'analog input channel'; 'ao', 'analog output channel'; ...
    'di', 'digital input channel'; 'do', 'digital output channel'; ...
    't', 'time channel'; 'ax', 'auxiliary input channel'; 'e', 'event channel'; ...
    'mk', 'marker channel'; 'tx', 'text channel'};
t = struct('node', T{strcmp(T(:, 1), pre), 2}, 'name', labels{strcmp(labels(:, 1), pre), 2});
end

function [data, why] = groupData(D, G, pre, session, epoch)
% one channel group's sampled_body, in the shape NDI's second pass writes
% (ndi.migrate.internal.ingestedArchiveBodies sampledFromOpaque): time x
% channel, the time chunk the segment length; covariates time, channel
% number, offset, scale (with the reader's unit, [scale carries the
% reader's unit]), time channel, and the v1 names where one is not
% standard; the channel type a condition
data = [];
why = '';
timeTerm = struct('node', 'om:Time', 'name', 'time');
chan = struct('node', 'NCIT:C44170', 'name', 'Channel');
nch = numel(G.numbers);
dims = {did2.build.dimension(timeTerm, G.n, 'Chunk', G.chunk), did2.build.dimension(chan, nch)};
key = [];
if isempty(G.time_key)
    timeCov = did2.build.covariate(timeTerm, 0, 'Origin', 0, 'Spacing', 1 / G.sample_rate, ...
        'Unit', struct('node', 'om:second-Time', 'name', 'second'));
else
    t = D.times(strcmp({D.times.key}, G.time_key));
    timeCov = did2.build.covariate(timeTerm, 0, 'Key', 0);
    key = timeData(t, session, epoch);
end
if any(strcmp(pre, {'di', 'do'}))
    % [digital scale is unitless]
    scaleCov = did2.build.covariate(SCALE(), 1, 'Value', G.scales);
elseif isempty(G.scale_gap)
    scaleCov = did2.build.covariate(SCALE(), 1, 'Value', G.scales * G.per_volt, ...
        'SourceValue', G.scales, 'Unit', struct('node', 'om:volt', 'name', 'volt'), ...
        'SourceUnit', G.source_unit);
else
    scaleCov = did2.build.covariate(SCALE(), 1, 'Value', G.scales);
end
ct = channelTerm(pre);
covs = {timeCov, did2.build.covariate(ct, 1, 'Count', G.numbers), ...
    did2.build.covariate(struct('node', 'AFO:AFQ_0000202', 'name', 'signal offset configuration'), ...
        1, 'Value', G.offsets), ...
    scaleCov, ...
    did2.build.covariate(struct('node', 'EMPTY:0000374', 'name', 'time channel'), 1, 'Value', ...
        G.time_channels)};
standard = arrayfun(@(r) strcmp(G.names{r}, sprintf('%s%d', pre, G.numbers(r))), 1:nch);
if ~all(standard)
    % [channel name is an identifier]
    covs{end+1} = did2.build.covariate(struct('node', 'NCIT:C25364', 'name', 'Identifier'), 1, ...
        'Text', G.names);
end
note = sprintf(['The native v2 ingest of channel group %s of epoch %s: %d %s channel(s), %d ' ...
    'sample(s), the NDI-compress segments of NDI''s ingest.'], G.series, epoch, nch, G.type, G.n);
if ~isempty(G.scale_gap)
    note = sprintf('%s Its scale has no unit: %s.', note, G.scale_gap);
end
data = ndi.v2.writer.sampledData([], dims, 'Files', G.files, 'Covariates', covs, ...
    'Conditions', {struct('variable', chan, 'term', ct)}, 'DatumOrder', 'F', ...
    'Format', ndiBinaryFormat(), 'Compression', G.compression, ...
    'Fields', struct(ndi.v2.fieldName('filename'), G.series), 'Notes', note, ...
    'Share', strjoin({session, epoch, G.series}, '|'), 'Key', key);
end

function key = timeData(t, session, epoch)
% an unevenly spaced time channel: a standalone time value's body, the
% times as seconds from the epoch start ([uneven time is a keyed time
% value]; [uneven time rewritten from the epoch start])
timeTerm = struct('node', 'om:Time', 'name', 'time');
conds = {};
if t.split
    % [time group with several time channels split]
    conds = {struct('variable', struct('node', 'EMPTY:0000374', 'name', 'time channel'), ...
        'count', t.number)};
end
key = ndi.v2.writer.sampledData([], {did2.build.dimension(timeTerm, t.n, 'Chunk', t.chunk)}, ...
    'Files', t.files, 'Format', ndiBinaryFormat(), 'Compression', t.compression, ...
    'Conditions', conds, 'Fields', struct(ndi.v2.fieldName('filename'), t.series), ...
    'Notes', sprintf(['The native v2 ingest of time channel t%d of epoch %s: %d unevenly ' ...
        'spaced sample(s), seconds from the epoch''s start; each channel group it times is ' ...
        'keyed to it.'], t.number, epoch, t.n), ...
    'Share', strjoin({session, epoch, t.key}, '|'), 'KeyKind', 'time');
end

function [data, kind, variable] = eventData(D, ev, session, epoch) %#ok<INUSL>
% one event, marker or text channel's body ([event channels are
% time-valued observations]; [unpacked event bodies are uncompressed];
% [text channel entries are a JSON array]; [several marker numbers are a
% second dimension], [marker code position term])
timeTerm = struct('node', 'om:Time', 'name', 'time');
binary = struct('node', 'EDAM:format_2333', 'name', 'Binary format');
n = numel(ev.times);
share = strjoin({session, epoch, ev.type, sprintf('%d', ev.number)}, '|');
note = sprintf(['The %s channel %d (v1 name %s) of epoch %s, from the native v2 ingest: %d ' ...
    'event(s), times in seconds from the epoch''s start.'], ev.type, ev.number, ev.name, epoch, n);
switch ev.type
    case 'event'
        kind = 'time';
        variable = struct('node', 'NCIT:C25499', 'name', 'Event');
        data = ndi.v2.writer.sampledData([], {did2.build.dimension(timeTerm, n)}, ...
            'Files', {ev.times_file}, 'Format', binary, 'ByteOrder', 'little', ...
            'DataType', 'float64', 'Notes', note, 'Share', share);
        return;
    case 'marker'
        kind = 'label';
        variable = struct('node', 'NCIT:C25162', 'name', 'Code');
        dims = {did2.build.dimension(timeTerm, n)};
        covs = {did2.build.covariate(timeTerm, 0, 'Key', 0)};
        args = {'ByteOrder', 'little', 'Format', binary, 'DataType', 'float64'};
        if size(ev.codes, 2) > 1
            pos = struct('node', 'NCIT:C46126', 'name', 'Ordinal Position');
            dims{end+1} = did2.build.dimension(pos, size(ev.codes, 2));
            args = [args, {'DatumOrder', 'F'}];
        end
    otherwise   % text
        kind = 'text';
        variable = struct('node', 'NCIT:C44272', 'name', 'Annotation');
        dims = {did2.build.dimension(timeTerm, n)};
        covs = {did2.build.covariate(timeTerm, 0, 'Key', 0)};
        args = {'Format', struct('node', 'EDAM:format_3464', 'name', 'JSON'), 'DataType', 'utf8'};
end
times = ndi.v2.writer.sampledData([], {did2.build.dimension(timeTerm, n)}, ...
    'Files', {ev.times_file}, 'Format', binary, 'ByteOrder', 'little', 'DataType', 'float64', ...
    'Notes', note, 'Share', [share '|times'], 'KeyKind', 'time');
data = ndi.v2.writer.sampledData([], dims, 'Files', {ev.data_file}, 'Covariates', covs, ...
    args{:}, 'Notes', note, 'Share', share, 'Key', times);
end

function t = SCALE()
t = struct('node', 'NCIT:C70774', 'name', 'Unit Conversion Factor');
end

function f = ndiBinaryFormat()
% EMPTY:0000367 "NDI binary format" ([ingested segments are NDI binary format])
f = struct('node', 'EMPTY:0000367', 'name', 'NDI binary format');
end
