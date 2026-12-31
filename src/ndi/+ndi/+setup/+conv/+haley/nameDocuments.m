function [rows, report] = nameDocuments(where, rows)
%NAMEDOCUMENTS Give the stage 10-11 rows the ids of the documents they name.
%
%   [ROWS, REPORT] = ndi.setup.conv.haley.nameDocuments(WHERE, ROWS)
%   previews ROWS (ndi.setup.conv.haley.writerRows) with the v2 writer
%   against WHERE (what ndi.v2.batch takes), writing nothing, and puts the
%   id the writer gives each row into every cell that names it as
%   '@doc:<row label>' (ndi.setup.conv.haley.calculationRows): a
%   calculation's inputs, its method and coordinate system, a coordinate
%   system's referent, an item's items, a covariate's key. The writer mints
%   each id from the row's key, so the same row has the same id on every
%   run and in every database; a calculation is keyed by its inputs
%   ([a calculation key includes its inputs and parameters], Jess Haley,
%   2026-12-27), so it is named once they are.
%
%   Each preview takes the entities, the times, and every method,
%   coordinate system and statement row that names no document still
%   unnamed (in its main row or on its list sheets), and the next preview
%   the ones the last named, until none is left or a preview names nothing
%   more. Run it after ndi.setup.conv.haley.nameEpochs and nameTimes.
%   REPORT is the last preview's report ([] when no cell names a document).
%
%   A row the preview refuses gets no id: the rows that name it keep the
%   '@doc:' text, and the writer refuses them with it, both listed in the
%   import's own preview. Nothing is dropped.
%
%   See also ndi.setup.conv.haley.calculationRows, ndi.setup.conv.haley.nameTimes,
%   ndi.v2.batch.

report = [];
kinds = {'methods', 'coordinate_systems', 'statements'};
if ~anyUnnamed(rows, kinds)
    return;
end
ids = containers.Map();
n = 0;
for f = kinds
    if isfield(rows, f{1})
        for k = 1:numel(rows.(f{1}))
            n = n + size(rows.(f{1}){k}.rows.cells, 1);
        end
    end
end
for pass = 1:(1 + n)
    preview = struct();
    for f = {'entities', 'time_references'}
        if isfield(rows, f{1}) && ~isempty(rows.(f{1}))
            preview.(f{1}) = rows.(f{1});
        end
    end
    any_ = false;
    for f = kinds
        if ~isfield(rows, f{1})
            continue;
        end
        ready = {};
        for k = 1:numel(rows.(f{1}))
            p = readyRows(rows.(f{1}){k});
            if ~isempty(p)
                ready{end+1} = p; %#ok<AGROW>
            end
        end
        if ~isempty(ready)
            preview.(f{1}) = ready;
            any_ = true;
        end
    end
    if ~any_
        break;
    end
    report = ndi.v2.batch(where, preview, 'Preview', true);
    before = ids.Count;
    for k = 1:numel(report.per_row)
        r = report.per_row(k);
        if ~isempty(r.id) && ~isempty(r.label) && ~isKey(ids, ['@doc:' char(r.label)])
            ids(['@doc:' char(r.label)]) = char(r.id);
        end
    end
    if ids.Count == before
        break;   % this preview named nothing new: every row that can be named is
    end
    rows = fill(rows, ids);
    if ~anyUnnamed(rows, kinds)
        break;
    end
end
end

function rows = fill(rows, ids)
% every '@doc:' cell IDS names, on every sheet of every part
for f = {'entities', 'relations', 'statements', 'time_references', 'methods', 'coordinate_systems'}
    if ~isfield(rows, f{1})
        continue;
    end
    for k = 1:numel(rows.(f{1}))
        p = rows.(f{1}){k};
        p.rows = fillSheet(p.rows, ids);
        if isfield(p, 'sheets') && ~isempty(p.sheets)
            for s = 1:numel(p.sheets)
                p.sheets(s) = fillSheet(p.sheets(s), ids);
            end
        end
        rows.(f{1}){k} = p;
    end
end
end

