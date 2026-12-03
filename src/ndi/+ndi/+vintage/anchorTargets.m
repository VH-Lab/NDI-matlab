function ids = anchorTargets(doc)
%ANCHORTARGETS The entities a time reference is onto, either time shape.
%
%   IDS = ndi.vintage.anchorTargets(DOC) is the cellstr of DOC's `referent_id`
%   targets (today's relative_time_reference) followed by its `frame_id`
%   targets (the time model's time_reference, did-schema #449: [frame lives
%   on the time], [times are linked from the time, not the epoch]), as
%   ndi.vintage.edgeTargets reads each.
%
%   See also ndi.vintage.anchorQuery.

ids = [reshape(ndi.vintage.edgeTargets(doc, 'referent_id'), 1, []), ...
    reshape(ndi.vintage.edgeTargets(doc, 'frame_id'), 1, [])];
end
