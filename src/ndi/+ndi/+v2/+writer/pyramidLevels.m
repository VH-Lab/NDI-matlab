function [levels, problems] = pyramidLevels(values, pyramid, axes)
%PYRAMIDLEVELS The reduced levels of a pyramid, computed from the full-resolution data.
%
%   [LEVELS, PROBLEMS] = ndi.v2.writer.pyramidLevels(VALUES, PYRAMID, AXES)
%   computes each level PYRAMID lists from VALUES, the full-resolution array
%   of one data body, and returns what each level's `sampled_body` holds.
%   It writes nothing and builds no document: ndi.v2.writer.plan makes the
%   bodies (the `Pyramid` option of a row's `@data`), and the same code ports
%   to Python. It is plain code: it runs without the schema, a database or
%   a toolbox.
%
%   The decisions it builds (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, all Jess Haley):
%     [pyramids are a data-body option] (2026-12-21): the full-resolution
%       `sampled_body` plus downsampled levels, each tied to the full one.
%     [a pyramid level is a reduction of the full data] (2026-12-22): every
%       level is computed here from VALUES, the full data, never from
%       another level.
%     [anti-aliased decimation is a reduction] (2026-12-22): mean, maximum,
%       minimum, the min/max envelope (an extra dimension of length 2), and
%       anti-aliased decimation (a low-pass whose cutoff follows from the
%       reduction factor, then every nth sample); sum for counts; nearest or
%       mode for masks and labels. The reduction is recorded in the body's
%       `conditions`.
%     [the pyramid reduction terms] (2026-12-22) and [the statistics a
%       pyramid level names] (2026-12-26): the statistic is one of Arithmetic
%       Mean (NCIT:C53319), Maximum (NCIT:C25564; STATO:0000151 "maximum
%       observed value" is read as it, [one term for maximum], 2026-12-27,
%       and a level is still written NCIT:C25564 until the writer switches),
%       minimum observed value (STATO:0000150), Sum (NCIT:C25697), Mode (NCIT:C53320),
%       nearest-neighbor interpolation (wikidata:Q4202129), Median
%       (NCIT:C28007) or anti-aliased decimation (EMPTY:0000595), named by
%       the condition `statistic` (STATO:0000039); an envelope level names
%       no statistic, its length-2 dimension of minimum and maximum is
%       enough.
%     [a decimated level names its filter] (2026-12-26): a decimated level
%       records filter type (EMPTY:0000596), filter order (EMPTY:0000394)
%       and Filter Cutoff Frequency (NCIT:C94895); without them it is
%       refused.
%
%   VALUES is a real numeric or logical array with D dimensions (D = numel
%   of AXES; a column vector is one dimension).
%
%   PYRAMID lists the levels: a struct array, a cell array of structs, or
%   the same as JSON text. Each level has
%     factor     the reduction factor along each of the D dimensions,
%                positive whole numbers (1 leaves a dimension as it is); a
%                scalar is the factor along the first dimension, the others
%                1
%     statistic  the reduction: the term ({node, name}), its CURIE or its
%                registered name, or one of the words mean, max, maximum,
%                min, minimum, sum, mode, nearest, median, decimation; or
%                'envelope' for the min/max envelope
%     filter     (decimation only) a struct: `type` (a term, CURIE or
%                registered name: Butterworth filter, wikidata:Q1018162, or
%                Finite Impulse Response filter, wikidata:Q117785), `order`
%                (a whole number) and `cutoff` (in hertz)
%
%   AXES is a struct array, one per dimension of VALUES, with `spacing_s`:
%   the spacing between samples in seconds where the dimension has a
%   regular covariate in seconds ([] otherwise). Only decimation reads it.
%
%   LEVELS is a struct array, one per level that passes, in PYRAMID's
%   order:
%     index       the level's position in PYRAMID
%     role        the text the level's body id is minted from (factor,
%                 statistic and filter, so a re-run, or a reordered list,
%                 keeps ids)
%     factor      1 x D
%     statistic   {node, name}, or [] for the envelope
%     envelope    true for the min/max envelope
%     filter      [] or struct type ({node, name}), order, cutoff (hertz)
%     values      the level's array, of VALUES' class; an envelope's has a
%                 last dimension of length 2 (minimum, then maximum)
%     size        the level's extent along each of its dimensions
%     offset      1 x D: where, in full-resolution samples from the full
%                 body's first, the level's first sample sits along each
%                 dimension ((factor-1)/2, the block centre, for a block
%                 statistic and the envelope; 0, the kept sample, for
%                 nearest and decimation)
%     conditions  cell of plain condition entries (variable plus one of
%                 term, count, or numeric with unit), in the order written
%   PROBLEMS is a struct array (level, field, code, sentence), one per
%   level refused; a refused level is not in LEVELS.
%
%   Builder's choices (VH-Lab/NDI-matlab#1007): a block that runs past the
%   end of a dimension is reduced over the samples it has, so a level has
%   ceil(n/factor) samples and every full-resolution sample is in one block;
%   mean, sum and median include NaN (a block with NaN gives NaN), maximum,
%   minimum and the envelope skip it, as MATLAB's max and min do; the
%   median of a block with an even number of samples is the lower of its
%   two middle values, so every median is a value the block holds
%   ([the default pyramid reductions], did-schema
%   docs/plans/did_v2_go_forward_class_audit.md); mode
%   breaks a tie with the smallest value; nearest keeps the first sample of
%   each block; a level is stored in VALUES' class (the owner's data_type,
%   which a body cannot restate): every level, suggested or given, with any
%   statistic, keeps the source's element type (an int8 or uint16 image's
%   levels are int8 or uint16), so a mean or decimated level of integer data
%   is rounded to the nearest integer, and a level whose values the class cannot hold
%   is refused rather than clipped; logical data takes maximum, minimum,
%   mode, nearest and the envelope only. Decimation reduces exactly one
%   dimension, one with a spacing in seconds; its cutoff must be above 0 and
%   at most the level's Nyquist frequency (half its sample rate). A
%   Butterworth filter is designed here (bilinear transform) and applied
%   once, forward, from its steady state at the first sample; an FIR filter
%   is a Hamming-windowed sinc with order+1 taps (an even order), applied
%   centred, so it shifts nothing. Other filter types are refused: the
%   writer cannot compute them.
%
%   See also ndi.v2.writer.plan, ndi.v2.writer.sampledData.

