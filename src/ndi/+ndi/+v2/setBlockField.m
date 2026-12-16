function p = setBlockField(p, block, field, value)
%SETBLOCKFIELD Write FIELD of class BLOCK into flat v2 document properties P.
%
%   P = ndi.v2.setBlockField(P, BLOCK, FIELD, VALUE) is the writer twin of
%   ndi.v2.blockOf. P is a flat v2 document (ndi.v2.isFlatDocument): it sets
%   P.(FIELD), since a flat document has no blocks (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [flat document layout is the target]); a value kind's
%   `value` is written under the name the schema gives its cell
%   (ndi.v2.valueCellName; [a quantity cell is named for its kind],
%   2026-12-02), and a field renamed with the flat layout under its new name
%   (ndi.v2.flatFieldName). BLOCK names the class FIELD belongs to.
%
%   Every caller hands it a v2 document, and a v2 document is flat: the
%   second pass writes its bodies flat (ndi.migrate.internal.etaShape) and
%   assembles no nested body in memory (Decided by Jess Haley, 2026-12-15
%   [no nested v2 governs stored documents]; Waltham-Data-Science/did-schema#569).
%   Any other P (a did_v1 document, or a body with class blocks) is refused:
%   'ndi:v2:setBlockField:notFlat'.
%
%   See also ndi.v2.blockOf, ndi.v2.valueCell, ndi.v2.isFlatDocument.
arguments
    p (1,1) struct
    block {mustBeTextScalar}
    field {mustBeTextScalar}
    value
end
block = char(block);
field = char(field);
if ~ndi.v2.isFlatDocument(p)
    error('ndi:v2:setBlockField:notFlat', ...
        ['ndi.v2.setBlockField writes a flat v2 document (top-level `id` and ' ...
         '`document_class`, no `base` block); this one is not, so %s.%s is not ' ...
         'written.'], block, field);
end
if strcmp(field, 'value')
    field = ndi.v2.valueCellName(block);   % 'value' unless the kind names its cell
end
% a field renamed with the flat layout, through BLOCK, the class it
% belongs to (ndi.v2.flatFieldName renames only a field BLOCK's chain
% declares under the new name)
field = ndi.v2.flatFieldName(block, field);
p.(field) = value;
end
