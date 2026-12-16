function p = setBlockField(p, block, field, value)
%SETBLOCKFIELD Write FIELD of class BLOCK into document properties P, in P's layout.
%
%   P = ndi.v2.setBlockField(P, BLOCK, FIELD, VALUE) is the writer twin of
%   ndi.v2.blockOf. For a flat v2 document (ndi.v2.isFlatDocument) it sets
%   P.(FIELD), since a flat document has no blocks (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [flat document layout is the target]); a value kind's
%   `value` is written under the name the schema gives its cell
%   (ndi.v2.valueCellName; [a quantity cell is named for its kind],
%   2026-12-02), and a field renamed with the flat layout under its new name
%   (ndi.v2.flatFieldName). BLOCK names the class FIELD belongs to.
%
%   Any other P (a body with class blocks, a did_v1 document, a struct
%   with no top-level `id` or `document_class`) is refused with the error
%   'ndi:v2:setBlockField:notFlat'. No v2 document is nested (Decided by
%   Jess Haley, 2026-12-15 [no nested v2 governs stored documents];
%   Waltham-Data-Science/did-schema#569): the second pass writes its bodies
%   flat (ndi.migrate.internal.etaShape) and assembles no nested body in
%   memory, and the hand-built test fixtures that still handed it class
%   blocks (TestPathSPromotion, TestSoftwareDedup, TestSubjectStrainAssembly,
%   TestHartleyFrameTimes, TestLocatedFileFacts, TestTimeModelAnchorFold;
%   NDI test suite run 49749487374) are written flat. A nested body reaching
%   it is a writer to fix, not a shape to write.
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
    className = '';
    if isfield(p, 'document_class') && isstruct(p.document_class) ...
            && isfield(p.document_class, 'class_name')
        className = char(p.document_class.class_name);
    end
    error('ndi:v2:setBlockField:notFlat', ...
        ['ndi.v2.setBlockField writes a flat v2 document (top-level `id` and ' ...
         '`document_class`, no `base` block); the body of class "%s" given for ' ...
         '%s.%s is not one (did-schema [no nested v2 governs stored documents]).'], ...
        className, block, field);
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
