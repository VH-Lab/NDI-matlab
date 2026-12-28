function L = commitInputs(row)
%COMMITINPUTS The input files a commit log row lists, whichever shape recorded them.
%
%   L = ndi.v2.writer.commitInputs(ROW) reads the inputs of ROW, one row of
%   did2.database.sqlitedb.commits (or commitOf), as a struct array of
%   `name`, `sha256`, `path` (and `copy`, true when the database keeps a
%   copy), in the order the write gave them ([files belong to the data they
%   hold], [mapping tables travel with the dataset], Jess Haley,
%   2026-12-27). Two shapes are read:
%
%     1. ROW.inputs, a list (a commit log that keeps the input list itself:
%        VH-Lab/DID-matlab#753)
%     2. ROW.input_name and ROW.input_sha256 alone: the one-file form (its
%        path is not recorded: '')
%
%   ROW.notes is never read: it is prose for people, not data.
%   A row with none of them lists no inputs (an empty struct array).
%
%   See also ndi.v2.writer.run, ndi.v2.writer.inputList.

L = struct('name', {}, 'sha256', {}, 'path', {}, 'copy', {});
if isfield(row, 'inputs') && ~isempty(row.inputs)
    L = normalise(row.inputs);
    return;
end
name = fieldText(row, 'input_name');
sha = fieldText(row, 'input_sha256');
if ~isempty(name) || ~isempty(sha)
    L(1).name = name;
    L(1).sha256 = sha;
    L(1).path = '';
    L(1).copy = false;
end
end

function L = normalise(x)
L = struct('name', {}, 'sha256', {}, 'path', {}, 'copy', {});
if iscell(x)
    x = [x{:}];
end
for k = 1:numel(x)
    L(end+1) = struct('name', fieldText(x(k), 'name'), 'sha256', fieldText(x(k), 'sha256'), ...
        'path', fieldText(x(k), 'path'), ...
        'copy', isfield(x(k), 'copy') && ~isempty(x(k).copy) && logical(x(k).copy)); %#ok<AGROW>
end
end

function t = fieldText(s, f)
t = '';
if isfield(s, f) && ~isempty(s.(f))
    t = char(s.(f));
end
end
