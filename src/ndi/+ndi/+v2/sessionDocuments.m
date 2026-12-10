function docs = sessionDocuments(database, sessionId)
%SESSIONDOCUMENTS Every document of one session, as stored.
%
%   DOCS = ndi.v2.sessionDocuments(DATABASE, SESSIONID) returns the documents
%   of a v2 database (DATABASE, an ndi did2sqlite database) that belong to
%   the session SESSIONID: a cell array of property structs, read from the
%   did2 database itself, so each is exactly what is stored (the ndi read
%   path adds class blocks a copy must not carry). What
%   ndi.v2.copyDocuments copies when a session is ingested into a dataset or
%   moved out of one.
%
%   Belonging is STATED membership, the did2 `member_of_session` operator
%   answered from the database's session index, when DID-matlab knows it
%   (did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [session membership is stated, not stored]; 2026-12-09
%   [session query is member_of_session]): every document stated to belong
%   to the session, the supporting documents it uses included, so the copy is
%   self-contained (2026-12-02 [a supporting document belongs to the
%   sessions that use it]). A document shared with another session is
%   returned too; what a delete may remove is ndi.v2.sessionMembers(...,
%   'Owned', true). On a schema that stores the session (did-schema main,
%   ndi.v2.sessionIsStated false), or a DID-matlab without the operator,
%   base.session_id as before.
%
%   See also ndi.v2.copyDocuments, ndi.v2.sessionMembers, ndi.dataset.

arguments
    database (1,1) ndi.database.implementations.database.did2sqlite
    sessionId (1,:) char
end
if ndi.v2.sessionIsStated() && ndi.session.membershipQueryKnown()
    q = did2.query('', 'member_of_session', sessionId);
else
    q = ndi.database.implementations.database.did2sqlite.toDid2Query( ...
        ndi.query('base.session_id', 'exact_string', sessionId, ''));
end
found = database.db.search(q);
docs = cellfun(@(d) d.toStruct(), found, 'UniformOutput', false);
end
