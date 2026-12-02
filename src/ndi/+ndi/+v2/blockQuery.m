function q = blockQuery(path, op, param1, param2)
%BLOCKQUERY An ndi.query on a block field under every name the block has had.
%
%   Q = ndi.v2.blockQuery(PATH, OP, PARAM1, PARAM2) is ndi.query(PATH, OP,
%   PARAM1, PARAM2) ORed with the same query on each other name of PATH's
%   first part: a block renamed 2026-10-08 (ndi.v2.vetaAliases), and for an
%   entity class merged into `entity` that day (ndi.v2.entityTypesFor) the
%   `entity` block, so 'subject.local_identifier' also matches
%   'entity.local_identifier'.
%
%   Q = ndi.v2.blockQuery({CLASSNAME, FIELDPATH}, OP, PARAM1, PARAM2) names
%   the class and the field's flat path apart (rewritten by hand, Jess
%   Haley, 2026-12-02 [queries rewritten to flat paths by hand]). On a
%   nested schema it is exactly the query above on [CLASSNAME '.' FIELDPATH].
%   On a flat schema (ndi.v2.isFlat) each name is laid out by
%   ndi.v2.classFieldQuery: a V_eta class (`entity`) as `isa` plus the flat
%   path, a did_v1 class (`subject`) nested as stored; the names a block
%   had before 2026-10-08 are not asked for, since no nested v2 document
%   exists on a flat schema ([no nested v2; layout switch is temporary]).
%   A PATH given as one dotted string is read as written on both layouts.
%
%   See also ndi.v2.blockOf, ndi.v2.isaQuery, ndi.v2.classFieldQuery.

arguments
    path
    op {mustBeText}
    param1
    param2 = ''
end

[cls, rest, split] = splitPath(path);
restParts = strsplit(rest, '.');
if isempty(rest), restParts = {}; end
names = ndi.v2.vetaAliases(cls);
flat = split && ndi.v2.isFlat();
if flat
    names = names(1);   % the current name; the pre-2026-10-08 names were nested v2
end
if ~isempty(ndi.v2.entityTypesFor(cls))
    names{end+1} = 'entity';
end
q = [];
for k = 1:numel(names)
    if flat
        one = ndi.v2.classFieldQuery(names{k}, rest, op, param1, param2);
    else
        one = ndi.query(strjoin([names(k), restParts], '.'), op, param1, param2);
    end
    if isempty(q), q = one; else, q = q | one; end
end
end

function [cls, rest, split] = splitPath(path)
% {CLASSNAME, FIELDPATH} (split by the caller), or one dotted string
split = iscell(path);
if split
    cls = char(path{1});
    rest = char(path{2});
    return;
end
parts = strsplit(char(path), '.');
cls = parts{1};
rest = strjoin(parts(2:end), '.');
end
