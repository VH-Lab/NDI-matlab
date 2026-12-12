function [ids, how] = sessionMembers(database, sessionId, options)
%SESSIONMEMBERS The ids of a session's documents, by stated membership.
%
%   IDS = ndi.v2.sessionMembers(DATABASE, SESSIONID) returns the ids (sorted
%   cellstr) of the documents in DATABASE (an ndi.database) that belong to
%   the session SESSIONID. This is what a session EXPORT carries: every
%   document stated to belong to the session, a supporting document (a
%   method, a coordinate_system, a standalone value, a purpose) included
%   when the session uses it, so the export is self-contained.
%
%   IDS = ndi.v2.sessionMembers(..., 'Owned', true) returns only the members
%   whose stated memberships are ALL in SESSIONID: what a session DELETE
%   removes. A document that also belongs to another session (a subject
%   seen in two sessions, a method both use, a relation that falls back to
%   every session of its ends) is kept.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley: 2026-11-30 [session membership is stated, not stored] ("a
%   session's delete or export acts only on documents whose stated
%   memberships are all in it"); 2026-12-01 [a relation's sessions];
%   2026-12-02 [a timed relation falls back to all its ends' sessions]
%   ("deletion still needs all memberships in the session"), [a supporting
%   document belongs to the sessions that use it] ("a session export is
%   then self-contained"). Waltham-Data-Science/did-schema#414.
%
%   A v2 database (ndi.database.implementations.database.did2sqlite on a
%   DID-matlab that keeps the session index) is read through its
%   session_membership index, on either layout: on a schema that still
%   stores the session id, each document's one membership is that id. Any
%   other database (a v1 one, or a DID-matlab without the index) is searched
%   on base.session_id, as before; there each document has one session, so
%   'Owned' changes nothing.
%
%   [IDS, HOW] also returns 'index' or 'base.session_id': which was read.
%
%   See also ndi.v2.sessionDocuments, ndi.v2.sessionIsStated,
%   ndi.dataset/deleteIngestedSession.

arguments
    database
    sessionId (1,:) char
    options.Owned (1,1) logical = false
end

if hasIndex(database)
    how = 'index';
    ids = reshape(cellstr(database.sessionMembers(sessionId)), 1, []);
    if options.Owned && ~isempty(ids)
        rows = database.sessionMembership();
        if ~isempty(rows)
            elsewhere = {rows(~strcmp({rows.session_id}, sessionId)).document_id};
            ids = ids(~ismember(ids, elsewhere));
        end
    end
    return;
end
how = 'base.session_id';
docs = database.search(ndi.query('base.session_id', 'exact_string', sessionId, ''));
ids = sort(cellfun(@(d) char(d.id()), reshape(docs, 1, []), 'UniformOutput', false));
end

function tf = hasIndex(database)
tf = isa(database, 'ndi.database.implementations.database.did2sqlite') ...
    && ismethod(database.db, 'sessionMembers');
end
