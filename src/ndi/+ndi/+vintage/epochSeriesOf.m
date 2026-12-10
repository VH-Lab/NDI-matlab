function [series, bodyFor] = epochSeriesOf(session, elementId)
%EPOCHSERIESOF The per-epoch series of a derived element in a MIGRATED session.
%
%   [SERIES, BODYFOR] = ndi.vintage.epochSeriesOf(SESSION, ELEMENTID)
%
%   SERIES is what ndi.vintage.epochSeries returns for the observations of
%   the element ELEMENTID in SESSION (an ndi.session, or anything with
%   database_search). BODYFOR is a function handle, OBSERVATION -> the data
%   body (an ndi.document) that holds that observation's bytes, or [] when
%   it has none: a `sampled_body` when the NDI second pass could read the
%   .vhsb (ndi.migrate.internal.epochSeriesBodies), else the `opaque_body`
%   carrying it as attached (did2.convert.resolveEpochProbemap). Either way
%   the bytes are the body's member `body_data_0`, in the .vhsb format NDI
%   wrote (vlt.file.custom_file_formats.vhsb_read reads it).
%
%   A v1 or un-dissolved session has no such observations and SERIES is
%   empty; callers try the v1 / acquisition_epoch shape first
%   (ndi.vintage.addedEpoch) and come here only for what it did not find.
%
%   See also ndi.vintage.epochSeries, ndi.element/loadaddedepochs,
%            ndi.element.timeseries/readtimeseries.

arguments
    session
    elementId (1,:) char
end

q = ndi.query('', 'depends_on', 'entity_id', elementId) & ...
    ndi.query('', 'isa', 'observation', '');
obs = session.database_search(q);
% JH (Decided by Jess Haley, 2026-10-22 [JH position and distance]): a
% position / distance element's series are calculations ABOUT ITS WORM with
% the element as instrument; the first of a distance epoch's two keeps the
% epoch's id. One series row per epoch: the epoch is read off each and a
% repeat is skipped by ndi.element/loadaddedepochs.
q2 = ndi.query('', 'depends_on', 'instrument_id', elementId) & ...
    ndi.query('', 'isa', 'calculation', '');
obs = [obs(:); session.database_search(q2)];
% the epoch's tied per-rig extents are read a list at a time, and the rig
% of an epoch whose tied extents name several is the one the series'
% instrument is wired to (ndi.vintage.epochSeries, [tied rig time extent
% has a reader])
series = ndi.vintage.epochSeries(obs, @(id) propsById(session, id), ...
    'DocsById', @(ids) propsMap(session, ids), ...
    'WiredDevices', @(entry, devices) wiredDevices(session, entry, devices), ...
    'FramedBy', @(ids) framedTimes(session, ids));
bodyFor = @(o) bodyOf(session, o);
end

