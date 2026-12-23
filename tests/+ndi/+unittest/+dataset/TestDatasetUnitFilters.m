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
%   checked against it and against ndi.session/database_search.
%
%   UNVERIFIED: written without MATLAB; CI is the first place these run.
%   Filtered when did2.build, the unit cache or a v2 schema is missing.

    properties
        Root
        Path
        Dataset
        Db          % the dataset's did2.database.sqlitedb, read for what the cache says
        SessionId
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
            testCase.assumeNotEmpty(none, 'every document of the fixture is in its session');
            S = testCase.Dataset.open_session(testCase.SessionId);
            testCase.verifyEmpty(intersect(none, idsOf(S.database_search(allQuery()))), ...
                'the session view holds only what is in the session');
            testCase.verifyEmpty(setdiff(none, idsOf(S.database_search_with_dataset(allQuery()))), ...
                'a session reaches the dataset-level documents through its dataset');
            testCase.verifyEmpty(setdiff(none, idsOf(testCase.Dataset.database_search(allQuery()))));
        end

        function testAnEpochFilterIsWhatIsPlacedInIt(testCase)
            epochs = testCase.entitiesOfType('EMPTY:0000383');
            testCase.assumeNotEmpty(epochs, 'the fixture has no recording epoch');
            E = epochs{1};
            inE = idsOf(testCase.Dataset.database_search(allQuery(), 'Epoch', E));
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
            studies = testCase.entitiesOfType('NCIT:C63536');
            testCase.assumeNotEmpty(studies, 'the fixture has no study');
            inS = idsOf(testCase.Dataset.database_search(allQuery(), 'Session', testCase.SessionId));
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
