function roles = rigDerivedRoles(formats)
%RIGDERIVEDROLES Each file kind's epoch file role, for a rig whose roles are not known.
%
%   ROLES = ndi.daq.rigDerivedRoles(FORMATS) is a cell array of the same
%   size as FORMATS (a cell array of format terms, one per kind of the rig's
%   files, in pattern order): each kind's "epoch file role" (EMPTY:0000600),
%   a {node, name} struct, as ndi.daq.rigFormatRole gives it for the kind's
%   format: what the kind's files hold. Which rig part opens a kind does not
%   change its role (Decided by Jess Haley, 2026-12-28 [a file's role is what
%   it holds]; VH-Lab/DID-matlab PR #757 dropped the 2026-12-27 rule "a kind
%   that keeps a v1 id states its owner's role"), so the VH-Lab visual
%   stimulus rig's stimtimes.txt is stimulus events, though v1's navigator
%   reads it.
%
%   ALL OR NONE. When any kind has no role (its format has no row in
%   ndi.daq.rigFormatRole), every entry of ROLES is []: the rig states no
%   role, and ndi.daq.rigClasses reads it by the format precedence, as
%   before the roles. A rig stating roles for only some kinds would be read
%   by role, and its unroled kinds would choose no class. Proposed (not
%   decided).
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-27 [rig file kinds state their role].
%
%   See also ndi.daq.rigFormatRole, ndi.setup.V2.rigFileFormatAssertions,
%   ndi.daq.rigClasses.

arguments
    formats cell
end

n = numel(formats);
roles = cell(1, n);
for k = 1:n
    roles{k} = ndi.daq.rigFormatRole(formats{k});
end
if any(cellfun(@isempty, roles))
    roles = cell(1, n);
end
end
