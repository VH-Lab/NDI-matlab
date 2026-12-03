function q = anchorQuery(ids)
%ANCHORQUERY A search for the time references onto epoch entities, either time shape.
%
%   Q = ndi.vintage.anchorQuery(IDS) matches, for the entity ids IDS (a char
%   or a cellstr), today's `relative_time_reference` whose `referent_id` is
%   one of them, and the time model's `time_reference` (did-schema #449,
%   #306) whose `frame_id` is one of them: [times are linked from the time,
%   not the epoch] (Jess Haley, 2026-12-02) drops the epoch's own edges, so
%   an epoch's times are found by their frame. On today's schema no
%   time_reference has a frame_id; on the time model's no
%   relative_time_reference exists; a database migrated under either reads.
%   A list is one search per shape (ndi.vintage.edgeIn).
%
%   See also ndi.vintage.anchorTargets, ndi.v2.timeClock.

ids = reshape(cellstr(ids), 1, []);
if isscalar(ids)
    q = (ndi.query('', 'isa', 'relative_time_reference', '') & ...
            ndi.query('', 'depends_on', 'referent_id', ids{1})) | ...
        (ndi.query('', 'isa', 'time_reference', '') & ...
            ndi.query('', 'depends_on', 'frame_id', ids{1}));
else
    q = (ndi.query('', 'isa', 'relative_time_reference', '') & ...
            ndi.vintage.edgeIn('referent_id', ids)) | ...
        (ndi.query('', 'isa', 'time_reference', '') & ndi.vintage.edgeIn('frame_id', ids));
end
end
