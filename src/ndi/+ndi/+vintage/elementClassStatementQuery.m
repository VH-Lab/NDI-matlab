function q = elementClassStatementQuery()
%ELEMENTCLASSSTATEMENTQUERY The query that finds a migrated element's class assertions, in either value kind.
%
%   Q = ndi.vintage.elementClassStatementQuery() matches an `assertion`
%   under the element class variable (ndi.vintage.elementClassQuery: the
%   node EMPTY:0000401 "software class", or the old name 'ndi element
%   class') whose value is a TERM or TEXT:
%
%     term   the class name as `term.value(1).name`: every element migrated
%            before [fixture terms F17-F20] (Decided by Jess Haley,
%            2026-12-01, did-schema docs/plans/did_v2_go_forward_class_audit.md);
%     text   the class name as `text.value(1).text`: F19 of that decision
%            ("a kept element class name is a text assertion"), built by
%            VH-Lab/DID-matlab#568 (+migrators_j/element.m).
%
%   Combine it with an entity edge (ndi.v2.entityQuery) as the readers do;
%   read the value with ndi.vintage.elementClassValue.
%
%   See also ndi.vintage.elementClassQuery, ndi.vintage.elementClassValue,
%   ndi.vintage.elementClassValueQuery.

q = (ndi.v2.statementQuery('assertion', 'term') | ndi.v2.statementQuery('assertion', 'text')) ...
    & ndi.vintage.elementClassQuery();
end
