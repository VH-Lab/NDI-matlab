function report = epochIndexBuild(root)
%EPOCHINDEXBUILD Build the derived epoch-table index of a migrated folder from its documents.
%
%   REPORT = ndi.vintage.epochIndexBuild(ROOT) drops every row of the
%   epoch-table index (ndi.vintage.epochIndex) in the v2 database under
%   ROOT/.ndi and computes it again from the documents: for each session
%   holding an acquisition system, in a freshly opened session
%   (ndi.session.dir with that session id, which reads and adds no session
%   record), each system's navigator reads its ingested epochs and, for an
%   mfdaq or image system, its reader their clocks (what
%   ndi.daq.system/buildepochtable reads of them, without opening any
%   epoch on disk), and they store the rows they compute; a stated rig's
%   navigator also walks for the epochs the database holds besides those
%   its manifests list (ndi.vintage.heldEpochs with 'PlanOnly', the walk
%   ndi.file.navigator/databaseHeldEpochs asks for), whose answer is a row
%   too; no file is read and no probe map is built for it here. Dropping and rebuilding gives the same rows: they
%   are computed only from the documents. REPORT says what was done,
%   denominator first (sessions, systems, epochs, rows).
%
%   REPORT.probeTypes is the count of linked devices whose v1 type has no
%   row in probetype2object.json, over the sessions opened here
%   (ndi.vintage.probeTypeCensus: sessions, elements and devices examined
%   first; Jess Haley, 2026-11-30, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [devices with no probetype
%   row are counted]). Where the index is kept it is read in the same
%   call's scope as the elements' rows, so it reads nothing twice. Only the
%   sessions this opens (those holding an acquisition system) are examined.
%
%   ndi.migrate.local and the v2 import call it as their last step (Jess
%   Haley, 2026-11-09, [3 yes]), so the index ships in the database; a read
%   that finds no current row computes and stores it (the lazy fallback).
%   On a database that keeps no derived rows it does nothing.
%
%   See also ndi.vintage.epochIndex.

report = struct('sessions', 0, 'systems', 0, 'epochs', 0, 'held_epochs', 0, ...
    'held_ingested_epochs', 0, 'elements', 0, 'rows', NaN, 'built', false, ...
    'probeTypes', ndi.vintage.probeTypeCensus('empty'));
ndiDir = fullfile(char(root), '.ndi');
S0 = [];
sids = {};
try
    dbs = dir(fullfile(ndiDir, '*.sqlite'));
    for k = 1:numel(dbs)
        f = fullfile(dbs(k).folder, dbs(k).name);
        try
            db = did2.database.sqlitedb(f);
        catch
            continue;   % not a v2 database
        end
        c = onCleanup(@() db.close());
        if ~any(strcmp(methods('did2.database.sqlitedb'), 'derivedRowsAvailable'))
            continue;   % a DID-matlab without the derived-row store (a static method: methods() sees it)
        end
        db.derivedClear('ndi.epochs.navigator');
        db.derivedClear('ndi.epochs.entity');   % held epochs' probe maps (ingestedEpochs)
        db.derivedClear('ndi.epochs.reader');
        db.derivedClear('ndi.elements');
        % a stated rig is its device and its "epoch file format"
        % assertions ([DAQ setup is statements about the rig], Jess
        % Haley, 2026-12-10; ndi.daq.rigFileFormats): its sessions are
        % the device's
        sids = [sids, statedRigSessions(db)]; %#ok<AGROW>
        clear c;
    end
catch err
    warning('NDI:vintage:epochIndexBuild:notRead', 'The epoch-table index was not built: %s', err.message);
    return;
