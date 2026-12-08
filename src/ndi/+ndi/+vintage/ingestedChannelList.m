function ci = ingestedChannelList(groups, events)
%INGESTEDCHANNELLIST The v1 channel list of a migrated ingested epoch, rebuilt from its v2 documents.
%
%   CI = ndi.vintage.ingestedChannelList(GROUPS, EVENTS) is the
%   channel_information of ndi.file.type.mfdaq_epoch_channel (fields name,
%   type, time_channel, sample_rate, offset, scale, number, group, dataclass)
%   that the v1 `channel_list.bin` of the epoch held, rebuilt from:
%
%     GROUPS  a cell of document_properties structs: the epoch's channel-group
%             `sampled_body` documents (`data_body.filename`
%             `<p>_group<g>_seg.nbf_#`, p in ai ao ax di do), as
%             ndi.migrate.internal.ingestedArchiveBodies writes them. Any
%             other document in the cell is skipped.
%     EVENTS  a struct array with fields type ('event', 'marker' or 'text')
%             and number: the epoch's event, marker and text channels
%             ([event channels are time-valued observations], Jess Haley,
%             2026-11-17; ndi.vintage.ingestedEventChannels reads them from
%             their observations). [] or omitted when there are none.
%
%   Each channel group's channel is one row:
%     name          the body's name covariate entry when it has one and the
%                   entry is not empty ([channel name is an identifier],
%                   Jess Haley, 2026-11-17: "a channel's v1 name is a
%                   covariate along the channel dimension of its channel
%                   group's body, variable NCIT:C25364 "Identifier", one
%                   text value per channel"; found by node), else its v1
%                   prefix and number (`ai3`), the name NDI's readers give
%     type          the group's channel type (the body's condition, by node)
%     time_channel  the body's per-channel "time channel" covariate
%                   (EMPTY:0000374) when it has one ([time channel is a
%                   per-channel covariate], Jess Haley, 2026-11-17: "one
%                   unitless number per channel, NaN and dangling values
%                   carried exactly"); NaN when it has none (the shape the
%                   second pass wrote before that decision)
%     sample_rate   1 / the time covariate's spacing (to the nearest integer
%                   when within a part in 1e9 of it); NaN when the time is
%                   keyed (an uneven time channel)
%     offset        the offset covariate (AFO:AFQ_0000202)
%     scale         the scale covariate (NCIT:C70774): its `source_numeric`
%                   (the scale in the reader's own output unit, what NDI's
%                   reader multiplies by) when it has one, else its `numeric`
%     number        the channel-number covariate
%     group         the file's group
%     dataclass     'digital' for di/do, else 'ephys'
%   Each time channel a channel group names is one row ([time channel row is
%   notation], Jess Haley, 2026-11-19: "a time channel's own
%   `channel_list.bin` row is rebuilt from its time group: number the time
%   group's, sample rate the group's, offset 0, scale 1, name the standard
%   prefix and number"): for each whole number T >= 0 in some group's "time
%   channel" covariate,
%     name          `t<T>` (the prefix NDI's readers give a time channel,
%                   ndi.daq.reader.mfdaq.channel_types)
%     type          'time'
%     time_channel  T: the decision does not name it; every NDI reader that
%                   writes a time row points it at itself (intan.m `t1`
%                   time_channel 1; cedspike2.m `t<n>` time_channel n)
%     sample_rate   the sample rate of the channel groups whose every channel
%                   names T, when they agree on one; NaN otherwise (an
%                   unevenly spaced group's time is keyed, so it has none)
%     offset 0, scale 1 (ndi.daq.reader.mfdaq/underlying_datatype gives a
%                   time channel the polynomial [0 1])
%     number        T
%     group         1 + floor(T / 100000), dataclass 'time' (create_properties)
%   A time group of several time channels split one time value per time
%   channel (Jess Haley, 2026-11-19 [time group with several time channels
%   split]) gives one row per time channel its groups name, each in the
%   group the writer's rule gives it (t1 and t2 both group 1), as the v1 list
%   holds them; the split time values' bodies are not channel groups and add
%   no row.
%   A time channel a group names that the v1 list does not hold (Intan's
%   auxiliary inputs name t2, VH-Lab/NDI-matlab#1249) is rebuilt too, so such
%   a list does not compare exactly and the second pass keeps it.
%   Each event, marker or text channel is one row: name its v1 prefix and
%   number (`mk2`), time_channel and sample_rate NaN, offset 0, scale 1,
%   group 1 + floor(number / 100000) and dataclass 'eventmarktext', what
%   NDI's ingest writes for those channels (ndi.file.type.mfdaq_epoch_channel
%   /create_properties; ndi.daq.reader.mfdaq/ingest_epochfiles asks no event
%   channel for a sample rate, and underlying_datatype gives [0 1]). Decided
%   by Jess Haley, 2026-11-18 [event row defaults are notation]: those
%   fields, "when they are NDI's defaults, are notation ... not stored,
%   rebuilt by the round trip; a channel list whose event or marker rows
%   differ from the defaults (CED Spike2 sets an event's time channel to its
%   own number) is kept whole as v1, as today".
%
%   The rows are in the order ndi.file.type.mfdaq_epoch_channel/
%   create_properties writes them: the sampled types in alphabetical order of
%   their type name, each by number; then every event, marker and text row,
%   by number (event before marker before text at an equal number).
%
%   Not rebuilt, so not here: the name of an event, marker or text channel
%   that is not its prefix and number (its name is in its observation's
%   notes; the name covariate lives on a channel group's body), and a time
%   row no channel group names. ndi.migrate.internal.ingestedArchiveBodies
%   removes `channel_list.bin` only when this function rebuilds it exactly,
%   and keeps it otherwise.
%
%   See also ndi.vintage.ingestedArchive, ndi.migrate.internal.ingestedArchiveBodies,
%            ndi.file.type.mfdaq_epoch_channel.

arguments
    groups cell
    events = []
end

ci = struct('name', {}, 'type', {}, 'time_channel', {}, 'sample_rate', {}, ...
    'offset', {}, 'scale', {}, 'number', {}, 'group', {}, 'dataclass', {});
[types, abbrev] = ndi.daq.reader.mfdaq.channel_types();
groupTc = {};    % each converted group's time channels
groupSr = [];    % and its sample rate
for k = 1:numel(groups)
    p = groups{k};
    fn = [];
    if isstruct(p); fn = ndi.v2.blockOf(p, 'data_body', 'filename', []); end   % either layout
    if isempty(fn) && ~(ischar(fn) || isstring(fn))
        continue;
    end
    tok = regexp(char(fn), '^(ai|ao|ax|di|do)_group(\d+)_seg\.nbf_#$', ...
        'tokens', 'once');
    dataBlock = ndi.v2.blockStruct(p, 'data');   % either layout
    if isempty(tok) || ~isstruct(dataBlock) || ~isfield(dataBlock, 'covariates')
        continue;
    end
    ab = channelPrefixOf(p, tok{1});
    type = types{find(strcmp(abbrev, ab), 1)};
    covs = asCell(dataBlock.covariates);
    nums = []; off = []; sc = []; tc = []; names = {}; sr = NaN;
    for c = 1:numel(covs)
        cv = covs{c};
        if ~isstruct(cv) || ~isfield(cv, 'variable'); continue; end
        old = ndi.v2.oldNumericForm(cv);
        if ~isempty(old)
            ndi.v2.refuseOldNumericShape('A channel group''s covariate', old);
        end
        v = cv.variable;
        nm = ''; node = '';
        if isstruct(v) && isfield(v, 'name'); nm = char(v.name); end
        if isstruct(v) && isfield(v, 'node'); node = char(v.node); end
        if isTimeTerm(v) && isfield(cv, 'spacing') && ~isempty(regularNumber(cv.spacing))
            % spacing: a plain number ([one shape for measured numbers])
            sr = 1 / regularNumber(cv.spacing);
            % the spacing is stored as 1/rate: an integer rate comes back
            % as that integer, not one bit off it
            if abs(sr - round(sr)) <= 1e-9 * abs(sr); sr = round(sr); end
        elseif isChannelNumber(node, nm, ab, cv)
            % [ingested block terms confirmed] (Jess Haley, 2026-11-17): the
            % channel-number covariate's variable is the group's channel-type
            % term, by node; the second pass wrote the label "channel number"
            % before, which is still read
            nums = double(cv.count(:)');
        elseif strcmp(node, 'AFO:AFQ_0000202')
            off = numbersOf(cv, 'numeric');
        elseif strcmp(node, 'NCIT:C70774')
            % [scale carries the reader's unit] (Jess Haley, 2026-11-17):
            % where the reader defines its output unit, `value` is in volts
            % per count and `source_numeric` is the v1 scale in the reader's
            % output unit, which is what NDI's reader multiplies by
            sc = numbersOf(cv, 'source_numeric');
            if isempty(sc); sc = numbersOf(cv, 'numeric'); end
        elseif strcmp(node, 'EMPTY:0000374')
            % [time channel is a per-channel covariate]
            tc = numbersOf(cv, 'numeric');
        elseif strcmp(node, 'NCIT:C25364') && isfield(cv, 'text')
            % [channel name is an identifier]
            names = textsOf(cv.text);
        end
    end
    n = numel(nums);
    if isempty(tc) || numel(tc) ~= n
        tc = NaN(1, n);
    end
    if numel(off) ~= n || numel(sc) ~= n
        continue;   % not a channel group the second pass wrote
    end
    if any(strcmp(ab, {'di', 'do'})); dc = 'digital'; else; dc = 'ephys'; end
    if numel(names) ~= n
        names = repmat({''}, 1, n);
    end
    groupTc{end+1} = tc; %#ok<AGROW>
    groupSr(end+1) = sr; %#ok<AGROW>
    for r = 1:n
        nm = names{r};
        if isempty(nm); nm = sprintf('%s%d', ab, nums(r)); end
        ci(end+1) = struct('name', nm, 'type', type, ...
            'time_channel', tc(r), 'sample_rate', sr, 'offset', off(r), 'scale', sc(r), ...
            'number', nums(r), 'group', str2double(tok{2}), 'dataclass', dc); %#ok<AGROW>
    end
end
% [time channel row is notation]: one row per time channel the groups name
tAll = unique(cat(2, groupTc{:}, zeros(1, 0)));
tAll = tAll(isfinite(tAll) & tAll >= 0 & tAll == round(tAll));
tab = abbrev{strcmp(types, 'time')};
for t = tAll
    rates = [];
    for g = 1:numel(groupTc)
        if ~isempty(groupTc{g}) && all(groupTc{g} == t) && isfinite(groupSr(g))
            rates(end+1) = groupSr(g); %#ok<AGROW>
        end
    end
    rates = unique(rates);
    sr = NaN;
    if isscalar(rates); sr = rates; end
    ci(end+1) = struct('name', sprintf('%s%d', tab, t), 'type', 'time', ...
        'time_channel', t, 'sample_rate', sr, 'offset', 0, 'scale', 1, ...
        'number', t, 'group', 1 + floor(t / 100000), 'dataclass', 'time'); %#ok<AGROW>
end
% the sampled types alphabetically by type name, each by number (a stable
% sort: by number, then by type)
if ~isempty(ci)
    [~, o] = sort([ci.number]);
    ci = ci(o);
    [~, o] = sort({ci.type});
    ci = ci(o);
end

% the event, marker and text channels, after them, by number
emt = ci([]);
if isstruct(events)
    for k = 1:numel(events)
        t = char(events(k).type);
        ab = abbrev{strcmp(types, t)};
        num = double(events(k).number);
        emt(end+1) = struct('name', sprintf('%s%d', ab, num), 'type', t, ...
            'time_channel', NaN, 'sample_rate', NaN, 'offset', 0, 'scale', 1, ...
            'number', num, 'group', 1 + floor(num / 100000), ...
            'dataclass', 'eventmarktext'); %#ok<AGROW>
    end
end
if ~isempty(emt)
    [~, o] = sort({emt.type});
    emt = emt(o);
    [~, o] = sort([emt.number]);
    emt = emt(o);
end
ci = [ci, emt];
end

% =====================================================================

function x = numbersOf(cv, field)
% a covariate's numbers, as a row: its `numeric` or `source_numeric` (FIELD)
% (NaN carried; a JSON null read back as [] is NaN)
x = [];
if isfield(cv, field); x = cv.(field); end
if iscell(x)
    y = NaN(1, numel(x));
    for i = 1:numel(x)
        if isnumeric(x{i}) && isscalar(x{i}); y(i) = double(x{i}); end
    end
    x = y;
elseif ischar(x) || isstring(x)
    x = str2double(cellstr(x));
end
x = double(x(:)');
end

function x = regularNumber(p)
% a covariate's origin or spacing: a plain number; [] when none
x = [];
if (isnumeric(p) || islogical(p)) && ~isempty(p)
    x = double(p(1));
end
end

function c = textsOf(x)
% a text covariate's entries, as a row cellstr (a JSON array of one string
% read back as a char is one entry)
if ischar(x)
    c = {x};
elseif isstring(x)
    c = cellstr(x);
elseif iscell(x)
    c = cell(1, numel(x));
    for i = 1:numel(x)
        if ischar(x{i}) || (isstring(x{i}) && isscalar(x{i}))
            c{i} = char(x{i});
        else
            c{i} = '';
        end
    end
else
    c = {};
end
c = reshape(c, 1, []);
end

function tf = isTimeTerm(t)
tf = false;
if ~isstruct(t); return; end
if isfield(t, 'node') && strcmp(char(t.node), 'om:Time'); tf = true; return; end
tf = isfield(t, 'name') && strcmpi(char(t.name), 'time');
end

function ab = channelPrefixOf(p, filePrefix)
% the channel type the body's condition names (by node: [channel types]);
% the file's prefix when it names none
ab = filePrefix;
db = ndi.v2.blockStruct(p, 'data_body');   % either layout
if ~isstruct(db) || ~isfield(db, 'conditions'); return; end
cs = asCell(db.conditions);
for c = 1:numel(cs)
    if isstruct(cs{c}) && isfield(cs{c}, 'term') && ~isempty(cs{c}.term)
        got = char(ndi.vintage.channelPrefix(cs{c}.term));
        if any(strcmp(got, {'ai', 'ao', 'ax', 'di', 'do'}))
            ab = got;
            return;
        end
    end
end
end

function c = asCell(x)
if iscell(x); c = x; elseif isstruct(x); c = num2cell(x); else; c = {}; end
end

function tf = isChannelNumber(node, nm, ab, cv)
% the channel-number covariate of a group of type AB: a `count` covariate whose
% variable is AB's channel-type term (ndi.vintage.channelTypes, now or
% earlier), or one named 'channel number' with no node
tf = false;
if ~isfield(cv, 'count'); return; end
if isempty(node)
    tf = strcmp(nm, 'channel number');
    return;
end
[T, earlier] = ndi.vintage.channelTypes();
nodes = [T(strcmp(T(:, 1), ab), 2); earlier(strcmp(earlier(:, 1), ab), 2)];
tf = any(strcmp(node, nodes));
end
