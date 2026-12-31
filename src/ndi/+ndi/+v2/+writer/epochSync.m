function report = epochSync(where, sessionId, varargin)
%EPOCHSYNC Write a v2 session's new epochs as the v2 writer writes them, with no preview to confirm.
%
%   REPORT = ndi.v2.writer.epochSync(WHERE, SESSIONID, 'Source', S, ...)
%   is epoch sync, the v2 epoch writer of [ingest writes v2 directly]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-11-17; VH-Lab/NDI-matlab#1270): it reads the rigs of the ndi.session
%   S (its daq systems, their epoch tables on disk and the file kinds each
%   rig states, ndi.daq.rigFileFormats), and writes, in ONE commit into WHERE
%   (what ndi.v2.batch takes; S itself by default), the final v2 shapes of
%   every epoch the database does not hold yet: each probe its probe maps
%   name, the epoch, its times and its recording observations, and the
%   probes' wirings with their rig setup's epoch group
%   (ndi.v2.writer.epochSyncRows, which builds the rows with NDI's makers:
%   [the makers are row builders], Jess Haley, 2026-12-31). No v1 document
%   is written.
%
%   [epoch sync commits without a preview] (Jess Haley, 2026-12-27): "epoch
%   sync commits new epochs without a person reviewing a preview, as long as
%   it reports everything it could not place (a file no pattern matches, a
%   format with no reader) and writes none of those." REPORT lists them
%   (`unplaced`, `unwritten`), the files inspected first.
%
%   It is the 'EpochSync' hook of ndi.v2.writer.runSession:
%     sync = @(w, sid) ndi.v2.writer.epochSync(w, sid, 'Source', S);
%     r = ndi.v2.writer.runSession(S, parts, 'Session', sid, 'EpochSync', sync);
%   and runs as well alone, at recording time, after new epochs land on disk:
%   an epoch the database already holds is skipped ([epochs from a table],
%   Jess Haley, 2026-12-27: "Epochs already in the database (ingested or
%   migrated) are never re-synced"), and an ingested epoch is too.
%
%   THE COMMIT. The rows are named (ndi.v2.writer.nameEntities, then
%   ndi.v2.writer.nameTimes), planned once against WHERE, and the rows the
%   database already holds unchanged are left out (a probe, a rig setup's
%   group or a wiring an earlier epoch wrote: a later epoch of the same
%   setup adds only its own `member of`). The rest is committed with Mode
%   'create', in one transaction. A row that would change a stored document
%   is refused, and nothing is committed: the sync writes new documents only
%   (Builder's choice).
%
%   THE NATIVE INGEST ('Ingest', true; VH-Lab/NDI-matlab#1270). [ingest
%   writes v2 directly] (Jess Haley, 2026-11-17) and [ingest writes no v1
%   ingested document] (2026-11-01): each epoch not ingested yet is read
%   with its rig's reader and compressed as NDI's ingest compresses it
%   (ndi.v2.ingest.epochData), and its channel groups are written as
%   sampled bodies of its recording observations and of the observations
%   that own its other channel groups and its event channels
%   (ndi.v2.writer.epochRows). An epoch the database holds but has not
%   ingested is planned again: its stored rows are left out unchanged, and
%   its recording observations take the bodies (a new version whose only
%   change is @data; nothing else may change). The commit is Mode 'update',
%   with Reason (default: the native v2 ingest). An epoch the reader cannot
%   read, or whose rig is not an ndi.daq.reader.mfdaq, is synced without its
%   data and listed in REPORT.not_ingested. The temporary files are deleted
%   when the call ends.
%
%   METADATA READERS. A rig to ingest that has metadata readers
%   (ndi.daq.metadatareader, e.g. a stimulus-parameter file) and an epoch
%   not ingested yet is REFUSED, one refusal per rig (code 'metadata not
%   ingested'), and nothing is written. v1 ingests those files with the
%   epoch (daqmetadatareader_epochdata_ingested), and their v2 shape in a
%   native ingest is not decided: the decided home of a migrated one, an
%   opaque_body of the epoch's stimulus-presentation manipulation
%   ([ingested stimulus file is a body of the presentation], Jess Haley,
%   2026-10-26), does not exist when the epoch is ingested. Refusing keeps
%   the file from being dropped in silence (VH-Lab/NDI-matlab#1270).
%
%   Options:
%     'Source'  the ndi.session (required)
%     'Ingest'  default false: also ingest every epoch's data natively
%     'IngestRigs'  cellstr of rig (daq system) names to ingest; default
%               {} is every rig
%     'By', 'Reason'   passed to the commit (By defaults to the writer's)
%     and every option of ndi.v2.writer.epochSyncRows
%
%   REPORT: committed (logical), commit_id, refusals (what runSession
%   reads); session; sync, epochSyncRows's report (the denominators first:
%   rigs, epochs, files; then held, placed, unplaced, unwritten, probes,
%   epoch_rows, wiring); left_out (the rows the database holds unchanged);
%   write (the commit's ndi.v2.batch report, [] when nothing was
%   committed); with Ingest, ingest (one entry per epoch read: rig, epoch,
%   and ndi.v2.ingest.epochData's report, the channels read first) and
%   not_ingested (rig, epoch, reason).
%
%   See also ndi.v2.writer.epochSyncRows, ndi.v2.writer.runSession.

p = inputParser;
p.KeepUnmatched = true;
p.addParameter('Source', []);
p.addParameter('By', '');
p.addParameter('Reason', '');
p.addParameter('Ingest', false);
p.addParameter('IngestRigs', {});
p.parse(varargin{:});
o = p.Results;
S = o.Source;
if isempty(S) || ~isa(S, 'ndi.session')
    error('ndi:v2:writer:epochSyncSource', 'epochSync needs ''Source'', the ndi.session whose rigs it reads.');
end
if isempty(where)
    where = S;
end
rest = namedArgs(p.Unmatched);
report = struct('committed', false, 'commit_id', '', 'refusals', ndi.v2.writer.refusal(), ...
    'session', char(sessionId), 'sync', [], 'left_out', 0, 'write', [], ...
    'ingest', struct('rig', {}, 'epoch', {}, 'report', {}), ...
    'not_ingested', struct('rig', {}, 'epoch', {}, 'reason', {}));
ingest = logical(o.Ingest);
[source, systems] = readSession(S);
held = heldEpochs(where, source, ingest);
temps = {};
if ingest
    % an epoch whose rig has metadata readers is not ingested without its
    % metadata: refused, and nothing is written (metadataRefusals)
    report.refusals = metadataRefusals(source, systems, held, cellstr(o.IngestRigs));
    if ~isempty(report.refusals)
        return;
    end
    [source, report, temps] = ingestData(source, systems, held, cellstr(o.IngestRigs), report);
end
cleanTemps = onCleanup(@() deleteFiles(temps)); %#ok<NASGU>
[rows, rep] = ndi.v2.writer.epochSyncRows(source, 'Held', held, rest{:});
report.sync = rep;
report.refusals = rep.refusals;
if ~isempty(rep.refusals) || isempty(fieldnames(rows))
    return;
end
rows = ndi.v2.writer.nameTimes(where, ndi.v2.writer.nameEntities(where, rows));
reason = o.Reason;
previewArgs = {};
if ingest
    if isempty(reason)
        reason = 'the native v2 ingest of the epoch''s recorded data (VH-Lab/NDI-matlab#1270)';
    end
    previewArgs = {'Reason', reason};   % a recording taking its bodies is a new version
end
plan = ndi.v2.batch(where, rows, 'Preview', true, previewArgs{:});
report.refusals = plan.refusals;
if ~isempty(plan.refusals)
    return;
end
changes = plan.per_row(strcmp({plan.per_row.outcome}, 'new version'));
if ingest
    % a stored epoch's recording takes its bodies: a new version whose only
    % change is @data writes the bodies and leaves the statement as it is
    onlyData = arrayfun(@(c) ~isempty(c.changed) && all(strcmp({c.changed.path}, '@data')), changes);
    changes = changes(~onlyData);
end
for k = 1:numel(changes)
    report.refusals(end+1) = ndi.v2.writer.refusal(changes(k).part, changes(k).row, 'main', '', ...
        changes(k).id, 'changes stored', sprintf(['Row %s of %s would write a new version of the ' ...
        'stored document %s: epoch sync writes new documents only, and commits nothing.'], ...
        changes(k).label, changes(k).part, changes(k).id));
end
if ~isempty(report.refusals)
    return;
end
same = plan.per_row(strcmp({plan.per_row.outcome}, 'unchanged'));
report.left_out = numel(same);
rows = leaveOut(rows, same);
if isempty(fieldnames(rows))
    return;
end
args = {'Mode', 'create'};
if ingest
    args = {'Mode', 'update'};
end
if ~isempty(o.By), args = [args, {'By', o.By}]; end
if ~isempty(reason), args = [args, {'Reason', reason}]; end
w = ndi.v2.batch(where, rows, args{:});
report.write = w;
report.refusals = w.refusals;
report.committed = isfield(w, 'committed') && logical(w.committed);
if isfield(w, 'commit_id')
    report.commit_id = w.commit_id;
end
end

% ---------------------------------------------------------------------------

function [source, systems] = readSession(S)
% the session's rigs, as ndi.v2.writer.epochSyncRows reads them; SYSTEMS
% their daq systems, in order
source = struct('session', char(S.reference), 'root', char(S.getpath()), ...
    'rigs', struct('id', {}, 'name', {}, 'navigator_class', {}, 'kinds', {}, 'epochs', {}));
systems = {};
devs = S.daqsystem_load('name', '(.*)');
if isempty(devs)
    return;
end
if ~iscell(devs)
    devs = {devs};
end
kinds = ndi.daq.rigFileFormats(S);
for g = 1:numel(devs)
    dev = devs{g};
    id = char(dev.id());
    mine = kinds(strcmp({kinds.device_id}, id));
    rk = struct('pattern', {mine.pattern}, 'format', {mine.format});
    et = dev.epochtable();
    epochs = struct('epoch', {}, 'files', {}, 'clocks', {}, 'probemap', {}, 'ingested', {});
    for i = 1:numel(et)
        files = et(i).underlying_epochs(1).underlying;
        if ischar(files), files = {files}; end
        ingested = ndi.file.navigator.isingested(files);
        clocks = struct('clock', {}, 't0', {}, 't1', {});
        for c = 1:numel(et(i).epoch_clock)
            t = et(i).t0_t1{c};
            clocks(end+1) = struct('clock', char(et(i).epoch_clock{c}.type), ...
                't0', t(1), 't1', t(end)); %#ok<AGROW>
        end
        pm = struct('name', {}, 'reference', {}, 'type', {}, 'devicestring', {}, 'subjectstring', {});
        for k = 1:numel(et(i).epochprobemap)
            m = et(i).epochprobemap(k);
            pm(end+1) = struct('name', char(m.name), 'reference', m.reference, 'type', char(m.type), ...
                'devicestring', char(m.devicestring), 'subjectstring', char(m.subjectstring)); %#ok<AGROW>
        end
        epochs(end+1) = struct('epoch', char(et(i).epoch_id), 'files', {cellstr(files)}, ...
            'clocks', clocks, 'probemap', pm, 'ingested', ingested); %#ok<AGROW>
    end
    source.rigs(end+1) = struct('id', id, 'name', char(dev.name), ...
        'navigator_class', class(dev.filenavigator), 'kinds', rk, 'epochs', epochs);
    systems{end+1} = dev; %#ok<AGROW>
end
end

function held = heldEpochs(where, source, ingest)
% the epochs WHERE already holds (the writer finds them by their key,
% session + local identifier), and every ingested epoch. With INGEST only
% the ingested ones: a held epoch that is not ingested is planned again, to
% take its data
held = {};
cells = cell(0, 3);
for g = 1:numel(source.rigs)
    for e = 1:numel(source.rigs(g).epochs)
        x = source.rigs(g).epochs(e);
        if x.ingested
            held{end+1} = x.epoch; %#ok<AGROW>
        else
            cells(end+1, :) = {sprintf('e%d', size(cells, 1) + 1), x.epoch, source.session}; %#ok<AGROW>
        end
    end
end
if isempty(cells) || ingest
    return;
end
main = struct('name', 'main', 'columns', {{'@row', 'local_identifier', 'session'}}, 'cells', {cells});
r = ndi.v2.batch(where, struct('entities', {{struct('spec', ...
    ndi.v2.writer.kindSpec('entity', 'recording epoch'), 'rows', main, 'sheets', [])}}), 'Preview', true);
for k = 1:numel(r.per_row)
    if ~strcmp(r.per_row(k).outcome, 'create') && ~strcmp(r.per_row(k).outcome, 'refused')
        held{end+1} = cells{r.per_row(k).row, 2}; %#ok<AGROW>
    end
end
end

function rows = leaveOut(rows, same)
% ROWS without the rows SAME (per_row entries: part, label) names: a main
% row and its list-sheet rows (by `@row` label)
for f = reshape(fieldnames(rows), 1, [])
    items = rows.(f{1});
    keep = true(1, numel(items));
    for m = 1:numel(items)
        label = f{1};
        if numel(items) > 1
            label = sprintf('%s{%d}', f{1}, m);
        end
        drop = {same(strcmp({same.part}, label)).label};
        if isempty(drop)
            continue;
        end
        it = items{m};
        % every sheet of the item: its main sheet and the lists its rows
        % fill (a statement's conditions)
        rs = it.rows;
        for s = 1:numel(rs)
            at = strcmp(rs(s).columns, '@row');
            if any(at)
                rs(s).cells = rs(s).cells(~ismember(rs(s).cells(:, at), drop), :);
            end
        end
        it.rows = rs;
        for s = 1:numel(it.sheets)
            sa = strcmp(it.sheets(s).columns, '@row');
            if any(sa)
                it.sheets(s).cells = it.sheets(s).cells(~ismember(it.sheets(s).cells(:, sa), drop), :);
            end
        end
        items{m} = it;
        mainSheet = rs(strcmp({rs.name}, 'main'));
        if isempty(mainSheet)
            mainSheet = rs(1);
        end
        keep(m) = ~isempty(mainSheet(1).cells);
    end
    items = items(keep);
    if isempty(items)
        rows = rmfield(rows, f{1});
    else
        rows.(f{1}) = items;
    end
end
end

function [source, report, temps] = ingestData(source, systems, held, rigs, report)
% each epoch to sync, read and compressed for the native v2 ingest
% (ndi.v2.ingest.epochData): its D on the epoch's `ingest`
temps = {};
for g = 1:numel(source.rigs)
    rig = source.rigs(g);
    [rig.epochs.ingest] = deal([]);   % (no epochs: the field is added to none)
    if ~isempty(rigs) && ~any(strcmp(rigs, rig.name))
        source.rigs(g) = rig;   % the same fields; its epochs now carry `ingest`
        continue;
    end
    dev = systems{g};
    for e = 1:numel(rig.epochs)
        x = rig.epochs(e);
        if any(strcmp(held, x.epoch))
            continue;
        end
        [D, r] = ndi.v2.ingest.epochData(dev.daqreader, x.files);
        temps = [temps, reshape(D.files, 1, [])]; %#ok<AGROW>
        report.ingest(end+1) = struct('rig', rig.name, 'epoch', x.epoch, 'report', r);
        if ~isempty(D.why)
            report.not_ingested(end+1) = struct('rig', rig.name, 'epoch', x.epoch, 'reason', D.why);
            continue;
        end
        rig.epochs(e).ingest = D;
    end
    source.rigs(g) = rig;   % the same fields; its epochs now carry `ingest`
end
end

function refusals = metadataRefusals(source, systems, held, rigs)
% one refusal per rig to ingest that has metadata readers and an epoch not
% ingested yet. v1 ingests each metadata reader's file of every epoch as a
% daqmetadatareader_epochdata_ingested document (ndi.daq.fun.
% ingestEpochDocuments). Its v2 home is decided only for migrated data: an
% opaque_body of the epoch's stimulus-presentation manipulation ([ingested
% stimulus file is a body of the presentation], Jess Haley, 2026-10-26;
% ndi.migrate.internal.ingestedStimulusBodies), which a native ingest does
% not have (the presentation is decoded later, ndi.v2.writer.decodeStimuli).
% The native ingest does not drop the file: it refuses the rig, and writes
% nothing (VH-Lab/NDI-matlab#1270)
refusals = ndi.v2.writer.refusal();
for g = 1:numel(source.rigs)
    rig = source.rigs(g);
    if ~isempty(rigs) && ~any(strcmp(rigs, rig.name))
        continue;
    end
    readers = {};
    if isprop(systems{g}, 'daqmetadatareader')
        readers = systems{g}.daqmetadatareader;
    end
    if isempty(readers)
        continue;
    end
    pending = {};
    for e = 1:numel(rig.epochs)
        if ~any(strcmp(held, rig.epochs(e).epoch))
            pending{end+1} = rig.epochs(e).epoch; %#ok<AGROW>
        end
    end
    if isempty(pending)
        continue;
    end
    classes = strjoin(cellfun(@class, readers, 'UniformOutput', false), ', ');
    refusals(end+1) = ndi.v2.writer.refusal('native ingest', g, '', '', rig.name, ...
        'metadata not ingested', sprintf(['Rig %s has %d metadata reader(s) (%s), whose files ' ...
        'NDI''s v1 ingest stores with each epoch (daqmetadatareader_epochdata_ingested). Their ' ...
        'v2 shape in a native ingest is not decided: the decided home of a migrated one, an ' ...
        'opaque_body of the epoch''s stimulus-presentation manipulation, does not exist when ' ...
        'the epoch is ingested. The native ingest of its %d epoch(s) not ingested yet (first: %s) ' ...
        'is refused, and nothing is written (VH-Lab/NDI-matlab#1270).'], rig.name, numel(readers), ...
        classes, numel(pending), pending{1})); %#ok<AGROW>
end
end

function deleteFiles(files)
% the temporary files an ingest wrote: the commit moves the ones it writes
for k = 1:numel(files)
    if ischar(files{k}) && isfile(files{k})
        delete(files{k});
    end
end
end

function c = namedArgs(s)
c = {};
for f = reshape(fieldnames(s), 1, [])
    c = [c, {f{1}, s.(f{1})}]; %#ok<AGROW>
end
end