levels = emptyLevels();
problems = struct('level', {}, 'field', {}, 'code', {}, 'sentence', {});
D = numel(axes);
if ~(isnumeric(values) || islogical(values)) || ~isreal(values)
    problems(end+1) = problem(0, '', 'bad data', ...
        'A pyramid is computed from a real numeric or logical array.');
    return;
end
if ndims(values) > max(D, 2) || (D == 1 && ~iscolumn(values) && ~isempty(values))
    problems(end+1) = problem(0, '', 'bad data', sprintf( ...
        'The data has %d dimensions; its dimensions list has %d.', ndims(values), D));
    return;
end
[specs, why] = readPyramid(pyramid);
if ~isempty(why)
    problems(end+1) = problem(0, '', 'bad pyramid', why);
    return;
end
sz = size(values);
sz(end+1:D) = 1;
sz = sz(1:D);
roles = {};
for k = 1:numel(specs)
    [lv, p] = oneLevel(values, specs{k}, k, D, sz, axes);
    if ~isempty(p)
        problems(end+1) = p; %#ok<AGROW>
        continue;
    end
    if any(strcmp(roles, lv.role))
        problems(end+1) = problem(k, '', 'duplicate level', sprintf( ...
            'Level %d repeats an earlier level (%s).', k, lv.role)); %#ok<AGROW>
        continue;
    end
    roles{end+1} = lv.role; %#ok<AGROW>
    levels(end+1) = lv; %#ok<AGROW>
end
end

% ---------------------------------------------------------------------------

function [lv, p] = oneLevel(values, s, k, D, sz, axes)
lv = [];
p = [];
if ~isstruct(s) || ~isscalar(s)
    p = problem(k, '', 'bad pyramid', sprintf('Level %d is not a struct.', k));
    return;
end
% factor
if ~isfield(s, 'factor') || isempty(s.factor) || ~isnumeric(s.factor)
    p = problem(k, 'factor', 'bad factor', sprintf( ...
        'Level %d needs `factor`: one positive whole number per dimension (%d).', k, D));
    return;
