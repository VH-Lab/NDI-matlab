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
%   2026-12-02). For every other document (every did_v1 document, and a v2
%   body still built with blocks) it sets P.(BLOCK).(FIELD), as the callers
%   did before. Waltham-Data-Science/did-schema#414.
%
%   See also ndi.v2.blockOf, ndi.v2.layoutBody, ndi.v2.valueCell.
arguments
    p (1,1) struct
    block {mustBeTextScalar}
    field {mustBeTextScalar}
    value
end
block = char(block);
field = char(field);
if ndi.v2.isFlatDocument(p)
    if strcmp(field, 'value')
        field = ndi.v2.valueCellName(block);   % 'value' unless the kind names its cell
    end
    % a field renamed with the flat layout, through BLOCK, the class it
    % belongs to (ndi.v2.flatFieldName renames only a field BLOCK's chain
    % declares under the new name)
    field = ndi.v2.flatFieldName(block, field);
    p.(field) = value;
    return;
end
% in-memory working shape (did-schema [no nested v2 governs stored documents], Jess Haley, 2026-12-15; flat rewrite: did-schema#569): writes a nested body the second pass assembles in memory (ndi.migrate.internal.etaShape) before ndi.v2.layoutBody flattens it; every caller names a V_eta block
if ~isfield(p, block) || ~isstruct(p.(block))
    p.(block) = struct();
end
p.(block).(field) = value;
end
