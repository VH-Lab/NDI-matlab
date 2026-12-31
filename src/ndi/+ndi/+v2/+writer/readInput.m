function sheets = readInput(rows, more, spec)
%READINPUT A write call's rows as sheets: the one form the writer reads.
%
%   SHEETS = ndi.v2.writer.readInput(ROWS, MORE, SPEC) returns the rows of
%   one write call as a struct array of sheets, `name`, `columns` (a
%   cellstr) and `cells` (a rows x columns cell), the first named 'main'
%   (did-schema docs/plans/did_v2_writer_spec.md sections 7.1 stage 1, 9.3,
%   9.4). A sheet is a table without the table type, so the same shape is a
%   pandas DataFrame in Python.
%
%   ROWS is a MATLAB table (columns are field paths: build it with
%   'VariableNamingRule', 'preserve', as ndi.v2.writer.template does), a
%   struct array in the struct form (ndi.v2.writer.sheetsToStruct), or a
%   sheet struct already. MORE is the list sheets, for a table: a struct
%   array of sheets, or an N x 2 cell {sheetName, table; ...}; [] for none.
%   SPEC (ndi.v2.writer.kindSpec) names the list sheets the struct form
%   expands, and the edge columns of its repeatable edges: a field named
%   as a repeatable edge holds the edge's targets (one id, a cellstr, or a
%   struct array of entries; ndi.v2.writer.structToSheets), never a list
%   of plain values.
%
%   In the struct form with SPEC, a column the template does not declare
%   and that is blank in every row of its sheet is left out, and so is a
%   sheet the template does not declare that holds nothing but its @row
%   and @index: a blank cell is absent (did-schema
%   docs/plans/did_v2_writer_spec.md sections 6.1 and 9.2), and a struct
%   array gives every element every field, so a field one entry has blank
%   (a method parameter's `unit` when the entry has none, its siblings'
%   being `unit.node` and `unit.name`) is no column of the template. A
%   column the template does not declare that holds a value in any row is
%   kept, and the writer refuses it, as it refuses one in a table.
%
%   See also ndi.v2.writer.structToSheets, ndi.v2.writer.plan.

if nargin < 2
    more = [];
end
if nargin < 3
    spec = [];
end
if isSheet(rows)
    sheets = rows;
elseif isa(rows, 'table')
    sheets = tableSheet('main', rows);
elseif isstruct(rows)
    listNames = {};
    edgeLists = struct('column', {}, 'sheet', {});
    valueLists = {};
    if ~isempty(spec)
        listNames = {spec.lists.name};
        if isfield(spec, 'valueCell') && ~isempty(spec.valueCell) && any(strcmp(listNames, spec.valueCell))
            % the value list sheet: one entry stays in the main columns
            valueLists = {spec.valueCell};
        end
        for k = 1:numel(spec.lists)
            cols = spec.lists(k).columns;
            for c = 1:numel(cols)
                if any(strcmp(cols(c).role, {'edge', 'edge_local', 'edge_session'}))
                    edgeLists(end+1) = struct('column', cols(c).path, 'sheet', spec.lists(k).name); %#ok<AGROW>
                end
            end
        end
    end
    sheets = ndi.v2.writer.structToSheets(rows, listNames, edgeLists, valueLists);
    if ~isempty(spec)
        sheets = withoutBlankUndeclared(sheets, spec);
    end
elseif isempty(rows)
    sheets = struct('name', 'main', 'columns', {{}}, 'cells', {cell(0, 0)});
else
    error('ndi:v2:writer:badRows', ...
        'Rows must be a table, a struct array or a sheet struct; they are a %s.', class(rows));
end
if isempty(more)
    return;
end
if iscell(more)
    for k = 1:size(more, 1)
        sheets(end+1) = asSheet(char(more{k, 1}), more{k, 2}); %#ok<AGROW>
    end
elseif isSheet(more)
    sheets = [sheets, reshape(more, 1, [])];
else
    error('ndi:v2:writer:badRows', 'List sheets must be sheet structs or a {name, table} cell.');
end
end

function sheets = withoutBlankUndeclared(sheets, spec)
% the struct form's sheets without the columns (and sheets) SPEC does not
% declare that hold nothing (see the help)
keep = true(1, numel(sheets));
for s = 1:numel(sheets)
    sh = sheets(s);
    if s == 1
        declared = {spec.main.path};
    else
        at = [];
        if ~isempty(spec.lists)
            at = find(strcmp({spec.lists.name}, sh.name), 1);
        end
        if isempty(at)
            declared = {'@row', '@index'};
        else
            declared = [{'@row', '@index'}, {spec.lists(at).columns.path}];
        end
    end
    drop = false(1, numel(sh.columns));
    for c = 1:numel(sh.columns)
        col = sh.columns{c};
        drop(c) = col(1) ~= '@' && ~any(strcmp(declared, col)) && ...
            all(cellfun(@isBlank, sh.cells(:, c)));
    end
    sh.columns = sh.columns(~drop);
    sh.cells = sh.cells(:, ~drop);
    sheets(s) = sh;
    if s > 1 && isempty(at) && all(ismember(sh.columns, {'@row', '@index'}))
        keep(s) = false;
    end
end
sheets = sheets(keep);
end

function tf = isBlank(v)
if ischar(v) || (isstring(v) && isscalar(v))
    tf = isempty(strtrim(char(v)));
elseif isstruct(v)
    tf = isempty(v) || isempty(fieldnames(v));
else
    tf = isempty(v);
end
end

function s = asSheet(name, x)
if isa(x, 'table')
    s = tableSheet(name, x);
elseif isSheet(x)
    s = x;
    s.name = name;
else
    error('ndi:v2:writer:badRows', 'List sheet "%s" must be a table or a sheet struct.', name);
end
end

function s = tableSheet(name, T)
cells = table2cell(T);
for k = 1:numel(cells)
    if isstring(cells{k})
        if isscalar(cells{k}) && ismissing(cells{k})
            cells{k} = '';
        else
            cells{k} = char(cells{k});
        end
    elseif iscell(cells{k}) && isscalar(cells{k})
        cells{k} = cells{k}{1};
    end
end
s = struct('name', name, 'columns', {T.Properties.VariableNames}, 'cells', {cells});
end

function tf = isSheet(x)
tf = isstruct(x) && all(isfield(x, {'name', 'columns', 'cells'})) && ...
    numel(fieldnames(x)) == 3;
end
