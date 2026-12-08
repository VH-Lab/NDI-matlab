classdef TestDid2SqliteBatchRemove < matlab.unittest.TestCase
%TESTDID2SQLITEBATCHREMOVE A list removed from a v2 session is one did2 batch; the session index is read through NDI.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley: 2026-12-01 [session membership is its own table]; 2026-12-02 [the
%   session index is updated incrementally], [a query may join v1 and v2
%   documents]; 2026-12-03 [the session index has a batch remove], [a batch
%   remove rebuilds past 1% or 200 documents]. Waltham-Data-Science/did-schema#414.
%
%   The index and its thresholds are DID-matlab's (did2.database.sqlitedb,
%   tested there). What is tested here is NDI's side: ndi.database/remove
%   hands a list to did2 as one batch (observable as all-or-none: with
%   OnMissing 'error' and one id missing, nothing is removed, where the old
%   one-at-a-time loop had removed the ids before it), the OnMissing
%   options still behave, and the index is read through did2sqlite.
%
%   On did-schema `main` the index is in 'session_id' mode (base declares
%   session_id), so each document's one row is its session.
%
%   Filtered (never passed) when did2.build, a v2 schema with `entity`, or
%   DID-matlab's session index (sqlitedb/sessionMembers) is missing.

    properties
        Dir
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            testCase.assumeTrue(any(strcmp(methods('did2.database.sqlitedb'), 'sessionMembers')), ...
                'DID-matlab has no session index (did2.database.sqlitedb/sessionMembers)');
        end
    end

    methods (TestMethodSetup)
        function makeDir(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
        end
    end

    methods (Test)
        function testAListIsRemovedAsOneBatch(testCase)
            [S, ids] = testCase.sessionWithSubjects(4);
            db = testCase.openDb(S);
            n0 = numel(db.alldocids());
            fprintf('batch remove: %d documents stored, %d subjects added\n', n0, numel(ids));

            % all or none: one id missing and OnMissing 'error' removes nothing
            testCase.verifyError(@() db.remove([ids(1:2), {'no_such_document_id'}], ...
                'OnMissing', 'error'), 'NDI:did2sqlite:missingDocument');
            testCase.verifyEqual(numel(db.alldocids()), n0, ...
                'the batch was refused whole: nothing was removed');

            % 'ignore' (the default) removes the stored ids and skips the other
            db.remove([ids(1:2), {'no_such_document_id'}]);
            testCase.verifyEqual(numel(db.alldocids()), n0 - 2);
            testCase.verifyFalse(any(ismember(ids(1:2), db.alldocids())));
            testCase.verifyTrue(all(ismember(ids(3:4), db.alldocids())));

            % 'warn' warns for the missing one and removes the stored one
            testCase.verifyWarning(@() db.remove([ids(3), ids(1)], 'OnMissing', 'warn'), ...
                'NDI:did2sqlite:missingDocument');
            testCase.verifyFalse(ismember(ids(3), db.alldocids()));

            % ndi.document objects and a repeated id in one list
            d4 = S.database_search(ndi.query('base.id', 'exact_string', ids{4}, ''));
            testCase.assertNumElements(d4, 1);
            db.remove([d4, d4]);
            testCase.verifyFalse(ismember(ids(4), db.alldocids()));
        end

        function testDatabaseRmAndClearRemoveEverythingNamed(testCase)
            [S, ids] = testCase.sessionWithSubjects(3);
            q = ndi.query('', 'isa', 'entity', '');
            nEntities = numel(S.database_search(q));
            S.database_rm(ids(1:2));
            testCase.verifyEqual(numel(S.database_search(q)), nEntities - 2);
            S.database_rm(ids(1:2));   % again: not an error by default
            testCase.verifyEqual(numel(S.database_search(q)), nEntities - 2);
            S.database_clear('yes');
            db = testCase.openDb(S);
            testCase.verifyEmpty(db.alldocids(), 'database_clear left documents');
        end

        function testTheSessionIndexIsReadThroughNdi(testCase)
            [S, ids] = testCase.sessionWithSubjects(2);
            db = testCase.openDb(S);
            mode = db.sessionMembershipMode();
            fprintf('session index mode: %s\n', mode);
            testCase.verifyTrue(any(strcmp(mode, {'session_id', 'stated'})));
            members = db.sessionMembers(S.id());
            testCase.verifyTrue(all(ismember(ids, members)), 'the subjects are members of the session');
            testCase.verifyEqual(db.sessionsOf(ids{1}), {S.id()});
            d = S.database_search(ndi.query('base.id', 'exact_string', ids{2}, ''));
            testCase.verifyEqual(db.sessionsOf(d{1}), {S.id()}, 'an ndi.document is read by its id');
            rows = db.sessionMembership();
            testCase.verifyTrue(all(ismember(ids, {rows.document_id})));
            report = db.rebuildSessionMembership();
            testCase.verifyEqual(report.documents, numel(db.alldocids()), 'the denominator');
            check = db.verifySessionMembership('Quiet', true);
            testCase.verifyTrue(check.same, 'the stored index is what a full rebuild writes');
            db.remove(ids(1));
            testCase.verifyFalse(ismember(ids(1), db.sessionMembers(S.id())), ...
                'a removed document leaves the index');
            testCase.verifyEmpty(db.sessionsOf(ids{1}));
        end

        function testASearchCountsItsMatchesByLayout(testCase)
            [S, ids] = testCase.sessionWithSubjects(2);
            v1 = ndi.document('sorting_parameters', 'base.name', 'a', 'base.session_id', S.id());
            S.database_add(v1);
            % one query joining a did_v1 path and a v2 one ([a query may join
            % v1 and v2 documents])
            q = ndi.query('base.id', 'exact_string', ids{1}, '') | ...
                ndi.query('base.id', 'exact_string', v1.id(), '');
            [docs, C] = S.database_search(q);
            fprintf('joined search: %s\n', C.report);
            testCase.verifyNumElements(docs, 2);
            testCase.verifyEqual(C.total, 2);
            testCase.verifyEqual(C.v1_nested, 1, 'the did_v1 document');
            testCase.verifyEqual(C.v2_nested + C.v2_flat, 1, 'the v2 entity');
            testCase.verifyEqual(C.other, 0);
            docs1 = S.database_search(q);
            testCase.verifyEqual(cellfun(@(d) d.id(), docs1, 'UniformOutput', false), ...
                cellfun(@(d) d.id(), docs, 'UniformOutput', false), 'the first output is unchanged');
        end
    end

    methods (Access = private)
        function [S, ids] = sessionWithSubjects(testCase, n)
            S = ndi.setup.V2.createSession(testCase.Dir, 'd1');
            testCase.assertTrue(S.writesV2());
            ids = cell(1, n);
            for k = 1:n
                sub = ndi.subject(sprintf('mouse%d@nosuchlab.org', k), '');
                S.database_add(sub.newdocument(S));
                ids{k} = sub.id();
            end
        end

        function db = openDb(testCase, S)
            db = ndi.database.fun.opendatabase(fullfile(testCase.Dir, '.ndi'), S.id());
            testCase.assertClass(db, 'ndi.database.implementations.database.did2sqlite');
        end
    end
end
