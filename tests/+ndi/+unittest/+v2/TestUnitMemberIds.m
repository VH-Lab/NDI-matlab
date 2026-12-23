classdef TestUnitMemberIds < matlab.unittest.TestCase
%TESTUNITMEMBERIDS ndi.v2.unitMemberIds: a dataset's study, session and epoch filters across its databases.
%
%   did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-22 [NDI reads by dataset, with units as filters] and [time
%   places statements, participation places entities] ("membership passes
%   upward only (epoch to session to study to dataset) ... the upward
%   closure is computed, not stored"). Each database's own membership
%   (did2.database.sqlitedb/unitMembers, VH-Lab/DID-matlab#727) is faked
%   here; what is tested is the closure ACROSS databases: a linked session
%   in a study brings every member of the session from its own database,
%   and nothing passes downward. Plain data: no database, DID or schema.
%
%   The dataset below has its own database D (the study T, the session
%   entities S1 and S2, the relation s1_in_T that puts S1 in T, a person P
%   and the ingested session S1's documents a1, a2, of which a2 is placed in
%   epoch E1) and the database L of the linked session S2 (its documents
%   b1, b2, of which b2 is placed in epoch E2; S2 isPartOf T is stated in
%   D, so D's cache lists S2 in T).

    methods (Test)
        function testAStudyHoldsItsSessionsAcrossDatabases(testCase)
            [ids, den] = ndi.v2.unitMemberIds(stores(), {'T'});
            testCase.verifyEqual(ids{1}, sort({'S1', 'S2', 'T', 'a1', 'a2', 's1_in_T', 's2_in_T'}));
            testCase.verifyEqual(ids{2}, {'S2', 'b1', 'b2'}, ...
                'the linked session S2 is in T, so all of it is, from its own database');
            testCase.verifyEqual([den.units den.stores den.linked_in_units], [1 2 1]);
        end

        function testAnEpochHoldsOnlyWhatIsPlacedInIt(testCase)
            ids = ndi.v2.unitMemberIds(stores(), 'E1');
            testCase.verifyEqual(ids{1}, {'E1', 'a2'});
            testCase.verifyEmpty(ids{2});
            ids = ndi.v2.unitMemberIds(stores(), 'E2');
            testCase.verifyEmpty(ids{1});
            testCase.verifyEqual(ids{2}, {'E2', 'b2'}, ...
                'membership passes upward only: b1, of the session, is in no epoch');
        end

        function testASessionIsItsMembersInEveryDatabase(testCase)
            ids = ndi.v2.unitMemberIds(stores(), 'S2');
            testCase.verifyEqual(ids{1}, {'S2', 's2_in_T'}, ...
                'the dataset database''s documents of S2 (its entity, its isPartOf)');
            testCase.verifyEqual(ids{2}, {'S2', 'b1', 'b2'});
        end

        function testSeveralUnitsAreAnyOfThem(testCase)
            ids = ndi.v2.unitMemberIds(stores(), {'E1', 'E2'});
            testCase.verifyEqual(ids{1}, {'E1', 'a2'});
            testCase.verifyEqual(ids{2}, {'E2', 'b2'});
        end

        function testAnUnknownUnitHoldsNothing(testCase)
            [ids, den] = ndi.v2.unitMemberIds(stores(), 'nothing_here');
            testCase.verifyEmpty(ids{1});
            testCase.verifyEmpty(ids{2});
            testCase.verifyEqual(den.stores, 2, 'the denominator is still both databases');
        end

        function testAPersonIsInNoUnit(testCase)
            every = ndi.v2.unitMemberIds(stores(), {'T', 'S1', 'S2', 'E1', 'E2'});
            testCase.verifyFalse(any(strcmp(every{1}, 'P')), ...
                'a dataset-level document nothing places is in no unit; a dataset-wide read finds it');
        end
    end
end

function s = stores()
% D: the dataset's own database; L: the linked session S2's
D = containers.Map();
D('T') = {'S1', 'S2', 'T', 'a1', 'a2', 's1_in_T', 's2_in_T'};   % unitMembers(T) in D, its closure included
D('S1') = {'S1', 'a1', 'a2', 's1_in_T'};
D('S2') = {'S2', 's2_in_T'};
D('E1') = {'E1', 'a2'};
L = containers.Map();
L('S2') = {'S2', 'b1', 'b2'};
L('E2') = {'E2', 'b2'};
s = struct('sessionId', {'', 'S2'}, ...
    'unitMembers', {@(u) look(D, u), @(u) look(L, u)}, ...
    'sessionMembers', {@(x) look(D, x), @(x) look(L, x)});
end

function v = look(m, k)
v = {};
if isKey(m, k)
    v = m(k);
end
end
