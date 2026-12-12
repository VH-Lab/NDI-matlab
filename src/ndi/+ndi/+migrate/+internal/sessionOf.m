function sid = sessionOf(body, named)
%SESSIONOF The session a body belongs to, for NDI's second pass to group by.
%
%   SID = ndi.migrate.internal.sessionOf(BODY) is ndi.v2.sessionIdOf(BODY)
%   (BODY's base.session_id field, else its session_id edge, else a session
%   or dataset entity's own id) when that is not empty. When it is empty and
%   membership is stated (ndi.v2.sessionIsStated; did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [session membership is stated, not stored]: a v2 body carries
%   no session id), it is the session this migration run recorded for
%   BODY's id (ndi.migrate.internal.bodySessions: the v1 source's
%   base.session_id, the session a second-pass builder was given, or a
%   stated link), else the session DID-matlab's did2.convert.sessionLedger
%   noted for it (where that DID-matlab has the ledger), else ''.
%
%   SID = ndi.migrate.internal.sessionOf(BODY, NAMED) takes NAMED as what
%   BODY names itself, for a caller that reads it another way (e.g.
%   did2.schema.cache.sessionIdOf, which reads only the field and the edge);
%   the recorded session is consulted only when NAMED is empty.
%
%   On a schema that stores the session id (did-schema `main`), this returns
%   exactly what ndi.v2.sessionIdOf (or NAMED) returns: nothing is recorded
%   there.
%
%   See also ndi.migrate.internal.bodySessions, ndi.v2.sessionIdOf.

if nargin < 2
    named = ndi.v2.sessionIdOf(body);
end
sid = char(named);
if ~isempty(sid) || ~ndi.migrate.internal.bodySessions('active')
    return;
end
try
    id = char(did2.document.idOf(ndi.v2.props(body)));
catch
    return;
end
if isempty(id)
    return;
end
sid = char(ndi.migrate.internal.bodySessions('get', id));
if isempty(sid) && ndi.migrate.internal.bodySessions('stated') && hasDidLedger()
    % DID-matlab's own ledger: the session v1_to_v2 dropped from each body it
    % emitted (pass 1 and every batch pass) and the session did2.build was
    % given and stored nowhere (did2.convert.sessionLedger; filled only where
    % membership is stated)
    sid = char(did2.convert.sessionLedger('lookup', id));
end
end

function tf = hasDidLedger()
persistent known
if isempty(known)
    known = ~isempty(which('did2.convert.sessionLedger'));
end
tf = known;
end
