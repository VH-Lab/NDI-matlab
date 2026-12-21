function [T, sheets] = toTable(S, spec)
%TOTABLE Rows in the struct form as a template table and its list sheets.
%
%   [T, SHEETS] = ndi.v2.writer.toTable(S, SPEC) is the inverse of
%   ndi.v2.writer.toStruct: T has one row per element of S and one variable
%   per field path; SHEETS is an N x 2 cell {name, table} of the list
%   sheets, each with `@row` (the row number) and `@index`. SPEC
%   (ndi.v2.writer.kindSpec, optional) names which fields are lists, and is
%   kept as T.Properties.UserData.ndi_writer_spec; without it only a
%   field holding a struct array of more than one element, or a cell, is a
%   list.
%
%   See also ndi.v2.writer.toStruct, ndi.v2.writer.structToSheets.

if nargin < 2
    spec = [];
end
listNames = {};
edgeLists = struct('column', {}, 'sheet', {});
if ~isempty(spec)
    sh = ndi.v2.writer.readInput(S, [], spec);
else
    listNames = guessLists(S, '');
    sh = ndi.v2.writer.structToSheets(S, listNames, edgeLists);
end
T = asTable(sh(1));
if ~isempty(spec)
    T.Properties.UserData = struct('ndi_writer_spec', spec);
end
sheets = cell(numel(sh) - 1, 2);
for k = 2:numel(sh)
    sheets(k-1, :) = {sh(k).name, asTable(sh(k))};
end
end

function T = asTable(sh)
T = cell2table(sh.cells);
if isempty(sh.cells)
    T = cell2table(cell(0, numel(sh.columns)));
end
T.Properties.VariableNames = sh.columns;
end

function names = guessLists(S, prefix)
names = {};
if isempty(S)
    return;
end
f = fieldnames(S);
for k = 1:numel(f)
    p = f{k};
    if ~isempty(prefix)
        p = [prefix '.' f{k}];
    end
    for r = 1:numel(S)
        v = S(r).(f{k});
        if (isstruct(v) && numel(v) > 1) || iscell(v)
            names{end+1} = p; %#ok<AGROW>
            break;
        elseif isstruct(v) && isscalar(v)
            names = [names, guessLists(v, p)]; %#ok<AGROW>
            break;
        end
    end
end
names = unique(names, 'stable');
end
