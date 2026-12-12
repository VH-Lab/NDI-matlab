function node = registryNode(name)
%REGISTRYNODE The node did-schema's term registry in use holds for a term name.
%
%   NODE = ndi.migrate.internal.registryNode(NAME) is the node of the term
%   whose name is NAME in the term registry did2.schema.termIndex reads (the
%   did-schema on the path), or '' when that registry holds no such name,
%   holds it with no node (staged), or is not on the path.
%
%   See also ndi.migrate.internal.stimulusKindTerm,
%   ndi.migrate.internal.stimulusSettingTerm.

node = '';
try
    ix = did2.schema.termIndex();
catch
    return;
end
if ~isstruct(ix) || ~isfield(ix, 'present') || ~ix.present
    return;
end
key = did2.schema.termNameKey(char(name));
if isKey(ix.byName, key)
    e = ix.byName(key);
    if strcmp(char(e.name), char(name))
        node = char(e.node);
    end
end
end
