function [organism, chain] = organismOf(S, ids)
%ORGANISMOF The organism a statement's subject is part of, for a v1-style read.
%
%   [ORGANISM, CHAIN] = ndi.vintage.organismOf(SESSION, IDS). IDS is a cellstr
%   of entity ids (a statement's subject: a region part, a slice, an animal).
%   ORGANISM is a containers.Map from each id to the first entity of type
%   organism reached by walking `part_of` upward from it (the id itself when
%   it is an organism); CHAIN maps each id to the ids that answer was read
%   from (the entities passed and the `part_of` relations followed), for a
%   derived row that depends on them.
%
%   Decided by Jess Haley, 2026-11-30 [v1 reads walk part_of to the
%   organism] (did-schema docs/plans/did_v2_go_forward_class_audit.md):
%   NDI's v1-style reads (ndi.vintage.elementFields, prefetchElementFields,
%   the subject documents behind getsubjects, the epoch probe map's subject
%   string) walk `part_of` upward from a statement's subject to the first
%   entity of type organism and answer with it. v1 had no region parts:
%   Dab's located statements are about a BNST part of the animal (and, after
%   the Dabrowska map, of its slice), and v1 read the animal (Dab run
%   45846030908: 400 element and probe subjects, 1,579 probe-map subject
%   strings). v2 reads (ndi.entity, the statements themselves) still see the
%   region part; nothing is written.
%
%   THE WALK STOPS at the first organism: an organism is answered as it is,
%   whatever it is part_of. An id with no `part_of` is answered unchanged
%   (an animal, a culture, a device, a v1 document), and so is one whose
%   walk reaches no organism, or reaches more than one (several `part_of`
%   parents leading to different organisms): there the walk does not
%   choose, and the read answers what the statement says.
%
%   COST. One search per level for the `part_of` relations of the ids not
%   yet answered (read as edges where the database can), and one read of
%   the types of the ids that have a parent; an id with no parent costs
%   nothing more. Answers are kept in the call's cache
%   (ndi.vintage.elementFieldsScope) while one is open.
%
%   See also ndi.vintage.elementFields, ndi.vintage.subjectDocs,
%   ndi.vintage.ingestedEpochs.

organism = containers.Map('KeyType', 'char', 'ValueType', 'char');
chain = containers.Map('KeyType', 'char', 'ValueType', 'any');
ids = unique(reshape(cellstr(ids), 1, []), 'stable');
ids = ids(~cellfun(@isempty, ids));
if isempty(ids)
    return;
end
sid = '';
scoped = ndi.vintage.elementFieldsScope('isopen');
if scoped
    sid = char(S.id());
end
ask = {};
for k = 1:numel(ids)
    if scoped
        [v, hit] = ndi.vintage.elementFieldsScope('get', ['o|' sid '|' ids{k}]);
        if hit
            organism(ids{k}) = v.organism;
            chain(ids{k}) = v.chain;
            continue;
        end
    end
    ask{end+1} = ids{k}; %#ok<AGROW>
end
if isempty(ask)
    return;
end

% the upward graph, read a level at a time
parentsOf = containers.Map('KeyType', 'char', 'ValueType', 'any');   % id -> {parent, relation} rows
typeOf = containers.Map('KeyType', 'char', 'ValueType', 'char');     % id -> entity type handle
frontier = ask;
for level = 1:16   % a guard: no real chain is this deep
    frontier = frontier(~isKey(parentsOf, frontier));
    if isempty(frontier)
        break;
    end
    found = partOfParents(S, frontier);
    withParent = {};
    reached = {};
    for k = 1:numel(frontier)
        rows = found(frontier{k});
        parentsOf(frontier{k}) = rows;
        if ~isempty(rows)
            withParent{end+1} = frontier{k}; %#ok<AGROW>
            reached = [reached, rows(:, 1)']; %#ok<AGROW>
        end
    end
    toType = unique([withParent, reached], 'stable');
    toType = toType(~isKey(typeOf, toType));
    if ~isempty(toType)
        docs = ndi.vintage.docsById(S, toType, 'LightPaths', ...
            {'entity.type.node', 'entity.type.name'});
        for k = 1:numel(toType)
            typeOf(toType{k}) = entityTypeOf(docs(toType{k}));
        end
    end
    % climb only from a parent that is an entity and not an organism
    next = {};
    for k = 1:numel(reached)
        t = typeOf(reached{k});
        if ~isempty(t) && ~strcmp(t, 'organism')
            next{end+1} = reached{k}; %#ok<AGROW>
        end
    end
    frontier = unique(next, 'stable');
end

for k = 1:numel(ask)
    [orgs, read] = climb(ask{k}, parentsOf, typeOf, {});
    orgs = unique(orgs, 'stable');
    if numel(orgs) == 1
        o = orgs{1};
    else
        o = ask{k};   % none reached, or more than one: unchanged
    end
    read = unique([{ask{k}}, read], 'stable');
    organism(ask{k}) = o;
    chain(ask{k}) = read;
    if scoped
        ndi.vintage.elementFieldsScope('put', ['o|' sid '|' ask{k}], ...
            struct('organism', o, 'chain', {read}));
    end
end
end

function [orgs, read] = climb(id, parentsOf, typeOf, visited)
% the organisms first reached from ID, and the ids read on the way
orgs = {};
read = {};
if any(strcmp(visited, id))
    return;   % a cycle: stop
end
visited{end+1} = id;
if isKey(typeOf, id) && strcmp(typeOf(id), 'organism')
    orgs = {id};
    return;
end
if ~isKey(parentsOf, id)
    return;
end
rows = parentsOf(id);
if isempty(rows)
    return;
end
if isKey(typeOf, id) && isempty(typeOf(id))
    return;   % not an entity: nothing to climb
end
for r = 1:size(rows, 1)
    read = [read, rows(r, :)]; %#ok<AGROW>
    [o, rd] = climb(rows{r, 1}, parentsOf, typeOf, visited);
    orgs = [orgs, o]; %#ok<AGROW>
    read = [read, rd]; %#ok<AGROW>
end
end

function m = partOfParents(S, ids)
% each id's `part_of` parents: an N-by-2 cell {parent, relation id}, in the
% database's order, read 200 ids to a search
m = containers.Map(ids, repmat({cell(0, 2)}, 1, numel(ids)));
names = {'child_id', 'child', 'parent_id', 'parent'};
for c = 1:200:numel(ids)
    part = ids(c:min(c + 199, numel(ids)));
    q = ndi.query('', 'isa', 'directed_relation', '') & ...
        ndi.v2.vocabQuery({'directed_relation', 'relation'}, 'relation', 'part_of') & ...
        (ndi.vintage.edgeIn('child_id', part) | ndi.vintage.edgeIn('child', part));
    docs = ndi.vintage.edgeDocs(S, q, names, 'directed_relation');
    if ~iscell(docs)
        docs = S.database_search(q);
    end
    for d = 1:numel(docs)
        child = firstOf(docs{d}, {'child_id', 'child'});
        parent = firstOf(docs{d}, {'parent_id', 'parent'});
        if isempty(child) || isempty(parent) || ~isKey(m, child)
            continue;
        end
        m(child) = [m(child); {parent, char(docs{d}.id())}];
    end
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
