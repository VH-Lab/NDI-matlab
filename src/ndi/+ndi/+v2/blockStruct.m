function b = blockStruct(p, block)
%BLOCKSTRUCT The fields of class BLOCK in the document properties P, or [].
%
%   B = ndi.v2.blockStruct(P, BLOCK) is P.(BLOCK) for a nested document
%   (every did_v1 document, and every v2 document while did-schema is
%   nested) that has the block; for a flat v2 document on a flat schema
%   (ndi.v2.isFlatDocument) whose class chain holds BLOCK it is P itself,
%   since BLOCK's fields are P's top level (did-schema [flat document layout
%   is the target], Jess Haley, 2026-11-30); [] otherwise. A reader that
%   took `p.(block)` and read fields of it reads B the same way. BLOCK is
%   read under that one name (ndi.v2.blockOf reads a field under every name
%   its block has had).
%
%   See also ndi.v2.hasBlock, ndi.v2.blockOf, ndi.v2.isFlatDocument.

arguments
    p
    block {mustBeTextScalar}
end

block = char(block);
b = [];
if ndi.v2.isFlatDocument(p)
    if any(strcmp(block, ndi.v2.classChain(p)))
        b = p;
    end
elseif isstruct(p) && isfield(p, block)
    b = p.(block);
end
end
