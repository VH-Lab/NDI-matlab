function shapes = bindingShapes(row)
%BINDINGSHAPES The class/value-kind pairings of one subject_statement_bindings row.
%
%   SHAPES = ndi.v2.writer.bindingShapes(ROW) returns, for ROW (one row of
%   did-schema binding_registry_meta.json `subject_statement_bindings`, as
%   jsondecode gives it), a 1xN struct array with fields
%     class       a 1xK cellstr: the statement classes of the pairing
%     value_kind  the value kind those classes take (char; '' if not given)
%
%   A row pairs its classes with one value kind (top-level `class` and
%   `value_kind`: one shape), or lists its pairings in `shapes`, never both
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-26 [shared variables are split by measurement];
%   Waltham-Data-Science/did-schema#644, #648: neural response EMPTY:0000398
%   is a harmonic component on a calculation and a tuning curve on the
%   tuning calculators). Both forms are read, so a registry with either
%   works. A row with neither gives no shapes.
%
%   See also ndi.v2.writer.bindingShape, ndi.v2.writer.context.

arguments
    row
end

shapes = struct('class', {}, 'value_kind', {});
if ~isstruct(row) || ~isscalar(row)
    return;
end
if isfield(row, 'shapes') && ~isempty(row.shapes)
    list = row.shapes;
    if isstruct(list)
        list = num2cell(list);   % jsondecode: a struct array when the shapes' fields agree
    end
    for k = 1:numel(list)
        if isstruct(list{k}) && isscalar(list{k})
            shapes(end+1) = oneShape(list{k}); %#ok<AGROW>
        end
    end
elseif isfield(row, 'class') || isfield(row, 'value_kind')
    shapes = oneShape(row);
end
end

function s = oneShape(x)
cls = {};
if isfield(x, 'class') && ~isempty(x.class)
    cls = reshape(cellstr(x.class), 1, []);
end
vk = '';
if isfield(x, 'value_kind') && ~isempty(x.value_kind)
    vk = char(x.value_kind);
end
s = struct('class', {cls}, 'value_kind', vk);
end
