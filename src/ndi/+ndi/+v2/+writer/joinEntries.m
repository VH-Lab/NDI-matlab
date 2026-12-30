function x = joinEntries(entries)
%JOINENTRIES The entries of one list sheet, as the field they fill.
%
%   X = ndi.v2.writer.joinEntries(ENTRIES) joins the entries of one row's
%   list sheet (a cell array, in @index order) into the value of the field
%   the sheet fills, as did2.build takes it:
%     structs (conditions, method parameters, axes)  a struct array
%     logical scalars (a logical value's `logical`)  a logical row vector
%     numeric scalars (a covariate's `along`)        a double row vector
%     anything else (text: global_identifiers)       the cell array
%   [] for no entries. A list of booleans or numbers given as a cell was
%   refused by did2.build ('"logical(1).logical" must be true/false, got
%   cell'); a list that mixes kinds stays a cell, for the builder to refuse.
%
%   See also ndi.v2.writer.plan.

if isempty(entries)
    x = [];
elseif all(cellfun(@isstruct, entries))
    x = entries{1};
    for k = 2:numel(entries)
        x = appendStruct(x, entries{k});
    end
elseif all(cellfun(@(v) islogical(v) && isscalar(v), entries))
    x = reshape([entries{:}], 1, []);
elseif all(cellfun(@(v) isnumeric(v) && isscalar(v), entries))
    x = reshape(cellfun(@double, entries), 1, []);
else
    x = entries;
end
end

function list = appendStruct(list, e)
names = union(fieldnames(list), fieldnames(e));
for k = 1:numel(names)
    if ~isfield(list, names{k})
        [list.(names{k})] = deal([]);
    end
    if ~isfield(e, names{k})
        e.(names{k}) = [];
    end
end
list(end+1) = orderfields(e, list(1));
end
