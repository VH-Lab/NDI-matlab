classdef TestReaderClassFor < matlab.unittest.TestCase
%TESTREADERCLASSFOR ndi.daq.readerClassFor: file format + reading software -> NDI reader class.
%
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the
%   rig] (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#414): "NDI chooses the reader class in
%   code from the format and the reading software, and stores no class name
%   as data." The terms are placeholders (private/rigStatementTerms.m); each
%   test takes them from ndi.daq.rigTerm, so swapping them changes no test.
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    methods (Test)

        function testAFormatTwoProgramsReadIsResolvedByTheSoftware(testCase)
            rhd = ndi.daq.rigTerm('format:intanRHD');
            [c, a, info] = ndi.daq.readerClassFor(rhd, 'NDR-matlab');
            testCase.verifyEqual(c, 'ndi.daq.reader.mfdaq.ndr');
            testCase.verifyEqual(a, {'RHD'});
            testCase.verifyEqual(info.system, 'ndi.daq.system.mfdaq');
            testCase.verifyEqual(info.software, 'NDR');
            [c, a] = ndi.daq.readerClassFor(rhd, 'NDI-matlab');
            testCase.verifyEqual(c, 'ndi.daq.reader.mfdaq.intan');
            testCase.verifyEmpty(a);
        end

        function testAnAmbiguousFormatWithNoSoftwareIsAnError(testCase)
            testCase.verifyError(@() ndi.daq.readerClassFor(ndi.daq.rigTerm('format:intanRHD'), ''), ...
                'NDI:daq:readerClassFor:ambiguous');
        end

        function testAFormatOneProgramReadsNeedsNoSoftware(testCase)
            [c, a] = ndi.daq.readerClassFor(ndi.daq.rigTerm('format:tdtSEV'));
            testCase.verifyEqual(c, 'ndi.daq.reader.mfdaq.ndr');
            testCase.verifyEqual(a, {'sev'});
        end

        function testAnImageFormatGivesAnImageSystem(testCase)
            [c, a, info] = ndi.daq.readerClassFor(ndi.daq.rigTerm('format:tiff'), 'NDR-matlab');
            testCase.verifyEqual(c, 'ndi.daq.reader.image.ndr');
            testCase.verifyEqual(a, {'tiffstack'});
            testCase.verifyEqual(info.system, 'ndi.daq.system.image');
            testCase.verifyFalse(info.placeholder, 'TIFF is EDAM format_3591, registered');
        end

        function testTheSoftwareIsReadFromItsEntityDocument(testCase)
            sw = ndi.unittest.daq.RigStatementFixture.software('sw_ndr', 'NDR-matlab');
            c = ndi.daq.readerClassFor(ndi.daq.rigTerm('format:cedSMR'), sw);
            testCase.verifyEqual(c, 'ndi.daq.reader.mfdaq.ndr');
            c = ndi.daq.readerClassFor(ndi.daq.rigTerm('format:cedSMR'), ndi.document(sw));
            testCase.verifyEqual(c, 'ndi.daq.reader.mfdaq.ndr');
        end

        function testAFormatIsFoundByNameWhenItHasNoNode(testCase)
            t = ndi.daq.rigTerm('format:spikegadgetsREC');
            c = ndi.daq.readerClassFor(struct('node', '', 'name', upper(t.name)), 'NDI-matlab');
            testCase.verifyEqual(c, 'ndi.daq.reader.mfdaq.spikegadgets');
        end

        function testAStimulusFormatGivesAMetadataReader(testCase)
            c = ndi.daq.readerClassFor(ndi.daq.rigTerm('format:newStimStims'), '', 'Role', 'stimulus');
            testCase.verifyEqual(c, 'ndi.daq.metadatareader.NewStimStims');
            testCase.verifyError(@() ndi.daq.readerClassFor(ndi.daq.rigTerm('format:newStimStims')), ...
                'NDI:daq:readerClassFor:unknownFormat', 'a stimulus format is no recording format');
        end

        function testUnknownFormatAndSoftwareAreErrors(testCase)
            testCase.verifyError(@() ndi.daq.readerClassFor(struct('node', 'EDAM:format_9999', 'name', 'nothing'), ''), ...
                'NDI:daq:readerClassFor:unknownFormat');
            testCase.verifyError(@() ndi.daq.readerClassFor(ndi.daq.rigTerm('format:intanRHD'), 'Spike2'), ...
                'NDI:daq:readerClassFor:unknownSoftware');
            testCase.verifyError(@() ndi.daq.readerClassFor(ndi.daq.rigTerm('format:blackrockNSx'), 'NDR-matlab'), ...
                'NDI:daq:readerClassFor:unknownSoftware', 'only NDI reads Blackrock files');
        end

        function testEveryTableClassExistsAndEveryKeyIsInTheTermTable(testCase)
            % the reader table names only classes this repository holds, and
            % only formats and programs the one term table holds
            T = ndi.daq.rigTerm();
            fmtKeys = {T.formats.key};
            for g = {'intanRHD', 'cedSMR', 'spikegadgetsREC', 'blackrockNSx', 'tdtSEV', 'axonABF', ...
                    'whitematter', 'bjg', 'dabrowskaMAT', 'spikeGLX', 'vld', 'vhlabVisSpike2', 'tiff', ...
                    'nansenStack', 'prairieView', 'mpeg4', 'avi', 'quicktimeMOV'}
                testCase.verifyTrue(any(strcmp(fmtKeys, g{1})), g{1});
                t = ndi.daq.rigTerm(['format:' g{1}]);
                sws = {'NDR-matlab', 'NDI-matlab'};
                found = false;
                for s = sws
                    try
                        c = ndi.daq.readerClassFor(t, s{1});
                        found = true;
                        testCase.verifyNotEmpty(meta.class.fromName(c), c);
                    catch err
                        testCase.verifyEqual(err.identifier, 'NDI:daq:readerClassFor:unknownSoftware');
                    end
                end
                testCase.verifyTrue(found, ['no reader for ' g{1}]);
            end
        end

        function testPlaceholdersAreMarked(testCase)
            % a placeholder node says so, and is flagged; a flagged row has one
            T = ndi.daq.rigTerm();
            rows = [struct2cell(T.variables)', struct2cell(T.relations)', ...
                struct2cell(T.entityTypes)', num2cell(T.formats), num2cell(T.groupings)];
            for k = 1:numel(rows)
                r = rows{k};
                testCase.verifyEqual(r.placeholder, startsWith(r.node, 'EMPTY:PLACEHOLDER-'), r.name);
            end
        end

    end
end
