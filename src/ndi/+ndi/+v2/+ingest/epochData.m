function [D, report] = epochData(reader, epochfiles, varargin)
%EPOCHDATA An epoch's recorded data, read and compressed for the native v2 ingest.
%
%   [D, REPORT] = ndi.v2.ingest.epochData(READER, EPOCHFILES, 'Name', value, ...)
%   reads the epoch EPOCHFILES with the ndi.daq.reader.mfdaq READER and
%   writes its channel groups, compressed, into temporary files, as NDI's v1
%   ingest does (ndi.daq.reader.mfdaq/ingest_channellist,
%   ingest_segmentplan, ingest_segment: the same channel list, the same
%   groups, the same segments, the same NDI-compress files), but without
%   any v1 document: D describes what the v2 documents hold, and
%   ndi.v2.writer.ingestRows turns it into writer rows. No database is
%   touched.
%
%   Decided by Jess Haley (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/NDI-matlab#1270):
%     [ingest writes v2 directly] (2026-11-17) and [ingest writes no v1
%       ingested document] (2026-11-01): "NDI V2's ingest no longer writes
%       the v1 `daqreader_*_epochdata_ingested` document"
%     [V2 ingest is one sampled body per channel group] (2026-10-29) and
%       [ingested archives are sampled bodies] (2026-11-01): one
%       `sampled_body` per channel group, "the same shape NDI V2's ingest
%       writes" as the second pass (ndi.migrate.internal.ingestedArchiveBodies)
%     [segment length is the time chunk] (2026-10-29): the segment length
%       is the time dimension's `chunk`
%     [evenly spaced time is a covariate] (2026-11-01): an evenly spaced
%       time channel stores no body
%     [uneven time is a keyed time value] (2026-11-03), [clock only on the
%       time reference] (2026-11-01) and [uneven time rewritten from the
%       epoch start] (2026-11-12): a time channel that is not evenly spaced
%       is written as seconds from the epoch's start, t - t0, one keyed
%       `time` value per time channel ([time group with several time
%       channels split], did_v2_standing_wiring_plan.md, 2026-11-19)
%     [ingested compression settings] (2026-11-01), [compression settings
%       without bit size] (2026-11-19): the compression block, read from
%       the segments' headers (ndi.v2.ingest.compressionBlock)
%     [scale carries the reader's unit] (2026-11-17) and [digital scale is
%       unitless]: the reader's unit (ndi.v2.ingest.scaleUnit)
%     [event channels are time-valued observations] (2026-11-17), [several
%       marker numbers are a second dimension] (2026-11-17) and [marker code
%       position term] (2026-11-19): each event, marker and text channel
%       read on its own, its times seconds from the epoch's start
%
%   D is a struct:
%     t0          the epoch's start on its first clock (READER.t0_t1)
%     reader      struct class, ndr_reader_string: what the scale's unit
%                 is read from
%     groups      struct array, one per channel group (ai, ao, ax, di):
%                   series    the v1 series name, '<prefix>_group<g>_seg.nbf_#'
%                             (the body's `filename`, by which NDI's readers
%                             find it: ndi.vintage.ingestedArchiveSeries)
%                   prefix, type, group   'ai', 'analog_in', 1
%                   numbers, names, offsets, scales, time_channels
%                             per channel, in the channel list's order
%                   sample_rate  the group's sample rate
%                   n         samples in the group
%                   chunk     the segment length
%                   files     the compressed segments (temporary files), in order
%                   compression  the block (ndi.v2.ingest.compressionBlock)
%                   per_volt, source_unit, scale_gap  ndi.v2.ingest.scaleUnit's
%                   time_key  '' (evenly spaced: origin 0, spacing
%                             1/sample_rate), or the key of the D.times
%                             entry its channels' time channel names
%     times       struct array, one per time channel that is not evenly
%                 spaced: key ('t<number>'), number, series, group, n,
%                 chunk, files (t - t0, compressed as the v1 ingest
%                 compresses time), compression, split (true when its time
%                 group holds several time channels)
%     events      struct array, one per event, marker or text channel:
%                 type, number, name, times (column, seconds from the epoch
%                 start), codes (marker: one row per event, one column per
%                 code), entries (text: cellstr), times_file (the times as
%                 little-endian float64, [unpacked event bodies are
%                 uncompressed]), data_file (a marker's codes as
%                 little-endian float64, column-major; a text channel's
%                 entries as one UTF-8 JSON array, [text channel entries
%                 are a JSON array]; '' for an event channel)
%     files       every temporary file written (the caller deletes them)
%     why         '' when every channel is described; otherwise why the
%                 epoch cannot be ingested (nothing of it is then written)
%
%   REPORT (the denominator first): channels (the channel list's rows),
%   groups, segments, time_channels, time_even, time_uneven, events,
%   bytes_written.
%
%   Options:
%     'AnalogSegment'   samples per analog, auxiliary and time segment
%                       (default 1e6, as the v1 ingest)
%     'DigitalSegment'  samples per digital segment (default 1e7)
%
%   See also ndi.v2.writer.ingestRows, ndi.v2.writer.epochSync,
%   ndi.daq.reader.mfdaq/ingest_epochfiles_plan,
%   ndi.migrate.internal.ingestedArchiveBodies.

p = inputParser;
p.addParameter('AnalogSegment', 1e6);
p.addParameter('DigitalSegment', 1e7);
p.parse(varargin{:});
o = p.Results;

D = struct('t0', NaN, 'reader', struct('class', class(reader), 'ndr_reader_string', ''), ...
    'groups', emptyGroups(), 'times', emptyTimes(), 'events', emptyEvents(), ...
    'files', {{}}, 'why', '');
report = struct('channels', 0, 'groups', 0, 'segments', 0, 'time_channels', 0, ...
    'time_even', 0, 'time_uneven', 0, 'events', 0, 'bytes_written', 0);
if ~isa(reader, 'ndi.daq.reader.mfdaq')
    D.why = sprintf(['its reader is a %s, not an ndi.daq.reader.mfdaq: the native v2 ingest ' ...
        'writes mfdaq channel groups only'], class(reader));
    return;
end
if isprop(reader, 'ndr_reader_string')
    D.reader.ndr_reader_string = char(reader.ndr_reader_string);
end
if ischar(epochfiles)
    epochfiles = {epochfiles};
end
try
    t0t1 = reader.t0_t1(epochfiles);
    D.t0 = double(t0t1{1}(1));
    [~, chobj] = reader.ingest_channellist(epochfiles);
    ci = chobj.channel_information;
    plan = reader.ingest_segmentplan(epochfiles, ci, o.AnalogSegment, o.DigitalSegment);
catch err
    D.why = sprintf('its channels cannot be read (%s: %s)', err.identifier, err.message);
    return;
end
report.channels = numel(ci);
if ~isfinite(D.t0)
    D.why = 'its reader gives no start on its first clock (t0_t1)';
    return;
end

try
    [D, report] = segments(D, report, reader, epochfiles, ci, plan, o);
catch err
    D.why = sprintf('its data cannot be read and compressed (%s: %s)', err.identifier, err.message);
end
if ~isempty(D.why)
    return;
end
% each channel group's time: its rows' time channel, evenly spaced or keyed
for g = 1:numel(D.groups)
    tcs = unique(D.groups(g).time_channels(~isnan(D.groups(g).time_channels)));
    keyed = intersect(tcs, [D.times.number]);
    if isempty(keyed)
        continue;   % [evenly spaced time is a covariate]
    end
    if numel(tcs) > 1
        D.why = sprintf(['channel group %s names %d time channels, of which one is not evenly ' ...
            'spaced: it cannot be keyed to one time value'], D.groups(g).series, numel(tcs));
        return;
    end
    t = D.times([D.times.number] == keyed);
    if t.n ~= D.groups(g).n
        % [uneven time groups and mismatches] (did_v2_standing_wiring_plan.md):
        % a time channel whose sample count differs from the data it times
        % is malformed
        D.why = sprintf(['channel group %s has %d samples and its time channel t%d has %d: ' ...
            'malformed ([uneven time groups and mismatches])'], D.groups(g).series, ...
            D.groups(g).n, t.number, t.n);
        return;
    end
    D.groups(g).time_key = t.key;
end
for k = 1:numel(D.files)
    f = dir(D.files{k});
    if ~isempty(f)
        report.bytes_written = report.bytes_written + f.bytes;
    end
end
end

% ---------------------------------------------------------------------------

function [D, report] = segments(D, report, reader, epochfiles, ci, plan, o)
[types, abbrev] = ndi.daq.reader.mfdaq.channel_types();
for t = 1:numel(plan)
    e = plan(t);
    switch e.kind
        case {'ephys', 'digital'}
            [file, nrows] = reader.ingest_segment(epochfiles, e);
            D.files{end+1} = file;
            report.segments = report.segments + 1;
            [prefix, g] = prefixAndGroup(e.docfilename);
            series = sprintf('%s_group%d_seg.nbf_#', prefix, g);
            at = find(strcmp({D.groups.series}, series), 1);
            if ~isempty(at) && ~strcmp(D.groups(at).type, e.channeltype)
                % v1's ingest names a digital output group `di` too, so a
                % group of each would write one series twice
                D.why = sprintf(['channel group %s would hold both %s and %s channels ' ...
                    '(NDI''s ingest names both di): they cannot be told apart'], series, ...
                    D.groups(at).type, e.channeltype);
                return;
            end
            if isempty(at)
                rows = find(strcmp({ci.type}, e.channeltype) & [ci.group] == g);
                if isempty(rows)
                    D.why = sprintf('the channel list holds no channel of group %s', series);
                    return;
                end
                x = emptyGroups();
                x(1).series = series;
                x.prefix = prefix;
                x.type = e.channeltype;
                x.group = g;
                x.numbers = double([ci(rows).number]);
                x.names = {ci(rows).name};
                x.offsets = double([ci(rows).offset]);
                x.scales = double([ci(rows).scale]);
                x.time_channels = timeChannels(ci(rows));
                x.sample_rate = double(ci(rows(1)).sample_rate);
                x.n = 0;
                % [segment length is the time chunk]: the ingest's segment
                % length, sample_analog_segment or sample_digital_segment
                x.chunk = double(o.AnalogSegment);
                if strcmp(e.kind, 'digital')
                    x.chunk = double(o.DigitalSegment);
                end
                x.files = {};
                [x.per_volt, x.source_unit, x.scale_gap] = ndi.v2.ingest.scaleUnit( ...
                    D.reader.class, D.reader.ndr_reader_string, e.channeltype);
                x.time_key = '';
                x.compression = [];
                D.groups(end+1) = x;
                at = numel(D.groups);
                report.groups = report.groups + 1;
            end
            D.groups(at).files{end+1} = file;
            D.groups(at).n = D.groups(at).n + double(nrows);
        case 'time'
            [D, report] = timeSegment(D, report, reader, epochfiles, ci, e, o);
            if ~isempty(D.why)
                return;
            end
        case 'eventmarktext'
            [D, report] = eventChannels(D, report, reader, epochfiles, ci, e, types, abbrev);
            if ~isempty(D.why)
                return;
            end
    end
end
% the time channels: evenly spaced ones store nothing
done = false(1, numel(D.times));
for k = 1:numel(D.times)
    if D.times(k).even
        report.time_even = report.time_even + 1;
        cellfun(@deleteIfThere, D.times(k).files);
    else
        report.time_uneven = report.time_uneven + 1;
        done(k) = true;
    end
end
D.times = D.times(done);
D.times = rmfield(D.times, {'even', 'expected'});
% the compression block of every body made of NDI-compress segments
for g = 1:numel(D.groups)
    [D.groups(g).compression, why] = ndi.v2.ingest.compressionBlock(D.groups(g).files);
    if ~isempty(why)
        D.why = sprintf('channel group %s: %s', D.groups(g).series, why);
        return;
    end
end
for k = 1:numel(D.times)
    [D.times(k).compression, why] = ndi.v2.ingest.compressionBlock(D.times(k).files);
    if ~isempty(why)
        D.why = sprintf('time channel t%d: %s', D.times(k).number, why);
        return;
    end
end
end

function [D, report] = timeSegment(D, report, reader, epochfiles, ci, e, o)
% one segment of a time group: each of its time channels read, checked for
% even spacing against t0 + (k-1)/rate (to a millionth of a sample, as the
% second pass checks it), and written as t - t0 for the keyed time value it
% becomes if it is not evenly spaced
[~, g] = prefixAndGroup(e.docfilename);
rows = find(strcmp({ci.type}, 'time') & [ci.group] == g);
if isempty(rows)
    D.why = sprintf('the channel list holds no time channel of group %d', g);
    return;
end
numbers = double([ci(rows).number]);
data = reader.readchannels_epochsamples('time', numbers, epochfiles, e.s0, e.s1);
if size(data, 2) ~= numel(numbers)
    D.why = sprintf('time group %d: %d time channel(s) read as %d column(s)', g, ...
        numel(numbers), size(data, 2));
    return;
end
report.segments = report.segments + 1;
for c = 1:numel(numbers)
    key = sprintf('t%d', numbers(c));
    at = find(strcmp({D.times.key}, key), 1);
    if isempty(at)
        x = emptyTimes();
        x(1).key = key;
        x.number = numbers(c);
        x.series = sprintf('ti_group%d_seg.nbf_#', g);
        x.group = g;
        x.n = 0;
        x.chunk = double(o.AnalogSegment);   % the v1 ingest cuts time as analog
        x.files = {};
        x.compression = [];
        x.split = numel(numbers) > 1;
        x.even = true;
        x.expected = double(ci(rows(c)).sample_rate);
        D.times(end+1) = x;
        at = numel(D.times);
        report.time_channels = report.time_channels + 1;
    end
    v = double(data(:, c));
    sr = D.times(at).expected;
    s = (e.s0:e.s0 + numel(v) - 1)';
    tol = max(1e-9, 1e-6 / sr);
    if ~(isfinite(sr) && sr > 0) || any(abs(v - (D.t0 + (s - 1) / sr)) > tol)
        D.times(at).even = false;
    end
    file = ndi.file.temp_name();
    ndi.compress.compress_time(v - D.t0, file);
    file = [file '.nbf.tgz'];
    D.files{end+1} = file;
    D.times(at).files{end+1} = file;
    D.times(at).n = D.times(at).n + numel(v);
end
end

function [D, report] = eventChannels(D, report, reader, epochfiles, ci, e, types, abbrev)
% the event, marker and text channels of one group, each read on its own
for k = 1:numel(e.channels)
    type = char(e.eventchanneltypes{k});
    number = double(e.channels(k));
    [T, V] = reader.readevents_epochsamples_native(type, number, epochfiles, -Inf, Inf);
    if iscell(T); T = T{1}; end
    if iscell(V) && ~strcmp(type, 'text'); V = V{1}; end
    T = double(T);
    if isempty(V) && size(T, 2) > 1
        V = T(:, 2:end);
        T = T(:, 1);
    end
    row = find(strcmp({ci.type}, type) & [ci.number] == number, 1);
    name = sprintf('%s%d', abbrev{strcmp(types, type)}, number);
    if ~isempty(row)
        name = char(ci(row).name);
    end
    x = emptyEvents();
    x(1).type = type;
    x.number = number;
    x.name = name;
    x.times = T(:) - D.t0;
    x.codes = [];
    x.entries = {};
    switch type
        case 'marker'
            x.codes = double(V);
            if size(x.codes, 1) ~= numel(x.times)
                x.codes = reshape(x.codes, numel(x.times), []);
            end
        case 'text'
            if iscell(V) && isscalar(V) && iscell(V{1}); V = V{1}; end
            x.entries = reshape(cellstr(V), [], 1);
    end
    x.times_file = writeFile(typecast(double(x.times(:))', 'uint8'));
    D.files{end+1} = x.times_file;
    x.data_file = '';
    switch type
        case 'marker'
            x.data_file = writeFile(typecast(double(x.codes(:))', 'uint8'));
        case 'text'
            x.data_file = writeFile(unicode2native(jsonArray(x.entries), 'UTF-8'));
    end
    if ~isempty(x.data_file)
        D.files{end+1} = x.data_file;
    end
    D.events(end+1) = x;
    report.events = report.events + 1;
end
end

function tc = timeChannels(rows)
tc = NaN(1, numel(rows));
for r = 1:numel(rows)
    v = double(rows(r).time_channel);
    if isscalar(v); tc(r) = v; end
end
end

function [prefix, g] = prefixAndGroup(fn)
tok = regexp(fn, '^([a-z]+)_group(\d+)_seg', 'tokens', 'once');
prefix = tok{1};
g = str2double(tok{2});
end

function f = writeFile(bytes)
% BYTES (uint8) into a new temporary file, little-endian as given
f = ndi.file.temp_name();
fid = fopen(f, 'w', 'ieee-le');
if fid < 0
    error('ndi:v2:ingest:write', 'Cannot write the temporary file %s.', f);
end
fwrite(fid, bytes, 'uint8');
fclose(fid);
end

function t = jsonArray(entries)
% one JSON array of strings, in order (a single entry stays an array)
if isempty(entries)
    t = '[]';
    return;
end
parts = cellfun(@jsonencode, reshape(cellstr(entries), 1, []), 'UniformOutput', false);
t = ['[' strjoin(parts, ',') ']'];
end

function deleteIfThere(f)
if isfile(f); delete(f); end
end

function s = emptyGroups()
s = struct('series', {}, 'prefix', {}, 'type', {}, 'group', {}, 'numbers', {}, 'names', {}, ...
    'offsets', {}, 'scales', {}, 'time_channels', {}, 'sample_rate', {}, 'n', {}, 'chunk', {}, ...
    'files', {}, 'compression', {}, 'per_volt', {}, 'source_unit', {}, 'scale_gap', {}, ...
    'time_key', {});
end

function s = emptyTimes()
s = struct('key', {}, 'number', {}, 'series', {}, 'group', {}, 'n', {}, 'chunk', {}, ...
    'files', {}, 'compression', {}, 'split', {}, 'even', {}, 'expected', {});
end

function s = emptyEvents()
s = struct('type', {}, 'number', {}, 'name', {}, 'times', {}, 'codes', {}, 'entries', {}, ...
    'times_file', {}, 'data_file', {});
end
