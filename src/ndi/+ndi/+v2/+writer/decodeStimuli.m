function R = decodeStimuli(where, session, varargin)
%DECODESTIMULI The stimulus decoding step of one session's import: its stimulus records as v2 documents.
%
%   R = ndi.v2.writer.decodeStimuli(WHERE, SESSION, 'Reader', F, 'Name', value, ...)
%   decodes the stimulus presentations of every recording epoch the
%   session SESSION (its document id) holds in the v2 database WHERE names
%   (as ndi.v2.writer.run takes it), and writes them through the v2 writer
%   (ndi.v2.writer.run) in one commit. It is the step ndi.v2.writer.runSession
%   calls as 'StimulusDecoding', after the epochs and the rows naming them
%   ([the order of an import's steps], did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27:
%   "entity and rig rows; then epochs (sync or from a table); then rows
%   naming epochs; then stimulus decoding; then matching rigs that record
%   at once"; VH-Lab/NDI-matlab#1537):
%
%     r = ndi.v2.writer.runSession(dataset, folder, 'Session', sid, ...
%             'StimulusDecoding', @(w, s) ndi.v2.writer.decodeStimuli(w, s, ...
%                 'Reader', @myStimulusReader, 'By', '0000-0002-1825-0097'));
%
%   THE SHAPES are the decided stimulus model (did-schema
%   docs/plans/did_v2_stimulus_model_plan.md and its decision lines), and
%   none of it is spelled here: each presentation is decomposed by
%   ndi.migrate.internal.stimulusPresentationToItem, the code that
%   migrates a v1 stimulus_presentation, from the record v1's own
%   decoder (+ndi/+app/+stimulus/decoder.m parse_stimuli) builds from the
%   same reading (see THE READER). So an imported presentation is what a
%   migrated one is:
%     - one standalone `method` per distinct stimulus, its term the
%       stimulus kind and its parameters the kind's closed table
%       (ndi.migrate.internal.stimulusRecipe; [stimulus parameters by a
%       closed mapping], Jess Haley, 2026-12-04), deduplicated by content;
%     - one `manipulation` of value kind `item` (variable NCIT:C41210
%       "Stimulus", inline method OBI:0000807 "presentation of stimulus"):
%       `entity_id` the animal, or the session's cohort (`distributive`)
%       when several animals received it; `instrument_id` the stimulator;
%       `acquisition_system_id` the rig; `item_id` the distinct methods;
%       `item.item` the 0-based playlist; one dimension (OBI:0000807, one
%       position per trial) with the covariates `onset time`, `offset time`
%       and, when the record has a setup or shutdown, `setup start time`
%       and `shutdown end time` ([presentation setup and events placed]
%       (a), Jess Haley, 2026-12-11);
%     - when no subject is given, a standalone `item` with no
%       manipulation ([presentation with no subject], Jess Haley,
%       2026-10-21);
%     - the stimulator's event observations ([presentation setup and
%       events placed] (b), Jess Haley, 2026-12-11; the binding rows of
%       did-schema #718): for a manipulation whose record has `stimevents`,
%       one `observation` per event channel about the stimulator, variable
%       "display frame time" (channel 1) or "display refresh time"
%       (channel 2), value kind `time`, the event times a sampled_body with
%       the trial each event was collected for as a covariate, on the
%       presentation's time (see eventObservations below: the shape
%       ndi.migrate.local writes for a migrated presentation).
%   Each document is a writer row (method rows, then manipulation or item
%   rows, then event observation rows), so it is keyed, versioned and
%   found again on a re-run as every writer row is: a re-run of the same
%   records writes nothing new.
%
%   THE TIME. The manipulation is timed inline, framed by its epoch
%   ([presentation anchored to its epoch], Jess Haley, 2026-10-27), with
%   ONE time covering the whole run and the trials' times as offsets in
%   seconds from that time's start ([many onsets are data], Jess Haley,
%   2026-11-30). Builder's choices: the time's reading runs from the
%   earliest setup or onset to the latest shutdown, offset or onset of the
%   record, on the clock of the rig (`clock_owner_id`, when the record
%   names one), origin relation "happens during" (RO:0002092), as the
%   writer's other per-epoch times are written; a record whose clock type
%   is not the epoch's device clock ('dev_local_time') is not decoded.
%   A standalone item has no time: its covariates keep the record's
%   readings, as a migrated one's do.
%
%   THE READER ('Reader', required): a function handle RECS = F(EPOCH),
%   called once per recording epoch of the session. EPOCH is a struct:
%   id, local_identifier and session. RECS is a struct array, one per
%   stimulus presentation the epoch holds (empty for none). Builder's
%   choice: a record holds what a v1 stimulator probe's
%   readtimeseriesepoch returns ([data, t, timeref] in decoder.m), plus
%   the ids the v2 database gives the things it names:
%     data        `stimid` (1-based, one per trial) and `parameters` (one
%                 NewStim parameter struct per stimulus: a cell, or a
%                 struct array)
%     t           `stimon`, `stimoff` (one per trial), and optionally
%                 `stimopenclose` (trials x 2; default the onsets and
%                 offsets: no setup or shutdown recorded) and `stimevents`
%                 (a cell, one vector of event times per channel)
%     clocktype   the clock of the times, as timeref.clocktype names it
%                 ('dev_local_time')
%     stimulator  the stimulator's entity id ('' or absent: none)
%     subjects    the ids of the animals that received it (a cellstr; {}
%                 or absent: none, a standalone item)
%     rig         the id of the rig (`device` entity) that recorded the
%                 stimulus log ('' or absent: none)
%   Who received a presentation is the reader's to say ([who received a
%   presentation], stimulus plan decision 1): this step looks nothing up.
%
%   Options:
%     'Reader'        the reader above
%     'CohortIdFor'   F(SESSION) the id of the session's cohort, for a
%                     record with several subjects (stimulus plan decision
%                     2: one manipulation of the cohort, `distributive`);
%                     without it such a record is not decoded
%     'Preview'       true: plan and write nothing
%     'Mode', 'Reason', 'By', 'StagedTerms', 'StagedBindings'
%                     passed to ndi.v2.writer.run
%
%   WHAT IS NOT WRITTEN, and always reported (denominators first):
%     - a record the decomposition refuses (an unrecognised stimulus kind,
%       a playlist outside the stimuli, several subjects with no cohort,
%       ...), or whose times it cannot place (a time that is not a finite
%       number, an onset count other than the trials, a clock other than
%       the epoch's device clock): R.not_decoded, one entry per record,
%       with its epoch, its position in RECS and the reason. Builder's
%       choice, as [epoch sync commits without a preview] (Jess Haley,
%       2026-12-27) decides for the epochs step: the records that decode
%       commit, the rest are reported and none of them is written;
%     - events that cannot be placed as the stimulator's observations (a
%       channel other than 1 or 2, a time that is not a finite number, a
%       standalone item, no stimulator: the decomposition's
%       stimulus_events_status), or whose variable the term registry in
%       use holds no node for: R.events_not_written, per record (or per
%       channel) with the reason;
%     - a stimulus setting outside its kind's closed table (carry-201 in a
%       migration, where it stays on the carried v1 record):
%       R.settings_not_written lists them (method, field, value);
%     - a field of a decomposed document the writer's template has no
%       column for: R.columns_not_written (the derived data_type and the
%       fixed variable among them).
%   A refusal of the writer itself (a term not registered, ...) commits
%   nothing, as every writer call: R.refusals, and runSession stops there.
%
%   R (denominators first):
%     session, epochs (the recording epochs inspected), records (read),
%     decoded, manipulations, standalone_items, methods (distinct method
%     rows), not_decoded, event_observations (epoch, index, channel,
%     variable, events, id: one per observation row), events_not_written,
%     settings_not_written,
%     columns_not_written, per_record (epoch, index, outcome, id, reason,
%     decomposition: stimulusPresentationToItem's REPORT), committed,
%     refusals, commit_id, run (ndi.v2.writer.run's report, [] when
%     nothing was planned), epochs_status ('read', or 'not measured' when
%     the database cannot list the session's epochs: nothing is decoded on
%     a guess, and R.refusals says so)
%
%   See also ndi.v2.writer.runSession, ndi.v2.writer.run,
%   ndi.migrate.internal.stimulusPresentationToItem, ndi.app.stimulus.decoder.

p = inputParser;
p.addParameter('Reader', []);
p.addParameter('CohortIdFor', []);
p.addParameter('Preview', false);
p.addParameter('Mode', 'update');
p.addParameter('Reason', '');
p.addParameter('By', '');
p.addParameter('StagedTerms', struct('label', {}, 'definition', {}));
p.addParameter('StagedBindings', struct('variable', {}));
p.parse(varargin{:});
o = p.Results;
if isempty(o.Reader) || ~isa(o.Reader, 'function_handle')
    error('ndi:v2:writer:noReader', ['Stimulus decoding reads each epoch''s stimulus records ' ...
        'with a reader: give ''Reader'', a function handle RECS = F(EPOCH).']);
end
session = char(session);
if isempty(session)
    error('ndi:v2:writer:noSession', 'Stimulus decoding is called for a session: give its id.');
end
R = emptyReport(session);
ctx = ndi.v2.writer.context(where);
epochType = 'EMPTY:0000383';
if isfield(ctx, 'epochType') && ~isempty(ctx.epochType)
    epochType = char(ctx.epochType);
end
if ~isfield(ctx, 'entitiesOf')
    R.epochs_status = 'not measured';
    R.refusals = ndi.v2.writer.refusal('stimulus decoding', 0, '', '', session, 'not measured', ...
        'The database cannot list the session''s epochs, so no stimulus is decoded.');
    return;
end
R.epochs_status = 'read';
epochs = sessionEpochs(ctx, epochType, session);
R.epochs = numel(epochs);
runArgs = {'Mode', o.Mode, 'Reason', o.Reason, 'By', o.By, 'StagedTerms', o.StagedTerms, ...
    'StagedBindings', o.StagedBindings};

% ---- decompose every record ----------------------------------------------
methodSpec = ndi.v2.writer.kindSpec('method');
manipSpec = ndi.v2.writer.kindSpec('statement', 'manipulation', 'item', 'Variable', ...
    struct('node', 'NCIT:C41210', 'name', 'Stimulus'));
itemSpec = ndi.v2.writer.kindSpec('value', 'item');
methodRows = {};
methodKeys = {};
plans = struct('epoch', {}, 'index', {}, 'manip', {}, 'methods', {}, 'methodRow', {}, ...
    'standalone', {}, 'time', {}, 'events', {});
ts = char(datetime('now', 'TimeZone', 'UTC', 'Format', 'yyyy-MM-dd''T''HH:mm:ss.SSS''Z'''));
for e = 1:numel(epochs)
    ep = epochs(e);
    recs = o.Reader(ep);
    if isempty(recs)
        continue;
    end
    if ~isstruct(recs)
        error('ndi:v2:writer:badStimulusRecord', ['The reader returned a %s for epoch %s; ' ...
            'it returns a struct array of stimulus records.'], class(recs), ep.local_identifier);
    end
    for k = 1:numel(recs)
        R.records = R.records + 1;
        [plan, why, decomposition] = decomposeRecord(recs(k), ep, k, session, ts, o);
        entry = struct('epoch', ep.id, 'index', k, 'outcome', 'not decoded', 'id', '', ...
            'reason', why, 'decomposition', decomposition);
        if ~isempty(why)
            R.not_decoded(end+1) = struct('epoch', ep.id, 'epoch_name', ep.local_identifier, ...
                'index', k, 'reason', why); %#ok<AGROW>
            R.per_record(end+1) = entry; %#ok<AGROW>
            continue;
        end
        R.events_not_written = [R.events_not_written, eventsNotPlaced(decomposition, ep, k)];
        R.settings_not_written = [R.settings_not_written, settingsNotWritten(decomposition, ep, k)];
        % the distinct methods, deduplicated across records by their row
        rowOfMethod = zeros(1, numel(plan.methods));
        for m = 1:numel(plan.methods)
            [row, dropped] = bodyRow(plan.methods{m}, methodSpec);
            R.columns_not_written = [R.columns_not_written, droppedColumns(dropped, 'method', ep, k)];
            key = ndi.v2.writer.canonicalJson(row);
            at = find(strcmp(methodKeys, key), 1);
            if isempty(at)
                methodRows{end+1} = row; %#ok<AGROW>
                methodKeys{end+1} = key; %#ok<AGROW>
                at = numel(methodRows);
            end
            rowOfMethod(m) = at;
        end
        plan.methodRow = rowOfMethod;
        plans(end+1) = plan; %#ok<AGROW>
        R.per_record(end+1) = entry; %#ok<AGROW>
        R.per_record(end).outcome = 'decoded';
        R.per_record(end).reason = '';
    end
end
R.decoded = numel(plans);
R.methods = numel(methodRows);
if isempty(plans)
    R.committed = false;
    return;
end

% ---- the methods' ids, then every row in one commit ------------------------
methodPart = part('stimulus methods', methodSpec, methodRows);
pre = ndi.v2.writer.run(where, methodPart, runArgs{:}, 'Preview', true, ...
    'Call', 'ndi.v2.writer.decodeStimuli: methods (preview)');
if ~isempty(pre.refusals)
    R.run = pre;
    R.refusals = pre.refusals;
    return;
end
methodIds = {pre.per_row.id};
manipRows = {};
itemRows = {};
manipAt = [];
itemAt = [];
for k = 1:numel(plans)
    pl = plans(k);
    oldIds = cellfun(@(b) char(ndi.document.idOf(b)), pl.methods, 'UniformOutput', false);
    if pl.standalone
        spec = itemSpec;
        [row, dropped] = bodyRow(pl.manip, itemSpec);
        R.columns_not_written = [R.columns_not_written, droppedColumns(dropped, 'item', ...
            epochs(strcmp({epochs.id}, pl.epoch)), pl.index)];
    else
        spec = manipSpec;
        [row, dropped] = bodyRow(pl.manip, manipSpec);
        R.columns_not_written = [R.columns_not_written, droppedColumns(dropped, 'manipulation', ...
            epochs(strcmp({epochs.id}, pl.epoch)), pl.index)];
        row = timed(row, pl.time, pl.epoch);
    end
    row.item_id = remap(ndi.v2.edgeIds(pl.manip, 'item_id'), oldIds, methodIds(pl.methodRow));
    if pl.standalone
        itemRows{end+1} = row; %#ok<AGROW>
        itemAt(end+1) = k; %#ok<AGROW>
    else
        manipRows{end+1} = row; %#ok<AGROW>
        manipAt(end+1) = k; %#ok<AGROW>
    end
end
% the stimulator's event observations, one per event channel of each
% presentation, after the presentations in the same commit
[eventParts, R] = eventObservations(plans, epochs, R);
parts = methodPart;
if ~isempty(manipRows)
    parts(end+1) = part('stimulus presentations', manipSpec, manipRows);
end
if ~isempty(itemRows)
    parts(end+1) = part('stimulus presentations without a subject', itemSpec, itemRows);
end
parts = [parts, eventParts];
r = ndi.v2.writer.run(where, parts, runArgs{:}, 'Preview', logical(o.Preview), ...
    'Call', 'ndi.v2.writer.decodeStimuli');
R.run = r;
R.refusals = r.refusals;
R.manipulations = numel(manipRows);
R.standalone_items = numel(itemRows);
if isfield(r, 'committed')
    R.committed = logical(r.committed);
end
if isfield(r, 'commit_id')
    R.commit_id = r.commit_id;
end
% each decoded record's document id: the rows after the methods, in order
ids = {r.per_row.id};
ids = ids(numel(methodRows) + 1:end);
order = [manipAt, itemAt];
decodedAt = find(strcmp({R.per_record.outcome}, 'decoded'));
for k = 1:min(numel(order), numel(ids))
    R.per_record(decodedAt(order(k))).id = ids{k};
end
% each event observation's id: the rows after the presentations, in order
ids = ids(numel(order) + 1:end);
for k = 1:min(numel(R.event_observations), numel(ids))
    R.event_observations(k).id = ids{k};
end
end

% ===================== the stimulator's event observations ================

function [parts, R] = eventObservations(plans, epochs, R)
% [presentation setup and events placed] (b) (Jess Haley, 2026-12-11):
% "`stimevents` become observations about the stimulator (the
% presentation's `instrument_id` device entity), one per event channel,
% holding the event times in a data body with the trial each event was
% collected for as a covariate". The shape is the one ndi.migrate.local
% (resolveStimulatorEvents) writes for a migrated presentation, so an
% imported presentation's events are what a migrated one's are:
%   observation   entity_id the stimulator, variable "display frame time"
%                 (channel 1) or "display refresh time" (channel 2), by the
%                 node the term registry in use holds for the name
%                 (ndi.migrate.internal.registryNode; did-schema
%                 binding_registry_meta.json subject_statement_bindings:
%                 observation, value kind time, entity type device), value
%                 kind `time`, its value an @data array
%                 (ndi.v2.writer.sampledData): float64, one sampled_body
%   sampled_body  one dimension of the events (om:Time 'time'), the event
%                 times; a covariate along it, 'presentation of stimulus'
%                 (OBI:0000807) `count`, the 0-based position along the
%                 presentation's dimension of the trial each event was
%                 collected for
%   the time      the presentation's: framed by the same epoch, the same
%                 reading and origin relation, and the event times as
%                 offsets from that time's start, as the onsets are
% A channel whose variable the registry holds no node for is not written
% (R.events_not_written says why); no node is made up.
parts = struct('label', {}, 'spec', {}, 'rows', {}, 'sheets', {});
names = {};
specs = {};
rows = {};
timeTerm = struct('node', 'om:Time', 'name', 'time');
trialTerm = struct('node', 'OBI:0000807', 'name', 'presentation of stimulus');
for p = 1:numel(plans)
    pl = plans(p);
    if pl.standalone || isempty(pl.events)
        continue;
    end
    ep = epochs(strcmp({epochs.id}, pl.epoch));
    stimulator = ndi.v2.edgeIds(pl.manip, 'instrument_id');
    for c = 1:numel(pl.events)
        ev = pl.events(c);
        node = ndi.migrate.internal.registryNode(ev.variable);
        why = '';
        if isempty(stimulator)
            why = 'the presentation names no stimulator to place them on';
        elseif isempty(node)
            why = sprintf(['the term registry in use holds no node for "%s", so the ' ...
                'observation''s variable is not written'], ev.variable);
        end
        if ~isempty(why)
            R.events_not_written(end+1) = struct('epoch', pl.epoch, 'index', pl.index, ...
                'channel', ev.channel, 'variable', ev.variable, 'events', numel(ev.times), ...
                'reason', why);
            continue;
        end
        at = find(strcmp(names, ev.variable), 1);
        if isempty(at)
            names{end+1} = ev.variable; %#ok<AGROW>
            specs{end+1} = ndi.v2.writer.kindSpec('statement', 'observation', 'time', ...
                'Variable', struct('node', node, 'name', ev.variable), 'Data', true); %#ok<AGROW>
            rows{end+1} = {}; %#ok<AGROW>
            at = numel(names);
        end
        s0 = 0;
        if ~isempty(pl.time.start)
            s0 = pl.time.start;
        end
        times = double(ev.times(:)) - s0;
        n = numel(times);
        row = struct();
        row.entity_id = stimulator{1};
        row.notes = sprintf(['The stimulator''s %s events (stimulus event channel %d) during ' ...
            'stimulus presentation %d of epoch %s: %d event(s), times in seconds from the ' ...
            'start of the presentation''s time, each with the trial it was collected for.'], ...
            ev.variable, ev.channel, pl.index, ep(1).local_identifier, n);
        row.at_data = ndi.v2.writer.sampledData(times, did2.build.dimension(timeTerm, n), ...
            'Covariates', did2.build.covariate(trialTerm, 0, 'Count', double(ev.trials(:)')));
        row = timed(row, pl.time, pl.epoch);
        rows{at}{end+1} = row;
        R.event_observations(end+1) = struct('epoch', pl.epoch, 'index', pl.index, ...
            'channel', ev.channel, 'variable', ev.variable, 'events', n, 'id', '');
    end
end
% the report's entries in the order the parts hold the rows
order = [];
for a = 1:numel(names)
    parts(end+1) = part(sprintf('stimulator events: %s', names{a}), specs{a}, rows{a}); %#ok<AGROW>
    order = [order, find(strcmp({R.event_observations.variable}, names{a}))]; %#ok<AGROW>
end
R.event_observations = R.event_observations(order);
end

% ===================== one record ===========================================

function [plan, why, rep] = decomposeRecord(rec, ep, k, session, ts, o)
% The record as the v1 stimulus_presentation decoder.m writes from the
% same reading, decomposed by the migration's own code.
plan = [];
rep = [];
[stimuli, order, pt, why] = v1Presentation(rec);
if ~isempty(why)
    return;
end
clocks = unique({pt.clocktype});
if ~isempty(pt) && ~isequal(clocks, {'dev_local_time'})
    why = sprintf(['the times are on the clock "%s", not the epoch''s device clock ' ...
        '(dev_local_time)'], strjoin(clocks, '", "'));
    return;
end
pid = ndi.v2.writer.mintId('stimulus presentation', sprintf('%s|%d', ep.id, k));
file = [tempname '_presentation_time.bin'];
ndi.database.fun.write_presentation_time_structure(file, pt);
cleanFile = onCleanup(@() deleteIfThere(file)); %#ok<NASGU>
stimulator = textField(rec, 'stimulator');
v1 = struct();
v1.document_class = struct('class_name', 'stimulus_presentation');
v1.depends_on = struct('name', {}, 'value', {});
if ~isempty(stimulator)
    v1.depends_on = struct('name', 'stimulus_element_id', 'value', stimulator);
end
v1.base = struct('id', pid, 'session_id', session, 'name', '', 'datestamp', ts);
v1.epochid = struct('epochid', char(ep.local_identifier));
v1.files = struct('file_list', {{'presentation_time.bin'}});
v1.stimulus_presentation = struct('presentation_order', order, 'stimuli', {stimuli});
subjects = cellField(rec, 'subjects');
args = {'PresentationTimeFile', file, 'AcquisitionSystemId', textField(rec, 'rig')};
if ~isempty(o.CohortIdFor)
    args = [args, {'CohortIdFor', o.CohortIdFor}];
end
ndi.migrate.internal.bodySessions('begin');
endRun = onCleanup(@() ndi.migrate.internal.bodySessions('end')); %#ok<NASGU>
[manip, methods, rep] = ndi.migrate.internal.stimulusPresentationToItem(v1, ...
    givenSubjects(pid, subjects), [], args{:});
if isempty(manip)
    why = rep.reason;
    if isempty(why)
        why = 'the decomposition wrote nothing';
    end
    return;
end
why = timesNotPlaced(rep);
if ~isempty(why)
    return;
end
plan = struct('epoch', ep.id, 'index', k, 'manip', manip, 'methods', {methods}, ...
    'methodRow', [], 'standalone', logical(rep.standalone), 'time', runTime(pt), ...
    'events', {rep.stimulus_events});
end

function [stimuli, order, pt, why] = v1Presentation(rec)
% decoder.m parse_stimuli, from [data, t, timeref] to the stimuli, the
% presentation order and the presentation_time structure it writes
stimuli = {};
order = [];
pt = struct('clocktype', {}, 'stimopen', {}, 'onset', {}, 'offset', {}, 'stimclose', {}, ...
    'stimevents', {});
why = '';
if ~isfield(rec, 'data') || ~isstruct(rec.data) || ~isfield(rec.data, 'stimid') ...
        || ~isfield(rec.data, 'parameters')
    why = 'the record has no data.stimid and data.parameters';
    return;
end
if ~isfield(rec, 't') || ~isstruct(rec.t) || ~isfield(rec.t, 'stimon') || ~isfield(rec.t, 'stimoff')
    why = 'the record has no t.stimon and t.stimoff';
    return;
end
params = rec.data.parameters;
if isstruct(params)
    params = num2cell(params);   % ingested metadata may be a struct array (decoder.m)
end
for k = 1:numel(params)
    stimuli{end+1} = struct('parameters', params{k}); %#ok<AGROW>
end
order = double(rec.data.stimid(:));
t = rec.t;
on = double(t.stimon(:));
off = double(t.stimoff(:));
if numel(on) ~= numel(order) || numel(off) ~= numel(order)
    why = sprintf('%d onset(s) and %d offset(s) for %d trial(s)', numel(on), numel(off), numel(order));
    return;
end
openClose = [on off];
if isfield(t, 'stimopenclose') && ~isempty(t.stimopenclose)
    openClose = double(t.stimopenclose);
    if size(openClose, 1) ~= numel(order) || size(openClose, 2) ~= 2
        why = sprintf('t.stimopenclose is %dx%d for %d trial(s)', size(openClose, 1), ...
            size(openClose, 2), numel(order));
        return;
    end
end
events = {};
if isfield(t, 'stimevents') && ~isempty(t.stimevents)
    events = t.stimevents;
    if ~iscell(events)
        events = {events};
    end
end
clocktype = textField(rec, 'clocktype');
for z = 1:numel(on)
    e = struct('clocktype', clocktype, 'stimopen', openClose(z, 1), 'onset', on(z), ...
        'offset', off(z), 'stimclose', openClose(z, 2), 'stimevents', zeros(0, 2));
    % each trial's events, clipped to its window (decoder.m)
    first = min([e.onset, e.stimopen], [], 'omitnan');
    last = max([e.offset, e.stimclose], [], 'omitnan');
    ev = zeros(0, 2);
    for c = 1:numel(events)
        x = double(events{c}(:));
        x = x(x >= first & x <= last);
        ev = [ev; x, c * ones(numel(x), 1)]; %#ok<AGROW>
    end
    [~, s] = sort(ev(:, 1));
    e.stimevents = ev(s, :);
    pt(end+1) = e; %#ok<AGROW>
end
end

function why = timesNotPlaced(rep)
% the presentation_time fields the decomposition could not write as
% statements (its timingFileDecoded, less the events, which are reported
% apart): such a record is not decoded
why = '';
if ~strcmp(rep.timing_file, 'read') || ~strcmp(rep.timing_source, 'presentation_time.bin')
    why = sprintf('its times are not placed (%s)', rep.timing_file);
elseif ~rep.timing_offsets_written_or_none
    why = 'its offsets are not placed: some are not finite numbers';
elseif ~any(strcmp(rep.setup_shutdown, {'written', ...
        'equal to the onsets and offsets: none recorded', 'none in the source'}))
    why = sprintf('its setup and shutdown times are not placed (%s)', rep.setup_shutdown);
end
end

function t = runTime(pt)
% the reading covering the whole run: the earliest setup or onset to the
% latest shutdown, offset or onset ([many onsets are data])
t = struct('start', [], 'stop', []);
x = [[pt.stimopen], [pt.onset], [pt.offset], [pt.stimclose]];
x = x(isfinite(x));
if isempty(x)
    return;
end
t.start = min(x);
t.stop = max(x);
end

function r = givenSubjects(presentationId, subjects)
% the resolver stimulusPresentationToItem asks who received the
% presentation: the reader's subjects, and no other route
r = struct();
r.subjectsForPresentation = @(id) pick(id, presentationId, subjects);
r.subjectsViaEpochScoped = @(id) {};
r.epochElementCountScoped = @(id) 0;
r.subjectsViaStimulator = @(id) {};
r.epochElementCountUnscoped = @(id) 0;
r.subjectsViaEpochSibling = @(id) {};
end

function s = pick(id, presentationId, subjects)
s = {};
if strcmp(char(id), presentationId)
    s = subjects;
end
end

% ===================== documents to writer rows ===========================

function [row, dropped] = bodyRow(b, spec)
% A flat v2 document as one writer row in the struct form
% (ndi.v2.writer.sheetsToStruct): its fields as written, its edges as
% columns named by the edge. DROPPED: the paths with a value the
% template has no column for.
if isfield(b, 'base')
    error('ndi:v2:writer:nestedBody', ['Stimulus decoding writes flat v2 documents; the ' ...
        'decomposition built a nested one (a schema that is not flat).']);
end
envelope = {'id', 'document_class', 'depends_on', 'document_creation_timestamp', 'version', ...
    'version_reason', 'version_by', 'retracted', 'session_id', 'files'};
row = struct();
dropped = {};
fn = fieldnames(b);
for k = 1:numel(fn)
    if any(strcmp(envelope, fn{k}))
        % `files`: the decomposition keeps presentation_time.bin attached
        % while its events wait for their observations; a v2 writer never
        % attaches it ([one consistency batch] D13), and every field of it
        % is accounted for: the times are covariates (or the record is not
        % decoded) and the events are the stimulator's observations
        % (R.event_observations) or in R.events_not_written
        continue;
    end
    row.(fn{k}) = b.(fn{k});
end
edges = spec.main(strcmp({spec.main.role}, 'edge'));
for k = 1:numel(edges)
    ids = ndi.v2.edgeIds(b, edges(k).edge);
    if isempty(ids)
        continue;
    end
    if edges(k).multiple
        row.(edges(k).path) = reshape(cellstr(ids), 1, []);
    else
        row.(edges(k).path) = ids{1};
    end
end
[row, more] = pruned(row, spec);
dropped = [dropped, more];
end

function [row, dropped] = pruned(row, spec)
% the row without the fields its template declares no column for: a
% field with a value is DROPPED (reported). A field that is blank where it
% stands (a parameter entry's `unit`, `source_unit` or `term` when the
% entry has none: did2.build.parameter keeps every field of the entry
% shape on every entry) is no loss and needs nothing here: the struct
% form leaves out a column the template does not declare that is blank in
% every row (ndi.v2.writer.readInput).
dropped = {};
sh = ndi.v2.writer.readInput(row, [], spec);
cols = sh(1).columns;
known = [{spec.main.path}, {'id'}];
for c = 1:numel(cols)
    if ~any(strcmp(known, cols{c}))
        dropped{end+1} = cols{c}; %#ok<AGROW>
    end
end
lists = {spec.lists.name};
for s = 2:numel(sh)
    at = find(strcmp(lists, sh(s).name), 1);
    if isempty(at)
        dropped{end+1} = sh(s).name; %#ok<AGROW>
        continue;
    end
    lk = [{'@row', '@index'}, {spec.lists(at).columns.path}];
    for c = 1:numel(sh(s).columns)
        if ~any(strcmp(lk, sh(s).columns{c}))
            dropped{end+1} = [sh(s).name '.' sh(s).columns{c}]; %#ok<AGROW>
        end
    end
end
dropped = unique(dropped, 'stable');
for k = 1:numel(dropped)
    row = removePath(row, strsplit(dropped{k}, '.'));
end
% what the writer sets itself is not a loss: the fields the template fixes
% (the variable) and the derived ones (kindSpec: data_type,
% source_data_type and external are derived)
own = {'data_type', 'source_data_type', 'external'};
if isstruct(spec.fixed) && isfield(spec.fixed, 'path')
    own = [{spec.fixed.path}, own];
end
lost = true(1, numel(dropped));
for k = 1:numel(dropped)
    for j = 1:numel(own)
        if strcmp(dropped{k}, own{j}) || strncmp(dropped{k}, [own{j} '.'], numel(own{j}) + 1)
            lost(k) = false;
        end
    end
end
dropped = dropped(lost);
end

function s = removePath(s, path)
% remove field PATH from struct (array) S, at any depth
if ~isstruct(s) || isempty(path)
    return;
end
if numel(path) == 1
    if isfield(s, path{1})
        s = rmfield(s, path{1});
    end
    return;
end
if ~isfield(s, path{1})
    return;
end
for k = 1:numel(s)
    s(k).(path{1}) = removePath(s(k).(path{1}), path(2:end));
end
end

function row = timed(row, t, epochId)
% the manipulation's one time: framed by its epoch, the trials' times as
% offsets from its start ([many onsets are data])
row.frame_id = epochId;
tr = struct('origin_relation', struct('node', 'RO:0002092', 'name', 'happens during'));
if ~isempty(t.start)
    tr.value = struct('start', struct('seconds', t.start), 'end', struct('seconds', t.stop));
    row = shifted(row, t.start);
end
row.time_reference = tr;
end

function row = shifted(row, s0)
% the four time covariates as offsets from the time's start
timeNodes = {'EMPTY:0000368', 'EMPTY:0000369', 'EMPTY:0000579', 'EMPTY:0000580'};
if ~isfield(row, 'covariates') || isempty(row.covariates)
    return;
end
c = row.covariates;
asCell = iscell(c);   % the struct form takes a list as a struct array or a cell
if ~asCell
    c = num2cell(c);
end
for k = 1:numel(c)
    e = c{k};
    v = e.variable;
    if ~isstruct(v) || ~isfield(v, 'node') || ~any(strcmp(char(v.node), timeNodes))
        continue;
    end
    for f = {'numeric', 'source_numeric'}
        if isfield(e, f{1}) && isnumeric(e.(f{1})) && ~isempty(e.(f{1}))
            e.(f{1}) = e.(f{1}) - s0;
        end
    end
    c{k} = e;
end
if asCell
    row.covariates = c;
else
    row.covariates = reshape([c{:}], size(row.covariates));
end
end

function ids = remap(old, oldIds, newIds)
% item_id: the decomposition's method ids, as the writer keys them
ids = cell(1, numel(old));
for k = 1:numel(old)
    at = find(strcmp(oldIds, old{k}), 1);
    ids{k} = newIds{at};
end
end

function p = part(label, spec, rows)
p = struct('label', label, 'spec', spec, 'rows', stack(rows), 'sheets', []);
end

function S = stack(rows)
% rows in the struct form as one struct array: a field a row lacks is []
% (blank, as the writer reads an empty cell)
names = {};
for k = 1:numel(rows)
    f = fieldnames(rows{k});
    names = [names, f(~ismember(f, names))']; %#ok<AGROW>
end
S = repmat(cell2struct(cell(numel(names), 1), names, 1), 1, numel(rows));
for k = 1:numel(rows)
    f = fieldnames(rows{k});
    for j = 1:numel(f)
        S(k).(f{j}) = rows{k}.(f{j});
    end
end
end

% ===================== the session's epochs and the report ================

function epochs = sessionEpochs(ctx, epochType, session)
epochs = struct('id', {}, 'local_identifier', {}, 'session', {});
c = ctx.entitiesOf(epochType, session);
for k = 1:numel(c)
    b = c{k};
    if isfield(b, 'retracted') && ~isempty(b.retracted) && logical(b.retracted)
        continue;
    end
    epochs(end+1) = struct('id', char(did2.document.idOf(b)), ...
        'local_identifier', char(textField(b, 'local_identifier')), 'session', session); %#ok<AGROW>
end
end

function R = emptyReport(session)
R = struct('session', session, 'epochs', 0, 'records', 0, 'decoded', 0, ...
    'manipulations', 0, 'standalone_items', 0, 'methods', 0, ...
    'not_decoded', struct('epoch', {}, 'epoch_name', {}, 'index', {}, 'reason', {}), ...
    'event_observations', struct('epoch', {}, 'index', {}, 'channel', {}, 'variable', {}, ...
        'events', {}, 'id', {}), ...
    'events_not_written', struct('epoch', {}, 'index', {}, 'channel', {}, 'variable', {}, ...
        'events', {}, 'reason', {}), ...
    'settings_not_written', struct('epoch', {}, 'index', {}, 'method', {}, 'field', {}, 'value', {}), ...
    'columns_not_written', struct('epoch', {}, 'index', {}, 'document', {}, 'column', {}), ...
    'per_record', struct('epoch', {}, 'index', {}, 'outcome', {}, 'id', {}, 'reason', {}, ...
        'decomposition', {}), ...
    'committed', false, 'refusals', ndi.v2.writer.refusal(), 'commit_id', '', 'run', [], ...
    'epochs_status', 'not read');
end

function out = eventsNotPlaced(rep, ep, k)
% the record's events the decomposition could not plan as observations
% (REPORT.stimulus_events_status 'not placed: ...')
out = struct('epoch', {}, 'index', {}, 'channel', {}, 'variable', {}, 'events', {}, 'reason', {});
if isempty(rep.stimulus_events) && strncmp(rep.stimulus_events_status, 'not placed', 10)
    out(end+1) = struct('epoch', ep.id, 'index', k, 'channel', [], 'variable', '', ...
        'events', [], 'reason', rep.stimulus_events_status);
end
end

function out = settingsNotWritten(rep, ep, k)
out = struct('epoch', {}, 'index', {}, 'method', {}, 'field', {}, 'value', {});
c = rep.carried_fields;
for j = 1:numel(c)
    out(end+1) = struct('epoch', ep.id, 'index', k, 'method', c(j).document_id, ...
        'field', c(j).field, 'value', {c(j).value}); %#ok<AGROW>
end
end

function out = droppedColumns(dropped, doc, ep, k)
out = struct('epoch', {}, 'index', {}, 'document', {}, 'column', {});
for j = 1:numel(dropped)
    out(end+1) = struct('epoch', ep.id, 'index', k, 'document', doc, 'column', dropped{j}); %#ok<AGROW>
end
end

function v = textField(s, name)
v = '';
if isstruct(s) && isfield(s, name) && ~isempty(s.(name)) && (ischar(s.(name)) || isstring(s.(name)))
    v = char(s.(name));
end
end

function c = cellField(s, name)
c = {};
if ~isstruct(s) || ~isfield(s, name) || isempty(s.(name))
    return;
end
c = cellstr(s.(name));
c = reshape(c, 1, []);
end

function deleteIfThere(f)
if isfile(f)
    delete(f);
end
end
