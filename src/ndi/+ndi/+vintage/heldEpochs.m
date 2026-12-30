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
%                   ONE FOLDER PER EPOCH: when a file found here is not
%                   under its own file_name (a file copied into the
%                   database is stored as <fileDir>/<uid>), or the files
%                   found here are in more than one folder, every file found
%                   here is presented in one folder for the epoch,
%                   <StageRoot>/<session id>/<epoch id>, under its
%                   file_name (a symbolic link where the platform makes
%                   one, else a copy; an entry already there is reused when
%                   it is the same file), so readers that pick a file by
%                   name or extension, or open a companion by fixed name
%                   next to the first file, find it. Files already together
%                   under their own names are returned as they are.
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
%                   AN INGESTED EPOCH'S FILES ARE NOT RESOLVED: each is
%                   listed at the location its body records, verbatim, as
%                   v1's ingested list held the original paths; it is not
%                   looked for in the database or on this computer
%                   (no ndi.session/database_existbinarydoc, no stat) and
%                   nothing is staged. Every reader of an ingested epoch
%                   reads the archive through the 'epochid://' entry, so
%                   the files are names, never opened. Since [ingested
%                   epochs keep their source files] (Jess Haley,
%                   2026-12-29; VH-Lab/DID-matlab#741) every ingested epoch
%                   has such bodies, and resolving them cost a database
%                   search and a stat each: Dab's 1,604 epochs, 3,208
%                   files, read their probes in 48.0 s against 14.9 s
%                   (NDI-matlab run 52552261759, testReadPhasesAreNoSlowerThanV1).
%     probemap      the epoch's probe map, put back together from the
%                   database as ndi.vintage.ingestedEpochs does for a
%                   migrated epoch (rows of this rig only, 'PatternId'
%                   DEVICEID), an object of PROBEMAPCLASS or []
%
%     staging       what presenting the files took: `made` (entries
%                   linked or copied), `reused` (entries already there) and
%                   `folder` ('' when the files are returned as they are)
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
%   H = ndi.vintage.heldEpochs(..., 'StageRoot', ROOT) puts the per-epoch
%   folders under ROOT (default: ndi.common.PathConstants.TempFolder,
%   'epoch_files').
%
%   H = ndi.vintage.heldEpochs(..., 'UseIndex', false) walks the database
%   even when the epoch-table index (ndi.vintage.epochIndex) keeps the
%   walk's answer, builds every probe map from its statements, and keeps
%   no answer. By default the answer the index keeps for DEVICEID and these
%   EXCLUDEEPOCHIDS is read instead of the walk, and a walk's answer is
%   kept (see THE WALK'S ANSWER IS KEPT below); and each epoch's probe map
%   is read from the index's entry for that epoch entity and DEVICEID,
%   kept as a manifest's is (ndi.vintage.ingestedEpochs, AN EPOCH ENTITY'S
%   ENTRY IS KEPT; did-schema#655 build step 1).
%
%   H = ndi.vintage.heldEpochs(..., 'PlanOnly', true) only walks (or reads
%   the kept answer) and keeps the answer in the index; it reads no file,
%   stages nothing, builds no probe map, and H is empty. A kept answer is
%   then not checked by loading its documents: the index drops it when any
%   of them is removed (below).
%   H = ndi.vintage.heldEpochs(..., 'IndexOnly', true) walks (or reads the
%   kept answer) and keeps it, and builds and keeps each held epoch's probe
%   map (its entry, ndi.vintage.ingestedEpochs), as a navigator's read
%   would; it resolves no file and stages nothing. H holds every held
%   epoch with its epoch_id, epoch_doc_id, ingested and probemap; an
%   ingested epoch's files are listed (they are never resolved, above), a
%   folder epoch's FILES is {}. ndi.vintage.epochIndexBuild calls it after
%   migration or import, so the index ships with the held epochs' probe
%   maps as it shipped with the manifests' (and the build reads the
%   ingested ones' clocks with ndi.vintage.ingestedArchives). Until
%   2026-12-29 the build called it with 'PlanOnly', which keeps no probe
%   map: while every ingested epoch had a manifest the manifests' entries
%   were built, but once VH-Lab/DID-matlab#741 wrote none ([ingested epochs
%   keep their source files], Jess Haley, 2026-12-29) Dab's index held 25
%   epochs' entries of 1,604 and the first read rebuilt the rest from their
%   statements: probes v2 66.0 s against v1 21.1 s (NDI-matlab run
%   52571953141, testReadPhasesAreNoSlowerThanV1).
%
%   ndi.vintage.epochIndexBuild used to call it with 'PlanOnly' after
%   migration or import (see 'IndexOnly'): the index kept which epochs are
%   held, and the files and probe maps were read when a navigator asked.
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
    options.StageRoot (1,:) char = defaultStageRoot()
    options.UseIndex (1,1) logical = true
    options.PlanOnly (1,1) logical = false
    options.IndexOnly (1,1) logical = false
