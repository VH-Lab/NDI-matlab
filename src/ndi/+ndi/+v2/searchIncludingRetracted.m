function docs = searchIncludingRetracted(container, q)
%SEARCHINCLUDINGRETRACTED A search of CONTAINER that keeps retracted documents.
%
%   DOCS = ndi.v2.searchIncludingRetracted(CONTAINER, Q) is the read a link
%   follows: the documents matching Q, retracted ones included, in an
%   ndi.session (its database and, opened from its dataset, the dataset's:
%   ndi.session/database_search_with_dataset) or an ndi.dataset (the whole
%   dataset: ndi.dataset/database_search), each with 'IncludeRetracted'
%   true. Any other CONTAINER keeps no retractions: DOCS is {}.
%
%   Did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-18 [v2 writer design]: retracted documents are "hidden from
%   searches by default, shown with their reason when a link reaches one".
%
%   See also ndi.v2.getDocument, ndi.v2.getDocuments, ndi.v2.retraction.

arguments
    container
    q
end

docs = {};
if isa(container, 'ndi.session')
    docs = container.database_search_with_dataset(q, 'IncludeRetracted', true);
elseif isa(container, 'ndi.dataset')
    docs = container.database_search(q, 'IncludeRetracted', true);
end
end
