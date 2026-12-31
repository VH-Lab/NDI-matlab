classdef TestWriterStandaloneSessionDatabase < matlab.unittest.TestCase
%TESTWRITERSTANDALONESESSIONDATABASE The held-elsewhere warning on a real did2 database.
%
%   Jess Haley, 2026-12-27, [a session may stand alone] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1505):
%   "the writer warns when a local identifier it writes already exists in
%   another dataset-less session". ndi.v2.writer.context gives the plan
%   CTX.standaloneHolders, which reads the database the call writes into: a
%   session there stands alone when no dataset entity is reached from it by
%   `included_in` (schema:isPartOf). Two calls into one bare database write
%   plate_1 in session day_1, then plate_1 in session day_2: a session-keyed
%   entity, so the second is a new entity, and the writer warns
%   (ndi:v2:writer:heldElsewhere) and writes it. Filed under a Data Set, day_1
%   no longer stands alone, and nothing is warned.
%
%   Filtered when mksqlite, did2.build, the commit log or a v2 schema with
%   `entity` is missing.

    properties
        Db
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
            testCase.Db = did2.database.sqlitedb(fullfile(d, 'writer.sqlite'));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() testCase.Db.close());
        end
    end

    methods (Test)
        function testAPlateAnotherLoneSessionHoldsIsWarnedAndWritten(testCase)
            db = testCase.Db;
            r = ndi.v2.batch(db, plateRows('day_1', 'plate_1'));
            testCase.assertTrue(r.committed);
            testCase.verifyTrue(r.held_elsewhere.measured);
            testCase.verifyEqual(r.held_elsewhere.count, 0, 'nothing else holds plate_1 yet');
            % the plate's material type is its kind statement: measured,
            % the plate kind-defined, and nothing warned for it
            K = r.kind_statements;
            testCase.verifyTrue(K.measured, K.why);
            testCase.verifyEqual([K.inspected K.kind_defined K.count], [2 1 0], ...
                'day_1 and plate_1 inspected; plate_1 is a material entity and states its material type');
            r = testCase.verifyWarning(@() ndi.v2.batch(db, plateRows('day_2', 'plate_1')), ...
                'ndi:v2:writer:heldElsewhere');
            testCase.verifyTrue(r.committed, 'a warning, never a refusal');
            testCase.verifyEqual(r.held_elsewhere.inspected, 2, 'the denominator: day_2 and plate_1');
            testCase.verifyEqual(r.held_elsewhere.count, 1);
            testCase.verifyEqual(r.held_elsewhere.rows(1).local_identifier, 'plate_1');
            testCase.verifyEqual(r.held_elsewhere.rows(1).holders(1).local_identifier, 'day_1');
            testCase.verifyNotEqual(r.held_elsewhere.rows(1).id, r.held_elsewhere.rows(1).holders(1).id, ...
                'two plates: the writer changes no id and merges nothing');
        end

        function testTheWarningIsInTheReportsWarnings(testCase)
            % writer spec 7.2 and 15 item 26: a `warnings` entry, found by
            % the exact local_identifier, naming both sessions; the commit
            % goes ahead
            db = testCase.Db;
            r = ndi.v2.batch(db, plateRows('day_1', 'plate_1'));
            testCase.assertTrue(r.committed);
            testCase.verifyEmpty(r.warnings, 'nothing else holds plate_1 yet');
            r = ndi.v2.batch(db, plateRows('day_2', 'Plate_1'));
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(r.held_elsewhere.inspected, 2, 'the denominator: day_2 and Plate_1');
            testCase.verifyEqual(r.held_elsewhere.count, 0, 'matched exactly: Plate_1 is not plate_1');
            testCase.verifyEmpty(r.warnings, 'matched exactly: Plate_1 is not plate_1');
            r = testCase.verifyWarning(@() ndi.v2.batch(db, plateRows('day_3', 'plate_1')), ...
                'ndi:v2:writer:heldElsewhere');
            testCase.verifyTrue(r.committed, 'a warning does not stop the commit');
            testCase.verifyEqual(r.held_elsewhere.inspected, 2, 'the denominator: day_3 and plate_1');
            testCase.assertNumElements(r.warnings, 1, 'held in day_1 only');
            x = r.warnings(1);
            testCase.verifyEqual(x.code, 'local identifier in another dataset-less session');
            testCase.verifyEqual(x.sheet, 'main');
            testCase.verifyEqual(x.part, r.held_elsewhere.rows(1).part);
            testCase.verifyEqual(x.row, r.held_elsewhere.rows(1).row);
            testCase.verifyEqual(x.names.local_identifier, 'plate_1');
            testCase.verifyEqual(x.names.session_local_identifier, 'day_3');
            day3 = r.per_row(strcmp({r.per_row.part}, 'entities{1}'));
            testCase.verifyEqual(x.names.session, day3(1).id, 'the row''s own session');
            testCase.verifyEqual(x.names.other_session_local_identifier, 'day_1');
            testCase.verifyEqual(x.names.other_ids, {r.held_elsewhere.rows(1).holders(1).id});
            testCase.verifyNotEqual(x.names.id, x.names.other_ids{1}, 'the writer changes no id');
        end

        function testASessionFiledUnderADatasetDoesNotStandAlone(testCase)
            db = testCase.Db;
            rows = plateRows('day_1', 'plate_1');
            rows.entities{end+1} = struct('rows', struct('local_identifier', 'lab_dataset'), ...
                'spec', ndi.v2.writer.kindSpec('entity', struct('node', 'NCIT:C47824', 'name', 'Data Set')));
            rows.relations = struct('rows', struct('child', 'day_1', 'parent', 'lab_dataset'), ...
                'spec', ndi.v2.writer.kindSpec('relation', struct('node', 'schema:isPartOf', 'name', 'isPartOf')));
            r = ndi.v2.batch(db, rows);
            testCase.assertEmpty(r.refusals);
            testCase.assertTrue(r.committed);
            r = testCase.verifyWarningFree(@() ndi.v2.batch(db, plateRows('day_2', 'plate_1')));
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(r.held_elsewhere.inspected, 2);
            testCase.verifyEqual(r.held_elsewhere.count, 0, 'day_1 is in a dataset');
        end
    end
end

function rows = plateRows(session, plate)
% a session and one plate in it (a session-keyed entity), with the plate's
% kind statement: material entity is a kind-defined type (did-schema main's
% binding registry: material type, EMPTY:0000354, kind_of material), so a
% plate with no material type is warned (ndi:v2:writer:noKindStatement,
% VH-Lab/NDI-matlab#1501). The assertion names the plate as the Haley rows
% do (entity + entity_session) with a value from the binding's closed list.
rows = struct();
rows.entities = {struct('rows', struct('local_identifier', session), ...
                        'spec', ndi.v2.writer.kindSpec('entity', 'Session')), ...
                 struct('rows', struct('local_identifier', plate, 'session', session), ...
                        'spec', ndi.v2.writer.kindSpec('entity', 'material entity'))};
rows.statements = struct('rows', struct('entity', plate, 'entity_session', session, ...
    'variable', struct('node', 'EMPTY:0000354', 'name', 'material type'), ...
    'term', struct('node', 'EMPTY:0000321', 'name', 'assay plate')), ...
    'spec', ndi.v2.writer.kindSpec('statement', 'assertion', 'term'));
end
