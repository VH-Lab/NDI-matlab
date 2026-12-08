function m = epochGroupTimes(docs, epochIds)
%EPOCHGROUPTIMES The times framed by a standing group of epochs, and the epochs each is for.
%
%   M = ndi.vintage.epochGroupTimes(DOCS, EPOCHIDS) reads the cell DOCS
%   (ndi.documents or document-property structs) and returns a
%   containers.Map from the id of every time framed by a group that one of
%   EPOCHIDS is `member_of` (RO:0002350) to those member epochs (a cellstr,
%   in EPOCHIDS order).
%
%   [a wiring names its epoch group through its time] and [one epoch group
%   per distinct epoch set] (Decided by Jess Haley, 2026-12-02, did-schema
%   did_v2_go_forward_class_audit.md; DID-matlab #484 W1, W2): on the time
%   model, a probe's `connected to` wiring recorded once for several epochs
%   is timed by a time whose frame_id is the standing group of those epochs
%   (DID-matlab did2.convert.resolveEpochProbemap groupWirings). A reader
%   looking for an epoch's wirings takes these times as anchors onto the
%   epoch, beside the epoch's own. Today's shape has no such group: M is
%   empty.
%
%   See also ndi.vintage.sessionEpochGroupTimes, ndi.vintage.wiringIndex.
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
epochIds = reshape(cellstr(epochIds), 1, []);
if isempty(docs) || isempty(epochIds)
    return;
end
membersOf = containers.Map('KeyType', 'char', 'ValueType', 'any');   % group -> member epochs
for k = 1:numel(docs)
    p = ndi.v2.props(docs{k});
    dr = ndi.v2.blockStruct(p, 'directed_relation');
    if isempty(dr) || ~isfield(dr, 'relation') || ~isstruct(dr.relation) ...
            || ~isfield(dr.relation, 'node') || ~strcmpi(char(dr.relation.node), 'RO:0002350')
        continue;
    end
    children = ndi.vintage.edgeTargets(p, 'child_id');
    children = children(ismember(children, epochIds));
    if isempty(children); continue; end
    for g = reshape(unique(ndi.vintage.edgeTargets(p, 'parent_id'), 'stable'), 1, [])
        if isKey(membersOf, g{1})
            membersOf(g{1}) = [membersOf(g{1}), children];
        else
            membersOf(g{1}) = children;
        end
    end
end
if membersOf.Count == 0
    return;
end
for k = 1:numel(docs)
    p = ndi.v2.props(docs{k});
    if ~ndi.v2.hasBlock(p, 'time_reference')
        continue;
    end
    frames = ndi.vintage.edgeTargets(p, 'frame_id');
    members = {};
    for f = reshape(frames, 1, [])
        if isKey(membersOf, f{1}); members = [members, membersOf(f{1})]; end %#ok<AGROW>
    end
    if isempty(members); continue; end
    id = char(ndi.document.idOf(p));
    m(id) = epochIds(ismember(epochIds, members));
end
end
