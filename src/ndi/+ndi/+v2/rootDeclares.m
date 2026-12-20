function tf = rootDeclares(name)
%ROOTDECLARES Does the loaded v2 schema's root class declare the field NAME?
%
%   TF = ndi.v2.rootDeclares(NAME) is true when the root class of the schema
%   did2.schema.cache has loaded (ndi.v2.rootClassName: `document`) declares
%   a field NAME, false otherwise, and false with no schema loaded. A writer
%   of a v2 body by hand (ndi.migrate.internal.etaShape) uses it to write a
%   root field only where the schema has it, as did2.build does: `version`
%   (did-schema [documents are versioned], Jess Haley, 2026-12-18).
%
%   See also ndi.v2.rootClassName, ndi.migrate.internal.etaShape.
arguments
    name {mustBeTextScalar}
end
persistent memoOwner memoNames
tf = false;
c = [];
try
    c = did2.schema.cache.shared();
catch
end
if isempty(c)
    return;
end
if isempty(memoOwner) || ~isvalid(memoOwner) || memoOwner ~= c
    memoNames = {};
    try
        def = c.getClass(ndi.v2.rootClassName());
        f = def.fields;
        if isstruct(f)
            memoNames = {f.name};
        elseif iscell(f)
            memoNames = cellfun(@(x) char(x.name), f, 'UniformOutput', false);
        end
    catch
        memoNames = {};
    end
    memoOwner = c;
end
tf = any(strcmp(memoNames, char(name)));
end
