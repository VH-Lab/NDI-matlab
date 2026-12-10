function out = bodySessions(action, varargin)
%BODYSESSIONS The migration's transient map from a v2 document id to its session.
%
%   Where membership is stated (ndi.v2.sessionIsStated: a flat schema whose
%   root declares no session_id field or edge; did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [session membership is stated, not stored]) a v2 body carries
%   no session id: did2.convert.v1_to_v2 drops it and did2.build ignores
%   'SessionId'. NDI's second pass still groups bodies by session (an
%   epoch's elements, a presentation's stimulator, one strain per session,
%   ...). The migration knows each body's session from where it came from,
%   so it keeps that here, for the length of one ndi.migrate.local run, and
%   ndi.migrate.internal.sessionOf reads it. Nothing here is written into
%   any document; the stored membership is the database's session index.
%
%   ndi.migrate.internal.bodySessions('begin') starts a run (nested calls
%   count; the map is cleared at the outermost 'end'). 'end' ends it.
%
%   bodySessions('record', DOCS, SID) records SID for each of DOCS (an id,
%   a cellstr of ids, a body struct, an ndi.document, a did2.document, or a
%   cell of these). An empty SID records nothing. A later record replaces an
%   earlier one, as withSessionId overwrites base.session_id where the id is
%   stored.
%
%   bodySessions('recordSources', V1BODIES, SOURCEOUTPUTS) records, for each
%   row of did2.convert.v1_to_v2's result.source_outputs, the v1 source
%   body's base.session_id (V1BODIES{row.input_index}) for the row's v1 id
%   and every id it became (row.output_ids).
%
%   bodySessions('recordBatchPass', BATCHPASSOUTPUTS) records, for each row
%   of a DID batch pass's result.batch_pass_outputs ({id, output_ids}), the
%   session already recorded for the source's v1 id on every id it became.
%
%   bodySessions('sweep', MIGRATED) fills in, for the bodies of MIGRATED (a
%   cell) not yet recorded: (1) the session a body still names
%   (ndi.v2.sessionIdOf: a carried v1 document's base.session_id; a session
%   or dataset entity names itself); then, repeated until nothing changes,
%   the stated links the session index follows, each only when it gives ONE
%   session: (2) a relation takes its ends' session when every end is
%   recorded with the same one (an epoch's `included_in` relation; [a
%   relation's sessions]), and the child end of an `included_in` relation
%   takes its parent's session (an epoch the batch passes minted; via
%   `included_in` of did2.database.deriveSessionMembership); (3) a data body
%   follows its owner (`owner_id`; [a body owned by a value follows the
%   value]); (4) an assertion follows its entity (`entity_id`; via `entity`).
%   OUT is the number of bodies recorded by the sweep.
%
%   bodySessions('get', ID) returns the recorded session of ID, or ''.
%   bodySessions('active') is true inside a run. bodySessions('stated') is
%   ndi.v2.sessionIsStated(), read once per run. bodySessions('snapshot')
%   returns a copy of the map (containers.Map, id -> session id).
%
%   OUTSIDE A RUN, OR WHERE MEMBERSHIP IS NOT STATED, NOTHING IS RECORDED and
%   'get' returns '': on a schema that stores the session id (did-schema
%   `main`) every reader reads it from the body, exactly as before.
%
%   See also ndi.migrate.internal.sessionOf, ndi.migrate.local,
%   ndi.v2.sessionIsStated, ndi.v2.sessionMembers.

persistent map depth stated
if isempty(depth)
    depth = 0;
end
out = [];
switch action
    case 'begin'
        if depth == 0
            map = containers.Map('KeyType', 'char', 'ValueType', 'char');
            stated = ndi.v2.sessionIsStated();
        end
        depth = depth + 1;
    case 'end'
        depth = max(depth - 1, 0);
        if depth == 0
            map = [];
            stated = [];
        end
    case 'active'
        out = depth > 0;
    case 'stated'
        if depth > 0 && ~isempty(stated)
            out = stated;
        else
            out = ndi.v2.sessionIsStated();
        end
    case 'get'
        out = '';
        if depth > 0 && stated && ~isempty(varargin) && isKey(map, char(varargin{1}))
            out = map(char(varargin{1}));
        end
    case 'snapshot'
        out = containers.Map('KeyType', 'char', 'ValueType', 'char');
        if depth > 0 && ~isempty(map) && map.Count > 0
            out = containers.Map(keys(map), values(map));
        end
    case 'record'
        if ~(depth > 0 && stated)
            return;
        end
        sid = varargin{2};
        if isempty(sid)
            return;
        end
        sid = char(sid);
        ids = idsOf(varargin{1});
        for k = 1:numel(ids)
            if ~isempty(ids{k})
                map(ids{k}) = sid;
            end
        end
    case 'recordSources'
        if ~(depth > 0 && stated)
            return;
        end
        v1Bodies = varargin{1};
        rows = varargin{2};
        if ~isstruct(rows)
            return;
        end
        for k = 1:numel(rows)
            r = rows(k);
            if ~isfield(r, 'input_index') || isempty(r.input_index) ...
                    || r.input_index < 1 || r.input_index > numel(v1Bodies)
                continue;
            end
            try
                sid = char(ndi.v2.sessionIdOf(v1Bodies{r.input_index}));
            catch
                sid = '';
            end
            if isempty(sid)
                continue;
            end
            ids = {};
            if isfield(r, 'id'), ids = {char(r.id)}; end
            if isfield(r, 'output_ids')
                o = r.output_ids;
                if ischar(o), o = {o}; end
                ids = [ids, reshape(cellstr(o), 1, [])]; %#ok<AGROW>
            end
            for j = 1:numel(ids)
                if ~isempty(ids{j})
                    map(ids{j}) = sid;
                end
            end
        end
    case 'recordBatchPass'
        if ~(depth > 0 && stated)
            return;
        end
        rows = varargin{1};
        if ~isstruct(rows) || ~isfield(rows, 'id') || ~isfield(rows, 'output_ids')
            return;
        end
        for k = 1:numel(rows)
            src = char(rows(k).id);
            if isempty(src) || ~isKey(map, src)
                continue;
            end
            sid = map(src);
            o = rows(k).output_ids;
            if ischar(o), o = {o}; end
            o = cellstr(o);
            for j = 1:numel(o)
                if ~isempty(o{j}) && ~isKey(map, o{j})
                    map(o{j}) = sid;
                end
            end
        end
    case 'sweep'
        out = 0;
        if ~(depth > 0 && stated)
            return;
        end
        out = sweep(map, varargin{1});
    otherwise
        error('ndi:migrate:internal:bodySessions:action', 'Unknown action ''%s''.', action);