function sh = fillSheet(sh, ids)
for i = 1:numel(sh.cells)
    x = sh.cells{i};
    if ischar(x) && startsWith(x, '@doc:') && isKey(ids, x)
        sh.cells{i} = ids(x);
    end
end
end

function tf = anyUnnamed(rows, kinds)
tf = false;
for f = kinds
    if ~isfield(rows, f{1})
        continue;
    end
    for k = 1:numel(rows.(f{1}))
        p = rows.(f{1}){k};
        if any(names(p.rows.cells(:)))
            tf = true;
            return;
        end
        if isfield(p, 'sheets')
            for s = 1:numel(p.sheets)
                if any(names(p.sheets(s).cells(:)))
                    tf = true;
                    return;
                end
            end
        end
    end
end
end

function tf = names(c)
tf = cellfun(@(x) ischar(x) && startsWith(x, '@doc:'), c);
end

function p = readyRows(p)
% part P with only its main rows that name no unnamed document, on their
% main row or on a list sheet, and the list rows of those; [] when none is
% left. A list inside a list entry numbers its @row by the outer sheet's
% rows: those are renumbered with the outer sheet
main = p.rows;
lab = find(strcmp(main.columns, '@row'), 1);
keep = ~any(names(main.cells), 2);
sheets = [];
if isfield(p, 'sheets') && ~isempty(p.sheets)
    sheets = p.sheets;
end
if ~isempty(lab)
    labels = main.cells(:, lab);
    for s = 1:numel(sheets)
        sh = sheets(s);
        at = find(strcmp(sh.columns, '@row'), 1);
        if isempty(at)
            continue;
        end
        bad = any(names(sh.cells), 2);
        for i = find(bad)'
            x = sh.cells{i, at};
            if ischar(x)
                keep(strcmp(labels, x)) = false;
            end
        end
    end
    % a nested sheet's unnamed cell: its outer entry's main row
    keep = nestedUnnamed(keep, labels, sheets);
end
if ~any(keep)
    p = [];
    return;
end
main.cells = main.cells(keep, :);
p.rows = main;
if isempty(sheets)
    return;
end
kept = containers.Map();      % sheet name -> logical of its kept rows
newRow = containers.Map();    % sheet name -> the new number of each kept row
for s = 1:numel(sheets)
    sh = sheets(s);
    at = find(strcmp(sh.columns, '@row'), 1);
    m = true(size(sh.cells, 1), 1);
    outer = outerSheet(sh.name, {sheets.name});
    for i = 1:size(sh.cells, 1) * ~isempty(at)
        x = sh.cells{i, at};
        if ischar(x) && ~isempty(lab)
            m(i) = any(strcmp(main.cells(:, lab), x));
        elseif isnumeric(x) && ~isempty(outer) && isKey(kept, outer)
            ok = kept(outer);
            nr = newRow(outer);
            m(i) = x <= numel(ok) && ok(x);
            if m(i)
                sh.cells{i, at} = nr(x);
            end
        end
    end
    sh.cells = sh.cells(m, :);
    kept(sh.name) = m;
    newRow(sh.name) = cumsum(m);
    sheets(s) = sh;
end
p.sheets = sheets;
end

function keep = nestedUnnamed(keep, labels, sheets)
% a main row whose entry on a list sheet holds a nested list row naming an
% unnamed document is not kept
for s = 1:numel(sheets)
    sh = sheets(s);
    outer = outerSheet(sh.name, {sheets.name});
    if isempty(outer)
        continue;
    end
    o = sheets(strcmp({sheets.name}, outer));
    at = find(strcmp(sh.columns, '@row'), 1);
    oat = find(strcmp(o.columns, '@row'), 1);
    bad = any(names(sh.cells), 2);
    for i = find(bad)'
        x = sh.cells{i, at};
        if isnumeric(x) && x <= size(o.cells, 1) && ischar(o.cells{x, oat})
            keep(strcmp(labels, o.cells{x, oat})) = false;
        end
    end
end
end

function p = outerSheet(name, names)
p = '';
for k = 1:numel(names)
    x = names{k};
    if ~strcmp(x, 'main') && ~strcmp(x, name) && startsWith(name, [x '.']) && numel(x) > numel(p)
        p = x;
    end
end
end
