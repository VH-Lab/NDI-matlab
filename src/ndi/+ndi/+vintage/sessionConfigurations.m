function docs = sessionConfigurations(S, q, inSessionQ)
%SESSIONCONFIGURATIONS A session's acquisition configurations matching a query, in-session or through its rigs.
%
%   DOCS = ndi.vintage.sessionConfigurations(S, Q) is S.database_search(Q)
%   (the configurations the session's own search finds) followed by
%   ndi.vintage.sessionRigConfigurations(S, Q) (where membership is stated:
%   the configurations whose `device_id` names a rig that participates in
%   S), each document once, in that order. This is the lookup
%   ndi.session/daqsystem_load makes; the readers that find a session's
%   acquisition configurations by another route (ndi.vintage.rigSystems,
%   ndi.vintage.ingestedArchive, ndi.vintage.ingestedEpochs) use it so they
%   find the same configurations daqsystem_load does.
%
%   DOCS = ndi.vintage.sessionConfigurations(S, Q, INSESSIONQ) adds the
%   query INSESSIONQ (a session scope, as ndi.v2.sessionScopeQuery gives it)
%   to the session's own search only; the rigs' configurations state no
%   session, so it is not added to theirs.
%
%   INTERIM. On a schema where membership is stated, an acquisition
%   configuration states no session of its own (did-schema
%   did_v2_go_forward_class_audit.md [every rig states its session], Jess
%   Haley, 2026-12-11): it is found only through the rig it configures. That
%   lookup is combined here with the in-session search until [DAQ setup is
%   statements about the rig] lands, when a rig's DAQ setup is read from
%   statements about the rig and this helper is replaced by that read.
%
%   See also ndi.vintage.sessionRigConfigurations, ndi.session/daqsystem_load.

arguments
    S
    q
    inSessionQ = []
end
if isempty(inSessionQ)
    docs = S.database_search(q);
else
    docs = S.database_search(q & inSessionQ);
end
if isempty(docs)
    docs = {};
end
docs = reshape(docs, 1, []);
more = ndi.vintage.sessionRigConfigurations(S, q);
if isempty(more)
    return;
end
have = cellfun(@(d) char(d.id()), docs, 'UniformOutput', false);
for i = 1:numel(more)
    id = char(more{i}.id());
    if ~any(strcmp(have, id))
        docs{end+1} = more{i}; %#ok<AGROW>
        have{end+1} = id; %#ok<AGROW>
    end
end
end
