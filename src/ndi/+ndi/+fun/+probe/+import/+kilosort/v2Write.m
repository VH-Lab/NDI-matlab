function [report, rows] = v2Write(where, rows, out, varargin)
%V2WRITE Write a Kilosort import's v2 rows: name the sorting run, then one ndi.v2.batch call.
%
%   [REPORT, ROWS] = ndi.fun.probe.import.kilosort.v2Write(WHERE, ROWS, OUT, ...)
%   writes ROWS and OUT, as ndi.fun.probe.import.kilosort.v2Rows made them,
%   into WHERE (an ndi.session or ndi.dataset with a v2 database) in one
%   ndi.v2.batch call: all of it or nothing. The unit calculations name the
%   sorting run by `input_id`, and the writer gives the run its id from its
%   natural key, so the run row is previewed first (with the software, so
%   its pipeline is found) and the id the preview gives it replaces every
%   '@run:<label>' cell, as ndi.setup.conv.haley.nameTimes names times. A
%   preview writes nothing; the same rows give the same id on every run.
%
%   A run row the preview refuses gets no id: the unit rows keep the '@run:'
%   text and the writer refuses them with it, so REPORT lists both and
%   nothing is committed.
%
%   Options are ndi.v2.batch's ('Preview', 'Mode', 'Reason', 'By',
%   'Inputs', ...), passed on to the final call. 'Call' defaults to
%   'ndi.fun.probe.import.kilosort.probe'.
%
%   REPORT is ndi.v2.batch's report; ROWS the rows as written (the run's id
%   filled in).
%
%   See also ndi.fun.probe.import.kilosort.v2Rows, ndi.v2.batch.

opts = varargin;
if ~any(strcmpi(opts(1:2:end), 'Call'))
    opts = [opts, {'Call', 'ndi.fun.probe.import.kilosort.probe'}];
end
runItem = itemWithRow(rows.statements, out.run_label);
if isempty(runItem)
    error('ndi:fun:probe:import:kilosort:v2Write:noRun', ...
        'The rows hold no sorting run row (%s).', out.run_label);
end
% the software entities (v2Rows' first entity part: the programs and the
% pipeline the run's software_id names) with the run row; the units are left
% out, so their own refusals cannot stop the run from being named
preview = struct('entities', {rows.entities(1)}, 'statements', {{runItem}});
pr = ndi.v2.batch(where, preview, 'Preview', true);
runId = '';
for j = 1:numel(pr.per_row)
    if strcmp(char(pr.per_row(j).label), out.run_label) && ~isempty(pr.per_row(j).id)
        runId = char(pr.per_row(j).id);
    end
end
if ~isempty(runId)
    rows.statements = fillRun(rows.statements, ['@run:' out.run_label], runId);
end
report = ndi.v2.batch(where, rows, opts{:});
report.run_id = runId;
end

function item = itemWithRow(items, label)
item = [];
for k = 1:numel(items)
    c = items{k}.rows.columns;
    col = find(strcmp(c, '@row'), 1);
    if ~isempty(col) && any(strcmp(items{k}.rows.cells(:, col), label))
        item = items{k};
        return;
    end
end
end

function items = fillRun(items, placeholder, id)
% every input_id cell (main sheet or list sheet) that holds PLACEHOLDER
for k = 1:numel(items)
    items{k}.rows = fillSheet(items{k}.rows, placeholder, id);
    if isfield(items{k}, 'sheets') && ~isempty(items{k}.sheets)
        for s = 1:numel(items{k}.sheets)
            items{k}.sheets(s) = fillSheet(items{k}.sheets(s), placeholder, id);
        end
    end
end
end

function s = fillSheet(s, placeholder, id)
col = find(strcmp(s.columns, 'input_id'), 1);
if isempty(col)
    return;
end
for r = 1:size(s.cells, 1)
    v = s.cells{r, col};
    if (ischar(v) || isstring(v)) && strcmp(char(v), placeholder)
        s.cells{r, col} = id;
    end
end
end