end
sids = unique(sids(~cellfun(@isempty, sids)), 'stable');
report.sessions = numel(sids);
% Opening a session folder writes .ndi/reference.txt, unique_reference.txt,
% the object-type marker and a session-table entry (ndi.session.dir). The
% index is built from the documents and must leave the folder as it was:
% every small file of .ndi (not the databases) and the session table are
% put back afterwards, even on an error (TestHaleyWrite/testDataset found
% the dataset's reference.txt rewritten, run 42589451455).
restore = onCleanup(snapshotFolder(ndiDir, sids)); %#ok<NASGU>
for i = 1:numel(sids)
    S = ndi.session.dir('epoch index', char(root), sids{i});
    if ~ndi.vintage.epochIndex('available', S)
        % no index is kept, but the devices are still counted
        report.probeTypes = ndi.vintage.probeTypeCensus('add', report.probeTypes, ...
            ndi.vintage.probeTypeCensus(S));
        continue;
    end
    devs = S.daqsystem_load('name', '(.*)');
    if ~iscell(devs); devs = {devs}; end
    for k = 1:numel(devs)
        dev = devs{k};
        if isempty(dev); continue; end
        % exactly what the index holds, computed as the epoch-table build
        % computes it -- the navigator's ingested epochs and, for an mfdaq
        % or image system, its reader's clocks -- and nothing else: no
        % epoch on disk is opened (a full epoch table reads raw files, such
        % as videos)
        nav = dev.filenavigator;
        cls = nav.epochprobemap_class;
        docs = ndi.vintage.ingestedSearch(S, ndi.vintage.ingestedQuery(nav.id(), S.id(), ...
            nav.acquisitionSystemId()));   % a stated rig's manifests name its device
        E = ndi.vintage.ingestedEpochs(S, docs, cls);
        % a stated rig's navigator: the epochs the database holds besides
        % those the manifests list, the walk ndi.file.navigator/
        % selectfilegroups asks for with the same ids left out. The walk's
        % answer and each held epoch's probe map are kept ('IndexOnly'),
        % as the manifests' are above: no file is resolved or staged. With
        % no manifest written (VH-Lab/DID-matlab#741, [ingested epochs keep
        % their source files]) every migrated ingested epoch is held, and
        % keeping only the walk ('PlanOnly', before 2026-12-29) left the
        % first read to build every probe map (Dab: NDI-matlab run
        % 52571953141, probes 66.0 s against v1's 21.1 s).
        heldIngested = {};
        if isa(nav, 'ndi.file.navigator') && ~isempty(nav.acquisitionSystemId())
            ingestedIds = {};
            if ~isempty(E)
                ingestedIds = {E.epoch_id};
            end
            H = ndi.vintage.heldEpochs(S, nav.acquisitionSystemId(), cls, ...
                'ExcludeEpochIds', ingestedIds, 'IndexOnly', true);
            report.held_epochs = report.held_epochs + numel(H);
            if ~isempty(H)
                heldIngested = {H([H.ingested]).epoch_id};
            end
            report.held_ingested_epochs = report.held_ingested_epochs + numel(heldIngested);
        end
        if isa(dev, 'ndi.daq.system.mfdaq') || isa(dev, 'ndi.daq.system.image')
            % THE EPOCHS THE READ ASKS FOR, through the call it asks with:
            % ndi.daq.system/buildepochtable passes its reader every
            % ingested epoch of the navigator's table, v1 vintage too, and
            % the reader leaves out those a v1 daqreader document answers
            % (ndi.daq.reader/ingested2epochs_t0t1_epochclock). Until
            % 2026-12-30 only the V_eta and held ingested epochs were built
            % here, so the epochs kept whole as v1 epochfiles_ingested
            % (Dab's 25, carry-170) had no clock row, and every first read
            % of a migrated session built theirs with the full read and
            % wrote them (ndi.vintage.ingestedArchives/fromIndexOrRead, where
            % that happens, took 3.5 s of Dab's 11.6 s v2 probe read,
            % NDI-matlab run 52744713634)
            ids = ndi.vintage.ingestedClockEpochIds(E, heldIngested);
            if ~isempty(ids)
                dev.daqreader.ingested2epochs_t0t1_epochclock(S, ids);
            end
        end
        report.systems = report.systems + 1;
        report.epochs = report.epochs + numel(E);
    end
    % the migrated elements' rows (ndi.vintage.prefetchElementFields, as
    % getelements reads them; Jess Haley, 2026-11-09: "Add elements to the
    % derived index")
    % one scope around both, so the census answers from what getelements
    % read ([devices with no probetype row are counted])
    scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
    els = S.getelements();
    report.elements = report.elements + numel(els);
    report.probeTypes = ndi.vintage.probeTypeCensus('add', report.probeTypes, ...
        ndi.vintage.probeTypeCensus(S));
    clear scope
    S0 = S;
end
if ~isempty(S0)
    report.rows = S0.database_derived('count', 'ndi.epochs.navigator') + ...
        S0.database_derived('count', 'ndi.epochs.entity') + ...
        S0.database_derived('count', 'ndi.epochs.reader') + S0.database_derived('count', 'ndi.elements');
end
report.built = true;
end

function f = snapshotFolder(ndiDir, sids)
% a function that puts back the small files of NDIDIR and the session-table
% entries of SIDS as they are now
listing = dir(ndiDir);
keep = struct('name', {}, 'bytes', {});
for k = 1:numel(listing)
    if listing(k).isdir || endsWith(listing(k).name, {'.sqlite', '.sqlite-journal', '.sqlite-wal', '.sqlite-shm'})
        continue;
    end
    fid = fopen(fullfile(ndiDir, listing(k).name), 'r');
    b = fread(fid, Inf, '*uint8');
    fclose(fid);
    keep(end+1) = struct('name', listing(k).name, 'bytes', b); %#ok<AGROW>
end
st = ndi.session.sessiontable();
t0 = st.getsessiontable();
f = @() putBack(ndiDir, keep, sids, t0);
end

function putBack(ndiDir, keep, sids, t0)
listing = dir(ndiDir);
for k = 1:numel(listing)
    n = listing(k).name;
    if listing(k).isdir || endsWith(n, {'.sqlite', '.sqlite-journal', '.sqlite-wal', '.sqlite-shm'})
        continue;
    end
    if ~any(strcmp({keep.name}, n))
        delete(fullfile(ndiDir, n));   % written by the opening
    end
end
for k = 1:numel(keep)
    fid = fopen(fullfile(ndiDir, keep(k).name), 'w');
    fwrite(fid, keep(k).bytes, 'uint8');
    fclose(fid);
end
st = ndi.session.sessiontable();
for i = 1:numel(sids)
    was = find(strcmp({t0.session_id}, sids{i}), 1);
    if isempty(was)
        st.removetableentry(sids{i});
    else
        st.addtableentry(sids{i}, t0(was).path);
    end
end
end

function sids = statedRigSessions(db)
%STATEDRIGSESSIONS The sessions of the rigs stated in the did2 database DB.
%   Each "epoch file format" assertion (EMPTY:0000548) is about a rig device;
%   its session is the assertion's stored one where the schema stores one,
%   else the device's sessions from the session index ([every rig states its
%   session]; did2.database.sqlitedb/sessionsOf).
sids = {};
field = ndi.v2.flatFieldName('statement', 'variable.node');   % every v2 document is flat
docs = db.search(did2.query('', 'isa', 'assertion') & ...
    did2.query(field, 'exact_string', 'EMPTY:0000548'));
seen = {};
for i = 1:numel(docs)
    a = docs{i}.toStruct();
    sid = char(did2.schema.cache.sessionIdOf(a));
    if ~isempty(sid)
        sids{end+1} = sid; %#ok<AGROW>
        continue;
    end
    if ~ndi.v2.sessionIsStated() || ~ismethod(db, 'sessionsOf')
        continue;
    end
    dev = ndi.v2.edgeIds(a, 'entity_id');
    for d = reshape(dev, 1, [])
        if any(strcmp(seen, d{1})); continue; end
        seen{end+1} = d{1}; %#ok<AGROW>
        sids = [sids, reshape(cellstr(db.sessionsOf(d{1})), 1, [])]; %#ok<AGROW>
    end
end
end
