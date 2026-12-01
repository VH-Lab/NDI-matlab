function q = carriedV1Query()
%CARRIEDV1QUERY A search for the documents carried whole as v1 in a v2 database.
%
%   Q = ndi.vintage.carriedV1Query() is an ndi.query matching the documents
%   whose document_class.schema_version is 'did_v1': the stamp a v1 document
%   is stored under in a v2 database without v2 validation (Decided by Jess
%   Haley, 2026-10-25 [document stamps]; did2.schema.isV1Stamp with
%   'Explicit', true; ndi.migrate.internal.carryUnchangedAsV1 and
%   ndi.migrate.internal.carryFinalDependents write it).
%
%   ndi.vintage.linkedElements and ndi.vintage.elementLinkKind use it for
%   Decided by Jess Haley, 2026-11-30 [a carried v1 document naming a
%   device is a link] (did-schema docs/plans/did_v2_go_forward_class_audit.md).
%
%   See also ndi.vintage.linkedElements, ndi.database.fun.v1DocumentCount.

q = ndi.query('document_class.schema_version', 'exact_string', 'did_v1', '');
end
