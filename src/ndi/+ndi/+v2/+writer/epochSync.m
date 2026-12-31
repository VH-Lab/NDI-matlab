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
%   Options:
%     'Source'  the ndi.session (required)
%     'By', 'Reason'   passed to the commit (By defaults to the writer's)
%     and every option of ndi.v2.writer.epochSyncRows
%
%   REPORT: committed (logical), commit_id, refusals (what runSession
%   reads); session; sync, epochSyncRows's report (the denominators first:
%   rigs, epochs, files; then held, placed, unplaced, unwritten, probes,
%   epoch_rows, wiring); left_out (the rows the database holds unchanged);
%   write (the commit's ndi.v2.batch report, [] when nothing was
%   committed).
%
%   See also ndi.v2.writer.epochSyncRows, ndi.v2.writer.runSession.

p = inputParser;
p.KeepUnmatched = true;
p.addParameter('Source', []);
p.addParameter('By', '');
p.addParameter('Reason', '');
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
    'session', char(sessionId), 'sync', [], 'left_out', 0, 'write', []);
source = readSession(S);
held = heldEpochs(where, source);
[rows, rep] = ndi.v2.writer.epochSyncRows(source, 'Held', held, rest{:});
report.sync = rep;
report.refusals = rep.refusals;
if ~isempty(rep.refusals) || isempty(fieldnames(rows))
    return;
end
rows = ndi.v2.writer.nameTimes(where, ndi.v2.writer.nameEntities(where, rows));
plan = ndi.v2.batch(where, rows, 'Preview', true);
report.refusals = plan.refusals;
if ~isempty(plan.refusals)
    return;
end
changes = plan.per_row(strcmp({plan.per_row.outcome}, 'new version'));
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
if ~isempty(o.By), args = [args, {'By', o.By}]; end
if ~isempty(o.Reason), args = [args, {'Reason', o.Reason}]; end
w = ndi.v2.batch(where, rows, args{:});
report.write = w;
report.refusals = w.refusals;
report.committed = isfield(w, 'committed') && logical(w.committed);
if isfield(w, 'commit_id')
    report.commit_id = w.commit_id;
end
end

% ---------------------------------------------------------------------------

function source = readSession(S)
% the session's rigs, as ndi.v2.writer.epochSyncRows reads them
source = struct('session', char(S.reference), 'root', char(S.getpath()), ...
    'rigs', struct('id', {}, 'name', {}, 'navigator_class', {}, 'kinds', {}, 'epochs', {}));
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
end
end

function held = heldEpochs(where, source)
% the epochs WHERE already holds (the writer finds them by their key,
% session + local identifier), and every ingested epoch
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
if isempty(cells)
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
        at = strcmp(it.rows.columns, '@row');
        gone = ismember(it.rows.cells(:, at), drop);
        it.rows.cells = it.rows.cells(~gone, :);
        for s = 1:numel(it.sheets)
            sa = strcmp(it.sheets(s).columns, '@row');
            if any(sa)
                it.sheets(s).cells = it.sheets(s).cells(~ismember(it.sheets(s).cells(:, sa), drop), :);
            end
        end
        items{m} = it;
        keep(m) = ~isempty(it.rows.cells);
    end
    items = items(keep);
    if isempty(items)
        rows = rmfield(rows, f{1});
    else
        rows.(f{1}) = items;
    end
end
end

function c = namedArgs(s)
c = {};
for f = reshape(fieldnames(s), 1, [])
    c = [c, {f{1}, s.(f{1})}]; %#ok<AGROW>
end
end
