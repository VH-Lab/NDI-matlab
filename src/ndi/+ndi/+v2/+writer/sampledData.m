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
%   BYTES ALREADY WRITTEN. With 'Files', the body's bytes are files written
%   before the call, one per member, in order (body_data_0, body_data_1,
%   ...: a chunked body, [segment length is the time chunk]), copied into
%   the database by the commit and then deleted; VALUES is then [] and the
%   owner's element type is 'DataType' (left out when blank, as migration
%   leaves it for an ingested recording). This is how NDI's native v2 ingest
%   gives the NDI-compress segments of a channel group ([V2 ingest is one
%   sampled body per channel group], [ingested archives are sampled
%   bodies], Jess Haley, 2026-10-29 and 2026-11-01; ndi.v2.writer.ingestRows).
%   Such a body takes no pyramid. Its options, each a did2.build.sampledBody
%   field:
%     'Files'        cellstr, the member files, in order
%     'DataType'     the owner's data_type ('int16', 'utf8', ...; '' for none)
%     'Format'       the files' format term (default EDAM:format_2333 Binary
%                    format)
%     'Compression'  the compression block ({term, parameters})
%     'DatumOrder', 'ByteOrder'   as did2.build.sampledBody
%   And, for a body given as files only (an array of values refuses them):
%     'Conditions'   cell of structs, one-value facts of this body only:
%                    `variable` and one of `term`, `count`, or `numeric`
%                    (with `unit`)
%     'Fields'       struct of other declared body fields (e.g. its filename)
%     'Notes'        the body's notes (an array of values takes Notes too,
%                    and Missing: below)
%     'Share'        text: every row of one call whose @data gives a body
%                    with this Share is ONE body, its `owner_id` repeating,
%                    one per row (owner_id repeats, T15; [ingest observation
%                    per probe], Jess Haley, 2026-11-01: "a channel-group
%                    body holding channels of more than one probe is shared
%                    by the probes recorded in it"). Its id is minted from
%                    Share.
%     'Key'          another ndi.v2.writer.sampledData: the body of the
%                    standalone value this body's covariates take their
%                    positions from (`key_id`; a covariate made with
%                    did2.build.covariate(..., 'Key', 0)). The writer writes
%                    that value document (value kind 'KeyKind', default
%                    'time'; data_body true, its data_type its body's) and
%                    its body, and names it in this body's key_id ([uneven
%                    time is a keyed time value], Jess Haley, 2026-11-03).
%                    A Key with a Share is one value, whoever keys to it.
%     'KeyKind'      the keyed value's value kind (default 'time')
%   A row's @data may list several bodies: a cell array of what this
%   function makes. A pyramid goes only on a row's one values-form body.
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
p.addParameter('Files', {});
p.addParameter('DataType', '');
p.addParameter('Format', []);
p.addParameter('Compression', []);
p.addParameter('DatumOrder', '');
p.addParameter('ByteOrder', '');
p.addParameter('Conditions', {});
p.addParameter('Fields', struct());
p.addParameter('Notes', '');
p.addParameter('Share', '');
p.addParameter('Key', []);
p.addParameter('KeyKind', 'time');
p.addParameter('Missing', []);
p.parse(varargin{:});
r = p.Results;
d = struct('values', {values}, 'dimensions', {dimensions}, ...
    'covariates', {r.Covariates}, 'pyramid', {r.Pyramid});
extra = {'Files', 'files', cellstr(r.Files); 'DataType', 'data_type_given', char(r.DataType); ...
    'Format', 'format', r.Format; 'Compression', 'compression', r.Compression; ...
    'DatumOrder', 'datum_order', char(r.DatumOrder); 'ByteOrder', 'byte_order', char(r.ByteOrder); ...
    'Conditions', 'conditions', r.Conditions; 'Fields', 'fields', r.Fields; ...
    'Notes', 'notes', char(r.Notes); 'Share', 'share', char(r.Share); 'Key', 'key', r.Key; ...
    'KeyKind', 'key_kind', char(r.KeyKind)};
used = ~ismember(extra(:, 1), p.UsingDefaults);
filesOnly = ~strcmp(extra(:, 1), 'Notes');
if any(used & filesOnly)
    % only a body that uses them carries these fields, so a plain array's
    % @data cell is what it was
    for k = 1:size(extra, 1)
        d.(extra{k, 2}) = extra{k, 3};
    end
elseif used(strcmp(extra(:, 1), 'Notes'))
    % an array of values takes Notes (and Missing) as well: the reason a
    % fill value is there (Jess Haley, 2026-12-31)
    d.notes = char(r.Notes);
end
if ~ismember('Missing', p.UsingDefaults)
    d.missing = r.Missing;
end
end
