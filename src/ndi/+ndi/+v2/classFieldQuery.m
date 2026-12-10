function q = classFieldQuery(className, fieldPath, op, param1, param2)
%CLASSFIELDQUERY An ndi.query on a field of one class, in the layout its documents are stored in.
%
%   Q = ndi.v2.classFieldQuery(CLASSNAME, FIELDPATH, OP, PARAM1, PARAM2) is
%
%     nested schema (did-schema `main` today), or CLASSNAME not a V_eta class
%     (a did_v1 class, stored nested on either layout):
%         ndi.query([CLASSNAME '.' FIELDPATH], OP, PARAM1, PARAM2)
%     flat schema (ndi.v2.isFlat) and CLASSNAME a V_eta class:
%         ndi.query('', 'isa', CLASSNAME, '') & ndi.query(FIELDPATH, OP, PARAM1, PARAM2)
%
%   FIELDPATH is the field's FLAT path: the field and anything inside it
%   ('local_identifier', 'method.term.node', 'value.name'), never the class
%   block. So a call site names the class and the flat path separately, and
%   reads the same on both layouts.
%
%   WHY BY HAND, PER CALL SITE. Decided by Jess Haley, 2026-12-02 [queries
%   rewritten to flat paths by hand] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Waltham-Data-Science/did-schema#414):
%   no automatic rewrite of query paths and no OR of nested and flat paths;
%   every query in code is rewritten by hand to its flat path (with `isa`
%   where needed), found by a census. A path's first segment cannot be read
%   as a class automatically: nested 'method.term' is a method document's
%   term, while flat 'method.term' is an interaction's inline method. The
%   caller says which.
%
%   THE `isa`. A nested '<class>.<field>' matches only documents that hold
%   the <class> block, which are exactly the documents of that class (or a
%   subclass). The flat form keeps that meaning with `isa <class>`, so the
%   rewrite returns the same documents. ([shared-name query allowed], Jess
%   Haley, 2026-12-01, allows a shared-name query with no `isa`; these call
%   sites asked for one class, so they keep it.)
%
%   A field renamed for the flat layout is named by its old (nested) name
%   and written under its flat name on a flat schema: the first segment of
%   FIELDPATH goes through ndi.v2.flatFieldName(CLASSNAME, ...), so
%   ('entity', 'type.node') is 'entity_type.node' flat ([timestamps,
%   entity_type and text_kind], Jess Haley, 2026-12-01) and ('value',
%   'data_body') is 'external' ([data_body flag is external]). The class is
%   the one the caller names, never guessed from the path.
%
%   See also ndi.v2.isFlat, ndi.v2.fieldQuery, ndi.v2.blockQuery,
%   ndi.v2.termQuery, ndi.v2.vocabQuery.

arguments
    className {mustBeTextScalar}
    fieldPath {mustBeTextScalar}
    op {mustBeTextScalar}
    param1 = ''
    param2 = ''
end

className = char(className);
fieldPath = char(fieldPath);
if ndi.v2.isFlat() && isVetaClass(className)
    q = ndi.query('', 'isa', className, '') & ...
        ndi.query(flatPath(className, fieldPath), char(op), param1, param2);
else
    q = ndi.query([className '.' fieldPath], char(op), param1, param2);
end
end

function tf = isVetaClass(className)
% a class the loaded v2 schema holds (did2.schema.cache/hasClass); a did_v1
% class name (subject, element) is not one, and its documents stay nested
tf = false;
try
    tf = logical(did2.schema.cache.shared().hasClass(className));
catch
end
end

function p = flatPath(className, fieldPath)
% FIELDPATH with its first segment under its flat name (ndi.v2.flatFieldName)
parts = strsplit(fieldPath, '.');
parts{1} = ndi.v2.flatFieldName(className, parts{1});
p = strjoin(parts, '.');
end
