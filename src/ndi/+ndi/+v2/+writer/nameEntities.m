function [rows, report] = nameEntities(where, rows)
%NAMEENTITIES Give the rows that name an entity row by '@entity:<label>' that entity's id.
%
%   [ROWS, REPORT] = ndi.v2.writer.nameEntities(WHERE, ROWS) previews
%   ROWS.entities with the v2 writer against WHERE (what ndi.v2.batch
%   takes), writing nothing, and puts the id the writer gives each entity
%   row into every main-sheet cell of ROWS.relations, ROWS.statements and
%   ROWS.time_references that names it as '@entity:<row label>'. ROWS is
%   the ndi.v2.batch input as the row builders keep it (fields `entities`,
%   `statements`, ..., each a cell array of items with `spec`, `rows` and
%   `sheets`).
%
%   A row builder writes such a cell where the writer's template names an
%   entity by id only: a time row's `origin_id` (an epoch's own clock
%   counts from the epoch, did2.convert.epochTime; an origin may be any
%   document, so the template names it by id, not by local_identifier).
%   The writer mints an entity's id from its key (an epoch: session +
%   local_identifier, [recording epochs are keyed by session]), so the id
%   is the same on every run, and an entity already in WHERE keeps its id.
%   REPORT is the preview's report ([] when no cell names an entity row).
%
%   Run it before ndi.v2.writer.nameTimes (which previews the time rows,
%   and so needs their origins named). An entity row the preview refuses
%   gets no id: the cells that name it keep the '@entity:' text, and the
%   writer refuses those rows too, both listed in the call's own preview.
%   Nothing is dropped.
%
%   Moved from ndi.setup.conv.haley.nameEpochs (which now calls it) so
%   every row builder uses one: the Haley stages and NDI's makers
%   (ndi.v2.writer.epochRows; [the makers are row builders], Jess Haley,
%   2026-12-31; VH-Lab/NDI-matlab#1264).
%
%   See also ndi.v2.writer.nameTimes, ndi.v2.writer.epochRows, ndi.v2.batch.

report = [];
fields = {'relations', 'statements', 'time_references'};
if ~isfield(rows, 'entities') || isempty(rows.entities) || ~namesAnEntity(rows, fields)
    return;
end
report = ndi.v2.batch(where, struct('entities', {rows.entities}), 'Preview', true);
ids = containers.Map();
for k = 1:numel(report.per_row)
    r = report.per_row(k);
    if ~isempty(r.id) && ~isempty(r.label)
        ids(['@entity:' char(r.label)]) = char(r.id);
    end
end
for f = fields
    if ~isfield(rows, f{1})
        continue;
    end
    items = rows.(f{1});
    wasCell = iscell(items);
    if ~wasCell, items = {items}; end
    for k = 1:numel(items)
        c = items{k}.rows.cells;
        for i = 1:numel(c)
            if ischar(c{i}) && isKey(ids, c{i})
                c{i} = ids(c{i});
            end
        end
        items{k}.rows.cells = c;
    end
    if ~wasCell, items = items{1}; end
    rows.(f{1}) = items;
end
end

function tf = namesAnEntity(rows, fields)
% a main-sheet cell of ROWS' FIELDS holds '@entity:' text
tf = false;
for f = fields
    if ~isfield(rows, f{1})
        continue;
    end
    items = rows.(f{1});
    if ~iscell(items), items = {items}; end
    for k = 1:numel(items)
        c = items{k}.rows.cells;
        if any(cellfun(@(x) ischar(x) && startsWith(x, '@entity:'), c(:)))
            tf = true;
            return;
        end
    end
end
end
