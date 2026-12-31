function [m, groups] = sessionEpochGroupTimes(S, epochIds)
%SESSIONEPOCHGROUPTIMES ndi.vintage.epochGroupTimes over a session's database.
%
%   M = ndi.vintage.sessionEpochGroupTimes(S, EPOCHIDS): the times framed by a
%   standing group one of EPOCHIDS is member_of, mapped to those member
%   epochs ([a wiring names its epoch group through its time], Jess Haley,
%   2026-12-02; DID-matlab #484). Two searches: the epochs' `member_of`
%   relations, then the times framed by their groups. On a schema without
%   the time model no group frames a time, so nothing is searched and M is
%   empty: today's readers do exactly what they did. M holds time documents
%   only.
%
%   [M, GROUPS] = ndi.vintage.sessionEpochGroupTimes(S, EPOCHIDS) also gives
%   GROUPS, each standing group one of EPOCHIDS is member_of mapped to those
%   member epochs: the frame of a time a relation carries inline ([a
%   relation carries its own time], Jess Haley, 2026-12-27), as the v2
%   writer times a wiring by its rig setup's group (ndi.v2.writer.wiringRows;
%   read with ndi.vintage.relationTimes). The wiring readers take both as
%   anchors onto the epoch (ndi.vintage.groupAnchors).
%
%   See also ndi.vintage.epochGroupTimes.
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
groups = containers.Map('KeyType', 'char', 'ValueType', 'any');
epochIds = reshape(cellstr(epochIds), 1, []);
epochIds = epochIds(~cellfun(@isempty, epochIds));
if isempty(epochIds) || ~did2.schema.cache.shared().hasTimeModel()
    return;
end
rels = S.database_search(ndi.query('', 'isa', 'directed_relation', '') & ...
    ndi.vintage.edgeIn('child_id', epochIds));
groupIds = {};
for k = 1:numel(rels)
    dr = ndi.v2.blockStruct(rels{k}.document_properties, 'directed_relation');
    if ~isempty(dr) && isfield(dr, 'relation') && isstruct(dr.relation) ...
            && isfield(dr.relation, 'node') && strcmpi(char(dr.relation.node), 'RO:0002350')
        groupIds = [groupIds, ndi.vintage.edgeTargets(rels{k}, 'parent_id')]; %#ok<AGROW>
    end
end
groupIds = reshape(unique(groupIds(~cellfun(@isempty, groupIds)), 'stable'), 1, []);
if isempty(groupIds)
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
q = ndi.query('', 'isa', 'time_reference', '') & ndi.vintage.edgeIn('frame_id', groupIds);
if ndi.v2.sessionIsStated() && ismethod(S, 'database_search_with_dataset')
    times = S.database_search_with_dataset(q);
else
    times = S.database_search(q);
end
m = ndi.vintage.epochGroupTimes([reshape(rels, 1, []), reshape(times, 1, [])], epochIds);
% GROUPS: each group itself, mapped to its member epochs among EPOCHIDS: the frame
% of a time a relation carries inline ([a relation carries its own time],
% Jess Haley, 2026-12-27), as the v2 writer times a wiring by its rig
% setup's group (ndi.v2.writer.wiringRows; ndi.vintage.relationTimes)
for k = 1:numel(rels)
    dr = ndi.v2.blockStruct(rels{k}.document_properties, 'directed_relation');
    if isempty(dr) || ~isfield(dr, 'relation') || ~isstruct(dr.relation) ...
            || ~isfield(dr.relation, 'node') || ~strcmpi(char(dr.relation.node), 'RO:0002350')
        continue;
    end
    children = ndi.vintage.edgeTargets(rels{k}, 'child_id');
    children = children(ismember(children, epochIds));
    for g = reshape(ndi.vintage.edgeTargets(rels{k}, 'parent_id'), 1, [])
        if isempty(g{1}) || isempty(children); continue; end
        if isKey(groups, g{1})
            groups(g{1}) = unique([groups(g{1}), reshape(children, 1, [])], 'stable');
        else
            groups(g{1}) = reshape(children, 1, []);
        end
    end
end
end
