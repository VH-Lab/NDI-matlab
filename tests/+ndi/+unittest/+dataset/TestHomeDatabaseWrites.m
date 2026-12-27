classdef TestHomeDatabaseWrites < matlab.unittest.TestCase
%TESTHOMEDATABASEWRITES A write goes to the one database that holds the document.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-26 [linked-session search follows home-database writes]:
%   "Writes route by home database first; then a linked session's
%   `database_search` includes the dataset database's members of that
%   session (option (b)). Option (a), the current view, stays until then."
%   Tracked in VH-Lab/NDI-matlab#1477. These tests are the first part: a
%   LINKED session opened through its dataset reaches two databases (its
%   folder's and, as datasetDatabase, the dataset's), and every write of a
%   document goes to the one that holds it (ndi.session/homeDatabase):
%   database_rm, database_add (refused for a document the other database
%   already holds) and the version calls. ndi.dataset/database_rm removes a
%   stated document that only a linked session's folder holds through that
%   session. The session's search is unchanged (option (a)).
%
%   Each test builds its own small v2 dataset (ndi.setup.V2.createDataset)
%   and links a new session to it (ndi.setup.V2.createSession,
%   ndi.dataset/add_linked_session), as TestLinkedSessions and TestSameAs
%   do. A document of the session that the dataset's database holds is
%   written there directly (a v1-template document whose base.session_id is
%   the session's, which did2 stores stamped did_v1 and the session index
%   lists as a member of that session), since nothing in NDI writes one
%   there on purpose yet.
%
%   Filtered (never passed) without did2.build, did2.validate.v1Document or
%   a v2 DID_SCHEMA_PATH.
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    properties
        Dir
        DatasetPath
        Dataset
        DatasetId
        Folder
        SessionId
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.validate.v1Document')), ...
                'did2.validate.v1Document (DID-matlab #270) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
            % the test's subject is typed 'organism' only; the term
            % registry is not what is tested here
            if ~isempty(which('did2.schema.termIndex'))
                prev = did2.schema.cache.strictMode('TermRegistry', false);
                testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
            end
        end
    end

    methods (TestMethodSetup)
        function linkedDataset(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
            testCase.DatasetId = char(ndi.ido.unique_id());
            dsDocs = ndi.setup.V2.entityDocuments('dataset', struct('name', 'home writes'), ...
                struct(), 'SessionId', testCase.DatasetId, 'Id', testCase.DatasetId);
            testCase.DatasetPath = fullfile(testCase.Dir, 'ds');
            ndi.setup.V2.createDataset(testCase.DatasetPath, 'home writes', ...
                testCase.DatasetId, dsDocs, {}, 'Progress', false);
            ds = ndi.dataset.dir(testCase.DatasetPath);
            testCase.Folder = fullfile(testCase.Dir, 'linked');
            mkdir(testCase.Folder);
            S2 = ndi.setup.V2.createSession(testCase.Folder, 'linked');
            testCase.SessionId = char(S2.id());
            ds.add_linked_session(S2);
            testCase.Dataset = ndi.dataset.dir(testCase.DatasetPath);
            notes = testCase.Dataset.session_notes();
            testCase.assertTrue(contains(notes{1}, '0 ingested and 1 linked'), notes{1});
        end
    end

    methods (Test)
        function testALinkedSessionReachesTheDatasetDatabase(testCase)
            % the premise: opened through its dataset, the session holds a
            % second database, and a document only that one holds is at
            % home there; a new document is at home in the folder
            d = testCase.writeIntoDatasetDatabase();
            S = testCase.Dataset.open_session(testCase.SessionId);
            testCase.verifyTrue(S.inDatasetDatabase(d.id()), ...
                'the document is at home in the dataset''s database');
            testCase.verifyFalse(S.inDatasetDatabase(char(ndi.ido.unique_id())), ...
                'an id no database holds is at home in the session''s folder');
            testCase.verifyFalse(S.inDatasetDatabase(testCase.SessionId), ...
                'the session''s own entity is in its folder');
            % opened on its own, the folder is the only database
            alone = ndi.session.dir(testCase.Folder);
            testCase.verifyFalse(alone.inDatasetDatabase(d.id()));
            % option (a) stays: the session's search does not return it
            testCase.verifyEmpty(S.database_search(ndi.v2.idQuery('exact_string', d.id(), '')), ...
                'the session view is unchanged until option (b) is built');
        end

        function testASessionRemovesADocumentFromItsHome(testCase)
            d = testCase.writeIntoDatasetDatabase();
            S = testCase.Dataset.open_session(testCase.SessionId);
            S.database_rm(d.id(), 'ErrIfNotFound', true);
            ds = ndi.dataset.dir(testCase.DatasetPath);
            testCase.verifyEmpty(ds.database_search(ndi.v2.idQuery('exact_string', d.id(), '')), ...
                'removed from the dataset''s database, where it was');
            % given as a document, too
            d2 = testCase.writeIntoDatasetDatabase();
            S = ds.open_session(testCase.SessionId);
            S.database_rm(d2);
            ds = ndi.dataset.dir(testCase.DatasetPath);
            testCase.verifyEmpty(ds.database_search(ndi.v2.idQuery('exact_string', d2.id(), '')));
        end

        function testASessionDoesNotRemoveADatasetDocumentOfNoneOfItsOwn(testCase)
            % the dataset's own entity is in the dataset's database and is a
            % member of no session: the session does not remove it by id
            S = testCase.Dataset.open_session(testCase.SessionId);
            S.database_rm(testCase.DatasetId);
            ds = ndi.dataset.dir(testCase.DatasetPath);
            testCase.verifyNotEmpty(ds.database_search(ndi.v2.idQuery('exact_string', ...
                testCase.DatasetId, '')), 'a session removes only its own');
        end

        function testASessionDoesNotAddASecondCopy(testCase)
            d = testCase.writeIntoDatasetDatabase();
            S = testCase.Dataset.open_session(testCase.SessionId);
            testCase.verifyError(@() S.database_add(d), 'NDI:session:storedInDatasetDatabase');
            alone = ndi.session.dir(testCase.Folder);
            testCase.verifyEmpty(alone.database_read_id(d.id(), 'AnySession', true), ...
                'nothing was written to the session''s folder');
        end

        function testVersionsAreReadFromTheHomeDatabase(testCase)
            d = testCase.writeIntoDatasetDatabase();
            S = testCase.Dataset.open_session(testCase.SessionId);
            testCase.verifyEqual(double(S.database_version(d.id())), 1, ...
                'its version is read where it is stored (the folder does not hold it)');
        end

        function testTheDatasetRemovesALinkedSessionsDocumentFromItsFolder(testCase)
            % a stated document only the linked session's folder holds:
            % ndi.dataset/database_rm removes it there (before, it was looked
            % for in the dataset's database and, ErrIfNotFound false, left)
            testCase.assumeTrue(ndi.v2.sessionIsStated(), ...
                'the schema does not state session membership');
            wormId = char(ndi.ido.unique_id());
            worm = ndi.setup.V2.entityDocuments('subject', struct('local_identifier', 'worm@home', ...
                'type', did2.build.term('', 'organism')), struct(), ...
                'SessionId', testCase.SessionId, 'Id', wormId);
            S = testCase.Dataset.open_session(testCase.SessionId);
            S.database_add(cellfun(@(x) ndi.document(x), worm, 'UniformOutput', false));
            testCase.assertNotEmpty(ndi.session.dir(testCase.Folder).database_read_id( ...
                wormId, 'AnySession', true), 'the worm is in the session''s folder');
            ds = ndi.dataset.dir(testCase.DatasetPath);
            found = ds.database_search(ndi.v2.idQuery('exact_string', wormId, ''));
            testCase.assertNumElements(found, 1, 'the dataset finds it through its linked session');
            ds.database_rm(found{1});
            testCase.verifyEmpty(ndi.session.dir(testCase.Folder).database_read_id( ...
                wormId, 'AnySession', true), 'removed from the folder that held it');
        end
    end

    methods
        function d = writeIntoDatasetDatabase(testCase)
            % a v1-template document of the linked session, written straight
            % into the dataset's database (stamped did_v1 by did2sqlite/do_add;
            % its base.session_id puts it in the session's index there)
            d = ndi.document('sorting_parameters', 'base.name', 'at home in the dataset', ...
                'base.session_id', testCase.SessionId);
            files = ndi.setup.V2.datasetDatabaseFiles(testCase.DatasetPath);
            w = ndi.database.implementations.database.did2sqlite( ...
                fullfile(testCase.DatasetPath, '.ndi'), 'home writes', 'load', files{1});
            w.add(d);
            testCase.assertTrue(w.has(d.id()));
            testCase.assertTrue(any(strcmp(w.sessionsOf(d.id()), testCase.SessionId)), ...
                'the dataset''s session index lists it in the linked session');
            w.db.close();
            testCase.Dataset = ndi.dataset.dir(testCase.DatasetPath);
        end
    end
end
