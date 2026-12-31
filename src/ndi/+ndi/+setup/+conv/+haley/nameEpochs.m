function [rows, report] = nameEpochs(where, rows)
%NAMEEPOCHS Give the stage 5 time rows the ids of the epochs they count from.
%
%   [ROWS, REPORT] = ndi.setup.conv.haley.nameEpochs(WHERE, ROWS) is
%   ndi.v2.writer.nameEntities, which every row builder of the v2 writer
%   uses (the Haley stages and NDI's makers, ndi.v2.writer.epochRows):
%   moved there so the makers reuse it ([the makers are row builders],
%   Jess Haley, 2026-12-31; VH-Lab/NDI-matlab#1264). Stage 5
%   (ndi.setup.conv.haley.epochRows) writes '@entity:<row label>' in a time
%   row's `origin_id`.
%
%   See also ndi.v2.writer.nameEntities, ndi.setup.conv.haley.epochRows,
%   ndi.setup.conv.haley.nameTimes.

[rows, report] = ndi.v2.writer.nameEntities(where, rows);
end
