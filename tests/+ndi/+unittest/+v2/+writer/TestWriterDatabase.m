classdef TestWriterDatabase < matlab.unittest.TestCase
%TESTWRITERDATABASE The v2 batch writer against a real did2 database.
%
%   ndi.entity.create / preview / retract, ndi.relation.create and
%   ndi.v2.batch write into a did2.database.sqlitedb (a WHERE the writer
%   accepts as it accepts a dataset or session) with one commitBatch, and
%   every commit is in the database's commit log ([every write records its
%   provenance], Jess Haley, 2026-12-21; DID-matlab claude/v2-writer).
%   Builds part of Jess Haley's [v2 writer design] (2026-12-18).
%
%   Filtered when mksqlite, did2.build, the commit log (DID-matlab
%   claude/v2-writer) or a v2 schema with `entity` is missing.

    properties
        Db
        File
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log (DID-matlab claude/v2-writer)');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods (TestMethodSetup)
        function openDb(testCase)
            d = tempname;
            mkdir(d);
            testCase.File = fullfile(d, 'writer.sqlite');
            testCase.Db = did2.database.sqlitedb(testCase.File);
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() testCase.Db.close());
        end
    end

    methods (Test)
        function testEntitiesAreWrittenOnceAndVersionedWithTheirCommit(testCase)
            db = testCase.Db;
            mice = struct('at_row', {'m1', 'm2', 'm3'}, ...
                'local_identifier', {'mouse_0001', 'mouse_0002', 'mouse_0003'}, ...
                'name', {'Mouse 1', 'Mouse 2', 'Mouse 3'}, 'notes', {'', 'ear tag lost on day 3', ''});
            r = ndi.entity.preview(db, mice, 'Type', 'organism');
            testCase.verifyEqual(r.outcomes.create, 3);
            testCase.verifyFalse(r.committed);
            testCase.verifyEqual(db.count(), 0, 'a preview writes nothing');
            r = ndi.entity.create(db, mice, 'Type', 'organism', 'By', 'tester');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(db.count(), 3);
            log = db.commits();
            testCase.verifyNumElements(log, 1);
            testCase.verifyEqual(log(1).software, 'NDI-matlab');
            testCase.verifyEqual(log(1).call, 'ndi.entity.create');
            testCase.verifyEqual(log(1).by, 'tester');
            testCase.verifyEqual(log(1).versions, 3);
            testCase.verifyEqual(log(1).commit_id, r.commit_id);
            % a re-run writes nothing, and records no commit
            r = ndi.entity.create(db, mice, 'Type', 'organism');
            testCase.verifyEqual(r.outcomes.unchanged, 3);
            testCase.verifyNumElements(db.commits(), 1);
            % a changed note is a new version of the same id, with its commit
            mice(2).notes = 'ear tag replaced';
            r = ndi.entity.create(db, mice, 'Type', 'organism', 'Reason', 'corrected note');
            testCase.verifyEqual(r.outcomes.new_version, 1);
            id = r.per_row(2).id;
            testCase.verifyEqual(db.currentVersion(id), 2);
            h = db.history(id);
            testCase.verifyEqual({h.commit_id}, {db.commits().commit_id});
            testCase.verifyEqual(db.get(id).get('notes'), 'ear tag replaced');
        end

        function testTheInputFileIsInTheCommitLog(testCase)
            f = [tempname '.csv'];
            fid = fopen(f, 'w'); fprintf(fid, 'local_identifier\nmouse_0009\n'); fclose(fid);
            testCase.addTeardown(@() delete(f));
            r = ndi.entity.create(testCase.Db, struct('local_identifier', 'mouse_0009'), ...
                'Type', 'organism', 'InputFile', f);
            testCase.verifyTrue(r.committed);
            log = testCase.Db.commits();
            [~, n, e] = fileparts(f);
            testCase.verifyEqual(log(1).input_name, [n e]);
            testCase.verifyEqual(log(1).input_sha256, ndi.v2.writer.sha256hex(f, true));
        end

        function testARelationAndARetractionWithItsDependents(testCase)
            db = testCase.Db;
            ndi.entity.create(db, struct('local_identifier', {'mouse_0001', 'mouse_0002'}), 'Type', 'organism');
            r = ndi.entity.relate(db, 'mouse_0001', 'alternative for', 'mouse_0002', 'order', 1);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            r = ndi.entity.retract(db, struct('local_identifier', 'mouse_0002'), 'Type', 'organism', ...
                'Reason', 'wrong animal');
            testCase.verifyEqual(r.refusals(1).code, 'has dependents');
            testCase.verifyFalse(r.committed);
            r = ndi.entity.retract(db, struct('local_identifier', 'mouse_0002'), 'Type', 'organism', ...
                'Reason', 'wrong animal', 'KeepDependents', true);
            testCase.verifyTrue(r.committed);
            testCase.verifyTrue(db.get(r.per_row(1).id).get('retracted'));
        end

        function testABatchWritesSeveralKindsInOneCommit(testCase)
            db = testCase.Db;
            rows = struct();
            rows.entities = {struct('rows', struct('local_identifier', 'session_2026_12_01'), ...
                                    'spec', ndi.v2.writer.kindSpec('entity', 'Session')), ...
                             struct('rows', struct('local_identifier', 'mouse_0001'), ...
                                    'spec', ndi.v2.writer.kindSpec('entity', 'organism'))};
            rows.relations = struct('rows', struct('child', 'mouse_0001', 'parent', 'session_2026_12_01'), ...
                'spec', ndi.v2.writer.kindSpec('relation', 'participates in'));
            r = ndi.v2.batch(db, rows, 'Preview', true);
            testCase.verifyEqual(r.outcomes.create, 3);
            testCase.verifyEqual(db.count(), 0);
            r = ndi.v2.batch(db, rows);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(db.count(), 3);
            log = db.commits();
            testCase.verifyEqual(log(1).versions, 3, 'one commit for the whole batch');
            r = ndi.v2.batch(db, rows);
            testCase.verifyEqual(r.outcomes.unchanged, 3);
        end
    end
end
