function sid = storedSessionId(doc)
%STOREDSESSIONID The session id a document STORES: its base.session_id field, else its session_id edge.
%
%   SID = ndi.v2.storedSessionId(DOC) for DOC an ndi.document, a
%   did2.document or a property struct: the `base.session_id` field when DOC
%   has one, else the first `session_id` edge, else ''. Unlike
%   ndi.v2.sessionIdOf it does not read a session or dataset entity's own id
%   as its session: where membership is stated (ndi.v2.sessionIsStated;
%   did-schema [session membership is stated, not stored], Jess Haley,
%   2026-11-30) a v2 document stores no session id, and a session or dataset
%   entity naming itself is not a stored session. The writers' session checks
%   (ndi.setup.V2.createSession, createDataset, ndi.session/database_add)
%   compare what a document stores.
%
%   See also ndi.v2.sessionIdOf, ndi.v2.sessionIsStated.

arguments
    doc
end
p = ndi.v2.props(doc);
sid = '';
if isfield(p, 'base') && isstruct(p.base) && isscalar(p.base) && isfield(p.base, 'session_id')
    sid = char(p.base.session_id);
    return;
end
ids = ndi.v2.edgeIds(p, 'session_id');
if ~isempty(ids)
    sid = char(ids{1});
end
end
