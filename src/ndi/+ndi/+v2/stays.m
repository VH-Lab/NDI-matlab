function S = stays(container, ids, side, cache, readTime)
%STAYS The contained_in relations of some subjects, with when each held.
%
%   S = ndi.v2.stays(CONTAINER, IDS, SIDE, CACHE) reads the directed
%   relations that pass context (`contained_in`; the registry's `passes:
%   context` rows, ndi.v2.relationPasses) whose SIDE end ('child' or 'parent') is
%   one of the ids IDS, and resolves their time references in batches
%   (ndi.v2.timesOf, CACHE shared). S is a struct array, one entry per
%   relation:
%     id            the relation document's id
%     relation      the relation's name ('contained_in')
%     child, parent the subject that was contained, and its container
%     distributive  the relation holds of each member of a group child
%     start, end    when the stay began and ended (UTC datetimes)
%     tol, end_tol  [minus plus] seconds of the start and of the end
%     decided       true when the stay can be compared with a time: both
%                   ends are known, or it is open (below). A stay with no
%                   time, or known only as a bound on its anchor ('before
%                   the seeding'), or whose end is written but cannot be
%                   resolved, cannot be compared with anything
%     open          true when the stay has a start and no end yet: it holds
%                   from its start up to the time it is read (READTIME),
%                   which is its `end` here ([an open stay passes context],
%                   Jess Haley, 2026-12-27; did-schema
%                   did_v2_go_forward_class_audit.md). Recording its end
%                   makes it an ordinary closed stay.
%
%   S = ndi.v2.stays(CONTAINER, IDS, SIDE, CACHE, READTIME) reads an open
%   stay as holding up to READTIME (a datetime; default now, UTC).
%
%   Used by ndi.entity for context (V_eta tenet T17): a container's
%   interactions reach what it contained only while it was contained.
%
%   See also ndi.v2.overlaps, ndi.v2.timesOf.

arguments
    container
    ids
    side {mustBeText}
    cache = []
    readTime (1,1) datetime = datetime('now', 'TimeZone', 'UTC')
end

if ~isa(cache, 'containers.Map')
    cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
if isempty(readTime.TimeZone), readTime.TimeZone = 'UTC'; end
ids = unique(cellstr(ids), 'stable');
S = struct('id', {}, 'relation', {}, 'child', {}, 'parent', {}, 'distributive', {}, 'start', {}, ...
    'end', {}, 'tol', {}, 'end_tol', {}, 'decided', {}, 'open', {});
if isempty(ids), return; end
edge = [char(side) '_id'];
docs = {};
for c = 1:200:numel(ids)
    part = ids(c:min(c + 199, numel(ids)));
    q = ndi.v2.anyOf(cellfun(@(i) ndi.query('', 'depends_on', edge, i), part, 'UniformOutput', false));
    docs = [docs, reshape(container.database_search(ndi.query('', 'isa', 'directed_relation', '') & q), 1, [])]; %#ok<AGROW>
end
refs = {};
contextNames = ndi.v2.relationPasses().context;
keep = false(1, numel(docs));
for i = 1:numel(docs)
    p = ndi.v2.props(docs{i});
    keep(i) = ismember(ndi.v2.vocabHandle('relation', ndi.v2.blockOf(p, 'directed_relation', 'relation', '')), ...
        contextNames);   % by node (L1); relationPasses gives handles
    if keep(i), refs = [refs, ndi.v2.edgeIds(p, 'time_reference_id')]; end %#ok<AGROW>
end
docs = docs(keep);
times = containers.Map('KeyType', 'char', 'ValueType', 'any');
if ~isempty(refs), times = ndi.v2.timesOf(container, unique(refs), cache); end
for i = 1:numel(docs)
    p = ndi.v2.props(docs{i});
    child = ndi.v2.edgeIds(p, 'child_id');
    parent = ndi.v2.edgeIds(p, 'parent_id');
    if isempty(child) || isempty(parent), continue; end
    d = ndi.v2.blockOf(p, 'directed_relation', 'distributive', false);
    e = struct('id', did2.document.idOf(p), ...
        'relation', char(ndi.v2.vocabHandle('relation', ndi.v2.blockOf(p, 'directed_relation', 'relation', ''))), ...
        'child', child{1}, 'parent', parent{1}, ...
        'distributive', ~isempty(d) && (islogical(d) || isnumeric(d)) && logical(d(1)), ...
        'start', NaT('TimeZone', 'UTC'), 'end', NaT('TimeZone', 'UTC'), ...
        'tol', [0 0], 'end_tol', [0 0], 'decided', false, 'open', false);
    r = ndi.v2.edgeIds(p, 'time_reference_id');
    for k = 1:numel(r)
        if ~isKey(times, r{k}), continue; end
        t = times(r{k});
        if isnat(t.start) || strcmp(t.resolved_by, 'relation'), continue; end
        if isnat(t.end)
            % a start and no end yet: open, up to the read time ([an open
            % stay passes context]); an end that is written but did not
            % resolve leaves the stay undecided, as before
            if ~noEndWritten(cache, r{k}), continue; end
            e.start = t.start; e.end = readTime;
            e.tol = zeroNaN(t.tolerance); e.end_tol = [0 0];
            e.decided = true; e.open = true;
            break;
        end
        e.start = t.start; e.end = t.end;
        e.tol = zeroNaN(t.tolerance); e.end_tol = zeroNaN(t.end_tolerance);
        e.decided = true;
        break;
    end
    S(end+1) = e; %#ok<AGROW>
end
end

function tf = noEndWritten(cache, refId)
% true when the time reference REFID (read into CACHE by ndi.v2.timesOf)
% writes no end at all: no `end` cell with a reading (datetime, utc or
% seconds) and no duration
arguments
    cache
    refId {mustBeText}
end
tf = false;
if ~isKey(cache, ['doc:' refId]), return; end
d = cache(['doc:' refId]);
if isempty(d), return; end
p = ndi.v2.props(d);
k = char(p.document_class.class_name);
v = ndi.v2.blockOf(p, k, 'value', struct());   % the time model's and today's shape
if ~isstruct(v) || isempty(v), v = struct(); end
v = v(1);
en = struct();
for n = {'end', 'xEnd', 'x_end', 'end_'}     % a reserved word: a JSON reader may rename it
    if isfield(v, n{1}) && isstruct(v.(n{1})) && ~isempty(v.(n{1}))
        en = v.(n{1})(1);
        break;
    end
end
for n = {'datetime', 'utc', 'seconds'}
    if isfield(en, n{1}) && ~isempty(en.(n{1})), return; end
end
if isfield(v, 'duration') && isstruct(v.duration) && ~isempty(v.duration) ...
        && isfield(v.duration, 'seconds') && ~isempty(v.duration(1).seconds)
    return;
end
tf = true;
end

function t = zeroNaN(t)
% [minus plus] seconds, 0 where unknown
arguments
    t
end
if isempty(t), t = [0 0]; end
if isscalar(t), t = [t t]; end
t(isnan(t)) = 0;
end
