classdef TestRigMatchingAfterEpochSync < matlab.unittest.TestCase
%TESTRIGMATCHINGAFTEREPOCHSYNC Rig matching proposes the clock_alignment of two rigs epoch sync wrote.
%
%   VH-Lab/NDI-matlab#1538 (comment of 2026-12-31, "Left" items 1 and 2):
%   no test ran rig matching (ndi.v2.writer.rigMatching) on epochs written
%   by epoch sync (ndi.v2.writer.epochSync), and the comment asked whether
%   the two agree on a rig's key: rig matching took a rig's device from
%   ndi.file.navigator/acquisitionSystemId, which is '' for a plain
%   ndi.file.navigator and for an ndi.file.navigator.stems built in code,
%   while epoch sync writes each epoch's time with the DAQ system's id()
%   as its clock owner. Both read the rigs from the session
%   (daqsystem_load), and a v2 session's rigs come back as stated rigs
%   (ndi.daq.statedRigs), whose navigator names the device and whose id()
%   is the device's; testEpochSyncKeysEachRigByTheKeyRigMatchingReads
%   prints both. Rig matching now keys a rig by the system's id(), as
%   epoch sync does (the device's id: ndi.daq.system/statedDocuments), so
%   the two agree by construction.
%
%   The session is a v2 session (ndi.setup.V2.createSession) holding NDI's
%   Intan example file, read by two rigs at once:
%     intan1  a plain ndi.file.navigator ('#.rhd', '#.epochprobemap.ndi'),
%             set up as TestEpochSync and TestNativeIngest set it up: the
%             parent
%     intan2  an ndi.file.navigator.stems built in code from its formats
%             (ndi.daq.rigFromFormats, no ids given): Intan RHD, NDI epoch
%             probe map and a "linear clock mapping text format" file, the
%             child, whose sync file maps its time onto intan1's
%   and one "temporally aligned with" relation (EMPTY:0000440) from intan2's
%   device to intan1's, its method the synchronization file technique
%   (EMPTY:0000558) with one shared file ("minimum matching file paths",
%   EMPTY:0000431), as the migration writes a v1 filefind rule
%   (DID-matlab migrators_j.syncrule). Epoch sync writes both rigs' epochs;
%   rig matching then proposes one clock_alignment row, from intan2's epoch
%   time to intan1's, with the sync file's shift and scale, and the row
%   plans with no refusal. Nothing is committed.
%
%   THE STEMS. intan2's patterns give the shared .rhd the stem
%   'Intan_160317_125049' and intan1's give it 'Intan_160317_125049_short',
%   so the two rigs' epochs have different local identifiers: two rigs
%   whose epochs had one stem would give epoch sync the same epoch twice,
%   which ndi.v2.writer.epochRows refuses ('duplicate'). That case is
%   reported on #1538 and not tested here.
%
%   Filtered when mksqlite, did2.build, a v2 schema with `entity`,
%   did2.convert.recordingModality or NDI's example data is missing.

    properties (Constant)
        IntanFile = 'Intan_160317_125049_short.rhd'
        Subject = 'anteater27@nosuchlab.org'
        Shift = 0.25
        Scale = 1.0001
    end

    properties
        Dir
        Session
        SyncFile
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.convert.recordingModality')), ...
                'did2.convert.recordingModality is not on the path (DID-matlab #780)');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            testCase.assumeTrue(isfile(fullfile(ndi.common.PathConstants.ExampleDataFolder, ...
                'exp1_eg_saved', testCase.IntanFile)), 'NDI''s Intan example file is not here');
        end
    end

    methods (TestMethodSetup)
        function makeSession(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
            root = testCase.Dir;
            copyfile(fullfile(ndi.common.PathConstants.ExampleDataFolder, 'exp1_eg_saved', ...
                testCase.IntanFile), root);
            writeText(fullfile(root, 'Intan_160317_125049_short.epochprobemap.ndi'), ...
                sprintf('name\treference\ttype\tdevicestring\tsubjectstring\nctx\t1\tn-trode\tintan1:ai1\t%s\n', ...
                testCase.Subject));
            writeText(fullfile(root, 'Intan_160317_125049.probemap2.txt'), ...
                sprintf('name\treference\ttype\tdevicestring\tsubjectstring\nctx2\t1\tn-trode\tintan2:ai1\t%s\n', ...
                testCase.Subject));
            testCase.SyncFile = fullfile(root, 'Intan_160317_125049.sync.txt');
            writeText(testCase.SyncFile, sprintf('%g %g\n', testCase.Shift, testCase.Scale));
            S = ndi.setup.V2.createSession(root, 'exp1');
            testCase.assertTrue(S.writesV2(), 'createSession did not make a v2 session');
            nav = ndi.file.navigator(S, {'#.rhd', '#.epochprobemap.ndi'}, ...
                'ndi.epoch.epochprobemap_daqsystem', {'(.*)epochprobemap.ndi'});
            S.daqsystem_add(ndi.daq.system.mfdaq('intan1', nav, ndi.daq.reader.mfdaq.intan()));
            formats = {struct('node', 'EMPTY:0000549', 'name', 'Intan RHD format'), ...
                struct('node', 'EMPTY:0000552', 'name', 'NDI epoch probe map format'), ...
                struct('node', 'EMPTY:0000555', 'name', 'linear clock mapping text format')};
            patterns = {'(.+)_short\.rhd', '(.+)\.probemap2\.txt', '(.+)\.sync\.txt'};
            built = ndi.daq.rigFromFormats(S, 'intan2', formats, patterns);
            % the stems case of #1538: built in code, its navigator names no device
            testCase.verifyEmpty(built.filenavigator.acquisitionSystemId(), ...
                'a stems navigator built in code with no ids names no device');
            S.daqsystem_add(built);
            sub = ndi.subject(testCase.Subject, '');
            S.database_add(sub.newdocument(S));
            testCase.Session = S;
        end
    end

    methods (Test)
        function testEpochSyncKeysEachRigByTheKeyRigMatchingReads(testCase)
            % what epoch sync writes a rig's times under (the system's id)
            % is the id rig matching reads, and a device the session states
            S = testCase.Session;
            rows = ndi.daq.rigFileFormats(S);
            testCase.assertNotEmpty(rows, 'the session states no rig file kinds');
            devices = unique({rows.device_id});
            testCase.verifyNumElements(devices, 2, 'two rig devices');
            for name = {'intan1', 'intan2'}
                rig = S.daqsystem_load('name', name{1});
                testCase.assertNotEmpty(rig, sprintf('rig %s is not in the session', name{1}));
                if iscell(rig), rig = rig{1}; end
                fprintf('  rig %s: id %s, navigator %s, acquisitionSystemId ''%s''\n', name{1}, ...
                    char(rig.id()), class(rig.filenavigator), char(rig.filenavigator.acquisitionSystemId()));
                testCase.verifyTrue(any(strcmp(devices, char(rig.id()))), ...
                    sprintf('rig %s''s id is not a rig device of the session', name{1}));
                % the navigator of a rig read back names the same device
                testCase.verifyEqual(char(rig.filenavigator.acquisitionSystemId()), char(rig.id()), ...
                    sprintf('rig %s read back: its navigator names another device', name{1}));
            end
        end

        function testRigMatchingProposesTheClockAlignment(testCase)
            S = testCase.Session;
            intan1 = loadRig(S, 'intan1');
            intan2 = loadRig(S, 'intan2');
            r = ndi.v2.writer.epochSync(S, S.id(), 'Source', S, 'By', 'tester');
            fprintf('  DENOMINATOR: %d rig(s), %d epoch(s), %d file(s) inspected; %d placed\n', ...
                r.sync.rigs, r.sync.epochs, r.sync.files, r.sync.placed);
            testCase.assertEmpty(r.refusals, 'the epoch sync was refused');
            testCase.assertTrue(r.committed);
            testCase.verifyEqual([r.sync.rigs, r.sync.epochs], [2, 2]);
            testCase.verifyEmpty(r.sync.unplaced);
            % the rigs' relation, as the migration writes a filefind rule
            sid = char(S.id());
            rel = did2.build.directedRelation(char(intan2.id()), char(intan1.id()), ...
                did2.convert.registeredTerm('EMPTY:0000440', 'temporally aligned with'), ...
                'Method', did2.convert.registeredTerm('EMPTY:0000558', ...
                    'synchronization file clock alignment'), ...
                'MethodParameters', did2.build.list(did2.build.parameter( ...
                    did2.convert.registeredTerm('EMPTY:0000431', 'minimum matching file paths'), ...
                    'Count', 1)), ...
                'SessionId', sid);
            if isa(rel, 'did2.document'), rel = rel.toStruct(); end
            S.database_add(ndi.document(rel));
            relId = char(ndi.document.idOf(rel));
            n = numel(S.database_search(ndi.query('base.id', 'regexp', '(.*)', '')));

            P = ndi.v2.writer.rigMatching(S);
            rep = P.report;
            fprintf(['  DENOMINATOR: %d DAQ system(s), %d relation(s), %d rig epoch(s); ' ...
                'epoch times found %d, missing %d, several %d; no device: %s\n'], ...
                rep.rigs.daq_systems, rep.relations, rep.rig_epochs, rep.epoch_times.found, ...
                rep.epoch_times.missing, rep.epoch_times.several, strjoin(rep.rigs.no_device, ', '));
            testCase.verifyEqual(rep.rigs.daq_systems, 2);
            testCase.verifyEmpty(rep.rigs.no_device, 'a rig was read as naming no device');
            testCase.verifyEqual(rep.relations, 1);
            testCase.verifyEqual(rep.sync_file, 1);
            testCase.verifyEqual(rep.rig_epochs, 2);
            testCase.verifyEqual(rep.epoch_times.found, 2, 'each rig epoch has its one time');
            testCase.verifyEqual([rep.pairs, rep.matched], [1, 1], 'the epochs share the .rhd');
            testCase.verifyEmpty(rep.not_proposed);
            testCase.assertEqual(rep.proposed, 1, 'one clock_alignment is proposed');
            testCase.assertNumElements(P.parts, 1);
            % the row: intan2's epoch time onto intan1's, under the relation
            kid = P.rig_epochs(strcmp({P.rig_epochs.device}, char(intan2.id())));
            par = P.rig_epochs(strcmp({P.rig_epochs.device}, char(intan1.id())));
            testCase.assertNumElements(kid, 1);
            testCase.assertNumElements(par, 1);
            testCase.verifyTrue(any(strcmp(kid.files, testCase.SyncFile)), 'the child epoch has the sync file');
            main = P.parts(1).rows(1);
            testCase.verifyEqual(main.cells(1, 2:5), {kid.time_id, par.time_id, relId, 1});
            for t = {kid.time_id, par.time_id}
                c = ndi.v2.timeClock(S.database_read_id(t{1}));
                testCase.verifyTrue(c.ok);
                testCase.verifyEqual(c.clock, 'dev_local_time');
            end
            coef = P.parts(1).rows(2);
            testCase.verifyEqual(coef.cells(:, 3)', {'intercept', 'slope'});
            testCase.verifyEqual([coef.cells{:, 4}], [testCase.Shift, testCase.Scale], 'AbsTol', 1e-12);
            % it plans, and nothing is committed
            plan = ndi.v2.writer.run(S, P.parts, 'Preview', true, 'By', 'tester');
            testCase.verifyEmpty(plan.refusals, 'the proposed row does not plan');
            testCase.verifyEqual(plan.outcomes.create, 1);
            testCase.verifyEmpty(S.database_search(ndi.v2.isaQuery('clock_alignment')), ...
                'rig matching committed a clock_alignment');
            testCase.verifyNumElements(S.database_search(ndi.query('base.id', 'regexp', '(.*)', '')), n);
        end
    end
end

function rig = loadRig(S, name)
rig = S.daqsystem_load('name', name);
if iscell(rig), rig = rig{1}; end
end

function writeText(f, t)
fid = fopen(f, 'w');
fwrite(fid, t);
fclose(fid);
end
