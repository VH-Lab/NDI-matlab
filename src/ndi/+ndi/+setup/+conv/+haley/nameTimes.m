function [rows, report] = nameTimes(where, rows)
%NAMETIMES Give the stage 6 and 8 rows the ids of the time rows they name.
%
%   [ROWS, REPORT] = ndi.setup.conv.haley.nameTimes(WHERE, ROWS) is
%   ndi.v2.writer.nameTimes, which every row builder of the v2 writer uses
%   (the Haley stages and NDI's makers, ndi.v2.writer.epochRows): moved
%   there so the makers reuse it ([the makers are row builders], Jess
%   Haley, 2026-12-31; VH-Lab/NDI-matlab#1264).
%
%   See also ndi.v2.writer.nameTimes, ndi.setup.conv.haley.writerRows.

[rows, report] = ndi.v2.writer.nameTimes(where, rows);
end
