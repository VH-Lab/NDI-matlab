function node = registryNode(name)
%REGISTRYNODE The node did-schema's term registry in use holds for a term name.
%
%   NODE = ndi.migrate.internal.registryNode(NAME) is the node of the term
%   whose name is NAME in the term registry did2.schema.termIndex reads (the
%   did-schema on the path), or '' when that registry holds no such name,
%   holds it with no node (staged), or is not on the path. A name two
%   registered rows share (did-schema did_v2_go_forward_class_audit.md [one
%   name per term, per value list], Jess Haley, 2026-12-31) has no one node:
%   NODE is '' for it too (ndi.v2.termsNamed).
%
%   See also ndi.v2.termsNamed, ndi.migrate.internal.stimulusKindTerm,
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
rows = ndi.v2.termsNamed(char(name), ix);
if isscalar(rows) && strcmp(char(rows{1}.name), char(name))
    node = char(rows{1}.node);
end
end
