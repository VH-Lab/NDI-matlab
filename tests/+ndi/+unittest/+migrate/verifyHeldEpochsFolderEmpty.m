function verifyHeldEpochsFolderEmpty(testCase, R)
%VERIFYHELDEPOCHSFOLDEREMPTY Verify a corpus's migrated sessions list their epochs with the session folder empty.
%
%   ndi.unittest.migrate.verifyHeldEpochsFolderEmpty(TESTCASE, R) takes the
%   report of ndi.unittest.migrate.corpusObjectEquivalence and verifies its
%   R.heldEpochs, the corpus counterpart of
%   ndi.unittest.file.TestDatabaseHeldEpochs/testAHeldEpochReadsWithTheSessionFolderEmpty:
%     DENOMINATORS FIRST: at least one session and one acquisition system
%       were read, and the v1 side listed at least one epoch;
%     every folder scan ran, and found no file group (the folder holds only
%       the .ndi copy, so an epoch listed came from the database);
%     every session with an acquisition system matches: each system lists
%       the same epoch ids as in the v1 session (a session with none on
%       either side is counted apart, R.heldEpochs.sessions_no_system).

arguments
    testCase matlab.unittest.TestCase
    R (1,1) struct
end

L = R.label;
H = R.heldEpochs;
testCase.assertGreaterThan(H.sessions, 0, sprintf( ...
    '%s: no session was read with its folder empty, so nothing below is a measurement', L));
testCase.verifyGreaterThan(H.systems, 0, sprintf('%s: no acquisition system was read', L));
testCase.verifyGreaterThan(H.epochs_v1, 0, sprintf( ...
    '%s: the v1 sessions listed no epoch, so the comparison compared nothing', L));
testCase.verifyEqual(H.folder_scan_errors, 0, sprintf( ...
    '%s: %d folder scan(s) raised (not measured)', L, H.folder_scan_errors));
testCase.verifyEqual(H.folder_file_groups, 0, sprintf( ...
    '%s: the session folders were expected to hold no epoch; the scan found %d file group(s)', ...
    L, H.folder_file_groups));
testCase.verifyEqual(H.sessions_match, H.sessions - H.sessions_no_system, sprintf( ...
    ['%s: %d of %d session(s) with an acquisition system match with the session ' ...
     'folder empty; %d of %d epoch(s) match:\n  %s'], L, H.sessions_match, ...
    H.sessions - H.sessions_no_system, H.epochs_match, H.epochs_v1, ...
    strjoin(H.mismatches(1:min(end, 10)), '\n  ')));
end
