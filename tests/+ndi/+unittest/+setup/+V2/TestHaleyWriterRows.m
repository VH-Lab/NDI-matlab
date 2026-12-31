classdef TestHaleyWriterRows < matlab.unittest.TestCase
%TESTHALEYWRITERROWS The Haley import's sessions, subjects and assertions through the v2 writer.
%
%   The first slice of VH-Lab/NDI-matlab#1463: ndi.setup.conv.haley.writerRows
%   turns the import's session and subject tables into v2 writer rows, and
%   the writer gives every document an id from its natural key, so
%     - a re-run over the same source writes nothing and finds the same ids
%       ([documents are versioned] (vii), "importers mint stable ids");
%     - a corrected source row writes a new version of the same document,
%       never a second one;
%     - the same rows in another database of the same name mint the same ids.
%   ndi.setup.conv.haley.writerImport previews the fixture and writes the
%   refusal report, sorted by hint (Jess Haley, 2026-12-21, [the writer
%   checks every row against its binding], on VH-Lab/NDI-matlab#1463).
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
        end
    end

    methods (Test)
        function testRowsTranscribeTheImportsSubjectsAndAssertions(testCase)
            [sessions, S, strains] = fixtureTables();
            [rows, out] = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', strains);
            testCase.verifyEqual(out.counts.sessions, 2);
            testCase.verifyEqual(out.counts.subjects, 6);
            % the sessions are dataset-keyed: no session column
            ses = partWith(rows.entities, 'entity_type', 'NCIT:C67447');
            testCase.verifyEqual(column(ses, 'local_identifier'), {'concentration_0001'; 'ecoli_0001'});
            testCase.verifyFalse(any(strcmp(ses.rows.columns, 'session')));
            % a worm (organism) is keyed by the dataset; a plate, a patch and a
            % cohort by their session ([every entity row has a local identifier],
            % [dataset-level entities are keyed by dataset])
            worms = partWith(rows.entities, 'entity_type', 'COB:0000022');
            testCase.verifyEqual(column(worms, 'local_identifier'), {'concentration_worm0451'});
            testCase.verifyFalse(any(strcmp(worms.rows.columns, 'session')));
            material = partWith(rows.entities, 'entity_type', 'BFO:0000040');
            testCase.verifyEqual(sort(column(material, 'local_identifier')), sort({'concentration_assayPlate0011'; ...
                'ecoli_plate0042'; 'ecoli_plate0042_patch0001'}), 'every plate, and a patch of LB alone');
            testCase.verifyEqual(column(material, 'session'), {'concentration_0001'; 'ecoli_0001'; 'ecoli_0001'});
            culture = partWith(rows.entities, 'entity_type', 'OBI:0001876');
            testCase.verifyEqual(column(culture, 'local_identifier'), {'concentration_assayPlate0011_patch0001'});
            testCase.verifyEqual(column(culture, 'notes'), {'seeded with OP50'}, 'description is the notes');
            group = partWith(rows.entities, 'entity_type', 'NCIT:C43359');
            testCase.verifyEqual(column(group, 'local_identifier'), {'concentration_assayPlate0011_worms'});

            % each organism and culture states its session ([every subject
            % states its session]); a plate or a cohort does not
            pin = partWith(rows.relations, 'relation', 'RO:0000056');
            testCase.verifyEqual(column(pin, 'child'), {'concentration_assayPlate0011_patch0001'; ...
                'concentration_worm0451'});
            testCase.verifyEqual(column(pin, 'child_session'), {'concentration_0001'; ''});
            testCase.verifyEqual(column(pin, 'parent'), {'concentration_0001'; 'concentration_0001'});
            testCase.verifyEqual(out.counts.participates_in, 2);

            % stage 7, as assertionDocuments states it
            mt = partWith(rows.statements, 'variable', 'EMPTY:0000354');
            testCase.verifyEqual(column(mt, 'term.node'), {'EMPTY:0000321'; 'NCIT:C96141'}, ...
                'an assay plate, and an E. coli plate a Petri Dish');
            ct = partWith(rows.statements, 'variable', 'EMPTY:0000357');
            testCase.verifyEqual(column(ct, 'entity'), {'concentration_assayPlate0011_patch0001'}, ...
                'only a seeded patch is a bacterial patch');
            testCase.verifyEqual(column(ct, 'entity_session'), {'concentration_0001'});
            sp = partWith(rows.statements, 'variable', 'NCIT:C45293');
            testCase.verifyEqual(column(sp, 'entity'), {'concentration_assayPlate0011_patch0001'; ...
                'concentration_assayPlate0011_worms'}, 'no strain document: the species is stated');
            testCase.verifyEqual(column(sp, 'term.node'), {'NCBITaxon:562'; 'NCBITaxon:6239'});
            testCase.verifyEqual(column(sp, 'distributive'), {''; 'true'}, 'distributive on a cohort');
            sx = partWith(rows.statements, 'variable', 'PATO:0000047');
            testCase.verifyEqual(column(sx, 'entity'), {'concentration_assayPlate0011_worms'});
            testCase.verifyEqual(column(sx, 'term.node'), {'PATO:0001340'});
            lg = partWith(rows.statements, 'valueKind', 'logical');
            testCase.verifyEqual(column(lg, 'variable.node'), {'EMPTY:0000314'; 'NCIT:C91063'});
            % the logical cell is a list in the schema (a series): its one
            % entry goes on the list sheet logical.logical
            testCase.verifyEqual(lg.sheets.name, 'logical.logical');
            testCase.verifyEqual(lg.sheets.cells(:, 1), column(lg, '@row'));
            testCase.verifyEqual(lg.sheets.cells(:, 3), {'false'; 'false'});
            testCase.verifyEqual(column(lg, 'notes'), {'no contrast video'; 'Prepared but not filmed: no video.'}, ...
                'the exclusion carries its day''s note (decision #73)');
            ln = partWith(rows.statements, 'valueKind', 'length');
            testCase.verifyEqual(column(ln, 'variable.node'), {'NCIT:C45786'; 'PATO:0001334'});
            testCase.verifyEqual(column(ln, 'length.source_numeric'), {10; 3});
            testCase.verifyEqual(column(ln, 'length.source_unit.node'), {'om:millimetre'; 'om:millimetre'}, ...
                'the writer converts to metres through the registry');
            testCase.verifyEqual(ln.sheets.name, 'conditions');
            testCase.verifyEqual(ln.sheets.cells(:, 1), column(ln, '@row'), 'one condition per target');
            testCase.verifyEqual(ln.sheets.cells(:, 3), {'EMPTY:0000298'; 'EMPTY:0000298'});
            testCase.verifyEqual(ln.sheets.cells(:, 5), {'EMPTY:0000299'; 'EMPTY:0000299'});
            testCase.verifyEqual(out.counts.term, 6);
            testCase.verifyEqual(out.counts.logical, 2);
            testCase.verifyEqual(out.counts.length, 2);
            testCase.verifyNumElements(out.skipped, 2, 'two subjects with no strain document');
            testCase.verifyEqual(size(out.parts, 2), 2);
            testCase.verifyEqual(size(out.parts, 1), numel(rows.entities) + numel(rows.relations) ...
                + numel(rows.statements), 'the legend names every part');
        end

        function testAKnownStrainIsAnInstanceOfRelation(testCase)
            [sessions, S, strains] = fixtureTables();
            ids = containers.Map({'OP50', 'N2'}, {ndi.ido.unique_id(), ndi.ido.unique_id()});
            [rows, out] = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', strains, 'StrainIds', ids);
            io = partWith(rows.relations, 'relation', 'EMPTY:0000382');
            testCase.verifyEqual(column(io, 'child'), {'concentration_assayPlate0011_patch0001'; ...
                'concentration_assayPlate0011_worms'});
            testCase.verifyEqual(column(io, 'parent_id'), {ids('OP50'); ids('N2')});
            testCase.verifyEqual(column(io, 'distributive'), {''; 'true'});
            testCase.verifyEmpty(partWith(rows.statements, 'variable', 'NCIT:C45293'), ...
                'the species is the strain''s, not repeated (decision #112)');
            testCase.verifyEqual(out.counts.instance_of, 2);
            testCase.verifyEmpty(out.skipped);
        end

        function testAReRunWritesTheSameIdsAndNoDuplicates(testCase)
            testCase.needDatabase();
            db = testCase.newDb('haley.sqlite');
            rows = placeableRows();
            r1 = ndi.v2.batch(db, rows, 'By', 'test');
            testCase.verifyEmpty(r1.refusals);
            testCase.assertTrue(r1.committed);
            n = db.count();
            testCase.verifyEqual(n, numel(r1.per_row), 'one document per row');
            testCase.verifyEqual(r1.outcomes.create, numel(r1.per_row));
            % the same source again: every key found, nothing written
            r2 = ndi.v2.batch(db, rows, 'By', 'test');
            testCase.verifyEmpty(r2.refusals);
            testCase.verifyEqual(r2.outcomes.unchanged, numel(r2.per_row));
            testCase.verifyEqual(r2.outcomes.create, 0);
            testCase.verifyEqual(db.count(), n, 'no duplicates');
            testCase.verifyEqual({r2.per_row.id}, {r1.per_row.id}, 'the same ids');
            testCase.verifyNumElements(db.commits(), 1, 'a re-run that writes nothing records no commit');
        end

        function testACorrectionIsANewVersionOfTheSameDocument(testCase)
            testCase.needDatabase();
            db = testCase.newDb('haley.sqlite');
            [rows, S] = placeableRows();
            r1 = ndi.v2.batch(db, rows);
            testCase.assertTrue(r1.committed);
            n = db.count();
            % the source corrects a worm's name and a patch's description
            S.name{strcmp(S.local_identifier, 'concentration_worm0451')} = 'Worm 451';
            S.description{strcmp(S.local_identifier, 'concentration_assayPlate0011_patch0001')} = 'seeded with OP50 (corrected)';
            rows = placeableRows(S);
            r = ndi.v2.batch(db, rows, 'Preview', true, 'Reason', 'source corrected');
            testCase.verifyEqual(r.outcomes.new_version, 2);
            testCase.verifyEqual(db.count(), n, 'a preview writes nothing');
            r = ndi.v2.batch(db, rows);
            testCase.verifyEqual({r.refusals.code}, {'no reason', 'no reason'}, ...
                'a new version needs a reason');
            testCase.verifyFalse(r.committed);
            r = ndi.v2.batch(db, rows, 'Reason', 'source corrected', 'By', 'test');
            testCase.verifyEmpty(r.refusals);
            testCase.assertTrue(r.committed);
            testCase.verifyEqual(r.outcomes.new_version, 2);
            testCase.verifyEqual(db.count(), n, 'a correction adds no document');
            testCase.verifyEqual({r.per_row.id}, {r1.per_row.id}, 'the same ids');
            worm = r.per_row(strcmp({r.per_row.outcome}, 'new version'));
            for k = 1:numel(worm)
                testCase.verifyEqual(db.currentVersion(worm(k).id), 2);
            end
        end

        function testTheSameRowsInAnotherDatabaseMintTheSameIds(testCase)
            % ids come from the keys, not from chance: the same dataset
            % imported on another machine gets the same ids (writer spec 4.2)
            testCase.needDatabase();
            a = ndi.v2.batch(testCase.newDb('haley.sqlite'), placeableRows());
            b = ndi.v2.batch(testCase.newDb('haley.sqlite'), placeableRows());
            testCase.assertTrue(a.committed && b.committed);
            testCase.verifyEqual({b.per_row.id}, {a.per_row.id});
        end

        function testAPlateIsPlacedByItsSessionAndACohortByItsMembers(testCase)
            % Writer spec Q1/Q5, answered by [time places statements,
            % participation places entities] (Jess Haley, 2026-12-22;
            % VH-Lab/NDI-matlab#1470): a session-keyed entity row writes its
            % `participates in` relation to its session, so the two plates
            % and the patch of LB alone are placed by their rows; a cohort
            % (Group) writes none, and is placed through the memberships the
            % same call writes. These rows hold no `member of` yet (stage 6,
            % a later slice of VH-Lab/NDI-matlab#1463), so the cohort alone
            % is reported, row by row, and nothing is written.
            testCase.needDatabase();
            db = testCase.newDb('haley.sqlite');
            [sessions, S, strains] = fixtureTables();
            rows = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', strains);
            f = [tempname '.md'];
            testCase.addTeardown(@() deleteIf(f));
            [out, r] = ndi.v2.previewReport(db, rows, f);
            testCase.verifyFalse(r.committed);
            testCase.verifyEqual(db.count(), 0, 'a preview writes nothing');
            notPlaced = r.refusals(strcmp({r.refusals.code}, 'not placed'));
            testCase.verifyNumElements(notPlaced, 1, 'the cohort, which has no member of rows yet');
            testCase.verifyEqual(unique({notPlaced.column}), {'session'});
            testCase.verifySubstring(notPlaced(1).sentence, 'members');
            plates = r.per_row(strcmp({r.per_row.label}, 'concentration_assayPlate0011') | ...
                strcmp({r.per_row.label}, 'ecoli_plate0042') | strcmp({r.per_row.label}, 'ecoli_plate0042_patch0001'));
            testCase.verifyNumElements(plates, 3);
            testCase.verifyEqual(cellfun(@numel, {plates.documents}), [2 2 2], ...
                'each plate and the LB patch: the entity and its participates in');
            testCase.verifyEqual(sum([out.groups.count]), numel(r.refusals));
            testCase.verifyTrue(isfile(f));
            testCase.verifySubstring(fileread(f), 'not placed');
        end

        function testMetadataRowsTranscribeDatasetMetadata(testCase)
            % stage 2 and stage 3's studies (VH-Lab/NDI-matlab#1463), from
            % the import's own spec: datasetMetadata's documents as rows
            [sessions, S] = fixtureTables();
            sessions.study_key = {'single_density_multi_patch'; 'patch_density_estimation'};
            spec = haleySpec();
            [rows, out] = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', spec.strains, ...
                'Metadata', spec);
            % the dataset entity, keyed by dataset + local_identifier
            % (builder's choice: 'dataset' when the spec gives none)
            ds = partWith(rows.entities, 'entity_type', node('entity_type', 'dataset'));
            testCase.verifyEqual(column(ds, 'local_identifier'), {'dataset'});
            testCase.verifyFalse(any(strcmp(ds.rows.columns, 'session')), 'dataset-keyed');
            testCase.verifyEqual(ds.sheets.name, ndi.v2.fieldName('global_identifier'));
            % the people by their spec keys, the authors in order with roles
            ppl = partWith(rows.entities, 'entity_type', node('entity_type', 'person'));
            testCase.verifyEqual(sort(column(ppl, 'local_identifier')), ...
                sort({'haley'; 'chen'; 'aoi'; 'chalasani'}));
            au = partWith(rows.relations, 'relation', node('relation', 'has_author'));
            testCase.verifyEqual(column(au, 'child'), repmat({'dataset'}, 4, 1));
            testCase.verifyEqual(column(au, 'parent'), {'haley'; 'chen'; 'aoi'; 'chalasani'});
            testCase.verifyEqual(column(au, 'order'), {0; 1; 2; 3}, 'author order counts from 0');
            testCase.verifyEqual(au.sheets.name, 'roles');
            testCase.verifyGreaterThan(size(au.sheets.cells, 1), 4, 'each author''s CRediT roles');
            % a funding with an award number keeps it as its local_identifier
            fu = partWith(rows.entities, 'entity_type', node('entity_type', 'funding'));
            testCase.verifyTrue(any(strcmp(column(fu, 'local_identifier'), 'R01 MH096881')));
            % the strains are rows, and the subjects are instances of them by
            % local_identifier: real strain ids (#1532's table, stage 7)
            st = partWith(rows.entities, 'entity_type', node('entity_type', 'strain'));
            testCase.verifyTrue(all(ismember({'N2'; 'OP50'}, column(st, 'local_identifier'))));
            io = partWith(rows.relations, 'relation', node('relation', 'instance_of'));
            testCase.verifyEqual(column(io, 'child'), {'concentration_assayPlate0011_patch0001'; ...
                'concentration_assayPlate0011_worms'});
            testCase.verifyEqual(column(io, 'parent'), {'OP50'; 'N2'});
            testCase.verifyEqual(column(io, 'parent_id'), {''; ''});
            % the species is the strain's (decision #112): stated on the
            % strain rows of stage 2, not on the subjects
            sp = partWith(rows.statements, 'variable', 'NCIT:C45293');
            about = column(sp, 'entity');
            testCase.verifyEmpty(intersect(about, S.local_identifier), ...
                'no species is stated on a subject that is an instance of its strain');
            sv = column(sp, 'term.node');
            testCase.verifyEqual(sv(strcmp(about, 'N2')), {'NCBITaxon:6239'});
            testCase.verifyEqual(sv(strcmp(about, 'OP50')), {'NCBITaxon:562'});
            % the studies, each included_in the dataset or its parent study,
            % and each session included_in its study
            studies = numel(asCell(spec.studies));
            sy = partWith(rows.entities, 'entity_type', node('entity_type', 'study'));
            testCase.verifyNumElements(column(sy, 'local_identifier'), studies);
            testCase.verifyEqual(out.counts.studies, studies);
            inc = partWith(rows.relations, 'relation', node('relation', 'included_in'));
            child = column(inc, 'child');
            parent = column(inc, 'parent');
            testCase.verifyEqual(out.counts.study_included_in, studies);
            testCase.verifyEqual(parent(strcmp(child, 'large_single_patch')), {'single_patch_assays'});
            testCase.verifyEqual(parent(strcmp(child, 'single_density_multi_patch')), {'dataset'});
            testCase.verifyEqual(parent(strcmp(child, 'concentration_0001')), {'single_density_multi_patch'});
            testCase.verifyEqual(parent(strcmp(child, 'ecoli_0001')), {'patch_density_estimation'});
            testCase.verifyEqual(out.counts.session_included_in, 2);
            % what waits is listed, with the reason, and counted
            testCase.verifyTrue(all(startsWith(out.waiting, {'stage 2: ', 'stage 3: '})), ...
                strjoin(out.waiting, newline));
            w = strjoin(out.waiting, newline);
            testCase.verifySubstring(w, 'camera_1', 'a dataset-level instrument waits');
            testCase.verifySubstring(w, 'nacl_fisher', 'a chemical waits');
            testCase.verifySubstring(w, 'formulation cholesterol_5', 'a formulation waits');
            testCase.verifySubstring(w, 'entries', 'a value with several entries waits');
            testCase.verifyEqual(out.counts.waiting_metadata, numel(out.waiting) - 1, ...
                'one line per document not transcribed, and one for the seeding suspensions');
            testCase.verifyGreaterThan(out.counts.metadata_statements, 0);
        end

        function testMetadataRowsAreStableAcrossReRuns(testCase)
            % stage 2's ids come from the keys: a re-run finds every one, and
            % another database mints the same ids
            testCase.needDatabase();
            [sessions, S] = fixtureTables();
            sessions = sessions(1, :);
            sessions.study_key = {'single_density_multi_patch'};
            S = S(ismember(S.type, {'organism', 'culture'}), :);
            S.lawn_diameter_mm(:) = NaN;
            spec = haleySpec();
            rows = ndi.setup.conv.haley.writerRows(sessions, S, 'Strains', spec.strains, 'Metadata', spec);
            db = testCase.newDb('haley.sqlite');
            r1 = ndi.v2.batch(db, rows, 'By', 'test');
            testCase.assertEmpty(r1.refusals, refusalText(r1));
            testCase.assertTrue(r1.committed);
            n = db.count();
            r2 = ndi.v2.batch(db, rows, 'By', 'test');
            testCase.verifyEmpty(r2.refusals);
            testCase.verifyEqual(r2.outcomes.unchanged, numel(r2.per_row), 'a re-run writes nothing');
            testCase.verifyEqual(db.count(), n, 'no duplicates');
            testCase.verifyEqual({r2.per_row.id}, {r1.per_row.id}, 'the same ids');
            r3 = ndi.v2.batch(testCase.newDb('haley.sqlite'), rows, 'By', 'test');
            testCase.assertTrue(r3.committed);
            testCase.verifyEqual({r3.per_row.id}, {r1.per_row.id}, 'another database, the same ids');
        end

        function testWriterImportPreviewsTheFixture(testCase)
            % the whole step over TestHaleyRecordings' synthetic source: list
            % the sessions and subjects, build the rows, preview them against
            % an empty database and write the report; nothing is kept
            testCase.needDatabase();
            root = tempname;
            mkdir(root);
            testCase.addTeardown(@() rmdir(root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(root);
            f = fullfile(root, 'out', 'preview.md');
            % stage 8 is off here, so the time rows are stage 6's
            % (testStageEightIsBuiltAndNothingOfItWaits has it on)
            result = ndi.setup.conv.haley.writerImport(root, 'Sessions', "concentration_0001", ...
                'ReportFile', f, 'OutputRoot', fullfile(root, 'haley_V2'), 'ReadVideos', false, ...
                'Manipulations', false);
            testCase.verifyTrue(isfile(f));
            testCase.verifyFalse(result.report.committed);
            testCase.verifyEqual(result.counts.subjects, height(result.subjects));
            testCase.verifyEqual(result.preview.refusals, numel(result.report.refusals));
            testCase.verifyEqual(sum([result.preview.groups.count]), result.preview.refusals, ...
                'every refusal is in one group');
            main = result.report.rows(strcmp({result.report.rows.sheet}, 'main'));
            testCase.verifyGreaterThan(sum([main.rows]), height(result.subjects), ...
                'the denominator: every row previewed');
            testCase.verifyFalse(isfolder(fullfile(root, 'haley_V2', 'concentration')), ...
                'no session folder is written');
            % stage 6 (VH-Lab/NDI-matlab#1463): the recordings were listed, and
            % every relation relationDocuments builds is a row, with its time
            % when it has one
            testCase.verifyGreaterThan(height(result.recordings), 0);
            testCase.verifyGreaterThan(result.counts.member_of + result.counts.contained_in, 0, ...
                'stage 6 was built');
            testCase.verifyLessThanOrEqual(result.counts.time_references, result.counts.timed, ...
                'a time row for every timed relation at most (shared times are one row)');
            testCase.verifyEqual(result.counts.time_references > 0, result.counts.timed > 0);
            % stage 2 and stage 3's studies (writerImport 'Metadata', default
            % true); what is not a row yet is listed, with its stage
            testCase.verifyGreaterThan(result.counts.metadata_entities, 0, 'stage 2 was built');
            testCase.verifyGreaterThan(result.counts.studies, 0, 'the studies were built');
            testCase.verifyTrue(all(startsWith(result.waiting, {'stage 2: ', 'stage 3: '})), ...
                strjoin(result.waiting, newline));
            txt = fileread(f);
            testCase.verifySubstring(txt, '## Denominators');
            testCase.verifySubstring(txt, '## Parts');
        end

        function testStageEightIsBuiltAndNothingOfItWaits(testCase)
            % stage 8 (VH-Lab/NDI-matlab#1463), now that the writer takes a
            % frameless date-time (VH-Lab/NDI-matlab#1531; Q1 of
            % VH-Lab/NDI-matlab#1532, Jess Haley, 2026-12-29: no frame is
            % added): writerImport builds the manipulations as rows, nothing
            % of stage 8 waits (what waits is stage 2's and 3's: writerImport
            % 'Metadata', default true), and nameTimes gives every row that
            % names a time the time row's id
            testCase.needDatabase();
            root = tempname;
            mkdir(root);
            testCase.addTeardown(@() rmdir(root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(root);
            result = ndi.setup.conv.haley.writerImport(root, 'Sessions', "concentration_0001", ...
                'ReportFile', fullfile(root, 'out', 'preview.md'), ...
                'OutputRoot', fullfile(root, 'haley_V2'), 'ReadVideos', false);
            testCase.verifyGreaterThan(result.counts.manipulations, 0, 'stage 8 was built');
            testCase.verifyTrue(all(startsWith(result.waiting, {'stage 2: ', 'stage 3: '})), ...
                ['nothing of stage 8 waits:' newline strjoin(result.waiting, newline)]);
            s8 = stageEightParts(result.rows.statements);
            testCase.assertNotEmpty(s8, 'stage 8 has statement parts');
            n = 0;
            for k = 1:numel(s8)
                if strcmp(s8{k}.spec.className, 'manipulation')
                    n = n + size(s8{k}.rows.cells, 1);
                end
            end
            testCase.verifyEqual(n, result.counts.manipulations, ...
                'every manipulation counted is a row');
            times = {};
            if isfield(result.rows, 'time_references'), times = result.rows.time_references; end
            named = [timeCells(result.rows.statements, 'time_reference_id'), ...
                timeCells(result.rows.relations, 'time_reference_id'), timeCells(times, 'origin_id')];
            testCase.verifyNotEmpty(named, 'stage 6 and 8 rows name times');
            testCase.verifyFalse(any(startsWith(named, '@time:')), ...
                sprintf('every time named has its id:\n%s', strjoin(named(startsWith(named, '@time:')), newline)));
        end

        function testStageEightDosesNameTheirFormulation(testCase)
            % a dose names its formulation by the id stage 2 gives it
            % ('Ids'), as manipulationDocuments' formulation_id; the rows
            % alone, nothing previewed
            root = tempname;
            mkdir(root);
            testCase.addTeardown(@() rmdir(root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(root);
            specFile = fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), 'import_V2_spec.json');
            spec = jsondecode(fileread(specFile));
            listed = ndi.setup.conv.haley.import_V2(root, 'Stages', ["sessions", "subjects", "acquisition"], ...
                'Sessions', "concentration_0001", 'OutputRoot', fullfile(root, 'haley_V2'), ...
                'Spec', specFile, 'Write', false, 'ReadVideos', false);
            ngm = ndi.ido.unique_id();
            m = struct('Preparation', spec.preparation, 'Seeding', spec.seeding, ...
                'Ids', containers.Map({'ngm'}, {ngm}), 'Names', ndi.setup.conv.haley.doseNames(spec), ...
                'HandTolerance', reshape(double(spec.transfer_protocol.hand_written_tolerance_seconds), 1, 2));
            [rows, out] = ndi.setup.conv.haley.writerRows(listed.sessions, listed.subjects, ...
                'Strains', spec.strains, 'Recordings', listed.recordings, ...
                'Protocol', spec.transfer_protocol, 'Manipulations', m);
            doses = {};
            for k = 1:numel(rows.statements)
                p = rows.statements{k};
                if strcmp(p.spec.className, 'manipulation') && strcmp(p.spec.valueKind, 'dose')
                    doses{end+1} = p; %#ok<AGROW>
                end
            end
            testCase.assertNumElements(doses, 1, 'one part of dose manipulations');
            d = doses{1};
            pour = strcmp(column(d, 'variable.node'), 'EMPTY:0000262');
            testCase.verifyGreaterThan(sum(pour), 0, 'the pours of NGM');
            testCase.verifyEqual(column(d, 'formulation_id'), repmat({ngm}, size(pour)), ...
                'every dose here is a pour of NGM, naming its recipe by id');
            testCase.verifyEqual(column(d, 'dose.volume.source_numeric'), repmat({25}, size(pour)), ...
                '25 mL each');
            testCase.verifyTrue(all(pour), 'no suspension is listed, so no seeding dose is built');
            testCase.verifyGreaterThanOrEqual(out.counts.manipulations, numel(pour));
            testCase.verifyTrue(all(startsWith(column(d, 'time_reference_id'), '@time:')), ...
                'each names its time row until nameTimes gives the id');
        end

        function testStageFiveIsBuiltAndMintsTheSameIds(testCase)
            % stage 5 (VH-Lab/NDI-matlab#1463; ndi.setup.conv.haley.epochRows):
            % the rig, the recording epochs (keyed by session +
            % local_identifier, [recording epochs are keyed by session]),
            % their times as separate rows framed by frame + frame_session,
            % and the recordings with @location; previewed in two empty
            % databases, every stage 5 row is accepted and mints the same id
            testCase.needDatabase();
            root = tempname;
            mkdir(root);
            testCase.addTeardown(@() rmdir(root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(root);
            specFile = fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), 'import_V2_spec.json');
            spec = jsondecode(fileread(specFile));
            listed = ndi.setup.conv.haley.import_V2(root, 'Stages', ["sessions", "subjects", "acquisition"], ...
                'Sessions', "concentration_0001", 'OutputRoot', fullfile(root, 'haley_V2'), ...
                'Spec', specFile, 'Write', false, 'ReadVideos', false);
            [rows, out] = ndi.setup.conv.haley.writerRows(listed.sessions, listed.subjects, ...
                'Strains', spec.strains, 'Recordings', listed.recordings, ...
                'Protocol', spec.transfer_protocol, ...
                'Epochs', struct('DataParentDir', root, 'Checksums', false, 'ReadVideos', false));
            R = listed.recordings(strcmp(listed.recordings.session, 'concentration_0001'), :);
            fprintf(['stage 5 DENOMINATOR: %d recording(s) listed for the session; %d epoch row(s), ' ...
                '%d recording row(s), %d rig row(s), %d rig file format row(s), %d time row(s); ' ...
                '%d skipped\n'], height(R), out.counts.epochs, out.counts.recordings, out.counts.rigs, ...
                out.counts.rig_file_formats, out.counts.epoch_times, numel(out.skipped));
            testCase.assertGreaterThan(height(R), 0, 'the fixture lists recordings');
            testCase.verifyGreaterThan(out.counts.epochs, 0, 'stage 5 was built');
            testCase.verifyEqual(out.counts.recordings, out.counts.epochs, 'one recording per epoch');
            testCase.verifyEqual(out.counts.rigs, numel(unique(R.system)), 'a rig per system');
            testCase.verifyEqual(out.counts.rig_file_formats, out.counts.rigs, 'a file format per rig');
            testCase.verifyGreaterThanOrEqual(out.counts.epoch_times, 2 * out.counts.epochs + 1, ...
                'per epoch its UTC start and its own clock; the session''s extent');
            ep = partWith(rows.entities, 'entity_type', 'EMPTY:0000383');
            testCase.assertNotEmpty(ep, 'an epoch part');
            testCase.verifyTrue(all(ismember(column(ep, 'local_identifier'), R.epoch)), ...
                'each epoch is a recording of the table');
            testCase.verifyEqual(unique(column(ep, 'session')), {'concentration_0001'}, ...
                'keyed by its session');
            rec = {};
            for k = 1:numel(rows.statements)
                p = rows.statements{k};
                if any(strcmp(p.rows.columns, '@location'))
                    rec{end+1} = p; %#ok<AGROW>
                end
            end
            testCase.assertNumElements(rec, 1, 'one part of recordings (camera videos)');
            loc = column(rec{1}, '@location');
            testCase.verifyEqual(numel(loc), out.counts.recordings);
            testCase.verifyTrue(all(cellfun(@isfile, loc)), 'each file recorded where it is');
            testCase.verifyEqual(unique(column(rec{1}, '@format')), {'EDAM:format_3997'}, 'MPEG-4');
            testCase.verifyTrue(all(startsWith(column(rec{1}, 'time_reference_id'), '@time:')), ...
                'each names its epoch''s time row until nameTimes gives the id');
            times = rows.time_references;
            testCase.verifyNotEmpty(timeCells(times, 'origin_id'), 'the epochs'' own clocks count from the epoch');
            testCase.verifyTrue(all(startsWith(timeCells(times, 'origin_id'), '@entity:')), ...
                'an origin names its epoch row until nameEpochs gives the id');

            % the same rows in two empty databases: every stage 5 row is
            % accepted, with the same id
            five = out.parts(startsWith(out.parts(:, 2), 'stage 5:'), 1);
            testCase.assertNotEmpty(five);
            ids = cell(1, 2);
            for k = 1:2
                db = testCase.newDb('haley.sqlite');
                named = ndi.setup.conv.haley.nameTimes(db, ndi.setup.conv.haley.nameEpochs(db, rows));
                testCase.verifyFalse(any(startsWith(timeCells(named.time_references, 'origin_id'), '@entity:')));
                r = ndi.v2.batch(db, named, 'Preview', true);
                mine = r.refusals(ismember({r.refusals.part}, five));
                testCase.verifyEmpty(mine, sprintf('stage 5 refusals:\n%s', strjoin(arrayfun(@(x) ...
                    sprintf('%s row %d %s: %s', x.part, x.row, x.column, x.sentence), mine, ...
                    'UniformOutput', false), newline)));
                in5 = ismember({r.per_row.part}, five);
                testCase.verifyEqual(sum(in5), out.counts.epochs + out.counts.recordings + ...
                    out.counts.rigs + out.counts.rig_file_formats + out.counts.epoch_times, ...
                    'every stage 5 row is in the report');
                ids{k} = {r.per_row(in5).id};
                testCase.verifyFalse(any(cellfun(@isempty, ids{k})), 'every stage 5 row has an id');
            end
            testCase.verifyEqual(ids{2}, ids{1}, 'another database, the same ids');

            % writerImport builds stage 5 by default
            result = ndi.setup.conv.haley.writerImport(root, 'Sessions', "concentration_0001", ...
                'ReportFile', fullfile(root, 'out', 'preview.md'), ...
                'OutputRoot', fullfile(root, 'haley_V2'), 'ReadVideos', false, 'Checksums', false, ...
                'Manipulations', false);
            testCase.verifyEqual(result.counts.epochs, out.counts.epochs);
        end

        function testStageNineIsBuiltAndMintsTheSameIds(testCase)
            % stage 9 (VH-Lab/NDI-matlab#1463; ndi.setup.conv.haley.observationRows):
            % each filmed plate's ambient temperature and humidity, the
            % probe's means (`aggregate` Arithmetic Mean, no method), timed
            % by stage 5's row of a single video's time or by a window row
            % of their own; previewed in two empty databases, every stage 9
            % row is accepted and mints the same id. The probe is a stage 2
            % dataset-level device, not a row yet: each row's instrument
            % edge is listed as waiting.
            testCase.needDatabase();
            root = tempname;
            mkdir(root);
            testCase.addTeardown(@() rmdir(root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(root);
            specFile = fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), 'import_V2_spec.json');
            spec = jsondecode(fileread(specFile));
            listed = ndi.setup.conv.haley.import_V2(root, 'Stages', ["sessions", "subjects", "acquisition"], ...
                'Sessions', "concentration_0001", 'OutputRoot', fullfile(root, 'haley_V2'), ...
                'Spec', specFile, 'Write', false, 'ReadVideos', false);
            [rows, out] = ndi.setup.conv.haley.writerRows(listed.sessions, listed.subjects, ...
                'Strains', spec.strains, 'Recordings', listed.recordings, ...
                'Protocol', spec.transfer_protocol, ...
                'Epochs', struct('DataParentDir', root, 'Checksums', false, 'ReadVideos', false), ...
                'Observations', struct('Environment', spec.environment));
            R = listed.recordings(strcmp(listed.recordings.session, 'concentration_0001') & ...
                strcmp(listed.recordings.kind, 'behaviour'), :);
            waiting9 = out.waiting(startsWith(out.waiting, 'stage 9: '));
            fprintf(['stage 9 DENOMINATOR: %d behaviour recording(s) listed for the session; %d ' ...
                'temperature row(s), %d humidity row(s), %d window row(s), %d time(s) named that ' ...
                'were made before; %d skipped by observationDocuments or earlier stages; %d ' ...
                'instrument edge(s) waiting\n'], height(R), out.counts.ambient_temperature, ...
                out.counts.ambient_humidity, out.counts.observation_times, ...
                out.counts.observation_times_shared, numel(out.skipped), numel(waiting9));
            testCase.assertGreaterThan(height(R), 0, 'the fixture lists behaviour recordings');
            testCase.verifyGreaterThan(out.counts.ambient_temperature, 0, 'stage 9 was built');
            testCase.verifyEqual(out.counts.ambient_humidity, out.counts.ambient_temperature, ...
                'each plate''s probe read both');
            testCase.verifyGreaterThan(out.counts.observation_times, 0, ...
                'a plate filmed twice has a window of its own');
            testCase.verifyGreaterThan(out.counts.observation_times_shared, 0, ...
                'a plate filmed once is timed by its video''s stage 5 time row');
            testCase.verifyEqual(numel(waiting9), out.counts.ambient_temperature + ...
                out.counts.ambient_humidity, 'each row''s instrument edge waits');
            obs = {};
            for k = 1:numel(rows.statements)
                p = rows.statements{k};
                if any(strcmp(p.rows.columns, 'temperature.aggregate.node')) || ...
                        any(strcmp(p.rows.columns, 'humidity.aggregate.node'))
                    obs{end+1} = p; %#ok<AGROW>
                end
            end
            testCase.assertNumElements(obs, 2, 'one part of temperatures, one of humidities');
            for k = 1:numel(obs)
                agg = obs{k}.rows.columns(endsWith(obs{k}.rows.columns, '.aggregate.node'));
                testCase.verifyEqual(unique(column(obs{k}, agg{1})), {'NCIT:C53319'}, ...
                    'the mean is the value''s aggregate');
                testCase.verifyFalse(any(startsWith(obs{k}.rows.columns, 'method')), 'no method');
                testCase.verifyTrue(all(startsWith(column(obs{k}, 'time_reference_id'), '@time:')), ...
                    'each names its time row until nameTimes gives the id');
            end

            % the same rows in two empty databases: every stage 9 row is
            % accepted, with the same id
            nine = out.parts(startsWith(out.parts(:, 2), 'stage 9'), 1);
            testCase.assertNotEmpty(nine);
            ids = cell(1, 2);
            for k = 1:2
                db = testCase.newDb('haley.sqlite');
                named = ndi.setup.conv.haley.nameTimes(db, ndi.setup.conv.haley.nameEpochs(db, rows));
                r = ndi.v2.batch(db, named, 'Preview', true);
                mine = r.refusals(ismember({r.refusals.part}, nine));
                testCase.verifyEmpty(mine, sprintf('stage 9 refusals:\n%s', strjoin(arrayfun(@(x) ...
                    sprintf('%s row %d %s: %s', x.part, x.row, x.column, x.sentence), mine, ...
                    'UniformOutput', false), newline)));
                in9 = ismember({r.per_row.part}, nine);
                testCase.verifyEqual(sum(in9), out.counts.ambient_temperature + ...
                    out.counts.ambient_humidity + out.counts.observation_times, ...
                    'every stage 9 row is in the report');
                ids{k} = {r.per_row(in9).id};
                testCase.verifyFalse(any(cellfun(@isempty, ids{k})), 'every stage 9 row has an id');
            end
            testCase.verifyEqual(ids{2}, ids{1}, 'another database, the same ids');

            % writerImport builds stage 9 only when asked (part of it waits)
            args = {'Sessions', "concentration_0001", 'ReportFile', fullfile(root, 'out', 'preview.md'), ...
                'OutputRoot', fullfile(root, 'haley_V2'), 'ReadVideos', false, 'Checksums', false, ...
                'Manipulations', false};
            result = ndi.setup.conv.haley.writerImport(root, args{:});
            testCase.verifyFalse(isfield(result.counts, 'ambient_temperature'), 'off by default');
            result = ndi.setup.conv.haley.writerImport(root, args{:}, 'Observations', true);
            testCase.verifyEqual(result.counts.ambient_temperature, out.counts.ambient_temperature);
            testCase.verifyEqual(sum(startsWith(result.waiting, 'stage 9: ')), numel(waiting9));
        end

        function testWritingNeedsADatabase(testCase)
            root = tempname;
            mkdir(root);
            testCase.addTeardown(@() rmdir(root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(root);
            testCase.verifyError(@() ndi.setup.conv.haley.writerImport(root, 'Preview', false, ...
                'Sessions', "concentration_0001", 'ReportFile', fullfile(root, 'p.md'), ...
                'ReadVideos', false), ...
                'ndi:setup:conv:haley:noWhere');
        end
    end

    methods (Test)
        function testStagesTenAndElevenAreBuiltAndMintTheSameIds(testCase)
            % stages 10-11 (VH-Lab/NDI-matlab#1463; ndi.setup.conv.haley.
            % calculationRows): the coordinate systems, masks, maps, tracks,
            % E. coli images and profiles, and the encounters of a C. elegans
            % day and an E. coli day, as rows. Every document the builders
            % build is a row or waits (listed, with its reason); written
            % into an empty database, every row is accepted; written again,
            % nothing changes and the ids are the same; in a second
            % database, the same ids
            testCase.needDatabase();
            root = tempname;
            mkdir(root);
            testCase.addTeardown(@() rmdir(root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(root);
            [rows, out] = calculationFixtureRows(root);
            c = out.counts;
            denominator = sprintf(['stages 10-11 DENOMINATOR: %d document(s) built by the ' ...
                'builders; rows: %d method(s), %d coordinate system(s), %d calculation(s) ' ...
                '(%d geometry, %d tracks, %d E. coli, %d encounters; %d with @data, %d with ' ...
                '@location); %d new time row(s), %d time(s) named by a stage 5 or 9 row; ' ...
                '%d untimed; %d waiting'], c.calculation_documents, c.calculation_methods, ...
                c.calculation_coordinate_systems, c.calculation_calculations, ...
                c.calculation_geometry, c.calculation_tracks, c.calculation_ecoli, ...
                c.calculation_encounters, c.calculation_data, c.calculation_files, ...
                c.calculation_calculation_times, c.calculation_calculation_times_shared, ...
                c.calculation_untimed, c.calculation_waiting);
            % the waiting reasons, counted, so a message shows what waits
            denominator = sprintf('%s\nwaiting, by reason:\n%s', denominator, ...
                waitingReasons(out.waiting, {out.calculation_labels.label}));
            fprintf('%s\n', denominator);
            fprintf('  waiting: %s\n', out.waiting{startsWith(out.waiting, 'stage 1')});
            testCase.assertGreaterThan(c.calculation_documents, 0, ['the builders built nothing. ' denominator]);
            testCase.verifyGreaterThan(c.calculation_coordinate_systems, 0, denominator);
            testCase.verifyGreaterThan(c.calculation_calculations, 0, denominator);
            testCase.verifyGreaterThan(c.calculation_geometry, 0, denominator);
            testCase.verifyGreaterThan(c.calculation_tracks, 0, denominator);
            testCase.verifyGreaterThan(c.calculation_ecoli, 0, denominator);
            % [a calculation's time is its data's extent]: every row names one
            testCase.verifyEqual(c.calculation_untimed, 0, strjoin(out.calculation_untimed, newline));
            % every document calculationRows labelled is a row, or waits
            labels = {out.calculation_labels.label};
            made = rowLabels(rows);
            waits = cellfun(@(l) any(startsWith(out.waiting, [l ': '])), labels);
            testCase.verifyTrue(all(ismember(labels, made) | waits), ...
                sprintf('%s\nneither a row nor waiting:\n%s', denominator, ...
                strjoin(labels(~ismember(labels, made) & ~waits), newline)));
            testCase.verifyEqual(sum(waits), c.calculation_waiting, denominator);
            % the inline series are rows (VH-Lab/NDI-matlab#1561), and so are
            % the nearest-patch tracks with their fill value (Jess Haley,
            % 2026-12-31: uint8 or uint16 with fill_value 255 or 65535):
            % nothing of stages 10-11 waits
            testCase.verifyEmpty(out.waiting(contains(out.waiting, 'series of')), ...
                strjoin(out.waiting, newline));
            testCase.verifyGreaterThan(c.calculation_encounters, 0, ['the encounters are rows. ' denominator]);
            stage10 = out.waiting(startsWith(out.waiting, {'stage 10', 'stage 11'}));
            testCase.verifyEmpty(stage10, strjoin(stage10, newline));
            testCase.verifyEqual(c.calculation_waiting, 0, denominator);

            ids = cell(1, 2);
            for k = 1:2
                db = testCase.newDb('haley.sqlite');
                [named, naming] = ndi.setup.conv.haley.nameDocuments(db, ndi.setup.conv.haley.nameTimes(db, ...
                    ndi.setup.conv.haley.nameEpochs(db, rows)));
                left = docCells(named);
                % the naming preview's refusals say why a row got no id
                why = '';
                if ~isempty(left) && ~isempty(naming)
                    why = sprintf('\nthe last naming preview refused:\n%s', refusalText(naming));
                end
                testCase.verifyEmpty(left, sprintf('every document named has its id:\n%s%s', ...
                    strjoin(left, newline), why));
                r = ndi.v2.batch(db, named, 'By', 'test');
                testCase.assertEmpty(r.refusals, refusalText(r));
                testCase.assertTrue(r.committed);
                mine = startsWith({r.per_row.label}, {'stage 10', 'stage 11', 'stages 10-11'});
                testCase.verifyEqual(sum(mine), sum(ismember(labels, made)) + ...
                    c.calculation_calculation_times, ['every stages 10-11 row is in the report. ' denominator]);
                ids{k} = {r.per_row(mine).id};
                testCase.verifyFalse(any(cellfun(@isempty, ids{k})), 'every stages 10-11 row has an id');
                if k == 1
                    n = db.count();
                    again = ndi.setup.conv.haley.nameDocuments(db, ndi.setup.conv.haley.nameTimes(db, ...
                        ndi.setup.conv.haley.nameEpochs(db, rows)));
                    r2 = ndi.v2.batch(db, again, 'By', 'test');
                    testCase.verifyEmpty(r2.refusals, refusalText(r2));
                    testCase.verifyEqual(r2.outcomes.unchanged, numel(r2.per_row), 'a re-run writes nothing');
                    testCase.verifyEqual(db.count(), n, 'no duplicates');
                    testCase.verifyEqual({r2.per_row.id}, {r.per_row.id}, 'the same ids');
                end
            end
            testCase.verifyEqual(ids{2}, ids{1}, 'another database, the same ids');
        end

        function testCalculationsNeedStageFive(testCase)
            % 'Calculations' names stage 5's recordings: without 'Epochs' it
            % is an error, never rows that name nothing
            [sessions, S] = fixtureTables();
            testCase.verifyError(@() ndi.setup.conv.haley.writerRows(sessions, S, ...
                'Calculations', struct('DataParentDir', tempdir)), ...
                'ndi:setup:conv:haley:noCalculationSource');
        end
    end

    methods
        function needDatabase(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(ismember('commitBatch', methods('did2.database.sqlitedb')), ...
                'the database has no commitBatch (DID-matlab V2 after the writer)');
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
        function testStageTwelveIsBuiltAndMintsTheSameIds(testCase)
            % stage 12 (VH-Lab/NDI-matlab#1463; ndi.setup.conv.haley.densityRows,
            % writerRows 'Density'): the E. coli fits' groups and their
            % members, the fits, the estimates and their relative densities,
            % and their times. Their sources (the patches, stage 2's run
            % environment, stage 8's seeding doses, stages 10 and 11) are
            % TestHaleyRecordings' fixture in one dataset, stages 6 and 8
            % written by the writer and the stages not on it yet by
            % import_V2 (TestHaleyWriterEquivalence.stageTwelveSources), so
            % the store holds one time per key; the stage 12 rows are
            % written into it (the pick's time row finds the time stages 6
            % and 8 wrote), written again (nothing new, the same ids), and
            % written into a copy of it made before (the same ids)
            testCase.needDatabase();
            f = ndi.unittest.setup.V2.TestHaleyWriterEquivalence.stageTwelveSources(testCase, true);
            d = struct('DataParentDir', f.root);
            d.Built = f.built;
            for k = 1:2:numel(f.args)
                d.(f.args{k}) = f.args{k + 1};
            end
            [rows, out] = ndi.setup.conv.haley.writerRows(f.sessions, f.subjects, 'Density', d);
            mine = stageTwelveRows(rows, out.parts);
            c = out.counts;
            fprintf(['stage 12 DENOMINATOR: %d stage 12 part(s); %d group row(s), %d member of ' ...
                'row(s), %d fit row(s), %d estimate row(s), %d relative density row(s), %d time ' ...
                'row(s); %d waiting, %d skipped\n'], mine.parts, c.density_groups, ...
                c.density_members, c.density_fits, c.density_estimates, ...
                c.density_relative_density, c.density_times, c.waiting_density, numel(out.skipped));
            for k = 1:numel(out.waiting)
                fprintf('  waiting: %s\n', out.waiting{k});
            end
            testCase.assertGreaterThan(mine.parts, 0, 'stage 12 was built');
            testCase.verifyGreaterThan(c.density_groups, 0, 'a group per fit');
            testCase.verifyGreaterThan(c.density_members, 0, 'the patches are members of their groups');
            testCase.verifyGreaterThan(c.density_fits, 0, 'the fits are rows');
            testCase.verifyGreaterThan(c.density_times, 0, 'the fits'' times are rows');
            testCase.verifyEqual(numel(out.waiting), c.waiting_density);
            % an estimate along its encounters is a row (an inline series,
            % VH-Lab/NDI-matlab#1561), and nothing waits for being a series
            testCase.verifyGreaterThan(seriesCells(mine.rows), 0, ...
                'a stage 12 row holds a series value (an estimate along its encounters)');
            testCase.verifyFalse(any(contains(out.waiting, 'numbers in intensity')) || ...
                any(contains(out.waiting, 'numbers in concentration')), strjoin(out.waiting, newline));
            % every calculation row gives its time ([a calculation's time is
            % its data's extent]: a row that gives its time keeps it, and no
            % row reaches `no data extent`)
            for k = 1:numel(mine.rows.statements)
                p = mine.rows.statements{k};
                at = find(strcmp(p.rows.columns, 'time_reference_id'), 1);
                testCase.assertNotEmpty(at, 'each stage 12 calculation part has a time column');
                testCase.verifyFalse(any(cellfun(@(x) isempty(x), p.rows.cells(:, at))), ...
                    'each stage 12 calculation row gives its time');
            end

            copyPath = [tempname '_copy'];
            copyfile(f.path, copyPath);
            testCase.addTeardown(@() rmdir(copyPath, 's'));
            named = ndi.setup.conv.haley.nameCalculations(f.where, ...
                ndi.setup.conv.haley.nameTimes(f.where, mine.rows));
            testCase.verifyFalse(anyToken(named.statements, '@row:'), 'every fit and estimate is named');
            testCase.verifyFalse(anyToken(named.statements, '@time:'), 'every time is named');
            r1 = ndi.v2.batch(f.where, named, 'By', 'test');
            testCase.assertEmpty(r1.refusals, refusalText(r1));
            testCase.assertTrue(r1.committed);
            testCase.verifyEqual(numel(r1.per_row), c.density_groups + c.density_members + ...
                c.density_fits + c.density_estimates + c.density_relative_density + c.density_times, ...
                'every stage 12 row is in the report');
            % one key, one time: the pick's time row finds the one stages 6
            % and 8 wrote, and is not made again
            isTime = startsWith({r1.per_row.part}, 'time_references');
            found = r1.per_row(isTime & strcmp({r1.per_row.outcome}, 'unchanged'));
            testCase.verifyGreaterThan(numel(found), 0, 'a stage 12 time is one stages 6 and 8 wrote');
            testCase.verifyTrue(all(ismember({found.id}, f.heldTimes)), ...
                'the time found is the one stages 6 and 8 wrote');
            % the estimates name their patches' seeding doses (stage 8)
            testCase.verifyGreaterThan(f.seedCount, 0, 'the writer wrote seeding doses');
            testCase.verifyTrue(anyCell(named.statements, 'input_id', f.seedIds), ...
                'a stage 12 estimate names its patch''s seeding dose by the writer''s id');
            again = ndi.setup.conv.haley.nameCalculations(f.where, ...
                ndi.setup.conv.haley.nameTimes(f.where, mine.rows));
            r2 = ndi.v2.batch(f.where, again, 'By', 'test');
            testCase.verifyEmpty(r2.refusals, refusalText(r2));
            testCase.verifyEqual(r2.outcomes.unchanged, numel(r2.per_row), 'a re-run writes nothing');
            testCase.verifyEqual({r2.per_row.id}, {r1.per_row.id}, 'the same ids');
            other = ndi.dataset.dir(copyPath);
            r3 = ndi.v2.batch(other, ndi.setup.conv.haley.nameCalculations(other, ...
                ndi.setup.conv.haley.nameTimes(other, mine.rows)), 'By', 'test');
            testCase.assertTrue(r3.committed, refusalText(r3));
            testCase.verifyEqual({r3.per_row.id}, {r1.per_row.id}, 'another database, the same ids');
        end

        function testStageTwelveInOneCallWithStagesSixAndEight(testCase)
            % stages 6, 8 and 12 in ONE writerRows call ('Recordings',
            % 'Manipulations', 'Density'): one key, one time. A stage 12
            % time with the same cells as a stage 6 or 8 time row (the
            % pick) is not a second row (two rows of one call with one key
            % are refused as duplicates): the stage 12 rows name the stage
            % 6/8 row. An estimate names its patch's seeding dose by its
            % stage 8 row ('@row:<label>', nameCalculations gives the id).
            % The sources of the stages not on the writer yet are imported
            % by import_V2 (TestHaleyWriterEquivalence.stageTwelveSources,
            % nothing written by the writer); the stage 6, 8 and 12 rows
            % are committed together, then again (nothing new, the same ids)
            testCase.needDatabase();
            f = ndi.unittest.setup.V2.TestHaleyWriterEquivalence.stageTwelveSources(testCase, false);
            d = struct('DataParentDir', f.root);
            d.Built = f.built;
            for k = 1:2:numel(f.args)
                d.(f.args{k}) = f.args{k + 1};
            end
            [rows, out] = ndi.setup.conv.haley.writerRows(f.sessions, f.subjects, ...
                'Strains', f.spec.strains, 'IncludeSessions', false, 'Recordings', f.recordings, ...
                'Protocol', f.spec.transfer_protocol, 'Manipulations', f.manipulations, 'Density', d);
            mine = ndi.unittest.setup.V2.TestHaleyWriterEquivalence.partsWhere(rows, out.parts, ...
                @(fld, label) ndi.unittest.setup.V2.TestHaleyWriterEquivalence.stageSixOrEight( ...
                fld, label) || startsWith(label, 'stage 12:'));
            keysOf = timeRowKeys(mine.rows);
            seedLabels = values(out.seedRows);
            seedCells = sum(cellfun(@(x) any(strcmp(x, strcat('@row:', seedLabels))), ...
                inputCells(mine.rows, 'stage 12:')));
            c = out.counts;
            fprintf(['stages 6, 8 and 12 in one call, DENOMINATOR: %d part(s); %d time row(s) in ' ...
                'all (%d distinct key(s)); stage 12: %d new time row(s), %d time(s) that are a ' ...
                'stage 6 or 8 row; %d seeding dose row(s), %d stage 12 input cell(s) naming one; ' ...
                '%d stage 12 waiting\n'], mine.parts, numel(keysOf), numel(unique(keysOf)), ...
                c.density_times, c.density_times_shared, out.seedRows.Count, seedCells, ...
                c.waiting_density);
            testCase.assertGreaterThan(mine.parts, 0, 'stages 6, 8 and 12 were built');
            testCase.assertGreaterThan(numel(keysOf), 0, 'the call has time rows');
            testCase.verifyEqual(numel(unique(keysOf)), numel(keysOf), ...
                'no two time rows of the call have the same key');
            testCase.verifyGreaterThan(c.density_times_shared, 0, ...
                'the pick is a stage 6 or 8 time row, named by stage 12');
            testCase.verifyGreaterThan(out.seedRows.Count, 0, 'stage 8 has seeding doses');
            testCase.verifyGreaterThan(seedCells, 0, ...
                'a stage 12 estimate names its seeding dose''s stage 8 row');

            named = ndi.setup.conv.haley.nameCalculations(f.where, ...
                ndi.setup.conv.haley.nameTimes(f.where, mine.rows));
            testCase.verifyFalse(anyToken(named.statements, '@row:'), 'every statement is named');
            testCase.verifyFalse(anyToken(named.statements, '@time:'), 'every time is named');
            r1 = ndi.v2.batch(f.where, named, 'By', 'test');
            testCase.assertEmpty(r1.refusals, refusalText(r1));
            testCase.assertTrue(r1.committed);
            again = ndi.setup.conv.haley.nameCalculations(f.where, ...
                ndi.setup.conv.haley.nameTimes(f.where, mine.rows));
            r2 = ndi.v2.batch(f.where, again, 'By', 'test');
            testCase.verifyEmpty(r2.refusals, refusalText(r2));
            testCase.verifyEqual(r2.outcomes.unchanged, numel(r2.per_row), 'a re-run writes nothing');
            testCase.verifyEqual({r2.per_row.id}, {r1.per_row.id}, 'the same ids');
        end
    end
end

% ---------------------------------------------------------------------------

function k = timeRowKeys(rows)
% each time row of ROWS as its key: its given cells (not @row), by column
k = {};
if ~isfield(rows, 'time_references')
    return;
end
for p = 1:numel(rows.time_references)
    sh = rows.time_references{p}.rows;
    iRow = strcmp(sh.columns, '@row');
    for i = 1:size(sh.cells, 1)
        given = ~cellfun(@blankCell, sh.cells(i, :)) & ~iRow;
        [cols, o] = sort(sh.columns(given));
        vals = sh.cells(i, given);
        vals = cellfun(@keyCell, vals(o), 'UniformOutput', false);
        k{end+1} = jsonencode(struct('columns', {cols}, 'cells', {vals})); %#ok<AGROW>
    end
end
end

function v = keyCell(v)
if isstring(v)
    v = char(v);
elseif islogical(v) && isscalar(v)
    if v, v = 'true'; else, v = 'false'; end
end
end

function tf = blankCell(v)
tf = isempty(v) || (isstring(v) && all(strlength(v) == 0)) || ...
    (isnumeric(v) && isscalar(v) && isnan(v));
end

function c = inputCells(rows, prefix)
% every input_id cell (main sheet and input_id sheet) of the statement
% parts whose rows are all labelled PREFIX... (densityRows labels each
% row 'stage 12: ...')
c = {};
if ~isfield(rows, 'statements')
    return;
end
for k = 1:numel(rows.statements)
    p = rows.statements{k};
    at = find(strcmp(p.rows.columns, '@row'), 1);
    if isempty(at) || isempty(p.rows.cells) || ...
            ~all(cellfun(@(x) ischar(x) && startsWith(x, prefix), p.rows.cells(:, at)))
        continue;
    end
    sheets = p.rows;
    if isfield(p, 'sheets') && ~isempty(p.sheets)
        sheets = [sheets, reshape(p.sheets(strcmp({p.sheets.name}, 'input_id')), 1, [])]; %#ok<AGROW>
    end
    for s = 1:numel(sheets)
        col = find(strcmp(sheets(s).columns, 'input_id'), 1);
        if ~isempty(col)
            c = [c, reshape(sheets(s).cells(:, col), 1, [])]; %#ok<AGROW>
        end
    end
end
c = c(cellfun(@ischar, c));
end

function n = seriesCells(rows)
% how many main-sheet cells of the statement parts of ROWS hold more than
% one number (a series value in the struct form)
n = 0;
if ~isfield(rows, 'statements')
    return;
end
for k = 1:numel(rows.statements)
    c = rows.statements{k}.rows.cells;
    n = n + sum(cellfun(@(x) isnumeric(x) && numel(x) > 1, c(:)));
end
end

function tf = anyCell(parts, column, values)
% a COLUMN cell of PARTS (main sheet, or that column's sheet) holds one of VALUES
tf = false;
for k = 1:numel(parts)
    sheets = parts{k}.rows;
    if isfield(parts{k}, 'sheets') && ~isempty(parts{k}.sheets)
        sheets = [sheets, reshape(parts{k}.sheets, 1, [])]; %#ok<AGROW>
    end
    for s = 1:numel(sheets)
        at = find(strcmp(sheets(s).columns, column), 1);
        if ~isempty(at) && any(cellfun(@(x) ischar(x) && any(strcmp(x, values)), sheets(s).cells(:, at)))
            tf = true;
            return;
        end
    end
end
end

function mine = stageTwelveRows(rows, legend)
% the parts of ROWS whose writer label (LEGEND, writerRows' OUT.parts)
% starts 'stage 12:', as rows of their own
mine = struct('rows', struct(), 'parts', 0);
for fld = {'entities', 'relations', 'statements', 'time_references'}
    if ~isfield(rows, fld{1})
        continue;
    end
    keep = {};
    for k = 1:numel(rows.(fld{1}))
        name = fld{1};
        if numel(rows.(fld{1})) > 1
            name = sprintf('%s{%d}', fld{1}, k);
        end
        at = find(strcmp(legend(:, 1), name), 1);
        if ~isempty(at) && startsWith(legend{at, 2}, 'stage 12:')
            keep{end+1} = rows.(fld{1}){k}; %#ok<AGROW>
        end
    end
    if ~isempty(keep)
        mine.rows.(fld{1}) = keep;
        mine.parts = mine.parts + numel(keep);
    end
end
end

function tf = anyToken(parts, prefix)
% a cell of PARTS (main sheet or list sheet) holds text starting PREFIX
tf = false;
for k = 1:numel(parts)
    sheets = parts{k}.rows;
    if isfield(parts{k}, 'sheets') && ~isempty(parts{k}.sheets)
        sheets = [sheets, reshape(parts{k}.sheets, 1, [])]; %#ok<AGROW>
    end
    for s = 1:numel(sheets)
        if any(cellfun(@(x) ischar(x) && startsWith(x, prefix), sheets(s).cells(:)))
            tf = true;
            return;
        end
    end
end
end

function [sessions, S, strains] = fixtureTables()
% one C. elegans day (marked include = no, with its note) and one E. coli day
sessions = table({'concentration_0001'; 'ecoli_0001'}, {'Concentration, experiment 1'; 'E. coli, experiment 1'}, ...
    {'notebook 3'; ''}, [false; true], {'no contrast video'; ''}, ...
    'VariableNames', {'local_identifier', 'name', 'description', 'include', 'notes'});
c = 'concentration_0001';
e = 'ecoli_0001';
S = table({c; c; c; c; e; e}, ...
    {'assay_plate'; 'patch'; 'cohort'; 'worm'; 'plate'; 'patch'}, ...
    {'concentration_assayPlate0011'; 'concentration_assayPlate0011_patch0001'; ...
     'concentration_assayPlate0011_worms'; 'concentration_worm0451'; 'ecoli_plate0042'; ...
     'ecoli_plate0042_patch0001'}, ...
    {'Assay Plate 0011'; 'Patch 0001 on Assay Plate 0011'; 'Worms on Assay Plate 0011'; ...
     'Worm 0451'; 'Plate 0042'; 'Patch 0001 on Plate 0042'}, ...
    {''; 'seeded with OP50'; ''; ''; ''; 'LB alone'}, ...
    {'material'; 'culture'; 'group'; 'organism'; 'material'; 'material'}, ...
    {''; ''; 'N2'; 'N2'; ''; ''}, ...
    {''; 'OP50'; ''; ''; ''; ''}, ...
    [true; false; false; false; false; false], ...
    [false; true; true; true; true; true], ...
    [NaN; 3; NaN; NaN; NaN; NaN], ...
    [10; NaN; NaN; NaN; NaN; NaN], ...
    'VariableNames', {'session', 'kind', 'local_identifier', 'name', 'description', 'type', ...
    'strain', 'bacteria', 'exclude', 'filmed', 'lawn_diameter_mm', 'lawn_spacing_mm'});
strains = {struct('key', 'OP50', 'name', 'OP50', 'species', ...
               struct('node', 'NCBITaxon:562', 'name', 'Escherichia coli')), ...
           struct('key', 'N2', 'name', 'N2', 'species', ...
               struct('node', 'NCBITaxon:6239', 'name', 'Caenorhabditis elegans'), ...
               'biological_sex', struct('node', 'PATO:0001340', 'name', 'hermaphrodite'))};
end

function [rows, S] = placeableRows(S)
% the subjects the writer can place today (a worm and a seeded patch: each
% states "participates in" its session), their session and their term
% assertions; no target design (its variables have no binding yet)
[sessions, S0, strains] = fixtureTables();
if nargin < 1
    S = S0(ismember(S0.type, {'organism', 'culture'}), :);
    S.lawn_diameter_mm(:) = NaN;
end
rows = ndi.setup.conv.haley.writerRows(sessions(1, :), S, 'Strains', strains);
end

function p = partWith(items, what, node)
% the part whose spec fixes WHAT (entity_type, relation, variable) to NODE,
% or whose value kind is NODE (WHAT 'valueKind'); [] when none
p = [];
for k = 1:numel(items)
    spec = items{k}.spec;
    if strcmp(what, 'valueKind')
        if strcmp(spec.valueKind, node) && ~any(strcmp({spec.fixed.path}, 'variable'))
            p = items{k};
            return;
        end
        continue;
    end
    at = find(strcmp({spec.fixed.path}, what), 1);
    if ~isempty(at) && strcmp(spec.fixed(at).value.node, node)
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

function s8 = stageEightParts(items)
% the stage 8 statement parts: manipulations, and the observation at the pick
s8 = {};
for k = 1:numel(items)
    if any(strcmp(items{k}.spec.className, {'manipulation', 'observation'}))
        s8{end+1} = items{k}; %#ok<AGROW>
    end
end
end

function c = timeCells(items, name)
% the non-empty cells of column NAME in every part of ITEMS
c = {};
if ~iscell(items)
    items = {items};
end
for k = 1:numel(items)
    at = find(strcmp(items{k}.rows.columns, name), 1);
    if isempty(at)
        continue;
    end
    v = items{k}.rows.cells(:, at);
    v = v(cellfun(@(x) ischar(x) && ~isempty(x), v));
    c = [c, reshape(v, 1, [])]; %#ok<AGROW>
end
end

function deleteIf(f)
if isfile(f)
    delete(f);
end
end

function spec = haleySpec()
% the import's own spec (import_V2_spec.json), as import_V2 reads it
spec = jsondecode(fileread(fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), ...
    'import_V2_spec.json')));
end

function n = node(kind, handle)
t = ndi.v2.vocabTerm(kind, handle);
n = char(t.node);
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

function t = waitingReasons(waiting, labels)
% each reason WAITING gives (an entry is '<label>: <reason>'), with how many
% entries give it, most first
reasons = cell(1, numel(waiting));
for k = 1:numel(waiting)
    w = waiting{k};
    reasons{k} = w;
    for j = 1:numel(labels)
        if startsWith(w, [labels{j} ': '])
            reasons{k} = w(numel(labels{j}) + 3:end);
            break;
        end
    end
end
if isempty(reasons)
    t = '  (none)';
    return;
end
[u, ~, at] = unique(reasons);
n = accumarray(at(:), 1);
[n, o] = sort(n, 'descend');
t = strjoin(arrayfun(@(k) sprintf('  %d x %s', n(k), u{o(k)}), 1:numel(o), ...
    'UniformOutput', false), newline);
end

function t = refusalText(r)
t = '';
for k = 1:numel(r.refusals)
    x = r.refusals(k);
    t = sprintf('%s\n%s row %d %s: %s', t, x.code, x.row, x.column, x.sentence);
end
end

function [rows, out] = calculationFixtureRows(root)
% writerRows over the fixture's C. elegans and E. coli days with stage 2
% (the software rows the calculations name), stage 5 (the recordings they
% take as input), stage 9 (the plate windows the encounters reuse) and
% stages 10-11, with the spec's environment and E. coli
% patch layout, as writerImport 'Calculations' gives them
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

function labels = rowLabels(rows)
% the @row labels of every main row of ROWS' statement, method and
% coordinate system parts
labels = {};
for f = {'statements', 'methods', 'coordinate_systems'}
    if ~isfield(rows, f{1})
        continue;
    end
    for k = 1:numel(rows.(f{1}))
        p = rows.(f{1}){k};
        at = find(strcmp(p.rows.columns, '@row'), 1);
        if ~isempty(at)
            labels = [labels, reshape(p.rows.cells(:, at), 1, [])]; %#ok<AGROW>
        end
    end
end
end

function left = docCells(rows)
% every cell of ROWS still naming a document by its row label ('@doc:')
left = {};
for f = reshape(fieldnames(rows), 1, [])
    for k = 1:numel(rows.(f{1}))
        p = rows.(f{1}){k};
        sheets = p.rows;
        if isfield(p, 'sheets') && ~isempty(p.sheets)
            sheets = [{p.rows}, num2cell(reshape(p.sheets, 1, []))];
        else
            sheets = {sheets};
        end
        for s = 1:numel(sheets)
            c = sheets{s}.cells(:);
            hit = cellfun(@(x) ischar(x) && startsWith(x, '@doc:'), c);
            left = [left, reshape(c(hit), 1, [])]; %#ok<AGROW>
        end
    end
end
end
