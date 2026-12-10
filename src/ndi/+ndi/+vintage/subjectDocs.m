function docs = subjectDocs(ndi_session_obj)
%SUBJECTDOCS The v1-style subject documents of a session or dataset, any vintage.
%
%   DOCS = ndi.vintage.subjectDocs(NDI_SESSION_OBJ) returns a cell array of
%   ndi.document: the subjects as a v1 session has them. It is what
%   ndi.session/getsubjects and ndi.dataset/getsubjects return.
%
%   Jess Haley, 2026-12-10 [getsubjects is organisms and
%   cultures] (did-schema docs/plans/did_v2_go_forward_class_audit.md):
%   getsubjects returns the entities whose type is organism or culture, by
%   ONE search, and walks no `part_of` or `member_of` edge; a v1 database
%   still answers with its `subject` documents. This amends how [v1
%   subjects leave out every organism part] and [getsubjects is the v1 read
%   everywhere] are built, not their intent: no part, slice, cell or epoch
%   group is a v1 subject (every v1 `subject` becomes one `organism` with
%   its id kept, DID-matlab +migrators_j/subject.m). Before, it searched
%   every subject type (ndi.v2.subjectTypes) and then left out the organism
%   parts (a part_of walk) and the epoch groups (a member_of walk): about 4x
%   v1 on Dab (VH-Lab/NDI-matlab#1385, run 48524780508). v2 code still finds
%   every subject type with ndi.entity.search over ndi.v2.subjectTypes.
%
%   THE SEARCH (one, an `or`):
%     `isa subject`                       a v1 subject document (no type),
%                                         or one written before the entity
%                                         merge (a subject with a type)
%     `isa entity` AND type organism|culture   matched by node first, or by
%                                         any name the type has gone by
%                                         (ndi.v2.vocabQuery; `culture` is
%                                         OBI:0001876, stored `culture` or
%                                         "cell culture")
%   It does not use ndi.query('', 'isa', 'subject'), which is every subject
%   type. A `subject` document that HAS a type is kept only when the type is
%   organism or culture (ndi.v2.vocabHandle, by node first), read from the
%   documents found; nothing more is searched.
%
%   MIGRATED BEFORE SUBJECTS HAD A TYPE (V_eta before the entity merge): a
%   v1 `element` became a `subject` with NO type, indistinguishable from the
%   animal by class or field; what marks it is an inbound `ndi element
%   class` term_assertion. Those subjects are removed here
%   (ndi.vintage.elementSubjectIds), so migrated PRED's animal + 2 probes
%   reads as 1 subject, as it did in v1. That subtraction runs only when
%   some subject found carries no type, which is exactly the v1 and
%   pre-type migrated case; on v1 it finds no assertion and removes nothing.
%
%   See also: ndi.v2.subjectTypes, ndi.vintage.elementSubjectIds,
%             ndi.entity.search, ndi.session/getsubjects.

arguments
    ndi_session_obj
end

keep = {'organism', 'culture'};
q = did.query('', 'isa', 'subject') | (did.query('', 'isa', 'entity') & ...
    ndi.v2.vocabQuery({'entity', 'type'}, 'entity_type', keep));
docs = ndi_session_obj.database_search(q);
if isempty(docs)
    docs = {};
    return;
end
docs = docs(:)';

untyped = false;
drop = false(1, numel(docs));
for i = 1:numel(docs)
    p = ndi.v2.props(docs{i});
    if isfield(p, 'document_class') && strcmp(char(p.document_class.class_name), 'entity')
        continue;   % matched on its type: organism or culture
    end
    t = ndi.v2.blockOf(p, 'subject', 'type', []);
    if ~hasType(t)
        untyped = true;   % v1, or migrated before subjects had a type
        continue;
    end
    drop(i) = ~any(strcmp(ndi.v2.vocabHandle('entity_type', t), keep));
end
docs = docs(~drop);
if ~untyped || isempty(docs)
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
function tf = hasType(t)
%HASTYPE Is the subject type T (an ontology_term or a name) non-empty?
if isstruct(t)
    tf = (isfield(t, 'name') && ~isempty(t.name)) || (isfield(t, 'node') && ~isempty(t.node));
else
    tf = ~isempty(t);
end
end
