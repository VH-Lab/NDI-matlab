function m = sessionEpochGroupTimes(S, epochIds)
%SESSIONEPOCHGROUPTIMES ndi.vintage.epochGroupTimes over a session's database.
%
%   M = ndi.vintage.sessionEpochGroupTimes(S, EPOCHIDS): the times framed by a
%   standing group one of EPOCHIDS is member_of, mapped to those member
%   epochs ([a wiring names its epoch group through its time], Jess Haley,
%   2026-12-02; DID-matlab #484). Two searches: the epochs' `member_of`
%   relations, then the times framed by their groups. On a schema without
%   the time model no group frames a time, so nothing is searched and M is
%   empty: today's readers do exactly what they did.
%
%   See also ndi.vintage.epochGroupTimes.
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
epochIds = reshape(cellstr(epochIds), 1, []);
epochIds = epochIds(~cellfun(@isempty, epochIds));
if isempty(epochIds) || ~did2.schema.cache.shared().hasTimeModel()
    return;
end
rels = S.database_search(ndi.query('', 'isa', 'directed_relation', '') & ...
    ndi.vintage.edgeIn('child_id', epochIds));
groups = {};
for k = 1:numel(rels)
    dr = ndi.v2.blockStruct(rels{k}.document_properties, 'directed_relation');
    if ~isempty(dr) && isfield(dr, 'relation') && isstruct(dr.relation) ...
            && isfield(dr.relation, 'node') && strcmpi(char(dr.relation.node), 'RO:0002350')
        groups = [groups, ndi.vintage.edgeTargets(rels{k}, 'parent_id')]; %#ok<AGROW>
    end
end
groups = reshape(unique(groups(~cellfun(@isempty, groups)), 'stable'), 1, []);
if isempty(groups)
    return;
end
% Where membership is stated a time framed by a group of epochs is in the
% group's sessions, the group's coming from the walk of its member epochs
% ([the walk fills in only; group-framed statements], Jess Haley,
% 2026-12-11, item 2; DID-matlab deriveSessionMembership, VIA frame), so a
% session-scoped search finds it (TestSessionFolderWiring
% testAWiringFramedByItsEpochGroupIsInTheSession). The search still runs
% over the session's whole database (database_search_with_dataset), as it
% did before that rule was built (341d7b54d): the groups searched for are
% this session's epochs' own, so the answer is the same. As before on a
% schema that stores the session.
q = ndi.query('', 'isa', 'time_reference', '') & ndi.vintage.edgeIn('frame_id', groups);
if ndi.v2.sessionIsStated() && ismethod(S, 'database_search_with_dataset')
    times = S.database_search_with_dataset(q);
else
    times = S.database_search(q);
end
m = ndi.vintage.epochGroupTimes([reshape(rels, 1, []), reshape(times, 1, [])], epochIds);
end
