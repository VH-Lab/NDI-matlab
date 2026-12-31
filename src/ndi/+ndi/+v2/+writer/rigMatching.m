function proposal = rigMatching(S, varargin)
%RIGMATCHING Propose a session's clock_alignment rows: which rigs recorded at the same time.
%
%   PROPOSAL = ndi.v2.writer.rigMatching(S, 'Name', value, ...) reads the
%   session S (an ndi.session with a v2 database) and proposes the
%   `clock_alignment` rows its rigs' epochs give (ndi.v2.writer.rigMatchRows;
%   VH-Lab/NDI-matlab#1538). It writes nothing. Rig matching "proposes rows
%   for preview and never commits on its own" ([matched clock alignments
%   are previewed], did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-12-31): ndi.v2.writer.runSession's 'RigMatching'
%   previews PROPOSAL.parts, and a person commits them by giving the rows
%   as a clock_alignment table (a template folder's clock_alignments/, or a
%   part) on a later run.
%
%   What it reads (the same statements NDI builds its sync rules from:
%   ndi.time.deviceAlignmentRules, [clock alignment setup is statements
%   about the rigs]):
%     relations   every "temporally aligned with" (EMPTY:0000440)
%                 directed_relation between two of S's rig devices (the
%                 devices ndi.daq.rigFileFormats finds): its technique
%                 (method.term), its "minimum matching file paths"
%                 (EMPTY:0000431) and, for a synchronization file
%                 alignment, the pattern of the child rig's file kind in
%                 the "linear clock mapping text format" (EMPTY:0000555)
%     rig epochs  each of S's DAQ systems that is one of its rig devices:
%                 the system's id() is the device's id, the key epoch sync
%                 writes the epoch times under (ndi.v2.writer.epochSync;
%                 ndi.daq.system/statedDocuments gives the device the
%                 system's id, [rig v1 ids go to their assertions]), and a
%                 rig device is a device ndi.daq.rigFileFormats finds
%                 (VH-Lab/NDI-matlab#1538): its
%                 epoch table's epochs and their files
%                 (underlying_epochs.underlying), and each epoch's time on
%                 the rig's clock (a time_reference framed by the epoch
%                 entity, clock_owner_id the rig; ndi.v2.timeClock). A rig
%                 epoch with no such time, or with several on the device's
%                 local clock, gets no row (REPORT.not_proposed 'no epoch
%                 time'; counted in REPORT.epoch_times)
%
%   Options:
%     'ReadMapping'  passed to ndi.v2.writer.rigMatchRows
%     'RigEpochs', 'Relations'
%                    given instead of read from S (S may then be [])
%
%   PROPOSAL:
%     parts      the proposed rows as one clock_alignment part (label 'rig
%                matching'), or no part when nothing is proposed; write
%                them to a folder with ndi.v2.writer.writeFolder(FOLDER,
%                {struct('spec', P.spec, 'rows', P.rows, 'label', 'rig
%                matching')}) for a person to read
%     report     ndi.v2.writer.rigMatchRows's REPORT, plus rig_epochs (the
%                rig epochs read, the denominator), rigs (the DAQ systems
%                read, and the names of those whose id is no rig device of
%                S), epoch_times
%                (found, missing, several)
%     rig_epochs, relations   what was read
%
%   Example:
%     r = ndi.v2.writer.runSession(dataset, folder, 'Session', sid, ...
%             'RigMatching', @(where, session) ndi.v2.writer.rigMatching(S));
%     r.rig_matching.preview      % the planned rows; nothing is written
%
%   See also ndi.v2.writer.rigMatchRows, ndi.v2.writer.runSession.

p = inputParser;
p.addParameter('ReadMapping', []);
p.addParameter('RigEpochs', []);
p.addParameter('Relations', []);
p.parse(varargin{:});
o = p.Results;
rigs = struct('daq_systems', 0, 'no_device', {{}});
times = struct('found', 0, 'missing', 0, 'several', 0);
if isempty(o.Relations)
    [relations, rigDevices] = readRelations(S);
else
    relations = o.Relations;
    rigDevices = {};
    if ~isempty(S)
        rows = ndi.daq.rigFileFormats(S);
        if ~isempty(rows)
            rigDevices = unique({rows.device_id});
        end
    end
end
if isempty(o.RigEpochs)
    [rigEpochs, rigs, times] = readRigEpochs(S, unique([{relations.child}, {relations.parent}]), ...
        rigDevices);
else
    rigEpochs = o.RigEpochs;
end
args = {};
if ~isempty(o.ReadMapping)
    args = {'ReadMapping', o.ReadMapping};
end
if isempty(rigEpochs)
    rigEpochs = struct('device', {}, 'epoch', {}, 'time_id', {}, 'files', {});
end
[sheets, report] = ndi.v2.writer.rigMatchRows(rigEpochs, relations, args{:});
report.rig_epochs = numel(rigEpochs);
report.rigs = rigs;
report.epoch_times = times;
parts = struct('label', {}, 'spec', {}, 'rows', {}, 'sheets', {});
if ~isempty(sheets.main.cells)
    parts(1).label = 'rig matching';
    parts(1).spec = ndi.v2.writer.kindSpec('clock_alignment');
    parts(1).rows = [sheets.main, sheets.coefficients];
    parts(1).sheets = [];
end
proposal = struct('parts', parts, 'report', report, 'rig_epochs', rigEpochs, 'relations', relations);
end

% ---------------------------------------------------------------------------

function [relations, devIds] = readRelations(S)
relations = struct('id', {}, 'child', {}, 'parent', {}, 'technique', {}, 'min_matches', {}, ...
    'sync_pattern', {});
devIds = {};
rows = ndi.daq.rigFileFormats(S);
if isempty(rows)
    return;
end
devIds = unique({rows.device_id});
q = ndi.v2.isaQuery('directed_relation') & ...
    ndi.v2.fieldQuery({'directed_relation', 'relation.node'}, 'exact_string', 'EMPTY:0000440');
rels = ndi.vintage.ingestedSearch(S, q);
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for i = 1:numel(rels)
    pr = rels{i}.document_properties;
    rid = char(ndi.document.idOf(pr));
    if isKey(seen, rid)
        continue;
    end
    seen(rid) = true;
    child = ndi.v2.edgeIds(pr, 'child_id');
    parent = ndi.v2.edgeIds(pr, 'parent_id');
    if isempty(child) || isempty(parent) || ~any(strcmp(devIds, child{1})) ...
            || ~any(strcmp(devIds, parent{1}))
        continue;
    end
    [technique, n] = methodOfRelation(pr);
    relations(end+1) = struct('id', rid, 'child', char(child{1}), 'parent', char(parent{1}), ...
        'technique', technique, 'min_matches', n, 'sync_pattern', syncPattern(rows, child{1})); %#ok<AGROW>
end
end

function [rigEpochs, rigs, times] = readRigEpochs(S, devices, rigDevices)
rigEpochs = struct('device', {}, 'epoch', {}, 'time_id', {}, 'files', {});
rigs = struct('daq_systems', 0, 'no_device', {{}});
times = struct('found', 0, 'missing', 0, 'several', 0);
if isempty(devices)
    return;
end
sys = S.daqsystem_load('name', '(.*)');
if ~iscell(sys)
    sys = {sys};
end
sys = sys(~cellfun(@isempty, sys));
rigs.daq_systems = numel(sys);
for i = 1:numel(sys)
    % the rig's device is the system's id: the key epoch sync writes its
    % epoch times under (ndi.v2.writer.epochSync, readSession). A system
    % whose id is no rig device of S has no epoch times to match
    dev = char(sys{i}.id());
    if isempty(dev) || ~any(strcmp(rigDevices, dev))
        rigs.no_device{end+1} = sys{i}.name;
        continue;
    end
    if ~any(strcmp(devices, dev))
        continue;
    end
    timeOf = epochTimes(S, dev);
    et = sys{i}.epochtable();
    for k = 1:numel(et)
        files = {};
        u = et(k).underlying_epochs;
        if isstruct(u) && ~isempty(u) && isfield(u, 'underlying')
            files = cellstr(u(1).underlying);
        end
        epoch = char(et(k).epoch_id);
        t = '';
        if isKey(timeOf, epoch)
            ids = timeOf(epoch);
            if isscalar(ids)
                t = ids{1};
                times.found = times.found + 1;
            else
                times.several = times.several + 1;
            end
        else
            times.missing = times.missing + 1;
        end
        rigEpochs(end+1) = struct('device', dev, 'epoch', epoch, 'time_id', t, ...
            'files', {reshape(files, 1, [])}); %#ok<AGROW>
    end
end
end

function m = epochTimes(S, dev)
% epoch local identifier -> the ids of its times on DEV's local clock
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
q = ndi.v2.isaQuery('time_reference') & ndi.query('', 'depends_on', 'clock_owner_id', dev);
if ndi.v2.sessionIsStated() && ismethod(S, 'database_search_with_dataset')
    found = S.database_search_with_dataset(q);
else
    found = S.database_search(q);
end
frames = {};
keep = {};
for k = 1:numel(found)
    t = ndi.v2.timeClock(found{k});
    if ~t.ok || ~strcmp(t.owner, dev) || ~strcmp(t.clock, 'dev_local_time') || isempty(t.onto)
        continue;
    end
    frames{end+1} = char(t.onto{1}); %#ok<AGROW>
    keep{end+1} = char(ndi.document.idOf(ndi.v2.props(found{k}))); %#ok<AGROW>
end
if isempty(frames)
    return;
end
docs = ndi.v2.getDocuments(S, unique(frames));
for k = 1:numel(frames)
    if ~isKey(docs, frames{k})
        continue;
    end
    name = char(ndi.v2.blockOf(ndi.v2.props(docs(frames{k})), 'entity', 'local_identifier', ''));
    if isempty(name)
        continue;
    end
    ids = {};
    if isKey(m, name)
        ids = m(name);
    end
    m(name) = unique([ids, keep(k)], 'stable');
end
end

function pat = syncPattern(rows, deviceId)
% the pattern of the device's file kind in the linear clock mapping text format
pat = '';
for k = 1:numel(rows)
    if strcmp(rows(k).device_id, deviceId) && isstruct(rows(k).format) ...
            && strcmp(char(rows(k).format.node), 'EMPTY:0000555')
        pat = char(rows(k).pattern);
        return;
    end
end
end

function [technique, n] = methodOfRelation(p)
% the relation's method.term node, and its EMPTY:0000431 count (as
% ndi.time.deviceAlignmentRules reads it)
technique = '';
n = [];
m = [];
for b = {'directed_relation', 'relation'}
    m = ndi.v2.blockOf(p, b{1}, 'method', []);
    if isstruct(m) && ~isempty(m); break; end
end
if (~isstruct(m) || isempty(m)) && isfield(p, 'method')
    m = p.method;
end
if ~isstruct(m) || isempty(m)
    return;
end
if isfield(m, 'term') && isstruct(m.term) && isfield(m.term, 'node')
    technique = char(m.term.node);
end
if ~isfield(m, 'parameters') || isempty(m.parameters)
    return;
end
ps = m.parameters;
if iscell(ps); ps = [ps{:}]; end
for k = 1:numel(ps)
    e = ps(k);
    if ~isfield(e, 'variable') || ~isstruct(e.variable) || ~isfield(e.variable, 'node') ...
            || ~strcmp(char(e.variable.node), 'EMPTY:0000431')
        continue;
    end
    for f = {'count', 'numeric', 'value'}
        if isfield(e, f{1}) && isnumeric(e.(f{1})) && ~isempty(e.(f{1}))
            n = double(e.(f{1})(1));
            return;
        end
    end
    v = ndi.v2.entryValue(e);
    if isnumeric(v) && ~isempty(v)
        n = double(v(1));
        return;
    end
end
end