function m = framedTimes(session, epochIds)
% epoch id -> the properties of the time model's time_references framed by
% it (did-schema #449; [times are linked from the time, not the epoch]), in
% one search
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
epochIds = reshape(cellstr(epochIds), 1, []);
if isempty(epochIds)
    return;
end
docs = session.database_search(ndi.query('', 'isa', 'time_reference', '') & ...
    ndi.vintage.edgeIn('frame_id', epochIds));
for k = 1:numel(docs)
    p = docs{k}.document_properties;
    for f = ndi.vintage.edgeTargets(p, 'frame_id')
        if ~any(strcmp(epochIds, f{1})); continue; end
        if isKey(m, f{1}); m(f{1}) = [m(f{1}), {p}]; else; m(f{1}) = {p}; end
    end
end
end

function m = propsMap(session, ids)
% id -> properties struct, [] when absent (ndi.vintage.docsById)
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
d = ndi.vintage.docsById(session, ids);
for k = d.keys
    v = d(k{1});
    if ~isempty(v); v = v.document_properties; end
    m(k{1}) = v;
end
end

function devices = wiredDevices(session, entry, candidates)
%WIREDDEVICES The CANDIDATES (rig device ids) the series' instrument, or an
%   element it was derived from, is wired to on the series' epoch: a
%   `connected to` (RO:0002170) relation, child that element, parent the
%   device or the acquisition_system naming it by `device_id`
%   (ndi.vintage.rigSystems), timed by a time reference onto the epoch.
%   The derived_from walk is DID-matlab epochMint's extentSystemOf's (up to
%   16 hops), which tied the extent to its rig.
devices = {};
p = ndi.v2.props(entry.observation);
ids = [ndi.vintage.edgeTargets(p, 'instrument_id'), ndi.vintage.edgeTargets(p, 'entity_id')];
ids = unique(ids(~cellfun(@isempty, ids)), 'stable');
frontier = ids;
for hop = 1:16
    if isempty(frontier); break; end
    rels = session.database_search(elementRelationQuery('derived_from') & ...
        ndi.vintage.edgeIn('child_id', frontier));
    up = {};
    for r = 1:numel(rels)
        up = [up, ndi.vintage.edgeTargets(rels{r}, 'parent_id')]; %#ok<AGROW>
    end
    frontier = setdiff(unique(up(~cellfun(@isempty, up))), ids);
    ids = [ids, frontier]; %#ok<AGROW>
end
if isempty(ids)
    return;
end
systemOf = ndi.vintage.rigSystems(session, candidates);   % device -> system
deviceOf = containers.Map(candidates, candidates);
for k = systemOf.keys
    deviceOf(systemOf(k{1})) = k{1};
end
rels = session.database_search(elementRelationQuery('connected_to') & ...
    ndi.vintage.edgeIn('child_id', ids) & ndi.vintage.edgeIn('parent_id', deviceOf.keys()));
for r = 1:numel(rels)
    anchors = ndi.vintage.edgeTargets(rels{r}, 'time_reference_id');
    onto = {};
    a = propsMap(session, anchors);
    for k = a.keys
        if ~isempty(a(k{1}))
            onto = [onto, ndi.vintage.anchorTargets(a(k{1}))]; %#ok<AGROW> referent_id, or frame_id
        end
    end
    if ~any(strcmp(onto, entry.epoch_doc_id)) && ~isempty(onto)
        % THE TIME MODEL (DID-matlab #484): a wiring recorded once for
        % several epochs is timed by a time framed by their standing group;
        % it holds for the epoch when the epoch is a member of the group
        gt = ndi.vintage.sessionEpochGroupTimes(session, {entry.epoch_doc_id});
        if ~any(ismember(anchors, gt.keys)); continue; end
    elseif ~any(strcmp(onto, entry.epoch_doc_id))
        continue;
    end
    for q = ndi.vintage.edgeTargets(rels{r}, 'parent_id')
        if isKey(deviceOf, q{1}); devices{end+1} = deviceOf(q{1}); end %#ok<AGROW>
    end
end
devices = unique(devices);
end

function p = propsById(session, id)
p = [];
if isempty(id)
    return;
end
d = session.database_search(ndi.query('base.id', 'exact_string', id, ''));
if ~isempty(d)
    p = d{1}.document_properties;
end
end

function b = bodyOf(session, observation)
b = [];
if isa(observation, 'ndi.document') || isa(observation, 'did.document')
    oid = observation.id();
else
    oid = did2.document.idOf(observation);
end
q = ndi.query('', 'depends_on', 'owner_id', oid) & ...
    (ndi.query('', 'isa', 'sampled_body', '') | ndi.query('', 'isa', 'opaque_body', ''));
docs = session.database_search(q);
if isempty(docs)
    return;
end
% a sampled_body (the bytes described) before an opaque_body (carried)
for k = 1:numel(docs)
    if ndi.v2.hasBlock(docs{k}.document_properties, 'sampled_body')   % either layout
        b = docs{k};
        return;
    end
end
b = docs{1};
end
