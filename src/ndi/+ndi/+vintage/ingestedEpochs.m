function [E, report] = ingestedEpochs(ndi_session_obj, docs, probemapClass, options)
%INGESTEDEPOCHS Each ingested epoch's id, files and probe map, read from either vintage.
%
%   E = ndi.vintage.ingestedEpochs(SESSION, DOCS, PROBEMAPCLASS). DOCS are
%   the documents ndi.vintage.ingestedQuery found (a cell of ndi.document);
%   PROBEMAPCLASS the navigator's epochprobemap class (already validated by
%   the caller). E is a struct array, one per document, with fields
%
%     epoch_id   the epoch's id string ('t00001')
%     files      the files ingested for it (cellstr)
%     probemap   the epoch's probe map, an object of PROBEMAPCLASS, or []
%                when none can be read
%     vintage    'v1' or 'V_eta'
%
%   v1 `epochfiles_ingested` holds all three in its block. A migrated
%   `ingestion_manifest` (did-schema #88; Jess Haley 2026-10-22 [ingested
%   epochs found]) holds only `files`:
%
%     epoch_id   is the `local_identifier` of the `epoch` entity its
%                `epoch_id` edge names (DID-matlab epochMint)
%     probemap   was DECOMPOSED by DID-matlab's resolveEpochProbemap into one
%                observation (or, for a stimulator, manipulation) per row,
%                timed by a relative_time_reference onto that epoch entity
%                (or, in the time model, did-schema #449, a time_reference
%                framed by it: the epoch's "during" time).
%                Each row is put back together from its statement:
%                  name, reference, type  the instrument_id element entity
%                                         (ndi.vintage.elementFields)
%                  subjectstring          the entity_id entity's
%                                         local_identifier
%                  devicestring           the statement's acquisition_system_id
%                                         system's name, ':', then the
%                                         conditions of the probe's wiring
%                                         relation (a directed_relation
%                                         `connected to`, RO:0002170, child
%                                         the probe, parent the system, timed
%                                         by the statement's anchor; did-schema
%                                         [probe wiring is a relation]), each
%                                         a channel type's v1 prefix -- found
%                                         BY NODE through
%                                         ndi.vintage.channelPrefix ([channel
%                                         types]) -- and its numbers. A
%                                         session migrated before that names
%                                         system and channels through an
%                                         acquisition_channels_id document;
%                                         both are read.
%                Rows are kept once each, in statement order. A manifest whose
%                statements give no row reads as probemap [].
%
%                A ROW WITH NO STATEMENT: A STIMULATOR FROM ITS WIRING.
%                Decided by Jess Haley, 2026-11-09, did-schema
%                did_v2_standing_wiring_plan.md [stimulator manipulation
%                dropped] and [probe map rows compared as a set]: the
%                body-less per-epoch Stimulator manipulation is no longer
%                written, and a stimulator's row is rebuilt from its wiring
%                relation (rig, channels) and the element (name, reference,
%                type, and its subject: ndi.vintage.elementFields'
%                subject_id, else `derived_from`; [no observes relation in
%                v2], Jess Haley, 2026-11-26). So every wiring relation (`connected to`,
%                RO:0002170) timed by an anchor onto the epoch, whose parent
%                is the manifest's own system and whose child (the probe) is
%                the instrument of none of the rows' statements, is a row
%                too, after the statements' rows (NDI finds a probe's rows
%                by name, reference, type and, where both are known,
%                subject, ndi.probe/epochprobemapmatch (VH-Lab/NDI-matlab#1322),
%                so no row's position matters): name, reference and type
%                from the element (ndi.vintage.elementFields), devicestring
%                from the system and the relation (ndi.vintage.wiredDeviceString),
%                subjectstring the local_identifier of the element's
%                subject_id (an observation's or a manipulation's entity,
%                or the subject the migration carried), else of its
%                `derived_from` parent. Data migrated while the manipulation
%                was still written reads as before: the manipulation names
%                the stimulator, so its wiring adds no second row. A
%                stimulator row with NO channels has no wiring relation
%                (DID-matlab resolveEpochProbemap mints none), so it is read
%                only from its manipulation, as before.
%
%                ONLY THE MANIFEST'S OWN SYSTEM. One epoch is one recording,
%                shared by every acquisition system that wrote files for it
%                (Decided by Jess Haley, 2026-10-26 [device clocks on one
%                epoch]: B's vhspike2 and vhvis_spike2 share "t00001"), so
%                the epoch's statements are those of all its systems. A v1
%                navigator's epoch held only its own system's rows, so a row
%                is kept only when its system's `epoch_file_pattern_id` is the
%                manifest's (a row whose system states none is kept). Without
%                this, B's vhvis_spike2 epochs read vhspike2's tet1 row too
%                (VH-Lab/NDI-matlab#785 corpus equivalence: 1,242 epochs).
%
%   Lookups (element fields, systems, subjects) are cached across DOCS, so a
%   navigator reading a session's ingested epochs reads each element once.
%
%   E = ndi.vintage.ingestedEpochs(..., 'Batch', TF). READ ONCE, JOINED IN
%   MEMORY (Jess Haley, 2026-11-06: "Yes, build the speed fix now"). With
%   Batch true (the default on a v2 database), the documents every migrated
%   epoch of DOCS needs are read before the first epoch is put together, a
%   kind at a time: the epoch entities by id; the relative_time_references
%   onto them (one search, ndi.vintage.edgeIn); the statements timed by those
%   (one search); the systems, acquisition channels, probes and subjects the
%   statements name, by id (200 to a search); and the wiring relations timed
%   by the statements' anchors (one search). Each epoch then takes its own
%   from those lists, in the order its own searches would have returned them
%   (each list is in database order, and a filter keeps the order), so E is
%   the same. The wiring relations are those timed by any anchor onto the
%   epochs (a superset of the statements' anchors: an epoch whose only rows
%   are a stimulator's has wiring and no statement), and the probes, systems
%   and subjects they name are read with the statements'. Before the batch
%   read, every epoch cost about 13 searches: Dab's
%   1,604-epoch session read its acquisition system's epoch table in 0.86 s
%   per epoch (VH-Lab/NDI-matlab#785, run 41876678241). Batch false reads
%   each epoch with its own searches, as before; the unit test
%   ndi.unittest.vintage.TestIngestedReadsBatched checks the two agree.
%   Element fields (ndi.vintage.elementFields) are still read per element,
%   once per call.
%
%   AN EPOCH ENTITY IN DOCS: A SESSION FOLDER'S EPOCH. A migrated epoch that
%   was never ingested has no manifest: ndi.vintage.folderEpochs finds its
%   `recording epoch` entity from its files and passes the entity here.
%   Its epoch_id is the entity's local_identifier, its files are {} (the
%   navigator found them in the folder), and its probe map is put back
%   together as a manifest's is, keeping the rows of the system whose epoch
%   file pattern is 'PatternId' (the navigator's id). Jess Haley,
%   2026-11-19, did-schema docs/plans/did_v2_standing_wiring_plan.md
%   [wiring read from the database only], [no new hidden epoch-id files].
%
%   AN EPOCH ENTITY'S ENTRY IS KEPT IN THE DERIVED INDEX TOO (Proposed, not
%   decided; did-schema#655 build step 1). Once `ingestion_manifest`
%   retires every ingested epoch is an epoch entity here (from
%   ndi.vintage.heldEpochs), so its probe map is indexed as a manifest's
%   is: the same entry (toIndex: epoch id and probe-map rows), recorded
%   with the same dependencies (the epoch entity, PatternId, the anchors
%   onto the epoch, the statements they time and every document those
%   name, and the wiring relations used: depsOf and probemapOf's
%   wiringDeps), in namespace 'ndi.epochs.entity', scope PROBEMAPCLASS,
%   keyed '<epoch entity id>|<PatternId>' (one epoch is shared by every rig
%   that recorded it, and each rig reads only its own rows). An entry with
%   a row left out is not kept, as for a manifest. Before this, every read
%   rebuilt every held epoch's probe map from its statements (Dab: 1,604
%   epochs, 8.2 s batched, run 52229257526).
%
%   A ROW WHOSE DEVICE STRING CANNOT BE DERIVED IS LEFT OUT, AND REPORTED.
%   A row's devicestring is derived from its acquisition system (and the
%   probe's wiring relation or acquisition_channels record). When the
%   system the statement or wiring names cannot be read (so neither its
%   name nor its channels place the probe), the devicestring would be '',
%   which ndi.epoch.epochprobemap_daqsystem rejects ("Error in devicestring
%   field") and which v1 never wrote: a v1 probe map row always names its
%   device. Such a row is not built. It is counted and reported instead:
%
%     [E, REPORT] = ndi.vintage.ingestedEpochs(...) returns REPORT, a struct
%       rows_inspected   the probe-map rows considered (statements and
%                        wiring relations of the documents' own systems
%                        whose probe was read), computed this call
%       rows_unplaced    how many of them were left out (for no
%                        devicestring, or for no type: below)
%       unplaced         a struct array: probe_id (the element entity),
%                        system_id, epoch_entity_id, source ('statement' or
%                        'wiring'), source_id (that document's id) and
%                        reason ('no devicestring', or 'no type': below)
%
%   A ROW WHOSE ELEMENT HAS NO TYPE IS TYPED BY ITS STATEMENT'S METHOD, OR
%   LEFT OUT AND REPORTED. A row's type is the element's own
%   (ndi.vintage.elementFields: its `element type` assertion, or its device
%   kind and recording mode). An element they give no type -- one with no
%   device kind (the Haley v2 import's instruments before its decision #161,
%   VH-Lab/NDI-matlab#1521), or a shared kind whose recordings have more
%   than one mode (the Haley microscope's fluorescence and brightfield
%   images) -- takes the type its row's recording statement's `method`
%   names (ndi.vintage.imagingProbeType), where the Haley import keeps it
%   (its decision #51: "the statement's `method` as the probe type") and
%   where ndi.file.navigator.bodies reads it, so both give one recording
%   the same type. A row with no type from
%   either (a wiring row has no statement) would be rejected by
%   ndi.epoch.epochprobemap_daqsystem ("Error in type field"); it is not
%   built, and is counted and reported as above, its reason 'no type'.
%
%   When any row was left out, ingestedEpochs warns once per call
%   (NDI:vintage:ingestedEpochs:rowNotPlaced) with the count of each reason
%   and the probe ids. A manifest with a row left out is not stored in the
%   derived index, so it is computed (and reported) again on every read
%   until its row can be placed. Index entries answered from the index were computed with
%   every row placed, so they add nothing to the report.
%
%   AN EPOCH WITH NO MANIFEST, READ FROM ITS BODIES. `ingestion_manifest`
%   retires ([files belong to the data they hold], Jess Haley, 2026-12-27,
%   did-schema#655), and an epoch the database holds reads its files from
%   its bodies ([an epoch's files are read from the database], 2026-12-27):
%   ndi.vintage.heldEpochs finds such an epoch's entity and passes it here
%   for its probe map, as ndi.vintage.folderEpochs does (AN EPOCH ENTITY IN
%   DOCS, above). A manifest, while migration still writes one
%   (VH-Lab/DID-matlab#741), is read here as before: both shapes are read.
%
%   See also ndi.vintage.ingestedQuery, ndi.file.navigator/selectfilegroups,
%   ndi.vintage.folderEpochs, ndi.vintage.heldEpochs.

arguments
    ndi_session_obj
    docs cell
    probemapClass (1,:) char
    options.Batch (1,1) logical = ndi.daq.reader.isv2database(ndi_session_obj)
    options.UseIndex (1,1) logical = true
    options.PatternId (1,:) char = ''
end

E = struct('epoch_id', {}, 'files', {}, 'probemap', {}, 'vintage', {});
report = struct('rows_inspected', 0, 'rows_unplaced', 0, 'unplaced', ...
    struct('probe_id', {}, 'system_id', {}, 'epoch_entity_id', {}, 'source', {}, 'source_id', {}, ...
    'reason', {}));
% statements: epoch entity id -> the statements timed onto it, read ahead
% (Batch); relations: the wiring relations read ahead, [] when not read
cache = struct('doc', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'element', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'statements', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'relations', [], ...
    'wiringGroups', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'own', containers.Map('KeyType', 'char', 'ValueType', 'logical'), ...
    'subjectString', containers.Map('KeyType', 'char', 'ValueType', 'char'), ...
    'subjectChain', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'rigAsked', containers.Map('KeyType', 'char', 'ValueType', 'logical'));
% THE DERIVED INDEX (ndi.vintage.epochIndex; Jess Haley, 2026-11-09:
% "Build the derived index"): each migrated manifest's entry (epoch id,
% files, probe-map rows) as computed below, kept with the ids it was read
% from; a manifest whose row is current is answered from it, the others are
% computed (and their rows stored). 'UseIndex', false computes every entry.
useIndex = options.Batch && options.UseIndex && ndi.vintage.epochIndex('available', ndi_session_obj);
indexed = containers.Map('KeyType', 'char', 'ValueType', 'any');
indexedEntity = containers.Map('KeyType', 'char', 'ValueType', 'any');
toCompute = docs;
% which documents are epoch entities, judged once per document (it was
% judged twice, here and in the loop below: 3,158 isEpochEntity calls for
% Dab's 1,579 held epochs, NDI-matlab run 52721624692)
isEntity = false(1, numel(docs));
for k = 1:numel(docs)
    isEntity(k) = isEpochEntity(docs{k}.document_properties);
end
if useIndex
    mids = manifestIds(docs);
    indexed = currentEntries(ndi.vintage.epochIndex('get', ndi_session_obj, 'ndi.epochs.navigator', ...
        probemapClass, mids(~cellfun(@isempty, mids))));
    % the epoch entities' entries (AN EPOCH ENTITY'S ENTRY IS KEPT, above)
    eks = entityKeys(docs, isEntity, options.PatternId);
    indexedEntity = currentEntries(ndi.vintage.epochIndex('get', ndi_session_obj, ENTITY_NAMESPACE, ...
        probemapClass, eks(~cellfun(@isempty, eks))));
    toCompute = docs(~(ismember(mids, indexed.keys) | ismember(eks, indexedEntity.keys)));
end
newKeys = {}; newValues = {}; newDeps = {};
newEKeys = {}; newEValues = {}; newEDeps = {};
if options.Batch
    % the instruments' fields are read for all of them at once and kept for
    % this call (ndi.vintage.prefetchElementFields)
    scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
    cache = readAhead(ndi_session_obj, toCompute, cache);
end
for k = 1:numel(docs)
    p = docs{k}.document_properties;
    if isfield(p, 'epochfiles_ingested')
        blk = p.epochfiles_ingested;
        pm = [];
        if isfield(blk, 'epochprobemap') && ~isempty(blk.epochprobemap)
            pm = feval(probemapClass, blk.epochprobemap);
        end
        E(end+1) = struct('epoch_id', char(blk.epoch_id), 'files', {asCellstr(blk.files)}, ...
            'probemap', {pm}, 'vintage', 'v1'); %#ok<AGROW>
        continue;
    end
    if isEntity(k)
        % a session folder's epoch, or one the database holds (AN EPOCH
        % ENTITY IN DOCS, above)
        epochDocId = did2.document.idOf(p);
        ek = entityKey(epochDocId, options.PatternId);
        if useIndex && isKey(indexedEntity, ek)
            E(end+1) = fromIndex(indexedEntity(ek), {}, probemapClass); %#ok<AGROW>
            continue;
        end
        [pm, cache, rowsUsed, wiringDeps, rep1] = probemapOf(ndi_session_obj, epochDocId, probemapClass, ...
            cache, options.PatternId);
        report = addReport(report, rep1);
        lid = localIdentifier(p);
        E(end+1) = struct('epoch_id', lid, 'files', {{}}, ...
            'probemap', {pm}, 'vintage', 'V_eta'); %#ok<AGROW>
        if useIndex && isempty(rep1.unplaced)
            % (AN EPOCH ENTITY'S ENTRY IS KEPT: the manifest's entry and
            % dependencies, with no manifest among them)
            newEKeys{end+1} = ek; %#ok<AGROW>
            newEValues{end+1} = toIndex(lid, pm, rowsUsed); %#ok<AGROW>
            newEDeps{end+1} = unique([depsOf(cache, '', epochDocId, options.PatternId), wiringDeps]); %#ok<AGROW>
        end
        continue;
    end
    if ~ndi.v2.hasBlock(p, 'ingestion_manifest')
        continue;
    end
    % the file list, under `file_paths` (its leading 'epochid://' entry
    % restored from the epoch id) or `files` (ndi.vintage.manifestFiles;
    % [manifest file list is file_paths], Jess Haley, 2026-12-01)
    mid = did2.document.idOf(p);
    if isKey(indexed, mid)
        files = ndi.vintage.manifestFiles(p, char(indexed(mid).epoch_id));
        E(end+1) = fromIndex(indexed(mid), files, probemapClass); %#ok<AGROW>
        continue;
    end
    epochDocId = docs{k}.dependency_value('epoch_id', 'ErrorIfNotFound', 0);
    [epochDoc, cache] = docById(ndi_session_obj, epochDocId, cache);
    epochId = '';
    if ~isempty(epochDoc)
        epochId = localIdentifier(epochDoc.document_properties);
    end
    patternId = docs{k}.dependency_value('filenavigator_id', 'ErrorIfNotFound', 0);
    if isempty(patternId)
        % once rigs are stated the manifest names its rig's device
        % (`acquisition_system_id`; [clock alignment edge names] (2), Jess
        % Haley, 2026-12-11): the device is the system whose rows are its own
        patternId = docs{k}.dependency_value('acquisition_system_id', 'ErrorIfNotFound', 0);
    end
    [pm, cache, rowsUsed, wiringDeps, rep1] = probemapOf(ndi_session_obj, epochDocId, probemapClass, ...
        cache, patternId);
    report = addReport(report, rep1);
    files = ndi.vintage.manifestFiles(p, epochId);
    E(end+1) = struct('epoch_id', epochId, 'files', {files}, 'probemap', {pm}, ...
        'vintage', 'V_eta'); %#ok<AGROW>
    if useIndex && isempty(rep1.unplaced)
        % (a manifest with a row left out is not indexed: it is computed,
        % and reported, again until its system can be read)
        newKeys{end+1} = mid; %#ok<AGROW>
        newValues{end+1} = toIndex(epochId, pm, rowsUsed); %#ok<AGROW>
        newDeps{end+1} = unique([depsOf(cache, mid, epochDocId, patternId), wiringDeps]); %#ok<AGROW>
    end
end
if useIndex && ~isempty(newKeys)
    ndi.vintage.epochIndex('put', ndi_session_obj, 'ndi.epochs.navigator', probemapClass, ...
        newKeys, newValues, newDeps);
end
if useIndex && ~isempty(newEKeys)
    ndi.vintage.epochIndex('put', ndi_session_obj, ENTITY_NAMESPACE, probemapClass, ...
        newEKeys, newEValues, newEDeps);
end
if report.rows_unplaced > 0
    reasons = {report.unplaced.reason};
    noDevice = report.unplaced(strcmp(reasons, 'no devicestring'));
    noType = report.unplaced(strcmp(reasons, 'no type'));
    probes = unique({report.unplaced.probe_id}, 'stable');
    warning('NDI:vintage:ingestedEpochs:rowNotPlaced', ...
        ['%d of %d probe-map row(s) inspected were left out: %d with no devicestring ' ...
        '(the acquisition system the row names could not be read, so no wiring ' ...
        'relation or channel record places the probe), %d with no type (the element ' ...
        'states none, and no recording statement''s method names one). v1 never wrote ' ...
        'such a row. Probe id(s) (%d): %s'], report.rows_unplaced, report.rows_inspected, ...
        numel(noDevice), numel(noType), numel(probes), strjoin(probes, ', '));
end
end

function report = addReport(report, r)
% the call's report, with one epoch's rows added
report.rows_inspected = report.rows_inspected + r.rows_inspected;
report.rows_unplaced = report.rows_unplaced + numel(r.unplaced);
report.unplaced = [report.unplaced, r.unplaced];
end

function r = noteUnplaced(r, probeId, sysId, epochDocId, source, sourceId, reason)
% one row left out, REASON 'no devicestring' or 'no type' (A ROW WHOSE DEVICE
% STRING CANNOT BE DERIVED and A ROW WHOSE ELEMENT HAS NO TYPE, in the header)
r.unplaced(end+1) = struct('probe_id', char(probeId), 'system_id', char(sysId), ...
    'epoch_entity_id', char(epochDocId), 'source', source, 'source_id', char(sourceId), ...
    'reason', char(reason));
end

function ids = manifestIds(docs)
% each document's id when it is a migrated ingestion_manifest, else ''
ids = repmat({''}, 1, numel(docs));
for k = 1:numel(docs)
    p = docs{k}.document_properties;
    if ndi.v2.hasBlock(p, 'ingestion_manifest') && ~isfield(p, 'epochfiles_ingested')
        ids{k} = did2.document.idOf(p);
    end
end
end

function ns = ENTITY_NAMESPACE()
% the derived-row namespace of the epoch entities' entries (AN EPOCH
% ENTITY'S ENTRY IS KEPT, in the header); ndi.vintage.epochIndex 'clear'
% and ndi.vintage.epochIndexBuild drop it with the others
ns = 'ndi.epochs.entity';
end

function key = entityKey(epochDocId, patternId)
% an epoch entity's entry key: the entity and the rig whose rows it holds
key = [char(epochDocId) '|' char(patternId)];
end

function keys = entityKeys(docs, isEntity, patternId)
% each document's entry key when it is an epoch entity (ISENTITY), else ''
keys = repmat({''}, 1, numel(docs));
for k = 1:numel(docs)
    if isEntity(k)
        keys{k} = entityKey(did2.document.idOf(docs{k}.document_properties), patternId);
    end
end
end

function m = currentEntries(m)
% the entries of M of this ENTRY_VERSION; an entry written before [v1 reads
% walk part_of to the organism] (no `iv`, or another) is computed again
ik = m.keys;
for k = 1:numel(ik)
    v = m(ik{k});
    if ~isfield(v, 'iv') || ~isequal(double(v.iv), ENTRY_VERSION)
        remove(m, ik{k});
    end
end
end

function v = toIndex(epochId, pm, rows)
% a manifest's index entry: its epoch id and the probe-map rows, as
% probemapOf made them (the files are the manifest's own, read each time)
v = struct('epoch_id', epochId, 'has_pm', ~isempty(pm), ...
    'n', {rows.n}, 'r', rows.r, 't', {rows.t}, 'd', {rows.d}, 's', {rows.s}, ...
    'iv', ENTRY_VERSION);
end

function v = ENTRY_VERSION()
% the version of an `ndi.epochs.navigator` entry: 2 since a row's subject
% string is its subject's organism ([v1 reads walk part_of to the organism],
% Jess Haley, 2026-11-30); entries before had none
v = 2;
end

function e = fromIndex(v, files, probemapClass)
% the E element an index entry stands for: the probe map made by the same
% constructor calls, in the same order, as probemapOf made it
pm = [];
if v.has_pm
    n = asCellstr(v.n); t = asCellstr(v.t); d = asCellstr(v.d); s = asCellstr(v.s);
    r = double(v.r);
    for i = 1:numel(n)
        row = feval(probemapClass, n{i}, r(i), t{i}, d{i}, s{i});
        if isempty(pm); pm = row; else; pm(end+1) = row; end %#ok<AGROW>
    end
end
e = struct('epoch_id', char(v.epoch_id), 'files', {files}, 'probemap', {pm}, 'vintage', 'V_eta');
end

function ids = depsOf(cache, mid, epochDocId, patternId)
% the ids a manifest's entry was read from: the manifest, its epoch entity
% and pattern, the anchors onto the epoch, the statements they time and
% every document those name (rig, probe, subject, the acquisition
% channels' system), and the wiring relations used. A document added or
% removed that points at one of these drops the entry (assertions about a
% probe, a new statement or wiring timed by an anchor, a new body).
ids = {mid, char(epochDocId), char(patternId)};
if isfield(cache, 'anchorsOf') && isKey(cache.anchorsOf, epochDocId)
    ids = [ids, cache.anchorsOf(epochDocId)];
end
if isfield(cache, 'stIdx') && isKey(cache.stIdx, epochDocId)
    idx = cache.stIdx(epochDocId);
    st = cache.allStatements(idx);
    ids = [ids, cellfun(@(d) char(d.id()), st, 'UniformOutput', false)];
    for f = {'ac', 'sys', 'el', 'entity', 'subject'}
        ids = [ids, cache.ed.(f{1})(idx)]; %#ok<AGROW>
    end
    % the entities and `part_of` relations a row's subject was walked through
    % ([v1 reads walk part_of to the organism])
    for f = {'entity', 'subject'}
        for e = cache.ed.(f{1})(idx)
            if ~isempty(e{1}) && isKey(cache.subjectChain, e{1})
                ids = [ids, reshape(cache.subjectChain(e{1}), 1, [])]; %#ok<AGROW>
            end
        end
    end
    ids = [ids, cache.ed.anchors{idx}];
    for a = cache.ed.ac(idx)
        if ~isempty(a{1}) && isKey(cache.doc, a{1}) && ~isempty(cache.doc(a{1}))
            ids{end+1} = char(cache.doc(a{1}).dependency_value('acquisition_system_id', ...
                'ErrorIfNotFound', 0)); %#ok<AGROW>
        end
    end
    first = cache.first(idx);
    for w = first(isfinite(first))
        ids{end+1} = char(cache.relations.docs{w}.id()); %#ok<AGROW>
    end
end
ids = unique(ids(~cellfun(@isempty, ids)));
end

% ===================== the probe map, put back together ===================

function [pm, cache, rows, wiringDeps, rep] = probemapOf(S, epochDocId, probemapClass, cache, patternId)
pm = [];
% the rows inspected and those left out for no devicestring or no type (the
% header's A ROW WHOSE DEVICE STRING CANNOT BE DERIVED, A ROW WHOSE ELEMENT
% HAS NO TYPE)
rep = struct('rows_inspected', 0, 'unplaced', ...
    struct('probe_id', {}, 'system_id', {}, 'epoch_entity_id', {}, 'source', {}, 'source_id', {}, ...
    'reason', {}));
rows = struct('n', {{}}, 'r', [], 't', {{}}, 'd', {{}}, 's', {{}});   % the rows made, for the index
wiringDeps = {};   % the ids the rows from wiring alone were read from (the index's deps)
if isempty(epochDocId)
    return;
end
first = [];
anchors = [];   % the anchors onto the epoch, when searched here
if isfield(cache, 'stIdx') && isKey(cache.stIdx, epochDocId)
    % read ahead (readAhead): this epoch's statements are positions in the
    % call's one list, whose edges and first wiring relations were read in
    % one pass over all of them
    idx = cache.stIdx(epochDocId);
    statements = cache.allStatements(idx);
    ed = subsetEdges(cache.ed, idx);
    first = cache.first(idx);
elseif isKey(cache.statements, epochDocId)
    statements = cache.statements(epochDocId);   % read ahead (readAhead)
else
    anchors = S.database_search(anchorQuery(epochDocId));
    if isempty(anchors)
        return;
    end
    statements = S.database_search(statementQuery(cellfun(@(a) a.id(), anchors, ...
        'UniformOutput', false)));
end
seen = {};
named = {};   % the instruments of this system's statements (A ROW WITH NO STATEMENT)
% every statement's edges, read once from its depends_on list (what
% dependency_value answers: the first entry of each name, case-insensitive)
if isempty(first)
    ed = statementEdges(statements);
    % THE TIME MODEL (DID-matlab #484): the epoch's group times are anchors
    % onto it too (a wiring recorded once for several epochs; none today)
    gt = ndi.vintage.groupAnchors(S, {epochDocId});   % group times and groups
    if gt.Count > 0
        for i = 1:numel(ed.anchors)
            ed.anchors{i} = unique([reshape(ed.anchors{i}, 1, []), gt.keys], 'stable');
        end
    end
end
for i = 1:numel(statements)
    acId = ed.ac{i};
    sysId = ed.sys{i};
    elId = ed.el{i};
    if (isempty(acId) && isempty(sysId)) || isempty(elId)
        continue;   % not a probe-map row: no rig or no probe
    end
    ownKey = [char(sysId) char(0) char(acId) char(0) char(patternId)];
    if isKey(cache.own, ownKey)
        own = cache.own(ownKey);
    else
        [own, cache] = isOwnSystem(S, sysId, acId, patternId, cache);
        cache.own(ownKey) = own;
    end
    if ~own
        continue;   % another acquisition system's row of this recording
    end
    named{end+1} = elId; %#ok<AGROW>
    [el, cache] = elementOf(S, elId, cache);
    if isempty(el)
        continue;
    end
    sId = ed.entity{i};
    if isempty(sId), sId = ed.subject{i}; end
    [subjectString, cache] = subjectStringOf(S, sId, cache);
    if ~isempty(acId)
        [devicestring, cache] = deviceString(S, acId, cache);
    else
        if isempty(first)
            [devicestring, cache] = ndi.vintage.wiredDeviceString(S, statements{i}, sysId, elId, ...
                cache, ed.anchors{i});
        else
            [devicestring, cache] = ndi.vintage.wiredDeviceString(S, statements{i}, sysId, elId, ...
                cache, ed.anchors{i}, first(i));
        end
    end
    rep.rows_inspected = rep.rows_inspected + 1;
    if isempty(strtrim(char(devicestring)))
        % no system read, so nothing places the probe: v1 never had this
        % row, and ndi.epoch.epochprobemap_daqsystem rejects it
        rowSys = sysId;
        if isempty(rowSys), rowSys = acId; end
        rep = noteUnplaced(rep, elId, rowSys, epochDocId, 'statement', ...
            char(statements{i}.id()), 'no devicestring');
        continue;
    end
    % the row's type: the element's own (ndi.vintage.elementFields), else
    % the one the statement's method names (A ROW WHOSE ELEMENT HAS NO TYPE)
    rowType = el.type;
    if isempty(strtrim(rowType))
        [rowType, cache] = methodProbeType(S, statements{i}, cache);
    end
    if isempty(strtrim(rowType))
        rowSys = sysId;
        if isempty(rowSys), rowSys = acId; end
        rep = noteUnplaced(rep, elId, rowSys, epochDocId, 'statement', ...
            char(statements{i}.id()), 'no type');
        continue;
    end
    key = strjoin({el.name, num2str(el.reference), rowType, devicestring, subjectString}, char(0));
    if any(strcmp(seen, key))
        continue;
    end
    seen{end+1} = key; %#ok<AGROW>
    row = feval(probemapClass, el.name, el.reference, rowType, devicestring, subjectString);
    rows.n{end+1} = el.name; rows.r(end+1) = double(el.reference); rows.t{end+1} = rowType;
    rows.d{end+1} = devicestring; rows.s{end+1} = subjectString;
    if isempty(pm)
        pm = row;
    else
        pm(end+1) = row; %#ok<AGROW>
    end
end
% A ROW WITH NO STATEMENT (see the header): the epoch's wiring relations
% whose probe none of this system's statements names
[wirings, cache] = epochWirings(S, epochDocId, cache, anchors);
for w = 1:numel(wirings)
    rel = wirings{w};
    if ~isWiringRelation(rel)
        continue;
    end
    elId = firstTarget(rel, 'child_id');
    % the parent: the rig's device entity, which is the system the row is
    % read through
    sysId = firstTarget(rel, 'parent_id');
    if isempty(elId) || isempty(sysId) || any(strcmp(named, elId))
        continue;
    end
    % the index's deps are recorded before any skip: a row left out because
    % its probe (or its system) is missing must be dropped when that
    % document comes back, and a document re-added drops only the entries
    % that record it or a document it points at (did2 sqlitedb
    % derivedInvalidate). Recorded only once the row was built, an entry
    % read while the probe was removed kept answering without its row after
    % the probe was re-added (Dab, once DID-matlab #466 stopped writing the
    % Stimulator manipulation that named the probe in every epoch).
    wiringDeps = [wiringDeps, {char(rel.id()), elId, sysId}]; %#ok<AGROW>
    ownKey = [char(sysId) char(0) char(0) char(patternId)];
    if isKey(cache.own, ownKey)
        own = cache.own(ownKey);
    else
        [own, cache] = isOwnSystem(S, sysId, '', patternId, cache);
        cache.own(ownKey) = own;
    end
    if ~own
        continue;   % another acquisition system's wiring of this recording
    end
    [el, cache] = elementOf(S, elId, cache);
    if isempty(el)
        continue;
    end
    [subjectString, cache] = subjectStringOf(S, el.subject_id, cache);
    [devicestring, cache] = ndi.vintage.wiredDeviceString(S, [], sysId, elId, cache, ...
        ndi.vintage.relationTimes(rel));
    wiringDeps = [wiringDeps, {el.subject_id}]; %#ok<AGROW>
    if ~isempty(el.subject_id) && isKey(cache.subjectChain, el.subject_id)
        wiringDeps = [wiringDeps, reshape(cache.subjectChain(el.subject_id), 1, [])]; %#ok<AGROW>
    end
    rep.rows_inspected = rep.rows_inspected + 1;
    if isempty(strtrim(char(devicestring)))
        % the wiring's system could not be read: no devicestring (as above)
        rep = noteUnplaced(rep, elId, sysId, epochDocId, 'wiring', char(rel.id()), ...
            'no devicestring');
        continue;
    end
    if isempty(strtrim(el.type))
        % no statement names a method for this row: nothing gives it a type
        % (A ROW WHOSE ELEMENT HAS NO TYPE)
        rep = noteUnplaced(rep, elId, sysId, epochDocId, 'wiring', char(rel.id()), 'no type');
        continue;
    end
    key = strjoin({el.name, num2str(el.reference), el.type, devicestring, subjectString}, char(0));
    if any(strcmp(seen, key))
        continue;
    end
    seen{end+1} = key; %#ok<AGROW>
    named{end+1} = elId; %#ok<AGROW>
    row = feval(probemapClass, el.name, el.reference, el.type, devicestring, subjectString);
    rows.n{end+1} = el.name; rows.r(end+1) = double(el.reference); rows.t{end+1} = el.type;
    rows.d{end+1} = devicestring; rows.s{end+1} = subjectString;
    if isempty(pm)
        pm = row;
    else
        pm(end+1) = row; %#ok<AGROW>
    end
end
wiringDeps = wiringDeps(~cellfun(@isempty, wiringDeps));
end

function [rels, cache] = epochWirings(S, epochDocId, cache, anchors)
% The directed relations timed by any anchor onto the epoch, in database
% order: from the read ahead (readAhead, cache.wiringOf), else searched.
% ANCHORS are the anchors onto the epoch when the caller searched them ([]
% when it did not).
rels = {};
if isfield(cache, 'wiringOf')
    if isKey(cache.wiringOf, epochDocId)
        rels = cache.relations.docs(cache.wiringOf(epochDocId));
    end
    return;
end
if isempty(anchors)
    anchors = S.database_search(anchorQuery(epochDocId));
end
times = cellfun(@(a) char(a.id()), anchors, 'UniformOutput', false);
% THE TIME MODEL (DID-matlab #484): and the times framed by the epoch's groups
times = [reshape(times, 1, []), ndi.vintage.groupAnchors(S, {epochDocId}).keys];
if isempty(times)
    return;
end
rels = S.database_search(ndi.query('', 'isa', 'directed_relation', '') & ...
    ndi.vintage.timedByAny(times));   % stored apart or inline (relationTimes)
end

function tf = isWiringRelation(d)
% a directed_relation `connected to` (RO:0002170), as
% ndi.vintage.wiringIndex and ndi.vintage.wiredDeviceString read it
tf = false;
p = d.document_properties;
dr = ndi.v2.blockStruct(p, 'directed_relation');   % either layout
if isempty(dr); return; end
tf = isfield(dr, 'relation') && isstruct(dr.relation) && isfield(dr.relation, 'node') ...
    && strcmpi(char(dr.relation.node), 'RO:0002170');
end

function id = firstTarget(d, name)
% the first target of D's edges named NAME ('' when none)
t = ndi.vintage.edgeTargets(d, name);
id = '';
if ~isempty(t)
    id = char(t{1});
end
end

function e = subsetEdges(ed, idx)
% statementEdges' answer for the statements at positions IDX
e = struct();
for f = fieldnames(ed)'
    e.(f{1}) = ed.(f{1})(idx);
end
end

function ed = statementEdges(statements)
% Each statement's probe-map edges, as dependency_value('...',
% 'ErrorIfNotFound', 0) reads them (the first entry of the name, compared
% case-insensitively; its value or document_id), from one pass over each
% depends_on list rather than five method calls per statement.
names = {'acquisition_channels_id', 'acquisition_system_id', 'instrument_id', ...
    'entity_id', 'subject_id'};
fields = {'ac', 'sys', 'el', 'entity', 'subject'};
n = numel(statements);
ed = struct();
for f = 1:numel(fields)
    ed.(fields{f}) = repmat({''}, 1, n);
end
% and its anchors, as ndi.v2.edgeIds(..., 'time_reference_id') reads them:
% every non-empty time_reference_id or time_reference_id_<digits> target
ed.anchors = repmat({{}}, 1, n);
for i = 1:n
    p = statements{i}.document_properties;
    if ~isfield(p, 'depends_on') || isempty(p.depends_on)
        continue;
    end
    dep = p.depends_on;
    ed.anchors{i} = ndi.v2.edgeIds(p, 'time_reference_id');
    have = lower({dep.name});
    for f = 1:numel(names)
        m = find(strcmp(have, names{f}), 1);
        if ~isempty(m)
            v = did.document.i_readDependencyTarget(dep(m));
            if ~isempty(v)
                ed.(fields{f}){i} = char(v);
            end
        end
    end
end
end

function [s, cache] = subjectStringOf(S, sId, cache)
% the local identifier of the statement's subject's organism (cached per id).
% Decided by Jess Haley, 2026-11-30 [v1 reads walk part_of to the organism]
% (did-schema docs/plans/did_v2_go_forward_class_audit.md): a v1 probe map
% row named the animal; a migrated statement may be about a region part of
% it (Dab's located statements: 1,579 probe maps read the part's identifier,
% Dab run 45846030908), so the subject is walked up `part_of` to the first
% organism (ndi.vintage.organismOf; unchanged when it is one, or has no
% `part_of`).
s = '';
if isempty(sId)
    return;
end
if isKey(cache.subjectString, sId)
    s = cache.subjectString(sId);
    return;
end
[org, chain] = ndi.vintage.organismOf(S, {sId});
cache.subjectChain(sId) = chain(sId);
[sDoc, cache] = docById(S, org(sId), cache);
if ~isempty(sDoc)
    s = localIdentifier(sDoc.document_properties);
end
cache.subjectString(sId) = s;
end

function [tf, cache] = isOwnSystem(S, sysId, acId, patternId, cache)
% Is the row's acquisition system the one whose file navigator (a v1
% daqsystem's) or device (a stated rig's) is PATTERNID? True when either is
% not stated. (No configuration names an epoch file pattern: [configuration
% shape removed], 2026-12-15.)
% The system is read first, whatever PATTERNID (systemDoc), so the
% row's devicestring (deviceString, ndi.vintage.wiredDeviceString) finds it
% in the cache.
tf = true;
if isempty(sysId) && ~isempty(acId)
    [ac, cache] = docById(S, acId, cache);
    if ~isempty(ac)
        sysId = ac.dependency_value('acquisition_system_id', 'ErrorIfNotFound', 0);
    end
end
[sys, cache] = systemDoc(S, sysId, cache);
if isempty(patternId) || isempty(sys)
    return;
end
p = sys.dependency_value('filenavigator_id', 'ErrorIfNotFound', 0);
if isempty(p) && ~ndi.v2.hasBlock(sys.document_properties, 'daqsystem')
    % a stated rig: the wiring's parent is the rig's device, which the
    % manifest names by `acquisition_system_id` (PATTERNID then); a row is
    % its own when it is wired to that device ([DAQ setup is statements
    % about the rig], [clock alignment edge names] (2))
    tf = strcmp(char(sysId), char(patternId));
    return;
end
tf = isempty(p) || strcmp(p, patternId);
end

function [s, cache] = deviceString(S, acId, cache)
% 'vhspike2:ai11-14;di1' from an acquisition_channels document (a session
% migrated before [probe wiring is a relation])
s = '';
[ac, cache] = docById(S, acId, cache);
if isempty(ac)
    return;
end
sysName = '';
sysId = ac.dependency_value('acquisition_system_id', 'ErrorIfNotFound', 0);
[sys, cache] = docById(S, sysId, cache);
if ~isempty(sys)
    sysName = char(ndi.vintage.objectName(sys));
end
groups = {};
p = ac.document_properties;
if isfield(p, 'acquisition_channels') && isfield(p.acquisition_channels, 'channels')
    ch = p.acquisition_channels.channels;
    if isstruct(ch), ch = num2cell(ch); end
    for g = 1:numel(ch)
        c = ch{g};
        if ~isstruct(c) || ~isfield(c, 'type'), continue; end
        nums = [];
        if isfield(c, 'numbers'), nums = double(c.numbers(:)'); end
        groups{end+1} = [char(ndi.vintage.channelPrefix(c.type)) ranges(nums)]; %#ok<AGROW>
    end
end
s = sysName;
if ~isempty(groups)
    s = [sysName ':' strjoin(groups, ';')];
end
end

function t = ranges(n)
% [11 12 13 14 20] -> '11-14,20' (ndi.daq.daqsystemstring's own spelling)
t = '';
if isempty(n), return; end
n = n(:)';
parts = {};
i = 1;
while i <= numel(n)
    j = i;
    while j < numel(n) && n(j+1) == n(j) + 1
        j = j + 1;
    end
    if j > i
        parts{end+1} = sprintf('%d-%d', n(i), n(j)); %#ok<AGROW>
    else
        parts{end+1} = sprintf('%d', n(i)); %#ok<AGROW>
    end
    i = j + 1;
end
t = strjoin(parts, ',');
end

function [t, cache] = methodProbeType(S, st, cache)
% The NDI probe type the recording statement ST's method names
% (ndi.vintage.imagingProbeType of `interaction.method.term.node`), or ''
% (A ROW WHOSE ELEMENT HAS NO TYPE). A light statement (ndi.vintage.epochReads
% holds only its edges) is read whole, once per statement per call.
t = '';
id = char(st.id());
if ~isfield(cache, 'methodType')
    cache.methodType = containers.Map('KeyType', 'char', 'ValueType', 'char');
end
if isKey(cache.methodType, id)
    t = cache.methodType(id);
    return;
end
node = methodNode(st.document_properties);
if isempty(node)
    whole = S.database_search(ndi.v2.idQuery('exact_string', id, ''));
    if isscalar(whole)
        node = methodNode(whole{1}.document_properties);
    end
end
if ~isempty(node)
    t = ndi.vintage.imagingProbeType(node);
end
cache.methodType(id) = char(t);
end

function node = methodNode(p)
% the node of a statement's `interaction.method.term` (did-schema #88), or ''
node = '';
m = ndi.v2.blockOf(p, 'interaction', 'method', []);
if ~isstruct(m) || isempty(m) || ~isfield(m, 'term')
    return;
end
term = m(1).term;
if isstruct(term) && ~isempty(term) && isfield(term, 'node') && ~isempty(term(1).node)
    node = char(term(1).node);
end
end

function [el, cache] = elementOf(S, id, cache)
% name, reference and type of the element entity ID (cached), and its
% subject: elementFields' subject_id (no `observes` relation, [no observes
% relation in v2]), else the one it is `derived_from` (A ROW WITH NO STATEMENT; DID-matlab's round trip
% reads the same, +roundtrip/private/manifestProbemap elementSubjectId)
el = [];
if isKey(cache.element, id)
    el = cache.element(id);
    return;
end
[d, cache] = docById(S, id, cache);
if ~isempty(d)
    f = ndi.vintage.elementFields(d, S);
    if ~isempty(f.name)
        subjectId = char(f.subject_id);
        if isempty(subjectId)
            subjectId = char(f.underlying_element_id);
        end
        el = struct('name', char(f.name), 'reference', f.reference, 'type', char(f.type), ...
            'subject_id', subjectId);
        if isempty(el.reference), el.reference = 0; end
    end
end
cache.element(id) = el;
end

function [d, cache] = systemDoc(S, id, cache)
% The rig system ID, read by id (docById) and kept in cache.doc. An id not
% found is asked once per call (rigsAsked). No configuration document is
% looked for among the session's rigs: the configuration shape is gone
% (did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15
% [configuration shape removed]).
[d, cache] = docById(S, id, cache);
if ~isempty(d) || isempty(id) || isKey(cache.rigAsked, id)
    return;
end
cache = rigsAsked(cache, {id});
d = cache.doc(id);
end

function cache = rigsAsked(cache, ids)
% Each of IDS not yet found (cache.doc holds [] or nothing) is filed as []
% in cache.doc, so it is not searched for again; every id is marked asked
% (cache.rigAsked).
ids = unique(reshape(cellstr(ids), 1, []), 'stable');
ids = ids(~cellfun(@isempty, ids));
if isempty(ids)
    return;
end
ids = ids(~isKey(cache.rigAsked, ids));
for k = 1:numel(ids)
    cache.rigAsked(ids{k}) = true;
    if ~isKey(cache.doc, ids{k}) || isempty(cache.doc(ids{k}))
        cache.doc(ids{k}) = [];
    end
end
end

function [d, cache] = docById(S, id, cache)
d = [];
if isempty(id)
    return;
end
if isKey(cache.doc, id)
    d = cache.doc(id);
    return;
end
r = S.database_search(ndi.v2.idQuery('exact_string', id, ''));
if isempty(r) && ndi.v2.sessionIsStated() && ismethod(S, 'database_search_with_dataset')
    % where membership is stated a document this session's own documents
    % name by id (a stimulator's device, named only by its wiring; a
    % configuration found through the session's rig) may be in no session:
    % it is read by its id over the session's whole database
    r = S.database_search_with_dataset(ndi.v2.idQuery('exact_string', id, ''));
end
if ~isempty(r)
    d = r{1};
end
cache.doc(id) = d;
end

% ===================== the per-epoch searches, and read ahead ===============

function q = anchorQuery(epochDocIds)
% the time references onto the epoch entity (or any of a list): today's
% relative_time_references (referent_id) and the time model's
% time_references framed by it (frame_id; did-schema #449)
q = ndi.vintage.anchorQuery(epochDocIds);
end

function q = statementQuery(anchorIds, asList)
% the statements timed by any of the anchors
if nargin > 1 && asList
    q = ndi.v2.isaQuery('statement') & ndi.vintage.edgeIn('time_reference_id', anchorIds);
else
    q = ndi.v2.isaQuery('statement') & ndi.v2.anyOf(cellfun(@(a) ...
        ndi.query('', 'depends_on', 'time_reference_id', a), anchorIds, 'UniformOutput', false));
end
end

function cache = readAhead(S, docs, cache)
% Every document the migrated epochs of DOCS need, a kind at a time; each
% epoch's statements filed under its entity id (see 'Batch' above).
epochDocIds = {};
for k = 1:numel(docs)
    p = docs{k}.document_properties;
    if isEpochEntity(p)
        epochDocIds{end+1} = did2.document.idOf(p); %#ok<AGROW>
        continue;
    end
    if isfield(p, 'epochfiles_ingested') || ~ndi.v2.hasBlock(p, 'ingestion_manifest')
        continue;
    end
    epochDocIds{end+1} = docs{k}.dependency_value('epoch_id', 'ErrorIfNotFound', 0); %#ok<AGROW>
end
epochDocIds = unique(epochDocIds(~cellfun(@isempty, epochDocIds)), 'stable');
if isempty(epochDocIds)
    return;
end
% the epoch entities are read only for their local identifier (localIdentifier)
cache = remember(cache, ndi.vintage.docsById(S, epochDocIds, ...
    'LightPaths', {'entity.local_identifier'}, 'RawBlocks', {'base', 'entity'}));
% the anchors onto each epoch, then the statements each anchor times. Each
% epoch's statements are kept by their position in the one answer, so they
% stay in the order its own search would have returned them.
% read once per epoch-table build, shared with ndi.vintage.ingestedArchives
% (ndi.vintage.epochReads); the statements as light documents (edges only)
% The anchors are asked for onto every entity with the local identifier of
% one of these epochs: the set ndi.vintage.ingestedArchives asks for next in
% ndi.daq.system/buildepochtable, so the two share one read
% (ndi.vintage.epochReads; two reads of each kind in run 42346955349). Only
% the anchors onto EPOCHDOCIDS are used below.
readIds = epochDocIds;
lids = {};
for e = 1:numel(epochDocIds)
    if isKey(cache.doc, epochDocIds{e}) && ~isempty(cache.doc(epochDocIds{e}))
        lids{end+1} = localIdentifier(cache.doc(epochDocIds{e}).document_properties); %#ok<AGROW>
    end
end
same = ndi.vintage.entitiesByLocalId(S, lids(~cellfun(@isempty, lids)));
if iscell(same)
    readIds = unique([epochDocIds, cellfun(@(d) char(d.id()), reshape(same, 1, []), ...
        'UniformOutput', false)], 'stable');
end
anchors = ndi.vintage.epochReads('anchors', S, readIds);
epochsOfAnchor = containers.Map('KeyType', 'char', 'ValueType', 'any');
cache.anchorsOf = containers.Map('KeyType', 'char', 'ValueType', 'any');   % epoch -> its anchors' ids (the index's deps)
for a = 1:numel(anchors)
    onto = ndi.vintage.anchorTargets(anchors{a});   % referent_id, or frame_id (the time model)
    mine = onto(ismember(onto, epochDocIds));
    epochsOfAnchor(char(anchors{a}.id())) = mine;
    for e = mine
        if isKey(cache.anchorsOf, e{1})
            cache.anchorsOf(e{1}) = [cache.anchorsOf(e{1}), {char(anchors{a}.id())}];
        else
            cache.anchorsOf(e{1}) = {char(anchors{a}.id())};
        end
    end
end
statements = {};
if epochsOfAnchor.Count > 0
    statements = ndi.vintage.epochReads('statements', S, epochsOfAnchor.keys);
end
rowsOf = containers.Map(epochDocIds, repmat({[]}, 1, numel(epochDocIds)));
for i = 1:numel(statements)
    for t = ndi.vintage.edgeTargets(statements{i}, 'time_reference_id')
        if ~isKey(epochsOfAnchor, t{1}), continue; end
        for e = epochsOfAnchor(t{1})
            rowsOf(e{1}) = [rowsOf(e{1}), i];
        end
    end
end
cache.stIdx = containers.Map('KeyType', 'char', 'ValueType', 'any');
for e = 1:numel(epochDocIds)
    cache.stIdx(epochDocIds{e}) = unique(rowsOf(epochDocIds{e}));
end
cache.allStatements = statements;
% the documents the statements name, by id: systems, channels, probes, subjects
% The probes and subjects are read light when they are entities: their
% readers (localIdentifier; ndi.vintage.elementFields and
% prefetchElementFields) read nothing of an entity but these fields and its
% id (Jess Haley, 2026-11-06: "Speed can't be slower than v1"); a document of
% another class is read whole (ndi.vintage.docsById 'LightClass').
ed = statementEdges(statements);
% THE TIME MODEL ([a wiring names its epoch group through its time], Jess
% Haley, 2026-12-02; DID-matlab #484): a wiring recorded once for several
% epochs is timed by a time framed by their standing group. That time is an
% anchor onto each member epoch here (epochsOfAnchor, the index's deps), and
% each statement takes its epochs' group times beside its own anchors, so the
% (probe, system, time) keys of ndi.vintage.wiringIndex meet. None today.
groupTimes = ndi.vintage.groupAnchors(S, epochDocIds);   % group times and groups
if groupTimes.Count > 0
    groupTimesOf = containers.Map('KeyType', 'char', 'ValueType', 'any');   % epoch -> group times
    for t = groupTimes.keys
        members = groupTimes(t{1});
        epochsOfAnchor(t{1}) = members;
        for e = members
            if isKey(groupTimesOf, e{1})
                groupTimesOf(e{1}) = [groupTimesOf(e{1}), t];
            else
                groupTimesOf(e{1}) = t;
            end
            if isKey(cache.anchorsOf, e{1})
                cache.anchorsOf(e{1}) = [cache.anchorsOf(e{1}), t];
            else
                cache.anchorsOf(e{1}) = t;
            end
        end
    end
    for i = 1:numel(statements)
        extra = {};
        for a = reshape(ed.anchors{i}, 1, [])
            if ~isKey(epochsOfAnchor, a{1}); continue; end
            for e = reshape(epochsOfAnchor(a{1}), 1, [])
                if isKey(groupTimesOf, e{1}); extra = [extra, groupTimesOf(e{1})]; end %#ok<AGROW>
            end
        end
        if ~isempty(extra)
            ed.anchors{i} = unique([reshape(ed.anchors{i}, 1, []), extra], 'stable');
        end
    end
end
% the wiring relations timed by any anchor onto these epochs (the
% statements' anchors and every other one: an epoch whose only rows are a
% stimulator's has its wiring and no statement, A ROW WITH NO STATEMENT),
% filed by (probe, system) for ndi.vintage.wiredDeviceString and by epoch
% for probemapOf, in database order
ontoEpochs = cache.anchorsOf.values;
wiringAnchors = unique([{}, ed.anchors{:}, ontoEpochs{:}], 'stable');
rels = {};
if ~isempty(wiringAnchors)
    % timed by a time stored apart, or by one carried inline that an
    % anchor (an epoch group) frames (ndi.vintage.relationTimes)
    rels = wiringRelations(S, ndi.query('', 'isa', 'directed_relation', '') & ...
        ndi.vintage.timedByAny(wiringAnchors));
end
% a wiring's parent is the rig's device entity (Jess Haley 2026-11-19
% [acquisition system is a device entity], did-schema
% docs/plans/did_v2_standing_wiring_plan.md), which is the system; no
% configuration names the device ([configuration shape removed], 2026-12-15)
cache.relations = ndi.vintage.wiringIndex(rels);
cache.wiringOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
wiredProbes = {};
wiredSystems = {};
for r = 1:numel(rels)
    mine = {};
    for t = cache.relations.anchors{r}
        if isKey(epochsOfAnchor, t{1}), mine = [mine, epochsOfAnchor(t{1})]; end %#ok<AGROW>
    end
    for e = reshape(unique(mine, 'stable'), 1, [])   % a row even when MINE is empty (#1326)
        if isKey(cache.wiringOf, e{1})
            cache.wiringOf(e{1}) = [cache.wiringOf(e{1}), r];
        else
            cache.wiringOf(e{1}) = r;
        end
    end
    if ~isempty(mine)
        wiredProbes = [wiredProbes, ndi.vintage.edgeTargets(rels{r}, 'child_id')]; %#ok<AGROW>
        wiredSystems = [wiredSystems, ndi.vintage.edgeTargets(rels{r}, 'parent_id')]; %#ok<AGROW>
    end
end
rigIds = [ed.ac, ed.sys, wiredSystems];
entityIds = [ed.el, ed.entity, ed.subject, wiredProbes];
rigIds = rigIds(~cellfun(@isempty, rigIds));
entityIds = entityIds(~cellfun(@isempty, entityIds));
cache = remember(cache, ndi.vintage.docsById(S, rigIds));
% the systems the session's search does not find are asked once (systemDoc)
cache = rigsAsked(cache, [ed.sys, wiredSystems]);
cache = remember(cache, ndi.vintage.docsById(S, entityIds, 'LightPaths', ...
    {'entity.local_identifier', 'entity.name', 'entity.type.node', 'entity.type.name'}, ...
    'RawBlocks', {'base', 'entity'}));
ids = unique([rigIds, entityIds], 'stable');
instruments = {};
for i = 1:numel(statements)
    el = ed.el{i};
    if ~isempty(el) && isKey(cache.doc, el) && ~isempty(cache.doc(el))
        instruments{end+1} = cache.doc(el); %#ok<AGROW>
    end
end
for i = 1:numel(wiredProbes)
    el = wiredProbes{i};
    if ~isempty(el) && isKey(cache.doc, el) && ~isempty(cache.doc(el))
        instruments{end+1} = cache.doc(el); %#ok<AGROW>
    end
end
ndi.vintage.prefetchElementFields(S, instruments);
% the wired probes' subjects (elementOf reads them for a row from its wiring
% alone), read light as the statements' subjects are
probeSubjects = {};
for i = 1:numel(wiredProbes)
    el = wiredProbes{i};
    if isempty(el) || ~isKey(cache.doc, el) || isempty(cache.doc(el)) || isKey(cache.element, el)
        continue;
    end
    [elf, cache] = elementOf(S, el, cache);
    if ~isempty(elf) && ~isempty(elf.subject_id) && ~isKey(cache.doc, elf.subject_id)
        probeSubjects{end+1} = elf.subject_id; %#ok<AGROW>
    end
end
if ~isempty(probeSubjects)
    cache = remember(cache, ndi.vintage.docsById(S, probeSubjects, 'LightPaths', ...
        {'entity.local_identifier', 'entity.name', 'entity.type.node', 'entity.type.name'}, ...
        'RawBlocks', {'base', 'entity'}));
end
% [v1 reads walk part_of to the organism]: the statements' and the wired
% probes' subjects walked up `part_of` for all of them at once (from the
% session's v1-read cache, ndi.vintage.organismOf / ndi.vintage.readCache),
% and the organisms reached read light
subjectIds = [ed.entity, ed.subject, probeSubjects];
subjectIds = unique(subjectIds(~cellfun(@isempty, subjectIds)), 'stable');
if ~isempty(subjectIds)
    org = ndi.vintage.organismOf(S, subjectIds);
    orgIds = unique(org.values, 'stable');
    orgIds = orgIds(~isKey(cache.doc, orgIds));
    if ~isempty(orgIds)
        cache = remember(cache, ndi.vintage.docsById(S, orgIds, 'LightPaths', ...
            {'entity.local_identifier', 'entity.name', 'entity.type.node', 'entity.type.name'}, ...
            'RawBlocks', {'base', 'entity'}));
    end
end
sysIds = {};   % the systems an acquisition_channels document names
for i = 1:numel(ids)
    d = cache.doc(ids{i});
    if ~isempty(d)
        sysIds{end+1} = d.dependency_value('acquisition_system_id', 'ErrorIfNotFound', 0); %#ok<AGROW>
    end
end
sysIds = sysIds(cellfun(@(x) ischar(x) && ~isempty(x), sysIds));
cache = remember(cache, ndi.vintage.docsById(S, sysIds));
cache.ed = ed;
cache.first = firstWirings(ed, cache.relations);
end

function first = firstWirings(ed, W)
% For every statement, the position in W.docs of the first wiring relation
% of its probe and system timed by any of its anchors (Inf for none): what
% ndi.vintage.wiredDeviceString looks up per row in W.firstWiring, here in
% one ismember over every (statement, anchor) key
n = numel(ed.el);
first = inf(1, n);
if n == 0 || W.firstWiring.Count == 0
    return;
end
counts = cellfun(@numel, ed.anchors);
owner = repelem(1:n, counts);
anchors = [{}, ed.anchors{:}];
if isempty(anchors)
    return;
end
keys = cellfun(@(e, s, a) [e char(0) s char(0) a], ed.el(owner), ed.sys(owner), anchors, ...
    'UniformOutput', false);
wk = W.firstWiring.keys;
wv = cell2mat(W.firstWiring.values);
[tf, loc] = ismember(keys, wk);
if any(tf)
    [u, ~, g] = unique(owner(tf));
    v = wv(loc(tf));
    first(u) = reshape(accumarray(g(:), v(:), [], @min), 1, []);
end
end

function rels = wiringRelations(S, q)
% The wiring relations Q finds, in its order, holding what their readers use
% (ndi.vintage.wiringIndex: the depends_on edges; wiredDeviceString: the
% directed_relation's relation term and conditions), decoded from the stored
% documents without rebuilding them (ndi.session/database_search_json). Each
% reader reads only leaf values and takes a struct array or a cell, so
% jsondecode's shapes read as the rebuilt ones do. The rebuild was most of a
% document's read (NDI-matlab run 42334220421). Read whole where the
% database cannot answer this way.
rows = [];
if ismethod(S, 'database_search_json')
    rows = S.database_search_json(q, {'document_class.class_name', 'depends_on', ...
        ndi.v2.layoutPath('directed_relation', 'relation'), ...
        ndi.v2.layoutPath('directed_relation', 'conditions')});
end
if ~isstruct(rows)
    rels = S.database_search(q);
    return;
end
rels = cell(1, numel(rows));
for k = 1:numel(rows)
    v = rows(k).values;
    dep = v{2};
    if isempty(dep); dep = struct('name', {}, 'value', {}); end
    dr = struct();
    if ~isempty(v{3}); dr.relation = v{3}; end
    dr.conditions = v{4};
    % a flat relation: its fields at the top level, its id at `id`
    p = struct('id', rows(k).doc_id, ...
        'document_class', struct('class_name', char(v{1})), 'depends_on', {dep});
    for fn = fieldnames(dr)'
        p.(fn{1}) = dr.(fn{1});
    end
    rels{k} = ndi.document(p);
end
end

function cache = remember(cache, found)
% file each document read by id (or [] for an id with none) in the cache
keys = found.keys;
for k = 1:numel(keys)
    if ~isKey(cache.doc, keys{k})
        cache.doc(keys{k}) = found(keys{k});
    end
end
end

function tf = isEpochEntity(p)
% an `entity` of type epoch (EMPTY:0000383, "recording epoch"; 'epoch' as
% older migrations wrote it), as ndi.vintage.folderEpochs passes it
tf = false;
if ndi.v2.hasBlock(p, 'ingestion_manifest') || isfield(p, 'epochfiles_ingested')
    return;
end
t = ndi.v2.blockOf(p, 'entity', 'type', []);   % `type`, or `entity_type` flat (ndi.v2.flatFieldName)
if ~isstruct(t)
    return;
end
name = ''; node = '';
if isfield(t, 'name'); name = char(t.name); end
if isfield(t, 'node'); node = char(t.node); end
tf = strcmp(node, 'EMPTY:0000383') || strcmpi(name, 'epoch') || strcmpi(name, 'recording epoch');
end

function lid = localIdentifier(p)
lid = '';
for blk = {'entity', 'subject'}
    if ndi.v2.hasBlock(p, blk{1}) && isfield(ndi.v2.blockStruct(p, blk{1}), 'local_identifier')
        lid = char(ndi.v2.blockStruct(p, blk{1}).local_identifier);
        return;
    end
end
end

function c = asCellstr(x)
if isempty(x)
    c = {};
elseif iscell(x)
    c = x;
else
    c = cellstr(x);
end
end
