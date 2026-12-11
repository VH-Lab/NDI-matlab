function docs = sessionConfigurations(S, q)
%SESSIONCONFIGURATIONS A session's acquisition configurations matching a query, on either schema.
%
%   DOCS = ndi.vintage.sessionConfigurations(S, Q) is S.database_search(Q)
%   (Q an acquisition-configuration query, ndi.vintage.isaQuery('daqsystem')
%   or ndi.vintage.acquisitionConfigurationQuery() with more terms) and,
%   where membership is stated (ndi.v2.sessionIsStated), also the
%   configurations matching Q of the rigs that participate in S
%   (ndi.vintage.sessionRigConfigurations), each once: a configuration
%   states no session of its own, so the session search alone misses it
%   ([every rig states its session], Jess Haley, 2026-12-11: "a session's
%   epochs are found through its rigs ... NDI's lookup of a session's rigs
%   reads it"). On a schema that stores the session it is exactly
%   S.database_search(Q).
%
%   DOCS is a 1-by-N cell of ndi.document.
%
%   INTERIM: the readers that find a session's configurations by another
%   route (ndi.vintage.rigSystems, ndi.vintage.ingestedArchive,
%   ndi.vintage.ingestedEpochs' system reads) use this lookup until [DAQ
%   setup is statements about the rig] lands, when a rig's DAQ setup is read
%   from statements about the rig instead.
%
%   See also ndi.vintage.sessionRigConfigurations, ndi.session/daqsystem_load.

arguments
    S
    q
end
docs = S.database_search(q);
if isempty(docs)
    docs = {};
end
docs = reshape(docs, 1, []);
more = ndi.vintage.sessionRigConfigurations(S, q);
if isempty(more)
    return;
end
have = cellfun(@(d) char(d.id()), docs, 'UniformOutput', false);
for k = 1:numel(more)
    id = char(more{k}.id());
    if ~any(strcmp(have, id))
        docs{end+1} = more{k}; %#ok<AGROW>
        have{end+1} = id; %#ok<AGROW>
    end
end
end
