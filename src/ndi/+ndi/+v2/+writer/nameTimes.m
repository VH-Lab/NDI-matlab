function [rows, report] = nameTimes(where, rows)
%NAMETIMES Give the rows that name a time row by '@time:<label>' that time's id.
%
%   [ROWS, REPORT] = ndi.v2.writer.nameTimes(WHERE, ROWS) previews
%   ROWS.time_references with the v2 writer against WHERE (what
%   ndi.v2.batch takes), writing nothing, and puts the id the writer gives
%   each time row into every cell that names it as '@time:<row label>': a
%   relation's or a statement's `time_reference_id`, and a time's
%   `origin_id` (a time "before" another). A row names a shared time by
%   its id (ndi.v2.batch: "the id the report (or a preview) gives the time
%   row: an id minted from its key, so the same time has the same id on
%   every run"); a frameless date-time is found by its reading
%   (VH-Lab/NDI-matlab#1531), so a time already in WHERE keeps its id.
%   REPORT is the last preview's report ([] when ROWS has no times). ROWS
%   is the ndi.v2.batch input as the row builders keep it
%   (ndi.v2.writer.nameEntities).
%
%   A time whose origin is another time row is keyed by that origin's id,
%   so it is previewed once its origin has one: each preview takes the time
%   rows whose cells name no time still unnamed, and the next preview the
%   ones that the last named, until none is left or a preview names
%   nothing more. ROWS.entities is previewed with the times, so a time
%   framed by an entity of the same call (named by its local_identifier)
%   finds it.
%
%   A time row the preview refuses gets no id: the rows that name it keep
%   the '@time:' text, and the writer refuses them with the time row, both
%   listed in the call's own preview. Nothing is dropped.
%
%   Moved from ndi.setup.conv.haley.nameTimes (which now calls it) so every
%   row builder uses one ([the makers are row builders], Jess Haley,
%   2026-12-31; VH-Lab/NDI-matlab#1264).
%
%   See also ndi.v2.writer.nameEntities, ndi.v2.batch.

report = [];
if ~isfield(rows, 'time_references') || isempty(rows.time_references)
    return;
end
ids = containers.Map();
for pass = 1:(1 + timeRowCount(rows.time_references))
    ready = readyTimes(rows.time_references);
    if isempty(ready)
        break;
    end
    preview = struct('time_references', {ready});
    if isfield(rows, 'entities') && ~isempty(rows.entities)
        preview.entities = rows.entities;
    end
    report = ndi.v2.batch(where, preview, 'Preview', true);
    before = ids.Count;
    for k = 1:numel(report.per_row)
        r = report.per_row(k);
        if startsWith(char(r.part), 'time_references') && ~isempty(r.id) && ~isempty(r.label)
            ids(['@time:' char(r.label)]) = char(r.id);
        end
    end
    if ids.Count == before
        break;   % this preview named nothing new: every time that can be named is
    end
    rows = fill(rows, ids);
end
end

function rows = fill(rows, ids)
% every '@time:' cell IDS names, in the columns that name a time
for f = {'relations', 'statements', 'time_references'}
    if ~isfield(rows, f{1})
        continue;
    end
    for k = 1:numel(rows.(f{1}))
        p = rows.(f{1}){k};
        for col = {'time_reference_id', 'origin_id'}
            at = find(strcmp(p.rows.columns, col{1}), 1);
            if isempty(at)
                continue;
            end
            for i = 1:size(p.rows.cells, 1)
                name = p.rows.cells{i, at};
                if ischar(name) && isKey(ids, name)
                    p.rows.cells{i, at} = ids(name);
                end
            end
        end
        rows.(f{1}){k} = p;
    end
end
end

function ready = readyTimes(parts)
% the time parts, each with only its rows that name no unnamed time
% ('@time:' text); parts left with no row are dropped
ready = {};
for k = 1:numel(parts)
    p = parts{k};
    keep = ~namesUnnamed(p);
    if any(keep)
        p.rows.cells = p.rows.cells(keep, :);
        ready{end+1} = p; %#ok<AGROW>
    end
end
end

function tf = namesUnnamed(p)
% per row of part P: a cell holds '@time:' text
c = p.rows.cells;
tf = false(size(c, 1), 1);
for i = 1:size(c, 1)
    tf(i) = any(cellfun(@(x) ischar(x) && startsWith(x, '@time:'), c(i, :)));
end
end

function n = timeRowCount(parts)
n = 0;
for k = 1:numel(parts)
    n = n + size(parts{k}.rows.cells, 1);
end
end
