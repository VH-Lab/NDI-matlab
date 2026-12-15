classdef TestDaqSystemWriterV2 < matlab.unittest.TestCase
%TESTDAQSYSTEMWRITERV2 ndi.daq.system writes its v1 document into a v1 database, its stated rig into a v2 one.
%
%   A v1 database keeps the v1 `daqsystem` document of a daq system. A v2
%   database gets the stated rig (ndi.daq.system/statedDocuments: the rig's
%   `device` entity, keeping the system's id, and its "epoch file format"
%   assertions; did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-10 [DAQ setup is statements about the rig]), and the system
%   loads again from it.
%
%   This file also tested the `acquisition_configuration` record a v2 database
%   got: the configuration shape, which is gone with that half of its test
%   (did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15
%   [configuration shape removed]); the load-again half is
%   testAV2DatabaseGetsTheStatedRigAndLoadsIt.
%
%   Filtered (never passed) when did2.build or a v2 schema with `entity` is
%   missing.

    properties
        Dir
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
        end
    end

    methods (TestMethodSetup)
        function makeDir(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
        end
    end

    methods (Test)
        function testAV1DatabaseKeepsTheV1DaqSystem(testCase)
            S = ndi.session.dir('ref1', testCase.Dir);
            testCase.assertFalse(S.writesV2(), 'a new folder was given a v2 database');
            nav = ndi.file.navigator(S, {'#.rhd', '#.epochprobemap.ndi'}, ...
                'ndi.epoch.epochprobemap_daqsystem', {'(.*)epochprobemap.ndi'});
            dev = ndi.daq.system.mfdaq('intan1', nav, ndi.daq.reader.mfdaq.intan());
            S.daqsystem_add(dev);
            d = S.database_search(ndi.v2.idQuery('exact_string', dev.id(), ''));
            testCase.assertNumElements(d, 1);
            testCase.verifyEqual(d{1}.document_properties.document_class.class_name, 'daqsystem');
        end

        function testAV2DatabaseGetsTheStatedRigAndLoadsIt(testCase)
            S = ndi.setup.V2.createSession(testCase.Dir, 'd1');
            testCase.assertTrue(S.writesV2(), 'createSession did not make a v2 session');
            nav = ndi.file.navigator(S, {'#.rhd', '#.epochprobemap.ndi'}, ...
                'ndi.epoch.epochprobemap_daqsystem', {'(.*)epochprobemap.ndi'});
            dev = ndi.daq.system.mfdaq('intan1', nav, ndi.daq.reader.mfdaq.intan());
            S.daqsystem_add(dev);

            % DENOMINATOR FIRST: the system's id is its rig's device
            d = S.database_search(ndi.v2.idQuery('exact_string', dev.id(), ''));
            testCase.assertNumElements(d, 1, 'the system''s id is stored once');
            p = d{1}.document_properties;
            testCase.verifyEqual(p.document_class.class_name, 'entity');
            testCase.verifyEqual(ndi.v2.vocabHandle('entity_type', ndi.v2.blockOf(p, 'entity', 'type')), 'device');
            testCase.verifyEqual(char(ndi.v2.blockOf(p, 'entity', 'name')), 'intan1');
            for c = {'daqsystem', 'filenavigator', 'daqreader', 'acquisition_configuration'}
                testCase.verifyEmpty(S.database_search(ndi.query('', 'isa', c{1}, '')), ...
                    sprintf('a %s document was written into a v2 database', c{1}));
            end

            % and it loads again, by name and among all systems
            S2 = ndi.session.dir(S.getpath());
            got = S2.daqsystem_load('name', 'intan1');
            testCase.assertTrue(isa(got, 'ndi.daq.system'), 'the stated rig does not load');
            testCase.verifyEqual(got.id(), dev.id());
            testCase.verifyEqual(got.name, 'intan1');
            % [rig v1 ids go to their assertions] (Jess Haley, 2026-12-11):
            % the navigator's id is its probe-map file kind's, the reader's
            % the recorded-data kind's, and both load again under them
            testCase.verifyEqual(got.filenavigator.id(), nav.id());
            testCase.verifyEqual(got.daqreader.id(), dev.daqreader.id());
            all_ = S2.daqsystem_load('name', '(.*)');
            testCase.verifyTrue(isa(all_, 'ndi.daq.system'), 'one system, loaded alone');
        end
    end

end
