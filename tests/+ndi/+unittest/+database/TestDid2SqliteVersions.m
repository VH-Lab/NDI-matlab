classdef TestDid2SqliteVersions < matlab.unittest.TestCase
%TESTDID2SQLITEVERSIONS Versions of documents in a v2 (did2) session.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-18 [documents are versioned]; did-schema #420. The session's
%   database_update / database_retract / database_history /
%   database_read_version / database_release / database_releases /
%   database_read_as_of / database_changes_since forward to
%   ndi.database.implementations.database.did2sqlite, which forwards to
%   DID-matlab's did2.database.sqlitedb. These tests check the wrappers
%   end to end on a v2 session; DID-matlab's testSqliteDbVersions checks
%   the database itself.
%
%   The later versions are written with 'Validate', false, so the test runs
%   on a v2 schema whose root does not declare `version` yet (did-schema
%   `main` until #603). Filtered (never passed) when did2.build, a v2 schema
%   with `entity`, or a DID-matlab whose database keeps versions is missing.

    properties
        Dir
    end

    methods (TestClassSetup)
        function needVersions(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            testCase.assumeTrue(any(strcmp(methods('did2.database.sqlitedb'), 'update')), ...
                'this DID-matlab''s did2.database.sqlitedb keeps no versions');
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
        function testUpdateRetractHistoryAndReleases(testCase)
            S = ndi.setup.V2.createSession(testCase.Dir, 'd1');
            testCase.assertTrue(S.writesV2());
            d = did2.build.document('entity', struct('type', ndi.v2.vocabTerm('entity_type', 'organism'), ...
                'local_identifier', 'mouse1'), 'SessionId', S.id());
            id = char(ndi.document.idOf(d));
            S.database_add(ndi.document(d));
            testCase.verifyEqual(S.database_version(id), 1);

            S.database_release('v1', 'Note', 'first');
            p = d;   % the next version, from the body as built
            p.local_identifier = 'mouse1b';
            got = S.database_update(ndi.document(p), 'BasedOn', 1, 'Reason', 'mis-entered', 'Validate', false);
            testCase.verifyClass(got, 'ndi.document');
            testCase.verifyEqual(S.database_version(id), 2);
            testCase.verifyEqual(char(S.database_read_id(id).document_properties.local_identifier), 'mouse1b');
            testCase.verifyEqual(char(S.database_read_version(id, 1).document_properties.local_identifier), 'mouse1');
            testCase.verifyEqual(char(S.database_read_as_of('v1', id).document_properties.local_identifier), 'mouse1');
            % a second writer that read version 1 is refused
            testCase.verifyError(@() S.database_update(ndi.document(p), 'BasedOn', 1, 'Reason', 'late', 'Validate', false), ...
                'did2:database:staleVersion');

            ch = S.database_changes_since('v1');
            % the release froze every stored document, and an update adds
            % or removes none (S.database is not public: the report's own
            % denominators are compared)
            testCase.verifyGreaterThanOrEqual(ch.in_release, 1);
            testCase.verifyEqual(ch.now, ch.in_release);
            testCase.verifyEmpty(ch.added);
            testCase.verifyEmpty(ch.gone);
            testCase.verifyEqual({ch.changed.id}, {id});
            testCase.verifyEqual([ch.changed.to], 2);

            r = S.database_retract(id, 'BasedOn', 2, 'Reason', 'wrong animal', 'Validate', false);
            testCase.verifyTrue(logical(r.document_properties.retracted));
            h = S.database_history(r);   % by document (the retraction returned)
            testCase.verifyEqual([h.version], [1 2 3]);
            testCase.verifyEqual({h.operation}, {'add', 'update', 'retract'});
            % a retracted document may be written again ([alternatives are
            % ranked relations], Jess Haley, 2026-12-18)
            back = S.database_update(ndi.document(p), 'BasedOn', 3, 'Reason', 'right animal after all', 'Validate', false);
            testCase.verifyEqual(S.database_version(id), 4);
            testCase.verifyFalse(isfield(back.document_properties, 'retracted') && ...
                logical(back.document_properties.retracted));
            rel = S.database_releases();
            testCase.verifyEqual({rel.name}, {'v1'});
        end
    end
end
