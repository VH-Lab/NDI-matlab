function [rows, report] = nameCalculations(where, rows)
%NAMECALCULATIONS Give the stage 12 rows the ids of the calculation rows they name.
%
%   [ROWS, REPORT] = ndi.setup.conv.haley.nameCalculations(WHERE, ROWS)
%   previews ROWS.statements (ndi.setup.conv.haley.writerRows, or
%   ndi.setup.conv.haley.densityRows' parts) with the v2 writer against
%   WHERE (what ndi.v2.batch takes), writing nothing, and puts the id the
%   writer gives each statement row into every `input_id` cell that names
%   it as '@row:<row label>' (stage 12: an estimate names its fit, a
%   relative density its estimate). A row names another row of the call by
%   its id (ndi.v2.writer.plan: "a row that names by id a document a later
%   row of the call writes ... is planned after that row"); that id is
%   minted from the named row's key, so it is the same on every run. REPORT
%   is the last preview's report ([] when nothing was previewed).
%
%   A calculation's key includes its inputs ([a calculation key includes
%   its inputs and parameters], Jess Haley, 2026-12-27), so a row is
%   previewed only once every row it names has an id: each preview takes
%   the statement parts with no '@row:' cell left, and the next preview the
%   parts that the last one named, until none is left or a preview names
%   nothing more. ROWS.entities, ROWS.relations and ROWS.time_references are
%   previewed with them, so a statement about a group of this call finds it
%   and its time. Pass ROWS through ndi.setup.conv.haley.nameTimes first.
%
%   A row the preview refuses gets no id: the rows that name it keep the
%   '@row:' text, and the writer refuses them with it, both listed in the
%   import's own preview. Nothing is dropped.
%
%   Part of VH-Lab/NDI-matlab#1463.
%
%   See also ndi.setup.conv.haley.densityRows, ndi.setup.conv.haley.nameTimes,
%   ndi.v2.batch.

report = [];
if ~isfield(rows, 'statements') || isempty(rows.statements) || ~anyNamed(rows.statements)
    return;
end
ids = containers.Map();
for pass = 1:(1 + numel(rows.statements))
    ready = rows.statements(cellfun(@(p) ~namesUnnamed(p), rows.statements));
    if isempty(ready)
        break;
    end
    preview = struct('statements', {ready});
    for f = {'entities', 'relations', 'time_references'}
        if isfield(rows, f{1}) && ~isempty(rows.(f{1}))
            preview.(f{1}) = rows.(f{1});
        end
    end
    report = ndi.v2.batch(where, preview, 'Preview', true);
    before = ids.Count;
    for k = 1:numel(report.per_row)
        r = report.per_row(k);
        if startsWith(char(r.part), 'statements') && ~isempty(r.id) && ~isempty(r.label)
            ids(['@row:' char(r.label)]) = char(r.id);
        end
    end
    if ids.Count == before
        break;   % this preview named nothing new: every row that can be named is
    end
    rows.statements = cellfun(@(p) fill(p, ids), rows.statements, 'UniformOutput', false);
    if ~anyNamed(rows.statements)
        break;
    end
end
end

function p = fill(p, ids)
% every '@row:' cell IDS names, in the main sheet's input_id column and on
% the input_id sheet
p.rows = fillSheet(p.rows, ids);
if isfield(p, 'sheets') && ~isempty(p.sheets)
    for s = 1:numel(p.sheets)
        if strcmp(p.sheets(s).name, 'input_id')
            p.sheets(s) = fillSheet(p.sheets(s), ids);
        end
    end
end
end

function sh = fillSheet(sh, ids)
at = find(strcmp(sh.columns, 'input_id'), 1);
if isempty(at)
    return;
end
for i = 1:size(sh.cells, 1)
    name = sh.cells{i, at};
    if ischar(name) && isKey(ids, name)
        sh.cells{i, at} = ids(name);
    end
end
end

function tf = namesUnnamed(p)
% part P has a cell holding '@row:' text, on its main sheet or a list sheet
tf = hasToken(p.rows.cells);
if ~tf && isfield(p, 'sheets') && ~isempty(p.sheets)
    for s = 1:numel(p.sheets)
        if hasToken(p.sheets(s).cells)
            tf = true;
            return;
        end
    end
end
end

function tf = hasToken(c)
tf = any(cellfun(@(x) ischar(x) && startsWith(x, '@row:'), c(:)));
end

function tf = anyNamed(parts)
tf = any(cellfun(@namesUnnamed, parts));
end
