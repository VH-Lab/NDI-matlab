function [parts, info] = readFolder(folder)
%READFOLDER Read a template folder from disk: one write call's parts.
%
%   [PARTS, INFO] = ndi.v2.writer.readFolder(FOLDER) reads the template
%   folder FOLDER ([the template folder on disk], did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27;
%   VH-Lab/NDI-matlab#1509) and returns PARTS, the struct array
%   ndi.v2.writer.run and ndi.v2.batch's parts take (`label`, `spec`,
%   `rows`, `sheets`; ndi.v2.writer.part), one per table:
%
%     entities/<type>.csv, statements/<...>.csv, relations/<relation>.csv,
%     and times/, methods/, coordinate_systems/, clock_alignments/
%                       one table each; its template from its file name
%                       (ndi.v2.writer.folderLayout); the part's label is
%                       '<folder>/<stem>'
%     <stem>.<list>.csv beside a table: its list sheet <list>
%                       (conditions, method.parameters, relatum_id, ...)
%     wiring.csv        read as a sheet into INFO.wiring; not a part:
%                       ndi.v2.writer.runSession makes its rows into the
%                       rig setup groups, memberships and wirings
%                       (ndi.v2.writer.wiringParts) in the step 'rows
%                       naming epochs'
%     data/             side files: an `@data` cell naming data/<file>.mat
%                       is that file's variable `data` (the struct or array
%                       the @data column takes); any other side file name
%                       is refused
%
%   Every cell is text (ndi.v2.writer.csvSheet), parsed by its column's
%   declared type when the rows are planned. Builder's choices: an `@file`
%   or `@location` cell that is a relative path is taken from FOLDER; a
%   CSV of a folder the layout does not know, or a list sheet with no
%   table, is an error (ndi:v2:writer:badFolder); the derived/ folder
%   (ndi.v2.writer.derivedFolder) is never read as tables.
%
%   INFO:
%     folder   FOLDER, in full
%     tables   struct array: part, file, rows (the denominator), sheets
%              (its list sheets' names), files (its CSVs and side files)
%     wiring   the wiring sheet ([] when there is no wiring.csv)
%     inputs   cellstr: every file read (the CSVs and the side files),
%              in full, for run's 'Inputs' (the write's provenance)
%
%   Example:
%     [parts, info] = ndi.v2.writer.readFolder('/data/lab/import_2026_12');
%     r = ndi.v2.writer.run(dataset, parts, 'Preview', true, 'Inputs', info.inputs);
%     % (the wiring rows: ndi.v2.writer.runSession, or ndi.v2.writer.wiringParts(info.wiring))
%
%   See also ndi.v2.writer.writeFolder, ndi.v2.writer.folderLayout.

folder = absolute(char(folder));
if ~isfolder(folder)
    error('ndi:v2:writer:noFolder', '"%s" is not a folder.', folder);
end
info = struct('folder', folder, 'tables', struct('part', {}, 'file', {}, 'rows', {}, 'sheets', {}, 'files', {}), ...
    'wiring', [], 'inputs', {{}});
