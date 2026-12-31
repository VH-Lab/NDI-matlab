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
            % plate_1 has no material type here: #1573's noKindStatement
            % warning is off for this call only (withoutKindWarning)
            quiet = withoutKindWarning(); %#ok<NASGU>
            r = testCase.verifyWarningFree(@() ndi.v2.batch(db, plateRows('day_2', 'plate_1')));
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(r.held_elsewhere.inspected, 2);
            testCase.verifyEqual(r.held_elsewhere.count, 0, 'day_1 is in a dataset');
        end
    end
end

function rows = plateRows(session, plate)
% a session and one plate in it (a session-keyed entity)
rows = struct();
rows.entities = {struct('rows', struct('local_identifier', session), ...
                        'spec', ndi.v2.writer.kindSpec('entity', 'Session')), ...
                 struct('rows', struct('local_identifier', plate, 'session', session), ...
                        'spec', ndi.v2.writer.kindSpec('entity', 'material entity'))};
end

function c = withoutKindWarning()
% turn off only ndi:v2:writer:noKindStatement (VH-Lab/NDI-matlab#1573) for
% the caller's scope: the plate rows here carry no material type, and this
% check is about held_elsewhere; every other warning still fails it
s = warning('off', 'ndi:v2:writer:noKindStatement');
c = onCleanup(@() warning(s));
end
