classdef TestNativeIngest < matlab.unittest.TestCase
%TESTNATIVEINGEST The native v2 ingest reads back as NDI's v1 ingest does.
%
%   VH-Lab/NDI-matlab#1270; [ingest writes v2 directly] (Jess Haley,
%   2026-11-17), [ingest writes no v1 ingested document] (2026-11-01) and
%   [V2 ingest is one sampled body per channel group] (2026-10-29),
%   did-schema docs/plans/did_v2_go_forward_class_audit.md.
%
%   NDI's example Intan file is ingested twice:
%     V1  a v1 session (ndi.session.dir), ingested by ndi.session/ingest
%         (ndi.daq.reader.mfdaq/ingest_epochfiles: the v1
%         daqreader_mfdaq_epochdata_ingested document)
%     V2  a v2 session (ndi.setup.V2.createSession), ingested by the same
%         call, which in a v2 session is the native ingest
%         (ndi.daq.system/ingestV2, ndi.v2.writer.epochSync 'Ingest')
%   and in each the .rhd is then DELETED, so every read goes through the
%   ingested path. Read through the acquisition system (the channel list,
%   the sample rate, every sample of the analog, auxiliary and digital
%   groups, the time channel) and through the probe (readtimeseries), the
%   two give the same channels, samples and times, as
%   ndi.unittest.migrate.TestReadTimeseriesEquivalence checks a migrated
%   ingest.

    properties (Constant)
        IntanFile = 'Intan_160317_125049_short.rhd'
        Subject = 'anteater27@nosuchlab.org'
    end

    properties
        V1
        V2
    end

    methods (TestClassSetup)
        function ingestBoth(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.convert.recordingModality')), ...
                'did2.convert.recordingModality is not on the path (DID-matlab #780)');
            testCase.assumeTrue(~isempty(which('ndi.compress.compress_ephys')), ...
                'NDI-compress is not on the path (ingest needs it)');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            testCase.assumeTrue(isfile(fullfile(ndi.common.PathConstants.ExampleDataFolder, ...
                'exp1_eg_saved', testCase.IntanFile)), 'NDI''s Intan example file is not here');
            P = ndi.unittest.migrate.TestReadTimeseriesEquivalence;
            root1 = tempname;
            mkdir(root1);
            testCase.addTeardown(@() P.removeDir(root1));
            testCase.V1 = testCase.v1Ingest(root1);
            root2 = tempname;
            mkdir(root2);
            testCase.addTeardown(@() P.removeDir(root2));
            testCase.V2 = testCase.v2Ingest(root2);
        end
    end

    methods (Test)
        function testNoV1IngestedDocumentIsWritten(testCase)
            r = testCase.V2;
            testCase.assertEmpty(r.setupError, ['the v2 ingest raised: ' r.setupError]);
            testCase.verifyEmpty(r.v1Archives, ...
                'a v1 daqreader_mfdaq_epochdata_ingested document was written into the v2 session');
            fprintf('  DENOMINATOR: %d sampled body(ies) in the v2 session; series: %s\n', ...
                numel(r.series), strjoin(r.series, ', '));
            for want = {'ai_group1_seg.nbf_#', 'ax_group1_seg.nbf_#', 'di_group1_seg.nbf_#'}
                testCase.verifyTrue(any(strcmp(r.series, want{1})), ...
                    sprintf('no sampled body holds the series %s', want{1}));
            end
            testCase.verifyTrue(logical(r.isIngested), ...
                'the v2 session''s epoch is not on the ingested path after the native ingest');
        end

        function testChannelsAndSamplesAreTheV1Ones(testCase)
            a = testCase.V1;
            b = testCase.V2;
            testCase.assertEmpty(a.setupError, ['the v1 ingest raised: ' a.setupError]);
            testCase.assertEmpty(b.setupError, ['the v2 ingest raised: ' b.setupError]);
            P = ndi.unittest.migrate.TestReadTimeseriesEquivalence;
            for f = {'channels', 'samplerate', 'ai', 'ax', 'di'}
                x = a.dev.(f{1});
                y = b.dev.(f{1});
                fprintf('  intan1 %s\n    v1 ingest: %s\n    v2 ingest: %s\n', f{1}, ...
                    P.describeValue(x), P.describeValue(y));
                testCase.assertEmpty(x.err, sprintf('v1 ingested %s raised: %s', f{1}, x.err));
                testCase.assertNotEmpty(x.value, sprintf('v1 ingested %s is empty', f{1}));
                testCase.verifyEmpty(y.err, sprintf('natively ingested %s raised: %s', f{1}, y.err));
                testCase.verifyEqual(y.value, x.value, sprintf( ...
                    'the natively ingested %s differs from the v1 ingest', f{1}));
            end
        end

        function testTimeChannelIsTheV1One(testCase)
            a = testCase.V1;
            b = testCase.V2;
            testCase.assertEmpty(a.setupError, ['the v1 ingest raised: ' a.setupError]);
            testCase.assertEmpty(b.setupError, ['the v2 ingest raised: ' b.setupError]);
            x = a.dev.time;
            y = b.dev.time;
            testCase.assertEmpty(x.err, ['v1 ingested time channel raised: ' x.err]);
            testCase.assertNotEmpty(x.value, 'the v1 ingested time channel is empty');
            testCase.verifyEmpty(y.err, ['natively ingested time channel raised: ' y.err]);
            sr = a.dev.samplerate.value;
            tol = max(1e-9, 1e-6 / sr);   % as the second pass checks even spacing
            testCase.verifyEqual(y.value, x.value, 'AbsTol', tol, ...
                'the natively ingested time channel differs from the v1 ingest');
        end

        function testReadTimeseriesIsTheV1One(testCase)
            a = testCase.V1;
            b = testCase.V2;
            testCase.assertEmpty(a.setupError, ['the v1 ingest raised: ' a.setupError]);
            testCase.assertEmpty(b.setupError, ['the v2 ingest raised: ' b.setupError]);
            P = ndi.unittest.migrate.TestReadTimeseriesEquivalence;
            x = a.read.ctx;
            y = b.read.ctx;
            fprintf('  ctx readtimeseries\n    v1 ingest: %s\n    v2 ingest: %s\n', ...
                P.describe(x), P.describe(y));
            testCase.assertEmpty(x.err, ['v1 ingested readtimeseries raised: ' x.err]);
            testCase.verifyEmpty(y.err, ['natively ingested readtimeseries raised: ' y.err]);
            testCase.verifyEqual(size(y.data), size(x.data));
            testCase.verifyEqual(y.data, x.data, 'the samples differ');
            sr = a.dev.samplerate.value;
            testCase.verifyEqual(y.t, x.t, 'AbsTol', max(1e-9, 1e-6 / sr), 'the times differ');
        end

        function testASecondIngestWritesNothing(testCase)
            b = testCase.V2;
            testCase.assertEmpty(b.setupError, ['the v2 ingest raised: ' b.setupError]);
            testCase.verifyEqual(b.secondIngestDocs, b.docs, ...
                'a second ingest of an ingested epoch wrote documents');
        end
    end

    methods (Static)
        function R = v1Ingest(root)
            P = ndi.unittest.migrate.TestReadTimeseriesEquivalence;
            R = struct('setupError', '');
            try
                P.buildIntanSession(root);
                S = ndi.session.dir(root);
                [ok, msg] = S.ingest('ShowProgress', false);
                assert(logical(ok), 'ingest failed: %s', msg);
                delete(fullfile(root, P.IntanFile));
                S.cache.clear();
                et = P.theProbe(S).epochtable();
                assert(~isempty(et), 'the v1 probe has no epochs after the .rhd was removed');
                R.dev = P.readDevice(S, et(1).epoch_id);
                R.read = P.readAll(S, et(1).epoch_id, {'ctx'});
            catch ME
                R.setupError = P.errorText(ME);
            end
        end

        function R = v2Ingest(root)
            P = ndi.unittest.migrate.TestReadTimeseriesEquivalence;
            R = struct('setupError', '', 'v1Archives', {{}}, 'series', {{}}, 'isIngested', false, ...
                'docs', NaN, 'secondIngestDocs', NaN);
            try
                copyfile(fullfile(ndi.common.PathConstants.ExampleDataFolder, 'exp1_eg_saved', ...
                    P.IntanFile), root);
                fid = fopen(fullfile(root, 'Intan_160317_125049_short.epochprobemap.ndi'), 'wt');
                fprintf(fid, 'name\treference\ttype\tdevicestring\tsubjectstring\n');
                fprintf(fid, 'ctx\t1\tn-trode\tintan1:ai1\t%s\n', ...
                    ndi.unittest.v2.writer.TestNativeIngest.Subject);
                fclose(fid);
                S = ndi.setup.V2.createSession(root, 'exp1');
                assert(S.writesV2(), 'createSession did not make a v2 session');
                nav = ndi.file.navigator(S, {'#.rhd', '#.epochprobemap.ndi'}, ...
                    'ndi.epoch.epochprobemap_daqsystem', {'(.*)epochprobemap.ndi'});
                S.daqsystem_add(ndi.daq.system.mfdaq('intan1', nav, ndi.daq.reader.mfdaq.intan()));
                sub = ndi.subject(ndi.unittest.v2.writer.TestNativeIngest.Subject, '');
                S.database_add(sub.newdocument(S));
                [ok, msg] = S.ingest('ShowProgress', false);
                assert(logical(ok), 'ingest failed: %s', msg);
                arch = S.database_search(ndi.query('', 'isa', 'daqreader_mfdaq_epochdata_ingested', ''));
                R.v1Archives = cellfun(@(d) d.document_properties, arch, 'UniformOutput', false);
                bodies = S.database_search(ndi.v2.isaQuery('sampled_body'));
                R.series = cellfun(@(d) char(ndi.v2.blockOf(d.document_properties, 'data_body', ...
                    'filename', '')), bodies, 'UniformOutput', false);
                R.docs = numel(S.database_search(ndi.query('base.id', 'regexp', '(.*)', '')));
                [ok, msg] = S.ingest('ShowProgress', false);
                assert(logical(ok), 'the second ingest failed: %s', msg);
                R.secondIngestDocs = numel(S.database_search(ndi.query('base.id', 'regexp', '(.*)', '')));
                delete(fullfile(root, P.IntanFile));
                S.cache.clear();
                dev = S.daqsystem_load('name', 'intan1');
                if iscell(dev); dev = dev{1}; end
                et = P.theProbe(S).epochtable();
                if isempty(et)
                    % the diagnostic is read only on a failure
                    assert(false, 'the v2 probe has no epochs after the .rhd was removed (%s)', ...
                        ndi.unittest.v2.writer.TestNativeIngest.whatTheRigsHold(S));
                end
                R.isIngested = ndi.file.navigator.isingested( ...
                    getepochfiles(dev.filenavigator, et(1).epoch_id));
                R.dev = P.readDevice(S, et(1).epoch_id);
                R.read = P.readAll(S, et(1).epoch_id, {'ctx'});
            catch ME
                R.setupError = P.errorText(ME);
            end
        end

        function t = whatTheRigsHold(S)
            % a failure's diagnostic: what each rig's epoch table, the walk
            % of the epochs the database holds (ndi.vintage.heldEpochs) and
            % the database hold, so a run that fails says where the epoch
            % was lost (it changes no answer)
            parts = {};
            try
                D = S.daqsystem_load('name', '(.*)');
                if ~iscell(D), D = {D}; end
                parts{end+1} = sprintf('%d rig(s)', numel(D));
                for d = 1:numel(D)
                    dev = D{d};
                    nav = dev.filenavigator;
                    devId = '';
                    try
                        devId = char(nav.acquisitionSystemId());
                    catch
                    end
                    et = dev.epochtable();
                    parts{end+1} = sprintf('rig %s (%s, navigator %s, device ''%s''): %d epoch(s)', ...
                        char(dev.name), class(dev), class(nav), devId, numel(et)); %#ok<AGROW>
                    for e = 1:numel(et)
                        f = et(e).underlying_epochs(1).underlying;
                        if iscell(f) && ~isempty(f), f = f{1}; end
                        pm = et(e).epochprobemap;
                        rows = arrayfun(@(m) sprintf('%s|%d|%s|%s|%s', char(m.name), m.reference, ...
                            char(m.type), char(m.devicestring), char(m.subjectstring)), pm, ...
                            'UniformOutput', false);
                        parts{end+1} = sprintf('  epoch %s, first file %s, probe map [%s]', ...
                            char(et(e).epoch_id), char(f), strjoin(rows, '; ')); %#ok<AGROW>
                    end
                    if ~isempty(devId)
                        H = ndi.vintage.heldEpochs(S, devId, nav.epochprobemap_class, 'UseIndex', false);
                        parts{end+1} = sprintf('  held (walked, no index): %d; ingested %s; probe map rows %s', ...
                            numel(H), mat2str([H.ingested]), ...
                            mat2str(arrayfun(@(h) numel(h.probemap), H))); %#ok<AGROW>
                        st = S.database_search(ndi.v2.isaQuery('statement') & ...
                            ndi.query('', 'depends_on', 'acquisition_system_id', devId));
                        parts{end+1} = sprintf('  statements naming the rig: %d', numel(st)); %#ok<AGROW>
                    end
                end
                parts{end+1} = sprintf('sampled bodies: %d', ...
                    numel(S.database_search(ndi.v2.isaQuery('sampled_body')))); %#ok<AGROW>
            catch ME
                parts{end+1} = ['the diagnostic itself raised: ' ME.message];
            end
            t = strjoin(parts, ' / ');
        end
    end
end
