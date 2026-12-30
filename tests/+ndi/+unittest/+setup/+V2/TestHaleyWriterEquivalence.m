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
%   and local_identifier, any other document by its own comparison form).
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
%       dataset-level entity with none: the writer's entity is compared
%       without it, and an edge to an entity with no local_identifier names
%       it by type and name.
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

    methods
        function db = newDb(testCase, name)
            d = tempname;
            mkdir(d);
            db = did2.database.sqlitedb(fullfile(d, name));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() db.close());
        end
    end
end

% ---------------------------------------------------------------------------

function [docs, metaIds] = currentPath(testCase, sessions, S, R, strains, spec)
% the current import's documents for SESSIONS, built as import_V2 builds them
% (stages 3, 4, 6, 7, 8, and createSession's participation), with random ids;
% with SPEC, stage 2 and stage 3's studies too (datasetMetadata, as
% import_V2's metadata and sessions stages run it), each session
% included_in its study (as ndi.setup.V2 private sessionRecord states it),
% and the strains' ids given to assertionDocuments (import_V2 passes stage
% 2's ids). METAIDS: the ids of the documents datasetMetadata built
root = tempname;
mkdir(root);
testCase.addTeardown(@() rmdir(root, 's'));
docs = {};
strainIds = containers.Map();
studyIds = containers.Map();
if nargin >= 6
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
    built = ndi.setup.conv.haley.sessionDocuments(root, row, S, R, 'Checksums', false, ...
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

function [c, sameTime] = comparable(docs)
% each document's comparison form: class chain, fields and edges with ids
% replaced by what identifies their targets (see the class help). A
% time_reference whose form an earlier one has (one key: see the class
% help) is set aside; SAMETIME counts them
byId = containers.Map();
for k = 1:numel(docs)
    byId(ndi.document.idOf(docs{k})) = docs{k};
end
c = cellfun(@(p) formOf(p, byId, 0), docs, 'UniformOutput', false);
isTime = cellfun(@(p) strcmp(className(p), 'time_reference'), docs);
[~, first] = unique(c, 'stable');
copy = true(1, numel(c));
copy(first) = false;
drop = copy & isTime;
sameTime = sum(drop);
c = sort(c(~drop));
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
    else
        target = ['outside the set: ' id];
    end
    edges{end+1} = [char(e.name) ' -> ' target]; %#ok<AGROW>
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
% has none (a dataset-level entity datasetMetadata builds without one),
% dropped, and listed: the writer requires one on every entity row
known = {};
for k = 1:numel(current)
    if strcmp(className(current{k}), 'entity')
        li = char(ndi.v2.blockOf(current{k}, 'entity', 'local_identifier', ''));
        if ~isempty(li)
            known{end+1} = li; %#ok<AGROW>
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
    if isempty(li) || any(strcmp(li, known))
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
