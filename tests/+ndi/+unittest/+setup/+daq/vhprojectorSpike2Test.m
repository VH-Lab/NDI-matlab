classdef vhprojectorSpike2Test < matlab.unittest.TestCase
    % VHPROJECTORSPIKE2TEST - tests for the vhlab 'vhprojector_spike2' DAQ system.
    %
    % vhprojector_spike2 reads the record of a second NewStim computer that
    % drives a projector ('stims_alt.mat'), triggered by the visual stimulus
    % computer for each stimulus. Each projector stimulus is placed at the
    % onset of the visual stimulus with the same index in 'stimtimes.txt'.

    properties
        sessionDir
    end

    methods (TestMethodSetup)
        function makeSessionDir(testCase)
            testCase.sessionDir = tempname;
            mkdir(testCase.sessionDir);
            testCase.addTeardown(@() rmdir(testCase.sessionDir, 's'));
        end
    end

    methods (Static)
        function writeText(fileName, txt)
            parentDir = fileparts(fileName);
            if ~isfolder(parentDir)
                mkdir(parentDir);
            end
            fid = fopen(fileName, 'w');
            fprintf(fid, '%s', txt);
            fclose(fid);
        end

        function makeStimulusRun(sessionDir, run, withProjector)
            % MAKESTIMULUSRUN - a vhlab visual stimulus directory, optionally
            % with a projector record (stims_alt.mat)
            W = @ndi.unittest.setup.daq.vhprojectorSpike2Test.writeText;
            r = fullfile(sessionDir, run);
            W(fullfile(r, 'reference.txt'), sprintf('name\tref\ttype\nctx\t1\tsinglEC\n'));
            W(fullfile(r, 'spike2data.smr'), '');
            W(fullfile(r, 'stimtimes.txt'), '');
            W(fullfile(r, 'verticalblanking.txt'), '');
            W(fullfile(r, 'stims.mat'), '');
            if withProjector
                W(fullfile(r, 'stims_alt.mat'), '');
            end
        end

        function mti = makeMTI(stimids, onsets)
            % MAKEMTI - a projector computer's MTI2 record: setup 0.5 s before
            % onset, 1 s stimulus, clear 0.1 s after, a frame every 0.25 s
            mti = cell(1, numel(stimids));
            for i = 1:numel(stimids)
                t = onsets(i);
                mti{i} = struct('stimid', stimids(i), ...
                    'startStopTimes', [t-0.5 t t+1 t+1.1], ...
                    'frameTimes', t + (0:0.25:0.75)');
            end
        end
    end

    methods (Test)

        function testDaqSystemConfiguration(testCase)
            c = ndi.setup.DaqSystemConfiguration.fromLabDevice('vhlab', 'vhprojector_spike2');
            testCase.verifyEqual(char(c.DaqReaderClass), 'ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2');
            testCase.verifyEqual(char(c.MetadataReaderClass), 'ndi.daq.metadatareader.NewStimStims');
            testCase.verifyEqual(cellstr(c.FileParameters), ...
                {'reference.txt', 'stimtimes.txt', 'stims_alt.mat', 'spike2data.smr'});
            testCase.verifyEqual(char(c.EpochProbeMapFileParameters), 'stims_alt.mat');
        end

        function testEpochsOnlyWhereProjectorRan(testCase)
            ndi.unittest.setup.daq.vhprojectorSpike2Test.makeStimulusRun(testCase.sessionDir, 't00001', true);
            ndi.unittest.setup.daq.vhprojectorSpike2Test.makeStimulusRun(testCase.sessionDir, 't00002', false);
            S = ndi.session.dir('projexp', testCase.sessionDir);
            c = ndi.setup.DaqSystemConfiguration.fromLabDevice('vhlab', 'vhprojector_spike2');
            nav = ndi.file.navigator.epochdir(S, cellstr(c.FileParameters));
            groups = nav.selectfilegroups_disk();
            testCase.assertEqual(numel(groups), 1);
            testCase.verifyEqual(nav.epochid(1, groups{1}), 't00001');
        end

        function testSharesFilesWithVhvisSpike2(testCase)
            % The default filematch rule (2 shared files) puts the projector
            % and the visual stimulus computer on the same clock.
            ndi.unittest.setup.daq.vhprojectorSpike2Test.makeStimulusRun(testCase.sessionDir, 't00001', true);
            S = ndi.session.dir('projexp', testCase.sessionDir);
            cProj = ndi.setup.DaqSystemConfiguration.fromLabDevice('vhlab', 'vhprojector_spike2');
            cVis  = ndi.setup.DaqSystemConfiguration.fromLabDevice('vhlab', 'vhvis_spike2');
            gProj = ndi.file.navigator.epochdir(S, cellstr(cProj.FileParameters)).selectfilegroups_disk();
            gVis  = ndi.file.navigator.epochdir(S, cellstr(cVis.FileParameters)).selectfilegroups_disk();
            testCase.assertEqual(numel(gProj), 1);
            testCase.assertEqual(numel(gVis), 1);
            testCase.verifyGreaterThanOrEqual(numel(intersect(gProj{1}, gVis{1})), 2);
        end

        function testProbeMapFromStimsAlt(testCase)
            ndi.unittest.setup.daq.vhprojectorSpike2Test.writeText(fullfile(testCase.sessionDir, 'subject.txt'), ...
                sprintf('ferret_313.1366@vhlab.org\n'));
            ndi.unittest.setup.daq.vhprojectorSpike2Test.makeStimulusRun(testCase.sessionDir, 't00001', true);
            epm = ndi.setup.epoch.epochprobemap_daqsystem_vhlab(fullfile(testCase.sessionDir, 't00001', 'stims_alt.mat'));
            testCase.verifyNumElements(epm, 7);
            testCase.verifyEqual(epm(1).name, 'vhprojector_spike2');
            testCase.verifyEqual(epm(1).type, 'stimulator');
            testCase.verifyEqual(epm(2).devicestring, 'vhprojector_spike2:mk2');
        end

        function testProjectorEventsArePairedWithVisualTriggers(testCase)
            r = fullfile(testCase.sessionDir, 't00001');
            mkdir(r);
            % visual stimulus onsets in Spike2 time (stimid, onset, frame times)
            ndi.unittest.setup.daq.vhprojectorSpike2Test.writeText(fullfile(r, 'stimtimes.txt'), ...
                sprintf('3 100.0 100.0 100.1\n1 105.0 105.0 105.1\n2 110.0 110.0 110.1\n'));
            % the projector's own clock is 5000 s ahead, with a little jitter
            MTI2 = ndi.unittest.setup.daq.vhprojectorSpike2Test.makeMTI([3 1 2], 5000 + [100.02 105.03 110.01]);
            saveScript = []; start = 0; %#ok<NASGU>
            save(fullfile(r, 'stims_alt.mat'), 'saveScript', 'MTI2', 'start');
            files = {fullfile(r, 'stimtimes.txt'), fullfile(r, 'stims_alt.mat')};
            ev = ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.projectorEvents(files);
            testCase.verifyEqual(ev.onset, [100; 105; 110], 'AbsTol', 1e-9);
            testCase.verifyEqual(ev.offset, [101; 106; 111], 'AbsTol', 1e-9);
            testCase.verifyEqual(ev.setup, [99.5; 104.5; 109.5], 'AbsTol', 1e-9);
            testCase.verifyEqual(ev.clear, [101.1; 106.1; 111.1], 'AbsTol', 1e-9);
            testCase.verifyEqual(ev.stimid, [3; 1; 2]);
            testCase.verifyEqual(numel(ev.frames), 12);
            testCase.verifyEqual(ev.frames(5:8), 105 + (0:0.25:0.75)', 'AbsTol', 1e-9);
        end

        function testMismatchedProjectorRecordIsAnError(testCase)
            r = fullfile(testCase.sessionDir, 't00001');
            mkdir(r);
            ndi.unittest.setup.daq.vhprojectorSpike2Test.writeText(fullfile(r, 'stimtimes.txt'), ...
                sprintf('3 100.0 100.0\n1 105.0 105.0\n'));
            files = {fullfile(r, 'stimtimes.txt'), fullfile(r, 'stims_alt.mat')};
            saveScript = []; start = 0; %#ok<NASGU>
            % one presentation too many
            MTI2 = ndi.unittest.setup.daq.vhprojectorSpike2Test.makeMTI([3 1 2], [1 2 3]); %#ok<NASGU>
            save(fullfile(r, 'stims_alt.mat'), 'saveScript', 'MTI2', 'start');
            testCase.verifyError(@() ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.projectorEvents(files), ...
                'ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:CountMismatch');
            % the stimuli in a different order
            MTI2 = ndi.unittest.setup.daq.vhprojectorSpike2Test.makeMTI([1 3], [1 2]); %#ok<NASGU>
            save(fullfile(r, 'stims_alt.mat'), 'saveScript', 'MTI2', 'start');
            testCase.verifyError(@() ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.projectorEvents(files), ...
                'ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:StimulusMismatch');
        end

        function testImageNameParameters(testCase)
            q = ndi.daq.metadatareader.NewStimStims.imageNameParameters( ...
                '/Volumes/remote/2017-05-19/ChR2Masks/Center_90_PreferredC_0_OrthoC_10_OriRange_15_.bmp');
            testCase.verifyEqual(q.imageFile, 'Center_90_PreferredC_0_OrthoC_10_OriRange_15_.bmp');
            testCase.verifyEqual([q.image_Center q.image_PreferredC q.image_OrthoC q.image_OriRange], [90 0 10 15]);
            % a Windows path, and a name with no NAME_VALUE pairs
            q = ndi.daq.metadatareader.NewStimStims.imageNameParameters('C:\masks\EllipseMask.bmp');
            testCase.verifyEqual(fieldnames(q), {'imageFile'});
            testCase.verifyEqual(q.imageFile, 'EllipseMask.bmp');
        end

    end
end
