function [p, rest] = part(kind, label, rows, varargin)
%PART One input table of a write call, with the kind of row it holds.
%
%   [P, REST] = ndi.v2.writer.part(KIND, LABEL, ROWS, 'Name', value, ...)
%   returns the part struct ndi.v2.writer.run takes (`label`, `spec`,
%   `rows`, `sheets`) and REST, the name-value pairs it did not use. The
%   spec is, in order: 'Spec' given; ROWS's UserData.ndi_writer_spec (a
%   table made by a template); or made by ndi.v2.writer.kindSpec from
%     entity     'Type'
%     statement  'Direction', 'ValueKind', 'Variable', 'Data' (the @data
%                column; default: true when the rows give @data, at_data)
%     relation   'Relation'
%     time_reference  (nothing: a shared moment's template has no choices)
%     undirected_relation  'Relation'
%     method, coordinate_system, clock_alignment  (nothing)
%     value      'ValueKind' (a standalone value)
%   'Sheets' gives the list sheets (an N x 2 cell {name, table}, or the
%   template INFO.sheets).
%
%   See also ndi.v2.writer.run, ndi.v2.batch.

names = {'Spec', 'Sheets', 'Type', 'Direction', 'ValueKind', 'Variable', 'Relation', 'Data'};
o = struct('Spec', [], 'Sheets', [], 'Type', '', 'Direction', '', 'ValueKind', '', ...
    'Variable', '', 'Relation', '', 'Data', []);
rest = {};
for k = 1:2:numel(varargin)
    n = char(varargin{k});
    hit = find(strcmpi(names, n), 1);
    if isempty(hit)
        rest = [rest, varargin(k:k+1)]; %#ok<AGROW>
    else
        o.(names{hit}) = varargin{k+1};
    end
end
spec = o.Spec;
if isempty(spec) && isa(rows, 'table') && isstruct(rows.Properties.UserData) ...
        && isfield(rows.Properties.UserData, 'ndi_writer_spec')
    spec = rows.Properties.UserData.ndi_writer_spec;
end
if isempty(spec)
    switch kind
        case 'entity'
            spec = ndi.v2.writer.kindSpec('entity', o.Type);
        case 'statement'
            if isempty(o.Direction)
                error('ndi:v2:writer:noSpec', ['Statement rows need their template: a table made by ' ...
                    'ndi.statement.template, or ''Direction'' and ''ValueKind''.']);
            end
            data = o.Data;
            if isempty(data)
                % rows that give @data (at_data) get the @data column, as
                % do rows that give its body's @fill_value (at_fill_value),
                % so a fill value with no array is refused by name
                data = (isstruct(rows) && (isfield(rows, 'at_data') || isfield(rows, 'at_fill_value'))) || ...
                    (isa(rows, 'table') && any(ismember({'@data', '@fill_value'}, rows.Properties.VariableNames)));
            end
            spec = ndi.v2.writer.kindSpec('statement', o.Direction, o.ValueKind, 'Variable', o.Variable, ...
                'Data', logical(data));
        case 'relation'
            spec = ndi.v2.writer.kindSpec('relation', o.Relation);
        case 'undirected_relation'
            spec = ndi.v2.writer.kindSpec('undirected_relation', o.Relation);
        case {'time_reference', 'method', 'coordinate_system', 'clock_alignment'}
            spec = ndi.v2.writer.kindSpec(kind);
        case 'value'
            if isempty(o.ValueKind)
                error('ndi:v2:writer:noSpec', ['Standalone value rows need their template: a table ' ...
                    'made by ndi.v2.writer.template(ndi.v2.writer.kindSpec(''value'', KIND)), or ''ValueKind''.']);
            end
            spec = ndi.v2.writer.kindSpec('value', o.ValueKind);
    end
end
if ~strcmp(spec.kind, kind)
    error('ndi:v2:writer:wrongKind', 'These rows were made for %s rows, not %s rows.', spec.kind, kind);
end
sheets = o.Sheets;
if isstruct(sheets) && isfield(sheets, 'table')
    sheets = [{sheets.name}', {sheets.table}'];
end
p = struct('label', label, 'spec', spec, 'rows', {rows}, 'sheets', {sheets});
end
