function files = writeFolder(folder, items, varargin)
%WRITEFOLDER Write templates, or filled-in rows, to a template folder on disk.
%
%   FILES = ndi.v2.writer.writeFolder(FOLDER, ITEMS, 'Name', value, ...)
%   writes the template folder FOLDER ([the template folder on disk],
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-27; VH-Lab/NDI-matlab#1509) in the layout
%   ndi.v2.writer.readFolder reads (ndi.v2.writer.folderLayout): one CSV
%   per template under entities/, statements/ and relations/ (and times/,
%   methods/, coordinate_systems/, clock_alignments/ for the further
%   kinds), <stem>.<list>.csv for each list sheet, one wiring.csv and a
%   data/ folder for side files.
%
%   ITEMS is a cell array (or struct array) of:
%     * a template (ndi.v2.writer.kindSpec): its empty CSV and the empty
%       CSV of each of its list sheets, headers only (the template output
%       to disk, for a person or a reshaping script to fill in);
%     * a struct with `spec` and `rows` (a table, struct array or sheet:
%       ndi.v2.writer.readInput), and optionally `sheets` (its list sheets)
%       and `label` (the stem of a further kind's table): the rows written
%       as they are given.
%   An `@data` cell that is not text (an array, or the struct the @data
%   column takes) is saved as the variable `data` of data/<stem>_<row>.mat
%   and the cell names that file. A table's CSV that exists is replaced;
%   two items for one file are an error. The derived/ folder beside FOLDER
%   (ndi.v2.writer.derivedFolder) is made too.
%
%   Options:
%     'Wiring'     the wiring sheet (a table or sheet) to write as
%                  wiring.csv; default: an empty one with the columns
%                  probe, channels, subject, epoch, session (Builder's
%                  choice of names, from the import pipeline proposal's
%                  "probe, channel(s), subject, epoch (or "all")", and the
%                  session the epoch, probe and rig are keyed by; its rows
%                  are written by ndi.v2.writer.runSession through
%                  ndi.v2.writer.wiringRows)
%     'LabFolder'  the lab's own files: FOLDER, and the derived/ folder
%                  beside it, must not be inside it (converted files are
%                  "never inside the lab's files")
%
%   FILES is a cellstr of the files written, in full.
%
%   Example:
%     specs = {ndi.v2.writer.kindSpec('entity', 'organism'), ...
%              ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', 'Body Weight')};
%     ndi.v2.writer.writeFolder('/data/import_2026_12/templates', specs, 'LabFolder', '/data/lab');
%
%   See also ndi.v2.writer.readFolder, ndi.v2.writer.derivedFolder.

p = inputParser;
p.addParameter('Wiring', []);
p.addParameter('LabFolder', '');
p.parse(varargin{:});
o = p.Results;
folder = char(folder);
% the derived/ folder beside it, for converted files (and the check that
% neither is inside the lab's files)
ndi.v2.writer.derivedFolder(folder, 'LabFolder', o.LabFolder);
if ~iscell(items)
    items = num2cell(items);
end
files = {};
ensure(folder);
ensure(fullfile(folder, 'data'));
for k = 1:numel(items)
    it = items{k};
    if isfield(it, 'main') && isfield(it, 'kind')
        it = struct('spec', it, 'rows', [], 'sheets', [], 'label', '');
    end
    label = '';
    if isfield(it, 'label')
        label = char(it.label);
    end
    [sub, stem] = ndi.v2.writer.folderLayout('file', it.spec, label);
    ensure(fullfile(folder, sub));
    sheets = sheetsOf(it);
    for s = 1:numel(sheets)
        sh = sheets(s);
        if strcmp(sh.name, 'main')
            f = fullfile(folder, sub, [stem '.csv']);
            sh = sideFileCells(sh, folder, stem);
        else
            f = fullfile(folder, sub, [stem '.' sh.name '.csv']);
        end
        if any(strcmp(files, f))
            error('ndi:v2:writer:twoItems', 'Two items write "%s".', f);
        end
        ndi.v2.writer.csvSheet('write', f, sh);
        files{end+1} = f; %#ok<AGROW>
    end
end
w = o.Wiring;
if isempty(w)
    w = struct('name', 'wiring', 'columns', {{'probe', 'channels', 'subject', 'epoch', 'session'}}, 'cells', {cell(0, 5)});
else
    w = ndi.v2.writer.readInput(w);
    w = w(1);
    w.name = 'wiring';
end
f = fullfile(folder, 'wiring.csv');
ndi.v2.writer.csvSheet('write', f, w);
files{end+1} = f;
end

function sheets = sheetsOf(it)
spec = it.spec;
if ~isfield(it, 'rows') || isempty(it.rows)
    % the template: headers only, the main sheet and every list sheet
    sheets = struct('name', 'main', 'columns', {{spec.main.path}}, ...
        'cells', {cell(0, numel(spec.main))});
    for k = 1:numel(spec.lists)
        sheets(end+1) = struct('name', spec.lists(k).name, ...
            'columns', {{spec.lists(k).columns.path}}, ...
            'cells', {cell(0, numel(spec.lists(k).columns))}); %#ok<AGROW>
    end
    return;
end
more = [];
if isfield(it, 'sheets')
    more = it.sheets;
    if isstruct(more) && isfield(more, 'table')
        more = [{more.name}', {more.table}'];
    end
end
sheets = ndi.v2.writer.readInput(it.rows, more, spec);
end

function sh = sideFileCells(sh, folder, stem)
% a non-text @data cell goes to a side file under data/
c = find(strcmp(sh.columns, '@data'), 1);
if isempty(c)
    return;
end
rc = find(strcmp(sh.columns, '@row'), 1);
for r = 1:size(sh.cells, 1)
    v = sh.cells{r, c};
    if isempty(v) || ischar(v) || (isstring(v) && isscalar(v))
        continue;
    end
    tag = sprintf('%d', r);
    if ~isempty(rc) && ischar(sh.cells{r, rc}) && ~isempty(strtrim(sh.cells{r, rc}))
        tag = regexprep(strtrim(sh.cells{r, rc}), '[^A-Za-z0-9_-]', '_');
    end
    rel = ['data/' regexprep(stem, '[^A-Za-z0-9_-]', '_') '_' tag '.mat'];
    data = v; %#ok<NASGU>
    save(fullfile(folder, rel), 'data');
    sh.cells{r, c} = rel;
end
end

function ensure(d)
if ~isfolder(d)
    mkdir(d);
end
end
