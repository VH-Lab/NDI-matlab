classdef TestStemGroups < matlab.unittest.TestCase
%TESTSTEMGROUPS NDI's one stem grouping routine and its matcher.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md:
%   Decided by Jess Haley, 2026-12-11 [file patterns are I-Regexp]: a rig's
%   file pattern is an I-Regexp with at most one pair of parentheses, the
%   stem; MATLAB reads it with `regexp` on ['^(?:' p ')$'].
%   Decided by Jess Haley, 2026-12-11 [epochs are equal stems]: the pattern
%   is matched against the file's path relative to the session folder,
%   '/'-separated; "Files whose captured stems are equal form one epoch;
%   within an epoch files are ordered by path name."
%   did-schema #414: NDI writes '<session>/.ndi/reference.txt', which
%   '([^/]+)/reference\.txt' would match; v1's findfilegroups never enters a
%   hidden folder, and neither does ndi.file.pattern.

    methods (Test)
        function testTheWholePathMustMatch(testCase)
            [tf, stem] = ndi.file.pattern.fullMatch('t00001/x.rhd', '([^/]+)/.*\.rhd');
            testCase.verifyTrue(tf);
            testCase.verifyEqual(stem, 't00001');
            testCase.verifyFalse(ndi.file.pattern.fullMatch('t00001/x.rhd.bak', '([^/]+)/.*\.rhd'));
            testCase.verifyFalse(ndi.file.pattern.fullMatch('referenceXtxt', 'reference\.txt'));
            testCase.verifyFalse(ndi.file.pattern.fullMatch('t1/reference.txt', 'reference\.txt'), ...
                'a pattern with no folder part matches files in the session folder only');
        end

        function testAPatternWithNoParenthesesHasNoStem(testCase)
            % MATLAB's regexp returns the whole match as the token of an
            % expression with no tokens; the stem must still be ''.
            [tf, stem] = ndi.file.pattern.fullMatch('reference.txt', 'reference\.txt');
            testCase.verifyTrue(tf);
            testCase.verifyEqual(stem, '');
            testCase.verifyFalse(ndi.file.pattern.hasStem('a\(b'));
            testCase.verifyFalse(ndi.file.pattern.hasStem('[(]x'));
            testCase.verifyTrue(ndi.file.pattern.hasStem('(.+)\.nev'));
        end

        function testEqualStemsFormOneEpochOrderedByPath(testCase)
            P = {'([^/]+)/reference\.txt', '([^/]+)/.*\.rhd', '([^/]+)/vhintan_channelgrouping\.txt'};
            L = {'.ndi/reference.txt', 't1/reference.txt', 't1/b.rhd', 't1/a.rhd', ...
                't1/vhintan_channelgrouping.txt', 't2/reference.txt', 't2/vhintan_channelgrouping.txt', ...
                't3/._c.rhd', 't3/reference.txt', 't3/c.rhd', 't3/vhintan_channelgrouping.txt'};
            [E, U] = ndi.file.pattern.stemGroups(L, P);
            testCase.verifyEqual({E.stem}, {'t1', 't3'}, ...
                't2 has no .rhd file, so it is no epoch; .ndi is a hidden folder');
            testCase.verifyEqual(E(1).files', {'t1/a.rhd', 't1/b.rhd', 't1/reference.txt', ...
                't1/vhintan_channelgrouping.txt'});
            testCase.verifyEqual(E(1).kinds', {2, 2, 1, 3});
            testCase.verifyEqual(E(2).files', {'t3/c.rhd', 't3/reference.txt', ...
                't3/vhintan_channelgrouping.txt'}, 'the ._ shadow file is not matched');
            testCase.verifyEmpty(U);
        end

        function testStemsKeepTheirFolders(testCase)
            [E, U] = ndi.file.pattern.stemGroups({'a.mat', 'a.epochprobemap.txt', 'b.mat', ...
                's/c.mat', 's/c.epochprobemap.txt', 'n.txt'}, ...
                {'(.+)\.mat', '(.+)\.epochprobemap\.txt', 'n\.txt'});
            testCase.verifyEqual({E.stem}, {'a', 's/c'});
            testCase.verifyNumElements(U, 1);
            testCase.verifyEqual(U(1).files, {'n.txt'});
        end

        function testTheSessionFolderIsListedWithoutHiddenFolders(testCase)
            r = tempname;
            mkdir(r);
            testCase.addTeardown(@() rmdir(r, 's'));
            mkdir(fullfile(r, '.ndi'));
            mkdir(fullfile(r, 't1'));
            touch = @(varargin) fclose(fopen(fullfile(r, varargin{:}), 'w'));
            touch('.ndi', 'reference.txt');
            touch('t1', 'reference.txt');
            touch('t1', 'a.rhd');
            touch('t1', '._a.rhd');
            testCase.verifyEqual(ndi.file.pattern.sessionFiles(r), {'t1/a.rhd'; 't1/reference.txt'});
            testCase.verifyEmpty(ndi.file.pattern.sessionFiles(r, 'MaxDepth', 0));
            [g, st] = ndi.file.pattern.epochFileGroups(r, {'([^/]+)/reference\.txt', '([^/]+)/.*\.rhd'});
            testCase.verifyEqual(st, {'t1'});
            testCase.verifyEqual(g{1}, {fullfile(r, 't1', 'a.rhd'); fullfile(r, 't1', 'reference.txt')});
        end

        function testDidMatlabsCopyGroupsTheSame(testCase)
            % DID-matlab's migration check carries a copy of this routine
            % (did2.convert.rigfiles.stemGroups); the two must agree.
            testCase.assumeTrue(~isempty(which('did2.convert.rigfiles.stemGroups')), ...
                'did2.convert.rigfiles (DID-matlab) is not on the path');
            P = {'([^/]+)/reference\.txt', '([^/]+)/.*\.smr', '(.+)\.mat'};
            L = {'.ndi/reference.txt', 't1/reference.txt', 't1/x.smr', 't1/y.smr', 'x.mat', ...
                't2/reference.txt', 't2/z.smr', 'q/x.mat'};
            for k = 1:numel(P)
                for j = 1:numel(P)
                    pats = P([k j]);
                    [a, ua] = ndi.file.pattern.stemGroups(L, pats);
                    [b, ub] = did2.convert.rigfiles.stemGroups(L, pats);
                    testCase.verifyEqual(a, b);
                    testCase.verifyEqual(ua, ub);
                end
            end
        end
    end
end
