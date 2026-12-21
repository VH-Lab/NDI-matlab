function out = refusalReport(report, file, title, legend)
%REFUSALREPORT A writer preview's refusals, sorted by their hint, for a person to review.
%
%   OUT = ndi.v2.writer.refusalReport(REPORT) sorts the refusals of a v2
%   writer report (ndi.v2.batch or ndi.entity/statement/relation .preview)
%   into groups by each refusal's hint ([a refusal hints at its kind], Jess
%   Haley, 2026-12-21: the person decides whether a refusal is a row to
%   change or a change to stage; the hint is the code's guess). The groups,
%   in order:
%     likely_row_error      hint 'likely error': the row is probably wrong
%     likely_registry_gap   hint 'likely gap': the registry probably lacks it
%     cant_tell             hint 'can''t tell'
%     another_variable      hint 'another variable': a new value kind for a
%                           registered variable (a better-fitting or new
%                           variable is the fix)
%     other_hint            any other hint, kept as written
%     no_hint               a refusal with no hint: not about a binding
%                           (an unresolved edge, a duplicate key, a row the
%                           interim placement rule refuses, ...), or a writer
%                           that gives no hints yet
%   Before an import runs, its rows go through the writer's preview and the
%   refusals go to Jess Haley sorted this way (VH-Lab/NDI-matlab#1463,
%   Jess Haley, 2026-12-21, [the writer checks every row against its
%   binding]).
%
%   OUT = ndi.v2.writer.refusalReport(REPORT, FILE) also writes the report
%   to FILE as Markdown; OUT = ...(REPORT, FILE, TITLE) heads it with TITLE;
%   OUT = ...(REPORT, FILE, TITLE, LEGEND), LEGEND an N x 2 cell {part
%   label, what the part holds}, lists the parts first (a report names a
%   part by its label, 'statements{3}').
%
%   OUT (plain data), denominators first:
%     rows       REPORT.rows (rows per part and sheet)
%     outcomes   REPORT.outcomes
%     refusals   how many refusals, in all
%     groups     struct array, one per group in the order above: key,
%                title, count, rows (how many distinct part:row it names),
%                by_code (struct array: code, column, count), refusals
%                (the refusals themselves, as REPORT has them)
%     file       FILE, or ''
%
%   A refusal's `hint`, `hint_reason` and `fixes` are read when the writer
%   gives them (VH-Lab/NDI-matlab#1466); a refusal without them is in
%   no_hint. Nothing is guessed: the grouping is the writer's hint, never a
%   reading of the refusal's code.
%
%   See also ndi.v2.previewReport, ndi.v2.batch.

if nargin < 2
    file = '';
end
if nargin < 3 || isempty(title)
    title = 'v2 writer preview: refusals';
end
if nargin < 4
    legend = cell(0, 2);
end
defs = {'likely_row_error', 'likely error', 'Likely row error (change the row)'; ...
        'likely_registry_gap', 'likely gap', 'Likely registry gap (stage the term or binding)'; ...
        'cant_tell', 'can''t tell', 'Can''t tell'; ...
        'another_variable', 'another variable', 'Another variable (a new value kind for a registered variable)'; ...
        'other_hint', '', 'Another hint'; ...
        'no_hint', '', 'No hint (not a binding refusal)'};
ref = report.refusals;
if isempty(ref)
    ref = struct('part', {}, 'row', {}, 'sheet', {}, 'column', {}, 'value', {}, 'code', {}, 'sentence', {});
end
hints = cell(1, numel(ref));
for k = 1:numel(ref)
    hints{k} = '';
    if isfield(ref, 'hint') && ~isempty(ref(k).hint)
        hints{k} = strtrim(char(ref(k).hint));
    end
end
out = struct('rows', fieldOr(report, 'rows', []), 'outcomes', fieldOr(report, 'outcomes', []), ...
    'refusals', numel(ref), 'groups', [], 'file', char(file));
known = defs(1:4, 2)';
groups = struct('key', {}, 'title', {}, 'count', {}, 'rows', {}, 'by_code', {}, 'refusals', {});
for g = 1:size(defs, 1)
    switch defs{g, 1}
        case 'other_hint'
            in = ~cellfun(@isempty, hints) & ~ismember(lower(hints), known);
        case 'no_hint'
            in = cellfun(@isempty, hints);
        otherwise
            in = strcmpi(hints, defs{g, 2});
    end
    r = ref(in);
    groups(end+1) = struct('key', defs{g, 1}, 'title', defs{g, 3}, 'count', numel(r), ...
        'rows', numel(unique(arrayfun(@(x) sprintf('%s:%d', char(x.part), x.row), r, ...
        'UniformOutput', false))), 'by_code', byCode(r), 'refusals', r); %#ok<AGROW>
end
out.groups = groups;
if ~isempty(file)
    writeMarkdown(out, file, title, legend);
end
end

% ---------------------------------------------------------------------------

function c = byCode(r)
c = struct('code', {}, 'column', {}, 'count', {});
if isempty(r)
    return;
end
keys = arrayfun(@(x) [char(x.code) char(0) char(x.column)], r, 'UniformOutput', false);
[u, ~, j] = unique(keys);
n = accumarray(j(:), 1);
[n, order] = sort(n, 'descend');
for k = 1:numel(order)
    parts = strsplit(u{order(k)}, char(0));
    if numel(parts) < 2, parts{2} = ''; end
    c(end+1) = struct('code', parts{1}, 'column', parts{2}, 'count', n(k)); %#ok<AGROW>
end
end

function writeMarkdown(out, file, title, legend)
L = {['# ' title], ''};
L{end+1} = '## Denominators';
L{end+1} = '';
if isstruct(out.rows) && ~isempty(out.rows)
    L{end+1} = '| part | sheet | rows |';
    L{end+1} = '|---|---|---|';
    for k = 1:numel(out.rows)
        L{end+1} = sprintf('| %s | %s | %d |', cellText(out.rows(k).part), ...
            cellText(out.rows(k).sheet), out.rows(k).rows); %#ok<AGROW>
    end
    L{end+1} = '';
end
if isstruct(out.outcomes)
    f = fieldnames(out.outcomes);
    L{end+1} = ['outcomes: ' strjoin(cellfun(@(x) sprintf('%s %d', x, out.outcomes.(x)), f, ...
        'UniformOutput', false), ', ')];
end
L{end+1} = sprintf('refusals: %d', out.refusals);
L{end+1} = '';
L{end+1} = 'Nothing was written: this is a preview. A call with any refusal commits nothing.';
L{end+1} = 'The groups are the writer''s hints, a guess from checks the code can make: each';
L{end+1} = 'refusal is still a row to change or a change to stage, and the person decides.';
L{end+1} = '';
if ~isempty(legend)
    L{end+1} = '## Parts';
    L{end+1} = '';
    L{end+1} = '| part | holds |';
    L{end+1} = '|---|---|';
    for k = 1:size(legend, 1)
        L{end+1} = sprintf('| %s | %s |', cellText(legend{k, 1}), cellText(legend{k, 2})); %#ok<AGROW>
    end
    L{end+1} = '';
end
L{end+1} = '## Summary';
L{end+1} = '';
L{end+1} = '| group | refusals | rows |';
L{end+1} = '|---|---|---|';
for g = 1:numel(out.groups)
    L{end+1} = sprintf('| %s | %d | %d |', out.groups(g).title, out.groups(g).count, ...
        out.groups(g).rows); %#ok<AGROW>
end
for g = 1:numel(out.groups)
    G = out.groups(g);
    L{end+1} = ''; %#ok<AGROW>
    L{end+1} = sprintf('## %s: %d', G.title, G.count); %#ok<AGROW>
    if G.count == 0
        continue;
    end
    L{end+1} = ''; %#ok<AGROW>
    L{end+1} = '| code | column | refusals |'; %#ok<AGROW>
    L{end+1} = '|---|---|---|'; %#ok<AGROW>
    for k = 1:numel(G.by_code)
        L{end+1} = sprintf('| %s | %s | %d |', cellText(G.by_code(k).code), ...
            cellText(G.by_code(k).column), G.by_code(k).count); %#ok<AGROW>
    end
    L{end+1} = ''; %#ok<AGROW>
    L{end+1} = '| part | row | sheet | column | value | code | sentence | why this hint | change the row | stage instead |'; %#ok<AGROW>
    L{end+1} = '|---|---|---|---|---|---|---|---|---|---|'; %#ok<AGROW>
    for k = 1:numel(G.refusals)
        x = G.refusals(k);
        why = ''; fixRow = ''; fixStage = '';
        if isfield(x, 'hint_reason'), why = x.hint_reason; end
        if isfield(x, 'fixes') && isstruct(x.fixes)
            if isfield(x.fixes, 'row'), fixRow = x.fixes.row; end
            if isfield(x.fixes, 'stage'), fixStage = x.fixes.stage; end
        end
        L{end+1} = sprintf('| %s | %d | %s | %s | %s | %s | %s | %s | %s | %s |', ...
            cellText(x.part), x.row, cellText(x.sheet), cellText(x.column), cellText(x.value), ...
            cellText(x.code), cellText(x.sentence), cellText(why), cellText(fixRow), ...
            cellText(fixStage)); %#ok<AGROW>
    end
end
fid = fopen(file, 'w', 'n', 'UTF-8');
if fid < 0
    error('ndi:v2:writer:reportFile', 'Cannot write the refusal report to %s.', file);
end
closer = onCleanup(@() fclose(fid));
fprintf(fid, '%s\n', L{:});
end

function t = cellText(x)
% one Markdown table cell: text on one line, with | escaped
if isnumeric(x) || islogical(x)
    t = mat2str(double(x));
elseif isstring(x)
    t = char(strjoin(x, ' '));
else
    t = char(x);
end
t = regexprep(t, '[\r\n]+', ' ');
t = strrep(t, '|', '\|');
end

function v = fieldOr(s, name, default)
v = default;
if isstruct(s) && isfield(s, name)
    v = s.(name);
end
end
