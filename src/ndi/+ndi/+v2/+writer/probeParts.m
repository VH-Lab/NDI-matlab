function [rows, report] = probeParts(probes, varargin)
%PROBEPARTS New probes as the rows of one v2 write call, with their templates.
%
%   [ROWS, REPORT] = ndi.v2.writer.probeParts(PROBES, 'Name', value, ...)
%   gives the sheets ndi.v2.writer.probeRows makes of PROBES their
%   templates, as the ndi.v2.batch input (fields `entities` and
%   `statements`, each a cell array of items with `spec`, `rows` and
%   `sheets`, as every row builder keeps them; [the makers are row
%   builders], Jess Haley, 2026-12-31; VH-Lab/NDI-matlab#1264):
%
%     entities    the probes' device entities (kindSpec('entity', 'device'))
%     statements  their "Equipment Type" assertions (kindSpec('statement',
%                 'assertion', 'term', 'Variable', NCIT:C178920))
%
%   A field with no rows is left out. Options are ndi.v2.writer.probeRows's.
%   REPORT is its REPORT; with refusals ROWS is empty (struct()).
%
%   Example:
%     probes = struct('session', 'day_1', 'name', 'ctx', 'reference', 1, 'type', 'n-trode');
%     [rows, rep] = ndi.v2.writer.probeParts(probes);
%     r = ndi.v2.batch(S, rows, 'Preview', true);
%
%   See also ndi.v2.writer.probeRows, ndi.v2.writer.epochParts, ndi.v2.batch.

[sheets, report] = ndi.v2.writer.probeRows(probes, varargin{:});
rows = struct();
if ~isempty(report.refusals)
    return;
end
if ~isempty(sheets.devices.main.cells)
    rows.entities = {item(ndi.v2.writer.kindSpec('entity', 'device'), sheets.devices.main)};
end
if ~isempty(sheets.kinds.main.cells)
    rows.statements = {item(ndi.v2.writer.kindSpec('statement', 'assertion', 'term', ...
        'Variable', ndi.vintage.equipmentTypeVariable()), sheets.kinds.main)};
end
end

function it = item(spec, main)
it = struct('spec', spec, 'rows', main, 'sheets', []);
end
