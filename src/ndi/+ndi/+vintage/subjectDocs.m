function docs = subjectDocs(ndi_session_obj)
%SUBJECTDOCS The biological subject documents of a session or dataset, any vintage.
%
%   DOCS = ndi.vintage.subjectDocs(NDI_SESSION_OBJ) returns a cell array of
%   ndi.document: the subjects as a v1 session has them -- organisms,
%   cultures, tissues, cells and groups -- and not the apparatus. It is what
%   ndi.session/getsubjects and ndi.dataset/getsubjects return (Jess Haley,
%   2026-10-21: "for V2 datasets, getsubjects should return only biological
%   entities to match V1 dataset behavior").
%
%   THREE SHAPES, ONE ANSWER:
%     v1        `subject` documents are the animals; no device is ever a
%               `subject`. `isa subject` is the answer.
%     v2        (a subject or entity with a `type`) ndi.query's own
%               `isa subject` already keeps only ndi.v2.subjectTypes(), so
%               a probe (device) or a plate (material) is left out there.
%     migrated  (V_eta before subjects had a type) a v1 `element` became a
%               `subject` with NO type, indistinguishable from the animal
%               by class or field; what marks it is an inbound
%               `ndi element class` term_assertion. Those subjects are
%               removed here (ndi.vintage.elementSubjectIds), so migrated
%               PRED's animal + 2 probes reads as 1 subject, as it did in v1.
%   The element subtraction runs only when some subject found carries no
%   type, which is exactly the v1 and pre-type migrated case; on v1 it
%   finds no assertion and removes nothing (getelements runs the same
%   query on every session).
%
%   See also: ndi.v2.subjectTypes, ndi.vintage.elementSubjectIds,
%             ndi.entity.search, ndi.session/getsubjects.

arguments
    ndi_session_obj
end

docs = ndi_session_obj.database_search(ndi.query('', 'isa', 'subject'));
if isempty(docs)
    docs = {};
    return;
end
docs = docs(:)';

% PARTS OF AN ORGANISM ARE NOT v1 SUBJECTS. Decided by Jess Haley,
% 2026-11-30 [v1 subjects leave out every organism part] (did-schema
% docs/plans/did_v2_go_forward_class_audit.md), refining [v1 reads walk
% part_of to the organism] (NDI-matlab #1308): getsubjects leaves out every
% entity that is not an organism and is `part_of` an organism, directly or
% through other parts (ndi.vintage.organismOf), whether or not it has an
% anatomical kind: the region parts a migration made and the Dabrowska
% map's slices (no kind assertion) alike. v1 had neither (Dab run
% 45846030908: 166 BNST parts read as subjects with no v1 counterpart). An
% organism stays, whatever it is part_of; an entity whose walk reaches no
% organism, or more than one, stays ([part_of walk with several or no
% organisms]: unchanged). v2 reads (ndi.entity.search) still see the parts.
% The epoch groups go first: they are part_of nothing, so walking them for
% an organism only costs reads (VH-Lab/NDI-matlab#1385).
docs = withoutEpochGroups(ndi_session_obj, docs);
docs = withoutOrganismParts(ndi_session_obj, docs);

untyped = false;
for i = 1:numel(docs)
    if ~hasType(ndi.v2.props(docs{i}))
        untyped = true;
        break;
    end
end
if ~untyped
    return;
end

apparatus = ndi.vintage.elementSubjectIds(ndi_session_obj);
if isempty(apparatus)
    return;
end
ids = cellfun(@(d) char(d.id()), docs, 'UniformOutput', false);
docs = docs(~ismember(ids, apparatus));
end

% -----------------------------------------------------------------------------
function docs = withoutEpochGroups(S, docs)
% THE TIME MODEL ([one epoch group per distinct epoch set], Jess Haley,
% 2026-12-02; DID-matlab #484): the migration makes a standing Group entity
% (NCIT:C43359) of the epochs a probe's wiring holds for. A group is a
% subject type (a cohort), but a group whose members are recording epochs is
% not a biological subject, and v1 had none: it is left out, so the subjects
% answer as v1 did. Searched only when a group entity is among DOCS (never in
% today's shape).
isGroup = false(1, numel(docs));
for i = 1:numel(docs)
    e = ndi.v2.blockStruct(ndi.v2.props(docs{i}), 'entity');
    isGroup(i) = isstruct(e) && isfield(e, 'type') && isstruct(e.type) ...
        && isfield(e.type, 'node') && strcmpi(char(e.type.node), 'NCIT:C43359');
end
if ~any(isGroup)
    return;
end
ids = cellfun(@(d) char(d.id()), docs, 'UniformOutput', false);
% the groups' member_of relations, matched in the query (RO:0002350, or a
% name the relation has had: ndi.v2.vocabQuery) and read as edges where the
% database can (ndi.vintage.edgeDocs): only their child and parent are used,
% and Dab holds about 1,600 of them (VH-Lab/NDI-matlab#1385)
q = ndi.query('', 'isa', 'directed_relation', '') & ...
    ndi.v2.vocabQuery({'directed_relation', 'relation'}, 'relation', 'member_of') & ...
    ndi.vintage.edgeIn('parent_id', ids(isGroup));
rels = ndi.vintage.edgeDocs(S, q, {'child_id', 'parent_id'}, 'directed_relation');
if ~iscell(rels)
    rels = S.database_search(q);
end
childrenOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
children = {};
for k = 1:numel(rels)
    c = ndi.vintage.edgeTargets(rels{k}, 'child_id');
    for g = reshape(ndi.vintage.edgeTargets(rels{k}, 'parent_id'), 1, [])
        if isKey(childrenOf, g{1}); childrenOf(g{1}) = [childrenOf(g{1}), c]; else; childrenOf(g{1}) = c; end
    end
    children = [children, c]; %#ok<AGROW>
end
children = reshape(unique(children(~cellfun(@isempty, children))), 1, []);
if isempty(children)
    return;
end
kids = ndi.vintage.docsById(S, children, 'LightPaths', {'entity.type.node', 'entity.type.name'}, ...
    'RawBlocks', {'base', 'entity'});
drop = false(1, numel(docs));
for i = find(isGroup)
    if ~isKey(childrenOf, ids{i}); continue; end
    c = childrenOf(ids{i});
    drop(i) = ~isempty(c) && all(cellfun(@(x) isKey(kids, x) && isEpoch(kids(x)), c));
end
docs = docs(~drop);
end

function tf = isEpoch(d)
% an entity of type epoch (EMPTY:0000383 "recording epoch"; 'epoch' before)
tf = false;
if isempty(d); return; end
e = ndi.v2.blockStruct(ndi.v2.props(d), 'entity');
if ~isstruct(e) || ~isfield(e, 'type') || ~isstruct(e.type); return; end
node = ''; name = '';
if isfield(e.type, 'node'); node = char(e.type.node); end
if isfield(e.type, 'name'); name = char(e.type.name); end
tf = strcmp(node, 'EMPTY:0000383') || any(strcmpi(name, {'epoch', 'recording epoch'}));
end

function docs = withoutOrganismParts(S, docs)
%WITHOUTORGANISMPARTS DOCS less the entities that are not organisms and whose
%   `part_of` walk (ndi.vintage.organismOf) answers an organism other than
%   themselves. Walked only for the entities in DOCS that are not organisms;
%   one with no `part_of` costs one search per 200 ids.
cand = false(1, numel(docs));
for i = 1:numel(docs)
    p = ndi.v2.props(docs{i});
    cand(i) = isfield(p, 'document_class') ...
        && strcmp(char(p.document_class.class_name), 'entity') ...
        && ~strcmp(char(ndi.migrate.internal.etaShape.entityType(p)), 'organism');
end
if ~any(cand)
    return;
end
ids = cellfun(@(d) char(d.id()), docs, 'UniformOutput', false);
organism = ndi.vintage.organismOf(S, ids(cand));
drop = false(1, numel(docs));
for i = find(cand)
    drop(i) = isKey(organism, ids{i}) && ~strcmp(organism(ids{i}), ids{i});
end
docs = docs(~drop);
end

function tf = hasType(p)
%HASTYPE Does the subject (or entity) document P carry a non-empty type?
t = ndi.v2.blockOf(p, 'subject', 'type', []);
if isstruct(t)
    tf = isfield(t, 'name') && ~isempty(t.name);
else
    tf = ~isempty(t);
end
end
