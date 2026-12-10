function path = layoutPath(className, fieldPath)
%LAYOUTPATH The stored path of a field of class CLASSNAME, in the layout its documents use.
%
%   PATH = ndi.v2.layoutPath(CLASSNAME, FIELDPATH) is [CLASSNAME '.'
%   FIELDPATH] on a nested schema (did-schema `main` today) or for a class
%   that is not a V_eta class (a did_v1 class, stored nested on either
%   layout), and FIELDPATH on a flat schema (ndi.v2.isFlat) for a V_eta
%   class. FIELDPATH is the field's flat path. For the value reads that name
%   paths (ndi.session/database_search_values, database_search_json), as
%   ndi.v2.classFieldQuery is for queries: the call site names the class and
%   the flat path apart (Jess Haley, 2026-12-02 [queries rewritten to flat
%   paths by hand]).
%
%   A field renamed for the flat layout is named by its old (nested) name
%   and written under its flat name on a flat schema: the first segment of
%   FIELDPATH goes through ndi.v2.flatFieldName(CLASSNAME, ...), so
%   ('entity', 'type.node') is 'entity_type.node' flat ([timestamps,
%   entity_type and text_kind], Jess Haley, 2026-12-01) and ('value',
%   'data_body') is 'external' ([data_body flag is external]). The class is
%   the one the caller names, never guessed from the path.
%
%   See also ndi.v2.classFieldQuery, ndi.v2.isFlat, ndi.v2.flatFieldName.

arguments
    className {mustBeTextScalar}
    fieldPath {mustBeTextScalar}
end

className = char(className);
fieldPath = char(fieldPath);
path = [className '.' fieldPath];
if ndi.v2.isFlat()
    try
        if did2.schema.cache.shared().hasClass(className)
            parts = strsplit(fieldPath, '.');
            parts{1} = ndi.v2.flatFieldName(className, parts{1});
            path = strjoin(parts, '.');
        end
    catch
    end
end
end
