function [d, blk] = inlineTime(p)
%INLINETIME A document's own inline time, as a time_reference would hold it.
%
%   [D, BLK] = ndi.v2.inlineTime(P) reads P, a document's properties
%   (struct, ndi.document or did2 document). When P is an interaction or a
%   directed_relation whose time is inline (its own `time_reference` block,
%   no shared `time_reference_id`), BLK is that block and D is a
%   time_reference-shaped struct: document_class `time_reference`, the block
%   as `time_reference`, and P's frame_id, origin_id and clock_owner_id
%   edges as its depends_on. D is read as a time_reference document would
%   be (ndi.v2.timeOf, ndi.v2.timeClock). Otherwise D and BLK are [].
%
%   An interaction's time is shared or inline and names its frame ([an
%   interaction's time is shared or inline, and names its frame], Jess
%   Haley, 2026-12-10); a directed relation's time is too ([a relation
%   carries its own time], Jess Haley, 2026-12-27: "A directed_relation can
%   carry an inline time as an interaction does"; did-schema
%   schemas/did_v2/relation/directed_relation.json `time_reference`,
%   `frame_id`, `origin_id`, `clock_owner_id`). A relation still has one
%   time: this, or its shared time_reference_id, never both ([a directed
%   relation has one time]).
%
%   A frame alone, with no `time_reference` block, is not read as a time
%   here, as for an interaction before (DID-matlab did2.convert.originRelation:
%   "a frame alone is not a time"); ndi.v2.relationEpoch reads a relation's
%   frame either way.
%
%   See also ndi.v2.timeOf, ndi.v2.timeClock, ndi.v2.relationEpoch.

d = [];
blk = [];
if isempty(p)
    return;
end
p = ndi.v2.props(p);
if ~isstruct(p) || ~isscalar(p) || ~isfield(p, 'document_class')
    return;
end
if ~isempty(ndi.v2.edgeIds(p, 'time_reference_id'))
    return;   % a shared time: read the time document it names
end
chain = ndi.v2.classChain(p);
if any(strcmp(chain, 'interaction'))
    owner = 'interaction';
elseif any(strcmp(chain, 'directed_relation'))
    owner = 'directed_relation';
else
    return;
end
b = ndi.v2.blockOf(p, owner, 'time_reference', []);   % either layout
if ~isstruct(b) || isempty(b)
    return;
end
blk = b(1);
e = struct('name', {}, 'value', {});
for n = {'frame_id', 'origin_id', 'clock_owner_id'}
    for id = ndi.v2.edgeIds(p, n{1})
        e(end+1) = struct('name', n{1}, 'value', id{1}); %#ok<AGROW>
    end
end
d = struct('document_class', struct('class_name', 'time_reference'), ...
    'time_reference', blk, 'depends_on', e);
end
