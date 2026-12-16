function q = idQuery(op, param1, param2)
%IDQUERY A query on a document's id, a flat v2 document's or a carried v1 one's.
%
%   Q = ndi.v2.idQuery(OP, PARAM1) is
%       ndi.query('id', OP, PARAM1, '') | ndi.query('base.id', OP, PARAM1, '')
%   so it finds a flat v2 document, which keeps its id at `id`, and a carried
%   did_v1 document, which keeps it at `base.id`. Q = ndi.v2.idQuery(OP,
%   PARAM1, PARAM2) passes PARAM2 on to both. OP is any ndi.query operation
%   ('exact_string', 'regexp', 'hasfield', ...).
%
%   WHY. Until the flat-layout switch closed, DID-matlab read `base.id` from a
%   flat document's `id` (did-schema docs/plans/did_v2_go_forward_class_audit.md
%   [base.id read through the switch window], Jess Haley, 2026-12-02), so
%   ndi.query('base.id', ...) found both shapes. That read "is removed with the
%   switch" (did-schema#556): a path now reads only the documents that have
%   it. A query that ORs a carried did_v1 path with a flat v2 path is allowed
%   ([a query may join v1 and v2 documents], Jess Haley, 2026-12-02). Any
%   lookup that may be given a carried did_v1 document's id uses this query;
%   a caller that can only find v2 documents queries ndi.query('id', ...)
%   alone ([idQuery for lookups that may see v1 ids], Jess Haley, 2026-12-15,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md).
%
%   DID-matlab answers both halves from its documents.id column, each on a
%   document of its own shape, so the `or` is two primary-key lookups.
%
%   See also ndi.query, ndi.document.idOf, did2.document.idOf.

arguments
    op {mustBeText}
    param1 = ''
    param2 = ''
end

q = ndi.query('id', op, param1, param2) | ndi.query('base.id', op, param1, param2);
end