end

H = struct('epoch_id', {}, 'epoch_doc_id', {}, 'files', {}, 'ingested', {}, 'probemap', {}, ...
    'staging', {});
if isempty(deviceId) || isempty(S) || ~ndi.daq.reader.isv2database(S)
    return;
end
exclude = reshape(unique(cellstr(options.ExcludeEpochIds)), 1, []);

% ---- the walk, or its answer kept in the epoch-table index -----------
% THE WALK'S ANSWER IS KEPT (Proposed, not decided): which epoch entities
% are held and which bodies are each one's is a derived row of
% ndi.vintage.epochIndex (namespace ndi.epochs.navigator, built after
% migration by ndi.vintage.epochIndexBuild), recorded with every document
% the walk read: the device, its acquisition_channels, the statements,
% their time references, the entities those are onto and the bodies. Any
% add or remove of one of them, or of a document with an edge to one (a
% new statement about the device, a new body a statement owns), drops the
% row, and the next read walks again. The files, staging and probe maps
% are still read each time from the kept epoch and body documents (the
% probe maps from their own entries, ndi.vintage.ingestedEpochs). On Dab
% the walk read 4,812 statements and their references and entities to
% find no held epoch (every epoch is listed by its ingestion_manifest),
% 9.6 s of the 30.3 s getprobes read under the profiler (run 52229257526).
% THE KEPT ANSWER'S DOCUMENTS ARE LOADED ONLY TO BE READ. Every epoch
% entity and body a kept answer names is one of its dependencies, so the
% index drops the answer when one is removed; 'PlanOnly' (which reads none
% of them) trusts that and loads nothing. A read that lists files loads
% them anyway (their file lists and locations), and walks again if one is
% gone, which the dependency rule makes a second line of defence only.
dH = tic;
useIndex = options.UseIndex && ndi.vintage.epochIndex('available', S);
plan = struct('epoch_doc_id', {}, 'body_ids', {});
docs = [];
if useIndex
    key = indexKey(deviceId, exclude);
    m = ndi.vintage.epochIndex('get', S, 'ndi.epochs.navigator', INDEX_SCOPE, {key});
    if isKey(m, key)
        [plan, ok] = planFromRow(m(key));
        if ok && options.PlanOnly
            return;   % kept and current (THE KEPT ANSWER'S DOCUMENTS, above)
        end
        if ok
            % an ingested epoch's listing is kept in the row (AN INGESTED
            % EPOCH'S LISTING IS KEPT, below): its bodies are not loaded
            need = planNeededIds(plan);
            ndi.vintage.diagT('held.indexGet', dH); dH = tic;
            % THE EPOCH ENTITIES READ AS STORED: a kept read takes from each
            % only its id, type and local identifier (localIdentifier here,
            % ndi.vintage.ingestedEpochs' isEpochEntity and entity key), so
            % they are read by key, not rebuilt (docsById 'RawBlocks', as
            % ndi.vintage.ingestedEpochs reads them); any other document (a
            % folder epoch's bodies) is read whole, as before. Rebuilding
            % Dab's 1,579 epoch entities by an `or` of 200 id tests per
            % search was 2.07 s of the 21.6 s v2 probes phase under the
            % profiler (NDI-matlab run 52721624692).
            docs = ndi.vintage.docsById(S, need, 'RawBlocks', {'base', 'entity'}, ...
                'LightClass', 'entity');
            if ~all(isKey(docs, need))
                docs = [];   % a kept document is gone: walk again
            end
            ndi.vintage.diagT('held.docsById', dH); dH = tic;
        end
    end
end
if ~isa(docs, 'containers.Map')
    [plan, deps, docs] = walkPlan(S, deviceId, exclude);
    plan = withListing(plan, docs);
    if useIndex
        ndi.vintage.epochIndex('put', S, 'ndi.epochs.navigator', INDEX_SCOPE, {key}, ...
            {struct('iv', ROW_VERSION, 'epochs', plan)}, {deps});
    end
end
if isempty(plan) || options.PlanOnly
    return;
end

% ---- each epoch's file list -----------------------------------------
epochDocs = {};
for k = 1:numel(plan)
    d = docs(plan(k).epoch_doc_id);
    p = ndi.v2.props(d);
    lid = localIdentifier(p);
    if plan(k).ingested
        % AN INGESTED EPOCH'S LISTING IS KEPT: its files from the plan,
        % never resolved or staged, no body loaded
        files = [{['epochid://' lid]}; reshape(plan(k).files, [], 1)];
        H(end+1) = struct('epoch_id', lid, 'epoch_doc_id', plan(k).epoch_doc_id, 'files', {files}, ...
            'ingested', true, 'probemap', {[]}, 'staging', struct('made', 0, 'reused', 0, 'folder', '')); %#ok<AGROW>
        epochDocs{end+1} = d; %#ok<AGROW>
        continue;
    end
    mine = cellfun(@(i) docs(i), plan(k).body_ids, 'UniformOutput', false);
    isIngested = false;   % (an ingested epoch is listed above, from its plan)
    names = {};
    files = {};
    shown = {};   % the name each file is presented under
    found = false(0, 1);
    hashes = {};
    for b = 1:numel(mine)
        bp = mine{b}.document_properties;
        if isIngested && ~isByLocation(bp)
            continue;   % the ingested archive: read through the epoch id
        end
        if isIngested
            % listed, not resolved (AN INGESTED EPOCH'S FILES ARE NOT
            % RESOLVED, above): never found here, so never staged
            [here, name, asName, hash] = recordedFiles(mine{b});
            isHere = false(numel(here), 1);
        elseif options.IndexOnly
            continue;   % a folder epoch's files: not resolved here
        else
            [here, name, asName, isHere, hash] = bodyFiles(S, mine{b});
        end
        files = [files; here(:)]; %#ok<AGROW>
        names = [names; repmat({name}, numel(here), 1)]; %#ok<AGROW>
        shown = [shown; asName(:)]; %#ok<AGROW>
        found = [found; isHere(:)]; %#ok<AGROW>
        hashes = [hashes; hash(:)]; %#ok<AGROW>
    end
    % sorted by file name; a body's own files keep their order (stable)
    [~, order] = sort(names);
    files = files(order);
    shown = shown(order);
    found = found(order);
    hashes = hashes(order);
    staging = struct('made', 0, 'reused', 0, 'folder', '');
    if ~isempty(files) && needsStaging(files, shown, found)
        [files, staging] = stageEpochFiles(files, shown, found, hashes, ...
            fullfile(options.StageRoot, safeName(char(S.id())), safeName(lid)));
    end
    if isIngested
        files = [{['epochid://' lid]}; files]; %#ok<AGROW>
    end
    if isempty(files) && ~options.IndexOnly
        continue;
    end
    H(end+1) = struct('epoch_id', lid, 'epoch_doc_id', plan(k).epoch_doc_id, 'files', {files}, ...
        'ingested', isIngested, 'probemap', {[]}, 'staging', staging); %#ok<AGROW>
    epochDocs{end+1} = d; %#ok<AGROW>
end
if isempty(H)
    return;
end
[~, order] = sort({H.epoch_id});
H = H(order);
epochDocs = epochDocs(order);
ndi.vintage.diagT('held.listing', dH); dH = tic;

% ---- the probe maps, as a migrated epoch's ---------------------------
% each read from its entry in the epoch-table index when one is current,
% else built from the statements and kept (ndi.vintage.ingestedEpochs, AN
% EPOCH ENTITY'S ENTRY IS KEPT)
E = ndi.vintage.ingestedEpochs(S, epochDocs, probemapClass, 'PatternId', char(deviceId), ...
    'UseIndex', options.UseIndex);
if numel(E) ~= numel(H)
    return;   % (one entry per epoch entity: never seen otherwise) no probe map is guessed
end
for k = 1:numel(H)
    H(k).probemap = E(k).probemap;
end
ndi.vintage.diagT('held.ingestedEpochs', dH);
end

function s = INDEX_SCOPE()
% the scope of the walk's rows in the ndi.epochs.navigator namespace
s = 'ndi.vintage.heldEpochs';
end

function v = ROW_VERSION()
% the version of a kept row's shape; a row of another version is walked again
% (2 since 2026-12-29: each epoch's `ingested` and, for an ingested one, its
% listed `files`; withListing)
v = 2;
end

function key = indexKey(deviceId, exclude)
% the device, and the epochs left out (by a hash of their sorted ids)
key = [char(deviceId) '|' ndi.v2.writer.sha256hex(strjoin(sort(exclude), char(10)))];
end

function plan = withListing(plan, docs)
% AN INGESTED EPOCH'S LISTING IS KEPT (in the walk's row): whether each
% held epoch is ingested (its bodies hold a v1 ingested archive series) and,
% for an ingested one, its files as they are listed (the locations its
% by-location bodies record, sorted by file name: recordedFiles, never
% resolved). A read of the kept answer then loads no body of an ingested
% epoch. The row's dependencies are every body, so a changed body drops it.
% Since [ingested epochs keep their source files] (Jess Haley, 2026-12-29;
% VH-Lab/DID-matlab#741) each Dab epoch has its archive's bodies and two
% source-file bodies; loading them on every read kept Dab's probe read at
% 23.0 s against v1's 13.1 s (limit 15.4 s; NDI-matlab run 52589507533)
% after the index kept the probe maps.
out = struct('epoch_doc_id', {}, 'body_ids', {}, 'ingested', {}, 'files', {});
for k = 1:numel(plan)
    mine = cellfun(@(i) docs(i), plan(k).body_ids, 'UniformOutput', false);
    series = ndi.vintage.ingestedArchiveSeries(mine);
    isIngested = series.Count > 0;
    files = {};
    if isIngested
        names = {};
        for b = 1:numel(mine)
            if ~isByLocation(mine{b}.document_properties)
                continue;   % the ingested archive: read through the epoch id
            end
            [here, name] = recordedFiles(mine{b});
            files = [files; here(:)]; %#ok<AGROW>
            names = [names; repmat({name}, numel(here), 1)]; %#ok<AGROW>
        end
        [~, order] = sort(names);   % stable: a body's own files keep their order
        files = files(order);
    end
    out(end+1) = struct('epoch_doc_id', plan(k).epoch_doc_id, 'body_ids', {plan(k).body_ids}, ...
        'ingested', isIngested, 'files', {reshape(files, 1, [])}); %#ok<AGROW>
end
plan = out;
end

function ids = planNeededIds(plan)
% the documents a read of a kept plan loads: every epoch entity, and the
% bodies of the epochs that are not ingested (an ingested one is listed
% from the plan)
ids = {};
for k = 1:numel(plan)
    ids{end+1} = plan(k).epoch_doc_id; %#ok<AGROW>
    if ~plan(k).ingested
        ids = [ids, reshape(plan(k).body_ids, 1, [])]; %#ok<AGROW>
    end
end
ids = reshape(unique(ids), 1, []);
end

function [plan, ok] = planFromRow(v)
% a kept row (decoded JSON) as a plan; OK false for a row of another shape
plan = struct('epoch_doc_id', {}, 'body_ids', {}, 'ingested', {}, 'files', {});
ok = isstruct(v) && isscalar(v) && isfield(v, 'iv') && isfield(v, 'epochs') ...
    && isequal(double(v.iv), ROW_VERSION());
if ~ok
    return;
end
e = v.epochs;
if isempty(e)
    return;
end
if iscell(e)
    e = [e{:}];
end
if ~isstruct(e) || ~isfield(e, 'epoch_doc_id') || ~isfield(e, 'body_ids') ...
        || ~isfield(e, 'ingested') || ~isfield(e, 'files')
    ok = false;
    return;
end
for k = 1:numel(e)
    b = e(k).body_ids;
    if ischar(b) || isstring(b)
        b = cellstr(b);   % one body: decoded as a char
    end
    f = e(k).files;
    if isempty(f)
        f = {};
    elseif ischar(f) || isstring(f)
        f = cellstr(f);   % one file: decoded as a char
    end
    plan(end+1) = struct('epoch_doc_id', char(e(k).epoch_doc_id), ...
        'body_ids', {reshape(cellstr(b), 1, [])}, 'ingested', logical(e(k).ingested), ...
        'files', {reshape(cellstr(f), 1, [])}); %#ok<AGROW>
end
end

function [plan, deps, docs] = walkPlan(S, deviceId, exclude)
% THE WALK (see the help above): the held epoch entities of the rig and the
% bodies of each, ordered by epoch entity id; DEPS every document read
% (and the device and its acquisition_channels, whose new statements
% would change the answer); DOCS the epoch and body documents by id
plan = struct('epoch_doc_id', {}, 'body_ids', {});
docs = containers.Map('KeyType', 'char', 'ValueType', 'any');
inSession = ndi.v2.sessionScopeQuery(S.id());   % none where membership is stated

% ---- the rig's statements -------------------------------------------
[found, channelIds] = ndi.vintage.systemStatements(S, deviceId, inSession);
deps = [{char(deviceId)}, reshape(cellstr(channelIds), 1, [])];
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
deps = [deps, reshape(stIds, 1, [])];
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
allRefs = reshape(unique(allRefs), 1, []);
deps = [deps, allRefs];
refDocs = ndi.vintage.docsById(S, allRefs);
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
allTargets = reshape(unique(allTargets), 1, []);
deps = [deps, allTargets];
if isempty(allTargets)
    return;
end
targetDocs = ndi.vintage.docsById(S, allTargets);
% each target is judged once (an epoch is the target of many statements)
isHeldTarget = containers.Map('KeyType', 'char', 'ValueType', 'logical');
tk = targetDocs.keys;
for t = 1:numel(tk)
    d = targetDocs(tk{t});
    ok = false;
    if ~isempty(d)
        p = ndi.v2.props(d);
        ok = isEpochEntity(p) && ~any(strcmp(exclude, localIdentifier(p)));
    end
    isHeldTarget(tk{t}) = ok;
end
epochOf = cell(1, numel(statements));   % each statement's epoch entity ids
epochDoc = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(statements)
    e = {};
    for t = 1:numel(targetsOf{k})
        id = targetsOf{k}{t};
        if ~isKey(isHeldTarget, id) || ~isHeldTarget(id)
            continue;
        end
        e{end+1} = id; %#ok<AGROW>
        epochDoc(id) = targetDocs(id);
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
deps = [deps, reshape(cellfun(@(b) char(b.id()), bodies, 'UniformOutput', false), 1, [])];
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
            docs(bid) = bodies{b};
            if isKey(bodiesOf, ofOwner{e})
                bodiesOf(ofOwner{e}) = [bodiesOf(ofOwner{e}), {bid}];
            else
                bodiesOf(ofOwner{e}) = {bid};
            end
        end
    end
end
ids = bodiesOf.keys;   % sorted
for k = 1:numel(ids)
    docs(ids{k}) = epochDoc(ids{k});
    plan(end+1) = struct('epoch_doc_id', ids{k}, 'body_ids', {bodiesOf(ids{k})}); %#ok<AGROW>
end
end


function [files, name, asName, isHere, hash] = bodyFiles(S, body)
% the local paths of a body's files, resolved by the database; a file found
% nowhere here is listed at its recorded location, else by its file name.
% ASNAME is the name each file is presented under (the body's file_name; a
% body of several members, each member's name after it), ISHERE whether it
% was found on this computer, HASH the body's content_hash ('' if none)
p = body.document_properties;
name = char(ndi.v2.blockOf(p, 'data_body', 'filename', ''));   % either layout
hash = char(ndi.v2.blockOf(p, 'data_body', 'content_hash', ''));
list = {};
if isfield(p, 'files') && isstruct(p.files) && isfield(p.files, 'file_list')
    list = cellstr(p.files.file_list);
end
files = cell(numel(list), 1);
asName = cell(numel(list), 1);
isHere = false(numel(list), 1);
hash = repmat({hash}, numel(list), 1);
for f = 1:numel(list)
    asName{f} = name;
    if numel(list) > 1 || isempty(name)
        asName{f} = [name '_' list{f}];   % (Proposed, not decided)
        hash{f} = '';
    end
    [tf, where] = S.database_existbinarydoc(body, list{f});
    if tf
        files{f} = char(where);
        isHere(f) = true;
        continue;
    end
    files{f} = recordedLocation(p, list{f});
    if isempty(files{f})
        files{f} = name;
    end
end
end

function [files, name, asName, hash] = recordedFiles(body)
% a body's files at the locations it records, without resolving them (an
% ingested epoch's files: AN INGESTED EPOCH'S FILES ARE NOT RESOLVED, in the
% header); a file with no recorded location is listed by its file name.
% The names and hashes are bodyFiles'.
p = body.document_properties;
name = char(ndi.v2.blockOf(p, 'data_body', 'filename', ''));   % either layout
hash = char(ndi.v2.blockOf(p, 'data_body', 'content_hash', ''));
list = {};
if isfield(p, 'files') && isstruct(p.files) && isfield(p.files, 'file_list')
    list = cellstr(p.files.file_list);
end
files = cell(numel(list), 1);
asName = cell(numel(list), 1);
hash = repmat({hash}, numel(list), 1);
for f = 1:numel(list)
    asName{f} = name;
    if numel(list) > 1 || isempty(name)
        asName{f} = [name '_' list{f}];   % (Proposed, not decided), as bodyFiles
        hash{f} = '';
    end
    files{f} = recordedLocation(p, list{f});
    if isempty(files{f})
        files{f} = name;
    end
end
end

function tf = needsStaging(files, shown, found)
% A FOLDER PER EPOCH. Readers pick an epoch's file by its name or extension
% (a metadata reader's regular expression, Intan's .rhd) and open companion
% files by fixed name next to epochfiles{1} (vhlabvisspike2's stimtimes.txt,
% Intan directory mode's *time.dat, VHAudreyBPod's run directory). A file
% copied into the database is stored as <fileDir>/<uid> (did2
% sqlitedb.hasFile), with no name or extension, and bodies recorded by
% location may sit in different folders. So the epoch's files are presented
% in one folder under their file names when any file found here is not
% already under its own name, or the files found here are in more than one
% folder. Files already together under their own names are returned as
% they are. (VH-Lab/NDI-matlab#1498 build, after [an epoch's files are read
% from the database]; the mechanics are the builder's.)
tf = false;
idx = find(found);
if isempty(idx)
    return;
end
folders = cell(numel(idx), 1);
for i = 1:numel(idx)
    [d, n, x] = fileparts(files{idx(i)});
    folders{i} = d;
    if ~strcmp([n x], shown{idx(i)})
        tf = true;
        return;
    end
end
tf = numel(unique(folders)) > 1;
end

function [out, staging] = stageEpochFiles(files, shown, found, hashes, folder)
% Each file found here appears in FOLDER under its presented name: a
% symbolic link where the platform makes one, else a copy. An entry already
% there is reused when it is a link to the same file, or a file of the same
% size and content (its content_hash when the body records one, else its
% bytes). A file found nowhere is left at its recorded location.
staging = struct('made', 0, 'reused', 0, 'folder', folder);
out = files;
if ~isfolder(folder)
    mkdir(folder);
end
for i = 1:numel(files)
    if ~found(i) || isempty(shown{i})
        continue;
    end
    src = files{i};
    dst = fullfile(folder, shown{i});
    if strcmp(src, dst)
        continue;
    end
    if sameEntry(src, dst, hashes{i})
        staging.reused = staging.reused + 1;
        out{i} = dst;
        continue;
    end
    if isfile(dst) || isLink(dst)
        delete(dst);
    end
    if ~makeLink(src, dst)
        copyfile(src, dst);
    end
    staging.made = staging.made + 1;
    out{i} = dst;
end
end

function tf = sameEntry(src, dst, hash)
tf = false;
if isLink(dst)
    tf = strcmp(linkTarget(dst), src);
    return;
end
if ~isfile(dst)
    return;
end
a = dir(src);
b = dir(dst);
if isempty(a) || isempty(b) || a(1).bytes ~= b(1).bytes
    return;
end
if ~isempty(hash)
    try
        tf = strcmpi(contentHash(dst, hash), hash);
        return;
    catch
        % an algorithm this computer cannot compute: compare the bytes
    end
end
tf = sameBytes(src, dst);
end

function h = contentHash(file, hash)
% the hash of FILE in the algorithm a hex digest of HASH's length implies
switch numel(hash)
    case 32,  algo = 'MD5';
    case 40,  algo = 'SHA-1';
    case 64,  algo = 'SHA-256';
    case 128, algo = 'SHA-512';
    otherwise, error('ndi:vintage:heldEpochs:hashLength', 'Unknown hash length.');
end
h = DataHash(file, 'file', algo, 'hex');
end

function tf = sameBytes(a, b)
tf = false;
fa = fopen(a, 'r');
fb = fopen(b, 'r');
cleanup = onCleanup(@() closeBoth(fa, fb));
if fa < 0 || fb < 0
    return;
end
while true
    x = fread(fa, 2^20, '*uint8');
    y = fread(fb, 2^20, '*uint8');
    if ~isequal(x, y)
        return;
    end
    if isempty(x)
        tf = true;
        return;
    end
end
end

function closeBoth(fa, fb)
if fa >= 0; fclose(fa); end
if fb >= 0; fclose(fb); end
end

function tf = makeLink(src, dst)
tf = false;
if ispc
    return;   % a copy (a Windows link needs rights a user may not have)
end
[st, ~] = system(sprintf('ln -s %s %s', shellQuote(src), shellQuote(dst)));
tf = st == 0 && isLink(dst);
end

function tf = isLink(p)
tf = false;
if ispc
    return;
end
[st, ~] = system(sprintf('test -L %s', shellQuote(p)));
tf = st == 0;
end

function t = linkTarget(p)
[st, out] = system(sprintf('readlink %s', shellQuote(p)));
t = '';
if st == 0
    t = strtrim(out);
end
end

function q = shellQuote(s)
q = ['''' strrep(char(s), '''', '''\''''') ''''];
end

function s = safeName(s)
s = regexprep(char(s), '[^A-Za-z0-9._-]', '_');
end

function r = defaultStageRoot()
try
    r = fullfile(ndi.common.PathConstants.TempFolder, 'epoch_files');
catch
    r = fullfile(tempdir, 'nditemp', 'epoch_files');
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
