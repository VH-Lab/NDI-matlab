function roles = rigDerivedRoles(formats, owners)
%RIGDERIVEDROLES Each file kind's epoch file role, for a rig whose roles are not known.
%
%   ROLES = ndi.daq.rigDerivedRoles(FORMATS) is a cell array of the same
%   size as FORMATS (a cell array of format terms, one per kind of the rig's
%   files, in pattern order): each kind's "epoch file role" (EMPTY:0000600),
%   a {node, name} struct, as ndi.daq.rigFormatRole gives it for the kind's
%   format.
%
%   ROLES = ndi.daq.rigDerivedRoles(FORMATS, OWNERS) also takes OWNERS, a
%   cellstr of the same size: '' for a kind no rig part reads, or the part
%   that reads it, 'reader', 'navigator' (the kind read as the epoch probe
%   map) or 'metadata' (a kind a metadata reader reads). A kind with an
%   owner takes that owner's role: the reader's kind recorded signals, the
%   navigator's kind probe map, a metadata reader's kind stimulus
%   parameters. This is VH-Lab/DID-matlab PR #757's did2.convert.rigPlan:
%   "A kind whose assertion keeps a v1 id takes the role of that v1
%   document: the reader's kind is recorded signals, the navigator's
%   probe-map kind probe map, a metadata reader's kind stimulus parameters
%   ... every other kind keeps its own role from did2.convert.rigFileFormat"
%   (so on the VH-Lab visual stimulus rig, whose navigator reads
%   stimtimes.txt as its probe map, that kind is probe map, not stimulus
%   events). The caller places the owners the way rigPlan places the v1 ids
%   (ndi.daq.system/statedDocuments).
%
%   ALL OR NONE. When any kind has no role (its format has no row in
%   ndi.daq.rigFormatRole and no owner gives it one), every entry of ROLES
%   is []: the rig states no role, and ndi.daq.rigClasses reads it by the
%   format precedence, as before the roles. A rig stating roles for only
%   some kinds would be read by role, and its unroled kinds would choose no
%   class. Proposed (not decided).
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-27 [rig file kinds state their role].
%
%   See also ndi.daq.rigFormatRole, ndi.setup.V2.rigFileFormatAssertions,
%   ndi.daq.rigClasses.

arguments
    formats cell
    owners cell = {}
end

n = numel(formats);
if ~isempty(owners) && numel(owners) ~= n
    error('ndi:daq:rigDerivedRoles:sizes', '%d formats but %d owners.', n, numel(owners));
end
R = ndi.daq.rigFileRoles();
pick = @(node) struct('node', node, 'name', R(strcmp({R.node}, node)).name);
roles = cell(1, n);
for k = 1:n
    owner = '';
    if ~isempty(owners) && ~isempty(owners{k})
        owner = char(owners{k});
    end
    switch owner
        case 'reader'
            roles{k} = pick('EMPTY:0000601');
        case 'navigator'
            roles{k} = pick('EMPTY:0000602');
        case 'metadata'
            roles{k} = pick('EMPTY:0000603');
        case ''
            roles{k} = ndi.daq.rigFormatRole(formats{k});
        otherwise
            error('ndi:daq:rigDerivedRoles:owner', ...
                'Kind %d: the owner %s is not reader, navigator or metadata.', k, owner);
    end
end
if any(cellfun(@isempty, roles))
    roles = cell(1, n);
end
end
