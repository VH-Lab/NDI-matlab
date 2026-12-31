function q = timedByAny(ids)
%TIMEDBYANY The query for documents timed by any of IDS, stored apart or inline.
%
%   Q = ndi.vintage.timedByAny(IDS) matches a document whose
%   `time_reference_id` or `frame_id` edge names one of IDS (a cellstr):
%   the search form of ndi.vintage.relationTimes ([a relation carries its
%   own time], Jess Haley, 2026-12-27).
%
%   See also ndi.vintage.relationTimes, ndi.vintage.edgeIn.

q = ndi.vintage.edgeIn('time_reference_id', ids) | ndi.vintage.edgeIn('frame_id', ids);
end
