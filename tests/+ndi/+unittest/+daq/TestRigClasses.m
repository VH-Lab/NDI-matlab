classdef TestRigClasses < matlab.unittest.TestCase
%TESTRIGCLASSES NDI chooses a rig's classes in code from its epoch file formats.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley: 2026-12-10 [DAQ setup is statements about the rig] ("NDI chooses
%   the reader class in code from the format and the reading software, and
%   stores no class name as data"); 2026-12-11 [reader lookup in NDI code],
%   [rig file questions settled] (3) (the format term "is the only thing that
%   tells NDI which file holds what").
%
%   Each case is a v1 rig of the B, Dab, 20211116 or Soph corpora, its file
%   kinds in v1's pattern order, with the format terms the decision lines
%   give them; the expected classes are the ones v1 stored for that rig.

    methods (Test)
        function testTheIntanRig(testCase)
            C = ndi.daq.rigClasses(names('VH-Lab reference list format', 'Intan RHD format', ...
                'VH-Lab channel grouping format', 'linear clock mapping text format'));
            testCase.verifyEqual(C.system, 'ndi.daq.system.mfdaq');
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.intan');
            testCase.verifyEqual(C.readerFormat, 2);
            testCase.verifyEqual(C.probeMap, 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab');
            testCase.verifyEqual(C.probeMapFormat, 3, 'vhintan_channelgrouping.txt');
            testCase.verifyEmpty(C.metadataReaders);
            testCase.verifyEmpty(C.unknown);
        end

        function testTheSpike2Rig(testCase)
            C = ndi.daq.rigClasses([names('VH-Lab reference list format'), {spike2()}, ...
                names('VH-Lab channel grouping format')]);
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.cedspike2');
            testCase.verifyEqual(C.probeMapFormat, 3);
        end

        function testTheStimulusRigOutranksItsSpike2File(testCase)
            C = ndi.daq.rigClasses([names('VH-Lab reference list format', ...
                'VH-Lab stimulus trigger times format', 'VH-Lab vertical blanking times format', ...
                'NewStim stimulus record MAT layout'), {spike2()}]);
            testCase.verifyEqual(C.reader, 'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2');
            testCase.verifyEqual(C.probeMapFormat, 2, 'stimtimes.txt, v1''s probe-map pattern');
            testCase.verifyNumElements(C.metadataReaders, 1);
            testCase.verifyEqual(C.metadataReaders(1).class, 'ndi.daq.metadatareader.NewStimStims');
            testCase.verifyEqual(C.metadataReaders(1).format, 4, 'stims.mat');
        end

        function testAFormatWithNoRowIsReportedNotGuessed(testCase)
            % the Dabrowska .mat files have no decided format term
            C = ndi.daq.rigClasses({'a format nobody decided', struct('node', '', 'name', 'NDI epoch probe map format')});
            testCase.verifyEqual(C.reader, '');
            testCase.verifyEqual(C.unknown, 1);
            testCase.verifyEqual(C.probeMap, 'ndi.epoch.epochprobemap_daqsystem');
            testCase.verifyError(@() ndi.daq.rigFromFormats([], 'dab', ...
                {'a format nobody decided'}, {'(.+)\.mat'}), 'ndi:daq:rigFromFormats:noReader');
        end

        function testTwoReadersAtOnePrecedenceAreAnError(testCase)
            testCase.verifyError(@() ndi.daq.rigClasses([names('Intan RHD format'), {spike2()}]), ...
                'ndi:daq:rigClasses:ambiguousReader');
        end

        function testTheRigIsBuiltFromFormatsAndPatterns(testCase)
            f = [names('VH-Lab reference list format', 'VH-Lab stimulus trigger times format', ...
                'VH-Lab vertical blanking times format', 'NewStim stimulus record MAT layout'), {spike2()}];
            p = {'([^/]+)/reference\.txt', '([^/]+)/stimtimes\.txt', '([^/]+)/verticalblanking\.txt', ...
                '([^/]+)/stims\.mat', '([^/]+)/spike2data\.smr'};
            sys = ndi.daq.rigFromFormats([], 'vhvis_spike2', f, p);
            testCase.verifyClass(sys, ?ndi.daq.system.mfdaq);
            testCase.verifyEqual(sys.name, 'vhvis_spike2');
            testCase.verifyClass(sys.filenavigator, ?ndi.file.navigator.stems);
            testCase.verifyEqual(sys.filenavigator.fileparameters.filematch, p);
            testCase.verifyEqual(sys.filenavigator.probemap_pattern, '([^/]+)/stimtimes\.txt');
            testCase.verifyClass(sys.daqreader, ?ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2);
            testCase.verifyNumElements(sys.daqmetadatareader, 1);
            testCase.verifyClass(sys.daqmetadatareader{1}, ?ndi.daq.metadatareader.NewStimStims);
        end

        function testTheDabrowskaLayoutIsReadThroughNdr(testCase)
            % [image formats are the EDAM rows; Dab MAT layout] (2): the Dab
            % rig's (.+)\.mat files; v1 read them with NDR's 'dabrowska'
            C = ndi.daq.rigClasses({struct('node', 'EMPTY:0000556', 'name', 'Dabrowska lab MAT layout'), ...
                struct('node', 'EMPTY:0000552', 'name', 'NDI epoch probe map format')});
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.ndr');
            testCase.verifyEqual(C.ndrReader, 'dabrowska');
            testCase.verifyEqual(C.probeMapFormat, 2);
        end

        function testTheBuiltRigKeepsItsFormats(testCase)
            f = names('VH-Lab reference list format', 'Intan RHD format', 'VH-Lab channel grouping format');
            p = {'([^/]+)/reference\.txt', '([^/]+)/[^/]*\.rhd', '([^/]+)/vhintan_channelgrouping\.txt'};
            sys = ndi.daq.rigFromFormats([], 'vhintan', f, p);
            testCase.verifyEqual(sys.filenavigator.formats, f, ...
                'statedDocuments writes them as the device''s epoch file format assertions');
        end

        function testTheWriterStatesOneAssertionPerFileKind(testCase)
            % [rig output file format assertions], [epoch file format
            % variable], [terms owed by today's decisions] (1)
            testCase.assumeTrue(~isempty(which('did2.build.statement')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'assertion.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `assertion`');
            f = names('VH-Lab reference list format', 'Intan RHD format');
            p = {'([^/]+)/reference\.txt', '([^/]+)/[^/]*\.rhd'};
            docs = ndi.setup.V2.rigFileFormatAssertions('dev_1', f, p, 'session_1');
            testCase.verifyNumElements(docs, 2);
            for k = 1:2
                t = jsonencode(docs{k});
                testCase.verifyTrue(contains(t, '"epoch file format"'));
                testCase.verifyTrue(contains(t, '"Regular expression"'));
                testCase.verifyTrue(contains(t, ['"' f{k}.name '"']));
                testCase.verifyTrue(contains(t, strrep(p{k}, '\', '\\')));
                testCase.verifyTrue(contains(t, '"dev_1"'), 'about the rig device');
            end
            testCase.verifyError(@() ndi.setup.V2.rigFileFormatAssertions('dev_1', f(1), {'(a)(b)'}), ...
                'ndi:setup:V2:rigFileFormatAssertions:badPattern');
        end

        function testThePredStimulusRigIsChosenByItsMarker(testCase)
            % [stimulus marker signal terms], [PRED rigs settled] (2), (3):
            % the PRED rigs' Intan RHD files and NDI epoch probe map file;
            % the stimulus rig's active-low pulse marker chooses the Rayo
            % lab reader through NDR 'intan'
            f = {struct('node', 'EMPTY:0000549', 'name', 'Intan RHD format'), ...
                struct('node', 'EMPTY:0000552', 'name', 'NDI epoch probe map format')};
            C = ndi.daq.rigClasses(f);
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.intan', ...
                'with no marker: NDI''s Intan reader, as for the other rigs');
            testCase.verifyEqual(C.probeMap, 'ndi.epoch.epochprobemap_daqsystem');
            testCase.verifyEmpty(C.metadataReaders);
            m = {struct('node', 'EMPTY:0000587', 'name', 'active-low pulse')};
            C = ndi.daq.rigClasses(f, m);
            testCase.verifyEqual(C.reader, 'ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries');
            testCase.verifyEqual(C.ndrReader, 'intan');
            testCase.verifyEqual(C.probeMapFormat, 2);
            testCase.verifyNumElements(C.metadataReaders, 1);
            testCase.verifyEqual(C.metadataReaders(1).class, 'ndi.daq.metadatareader.RayoLabStims');
            sys = ndi.daq.rigFromFormats([], 'rayo_stim', f, ...
                {'([^/]+)_[0-9]{6}_[0-9]{6}\.rhd', '([^/]+)_[0-9]{6}_[0-9]{6}\._epochprobemap\.txt'}, m);
            testCase.verifyClass(sys.daqreader, ?ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries);
            testCase.verifyClass(sys.daqmetadatareader{1}, ?ndi.daq.metadatareader.RayoLabStims);
        end

        function testTheWriterStatesTheStimulusMarker(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.statement')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'assertion.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `assertion`');
            docs = ndi.setup.V2.rigStimulusMarkerAssertion('dev_1', 'session_1');
            testCase.verifyNumElements(docs, 1);
            t = jsonencode(docs{1});
            for want = {'"stimulus marker signal"', '"EMPTY:0000586"', '"active-low pulse"', ...
                    '"EMPTY:0000587"', '"digital input channel"', '"count":1', '"dev_1"'}
                testCase.verifyTrue(contains(t, want{1}), want{1});
            end
        end

        function testAStatedRigTakesTheIdsOfTheDocumentsThatStateIt(testCase)
            % [rig v1 ids go to their assertions], [rig v1 ids by own file;
            % syncgraph rebuilt] (1) (did-schema did_v2_go_forward_class_audit.md,
            % Jess Haley, 2026-12-11): the system takes the device's id, the
            % navigator its probe-map file kind's assertion id, the reader the
            % recorded-data kind's, a metadata reader its file kind's; the
            % navigator names the device its ingestion manifests point at
            % ([clock alignment edge names] (2))
            f = [names('VH-Lab reference list format', 'VH-Lab stimulus trigger times format', ...
                'VH-Lab vertical blanking times format', 'NewStim stimulus record MAT layout'), {spike2()}];
            p = {'([^/]+)/reference\.txt', '([^/]+)/stimtimes\.txt', '([^/]+)/verticalblanking\.txt', ...
                '([^/]+)/stims\.mat', '([^/]+)/spike2data\.smr'};
            ids = struct('system', 'dev_1', 'assertions', {{'a_ref', 'a_stimtimes', 'a_vb', 'a_stims', 'a_smr'}});
            sys = ndi.daq.rigFromFormats([], 'vhvis_spike2', f, p, {}, ids);
            testCase.verifyEqual(sys.id(), 'dev_1');
            testCase.verifyEqual(sys.filenavigator.id(), 'a_stimtimes');
            testCase.verifyEqual(sys.daqreader.id(), 'a_smr');
            testCase.verifyEqual(sys.daqmetadatareader{1}.id(), 'a_stims');
            testCase.verifyEqual(sys.filenavigator.acquisitionSystemId(), 'dev_1');
        end

        function testARigBuiltWithoutIdsTakesNewOnes(testCase)
            % with no ids (a rig built in code before it is added), the objects
            % take new ids and the navigator names no device
            f = names('VH-Lab reference list format', 'Intan RHD format', 'VH-Lab channel grouping format');
            p = {'([^/]+)/reference\.txt', '([^/]+)/[^/]*\.rhd', '([^/]+)/vhintan_channelgrouping\.txt'};
            sys = ndi.daq.rigFromFormats([], 'vhintan', f, p);
            testCase.verifyNotEmpty(sys.id());
            testCase.verifyEqual(sys.filenavigator.acquisitionSystemId(), '');
        end

        function testTheHaleyImageFormatsAreReadThroughNdrImage(testCase)
            % [image formats are the EDAM rows; Dab MAT layout] (1): MPEG-4 and
            % TIFF are the EDAM rows; a stated Haley rig is read by NDR's 'video'
            % or 'tiffstack' through the bodies navigator (Proposed, not decided:
            % the navigator choice, see ndi.daq.rigFormats)
            C = ndi.daq.rigClasses({struct('node', 'EDAM:format_3997', 'name', 'MPEG-4')});
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.image.ndr');
            testCase.verifyEqual(C.ndrReader, 'video');
            testCase.verifyEqual(C.system, 'ndi.daq.system.image');
            testCase.verifyEqual(C.navigator, 'ndi.file.navigator.bodies');
            C = ndi.daq.rigClasses({struct('node', 'EDAM:format_3591', 'name', 'TIFF')});
            testCase.verifyEqual(C.ndrReader, 'tiffstack');
            C = ndi.daq.rigClasses({struct('node', 'EMPTY:0000549', 'name', 'Intan RHD format')});
            testCase.verifyEqual(C.navigator, '', 'a rig whose files are in the session folder uses stems');
        end

        function testAMetadataFileIsFoundOnItsFullPath(testCase)
            rx = ndi.daq.fullPathRegexp('([^/]+)/stims\.mat');
            testCase.verifyNotEmpty(regexpi('/data/s/t00001/stims.mat', rx, 'once'));
            testCase.verifyNotEmpty(regexpi('C:\data\s\t00001\stims.mat', rx, 'once'));
            testCase.verifyEmpty(regexpi('/data/s/t00001/xstims.mat', rx, 'once'));
        end
    end
end

function c = names(varargin)
c = cellfun(@(n) struct('node', '', 'name', n), varargin, 'UniformOutput', false);
end

function t = spike2()
% [Spike2 files are the openMINDS content type]: matched by node
t = struct('node', 'openminds:contentTypes/application_vnd.spike2.sonpy.son', 'name', 'Spike2');
end
