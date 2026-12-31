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
%   Not written here: the probes (ndi.v2.writer.probeRows), the rig setup's
%   epoch group and the probes' wirings (ndi.v2.writer.wiringRows), and the
%   recorded channels as sampled bodies (the native ingest of
%   VH-Lab/NDI-matlab#1270).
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
%              subject_id, its document id)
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
                    mNode, mName, ['@time:' duringLabel], {}, {}};
                row{strcmp(recordingColumns(), subjCol)} = subj;
                if ~isempty(paths)
                    row{end-1} = paths;
                    row{end} = formats;
                end
                recordings(at).main.cells(end+1, :) = row;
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
            otherwise
                report.unwritten(end+1) = struct('epoch', epoch, 'what', 'probe', 'item', probe, ...
                    'reason', sprintf(['its type "%s" has no decided recording modality ' ...
                    '(did2.convert.recordingModality): migration writes nothing for such a row'], type));
        end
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
report.epochs = size(sheets.epochs.main.cells, 1);
report.times = size(sheets.times.main.cells, 1);
end

% ---------------------------------------------------------------------------

function s = emptySheets()
s.epochs.main = sheet('main', {'@row', 'local_identifier', 'session'});
s.times.main = sheet('main', timeColumns());
s.recordings = struct('valueKind', {}, 'variable', {}, 'main', {});
s.stimulations = struct('term', {}, 'main', {});
end

function c = timeColumns()
c = {'@row', 'frame', 'frame_session', 'origin_relation.name', 'origin_id', 'clock_owner_id', ...
    'value.start.seconds', 'value.end.seconds', 'value.start.datetime', 'value.start.zone', ...
    'value.end.datetime', 'value.end.zone', 'clock_tolerance.seconds'};
end

function c = recordingColumns()
c = {'@row', 'entity', 'entity_id', 'instrument', 'instrument_session', 'acquisition_system_id', ...
    'method.term.node', 'method.term.name', 'time_reference_id', '@location', '@format'};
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
