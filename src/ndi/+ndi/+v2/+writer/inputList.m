function L = inputList(inputFile, inputs)
%INPUTLIST The input files of one write, checked: what its commit's provenance lists.
%
%   L = ndi.v2.writer.inputList(INPUTFILE, INPUTS) turns run's 'InputFile'
%   (one path, the form existing callers use) and 'Inputs' (every file the
%   rows were made from) into one struct array, INPUTFILE first:
%     name     the file's name ('mice.csv')
%     sha256   the SHA-256 of its bytes, lowercase hex
%     path     its original path, in full ('' when the caller gave none)
%     copy     true: the database keeps a copy of the file, by its SHA-256
%
%   [files belong to the data they hold] (Jess Haley, 2026-12-27): "the
%   probe-map file and the input file list go to the write's provenance
%   (each input file's name, SHA-256 and original path)"; [mapping tables
%   travel with the dataset] (Jess Haley, 2026-12-27): "the mapping tables
%   and reshaping configuration a write uses are named among its input
%   files in the commit's provenance, and the database keeps a copy of
%   each, stored by its SHA-256 beside the commit log (not as a v2
%   document)". The caller names them: every file the reshaping script
%   read, the mapping tables and configuration among them, with `copy` true
%   on those the database keeps.
%
%   INPUTS is empty, a path, a list of paths (cellstr or string array), or
%   a struct array or table with any of `name`, `sha256`, `path`, `copy`.
%   An entry needs a path or a name, and a path or a SHA-256:
%     - a path that names a file is hashed; a SHA-256 given with it must
%       match (ndi:v2:writer:inputHashDiffers: a wrong hash is never
%       recorded)
%     - a path that names no file needs its SHA-256 given (a file the
%       script read that is not on this computer now);
%       ndi:v2:writer:noInputFile otherwise
%     - `copy` needs the file (ndi:v2:writer:noInputFile)
%     - `name` defaults to the path's file name
%   A relative path is taken from the current folder. The same file (path
%   and SHA-256) given twice is listed once, its `copy` true if either asks.
%   Anything else malformed is ndi:v2:writer:badInput.
%
%   It reads only the files it hashes, so the same rules port to Python.
%
%   See also ndi.v2.writer.run, ndi.v2.writer.commitInputs.

L = struct('name', {}, 'sha256', {}, 'path', {}, 'copy', {});
if nargin >= 1 && ~isempty(inputFile)
    if ~(ischar(inputFile) || (isstring(inputFile) && isscalar(inputFile)))
        error('ndi:v2:writer:badInput', 'InputFile is one path; give several files with Inputs.');
    end
    L = add(L, entry(struct('path', char(inputFile)), 0));
end
if nargin < 2 || isempty(inputs)
    return;
end
if isa(inputs, 'table')
    inputs = table2struct(inputs);
end
if ischar(inputs) || isstring(inputs) || iscell(inputs)
    if iscell(inputs) && ~iscellstr(inputs) && ~all(cellfun(@(x) isstring(x) && isscalar(x), inputs))
        error('ndi:v2:writer:badInput', 'Inputs given as a list must be a list of paths.');
    end
    paths = cellstr(inputs);
    inputs = struct('path', paths);
end
if ~isstruct(inputs)
    error('ndi:v2:writer:badInput', ...
        'Inputs is a path, a list of paths, or a struct array or table of name, sha256, path, copy.');
end
known = {'name', 'sha256', 'path', 'copy'};
extra = setdiff(fieldnames(inputs), known);
if ~isempty(extra)
    error('ndi:v2:writer:badInput', 'Inputs has a field "%s" (it takes: %s).', ...
        extra{1}, strjoin(known, ', '));
end
for k = 1:numel(inputs)
    L = add(L, entry(inputs(k), k));
end
end

function e = entry(given, k)
where = 'InputFile';
if k > 0
    where = sprintf('Inputs(%d)', k);
end
e = struct('name', text(given, 'name', where), 'sha256', lower(text(given, 'sha256', where)), ...
    'path', text(given, 'path', where), 'copy', false);
if isfield(given, 'copy') && ~isempty(given.copy)
    c = given.copy;
    if ~(islogical(c) || isnumeric(c)) || ~isscalar(c)
        error('ndi:v2:writer:badInput', '%s.copy must be true or false.', where);
    end
    e.copy = logical(c);
end
if isempty(e.path) && isempty(e.name)
    error('ndi:v2:writer:badInput', '%s needs a path or a name.', where);
end
if ~isempty(e.path)
    e.path = absolutePath(e.path);
    [~, n, x] = fileparts(e.path);
    if isempty(e.name)
        e.name = [n x];
    end
end
if ~isempty(e.path) && isfile(e.path)
    h = ndi.v2.writer.sha256hex(e.path, true);
    if ~isempty(e.sha256) && ~strcmp(e.sha256, h)
        error('ndi:v2:writer:inputHashDiffers', ...
            ['%s gives SHA-256 %s for %s, but the file''s bytes hash to %s. A wrong hash is ' ...
             'never recorded: give the file as it was read, or leave sha256 blank.'], ...
            where, e.sha256, e.path, h);
    end
    e.sha256 = h;
elseif e.copy
    error('ndi:v2:writer:noInputFile', ...
        '%s asks the database to keep a copy of %s, but there is no such file.', where, ...
        ternary(isempty(e.path), e.name, e.path));
elseif isempty(e.sha256)
    error('ndi:v2:writer:noInputFile', ...
        ['%s names %s, which is not a file here, and gives no SHA-256: an input is ' ...
         'recorded by its bytes'' hash.'], where, ternary(isempty(e.path), e.name, e.path));
end
if isempty(regexp(e.sha256, '^[0-9a-f]{64}$', 'once'))
    error('ndi:v2:writer:badInput', '%s.sha256 must be 64 hexadecimal digits; it is "%s".', ...
        where, e.sha256);
end
end

function L = add(L, e)
for k = 1:numel(L)
    if strcmp(L(k).sha256, e.sha256) && strcmp(L(k).path, e.path) && strcmp(L(k).name, e.name)
        L(k).copy = L(k).copy || e.copy;
        return;
    end
end
L(end+1) = e;
end

function t = text(s, f, where)
t = '';
if ~isfield(s, f) || isempty(s.(f))
    return;
end
v = s.(f);
if isstring(v) && isscalar(v)
    v = char(v);
end
if ~(ischar(v) && isrow(v))
    error('ndi:v2:writer:badInput', '%s.%s must be text.', where, f);
end
t = strtrim(v);
end

function p = absolutePath(p)
% P as a full path: unchanged when it is one already, else under pwd
if isempty(regexp(p, '^([\\/]|[A-Za-z]:[\\/])', 'once'))
    p = fullfile(pwd, p);
end
end

function out = ternary(c, a, b)
if c
    out = a;
else
    out = b;
end
end
