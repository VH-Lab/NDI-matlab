function name = valueCellName(kind)
%VALUECELLNAME The field that holds a value kind's cell on the loaded schema.
%
%   NAME = ndi.v2.valueCellName(KIND) is the name of the field in which a
%   document of value kind KIND ('mass', 'term', 'formulation', ...) keeps
%   its value cell: 'value' on did-schema `main` today (the role field), and
%   the kind's own name on a schema whose kinds name their cell for the kind
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-02 [a quantity cell is named for its kind]: `mass`,
%   `ph`, `term`). Asked of the schema (DID-matlab's
%   did2.schema.cache/valueCellField, VH-Lab/DID-matlab#593); 'value' when
%   there is no did2 schema cache, it has no valueCellField, or it does not
%   hold KIND.
%
%   See also ndi.v2.valueCell, ndi.v2.isExternal, ndi.v2.layoutPath.

arguments
    kind {mustBeTextScalar}
end

name = 'value';
kind = char(kind);
try
    c = did2.schema.cache.shared();
    if ismethod(c, 'valueCellField') && c.hasClass(kind)
        n = c.valueCellField(kind);
        if ~isempty(n)
            name = char(n);
        end
    end
catch
    % no did2 schema cache: today's name
end
end
