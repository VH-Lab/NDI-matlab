function doc = getDocument(container, id)
%GETDOCUMENT The ndi.document with base.id ID in CONTAINER, or [] when absent.
%
%   DOC = ndi.v2.getDocument(CONTAINER, ID); CONTAINER is an ndi.session or
%   ndi.dataset. A session searches its own documents first; a session
%   opened from its dataset (ndi.dataset/open_session) then reaches the
%   dataset-level documents (a strain, a person, software), as
%   ndi.session/database_search_with_dataset does. A session opened from
%   its own folder holds only its own.
%
%   This is the read a link follows, so a RETRACTED document is returned
%   too: DOC's `retracted` is true and `version_reason` holds the reason
%   (ndi.v2.retraction reads both). Did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-18
%   [v2 writer design]: "retracted documents are hidden from searches by
%   default, shown with their reason when a link reaches one"; and
%   2026-12-20 [a retraction lists its dependents]: "dependents that stay
%   show the retraction's reason through the link". A plain search
%   (database_search) still leaves retracted documents out.
%
%   See also ndi.v2.getDocuments, ndi.v2.retraction.

arguments
    container
    id
end

doc = [];
if isempty(id), return; end
q = ndi.v2.idQuery('exact_string', char(id), '');
d = container.database_search(q);
if isempty(d) && isa(container, 'ndi.session')
    d = container.database_search_with_dataset(q);
end
if isempty(d)
    % not found by a search: a retracted target is still shown
    d = ndi.v2.searchIncludingRetracted(container, q);
end
if ~isempty(d)
    doc = d{1};
end
end
