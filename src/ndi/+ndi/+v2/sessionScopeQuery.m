function q = sessionScopeQuery(sessionId)
%SESSIONSCOPEQUERY The session term a reader ANDs into a search it runs through its session.
%
%   Q = ndi.v2.sessionScopeQuery(SESSIONID) is, on a schema that stores a
%   document's session (no layout key, or a flat schema whose root still
%   declares session_id): ndi.query('base.session_id', 'exact_string',
%   SESSIONID, ''), exactly the term these readers wrote before.
%
%   Where membership is stated (ndi.v2.sessionIsStated), it is an ndi.query
%   with no terms: a v2 document has no base.session_id, so that term would
%   leave every v2 document out, and the search is already scoped to the
%   session by ndi.session/database_search (and its _values / _json forms),
%   which ANDs `member_of_session` (did-schema did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-11-30 [session membership is stated, not
%   stored]; 2026-12-09 [session query is member_of_session]).
%
%   For a search run through an ndi.session only: a search of a database
%   with no session scope of its own must name the session itself.
%
%   See also ndi.session/inSessionQuery, ndi.v2.sessionIsStated.

arguments
    sessionId
end

if ndi.v2.sessionIsStated()
    q = ndi.query('');   % no terms
else
    q = ndi.query('base.session_id', 'exact_string', char(sessionId), '');
end
end
