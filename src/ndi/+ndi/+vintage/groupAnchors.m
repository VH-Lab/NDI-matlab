function m = groupAnchors(S, epochIds)
%GROUPANCHORS The anchors onto EPOCHIDS that their standing epoch groups give, for the wiring readers.
%
%   M = ndi.vintage.groupAnchors(S, EPOCHIDS) maps each anchor to the member
%   epochs among EPOCHIDS it holds for:
%     - each time document framed by a standing group of them
%       (ndi.vintage.sessionEpochGroupTimes' first output: a migrated
%       wiring is timed by its group's time, [a wiring names its epoch
%       group through its time], Jess Haley, 2026-12-02);
%     - each such group itself (its second output): the frame of a time a
%       wiring carries inline ([a relation carries its own time], Jess
%       Haley, 2026-12-27), as the v2 writer times a wiring by its rig
%       setup's group (ndi.v2.writer.wiringRows). A relation's own times
%       are read with ndi.vintage.relationTimes, and searched with
%       ndi.vintage.timedByAny.
%   sessionEpochGroupTimes' first output stays time documents only.
%
%   See also ndi.vintage.sessionEpochGroupTimes, ndi.vintage.relationTimes.

[m, groups] = ndi.vintage.sessionEpochGroupTimes(S, epochIds);
for g = groups.keys
    if isKey(m, g{1})
        m(g{1}) = unique([m(g{1}), groups(g{1})], 'stable');
    else
        m(g{1}) = groups(g{1});
    end
end
end
