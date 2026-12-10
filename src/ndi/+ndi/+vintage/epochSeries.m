function series = epochSeries(observations, docById, options)
%EPOCHSERIES A derived element's per-epoch series, read from the migrated shape.
%
%   SERIES = ndi.vintage.epochSeries(OBSERVATIONS, DOCBYID)
%
%   OBSERVATIONS is a cell of candidate documents (ndi.document objects or
%   their document_properties structs): the observations whose `entity_id`
%   is the element. DOCBYID is a function handle, ID -> that document's
%   properties struct, or [] when it is not in the database.
%
%   SERIES is a struct array, one entry per observation that is an epoch
%   series, with fields
%       epoch_id     the v1 epoch id string (the epoch entity's
%                    local_identifier)
%       epoch_clock  1-by-1 cell of ndi.time.clocktype
%       t0_t1        1-by-1 cell of [t0 t1], on that clock
%       observation  the observation (as given in OBSERVATIONS)
%       epoch_doc_id the epoch entity's id
%       clock_problem '' or, when the epoch's tied per-rig extent could not
%                    be read (below), why; the series then keeps its own
%                    clock only
%   in the shape ndi.element/loadaddedepochs builds its table from.
%
%   ---------------------------------------------------------------------
%   THE SHAPE (Decided by Jess Haley, 2026-10-22 [epoch dissolution before
%   merge], did-schema V_eta_epoch_plan.md): a v1 element_epoch DISSOLVES.
%   What it held is now
%
%       observation          entity_id = the element, base.id = the v1
%                            element_epoch id, data_body true
%         time_reference_id -> relative_time_reference
%                                value.clock  the v1 epoch_clock
%                                value.start  t0      value.end  t1
%                                referent_id -> entity, type epoch,
%                                               local_identifier = the v1
%                                               epochid string
%         <- owner_id of its data body (the .vhsb), see
%            ndi.vintage.epochSeriesBody
%
%   built by did2.convert.resolveEpochProbemap. The v1 epoch id string is
%   gone from the document ([epoch] signature 2026-08-08: "epochid is
%   DROPPED") and is read back through the epoch entity, which is why this
%   needs DOCBYID and is not a field lookup.
%
%   AN OBSERVATION THAT IS NOT AN EPOCH SERIES IS SKIPPED, NOT AN ERROR:
%   every observation of the element is offered, and only the ones anchored
%   by a relative_time_reference with a clock and a start, onto an epoch
%   entity, are series. The epoch is recognised by its type -- the name
%   'epoch' (did2.convert.epochMint today) or the term EMPTY:0000383
%   'recording epoch' (Decided by Jess Haley, 2026-10-22, L3) -- so the
%   rename of the type name does not silently empty every epoch table.
%
%   ---------------------------------------------------------------------
%   THE EPOCH'S TIED PER-RIG EXTENT (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [tied rig time extent has a
%   reader], Jess Haley, 2026-11-30; Waltham-Data-Science/did-schema#350).
%   The series' own anchor states ONE clock: resolveEpochProbemap anchors a
%   train on its source's dev_local_time only, and leaves the source's
%   other clocks to the epoch ("the epoch carries them as its own extents",
%   resolveEpochProbemap epochLocalClock). DID-matlab's epochMint writes
%   them: one relative_time_reference per (clock, rig) the EPOCH holds
%   (its `time_reference_id` edges), and when the source is tied to its
%   rig, the reference's `referent_id` is the rig's device entity ([a
%   rig's clock belongs to its device], Jess Haley, 2026-11-19). So when
%   the epoch holds such TIED extents, the series reads its rig's: every
%   clock the rig's extents state, in their order (the v1 source's clock
%   order), its own clock with its own anchor's times, the others with
%   the extent's (start, start plus duration) -- the clocks and t0_t1 the
%   v1 element_epoch stated. The rig is the one device the epoch's tied
%   extents name; when they name several, the one WIREDDEVICES (below)
%   returns.
%
%   NOT READ, AND SAID (clock_problem, warning
%   NDI:vintage:epochSeries:tiedExtentNotRead), the series keeping its own
%   clock: a held extent whose referent is not in the database and is not
%   the epoch's session (a tied extent whose device is missing); several
%   rigs and no one rig the series is wired to; the rig's extents not
%   stating the series' own clock, or stating it with other times.
%
%   UNCHANGED: an epoch whose held extents are all onto its session (the
%   UNTIED form, [untied epochs keep the session anchor], as every
%   per-rig source of 20211116 is), or onto anything that is not a device
%   entity, is read as before: the series' own clock only.
%
%   SERIES = ndi.vintage.epochSeries(..., 'DocsById', F) reads documents a
%   list at a time: F(IDS) is a containers.Map, id -> properties struct or
%   [] (absent). Default: DOCBYID, one id at a time.
%   ---------------------------------------------------------------------
%   THE TIME MODEL (did-schema #449, #306). The series' own time is a
%   `time_reference` framed by the epoch (did2.convert.epochTime): its clock
%   is derived from its reading, origin and owner (ndi.v2.timeClock), and a
%   date clock's t0_t1 is the datenum of its ISO reading, as v1 wrote it.
%   The epoch names no time ([times are linked from the time, not the
%   epoch], Jess Haley, 2026-12-02), so the rig's other clocks are the times
%   framed by the epoch with the same clock_owner_id as the series' own time
%   ([every epoch clock time names its system's device], T7, Jess Haley,
%   2026-12-03; an untied epoch's have none), read through 'FramedBy'. They
%   are listed in the fixed order of [an epoch's main clock is its seconds
%   clock] (T6, 2026-12-03; ndi.v2.epochClockOrder), the series' own clock
%   with its own times; two times on one clock for that owner, or none on the
%   series' own clock, leave the series its own clock only, said in
%   clock_problem, as DID-matlab's round trip reads it
%   (+roundtrip/element_epoch framedClocks, VH-Lab/DID-matlab#587).
%
%   AN INLINE TIME ([an interaction's time is shared or inline, and names
%   its frame], Jess Haley, 2026-12-10): an observation with no
%   `time_reference_id` whose own inline time is framed by the epoch is a
%   series of that epoch too, read as a shared time (ndi.v2.timeClock).
%
%   SERIES = ndi.vintage.epochSeries(..., 'FramedBy', H) reads the time
%   model's times framed by epochs: H(EPOCHIDS) is a containers.Map, epoch
%   id -> cell of the properties structs of the time_references framed by
%   it. Default: none (a series of the time model reads its own clock only).
%   SERIES = ndi.vintage.epochSeries(..., 'WiredDevices', G) names the rig
%   when the epoch's tied extents name several: G(ENTRY, DEVICEIDS) is the
%   cellstr of DEVICEIDS the series' instrument is wired to on that epoch
%   (ENTRY a SERIES entry). Default: none (several rigs: not read, said).
%
%   See also ndi.vintage.addedEpoch, ndi.vintage.epochSeriesBody,
%            ndi.element/loadaddedepochs, ndi.vintage.epochSeriesOf.

arguments
    observations
    docById (1,1) function_handle
    options.DocsById = []
    options.WiredDevices = []
    options.FramedBy = []
end

series = struct('epoch_id', {}, 'epoch_clock', {}, 't0_t1', {}, ...
    'observation', {}, 'epoch_doc_id', {}, 'clock_problem', {});
if isempty(observations)
    return;
end
if ~iscell(observations)
    observations = {observations};
end
epochProps = containers.Map('KeyType', 'char', 'ValueType', 'any');
ownTime = struct('isnew', {}, 'owner', {}, 'id', {});
for i = 1:numel(observations)
    props = propsOf(observations{i});
    if isempty(props)
        continue;
    end
    trIds = edgeValues(props, 'time_reference_id');
    inline = isempty(trIds);
    if inline
        % an inline time names its frame on the observation itself ([an
        % interaction's time is shared or inline, and names its frame], Jess
        % Haley, 2026-12-10): read it as a shared time (ndi.v2.timeClock)
        trIds = {char(ndi.document.idOf(props))};
    end
    for t = 1:numel(trIds)
        if inline
            tr = props;
        else
            tr = docById(trIds{t});
        end
        [ok, clockName, t0, t1, referentId, owner, isNew] = readRelative(tr);
        if ~ok
            continue;
        end
        ep = docById(referentId);
        epochId = epochLocalId(ep);
        if isempty(epochId)
            continue;
        end
        series(end+1) = struct('epoch_id', epochId, ... %#ok<AGROW>
            'epoch_clock', {{ndi.time.clocktype(clockName)}}, ...
            't0_t1', {{[t0 t1]}}, ...
            'observation', {observations{i}}, ...
            'epoch_doc_id', referentId, 'clock_problem', '');
        epochProps(referentId) = ep;
        ownTime(numel(series)) = struct('isnew', isNew, 'owner', owner, 'id', trIds{t}); %#ok<AGROW>
        break;   % one anchor names the series' epoch
    end
end
if ~isempty(series)
    fetch = options.DocsById;
    if isempty(fetch)
        fetch = @(ids) oneAtATime(docById, ids);
    end
    isNew = [ownTime.isnew];
    if any(~isNew)
        series(~isNew) = tiedRigExtents(series(~isNew), epochProps, fetch, options.WiredDevices);
    end
    if any(isNew)
        series(isNew) = framedClocks(series(isNew), ownTime(isNew), options.FramedBy);
    end
end
end

% ---------------------------------------------------------------------

function series = framedClocks(series, own, framedBy)
% THE TIME MODEL: the rig's clocks of each series' epoch are the times
% framed by it with the series' own time's owner (see the header)
if ~isa(framedBy, 'function_handle')
    return;
end
framed = framedBy(unique({series.epoch_doc_id}, 'stable'));
for i = 1:numel(series)
    eid = series(i).epoch_doc_id;
    if ~isa(framed, 'containers.Map') || ~isKey(framed, eid)
        continue;
    end
    times = framed(eid);
    ownClock = series(i).epoch_clock{1}.type;
    names = {};
    t0t1 = {};
    for k = 1:numel(times)
        r = ndi.v2.timeClock(times{k});
        if ~r.ok || ~strcmp(r.shape, 'new') || ~strcmp(r.owner, own(i).owner)
            continue;
        end
        names{end+1} = r.clock; %#ok<AGROW>
        t0t1{end+1} = [r.t0 r.t1]; %#ok<AGROW>
    end
    if isempty(names) || isequal(names, {ownClock})
        continue;
    end
    why = '';
    if numel(unique(names)) ~= numel(names)
        why = 'the epoch has two times on one clock for the series'' clock owner';
    elseif ~any(strcmp(names, ownClock))
        why = sprintf('the times framed by the epoch for the series'' clock owner state no %s, the series'' own clock', ownClock);
    end
    if ~isempty(why)
        series(i).clock_problem = sprintf(['The migrated epoch %s''s clocks are not read: %s. ' ...
            'Its series reads its own clock only (did-schema [every epoch clock time names ' ...
            'its system''s device]).'], series(i).epoch_id, why);
        warning('NDI:vintage:epochSeries:tiedExtentNotRead', '%s', series(i).clock_problem);
        continue;
    end
    order = ndi.v2.epochClockOrder(names);
    names = names(order);
    t0t1 = t0t1(order);
    t0t1{strcmp(names, ownClock)} = series(i).t0_t1{1};
    series(i).epoch_clock = cellfun(@(c) ndi.time.clocktype(c), names, 'UniformOutput', false);
    series(i).t0_t1 = t0t1;
end
end

% ---------------------------------------------------------------------

function series = tiedRigExtents(series, epochProps, fetch, wiredDevices)
% the epoch's tied per-rig extents, read into each series (see the header)
epochIds = epochProps.keys();
heldOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
allHeld = {};
for e = 1:numel(epochIds)
    h = edgeValues(epochProps(epochIds{e}), 'time_reference_id');
    heldOf(epochIds{e}) = h;
    allHeld = [allHeld, h]; %#ok<AGROW>
end
allHeld = unique(allHeld(~cellfun(@isempty, allHeld)), 'stable');
if isempty(allHeld)
    return;   % no epoch holds an extent: every series reads as before
end
refs = fetch(allHeld);
extentOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
allReferents = {};
for k = 1:numel(allHeld)
    tr = valueIn(refs, allHeld{k});
    [ok, clockName, t0, t1, referentId] = readRelative(tr);
    if ok
        extentOf(allHeld{k}) = struct('id', allHeld{k}, 'clock', char(clockName), ...
            't0', t0, 't1', t1, 'referent', referentId);
        allReferents{end+1} = referentId; %#ok<AGROW>
    end
end
if isempty(allReferents)
    return;
end
referents = fetch(unique(allReferents, 'stable'));

% per epoch: its held extents onto a device, and those onto a referent
% that is not in the database and is not its session
tiedOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
missingOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
for e = 1:numel(epochIds)
    sessionDoc = edgeValues(epochProps(epochIds{e}), 'session_id');
    tied = struct('id', {}, 'clock', {}, 't0', {}, 't1', {}, 'referent', {});
    missing = {};
    h = heldOf(epochIds{e});
    for k = 1:numel(h)
        if ~isKey(extentOf, h{k}); continue; end
        x = extentOf(h{k});
        if any(strcmp(sessionDoc, x.referent))
            continue;   % untied: onto the session, read as before
        end
        rd = valueIn(referents, x.referent);
        if isempty(rd)
            missing{end+1} = sprintf('%s (onto %s)', x.id, x.referent); %#ok<AGROW>
        elseif strcmp(ndi.vintage.elementEntityType(rd), 'device')
            tied(end+1) = x; %#ok<AGROW>
        end
    end
    tiedOf(epochIds{e}) = tied;
    missingOf(epochIds{e}) = missing;
end

for i = 1:numel(series)
    eid = series(i).epoch_doc_id;
    if ~isKey(tiedOf, eid); continue; end
    tied = tiedOf(eid);
    missing = missingOf(eid);
    if isempty(tied) && isempty(missing)
        continue;
    end
    why = '';
    if ~isempty(missing)
        why = sprintf(['it holds time reference(s) %s whose referent is not in the ' ...
            'database and is not its session: a tied extent whose rig''s device is ' ...
            'missing'], strjoin(missing, ', '));
    end
    devices = unique({tied.referent}, 'stable');
    device = '';
    if isempty(why) && isscalar(devices)
        device = devices{1};
    elseif isempty(why)
        wired = {};
        if isa(wiredDevices, 'function_handle')
            wired = intersect(cellstr(wiredDevices(series(i), devices)), devices);
        end
        if isscalar(wired)
            device = wired{1};
        else
            why = sprintf(['its tied extents name %d rigs'' devices (%s) and the series'' ' ...
                'instrument is wired to %d of them on this epoch'], numel(devices), ...
                strjoin(devices, ', '), numel(wired));
        end
    end
    if isempty(why)
        [clocks, t0t1, why] = rigClocks(tied(strcmp({tied.referent}, device)), ...
            series(i).epoch_clock{1}.type, series(i).t0_t1{1}, device);
    end
    if ~isempty(why)
        series(i).clock_problem = sprintf(['The migrated epoch %s''s tied per-rig extent ' ...
            'is not read: %s. Its series reads its own clock only (did-schema [tied rig ' ...
            'time extent has a reader]).'], series(i).epoch_id, why);
        warning('NDI:vintage:epochSeries:tiedExtentNotRead', '%s', series(i).clock_problem);
        continue;
    end
    series(i).epoch_clock = cellfun(@(c) ndi.time.clocktype(c), clocks, 'UniformOutput', false);
    series(i).t0_t1 = t0t1;
end
end

function [clocks, t0t1, why] = rigClocks(ext, ownClock, ownT, device)
% the rig's extents in their order, the series' own clock with its own times
clocks = {}; t0t1 = {}; why = '';
at = find(strcmp({ext.clock}, ownClock));
if isempty(at)
    why = sprintf('the extents onto device %s state no %s, the series'' own clock', ...
        device, ownClock);
    return;
end
x = ext(at(1));
if ~closeTo(x.t0, ownT(1)) || ~closeTo(x.t1, ownT(2))
    why = sprintf(['the extent onto device %s states %s [%.17g %.17g] and the series'' own ' ...
        'anchor [%.17g %.17g]'], device, ownClock, x.t0, x.t1, ownT(1), ownT(2));
    return;
end
for k = 1:numel(ext)
    if any(strcmp(clocks, ext(k).clock)); continue; end
    clocks{end+1} = ext(k).clock; %#ok<AGROW>
    if strcmp(ext(k).clock, ownClock)
        t0t1{end+1} = ownT; %#ok<AGROW>
    else
        t0t1{end+1} = [ext(k).t0 ext(k).t1]; %#ok<AGROW>
    end
end
end

function tf = closeTo(a, b)
% equal up to the rounding of t1 = t0 + (t1 - t0): epochMint stores a start
% and a duration, the series' own anchor a start and an end
tf = abs(a - b) <= 1e-9 * max(1, max(abs(a), abs(b)));
end

function m = oneAtATime(docById, ids)
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(ids)
    m(ids{k}) = docById(ids{k});
end
end

function v = valueIn(m, id)
v = [];
if isa(m, 'containers.Map') && isKey(m, id)
    v = m(id);
end
if ~isempty(v) && ~isstruct(v)
    v = ndi.v2.props(v);
end
end

% ---------------------------------------------------------------------

function props = propsOf(d)
props = [];
if isa(d, 'ndi.document') || isa(d, 'did.document')
    props = d.document_properties;
elseif isstruct(d) && isscalar(d)
    props = d;
end
end

function [ok, clockName, t0, t1, referentId, owner, isNew] = readRelative(tr)
% the time's clock, [t0 t1] and the entity it is onto, from today's
% relative_time_reference (its clock read by node first and then by name,
% ndi.v2.vocabHandle 'clock'; Jess Haley, 2026-10-26 [clock terms get
% nodes]) or the time model's time_reference (did-schema #449): ndi.v2.timeClock
ok = false; clockName = ''; t0 = []; t1 = []; referentId = ''; owner = ''; isNew = false;
if isempty(tr) || ~isstruct(tr)
    return;
end
r = ndi.v2.timeClock(tr);
if ~r.ok || isempty(r.onto)
    return;
end
clockName = char(r.clock);
t0 = r.t0;
t1 = r.t1;
referentId = r.onto{1};
owner = r.owner;
isNew = strcmp(r.shape, 'new');
ok = true;
end

function id = epochLocalId(ep)
id = '';
e = [];
if ~isempty(ep) && isstruct(ep)
    e = ndi.v2.blockStruct(ep, 'entity');   % either layout
end
if ~isstruct(e)
    return;
end
t = ndi.v2.blockOf(ep, 'entity', 'type', []);   % `type`, or `entity_type` flat (ndi.v2.flatFieldName)
if ~isstruct(t)
    return;
end
name = ''; node = '';
if isfield(t, 'name'); name = char(t.name); end
if isfield(t, 'node'); node = char(t.node); end
if ~(strcmpi(name, 'epoch') || strcmpi(name, 'recording epoch') ...
        || strcmp(node, 'EMPTY:0000383'))
    return;
end
if isfield(e, 'local_identifier') && ~isempty(e.local_identifier)
    id = char(e.local_identifier);
end
end

function vals = edgeValues(props, name)
vals = {};
if ~isfield(props, 'depends_on') || isempty(props.depends_on)
    return;
end
deps = props.depends_on;
if isstruct(deps)
    deps = num2cell(deps);
end
for k = 1:numel(deps)
    d = deps{k};
    if ~isstruct(d) || ~isfield(d, 'name') || ~strcmp(char(d.name), name)
        continue;
    end
    % an ndi.document writes `value`; did2.build writes `document_id`
    if isfield(d, 'value') && ~isempty(d.value)
        vals{end+1} = char(d.value); %#ok<AGROW>
    elseif isfield(d, 'document_id') && ~isempty(d.document_id)
        vals{end+1} = char(d.document_id); %#ok<AGROW>
    end
end
end
