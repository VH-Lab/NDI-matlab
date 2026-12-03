function f = lightsheetKeys(dimensions, covariates)
%LIGHTSHEETKEYS A V_eta lightsheet array's axes, read back into v1's terms.
%
%   F = ndi.vintage.lightsheetKeys(DIMENSIONS, COVARIATES)
%
%   DIMENSIONS and COVARIATES are the `dimensions` and `covariates` lists of
%   a migrated lightsheet body (a level's sampled_body, or the OME-Zarr
%   store's opaque_body; did-schema V_eta_data_body_model_plan.md AMENDMENT
%   6, `keys` until 2026-10-22): one dimension per array axis, in axis order,
%   and per axis the covariate along it alone that states its positions
%   (origin/spacing for a space or time axis, the channel names for `c`), as
%   DID-matlab +migrators_j/private/jLightsheetKeys.m writes them. Either may
%   arrive as a struct array or a cell array (a JSON round trip makes
%   either). The axis is read from the DIMENSION's term; its positions from
%   the covariate along it whose variable is that term (else the first
%   covariate along it alone).
%
%   F has the v1 fields NDI's lightsheet readers use, per axis and in the
%   dimensions' order:
%     axes_order        'tczyx'-style, read BY NODE first (NCIT:C44477/
%                       C44478/C44479 -> x/y/z, om:Time -> t, the terms
%                       DID-matlab writes), then by name ('x' or
%                       'X-Coordinate', 'time' -> t, 'channel' -> c), then
%                       the name's first letter
%     shape             each dimension's `n`
%     chunks            each dimension's `chunk` ([] when none has one)
%     voxel_size        the axis spacing IN THE SOURCE'S OWN UNIT
%     translation       the axis origin, likewise
%     units             cellstr, the source's unit per axis ('' if none), in
%                       the OME-NGFF / UDUNITS-2 spelling v1 stored
%                       ('micrometer'): a unit stored as its OM term
%                       (om:micrometre 'micrometre', DID-matlab jLightsheetKeys
%                       since 2026-10-21) is read back by its node
%     voxel_size_units  the unit of the first space axis (v1 hard-coded
%                       'micrometer' there; the migrator converts it)
%     channel_names     the `c` axis's names, comma-joined ('' if none): the
%                       `text` of its covariate whose variable is NCIT:C25364
%                       "Identifier" ([lightsheet channel names are
%                       identifiers], Jess Haley, 2026-12-03, tracked in
%                       VH-Lab/DID-matlab#486; DID-matlab jLightsheetAxes
%                       since then), else, as migrated before that, the
%                       names of its covariate's `term`s
%
%   SOURCE UNITS, NOT CANONICAL ONES. The migrator converts a space or time
%   axis to V_eta's canonical unit (meter, second) and keeps what the source
%   said in source_spacing / source_origin / source_unit. v1 readers and their
%   callers (chooseLevel's target voxel size, the napari viewer) work in the
%   source's micrometres, so the source values are read where they exist and
%   the canonical ones only where the source's were already canonical.
%
%   AN AXIS WITH NO SPACING READS AS 1, ORIGIN AS 0. The `c` axis is
%   categorical (names or indices, no spacing). v1 stored the NGFF `scale`
%   there, which for a channel axis is 1. This is a reader's convention so
%   chooseLevel can compare whole vectors; it is not a value the document
%   states. A space/time axis the source gave no scale is written by the
%   migrator with origin 0, spacing 1 and NO unit (its indices 0..n-1; Jess
%   2026-10-15), so it reads as voxel size 1, translation 0 and unit '' from
%   the covariate itself. An axis whose positions are stored (a `numeric`
%   0..n-1), or that has no covariate at all (a bare dimension), reads as 1
%   and 0 by the convention above, the same.
%
%   THE NUMERIC SHAPE. origin and spacing are plain numbers beside
%   source_origin and source_spacing (did-schema
%   did_v2_numeric_shape_plan.md, [one shape for measured numbers], Jess
%   Haley, 2026-11-17). An axis covariate in the OLD numeric shape (origin
%   and spacing as {value, source_value} blocks, or a `quantity`) is not
%   read: it is an error, 'ndi:v2:oldNumericShapeReMigrate'
%   (ndi.v2.refuseOldNumericShape), and the database is migrated again from
%   v1 (section 9 step 4, [no migrated database is kept], Jess Haley,
%   2026-11-19).
%
%   See also: ndi.vintage.lightsheetLevel, ndi.vintage.lightsheetPyramid.

arguments
    dimensions
    covariates = []
end

dims = asList(dimensions);
covs = asList(covariates);
n = numel(dims);
f = struct('axes_order', '', 'shape', zeros(1, n), 'chunks', [], ...
    'voxel_size', ones(1, n), 'translation', zeros(1, n), ...
    'units', {repmat({''}, 1, n)}, 'voxel_size_units', '', 'channel_names', '');
chunks = nan(1, n);
axes = blanks(n);
for k = 1:n
    dim = dims{k};
    dimTerm = get(dim, 'term');
    axes(k) = axisLetter(dimTerm);
    f.shape(k) = double(firstOr(get(dim, 'n'), 0));
    c = get(dim, 'chunk');
    if ~isempty(c), chunks(k) = double(c(1)); end

    cov = covariateAlong(covs, k - 1, dimTerm);
    old = ndi.v2.oldNumericForm(cov);
    if ~isempty(old)
        ndi.v2.refuseOldNumericShape('A lightsheet axis covariate', old);
    end
    % did2.build.covariate writes a regular axis as plain origin and
    % spacing numbers, with source_origin and source_spacing the source's
    % own when the unit was converted.
    unit = unitSpelling(get(cov, 'source_unit'));
    [spacing, sourceSpacing] = pairOf(get(cov, 'spacing'), get(cov, 'source_spacing'));
    [origin, sourceOrigin] = pairOf(get(cov, 'origin'), get(cov, 'source_origin'));
    if ~isempty(sourceSpacing)
        spacing = sourceSpacing;
        if ~isempty(sourceOrigin), origin = sourceOrigin; end
    elseif isempty(unit)
        unit = unitSpelling(get(cov, 'unit'));
    end
    if ~isempty(spacing), f.voxel_size(k) = double(spacing(1)); end
    if ~isempty(origin),  f.translation(k) = double(origin(1)); end
    f.units{k} = unit;
    if axes(k) == 'c'
        f.channel_names = channelNames(covs, k - 1, cov);
    end
end
f.axes_order = axes;
if any(~isnan(chunks))
    chunks(isnan(chunks)) = f.shape(isnan(chunks));
    f.chunks = chunks;
end
space = find(ismember(axes, 'zyx'), 1);
if ~isempty(space)
    f.voxel_size_units = f.units{space};
end
end

function s = channelNames(covs, index, cov)
% The `c` axis's names, comma-joined. [lightsheet channel names are
% identifiers] (Jess Haley, 2026-12-03): the `text` of the covariate along
% the axis alone whose variable is NCIT:C25364 "Identifier"; else, as
% migrated before that, the names of COV's `term`s.
arguments
    covs cell
    index (1,1) double
    cov
