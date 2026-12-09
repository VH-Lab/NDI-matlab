classdef TestInSessionQuery < matlab.unittest.TestCase
%TESTINSESSIONQUERY ndi.session/inSessionQuery, the session restriction that
%   database_search and database_search_edges add to every search.
%
%   [session query is member_of_session] (Decided by Jess Haley, 2026-12-09,
%   did-schema did_v2_go_forward_class_audit.md, #414; built in DID-matlab
%   #618): on a v2 database a session's documents are found by stated
%   membership, did2's `member_of_session` operator; a v1 database keeps
%   base.session_id. The v2 half's answers (equal to base.session_id on
%   today's schema, supporting documents on a stated index) are DID-matlab's
%   testSqliteDbSessionMembership*; a migrated v2 session is read end to end
%   by the TestMigrateLocalEta* workflows. These cases need no database
%   backend beyond a new v1 session folder.
%
%   UNVERIFIED: written without MATLAB; CI is the first place these run.

    methods (Test)
        function testTheDidOnThePathKnowsTheOperator(testCase)
            % the DID-matlab NDI's CI tests against (V2) has #618
            testCase.verifyTrue(ndi.session.membershipQueryKnown(), ...
                'did2.query does not know member_of_session');
            q = did2.query('', 'member_of_session', 'S1');
            testCase.verifyEqual(char(q.searchstructure(1).operation), 'member_of_session');
        end

        function testAV1SessionKeepsTheSessionIdQuery(testCase)
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
            S = ndi.session.dir('ref_insession', d);
            q = S.inSessionQuery(ndi.query('', 'isa', 'base'));
            testCase.verifyClass(q, 'ndi.query');
            ss = q.searchstructure;
            hit = arrayfun(@(t) strcmp(char(t.field), 'base.session_id') ...
                && strcmp(char(t.param1), S.id()), ss);
            testCase.verifyTrue(any(hit), 'the v1 restriction is base.session_id = the session id');
        end
    end
end
