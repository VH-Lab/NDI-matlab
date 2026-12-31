classdef TestHaleyWriterEquivalence < matlab.unittest.TestCase
%TESTHALEYWRITEREQUIVALENCE The Haley import on the v2 writer gives the documents the current path gives.
%
%   Part of VH-Lab/NDI-matlab#1463 (the Haley v2 import on the v2 writer,
%   with stable ids). For one fixture (a C. elegans day: an assay plate and
%   its patch, an acclimation plate and its patch, a cohort, a worm), the
%   CURRENT path builds its documents as import_V2 does (the session entity
%   as sessionRecord builds it, sessionDocuments' subjects, relationDocuments,
%   assertionDocuments, manipulationDocuments with import_V2's options, and
%   createSession's sessionParticipation), with random ids; the WRITER path turns the same tables into rows
%   (ndi.setup.conv.haley.writerRows) and commits them with ndi.v2.batch
%   (ndi.v2.writer.run), with ids from natural keys.
%
%   The two sets are compared document by document after mapping ids
%   through what identifies them: each document's class chain (sorted), its
%   fields (terms by node, as the writer compares them, writer spec 4.1;
%   empty fields and root bookkeeping dropped, and a field at its schema
%   blank dropped, below), and every edge by its target (an entity by type
%   and local_identifier, any other document by its own comparison form,
%   followed four edges deep; past that, a target in either set is its own
%   classes, fields and edge names, its edges not followed, since the two
%   paths mint different ids and an id could never match).
%   The denominator, each set's size, is stated first in the test's
%   diagnostic.
%
%   A top-level field holding its class's schema `blank_value` is dropped,
%   as an absent field is: the schema names that value the blank (e.g.
%   directed_relation.json `order`: "-1 (the blank) means unordered";
%   `distributive`: blank false), and the writer leaves a blank optional
%   field absent (did-schema docs/plans/did_v2_writer_spec.md 6.1: "An
%   optional field the row leaves blank is absent in the new version"),
%   where did2.build.directedRelation writes `order` -1 explicitly. Readers
%   read an absent `order` as -1 (ndi.openminds.exportDataset,
%   did2.convert.roundtrip.openminds relationOrder).
%
%   The stage 6 relations WITH a time, and their shared bare date-time
%   time_references (no frame: [a bare date-time has no frame and no origin
%   relation]), are compared too: since VH-Lab/NDI-matlab#1531 the writer
%   takes a frameless date-time row and finds it by its reading. So are the
%   stage 8 manipulations (temperatures, the transfer onto the acclimation
%   plate) and the developmental-stage observation at the pick, with their
%   times, which they share with stage 6 (Q1 of VH-Lab/NDI-matlab#1532,
%   Jess Haley, 2026-12-29: no frame is added), and the time "before" the
%   incubator's start that the acclimation plate's pour would name (framed
%   by the session, its origin the incubator's time: manipulationDocuments
%   beforeTime). The fixture has no stage 2 documents, so the pour is
%   skipped on both paths, for the same reason, and its time is still
%   built, on both.
%
%   Two differences are expected and are set aside BY NAME, counted:
%     - the writer writes `participates in` from every session-keyed entity
%       that is not a group (a plate) to its session (writer spec 5.3; [time
%       places statements, participation places entities], Jess Haley,
%       2026-12-22), where the current path writes it for organisms and
%       cultures only ([every subject states its session]);
%     - the current path writes one time_reference per builder call, so a
%       moment two builders read from one source cell (the pick: the
%       cohort's stay on its acclimation plate, the incubator's start and
%       the developmental stage) is several documents with one key; the
%       writer finds a time by its key (frame, origin, origin_relation and
%       reading; a frameless date-time by its reading, VH-Lab/NDI-matlab#1531),
%       so it writes one, and every record names it. The current path's
%       copies after the first are set aside; the records that name them
%       are compared, each edge by its target's form.
%   Anything else that differs fails the test, listed.
%
%   testDatasetLevelDocumentsAndStudiesMatchTheCurrentPath adds stage 2 and
%   stage 3's studies (writerRows 'Metadata', the import's own spec): the
%   current path builds them as import_V2 does (ndi.setup.V2.datasetMetadata,
%   'Studies' "exclude" and "only"; the session's included_in its study, as
%   its record states it; assertionDocuments given the strains' ids), and the
%   writer path writes writerRows' rows. Compared document by document as
%   above, with two more sets aside, by name and counted:
%     - the current-path documents writerRows lists as waiting (OUT.waiting:
%       a dataset-level instrument, its relations and assertions; the
%       chemicals and formulations and their relations; an assertion whose
%       value has several entries), found here by those rules and checked
%       against counts.waiting_metadata;
%     - the local_identifier the writer requires on every entity row ([every
%       entity row has a local identifier]) where the current path builds a
%       dataset-level entity, or a rig device, with none: the writer's
%       entity is compared without it (its counterpart found by type and
%       name, so the rig device camera1 is not taken for the instrument
%       whose local_identifier is camera1), and an edge to an entity with no
%       local_identifier names it by type and name.
%
%   STAGE 5 (the rig, the recording epochs, their times and the recordings;
%   ndi.setup.conv.haley.epochRows) is compared on the same day with two
%   recordings of its acclimation plate: a behaviour video on camera1 (a
%   placeholder file, 'ReadVideos' false) and a fluorescence image on the
%   microscope (a real 16-bit TIFF). The current path is sessionDocuments as
%   import_V2 runs it; the writer path is writerRows 'Epochs', then
%   nameEpochs and nameTimes. Each epoch's times are separate time_reference
%   rows framed by frame + frame_session, as the current path's times read
%   (whether an epoch row also writes the epoch's own "during the epoch"
%   time is an open question, not decided). One difference is expected
%   and is set aside BY NAME, counted:
%     - a rig device: the current path writes it with no local_identifier
%       (its `name` the system's), and the writer requires one on every
%       entity row ([every entity row has a local identifier]), which the
%       rows give as that name: the current path's device is compared with
%       local_identifier = its name.
%   A recording's body is compared whole: its descriptive fields (file name,
%   size, modification time, notes, and the MD5 with its algorithm, with
%   'Checksums' on) are the writer's '@<field>' columns
%   (ndi.v2.writer.bodyFieldNames), and the recording's data_type (its
%   pixel type) the file template's `data_type` column; the denominator
%   counts both, so the comparison of them is not vacuous.
%   The current path writes no rig-setup epoch group ([one epoch group per
%   rig setup] is not built in the current path, and when the group is
%   minted is a separate open question): the test counts the groups of
%   epochs it writes, and expects none.
%
%   Filtered when mksqlite, did2.build, the commit log or a v2 schema with
%   `entity` is missing.

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(ismember('commitBatch', methods('did2.database.sqlitedb')), ...
                'the database has no commitBatch (DID-matlab V2 after the writer)');
        end
    end

    methods (Test)
        function testWriterPathGivesTheCurrentPathsDocuments(testCase)
            [sessions, S, strains] = fixtureTables();
            R = noRecordings();
            current = currentPath(testCase, sessions, S, R, strains);
            [rows, out] = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', strains, ...
                'Recordings', R, 'Manipulations', stageEight());
            db = testCase.newDb('haley.sqlite');
            rows = ndi.setup.conv.haley.nameTimes(db, rows);
            r = ndi.v2.batch(db, rows, 'By', 'test');
            testCase.assertEmpty(r.refusals, refusalText(r));
            testCase.assertTrue(r.committed);
            ids = db.allIds();
            written = cellfun(@(i) stored(db.get(i)), ids, 'UniformOutput', false);
            written = reshape(written, 1, []);

            % set aside what is expected to differ, by name
            [written, placements] = withoutWriterPlacements(written, current);
            [a, sameTime] = comparable(current);
            b = comparable(written);
            [timedRelations, times] = timedCounts(current);
            [manipulations, observations] = statementCounts(current);
            denominator = sprintf(['DENOMINATOR: %d current-path document(s) compared (of them %d ' ...
                'relation(s) with a time, %d time_reference(s) named by those relations, %d ' ...
                'manipulation(s) and %d observation(s) of stage 8, and %d time_reference(s) in all; ' ...
                '%d more set aside: copies of a time with one key); %d writer document(s) ' ...
                'compared (%d more set aside: the writer''s participates in for %s)'], ...
                numel(a), timedRelations, times, manipulations, observations, timeForms(a), ...
                sameTime, numel(b), numel(placements), ...
                strjoin(cellfun(@(p) placementChild(p, written), placements, 'UniformOutput', false), ', '));
            testCase.log(1, denominator);
            testCase.assertGreaterThan(numel(a), 0, ['nothing was compared. ' denominator]);
            [onlyCurrent, onlyWriter] = multisetDiff(a, b);
            testCase.verifyEmpty(onlyCurrent, sprintf('%s\nIn the current path only:\n%s', ...
                denominator, strjoin(onlyCurrent, newline)));
            testCase.verifyEmpty(onlyWriter, sprintf('%s\nIn the writer path only:\n%s', ...
                denominator, strjoin(onlyWriter, newline)));
            testCase.verifyEqual(numel(a), numel(b), denominator);

            % the timed relations and stage 8 are rows now, none waits
            testCase.verifyEqual(timedRelations, out.counts.timed, ...
                'every timed relation of the current path is a writer row');
            testCase.verifyEqual(timeForms(a), out.counts.time_references, ...
                'every time of the current path (one per key) is a time_reference row');
            testCase.verifyEqual(manipulations, out.counts.manipulations, ...
                'every manipulation of the current path is a writer row');
            testCase.verifyEqual(observations, out.counts.observations, ...
                'every stage 8 observation of the current path is a writer row');
            testCase.verifyEmpty(out.waiting);
            testCase.verifyGreaterThan(out.counts.timed, 0, ...
                'the fixture has a timed relation (the cohort on its acclimation plate)');
            testCase.verifyGreaterThan(out.counts.manipulations, 0, ...
                'the fixture has manipulations (the temperatures, the transfer at the pick)');
            testCase.verifyGreaterThan(out.counts.observations, 0, ...
                'the fixture has the developmental stage at the pick');
        end

        function testDatasetLevelDocumentsAndStudiesMatchTheCurrentPath(testCase)
            % stage 2 (the dataset-level documents) and stage 3's studies and
            % their included_in relations, from the import's own spec, with
            % stage 6 and stage 8 as in the test above. Stage 8 gets no
            % stage 2 ids on either path ('Ids' empty, stageEight): the
            % formulations its doses name wait (writerRows OUT.waiting), so
            % the doses are skipped on both paths, for the same reason
            [sessions, S] = fixtureTables();
            spec = haleySpec();
            R = noRecordings();
            [current, metaIds] = currentPath(testCase, sessions, S, R, spec.strains, spec);
            [rows, out] = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', spec.strains, ...
                'Recordings', R, 'Manipulations', stageEight(), 'Metadata', spec);
            db = testCase.newDb('haley.sqlite');
            rows = ndi.setup.conv.haley.nameTimes(db, rows);
            r = ndi.v2.batch(db, rows, 'By', 'test');
            testCase.assertEmpty(r.refusals, refusalText(r));
            testCase.assertTrue(r.committed);
            ids = db.allIds();
            written = cellfun(@(i) stored(db.get(i)), ids, 'UniformOutput', false);
            written = reshape(written, 1, []);

            % set aside what is expected to differ, by name
            [current, waiting] = withoutWaiting(current, metaIds);
            [written, placements] = withoutWriterPlacements(written, current);
            [written, keyed] = withoutWriterKeys(written, current);
            [a, sameTime] = comparable(current);
            b = comparable(written);
            denominator = sprintf(['DENOMINATOR: %d current-path document(s) compared (%d more set ' ...
                'aside: not writer rows yet, writerRows OUT.waiting; %d more: copies of a time with ' ...
                'one key); %d writer document(s) compared ' ...
                '(%d more set aside: the writer''s participates in for %s); of the compared writer ' ...
                'entities, %d compared without the local_identifier the writer requires and the ' ...
                'current path does not give: %s'], numel(a), numel(waiting), sameTime, numel(b), ...
                numel(placements), strjoin(cellfun(@(p) placementChild(p, written), placements, ...
                'UniformOutput', false), ', '), numel(keyed), strjoin(keyed, ', '));
            testCase.log(1, denominator);
            testCase.assertGreaterThan(numel(a), 0, ['nothing was compared. ' denominator]);
            [onlyCurrent, onlyWriter] = multisetDiff(a, b);
            testCase.verifyEmpty(onlyCurrent, sprintf('%s\nIn the current path only:\n%s', ...
                denominator, strjoin(onlyCurrent, newline)));
            testCase.verifyEmpty(onlyWriter, sprintf('%s\nIn the writer path only:\n%s', ...
                denominator, strjoin(onlyWriter, newline)));
            testCase.verifyEqual(numel(a), numel(b), denominator);

            % what was set aside is what writerRows says waits, one for one
            testCase.verifyEqual(numel(waiting), out.counts.waiting_metadata, ...
                ['the current-path documents set aside are the ones writerRows lists as ' ...
                 'waiting. ' denominator]);
            testCase.verifyTrue(all(startsWith(out.waiting, {'stage 2: ', 'stage 3: '})), ...
                strjoin(out.waiting, newline));
            % stage 2, stage 3's studies and the real strain ids were built
            testCase.verifyGreaterThan(out.counts.metadata_entities, 0);
            testCase.verifyGreaterThan(out.counts.metadata_relations, 0);
            testCase.verifyGreaterThan(out.counts.metadata_statements, 0);
            testCase.verifyEqual(out.counts.studies, numel(asCell(spec.studies)), 'every study is a row');
            testCase.verifyEqual(out.counts.study_included_in, numel(asCell(spec.studies)), ...
                'every study is included_in the dataset or its parent study');
            testCase.verifyEqual(out.counts.session_included_in, height(sessions), ...
                'each session is included_in its study');
            % every seeded patch (two: the assay plate's and the acclimation
            % plate's) and every cohort is an instance of its strain, a row
            % of this call; counted from the fixture
            seeded = strcmp(S.kind, 'patch') & ~cellfun(@isempty, S.bacteria);
            testCase.verifyEqual(out.counts.instance_of, nnz(seeded) + nnz(strcmp(S.kind, 'cohort')), ...
                'each seeded patch and each cohort is an instance of its strain, written here');
        end

        function testStageSixAndEightRowsAreStableAcrossReRuns(testCase)
            % [documents are versioned] (vii), "importers mint stable ids":
            % the same tables written again find every key; the same tables in
            % another database mint the same ids
            [sessions, S, strains] = fixtureTables();
            rows = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', strains, ...
                'Recordings', noRecordings(), 'Manipulations', stageEight());
            db = testCase.newDb('haley.sqlite');
            rows = ndi.setup.conv.haley.nameTimes(db, rows);
            r1 = ndi.v2.batch(db, rows, 'By', 'test');
            testCase.assertEmpty(r1.refusals, refusalText(r1));
            testCase.assertTrue(r1.committed);
            n = db.count();
            r2 = ndi.v2.batch(db, rows, 'By', 'test');
            testCase.verifyEmpty(r2.refusals);
            testCase.verifyEqual(r2.outcomes.unchanged, numel(r2.per_row), 'a re-run writes nothing');
            testCase.verifyEqual(db.count(), n, 'no duplicates');
            testCase.verifyEqual({r2.per_row.id}, {r1.per_row.id}, 'the same ids');
            db3 = testCase.newDb('haley.sqlite');
            r3 = ndi.v2.batch(db3, ndi.setup.conv.haley.nameTimes(db3, rows), 'By', 'test');
            testCase.assertTrue(r3.committed);
            testCase.verifyEqual({r3.per_row.id}, {r1.per_row.id}, 'another database, the same ids');
        end

        function testStageSixRowsTranscribeRelationDocuments(testCase)
            [sessions, S, strains] = fixtureTables();
            [rows, out] = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', strains, ...
                'Recordings', noRecordings());
            testCase.verifyEqual(out.counts.member_of, 1, 'the worm in its cohort');
            testCase.verifyEqual(out.counts.contained_in, 4, ...
                ['two patches in their plates; the cohort on its assay plate (no transfer time) ' ...
                 'and on its acclimation plate (from the pick)']);
            testCase.verifyEqual(out.counts.timed, 1, ...
                'the cohort on its acclimation plate: the pick has a time');
            testCase.verifyEqual(out.counts.time_references, 1, 'the pick''s time');
            testCase.verifyEmpty(out.waiting);
            tr = rows.time_references{1};
            testCase.verifyEqual(column(tr, 'value.start.datetime'), {'2023-05-02T09:30'}, ...
                'the pick as the source wrote it, to the minute');
            testCase.verifyFalse(any(strcmp(tr.rows.columns, 'frame')), 'no frame is added');
            timed = partWith(rows.relations, 'RO:0001025', true);
            testCase.verifyEqual(column(timed, 'child'), {'concentration_assayPlate0011_worms'});
            testCase.verifyEqual(column(timed, 'parent'), {'concentration_acclimationPlate0011'});
            testCase.verifyEqual(column(timed, 'time_reference_id'), ...
                {['@time:' tr.rows.cells{1, 1}]}, 'names its time row until nameTimes gives the id');
            mo = partWith(rows.relations, 'RO:0002350', false);
            testCase.verifyEqual(column(mo, 'child'), {'concentration_worm0451'});
            testCase.verifyEqual(column(mo, 'child_session'), {''}, 'a worm is keyed by the dataset');
            testCase.verifyEqual(column(mo, 'parent_session'), {'concentration_0001'});
            li = partWith(rows.relations, 'RO:0001025', false);
            cohort = strcmp(column(li, 'child'), 'concentration_assayPlate0011_worms');
            testCase.verifyEqual(sum(cohort), 1);
            d = column(li, 'distributive');
            testCase.verifyEqual(d(cohort), {'true'}, 'a cohort''s stay holds of each worm');
            testCase.verifyEqual(d(~cohort), {''; ''}, 'a patch''s is its own');
            % without the recordings, stage 6 is not built (the first slice)
            [~, none] = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', strains);
            testCase.verifyEqual(none.counts.member_of + none.counts.contained_in, 0);
        end
    end

    methods (Test)
        function testStagesTenAndElevenGiveTheCurrentPathsDocuments(testCase)
            % stages 10-11 (VH-Lab/NDI-matlab#1463; ndi.setup.conv.haley.
            % calculationRows), document by document, over the synthetic
            % fixture of TestHaleyRecordings: a C. elegans day (coordinate
            % systems, masks, maps, registrations, tracks, encounters) and
            % an E. coli day (normalized images, masks, profiles, per-patch
            % values). The current path is the builders as import_V2 runs
            % them (stage 2's software, interpreter and operating system;
            % stage 7's targets; stage 9's plate windows); the writer path
            % is writerRows 'Calculations', then nameEpochs, nameTimes and
            % nameDocuments, written into an empty database. Set aside BY
            % NAME, and counted: the documents calculationRows lists as
            % waiting, found here by its rules (none since the writer writes
            % a body's fill value, Jess Haley, 2026-12-31) and checked
            % against its count; the body fields the writer's bodies do not write
            % (compression, content hash and its algorithm, size, notes,
            % file name and dates; a NaN fill value); the data_type of a
            % value in an opaque body (stage 5's set-aside); the
            % local_identifier the writer requires on stage 2's entities
            % (withoutWriterKeys). The bodies' bytes are not compared.
            root = testCase.newRoot();
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(root);
            [rows, out, listed, spec] = calculationRowsOf(root);
            [current, mineCurrent] = calculationCurrentPath(root, listed, spec);
            db = testCase.newDb('haley.sqlite');
            rows = ndi.setup.conv.haley.nameDocuments(db, ndi.setup.conv.haley.nameTimes(db, ...
                ndi.setup.conv.haley.nameEpochs(db, rows)));
            r = ndi.v2.batch(db, rows, 'By', 'test');
            testCase.assertEmpty(r.refusals, refusalText(r));
            testCase.assertTrue(r.committed);
            written = cellfun(@(i) stored(db.get(i)), db.allIds(), 'UniformOutput', false);
            written = reshape(written, 1, []);
            mineWritten = {r.per_row(startsWith({r.per_row.label}, {'stage 10', 'stage 11'})).id};
            mineWritten = [mineWritten, bodiesOf(written, mineWritten)];

            % set aside what is expected to differ, by name
            [current, held] = calculationWaiting(current, mineCurrent);
            mineCurrent = setdiff(mineCurrent, held, 'stable');
            [current, asideC] = calculationSetAside(current, mineCurrent, true);
            [written, asideW] = calculationSetAside(written, mineWritten, false);
            [written, keyed] = withoutWriterKeys(written, current);
            a = formsIn(current, mineCurrent);
            b = formsIn(written, mineWritten);
            series = sum(cellfun(@inlineSeries, docsWith(current, mineCurrent)));
            heldStatements = sum(cellfun(@(p) ~any(strcmp(className(p), {'sampled_body', 'opaque_body'})), ...
                docsWith(current, held)));
            denominator = sprintf(['DENOMINATOR: %d current-path stages 10-11 document(s) compared ' ...
                '(classes: %s); %d more set aside as waiting (%d statement(s) and their bodies; ' ...
                'calculationRows counts %d waiting); of those compared, %d statement(s) whose ' ...
                'value is a series given inline. Set aside by name: %d body field(s) on %d ' ...
                'current-path bod(ies) (%s) and %d on %d writer bod(ies) (%s); %d data_type(s) ' ...
                'of a value in an opaque body; the writer''s local_identifier of %s. %d writer ' ...
                'document(s) compared'], numel(a), classCensus(docsWith(current, mineCurrent)), ...
                numel(held), heldStatements, out.counts.calculation_waiting, series, asideC.body_fields, ...
                asideC.bodies, strjoin(asideC.names, ', '), asideW.body_fields, asideW.bodies, ...
                strjoin(asideW.names, ', '), asideC.data_types, strjoin(keyed, ', '), numel(b));
            testCase.log(1, denominator);
            fprintf('%s\n', denominator);
            testCase.assertGreaterThan(numel(a), 0, ['nothing was compared. ' denominator]);
            testCase.verifyGreaterThan(series, 0, ['the encounters'' series values are compared. ' denominator]);
            testCase.verifyEmpty(out.waiting(contains(out.waiting, 'series of')), ...
                'no inline series waits (VH-Lab/NDI-matlab#1561)');
            testCase.verifyEqual(heldStatements, out.counts.calculation_waiting, ...
                sprintf('%s\nwaiting (calculationRows):\n%s', denominator, strjoin(out.waiting, newline)));
            [onlyCurrent, onlyWriter] = multisetDiff(a, b);
            testCase.verifyEmpty(onlyCurrent, sprintf('%s\nIn the current path only:\n%s', ...
                denominator, strjoin(onlyCurrent, newline)));
            testCase.verifyEmpty(onlyWriter, sprintf('%s\nIn the writer path only:\n%s', ...
                denominator, strjoin(onlyWriter, newline)));
            testCase.verifyEqual(numel(a), numel(b), denominator);
            testCase.verifyEqual(out.counts.calculation_untimed, 0, ...
                strjoin(out.calculation_untimed, newline));
        end
    end

    methods (Test)
        function testStageFiveGivesTheCurrentPathsDocuments(testCase)
            % stage 5 (VH-Lab/NDI-matlab#1463): the rig, the recording
            % epochs, their times and the recordings, document by document
            [sessions, S, strains] = fixtureTables();
            root = testCase.newRoot();
            R = stageFiveRecordings(root);
            current = currentPath(testCase, sessions, S, R, strains, [], root);
            [rows, out] = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', strains, ...
                'Recordings', R, 'Manipulations', stageEight(), 'Epochs', stageFive(root));
            db = testCase.newDb('haley.sqlite');
            rows = ndi.setup.conv.haley.nameEpochs(db, rows);
            rows = ndi.setup.conv.haley.nameTimes(db, rows);
            r = ndi.v2.batch(db, rows, 'By', 'test');
            testCase.assertEmpty(r.refusals, refusalText(r));
            testCase.assertTrue(r.committed);
            written = cellfun(@(i) stored(db.get(i)), db.allIds(), 'UniformOutput', false);
            written = reshape(written, 1, []);

            c5 = stageFiveCounts(current);
            % set aside what is expected to differ, by name
            [current, aside] = stageFiveSetAside(current);
            [written, placements] = withoutWriterPlacements(written, current);
            [a, sameTime] = comparable(current);
            b = comparable(written);
            denominator = sprintf(['DENOMINATOR: %d current-path document(s) compared, of them ' ...
                'stage 5: %d rig device(s), %d rig file format(s), %d recording epoch(s), %d ' ...
                'isPartOf, %d recording(s), %d opaque bod(ies), %d time_reference(s) framed by an ' ...
                'epoch, %d session extent(s); %d rig-setup epoch group(s); %d more set aside: ' ...
                'copies of a time with one key. Compared on the bodies: %d descriptive field(s) ' ...
                '(%d content hash(es)); %d recording data_type(s). Set aside by name: %d rig ' ...
                'device(s) compared with local_identifier = name. %d writer document(s) ' ...
                'compared (%d more set aside: the writer''s participates in for %s)'], ...
                numel(a), c5.rigs, c5.rig_file_formats, c5.epochs, c5.is_part_of, c5.recordings, ...
                c5.bodies, c5.epoch_times, c5.session_extents, c5.epoch_groups, sameTime, ...
                c5.body_fields, c5.hashes, c5.data_types, aside.rigs, numel(b), numel(placements), ...
                strjoin(cellfun(@(p) placementChild(p, written), placements, 'UniformOutput', false), ', '));
            testCase.log(1, denominator);
            testCase.assertGreaterThan(numel(a), 0, ['nothing was compared. ' denominator]);
            testCase.assertGreaterThan(c5.epochs, 0, ['the fixture has epochs. ' denominator]);
            [onlyCurrent, onlyWriter] = multisetDiff(a, b);
            testCase.verifyEmpty(onlyCurrent, sprintf('%s\nIn the current path only:\n%s', ...
                denominator, strjoin(onlyCurrent, newline)));
            testCase.verifyEmpty(onlyWriter, sprintf('%s\nIn the writer path only:\n%s', ...
                denominator, strjoin(onlyWriter, newline)));
            testCase.verifyEqual(numel(a), numel(b), denominator);

            % every stage 5 document of the current path is a writer row
            testCase.verifyEqual(out.counts.epochs, c5.epochs, denominator);
            testCase.verifyEqual(out.counts.rigs, c5.rigs, denominator);
            testCase.verifyEqual(out.counts.rig_file_formats, c5.rig_file_formats, denominator);
            testCase.verifyEqual(out.counts.recordings, c5.recordings, denominator);
            testCase.verifyEqual(c5.bodies, c5.recordings, 'one body per recording');
            testCase.verifyEqual(c5.is_part_of, c5.epochs, 'each epoch isPartOf its session');
            testCase.verifyEqual(c5.epochs, 2, 'the video and the image');
            testCase.verifyEqual(c5.epoch_groups, 0, 'the current path writes no rig-setup group');
            testCase.verifyEqual(c5.data_types, c5.recordings, 'each recording''s pixel type is compared');
            testCase.verifyEqual(c5.hashes, c5.bodies, 'each body''s MD5 is compared');
            testCase.verifyGreaterThanOrEqual(c5.body_fields, 4 * c5.bodies, ...
                'each body''s file name, size, modification time and notes are compared');
            testCase.verifyEmpty(out.waiting);
        end

        function testStageFiveRowsAreStableAcrossReRuns(testCase)
            % [documents are versioned] (vii), "importers mint stable ids":
            % stage 5 written again finds every key (an epoch by session +
            % local_identifier, a time by its key, a recording by its
            % statement key, its body by its owner); another database mints
            % the same ids
            [sessions, S, strains] = fixtureTables();
            root = testCase.newRoot();
            R = stageFiveRecordings(root);
            rows = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', strains, ...
                'Recordings', R, 'Manipulations', stageEight(), 'Epochs', stageFive(root));
            db = testCase.newDb('haley.sqlite');
            named = ndi.setup.conv.haley.nameTimes(db, ndi.setup.conv.haley.nameEpochs(db, rows));
            r1 = ndi.v2.batch(db, named, 'By', 'test');
            testCase.assertEmpty(r1.refusals, refusalText(r1));
            testCase.assertTrue(r1.committed);
            n = db.count();
            again = ndi.setup.conv.haley.nameTimes(db, ndi.setup.conv.haley.nameEpochs(db, rows));
            r2 = ndi.v2.batch(db, again, 'By', 'test');
            testCase.verifyEmpty(r2.refusals, refusalText(r2));
            testCase.verifyEqual(r2.outcomes.unchanged, numel(r2.per_row), 'a re-run writes nothing');
            testCase.verifyEqual(db.count(), n, 'no duplicates');
            testCase.verifyEqual({r2.per_row.id}, {r1.per_row.id}, 'the same ids');
            db3 = testCase.newDb('haley.sqlite');
            r3 = ndi.v2.batch(db3, ndi.setup.conv.haley.nameTimes(db3, ...
                ndi.setup.conv.haley.nameEpochs(db3, rows)), 'By', 'test');
            testCase.assertTrue(r3.committed, refusalText(r3));
            testCase.verifyEqual({r3.per_row.id}, {r1.per_row.id}, 'another database, the same ids');
        end

        function testStageNineGivesTheCurrentPathsDocuments(testCase)
            % STAGE 9 (VH-Lab/NDI-matlab#1463; ndi.setup.conv.haley.observationRows):
            % each filmed plate's ambient temperature and relative humidity,
            % the probe's means (`aggregate` Arithmetic Mean, no method:
            % did-schema [Haley's means are aggregates], Jess Haley,
            % 2026-12-27; Q2 of VH-Lab/NDI-matlab#1532), compared document by
            % document with the current path's (observationDocuments, as
            % import_V2 runs it, after sessionDocuments). The day of the
            % stage 5 test, with the probe's readings on the acclimation
            % plate's one video (so its observations are timed by that
            % video's UTC time, stage 5's row) and two more videos of the
            % assay plate (a window of its own, a frameless time row).
            % Compared: the stage 9 statements and every time they name, each
            % edge by its target's form. The other stages are compared by the
            % tests above. The probe is a stage 2 dataset-level device, not a
            % row yet: both paths are built without it ('InstrumentId' ''),
            % and the writer path lists each row's instrument edge as
            % waiting; those are counted, and nothing else waits.
            [sessions, S, strains] = fixtureTables();
            S.filmed(strcmp(S.kind, 'assay_plate')) = true;
            root = testCase.newRoot();
            R = stageNineRecordings(root);
            env = haleySpec().environment;
            current = stageNineCurrentPath(sessions, S, R, env, root);
            [rows, out] = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', strains, ...
                'Recordings', R, 'Epochs', stageFive(root), 'Observations', struct('Environment', env));
            db = testCase.newDb('haley.sqlite');
            rows = ndi.setup.conv.haley.nameEpochs(db, rows);
            rows = ndi.setup.conv.haley.nameTimes(db, rows);
            r = ndi.v2.batch(db, rows, 'By', 'test');
            testCase.assertEmpty(r.refusals, refusalText(r));
            testCase.assertTrue(r.committed);
            written = cellfun(@(i) stored(db.get(i)), db.allIds(), 'UniformOutput', false);
            written = reshape(written, 1, []);

            [a, ca] = stageNineForms(current.documents);
            [b, cb] = stageNineForms(written);
            waiting9 = out.waiting(startsWith(out.waiting, 'stage 9: '));
            denominator = sprintf(['DENOMINATOR: %d current-path stage 9 document(s) compared: ' ...
                '%d temperature and %d humidity observation(s), %d window time(s) of their own, ' ...
                '%d recording UTC time(s) they name (stage 5''s); observationDocuments skipped %d. ' ...
                '%d writer document(s) compared: %d temperature, %d humidity, %d window(s), %d ' ...
                'recording time(s). Set aside by name: none. Waiting, counted: %d instrument ' ...
                'edge(s) (the probe, a stage 2 dataset-level device)'], ...
                numel(a), ca.temperature, ca.humidity, ca.windows, ca.recording_times, ...
                numel(current.skipped), numel(b), cb.temperature, cb.humidity, cb.windows, ...
                cb.recording_times, numel(waiting9));
            testCase.log(1, denominator);
            testCase.assertGreaterThan(numel(a), 0, ['nothing was compared. ' denominator]);
            testCase.assertGreaterThan(ca.windows, 0, ['the fixture has a window. ' denominator]);
            testCase.assertGreaterThan(ca.recording_times, 0, ...
                ['the fixture has a plate filmed once. ' denominator]);
            [onlyCurrent, onlyWriter] = multisetDiff(a, b);
            testCase.verifyEmpty(onlyCurrent, sprintf('%s\nIn the current path only:\n%s', ...
                denominator, strjoin(onlyCurrent, newline)));
            testCase.verifyEmpty(onlyWriter, sprintf('%s\nIn the writer path only:\n%s', ...
                denominator, strjoin(onlyWriter, newline)));
            testCase.verifyEqual(numel(a), numel(b), denominator);

            % every stage 9 statement of the current path is a writer row
            testCase.verifyEqual(out.counts.ambient_temperature, ca.temperature, denominator);
            testCase.verifyEqual(out.counts.ambient_humidity, ca.humidity, denominator);
            testCase.verifyEqual(ca.temperature, 2, 'the acclimation plate and the assay plate');
            testCase.verifyEqual(ca.humidity, 2, 'the acclimation plate and the assay plate');
            testCase.verifyGreaterThan(out.counts.observation_times, 0, 'the window is a row');
            testCase.verifyLessThanOrEqual(out.counts.observation_times, ca.windows, ...
                'a row per window at most (a window with a stage 6 time''s reading is that row)');
            testCase.verifyEqual(numel(waiting9), ca.temperature + ca.humidity, ...
                'each row''s instrument edge is listed as waiting');
            testCase.verifyEqual(out.counts.waiting_observations, numel(waiting9));
            testCase.verifyEqual(numel(out.waiting), numel(waiting9), ...
                ['nothing else waits: ' strjoin(out.waiting, newline)]);
            testCase.verifyEmpty(current.skipped);
        end

        function testStageNineRowsAreStableAcrossReRuns(testCase)
            % [documents are versioned] (vii), "importers mint stable ids":
            % stage 9 written again finds every key (a statement by its
            % entity, variable, aggregate and time; a window by its reading);
            % another database mints the same ids
            [sessions, S, strains] = fixtureTables();
            S.filmed(strcmp(S.kind, 'assay_plate')) = true;
            root = testCase.newRoot();
            R = stageNineRecordings(root);
            [rows, out] = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', strains, ...
                'Recordings', R, 'Epochs', stageFive(root), ...
                'Observations', struct('Environment', haleySpec().environment));
            testCase.assertGreaterThan(out.counts.ambient_temperature + out.counts.ambient_humidity, 0, ...
                'stage 9 was built');
            db = testCase.newDb('haley.sqlite');
            named = ndi.setup.conv.haley.nameTimes(db, ndi.setup.conv.haley.nameEpochs(db, rows));
            r1 = ndi.v2.batch(db, named, 'By', 'test');
            testCase.assertEmpty(r1.refusals, refusalText(r1));
            testCase.assertTrue(r1.committed);
            nine = out.parts(startsWith(out.parts(:, 2), 'stage 9'), 1);
            testCase.assertNotEmpty(nine, 'stage 9 parts');
            in9 = ismember({r1.per_row.part}, nine);
            testCase.verifyEqual(sum(in9), out.counts.ambient_temperature + ...
                out.counts.ambient_humidity + out.counts.observation_times, ...
                'every stage 9 row is in the report');
            n = db.count();
            again = ndi.setup.conv.haley.nameTimes(db, ndi.setup.conv.haley.nameEpochs(db, rows));
            r2 = ndi.v2.batch(db, again, 'By', 'test');
            testCase.verifyEmpty(r2.refusals, refusalText(r2));
            testCase.verifyEqual(r2.outcomes.unchanged, numel(r2.per_row), 'a re-run writes nothing');
            testCase.verifyEqual(db.count(), n, 'no duplicates');
            testCase.verifyEqual({r2.per_row.id}, {r1.per_row.id}, 'the same ids');
            db3 = testCase.newDb('haley.sqlite');
            r3 = ndi.v2.batch(db3, ndi.setup.conv.haley.nameTimes(db3, ...
                ndi.setup.conv.haley.nameEpochs(db3, rows)), 'By', 'test');
            testCase.assertTrue(r3.committed, refusalText(r3));
            testCase.verifyEqual({r3.per_row.id}, {r1.per_row.id}, 'another database, the same ids');
        end
    end

    methods
        function root = newRoot(testCase)
            root = tempname;
            mkdir(root);
            testCase.addTeardown(@() rmdir(root, 's'));
        end

        function db = newDb(testCase, name)
            d = tempname;
            mkdir(d);
            db = did2.database.sqlitedb(fullfile(d, name));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() db.close());
        end
    end

    methods (Test)
        function testStageTwelveGivesTheCurrentPathsDocuments(testCase)
            % STAGE 12 (VH-Lab/NDI-matlab#1463; ndi.setup.conv.haley.densityRows):
            % the E. coli border amplitude fits, each about a group of
            % patches, and the estimates made from them, document by
            % document. The fixture is TestHaleyRecordings' E. coli and C.
            % elegans sessions (ecoli_0001, concentration_0001), with
            % stages 6 and 8 written by the writer and the stages that are
            % not writer rows yet by import_V2, into one dataset
            % (stageTwelveSources): the store holds one time per key, as a
            % Haley import through the writer will, so the pick time
            % stage 12's estimates name is found once. The documents stage
            % 12 names (the patches, stage 2's run environment, stage 8's
            % seeding doses, stage 10's border amplitudes, stage 11's
            % encounter lists and plate windows) are stored under the ids
            % import_V2 or the writer gave them.
            % The CURRENT path is densityDocuments, run as import_V2 runs it
            % over that run's stage outputs; the WRITER path is densityRows,
            % nameTimes, nameCalculations and ndi.v2.batch into that dataset.
            % Compared as the other stages are (class chain, fields, every
            % edge by its target's form; a stored target by its id).
            % Set aside BY NAME, counted, and checked against densityRows'
            % counts.waiting_density: a fit whose value cell holds more
            % than one number in a leaf, or a NaN (a model_fit's numbers
            % are not series columns), every document that names one, and
            % a time only those name. An estimate along its encounters
            % ([encounter axis]) and its relative density are COMPARED: the
            % writer takes an inline series (VH-Lab/NDI-matlab#1561:
            % intensity and concentration are series columns, NaN in
            % place), and the test fails if none is compared. Copies of a time with one key are set
            % aside as in the other stages; so is the current path's own
            % copy of a time stages 6 and 8 hold (the pick: the writer's
            % stage 12 time row finds the stored one, as a stage 8 time
            % row finds stage 6's), counted and checked against the stage
            % 12 time rows the writer found stored. Anything else that
            % differs fails, listed.
            testCase.needDensitySources();
            f = ndi.unittest.setup.V2.TestHaleyWriterEquivalence.stageTwelveSources(testCase, true);
            % densityDocuments as import_V2 runs it ('Subjects': each assay
            % plate's acclimation plate and its pick time)
            current = ndi.setup.conv.haley.densityDocuments(f.root, f.sessions, f.built, f.args{:}, ...
                'Subjects', f.subjects);
            current = [current.datasetDocuments, current.sessionDocuments{:}];
            current = cellfun(@ndi.v2.props, reshape(current, 1, []), 'UniformOutput', false);
            [P, out] = ndi.setup.conv.haley.densityRows(f.root, f.sessions, f.subjects, f.built, ...
                f.args{:});
            rows = densityRowsOf(P);
            before = datasetIds(f.where);
            rows = ndi.setup.conv.haley.nameTimes(f.where, rows);
            rows = ndi.setup.conv.haley.nameCalculations(f.where, rows);
            r = ndi.v2.batch(f.where, rows, 'By', 'test');
            testCase.assertEmpty(r.refusals, refusalText(r));
            testCase.assertTrue(r.committed);
            [ids, dbOf] = datasetIds(f.where);
            fresh = setdiff(ids, before, 'stable');
            written = cellfun(@(i) stored(dbOf(i).get(i)), fresh, 'UniformOutput', false);
            written = reshape(written, 1, []);

            % the rules read the builder's documents as built (a NaN does
            % not survive JSON), then both sets are compared as stored
            c12 = densityCounts(current);
            [current, aside] = densityWaiting(current);
            seriesCompared = sum(cellfun(@isSeriesValue, current));
            current = cellfun(@stored, current, 'UniformOutput', false);
            % the times stages 6 and 8 hold: edges to them are compared by
            % their form, and the current path's copy of one is set aside
            held = cellfun(@(i) stored(dbOf(i).get(i)), f.heldTimes, 'UniformOutput', false);
            [a, sameTime, heldCopies] = comparable(current, held);
            [b, ~, writerCopies] = comparable(written, held);
            isTimeRow = startsWith({r.per_row.part}, 'time_references');
            foundStored = sum(isTimeRow & strcmp({r.per_row.outcome}, 'unchanged'));
            denominator = sprintf(['DENOMINATOR: %d current-path document(s) compared, of %d ' ...
                'stage 12 document(s): %d group(s), %d member of, %d fit(s), %d estimate(s), %d ' ...
                'relative densit(ies), %d time_reference(s); %d more set aside: copies of a time ' ...
                'with one key (%d of them copies of a time stages 6 and 8 hold, of %d such ' ...
                'time(s)). Set aside by name: %d calculation(s) whose value holds a series ' ...
                'or a NaN, %d document(s) that name one, %d time(s) only those name. %d writer ' ...
                'document(s) compared; %d stage 12 time row(s) found stored; %d current-path ' ...
                'calculation(s) compared whose value is a series'], numel(a), c12.total, ...
                c12.groups, c12.members, c12.fits, c12.estimates, c12.relative, c12.times, sameTime, ...
                heldCopies, numel(held), aside.value, aside.naming, aside.times, numel(b), foundStored, ...
                seriesCompared);
            testCase.log(1, denominator);
            testCase.assertGreaterThan(numel(a), 0, ['nothing was compared. ' denominator]);
            testCase.assertGreaterThan(c12.fits, 0, ['the fixture has fits. ' denominator]);
            testCase.assertGreaterThan(seriesCompared, 0, ['an estimate along its encounters ' ...
                'is compared. ' denominator]);
            [onlyCurrent, onlyWriter] = multisetDiff(a, b);
            testCase.verifyEmpty(onlyCurrent, sprintf('%s\nIn the current path only:\n%s', ...
                denominator, strjoin(onlyCurrent, newline)));
            testCase.verifyEmpty(onlyWriter, sprintf('%s\nIn the writer path only:\n%s', ...
                denominator, strjoin(onlyWriter, newline)));
            testCase.verifyEqual(numel(a), numel(b), denominator);

            % one key, one time: the current path's copies of a time stages
            % 6 and 8 hold are the stage 12 time rows the writer found
            % stored, and the writer wrote no copy
            testCase.verifyGreaterThan(numel(held), 0, ['stages 6 and 8 wrote times. ' denominator]);
            testCase.verifyGreaterThan(heldCopies, 0, ['the pick is a time stages 6 and 8 hold. ' ...
                denominator]);
            testCase.verifyEqual(heldCopies, foundStored, denominator);
            testCase.verifyEqual(writerCopies, 0, denominator);
            % the estimates name their patches' seeding doses (stage 8)
            testCase.verifyGreaterThan(f.seedCount, 0, 'the writer wrote seeding doses');
            testCase.verifyGreaterThan(namesAny(written, 'input_id', f.seedIds), 0, ...
                ['a stage 12 estimate names its patch''s seeding dose. ' denominator]);

            % every stage 12 document of the current path is a row, or waits
            testCase.verifyEqual(aside.value + aside.naming + aside.times, ...
                out.counts.waiting_density, [denominator newline strjoin(out.waiting, newline)]);
            testCase.verifyEqual(numel(out.waiting), out.counts.waiting_density);
            testCase.verifyEqual(out.counts.density_groups, c12.groups, denominator);
            testCase.verifyEqual(out.counts.density_members, c12.members, denominator);
            testCase.verifyEqual(out.counts.density_fits, c12.fits, denominator);
            testCase.verifyFalse(any(contains(out.waitingReasons, 'sessions (')), ...
                'the fixture''s groups each have their members in one session');
            testCase.verifyGreaterThan(out.counts.density_groups, 0, denominator);
            testCase.verifyGreaterThan(out.counts.density_members, 0, denominator);
        end
    end

    methods
        function needDensitySources(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(ismember('commitBatch', methods('did2.database.sqlitedb')), ...
                'the database has no commitBatch (DID-matlab V2 after the writer)');
        end
    end

    methods (Static)
        function f = stageTwelveSources(testCase, sixAndEight)
            %STAGETWELVESOURCES Stage 12's sources in one dataset, stages 6 and 8 by the writer.
            %   F = stageTwelveSources(TESTCASE, SIXANDEIGHT): TestHaleyRecordings'
            %   fixture (ecoli_0001, concentration_0001). The stages that
            %   are not writer rows yet on V2 (10 and 11:
            %   VH-Lab/NDI-matlab#1562 is open), and those their documents
            %   name by id (2's run environment and formulations, 4's
            %   subjects, 5's recordings), are imported by import_V2
            %   ('Write' true, the 'dataset' stage: one dataset holding
            %   both sessions). Stage 9 is a writer row since
            %   VH-Lab/NDI-matlab#1558, but writerRows builds it only
            %   after stage 5 ('Observations' needs 'Epochs': a plate
            %   filmed once is timed by its video's time row), and stage 5
            %   stays with import_V2 here because stages 10 and 11 name
            %   its recordings by id; and stage 11's encounter lists and
            %   stage 12's estimates name stage 9's plate windows by the
            %   ids import_V2 gives them (encounterDocuments
            %   'PlateWindows'). So stage 9 is imported by import_V2 too. With SIXANDEIGHT true,
            %   stages 6 and 8 are then written by the WRITER
            %   (ndi.setup.conv.haley.writerRows 'Recordings' and
            %   'Manipulations', with the options import_V2 gives
            %   manipulationDocuments; their relation, statement and time
            %   rows, committed with ndi.v2.batch), so the store holds one
            %   time per key, as the Haley import through the writer will:
            %   the current path writes one time_reference per builder
            %   call, so its stages 6 and 8 store the pick (the cohort's
            %   stay on its acclimation plate, the transfer, the
            %   developmental stage) as several frameless times with one
            %   reading, and the writer refuses a row with that key as
            %   `ambiguous` (CI run of #1559, job 163777798294). The
            %   seeding doses the writer wrote are each patch's
            %   manipulations.seedIds in F.built (by the writer's ids), as
            %   import_V2 keeps the current path's. With SIXANDEIGHT false,
            %   nothing is written by the writer: F holds what a writer
            %   call with stages 6, 8 and 12 together needs.
            %   Session membership is stated ([participation places
            %   entities]): the current path places an organism or a
            %   culture by its participates in and the other subjects
            %   (plates, patches of LB alone, cohorts) through stage 6's
            %   relations, which are now the writer's, and the writer
            %   finds a session-keyed entity only among its session's
            %   members. So, before stage 6, each of those subjects gets
            %   the writer's `participates in` its session, its child by
            %   the id import_V2 gave it (the placement a writer-path
            %   entity row writes, writer spec 5.3); F.placed counts them.
            %   F: root, result, spec, sessions, subjects, recordings,
            %   built, path, where, args (import_V2's stage 12 options),
            %   manipulations (writerRows 'Manipulations'), and with
            %   SIXANDEIGHT: stageSixAndEight (the writer's report),
            %   heldTimes (the ids of its time rows), seedRows (writerRows
            %   OUT.seedRows), seedIds (the dose ids), seedCount.
            f.root = tempname;
            mkdir(f.root);
            testCase.addTeardown(@() rmdir(f.root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(f.root);
            specFile = fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), ...
                'import_V2_spec.json');
            result = ndi.setup.conv.haley.import_V2(f.root, 'Stages', ["sessions", "subjects", ...
                "acquisition", "metadata", "observations", "calculations", "encounters", ...
                "dataset"], 'Sessions', ["ecoli_0001", "concentration_0001"], ...
                'OutputRoot', fullfile(f.root, 'haley_V2'), 'Spec', specFile, 'Write', true, ...
                'Overwrite', true, 'ReadVideos', false);
            f.result = result;
            f.spec = jsondecode(fileread(specFile));
            f.sessions = result.sessions;
            f.subjects = result.subjects;
            f.recordings = result.recordings;
            f.built = result.written;
            f.path = result.dataset.path;
            f.where = ndi.dataset.dir(f.path);
            % import_V2's stage 12 options: the run environment from stage
            % 2's ids, the spec's corrections
            f.args = {'DatasetSessionId', result.datasetSessionId};
            run = {'SoftwareId', 'haley_analysis'; 'InterpreterId', 'matlab'; ...
                'OperatingSystemId', 'macos'};
            ids = containers.Map();
            if isfield(result, 'metadata') && isfield(result.metadata, 'ids')
                ids = result.metadata.ids;
            end
            for k = 1:size(run, 1)
                if isKey(ids, run{k, 2})
                    f.args = [f.args, {run{k, 1}, ids(run{k, 2})}];
                end
            end
            corrections = struct([]);
            if isfield(f.spec, 'corrections'), corrections = f.spec.corrections; end
            f.args = [f.args, {'Corrections', corrections}];
            % import_V2's stage 8 options (manipulationDocuments): stage 2's
            % ids and the seeding suspensions
            index = table();
            if isfield(result, 'suspensions'), index = result.suspensions.index; end
            f.manipulations = struct('Preparation', f.spec.preparation, ...
                'Seeding', f.spec.seeding, 'Ids', ids, ...
                'Names', ndi.setup.conv.haley.doseNames(f.spec), 'Suspensions', index, ...
                'HandTolerance', reshape(double( ...
                f.spec.transfer_protocol.hand_written_tolerance_seconds), 1, 2));
            f.heldTimes = {};
            f.seedRows = containers.Map();
            f.seedIds = {};
            f.seedCount = 0;
            % each session-keyed subject the current path does not place
            % (plates, patches of LB alone, cohorts) is placed in its
            % session by the writer's `participates in`, child by its
            % stored id, as the writer's own entity rows place it
            f.placed = placeSubjects(testCase, f);
            if ~sixAndEight
                return;
            end
            [rows, out] = ndi.setup.conv.haley.writerRows(f.sessions, f.subjects, ...
                'Strains', f.spec.strains, 'IncludeSessions', false, 'Recordings', f.recordings, ...
                'Protocol', f.spec.transfer_protocol, 'Manipulations', f.manipulations);
            mine = ndi.unittest.setup.V2.TestHaleyWriterEquivalence.partsWhere(rows, out.parts, ...
                @ndi.unittest.setup.V2.TestHaleyWriterEquivalence.stageSixOrEight);
            testCase.assertGreaterThan(mine.parts, 0, 'stages 6 and 8 were built');
            r = ndi.v2.batch(f.where, ndi.setup.conv.haley.nameTimes(f.where, mine.rows), ...
                'By', 'test');
            testCase.assertEmpty(r.refusals, ['stages 6 and 8 through the writer: ' refusalText(r)]);
            testCase.assertTrue(r.committed, 'stages 6 and 8 through the writer');
            f.stageSixAndEight = r;
            isTime = startsWith({r.per_row.part}, 'time_references');
            f.heldTimes = {r.per_row(isTime).id};
            % each patch's seeding dose: the id the writer gave its row
            f.seedRows = out.seedRows;
            labels = {r.per_row.label};
            for k = 1:numel(f.built)
                if isempty(f.built{k}) || ~isfield(f.built{k}, 'subjectIds')
                    continue;
                end
                seeds = containers.Map();
                names = f.built{k}.subjectIds.keys;
                for j = 1:numel(names)
                    if ~isKey(out.seedRows, names{j})
                        continue;
                    end
                    at = find(strcmp(labels, out.seedRows(names{j})));
                    testCase.assertNumElements(at, 1, sprintf( ...
                        'one writer row is the seeding dose of %s', names{j}));
                    seeds(f.built{k}.subjectIds(names{j})) = r.per_row(at).id;
                    f.seedIds{end+1} = r.per_row(at).id;
                end
                f.built{k}.manipulations.seedIds = seeds;
            end
            f.seedCount = numel(f.seedIds);
        end

        function mine = partsWhere(rows, legend, keep)
            %PARTSWHERE The parts of writer ROWS that KEEP(field, label) keeps, as rows of their own.
            %   LEGEND is writerRows' OUT.parts. MINE: rows, parts (how many kept).
            mine = struct('rows', struct(), 'parts', 0);
            for fld = {'entities', 'relations', 'statements', 'time_references'}
                if ~isfield(rows, fld{1})
                    continue;
                end
                kept = {};
                for k = 1:numel(rows.(fld{1}))
                    name = fld{1};
                    if numel(rows.(fld{1})) > 1
                        name = sprintf('%s{%d}', fld{1}, k);
                    end
                    at = find(strcmp(legend(:, 1), name), 1);
                    if ~isempty(at) && keep(fld{1}, legend{at, 2})
                        kept{end+1} = rows.(fld{1}){k}; %#ok<AGROW>
                    end
                end
                if ~isempty(kept)
                    mine.rows.(fld{1}) = kept;
                    mine.parts = mine.parts + numel(kept);
                end
            end
        end

        function tf = stageSixOrEight(field, label)
            %STAGESIXOREIGHT A writerRows part of stage 6 or 8 (by its legend LABEL).
            %   Stage 6's relations (not stage 7's instance of, nor the
            %   subjects' participates in, which name the subjects import_V2
            %   wrote), stage 8's statements and the times they share.
            switch field
                case 'relations'
                    tf = ~any(strcmp(label, {'participates in', 'instance of'})) && ...
                        ~startsWith(label, 'stage 12:');
                case 'statements'
                    tf = startsWith(label, 'stage 8:');
                case 'time_references'
                    tf = ~startsWith(label, 'stage 12:');
                otherwise
                    tf = false;
            end
        end
    end
end

% ---------------------------------------------------------------------------

function rows = densityRowsOf(P)
% densityRows' parts as ndi.v2.batch's rows (as writerRows finishes them)
rows = struct();
for fld = {'entities', 'relations', 'statements', 'time_references'}
    L = P.(fld{1});
    c = cell(1, numel(L));
    for k = 1:numel(L)
        item = struct('rows', L(k).part.rows, 'spec', L(k).part.spec);
        if ~isempty(L(k).part.sheets)
            item.sheets = L(k).part.sheets;
        end
        c{k} = item;
    end
    if ~isempty(c)
        rows.(fld{1}) = c;
    end
end
end

function [ids, dbOf] = datasetIds(ds)
% every document id in the databases the writer writes for dataset DS, and
% (DBOF) the database that holds each
stores = ds.v2WriterStores();
ids = {};
dbOf = containers.Map();
for k = 1:numel(stores)
    these = reshape(stores(k).db.allIds(), 1, []);
    for j = 1:numel(these)
        dbOf(these{j}) = stores(k).db;
    end
    ids = [ids, these]; %#ok<AGROW>
end
end

function c = densityCounts(docs)
% the stage 12 documents of DOCS, by kind
c = struct('total', numel(docs), 'groups', 0, 'members', 0, 'fits', 0, 'estimates', 0, ...
    'relative', 0, 'times', 0);
for k = 1:numel(docs)
    switch densityKind(docs{k})
        case 'entity', c.groups = c.groups + 1;
        case 'directed_relation', c.members = c.members + 1;
        case 'time_reference', c.times = c.times + 1;
        case 'model_fit', c.fits = c.fits + 1;
        case 'intensity', c.estimates = c.estimates + 1;
        case 'concentration', c.relative = c.relative + 1;
    end
end
end

function k = densityKind(p)
% a stage 12 document's kind: its class, or a statement's value kind
k = className(p);
chain = ndi.v2.classChain(p);
for v = {'model_fit', 'intensity', 'concentration'}
    if any(strcmp(chain, v{1}))
        k = v{1};
        return;
    end
end
end

function [kept, aside] = densityWaiting(docs)
% the stage 12 documents densityRows lists as waiting, found here by its
% rules (see the test's help): a fit whose value cell holds more than one
% number in a leaf or a NaN (intensity and concentration, the estimates
% and relative densities, are series columns: VH-Lab/NDI-matlab#1561);
% every document that names one; a time only those name
ids = cellfun(@(p) ndi.document.idOf(p), docs, 'UniformOutput', false);
waits = false(1, numel(docs));
for k = 1:numel(docs)
    kind = densityKind(docs{k});
    if strcmp(kind, 'model_fit')
        [many, hasNaN] = numbersIn(ndi.v2.valueCell(docs{k}, kind));
        waits(k) = many > 1 || hasNaN;
    end
end
aside = struct('value', sum(waits), 'naming', 0, 'times', 0);
isTime = cellfun(@(p) strcmp(className(p), 'time_reference'), docs);
changed = true;
while changed
    changed = false;
    for k = find(~waits & ~isTime)
        dep = {};
        if isfield(docs{k}, 'depends_on'), dep = asCell(docs{k}.depends_on); end
        t = cellfun(@(e) edgeTarget(e), dep, 'UniformOutput', false);
        if any(ismember(t, ids(waits)))
            waits(k) = true;
            aside.naming = aside.naming + 1;
            changed = true;
        end
    end
end
for k = find(isTime)
    by = cellfun(@(p) any(strcmp(ndi.v2.edgeIds(p, 'time_reference_id'), ids{k})), docs);
    if any(by) && all(waits(by))
        waits(k) = true;
        aside.times = aside.times + 1;
    end
end
kept = docs(~waits);
end

function tf = isSeriesValue(p)
% an estimate or relative density whose value holds more than one number
kind = densityKind(p);
tf = false;
if any(strcmp(kind, {'intensity', 'concentration'}))
    tf = numbersIn(ndi.v2.valueCell(p, kind)) > 1;
end
end

function id = edgeTarget(e)
id = '';
if isfield(e, 'document_id'), id = char(e.document_id); elseif isfield(e, 'value'), id = char(e.value); end
end

function [many, hasNaN] = numbersIn(v)
% the most numbers any numeric leaf of V holds, and whether any is NaN
many = 0;
hasNaN = false;
if isstruct(v)
    for i = 1:numel(v)
        f = fieldnames(v(i));
        for j = 1:numel(f)
            [m, n] = numbersIn(v(i).(f{j}));
            many = max(many, m);
            hasNaN = hasNaN || n;
        end
    end
elseif iscell(v)
    for i = 1:numel(v)
        [m, n] = numbersIn(v{i});
        many = max(many, m);
        hasNaN = hasNaN || n;
    end
elseif isnumeric(v)
    many = numel(v);
    hasNaN = any(isnan(v(:)));
end
end

function [docs, metaIds] = currentPath(testCase, sessions, S, R, strains, spec, root)
% the current import's documents for SESSIONS, built as import_V2 builds them
% (stages 3, 4, 6, 7, 8, and createSession's participation), with random ids;
% with R's recordings, stage 5 too (their files under ROOT/haley); with SPEC
% (not empty), stage 2 and stage 3's studies too (datasetMetadata, as
% import_V2's metadata and sessions stages run it), each session
% included_in its study (as ndi.setup.V2 private sessionRecord states it),
% and the strains' ids given to assertionDocuments (import_V2 passes stage
% 2's ids). METAIDS: the ids of the documents datasetMetadata built
if nargin < 6
    spec = [];
end
if nargin < 7
    root = tempname;
    mkdir(root);
    testCase.addTeardown(@() rmdir(root, 's'));
end
docs = {};
strainIds = containers.Map();
studyIds = containers.Map();
if ~isempty(spec)
    ds = did.ido.unique_id();
    meta = ndi.setup.V2.datasetMetadata(spec, ds, 'DatasetId', ds, 'Studies', "exclude");
    studies = ndi.setup.V2.datasetMetadata(spec, ds, 'DatasetId', ds, 'Studies', "only");
    docs = [reshape(meta.documents, 1, []), reshape(studies.documents, 1, [])];
    strainIds = meta.ids;
    studyIds = studies.ids;
end
metaIds = cellfun(@(d) ndi.document.idOf(ndi.v2.props(d)), docs, 'UniformOutput', false);
for k = 1:height(sessions)
    sid = did.ido.unique_id();
    row = sessions(k, :);
    row.session_id = {sid};
    row.session_doc_id = {sid};
    % the session entity, as ndi.setup.V2 private sessionRecord builds it
    f = struct('local_identifier', row.local_identifier{1});
    if ~isempty(row.name{1}), f.name = row.name{1}; end
    if ~isempty(row.description{1}), f.notes = row.description{1}; end
    sdocs = ndi.setup.V2.entityDocuments('session', f, struct(), 'SessionId', sid, 'Id', sid);
    built = ndi.setup.conv.haley.sessionDocuments(root, row, S, R, 'Checksums', true, ...
        'ReadVideos', false);
    rel = ndi.setup.conv.haley.relationDocuments(row, S, R, built.subjectIds);
    as = ndi.setup.conv.haley.assertionDocuments(row, S, built.subjectIds, 'Strains', strains, ...
        'StrainIds', strainIds);
    if ismember('study_key', sessions.Properties.VariableNames) && isKey(studyIds, row.study_key{1})
        sdocs{end+1} = did2.build.directedRelation(sid, studyIds(row.study_key{1}), ...
            ndi.v2.vocabTerm('relation', 'included_in'), 'SessionId', sid); %#ok<AGROW>
    end
    % stage 8 as import_V2 builds it: its options, its 'Relations' the
    % stage 6 output (no stage 2 ids, even with SPEC: 'Ids' empty, no
    % suspensions; the writer path's formulations wait)
    m = stageEight();
    ma = ndi.setup.conv.haley.manipulationDocuments(row, S, built.subjectIds, ...
        'Preparation', m.Preparation, 'Seeding', m.Seeding, 'Ids', containers.Map(), ...
        'Names', m.Names, 'Suspensions', table(), 'Relations', rel, 'HandTolerance', m.HandTolerance);
    here = [reshape(sdocs, 1, []), reshape(built.documents, 1, []), ...
        reshape(rel.documents, 1, []), reshape(as.documents, 1, []), reshape(ma.documents, 1, [])];
    here = [here, reshape(ndi.setup.V2.sessionParticipation(here, sid), 1, [])]; %#ok<AGROW>
    docs = [docs, here]; %#ok<AGROW>
end
docs = cellfun(@stored, docs, 'UniformOutput', false);
end

function p = stored(doc)
% the document as a database gives it back: through JSON, so a one-entry
% list reads the same from both paths
p = jsondecode(jsonencode(ndi.v2.props(doc)));
end

function [relations, times] = timedCounts(docs)
% the relations of DOCS with a time, and the times they name
named = {};
relations = 0;
for k = 1:numel(docs)
    if strcmp(className(docs{k}), 'directed_relation')
        t = ndi.v2.edgeIds(docs{k}, 'time_reference_id');
        if ~isempty(t)
            relations = relations + 1;
            named = [named, reshape(t, 1, [])]; %#ok<AGROW>
        end
    end
end
times = numel(unique(named));
end

function [written, aside] = withoutWriterPlacements(written, current)
% the writer's participates in relations the current path does not write:
% child + parent pairs, by local_identifier
pairs = participationPairs(current);
mine = participationPairs(written);
drop = false(1, numel(written));
for k = 1:numel(written)
    key = mine{k};
    if ~isempty(key) && ~any(strcmp(key, pairs))
        drop(k) = true;
    end
end
aside = written(drop);
written = written(~drop);
end

function keys = participationPairs(docs)
% '<child local_identifier>|<parent local_identifier>' for each participates
% in relation in DOCS, '' for any other document
local = localIdentifiers(docs);
keys = repmat({''}, 1, numel(docs));
for k = 1:numel(docs)
    p = docs{k};
    if ~strcmp(className(p), 'directed_relation')
        continue;
    end
    rel = ndi.v2.blockOf(p, 'directed_relation', 'relation');
    if ~isstruct(rel) || ~strcmp(char(rel.node), 'RO:0000056')
        continue;
    end
    c = ndi.v2.edgeIds(p, 'child_id');
    q = ndi.v2.edgeIds(p, 'parent_id');
    if numel(c) == 1 && numel(q) == 1 && isKey(local, c{1}) && isKey(local, q{1})
        keys{k} = [local(c{1}) '|' local(q{1})];
    end
end
end

function t = placementChild(p, docs)
local = localIdentifiers(docs);
c = ndi.v2.edgeIds(p, 'child_id');
t = '?';
if numel(c) == 1 && isKey(local, c{1})
    t = local(c{1});
end
end

function m = localIdentifiers(docs)
% entity id -> local_identifier
m = containers.Map();
for k = 1:numel(docs)
    if strcmp(className(docs{k}), 'entity')
        m(ndi.document.idOf(docs{k})) = char(ndi.v2.blockOf(docs{k}, 'entity', 'local_identifier', ''));
    end
end
end

function [c, sameTime, heldCopies] = comparable(docs, held)
% each document's comparison form: class chain, fields and edges with ids
% replaced by what identifies their targets (see the class help). A
% time_reference whose form an earlier one has (one key: see the class
% help) is set aside; SAMETIME counts them. HELD (default none): stored
% documents written before (stage 12: the times stages 6 and 8 hold), not
% compared themselves; an edge to one is compared by its form, and a time
% of DOCS with a held time's form is a copy of it, set aside by the same
% rule (one key, one time) and counted in SAMETIME and in HELDCOPIES
if nargin < 2
    held = {};
end
byId = containers.Map();
for k = 1:numel(held)
    byId(ndi.document.idOf(held{k})) = held{k};
end
for k = 1:numel(docs)
    byId(ndi.document.idOf(docs{k})) = docs{k};
end
c = cellfun(@(p) formOf(p, byId, 0), docs, 'UniformOutput', false);
isTime = cellfun(@(p) strcmp(className(p), 'time_reference'), docs);
heldForms = {};
for k = 1:numel(held)
    if strcmp(className(held{k}), 'time_reference')
        heldForms{end+1} = formOf(held{k}, byId, 0); %#ok<AGROW>
    end
end
[~, first] = unique(c, 'stable');
copy = true(1, numel(c));
copy(first) = false;
isHeld = isTime & ismember(c, heldForms);
drop = (copy & isTime) | isHeld;
sameTime = sum(drop);
heldCopies = sum(isHeld);
c = sort(c(~drop));
end

function n = placeSubjects(testCase, f)
% the writer's `participates in` from each session-keyed subject of F that
% the store does not list as a member of its session (the current path
% places a subject by its participates in or by a placed statement that
% names it; plates, cohorts and the patches no stage 9-11 statement names
% are placed only through stage 6) to that session, its child by the id
% import_V2 gave it; committed; N rows
rel = ndi.v2.vocabTerm('relation', 'participates_in');
spec = ndi.v2.writer.kindSpec('relation', rel);
stores = f.where.v2WriterStores();
cells = cell(0, 3);
S = f.subjects;
already = {};
for k = 1:height(S)
    t = ndi.v2.writer.kindSpec('entity', ndi.v2.vocabTerm('entity_type', S.type{k}));
    if t.datasetKeyed
        continue;
    end
    at = find(strcmp(f.sessions.local_identifier, S.session{k}), 1);
    testCase.assertNotEmpty(at, sprintf('the session of %s was imported', S.local_identifier{k}));
    ids = f.built{at}.subjectIds;
    testCase.assertTrue(isKey(ids, S.local_identifier{k}), ...
        sprintf('import_V2 wrote %s', S.local_identifier{k}));
    id = ids(S.local_identifier{k});
    sesId = char(f.sessions.session_id{at});
    member = false;
    for j = 1:numel(stores)
        if stores(j).db.has(id)
            member = member || any(strcmp(stores(j).db.sessionsOf(id), sesId));
        end
    end
    if member
        already{end+1} = S.local_identifier{k}; %#ok<AGROW>
        continue;
    end
    cells(end+1, :) = {[S.local_identifier{k} ' participates in ' S.session{k}], ...
        id, S.session{k}}; %#ok<AGROW>
end
n = size(cells, 1);
fprintf(['stage 12 fixture: %d session-keyed subject(s) already members of their session ' ...
    '(%s); %d placed by the writer''s participates in (%s)\n'], numel(already), ...
    strjoin(already, ', '), n, strjoin(reshape(cells(:, 1), 1, []), ', '));
testCase.assertGreaterThan(n, 0, 'the fixture has subjects the current path does not place');
part = struct('rows', struct('name', 'main', 'columns', {{'@row', 'child_id', 'parent'}}, ...
    'cells', {cells}), 'spec', spec);
r = ndi.v2.batch(f.where, struct('relations', {{part}}), 'By', 'test');
testCase.assertEmpty(r.refusals, ['placing the subjects: ' refusalText(r)]);
testCase.assertTrue(r.committed, 'placing the subjects');
end

function n = namesAny(docs, edge, targets)
% how many of DOCS name any of TARGETS (ids) by EDGE
n = sum(cellfun(@(p) any(ismember(ndi.v2.edgeIds(p, edge), targets)), docs));
end

function n = timeForms(forms)
% how many of the comparison FORMS are time_references
n = sum(cellfun(@(f) any(strcmp(jsondecode(f).classes, 'time_reference')), forms));
end

function [manipulations, observations] = statementCounts(docs)
% the stage 8 statements of DOCS: manipulations, and observations (the
% current path's other statements are stage 7 assertions)
manipulations = sum(cellfun(@(p) strcmp(className(p), 'manipulation'), docs));
observations = sum(cellfun(@(p) strcmp(className(p), 'observation'), docs));
end

function m = stageEight()
% the options import_V2 gives manipulationDocuments, from the import's spec
% (stage 2 not built: no 'Ids', no suspensions)
spec = jsondecode(fileread(fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), ...
    'import_V2_spec.json')));
m = struct('Preparation', spec.preparation, 'Seeding', spec.seeding, ...
    'Names', ndi.setup.conv.haley.doseNames(spec), ...
    'HandTolerance', reshape(double(spec.transfer_protocol.hand_written_tolerance_seconds), 1, 2));
end

function s = formOf(p, byId, depth)
if strcmp(className(p), 'entity')
    t = ndi.v2.blockOf(p, 'entity', 'entity_type', struct('node', '', 'name', ''));
    if ~isstruct(t)
        t = ndi.v2.blockOf(p, 'entity', 'type', struct('node', '', 'name', ''));
    end
    li = char(ndi.v2.blockOf(p, 'entity', 'local_identifier', ''));
    if isempty(li)
        % a dataset-level entity the current path builds with no
        % local_identifier: named by its name (see the class help)
        li = ['(named) ' char(ndi.v2.blockOf(p, 'entity', 'name', ''))];
    end
    label = sprintf('entity %s %s', termNode(t), li);
    if depth > 0
        s = label;   % an edge to an entity: its type and local_identifier
        return;
    end
end
chain = sort(ndi.v2.classChain(p));
body = p;
drop = {'id', 'document_creation_timestamp', 'version', 'version_reason', 'version_by', ...
    'retracted', 'document_class', 'depends_on', 'files'};
gone = intersect(fieldnames(body), drop);
if ~isempty(gone)
    body = rmfield(body, gone);
end
body = normal(body);
body = withoutSchemaBlanks(body, chain);
edges = {};
dep = {};
if isfield(p, 'depends_on') && ~isempty(p.depends_on)
    dep = p.depends_on;
    if isstruct(dep), dep = num2cell(dep); end
end
for k = 1:numel(dep)
    e = dep{k};
    id = '';
    if isfield(e, 'document_id'), id = char(e.document_id); elseif isfield(e, 'value'), id = char(e.value); end
    if isempty(id)
        continue;
    end
    if isKey(byId, id) && depth < 4
        target = formOf(byId(id), byId, depth + 1);
    elseif isKey(byId, id)
        % past the depth the forms expand to, a target in the set is its
        % own form with its edges named but not followed (bareForm): its
        % id is minted differently by each path (placeholders on the
        % current path, keys on the writer's), so an id here could never
        % match, and the form compares more than the id did
        target = bareForm(byId(id));
    else
        target = ['outside the set: ' id];
    end
    edges{end+1} = [char(e.name) ' -> ' target]; %#ok<AGROW>
end
edges = sort(edges);
s = jsonencode(struct('classes', {chain}, 'fields', body, 'edges', {edges}));
end

function s = bareForm(p)
% the form of P (formOf at depth 1) with each edge named, its target not
% followed: an entity by its type and local_identifier (or name), any
% other document by its classes, fields and edge names
if strcmp(className(p), 'entity')
    s = formOf(p, containers.Map(), 1);
    return;
end
chain = sort(ndi.v2.classChain(p));
body = p;
drop = {'id', 'document_creation_timestamp', 'version', 'version_reason', 'version_by', ...
    'retracted', 'document_class', 'depends_on', 'files'};
gone = intersect(fieldnames(body), drop);
if ~isempty(gone)
    body = rmfield(body, gone);
end
body = withoutSchemaBlanks(normal(body), chain);
edges = {};
dep = {};
if isfield(p, 'depends_on') && ~isempty(p.depends_on)
    dep = p.depends_on;
    if isstruct(dep), dep = num2cell(dep); end
end
for k = 1:numel(dep)
    e = dep{k};
    id = '';
    if isfield(e, 'document_id'), id = char(e.document_id); elseif isfield(e, 'value'), id = char(e.value); end
    if ~isempty(id)
        edges{end+1} = [char(e.name) ' -> (not followed)']; %#ok<AGROW>
    end
end
edges = sort(edges);
s = jsonencode(struct('classes', {chain}, 'fields', body, 'edges', {edges}));
end

function body = withoutSchemaBlanks(body, chain)
% the top-level fields of BODY that hold their class's schema blank_value
% dropped, as an absent field is (see the class help)
f = fieldnames(body);
for k = 1:numel(f)
    [has, blank] = schemaBlank(chain, f{k});
    if has && isequal(body.(f{k}), normal(blank))
        body = rmfield(body, f{k});
    end
end
end

function [has, blank] = schemaBlank(chain, name)
% the blank_value the schema declares for top-level field NAME of a class
% in CHAIN; HAS false when none declares one
persistent blanks
if isempty(blanks)
    blanks = containers.Map();
end
has = false;
blank = [];
for c = 1:numel(chain)
    cls = char(chain{c});
    if ~isKey(blanks, cls)
        file = ndi.v2.schemaFile(getenv('DID_SCHEMA_PATH'), [cls '.json']);
        assert(isfile(file), 'no schema file for class %s (%s)', cls, file);
        s = jsondecode(fileread(file));
        m = struct();
        if isfield(s, 'fields')
            fs = s.fields;
            if isstruct(fs), fs = num2cell(fs); end
            for k = 1:numel(fs)
                if isfield(fs{k}, 'blank_value') && isvarname(char(fs{k}.name))
                    m.(char(fs{k}.name)) = fs{k}.blank_value;
                end
            end
        end
        blanks(cls) = m;
    end
    m = blanks(cls);
    if isfield(m, name)
        has = true;
        blank = m.(name);
        return;
    end
end
end

function v = normal(v)
% terms by node; empty values dropped; fields in name order, so two
% builders' field orders compare equal
if isstruct(v) && isscalar(v)
    f = fieldnames(v);
    if all(ismember({'node', 'name'}, f)) && numel(f) == 2 && ~isempty(strtrim(char(v.node)))
        v = strtrim(char(v.node));
        return;
    end
    out = struct();
    for k = 1:numel(f)
        x = normal(v.(f{k}));
        if isEmptyValue(x)
            continue;
        end
        out.(f{k}) = x;
    end
    v = orderfields(out);
elseif isstruct(v)
    v = arrayfun(@normal, v, 'UniformOutput', false);
elseif iscell(v)
    v = cellfun(@normal, v, 'UniformOutput', false);
elseif isstring(v)
    v = char(v);
end
end

function tf = isEmptyValue(x)
tf = isempty(x) || (isstruct(x) && isscalar(x) && isempty(fieldnames(x))) || ...
    (ischar(x) && isempty(strtrim(x)));
end

function n = termNode(t)
n = '';
if isstruct(t) && isfield(t, 'node')
    n = char(t.node);
end
end

function n = className(p)
n = char(p.document_class.class_name);
end

function [onlyA, onlyB] = multisetDiff(a, b)
% the members of A not matched one-for-one in B, and of B in A
onlyA = {};
used = false(1, numel(b));
for k = 1:numel(a)
    hit = find(~used & strcmp(b, a{k}), 1);
    if isempty(hit)
        onlyA{end+1} = a{k}; %#ok<AGROW>
    else
        used(hit) = true;
    end
end
onlyB = b(~used);
end

function t = refusalText(r)
t = '';
for k = 1:numel(r.refusals)
    x = r.refusals(k);
    t = sprintf('%s\n%s row %d %s: %s', t, x.code, x.row, x.column, x.sentence);
end
end

function [rows, out, listed, spec] = calculationRowsOf(root)
% writerRows over the fixture's C. elegans and E. coli days with stage 2,
% stage 5, stage 9 (the plate windows the encounters reuse) and stages
% 10-11, as writerImport 'Calculations' gives them
specFile = fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), 'import_V2_spec.json');
spec = jsondecode(fileread(specFile));
listed = ndi.setup.conv.haley.import_V2(root, 'Stages', ["sessions", "subjects", "acquisition"], ...
    'Sessions', ["concentration_0001", "ecoli_0001"], 'OutputRoot', fullfile(root, 'haley_V2'), ...
    'Spec', specFile, 'Write', false, 'ReadVideos', false);
% {}: the spec's strains are a cell (jsondecode of entries with different
% fields), which struct() would otherwise spread into a struct array
calc = struct('DataParentDir', root, 'Strains', {spec.strains}, 'Environment', {spec.environment});
if isfield(spec, 'ecoli_patch_layout'), calc.PatchLayout = spec.ecoli_patch_layout; end
[rows, out] = ndi.setup.conv.haley.writerRows(listed.sessions, listed.subjects, ...
    'Strains', spec.strains, 'Recordings', listed.recordings, 'Protocol', spec.transfer_protocol, ...
    'Metadata', spec, 'Epochs', struct('DataParentDir', root, 'Checksums', false, 'ReadVideos', false), ...
    'Observations', struct('Environment', spec.environment), 'Calculations', calc);
end

function [docs, mine] = calculationCurrentPath(root, listed, spec)
% the current path's documents for LISTED's sessions as import_V2 builds
% them for stages 10-11: stage 2 (the software, interpreter and operating
% system, and the probe), each session entity, stages 4-5 (sessionDocuments),
% stage 7 (assertionDocuments: the targets), stage 9 (observationDocuments:
% the plate windows), then geometryDocuments, trackDocuments,
% ecoliDocuments and encounterDocuments; MINE the ids of the stages 10-11
% documents (not their times: those are compared as the edges' targets)
ds = did.ido.unique_id();
meta = ndi.setup.V2.datasetMetadata(spec, ds, 'DatasetId', ds, 'Studies', "exclude");
docs = reshape(meta.documents, 1, []);
run = {'', '', ''};
keys = {'haley_analysis', 'matlab', 'macos'};
for j = 1:3
    if isKey(meta.ids, keys{j}), run{j} = meta.ids(keys{j}); end
end
probe = '';
if isKey(meta.ids, spec.environment.instrument), probe = meta.ids(spec.environment.instrument); end
runArgs = {'SoftwareId', run{1}, 'InterpreterId', run{2}, 'OperatingSystemId', run{3}};
layout = struct([]);
if isfield(spec, 'ecoli_patch_layout'), layout = spec.ecoli_patch_layout; end
lawn = containers.Map();
mine = {};
R = listed.recordings;
for k = 1:height(listed.sessions)
    sid = did.ido.unique_id();
    row = listed.sessions(k, :);
    row.session_id = {sid};
    row.session_doc_id = {sid};
    f = struct('local_identifier', row.local_identifier{1});
    if ~isempty(row.name{1}), f.name = row.name{1}; end
    if ~isempty(row.description{1}), f.notes = row.description{1}; end
    sdocs = ndi.setup.V2.entityDocuments('session', f, struct(), 'SessionId', sid, 'Id', sid);
    built = ndi.setup.conv.haley.sessionDocuments(root, row, listed.subjects, R, ...
        'Checksums', false, 'ReadVideos', false);
    as = ndi.setup.conv.haley.assertionDocuments(row, listed.subjects, built.subjectIds, ...
        'Strains', spec.strains, 'StrainIds', meta.ids);
    ob = ndi.setup.conv.haley.observationDocuments(row, R, built.subjectIds, ...
        'Environment', spec.environment, 'InstrumentId', probe, 'RecordingRefs', built.recordingRefs);
    ge = ndi.setup.conv.haley.geometryDocuments(root, row, R, built.subjectIds, ...
        'TargetIds', as.targetIds, 'RecordingStatements', built.recordingStatements, ...
        'RecordingRefs', built.recordingRefs, runArgs{:}, 'LawnMethodIds', lawn, 'MethodSessionId', ds);
    tr = ndi.setup.conv.haley.trackDocuments(root, row, R, built.subjectIds, 'Geometry', ge.byEpoch, ...
        'RecordingStatements', built.recordingStatements, 'RecordingRefs', built.recordingRefs, runArgs{:});
    ec = ndi.setup.conv.haley.ecoliDocuments(root, row, R, built.subjectIds, ...
        'RecordingStatements', built.recordingStatements, 'RecordingRefs', built.recordingRefs, ...
        runArgs{:}, 'PatchLayout', layout);
    en = ndi.setup.conv.haley.encounterDocuments(root, row, R, built.subjectIds, ...
        'Tracks', tr.byWorm, 'PlateWindows', ob.windows, 'PlateWindowStarts', ob.windowStarts, ...
        'RecordingRefs', built.recordingRefs, runArgs{:});
    calc = [reshape(ge.methodDocuments, 1, []), reshape(ge.documents, 1, []), ...
        reshape(tr.documents, 1, []), reshape(ec.documents, 1, []), reshape(en.documents, 1, [])];
    for j = 1:numel(calc)
        p = ndi.v2.props(calc{j});
        if ~strcmp(className(p), 'time_reference')
            mine{end+1} = ndi.document.idOf(p); %#ok<AGROW>
        end
    end
    docs = [docs, reshape(sdocs, 1, []), reshape(built.documents, 1, []), ...
        reshape(as.documents, 1, []), reshape(ob.documents, 1, []), calc]; %#ok<AGROW>
end
docs = cellfun(@stored, docs, 'UniformOutput', false);
end

function ids = bodiesOf(docs, owners)
% the ids of the data bodies in DOCS owned by a document of OWNERS
ids = {};
for k = 1:numel(docs)
    p = docs{k};
    if any(strcmp(className(p), {'sampled_body', 'opaque_body'})) && ...
            any(ismember(ndi.v2.edgeIds(p, 'owner_id'), owners))
        ids{end+1} = ndi.document.idOf(p); %#ok<AGROW>
    end
end
end

function d = docsWith(docs, ids)
d = docs(cellfun(@(p) any(strcmp(ndi.document.idOf(p), ids)), docs));
end

function f = formsIn(docs, ids)
% the comparison forms of the documents of DOCS with ids IDS, each edge by
% its target's form among all of DOCS
byId = containers.Map();
for k = 1:numel(docs)
    byId(ndi.document.idOf(docs{k})) = docs{k};
end
f = cellfun(@(p) formOf(p, byId, 0), docsWith(docs, ids), 'UniformOutput', false);
f = sort(f);
end

function t = classCensus(docs)
% '<class> <count>' for each class of DOCS
c = cellfun(@className, docs, 'UniformOutput', false);
[u, ~, j] = unique(c);
n = accumarray(j(:), 1);
t = strjoin(arrayfun(@(k) sprintf('%s %d', u{k}, n(k)), 1:numel(u), 'UniformOutput', false), ', ');
end

function [docs, held] = calculationWaiting(docs, mine)
% the stages 10-11 documents of DOCS (ids MINE) that calculationRows lists
% as waiting, by its rules: none waits by its own value. A sampled_body
% with a fill value other than NaN (the nearest-patch tracks' 255 and
% 65535) is written with it (`@fill_value`; Jess Haley, 2026-12-31), and a
% value given inline as a series is '<type> series' columns
% (VH-Lab/NDI-matlab#1561); both are compared. Kept: any document naming
% a held one, and the bodies of all of those.
% HELD: their ids (DOCS is returned unchanged)
own = docsWith(docs, mine);
held = {};
changed = true;
while changed
    changed = false;
    for k = 1:numel(own)
        p = own{k};
        id = ndi.document.idOf(p);
        if any(strcmp(held, id)) || any(strcmp(className(p), {'sampled_body', 'opaque_body'}))
            continue;
        end
        targets = {};
        dep = {};
        if isfield(p, 'depends_on') && ~isempty(p.depends_on)
            dep = p.depends_on;
            if isstruct(dep), dep = num2cell(dep); end
        end
        for j = 1:numel(dep)
            targets = [targets, reshape(ndi.v2.edgeIds(p, char(dep{j}.name)), 1, [])]; %#ok<AGROW>
        end
        if any(ismember(targets, held))
            held{end+1} = id; %#ok<AGROW>
            changed = true;
        end
    end
end
held = unique([held, bodiesOf(own, held)], 'stable');
end

function tf = inlineSeries(p)
% the statement's value cell (its value kind's field) holds a number
% series inline: a numeric leaf with more than one element (counted in the
% denominator: these are compared)
tf = false;
if isExternal(p)
    return;
end
chain = ndi.v2.classChain(p);
for c = reshape(chain, 1, [])
    if isfield(p, c{1}) && hasSeries(p.(c{1}))
        tf = true;
        return;
    end
end
end

function tf = hasSeries(v)
tf = false;
if (isnumeric(v) || islogical(v)) && numel(v) > 1
    tf = true;
elseif isstruct(v)
    for k = 1:numel(v)
        f = fieldnames(v(k));
        for j = 1:numel(f)
            if hasSeries(v(k).(f{j}))
                tf = true;
                return;
            end
        end
    end
elseif iscell(v)
    tf = any(cellfun(@hasSeries, v));
end
end

function [docs, aside] = calculationSetAside(docs, mine, isCurrent)
% the stages 10-11 differences set aside by name (see the test): on the
% bodies of MINE, the descriptive fields the writer's bodies do not write
% and a NaN fill value; on the current path (ISCURRENT), the data_type of
% a statement whose value is in an opaque body
fields = {'compression', 'content_hash', 'hash_algorithm', 'size_bytes', 'notes', ...
    ndi.v2.fieldName('filename'), ndi.v2.fieldName('file_modified'), 'file_name', ...
    'file_creation_timestamp', 'file_modification_timestamp'};
aside = struct('bodies', 0, 'body_fields', 0, 'names', {{}}, 'data_types', 0);
opaqueOwners = {};
for k = 1:numel(docs)
    p = docs{k};
    if ~any(strcmp(ndi.document.idOf(p), mine)) || ...
            ~any(strcmp(className(p), {'sampled_body', 'opaque_body'}))
        continue;
    end
    if strcmp(className(p), 'opaque_body')
        opaqueOwners = [opaqueOwners, reshape(ndi.v2.edgeIds(p, 'owner_id'), 1, [])]; %#ok<AGROW>
    end
    gone = intersect(fieldnames(p), fields);
    if isfield(p, 'fill_value') && strcmpi(strtrim(char(string(p.fill_value))), 'NaN')
        gone{end+1} = 'fill_value'; %#ok<AGROW>
    end
    if ~isempty(gone)
        p = rmfield(p, gone);
        aside.bodies = aside.bodies + 1;
        aside.body_fields = aside.body_fields + numel(gone);
        aside.names = union(aside.names, gone);
    end
    docs{k} = p;
end
if isCurrent
    for k = 1:numel(docs)
        p = docs{k};
        if any(strcmp(ndi.document.idOf(p), opaqueOwners)) && isfield(p, 'data_type') && ...
                ~isEmptyValue(p.data_type)
            docs{k} = rmfield(p, 'data_type');
            aside.data_types = aside.data_types + 1;
        end
    end
end
aside.names = reshape(aside.names, 1, []);
end

function [sessions, S, strains] = fixtureTables()
% one C. elegans day: an assay plate (not filmed, so no transfer time) and its
% patch; an acclimation plate (worms put on at a written time) and its patch;
% the cohort that moved from one to the other; one worm of it. Each row's
% `prep` (subjectList's, stage 8): the assay plate into the cold room and
% out to room temperature at written times; nothing else written (no
% seeding time, so stage 6's patch stays have no time; the acclimation
% plate's growth columns blank, so its pour is placed "before" the
% incubator's start)
c = 'concentration_0001';
sessions = table({c}, {'Concentration, experiment 1'}, {'notebook 3'}, true, {''}, ...
    {'single_density_multi_patch'}, ...
    'VariableNames', {'local_identifier', 'name', 'description', 'include', 'notes', 'study_key'});
ap = 'concentration_assayPlate0011';
acc = 'concentration_acclimationPlate0011';
cohort = [ap '_worms'];
n = 6;
S = table(repmat({c}, n, 1), ...
    {'assay_plate'; 'patch'; 'acclimation_plate'; 'patch'; 'cohort'; 'worm'}, ...
    {ap; [ap '_patch0001']; acc; [acc '_patch0001']; cohort; 'concentration_worm0451'}, ...
    {'Assay Plate 0011'; 'Patch 0001 on Assay Plate 0011'; 'Acclimation Plate 0011'; ...
     'Patch 0001 on Acclimation Plate 0011'; 'Worms on Assay Plate 0011'; 'Worm 0451'}, ...
    {''; 'seeded with OP50'; ''; ''; ''; ''}, ...
    {'material'; 'culture'; 'material'; 'culture'; 'group'; 'organism'}, ...
    {''; ''; ''; ''; 'N2'; 'N2'}, ...
    {''; 'OP50'; ''; 'OP50'; ''; ''}, ...
    false(n, 1), ...
    [false; true; true; true; true; true], ...
    [NaN; 3; NaN; NaN; NaN; NaN], ...
    [10; NaN; NaN; NaN; NaN; NaN], ...
    {''; ''; ''; ''; ''; cohort}, ...
    [11; NaN; NaN; NaN; 11; NaN], ...
    repmat({'concentration'}, n, 1), ...
    {''; ''; ''; ''; acc; ''}, ...
    repmat({''}, n, 1), ...
    [NaT; NaT; datetime(2023, 5, 2, 9, 30, 0); NaT; NaT; NaT], ...
    'VariableNames', {'session', 'kind', 'local_identifier', 'name', 'description', 'type', ...
    'strain', 'bacteria', 'exclude', 'filmed', 'lawn_diameter_mm', 'lawn_spacing_mm', ...
    'cohort', 'plate', 'folder', 'acclimation', 'deprivation', 'worms_placed'});
prep = repmat(blankPrep(), n, 1);
prep(1).cold_room = datetime(2023, 5, 1, 16, 0, 0);
prep(1).room_temp = datetime(2023, 5, 2, 8, 0, 0);
S.prep = prep;
strains = {struct('key', 'OP50', 'name', 'OP50', 'species', ...
               struct('node', 'NCBITaxon:562', 'name', 'Escherichia coli')), ...
           struct('key', 'N2', 'name', 'N2', 'species', ...
               struct('node', 'NCBITaxon:6239', 'name', 'Caenorhabditis elegans'), ...
               'biological_sex', struct('node', 'PATO:0001340', 'name', 'hermaphrodite'))};
end

function p = blankPrep()
% a subject's preparation with nothing written, as subjectList's blankPrep
% (NaT / NaN / '' where the source has nothing)
p = struct('seeded', NaT, 'cold_room', NaT, 'room_temp', NaT, 'room_temp_note', '', ...
    'poured', NaT, 'poured_cold_room', NaT, 'peptone', '', 'peptone_note', '', 'od600', NaN, ...
    'volume_ul', NaN, 'room_temp_by_rule', false, 'seeded_spread_s', 0);
end

function R = noRecordings()
% the recording table (recordingList) of a day with no recordings
R = table('Size', [0 7], 'VariableTypes', {'cell', 'cell', 'cell', 'datetime', 'double', 'cell', 'cell'}, ...
    'VariableNames', {'session', 'kind', 'plate', 'local_start', 'duration', 'file', 'system'});
end

function p = partWith(items, node, timed)
% the relation part whose spec fixes `relation` to NODE, with a time
% (a time_reference_id column) or without as TIMED; [] when none
p = [];
for k = 1:numel(items)
    spec = items{k}.spec;
    at = find(strcmp({spec.fixed.path}, 'relation'), 1);
    hasTime = any(strcmp(items{k}.rows.columns, 'time_reference_id'));
    if ~isempty(at) && strcmp(spec.fixed(at).value.node, node) && hasTime == timed
        p = items{k};
        return;
    end
end
end

function v = column(p, name)
at = find(strcmp(p.rows.columns, name), 1);
assert(~isempty(at), 'no column %s', name);
v = p.rows.cells(:, at);
end

function spec = haleySpec()
% the import's own spec (import_V2_spec.json), as import_V2 reads it
spec = jsondecode(fileread(fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), ...
    'import_V2_spec.json')));
end

function c = asCell(v)
if isempty(v)
    c = {};
elseif iscell(v)
    c = reshape(v, 1, []);
else
    c = num2cell(reshape(v, 1, []));
end
end

function [kept, aside] = withoutWaiting(docs, metaIds)
% the current-path documents writerRows does not make rows of yet (its
% OUT.waiting), found by its rules among the documents datasetMetadata
% built (METAIDS; no other document waits): a standalone value (a chemical, a
% formulation); a dataset-level device (an instrument: the writer keys a
% device by its owning session, and the fixture's subjects hold none); a
% statement or relation with an end among those; an assertion whose value
% has more than one entry
device = ndi.v2.vocabTerm('entity_type', 'device');
deviceNode = char(device.node);
isMeta = cellfun(@(p) any(strcmp(ndi.document.idOf(p), metaIds)), docs);
held = containers.Map();
for k = find(isMeta)
    p = docs{k};
    chain = ndi.v2.classChain(p);
    if strcmp(className(p), 'entity')
        t = ndi.v2.blockOf(p, 'entity', 'type', struct('node', '', 'name', ''));
        if strcmp(termNode(t), deviceNode)
            held(ndi.document.idOf(p)) = true;
        end
    elseif any(strcmp(chain, 'value')) && ~any(strcmp(chain, 'statement'))
        held(ndi.document.idOf(p)) = true;
    end
end
drop = false(1, numel(docs));
for k = find(isMeta)
    p = docs{k};
    if isKey(held, ndi.document.idOf(p))
        drop(k) = true;
        continue;
    end
    chain = ndi.v2.classChain(p);
    if strcmp(className(p), 'directed_relation')
        ends = [reshape(ndi.v2.edgeIds(p, 'child_id'), 1, []), reshape(ndi.v2.edgeIds(p, 'parent_id'), 1, [])];
        drop(k) = any(cellfun(@(e) isKey(held, e), ends));
    elseif any(strcmp(chain, 'statement'))
        e = ndi.v2.edgeIds(p, 'entity_id');
        if any(cellfun(@(x) isKey(held, x), e))
            drop(k) = true;
            continue;
        end
        vk = setdiff(chain, {className(p), 'statement', 'document', 'value', 'data', 'interaction', ...
            'assertion', 'observation', 'manipulation', 'calculation'}, 'stable');
        if isscalar(vk)
            v = ndi.v2.blockOf(p, vk{1}, vk{1}, []);
            drop(k) = numel(v) > 1;
        end
    end
end
aside = docs(drop);
kept = docs(~drop);
end

function [written, keyed] = withoutWriterKeys(written, current)
% the local_identifier of each writer entity whose current-path counterpart
% has none, dropped, and listed: the writer requires one on every entity
% row. A counterpart with none is a dataset-level entity datasetMetadata
% builds without one (its local_identifier is no current-path entity's), or
% a rig device sessionDocuments names only by its system (epochRows gives
% it that name as its local_identifier): a current-path entity of the same
% type, with no local_identifier, whose name is the writer entity's. A
% writer entity whose type, local_identifier and name a current-path entity
% has keeps its local_identifier, and is compared. Not by local_identifier
% alone: the rig device "camera1" (no local_identifier, name camera1) and
% the dataset's instrument (local_identifier camera1, name "Camera 1") are
% two entities of the current path.
known = {};       % the current path's local_identifiers
keyedAs = {};     % '<type node>|<local_identifier>|<name>' of its keyed entities
bareName = {};    % '<type node>|<name>' of its entities with no local_identifier
for k = 1:numel(current)
    if strcmp(className(current{k}), 'entity')
        t = entityTypeNode(current{k});
        li = char(ndi.v2.blockOf(current{k}, 'entity', 'local_identifier', ''));
        name = char(ndi.v2.blockOf(current{k}, 'entity', 'name', ''));
        if ~isempty(li)
            known{end+1} = li; %#ok<AGROW>
            keyedAs{end+1} = [t '|' li '|' name]; %#ok<AGROW>
        else
            bareName{end+1} = [t '|' name]; %#ok<AGROW>
        end
    end
end
keyed = {};
for k = 1:numel(written)
    p = written{k};
    if ~strcmp(className(p), 'entity')
        continue;
    end
    li = char(ndi.v2.blockOf(p, 'entity', 'local_identifier', ''));
    t = entityTypeNode(p);
    name = char(ndi.v2.blockOf(p, 'entity', 'name', ''));
    if isempty(li) || any(strcmp([t '|' li '|' name], keyedAs))
        continue;
    end
    if any(strcmp(li, known)) && ~any(strcmp([t '|' name], bareName))
        continue;
    end
    if isfield(p, 'local_identifier')
        p = rmfield(p, 'local_identifier');
    elseif isfield(p, 'entity') && isfield(p.entity, 'local_identifier')
        p.entity = rmfield(p.entity, 'local_identifier');
    end
    written{k} = p;
    keyed{end+1} = li; %#ok<AGROW>
end
end

function n = entityTypeNode(p)
% the entity's type node ('' when it has none)
t = ndi.v2.blockOf(p, 'entity', 'entity_type', []);
if ~isstruct(t)
    t = ndi.v2.blockOf(p, 'entity', 'type', []);
end
n = '';
if isstruct(t) && isfield(t, 'node')
    n = char(t.node);
end
end

function o = stageFive(root)
% writerRows' 'Epochs' for the fixture: as the current path is built here
o = struct('DataParentDir', root, 'Checksums', true, 'ReadVideos', false);
end

function R = stageFiveRecordings(root)
% the recording table (recordingList's columns) of the fixture's day: the
% acclimation plate filmed on camera1 (a placeholder video, read with
% 'ReadVideos' false) and imaged on the microscope (a real 16-bit TIFF,
% whose header sessionDocuments reads); the files under ROOT/haley
c = 'concentration_0001';
acc = 'concentration_acclimationPlate0011';
vdir = fullfile('celegans', 'foragingConcentration', 'videos', '23-05-02');
idir = fullfile('celegans', 'foragingConcentration', 'images', '23-05-02');
mkdir(fullfile(root, 'haley', vdir));
mkdir(fullfile(root, 'haley', idir));
video = fullfile(vdir, '2023-05-02_10-00-00_1.mp4');
fid = fopen(fullfile(root, 'haley', video), 'w');
fwrite(fid, uint8(1:100));
fclose(fid);
image = fullfile(idir, '0001.tiff');
imwrite(uint16(magic(4)), fullfile(root, 'haley', image));
t = [datetime(2023, 5, 2, 10, 0, 0); datetime(2023, 5, 2, 11, 0, 0)];
t.Format = 'dd-MMM-yyyy HH:mm:ss';
R = table({c; c}, {'behaviour'; 'image'}, {[c '_2023-05-02_10-00-00_1']; 'concentration_image0001'}, ...
    {'camera1'; 'microscope'}, {acc; acc}, {video; image}, {'2023-05-02_10-00-00_1.avi'; 'a.tif'}, ...
    [100; NaN], t, [180; 1], [3; NaN], [60; NaN], {''; ''}, [NaN; NaN], [NaN; NaN], {[]; []}, ...
    {''; 'fluorescence'}, ...
    'VariableNames', {'session', 'kind', 'epoch', 'system', 'plate', 'file', 'source_name', ...
    'size_bytes', 'local_start', 'n_frames', 'frame_rate', 'duration', 'note', 'temp', 'humidity', ...
    'frame_times', 'contrast'});
end

function c = stageFiveCounts(docs)
% the current path's stage 5 documents in DOCS, by kind
epochNode = 'EMPTY:0000383';
device = ndi.v2.vocabTerm('entity_type', 'device');
c = struct('rigs', 0, 'rig_file_formats', 0, 'epochs', 0, 'is_part_of', 0, 'recordings', 0, ...
    'bodies', 0, 'epoch_times', 0, 'session_extents', 0, 'epoch_groups', 0, 'body_fields', 0, ...
    'hashes', 0, 'data_types', 0);
bodyFields = ndi.v2.writer.bodyFieldNames();
epochs = {};
sessionIds = {};
for k = 1:numel(docs)
    p = docs{k};
    if strcmp(className(p), 'entity')
        t = termNode(entityType(p));
        if strcmp(t, epochNode)
            c.epochs = c.epochs + 1;
            epochs{end+1} = ndi.document.idOf(p); %#ok<AGROW>
        elseif strcmp(t, char(device.node))
            c.rigs = c.rigs + 1;
        elseif strcmp(t, 'NCIT:C67447')
            sessionIds{end+1} = ndi.document.idOf(p); %#ok<AGROW>
        end
    end
end
for k = 1:numel(docs)
    p = docs{k};
    switch className(p)
        case 'assertion'
            v = ndi.v2.blockOf(p, 'statement', 'variable', struct('node', ''));
            if strcmp(termNode(v), 'EMPTY:0000548')
                c.rig_file_formats = c.rig_file_formats + 1;
            end
        case 'observation'
            if isExternal(p)
                c.recordings = c.recordings + 1;
                if isfield(p, 'data_type') && ~isEmptyValue(p.data_type)
                    c.data_types = c.data_types + 1;
                end
            end
        case 'opaque_body'
            c.bodies = c.bodies + 1;
            for f = 1:numel(bodyFields)
                if isfield(p, bodyFields{f}) && ~isEmptyValue(p.(bodyFields{f}))
                    c.body_fields = c.body_fields + 1;
                end
            end
            if isfield(p, 'content_hash') && ~isEmptyValue(p.content_hash)
                c.hashes = c.hashes + 1;
            end
        case 'time_reference'
            f = ndi.v2.edgeIds(p, 'frame_id');
            if any(ismember(f, epochs))
                c.epoch_times = c.epoch_times + 1;
            elseif any(ismember(f, sessionIds))
                c.session_extents = c.session_extents + 1;
            end
        case 'directed_relation'
            rel = ndi.v2.blockOf(p, 'directed_relation', 'relation', struct('node', ''));
            child = ndi.v2.edgeIds(p, 'child_id');
            if any(ismember(child, epochs))
                if strcmp(termNode(rel), 'schema:isPartOf')
                    c.is_part_of = c.is_part_of + 1;
                elseif strcmp(termNode(rel), 'RO:0002350')
                    c.epoch_groups = c.epoch_groups + 1;   % an epoch member of a group
                end
            end
    end
end
end

function [docs, aside] = stageFiveSetAside(docs)
% the one stage 5 difference set aside by name (see the class help): a rig
% device's local_identifier taken as its name
device = ndi.v2.vocabTerm('entity_type', 'device');
device = char(device.node);
aside = struct('rigs', 0);
for k = 1:numel(docs)
    p = docs{k};
    if strcmp(className(p), 'entity') && strcmp(termNode(entityType(p)), device) && ...
            isempty(char(ndi.v2.blockOf(p, 'entity', 'local_identifier', '')))
        p.local_identifier = char(ndi.v2.blockOf(p, 'entity', 'name', ''));
        aside.rigs = aside.rigs + 1;
    end
    docs{k} = p;
end
end

function tf = isExternal(p)
% the statement's value is in a data body
tf = isfield(p, 'external') && ~isempty(p.external) && logical(p.external(1));
end

function t = entityType(p)
t = ndi.v2.blockOf(p, 'entity', 'entity_type', struct('node', '', 'name', ''));
if ~isstruct(t)
    t = ndi.v2.blockOf(p, 'entity', 'type', struct('node', '', 'name', ''));
end
end

function out = stageNineCurrentPath(sessions, S, R, env, root)
% the current path's stage 9 for SESSIONS, as import_V2 builds it: each
% session's sessionDocuments (stage 4 and 5: its subjects, epochs and
% recordings' times, the ids observationDocuments names) and then
% observationDocuments with that run's recordingRefs and no probe id. OUT:
% documents (both builders' documents, so every edge has its target) and
% skipped (observationDocuments')
out = struct('documents', {{}}, 'skipped', {{}});
for k = 1:height(sessions)
    sid = did.ido.unique_id();
    row = sessions(k, :);
    row.session_id = {sid};
    row.session_doc_id = {sid};
    built = ndi.setup.conv.haley.sessionDocuments(root, row, S, R, 'Checksums', false, ...
        'ReadVideos', false);
    ob = ndi.setup.conv.haley.observationDocuments(row, R, built.subjectIds, 'Environment', env, ...
        'InstrumentId', '', 'RecordingRefs', built.recordingRefs);
    out.documents = [out.documents, reshape(built.documents, 1, []), reshape(ob.documents, 1, [])];
    out.skipped = [out.skipped, reshape(ob.skipped, 1, [])];
end
out.documents = cellfun(@stored, out.documents, 'UniformOutput', false);
end

function [forms, c] = stageNineForms(docs)
% the comparison forms of the stage 9 statements of DOCS (observations of
% value kind temperature or humidity) and of every time they name, each
% once; C counts them: temperature, humidity, windows (a named time with no
% frame), recording_times (a named time framed by an epoch)
byId = containers.Map();
for k = 1:numel(docs)
    byId(ndi.document.idOf(docs{k})) = docs{k};
end
c = struct('temperature', 0, 'humidity', 0, 'windows', 0, 'recording_times', 0);
forms = {};
named = {};
for k = 1:numel(docs)
    p = docs{k};
    if ~strcmp(className(p), 'observation')
        continue;
    end
    chain = ndi.v2.classChain(p);
    kind = intersect({'temperature', 'humidity'}, chain);
    if isempty(kind)
        continue;
    end
    c.(kind{1}) = c.(kind{1}) + 1;
    forms{end+1} = formOf(p, byId, 0); %#ok<AGROW>
    named = [named, reshape(ndi.v2.edgeIds(p, 'time_reference_id'), 1, [])]; %#ok<AGROW>
end
named = unique(named(~cellfun(@isempty, named)), 'stable');
for k = 1:numel(named)
    if ~isKey(byId, named{k})
        forms{end+1} = ['a named time outside the set: ' named{k}]; %#ok<AGROW>
        continue;
    end
    t = byId(named{k});
    frames = ndi.v2.edgeIds(t, 'frame_id');
    frames = frames(~cellfun(@isempty, frames));
    if isempty(frames)
        c.windows = c.windows + 1;
    elseif isKey(byId, frames{1}) && strcmp(className(byId(frames{1})), 'entity') && ...
            strcmp(termNode(entityType(byId(frames{1}))), 'EMPTY:0000383')
        c.recording_times = c.recording_times + 1;
    end
    forms{end+1} = formOf(t, byId, 0); %#ok<AGROW>
end
forms = sort(forms);
end

function R = stageNineRecordings(root)
% the stage 5 day's recordings (stageFiveRecordings), the probe's readings
% on the acclimation plate's video (21.62 C, 52 %RH: a plate filmed once),
% and two behaviour videos of the assay plate on camera1 with one reading
% (21.5 C, 50 %RH: a plate filmed twice, so a window of its own); the
% placeholder videos under ROOT/haley
R = stageFiveRecordings(root);
behaviour = strcmp(R.kind, 'behaviour');
R.temp(behaviour) = 21.62;
R.humidity(behaviour) = 52;
c = 'concentration_0001';
ap = 'concentration_assayPlate0011';
vdir = fullfile('celegans', 'foragingConcentration', 'videos', '23-05-02');
names = {'2023-05-02_12-00-00_1', '2023-05-02_12-05-00_1'};
t = [datetime(2023, 5, 2, 12, 0, 0); datetime(2023, 5, 2, 12, 5, 0)];
t.Format = R.local_start.Format;
for k = 1:numel(names)
    video = fullfile(vdir, [names{k} '.mp4']);
    fid = fopen(fullfile(root, 'haley', video), 'w');
    fwrite(fid, uint8(1:100));
    fclose(fid);
    more = table({c}, {'behaviour'}, {[c '_' names{k}]}, {'camera1'}, {ap}, {video}, ...
        {[names{k} '.avi']}, 100, t(k), 180, 3, 60, {''}, 21.5, 50, {[]}, {''}, ...
        'VariableNames', R.Properties.VariableNames);
    R = [R; more]; %#ok<AGROW>
end
end
