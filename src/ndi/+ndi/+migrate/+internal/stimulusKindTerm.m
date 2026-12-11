function t = stimulusKindTerm(name)
%STIMULUSKINDTERM A stimulus kind term ({node, name}) as the term registry in use holds it.
%
%   T = ndi.migrate.internal.stimulusKindTerm(NAME) is the {node, name}
%   struct of the stimulus kind term NAME ("grating", "dense noise", "grid
%   square flash", "shape movie", "blank screen") when did-schema's term
%   registry in use (did2.schema.termIndex) holds NAME with a node, and NAME
%   itself (char) when it does not (did-schema main before those terms are
%   registered, or no registry on the path). The node is read from the
%   registry, not written here, so the recipes write the registered term on
%   any did-schema that registers it and the name alone on one that does not.
%
%   The terms: did-schema did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-11 [stimulus kinds defined] (EMPTY:0000572-0000575) and
%   [one grating kind], [grating defined; stims.mat start; four parents] (1)
%   (EMPTY:0000584), minted in empty-ontology #63.
%
%   See also ndi.migrate.internal.registryNode,
%   ndi.migrate.internal.stimulusTermCheck.

node = ndi.migrate.internal.registryNode(name);
if isempty(node)
    t = char(name);
else
    t = struct('node', node, 'name', char(name));
end
end
