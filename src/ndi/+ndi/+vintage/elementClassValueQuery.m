function q = elementClassValueQuery(operation, value)
%ELEMENTCLASSVALUEQUERY The query part that tests a class assertion's value, in either value kind.
%
%   Q = ndi.vintage.elementClassValueQuery(OPERATION, VALUE), e.g.
%   ndi.vintage.elementClassValueQuery('contains_string', 'ndi.probe'),
%   matches a class assertion whose class name, as a term
%   (`term.value.name`) or as text (`text.value.text`, [fixture terms
%   F17-F20] F19, Decided by Jess Haley, 2026-12-01), passes OPERATION
%   with VALUE. Combine it with ndi.vintage.elementClassStatementQuery.
%
%   See also ndi.vintage.elementClassStatementQuery, ndi.vintage.elementClassValue.

arguments
    operation (1,:) char
    value
end
q = ndi.query('term.value.name', operation, value, '') | ...
    ndi.query('text.value.text', operation, value, '');
end
