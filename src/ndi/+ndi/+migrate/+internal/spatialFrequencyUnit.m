function u = spatialFrequencyUnit(name)
%SPATIALFREQUENCYUNIT A stimulus's spatial frequency unit, as a term when it is registered.
%
%   U = ndi.migrate.internal.spatialFrequencyUnit(NAME), NAME 'cycles per
%   degree' or 'cycles per pixel', is the {node, name} term when did-schema's
%   term registry in use holds NAME with a node
%   (ndi.migrate.internal.registryNode), else NAME alone, as the recipes
%   wrote it before the units were minted.
%
%   did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-11 [Hartley gratings and spatial frequency units] (2): "cycles per
%   degree" and "cycles per pixel" become new EMPTY units (registered as
%   EMPTY:0000576 and EMPTY:0000577 on the switch branch). A registered term
%   written by name only is refused by DID's T19 check
%   (did2:build:unregisteredTerm, "... is registered with node ...; give the
%   node").
%
%   See also ndi.migrate.internal.gratingRecipe,
%   ndi.migrate.internal.stimulusRecipe,
%   ndi.migrate.internal.hartleyBasisGratings.

arguments
    name {mustBeTextScalar}
end

name = char(name);
node = ndi.migrate.internal.registryNode(name);
if isempty(node)
    u = name;
else
    u = struct('node', node, 'name', name);
end
end
