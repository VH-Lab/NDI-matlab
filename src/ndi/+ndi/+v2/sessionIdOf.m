function sid = sessionIdOf(doc)
%SESSIONIDOF The id of the session a document is stored with.
%
%   SID = ndi.v2.sessionIdOf(DOC) reads DOC's session id (DOC an
%   ndi.document, a did2.document or a property struct):
%     - its `base.session_id` FIELD, when it has one (a v1 document, and a
%       migrated V_eta document);
%     - otherwise its `session_id` EDGE (did-schema
%       V_eta_relation_inheritance_plan.md, 2026-10-20, a proposal built ahead
%       of signature: `base` has no session_id field and every document has a
%       required `session_id` edge to the session or dataset entity it is
%       stored with, whose base.id IS the session id).
%   A did_v2 `session` or `dataset` entity with neither names itself: its
%   id IS the session (or dataset) id. Where membership is stated
%   (ndi.v2.sessionIsStated; did-schema [session membership is stated, not
%   stored], Jess Haley, 2026-11-30) no v2 document stores a session id, and
%   a session entity is a member of its own session. '' for any other
%   document with neither: its sessions are the database's session index
%   (ndi.v2.sessionMembers, the did2 `member_of_session` query), not a
%   field of the document.
%
%   A query on `base.session_id` needs no change: against a did2 database DID
%   answers it from the field or the edge.
%
%   See also ndi.document/session_id.

arguments
    doc
end

p = ndi.v2.props(doc);
sid = '';
% serves carried did_v1 documents (did-schema#556): a v1 document keeps base.session_id
if isfield(p, 'base') && isstruct(p.base) && isfield(p.base, 'session_id')
    sid = char(p.base.session_id);
    return;
end
ids = ndi.v2.edgeIds(p, 'session_id');
if ~isempty(ids)
    sid = ids{1};
    return;
end
if isfield(p, 'document_class') && isstruct(p.document_class) ...
        && isfield(p.document_class, 'class_name') ...
        && strcmp(char(p.document_class.class_name), 'entity') ...
        && did2.schema.isV2Stamp(p) && any(strcmp(ndi.v2.kindOf(p), {'session', 'dataset'}))
    sid = char(did2.document.idOf(p));
end
end
