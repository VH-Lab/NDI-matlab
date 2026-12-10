function f = rootSchemaFile(schemaPath)
%ROOTSCHEMAFILE The file of a schema set's root class: base.json, or document.json after the switch.
%
%   F = ndi.v2.rootSchemaFile(SCHEMAPATH) is ndi.v2.schemaFile(SCHEMAPATH,
%   'base.json') when the set holds that file (did-schema `main`, and every
%   schema before the flat switch), else ndi.v2.schemaFile(SCHEMAPATH,
%   'document.json') when it holds that one (did-schema #414: the root class
%   is `document` and base.json is deleted; Decided by Jess Haley,
%   2026-11-30 [flat document layout is the target]). When it holds neither,
%   the base.json path, so a caller's isfile() check behaves as before.
%   Read by file, as ndi.v2.sessionIdIsEdge is, so it works before the
%   schema cache is loaded; ndi.v2.rootClassName asks the loaded cache.
%
%   See also ndi.v2.schemaFile, ndi.v2.rootClassName, ndi.v2.sessionIdIsEdge.

arguments
    schemaPath
end
f = ndi.v2.schemaFile(schemaPath, 'base.json');   % any layout ([schema folders by family])
if ~isfile(f)
    g = ndi.v2.schemaFile(schemaPath, 'document.json');
    if isfile(g)
        f = g;
    end
end
end
