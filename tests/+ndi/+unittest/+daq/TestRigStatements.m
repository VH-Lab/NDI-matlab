classdef TestRigStatements < matlab.unittest.TestCase
%TESTRIGSTATEMENTS A rig stated by assertions about its device builds the daq system NDI reads with.
%
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the
%   rig] (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#414). The documents are built by
%   ndi.unittest.daq.RigStatementFixture (the mapping spec's section 2,
%   Proposed) and answered by a fake session. Ids: the v1 `daqsystem` id is
%   the device's; the v1 `filenavigator`, `daqreader` and `daqmetadatareader`
%   ids are the assertions'.
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    methods (Test)

        function testSetupReadsEveryAssertion(testCase)
            F = ndi.unittest.daq.RigStatementFixture;
            s = ndi.daq.rigSetup(F.session(F.intanRig()), F.DeviceId);
            testCase.verifyEqual(s.deviceId, F.DeviceId);
            testCase.verifyEqual(s.name, 'vhintan');
            testCase.verifyEqual(s.recordingPatterns, F.Patterns);
            testCase.verifyEqual(s.navigatorId, F.NavigatorId);
            testCase.verifyEqual(s.navigatorClass, 'ndi.file.navigator.epochdir');
            testCase.verifyEqual(s.probeMapPatterns, {'vhintan_channelgrouping.txt'});
            testCase.verifyEqual(s.probeMapClass, 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab');
            testCase.verifyEqual(s.readerId, F.ReaderId);
            testCase.verifyEqual(s.readerClass, 'ndi.daq.reader.mfdaq.intan');
            testCase.verifyEqual(s.systemClass, 'ndi.daq.system.mfdaq');
            testCase.assertNumElements(s.stimulus, 1);
            testCase.verifyEqual(s.stimulus(1).id, F.MetadataReaderId);
            testCase.verifyEqual(s.stimulus(1).pattern, 'stims.mat');
            testCase.verifyEqual(s.stimulus(1).class, 'ndi.daq.metadatareader.NewStimStims');
            testCase.verifyTrue(s.placeholderTerms, 'the terms are not approved yet');
        end

        function testTheStimulusPatternMayBeItsOwnAssertion(testCase)
            % OPEN-4's other candidate: a separate stimulus-parameter-file-pattern assertion
            F = ndi.unittest.daq.RigStatementFixture;
            s = ndi.daq.rigSetup(F.session(F.intanRig('StimulusAsCondition', false)), F.DeviceId);
            testCase.assertNumElements(s.stimulus, 1);
            testCase.verifyEqual(s.stimulus(1).id, F.MetadataReaderId);
            testCase.verifyEqual(s.stimulus(1).pattern, 'stims.mat');
        end

        function testSystemIsBuiltWithTheV1Ids(testCase)
            F = ndi.unittest.daq.RigStatementFixture;
            sys = ndi.daq.rigSystem(F.session(F.intanRig()), F.DeviceId);
            testCase.verifyClass(sys, 'ndi.daq.system.mfdaq');
            testCase.verifyEqual(sys.name, 'vhintan');
            testCase.verifyEqual(sys.id(), F.DeviceId);
            testCase.verifyClass(sys.filenavigator, 'ndi.file.navigator.epochdir');
            testCase.verifyEqual(sys.filenavigator.id(), F.NavigatorId);
            testCase.verifyEqual(sys.filenavigator.fileparameters.filematch, F.Patterns);
            testCase.verifyEqual(sys.filenavigator.epochprobemap_class, ...
                'ndi.setup.epoch.epochprobemap_daqsystem_vhlab');
            testCase.verifyClass(sys.daqreader, 'ndi.daq.reader.mfdaq.intan');
            testCase.verifyEqual(sys.daqreader.id(), F.ReaderId);
            testCase.assertNumElements(sys.daqmetadatareader, 1);
            m = sys.daqmetadatareader{1};
            testCase.verifyClass(m, 'ndi.daq.metadatareader.NewStimStims');
            testCase.verifyEqual(m.id(), F.MetadataReaderId);
            testCase.verifyEqual(m.tab_separated_file_parameter, 'stims.mat');
        end

        function testNDRSoftwareGivesTheNDRBridge(testCase)
            testCase.assumeTrue(exist('ndr.known_readers', 'file') > 0, 'NDR-matlab is not installed');
            F = ndi.unittest.daq.RigStatementFixture;
            sys = ndi.daq.rigSystem(F.session(F.intanRig('Software', 'NDR')), F.DeviceId);
            testCase.verifyClass(sys.daqreader, 'ndi.daq.reader.mfdaq.ndr');
            testCase.verifyEqual(lower(sys.daqreader.ndr_reader_string), 'rhd');
            testCase.verifyEqual(sys.daqreader.id(), F.ReaderId);
        end

        function testNoReadingSoftwareForAnAmbiguousFormatIsAnError(testCase)
            F = ndi.unittest.daq.RigStatementFixture;
            testCase.verifyError(@() ndi.daq.rigSetup(F.session(F.intanRig('Software', '')), F.DeviceId), ...
                'NDI:daq:readerClassFor:ambiguous');
        end

        function testARigWithNoFormatIsAnError(testCase)
            F = ndi.unittest.daq.RigStatementFixture;
            docs = F.intanRig();
            keep = cellfun(@(p) ~strcmp(ndi.document.idOf(p), F.ReaderId), docs);
            testCase.verifyError(@() ndi.daq.rigSetup(F.session(docs(keep)), F.DeviceId), ...
                'NDI:daq:rigSetup:missing');
        end

        function testRigSystemsFindsTheRigsByTheirFormatAssertion(testCase)
            F = ndi.unittest.daq.RigStatementFixture;
            docs = [F.intanRig(), F.intanRig('Name', 'vhspike2', 'DeviceId', 'v1_daqsystem_vhspike2'), ...
                {F.device('probe_ctx1', 'ctx1')}];   % a probe: a device with no format assertion
            [sys, ids] = ndi.daq.rigSystems(F.session(docs));
            testCase.verifyEqual(sort(ids), sort({F.DeviceId, 'v1_daqsystem_vhspike2'}));
            testCase.verifyEqual(sort(cellfun(@(x) x.name, sys, 'UniformOutput', false)), ...
                {'vhintan', 'vhspike2'});
            [~, ids] = ndi.daq.rigSystems(F.session(docs), 'Name', '^vhspike');
            testCase.verifyEqual(ids, {'v1_daqsystem_vhspike2'});
        end

        function testARigTheOldShapeDescribesStaysOnTheOldPath(testCase)
            % both shapes until the switch: a device an acquisition_configuration
            % names, or whose name the old path built, is not built twice
            F = ndi.unittest.daq.RigStatementFixture;
            docs = [F.intanRig(), {F.acquisitionConfiguration('cfg_1', F.DeviceId, 'vhintan')}];
            [sys, ids] = ndi.daq.rigSystems(F.session(docs));
            testCase.verifyEmpty(sys);
            testCase.verifyEmpty(ids);
            [~, ids] = ndi.daq.rigSystems(F.session(F.intanRig()), 'ExceptNames', {'vhintan'});
            testCase.verifyEmpty(ids);
        end

        function testDaqsystemNameArg(testCase)
            [n, only] = ndi.session.daqsystemNameArg({'name', '(.*)'});
            testCase.verifyEqual(n, '(.*)');
            testCase.verifyTrue(only);
            [~, only] = ndi.session.daqsystemNameArg({'name', 'x', 'base.id', 'y'});
            testCase.verifyFalse(only);
            [n, only] = ndi.session.daqsystemNameArg({});
            testCase.verifyEqual(n, '');
            testCase.verifyTrue(only);
        end

    end
end
