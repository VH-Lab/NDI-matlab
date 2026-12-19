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
                {'reference.txt', 'stimtimes.txt', 'stims_alt.mat', 'stims.mat', 'spike2data.smr'});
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
            % six visual stimulus onsets in Spike2 time (stimid, onset, frame times)
            onsets = 100 + 10.8*(0:5);
            ids = [3 1 2 3 1 2];
            txt = '';
            for i = 1:numel(onsets)
                txt = [txt sprintf('%d %.4f %.4f\n', ids(i), onsets(i), onsets(i))]; %#ok<AGROW>
            end
            ndi.unittest.setup.daq.vhprojectorSpike2Test.writeText(fullfile(r, 'stimtimes.txt'), txt);
            % the projector's clock is 5000 s ahead and runs slow by 1 part in 10^4;
            % its 4th stimulus started 0.9 s after its trigger
            late = [0 0 0 0.9 0 0];
            toAlt = @(t) (t + 5000) * (1 - 1e-4);
            MTI2 = ndi.unittest.setup.daq.vhprojectorSpike2Test.makeMTI(ids, toAlt(onsets + late));
            saveScript = []; start = 0; %#ok<NASGU>
            save(fullfile(r, 'stims_alt.mat'), 'saveScript', 'MTI2', 'start');
            files = {fullfile(r, 'stimtimes.txt'), fullfile(r, 'stims_alt.mat')};
            ev = ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.projectorEvents(files);
            % durations are measured on the projector's (slow) clock
            k = 1 / (1 - 1e-4);
            testCase.verifyEqual(ev.onset, (onsets + late)', 'AbsTol', 1e-6);
            testCase.verifyEqual(ev.offset, (onsets + late)' + k, 'AbsTol', 1e-6);
            testCase.verifyEqual(ev.setup, (onsets + late)' - 0.5*k, 'AbsTol', 1e-6);
            testCase.verifyEqual(ev.clear, (onsets + late)' + 1.1*k, 'AbsTol', 1e-6);
            testCase.verifyEqual(ev.stimid, ids');
            testCase.verifyEqual(ev.residual, -late', 'AbsTol', 1e-6);
            testCase.verifyEqual(ev.clockFit(1), k, 'RelTol', 1e-9);
            testCase.verifyEqual(numel(ev.frames), 24);
            testCase.verifyEqual(ev.frames(13:16), onsets(4) + 0.9 + k*(0:0.25:0.75)', 'AbsTol', 1e-6);
        end

        function testProjectorIsPlacedByItsTrigger(testCase)
            % the visual computer triggers the projector at the start of its 0.5 s
            % pre-time; the projector's own pre-time is 0.42 s, so its light comes
            % on 0.08 s before the visual onset
            r = fullfile(testCase.sessionDir, 't00001');
            mkdir(r);
            onsets = 100 + 10.8*(0:5);
            ids = [3 1 2 3 1 2];
            txt = '';
            for i = 1:numel(onsets)
                txt = [txt sprintf('%d %.4f %.4f\n', ids(i), onsets(i), onsets(i))]; %#ok<AGROW>
            end
            ndi.unittest.setup.daq.vhprojectorSpike2Test.writeText(fullfile(r, 'stimtimes.txt'), txt);
            % visual computer: its own clock, 0.5 s pre-time, 2 s stimulus
            visClock = onsets - 40;
            MTI2 = cell(1, numel(ids));
            for i = 1:numel(ids)
                MTI2{i} = struct('stimid', ids(i), 'startStopTimes', visClock(i) + [-0.5 0 2 5], ...
                    'frameTimes', visClock(i));
            end
            saveScript = []; start = 0; %#ok<NASGU>
            save(fullfile(r, 'stims.mat'), 'saveScript', 'MTI2', 'start');
            % projector computer: starts at the trigger (Spike2 onset - 0.5 s), 0.42 s
            % pre-time, 1 s light; its clock is 5000 s ahead
            trigger = onsets - 0.5 + 5000;
            for i = 1:numel(ids)
                MTI2{i} = struct('stimid', ids(i), 'startStopTimes', trigger(i) + [0 0.42 1.42 1.5], ...
                    'frameTimes', trigger(i) + 0.42);
            end
            save(fullfile(r, 'stims_alt.mat'), 'saveScript', 'MTI2', 'start');
            files = {fullfile(r, 'stimtimes.txt'), fullfile(r, 'stims_alt.mat'), fullfile(r, 'stims.mat')};
            ev = ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.projectorEvents(files);
            testCase.verifyEqual(ev.anchor, "trigger");
            testCase.verifyEqual(ev.onset, onsets' - 0.08, 'AbsTol', 1e-6);
            testCase.verifyEqual(ev.offset, onsets' + 0.92, 'AbsTol', 1e-6);
            testCase.verifyEqual(ev.residual, zeros(6,1), 'AbsTol', 1e-6);
            % without the visual record, the onsets are put on the visual onsets
            files = files(1:2);
            ev = testCase.verifyWarning(@() ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.projectorEvents(files), ...
                'ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:NoVisualRecord');
            testCase.verifyEqual(ev.anchor, "onset");
            testCase.verifyEqual(ev.onset, onsets', 'AbsTol', 1e-6);
        end

        function testClockFitIgnoresLateStimuli(testCase)
            spike2 = (0:20)' * 10.8;
            alt = spike2 + 3;
            alt(1) = alt(1) + 9.3;   % the first stimulus started 9.3 s late
            [p, residual] = ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.fitClock(alt, spike2);
            testCase.verifyEqual(p, [1 -3], 'AbsTol', 1e-9);
            testCase.verifyEqual(residual(1), -9.3, 'AbsTol', 1e-9);
            testCase.verifyEqual(residual(2:end), zeros(20,1), 'AbsTol', 1e-9);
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
