function tf = hasBlock(p, block)
%HASBLOCK True when the document properties P hold class BLOCK's fields.
%
%   TF = ndi.v2.hasBlock(P, BLOCK) is isfield(P, BLOCK) for a nested
%   document (every did_v1 document, and every v2 document while did-schema
%   is nested), exactly as the callers tested it before; for a flat v2
%   document on a flat schema (ndi.v2.isFlatDocument) it is whether BLOCK is
%   in P's class chain (ndi.v2.classChain), since a flat document has no
%   blocks (did-schema [flat document layout is the target], Jess Haley,
%   2026-11-30). BLOCK is read under that one name.
%
%   See also ndi.v2.blockStruct, ndi.v2.blockOf, ndi.v2.isFlatDocument.

arguments
    p
    block {mustBeTextScalar}
end

block = char(block);
if ndi.v2.isFlatDocument(p)
    tf = any(strcmp(block, ndi.v2.classChain(p)));
else
    % serves carried did_v1 documents (did-schema#556): a v1 document keeps its class blocks (callers ask for daqsystem)
    tf = isstruct(p) && isfield(p, block);
end
end
