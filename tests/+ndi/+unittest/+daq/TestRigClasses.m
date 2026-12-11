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
