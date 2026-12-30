function [rows, report] = nameTimes(where, rows)
%NAMETIMES Give the stage 6 relations the ids of their time rows.
%
%   [ROWS, REPORT] = ndi.setup.conv.haley.nameTimes(WHERE, ROWS) previews
%   ROWS.time_references (ndi.setup.conv.haley.writerRows) with the v2
%   writer against WHERE (what ndi.v2.batch takes), writing nothing, and
%   puts the id the writer gives each time row into every relation cell
%   `time_reference_id` that names it as '@time:<row label>'. A relation
%   row names a shared time by its id (ndi.v2.batch: "the id the report (or
%   a preview) gives the time row: an id minted from its key, so the same
%   time has the same id on every run"); a frameless date-time is found by
%   its reading (VH-Lab/NDI-matlab#1531), so a time already in WHERE keeps
%   its id. REPORT is the preview's report ([] when ROWS has no times).
%
%   A time row the preview refuses gets no id: its relations keep the
%   '@time:' text, and the writer refuses them with the time row, both
%   listed in the import's own preview. Nothing is dropped.
%
%   See also ndi.setup.conv.haley.writerRows, ndi.v2.batch.

report = [];
if ~isfield(rows, 'time_references') || isempty(rows.time_references)
    return;
end
report = ndi.v2.batch(where, struct('time_references', {rows.time_references}), 'Preview', true);
ids = containers.Map();
for k = 1:numel(report.per_row)
    r = report.per_row(k);
    if ~isempty(r.id) && ~isempty(r.label)
        ids(['@time:' char(r.label)]) = char(r.id);
    end
end
if ~isfield(rows, 'relations')
    return;
end
for k = 1:numel(rows.relations)
    p = rows.relations{k};
    at = find(strcmp(p.rows.columns, 'time_reference_id'), 1);
    if isempty(at)
        continue;
    end
    for i = 1:size(p.rows.cells, 1)
        name = p.rows.cells{i, at};
        if ischar(name) && isKey(ids, name)
            p.rows.cells{i, at} = ids(name);
        end
    end
    rows.relations{k} = p;
end
end