end
f = double(s.factor(:)');
if isscalar(f) && D > 1
    f = [f, ones(1, D - 1)];
end
if numel(f) ~= D || any(f < 1) || any(f ~= round(f)) || any(~isfinite(f))
    p = problem(k, 'factor', 'bad factor', sprintf( ...
        'Level %d''s factor %s is not one positive whole number per dimension (%d).', ...
        k, mat2str(double(s.factor)), D));
    return;
end
if all(f == 1)
    p = problem(k, 'factor', 'bad factor', sprintf( ...
        'Level %d reduces nothing (every factor is 1): the full-resolution body is that level.', k));
    return;
end
% statistic
if ~isfield(s, 'statistic') || isempty(s.statistic)
    p = problem(k, 'statistic', 'missing statistic', sprintf( ...
        ['Level %d names no statistic: give mean, maximum, minimum, sum, mode, nearest, ' ...
         'median, decimation (with its filter), or envelope.'], k));
    return;
end
[stat, envelope] = statisticOf(s.statistic);
if isempty(stat) && ~envelope
    p = problem(k, 'statistic', 'statistic not on the list', sprintf( ...
        ['Level %d''s statistic %s is not one a pyramid level may name ([the statistics a ' ...
         'pyramid level names]): Arithmetic Mean, Maximum, minimum observed value, Sum, ' ...
         'Mode, nearest-neighbor interpolation, Median, anti-aliased decimation, or the ' ...
         'min/max envelope.'], k, describeTerm(s.statistic)));
    return;
end
isDecimation = ~envelope && strcmp(stat.node, 'EMPTY:0000595');
cls = class(values);
if islogical(values) && ~envelope && ~any(strcmp(stat.node, ...
        {'NCIT:C25564', 'STATO:0000151', 'STATO:0000150', 'NCIT:C53320', 'wikidata:Q4202129'}))
    p = problem(k, 'statistic', 'statistic for data type', sprintf( ...
        ['Level %d: %s of logical data is not logical. A mask takes maximum, minimum, mode, ' ...
         'nearest or the envelope.'], k, stat.name));
    return;
end
filt = [];
if isfield(s, 'filter') && ~isempty(s.filter) && ~isDecimation
    p = problem(k, 'filter', 'filter without decimation', sprintf( ...
        ['Level %d names a filter but its statistic is %s: a level names an anti-aliasing ' ...
         'filter only for anti-aliased decimation ([pyramid levels are coarser versions of ' ...
         'the signal they sit on]); any other filter makes a different signal.'], k, ...
        statName(stat, envelope)));
    return;
end
if isDecimation
    [filt, p] = filterOf(s, k, f, axes);
    if ~isempty(p)
        return;
    end
end
% compute
if envelope
    lo = blockReduce(values, f, 'min');
    hi = blockReduce(values, f, 'max');
    out = cat(D + 1, lo, hi);
elseif isDecimation
    out = decimateAlong(values, filt);
else
    out = blockReduce(values, f, stat.node);
end
[out, why] = castTo(out, cls);
if ~isempty(why)
    p = problem(k, 'statistic', 'type cannot hold', sprintf('Level %d: %s', k, why));
    return;
end
offset = (f - 1) / 2;
if ~envelope && any(strcmp(stat.node, {'wikidata:Q4202129', 'EMPTY:0000595'}))
    offset = zeros(1, D);
end
osz = ceil(sz ./ f);
if envelope
    osz = [osz, 2];
end
lv = struct('index', k, 'role', roleOf(f, stat, envelope, filt), 'factor', f, 'statistic', [], ...
    'envelope', envelope, 'filter', filt, 'values', out, 'size', osz, 'offset', offset, ...
    'conditions', {conditionsOf(stat, envelope, filt)});
if ~envelope
    lv.statistic = stat;
end
end

function [stat, envelope] = statisticOf(x)
% the decided statistic a level names, or [] (envelope true for 'envelope')
envelope = false;
stat = [];
list = statistics();
node = '';
name = '';
if isstruct(x) && isscalar(x)
    if isfield(x, 'node'); node = strtrim(char(x.node)); end
    if isfield(x, 'name'); name = strtrim(char(x.name)); end
elseif ischar(x) || (isstring(x) && isscalar(x))
    w = strtrim(char(x));
    if strcmpi(w, 'envelope')
        envelope = true;
        return;
    end
    if ~isempty(regexp(w, '^[A-Za-z][A-Za-z0-9_.-]*:[^\s/]+$', 'once'))
        node = w;
    else
        name = w;
    end
else
    return;
end
for k = 1:size(list, 1)
    % the row's term, then the other terms the writer reads as it
    nodes = [list(k, 1), list{k, 4}(:, 1)'];
    names = [list(k, 2), list{k, 4}(:, 2)'];
    if ~isempty(node)
        j = find(strcmpi(node, nodes), 1);
        if isempty(j)
            continue;
        end
        if ~isempty(name) && ~strcmpi(name, names{j})
            return;   % a node and a name that disagree name nothing
        end
    elseif isempty(name) || ~(any(strcmpi(name, names)) || any(strcmpi(name, list{k, 3})))
        continue;
    end
    % the row's own term is what the level is written with
    stat = struct('node', list{k, 1}, 'name', list{k, 2});
    return;
end
end

function list = statistics()
% node, registered name, the words the writer also reads, and the other
% terms ({node, name} rows) the writer reads as the same statistic. A level
% is written with the row's own node and name. [one term for maximum]
% (Decided by Jess Haley, 2026-12-27; VH-Lab/NDI-matlab#1502): maximum
% moves from NCIT:C25564 'Maximum' to STATO:0000151 'maximum observed
% value'; both are read before the writer switches.
none = cell(0, 2);
list = { ...
    'NCIT:C53319', 'Arithmetic Mean', {'mean', 'average'}, none; ...
    'NCIT:C25564', 'Maximum', {'max', 'maximum'}, {'STATO:0000151', 'maximum observed value'}; ...
    'STATO:0000150', 'minimum observed value', {'min', 'minimum'}, none; ...
    'NCIT:C25697', 'Sum', {'sum'}, none; ...
    'NCIT:C53320', 'Mode', {'mode'}, none; ...
    'wikidata:Q4202129', 'nearest-neighbor interpolation', {'nearest', 'nearest neighbor', 'nearest-neighbor'}, none; ...
    'NCIT:C28007', 'Median', {'median'}, none; ...
    'EMPTY:0000595', 'anti-aliased decimation', {'decimation', 'decimate'}, none};
end

function [filt, p] = filterOf(s, k, f, axes)
filt = [];
p = [];
missing = {};
fl = [];
if isfield(s, 'filter') && isstruct(s.filter) && isscalar(s.filter)
    fl = s.filter;
end
names = {'type', 'filter type'; 'order', 'filter order'; 'cutoff', 'Filter Cutoff Frequency'};
for m = 1:size(names, 1)
    if isempty(fl) || ~isfield(fl, names{m, 1}) || isempty(fl.(names{m, 1}))
        missing{end+1} = names{m, 2}; %#ok<AGROW>
    end
end
if ~isempty(missing)
    p = problem(k, 'filter', 'missing filter', sprintf( ...
        ['Level %d is anti-aliased decimation, which must record its filter ([a decimated ' ...
         'level names its filter]): give filter.type, filter.order and filter.cutoff (in ' ...
         'hertz). Missing: %s.'], k, strjoin(missing, ', ')));
    return;
end
type = filterType(fl.type);
if isempty(type)
    p = problem(k, 'filter.type', 'filter not computed', sprintf( ...
        ['Level %d''s filter type %s is not one the writer computes: Butterworth filter ' ...
         '(wikidata:Q1018162) or Finite Impulse Response filter (wikidata:Q117785).'], ...
        k, describeTerm(fl.type)));
    return;
end
order = fl.order;
if ~isnumeric(order) || ~isscalar(order) || order < 1 || order ~= round(order)
    p = problem(k, 'filter.order', 'bad filter', sprintf( ...
        'Level %d''s filter order must be one whole number of at least 1.', k));
    return;
end
order = double(order);
if strcmp(type.node, 'wikidata:Q117785') && mod(order, 2) ~= 0
    p = problem(k, 'filter.order', 'bad filter', sprintf( ...
        ['Level %d: an FIR filter''s order must be even (order+1 taps, centred on the ' ...
         'sample it filters), so the level is not shifted by half a sample.'], k));
    return;
end
if strcmp(type.node, 'wikidata:Q1018162') && order > 12
    p = problem(k, 'filter.order', 'bad filter', sprintf( ...
        'Level %d: a Butterworth order above 12 is not computed (its design is not stable).', k));
    return;
end
cutoff = fl.cutoff;
if ~isnumeric(cutoff) || ~isscalar(cutoff) || ~isfinite(cutoff) || cutoff <= 0
    p = problem(k, 'filter.cutoff', 'bad filter', sprintf( ...
        'Level %d''s filter cutoff must be one positive number, in hertz.', k));
    return;
end
dims = find(f > 1);
if numel(dims) ~= 1
    p = problem(k, 'factor', 'bad factor', sprintf( ...
        ['Level %d: anti-aliased decimation reduces exactly one dimension, one sampled in ' ...
         'time; its factor reduces %d.'], k, numel(dims)));
    return;
end
dt = [];
if isfield(axes, 'spacing_s')
    dt = axes(dims).spacing_s;
end
if isempty(dt) || ~isnumeric(dt) || ~isscalar(dt) || ~(dt > 0)
    p = problem(k, 'factor', 'no sample rate', sprintf( ...
        ['Level %d: the decimated dimension (%d) has no regular covariate in seconds, so ' ...
         'its sample rate, and the cutoff''s place against it, is not known.'], k, dims));
    return;
end
fs = 1 / double(dt);
nyquist = fs / f(dims) / 2;
if cutoff > nyquist * (1 + 1e-9)
    p = problem(k, 'filter.cutoff', 'cutoff above Nyquist', sprintf( ...
        ['Level %d: a cutoff of %g Hz is above the level''s Nyquist frequency (%g Hz: half ' ...
         'of %g Hz / %d), so the level would alias; the cutoff follows from the factor ' ...
         '([anti-aliased decimation is a reduction]).'], k, cutoff, nyquist, fs, f(dims)));
    return;
end
filt = struct('type', type, 'order', order, 'cutoff', double(cutoff), 'dim', dims, ...
    'fs', fs, 'factor', f(dims));
end

function t = filterType(x)
t = [];
known = {'wikidata:Q1018162', 'Butterworth filter', {'butterworth', 'butter'}; ...
         'wikidata:Q117785', 'Finite Impulse Response filter', {'fir', 'finite impulse response'}};
node = '';
name = '';
if isstruct(x) && isscalar(x)
    if isfield(x, 'node'); node = strtrim(char(x.node)); end
    if isfield(x, 'name'); name = strtrim(char(x.name)); end
elseif ischar(x) || (isstring(x) && isscalar(x))
    w = strtrim(char(x));
    if ~isempty(regexp(w, '^[A-Za-z][A-Za-z0-9_.-]*:[^\s/]+$', 'once'))
        node = w;
    else
        name = w;
    end
end
for k = 1:size(known, 1)
    if (~isempty(node) && strcmpi(node, known{k, 1}) && (isempty(name) || strcmpi(name, known{k, 2}))) ...
            || (isempty(node) && (strcmpi(name, known{k, 2}) || any(strcmpi(name, known{k, 3}))))
        t = struct('node', known{k, 1}, 'name', known{k, 2});
        return;
    end
end
end

function c = conditionsOf(stat, envelope, filt)
c = {};
if envelope
    return;   % [the statistics a pyramid level names]: no statistic term
end
c{end+1} = struct('variable', struct('node', 'STATO:0000039', 'name', 'statistic'), 'term', stat);
if ~isempty(filt)
    c{end+1} = struct('variable', struct('node', 'EMPTY:0000596', 'name', 'filter type'), ...
        'term', filt.type);
    c{end+1} = struct('variable', struct('node', 'EMPTY:0000394', 'name', 'filter order'), ...
        'count', filt.order);
    c{end+1} = struct('variable', struct('node', 'NCIT:C94895', 'name', 'Filter Cutoff Frequency'), ...
        'numeric', filt.cutoff, 'unit', struct('node', 'om:hertz', 'name', 'hertz'));
end
end

function r = roleOf(f, stat, envelope, filt)
if envelope
    what = 'envelope';
else
    what = stat.node;
end
if ~isempty(filt)
    what = sprintf('%s %s order %d cutoff %.17g Hz', what, filt.type.node, filt.order, filt.cutoff);
end
r = sprintf('pyramid level factor %s %s', strjoin(arrayfun(@(x) sprintf('%d', x), f, ...
    'UniformOutput', false), 'x'), what);
end

% ---- reductions ------------------------------------------------------------

function out = blockReduce(values, f, how)
% reduce VALUES over blocks of F (one factor per dimension), in double
x = double(values);
D = numel(f);
sz = size(x);
sz(end+1:D) = 1;
sz = sz(1:D);
if strcmp(how, 'wikidata:Q4202129')
    % nearest: the first sample of each block
    idx = cell(1, D);
    for d = 1:D
        idx{d} = 1:f(d):sz(d);
    end
    out = x(idx{:});
    return;
end
m = ceil(sz ./ f);
padded = m .* f;
xp = NaN([padded, 1]);
pad = true([padded, 1]);
idx = cell(1, D);
for d = 1:D
    idx{d} = 1:sz(d);
end
xp(idx{:}) = x;
pad(idx{:}) = false;
inter = reshape([f; m], 1, []);
perm = [2:2:2 * D, 1:2:2 * D];
R = prod(m);
F = prod(f);
X = reshape(permute(reshape(xp, inter), perm), R, F);
P = reshape(permute(reshape(pad, inter), perm), R, F);
cnt = sum(~P, 2);
switch how
    case 'NCIT:C25697'   % sum
        X(P) = 0;
        r = sum(X, 2);
    case 'NCIT:C53319'   % mean
        X(P) = 0;
        r = sum(X, 2) ./ cnt;
    case {'max', 'NCIT:C25564', 'STATO:0000151'}
        X(P) = -Inf;
        r = max(X, [], 2);
        r(all(isnan(X) | P, 2)) = NaN;
    case {'min', 'STATO:0000150'}
        X(P) = Inf;
        r = min(X, [], 2);
        r(all(isnan(X) | P, 2)) = NaN;
    case 'NCIT:C28007'   % median
        r = NaN(R, 1);
        hasNan = any(isnan(X) & ~P, 2);
        X(P) = Inf;
        for c = unique(cnt)'
            rows = find(cnt == c);
            S = sort(X(rows, :), 2);
            r(rows) = S(:, floor((c + 1) / 2));   % the lower middle value
        end
        r(hasNan) = NaN;
    case 'NCIT:C53320'   % mode
        r = NaN(R, 1);
        X(P) = NaN;   % sorted last, after every value of the block
        for c = unique(cnt)'
            rows = find(cnt == c);
            r(rows) = rowMode(sort(X(rows, 1:F), 2), c);
        end
    otherwise
        error('ndi:v2:writer:pyramid', 'No reduction "%s".', how);
end
if D == 1
    out = reshape(r, [m 1]);
else
    out = reshape(r, m);
end
end

function v = rowMode(S, c)
% the most frequent value of each row of sorted S, over its first C
% columns; a tie goes to the smallest (the first run)
S = S(:, 1:c);
[R, ~] = size(S);
starts = [true(R, 1), diff(S, 1, 2) ~= 0 | isnan(S(:, 2:end))];
run = cumsum(starts, 2);
rowIdx = repmat((1:R)', 1, c);
key = sub2ind([R, c], rowIdx(:), run(:));
counts = reshape(accumarray(key, 1, [R * c, 1]), R, c);
[~, best] = max(counts, [], 2);
first = reshape(accumarray(key, S(:), [R * c, 1], @(x) x(1)), R, c);
v = first(sub2ind([R, c], (1:R)', best));
end

function out = decimateAlong(values, filt)
x = double(values);
d = filt.dim;
sz = size(x);
D = max(numel(sz), d);
perm = [d, setdiff(1:D, d)];
xp = permute(x, perm);
psz = size(xp);
xp = reshape(xp, psz(1), []);
wn = filt.cutoff / (filt.fs / 2);   % normalized to the full rate's Nyquist
if strcmp(filt.type.node, 'wikidata:Q1018162')
    [b, a] = butterworthLowpass(filt.order, wn);
    zi = steadyState(b, a);
    y = zeros(size(xp));
    for j = 1:size(xp, 2)
        y(:, j) = filter(b, a, xp(:, j), zi * xp(1, j));
    end
else
    h = firLowpass(filt.order, wn);
    half = filt.order / 2;
    n = size(xp, 1);
    y = zeros(size(xp));
    for j = 1:size(xp, 2)
        col = [repmat(xp(1, j), half, 1); xp(:, j); repmat(xp(n, j), half, 1)];
        full = conv(col, h(:));
        y(:, j) = full(2 * half + (1:n));
    end
end
y = y(1:filt.factor:end, :);
psz(1) = size(y, 1);
y = reshape(y, psz);
out = ipermute(y, perm);
end

function [b, a] = butterworthLowpass(N, wn)
% digital Butterworth low-pass by the bilinear transform; WN is the cutoff
% over the Nyquist frequency (0 < WN < 1)
k = 1:N;
p = exp(1i * pi * (2 * k + N - 1) / (2 * N));   % analog poles, unit cutoff
wa = 2 * tan(pi * wn / 2);                         % prewarped (T = 1)
p = p * wa;
z = (2 + p) ./ (2 - p);
a = real(poly(z));
b = poly(-ones(1, N));
b = b * sum(a) / sum(b);                           % unit gain at DC
end

function zi = steadyState(b, a)
% the filter state for a constant input of 1 (as filtfilt starts its
% filters), so a level starts at its first sample, not from 0
n = max(numel(a), numel(b));
a(end+1:n) = 0;
b(end+1:n) = 0;
if n < 2
    zi = [];
    return;
end
A = eye(n - 1) - [-a(2:n)', [eye(n - 2); zeros(1, n - 2)]];
zi = A \ (b(2:n)' - a(2:n)' * b(1));
end

function h = firLowpass(order, wn)
% Hamming-windowed sinc, ORDER+1 taps, unit gain at DC
m = (0:order) - order / 2;
fc = wn / 2;                     % cycles per sample
h = 2 * fc * ones(size(m));
nz = m ~= 0;
h(nz) = sin(2 * pi * fc * m(nz)) ./ (pi * m(nz));
w = 0.54 - 0.46 * cos(2 * pi * (0:order) / order);
h = h .* w;
h = h / sum(h);
end

function [out, why] = castTo(x, cls)
why = '';
out = [];
switch cls
    case 'double'
        out = x;
    case 'single'
        out = single(x);
    case 'logical'
        out = x ~= 0;
    otherwise
        r = round(x);
        lo = double(intmin(cls));
        hi = double(intmax(cls));
        if any(isnan(r(:))) || any(r(:) < lo) || any(r(:) > hi)
            why = sprintf(['its values do not fit the data''s type %s (from %g to %g), which ' ...
                'every body of one value shares; nothing is clipped.'], cls, lo, hi);
            return;
        end
        out = cast(r, cls);
end
end

% ---- input -----------------------------------------------------------------

function [specs, why] = readPyramid(x)
specs = {};
why = '';
if ischar(x) || (isstring(x) && isscalar(x))
    try
        x = jsondecode(char(x));
    catch err
        why = sprintf('The pyramid is not readable JSON (%s).', err.message);
        return;
    end
end
if isstruct(x)
    specs = num2cell(reshape(x, 1, []));
elseif iscell(x)
    specs = reshape(x, 1, []);
else
    why = 'The pyramid is a struct array, a cell array of structs, or the same as JSON text.';
    return;
end
if isempty(specs)
    why = 'The pyramid lists no level.';
end
end

function l = emptyLevels()
l = struct('index', {}, 'role', {}, 'factor', {}, 'statistic', {}, 'envelope', {}, ...
    'filter', {}, 'values', {}, 'size', {}, 'offset', {}, 'conditions', {});
end

function p = problem(level, field, code, sentence)
p = struct('level', level, 'field', field, 'code', code, 'sentence', sentence);
end

function s = describeTerm(x)
if isstruct(x) && isscalar(x)
    parts = {};
    if isfield(x, 'node') && ~isempty(x.node); parts{end+1} = char(x.node); end
    if isfield(x, 'name') && ~isempty(x.name); parts{end+1} = char(x.name); end
    s = ['"' strjoin(parts, ' ') '"'];
elseif ischar(x) || isstring(x)
    s = ['"' char(x) '"'];
else
    s = sprintf('(a %s)', class(x));
end
end

function s = statName(stat, envelope)
if envelope
    s = 'the envelope';
else
    s = stat.name;
end
end
