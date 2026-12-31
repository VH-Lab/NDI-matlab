classdef TestFileSessions < matlab.unittest.TestCase
%TESTFILESESSIONS Filing sessions written apart into one dataset (ndi.v2.fileSessions).
%
%   Jess Haley, 2026-12-27, [a session may stand alone] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1505, its
%   third box): "`sameAs` (T18, [same_as]) only repairs sessions written
%   apart that turn out to share an entity, and filing never changes an id".
%   V_eta tenet T18 (did_v2_duplicate_entities_plan.md, TEAM-SIGN-OFF
%   [same_as]): a pair that shares only a name is listed for a person to
%   confirm, and the confirmation writes the `sameAs`; it is stored in the
%   dataset's database, and no id is deleted or rewritten.
%
%   On a real sqlite database, with the v2 writer: plate_1 is written in
%   session day_1 and again in day_2 (two entities, the writer warns), and
%   a Data Set entity lab_dataset. Filing both sessions writes their
%   isPartOf the dataset, lists the two plates as a name-only candidate and
%   writes no sameAs; confirming the candidate writes one; nothing changes
%   an id or creates an entity. Also: ndi.v2.linkedHomes puts a sameAs in
%   the dataset's database even when one end is in a linked session's
%   folder (T18).
%
%   Filtered when mksqlite, did2.build, the commit log or a v2 schema with
%   `entity` is missing. Written without MATLAB: this PR's CI is its first run.

    properties
        Db
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods (TestMethodSetup)
        function openDb(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log (DID-matlab claude/v2-writer)');
            d = tempname;
            mkdir(d);
            testCase.Db = did2.database.sqlitedb(fullfile(d, 'writer.sqlite'));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() testCase.Db.close());
        end
    end

    methods (Test)
        function testFilingWritesIsPartOfAndChangesNoId(testCase)
            db = testCase.writeApart();
            plates = sort(idsOfLocal(db, 'plate_1'));
            testCase.assertNumElements(plates, 2, 'two plates, written apart');
            nEntities = numel(db.search(did2.query('', 'isa', 'entity')));
            r = ndi.v2.fileSessions(db, 'lab_dataset', {'day_1', 'day_2'});
            testCase.assertTrue(r.committed, strjoin(r.notes, '; '));
            testCase.verifyTrue(startsWith(r.denominator, 'DENOMINATOR: 2 session(s) named'), r.denominator);
            testCase.verifyEqual(r.sessions.state, ["filed now"; "filed now"]);
            testCase.verifyEqual(r.sessions.local_identifier, ["day_1"; "day_2"]);
            % each session isPartOf the dataset, through the writer
            ds = idsOfLocal(db, 'lab_dataset');
            testCase.assertNumElements(ds, 1);
            for k = 1:height(r.sessions)
                sid = char(r.sessions.session_id(k));
                testCase.verifyEqual(parentsOf(db, sid), ds, ...
                    sprintf('%s isPartOf lab_dataset', r.sessions.local_identifier(k)));
            end
            % the two plates share only a name: listed, not written (T18)
            testCase.assertEqual(height(r.candidates), 1);
            testCase.verifyEqual(sort(cellstr([r.candidates.incoming_id, r.candidates.existing_id])), plates);
            testCase.verifyFalse(r.candidates.confirmed);
            testCase.verifyEqual(height(r.matches), 0);
            testCase.verifyEqual(r.written, 0);
            testCase.verifyEmpty(sameAsDocs(db));
            % filing changes no id and creates no entity, a dataset included
            testCase.verifyEqual(sort(idsOfLocal(db, 'plate_1')), plates);
            testCase.verifyEqual(numel(db.search(did2.query('', 'isa', 'entity'))), nEntities);
            % day_1 no longer stands alone: plate_1 in day_3 is not warned
            w = testCase.verifyWarningFree(@() ndi.v2.batch(db, plateRows('day_3', 'plate_1')));
            testCase.verifyEqual(w.held_elsewhere.count, 0);
        end

        function testAConfirmedCandidateWritesOneSameAs(testCase)
            db = testCase.writeApart();
            r = ndi.v2.fileSessions(db, 'lab_dataset', {'day_1', 'day_2'});
            testCase.assertTrue(r.committed);
            % a person confirms the plates are one plate
            r = ndi.v2.fileSessions(db, 'lab_dataset', {'day_1', 'day_2'}, 'Confirm', r.candidates);
            testCase.assertTrue(r.committed, strjoin(r.notes, '; '));
            testCase.verifyEqual(r.sessions.state, ["already in the dataset"; "already in the dataset"]);
            testCase.verifyTrue(r.candidates.confirmed);
            testCase.verifyEqual(r.written, 1);
            s = sameAsDocs(db);
            testCase.assertNumElements(s, 1);
            testCase.verifyEqual(sort(ndi.v2.relata(s{1}.toStruct())), sort(idsOfLocal(db, 'plate_1')), ...
                'the sameAs joins the two plates; both keep their ids');
            % a re-run finds them joined and writes nothing
            again = ndi.v2.fileSessions(db, 'lab_dataset', {'day_1', 'day_2'}, 'Confirm', r.candidates);
            testCase.verifyEqual(again.joined, 1);
            testCase.verifyEqual(again.written, 0);
            testCase.verifyFalse(again.committed);
            testCase.verifyNumElements(sameAsDocs(db), 1);
        end

        function testAPreviewWritesNothing(testCase)
            db = testCase.writeApart();
            r = ndi.v2.fileSessions(db, 'lab_dataset', {'day_1', 'day_2'}, 'Preview', true);
            testCase.verifyFalse(r.committed);
            testCase.verifyEmpty(r.write.refusals);
            for k = 1:height(r.sessions)
                testCase.verifyEmpty(parentsOf(db, char(r.sessions.session_id(k))));
            end
        end

        function testTheWriterNeverCreatesTheDataset(testCase)
            db = testCase.Db;
            ndi.v2.batch(db, plateRows('day_1', 'plate_1'));
            testCase.verifyError(@() ndi.v2.fileSessions(db, 'lab_dataset', {'day_1'}), ...
                'ndi:v2:fileSessions:noDataset');
            testCase.verifyEmpty(idsOfLocal(db, 'lab_dataset'));
        end

        function testOnlyAListedPairIsConfirmed(testCase)
            db = testCase.writeApart();
            plates = idsOfLocal(db, 'plate_1');
            day1 = idsOfLocal(db, 'day_1');
            testCase.verifyError(@() ndi.v2.fileSessions(db, 'lab_dataset', {'day_1', 'day_2'}, ...
                'Confirm', {day1{1}, plates{1}}), 'ndi:v2:fileSessions:notACandidate');
            testCase.verifyEmpty(parentsOf(db, day1{1}), 'an error writes nothing');
        end

        function testASameAsIsTheDatasetsNotAFoldersDocument(testCase)
            % T18: "the relation lives in the dataset's database ... a linked
            % session's folder is not written to"; another relation to the
            % folder's entity still goes to the folder
            a = ndi.ido.unique_id(); b = ndi.ido.unique_id(); s1 = ndi.ido.unique_id();
            same = did2.build.undirectedRelation({a, b}, ndi.v2.vocabTerm('relation', 'same_as'), ...
                'SessionId', ndi.ido.unique_id());
            part = did2.build.directedRelation(a, b, ndi.v2.vocabTerm('relation', 'part_of'), ...
                'SessionId', ndi.ido.unique_id());
            sessions = struct('id', s1, 'holds', @(id) strcmp(id, a));
            homes = ndi.v2.linkedHomes({same, part}, sessions, {});
            testCase.verifyEqual(homes{1}, '', 'a sameAs is written to the dataset''s database');
            testCase.verifyEqual(homes{2}, s1, 'a relation to the folder''s entity goes to the folder');
        end
    end

    methods
        function db = writeApart(testCase)
            % day_1 and day_2, each with its own plate_1 (the writer warns),
            % and the Data Set entity lab_dataset (written by a person; the
            % writer never makes one)
            db = testCase.Db;
            r = ndi.v2.batch(db, plateRows('day_1', 'plate_1'));
            testCase.assertTrue(r.committed);
            r = testCase.verifyWarning(@() ndi.v2.batch(db, plateRows('day_2', 'plate_1')), ...
                'ndi:v2:writer:heldElsewhere');
            testCase.assertTrue(r.committed);
            rows = struct();
            rows.entities = {struct('rows', struct('local_identifier', 'lab_dataset'), ...
                'spec', ndi.v2.writer.kindSpec('entity', struct('node', 'NCIT:C47824', 'name', 'Data Set')))};
            r = ndi.v2.batch(db, rows);
            testCase.assertEmpty(r.refusals);
            testCase.assertTrue(r.committed);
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

