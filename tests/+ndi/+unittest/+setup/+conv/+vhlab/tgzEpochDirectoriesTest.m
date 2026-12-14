classdef tgzEpochDirectoriesTest < matlab.unittest.TestCase
    % TGZEPOCHDIRECTORIESTEST - tests of ndi.setup.conv.vhlab.tgzEpochDirectories
    %
    %   Builds a small experiment directory with two epoch subdirectories (one
    %   with a hidden file and a nested folder), a hidden subdirectory and a
    %   file at the top, then checks the archives that are made, their
    %   contents after unpacking, and the DryRun / Overwrite / OutputDir /
    %   IncludeHidden options.

    properties
        Root
        Experiment
    end

    methods (TestMethodSetup)
        function makeExperiment(testCase)
            testCase.Root = tempname();
            testCase.Experiment = fullfile(testCase.Root, '2006-08-17');
            mkdir(fullfile(testCase.Experiment, 't00001', 'nested'));
            mkdir(fullfile(testCase.Experiment, 't00001-001'));
            mkdir(fullfile(testCase.Experiment, '.ndi'));
            w = @ndi.unittest.setup.conv.vhlab.tgzEpochDirectoriesTest.writeText;
            w(fullfile(testCase.Experiment, 't00001', 'stims.mat'), 'stims');
            w(fullfile(testCase.Experiment, 't00001', '.t00001.epochid.ndi'), 'epoch_abc');
            w(fullfile(testCase.Experiment, 't00001', 'nested', 'frame 1.tif'), 'pixels');
            w(fullfile(testCase.Experiment, 't00001-001', 'data.bin'), repmat('x', 1, 5000));
            w(fullfile(testCase.Experiment, '.ndi', 'database.sqlite'), 'db');
            w(fullfile(testCase.Experiment, 'notes.txt'), 'notes');
            testCase.addTeardown(@() rmdir(testCase.Root, 's'));
        end
    end

    methods (Test)

        function testArchivesNextToSubdirectories(testCase)
            report = ndi.setup.conv.vhlab.tgzEpochDirectories(testCase.Experiment, 'Verbose', false);
            testCase.verifyEqual(sort(report.subdirectory), ["t00001"; "t00001-001"], ...
                'Hidden subdirectories are skipped by default.');
            testCase.verifyTrue(all(report.status == "created"));
            testCase.verifyTrue(all(report.verified));
            row = report(report.subdirectory == "t00001", :);
            testCase.verifyEqual(row.filesInFolder, 3);
            testCase.verifyEqual(row.filesInArchive, 3);
            testCase.verifyTrue(isfile(fullfile(testCase.Experiment, 't00001.tgz')));
            testCase.verifyTrue(isfile(fullfile(testCase.Experiment, 't00001-001.tgz')));
            % the originals are untouched
            testCase.verifyTrue(isfile(fullfile(testCase.Experiment, 't00001', 'stims.mat')));
            testCase.verifyTrue(isfile(fullfile(testCase.Experiment, 'notes.txt')));
        end

        function testUnpackedContentsMatch(testCase)
            ndi.setup.conv.vhlab.tgzEpochDirectories(testCase.Experiment, 'Verbose', false);
            out = fullfile(testCase.Root, 'unpacked');
            mkdir(out);
            untar(fullfile(testCase.Experiment, 't00001.tgz'), out);
            r = @ndi.unittest.setup.conv.vhlab.tgzEpochDirectoriesTest.readText;
            testCase.verifyEqual(r(fullfile(out, 't00001', 'stims.mat')), 'stims');
            testCase.verifyEqual(r(fullfile(out, 't00001', '.t00001.epochid.ndi')), 'epoch_abc', ...
                'Hidden files inside a subdirectory must be archived.');
            testCase.verifyEqual(r(fullfile(out, 't00001', 'nested', 'frame 1.tif')), 'pixels');
        end

        function testDryRunWritesNothing(testCase)
            report = ndi.setup.conv.vhlab.tgzEpochDirectories(testCase.Experiment, ...
                'DryRun', true, 'Verbose', false);
            testCase.verifyTrue(all(report.status == "would create"));
            testCase.verifyEmpty(dir(fullfile(testCase.Experiment, '*.tgz')));
        end

        function testExistingArchiveIsLeftAlone(testCase)
            ndi.setup.conv.vhlab.tgzEpochDirectories(testCase.Experiment, 'Verbose', false);
            before = dir(fullfile(testCase.Experiment, 't00001.tgz'));
            report = ndi.setup.conv.vhlab.tgzEpochDirectories(testCase.Experiment, 'Verbose', false);
            testCase.verifyTrue(all(report.status == "exists"));
            testCase.verifyTrue(all(report.verified));
            after = dir(fullfile(testCase.Experiment, 't00001.tgz'));
            testCase.verifyEqual(after.datenum, before.datenum);

            report = ndi.setup.conv.vhlab.tgzEpochDirectories(testCase.Experiment, ...
                'Overwrite', true, 'Verbose', false);
            testCase.verifyTrue(all(report.status == "created"));
        end

        function testStaleArchiveIsNotVerified(testCase)
            ndi.setup.conv.vhlab.tgzEpochDirectories(testCase.Experiment, 'Verbose', false);
            % a file added after the archive was made
            ndi.unittest.setup.conv.vhlab.tgzEpochDirectoriesTest.writeText( ...
                fullfile(testCase.Experiment, 't00001', 'late.txt'), 'late');
            report = ndi.setup.conv.vhlab.tgzEpochDirectories(testCase.Experiment, 'Verbose', false);
            row = report(report.subdirectory == "t00001", :);
            testCase.verifyEqual(row.status, "exists");
            testCase.verifyFalse(row.verified);
            testCase.verifyEqual(row.filesInFolder, 4);
            testCase.verifyEqual(row.filesInArchive, 3);
        end

        function testOutputDir(testCase)
            backup = fullfile(testCase.Root, 'backup');
            report = ndi.setup.conv.vhlab.tgzEpochDirectories(testCase.Experiment, ...
                'OutputDir', backup, 'Verbose', false);
            testCase.verifyTrue(all(report.verified));
            testCase.verifyTrue(isfile(fullfile(backup, '2006-08-17', 't00001.tgz')));
            testCase.verifyTrue(isfile(fullfile(backup, '2006-08-17', 't00001-001.tgz')));
            testCase.verifyTrue(isfile(fullfile(backup, '2006-08-17', 'notes.txt')), ...
                'Top-level files are copied with OutputDir.');
            testCase.verifyEmpty(dir(fullfile(testCase.Experiment, '*.tgz')), ...
                'Nothing should be written in the experiment directory.');

            backup2 = fullfile(testCase.Root, 'backup2');
            ndi.setup.conv.vhlab.tgzEpochDirectories(testCase.Experiment, ...
                'OutputDir', backup2, 'CopyFiles', false, 'Verbose', false);
            testCase.verifyFalse(isfile(fullfile(backup2, '2006-08-17', 'notes.txt')));
        end

        function testIncludeHidden(testCase)
            report = ndi.setup.conv.vhlab.tgzEpochDirectories(testCase.Experiment, ...
                'IncludeHidden', true, 'Verbose', false);
            testCase.verifyTrue(ismember(".ndi", report.subdirectory));
            testCase.verifyTrue(all(report.verified));
            testCase.verifyTrue(isfile(fullfile(testCase.Experiment, '.ndi.tgz')));
        end

        function testSeveralExperiments(testCase)
            second = fullfile(testCase.Root, '2006-09-11');
            mkdir(fullfile(second, 't00002'));
            ndi.unittest.setup.conv.vhlab.tgzEpochDirectoriesTest.writeText( ...
                fullfile(second, 't00002', 'a.txt'), 'a');
            report = ndi.setup.conv.vhlab.tgzEpochDirectories( ...
                [string(testCase.Experiment) string(second)], 'Verbose', false);
            testCase.verifyEqual(height(report), 3);
            testCase.verifyTrue(all(report.verified));
            testCase.verifyTrue(isfile(fullfile(second, 't00002.tgz')));
        end

        function testMissingDirectoryErrors(testCase)
            testCase.verifyError(@() ndi.setup.conv.vhlab.tgzEpochDirectories( ...
                fullfile(testCase.Root, 'nosuch'), 'Verbose', false), ...
                'ndi:setup:conv:vhlab:tgzEpochDirectories:noSuchDirectory');
        end

    end % methods (Test)

    methods (Static)
        function writeText(filename, text)
            fid = fopen(filename, 'w');
            fwrite(fid, text, 'char');
            fclose(fid);
        end

        function text = readText(filename)
            fid = fopen(filename, 'r');
            text = fread(fid, Inf, '*char')';
            fclose(fid);
        end
    end % methods (Static)

end % classdef
