function [rows, report] = nameEpochs(where, rows)
%NAMEEPOCHS Give the stage 5 time rows the ids of the epochs they count from.
%
%   [ROWS, REPORT] = ndi.setup.conv.haley.nameEpochs(WHERE, ROWS) previews
%   ROWS.entities (ndi.setup.conv.haley.writerRows) with the v2 writer
%   against WHERE (what ndi.v2.batch takes), writing nothing, and puts the
%   id the writer gives each entity row into every cell that names it as
%   '@entity:<row label>'. Stage 5 (ndi.setup.conv.haley.epochRows) writes
%   such a cell in a time row's `origin_id`: the epoch's own clock counts
%   from the epoch (did2.convert.epochTime), and an origin may be any
%   document, so the writer's template names it by id, not by
%   local_identifier. The writer mints an entity's id from its key (an
%   epoch: session + local_identifier, [recording epochs are keyed by
%   session]), so the id is the same on every run, and an epoch already in
%   WHERE keeps its id. REPORT is the preview's report ([] when no cell
%   names an entity row).
%
%   Run it before ndi.setup.conv.haley.nameTimes (which previews the time
%   rows, and so needs their origins named). An entity row the preview
%   refuses gets no id: the cells that name it keep the '@entity:' text,
%   and the writer refuses those rows too, both listed in the import's own
%   preview. Nothing is dropped.
%
%   See also ndi.setup.conv.haley.epochRows, ndi.setup.conv.haley.nameTimes,
%   ndi.v2.batch.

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
