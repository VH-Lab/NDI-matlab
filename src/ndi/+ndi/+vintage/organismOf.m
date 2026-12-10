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
%   COST. The `part_of` parents and the types of their endpoints are read
%   from the session's v1-read cache (ndi.vintage.readCache 'part_of'):
%   one search of the session's `part_of` relations and one read of their
%   endpoints' types the first time, nothing after, until a document is
%   added or removed (Jess Haley, 2026-12-10 [v1 reads cache
%   part_of parents and group members], did-schema
%   docs/plans/did_v2_go_forward_class_audit.md). The walk itself is in
%   memory. Before the cache it searched once per level for the parents of
%   the ids asked.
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
c = ndi.vintage.readCache(S, 'part_of');
parentsOf = c.parentsOf;
typeOf = c.typeOf;
for k = 1:numel(ids)
    [orgs, read] = climb(ids{k}, parentsOf, typeOf, {});
    orgs = unique(orgs, 'stable');
    if numel(orgs) == 1
        o = orgs{1};
    else
        o = ids{k};   % none reached, or more than one: unchanged
    end
    organism(ids{k}) = o;
    chain(ids{k}) = unique([ids(k), read], 'stable');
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
