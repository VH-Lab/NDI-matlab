function S = toStruct(T, sheets)
%TOSTRUCT A filled-in template table (and its list sheets) in the struct form.
%
%   S = ndi.v2.writer.toStruct(T, SHEETS): T is a template table, SHEETS its
%   list sheets as an N x 2 cell {name, table; ...} or a struct array with
%   `name` and `table` (ndi.v2.writer.template's INFO.sheets); [] for none.
%   S is one struct per row, the field paths expanded into nested fields
%   (s.mass.tolerance.minus), each list placed as an array in place, edges
%   as fields named as their columns (s.entity, s.entity_session), and a
%   control column '@x' as the field `at_x` (did-schema
%   docs/plans/did_v2_writer_spec.md section 9.4). Every write call takes
%   either form.
%
%   See also ndi.v2.writer.toTable, ndi.v2.writer.sheetsToStruct.

if nargin < 2
    sheets = [];
end
if isstruct(sheets) && isfield(sheets, 'table')
    sheets = [{sheets.name}', {sheets.table}'];
end
sh = ndi.v2.writer.readInput(T, sheets);
S = ndi.v2.writer.sheetsToStruct(sh);
end
