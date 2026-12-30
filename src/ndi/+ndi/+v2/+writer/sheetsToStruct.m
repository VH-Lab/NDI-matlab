function S = sheetsToStruct(sheets)
%SHEETSTOSTRUCT Sheets as the struct form: one struct per main row.
%
%   S = ndi.v2.writer.sheetsToStruct(SHEETS) is the inverse of
%   ndi.v2.writer.structToSheets: one struct per row of the 'main' sheet,
%   its column paths expanded into nested fields, each list sheet's rows
%   placed, in `@index` order, as a struct array (or a cell of values, for a
%   `value` sheet) at the sheet's path under the main row its `@row` names
%   (the row's `@row` label, or its number). A control column '@x' becomes
%   the field `at_x`. Empty cells are left out. A list inside a list entry
%   (a sheet whose name extends another list sheet's: a fit coefficient's
%   'model_fit.coefficients.statistics') is placed in the entry its `@row`
%   names, the number of that entry's row on the outer sheet.
%
%   See also ndi.v2.writer.structToSheets, ndi.v2.writer.toStruct.

main = sheets(strcmp({sheets.name}, 'main'));
if isempty(main)
    error('ndi:v2:writer:noMainSheet', 'There is no sheet named "main".');
end
main = main(1);
n = size(main.cells, 1);
rowsC = repmat({struct()}, 1, n);
labels = cell(1, n);
for r = 1:n
    labels{r} = sprintf('%d', r);
    for c = 1:numel(main.columns)
        v = main.cells{r, c};
        if isBlank(v)
            continue;
        end
        if strcmp(main.columns{c}, '@row')
            labels{r} = labelText(v);
        end
        rowsC{r} = place(rowsC{r}, fieldPath(main.columns{c}), v);
    end
end
names = {sheets.name};
outer = cellfun(@(x) outerSheet(names, x), names, 'UniformOutput', false);
for k = 1:numel(sheets)
    sh = sheets(k);
    if strcmp(sh.name, 'main') || ~isempty(outer{k})
        continue;   % a list inside a list entry is placed in its entry
    end
    rc = find(strcmp(sh.columns, '@row'), 1);
    for r = 1:n
        mine = [];
        for q = 1:size(sh.cells, 1)
            if ~isempty(rc) && strcmp(labelText(sh.cells{q, rc}), labels{r})
                mine(end+1) = q; %#ok<AGROW>
            end
        end
        if isempty(mine)
            continue;
        end
        rowsC{r} = place(rowsC{r}, fieldPath(sh.name), listOf(sheets, outer, k, mine));
    end
end
S = struct([]);
for r = 1:n
    S = appendStruct(S, rowsC{r});
end
S = reshape(S, [], 1);
end

function list = listOf(sheets, outer, k, mine)
% rows MINE of sheet K, in @index order, as the list they fill: a struct
% array, or a cell of values for a `value` sheet; each entry with the lists
% inside it (the sheets whose outer sheet is K, their @row the entry's row
% number on sheet K) placed in it
sh = sheets(k);
ic = find(strcmp(sh.columns, '@index'), 1);
if ~isempty(ic)
    idx = cellfun(@(x) indexOf(x), sh.cells(mine, ic));
    [~, o] = sort(idx);
    mine = mine(o);
end
valueOnly = isequal(setdiff(sh.columns, {'@row', '@index'}), {'value'});
if valueOnly
    vc = find(strcmp(sh.columns, 'value'), 1);
    list = sh.cells(mine, vc)';
    return;
end
inner = find(strcmp(outer, sh.name));
list = struct([]);
for q = 1:numel(mine)
    e = struct();
    for c = 1:numel(sh.columns)
        if any(strcmp(sh.columns{c}, {'@row', '@index'})) || isBlank(sh.cells{mine(q), c})
            continue;
        end
        e = place(e, fieldPath(sh.columns{c}), sh.cells{mine(q), c});
    end
    for j = inner
        in = sheets(j);
        rc = find(strcmp(in.columns, '@row'), 1);
        if isempty(rc)
            continue;
        end
        rows = find(cellfun(@(x) strcmp(labelText(x), sprintf('%d', mine(q))), in.cells(:, rc)))';
        if ~isempty(rows)
            e = place(e, fieldPath(in.name(numel(sh.name)+2:end)), listOf(sheets, outer, j, rows));
        end
    end
    list = appendStruct(list, e);
end
end

function o = outerSheet(names, name)
% the sheet NAME is a list inside the entries of: the longest other sheet
% name that is a prefix of NAME ('' for none, and for the main sheet)
o = '';
for k = 1:numel(names)
    c = names{k};
    if ~strcmp(c, 'main') && numel(c) > numel(o) && strncmp(name, [c '.'], numel(c) + 1)
        o = c;
    end
end
end

function parts = fieldPath(col)
if col(1) == '@'
    parts = {['at_' col(2:end)]};
else
    parts = strsplit(col, '.');
end
end

function s = place(s, parts, v)
if numel(parts) == 1
    s.(parts{1}) = v;
    return;
end
inner = struct();
if isfield(s, parts{1}) && isstruct(s.(parts{1}))
    inner = s.(parts{1});
end
s.(parts{1}) = place(inner, parts(2:end), v);
end

function list = appendStruct(list, e)
if isempty(list)
    list = e;
    return;
end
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

function t = labelText(v)
if ischar(v)
    t = strtrim(v);
elseif isnumeric(v) && isscalar(v)
    t = sprintf('%d', v);
else
    t = '';
end
end

function i = indexOf(x)
if isnumeric(x) && isscalar(x)
    i = double(x);
elseif ischar(x)
    i = str2double(x);
else
    i = Inf;
end
if isnan(i)
    i = Inf;
end
end

function tf = isBlank(x)
tf = isempty(x) || (ischar(x) && isempty(strtrim(x))) || (isnumeric(x) && isscalar(x) && isnan(x));
end
