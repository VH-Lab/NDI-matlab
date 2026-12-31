classdef TestEpochSync < matlab.unittest.TestCase
%TESTEPOCHSYNC A v2 session's new probe and epoch are written in their final v2 shape.
%
%   [ingest writes v2 directly] (did-schema did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-11-17): "in a v2 session, NDI's code that adds a new
%   probe and a new epoch writes the final v2 shapes directly (the probe
%   entity, the epoch and its recording observation) ... no v1 document is
%   written into a v2 session". Built with NDI's makers as row builders
%   ([the makers are row builders], Jess Haley, 2026-12-31;
%   VH-Lab/NDI-matlab#1264, #1270, #1497):
%     - ndi.v2.writer.epochSync writes the Intan example epoch: its probe, the
%       epoch, its times, the probe's recording observation about the
%       subject on the rig holding the epoch's two files (each in its rig
%       file kind's format), the rig setup's group with the epoch its first
%       member, and the probe's wiring; it commits with no preview, and a
%       second run writes nothing ([epochs from a table]);
%     - ndi.element/newdocument writes a new probe of a v2 session as a
%       device entity, never a v1 `element`.
%
%   The session is NDI's Intan example (exp1_eg_saved), as
%   ndi.unittest.migrate.TestReadTimeseriesEquivalence builds it, in a v2
%   session (ndi.setup.V2.createSession). Filtered when did2.build, a v2
%   schema with `entity`, did2.convert.recordingModality (DID-matlab #780)
%   or NDI's example data is missing.

    properties
        Dir
        Session
    end

    properties (Constant)
        IntanFile = 'Intan_160317_125049_short.rhd'
        Subject = 'anteater27@nosuchlab.org'
    end

    methods (TestClassSetup)
        function needV2(testCase)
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
            fid = fopen(fullfile(root, 'Intan_160317_125049_short.epochprobemap.ndi'), 'wt');
            fprintf(fid, 'name\treference\ttype\tdevicestring\tsubjectstring\n');
            fprintf(fid, 'ctx\t1\tn-trode\tintan1:ai1\t%s\n', testCase.Subject);
            fclose(fid);
            S = ndi.setup.V2.createSession(root, 'exp1');
            testCase.assertTrue(S.writesV2(), 'createSession did not make a v2 session');
            nav = ndi.file.navigator(S, {'#.rhd', '#.epochprobemap.ndi'}, ...
                'ndi.epoch.epochprobemap_daqsystem', {'(.*)epochprobemap.ndi'});
            S.daqsystem_add(ndi.daq.system.mfdaq('intan1', nav, ndi.daq.reader.mfdaq.intan()));
            sub = ndi.subject(testCase.Subject, '');
            S.database_add(sub.newdocument(S));
            testCase.Session = S;
        end
    end

    methods (Test)
        function testTheEpochIsWrittenInItsV2Shape(testCase)
            S = testCase.Session;
            rig = S.daqsystem_load('name', 'intan1');
            r = ndi.v2.writer.epochSync(S, S.id(), 'Source', S, 'By', 'tester');
            fprintf('  DENOMINATOR: %d rig(s), %d epoch(s), %d file(s) inspected; %d placed\n', ...
                r.sync.rigs, r.sync.epochs, r.sync.files, r.sync.placed);
            testCase.assertEmpty(r.refusals, 'the sync was refused');
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual([r.sync.rigs, r.sync.epochs, r.sync.files, r.sync.placed], [1, 1, 2, 2]);
            testCase.verifyEmpty(r.sync.unplaced);
            per = r.write.per_row;
            % the probe: a device entity, no v1 element
            testCase.verifyEmpty(S.database_search(ndi.query('', 'isa', 'element', '')), ...
                'a v1 element was written into the v2 session');
            dev = per(strcmp({per.class}, 'entity') & strcmp({per.label}, 'p1'));
            testCase.assertNumElements(dev, 1);
            d = S.database_read_id(dev.id).document_properties;
            testCase.verifyEqual(char(ndi.v2.blockOf(d, 'entity', 'local_identifier')), 'ctx | 1');
            % the observation: about the subject, made with the probe on the rig
            obs = per(strcmp({per.class}, 'observation'));
            testCase.assertNumElements(obs, 1, 'one observation per probe');
            o = S.database_read_id(obs.id).document_properties;
            testCase.verifyEqual(ndi.v2.edgeIds(o, 'instrument_id'), {dev.id});
            testCase.verifyEqual(ndi.v2.edgeIds(o, 'acquisition_system_id'), {rig.id()});
            subj = S.database_search(ndi.v2.fieldQuery({'entity', 'local_identifier'}, 'exact_string', ...
                testCase.Subject));
            testCase.assertNotEmpty(subj);
            testCase.verifyEqual(ndi.v2.edgeIds(o, 'entity_id'), {subj{1}.id()});
            % its files: one opaque_body each, by location, in its kind's format
            kinds = ndi.daq.rigFileFormats(S, {rig.id()});
            bodies = S.database_search(ndi.v2.isaQuery('opaque_body'));
            testCase.verifyNumElements(bodies, 2, 'one body per epoch file');
            for k = 1:numel(bodies)
                b = bodies{k}.document_properties;
                testCase.verifyEqual(ndi.v2.edgeIds(b, 'owner_id'), {obs.id});
                fmt = ndi.v2.blockOf(b, 'opaque_body', 'format', []);
                testCase.verifyTrue(any(strcmp(arrayfun(@(x) x.format.node, kinds, 'UniformOutput', false), ...
                    char(fmt.node))), 'its format is one of its rig''s file kinds''');
            end
            % the rig setup's group, its first member the epoch
            testCase.verifyEqual(r.sync.wiring.groups, 1);
            testCase.verifyEqual(r.sync.wiring.members, 1);
            testCase.verifyEqual(r.sync.wiring.wirings, 1);
            % a second run writes nothing: the epoch is held
            n = numel(S.database_search(ndi.query('base.id', 'regexp', '(.*)', '')));
            r2 = ndi.v2.writer.epochSync(S, S.id(), 'Source', S, 'By', 'tester');
            testCase.verifyEmpty(r2.refusals);
            testCase.verifyFalse(r2.committed);
            testCase.verifyEqual(r2.sync.held, 1);
            testCase.verifyNumElements(S.database_search(ndi.query('base.id', 'regexp', '(.*)', '')), n);
        end

        function testANewProbeIsADeviceEntity(testCase)
            S = testCase.Session;
            probes = S.getprobes('type', 'n-trode');
            testCase.assertNumElements(probes, 1);
            p = probes{1};
            testCase.verifyEmpty(S.database_search(ndi.query('', 'isa', 'element', '')), ...
                'a v1 element was written into the v2 session');
            d = S.database_read_id(p.id());
            testCase.assertNotEmpty(d, 'the probe''s id is not a stored document');
            props = d.document_properties;
            testCase.verifyEqual(char(props.document_class.class_name), 'entity');
            testCase.verifyEqual(char(ndi.v2.blockOf(props, 'entity', 'local_identifier')), 'ctx | 1');
            % the sync then finds it: written once
            r = ndi.v2.writer.epochSync(S, S.id(), 'Source', S, 'By', 'tester');
            testCase.assertEmpty(r.refusals);
            testCase.verifyGreaterThan(r.left_out, 0, 'the stored probe is left out');
            devs = S.database_search(ndi.v2.fieldQuery({'entity', 'local_identifier'}, 'exact_string', 'ctx | 1'));
            testCase.verifyNumElements(devs, 1, 'one device for the probe');
        end
    end
end
