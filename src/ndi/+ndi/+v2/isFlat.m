function tf = isFlat()
%ISFLAT True when the loaded v2 schema says its documents are flat.
%
%   TF = ndi.v2.isFlat() is DID-matlab's did2.schema.cache/isFlat on the
%   shared schema cache: true when did-schema's did_schema_meta.json carries
%   `"layout": "flat"`, false with no key (did-schema `main` today), and
%   false when DID-matlab has no schema cache or no isFlat (a DID-matlab
%   before VH-Lab/DID-matlab#576).
%
%   Step 4 of the flat-layout plan (Waltham-Data-Science/did-schema#414).
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley: [flat document layout is the target] (2026-11-30): no class
%   blocks, every field at the top level, the id at `id`; [no nested v2;
%   layout switch is temporary] (2026-12-01): a document is did_v1 nested
%   or did_v2 flat, and the key exists only until did-schema switches;
%   [layout key is flat or absent] (2026-12-02).
%
%   A QUERY asks this (it has no document to look at): ndi.v2.classFieldQuery.
%   A READ asks the document's own shape first (ndi.v2.isFlatDocument), as
%   did2.document.idOf does, and asks this only for a document shaped flat.
%
%   See also ndi.v2.isFlatDocument, ndi.v2.classFieldQuery, did2.document.idOf.

tf = false;
try
    tf = logical(did2.schema.cache.shared().isFlat());
catch
    % no did2 schema cache, or one without isFlat: nested, as before
end
end