end
s = '';
for i = 1:numel(covs)
    along = double(get(covs{i}, 'along'));
    if ~isscalar(along) || along ~= index, continue; end
    v = get(covs{i}, 'variable');
    if ~strcmpi(termNode(v), 'NCIT:C25364') && ~strcmpi(termName(v), 'Identifier')
        continue;
    end
    t = get(covs{i}, 'text');
    if ischar(t) || isstring(t), t = cellstr(t); end
    if iscell(t) && ~isempty(t)
        s = strjoin(cellfun(@char, reshape(t, 1, []), 'UniformOutput', false), ',');
        return;
    end
end
terms = get(cov, 'term');
names = cellfun(@termName, asList(terms), 'UniformOutput', false);
s = strjoin(names, ',');
end

function c = covariateAlong(covs, index, dimTerm)
% The covariate along dimension INDEX (0-based) alone whose variable is the
% dimension's term DIMTERM (by node when both have one, else by name); else
% the first along it alone; else [].
arguments
    covs cell
    index (1,1) double
    dimTerm
end
c = [];
for i = 1:numel(covs)
    along = double(get(covs{i}, 'along'));
    if ~isscalar(along) || along ~= index, continue; end
    if sameTerm(get(covs{i}, 'variable'), dimTerm)
        c = covs{i};
        return;
    end
    if isempty(c), c = covs{i}; end
end
end

function tf = sameTerm(a, b)
% By node first (CLAUDE.md: code compares by node, then by name), else by
% name, ignoring case.
na = termNode(a);
nb = termNode(b);
if ~isempty(na) && ~isempty(nb)
    tf = strcmpi(na, nb);
    return;
end
tf = strcmpi(termName(a), termName(b));
end

