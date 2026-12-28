function [role, T] = rigFormatRole(format)
%RIGFORMATROLE The epoch file role of a rig file kind in a given format, for a rig whose roles are not known.
%
%   ROLE = ndi.daq.rigFormatRole(FORMAT) is the {node, name} "epoch file
%   role" (EMPTY:0000600; a row of ndi.daq.rigFileRoles) of a file kind
%   whose format term is FORMAT (a struct with `node`, or a name), matched by
%   node only ([formats are matched by node]); [] when FORMAT has no node or
%   no row here.
%
%   [ROLE, T] = ndi.daq.rigFormatRole(...) also returns the table, a struct
%   array with fields `format_node`, `format_name` and `role` (a {node, name}
%   struct). [~, T] = ndi.daq.rigFormatRole() returns the table alone.
%
%   The role is what the kind's files hold, the same on every rig (Decided
%   by Jess Haley, 2026-12-28 [a file's role is what it holds]: a file
%   kind's role names what the file holds, not which v1 part opens it). NDI
%   writes it when it states a rig whose roles nobody stated
%   (ndi.daq.rigDerivedRoles, used by ndi.daq.system/statedDocuments), the
%   way DID-matlab's migration does for a v1 rig: VH-Lab/DID-matlab PR #757
%   (head cc171ef1), did2.convert.rigFileFormat, which returns a role per v1
%   file kind. DID's table is keyed by v1 file pattern; every pattern there
%   of one format has the same role, so NDI keys it by format. The two must
%   stay equal: ndi.unittest.daq.TestRigFileRoleDerivation pins this table
%   to DID's rows, written out there.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-27 [rig file kinds state their role]: "each epoch file
%   format assertion of a rig gets a second condition, an 'epoch file role'
%   variable (a new EMPTY term) with one term from a closed list: recorded
%   signals, probe map, stimulus parameters, stimulus events, clock
%   synchronization, other." Proposed (not decided), as PR #757 lists them:
%   NewStim stimulus parameters, and the recorded-signals and probe-map
%   rows (what each file holds; no decision line names them). The image formats
%   (MPEG-4, TIFF; ndi.daq.rigFormats) have no row: DID-matlab's table has
%   none, so no role is guessed for them.
%
%   See also ndi.daq.rigDerivedRoles, ndi.daq.rigFileRoles, ndi.daq.rigFormats.

arguments
    format = []
end

R = ndi.daq.rigFileRoles();
r = @(node) struct('node', node, 'name', R(strcmp({R.node}, node)).name);
recorded = r('EMPTY:0000601');
probeMap = r('EMPTY:0000602');
stimulusParameters = r('EMPTY:0000603');
stimulusEvents = r('EMPTY:0000604');
clock = r('EMPTY:0000605');
row = @(node, name, role) struct('format_node', node, 'format_name', name, 'role', role);
T = [ ...
    row('EMPTY:0000549', 'Intan RHD format', recorded), ...
    row('openminds:contentTypes/application_vnd.spike2.sonpy.son', ...
        'application/vnd.spike2.sonpy.son', recorded), ...
    row('EMPTY:0000556', 'Dabrowska lab MAT layout', recorded), ...
    row('EMPTY:0000551', 'VH-Lab channel grouping format', probeMap), ...
    row('EMPTY:0000552', 'NDI epoch probe map format', probeMap), ...
    row('EMPTY:0000585', 'NewStim stimulus record MAT layout', stimulusParameters), ...
    row('EMPTY:0000553', 'VH-Lab stimulus trigger times format', stimulusEvents), ...
    row('EMPTY:0000554', 'VH-Lab vertical blanking times format', stimulusEvents), ...
    row('EMPTY:0000555', 'linear clock mapping text format', clock), ...
    row('EMPTY:0000550', 'VH-Lab reference list format', probeMap) ...
    ];

role = [];
node = '';
if isstruct(format) && isscalar(format) && isfield(format, 'node') && ~isempty(format.node)
    node = char(format.node);
end
if isempty(node)
    return;
end
k = find(strcmp({T.format_node}, node), 1);
if ~isempty(k)
    role = T(k).role;
end
end
