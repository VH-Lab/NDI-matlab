function [rows, report] = clockAlignments(S, deviceIds)
%CLOCKALIGNMENTS The measured clock alignments a session's devices hold.
%
%   [ROWS, REPORT] = ndi.time.clockAlignments(S, DEVICEIDS) reads the
%   migrated `clock_alignment` documents whose two times are each the epoch
%   time of one of DEVICEIDS (cellstr, the session's rig devices, e.g.
%   ndi.file.navigator/acquisitionSystemId of its acquisition systems), and
%   returns one row per alignment, a struct array with fields
%     id          the clock_alignment's id
%     owner_a     the device whose time it maps FROM (its `input_id` time's
%                 clock_owner_id)
%     epoch_a     that time's epoch: the local_identifier ('t00001') of the
%                 epoch entity it is framed by
%     clock_a     its ndi.time.clocktype string ('dev_local_time')
%     owner_b, epoch_b, clock_b
%                 the same for the time it maps TO (its `output_id`)
%     mapping     [scale shift]: the polynomial's power-1 and power-0
%                 coefficients, in ndi.time.timemapping's order
%   REPORT counts what was read, first the denominator:
%     alignments_seen, rows, not_this_sessions_devices, unreadable_time,
%     no_epoch_name, not_linear.
%
%   did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-19 [a
%   clock fact has one home] (VH-Lab/DID-matlab#707): "A
%   synchronization-file alignment keeps its measured shift and scale in one
%   `clock_alignment` document ..., and NDI reads that document rather than
%   rebuilding it, rebuilding only when there is none." ndi.time.syncgraph
%   (buildgraphinfo, addepoch) uses a row for its two epoch nodes instead of
%   applying its rules (ndi.time.deviceAlignmentRules) to them. A shared
%   recording file alignment has no clock_alignment (the device relation
%   states it), so its rule is applied as before.
%
%   THE SHAPE READ is DID-matlab's (+migrators_j/private/jClockAlignmentBodies):
%   `input_id` / `output_id` name the two per-device epoch times epochMint
%   places on the epochs (did2.convert.epochTime: frame_id the epoch,
%   clock_owner_id the device), and `polynomial.value.coefficients` holds a
%   slope entry (power 1) and an intercept entry (power 0) ([a coefficient
%   entry names its power]); v1's mapping maps epochnode_a's time to
%   epochnode_b's, which became input and output. An alignment of another
%   degree, or whose times or epochs cannot be read, gives no row and is
%   counted.
%
%   WHY BY DEVICE. A clock_alignment states no session of its own (did-schema
%   T21), so it is found over the whole database, as the device relations are
%   (ndi.vintage.ingestedSearch), and kept when both its times are owned by
%   this session's devices; B holds 13 sessions whose rigs share their names
%   and epoch ids, but each session's devices are its own.
%
%   See also ndi.time.syncgraph, ndi.time.deviceAlignmentRules, ndi.v2.timeClock.

rows = struct('id', {}, 'owner_a', {}, 'epoch_a', {}, 'clock_a', {}, ...
    'owner_b', {}, 'epoch_b', {}, 'clock_b', {}, 'mapping', {});
report = struct('alignments_seen', 0, 'rows', 0, 'not_this_sessions_devices', 0, ...
    'unreadable_time', 0, 'no_epoch_name', 0, 'not_linear', 0);
deviceIds = cellstr(deviceIds);
deviceIds = deviceIds(~cellfun(@isempty, deviceIds));
if isempty(deviceIds) || isempty(S)
    return;
end
q = ndi.v2.isaQuery('clock_alignment');
if ndi.v2.sessionIsStated() && ismethod(S, 'database_search_with_dataset')
    found = S.database_search_with_dataset(q);
else
    found = S.database_search(q);
end
if isempty(found)
    return;
end
aligns = {};
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(found)
    p = ndi.v2.props(found{k});
    if ~any(strcmp(ndi.v2.classChain(p), 'clock_alignment'))
        continue;   % a search answers by class; keep only what it asked for
    end
    id = char(did2.document.idOf(p));
    if isKey(seen, id)
        continue;
    end
    seen(id) = true;
    aligns{end+1} = p; %#ok<AGROW>
end
report.alignments_seen = numel(aligns);
if isempty(aligns)
    return;
end
timeIds = {};
for k = 1:numel(aligns)
    timeIds = [timeIds, firstEdge(aligns{k}, 'input_id'), firstEdge(aligns{k}, 'output_id')]; %#ok<AGROW>
end
times = ndi.v2.getDocuments(S, timeIds(~cellfun(@isempty, timeIds)));
epochNames = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:numel(aligns)
    p = aligns{k};
    a = timeOf(times, firstEdge(p, 'input_id'));
    b = timeOf(times, firstEdge(p, 'output_id'));
    if ~a.ok || ~b.ok || isempty(a.onto) || isempty(b.onto)
        report.unreadable_time = report.unreadable_time + 1;
        continue;
    end
    if ~any(strcmp(deviceIds, a.owner)) || ~any(strcmp(deviceIds, b.owner))
        report.not_this_sessions_devices = report.not_this_sessions_devices + 1;
        continue;
    end
    m = linearMapping(p);
    if isempty(m)
        report.not_linear = report.not_linear + 1;
        continue;
    end
    ea = epochName(S, a.onto{1}, epochNames);
    eb = epochName(S, b.onto{1}, epochNames);
    if isempty(ea) || isempty(eb)
        report.no_epoch_name = report.no_epoch_name + 1;
        continue;
    end
    rows(end+1) = struct('id', char(did2.document.idOf(p)), ...
        'owner_a', a.owner, 'epoch_a', ea, 'clock_a', a.clock, ...
        'owner_b', b.owner, 'epoch_b', eb, 'clock_b', b.clock, 'mapping', m); %#ok<AGROW>
end
report.rows = numel(rows);
end

% =====================================================================

function id = firstEdge(p, name)
id = '';
ids = ndi.v2.edgeIds(p, name);
if ~isempty(ids)
    id = char(ids{1});
end
end

function r = timeOf(times, id)
% the time document ID's clock, frame and owner (ndi.v2.timeClock), or a
% struct with ok false
r = struct('ok', false, 'clock', '', 'onto', {{}}, 'owner', '');
if isempty(id) || ~isKey(times, id)
    return;
end
t = ndi.v2.timeClock(times(id));
if ~t.ok || isempty(t.owner) || isempty(t.clock)
    return;
end
r = struct('ok', true, 'clock', t.clock, 'onto', {t.onto}, 'owner', t.owner);
end

function m = linearMapping(p)
% [scale shift] from the polynomial's power-1 and power-0 entries; [] for
% any other shape
m = [];
% the polynomial's value cell, under whichever name the loaded schema gives
% it (`value`, or the kind's own name: ndi.v2.valueCellName)
v = ndi.v2.valueCell(p, 'polynomial', []);
if ~isstruct(v) || ~isscalar(v) || ~isfield(v, 'coefficients')
    return;
end
c = v.coefficients;
if iscell(c), c = [c{:}]; end
if ~isstruct(c) || numel(c) ~= 2 || ~isfield(c, 'power')
    return;
end
scale = []; shift = [];
for k = 1:numel(c)
    x = numberOf(c(k));
    if isempty(x) || isempty(c(k).power)
        return;
    end
    switch double(c(k).power)
        case 1
            scale = x;
        case 0
            shift = x;
    end
end
if isempty(scale) || isempty(shift)
    return;
end
m = [scale shift];
end

function x = numberOf(e)
% an entry's number: `numeric` (the flat numeric shape), else the entry's
% one value (ndi.v2.entryValue)
x = [];
if isfield(e, 'numeric') && isnumeric(e.numeric) && ~isempty(e.numeric)
    x = double(e.numeric(1));
    return;
end
v = ndi.v2.entryValue(e);
if isnumeric(v) && ~isempty(v)
    x = double(v(1));
end
end

function n = epochName(S, epochId, cache)
% the epoch entity's local_identifier ('' when it cannot be read)
if isKey(cache, epochId)
    n = cache(epochId);
    return;
end
n = '';
d = ndi.v2.getDocuments(S, {epochId});
if isKey(d, epochId)
    n = char(ndi.v2.blockOf(ndi.v2.props(d(epochId)), 'entity', 'local_identifier', ''));
end
cache(epochId) = n;
end
