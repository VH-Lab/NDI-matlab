function d = sampledData(values, dimensions, varargin)
%SAMPLEDDATA A statement row's value given as an array: the cell of its @data column.
%
%   D = ndi.v2.writer.sampledData(VALUES, DIMENSIONS, 'Covariates', C, ...
%       'Pyramid', LEVELS) is what a statement row's `@data` control column
%   holds (ndi.v2.writer.kindSpec(..., 'Data', true)). The row's statement
%   gets one `sampled_body` holding VALUES ([an @file column writes an
%   opaque body], Jess Haley, 2026-12-22: "a sampled_body comes from a
%   value given as an array"), and, with 'Pyramid', one more redundant
%   `sampled_body` per level ([pyramids are a data-body option], Jess
%   Haley, 2026-12-21: "the full-resolution `sampled_body` plus downsampled
%   levels, each tied to the full one").
%
%   VALUES      a real numeric or logical array; its class is the
%               statement's data_type (double float64, single float32,
%               logical bool, intN/uintN as named). One dimension is a
%               column vector.
%   DIMENSIONS  one per array dimension, in array order, as
%               did2.build.dimension makes them (a struct array, or a cell
%               of structs); each `n` is the array's extent there. Each
%               `term` is checked as every term the writer writes is
%               (registered, or staged with StagedTerms), as is each
%               covariate's variable and unit.
%   'Covariates'  what is known along them, as did2.build.covariate makes
%               them (e.g. the sample times, origin + spacing in seconds).
%               A level carries them at its own resolution: an origin +
%               spacing covariate along a reduced dimension starts at the
%               level's first sample and steps by the factor; any other
%               covariate along a reduced dimension refuses the level.
%   'Pyramid'   the levels (ndi.v2.writer.pyramidLevels lists the fields):
%               a struct array, a cell of structs, or JSON text, each with
%               `factor` (per dimension), `statistic` (mean, maximum,
%               minimum, sum, mode, nearest, median, decimation, envelope,
%               or the registered term) and, for decimation, `filter`
%               (type, order, cutoff in hertz). Left out, a body too big to
%               show at screen resolution gets no level, and the plan's
%               report lists the levels it suggests (pyramid_suggestions,
%               ndi.v2.writer.suggestPyramid; [the makers suggest pyramid
%               levels for big data], Jess Haley, 2026-12-22): pass them
%               back here to accept them, or give your own. 'suggested'
%               takes the suggestion as it is; 'none' writes no level and
%               stops the suggestion.
%
%   Example (a 1 kHz trace with a mean level, an envelope level and an
%   anti-aliased decimation level, each reducing time by 10):
%     d = ndi.v2.writer.sampledData(v, ...
%         did2.build.dimension(struct('node', 'om:Time', 'name', 'time'), numel(v)), ...
%         'Covariates', did2.build.covariate(struct('node', 'om:Time', 'name', 'time'), 0, ...
%             'Origin', 0, 'Spacing', 0.001, 'Unit', struct('node', 'om:second-Time', 'name', 'second')), ...
%         'Pyramid', struct('factor', {10, 10, 10}, ...
%             'statistic', {'mean', 'envelope', 'decimation'}, ...
%             'filter', {[], [], struct('type', 'Butterworth filter', 'order', 4, 'cutoff', 40)}));
%     rows = struct('entity', 'mouse_0001', 'at_data', d);
%
%   'Notes'     the body's notes (text): what the array holds and, for a
%               fill value, why a position holds it ("the source did not
%               track the worm"). T14 ("Missing is not a value"): "in an
%               array, NaN (or the body's fill_value) at that position,
%               integer slots included ... the reason is in notes".
%   'Missing'   a logical array the size of VALUES, true where no value
%               was obtained. The writer writes the row's fill value at
%               those positions and refuses the row when any other
%               position already holds the fill value (a real value the
%               fill value would hide: `fill value collides`), or when the
%               row gives no @fill_value (`missing without fill value`).
%               Left out, every position equal to the fill value is
%               missing.
%
%   The body's fill value (did-schema sampled_body `fill_value`: what a
%   missing chunk holds) is the row's own `@fill_value` column
%   (at_fill_value), a literal of the array's type: '255' for a uint8
%   map whose missing positions hold 255 (ndi.v2.writer.fillLiteral).
%   An integer array keeps its type and declares its fill value (Jess
%   Haley, 2026-12-31: the Haley nearest-patch track stays uint8, or
%   uint16, with fill_value 255 or 65535 for untracked frames and the
%   reason in notes).
%
%   See also ndi.v2.writer.pyramidLevels, ndi.v2.writer.plan.

p = inputParser;
p.addParameter('Covariates', []);
p.addParameter('Pyramid', []);
p.addParameter('Notes', '');
p.addParameter('Missing', []);
p.parse(varargin{:});
d = struct('values', {values}, 'dimensions', {dimensions}, ...
    'covariates', {p.Results.Covariates}, 'pyramid', {p.Results.Pyramid}, ...
    'notes', {p.Results.Notes}, 'missing', {p.Results.Missing});
end
