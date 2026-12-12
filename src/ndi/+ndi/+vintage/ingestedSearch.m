function docs = ingestedSearch(S, q)
%INGESTEDSEARCH Search a session for a navigator's ingested epochs, on either schema.
%
%   DOCS = ndi.vintage.ingestedSearch(S, Q) runs Q, a query built on
%   ndi.vintage.ingestedQuery(NAVIGATORID, S.id()) (it names the file
%   navigator by id), through the session S:
%     * where membership is stated (ndi.v2.sessionIsStated), over S's whole
%       database (ndi.session/database_search_with_dataset): an
%       `ingestion_manifest` states no session of its own, so a search
%       scoped to S's stated members misses every one. The navigator id
%       keeps the answer to S's: the navigator is the epoch_file_pattern of
%       one of S's own acquisition configurations, found through S's rig
%       ([every rig states its session], Jess Haley, 2026-12-11).
%     * otherwise S.database_search(Q), exactly as before.
%
%   See also ndi.vintage.ingestedQuery, ndi.vintage.sessionConfigurations.

arguments
    S
    q
end
if ndi.v2.sessionIsStated() && ismethod(S, 'database_search_with_dataset')
    docs = S.database_search_with_dataset(q);
else
    docs = S.database_search(q);
end
if isempty(docs)
    docs = {};
end
end
