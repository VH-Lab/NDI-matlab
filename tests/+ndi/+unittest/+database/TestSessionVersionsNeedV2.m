classdef TestSessionVersionsNeedV2 < matlab.unittest.TestCase
%TESTSESSIONVERSIONSNEEDV2 The session's version wrappers on a session whose
%   database is not v2: each says so (NDI:session:notVersioned) rather than
%   answering as if nothing had changed (did-schema [documents are
%   versioned], Jess Haley, 2026-12-18). Needs no v2 schema, so it runs where
%   TestDid2SqliteVersions is filtered.

    properties
        Dir
    end

    methods (TestMethodSetup)
        function makeDir(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
        end
    end

    methods (Test)
        function testEveryWrapperRefusesANonV2Session(testCase)
            S = ndi.session.dir('v1session', testCase.Dir);
            testCase.assumeFalse(S.writesV2(), 'this session opened as v2');
            id = 'aaaa1111bbbb2222_cccc3333dddd4444';
            calls = { ...
                @() S.database_version(id), ...
                @() S.database_update(struct('id', id), 'BasedOn', 1, 'Reason', 'r'), ...
                @() S.database_retract(id, 'BasedOn', 1, 'Reason', 'r'), ...
                @() S.database_history(id), ...
                @() S.database_read_version(id, 1), ...
                @() S.database_release('r1'), ...
                @() S.database_releases(), ...
                @() S.database_read_as_of('r1', id), ...
                @() S.database_changes_since('r1')};
            for k = 1:numel(calls)
                testCase.verifyError(calls{k}, 'NDI:session:notVersioned', func2str(calls{k}));
            end
        end
    end
end
