function v = valueCell(p, kind, default)
%VALUECELL A document's value cell of one value kind, in either layout and under either name.
%
%   V = ndi.v2.valueCell(P, KIND) is the value cell of value kind KIND
%   ('voltage', 'term', 'formulation', ...) in the document properties P
%   (ndi.v2.props), [] when P holds none; V = ndi.v2.valueCell(P, KIND,
%   DEFAULT) returns DEFAULT instead.
%
%   The cell is read in the field ndi.v2.valueCellName(KIND) names (`value`
%   on did-schema `main`, the kind's own name where the schema names the cell
%   for its kind: [a quantity cell is named for its kind], Jess Haley,
%   2026-12-02), through ndi.v2.blockOf, so in KIND's block of a nested
%   document or at the top level of a flat one (did-schema #414, [flat
%   document layout is the target]). A document that keeps it under the
%   other name (`value`) is read too. The cell holds no data-body flag:
%   that is ndi.v2.isExternal ([external is declared on value, not in the
%   kind cell], 2026-12-03).
%
%   See also ndi.v2.valueCellName, ndi.v2.isExternal, ndi.v2.statementValue.

arguments
    p
    kind {mustBeTextScalar}
    default = []
end

kind = char(kind);
name = ndi.v2.valueCellName(kind);
missing = {'ndi:v2:valueCell:none'};   % a sentinel no stored value equals
v = ndi.v2.blockOf(p, kind, name, missing);
if isequal(v, missing) && ~strcmp(name, 'value')
    v = ndi.v2.blockOf(p, kind, 'value', missing);
end
if isequal(v, missing)
    v = default;
end
end
