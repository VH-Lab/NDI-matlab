function [block, why, disagree] = compressionBlock(paths)
%COMPRESSIONBLOCK The compression block of a data body made of NDI-compress segments.
%
%   [BLOCK, WHY, DISAGREE] = ndi.v2.ingest.compressionBlock(PATHS) reads the
%   NDI-compress header of every member file PATHS (a cellstr, in member
%   order: body_data_0, body_data_1, ...) and, when they all agree, returns
%   the body's `compression` block, {term, parameters}, as did2.build.compression
%   takes it. Decided by Jess Haley, 2026-11-01 [ingested compression
%   settings], amended 2026-11-19 [compression settings without bit size]
%   (did-schema did_v2_go_forward_class_audit.md): "an ingested body's
%   `compression` block names one EMPTY term per NDI-compress scheme (under
%   NCIT:C64347 "Data Compression"): ephys (encode method 1), digital (21),
%   event, marker and text (41), time (61) and metadata (2); its one
%   parameter is the stored integer format, variable NCIT:C42645 "Data
%   Type", value the reader's class name (e.g. int16); no bit-size
%   parameter". The format is the one the header states
%   (ndi.v2.ingest.compressHeader; [digital Data Type is the header's]).
%
%   WHY is '' when BLOCK is made; otherwise BLOCK is [] and WHY says why (a
%   header not read, an encode method with no registered term, or members
%   that disagree, DISAGREE true: [segments disagreeing on format are
%   malformed]). NDI's second pass (ndi.migrate.internal.ingestedArchiveBodies)
%   and the native v2 ingest (ndi.v2.ingest.epochData) make the block here.

block = [];
why = '';
disagree = false;
paths = cellstr(paths);
if isempty(paths)
    why = 'it has no member file';
    return;
end
method = NaN;
dtype = '';
for m = 1:numel(paths)
    [mm, dd, w] = ndi.v2.ingest.compressHeader(paths{m});
    if ~isempty(w)
        why = sprintf('member body_data_%d: %s', m - 1, w);
        return;
    end
    if m == 1
        method = mm;
        dtype = dd;
    elseif mm ~= method || ~strcmp(dd, dtype)
        why = sprintf(['its members'' NDI-compress headers disagree (method %d, %s ' ...
            'and method %d, %s)'], method, dtype, mm, dd);
        disagree = true;
        return;
    end
end
schemes = {1, 'EMPTY:0000452', 'NDI ephys compression'; ...
    21, 'EMPTY:0000453', 'NDI digital compression'; ...
    41, 'EMPTY:0000454', 'NDI event marker text compression'; ...
    61, 'EMPTY:0000455', 'NDI time compression'; ...
    2,  'EMPTY:0000456', 'NDI metadata compression'};
r = find(cellfun(@(x) x == method, schemes(:, 1)), 1);
if isempty(r)
    why = sprintf('NDI-compress encode method %d has no registered term', method);
    return;
end
block = struct('term', struct('node', schemes{r, 2}, 'name', schemes{r, 3}));
block.parameters = struct('variable', struct('node', 'NCIT:C42645', 'name', 'Data Type'), ...
    'text', dtype);
end
