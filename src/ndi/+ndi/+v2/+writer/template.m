function [T, info] = template(spec)
%TEMPLATE An empty template table for one kind of row, and its column information.
%
%   [T, INFO] = ndi.v2.writer.template(SPEC) returns, for SPEC
%   (ndi.v2.writer.kindSpec), an empty MATLAB table T whose variables are
%   the main sheet's columns (did-schema docs/plans/did_v2_writer_spec.md
%   section 9.1), and INFO:
%     columns   the column records (ndi.v2.writer.columns): path, declared
%               type, required, allowed values, documentation, derived from
%               (section 9.5)
%     sheets    struct array, one per list sheet: `name` (the field path),
%               `parent`, `table` (empty, its columns), `columns` (records)
%     spec      SPEC
%   T.Properties.UserData.ndi_writer_spec is SPEC, so a filled-in T can be
%   written with no further argument (ndi.entity.create(dataset, T)): it
%   carries what the template fixed (the entity type, the variable, the
%   relation), which are not columns. In Python the same goes in
%   DataFrame.attrs.
%
%   The template is generated when asked for, from the loaded schema; it is
%   not stored. Its look as a spreadsheet (layout, colours, help text) is
%   mockups to Jess Haley: this is the data such a layout is drawn from.
%
%   See also ndi.v2.writer.kindSpec, ndi.entity.template, ndi.v2.writer.toStruct.

T = emptyTable({spec.main.path});
T.Properties.UserData = struct('ndi_writer_spec', spec);
sheets = struct('name', {}, 'parent', {}, 'table', {}, 'columns', {});
for k = 1:numel(spec.lists)
    sheets(end+1) = struct('name', spec.lists(k).name, 'parent', spec.lists(k).parent, ...
        'table', emptyTable({spec.lists(k).columns.path}), 'columns', spec.lists(k).columns); %#ok<AGROW>
end
info = struct('columns', spec.main, 'sheets', sheets, 'spec', spec);
end

function T = emptyTable(names)
T = cell2table(cell(0, numel(names)));
T.Properties.VariableNames = names;
end
