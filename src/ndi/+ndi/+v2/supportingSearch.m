function docs = supportingSearch(S, q)
%SUPPORTINGSEARCH Search a session for supporting documents (methods, pipelines), on either schema.
%
%   DOCS = ndi.v2.supportingSearch(S, Q) runs Q through the session S:
%     * where membership is stated (ndi.v2.sessionIsStated), over S's whole
%       database (ndi.session/database_search_with_dataset). A method, or a
%       pipeline of methods, that no interaction names yet (an app's
%       parameter preset) belongs to no session: it is a supporting
%       document, in the sessions that use it, and otherwise the dataset's
%       ([a supporting document belongs to the sessions that use it];
%       [dataset-level documents have no session membership], Jess Haley,
%       2026-12-10: "found by a dataset search, not a session search"), so a
%       search scoped to S's stated members misses it. Q must name what it
%       looks for (a preset by name, a pipeline by id).
%     * otherwise S.database_search(Q), exactly as before.
%
%   See also ndi.vintage.appParameterDocs, ndi.vintage.methodPipeline.

arguments
    S
    q
end
if ndi.v2.sessionIsStated() && ismethod(S, 'database_search_with_dataset')
    docs = S.database_search_with_dataset(q);
else
    docs = S.database_search(q);
end
end
