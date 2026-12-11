function docs = sessionRigConfigurations(S, q)
%SESSIONRIGCONFIGURATIONS A session's acquisition configurations, found through its rigs.
%
%   DOCS = ndi.vintage.sessionRigConfigurations(S, Q) is, where membership
%   is stated (ndi.v2.sessionIsStated), the documents matching the query Q
%   (an acquisition-configuration query, as ndi.session/daqsystem_load
%   builds it) whose `device_id` names a rig that participates in the
%   session S (ndi.vintage.sessionParticipants), searched in S's whole
%   database: the configuration states no session of its own, and its rig
%   does (did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by
%   Jess Haley, 2026-12-11 [every rig states its session]: "a session's
%   epochs are found through its rigs ... NDI's lookup of a session's rigs
%   reads it"). {} on any other schema, or when no rig participates.
%
%   See also ndi.session/daqsystem_load, ndi.vintage.sessionParticipants.

arguments
    S
    q
end
docs = {};
if ~ndi.v2.sessionIsStated()
    return;
end
rigs = ndi.vintage.sessionParticipants(S);
if isempty(rigs)
    return;
end
docs = S.database.search(q & ndi.vintage.edgeIn('device_id', rigs));
if isempty(docs)
    docs = {};
end
docs = reshape(docs, 1, []);
end
