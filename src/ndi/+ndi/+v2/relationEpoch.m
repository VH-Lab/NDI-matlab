function id = relationEpoch(p)
%RELATIONEPOCH The epoch (or other frame) a relation is scoped to, from either shape.
%
%   ID = ndi.v2.relationEpoch(P) reads P, a relation's properties (struct,
%   ndi.document or did2 document), and returns the id of the recording it
%   holds in ('' when none):
%     - the frame of the relation's own time: its first `frame_id` edge
%       ([the epoch of a relation is its time's frame], Jess Haley,
%       2026-12-27: "an epoch scope is a time framed by the epoch";
%       ndi.migrate.internal.ensembleMembership writes the ensemble's
%       `member of` edges so);
%     - else its `epoch_id` edge, the shape relations migrated before that
%       decision carry until the migration is re-run (the decision retires
%       `directed_relation.epoch_id` only after every reader reads both).
%   The frame may be a session, a study or the dataset as well as an
%   epoch; the caller checks what the id names.
%
%   See also ndi.v2.inlineTime, ndi.vintage.ensembleMembers.

id = '';
if isempty(p)
    return;
end
p = ndi.v2.props(p);
if ~isstruct(p) || ~isscalar(p)
    return;
end
ids = ndi.v2.edgeIds(p, 'frame_id');
if isempty(ids)
    ids = ndi.v2.edgeIds(p, 'epoch_id');
end
if ~isempty(ids)
    id = char(ids{1});
end
end
