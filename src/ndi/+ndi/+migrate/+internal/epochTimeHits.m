function [hit, cand] = epochTimeHits(timesOf, epochDocId, clockName, toleranceSeconds)
%EPOCHTIMEHITS The ids of an epoch's times on one clock and tolerance.
%
%   [HIT, CAND] = ndi.migrate.internal.epochTimeHits(TIMESOF, EPOCHDOCID,
%   CLOCKNAME, TOLERANCESECONDS) selects, among the times TIMESOF
%   (ndi.migrate.internal.epochTimesByEpoch) holds for the epoch EPOCHDOCID,
%   those on CLOCKNAME with that clock tolerance, or, when CLOCKNAME is
%   empty, the epoch's "during" times (no reading). HIT is the distinct ids
%   (a cell row); the lookup FINDS the epoch's time only when HIT is scalar.
%   CAND is every time the epoch holds (empty when none).
%
%   The one selection rule ndi.migrate.internal.epochAnchorFold and
%   ndi.migrate.internal.epochTimeRecheck share (VH-Lab/NDI-matlab#1446).
hit = {};
cand = [];
if ~isKey(timesOf, epochDocId)
    return;
end
cand = timesOf(epochDocId);
if isempty(clockName)
    sel = ~[cand.reading];
else
    sel = strcmp({cand.clock}, clockName) & [cand.tol] == toleranceSeconds;
end
hit = unique({cand(sel).id});
hit = reshape(hit, 1, []);
end
