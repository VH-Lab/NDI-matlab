function sheets = structToSheets(S, listNames, edgeLists, valueLists)
%STRUCTTOSHEETS The struct form of a write call's rows, as sheets.
%
%   SHEETS = ndi.v2.writer.structToSheets(S, LISTNAMES, EDGELISTS): S is a
%   struct array, one element per row, with the field paths expanded into
%   nested fields (s.mass.tolerance.minus) and lists as arrays in place
%   (did-schema docs/plans/did_v2_writer_spec.md section 9.4). A field whose
%   path is in LISTNAMES is a list (a struct array, or a cell of values for a
%   list of plain values): each entry becomes a row of the sheet of that
%   name, with `@row` (the main row's at_row label, else its number) and
%   `@index` (its position). A list inside a list entry (a fit coefficient's
%   `statistics`: its full path, 'model_fit.coefficients.statistics', in
%   LISTNAMES) goes to the sheet of that path, its `@row` the number of the
%   entry's row on the outer sheet.
%   EDGELISTS (struct array `column`, `sheet`) names the edge columns of a
%   repeatable edge: a cellstr there gives one target per entry, the first
%   in the main sheet and the rest on the edge's sheet.
%   VALUELISTS (cellstr, default {}) names the value list sheets
%   (ndi.v2.writer.columns): a value given as one struct stays in the main
%   sheet's columns, as before; a struct array or a cell of entries goes
%   to the sheet, one row per entry.
%
%   Builder's choice: in the struct form a control column is a field named
%   `at_<name>` (at_row, at_reason, at_file, at_format, at_data, at_index): a
%   MATLAB field name cannot start with '@'. Its value is the cell as given
%   (a struct in at_data is not expanded). A Python dict uses '@row' itself.
%
%   See also ndi.v2.writer.sheetsToStruct, ndi.v2.writer.readInput.

if nargin < 2
    listNames = {};
end
if nargin < 3
    edgeLists = struct('column', {}, 'sheet', {});
end
if nargin < 4
    valueLists = {};
end
main = struct('name', 'main', 'columns', {{}}, 'cells', {cell(numel(S), 0)});
extra = struct('name', {}, 'columns', {}, 'cells', {});
for r = 1:numel(S)
    lab = r;   % list rows point at the main row's @row label, or its number
    if isfield(S, 'at_row') && ~isempty(S(r).at_row)
        lab = S(r).at_row;
    end
    [pairs, lists] = flatten(S(r), '', listNames, valueLists);
    for p = 1:size(pairs, 1)
        col = pairs{p, 1};
        val = pairs{p, 2};
        e = find(strcmp({edgeLists.column}, col), 1);
        if ~isempty(e) && iscell(val)
            for k = 2:numel(val)
                extra = addRow(extra, edgeLists(e).sheet, {'@row', '@index', col}, {lab, k, val{k}});
            end
            if isempty(val)
                val = '';
            else
                val = val{1};
            end
        end
        main = setCell(main, r, col, val);
    end
    for l = 1:numel(lists)
        extra = addEntries(extra, lists(l).name, lists(l).value, lab, listNames);
    end
end
sheets = [main, extra];
end

function extra = addEntries(extra, name, entries, lab, listNames)
% the entries of list NAME, each a row of its sheet with @row LAB; a list
% inside an entry (a fit coefficient's statistics, its path in LISTNAMES)
% goes to its own sheet, its @row the number of the entry's row on this
% sheet (did-schema docs/plans/did_v2_writer_spec.md section 9.3)
prefix = [name '.'];
inner = listNames(strncmp(listNames, prefix, numel(prefix)));
inner = cellfun(@(x) x(numel(prefix)+1:end), inner, 'UniformOutput', false);
for k = 1:numel(entries)
    if iscell(entries)
        ent = entries{k};
    else
        ent = entries(k);
    end
    lists = struct('name', {}, 'value', {});
    if isstruct(ent)
        [ep, lists] = flatten(ent, '', inner);
        names = [{'@row', '@index'}, ep(:, 1)'];
        vals = [{lab, k}, ep(:, 2)'];
    else
        names = {'@row', '@index', 'value'};
        vals = {lab, k, ent};
    end
    extra = addRow(extra, name, names, vals);
    at = find(strcmp({extra.name}, name), 1);
    rowNumber = size(extra(at).cells, 1);
    for l = 1:numel(lists)
        extra = addEntries(extra, [prefix lists(l).name], lists(l).value, rowNumber, listNames);
    end
end
end

function [pairs, lists] = flatten(s, prefix, listNames, valueLists)
if nargin < 4
    valueLists = {};
end
pairs = cell(0, 2);
lists = struct('name', {}, 'value', {});
names = fieldnames(s);
for k = 1:numel(names)
    n = names{k};
    v = s.(n);
    col = n;
    if isempty(prefix) && strncmp(n, 'at_', 3)
        col = ['@' n(4:end)];
    end
    path = col;
    if ~isempty(prefix)
        path = [prefix '.' col];
    end
    if any(strcmp(path, listNames)) && ~(any(strcmp(path, valueLists)) && isstruct(v) && isscalar(v))
        lists(end+1) = struct('name', path, 'value', {v}); %#ok<AGROW>
    elseif col(1) == '@'
        % a control column's cell is its value as given (@data holds a
        % struct, ndi.v2.writer.sampledData), never expanded into columns
        pairs(end+1, :) = {path, v}; %#ok<AGROW>
    elseif isstruct(v) && isscalar(v)
        [p2, l2] = flatten(v, path, listNames);
        pairs = [pairs; p2]; %#ok<AGROW>
        lists = [lists, l2]; %#ok<AGROW>
    else
        pairs(end+1, :) = {path, v}; %#ok<AGROW>
    end
end
end

function sh = setCell(sh, r, col, val)
c = find(strcmp(sh.columns, col), 1);
if isempty(c)
    sh.columns{end+1} = col;
    sh.cells(:, end+1) = {[]};
    c = numel(sh.columns);
end
sh.cells{r, c} = val;
end

function sheets = addRow(sheets, name, cols, vals)
at = find(strcmp({sheets.name}, name), 1);
if isempty(at)
    sheets(end+1) = struct('name', name, 'columns', {{}}, 'cells', {cell(0, 0)});
    at = numel(sheets);
end
sh = sheets(at);
r = size(sh.cells, 1) + 1;
% one empty row as wide as the columns: `sh.cells(r, :) = {[]}` on a new
% sheet's 0 x 0 cell makes it 1 x 1, one cell wider than its columns
sh.cells = [sh.cells; cell(1, numel(sh.columns))];
for k = 1:numel(cols)
    sh = setCell(sh, r, cols{k}, vals{k});
end
sheets(at) = sh;
end
