function docs = sessionRigConfigurations(S, q)
%SESSIONRIGCONFIGURATIONS A session's acquisition configurations, found through its rigs.
%
%   DOCS = ndi.vintage.sessionRigConfigurations(S, Q) is, where membership
%   is stated (ndi.v2.sessionIsStated), the documents matching the query Q
%   (an acquisition-configuration query, as ndi.session/daqsystem_load
%   builds it) whose `device_id` names a rig that participates in the
%   session S (ndi.vintage.sessionParticipants), searched in S's whole
%   database (database_search_with_dataset): the configuration states no session of its own, and its rig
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
% the session's whole database (ndi.session/database_search_with_dataset:
% not restricted to the session's stated members, which a configuration is
% not); only configurations naming this session's own rigs are kept
docs = S.database_search_with_dataset(q & ndi.vintage.edgeIn('device_id', rigs));
if isempty(docs)
    docs = {};
end
docs = reshape(docs, 1, []);
end
