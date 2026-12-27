function H = heldEpochs(S, deviceId, probemapClass, options)
%HELDEPOCHS The epochs the database holds for a rig device, with their files read from the database.
%
%   H = ndi.vintage.heldEpochs(SESSION, DEVICEID, PROBEMAPCLASS) finds, in a
%   v2 session, every epoch the database holds for the rig whose device is
%   DEVICEID (ndi.file.navigator/acquisitionSystemId), and builds each one's
%   file list from the database alone. No folder is scanned.
%
%   Decided by Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [an epoch's files are read
%   from the database] (VH-Lab/NDI-matlab#1498): "for an epoch the database
%   holds, NDI builds its file list from the database (epoch -> its time
%   references -> the observations timed by them -> their bodies, sorted by
%   file name) ...; the folder scan with the rig's patterns stays only for
%   epochs the database does not hold."
%
%   THE WALK. The rig's statements (ndi.vintage.systemStatements: those that
%   name DEVICEID by `acquisition_system_id`, and, in a session written
%   before [probe wiring is a relation], those of its acquisition_channels)
%   -> each statement's time references (`time_reference_id`; a statement
%   with none names its frame itself) -> the `recording epoch` entities
%   those are onto (`referent_id`, or the time model's `frame_id`;
%   ndi.vintage.anchorTargets) -> the data bodies (opaque_body,
%   sampled_body) the statements own (`owner_id`). This is the decision's
%   epoch -> time references -> observations -> bodies walk, kept to the
%   statements of this rig: one epoch is shared by every rig that recorded
%   it ([device clocks on one epoch], Jess Haley, 2026-10-26), and each rig
%   lists only its own files. The bodies of every statement of an epoch are
%   that epoch's, once each: ONE ENTRY PER EPOCH, not one per statement.
%
%   H is a struct array, one element per epoch, ordered by epoch id, with
%   fields
%     epoch_id      the epoch entity's `local_identifier`
%     epoch_doc_id  the epoch entity's document id
%     files         column cellstr, the epoch's files, sorted by the bodies'
%                   `file_name` (`data_body.filename`); a body holding
%                   several files keeps them in its own order. Each file is
%                   resolved as ndi.file.navigator.bodies resolves it
%                   (ndi.session/database_existbinarydoc: the database's
%                   copy, or the location the body records when that file is
%                   on this computer). A file found nowhere on this computer
%                   is listed at the location the body records (else by its
%                   file name), so the epoch is still listed and a reader
%                   reports the missing file (Proposed, not decided:
%                   ndi.file.navigator.bodies leaves such a recording out).
%     ingested      true when the epoch's bodies hold a v1 ingested archive
%                   (a series ndi.vintage.ingestedArchiveSeries knows:
%                   `ai_group1_seg.nbf_#`, `channel_list.bin`, ...). FILES
%                   then starts with 'epochid://<epoch_id>', as v1's ingested
%                   list did, so ndi.file.navigator.isingested sends every
%                   reader to the epoch's ingested archive
%                   (ndi.vintage.ingestedArchive, which reads the same
%                   bodies); the rest are its bodies recorded by location.
%                   This is how an ingested epoch reads once
%                   `ingestion_manifest` retires (did-schema #655, [files
%                   belong to the data they hold]; Proposed, not decided:
%                   the archive series as the mark of an ingested epoch).
%     probemap      the epoch's probe map, put back together from the
%                   database as ndi.vintage.ingestedEpochs does for a
%                   migrated epoch (rows of this rig only, 'PatternId'
%                   DEVICEID), an object of PROBEMAPCLASS or []
%
%   An epoch none of whose statements owns a body is not held (the database
%   has no file of it); its files, if any, are found by the folder scan.
%
%   H = ndi.vintage.heldEpochs(..., 'ExcludeEpochIds', IDS) leaves out the
%   epochs whose id is in IDS before their files and probe maps are read:
%   the navigator passes the epochs an `ingestion_manifest` already lists,
%   which are read from the manifest as before (both shapes are read until
%   VH-Lab/DID-matlab#741 stops writing the manifest).
%
%   On a session that is not on a v2 database, or with DEVICEID '', H is
%   empty.
%
%   See also ndi.file.navigator/selectfilegroups, ndi.vintage.folderEpochs,
%   ndi.vintage.ingestedEpochs, ndi.file.navigator.bodies.

arguments
    S
    deviceId char
    probemapClass (1,:) char
    options.ExcludeEpochIds = {}
end

H = struct('epoch_id', {}, 'epoch_doc_id', {}, 'files', {}, 'ingested', {}, 'probemap', {});
if isempty(deviceId) || isempty(S) || ~ndi.daq.reader.isv2database(S)
    return;
end
inSession = ndi.v2.sessionScopeQuery(S.id());   % none where membership is stated

% ---- the rig's statements -------------------------------------------
found = ndi.vintage.systemStatements(S, deviceId, inSession);
statements = {};
stIds = {};
stIndex = containers.Map('KeyType', 'char', 'ValueType', 'double');
for c = 1:numel(found)
    for t = 1:numel(found{c})
        id = char(found{c}{t}.id());
        if ~isKey(stIndex, id)   % each statement once
            statements{end+1} = found{c}{t}; %#ok<AGROW>
            stIds{end+1} = id; %#ok<AGROW>
            stIndex(id) = numel(stIds);
        end
    end
end
if isempty(statements)
    return;
end

% ---- statements -> time references -> epoch entities -----------------
refsOf = cell(1, numel(statements));
allRefs = {};
for k = 1:numel(statements)
    refsOf{k} = ndi.v2.edgeIds(statements{k}.document_properties, 'time_reference_id');
    allRefs = [allRefs, refsOf{k}]; %#ok<AGROW>
end
refDocs = ndi.vintage.docsById(S, unique(allRefs));
targetsOf = cell(1, numel(statements));
allTargets = {};
for k = 1:numel(statements)
    t = {};
    if isempty(refsOf{k})
        % an inline time: the statement names its frame itself
        t = ndi.vintage.anchorTargets(statements{k});
    end
    for r = 1:numel(refsOf{k})
        if isKey(refDocs, refsOf{k}{r}) && ~isempty(refDocs(refsOf{k}{r}))
            t = [t, ndi.vintage.anchorTargets(refDocs(refsOf{k}{r}))]; %#ok<AGROW>
        end
    end
    targetsOf{k} = unique(t, 'stable');
    allTargets = [allTargets, targetsOf{k}]; %#ok<AGROW>
end
allTargets = unique(allTargets);
if isempty(allTargets)
    return;
end
targetDocs = ndi.vintage.docsById(S, allTargets);
exclude = reshape(cellstr(options.ExcludeEpochIds), 1, []);
epochOf = cell(1, numel(statements));   % each statement's epoch entity ids
epochDoc = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(statements)
    e = {};
    for t = 1:numel(targetsOf{k})
        id = targetsOf{k}{t};
        if ~isKey(targetDocs, id) || isempty(targetDocs(id))
            continue;
        end
        d = targetDocs(id);
        p = ndi.v2.props(d);
        if ~isEpochEntity(p) || any(strcmp(exclude, localIdentifier(p)))
            continue;
        end
        e{end+1} = id; %#ok<AGROW>
        epochDoc(id) = d;
    end
    epochOf{k} = e;
end
if epochDoc.Count == 0
    return;
end

% ---- the bodies the statements own ----------------------------------
timed = stIds(~cellfun(@isempty, epochOf));
bodies = {};
for c = 1:200:numel(timed)
    part = timed(c:min(c + 199, numel(timed)));
    bodies = [bodies, reshape(S.database_search(ndi.query('', 'isa', 'data_body', '') & ...
        ndi.vintage.edgeIn('owner_id', part)), 1, [])]; %#ok<AGROW>
end
if isempty(bodies)
    return;
end

% each epoch's bodies, once each, in the order the search returned them
bodiesOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
seenIn = containers.Map('KeyType', 'char', 'ValueType', 'any');
for b = 1:numel(bodies)
    bid = char(bodies{b}.id());
    owners = ndi.v2.edgeIds(bodies{b}.document_properties, 'owner_id');
    for o = 1:numel(owners)
        if ~isKey(stIndex, owners{o})
            continue;
        end
        ofOwner = epochOf{stIndex(owners{o})};
        for e = 1:numel(ofOwner)
            key = [ofOwner{e} char(10) bid];
            if isKey(seenIn, key)
                continue;
            end
            seenIn(key) = true;
            if isKey(bodiesOf, ofOwner{e})
                bodiesOf(ofOwner{e}) = [bodiesOf(ofOwner{e}), bodies(b)];
            else
                bodiesOf(ofOwner{e}) = bodies(b);
            end
        end
    end
end

% ---- each epoch's file list -----------------------------------------
ids = bodiesOf.keys;
epochDocs = {};
for k = 1:numel(ids)
    p = ndi.v2.props(epochDoc(ids{k}));
    mine = bodiesOf(ids{k});
    lid = localIdentifier(p);
    series = ndi.vintage.ingestedArchiveSeries(mine);
    isIngested = series.Count > 0;
    names = {};
    files = {};
    for b = 1:numel(mine)
        bp = mine{b}.document_properties;
        if isIngested && ~isByLocation(bp)
            continue;   % the ingested archive: read through the epoch id
        end
        [here, name] = bodyFiles(S, mine{b});
        files = [files; here(:)]; %#ok<AGROW>
        names = [names; repmat({name}, numel(here), 1)]; %#ok<AGROW>
    end
    % sorted by file name; a body's own files keep their order (stable)
    [~, order] = sort(names);
    files = files(order);
    if isIngested
        files = [{['epochid://' lid]}; files]; %#ok<AGROW>
    end
    if isempty(files)
        continue;
    end
    H(end+1) = struct('epoch_id', lid, 'epoch_doc_id', ids{k}, 'files', {files}, ...
        'ingested', isIngested, 'probemap', {[]}); %#ok<AGROW>
    epochDocs{end+1} = epochDoc(ids{k}); %#ok<AGROW>
end
if isempty(H)
    return;
end
[~, order] = sort({H.epoch_id});
H = H(order);
epochDocs = epochDocs(order);

% ---- the probe maps, as a migrated epoch's ---------------------------
E = ndi.vintage.ingestedEpochs(S, epochDocs, probemapClass, 'PatternId', char(deviceId), ...
    'UseIndex', false);
if numel(E) ~= numel(H)
    return;   % (one entry per epoch entity: never seen otherwise) no probe map is guessed
end
for k = 1:numel(H)
    H(k).probemap = E(k).probemap;
end
end

function [files, name] = bodyFiles(S, body)
% the local paths of a body's files, resolved by the database; a file found
% nowhere here is listed at its recorded location, else by its file name
p = body.document_properties;
name = char(ndi.v2.blockOf(p, 'data_body', 'filename', ''));   % either layout
list = {};
if isfield(p, 'files') && isstruct(p.files) && isfield(p.files, 'file_list')
    list = cellstr(p.files.file_list);
end
files = cell(numel(list), 1);
for f = 1:numel(list)
    [tf, where] = S.database_existbinarydoc(body, list{f});
    if tf
        files{f} = char(where);
        continue;
    end
    files{f} = recordedLocation(p, list{f});
    if isempty(files{f})
        files{f} = name;
    end
end
end

function tf = isByLocation(p)
% true when a body records any of its files by location (location_type
% 'file', not taken into the database)
tf = false;
info = fileInfo(p);
for i = 1:numel(info)
    locs = asCell(info{i}.locations);
    for j = 1:numel(locs)
        if isLocalFile(locs{j})
            tf = true;
            return;
        end
    end
end
end

function loc = recordedLocation(p, filename)
% the first local, not-ingested location the body records for FILENAME
loc = '';
info = fileInfo(p);
for i = 1:numel(info)
    if ~strcmp(char(info{i}.name), filename)
        continue;
    end
    locs = asCell(info{i}.locations);
    for j = 1:numel(locs)
        if isLocalFile(locs{j})
            loc = char(locs{j}.location);
            return;
        end
    end
end
end

function info = fileInfo(p)
info = {};
if ~isfield(p, 'files') || ~isstruct(p.files) || ~isfield(p.files, 'file_info') ...
        || isempty(p.files.file_info)
    return;
end
info = asCell(p.files.file_info);
info = info(cellfun(@(x) isstruct(x) && isfield(x, 'name') && isfield(x, 'locations'), info));
end

function tf = isLocalFile(l)
tf = isstruct(l) && isfield(l, 'location') && ~isempty(l.location);
if ~tf
    return;
end
if isfield(l, 'ingest') && ~isempty(l.ingest) && logical(l.ingest(1))
    tf = false;
    return;
end
if isfield(l, 'location_type') && ~isempty(l.location_type) && ~strcmpi(char(l.location_type), 'file')
    tf = false;
end
end

function c = asCell(x)
if iscell(x)
    c = reshape(x, 1, []);
elseif isstruct(x)
    c = reshape(num2cell(x), 1, []);
else
    c = {};
end
end

function tf = isEpochEntity(p)
% an `entity` of type epoch (EMPTY:0000383, "recording epoch"; written
% 'epoch' by older migrations), as ndi.vintage.folderEpochs reads it
tf = false;
e = ndi.v2.blockStruct(p, 'entity');   % either layout
t = ndi.v2.blockOf(p, 'entity', 'type', []);   % `type`, or `entity_type` flat
if ~isstruct(e) || ~isstruct(t) || ~isfield(e, 'local_identifier')
    return;
end
name = ''; node = '';
if isfield(t, 'name'); name = char(t.name); end
if isfield(t, 'node'); node = char(t.node); end
tf = strcmp(node, 'EMPTY:0000383') || strcmpi(name, 'epoch') || strcmpi(name, 'recording epoch');
end

function lid = localIdentifier(p)
lid = char(ndi.v2.blockOf(p, 'entity', 'local_identifier', ''));   % either layout
end
