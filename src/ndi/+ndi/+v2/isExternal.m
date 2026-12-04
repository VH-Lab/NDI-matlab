function tf = isExternal(p)
%ISEXTERNAL True when a statement's or value document's value is in data bodies.
%
%   TF = ndi.v2.isExternal(P): P is document properties (ndi.v2.props). The
%   flag is `value`'s: `external` true (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-01 [data_body flag is external]; declared on `value`, at the top
%   level of a flat document beside the kind cell, never in it: 2026-12-03
%   [external is declared on value, not in the kind cell]), or today's
%   `data_body` true (did-schema `main`). Read through ndi.v2.blockOf, so in
%   `value`'s block of a nested document or at the top level of a flat one.
%
%   See also ndi.v2.valueCell, ndi.v2.statementValue.

arguments
    p
end

tf = false;
for f = {'external', 'data_body'}
    d = ndi.v2.blockOf(p, 'value', f{1}, false);
    if (islogical(d) || isnumeric(d)) && ~isempty(d) && logical(d(1))
        tf = true;
        return;
    end
end
end
