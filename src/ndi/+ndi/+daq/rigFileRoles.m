function R = rigFileRoles()
%RIGFILEROLES The epoch file roles a rig's file kinds can state.
%
%   R = ndi.daq.rigFileRoles() is a struct array, one row per value of the
%   "epoch file role" condition (EMPTY:0000600) of a rig device's epoch file
%   format assertions, with fields `name` and `node`. ndi.daq.rigClasses
%   matches a stated role to a row by node only.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-27 [rig file kinds state their role]: "an 'epoch file
%   role' variable (a new EMPTY term) with one term from a closed list:
%   recorded signals, probe map, stimulus parameters, stimulus events, clock
%   synchronization, other." The nodes are the closed `values` list of the
%   `epoch file role` row of did-schema's condition_bindings
%   (schemas/registry/binding_registry_meta.json, did-schema #678; the terms
%   are empty-ontology #77). The decision's "other" is NCIT:C17649 Other,
%   which the binding row's notes call proposed, not decided.
%
%   See also ndi.daq.rigClasses, ndi.daq.rigFileFormats.

R = struct('name', { ...
    'recorded signals', 'probe map', 'stimulus parameters', 'stimulus events', ...
    'clock synchronization', 'Other'}, ...
    'node', { ...
    'EMPTY:0000601', 'EMPTY:0000602', 'EMPTY:0000603', 'EMPTY:0000604', ...
    'EMPTY:0000605', 'NCIT:C17649'});
end
