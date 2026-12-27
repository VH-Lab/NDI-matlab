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
%   session.
%
%   The second part, option (b), with the two decisions of 2026-12-27
%   (Jess Haley, did-schema did_v2_go_forward_class_audit.md): the linked
%   session's view includes the dataset database's members of the session,
%   so it equals ndi.dataset/database_search(Q, 'Session', S) (this
%   INVERTS the option (a) check the first part made in
%   testALinkedSessionReachesTheDatasetDatabase); [a linked session's
%   documents are written to its folder]: a stated document that belongs to
%   a linked session, added through the dataset, is written to the folder;
%   [the participation check reads both databases]: a participation the
%   dataset's database already holds, by the derived id or another, is not
%   written again.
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
%   ndi.dataset/database_release checks every one of these databases for
%   staged bindings in use before it makes a release in each ([adding a
%   value to a fixed list is a widening], Jess Haley, 2026-12-21).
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
            % option (b): the session's view returns it (it pinned option
            % (a), the empty answer, until option (b) was built)
            found = S.database_search(ndi.v2.idQuery('exact_string', d.id(), ''));
            testCase.verifyNumElements(found, 1, ...
                'the linked view includes the dataset database''s members of the session');
            testCase.verifyEmpty(alone.database_search(ndi.v2.idQuery('exact_string', d.id(), '')), ...
                'opened on its own, the folder holds only its own documents');
        end

        function testTheLinkedViewIsTheDatasetFilteredToTheSession(testCase)
            d = testCase.writeIntoDatasetDatabase();
            S = testCase.Dataset.open_session(testCase.SessionId);
            % a v1-template document's stored class chain is its own class
            % only (its superclasses carry a definition and no class_name),
            % so `isa base` does not match it: its class is asked for too
            q = allQuery() | ndi.query('', 'isa', 'sorting_parameters', '');
            viaSession = idsOf(S.database_search(q));
            viaDataset = idsOf(testCase.Dataset.database_search(q, 'Session', testCase.SessionId));
            testCase.verifyTrue(any(strcmp(viaSession, d.id())), 'the dataset database''s member');
            testCase.verifyTrue(any(strcmp(viaSession, testCase.SessionId)), 'the folder''s own');
            testCase.verifyEqual(sort(viaSession), sort(viaDataset), ...
                'one answer however the data is opened');
            testCase.verifyEqual(numel(unique(viaSession)), numel(viaSession), 'each document once');
            % the readers that share the view's scope
            testCase.verifyNotEmpty(S.database_read_id(d.id()), 'read by key from the dataset''s database');
            testCase.verifyTrue(S.database_has_id(d.id()));
            testCase.verifyEmpty(S.database_read_id(testCase.DatasetId), ...
                'a dataset document of no session is not in the session''s view');
            alone = ndi.session.dir(testCase.Folder);
            testCase.verifyEmpty(alone.database_read_id(d.id()));
        end

        function testTheDatasetSearchReturnsEachDocumentOnce(testCase)
            % the dataset's search reads its own database and each linked
            % session's view, which now holds the dataset database's members
            % of that session too
            d = testCase.writeIntoDatasetDatabase();
            ds = ndi.dataset.dir(testCase.DatasetPath);
            testCase.verifyNumElements(ds.database_search(ndi.v2.idQuery('exact_string', d.id(), '')), 1);
        end

        function testTheDatasetAddsALinkedSessionsDocumentToItsFolder(testCase)
            % [a linked session's documents are written to its folder]: a
            % new worm and its participation in the linked session, added
            % through the dataset, go to the session's folder; an organism
            % nothing places stays in the dataset's database
            testCase.assumeTrue(ndi.v2.sessionIsStated(), ...
                'the schema does not state session membership');
            testCase.assumeTrue(~isempty(which('did2.build.directedRelation')), ...
                'did2.build.directedRelation is not on the path');
            [wormDocs, wormId] = testCase.newWorm('worm@dataset');
            rel = ndi.document(did2.build.directedRelation(wormId, testCase.SessionId, ...
                did2.build.term('RO:0000056', 'participates in'), ...
                'Id', char(ndi.ido.unique_id()), 'SessionId', testCase.SessionId));
            otherId = char(ndi.ido.unique_id());
            other = ndi.setup.V2.entityDocuments('subject', struct('local_identifier', 'worm@nowhere', ...
                'type', did2.build.term('', 'organism')), struct(), ...
                'SessionId', testCase.DatasetId, 'Id', otherId);
            other = reshape(cellfun(@(x) ndi.document(x), other, 'UniformOutput', false), 1, []);
            ds = ndi.dataset.dir(testCase.DatasetPath);
            ds.database_add([wormDocs, {rel}, other]);
            folder = ndi.session.dir(testCase.Folder);
            testCase.verifyNotEmpty(folder.database_read_id(wormId, 'AnySession', true), ...
                'the worm is written to the session''s folder');
            testCase.verifyNotEmpty(folder.database_read_id(rel.id(), 'AnySession', true), ...
                'and its participation');
            [inDataset, w] = testCase.datasetDatabaseHolds({wormId, rel.id(), otherId});
            w.db.close();
            testCase.verifyEqual(inDataset, [false false true], ...
                'only the organism nothing places is written to the dataset''s database');
            testCase.verifyEmpty(folder.database_read_id(otherId, 'AnySession', true));
            S = ndi.dataset.dir(testCase.DatasetPath).open_session(testCase.SessionId);
            testCase.verifyNotEmpty(S.database_read_id(wormId), 'the worm is in the session''s view');
        end

        function testTheParticipationCheckReadsBothDatabases(testCase)
            % [the participation check reads both databases]: the dataset's
            % database already holds the worm's participation in the linked
            % session (written by the v2 writer before the routing, say); a
            % worm added through the session gets no second one
            testCase.assumeTrue(ndi.v2.sessionIsStated(), ...
                'the schema does not state session membership');
            testCase.assumeTrue(~isempty(which('did2.convert.writesParticipation')) && ...
                did2.convert.writesParticipation(), ...
                'the schema does not bind "participates in", so none is written');
            for derived = [true false]
                [wormDocs, wormId] = testCase.newWorm(sprintf('worm@both%d', derived));
                relId = char(ndi.ido.unique_id());
                if derived
                    relId = did2.convert.mintId(['participates in|' testCase.SessionId], wormId);
                end
                rel = did2.build.directedRelation(wormId, testCase.SessionId, ...
                    did2.build.term('RO:0000056', 'participates in'), ...
                    'Id', relId, 'SessionId', testCase.SessionId);
                testCase.writeDocIntoDatasetDatabase(ndi.document(rel));
                S = testCase.Dataset.open_session(testCase.SessionId);
                S.database_add(wormDocs);
                folder = ndi.session.dir(testCase.Folder);
                testCase.verifyNotEmpty(folder.database_read_id(wormId, 'AnySession', true), ...
                    'the worm is written to the folder');
                rels = folder.database_search_with_dataset(ndi.query('', 'depends_on', 'child_id', wormId));
                testCase.verifyEmpty(rels, sprintf(['no second participation is written to the ' ...
                    'folder (the stored one''s id %s derived)'], ifelse(derived, 'is', 'is not')));
                % across both databases the session reaches, the fact is
                % stored once. (Not read through the linked view: the
                % dataset's session index places a relation by its ends'
                % sessions, and this fixture's dataset database holds
                % neither end, the worm nor the session entity, so it lists
                % the hand-written relation in no session. CI run
                % 52050543878 showed the view returning 0 for it.)
                S = testCase.Dataset.open_session(testCase.SessionId);
                seen = S.database_search_with_dataset(ndi.query('', 'depends_on', 'child_id', wormId));
                testCase.verifyNumElements(seen, 1, ...
                    'the folder''s and the dataset''s databases hold the subject''s participation once');
                testCase.verifyEqual(char(seen{1}.id()), relId, 'and it is the one already stored');
            end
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

    methods (Test)
        function testTheWriterWritesALinkedSessionsDocumentsToItsFolder(testCase)
            % [a linked session's documents are written to its folder], the
            % v2 writer pointed at the dataset: an epoch part of the linked
            % session, a worm that participates in the epoch and an
            % observation of the worm framed by it go to the session's
            % folder, with the two relations; a person nothing links to goes
            % to the dataset's database. A re-run finds what is in the folder
            % and writes nothing new.
            testCase.assumeTrue(ndi.v2.sessionIsStated(), ...
                'the schema does not state session membership');
            testCase.assumeTrue(~isempty(which('ndi.v2.batch')), 'ndi.v2.batch is not on the path');
            sid = testCase.SessionId;
            ent = @(type, cols, cells) struct('spec', ndi.v2.writer.kindSpec('entity', type), ...
                'rows', mainSheet(cols, cells), 'sheets', []);
            rel = @(name, cols, cells) struct('spec', ndi.v2.writer.kindSpec('relation', name), ...
                'rows', mainSheet(cols, cells), 'sheets', []);
            % a recording epoch is keyed by its session ([recording epochs are
            % keyed by session], Jess Haley, 2026-12-27): its row and every
            % reference to it name the session, here by the local_identifier
            % ndi.setup.V2.createSession gave it ('linked'); the isPartOf row
            % states the relation the epoch's session column would write
            sLocal = 'linked';
            rows = struct();
            rows.entities = { ...
                ent('recording epoch', {'@row', 'local_identifier', 'session'}, {'epoch', 'hw_epoch', sLocal}), ...
                ent('organism', {'@row', 'local_identifier'}, {'worm', 'hw_worm'}), ...
                ent('Person', {'@row', 'local_identifier', 'name'}, {'person', 'hw_person', 'A. Person'})};
            rows.relations = { ...
                rel('isPartOf', {'@row', 'child', 'child_session', 'parent_id'}, ...
                    {'epoch_in_session', 'hw_epoch', sLocal, sid}), ...
                rel('participates in', {'@row', 'child', 'parent', 'parent_session'}, ...
                    {'worm_in_epoch', 'hw_worm', 'hw_epoch', sLocal})};
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'term', 'Variable', ...
                struct('node', 'NCIT:C43531', 'name', 'Developmental Stage'));
            rows.statements = struct('spec', obs, 'rows', mainSheet( ...
                {'@row', 'entity', 'term.node', 'term.name', 'frame', 'frame_session', ...
                 'time_reference.origin_relation.node', 'time_reference.origin_relation.name'}, ...
                {'observation', 'hw_worm', 'WBls:0000038', 'L4 larva Ce', 'hw_epoch', sLocal, ...
                 'RO:0002092', 'happens during'}), 'sheets', []);
            ds = ndi.dataset.dir(testCase.DatasetPath);
            r = ndi.v2.batch(ds, rows, 'By', 'TestHomeDatabaseWrites');
            refusals = arrayfun(@(x) sprintf('%s:%d %s %s', x.part, x.row, x.code, x.sentence), ...
                r.refusals, 'UniformOutput', false);
            testCase.assertEmpty(r.refusals, strjoin(refusals, newline));
            testCase.assertTrue(r.committed);
            a = struct();
            for k = 1:numel(r.per_row)
                a.(r.per_row(k).label) = r.per_row(k).id;
            end
            inFolder = {a.epoch, a.worm, a.epoch_in_session, a.worm_in_epoch, a.observation};
            folder = ndi.session.dir(testCase.Folder);
            for k = 1:numel(inFolder)
                testCase.verifyNotEmpty(folder.database_read_id(inFolder{k}, 'AnySession', true), ...
                    sprintf('%s is written to the linked session''s folder', inFolder{k}));
            end
            [inDataset, w] = testCase.datasetDatabaseHolds([inFolder, {a.person}]);
            w.db.close();
            testCase.verifyEqual(inDataset, [false(1, numel(inFolder)), true], ...
                'only the person nothing links to is written to the dataset''s database');
            testCase.verifyEqual(sort({r.parts.sessionId}), sort({'', sid}), ...
                'one commit per database written');
            % the linked view holds them, as the dataset filtered to the session does
            S = ndi.dataset.dir(testCase.DatasetPath).open_session(sid);
            viaSession = idsOf(S.database_search(allQuery()));
            testCase.verifyEmpty(setdiff(inFolder, viaSession));
            % a re-run finds the folder's documents: nothing new is written
            again = ndi.v2.batch(ndi.dataset.dir(testCase.DatasetPath), rows, 'By', 'TestHomeDatabaseWrites');
            testCase.assertEmpty(again.refusals);
            for k = 1:numel(again.per_row)
                testCase.verifyEqual(again.per_row(k).id, a.(again.per_row(k).label), ...
                    sprintf('row %s is found again, not written twice', again.per_row(k).label));
            end
        end

        function testADatasetReleaseWaitsForAStagedBindingInALinkedFolder(testCase)
            % [adding a value to a fixed list is a widening] (Jess Haley,
            % 2026-12-21: "a release waits for it like any staged term"):
            % ndi.dataset/database_release checks every database the
            % dataset releases. The only user of an open staged binding is
            % in the linked session's folder (the session's own entity),
            % and the dataset's own database holds none.
            ds = ndi.dataset.dir(testCase.DatasetPath);
            stores = ds.v2WriterStores();
            testCase.assertEqual(numel(stores), 2, 'the dataset''s database and the linked folder');
            folderDb = stores(2).db;
            testCase.assumeTrue(ismember('stagedBindingsInUse', methods(folderDb)), ...
                'the database records no staged-binding users (DID-matlab before staged-bindings-hold-a-release)');
            sid = testCase.SessionId;
            testCase.assertTrue(folderDb.has(sid), 'the session''s entity is in its folder');
            b = struct('variable', struct('node', '', 'name', ''), 'field', 'relation', ...
                'kind', 'widening', 'values', {{struct('node', 'BFO:0000050', 'name', 'part of')}}, ...
                'documents', {{sid}});
            c = folderDb.commitBatch({}, [], [], 'StagedBindings', b);
            testCase.assertTrue(c.committed);
            testCase.verifyEmpty(stores(1).db.stagedBindingsInUse().bindings, ...
                'the dataset''s own database holds no user');
            testCase.verifyNumElements(folderDb.stagedBindingsInUse().bindings, 1);
            try
                ds.database_release('v1');
                testCase.verifyFail('the release is refused');
            catch err
                testCase.verifyEqual(err.identifier, 'ndi:dataset:stagedBindings');
                testCase.verifyTrue(contains(err.message, sid), 'it names the linked folder');
                testCase.verifyTrue(contains(err.message, 'field:relation'), err.message);
            end
            testCase.verifyEmpty(stores(1).db.releases(), 'nothing is recorded in the dataset''s database');
            testCase.verifyEmpty(folderDb.releases(), 'nor in the folder');
            % resolved: the release is made in both databases
            c = folderDb.commitBatch({}, [], [], 'ResolvedBindings', struct('field', 'relation'));
            testCase.assertTrue(c.committed);
            rep = ds.database_release('v1', 'Note', 'first');
            testCase.verifyEqual(rep.databases, 2, 'denominator first');
            testCase.verifyEqual({rep.releases.sessionId}, {'', sid});
            testCase.verifyEqual({folderDb.releases().name}, {'v1'});
            testCase.verifyEqual({stores(1).db.releases().name}, {'v1'});
            testCase.verifyError(@() ds.database_release('v1'), 'ndi:dataset:releaseExists');
        end
    end

    methods (Test)
        % ndi.dataset/moveLinkedSessionDocuments (VH-Lab/NDI-matlab#1487):
        % the documents of a linked session written to the dataset's
        % database before [a linked session's documents are written to its
        % folder] are moved to the folder, deliberately, by the same home rule

        function testTheMoveTakesALinkedSessionsDocumentToItsFolder(testCase)
            d = testCase.writeIntoDatasetDatabase();
            [~, w] = testCase.datasetDatabaseHolds({d.id()});
            before = numel(w.db.allIds());
            w.db.close();
            ds = ndi.dataset.dir(testCase.DatasetPath);
            r = ds.moveLinkedSessionDocuments('areYouSure', true, 'askUserToConfirm', false);
            testCase.verifyEqual(r.inspected, before, 'the denominator: every document of the dataset''s database');
            testCase.verifyEqual(r.sessions, 1);
            testCase.verifyEqual({r.moved.id}, {d.id()}, 'the session''s document is moved, nothing else');
            testCase.verifyEqual(r.moved(1).session_id, testCase.SessionId);
            testCase.verifyEqual(numel(r.moved) + numel(r.left), r.inspected, 'every document is accounted for');
            left = r.left(strcmp({r.left.id}, testCase.DatasetId));
            testCase.verifyEqual({left.reason}, {'dataset level'}, 'the dataset entity stays');
            testCase.verifyTrue(any(strcmp({r.left.reason}, 'session link')), 'the link stays');
            folder = ndi.session.dir(testCase.Folder);
            testCase.verifyNotEmpty(folder.database_read_id(d.id(), 'AnySession', true), 'now in the folder');
            [inDataset, w] = testCase.datasetDatabaseHolds({d.id()});
            w.db.close();
            testCase.verifyFalse(inDataset, 'and no longer in the dataset''s database');
            S = ndi.dataset.dir(testCase.DatasetPath).open_session(testCase.SessionId);
            testCase.verifyNumElements(S.database_search(ndi.v2.idQuery('exact_string', d.id(), '')), 1, ...
                'the linked view shows it once');
        end

        function testAMoveRunAgainMovesNothing(testCase)
            testCase.writeIntoDatasetDatabase();
            ds = ndi.dataset.dir(testCase.DatasetPath);
            r1 = ds.moveLinkedSessionDocuments('areYouSure', true, 'askUserToConfirm', false);
            testCase.assertNumElements(r1.moved, 1);
            r2 = ndi.dataset.dir(testCase.DatasetPath).moveLinkedSessionDocuments( ...
                'areYouSure', true, 'askUserToConfirm', false);
            testCase.verifyEqual(r2.inspected, r1.inspected - 1, 'the moved document is no longer read here');
            testCase.verifyEmpty(r2.moved, 'a re-run moves nothing');
        end

        function testAPreviewWritesNothing(testCase)
            d = testCase.writeIntoDatasetDatabase();
            r = ndi.dataset.dir(testCase.DatasetPath).moveLinkedSessionDocuments('Preview', true);
            testCase.verifyTrue(r.preview);
            testCase.verifyEqual({r.moved.id}, {d.id()}, 'it lists what would move');
            [inDataset, w] = testCase.datasetDatabaseHolds({d.id()});
            w.db.close();
            testCase.verifyTrue(inDataset, 'and moves nothing');
            testCase.verifyEmpty(ndi.session.dir(testCase.Folder).database_read_id(d.id(), 'AnySession', true));
        end

        function testAParticipationPlacedInNoSessionIsMovedAndShowsOnce(testCase)
            % the case of #1487's comment: a participation in the dataset's
            % database whose ends, the worm and the session entity, are both
            % in the folder is placed in no session by the dataset's index
            % (a relation goes to the sessions of its ends), so the linked
            % view does not show it; moved, it shows once
            testCase.assumeTrue(ndi.v2.sessionIsStated(), ...
                'the schema does not state session membership');
            [wormDocs, wormId] = testCase.newWorm('worm@moved');
            relId = char(ndi.ido.unique_id());
            rel = did2.build.directedRelation(wormId, testCase.SessionId, ...
                did2.build.term('RO:0000056', 'participates in'), ...
                'Id', relId, 'SessionId', testCase.SessionId);
            testCase.writeDocIntoDatasetDatabase(ndi.document(rel));
            S = testCase.Dataset.open_session(testCase.SessionId);
            S.database_add(wormDocs);
            q = ndi.query('', 'depends_on', 'child_id', wormId);
            S = ndi.dataset.dir(testCase.DatasetPath).open_session(testCase.SessionId);
            testCase.assertEmpty(S.database_search(q), ...
                'the premise: the linked view does not show it (CI run 52050543878)');
            r = ndi.dataset.dir(testCase.DatasetPath).moveLinkedSessionDocuments( ...
                'areYouSure', true, 'askUserToConfirm', false);
            testCase.verifyTrue(any(strcmp({r.moved.id}, relId)), 'the participation is moved');
            S = ndi.dataset.dir(testCase.DatasetPath).open_session(testCase.SessionId);
            seen = S.database_search(q);
            testCase.verifyNumElements(seen, 1, 'the linked view shows it once');
            testCase.verifyEqual(char(seen{1}.id()), relId);
            [inDataset, w] = testCase.datasetDatabaseHolds({relId});
            w.db.close();
            testCase.verifyFalse(inDataset);
        end

        function testBinaryFilesMoveWithTheirDocuments(testCase)
            testCase.assumeTrue(ndi.v2.sessionIsStated(), ...
                'the schema does not state session membership');
            [obsId, bodyId, bytes] = testCase.bodyInDatasetDatabase();
            r = ndi.dataset.dir(testCase.DatasetPath).moveLinkedSessionDocuments( ...
                'areYouSure', true, 'askUserToConfirm', false);
            testCase.verifyEmpty(setdiff({obsId, bodyId}, {r.moved.id}), ...
                'the observation and its body are moved');
            testCase.verifyEqual(r.files, 1, 'with the one file the body ingested');
            folder = ndi.session.dir(testCase.Folder);
            [tf, where] = folder.database_existbinarydoc(bodyId, 'body_data_0');
            testCase.verifyTrue(tf, 'the folder''s store holds the file');
            testCase.verifyTrue(startsWith(canonicalPath(where), canonicalPath(testCase.Folder)), ...
                'in the folder, not the dataset');
            fid = fopen(where, 'r');
            got = fread(fid, Inf, 'uint8=>uint8');
            fclose(fid);
            testCase.verifyEqual(got, bytes, 'the bytes are the same');
        end

        function testARefusedMoveLeavesTheDocumentWhereItWas(testCase)
            % the body's ingested file is missing from the dataset's store:
            % its copy would lose it, so the add is refused and the body
            % stays in the dataset's database, reported
            testCase.assumeTrue(ndi.v2.sessionIsStated(), ...
                'the schema does not state session membership');
            [~, bodyId] = testCase.bodyInDatasetDatabase();
            files = ndi.setup.V2.datasetDatabaseFiles(testCase.DatasetPath);
            db = did2.database.sqlitedb(files{1});
            b = db.get(bodyId).toStruct();
            delete(fullfile(db.fileDir, char(b.files.file_info(1).locations(1).uid)));
            db.close();
            r = ndi.dataset.dir(testCase.DatasetPath).moveLinkedSessionDocuments( ...
                'areYouSure', true, 'askUserToConfirm', false);
            left = r.left(strcmp({r.left.id}, bodyId));
            testCase.verifyEqual({left.reason}, {'refused'}, 'the refused add is reported');
            testCase.verifyNotEmpty(left(1).message);
            testCase.verifyFalse(any(strcmp({r.moved.id}, bodyId)));
            [inDataset, w] = testCase.datasetDatabaseHolds({bodyId});
            w.db.close();
            testCase.verifyTrue(inDataset, 'it is where it was');
            testCase.verifyEmpty(ndi.session.dir(testCase.Folder).database_read_id(bodyId, 'AnySession', true));
        end
    end

    methods
        function [docs, wormId] = newWorm(testCase, local)
            % a new organism of the linked session, as ndi.document objects
            wormId = char(ndi.ido.unique_id());
            docs = ndi.setup.V2.entityDocuments('subject', struct('local_identifier', local, ...
                'type', did2.build.term('', 'organism')), struct(), ...
                'SessionId', testCase.SessionId, 'Id', wormId);
            docs = reshape(cellfun(@(x) ndi.document(x), docs, 'UniformOutput', false), 1, []);
        end

        function [tf, w] = datasetDatabaseHolds(testCase, ids)
            % which of IDS the dataset's database holds (W, its connection, is left open)
            files = ndi.setup.V2.datasetDatabaseFiles(testCase.DatasetPath);
            w = ndi.database.implementations.database.did2sqlite( ...
                fullfile(testCase.DatasetPath, '.ndi'), 'home writes', 'load', files{1});
            tf = cellfun(@(i) w.has(i), ids);
        end

        function [obsId, bodyId, bytes] = bodyInDatasetDatabase(testCase)
            % a worm in the linked session's folder, and in the dataset's
            % database its time, an observation of it with a data body whose one file
            % is ingested there (as the v2 writer wrote them before #1486)
            [wormDocs, wormId] = testCase.newWorm('worm@body');
            S = testCase.Dataset.open_session(testCase.SessionId);
            S.database_add(wormDocs);
            obsId = char(ndi.ido.unique_id());
            bodyId = char(ndi.ido.unique_id());
            % an interaction has a time (did2.build rule interaction_has_time):
            % seconds 0 to 2 within the session, framed by it, as
            % TestGenericDatasetEndToEnd builds it
            ref = did2.build.timeReference('Frame', testCase.SessionId, 'StartSeconds', 0, ...
                'EndSeconds', 2, 'OriginRelation', did2.convert.originRelation('within'), ...
                'SessionId', testCase.SessionId);
            obs = did2.build.statement('observation', wormId, did2.build.term('PATO:0000008', 'speed'), [], ...
                'DataBody', true, 'ValueKind', 'velocity', ...
                'TimeReferenceIds', {did2.document.idOf(ref)}, 'Id', obsId, 'SessionId', testCase.SessionId);
            body = did2.build.opaqueBody(obsId, did2.build.term('EDAM:format_2333', 'Binary format'), ...
                'Fields', struct(ndi.v2.fieldName('filename'), 'speed.bin'), ...
                'Id', bodyId, 'SessionId', testCase.SessionId);
            f = [tempname '.bin'];
            bytes = uint8(1:64)';
            fid = fopen(f, 'w');
            fwrite(fid, bytes, 'uint8');
            fclose(fid);
            testCase.addTeardown(@() deleteIfThere(f));
            body = ndi.setup.V2.attachFile(body, 'body_data_0', f);
            files = ndi.setup.V2.datasetDatabaseFiles(testCase.DatasetPath);
            db = did2.database.sqlitedb(files{1});
            db.add({did2.document(ref), did2.document(obs), did2.document(body)}, 'Validate', false);
            testCase.assertTrue(db.has(obsId) && db.has(bodyId) && db.has(did2.document.idOf(ref)));
            db.close();
            testCase.Dataset = ndi.dataset.dir(testCase.DatasetPath);
        end

        function writeDocIntoDatasetDatabase(testCase, d)
            % D written straight into the dataset's database
            files = ndi.setup.V2.datasetDatabaseFiles(testCase.DatasetPath);
            w = ndi.database.implementations.database.did2sqlite( ...
                fullfile(testCase.DatasetPath, '.ndi'), 'home writes', 'load', files{1});
            w.add(d);
            testCase.assertTrue(w.has(d.id()));
            w.db.close();
            testCase.Dataset = ndi.dataset.dir(testCase.DatasetPath);
        end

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

function q = allQuery()
% every document, of either layout (as TestDatasetUnitFilters reads it)
q = ndi.query('', 'isa', 'base', '') | ndi.query('', 'isa', 'document', '');
end

function s = mainSheet(cols, cells)
s = struct('name', 'main', 'columns', {cols}, 'cells', {cells});
end

function ids = idsOf(docs)
ids = cellfun(@(d) char(d.id()), docs, 'UniformOutput', false);
end

function out = ifelse(tf, a, b)
if tf
    out = a;
else
    out = b;
end
end

function p = canonicalPath(p)
% the absolute path with links resolved, so two spellings compare equal
p = char(java.io.File(char(p)).getCanonicalPath());
end

function deleteIfThere(f)
if isfile(f)
    delete(f);
end
end