end
end

% -----------------------------------------------------------------------------
function n = sweep(map, migrated)
% the unrecorded bodies' sessions: named, then by stated links (see help)
n = 0;
if ~iscell(migrated)
    return;
end
pend = struct('id', {}, 'rel', {}, 'ends', {}, 'child', {}, 'parent', {}, ...
    'owner', {}, 'entity', {});
for k = 1:numel(migrated)
    try
        p = ndi.v2.props(migrated{k});
    catch
        continue;
    end
    id = char(did2.document.idOf(p));
    if isempty(id) || isKey(map, id)
        continue;
    end
    sid = char(ndi.v2.sessionIdOf(p));
    if ~isempty(sid)
        map(id) = sid;
        n = n + 1;
        continue;
    end
    e = struct('id', id, 'rel', false, 'ends', {{}}, 'child', '', 'parent', '', ...
        'owner', firstEdge(p, 'owner_id'), 'entity', '');
    chain = ndi.v2.classChain(p);
    if any(strcmp(chain, 'relation')) || any(strcmp(chain, 'directed_relation')) ...
            || any(strcmp(chain, 'undirected_relation'))
        e.rel = true;
        e.child = firstEdge(p, 'child_id');
        e.parent = firstEdge(p, 'parent_id');
        ends = [ndi.v2.edgeIds(p, 'child_id'), ndi.v2.edgeIds(p, 'parent_id')];
        for r = ndi.v2.relataEdges()
            ends = [ends, ndi.v2.edgeIds(p, r{1})]; %#ok<AGROW>
        end
        e.ends = ends;
        if ~isIncludedIn(p)
            e.child = '';
            e.parent = '';
        end
    elseif any(strcmp(chain, 'assertion'))
        e.entity = firstEdge(p, 'entity_id');
    end
    pend(end+1) = e; %#ok<AGROW>
end
changed = true;
while changed && ~isempty(pend)
    changed = false;
    done = false(1, numel(pend));
    for k = 1:numel(pend)
        e = pend(k);
        sid = '';
        if isKey(map, e.id)
            done(k) = true;   % placed meanwhile (an included_in child)
        elseif ~isempty(e.owner) && isKey(map, e.owner)
            sid = map(e.owner);
        elseif ~isempty(e.entity) && isKey(map, e.entity)
            sid = map(e.entity);
        elseif e.rel && ~isempty(e.ends)
            known = e.ends(cellfun(@(x) isKey(map, x), e.ends));
            if numel(known) == numel(e.ends)
                s = unique(cellfun(@(x) map(x), known, 'UniformOutput', false));
                if isscalar(s)
                    sid = s{1};
                end
            end
        end
        if ~isempty(sid)
            map(e.id) = sid;
            done(k) = true;
            n = n + 1;
            changed = true;
        end
        % the child end of an `included_in` relation: its parent's session
        if ~isempty(e.child) && ~isempty(e.parent) && isKey(map, e.parent) ...
                && ~isKey(map, e.child)
            map(e.child) = map(e.parent);
            n = n + 1;
            changed = true;
        end
    end
    pend = pend(~done);
end
end

function v = firstEdge(p, name)
ids = ndi.v2.edgeIds(p, name);
v = '';
if ~isempty(ids)
    v = char(ids{1});
end
end

function tf = isIncludedIn(p)
% is P an `included_in` relation (compared by node first: ndi.v2.vocabIs)
tf = false;
try
    t = ndi.v2.blockOf(p, 'directed_relation', 'relation', '');
    tf = ~isempty(t) && ndi.v2.vocabIs('relation', t, 'included_in');
catch
end
end

function ids = idsOf(x)
% the ids of X: an id, a cellstr, a body, a document, or a cell of these
if ischar(x) || isstring(x)
    ids = cellstr(x);
    return;
end
if iscell(x)
    ids = {};
    for k = 1:numel(x)
        ids = [ids, idsOf(x{k})]; %#ok<AGROW>
    end
    return;
end
try
    ids = {char(did2.document.idOf(ndi.v2.props(x)))};
catch
    ids = {};
end
end
