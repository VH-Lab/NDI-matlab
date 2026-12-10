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
% the term kind's cell and the text kind's cell, in the layout the documents
% are stored in (ndi.v2.classFieldQuery, ndi.v2.valueCellName: `term.value.name`
% nested, `term.name` flat with the cell named for its kind; did-schema #414,
% [queries rewritten to flat paths by hand], Jess Haley, 2026-12-02)
q = ndi.v2.classFieldQuery('term', [ndi.v2.valueCellName('term') '.name'], operation, value, '') | ...
    ndi.v2.classFieldQuery('text', [ndi.v2.valueCellName('text') '.text'], operation, value, '');
end
