classdef vhlabNpImecdirTest < matlab.unittest.TestCase
    % VHLABNPIMECDIRTEST - tests for ndi.setup.file.navigator.vhlab_np_imecdir
    % and the vhlab 'vhneuropixelsGLX_spike2' DAQ system that uses it.
    %
    % Each test builds a small session directory of empty placeholder files
    % laid out like a SpikeGLX recording and checks which epochs are found.
    %
    %   "vision rig" layout (vhneuropixelsGLX_spike2): probe files in a
    %       *_gN/*_gN_imec0/ subdirectory
    %   "other rig" layout (vhneuropixelsGLX): probe files at the top of *_gN/

    properties
        sessionDir
    end

    properties (Constant)
        Patterns = {'.*\.imec0\.ap\.bin$', '.*\.imec0\.ap\.meta$', ...
            '.*\.nidq\.meta$', '^epochprobemap\.txt$'};
    end

    methods (TestMethodSetup)
        function makeSessionDir(testCase)
            testCase.sessionDir = tempname;
            mkdir(testCase.sessionDir);
            testCase.addTeardown(@() rmdir(testCase.sessionDir, 's'));
        end
    end

    methods (Static)
        function touch(fileName)
            % TOUCH - create an empty file, making parent directories
            parentDir = fileparts(fileName);
            if ~isfolder(parentDir)
                mkdir(parentDir);
            end
            fid = fopen(fileName, 'w');
            fclose(fid);
        end

        function makeVisionRun(sessionDir, run)
            % MAKEVISIONRUN - a SpikeGLX run with the probe in RUN_imec0/
            T = @ndi.unittest.setup.file.navigator.vhlabNpImecdirTest.touch;
            r = fullfile(sessionDir, run);
            stem = [run '_t0'];
            T(fullfile(r, [stem '.nidq.bin']));
            T(fullfile(r, [stem '.nidq.meta']));
            T(fullfile(r, 'epochprobemap.txt'));
            T(fullfile(r, 'reference.txt'));
            T(fullfile(r, [run '_imec0'], [stem '.imec0.ap.bin']));
            T(fullfile(r, [run '_imec0'], [stem '.imec0.ap.meta']));
        end

        function makeOtherRigRun(sessionDir, run)
            % MAKEOTHERRIGRUN - a SpikeGLX run with the probe files at the top
            T = @ndi.unittest.setup.file.navigator.vhlabNpImecdirTest.touch;
            r = fullfile(sessionDir, run);
            stem = [run '_t0'];
            T(fullfile(r, [stem '.nidq.bin']));
            T(fullfile(r, [stem '.nidq.meta']));
            T(fullfile(r, 'epochprobemap.txt'));
            T(fullfile(r, [stem '.imec0.ap.bin']));
            T(fullfile(r, [stem '.imec0.ap.meta']));
        end

        function names = basenames(files)
            names = cell(size(files));
            for i = 1:numel(files)
                [~, n, e] = fileparts(files{i});
                names{i} = [n e];
            end
        end
    end

    methods (Test)

        function testVisionLayoutFormsOneEpochPerRun(testCase)
            C = 'ndi.unittest.setup.file.navigator.vhlabNpImecdirTest';
            feval([C '.makeVisionRun'], testCase.sessionDir, 'Epoch1_g0');
            feval([C '.makeVisionRun'], testCase.sessionDir, 'Epoch12_g1');

            % Kilosort output inside the imec directory is ignored
            T = @ndi.unittest.setup.file.navigator.vhlabNpImecdirTest.touch;
            T(fullfile(testCase.sessionDir, 'Epoch1_g0', 'Epoch1_g0_imec0', 'spike_times.npy'));
            T(fullfile(testCase.sessionDir, 'Epoch1_g0', 'Epoch1_g0_imec0', 'rez2.mat'));
            % Spike2 stimulus directories and an empty directory are not epochs
            T(fullfile(testCase.sessionDir, 't00001', 'spike2data.smr'));
            T(fullfile(testCase.sessionDir, 't00001', 'reference.txt'));
            mkdir(fullfile(testCase.sessionDir, 'kilosort'));
            T(fullfile(testCase.sessionDir, 'subject.txt'));

            S = ndi.session.dir('npexp', testCase.sessionDir);
            nav = ndi.setup.file.navigator.vhlab_np_imecdir(S, testCase.Patterns);
            groups = nav.selectfilegroups_disk();

            testCase.assertEqual(numel(groups), 2);
            ids = cellfun(@(g) nav.epochid(1, g), groups, 'UniformOutput', false);
            testCase.verifyEqual(sort(ids(:)), sort({'Epoch1_g0'; 'Epoch12_g1'}));

            g = groups{strcmp(ids, 'Epoch1_g0')};
            names = feval([C '.basenames'], g);
            testCase.verifyEqual(sort(names(:)), sort({'Epoch1_g0_t0.nidq.meta'; ...
                'epochprobemap.txt'; 'Epoch1_g0_t0.imec0.ap.bin'; 'Epoch1_g0_t0.imec0.ap.meta'}));

            % files from the run directory come first, so the stock
            % first-file-based bookkeeping sees the run directory
            [firstDir, ~] = fileparts(g{1});
            testCase.verifyEqual(firstDir, fullfile(nav.path(), 'Epoch1_g0'));
        end

        function testOtherRigLayoutIsNotClaimed(testCase)
            % Probe files at the top of the run directory belong to
            % vhneuropixelsGLX; this navigator must not form epochs there.
            ndi.unittest.setup.file.navigator.vhlabNpImecdirTest.makeOtherRigRun(...
                testCase.sessionDir, 'Epoch1_g0');
            S = ndi.session.dir('npexp', testCase.sessionDir);
            nav = ndi.setup.file.navigator.vhlab_np_imecdir(S, testCase.Patterns);
            testCase.verifyEmpty(nav.selectfilegroups_disk());
        end

        function testLayoutsAreMutuallyExclusive(testCase)
            % In a session with both layouts, the stock epochdir navigator
            % with the vhneuropixelsGLX patterns finds only the other-rig run
            % and vhlab_np_imecdir finds only the vision-rig run.
            ndi.unittest.setup.file.navigator.vhlabNpImecdirTest.makeVisionRun(...
                testCase.sessionDir, 'Vis1_g0');
            ndi.unittest.setup.file.navigator.vhlabNpImecdirTest.makeOtherRigRun(...
                testCase.sessionDir, 'Other1_g0');
            S = ndi.session.dir('npexp', testCase.sessionDir);

            visNav = ndi.setup.file.navigator.vhlab_np_imecdir(S, testCase.Patterns);
            visGroups = visNav.selectfilegroups_disk();
            testCase.assertEqual(numel(visGroups), 1);
            testCase.verifyEqual(visNav.epochid(1, visGroups{1}), 'Vis1_g0');

            glxConfig = ndi.setup.DaqSystemConfiguration.fromLabDevice('vhlab', 'vhneuropixelsGLX');
            glxNav = ndi.file.navigator.epochdir(S, cellstr(glxConfig.FileParameters));
            glxGroups = glxNav.selectfilegroups_disk();
            testCase.assertEqual(numel(glxGroups), 1);
            testCase.verifyEqual(glxNav.epochid(1, glxGroups{1}), 'Other1_g0');
        end

        function testIncompleteRunIsSkipped(testCase)
            % A run missing the probe .meta file is not an epoch.
            ndi.unittest.setup.file.navigator.vhlabNpImecdirTest.makeVisionRun(...
                testCase.sessionDir, 'Epoch1_g0');
            delete(fullfile(testCase.sessionDir, 'Epoch1_g0', 'Epoch1_g0_imec0', ...
                'Epoch1_g0_t0.imec0.ap.meta'));
            S = ndi.session.dir('npexp', testCase.sessionDir);
            nav = ndi.setup.file.navigator.vhlab_np_imecdir(S, testCase.Patterns);
            testCase.verifyEmpty(nav.selectfilegroups_disk());
        end

        function testNonImecSubdirectoryIsIgnored(testCase)
            % Probe files in a subdirectory that is not *_imecN do not count.
            T = @ndi.unittest.setup.file.navigator.vhlabNpImecdirTest.touch;
            r = fullfile(testCase.sessionDir, 'Epoch1_g0');
            T(fullfile(r, 'Epoch1_g0_t0.nidq.meta'));
            T(fullfile(r, 'epochprobemap.txt'));
            T(fullfile(r, 'catgt_out', 'Epoch1_g0_t0.imec0.ap.bin'));
            T(fullfile(r, 'catgt_out', 'Epoch1_g0_t0.imec0.ap.meta'));
            S = ndi.session.dir('npexp', testCase.sessionDir);
            nav = ndi.setup.file.navigator.vhlab_np_imecdir(S, testCase.Patterns);
            testCase.verifyEmpty(nav.selectfilegroups_disk());
        end

        function testHiddenFilesAreSkipped(testCase)
            % macOS '._' AppleDouble files (common on network volumes) must
            % not be added to the epoch.
            ndi.unittest.setup.file.navigator.vhlabNpImecdirTest.makeVisionRun(...
                testCase.sessionDir, 'Epoch1_g0');
            T = @ndi.unittest.setup.file.navigator.vhlabNpImecdirTest.touch;
            T(fullfile(testCase.sessionDir, 'Epoch1_g0', '._Epoch1_g0_t0.nidq.meta'));
            T(fullfile(testCase.sessionDir, 'Epoch1_g0', 'Epoch1_g0_imec0', '._Epoch1_g0_t0.imec0.ap.bin'));
            S = ndi.session.dir('npexp', testCase.sessionDir);
            nav = ndi.setup.file.navigator.vhlab_np_imecdir(S, testCase.Patterns);
            groups = nav.selectfilegroups_disk();
            testCase.assertEqual(numel(groups), 1);
            testCase.verifyEqual(numel(groups{1}), 4);
            testCase.verifyFalse(any(contains(groups{1}, [filesep '._'])));
        end

        function testRundirname(testCase)
            s = fullfile(filesep, 'data', 'sess');
            f = fullfile(s, 'Epoch3_g0', 'Epoch3_g0_imec0', 'x.imec0.ap.bin');
            testCase.verifyEqual(ndi.setup.file.navigator.vhlab_np_imecdir.rundirname(s, f), 'Epoch3_g0');
            f = fullfile(s, 'Epoch3_g0', 'x.nidq.meta');
            testCase.verifyEqual(ndi.setup.file.navigator.vhlab_np_imecdir.rundirname(s, f), 'Epoch3_g0');
        end

        function testDaqSystemConfiguration(testCase)
            c = ndi.setup.DaqSystemConfiguration.fromLabDevice('vhlab', 'vhneuropixelsGLX_spike2');
            testCase.verifyEqual(char(c.FileNavigatorClass), 'ndi.setup.file.navigator.vhlab_np_imecdir');
            testCase.verifyEqual(char(c.DaqReaderClass), 'ndi.daq.reader.mfdaq.ndr');
            testCase.verifyEqual(char(c.DaqReaderFileParameters), 'neuropixelsGLX');
            testCase.verifyEqual(cellstr(c.FileParameters), testCase.Patterns);
        end

        function testVhlabSessionFindsVisionRunOnce(testCase)
            % With all vhlab DAQ systems added, the vision-rig run is found by
            % vhneuropixelsGLX_spike2 and not by vhneuropixelsGLX.
            ndi.unittest.setup.file.navigator.vhlabNpImecdirTest.makeVisionRun(...
                testCase.sessionDir, 'Epoch1_g0');
            S = ndi.setup.vhlab('npexp', testCase.sessionDir);

            d = S.daqsystem_load('name', '^vhneuropixelsGLX_spike2$');
            testCase.assertNotEmpty(d);
            if iscell(d), d = d{1}; end
            testCase.verifyClass(d.filenavigator, 'ndi.setup.file.navigator.vhlab_np_imecdir');
            testCase.verifyEqual(numel(d.filenavigator.selectfilegroups_disk()), 1);

            g = S.daqsystem_load('name', '^vhneuropixelsGLX$');
            testCase.assertNotEmpty(g);
            if iscell(g), g = g{1}; end
            testCase.verifyEmpty(g.filenavigator.selectfilegroups_disk());
        end

    end
end
