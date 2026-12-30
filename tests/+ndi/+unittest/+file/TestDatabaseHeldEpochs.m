classdef TestDatabaseHeldEpochs < matlab.unittest.TestCase
%TESTDATABASEHELDEPOCHS An epoch the database holds reads its files from the database, not the session folder.
%
%   Decided by Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [an epoch's files are read
%   from the database] (VH-Lab/NDI-matlab#1498): for an epoch the database
%   holds, NDI builds its file list from the database (epoch -> its time
%   references -> the observations timed by them -> their bodies, sorted by
%   file name); the folder scan with the rig's patterns stays only for
%   epochs the database does not hold. And [files belong to the data they
%   hold] (did-schema#655, VH-Lab/NDI-matlab#1499): `ingestion_manifest`
%   retires, so until VH-Lab/DID-matlab#741 stops writing it both shapes are
%   read.
%
%   THE FIXTURE. Each test writes its own v2 session with
%   ndi.setup.V2.createSession: a rig device, and per held epoch a
%   `recording epoch` entity, the epoch's during time (framed by the
%   entity), one recording observation naming the device by
%   `acquisition_system_id` and timed by that time, and one opaque_body per
%   file owned by the observation. The files are recorded BY LOCATION
%   ('Ingest', false) in a data folder that is NOT the session folder, as a
%   copy of a session opened without its raw folder would have them. The
%   session folder holds only the database unless a test puts files there.
%   The rig is read with ndi.file.navigator.stems over two file kinds,
%   '(.*)/.*\.dat' and '(.*)/.*\.txt' (the stem is the epoch's subfolder),
%   for the rig's device (withDevice), as ndi.daq.rigFromFormats builds it.
%
%   Filtered (never passed) when did2.build or a v2 schema with a term
%   registry is missing, as ndi.unittest.vintage.TestProbeWiring is.

    properties
        Dir
        DataDir
        SessionDir
        Sid
        DeviceId
    end

    properties (Constant)
        Patterns = {'(.*)/.*\.dat', '(.*)/.*\.txt'}
    end

    methods (TestMethodSetup)
        function folders(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.statement')) && ...
                ~isempty(which('did2.build.opaqueBody')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeFalse(isempty(which('mksqlite')), 'mksqlite is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'term_registry_meta.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with a term registry');
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
            testCase.DataDir = fullfile(testCase.Dir, 'raw_data_elsewhere');
            testCase.SessionDir = fullfile(testCase.Dir, 'session');
            mkdir(testCase.DataDir);
            mkdir(testCase.SessionDir);
            testCase.Sid = char(ndi.ido.unique_id());
            % the per-epoch folders ndi.vintage.heldEpochs makes for this
            % session (its default StageRoot), removed after the test
            staged = fullfile(ndi.common.PathConstants.TempFolder, 'epoch_files', ...
                regexprep(testCase.Sid, '[^A-Za-z0-9._-]', '_'));
            testCase.addTeardown(@() ndi.unittest.file.TestDatabaseHeldEpochs.removeIf(staged));
        end
    end

    methods (Test)
        function testAHeldEpochReadsWithTheSessionFolderEmpty(testCase)
            % the session folder holds no raw file: the folder scan finds
            % nothing, and the epochs the database holds are still read,
            % their files where the bodies say they are
            S = testCase.write({ ...
                testCase.heldEpoch('e1', {'a_e1.txt', 'b_e1.dat'}), ...
                testCase.heldEpoch('e2', {'a_e2.txt', 'b_e2.dat'})});
            nav = testCase.navigator(S);
            disk = nav.selectfilegroups_disk();
            fprintf('  DENOMINATOR: %d file group(s) found in the session folder; 2 epochs written\n', ...
                numel(disk));
            testCase.verifyEmpty(disk, 'the session folder was expected to hold no epoch');
            et = nav.epochtable();
            fprintf('  epochs read: %s\n', strjoin({et.epoch_id}, ', '));
            testCase.verifyEqual({et.epoch_id}, {'e1', 'e2'});
            testCase.verifyEqual(nav.getepochfiles('e1'), testCase.dataFiles('e1', {'a_e1.txt', 'b_e1.dat'}));
            testCase.verifyEqual(nav.getepochfiles('e2'), testCase.dataFiles('e2', {'a_e2.txt', 'b_e2.dat'}));
            % CONTROL: the same rig read by a navigator that names no rig
            % device reads only the folder, which holds nothing
            control = ndi.file.navigator.stems(S, testCase.Patterns, 'ndi.epoch.epochprobemap_daqsystem', '');
            testCase.verifyEmpty(control.epochtable(), ...
                'a navigator with no rig device read epochs from somewhere other than the folder');
        end

        function testOneEpochPerEpochNotPerStatement(testCase)
            % two observations of the rig timed by one epoch, each owning
            % one body: one epoch, holding both files
            spec = testCase.heldEpoch('e1', {'a_e1.txt'});
            spec.extraObservationFiles = {'b_e1.dat'};
            S = testCase.write({spec});
            et = testCase.navigator(S).epochtable();
            testCase.verifyEqual({et.epoch_id}, {'e1'});
            testCase.verifyEqual(et(1).underlying_epochs.underlying, ...
                testCase.dataFiles('e1', {'a_e1.txt', 'b_e1.dat'}));
        end

        function testTheFilesAreOrderedByFileName(testCase)
            % bodies written c, a, b are listed a, b, c
            S = testCase.write({testCase.heldEpoch('e1', {'c_e1.dat', 'a_e1.txt', 'b_e1.dat'})});
            files = testCase.navigator(S).getepochfiles('e1');
            [~, n, x] = cellfun(@fileparts, files, 'UniformOutput', false);
            fprintf('  e1 files: %s\n', strjoin(strcat(n, x), ', '));
            testCase.verifyEqual(files, testCase.dataFiles('e1', {'a_e1.txt', 'b_e1.dat', 'c_e1.dat'}));
        end

        function testAFileFoundNowhereIsListedAtItsRecordedLocation(testCase)
            % the raw files are gone from this computer: the epoch is still
            % one the database holds, listed at the locations its bodies
            % record
            S = testCase.write({testCase.heldEpoch('e1', {'a_e1.txt', 'b_e1.dat'})});
            want = testCase.dataFiles('e1', {'a_e1.txt', 'b_e1.dat'});
            for k = 1:numel(want)
                delete(want{k});
            end
            testCase.assertFalse(any(cellfun(@isfile, want)), 'the raw files were not removed');
            et = testCase.navigator(S).epochtable();
            testCase.verifyEqual({et.epoch_id}, {'e1'});
            testCase.verifyEqual(et(1).underlying_epochs.underlying, want);
        end

        function testAMixedSessionReadsTheFolderOnlyForEpochsNotHeld(testCase)
            % e1 and e2 are held (their files in the data folder); e3 is
            % only in the session folder; the session folder also holds a
            % copy of e1, which the database holds and so is not read from
            % the folder
            S = testCase.write({ ...
                testCase.heldEpoch('e1', {'a_e1.txt', 'b_e1.dat'}), ...
                testCase.heldEpoch('e2', {'a_e2.txt', 'b_e2.dat'})});
            onDisk = testCase.diskEpoch('e3', {'x_e3.dat', 'y_e3.txt'});
            testCase.diskEpoch('e1', {'a_e1.txt', 'b_e1.dat'});   % a copy of a held epoch
            nav = testCase.navigator(S);
            disk = nav.selectfilegroups_disk();
            fprintf('  DENOMINATOR: %d file group(s) in the session folder (e1 copy, e3); 2 held epochs\n', ...
                numel(disk));
            testCase.assertNumElements(disk, 2, 'the session folder was expected to hold e1 and e3');
            et = nav.epochtable();
            fprintf('  epochs read: %s\n', strjoin({et.epoch_id}, ', '));
            testCase.verifyEqual({et.epoch_id}, {'e1', 'e2', 'e3'}, ...
                'the epochs are not the held e1, e2 and the folder-only e3, in stem order');
            testCase.verifyEqual(nav.getepochfiles('e1'), testCase.dataFiles('e1', {'a_e1.txt', 'b_e1.dat'}), ...
                'the held e1 was read from the folder, not from the database');
            testCase.verifyEqual(nav.getepochfiles('e3'), onDisk, ...
                'the folder-only e3 was not read from the folder');
        end

        function testAManifestShapedAndABodyShapedEpochBothRead(testCase)
            % e4 has an ingestion_manifest (the shape migration writes
            % today) and also a body: it is read from the manifest, as
            % before. e1 has no manifest: it is read from its bodies.
            % The manifest is written in the shape an already-migrated
            % database holds it (oldShapeManifest), not built, so the test
            % runs whether or not the loaded schema still has the class
            % (did-schema#704 moves it to retiring/).
            m = testCase.heldEpoch('e4', {'z_e4.dat'});
            m.manifestPaths = {'/original/place/e4/m_e4.dat'};
            S = testCase.write({testCase.heldEpoch('e1', {'a_e1.txt', 'b_e1.dat'}), m});
            nav = testCase.navigator(S);
            et = nav.epochtable();
            fprintf('  epochs read: %s\n', strjoin({et.epoch_id}, ', '));
            testCase.verifyEqual(sort({et.epoch_id}), {'e1', 'e4'});
            testCase.verifyEqual(nav.getepochfiles('e4'), {'epochid://e4'; '/original/place/e4/m_e4.dat'}, ...
                'the manifest-shaped epoch was not read from its manifest');
            testCase.verifyEqual(nav.getepochfiles('e1'), testCase.dataFiles('e1', {'a_e1.txt', 'b_e1.dat'}), ...
                'the body-shaped epoch was not read from its bodies');
        end

        function testAStimulusLogIsFoundThroughItsPresentationsEdge(testCase)
            % A stimulus presentation names the rig that recorded its
            % stimulus log by `acquisition_system_id` (VH-Lab/DID-matlab#741;
            % NDI's second pass, stimulusPresentationToItem), and owns the
            % log's bodies ([stimulus log owned by its presentation]): the
            % ingested archive `channel_list.bin` and a file by location.
            % With no ingestion_manifest (the shape once it retires,
            % did-schema#655), the rig's epoch is found through that edge
            % and read from the bodies ([an epoch's files are read from the
            % database]); the same presentation naming no rig holds nothing
            % for the rig. An epoch a manifest also lists is still read from
            % the manifest, as testAManifestShapedAndABodyShapedEpochBothRead
            % checks (the probe map of an epoch whose rows have no v2 home is
            % kept only there: Dab's 25 kept-whole epochfiles_ingested).
            for namesRig = [true false]
                spec = testCase.heldEpoch('s1', {'stimtimes.txt'});
                spec.ingestedFiles = {'channel_list.bin'};
                spec.statementClass = 'manipulation';
                spec.namesRig = namesRig;
                % a session of its own for each case
                testCase.Sid = char(ndi.ido.unique_id());
                staged = fullfile(ndi.common.PathConstants.TempFolder, 'epoch_files', ...
                    regexprep(testCase.Sid, '[^A-Za-z0-9._-]', '_'));
                testCase.addTeardown(@() ndi.unittest.file.TestDatabaseHeldEpochs.removeIf(staged));
                testCase.SessionDir = fullfile(testCase.Dir, ['session_' char(string(namesRig))]);
                mkdir(testCase.SessionDir);
                S = testCase.write({spec});
                nav = testCase.navigator(S);
                H = nav.databaseHeldEpochs({});
                et = nav.epochtable();
                fprintf('  names its rig %d: DENOMINATOR: 1 epoch written; %d held through the edge; read: %s\n', ...
                    namesRig, numel(H), strjoin({et.epoch_id}, ', '));
                if namesRig
                    testCase.verifyEqual({H.epoch_id}, {'s1'}, ...
                        'the presentation naming the rig does not hold the rig''s epoch');
                    testCase.assertNotEmpty(H);
                    testCase.verifyTrue(H(1).ingested, 'the stimulus log''s archive body is not seen');
                    testCase.verifyEqual({et.epoch_id}, {'s1'});
                    testCase.verifyEqual(nav.getepochfiles('s1'), ...
                        [{'epochid://s1'}; testCase.dataFiles('s1', {'stimtimes.txt'})], ...
                        'the stimulus log was not read from the presentation''s bodies through the edge');
                else
                    testCase.verifyEmpty(H, 'a presentation naming no rig holds the rig''s epoch');
                    testCase.verifyEmpty(et, 'with no edge and no manifest the rig has an epoch');
                end
            end
        end

        function testAMetadataReaderFindsItsFileInTheDatabaseList(testCase)
            % a metadata reader picks its file by a regular expression over
            % the epoch's files (ndi.daq.metadatareader/readmetadata, with
            % the expression ndi.daq.rigFromFormats gives it): the database
            % list holds the same file names, so it finds and reads it
            S = testCase.write({testCase.heldEpoch('e1', {'a_e1.txt', 'b_e1.dat', 's_e1.tsv'})});
            files = testCase.navigator(S).getepochfiles('e1');
            reader = ndi.daq.metadatareader(ndi.daq.fullPathRegexp('(.*)/.*\.tsv'));
            p = reader.readmetadata(files);
            testCase.assertNumElements(p, 2, 'the metadata file was not read from the database list');
            testCase.verifyEqual([p{1}.contrast, p{2}.contrast], [0.5 1]);
        end

        function testAFileCopiedIntoTheDatabaseKeepsItsNameAndExtension(testCase)
            % a raw file copied into the database is stored as
            % <fileDir>/<uid>; the reader is given it under its file_name,
            % with its extension, in one folder with the epoch's other files
            spec = testCase.heldEpoch('e1', {'a_e1.txt'});
            spec.ingestedFiles = {'rec_e1.rhd'};
            S = testCase.write({spec});
            files = testCase.navigator(S).getepochfiles('e1');
            [d, n, x] = cellfun(@fileparts, files, 'UniformOutput', false);
            fprintf('  e1 files: %s\n', strjoin(files, ', '));
            testCase.verifyEqual(strcat(n, x), {'a_e1.txt'; 'rec_e1.rhd'}, ...
                'the copied file is not presented under its file_name');
            testCase.verifyEqual(numel(unique(d)), 1, 'the epoch''s files are not in one folder');
            testCase.verifyTrue(all(cellfun(@isfile, files)), 'a presented file cannot be read');
            testCase.verifyEqual(fileread(files{2}), 'rec_e1.rhd', ...
                'the presented .rhd does not hold the bytes that were copied into the database');
        end

        function testBodiesFromTwoLocationsAreGivenInOneFolder(testCase)
            spec = testCase.heldEpoch('e1', {'a_e1.txt'});
            far = fullfile(testCase.Dir, 'second_place', 'e1', 'b_e1.dat');
            testCase.touch(far);
            spec.files = [spec.files; {far}];
            S = testCase.write({spec});
            files = testCase.navigator(S).getepochfiles('e1');
            [d, n, x] = cellfun(@fileparts, files, 'UniformOutput', false);
            fprintf('  e1 files: %s\n', strjoin(files, ', '));
            testCase.verifyEqual(strcat(n, x), {'a_e1.txt'; 'b_e1.dat'});
            testCase.verifyEqual(numel(unique(d)), 1, 'the two locations were not brought into one folder');
            testCase.verifyEqual(fileread(files{1}), 'a_e1.txt');
            testCase.verifyEqual(fileread(files{2}), 'b_e1.dat');
        end

        function testASecondReadReusesTheEpochFolder(testCase)
            spec = testCase.heldEpoch('e1', {'a_e1.txt'});
            spec.ingestedFiles = {'rec_e1.rhd'};
            S = testCase.write({spec});
            first = testCase.navigator(S).getepochfiles('e1');
            H = ndi.vintage.heldEpochs(S, testCase.DeviceId, 'ndi.epoch.epochprobemap_daqsystem');
            testCase.assertNumElements(H, 1);
            fprintf('  second read of %s: %d made, %d reused\n', H.staging.folder, ...
                H.staging.made, H.staging.reused);
            testCase.verifyEqual(H.files, first, 'the second read gave other paths');
            testCase.verifyEqual(H.staging.made, 0, 'the second read linked or copied again');
            testCase.verifyEqual(H.staging.reused, 2, 'the second read did not reuse both entries');
        end

        function testAnIngestedEpochWithNoManifestReadsFromItsBodies(testCase)
            % an ingested epoch once ingestion_manifest retires: its bodies
            % hold the v1 archive (`channel_list.bin`, taken into the
            % database) and its recorded file by location. It reads as an
            % ingested epoch ('epochid://' first), and its epoch table
            % (which asks for its probe map) builds with no manifest.
            spec = testCase.heldEpoch('e5', {'r_e5.dat'});
            spec.ingestedFiles = {'channel_list.bin'};
            S = testCase.write({spec});
            nav = testCase.navigator(S);
            et = nav.epochtable();
            testCase.verifyEqual({et.epoch_id}, {'e5'});
            files = et(1).underlying_epochs.underlying;
            testCase.verifyTrue(ndi.file.navigator.isingested(files), ...
                'the epoch with an ingested archive body is not read as ingested');
            testCase.verifyEqual(files, [{'epochid://e5'}; testCase.dataFiles('e5', {'r_e5.dat'})]);
        end

        function testIngestedEpochsKeepTheirEpochIdOrderWhenTheyGainSourceFiles(testCase)
            % [ingested epochs keep their source files] (Jess Haley,
            % 2026-12-29; VH-Lab/DID-matlab#741): every ingested epoch now
            % lists its original files after 'epochid://'. v1's navigator
            % ordered ingested epochs by epoch id; ordering them by their
            % files' stems renumbered Dab's epochs (NDI-matlab run
            % 52552261759: 651 of 1,604 daq epochs). Here the stems run the
            % other way round from the ids (e1's files under zz_, e2's under
            % aa_), so a stem order reads e2 first.
            % CONTROL: the same two epochs NOT ingested go in stem order.
            specs = {};
            for c = {{'e1', 'zz_folder'}, {'e2', 'aa_folder'}}
                lid = c{1}{1};
                spec = testCase.heldEpoch(lid, {});
                spec.files = {fullfile(testCase.DataDir, c{1}{2}, ['r_' lid '.dat'])};
                testCase.touch(spec.files{1});
                spec.ingestedFiles = {'channel_list.bin'};
                specs{end+1} = spec; %#ok<AGROW>
            end
            S = testCase.write(specs);
            nav = testCase.navigator(S);
            et = nav.epochtable();
            fprintf('  DENOMINATOR: 2 ingested epochs written; epochs read in order: %s\n', ...
                strjoin({et.epoch_id}, ', '));
            testCase.assertNumElements(et, 2);
            testCase.verifyTrue(all(arrayfun(@(e) ndi.file.navigator.isingested( ...
                e.underlying_epochs.underlying), et)), 'premise: both epochs are ingested');
            testCase.verifyEqual({et.epoch_id}, {'e1', 'e2'}, ...
                'ingested epochs are not in epoch-id order (v1''s) once they list their source files');
            testCase.verifyEqual([et.epoch_number], [1 2]);
            % the control: not ingested, the stems order them (aa_ before zz_)
            key1 = nav.epochSortKey(specs{1}.files, 'e1');
            key2 = nav.epochSortKey(specs{2}.files, 'e2');
            testCase.assertTrue(issorted({key2, key1}) && ~strcmp(key1, 'e1'), ...
                'the control: a folder epoch of these files is not ordered by its stem (e2 first)');
        end

        function testAnIngestedEpochsFilesAreListedNotResolved(testCase)
            % [ingested epochs keep their source files]: an ingested epoch's
            % by-location files are its names only (readers read the archive
            % through 'epochid://'), so they are listed at the locations
            % their bodies record, verbatim, as v1's list held them: never
            % looked for in the database or on this computer, never staged.
            % Resolving them cost a search and a stat each and made Dab's
            % probe read 48.0 s against v1's 15.6 s (limit 18.2 s; run
            % 52552261759). Here the two files are on this computer in two
            % folders, which a resolved epoch would stage into one folder.
            % CONTROL: the same files of a NOT ingested epoch are resolved
            % and staged.
            files = {fullfile(testCase.DataDir, 'one', 'r_e7.dat'); ...
                fullfile(testCase.DataDir, 'two', 'r_e7.txt')};
            ing = testCase.heldEpoch('e7', {});
            ing.files = files;
            ing.ingestedFiles = {'channel_list.bin'};
            for k = 1:numel(files); testCase.touch(files{k}); end
            S = testCase.write({ing});
            cls = 'ndi.epoch.epochprobemap_daqsystem';
            stage = fullfile(testCase.Dir, 'stage');
            [H, nResolved] = ndi.unittest.file.TestDatabaseHeldEpochs.countResolves(@() ...
                ndi.vintage.heldEpochs(S, testCase.DeviceId, cls, 'UseIndex', false, 'StageRoot', stage));
            fprintf('  DENOMINATOR: 1 ingested epoch, %d by-location file(s); %d database_existbinarydoc call(s)\n', ...
                numel(files), nResolved);
            testCase.assertNumElements(H, 1);
            testCase.assertTrue(H(1).ingested, 'premise: the epoch is ingested');
            testCase.verifyEqual(H(1).files, [{'epochid://e7'}; sort(files)], ...
                'the files are not the recorded locations, verbatim, after the epoch id');
            testCase.verifyEqual(nResolved, 0, 'an ingested epoch''s files were looked for');
            testCase.verifyEqual(H(1).staging.made, 0, 'an ingested epoch''s files were staged');
            testCase.verifyEqual(H(1).staging.folder, '');
            % the control, in a session of its own: not ingested, resolved and staged
            plain = testCase.heldEpoch('e8', {});
            plain.files = {fullfile(testCase.DataDir, 'three', 'r_e8.dat'); ...
                fullfile(testCase.DataDir, 'four', 'r_e8.txt')};
            for k = 1:numel(plain.files); testCase.touch(plain.files{k}); end
            testCase.Sid = char(ndi.ido.unique_id());
            testCase.SessionDir = fullfile(testCase.Dir, 'session_control');
            mkdir(testCase.SessionDir);
            S2 = testCase.write({plain});
            [H2, n2] = ndi.unittest.file.TestDatabaseHeldEpochs.countResolves(@() ...
                ndi.vintage.heldEpochs(S2, testCase.DeviceId, cls, 'UseIndex', false, 'StageRoot', stage));
            testCase.assertNumElements(H2, 1);
            testCase.verifyGreaterThan(n2, 0, 'the control: a folder epoch''s files were not resolved');
            testCase.verifyNotEmpty(H2(1).staging.folder, 'the control: two folders were not staged into one');
        end

        function testTheWalksAnswerIsKeptInTheEpochIndex(testCase)
            % the walk's answer (which epochs are held, which bodies are
            % each one's) is a row of the epoch-table index, read by the
            % next call instead of walking again, and the same as a walk
            S = testCase.write({ ...
                testCase.heldEpoch('e1', {'a_e1.txt', 'b_e1.dat'}), ...
                testCase.heldEpoch('e2', {'a_e2.txt', 'b_e2.dat'})});
            testCase.assumeTrue(ndi.vintage.epochIndex('available', S), ...
                'this database keeps no derived rows (did2 derivedRowsAvailable)');
            cls = 'ndi.epoch.epochprobemap_daqsystem';
            before = S.database_derived('count', 'ndi.epochs.navigator');
            first = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls);
            after = S.database_derived('count', 'ndi.epochs.navigator');
            kept = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls);
            walked = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls, 'UseIndex', false);
            fprintf(['  DENOMINATOR: 2 epochs written; %d held by the walk, %d by the kept ' ...
                'answer, %d by a walk with no index; navigator rows %d -> %d\n'], ...
                numel(first), numel(kept), numel(walked), before, after);
            testCase.verifyEqual(after, before + 1, 'the walk kept no row (or more than one)');
            testCase.verifyEqual(S.database_derived('count', 'ndi.epochs.navigator'), after, ...
                'the second read kept another row: it walked again');
            testCase.verifyEqual({kept.epoch_id}, {first.epoch_id});
            testCase.verifyEqual({kept.files}, {first.files});
            testCase.verifyEqual({kept.epoch_doc_id}, {first.epoch_doc_id});
            testCase.verifyEqual({walked.epoch_id}, {'e1', 'e2'});
            testCase.verifyEqual({walked.files}, {first.files});
        end

        function testTheKeptAnswerIsPerExcludedSet(testCase)
            % the epochs left out are part of the answer's key: leaving out
            % e1 keeps another row, and leaving out both keeps an empty
            % answer that is read back as empty
            S = testCase.write({ ...
                testCase.heldEpoch('e1', {'a_e1.txt'}), ...
                testCase.heldEpoch('e2', {'a_e2.txt'})});
            testCase.assumeTrue(ndi.vintage.epochIndex('available', S), ...
                'this database keeps no derived rows (did2 derivedRowsAvailable)');
            cls = 'ndi.epoch.epochprobemap_daqsystem';
            all2 = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls);
            no1 = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls, 'ExcludeEpochIds', {'e1'});
            none = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls, 'ExcludeEpochIds', {'e2', 'e1'});
            noneAgain = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls, 'ExcludeEpochIds', {'e1', 'e2'});
            fprintf('  held: none left out %d, e1 left out %d, both left out %d then %d\n', ...
                numel(all2), numel(no1), numel(none), numel(noneAgain));
            testCase.verifyEqual({all2.epoch_id}, {'e1', 'e2'});
            testCase.verifyEqual({no1.epoch_id}, {'e2'});
            testCase.verifyEmpty(none);
            testCase.verifyEmpty(noneAgain, 'the kept empty answer was not read back as empty');
            testCase.verifyEqual(S.database_derived('count', 'ndi.epochs.navigator'), 3, ...
                'expected one kept row per excluded set (the order of the ids does not matter)');
        end

        function testARemovedBodyIsNotReadFromTheKeptAnswer(testCase)
            % removing a body the kept answer names drops the answer (it
            % was read from that body): the next read walks again and
            % lists the epoch without the removed file
            S = testCase.write({testCase.heldEpoch('e1', {'a_e1.txt', 'b_e1.dat'})});
            cls = 'ndi.epoch.epochprobemap_daqsystem';
            first = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls);
            testCase.assertNumElements(first, 1);
            bodies = S.database_search(ndi.query('', 'isa', 'data_body', ''));
            gone = {};
            for k = 1:numel(bodies)
                if strcmp(char(ndi.v2.blockOf(bodies{k}.document_properties, 'data_body', ...
                        'filename', '')), 'b_e1.dat')
                    gone{end+1} = bodies{k}.id(); %#ok<AGROW>
                end
            end
            testCase.assertNumElements(gone, 1, 'expected one body of b_e1.dat');
            S.database_rm(gone{1});
            later = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls);
            fprintf('  e1 files before %d, after removing a body %d\n', ...
                numel(first.files), numel(later.files));
            testCase.assertNumElements(later, 1);
            testCase.verifyEqual(later.files, testCase.dataFiles('e1', {'a_e1.txt'}));
        end

        function testTheIndexBuildKeepsTheHeldEpochsProbeMaps(testCase)
            % ndi.vintage.epochIndexBuild calls heldEpochs with 'IndexOnly'
            % after migration, so the index ships with every held epoch's
            % probe-map entry, as it shipped with the manifests'. With
            % 'PlanOnly' (before 2026-12-29) no entry was kept, and once
            % VH-Lab/DID-matlab#741 wrote no manifest the first read built
            % all of Dab's (probes v2 66.0 s against v1 21.1 s, NDI-matlab
            % run 52571953141). 'IndexOnly' keeps one entry per held epoch,
            % ingested or not, resolves no file (0
            % database_existbinarydoc calls) and stages nothing; a
            % navigator's read after it keeps no new entry (it reads them).
            % CONTROL: 'PlanOnly' keeps none.
            ing = testCase.heldEpoch('e1', {'a_e1.txt'});
            ing.ingestedFiles = {'channel_list.bin'};
            S = testCase.write({ing, testCase.heldEpoch('e2', {'a_e2.txt'})});
            testCase.assumeTrue(ndi.vintage.epochIndex('available', S), ...
                'this database keeps no derived rows (did2 derivedRowsAvailable)');
            cls = 'ndi.epoch.epochprobemap_daqsystem';
            ns = 'ndi.epochs.entity';
            n0 = S.database_derived('count', ns);
            ndi.vintage.heldEpochs(S, testCase.DeviceId, cls, 'PlanOnly', true);
            n1 = S.database_derived('count', ns);
            stage = fullfile(testCase.Dir, 'stage_index_only');
            [H, nResolved] = ndi.unittest.file.TestDatabaseHeldEpochs.countResolves(@() ...
                ndi.vintage.heldEpochs(S, testCase.DeviceId, cls, 'IndexOnly', true, 'StageRoot', stage));
            n2 = S.database_derived('count', ns);
            read = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls);
            n3 = S.database_derived('count', ns);
            fprintf(['  DENOMINATOR: 2 held epochs written (1 ingested); probe-map entries %d -> %d ' ...
                '(PlanOnly) -> %d (IndexOnly) -> %d (a read); %d file(s) resolved by IndexOnly\n'], ...
                n0, n1, n2, n3, nResolved);
            testCase.verifyEqual(n1, n0, 'the control: PlanOnly kept a probe-map entry');
            testCase.assertEqual({H.epoch_id}, {'e1', 'e2'}, 'IndexOnly does not answer every held epoch');
            testCase.verifyEqual([H.ingested], [true false]);
            testCase.verifyEqual(n2, n0 + 2, 'IndexOnly did not keep one probe-map entry per held epoch');
            testCase.verifyEqual(nResolved, 0, 'IndexOnly resolved a file');
            testCase.verifyFalse(isfolder(stage), 'IndexOnly staged files');
            testCase.verifyEmpty(H(2).files, 'IndexOnly listed a folder epoch''s files');
            testCase.verifyEqual(n3, n2, 'the read after IndexOnly kept another entry: it rebuilt a probe map');
            testCase.verifyEqual({read.probemap}, {H.probemap});
        end

        function testAKeptAnswerListsAnIngestedEpochWithoutItsBodies(testCase)
            % the walk's kept row holds each held epoch's `ingested` and, for
            % an ingested one, its listed files (heldEpochs, AN INGESTED
            % EPOCH'S LISTING IS KEPT), so a read of the kept answer loads
            % no body of an ingested epoch: since [ingested epochs keep
            % their source files] each Dab epoch has two source-file bodies
            % beside its archive's, and loading them on every read kept the
            % probe read at 23.0 s against v1's 13.1 s (limit 15.4 s; run
            % 52589507533). The listing is read from bodies once, by the walk
            % (CONTROL), and the kept read lists the same files; a folder
            % epoch's bodies are still loaded and resolved.
            ing = testCase.heldEpoch('e1', {'r_e1.dat', 'a_e1.txt'});
            ing.ingestedFiles = {'channel_list.bin'};
            S = testCase.write({ing, testCase.heldEpoch('e2', {'a_e2.txt'})});
            testCase.assumeTrue(ndi.vintage.epochIndex('available', S), ...
                'this database keeps no derived rows (did2 derivedRowsAvailable)');
            cls = 'ndi.epoch.epochprobemap_daqsystem';
            P = ndi.unittest.file.TestDatabaseHeldEpochs;
            [walked, nWalk] = P.countCalls(@() ndi.vintage.heldEpochs(S, testCase.DeviceId, cls), 'recordedFiles');
            [kept, nKept] = P.countCalls(@() ndi.vintage.heldEpochs(S, testCase.DeviceId, cls), 'recordedFiles');
            fprintf(['  DENOMINATOR: 2 held epochs (1 ingested, 2 source files); bodies listed ' ...
                'by the walk %d, by the kept read %d\n'], nWalk, nKept);
            testCase.assertEqual({walked.epoch_id}, {'e1', 'e2'});
            testCase.verifyGreaterThan(nWalk, 0, 'the control: the walk did not list the ingested epoch''s bodies');
            testCase.verifyEqual(nKept, 0, 'the kept read loaded the ingested epoch''s bodies to list them');
            testCase.verifyEqual({kept.epoch_id}, {walked.epoch_id});
            testCase.verifyEqual({kept.files}, {walked.files}, 'the kept listing differs from the walk''s');
            testCase.verifyEqual([kept.ingested], [true false]);
            testCase.verifyEqual(kept(1).files, [{'epochid://e1'}; testCase.dataFiles('e1', {'a_e1.txt', 'r_e1.dat'})]);
        end

        function testAKeptReadLoadsTheEpochEntitiesWithNoSearch(testCase)
            % a read of the kept answer takes from each epoch entity only its
            % id, type and local identifier, so it reads the entities as
            % stored, by key (ndi.vintage.docsById 'RawBlocks'), not
            % rebuilt by an `or` of id tests: on Dab that search rebuilt
            % 1,579 epoch entities on every probe read, 2.07 s of the 21.6 s
            % v2 probes phase under the profiler (run 52721624692). The
            % read is the same as a walk's (CONTROL: the walk with no
            % index), and docsById is asked (the denominator).
            e1 = testCase.heldEpoch('e1', {'r_e1.dat'});
            e1.ingestedFiles = {'channel_list.bin'};
            e2 = testCase.heldEpoch('e2', {'r_e2.dat'});
            e2.ingestedFiles = {'channel_list.bin'};
            S = testCase.write({e1, e2});
            testCase.assumeTrue(ndi.vintage.epochIndex('available', S), ...
                'this database keeps no derived rows (did2 derivedRowsAvailable)');
            cls = 'ndi.epoch.epochprobemap_daqsystem';
            P = ndi.unittest.file.TestDatabaseHeldEpochs;
            first = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls);   % walks and keeps the answer
            [kept, nAsked, nSearches] = P.countChildCalls( ...
                @() ndi.vintage.heldEpochs(S, testCase.DeviceId, cls), 'docsById', 'database_search');
            walked = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls, 'UseIndex', false);
            fprintf(['  DENOMINATOR: 2 held epochs (both ingested); %d held by the first read; ' ...
                'docsById asked %d time(s) by the kept read, %d database_search call(s) from it\n'], ...
                numel(first), nAsked, nSearches);
            testCase.assertEqual({walked.epoch_id}, {'e1', 'e2'});
            testCase.assertEqual([walked.ingested], [true true]);
            testCase.verifyGreaterThan(nAsked, 0, 'the kept read did not load its epoch entities');
            testCase.verifyEqual(nSearches, 0, ...
                'the kept read rebuilt its epoch entities with a database search');
            testCase.verifyEqual({kept.epoch_id}, {walked.epoch_id});
            testCase.verifyEqual({kept.epoch_doc_id}, {walked.epoch_doc_id});
            testCase.verifyEqual({kept.files}, {walked.files});
            testCase.verifyEqual([kept.ingested], [walked.ingested]);
            testCase.verifyEqual({kept.probemap}, {walked.probemap});
        end

        function testAHeldEpochsProbeMapIsReadFromItsIndexEntry(testCase)
            % did-schema#655 build step 1: each held epoch's probe map is an
            % entry of the epoch-table index (namespace ndi.epochs.entity,
            % key '<epoch entity id>|<rig device id>'), kept by the first
            % read and read back by the next instead of being rebuilt from
            % the statements. The entry for e1 is then replaced by one
            % holding a row no statement gives: a read with the index
            % returns that row (so it was read from the entry), a read with
            % 'UseIndex', false the probe map built from the statements.
            S = testCase.write({ ...
                testCase.heldEpoch('e1', {'a_e1.txt'}), ...
                testCase.heldEpoch('e2', {'a_e2.txt'})});
            testCase.assumeTrue(ndi.vintage.epochIndex('available', S), ...
                'this database keeps no derived rows (did2 derivedRowsAvailable)');
            cls = 'ndi.epoch.epochprobemap_daqsystem';
            ns = 'ndi.epochs.entity';
            before = S.database_derived('count', ns);
            first = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls);
            after = S.database_derived('count', ns);
            again = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls);
            afterAgain = S.database_derived('count', ns);
            fprintf(['  DENOMINATOR: 2 epochs written; %d held; probe-map entries %d -> %d ' ...
                '-> %d (second read)\n'], numel(first), before, after, afterAgain);
            testCase.assertEqual({first.epoch_id}, {'e1', 'e2'});
            testCase.verifyEqual(after, before + 2, 'not one probe-map entry per held epoch');
            testCase.verifyEqual(afterAgain, after, 'the second read kept more entries: it rebuilt them');
            testCase.verifyEqual({again.probemap}, {first.probemap});
            key = ['epoch_entity_e1|' testCase.DeviceId];
            m = ndi.vintage.epochIndex('get', S, ns, cls, {key});
            testCase.assertTrue(isKey(m, key), 'no index entry for e1 under its entity and rig');
            v = m(key);
            testCase.verifyEqual(char(v.epoch_id), 'e1');
            v.has_pm = true;
            v.n = {'planted'}; v.r = 1; v.t = {'n-trode'}; v.d = {'vhspike2:ai1-4'}; v.s = {'subj'};
            ndi.vintage.epochIndex('put', S, ns, cls, {key}, {v}, {{'epoch_entity_e1'}});
            viaIndex = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls);
            built = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls, 'UseIndex', false);
            testCase.assertNumElements(viaIndex, 2);
            testCase.assertNumElements(viaIndex(1).probemap, 1, ...
                'e1''s probe map was not read from its index entry');
            testCase.verifyEqual(viaIndex(1).probemap(1).name, 'planted');
            testCase.verifyEqual(built(1).probemap, first(1).probemap, ...
                'with ''UseIndex'', false the probe map was not built from the statements');
            testCase.verifyEqual(viaIndex(2).probemap, first(2).probemap, 'e2''s entry changed');
        end

        function testAKeptV1IngestedEpochReadsItsProbeMapFromTheKeptDocument(testCase)
            % Dab's 25 epochs whose probe-map rows have no v2 home are kept
            % whole as v1 `epochfiles_ingested` documents (carry-170) and
            % have no ingestion_manifest; their bodies (an ingested archive)
            % make them epochs the walk holds too, and the walk builds them
            % no probe map. The navigator reads the kept document first and
            % leaves the epoch out of the walk, so the probe map is the kept
            % document's. That order must survive the manifest branch's
            % removal (did-schema#655): this epoch has no manifest at all.
            % The control: the walk alone holds k1 with no probe map.
            spec = testCase.heldEpoch('k1', {'r_k1.dat'});
            spec.ingestedFiles = {'channel_list.bin'};
            spec.v1ProbeMap = sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
                'bath_k1\t1\tpatch-Vm\tvhspike2:ai1\tanimal_k1@lab.org\n']);
            S = testCase.write({spec});
            cls = 'ndi.epoch.epochprobemap_daqsystem';
            walked = ndi.vintage.heldEpochs(S, testCase.DeviceId, cls, 'UseIndex', false);
            nav = testCase.navigator(S);
            et = nav.epochtable();
            fprintf('  DENOMINATOR: 1 epoch written; walk holds %d (probe map rows %d); epochs read: %s\n', ...
                numel(walked), sum(arrayfun(@(h) numel(h.probemap), walked)), strjoin({et.epoch_id}, ', '));
            testCase.assertEqual({walked.epoch_id}, {'k1'}, 'the control: the walk does not hold k1');
            testCase.assertTrue(walked(1).ingested, 'the control: k1''s archive body is not seen');
            testCase.verifyEmpty(walked(1).probemap, 'the control: the walk built k1 a probe map');
            testCase.assertEqual({et.epoch_id}, {'k1'});
            want = feval(cls, spec.v1ProbeMap);
            got = et(1).epochprobemap;
            testCase.assertNumElements(got, numel(want), ...
                'k1''s probe map is not the kept v1 document''s (the walk''s empty answer was read)');
            testCase.verifyEqual({got.name, got.devicestring, got.subjectstring}, ...
                {want.name, want.devicestring, want.subjectstring});
            testCase.verifyEqual(et(1).underlying_epochs.underlying, {'epochid://k1'}, ...
                'k1''s files are not the kept document''s');
        end
    end

    methods (Access = private)
        function spec = heldEpoch(testCase, lid, names)
            % an epoch the database will hold: its files are written in
            % the data folder, in the order given
            % statementClass: the class of the statement that owns the
            % bodies ('observation', a recording; 'manipulation', a stimulus
            % presentation); namesRig: it names the rig by
            % `acquisition_system_id`; v1ProbeMap: when not empty, the epoch
            % also has a v1 `epochfiles_ingested` kept whole, holding this
            % probe map text (no ingestion_manifest)
            spec = struct('lid', lid, 'files', {testCase.dataFiles(lid, names)}, ...
                'extraObservationFiles', {{}}, 'manifestPaths', {{}}, 'ingestedFiles', {{}}, ...
                'statementClass', 'observation', 'namesRig', true, 'v1ProbeMap', '');
            for k = 1:numel(spec.files)
                testCase.touch(spec.files{k});
            end
        end

        function files = dataFiles(testCase, lid, names)
            files = reshape(cellfun(@(n) fullfile(testCase.DataDir, lid, n), names, ...
                'UniformOutput', false), [], 1);
        end

        function files = diskEpoch(testCase, stem, names)
            % files in the session folder only (no document names them)
            files = reshape(cellfun(@(n) fullfile(testCase.SessionDir, stem, n), names, ...
                'UniformOutput', false), [], 1);
            for k = 1:numel(files)
                testCase.touch(files{k});
            end
        end

        function v1 = keptV1Ingested(testCase, lid, probemapText)
            % a v1 `epochfiles_ingested` carried whole (as migration keeps
            % Dab's 25, carry-170), in the shape NDI's ingest writes it
            % (ndi.unittest.vintage.TestTiedRigExtent ingestedRaw). It names
            % the rig's device by `acquisition_system_id`, which
            % ndi.vintage.ingestedQuery finds as it finds the navigator id
            % a kept Dab document names by `filenavigator_id`.
            v1 = struct();
            v1.document_class = struct( ...
                'definition',         '$NDIDOCUMENTPATH/ingestion/epochfiles_ingested.json', ...
                'validation',         '$NDISCHEMAPATH/ingestion/epochfiles_ingested_schema.json', ...
                'class_name',         'epochfiles_ingested', ...
                'property_list_name', 'epochfiles_ingested', ...
                'class_version',      1, ...
                'superclasses',       struct('definition', '$NDIDOCUMENTPATH/base.json'));
            v1.depends_on = struct('name', 'acquisition_system_id', 'value', testCase.DeviceId);
            v1.base = struct('id', char(ndi.ido.unique_id()), 'session_id', testCase.Sid, ...
                'name', '', 'datestamp', '2024-03-23T13:47:40.237Z');
            v1.epochfiles_ingested = struct('epoch_id', lid, ...
                'files', {{['epochid://' lid]}}, 'epochprobemap', probemapText);
        end

        function m = oldShapeManifest(testCase, epochDocId, paths)
            % an `ingestion_manifest` in the flat shape migration wrote it
            % (did2.build.document on the schema before did-schema#704
            % retired the class), as an already-migrated database holds it:
            % the envelope, the root `document` fields, its two edges (the
            % rig's device and the epoch entity) and `file_paths`. It is
            % written here rather than built, so it does not need the class
            % in the loaded schema set; NDI's readers (ndi.vintage.
            % ingestedEpochs, ndi.vintage.manifestFiles) still read it.
            dt = datetime('now', 'TimeZone', 'UTC');
            dt.Format = 'yyyy-MM-dd''T''HH:mm:ss.SSS''Z''';
            m = struct();
            m.document_class = struct( ...
                'class_name',     'ingestion_manifest', ...
                'class_version',  '2.0.0', ...
                'superclasses',   struct('class_name', 'document', 'class_version', '1.0.0'), ...
                'schema_version', did2.schema.v2Stamp());
            m.depends_on = struct( ...
                'name',        {'acquisition_system_id', 'epoch_id'}, ...
                'document_id', {testCase.DeviceId, epochDocId});
            m.id = char(ndi.ido.unique_id());
            m.document_creation_timestamp = char(string(dt));
            m.version = 1;
            m.file_paths = reshape(paths, 1, []);
        end

        function nav = navigator(testCase, S)
            nav = ndi.file.navigator.stems(S, testCase.Patterns, ...
                'ndi.epoch.epochprobemap_daqsystem', '').withDevice(testCase.DeviceId);
        end

        function S = write(testCase, specs)
            sid = testCase.Sid;
            T = @(node) ndi.setup.V2.registeredTerm(node);
            O = {'SessionId', sid, 'Validate', false};
            rig = ndi.setup.V2.entityDocuments('device', struct('name', 'rig1'), struct(), 'SessionId', sid);
            testCase.DeviceId = char(ndi.document.idOf(rig{1}));
            docs = {rig{1}};
            epochType = did2.convert.registeredTerm( ...
                did2.build.vocabulary('entity_type', 'epoch'), 'recording epoch');
            fileField = ndi.v2.flatFieldName('data_body', 'filename');
            for s = 1:numel(specs)
                sp = specs{s};
                epochDocId = ['epoch_entity_' sp.lid];
                epoch = did2.build.document('entity', ...
                    struct(ndi.v2.flatFieldName('entity', 'type'), epochType, 'local_identifier', sp.lid), ...
                    'Id', epochDocId, O{:});
                anchor = did2.convert.epochDuringTime(epochDocId, sid);
                docs = [docs, {epoch, anchor}, ndi.setup.V2.epochSessionLink(epoch, sid)]; %#ok<AGROW>
                groups = {sp.files};
                if ~isempty(sp.extraObservationFiles)
                    groups{end+1} = testCase.dataFiles(sp.lid, sp.extraObservationFiles); %#ok<AGROW>
                    for k = 1:numel(groups{end})
                        testCase.touch(groups{end}{k});
                    end
                end
                for g = 1:numel(groups)
                    rigOpt = {};
                    if sp.namesRig
                        rigOpt = {'AcquisitionSystemId', testCase.DeviceId};
                    end
                    if strcmp(sp.statementClass, 'manipulation')
                        % a stimulus presentation: NCIT:C41210 "Stimulus",
                        % method OBI:0000807 "presentation of stimulus", as
                        % stimulusPresentationToItem writes it
                        obs = did2.build.statement('manipulation', 'subject_test', T('NCIT:C41210'), [], ...
                            'DataBody', true, 'Method', T('OBI:0000807'), rigOpt{:}, ...
                            'TimeReferenceIds', {ndi.document.idOf(anchor)}, O{:}, 'ValueKind', 'velocity');
                    else
                        obs = did2.build.statement('observation', 'subject_test', T('PATO:0000008'), [], ...
                            'DataBody', true, rigOpt{:}, ...
                            'TimeReferenceIds', {ndi.document.idOf(anchor)}, O{:}, 'ValueKind', 'velocity');
                    end
                    docs{end+1} = obs; %#ok<AGROW>
                    obsId = char(ndi.document.idOf(obs));
                    for k = 1:numel(groups{g})
                        docs{end+1} = testCase.body(obsId, groups{g}{k}, false, fileField, O); %#ok<AGROW>
                    end
                    if g == 1
                        for k = 1:numel(sp.ingestedFiles)
                            f = fullfile(testCase.Dir, 'to_ingest', sp.lid, sp.ingestedFiles{k});
                            testCase.touch(f);
                            docs{end+1} = testCase.body(obsId, f, true, fileField, O); %#ok<AGROW>
                        end
                    end
                end
                if ~isempty(sp.manifestPaths)
                    docs{end+1} = testCase.oldShapeManifest(epochDocId, sp.manifestPaths); %#ok<AGROW>
                end
                if ~isempty(sp.v1ProbeMap)
                    docs{end+1} = testCase.keptV1Ingested(sp.lid, sp.v1ProbeMap); %#ok<AGROW>
                end
            end
            S = ndi.setup.V2.createSession(testCase.SessionDir, 'held epochs', ...
                'SessionId', sid, 'Documents', docs, 'Validate', false);
        end
    end

    methods (Static)
        function [out, nParent, nChild] = countChildCalls(f, parent, child)
            % F's output, the calls it made to functions whose name ends in
            % PARENT, and the calls those made to functions whose name ends
            % in CHILD (the profiler)
            profile('clear');
            profile('on');
            c = onCleanup(@() profile('off'));
            out = f();
            profile('off');
            info = profile('info');
            ft = info.FunctionTable;
            names = {ft.FunctionName};
            hit = find(endsWith(names, parent));
            nParent = sum([ft(hit).NumCalls]);
            nChild = 0;
            for i = hit
                ch = ft(i).Children;
                for j = 1:numel(ch)
                    if endsWith(names{ch(j).Index}, child)
                        nChild = nChild + ch(j).NumCalls;
                    end
                end
            end
        end

        function [out, n] = countCalls(f, name)
            % F's output, and the calls it made to functions whose name ends
            % in NAME (the profiler)
            profile('clear');
            profile('on');
            c = onCleanup(@() profile('off'));
            out = f();
            profile('off');
            info = profile('info');
            names = {info.FunctionTable.FunctionName};
            hit = endsWith(names, name);
            n = sum([info.FunctionTable(hit).NumCalls]);
        end

        function [out, n] = countResolves(f)
            % F's output, and the ndi.session/database_existbinarydoc calls
            % it made (the profiler, as ndi.unittest.vintage.TestIngestedReadsBatched
            % counts searches)
            profile('clear');
            profile('on');
            c = onCleanup(@() profile('off'));
            out = f();
            profile('off');
            info = profile('info');
            names = {info.FunctionTable.FunctionName};
            hit = endsWith(names, 'database_existbinarydoc');
            n = sum([info.FunctionTable(hit).NumCalls]);
        end

        function removeIf(d)
            % teardown: remove folder D if it is there
            if isfolder(d)
                rmdir(d, 's');
            end
        end
    end

    methods (Static, Access = private)
        function b = body(ownerId, file, ingest, fileField, O)
            [~, n, x] = fileparts(file);
            fmt = ndi.setup.V2.registeredTerm('EDAM:format_2333');   % Binary format
            if strcmpi(x, '.txt')
                fmt = ndi.setup.V2.registeredTerm('EDAM:format_2330');   % Textual format
            elseif strcmpi(x, '.tsv')
                fmt = ndi.setup.V2.registeredTerm('EDAM:format_3475');   % TSV
            end
            b = did2.build.opaqueBody(ownerId, fmt, 'Fields', struct(fileField, [n x]), O{:});
            b = ndi.setup.V2.attachFile(b, 'body_data_0', file, 'Ingest', ingest);
        end

        function touch(f)
            d = fileparts(f);
            if ~isfolder(d)
                mkdir(d);
            end
            fid = fopen(f, 'w');
            if endsWith(f, '.tsv')
                % a tab-separated stimulus table (ndi.daq.metadatareader)
                fprintf(fid, 'stimid\tcontrast\n1\t0.5\n2\t1\n');
            else
                [~, n, x] = fileparts(f);
                fwrite(fid, uint8([n x]));   % its own name, to tell the files apart
            end
            fclose(fid);
        end
    end
end
