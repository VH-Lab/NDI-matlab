classdef TestDatasetUnitFilters < matlab.unittest.TestCase
%TESTDATASETUNITFILTERS ndi.dataset/database_search over the whole dataset, with study, session and epoch filters.
%
%   did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-22: [NDI reads by dataset, with units as filters] ("NDI searches
%   the dataset, with study, session and epoch as filters served by a
%   membership cache, so no document is invisible to a read ...
%   `ndi.session.database_search` keeps its signature as the
%   session-filtered view, and dataset-wide search and study and epoch
%   filters are added"); [time places statements, participation places
%   entities] (membership passes upward only; the upward closure is
%   computed, not stored); [the four experimental units]. The cache is
%   DID-matlab's (VH-Lab/DID-matlab#727, #731).
%
%   The dataset is TestHaleyRecordings' synthetic concentration_0001,
%   imported with its study, session, subjects, epochs and recordings, every
%   session ingested. What the cache says is read from the dataset's own
%   did2.database.sqlitedb (unitMembers), and the filtered searches are
%   checked against it and against ndi.session/database_search. So that no
%   case depends on what the Haley import happens to write, the fixture adds,
%   through the v2 writer (ndi.v2.batch, one commit): a study the session is
%   part of, a recording epoch part of the session, a worm that participates
%   in the epoch, an observation of the worm framed by the epoch, and a
%   person nothing links to (addUnits); the epoch and study filters are
%   checked to return exactly what that places.
%
%   UNVERIFIED: written without MATLAB; CI is the first place these run.
%   Filtered when did2.build, the unit cache or a v2 schema is missing.

    properties
        Root
        Path
        Dataset
        Db          % the dataset's did2.database.sqlitedb, read for what the cache says
        SessionId
        Added       % the documents the fixture adds through the v2 writer, by role (addUnits)
    end

    methods (TestClassSetup)
        function fixture(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(any(strcmp(methods('did2.database.sqlitedb'), 'unitMembers')), ...
                'did2.database.sqlitedb has no unit cache (VH-Lab/DID-matlab#727)');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            testCase.Root = tempname;
            testCase.addTeardown(@() rmdir(testCase.Root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(testCase.Root);
            r = ndi.setup.conv.haley.import_V2(testCase.Root, ...
                'Stages', ["sessions", "subjects", "acquisition", "relations", "metadata", ...
                "assertions", "manipulations", "observations", "calculations", "dataset"], ...
                'Sessions', "concentration_0001", ...
                'OutputRoot', fullfile(testCase.Root, 'haley_V2'), 'Write', true, ...
                'Overwrite', true, 'ReadVideos', false, 'SessionFolders', false);
            testCase.Path = r.dataset.path;
            testCase.Dataset = ndi.dataset.dir(testCase.Path);
            [~, ids] = testCase.Dataset.session_list();
            testCase.assertNumElements(ids, 1);
            testCase.SessionId = ids{1};
            testCase.Added = testCase.addUnits();
            testCase.Db = did2.database.sqlitedb(fullfile(testCase.Path, '.ndi', ...
                ndi.database.implementations.database.did2sqlite.DEFAULTFILENAME()));
            testCase.addTeardown(@() testCase.Db.close());
        end
    end

    methods (Test)
        function testNoFilterIsTheWholeDataset(testCase)
            every = idsOf(testCase.Dataset.database_search(allQuery()));
            testCase.verifyNotEmpty(every);
            testCase.verifyEqual(sort(every), sort(testCase.visible(testCase.Db.allIds())), ...
                'a dataset-wide read reaches every document, dataset-level ones included');
        end

        function testASessionFilterIsTheSessionsOwnSearch(testCase)
            S = testCase.Dataset.open_session(testCase.SessionId);
            viaSession = idsOf(S.database_search(allQuery()));
            viaDataset = idsOf(testCase.Dataset.database_search(allQuery(), 'Session', testCase.SessionId));
            testCase.verifyNotEmpty(viaSession);
            testCase.verifyEqual(sort(viaDataset), sort(viaSession), ...
                'ndi.session/database_search is the dataset filtered to that session');
            testCase.verifyEqual(sort(viaDataset), ...
                sort(testCase.visible(testCase.Db.sessionMembers(testCase.SessionId))));
        end

        function testADatasetLevelDocumentIsReachedThroughTheDataset(testCase)
            % a document in no session (here, whatever the cache places in
            % none) is not in the session view, and is reached from the
            % session through its dataset
            ids = testCase.visible(testCase.Db.allIds());
            none = ids(cellfun(@(i) isempty(testCase.Db.sessionsOf(i)), ids));
            testCase.verifyTrue(any(strcmp(none, testCase.Added.person)), ...
                'the person the fixture adds is in no session');
            S = testCase.Dataset.open_session(testCase.SessionId);
            testCase.verifyEmpty(intersect(none, idsOf(S.database_search(allQuery()))), ...
                'the session view holds only what is in the session');
            testCase.verifyEmpty(setdiff(none, idsOf(S.database_search_with_dataset(allQuery()))), ...
                'a session reaches the dataset-level documents through its dataset');
            testCase.verifyEmpty(setdiff(none, idsOf(testCase.Dataset.database_search(allQuery()))));
        end

        function testAnEpochFilterIsWhatIsPlacedInIt(testCase)
            a = testCase.Added;
            E = a.epoch;
            inE = idsOf(testCase.Dataset.database_search(allQuery(), 'Epoch', E));
            testCase.verifyEqual(sort(inE), sort({a.epoch, a.worm, a.observation, ...
                a.worm_in_epoch, a.epoch_in_session}), ...
                ['exactly what is placed in the epoch: itself, the worm that participates in it, ' ...
                 'the observation framed by it, and the two relations it is an end of']);
            testCase.verifyEqual(sort(inE), sort(testCase.visible(testCase.Db.unitMembers(E))));
            testCase.verifyTrue(any(strcmp(inE, E)), 'an epoch is in itself');
            inS = idsOf(testCase.Dataset.database_search(allQuery(), 'Session', testCase.SessionId));
            testCase.verifyEmpty(setdiff(inE, inS), ...
                'membership passes upward: everything in the epoch is in its session');
            testCase.verifyLessThan(numel(inE), numel(inS), ...
                'and not downward: the session holds more than one of its epochs');
            both = idsOf(testCase.Dataset.database_search(allQuery(), ...
                'Session', testCase.SessionId, 'Epoch', E));
            testCase.verifyEqual(sort(both), sort(inE), 'filters combine with AND');
        end

        function testAStudyFilterHoldsItsSessions(testCase)
            a = testCase.Added;
            studies = testCase.entitiesOfType('NCIT:C63536');
            testCase.assertTrue(any(strcmp(studies, a.study)), 'the study the fixture adds');
            inS = idsOf(testCase.Dataset.database_search(allQuery(), 'Session', testCase.SessionId));
            inT = idsOf(testCase.Dataset.database_search(allQuery(), 'Study', a.study));
            testCase.verifyEqual(sort(inT), sort(unique([inS, {a.study, a.session_in_study}])), ...
                ['exactly the study, its isPartOf from the session, and everything in the session ' ...
                 '(the epoch''s documents among them): membership passes upward']);
            testCase.verifyTrue(all(ismember({a.epoch, a.worm, a.observation}, inT)));
            testCase.verifyFalse(ismember(a.person, inT), 'a person nothing links to is in no study');
            holds = false(1, numel(studies));
            for k = 1:numel(studies)
                inT = idsOf(testCase.Dataset.database_search(allQuery(), 'Study', studies{k}));
                testCase.verifyEqual(sort(inT), sort(testCase.visible(testCase.Db.unitMembers(studies{k}))));
                holds(k) = isempty(setdiff(inS, inT));
            end
            testCase.verifyTrue(any(holds), ...
                'the session is part of a study, so the study holds everything in the session');
        end

        function testAFilterNarrowsAQuery(testCase)
            q = ndi.query('', 'isa', 'entity', '');
            ents = idsOf(testCase.Dataset.database_search(q, 'Session', testCase.SessionId));
            every = idsOf(testCase.Dataset.database_search(allQuery(), 'Session', testCase.SessionId));
            testCase.verifyNotEmpty(ents);
            testCase.verifyEmpty(setdiff(ents, every));
            testCase.verifyLessThan(numel(ents), numel(every));
        end

        function testAnUnknownUnitFindsNothing(testCase)
            testCase.verifyEmpty(testCase.Dataset.database_search(allQuery(), ...
                'Epoch', 'aaaaaaaaaaaaaaaa_0000000000000000'));
            testCase.verifyEmpty(testCase.Dataset.database_search(allQuery(), ...
                'Study', 'aaaaaaaaaaaaaaaa_0000000000000000'));
        end

        function testAFilterTakesIdsOnly(testCase)
            testCase.verifyError(@() testCase.Dataset.database_search(allQuery(), 'Session', 7), ...
                'NDI:dataset:badFilter');
        end
    end

    methods
        function a = addUnits(testCase)
            % a study, an epoch of the session, a worm in the epoch, an
            % observation framed by it and a lone person, in one v2 write
            sid = testCase.SessionId;
            ent = @(type, cols, cells) struct('spec', ndi.v2.writer.kindSpec('entity', type), ...
                'rows', mainSheet(cols, cells), 'sheets', []);
            rel = @(name, cols, cells) struct('spec', ndi.v2.writer.kindSpec('relation', name), ...
                'rows', mainSheet(cols, cells), 'sheets', []);
            % a recording epoch is keyed by its session ([recording epochs are
            % keyed by session], Jess Haley, 2026-12-27): its row and every
            % reference to it name the session by its local_identifier; the
            % isPartOf row states the relation its session column would write
            sDoc = testCase.Dataset.database_search(ndi.v2.idQuery('exact_string', sid, ''));
            testCase.assertNumElements(sDoc, 1, 'the session entity');
            sLocal = char(ndi.v2.props(sDoc{1}).local_identifier);
            rows = struct();
            rows.entities = { ...
                ent('Study', {'@row', 'local_identifier', 'name'}, {'study', 'uf_study', 'Unit filter study'}), ...
                ent('recording epoch', {'@row', 'local_identifier', 'session'}, {'epoch', 'uf_epoch', sLocal}), ...
                ent('organism', {'@row', 'local_identifier'}, {'worm', 'uf_worm'}), ...
                ent('Person', {'@row', 'local_identifier', 'name'}, {'person', 'uf_person', 'A. Person'})};
            rows.relations = { ...
                rel('isPartOf', {'@row', 'child', 'child_session', 'parent_id'}, ...
                    {'epoch_in_session', 'uf_epoch', sLocal, sid}), ...
                rel('isPartOf', {'@row', 'child_id', 'parent'}, {'session_in_study', sid, 'uf_study'}), ...
                rel('participates in', {'@row', 'child', 'parent', 'parent_session'}, ...
                    {'worm_in_epoch', 'uf_worm', 'uf_epoch', sLocal})};
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'term', 'Variable', ...
                struct('node', 'NCIT:C43531', 'name', 'Developmental Stage'));
            rows.statements = struct('spec', obs, 'rows', mainSheet( ...
                {'@row', 'entity', 'term.node', 'term.name', 'frame', 'frame_session', ...
                 'time_reference.origin_relation.node', 'time_reference.origin_relation.name'}, ...
                {'observation', 'uf_worm', 'WBls:0000038', 'L4 larva Ce', 'uf_epoch', sLocal, ...
                 'RO:0002092', 'happens during'}), 'sheets', []);
            r = ndi.v2.batch(testCase.Dataset, rows, 'By', 'TestDatasetUnitFilters');
            refusals = arrayfun(@(x) sprintf('%s:%d %s %s', x.part, x.row, x.code, x.sentence), ...
                r.refusals, 'UniformOutput', false);
            testCase.assertEmpty(r.refusals, strjoin(refusals, newline));
            testCase.assertTrue(r.committed);
            a = struct();
            for k = 1:numel(r.per_row)
                a.(r.per_row(k).label) = r.per_row(k).id;
            end
            testCase.assertEqual(sort(fieldnames(a)), sort({'study'; 'epoch'; 'worm'; 'person'; ...
                'epoch_in_session'; 'session_in_study'; 'worm_in_epoch'; 'observation'}));
        end

        function ids = entitiesOfType(testCase, node)
            docs = testCase.Db.search(did2.query('', 'isa', 'entity'));
            ids = {};
            for k = 1:numel(docs)
                s = docs{k}.toStruct();
                if isfield(s, 'entity_type') && isstruct(s.entity_type) ...
                        && strcmp(char(s.entity_type.node), node)
                    ids{end+1} = did2.document.idOf(s); %#ok<AGROW>
                end
            end
        end

        function ids = visible(testCase, ids)
            % the ids a search may return: the stored, not retracted documents
            keep = true(size(ids));
            for k = 1:numel(ids)
                d = testCase.Db.get(ids{k}).toStruct();
                keep(k) = ~(isfield(d, 'retracted') && ~isempty(d.retracted) && logical(d.retracted));
            end
            ids = reshape(ids(keep), 1, []);
        end
    end
end

function q = allQuery()
q = ndi.query('', 'isa', 'base', '') | ndi.query('', 'isa', 'document', '');
end

function ids = idsOf(docs)
ids = cellfun(@(d) char(d.id()), docs, 'UniformOutput', false);
ids = reshape(ids, 1, []);
end

function s = mainSheet(cols, cells)
s = struct('name', 'main', 'columns', {cols}, 'cells', {cells});
end
