function ids = sessionParticipants(S)
%SESSIONPARTICIPANTS The entities that "participate in" a session: its stated subjects and rigs.
%
%   IDS = ndi.vintage.sessionParticipants(S) is the cellstr of the ids of the
%   entities that are the child of a "participates in" (RO:0000056)
%   `directed_relation` whose parent is the session S (an ndi.session),
%   found by one search of S. Empty on a schema that stores the session,
%   where no such relation is written.
%
%   Decided by Jess Haley, 2026-12-11 (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): [every subject states its
%   session] (a subject's relation to each session it belongs to) and [every
%   rig states its session] ("NDI's lookup of a session's rigs reads it":
%   ndi.vintage.sessionRigConfigurations, read by
%   ndi.session/daqsystem_load).
%
%   See also ndi.setup.V2.sessionParticipation,
%   ndi.vintage.sessionRigConfigurations.

arguments
    S
end
ids = {};
if ~ndi.v2.sessionIsStated()
    return;
end
q = ndi.query('', 'isa', 'directed_relation', '') & ...
    ndi.v2.vocabQuery({'directed_relation', 'relation'}, 'relation', {'participates_in'}) & ...
    ndi.query('', 'depends_on', 'parent_id', S.id());
rels = S.database_search(q);
for k = 1:numel(rels)
    ids = [ids, ndi.vintage.edgeTargets(rels{k}, 'child_id')]; %#ok<AGROW>
end
ids = unique(ids, 'stable');
end
