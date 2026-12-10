function docs = epochSessionLink(epoch, sessionId)
%EPOCHSESSIONLINK An epoch's `included_in` relation to its session, where membership is stated.
%
%   DOCS = ndi.setup.V2.epochSessionLink(EPOCH, SESSIONID) is {} on a schema
%   that stores the session (did-schema `main`: the epoch's own session_id
%   edge says it). Where membership is stated (ndi.v2.sessionIsStated: the
%   flat root declares no session_id), it is one `directed_relation`
%   EPOCH -included_in (schema:isPartOf)-> the session entity, whose id IS
%   SESSIONID: an epoch belongs to the session it is `included_in`
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-11-30 [session membership is stated, not stored]: "other
%   documents follow their links (... an epoch `included_in` ...)"; DID-matlab
%   did2.database.deriveSessionMembership rule 2). Without it the epoch is a
%   member of no session, and a session's reads (member_of_session) never
%   find it. EPOCH is the epoch entity (a struct, did2.document or
%   ndi.document). DID-matlab's migration writes the same relation for the
%   epochs it mints (did2.convert.epochMint, epochSessionLink).
%
%   See also ndi.setup.V2.recordingDocuments, ndi.v2.sessionIsStated.

arguments
    epoch
    sessionId (1,:) char
end
docs = {};
if ~ndi.v2.sessionIsStated()
    return;
end
epochId = char(did2.document.idOf(ndi.v2.props(epoch)));
docs = {did2.build.directedRelation(epochId, sessionId, ...
    did2.build.term('schema:isPartOf', 'included_in'), 'SessionId', sessionId)};
end
