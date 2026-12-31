function [rows, report] = epochParts(epochs, varargin)
%EPOCHPARTS New recording epochs as the rows of one v2 write call, with their templates.
%
%   [ROWS, REPORT] = ndi.v2.writer.epochParts(EPOCHS, 'Name', value, ...)
%   gives the sheets ndi.v2.writer.epochRows makes of EPOCHS their
%   templates, as the ndi.v2.batch input (each field a cell array of items
%   with `spec`, `rows` and `sheets`, as every row builder keeps them;
%   [the makers are row builders], Jess Haley, 2026-12-31;
%   VH-Lab/NDI-matlab#1264, #1270):
%
%     entities         the recording epochs (kindSpec('entity',
%                      'recording epoch'))
%     time_references  their times (kindSpec('time_reference'))
%     statements       their recording observations, one template per value
%                      kind and variable (kindSpec('statement',
%                      'observation', KIND, 'Variable', V)), and their
%                      stimulators' manipulations, one per term
%                      (kindSpec('statement', 'manipulation', 'term',
%                      'Variable', T)); with an epoch's ingested data, the
%                      owners of its other channel groups and its event
%                      channels (kindSpec('statement', CLASS, KIND,
%                      'Variable', V, 'Data', true, 'File', false), with
%                      their `conditions`), and the recording templates
%                      take `@data` (VH-Lab/NDI-matlab#1270)
%
%   Every column a sheet fills is checked against its template: a column
%   the template does not have is an error (ndi:v2:writer:epochColumn),
%   never dropped. A field with no rows is left out. Before the rows go to
%   ndi.v2.batch, pass them through ndi.v2.writer.nameEntities, then
%   ndi.v2.writer.nameTimes (they give the '@entity:' and '@time:' cells
%   their ids). Options are ndi.v2.writer.epochRows's. REPORT is its REPORT;
%   with refusals ROWS is empty (struct()).
%
%   See also ndi.v2.writer.epochRows, ndi.v2.writer.probeParts,
%   ndi.v2.writer.epochSync, ndi.v2.batch.

[sheets, report] = ndi.v2.writer.epochRows(epochs, varargin{:});
rows = struct();
if ~isempty(report.refusals)
    return;
end
if ~isempty(sheets.epochs.main.cells)
    rows.entities = {item(ndi.v2.writer.kindSpec('entity', 'recording epoch'), sheets.epochs.main)};
end
if ~isempty(sheets.times.main.cells)
    rows.time_references = {item(ndi.v2.writer.kindSpec('time_reference'), sheets.times.main)};
end
st = {};
for k = 1:numel(sheets.recordings)
    r = sheets.recordings(k);
    st{end+1} = item(@(data) ndi.v2.writer.kindSpec('statement', 'observation', r.valueKind, ...
        'Variable', r.variable, 'Data', data), r.main); %#ok<AGROW>
end
% the owners of an ingested epoch's other channel groups and its event
% channels (ndi.v2.writer.epochRows, the native v2 ingest)
owners = struct('className', {}, 'valueKind', {}, 'variable', {}, 'main', {}, 'conditions', {});
if isfield(sheets, 'owners')
    owners = sheets.owners;
end
for k = 1:numel(owners)
    r = owners(k);
    it = item(@(data) ndi.v2.writer.kindSpec('statement', r.className, r.valueKind, ...
        'Variable', r.variable, 'Data', data, 'File', false), r.main);
    if ~isempty(r.conditions.cells)
        it.rows = [it.rows, r.conditions];
    end
    st{end+1} = it; %#ok<AGROW>
end
for k = 1:numel(sheets.stimulations)
    s = sheets.stimulations(k);
    st{end+1} = item(ndi.v2.writer.kindSpec('statement', 'manipulation', 'term', ...
        'Variable', s.term), s.main); %#ok<AGROW>
end
if ~isempty(st)
    rows.statements = st;
end
end

function it = item(spec, main)
% the item, its blank columns left out, every other column one its
% template has. SPEC may be a function of whether the rows give @data
% (the template then has the @data column: kindSpec 'Data')
used = false(1, numel(main.columns));
for c = 1:numel(main.columns)
    used(c) = any(cellfun(@(x) ~isBlank(x), main.cells(:, c)));
end
used(strcmp(main.columns, '@row')) = true;
main.columns = main.columns(used);
main.cells = main.cells(:, used);
if isa(spec, 'function_handle')
    spec = spec(any(strcmp(main.columns, '@data')));
end
have = {spec.main.path};
missing = setdiff(main.columns, have);
if ~isempty(missing)
    error('ndi:v2:writer:epochColumn', 'The %s template has no column %s.', spec.className, ...
        strjoin(missing, ', '));
end
it = struct('spec', spec, 'rows', main, 'sheets', []);
end

function tf = isBlank(x)
tf = isempty(x) || (isnumeric(x) && isscalar(x) && isnan(x)) || ...
    ((ischar(x) || isstring(x)) && isempty(strtrim(char(x))));
end
