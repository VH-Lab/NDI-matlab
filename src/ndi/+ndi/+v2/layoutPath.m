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
%   See also ndi.v2.classFieldQuery, ndi.v2.isFlat.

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
            path = ndi.v2.fieldName(fieldPath);   % a field renamed with the flat layout
        end
    catch
    end
end
end
