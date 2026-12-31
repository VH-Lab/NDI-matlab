classdef TestNativeIngestMetadata < matlab.unittest.TestCase
%TESTNATIVEINGESTMETADATA The native v2 ingest never drops a rig's metadata files in silence.
%
%   VH-Lab/NDI-matlab#1270 (audit of 2026-12-31, "Left" item 1). In a v2
%   session ndi.daq.system/ingest of an mfdaq rig goes to ingestV2, then
%   ndi.v2.writer.epochSync 'Ingest', then ndi.v2.ingest.epochData, which
%   reads only the rig's ndi.daq.reader.mfdaq. NDI's v1 ingest also stores
%   each metadata reader's file with every epoch
%   (ndi.daq.fun.ingestEpochDocuments: a daqmetadatareader_epochdata_ingested
%   document per reader per epoch). Before this test, the native ingest
%   wrote the epoch and skipped those files with no word.
%
%   Their v2 home is decided only for migrated data: an opaque_body of the
%   epoch's stimulus-presentation manipulation ([ingested stimulus file is a
%   body of the presentation], Jess Haley, 2026-10-26, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md;
%   ndi.migrate.internal.ingestedStimulusBodies). A native ingest has no
%   such manipulation (ndi.v2.writer.decodeStimuli makes it later), so the
%   shape is not decided, and the ingest REFUSES the rig and writes
%   nothing.
%
%   The rig: NDI's Intan example epoch in a v2 session
%   (ndi.setup.V2.createSession), built from its file formats
%   (ndi.daq.rigFromFormats): Intan RHD, NDI epoch probe map, and a NewStim
%   stimulus record (ndi.daq.metadatareader.NewStimStims reads it). The
%   stimulus file is never opened: the refusal comes first. Filtered when
%   did2.build, a v2 schema with `entity`, did2.convert.recordingModality,
%   mksqlite or NDI's example data is missing.

    properties (Constant)
        IntanFile = 'Intan_160317_125049_short.rhd'
        Subject = 'anteater27@nosuchlab.org'
    end

    properties
        Dir
        Session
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
            stem = 'Intan_160317_125049_short';
            fid = fopen(fullfile(root, [stem '.epochprobemap.ndi']), 'wt');
            fprintf(fid, 'name\treference\ttype\tdevicestring\tsubjectstring\n');
            fprintf(fid, 'ctx\t1\tn-trode\tintan1:ai1\t%s\n', testCase.Subject);
            fclose(fid);
            % the stimulus record is never read (the refusal comes first)
            fid = fopen(fullfile(root, [stem '.stims.mat']), 'w');
            fwrite(fid, 'not read');
            fclose(fid);
            S = ndi.setup.V2.createSession(root, 'exp1');
            testCase.assertTrue(S.writesV2(), 'createSession did not make a v2 session');
            formats = {struct('node', 'EMPTY:0000549', 'name', 'Intan RHD format'), ...
                struct('node', 'EMPTY:0000552', 'name', 'NDI epoch probe map format'), ...
                struct('node', 'EMPTY:0000585', 'name', 'NewStim stimulus record MAT layout')};
            patterns = {'(.+)\.rhd', '(.+)\.epochprobemap\.ndi', '(.+)\.stims\.mat'};
            S.daqsystem_add(ndi.daq.rigFromFormats(S, 'intan1', formats, patterns));
            sub = ndi.subject(testCase.Subject, '');
            S.database_add(sub.newdocument(S));
            testCase.Session = S;
        end
    end

    methods (Test)
        function testTheRigHasAMetadataReader(testCase)
            % the premise: the rig read back from the session has the
            % metadata reader, and its epoch is not ingested
            rig = testCase.Session.daqsystem_load('name', 'intan1');
            testCase.assertNotEmpty(rig, 'the rig is not in the session');
            if iscell(rig), rig = rig{1}; end
            testCase.assertTrue(isa(rig.daqreader, 'ndi.daq.reader.mfdaq'), ...
                'the native ingest is for an mfdaq rig');
            fprintf('  DENOMINATOR: %d metadata reader(s): %s\n', numel(rig.daqmetadatareader), ...
                strjoin(cellfun(@class, rig.daqmetadatareader, 'UniformOutput', false), ', '));
            testCase.verifyNumElements(rig.daqmetadatareader, 1);
            testCase.verifyClass(rig.daqmetadatareader{1}, 'ndi.daq.metadatareader.NewStimStims');
            et = rig.epochtable();
            testCase.verifyNumElements(et, 1);
            testCase.verifyFalse(logical(ndi.file.navigator.isingested(et(1).underlying_epochs(1).underlying)));
        end

        function testIngestRefusesAndWritesNothing(testCase)
            S = testCase.Session;
            n = numel(S.database_search(ndi.query('base.id', 'regexp', '(.*)', '')));
            try
                S.ingest('ShowProgress', false);
                testCase.verifyFail(['the native ingest of a rig with a metadata reader ' ...
                    'raised no error: its metadata file was dropped']);
            catch ME
                testCase.verifyEqual(ME.identifier, 'ndi:daq:system:ingestV2Refused', ME.message);
                testCase.verifyTrue(contains(ME.message, 'metadata reader'), ME.message);
                testCase.verifyTrue(contains(ME.message, 'ndi.daq.metadatareader.NewStimStims'), ...
                    ME.message);
            end
            testCase.verifyEmpty(S.database_search(ndi.v2.isaQuery('sampled_body')), ...
                'the refused ingest wrote a channel-group body');
            testCase.verifyEmpty(S.database_search(ndi.query('', 'isa', ...
                'daqmetadatareader_epochdata_ingested', '')), ...
                'a v1 daqmetadatareader_epochdata_ingested document was written into the v2 session');
            testCase.verifyNumElements(S.database_search(ndi.query('base.id', 'regexp', '(.*)', '')), n, ...
                'the refused ingest wrote documents');
        end

        function testEpochSyncReportsTheRefusal(testCase)
            S = testCase.Session;
            n = numel(S.database_search(ndi.query('base.id', 'regexp', '(.*)', '')));
            r = ndi.v2.writer.epochSync(S, S.id(), 'Source', S, 'Ingest', true, 'By', 'tester');
            testCase.assertNumElements(r.refusals, 1, 'one refusal for the one rig');
            testCase.verifyEqual(r.refusals(1).code, 'metadata not ingested');
            testCase.verifyEqual(r.refusals(1).value, 'intan1');
            testCase.verifyFalse(r.committed);
            testCase.verifyEmpty(r.ingest, 'no epoch was read');
            testCase.verifyNumElements(S.database_search(ndi.query('base.id', 'regexp', '(.*)', '')), n);
        end

        function testEpochSyncWithoutIngestIsUnchanged(testCase)
            % the refusal is the ingest's: epoch sync alone writes the epoch,
            % its stimulus file a body by location as any epoch file
            S = testCase.Session;
            r = ndi.v2.writer.epochSync(S, S.id(), 'Source', S, 'By', 'tester');
            testCase.verifyEmpty(r.refusals, 'the sync without ingest was refused');
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual([r.sync.rigs, r.sync.epochs, r.sync.files, r.sync.placed], [1, 1, 3, 3]);
        end
    end
end
