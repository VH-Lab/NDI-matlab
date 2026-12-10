function name = objectName(ndi_document_obj)
%OBJECTNAME The name an NDI object document carries, either vintage.
%
%   NAME = ndi.vintage.objectName(NDI_DOCUMENT_OBJ)
%
%   v1 keeps an object's name in `base.name` (a daq system's 'intan1').
%   did-schema #73 item 54 moved names onto the classes that have one, so a
%   document built to the current V_eta schema carries it in its own block
%   (`acquisition_system.name`), and `base.name` is did_v1-only. Documents
%   migrated before that change still carry `base.name`. This returns the
%   block's `name` when the document has a non-empty one, else `base.name`,
%   else ''. Decided by Jess Haley, 2026-10-27 [carried v1 validates against
%   NDI templates] (did-schema V_eta_go_forward_class_audit.md): NDI's
%   `base.name` reads that run on v2 documents read the class's own name
%   field; base.name stays the fallback until [base.name kept until retire
%   classes leave] deletes it.
%
%   See also: ndi.vintage.field, ndi.vintage.map.

name = '';
props = ndi_document_obj.document_properties;
blockName = props.document_class.class_name;
% the class's own `name`, in either layout (ndi.v2.blockOf: in its block of
% a nested document, at the top level of a flat one; did-schema #414)
own = ndi.v2.blockOf(props, blockName, 'name', '');
if ~isempty(own)
    name = own;
    return;
end
if isfield(props, 'base') && isfield(props.base, 'name') && ~isempty(props.base.name)
    name = props.base.name;
end
end
