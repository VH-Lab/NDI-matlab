function q = fieldQuery(path, op, value)
%FIELDQUERY A field query on a V_eta block under its current or its old name.
%
%   Q = ndi.v2.fieldQuery('statement.variable.name', 'exact_string', V) is the
%   ndi.query on that path OR on 'subject_statement.variable.name', the
%   block's name until 2026-10-08 (ndi.v2.vetaAliases on the first segment).
%
%   Q = ndi.v2.fieldQuery({CLASSNAME, FIELDPATH}, OP, V) names the class and
%   the field's flat path apart (Jess Haley, 2026-12-02 [queries rewritten
%   to flat paths by hand]): on a nested schema exactly the query above on
%   [CLASSNAME '.' FIELDPATH]; on a flat schema (ndi.v2.isFlat)
%   ndi.v2.classFieldQuery(CLASSNAME, FIELDPATH, OP, V), the old names not
%   asked for ([no nested v2; layout switch is temporary]). A PATH given as
%   one dotted string is read as written on both layouts.
%
%   See also ndi.v2.termQuery, ndi.v2.isaQuery, ndi.v2.classFieldQuery.

arguments
    path
    op {mustBeText}
    value
end

if iscell(path)
    cls = char(path{1});
    rest = char(path{2});
    if ndi.v2.isFlat()
        q = ndi.v2.classFieldQuery(cls, rest, op, value, '');
        return;
    end
    parts = [{cls}, strsplit(rest, '.')];
else
    parts = strsplit(char(path), '.');
end
names = ndi.v2.vetaAliases(parts{1});
q = [];
for k = 1:numel(names)
    p = strjoin([names(k), parts(2:end)], '.');
    one = ndi.query(p, op, value, '');
    if isempty(q), q = one; else, q = q | one; end
end
end