function ids = idsOfLocal(db, local)
% the ids of the entities whose local_identifier is LOCAL
docs = db.search(and(did2.query('', 'isa', 'entity'), did2.query('local_identifier', 'exact_string', local)));
ids = cellfun(@(d) char(did2.document.idOf(d.toStruct())), docs, 'UniformOutput', false);
ids = reshape(ids, 1, []);
end

function ids = parentsOf(db, id)
% what ID is filed under (isPartOf, included_in)
ids = {};
rels = db.search(and(did2.query('', 'isa', 'directed_relation'), did2.query('', 'depends_on', 'child_id', id)));
for k = 1:numel(rels)
    p = rels{k}.toStruct();
    if ndi.v2.vocabIs('relation', ndi.v2.blockOf(p, 'directed_relation', 'relation', ''), 'included_in')
        ids = [ids, ndi.v2.edgeIds(p, 'parent_id')]; %#ok<AGROW>
    end
end
ids = reshape(ids, 1, []);
end

function docs = sameAsDocs(db)
% the sameAs relations the database holds
docs = {};
all = db.search(did2.query('', 'isa', 'undirected_relation'));
for k = 1:numel(all)
    p = all{k}.toStruct();
    if ndi.v2.vocabIs('relation', ndi.v2.blockOf(p, 'undirected_relation', 'relation', ''), 'same_as')
        docs{end+1} = all{k}; %#ok<AGROW>
    end
end
end
