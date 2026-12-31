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
%   expands.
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