function a = axisLetter(t)
% A dimension's axis, as v1's axes_order letter. BY NODE FIRST: the terms
% DID-matlab writes for image axes (NCIT:C44477 "X-Coordinate", NCIT:C44478
% "Y-Coordinate", NCIT:C44479 "Z-Coordinate", om:Time "time"); then by
% name, in either spelling ('x' or 'X-Coordinate', 'time', 'channel'); then
% the name's first letter, as before; '?' for no term.
arguments
    t
end
persistent byNode byName
if isempty(byNode)
    % NCIT:C44170 "Channel": the `c` axis term DID-matlab's axisTerm writes
    % since [fixture terms F17-F20] F18 (Jess Haley, 2026-12-01;
    % VH-Lab/DID-matlab#568); before it the axis was written by name
    % ('c' or 'channel'), which byName still reads
    byNode = containers.Map(lower({'NCIT:C44477', 'NCIT:C44478', 'NCIT:C44479', 'om:Time', ...
        'NCIT:C44170'}), {'x', 'y', 'z', 't', 'c'});
    byName = containers.Map({'x', 'y', 'z', 'x-coordinate', 'y-coordinate', ...
        'z-coordinate', 'time', 't', 'channel', 'c'}, ...
        {'x', 'y', 'z', 'x', 'y', 'z', 't', 't', 'c', 'c'});
end
node = lower(termNode(t));
if ~isempty(node) && isKey(byNode, node)
    a = byNode(node);
    return;
end
v = lower(strtrim(termName(t)));
if isKey(byName, v)
    a = byName(v);
elseif ~isempty(v)
    a = v(1);
else
    a = '?';
end
end

function n = termNode(t)
% A term's node ('' for a bare name or no node).
arguments
    t
end
n = '';
if iscell(t)
    if isempty(t), return; end
    t = t{1};
end
if isstruct(t) && ~isempty(t) && isfield(t, 'node') && ~isempty(t(1).node)
    n = char(t(1).node);
end
end

function v = get(s, name)
arguments
    s
    name {mustBeText}
end
v = [];
if isstruct(s) && isfield(s, name)
    v = s.(name);
end
end

function [v, source] = pairOf(p, flatSource)
% A covariate's origin or spacing: a plain number, with the source's in a
% sibling field (flatSource)
arguments
    p
    flatSource
end
v = [];
source = flatSource;
if isnumeric(p)
    v = p;
end
end

function v = firstOr(v, default)
arguments
    v
    default
end
if isempty(v)
    v = default;
elseif iscell(v)
    v = v{1};
elseif ~ischar(v)
    v = v(1);
end
end

function u = unitSpelling(t)
% A unit as v1 spelled it (OME-NGFF / UDUNITS-2): a term whose node is one of
% the OM units DID-matlab's jLightsheetKeys writes is read back by its node
% (OM's labels are British, 'micrometre'; v1 and NGFF say 'micrometer');
% anything else by its name, as termName reads it.
arguments
    t
end
persistent byNode
if isempty(byNode)
    byNode = containers.Map(lower({'om:angstrom', 'om:nanometre', 'om:micrometre', 'om:millimetre', ...
         'om:centimetre', 'om:metre', 'om:nanosecond-Time', 'om:microsecond-Time', ...
         'om:millisecond-Time', 'om:second-Time', 'om:minute-Time', 'om:hour'}), ...
        {'angstrom', 'nanometer', 'micrometer', 'millimeter', 'centimeter', 'meter', ...
         'nanosecond', 'microsecond', 'millisecond', 'second', 'minute', 'hour'});
end
x = t;
if iscell(x) && ~isempty(x), x = x{1}; end
if isstruct(x) && ~isempty(x) && isfield(x, 'node') && ~isempty(x(1).node) ...
        && isKey(byNode, lower(char(x(1).node)))
    u = byNode(lower(char(x(1).node)));
    return;
end
u = termName(t);
end

function n = termName(t)
% A term or a name: {node, name} struct, a bare name, or a one-element cell.
arguments
    t
end
n = '';
if iscell(t)
    if isempty(t), return; end
    t = t{1};
end
if isstruct(t) && ~isempty(t) && isfield(t, 'name')
    n = char(t(1).name);
elseif ischar(t) || isstring(t)
    n = char(t);
end
end

function c = asList(x)
arguments
    x
end
if iscell(x)
    c = reshape(x, 1, []);
elseif isstruct(x)
    c = reshape(num2cell(x), 1, []);
else
    c = {};
end
end
