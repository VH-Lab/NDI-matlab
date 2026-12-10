function v = elementClassValue(doc)
%ELEMENTCLASSVALUE The class name a migrated element's class assertion holds, in either value kind.
%
%   V = ndi.vintage.elementClassValue(DOC) is the class name (char) of the
%   class assertion DOC (an ndi.document, a did2/did document, or its
%   properties struct), '' when it holds none:
%
%     1. `term.value(1).name`: an assertion with a term value, as every
%        element migrated before [fixture terms F17-F20] holds it;
%     2. else `text.value(1).text`: an assertion with a text value, F19 of
%        [fixture terms F17-F20] (Decided by Jess Haley, 2026-12-01,
%        did-schema docs/plans/did_v2_go_forward_class_audit.md: "a kept
%        element class name is a text assertion"; VH-Lab/DID-matlab#568).
%
%   Either value may be a struct array or a cell (a JSON round trip makes
%   either); the first element is read, as ndi.vintage.elementTypeOf reads
%   term.value(1).
%
%   See also ndi.vintage.elementClassStatementQuery, ndi.vintage.objectClass,
%   ndi.vintage.elementFields.

v = '';
if isa(doc, 'did.document')
    p = doc.document_properties;
else
    try
        p = ndi.v2.props(doc);
    catch
        return;
    end
end
if ~isstruct(p) || isempty(p)
    return;
end
p = p(1);
v = firstOf(p, 'term', 'name');
if isempty(v)
    v = firstOf(p, 'text', 'text');
end
end

function v = firstOf(p, blk, field)
% the text at p.(blk).value(1).(field), '' when there is none
v = '';
% the value cell of kind BLK in either layout and under either name
% (ndi.v2.valueCell: `value` in its block, or the cell named for its kind at
% the top level of a flat document; did-schema #414)
x = ndi.v2.valueCell(p, blk, []);
if isempty(x)
    return;
end
if iscell(x)
    if isempty(x); return; end
    x = x{1};
end
if ~isstruct(x) || isempty(x) || ~isfield(x, field)
    return;
end
x = x(1).(field);
if iscell(x)
    if isempty(x); return; end
    x = x{1};
end
if ischar(x) || (isstring(x) && isscalar(x))
    v = char(x);
end
end