parts = struct('label', {}, 'spec', {}, 'rows', {}, 'sheets', {});
layout = ndi.v2.writer.folderLayout('folders');
here = dir(folder);
for k = 1:numel(here)
    d = here(k);
    if d.isdir && ~any(strcmp(d.name, [{'.', '..', 'data', 'derived'}, layout(:, 1)']))
        error('ndi:v2:writer:badFolder', ['"%s" holds a folder "%s" a template folder does not ' ...
            'have (%s, data).'], folder, d.name, strjoin(layout(:, 1)', ', '));
    end
    if ~d.isdir && endsWith(lower(d.name), '.csv')
        if ~strcmpi(d.name, 'wiring.csv')
            error('ndi:v2:writer:badFolder', ['"%s" is not a table of a template folder: tables go ' ...
                'under %s; only wiring.csv is at the top.'], d.name, strjoin(layout(:, 1)', ', '));
        end
        f = fullfile(folder, d.name);
        info.wiring = ndi.v2.writer.csvSheet('read', f, 'wiring');
        info.inputs{end+1} = f;
    end
end
for s = 1:size(layout, 1)
    sub = fullfile(folder, layout{s, 1});
    if ~isfolder(sub)
        continue;
    end
    files = dir(fullfile(sub, '*.csv'));
    names = sort({files.name});
    stems = regexprep(names, '\.csv$', '', 'ignorecase');
    isTable = ~contains(stems, '.');
    for t = find(isTable)
        stem = stems{t};
        f = fullfile(sub, names{t});
        main = ndi.v2.writer.csvSheet('read', f, 'main');
        info.inputs{end+1} = f;
        spec = ndi.v2.writer.folderLayout('spec', layout{s, 1}, stem, main.columns);
        main = sideFiles(main, folder);
        [main, used] = sideFileCells(main, folder);
        info.inputs = [info.inputs, used];
        own = [{f}, used];
        lists = struct('name', {}, 'columns', {}, 'cells', {});
        listNames = {};
        for l = find(startsWith(stems, [stem '.']))
            listName = stems{l}(numel(stem) + 2:end);
            fl = fullfile(sub, names{l});
            lists(end+1) = ndi.v2.writer.csvSheet('read', fl, listName); %#ok<AGROW>
            listNames{end+1} = listName; %#ok<AGROW>
            info.inputs{end+1} = fl;
            own{end+1} = fl; %#ok<AGROW>
        end
        label = [layout{s, 1} '/' stem];
        p = ndi.v2.writer.part(spec.kind, label, main, 'Spec', spec, 'Sheets', lists);
        parts(end+1) = p; %#ok<AGROW>
        info.tables(end+1) = struct('part', label, 'file', f, 'rows', size(main.cells, 1), ...
            'sheets', {listNames}, 'files', {own});
    end
    % a list sheet whose table is not in the folder
    for l = find(~isTable)
        owner = strtok(stems{l}, '.');
        if ~any(strcmp(stems(isTable), owner))
            error('ndi:v2:writer:badFolder', '%s/%s names a table "%s" the folder does not hold.', ...
                layout{s, 1}, names{l}, owner);
        end
    end
end
end

function main = sideFiles(main, folder)
% an @file or @location cell given as a relative path is taken from FOLDER
for c = find(ismember(main.columns, {'@file', '@location'}))
    for r = 1:size(main.cells, 1)
        v = main.cells{r, c};
        if ischar(v) && ~isempty(strtrim(v)) && ~isAbsolute(strtrim(v))
            main.cells{r, c} = fullfile(folder, strtrim(v));
        end
    end
end
end

function [main, used] = sideFileCells(main, folder)
% an @data cell names a side file under data/: its variable `data`
used = {};
c = find(strcmp(main.columns, '@data'), 1);
if isempty(c)
    return;
end
for r = 1:size(main.cells, 1)
    v = strtrim(main.cells{r, c});
    if isempty(v)
        continue;
    end
    rel = strrep(v, '\', '/');
    if ~startsWith(rel, 'data/') || contains(rel, '..') || ~endsWith(lower(rel), '.mat')
        error('ndi:v2:writer:badSideFile', ['Row %d''s @data "%s": an @data cell names a .mat ' ...
            'side file under data/ (data/<name>.mat), holding the variable `data`.'], r, v);
    end
    f = fullfile(folder, rel);
    if ~isfile(f)
        error('ndi:v2:writer:badSideFile', 'Row %d''s @data side file "%s" is not there.', r, f);
    end
    s = load(f, 'data');
    if ~isfield(s, 'data')
        error('ndi:v2:writer:badSideFile', 'Row %d''s @data side file "%s" holds no variable `data`.', r, f);
    end
    main.cells{r, c} = s.data;
    used{end+1} = f; %#ok<AGROW>
end
end

function tf = isAbsolute(p)
tf = startsWith(p, '/') || startsWith(p, '\') || ~isempty(regexp(p, '^[A-Za-z]:[\\/]', 'once'));
end

function p = absolute(p)
if ~isAbsolute(p)
    p = fullfile(pwd, p);
end
end
