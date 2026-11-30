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

% REGION PARTS ARE NOT v1 SUBJECTS. Decided by Jess Haley, 2026-11-30 [v1
% reads walk part_of to the organism] (did-schema
% docs/plans/did_v2_go_forward_class_audit.md): getsubjects leaves out the
% region parts a migration made (v1 had none; Dab's 166 BNST parts read as
% subjects with no v1 counterpart, Dab run 45846030908), and the readers
% answer with the organism they are part of (ndi.vintage.organismOf). v2
% reads (ndi.entity.search) still see them.
docs = withoutRegionParts(ndi_session_obj, docs);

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
function docs = withoutRegionParts(S, docs)
%WITHOUTREGIONPARTS DOCS less the region parts: a `tissue` entity that is the
%   entity of an `anatomical structure` term assertion (its kind,
%   UBERON:0000061; ndi.migrate.internal.regionPartBodies) and the child of a
%   `part_of` relation. Searched only when DOCS holds a tissue entity.
isTissue = false(1, numel(docs));
for i = 1:numel(docs)
    p = ndi.v2.props(docs{i});
    isTissue(i) = isfield(p, 'document_class') ...
        && strcmp(char(p.document_class.class_name), 'entity') ...
        && strcmp(ndi.migrate.internal.etaShape.entityType(p), 'tissue');
end
if ~any(isTissue)
    return;
end
tissueIds = cellfun(@(d) char(d.id()), docs(isTissue), 'UniformOutput', false);
v = ndi.migrate.internal.etaShape.anatomicalStructureVariable();
isPart = false(1, numel(tissueIds));
for c = 1:200:numel(tissueIds)
    part = tissueIds(c:min(c + 199, numel(tissueIds)));
    kinds = S.database_search(ndi.v2.statementQuery('assertion', 'term') & ...
        (ndi.query('statement.variable.node', 'exact_string', v.node, '') | ...
         ndi.query('statement.variable.name', 'exact_string', v.name, '')) & ...
        ndi.vintage.edgeIn('entity_id', part));
    withKind = {};
    for k = 1:numel(kinds)
        withKind = [withKind, ndi.vintage.edgeTargets(kinds{k}, 'entity_id')]; %#ok<AGROW>
    end
    rels = S.database_search(ndi.query('', 'isa', 'directed_relation', '') & ...
        ndi.v2.vocabQuery('directed_relation.relation', 'relation', 'part_of') & ...
        (ndi.vintage.edgeIn('child_id', part) | ndi.vintage.edgeIn('child', part)));
    children = {};
    for k = 1:numel(rels)
        children = [children, ndi.vintage.edgeTargets(rels{k}, 'child_id'), ...
            ndi.vintage.edgeTargets(rels{k}, 'child')]; %#ok<AGROW>
    end
    isPart(c:c + numel(part) - 1) = ismember(part, withKind) & ismember(part, children);
end
drop = tissueIds(isPart);
if isempty(drop)
    return;
end
ids = cellfun(@(d) char(d.id()), docs, 'UniformOutput', false);
docs = docs(~ismember(ids, drop));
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
