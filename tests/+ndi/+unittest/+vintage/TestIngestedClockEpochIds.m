classdef TestIngestedClockEpochIds < matlab.unittest.TestCase
%TESTINGESTEDCLOCKEPOCHIDS The epoch-index build keeps a clock row for every ingested epoch a read asks about.
%
%   ndi.daq.system/buildepochtable asks its reader
%   (ndi.daq.reader/ingested2epochs_t0t1_epochclock) for the clocks of
%   every ingested epoch of the navigator's table: those of the ingested
%   documents in either vintage and those ndi.vintage.heldEpochs holds.
%   ndi.vintage.epochIndexBuild kept rows only for the V_eta and held ones,
%   so Dab's 25 epochs kept whole as v1 `epochfiles_ingested` were rebuilt
%   and written by the first read of every migrated session
%   (ndi.vintage.ingestedArchives/fromIndexOrRead, 3.5 s of the 11.6 s v2
%   probe read, NDI-matlab run 52744713634). The build now asks for
%   ndi.vintage.ingestedClockEpochIds, checked here with hand-made E
%   structs (no session or database).
%
%   UNVERIFIED: written without MATLAB; CI is the first place these run.

    methods (Test)
        function testAV1KeptEpochIsAsked(testCase)
            E = struct('epoch_id', {'k1', 'm1'}, 'files', {{}, {}}, ...
                'probemap', {[], []}, 'vintage', {'v1', 'V_eta'});
            ids = ndi.vintage.ingestedClockEpochIds(E, {'h1', 'h2'});
            fprintf('  DENOMINATOR: 2 ingested documents (1 v1, 1 V_eta), 2 held; %d id(s) asked\n', ...
                numel(ids));
            testCase.verifyEqual(ids, {'k1', 'm1', 'h1', 'h2'}, ...
                'the v1-kept epoch k1 is not among the epochs whose clocks are built');
        end

        function testEachOnceNoneEmpty(testCase)
            E = struct('epoch_id', {'a', '', 'b'}, 'files', {{}, {}, {}}, ...
                'probemap', {[], [], []}, 'vintage', {'v1', 'V_eta', 'V_eta'});
            ids = ndi.vintage.ingestedClockEpochIds(E, {'b', 'c', ''});
            testCase.verifyEqual(ids, {'a', 'b', 'c'});
        end

        function testNoneGivenIsEmpty(testCase)
            E = struct('epoch_id', {}, 'files', {}, 'probemap', {}, 'vintage', {});
            ids = ndi.vintage.ingestedClockEpochIds(E, {});
            testCase.verifyEmpty(ids);
        end
    end
end
