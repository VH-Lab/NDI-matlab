function [parts, report] = wiringParts(wiring, varargin)
%WIRINGPARTS A template folder's wiring rows as the parts of one write call.
%
%   [PARTS, REPORT] = ndi.v2.writer.wiringParts(WIRING, 'Name', value, ...)
%   gives the rows ndi.v2.writer.wiringRows makes of the wiring sheet
%   WIRING their templates, as the parts ndi.v2.writer.run takes
%   (VH-Lab/NDI-matlab#1536):
%
%     'wiring/rig setups'        entity rows of type Group, one per rig
%                                setup ([one epoch group per rig setup];
%                                [a rig setup's group starts with its first
%                                epoch], Jess Haley, 2026-12-31)
%     'wiring/rig setup members' `member of` rows: each epoch in its setup's
%                                group
%     'wiring/connected to'      `connected to` rows: the probe wired to the
%                                rig's channels, timed by its setup's group
%
%   The three go in one call (ndi.v2.writer.runSession puts them in the step
%   'rows naming epochs'): a group is placed by its members (ctx.groupTypes),
%   and its members are the epochs, which must already be there ([the order
%   of an import's steps]: "a row naming an epoch that does not exist yet
%   is refused"). A part with no rows is left out. Options are
%   ndi.v2.writer.wiringRows's. REPORT is its REPORT; with refusals PARTS is
%   empty.
%
%   See also ndi.v2.writer.wiringRows, ndi.v2.writer.runSession.

[sheets, report] = ndi.v2.writer.wiringRows(wiring, varargin{:});
parts = struct('label', {}, 'spec', {}, 'rows', {}, 'sheets', {});
if ~isempty(report.refusals)
    return;
end
if ~isempty(sheets.groups.main.cells)
    parts(end+1) = struct('label', 'wiring/rig setups', 'spec', ndi.v2.writer.kindSpec('entity', 'Group'), ...
        'rows', sheets.groups.main, 'sheets', []);
end
if ~isempty(sheets.members.main.cells)
    parts(end+1) = struct('label', 'wiring/rig setup members', ...
        'spec', ndi.v2.writer.kindSpec('relation', 'member of'), 'rows', sheets.members.main, 'sheets', []);
end
if ~isempty(sheets.wirings.main.cells)
    rows = sheets.wirings.main;
    if ~isempty(sheets.wirings.conditions.cells)
        rows = [rows, sheets.wirings.conditions];
    end
    parts(end+1) = struct('label', 'wiring/connected to', ...
        'spec', ndi.v2.writer.kindSpec('relation', 'connected to'), 'rows', rows, 'sheets', []);
end
end
