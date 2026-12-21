function [out, report] = previewReport(where, rows, file, varargin)
%PREVIEWREPORT Preview an import's rows with the v2 writer and write the refusals for review.
%
%   [OUT, REPORT] = ndi.v2.previewReport(WHERE, ROWS, FILE, 'Name', value, ...)
%   runs ROWS (the input of ndi.v2.batch) through the writer's preview
%   against the v2 database WHERE names, writing nothing to it, and writes
%   the refusals to FILE (Markdown), sorted by their hint: likely row error,
%   likely registry gap, can't tell (ndi.v2.writer.refusalReport). The
%   options are ndi.v2.batch's ('Mode', 'Reason', 'By', 'StagedTerms', ...;
%   'Preview' is always true), and 'Title' and 'Legend' (an N x 2 cell
%   {part label, what it holds}) for the report.
%
%   It is the step before an import runs (Jess Haley, 2026-12-21,
%   [the writer checks every row against its binding], on
%   VH-Lab/NDI-matlab#1463: "run its rows through the v2 writer's
%   `preview` and bring the refusals to Jess Haley, sorted into likely row
%   errors and likely registry gaps, using each refusal's hint. The same
%   applies to the Dabrowska ... and Babu ... imports."). Any import whose
%   rows are ndi.v2.batch rows can use it.
%
%   OUT is ndi.v2.writer.refusalReport's; REPORT the writer's own preview
%   report (its `committed` is false).
%
%   See also ndi.v2.writer.refusalReport, ndi.v2.batch,
%   ndi.setup.conv.haley.writerImport.

title = 'v2 writer preview: refusals';
legend = cell(0, 2);
args = {};
for k = 1:2:numel(varargin)
    if strcmpi(varargin{k}, 'Title')
        title = char(varargin{k+1});
    elseif strcmpi(varargin{k}, 'Legend')
        legend = varargin{k+1};
    elseif strcmpi(varargin{k}, 'Preview')
        continue;   % always a preview
    else
        args = [args, varargin(k:k+1)]; %#ok<AGROW>
    end
end
report = ndi.v2.batch(where, rows, args{:}, 'Preview', true);
out = ndi.v2.writer.refusalReport(report, file, title, legend);
end
