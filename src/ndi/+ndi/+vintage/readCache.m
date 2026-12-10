function [v, built] = readCache(S, part)
%READCACHE The session's part_of parents and group members, kept in memory for v1-style reads.
%
%   [V, BUILT] = ndi.vintage.readCache(S, 'part_of') is a struct with
%     parentsOf  containers.Map: each entity that is the child of a
%                `part_of` relation in S -> an N-by-2 cell {parent id,
%                relation id}, in the database's order
%     typeOf     containers.Map: each id that is a child or a parent of
%                such a relation -> its entity type handle ('organism',
%                'tissue', ...; 'untyped' for an entity with no type; ''
%                for a document that is not an entity or is not found)
%   An entity with no `part_of` parent is not a key of parentsOf.
%
%   [V, BUILT] = ndi.vintage.readCache(S, 'group_members') is a
%   containers.Map from each entity that is the parent of a `member_of`
%   relation in S (a group) to a struct with
%     ids    1xN cellstr, its members, in the database's order
%     types  1xN cellstr, each member's entity type handle (as typeOf)
%
%   BUILT is true when this call read the database, false when the answer
%   came from the cache.
%
%   Jess Haley, 2026-12-10 [v1 reads cache part_of parents and
%   group members] (did-schema docs/plans/did_v2_go_forward_class_audit.md):
%   a per-session, in-memory cache, rebuilt when documents are added or
%   removed, of each entity's `part_of` parent and each group's member
%   types, for NDI's v1-style reads such as ndi.vintage.organismOf. No
%   schema change.
%
%   WHERE IT LIVES. On the session (or dataset) object, in its hidden,
%   transient property vintageReadCache: one cache per opened session
%   object, gone when the object is. A newly opened session starts empty,
%   so a database rewritten outside this MATLAB (a migration writing a new
%   copy) is never answered from an old object's entries. Each part is
%   built the first time it is asked for, with one search of its relations
%   (read as edges where the database can) and one read of the endpoints'
%   types.
%
%   WHEN IT IS REBUILT. Each part records the write generation
%   (ndi.vintage.readCacheGeneration) it was built at; ndi.database/add and
%   ndi.database/remove start a new one, so after any document is added or
%   removed the next read rebuilds. An S without the property (a test's
%   fake session) is read every time, as before the cache.
%
%   ndi.vintage.readCache(S, 'clear') empties S's cache.
%
%   See also ndi.vintage.organismOf, ndi.vintage.readCacheGeneration.

arguments
    S
    part (1,:) char {mustBeMember(part, {'part_of', 'group_members', 'clear'})}
end

fields = struct('part_of', 'partOf', 'group_members', 'groupMembers', 'clear', '');
field = fields.(part);
[c, holds] = held(S);
if strcmp(part, 'clear')
    if holds
        S.vintageReadCache = [];
    end
    v = [];
    built = false;
    return;
end

gen = ndi.vintage.readCacheGeneration();
if holds
    if isstruct(c) && isfield(c, field) && isequal(c.(field).generation, gen)
        v = c.(field).value;
        built = false;
        return;
    end
end

switch part
    case 'part_of'
        v = buildPartOf(S);
    case 'group_members'
        v = buildGroupMembers(S);
end
built = true;

if holds
    c = S.vintageReadCache;
    if ~isstruct(c)
        c = struct();
    end
    c.(field) = struct('generation', gen, 'value', v);
    S.vintageReadCache = c;
end
end

% -----------------------------------------------------------------------------
function [c, holds] = held(S)
% S's cache and whether S can hold one (an ndi.session or ndi.dataset; a
% test's fake session cannot)
c = [];
holds = false;
if ~isa(S, 'handle')
    return;
end
try
    c = S.vintageReadCache;
    holds = true;
catch
end
end

function v = buildPartOf(S)
parentsOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
rows = relationRows(S, 'part_of');
for k = 1:size(rows, 1)
    child = rows{k, 1};
    if isKey(parentsOf, child)
        parentsOf(child) = [parentsOf(child); rows(k, [2 3])];
    else
        parentsOf(child) = rows(k, [2 3]);
    end
end
typeOf = typesOf(S, unique([rows(:, 1)', rows(:, 2)'], 'stable'));
v = struct('parentsOf', parentsOf, 'typeOf', typeOf);
end

function m = buildGroupMembers(S)
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
rows = relationRows(S, 'member_of');
if isempty(rows)
    return;
end
typeOf = typesOf(S, unique(rows(:, 1)', 'stable'));
for k = 1:size(rows, 1)
    g = rows{k, 2};
    child = rows{k, 1};
    if isKey(m, g)
        e = m(g);
    else
        e = struct('ids', {{}}, 'types', {{}});
    end
    e.ids{end+1} = child;
    e.types{end+1} = typeOf(child);
    m(g) = e;
end
end

function rows = relationRows(S, relation)
% every RELATION relation of S: an N-by-3 cell {child, parent, relation id}
names = {'child_id', 'child', 'parent_id', 'parent'};
q = ndi.query('', 'isa', 'directed_relation', '') & ...
    ndi.v2.vocabQuery({'directed_relation', 'relation'}, 'relation', relation);
docs = ndi.vintage.edgeDocs(S, q, names, 'directed_relation');
if ~iscell(docs)
    docs = S.database_search(q);
end
rows = cell(0, 3);
for d = 1:numel(docs)
    child = firstOf(docs{d}, {'child_id', 'child'});
    parent = firstOf(docs{d}, {'parent_id', 'parent'});
    if isempty(child) || isempty(parent)
        continue;
    end
    rows(end+1, :) = {child, parent, char(docs{d}.id())}; %#ok<AGROW>
end
end

function m = typesOf(S, ids)
m = containers.Map('KeyType', 'char', 'ValueType', 'char');
if isempty(ids)
    return;
end
docs = ndi.vintage.docsById(S, ids, 'LightPaths', {'entity.type.node', 'entity.type.name'});
for k = 1:numel(ids)
    m(ids{k}) = entityTypeOf(docs(ids{k}));
end
end

function v = firstOf(d, names)
v = '';
for n = 1:numel(names)
    t = ndi.vintage.edgeTargets(d, names{n});
    if ~isempty(t)
        v = char(t{1});
        return;
    end
end
end

function t = entityTypeOf(d)
% the entity type handle ('organism', 'tissue', ...), '' for a document that
% is not an entity or has no type
t = '';
if isempty(d)
    return;
end
p = ndi.v2.props(d);
if ~isfield(p, 'document_class') || ~strcmp(char(p.document_class.class_name), 'entity')
    return;
end
t = char(ndi.migrate.internal.etaShape.entityType(p));
if isempty(t)
    t = 'untyped';   % an entity: climbed through, never an organism
end
end
