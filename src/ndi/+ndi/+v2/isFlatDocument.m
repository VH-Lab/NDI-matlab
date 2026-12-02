function tf = isFlatDocument(doc)
%ISFLATDOCUMENT True when DOC is a flat v2 document on a flat schema.
%
%   TF = ndi.v2.isFlatDocument(DOC): DOC (an ndi.document, a did2.document or
%   a property struct) has a top-level `id`, a `document_class` and no
%   `base` block (the shape did2.document.idOf reads as flat), AND the loaded
%   schema is flat (ndi.v2.isFlat). Every other document, a did_v1 one
%   included, is read nested as before: [no nested v2; layout switch is
%   temporary] (Jess Haley, 2026-12-01): "documents will either be v1 nested
%   or v2 flat".
%
%   The shape is tested first, so on a nested schema (did-schema `main`
%   today), where every document has a `base` block, the schema is never
%   asked and nothing changes.
%
%   See also ndi.v2.isFlat, ndi.v2.blockOf, did2.document.idOf.

arguments
    doc
end

tf = false;
if isa(doc, 'ndi.document') || isa(doc, 'did2.document')
    doc = ndi.v2.props(doc);
end
if ~isstruct(doc) || ~isscalar(doc) || isfield(doc, 'base') ...
        || ~isfield(doc, 'id') || ~isfield(doc, 'document_class')
    return;
end
tf = ndi.v2.isFlat();
end
