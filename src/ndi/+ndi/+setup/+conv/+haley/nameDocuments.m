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
%   Each preview takes all of ROWS. A row that still names a document by
%   its '@doc:' label is refused there ("must be a document id"), and so is
%   a row that names it; every row the preview accepts gives its id, and
%   the next preview starts from ROWS with those ids filled in, until no
%   '@doc:' cell is left or a preview names nothing more. A preview of all
%   the rows plans each accepted row exactly as the write does, so the id
%   it gives is the id the write mints. Run it after
%   ndi.setup.conv.haley.nameEpochs and nameTimes. REPORT is the last
%   preview's report ([] when no cell names a document): its refusals say
%   why a row that is still named by label got no id.
%
%   A row the preview refuses gets no id: the rows that name it keep the
%   '@doc:' text, and the writer refuses them with it, both listed in the
%   import's own preview. Nothing is dropped.
%
%   See also ndi.setup.conv.haley.calculationRows, ndi.setup.conv.haley.nameTimes,
%   ndi.v2.batch.

report = [];
kinds = {'entities', 'relations', 'statements', 'time_references', 'methods', 'coordinate_systems'};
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
    report = ndi.v2.batch(where, rows, 'Preview', true);
    before = ids.Count;
    for k = 1:numel(report.per_row)
        r = report.per_row(k);
        if strcmp(r.outcome, 'refused') || isempty(r.id) || isempty(r.label)
            continue;
        end
        key = ['@doc:' char(r.label)];
        if ~isKey(ids, key)
            ids(key) = char(r.id);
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
