classdef vhspike2SyncTest < matlab.unittest.TestCase
    % VHSPIKE2SYNCTEST - tests for the vhlab 'vhspike2_sync' DAQ system and the
    % 'sync' probe type.
    %
    % vhspike2_sync is a second logical DAQ system on the Spike2 file of a vhlab
    % visual stimulus epoch (t0000N/spike2data.smr). It has an epoch only where
    % the experimenter has written an epochprobemap.txt naming the sync
    % channel, e.g.
    %
    %   name   reference   type   devicestring        subjectstring
    %   sync   1           sync   vhspike2_sync:ai2   ferret_400.1686@vhlab.org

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

        function makeStimulusRun(sessionDir, run, withSyncProbeMap)
            % MAKESTIMULUSRUN - a vhlab visual stimulus directory, optionally
            % with a vhspike2_sync epochprobemap.txt
            W = @ndi.unittest.setup.daq.vhspike2SyncTest.writeText;
            r = fullfile(sessionDir, run);
            W(fullfile(r, 'reference.txt'), sprintf('name\tref\ttype\nctx\t1\tsinglEC\n'));
            W(fullfile(r, 'spike2data.smr'), '');
            W(fullfile(r, 'stimtimes.txt'), '');
            W(fullfile(r, 'verticalblanking.txt'), '');
            W(fullfile(r, 'stims.mat'), '');
            W(fullfile(r, 'vhintan_channelgrouping.txt'), '');
            if withSyncProbeMap
                W(fullfile(r, 'epochprobemap.txt'), sprintf([ ...
                    'name\treference\ttype\tdevicestring\tsubjectstring\n' ...
                    'sync\t1\tsync\tvhspike2_sync:ai2\tferret_400.1686@vhlab.org\n']));
            end
        end
    end

    methods (Test)

        function testDaqSystemConfiguration(testCase)
            c = ndi.setup.DaqSystemConfiguration.fromLabDevice('vhlab', 'vhspike2_sync');
            testCase.verifyEqual(char(c.DaqReaderClass), 'ndi.daq.reader.mfdaq.cedspike2');
            testCase.verifyEqual(char(c.EpochProbeMapClass), 'ndi.epoch.epochprobemap_daqsystem');
            testCase.verifyEqual(cellstr(c.FileParameters), ...
                {'reference.txt', 'spike2data.smr', 'epochprobemap.txt'});
            testCase.verifyEqual(char(c.EpochProbeMapFileParameters), 'epochprobemap.txt');
        end

        function testEpochsOnlyWhereSyncIsDeclared(testCase)
            % A stimulus run with an epochprobemap.txt is a vhspike2_sync
            % epoch; one without (e.g., a vision-only day) is not.
            ndi.unittest.setup.daq.vhspike2SyncTest.makeStimulusRun(testCase.sessionDir, 't00001', true);
            ndi.unittest.setup.daq.vhspike2SyncTest.makeStimulusRun(testCase.sessionDir, 't00002', false);

            S = ndi.session.dir('syncexp', testCase.sessionDir);
            c = ndi.setup.DaqSystemConfiguration.fromLabDevice('vhlab', 'vhspike2_sync');
            nav = ndi.file.navigator.epochdir(S, cellstr(c.FileParameters));
            groups = nav.selectfilegroups_disk();

            testCase.assertEqual(numel(groups), 1);
            testCase.verifyEqual(nav.epochid(1, groups{1}), 't00001');
        end

        function testSharesTwoFilesWithVhvisSpike2(testCase)
            % The default filematch rule (2 shared files) puts vhspike2_sync
            % and vhvis_spike2 on the same clock, so the sync rule's mapping
            % reaches the stimulus epochs.
            ndi.unittest.setup.daq.vhspike2SyncTest.makeStimulusRun(testCase.sessionDir, 't00001', true);
            S = ndi.session.dir('syncexp', testCase.sessionDir);

            cSync = ndi.setup.DaqSystemConfiguration.fromLabDevice('vhlab', 'vhspike2_sync');
            cVis  = ndi.setup.DaqSystemConfiguration.fromLabDevice('vhlab', 'vhvis_spike2');
            navSync = ndi.file.navigator.epochdir(S, cellstr(cSync.FileParameters));
            navVis  = ndi.file.navigator.epochdir(S, cellstr(cVis.FileParameters));
            gSync = navSync.selectfilegroups_disk();
            gVis  = navVis.selectfilegroups_disk();
            testCase.assertEqual(numel(gSync), 1);
            testCase.assertEqual(numel(gVis), 1);
            testCase.verifyGreaterThanOrEqual(numel(intersect(gSync{1}, gVis{1})), 2);
        end

        function testVhlabSessionHasVhspike2Sync(testCase)
            ndi.unittest.setup.daq.vhspike2SyncTest.makeStimulusRun(testCase.sessionDir, 't00001', true);
            S = ndi.setup.vhlab('syncexp', testCase.sessionDir);
            d = S.daqsystem_load('name', '^vhspike2_sync$');
            testCase.assertNotEmpty(d);
            if iscell(d), d = d{1}; end
            testCase.verifyEqual(numel(d.filenavigator.selectfilegroups_disk()), 1);
        end

        function testSyncProbeType(testCase)
            m = ndi.probe.fun.initProbeTypeMap(true);   % containers.Map
            testCase.assertTrue(isKey(m, 'sync'));
            testCase.verifyEqual(char(m('sync')), 'ndi.probe.timeseries.mfdaq');
        end

        function testSyncProbeMapLineParses(testCase)
            f = fullfile(testCase.sessionDir, 'epochprobemap.txt');
            ndi.unittest.setup.daq.vhspike2SyncTest.writeText(f, sprintf([ ...
                'name\treference\ttype\tdevicestring\tsubjectstring\n' ...
                'sync\t1\tsync\tvhspike2_sync:ai2\tferret_400.1686@vhlab.org\n']));
            epm = ndi.epoch.epochprobemap_daqsystem(f);
            testCase.assertNumElements(epm, 1);
            testCase.verifyEqual(epm(1).type, 'sync');
            ds = ndi.daq.daqsystemstring(epm(1).devicestring);
            testCase.verifyEqual(ds.devicename, 'vhspike2_sync');
            testCase.verifyEqual(ds.channellist(1), 2);
        end

    end
end
