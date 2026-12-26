classdef GetFileRetryTest < matlab.unittest.TestCase
%GETFILERETRYTEST Offline tests of the curl retry logic in GetFile.
%   curl is replaced by a function that returns a scripted exit status for
%   each attempt, so no network or cloud account is used.

    properties
        Statuses (1,:) double   % exit status to return on each attempt
        PartialOnFailure (1,1) logical = false % write a truncated file when failing
        TargetFile (1,1) string
        Commands (1,:) string   % commands received, one per attempt
    end

    methods (TestMethodSetup)
        function makeTarget(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            folder = testCase.applyFixture(TemporaryFolderFixture);
            testCase.TargetFile = fullfile(folder.Folder, 'download.bin');
            testCase.Commands = strings(1, 0);
            testCase.PartialOnFailure = false;
        end
    end

    methods
        function [status, result] = fakeCurl(testCase, command)
            testCase.Commands(end+1) = string(command);
            status = testCase.Statuses(numel(testCase.Commands));
            result = '';
            if status ~= 0
                result = sprintf('curl: (%d) scripted failure', status);
            end
            if status == 0
                testCase.writeTarget('complete');
            elseif testCase.PartialOnFailure
                testCase.writeTarget('part');
            end
        end

        function writeTarget(testCase, text)
            fid = fopen(testCase.TargetFile, 'w');
            fwrite(fid, text);
            fclose(fid);
        end

        function [b, answer] = download(testCase, statuses)
            testCase.Statuses = statuses;
            getter = ndi.cloud.api.implementation.files.GetFile( ...
                'downloadURL', "https://example.com/file?signature=abc", ...
                'downloadedFile', testCase.TargetFile);
            getter.retryPause = 0;
            getter.commandRunner = @(command) testCase.fakeCurl(command);
            [b, answer] = getter.execute();
        end
    end

    methods (Test)
        function testSuccessRunsOnce(testCase)
            b = testCase.download(0);
            testCase.verifyTrue(b);
            testCase.verifyNumElements(testCase.Commands, 1);
        end

        function testConnectionResetIsRetried(testCase)
            % Exit 35 is what failed the nightly dev run of 2026-12-26.
            b = testCase.download([35 56 0]);
            testCase.verifyTrue(b);
            testCase.verifyNumElements(testCase.Commands, 3);
            testCase.verifyEqual(fileread(testCase.TargetFile), 'complete');
        end

        function testGivesUpAfterThreeAttempts(testCase)
            [b, answer] = testCase.download([35 35 56 0]);
            testCase.verifyFalse(b);
            testCase.verifyNumElements(testCase.Commands, 3);
            testCase.verifySubstring(answer, '(56)');
        end

        function testHttpErrorIsNotRetried(testCase)
            [b, answer] = testCase.download([22 0]);
            testCase.verifyFalse(b);
            testCase.verifyNumElements(testCase.Commands, 1);
            testCase.verifySubstring(answer, '(22)');
        end

        function testPartialFileIsRemovedOnFailure(testCase)
            testCase.PartialOnFailure = true;
            b = testCase.download([18 18 18]);
            testCase.verifyFalse(b);
            testCase.verifyFalse(isfile(testCase.TargetFile));
        end

        function testExistingFileIsKeptOnFailure(testCase)
            testCase.writeTarget('earlier');
            b = testCase.download(22);
            testCase.verifyFalse(b);
            testCase.verifyEqual(fileread(testCase.TargetFile), 'earlier');
        end

        function testCommandHasTimeLimits(testCase)
            testCase.download(0);
            testCase.verifySubstring(testCase.Commands(1), '--connect-timeout 30');
            testCase.verifySubstring(testCase.Commands(1), '--speed-time 120');
        end
    end
end
