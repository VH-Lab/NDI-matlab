function out = csvSheet(action, varargin)
%CSVSHEET Read or write one sheet of a template folder as a CSV file.
%
%   SHEET = ndi.v2.writer.csvSheet('read', FILE, NAME) reads FILE, a CSV
%   whose first line is its header, into a sheet (`name` NAME, `columns`
%   the header, `cells` a rows x columns cell of text: '' for an empty
%   field). Every cell stays text; ndi.v2.writer.parseCell reads it by its
%   column's declared type, so a local_identifier '0001' is never a number.
%
%   ndi.v2.writer.csvSheet('write', FILE, SHEET) writes SHEET to FILE: the
%   header, then one line per row. Text is written as given; a number with
%   15 significant digits, or 17 when 15 do not read back the same double; a
%   numeric vector as a JSON array; a logical as true/false; an empty cell
%   as an empty field.
%
%   The format is RFC 4180: comma-separated, a field that holds a comma, a
%   double quote or a line break is quoted, and a double quote inside it
%   doubled; lines end with LF (CRLF is read too); UTF-8, a leading byte
%   order mark ignored. A blank line is not a row. Builder's choice (the
%   template folder, [the template folder on disk], Jess Haley,
%   2026-12-27, VH-Lab/NDI-matlab#1509): one plain reader and writer, no
%   type guessing, so the same files read the same in Python.
%
%   See also ndi.v2.writer.readFolder, ndi.v2.writer.writeFolder.

switch action
    case 'read'
        out = readSheet(varargin{:});
    case 'write'
        writeSheet(varargin{:});
        out = [];
    otherwise
        error('ndi:v2:writer:csvSheet', 'csvSheet takes ''read'' or ''write'', not "%s".', action);
end
end

function s = readSheet(file, name)
fid = fopen(file, 'r', 'n', 'UTF-8');
if fid < 0
    error('ndi:v2:writer:noFile', 'Cannot read "%s".', file);
end
txt = fread(fid, inf, '*char')';
fclose(fid);
if ~isempty(txt) && double(txt(1)) == 65279
    txt = txt(2:end);   % a byte order mark
end
records = parseRecords(txt);
if isempty(records)
    error('ndi:v2:writer:emptyCsv', '"%s" has no header line.', file);
end
cols = cellfun(@strtrim, records{1}, 'UniformOutput', false);
rows = records(2:end);
cells = cell(numel(rows), numel(cols));
cells(:) = {''};
for r = 1:numel(rows)
    f = rows{r};
    if numel(f) > numel(cols)
        error('ndi:v2:writer:csvWidth', '"%s" line %d has %d fields; its header has %d.', ...
            file, r + 1, numel(f), numel(cols));
    end
    cells(r, 1:numel(f)) = f;
end
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function records = parseRecords(txt)
% RFC 4180 records; a blank line is no record
records = {};
fields = {};
buf = '';
inQuotes = false;
started = false;   % the current record has a field or a character
k = 1;
n = numel(txt);
while k <= n
    ch = txt(k);
    if inQuotes
        if ch == '"'
            if k < n && txt(k + 1) == '"'
                buf(end+1) = '"'; %#ok<AGROW>
                k = k + 2;
                continue;
            end
            inQuotes = false;
        else
            buf(end+1) = ch; %#ok<AGROW>
        end
        k = k + 1;
        continue;
    end
    switch ch
        case '"'
            inQuotes = true;
            started = true;
        case ','
            fields{end+1} = buf; %#ok<AGROW>
            buf = '';
            started = true;
        case {char(10), char(13)}
            if ch == char(13) && k < n && txt(k + 1) == char(10)
                k = k + 1;
            end
            if started || ~isempty(buf)
                fields{end+1} = buf; %#ok<AGROW>
                records{end+1} = fields; %#ok<AGROW>
            end
            fields = {};
            buf = '';
            started = false;
        otherwise
            buf(end+1) = ch; %#ok<AGROW>
            started = true;
    end
    k = k + 1;
end
if inQuotes
    error('ndi:v2:writer:csvQuote', 'A quoted field is not closed.');
end
if started || ~isempty(buf)
    fields{end+1} = buf;
    records{end+1} = fields;
end
end

function writeSheet(file, s)
lines = cell(1, size(s.cells, 1) + 1);
lines{1} = joinFields(s.columns);
for r = 1:size(s.cells, 1)
    lines{r + 1} = joinFields(cellfun(@asText, s.cells(r, :), 'UniformOutput', false));
end
fid = fopen(file, 'w', 'n', 'UTF-8');
if fid < 0
    error('ndi:v2:writer:noFile', 'Cannot write "%s".', file);
end
fwrite(fid, [strjoin(lines, char(10)) char(10)], 'char');
fclose(fid);
end

function t = joinFields(f)
for k = 1:numel(f)
    v = f{k};
    if any(v == ',') || any(v == '"') || any(v == char(10)) || any(v == char(13))
        v = ['"' strrep(v, '"', '""') '"'];
    end
    f{k} = v;
end
t = strjoin(f, ',');
end

function t = asText(x)
if isstring(x)
    x = char(x);
end
if ischar(x)
    t = x;
elseif islogical(x) && isscalar(x)
    t = ternary(x, 'true', 'false');
elseif isnumeric(x) && isscalar(x)
    if isnan(x)
        t = '';
    else
        t = sprintf('%.15g', double(x));
        if str2double(t) ~= double(x)
            t = sprintf('%.17g', double(x));   % the shortest that reads back the same
        end
    end
elseif isempty(x)
    t = '';
elseif (isnumeric(x) || islogical(x)) && isvector(x)
    t = jsonencode(double(x));   % a JSON array, as a matrix cell is given
else
    error('ndi:v2:writer:csvCell', ['A %s cannot be a CSV cell; give it as text (a JSON array ' ...
        'for a matrix) or, for @data, as a side file under data/.'], class(x));
end
end

function out = ternary(c, a, b)
if c
    out = a;
else
    out = b;
end
end
