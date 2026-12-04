classdef TestExperimentTOC < matlab.unittest.TestCase
    % TestExperimentTOC - tests for ndi.util.experimentTOC
    %
    % Each test builds a small directory tree in a temporary folder with
    % files of known sizes and checks the lines that experimentTOC returns.

    properties
        rootDir
    end

    methods (TestMethodSetup)
        function makeRootDir(testCase)
            testCase.rootDir = tempname;
            mkdir(testCase.rootDir);
            testCase.addTeardown(@() rmdir(testCase.rootDir, 's'));
        end
    end

    methods (Static)
        function writeBytes(fileName, nBytes)
            % WRITEBYTES - create FILENAME containing NBYTES zero bytes
            [parentDir, ~, ~] = fileparts(fileName);
            if ~isfolder(parentDir)
                mkdir(parentDir);
            end
            fid = fopen(fileName, 'w');
            fwrite(fid, zeros(1, nBytes, 'uint8'), 'uint8');
            fclose(fid);
        end
    end

    methods (Test)

        function testListsFilesWithSizesAndNestedDirectories(testCase)
            W = @ndi.unittest.util.TestExperimentTOC.writeBytes;
            W(fullfile(testCase.rootDir, 'a.txt'), 10);
            W(fullfile(testCase.rootDir, 'sub', 'b.bin'), 2048);
            W(fullfile(testCase.rootDir, 'sub', 'deeper', 'c.meta'), 3 * 1024^2);

            lines = ndi.util.experimentTOC(testCase.rootDir);

            expected = { ...
                [testCase.rootDir filesep], ...
                '    a.txt  (10 B)', ...
                '    sub/', ...
                '        b.bin  (2.0 KB)', ...
                '        deeper/', ...
                '            c.meta  (3.0 MB)'};
            testCase.verifyEqual(lines, expected);
        end

        function testEmptyDirectoryListsOnlyTheRoot(testCase)
            lines = ndi.util.experimentTOC(testCase.rootDir);
            testCase.verifyEqual(lines, {[testCase.rootDir filesep]});
        end

        function testHiddenEntriesAreSkipped(testCase)
            W = @ndi.unittest.util.TestExperimentTOC.writeBytes;
            W(fullfile(testCase.rootDir, 'visible.txt'), 1);
            W(fullfile(testCase.rootDir, '.hiddenfile'), 1);
            W(fullfile(testCase.rootDir, '.ndi', 'database.sqlite'), 1);

            lines = ndi.util.experimentTOC(testCase.rootDir);

            testCase.verifyEqual(numel(lines), 2);
            testCase.verifyTrue(any(contains(lines, 'visible.txt')));
            testCase.verifyFalse(any(contains(lines, '.hiddenfile')));
            testCase.verifyFalse(any(contains(lines, '.ndi')));
            testCase.verifyFalse(any(contains(lines, 'database.sqlite')));
        end

        function testLongDirectoriesAreSummarized(testCase)
            W = @ndi.unittest.util.TestExperimentTOC.writeBytes;
            for i = 1:5
                W(fullfile(testCase.rootDir, sprintf('f%d.dat', i)), 100);
            end

            lines = ndi.util.experimentTOC(testCase.rootDir, 'maxFilesPerDir', 2);

            expected = { ...
                [testCase.rootDir filesep], ...
                '    f1.dat  (100 B)', ...
                '    f2.dat  (100 B)', ...
                '    ... 3 more files (300 B total)'};
            testCase.verifyEqual(lines, expected);
        end

        function testOutFileMatchesReturnedLines(testCase)
            W = @ndi.unittest.util.TestExperimentTOC.writeBytes;
            W(fullfile(testCase.rootDir, 'a.txt'), 10);
            outFile = [tempname '.txt'];
            testCase.addTeardown(@() delete(outFile));

            lines = ndi.util.experimentTOC(testCase.rootDir, 'outFile', outFile);

            testCase.verifyTrue(isfile(outFile));
            written = fileread(outFile);
            testCase.verifyEqual(written, [strjoin(lines, newline) newline]);
        end

        function testPrintsWhenNoOutputRequested(testCase)
            W = @ndi.unittest.util.TestExperimentTOC.writeBytes;
            W(fullfile(testCase.rootDir, 'a.txt'), 10);
            rootDir = testCase.rootDir; %#ok<NASGU> used inside evalc
            printed = evalc('ndi.util.experimentTOC(rootDir)');
            testCase.verifyTrue(contains(printed, 'a.txt  (10 B)'));
        end

        function testNonexistentDirectoryErrors(testCase)
            missing = fullfile(testCase.rootDir, 'doesNotExist');
            testCase.verifyError(@() ndi.util.experimentTOC(missing), ?MException);
        end

    end
end
