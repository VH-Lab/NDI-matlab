function ids = relationTimes(rel)
%RELATIONTIMES The times a relation is timed by, stored apart or carried inline.
%
%   IDS = ndi.vintage.relationTimes(REL) is a cellstr row of what REL (an
%   ndi.document or a struct of document properties) is timed by, as the
%   wiring readers match them against an epoch's anchors:
%     - the targets of its `time_reference_id` edges: a time stored apart
%       (a migrated wiring is timed by its epoch group's time document,
%       DID-matlab resolveEpochProbemap, [a wiring names its epoch group
%       through its time], Jess Haley, 2026-12-02);
%     - the targets of its `frame_id` edges: the frame of the time it
%       carries inline ([a relation carries its own time], Jess Haley,
%       2026-12-27). The v2 writer's wiring rows (ndi.v2.writer.wiringRows,
%       epoch sync and the native v2 ingest) time a wiring this way, framed
%       by its rig setup's epoch group, so the group itself is the anchor
%       (ndi.vintage.sessionEpochGroupTimes lists each group beside the
%       times it frames).
%
%   See also ndi.vintage.wiringIndex, ndi.vintage.wiredDeviceString,
%   ndi.vintage.sessionEpochGroupTimes.

ids = [reshape(ndi.vintage.edgeTargets(rel, 'time_reference_id'), 1, []), ...
    reshape(ndi.vintage.edgeTargets(rel, 'frame_id'), 1, [])];
ids = unique(ids(~cellfun(@isempty, ids)), 'stable');
end
