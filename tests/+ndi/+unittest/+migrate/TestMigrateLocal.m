classdef TestMigrateLocal < matlab.unittest.TestCase
%TESTMIGRATELOCAL Unit tests for ndi.migrate.local.
%
%   Builds a synthetic NDI session tree on the fly (a directory with
%   a .ndi/ subdirectory holding either a v1 did-sqlite database or a
%   matlabdumbjsondb file set), runs ndi.migrate.local against it, and
%   inspects the resulting sqlite, the backup, the quarantine sidecar,
%   the lock semantics, and the idempotency fast pass.
%
%   Most calls rely on the DEFAULT TargetVersion, 'did_v2' (the only name
%   accepted: [V_eta not kept as an alias]), so these tests run the v2 path:
%   +migrators_j in pass 1 and the second pass.
%
%   Tests run with Validate=false so the test runner does not need a
%   checked-out did-schema tree next to it. The mksqlite gate lives in
%   TestClassSetup; if mksqlite is missing the whole file is skipped.

    properties
        SessionRoot   % char, absolute path to a per-test session tree
    end

    methods (TestClassSetup)
        function gateOnMksqlite(testCase)
            if isempty(which('mksqlite'))
                assumeFail(testCase, ...
                    'mksqlite is not on the MATLAB path; skipping ndi.migrate.local tests.');
            end
        end
    end

    methods (TestMethodSetup)
        function makeFreshSession(testCase)
            testCase.SessionRoot = tempname();
            mkdir(testCase.SessionRoot);
            mkdir(fullfile(testCase.SessionRoot, '.ndi'));
        end
    end

    methods (TestMethodTeardown)
        function cleanupSession(testCase)
            try
                if isfolder(testCase.SessionRoot)
                    rmdir(testCase.SessionRoot, 's');
                end
            catch
            end
        end
    end

    methods (Test)

        function testDefaultTargetIsDidV2(testCase)
            % ndi.migrate.local migrates to the v2 set unless asked otherwise
            % (VH-Lab/NDI-matlab#804). The set is 'did_v2' and its database
            % file did_v2.sqlite ([schema set renamed did_v2], [V2 database
            % file renamed], Jess Haley, 2026-10-25 and 2026-11-01); the v2
            % second pass runs and its report is carried on the result.
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, {jsonencode(makeV1Body('alpha'))});

            result = ndi.migrate.local(testCase.SessionRoot, 'Validate', false);

            [~, name, ext] = fileparts(result.destination);
            verifyEqual(testCase, [name ext], 'did_v2.sqlite');
            verifyTrue(testCase, isfile(fullfile(testCase.SessionRoot, '.ndi', 'did_v2.sqlite')));
            verifyFalse(testCase, isfile(fullfile(testCase.SessionRoot, '.ndi', 'V_eta.sqlite')), ...
                'a new migration wrote the earlier file name');
            % result.secondPass exists on every target, but its reports are
            % [] unless the v2 second pass ran; the strain pass reports
            % its denominator whenever it is handed documents
            verifyNotEmpty(testCase, result.secondPass.strainAssembly, ...
                'the v2 second pass did not run on the default target');
            verifyGreaterThan(testCase, result.secondPass.strainAssembly.documents_inspected, 0);

            % the default is declared, not inferred from a file name
            explicit = ndi.migrate.local(testCase.SessionRoot, 'Validate', false, ...
                'TargetVersion', 'did_v2');
            verifyTrue(testCase, explicit.alreadyMigrated, ...
                'an explicit did_v2 run finds the default run''s did_v2.sqlite');

        end

        function testTheEarlierNameIsRefused(testCase)
            % Decided by Jess Haley, 2026-11-02 [V_eta not kept as an
            % alias]: only 'did_v2' is accepted. The set's earlier name
            % 'V_eta' is an argument error, before anything is read.
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, {jsonencode(makeV1Body('alpha'))});
            verifyError(testCase, @() ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', false, 'TargetVersion', 'V_eta'), ...
                'MATLAB:validators:mustBeMember');
            verifyFalse(testCase, isfile(fullfile(testCase.SessionRoot, '.ndi', 'did_v2.sqlite')), ...
                'a refused V_eta call wrote a database');
        end

        function testAnExistingVetaDatabaseIsStillOpened(testCase)
            % [V2 database file renamed]: NDI still opens an existing
            % V_eta.sqlite. A session migrated before the rename is found
            % by a re-run (which continues it, under its own name) and by
            % the database hierarchy, and no did_v2.sqlite is made beside it.
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, {jsonencode(makeV1Body('alpha'))});
            first = ndi.migrate.local(testCase.SessionRoot, 'Validate', false);
            ndiDir = fullfile(testCase.SessionRoot, '.ndi');
            movefile(first.destination, fullfile(ndiDir, 'V_eta.sqlite'));

            verifyEqual(testCase, ...
                ndi.database.implementations.database.did2sqlite.FILEIN(ndiDir), ...
                fullfile(ndiDir, 'V_eta.sqlite'));
            again = ndi.migrate.local(testCase.SessionRoot, 'Validate', false);
            verifyTrue(testCase, again.alreadyMigrated, ...
                'a re-run did not find the existing V_eta.sqlite');
            [~, name, ext] = fileparts(again.destination);
            verifyEqual(testCase, [name ext], 'V_eta.sqlite');
            verifyFalse(testCase, isfile(fullfile(ndiDir, 'did_v2.sqlite')), ...
                'a re-run made a second database beside the existing one');

            db = ndi.database.fun.opendatabase(ndiDir, 'ref');
            verifyClass(testCase, db, 'ndi.database.implementations.database.did2sqlite');
            verifyEqual(testCase, db.database_filename, fullfile(ndiDir, 'V_eta.sqlite'));
        end

        function testAnyOtherTargetIsRefused(testCase)
            % did_v2 is the only target. Asking for another is an argument
            % error, before anything is read.
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, {jsonencode(makeV1Body('alpha'))});
            verifyError(testCase, @() ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', false, 'TargetVersion', 'V_none'), ...
                'MATLAB:validators:mustBeMember');
        end

        function testMigratesV1SqliteToVEta(testCase)
            % Round-trip a synthetic v1 sqlite store: produces the
            % V_eta sqlite file with one row per source doc.
            bodies = { ...
                jsonencode(makeV1Body('alpha')), ...
                jsonencode(makeV1Body('beta')), ...
                jsonencode(makeV1Body('gamma'))};
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, bodies);

            result = ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', false);

            verifyEqual(testCase, result.summary.total, 3);
            verifyEqual(testCase, result.summary.migrated_count, 3);
            verifyEqual(testCase, result.summary.quarantine_count, 0);
            verifyEqual(testCase, result.source.kind, 'sqlite');
            verifyTrue(testCase, result.wroteDestination);
            verifyFalse(testCase, result.alreadyMigrated);
            verifyTrue(testCase, isfile(result.destination));

            db = did2.database.sqlitedb(result.destination);
            cleanup = onCleanup(@() db.close()); %#ok<NASGU>
            % the 3 documents, the run's `migration` document and its report
            % (Decided by Jess Haley, 2026-11-01 [migration record writer]:
            % NDI writes one record per run)
            % + the tool's software documents the record names by software_id where
            % the schema declares it ([migration record restored], did-schema)
            verifyEqual(testCase, db.count(), 3 + 2 + numel(result.migrationRecord.tool_ids));
            m = db.get(result.migrationRecord.migration_id);
            verifyEqual(testCase, m.className(), 'migration');
            verifyEqual(testCase, char(ndi.v2.blockOf(m.get('method'), 'term', 'node')), ...
                'EDAM:operation_3434');
            report = jsondecode(fileread(db.filePath( ...
                result.migrationRecord.report_id, 'body_data_0')));
            verifyEqual(testCase, report.counts.documents, 3);
            verifyEqual(testCase, report.counts.source_documents, 3);
            verifyEqual(testCase, report.counts.carried_as_v1, 3, ...
                'the three unchanged documents are carried as v1');
            verifyEqual(testCase, result.migrationReport.counts.carried_as_v1, 3);
        end

        function testTwoSessionsWriteOneMigrationRecordEach(testCase)
            % [one migration document per dataset] (Decided by Jess Haley,
            % 2026-11-03, did-schema did_v2_go_forward_class_audit.md): a run
            % with two or more sessions and no dataset writes one `migration`
            % document per session, each pointing at its session with its own
            % report (DID-matlab did2.convert.migrationRecord). It stopped with
            % did2:convert:migrationAnchor until then.
            b3 = makeV1Body('gamma');
            b3.base.session_id = 'aabb1122ccdd3344_7700aabbccddeeff';
            bodies = {jsonencode(makeV1Body('alpha')), jsonencode(makeV1Body('beta')), ...
                jsonencode(b3)};
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, bodies);
            result = ndi.migrate.local(testCase.SessionRoot, 'Validate', false);
            verifyEmpty(testCase, result.quarantine);
            ids = result.migrationRecord.migration_ids;
            verifyNumElements(testCase, ids, 2);
            verifyNumElements(testCase, result.migrationRecord.report_ids, 2);
            verifyNumElements(testCase, result.migrationReport, 2);
            db = did2.database.sqlitedb(result.destination);
            cleanup = onCleanup(@() db.close()); %#ok<NASGU>
            verifyEqual(testCase, db.count(), 3 + 2 * 2 + numel(result.migrationRecord.tool_ids), ...
                'three documents, two migration records and two reports (and the one tool both name)');
            anchors = cell(1, 2);
            for k = 1:2
                m = db.get(ids{k});
                verifyEqual(testCase, m.className(), 'migration');
                ms = m.toStruct();
                report = jsondecode(fileread(db.filePath( ...
                    result.migrationRecord.report_ids{k}, 'body_data_0')));
                if ndi.v2.sessionIsStated()
                    % membership is stated (did-schema [session membership
                    % is stated, not stored]): the record stores no session
                    % edge, and its report names the session it anchors
                    verifyEmpty(testCase, ndi.v2.edgeIds(ms, 'session_id'), ...
                        'a stated-membership migration record stores no session_id edge');
                    anchors{k} = char(report.anchor);
                else
                    anchors{k} = char(ms.depends_on(strcmp({ms.depends_on.name}, 'session_id')).document_id);
                    verifyEqual(testCase, report.anchor, anchors{k});
                end
                verifyEqual(testCase, report.counts.run.source_documents, 3);
            end
            verifyEqual(testCase, sort(anchors), sort({'aabb1122ccdd3344_9900aabbccddeeff', ...
                'aabb1122ccdd3344_7700aabbccddeeff'}));
            docs = arrayfun(@(r) r.counts.documents, result.migrationReport);
            verifyEqual(testCase, sort(docs), [1 2], ...
                'each report counts its own session''s documents');
        end

        function testMigratesDumbJsonDb(testCase)
            % Round-trip a synthetic dumbjsondb store under .ndi.
            ndiDir = fullfile(testCase.SessionRoot, '.ndi');
            writeDumbJsonDoc(ndiDir, 'id_alpha', 0, ...
                jsonencode(makeV1Body('alpha')));
            writeDumbJsonDoc(ndiDir, 'id_beta', 0, ...
                jsonencode(makeV1Body('beta')));

            result = ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', false);

            verifyEqual(testCase, result.source.kind, 'dumbjsondb');
            verifyEqual(testCase, result.summary.migrated_count, 2);
            db = did2.database.sqlitedb(result.destination);
            cleanup = onCleanup(@() db.close()); %#ok<NASGU>
            verifyEqual(testCase, db.count(), 2 + 2 + numel(result.migrationRecord.tool_ids));   % + the migration record (and its tool)
        end

        function testBackupCreatedByDefault(testCase)
            % Backup option defaults to true and copies .ndi/ to
            % <path>/.v1-backup/ before migrating.
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, {jsonencode(makeV1Body('alpha'))});

            result = ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', false);

            verifyTrue(testCase, result.backup.created);
            verifyTrue(testCase, isfolder(result.backup.path));
            verifyTrue(testCase, isfile(fullfile(result.backup.path, ...
                'did-sqlite.sqlite')));
        end

        function testBackupSkippedWhenDisabled(testCase)
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, {jsonencode(makeV1Body('alpha'))});

            result = ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', false, 'Backup', false);

            verifyFalse(testCase, result.backup.created);
            verifyFalse(testCase, isfolder(result.backup.path));
        end

        function testDryRunWritesNothing(testCase)
            % DryRun must not touch the V_eta file, the backup,
            % or the quarantine sidecar.
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, {jsonencode(makeV1Body('alpha'))});

            result = ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', false, 'DryRun', true);

            verifyTrue(testCase, result.dryRun);
            verifyFalse(testCase, result.wroteDestination);
            verifyFalse(testCase, isfile(result.destination));
            verifyFalse(testCase, isfolder(result.backup.path));
            verifyEqual(testCase, result.summary.migrated_count, 1);
        end

        function testIdempotentSecondRunIsFastPass(testCase)
            % After a successful migration, re-running uses the
            % V_eta file as the source (alreadyMigrated=true) and
            % does not re-write it or re-create the backup.
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, {jsonencode(makeV1Body('alpha'))});

            first = ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', false);
            verifyTrue(testCase, first.wroteDestination);

            second = ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', false);
            verifyTrue(testCase, second.alreadyMigrated);
            verifyFalse(testCase, second.wroteDestination);
            verifyFalse(testCase, second.backup.created);
            % the document and the first run's migration record and report
            % (and its tool's documents, [migration record restored])
            verifyEqual(testCase, second.summary.migrated_count, ...
                1 + 2 + numel(first.migrationRecord.tool_ids));
        end

        function testQuarantineWrittenForMalformedDoc(testCase)
            % One good body + one malformed body: the migrated count
            % is 1, the quarantine count is 1, and the sidecar file
            % is written next to the V_eta sqlite.
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, ...
                {jsonencode(makeV1Body('alpha')), 'not json {'});

            result = ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', false);

            verifyEqual(testCase, result.summary.total, 2);
            verifyEqual(testCase, result.summary.migrated_count, 1);
            verifyEqual(testCase, result.summary.quarantine_count, 1);
            verifyTrue(testCase, isfile(result.quarantineFile));

            text = fileread(result.quarantineFile);
            decoded = jsondecode(text);
            verifyEqual(testCase, numel(decoded), 1);
        end

        function testContinueOnErrorFalseRaisesAfterQuarantine(testCase)
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, ...
                {jsonencode(makeV1Body('alpha')), 'not json {'});

            verifyError(testCase, ...
                @() ndi.migrate.local(testCase.SessionRoot, ...
                    'Validate', false, 'ContinueOnError', false), ...
                'NDI:migrate:hadQuarantine');
        end

        function testLockHeldRejectsConcurrentRun(testCase)
            % A pre-existing lock file simulates a concurrent run;
            % the second call must error with NDI:migrate:locked.
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, {jsonencode(makeV1Body('alpha'))});
            lockFile = fullfile(testCase.SessionRoot, '.ndi', '.migrate.lock');
            fid = fopen(lockFile, 'w'); fclose(fid);

            verifyError(testCase, ...
                @() ndi.migrate.local(testCase.SessionRoot, ...
                    'Validate', false), ...
                'NDI:migrate:locked');
        end

        function testLockReleasedAfterRun(testCase)
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, {jsonencode(makeV1Body('alpha'))});

            ndi.migrate.local(testCase.SessionRoot, 'Validate', false);

            lockFile = fullfile(testCase.SessionRoot, '.ndi', '.migrate.lock');
            verifyFalse(testCase, isfile(lockFile));
        end

        function testBadPathErrors(testCase)
            verifyError(testCase, ...
                @() ndi.migrate.local('/this/path/should/not/exist'), ...
                'NDI:migrate:badPath');
        end

        function testNoNdiDirErrors(testCase)
            emptyRoot = tempname();
            mkdir(emptyRoot);
            cleanup = onCleanup(@() rmdir(emptyRoot, 's')); %#ok<NASGU>
            verifyError(testCase, ...
                @() ndi.migrate.local(emptyRoot), ...
                'NDI:migrate:noNdiDir');
        end

        function testNoV1SourceErrors(testCase)
            % .ndi exists but contains nothing recognizable.
            verifyError(testCase, ...
                @() ndi.migrate.local(testCase.SessionRoot), ...
                'NDI:migrate:noV1Source');
        end

        function testReferencesReported(testCase)
            % depends_on edge pointing at a non-existent id surfaces
            % as an orphan in the references report (no quarantine).
            %
            % The batch carries its `session` document, as a real session
            % directory does (ndi.session.dir persists one on first open). On
            % did-schema #88 base.session_id is a `session_id` EDGE to the
            % session entity, whose base.id IS the session id
            % (V_eta_relation_inheritance_plan.md item 4), so every document
            % carries one more edge -- and without the session document every
            % one of them would be an orphan. The ONE orphan is the parent_id.
            %
            % The `session` document is migrated by DID-matlab's session
            % migrator, which builds an `entity` with did2.build, so this test
            % needs a V_eta schema set; without one that document is
            % quarantined (did2:schema:missingClass) and two of three migrate.
            % test-eta-migrate-e2e.yml runs this class with the schema.
            testCase.assumeTrue(~isempty(which('did2.schema.cache')) && ...
                did2.schema.cache.shared().hasClass('entity'), ...
                'no V_eta schema set (did-schema #88, `entity`) where did2.schema.cache looks');
            session = makeV1Session();
            good = makeV1Body('alpha');
            orphan = makeV1Body('beta');
            orphan.depends_on = struct( ...
                'name',  'parent_id', ...
                'value', 'deadbeefdeadbeef_0000111122223333');
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, {jsonencode(session), jsonencode(good), ...
                jsonencode(orphan)});

            result = ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', false);

            verifyEqual(testCase, result.summary.migrated_count, 3);
            verifyEqual(testCase, result.references.orphan_count, 1);
            % The two projectvar documents have no migrator and no step changes
            % them, so they are carried as v1 documents, stamped 'did_v1'
            % (Decided by Jess Haley, 2026-10-24 [passthrough stays v1: how]):
            % a v1 body records its session in the base.session_id FIELD, not
            % as an edge.
            verifyEqual(testCase, result.summary.carried_as_v1, 2);
            % no v2 document stores its session (ndi.v2.sessionIsStated:
            % did-schema [session membership is stated, not stored], Jess
            % Haley, 2026-11-30), so no session_id edge is examined
            verifyTrue(testCase, ndi.v2.sessionIsStated(), ...
                'the loaded schema states session membership');
            % + the migration record's own edge: its report's owner_id
            % [migration record restored] (did-schema, Jess Haley, 2026-12-11):
            % where the record names its tool, the record's entity_id and
            % software_id edges and the version assertion's entity_id edge
            toolEdges = 0;
            if ~isempty(result.migrationRecord.tool_ids)
                toolEdges = 2 + numel(result.migrationRecord.tool_ids) - 1;
            end
            verifyEqual(testCase, result.references.edges_examined, ...
                1 + 1 + toolEdges);
        end

        % ---- the final v1 stamp ([passthrough stays v1: how]) --------------
        % Decided by Jess Haley, 2026-10-24 [passthrough stays v1] and
        % [passthrough stays v1: how], 2026-10-25 [document stamps]: a v1
        % document no migrator or pass changes stays a v1 document, judged at
        % the end of ndi.migrate.local, stamped 'did_v1', stored without V_eta
        % validation and counted.

        function testAnUnchangedDocumentIsCarriedAsItsV1Source(testCase)
            alpha = makeV1Body('alpha');      % projectvar: no migrator, no pass
            % a document pass 1 changes: a v1 subject, converted to an entity
            filt = makeV1Changed('lowpass');
            srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
            buildV1Sqlite(srcSqlite, {jsonencode(alpha), jsonencode(filt)});

            result = ndi.migrate.local(testCase.SessionRoot, 'Validate', false);

            % where the migration states a subject's session, the subject
            % migrator also writes its "participates in" relation ([every
            % subject states its session], Jess Haley, 2026-12-11)
            pin = double(ndi.v2.sessionIsStated() && did2.convert.writesParticipation());
            verifyEqual(testCase, result.summary.quarantine_count, 0);
            verifyEqual(testCase, result.summary.migrated_count, 2 + pin);
            % the summary reports the count carried as v1, denominator first
            verifyEqual(testCase, result.summary.carried_as_v1, 1);
            verifyEqual(testCase, result.carriedAsV1.documents_inspected, 2 + pin);
            verifyEqual(testCase, result.carriedAsV1.passed_through_pass_one, 1);
            verifyEqual(testCase, result.carriedAsV1.carried_as_v1, 1);
            verifyEqual(testCase, {result.carriedAsV1.carried_by_class.class_name}, {'projectvar'});

            db = did2.database.sqlitedb(result.destination);
            cleanup = onCleanup(@() db.close()); %#ok<NASGU>
            [nV1, nTotal] = db.countV1();
            verifyEqual(testCase, [nV1, nTotal], ...
                [1, 2 + pin + 2 + numel(result.migrationRecord.tool_ids)]);   % + the migration record (and its tool)

            % the unchanged document IS its v1 source, plus the stamp
            expected = jsondecode(jsonencode(alpha));
            expected.document_class.schema_version = 'did_v1';
            got = db.get(ndi.document.idOf(alpha)).toStruct();
            verifyTrue(testCase, isequaln(got, expected), ...
                'an unchanged document must be stored as its v1 source stamped did_v1');

            % the migrated document keeps its v2 stamp and its migrated shape
            gotF = db.get(ndi.document.idOf(filt)).toStruct();
            verifyEqual(testCase, gotF.document_class.schema_version, did2.schema.v2Stamp());
            verifyEqual(testCase, gotF.document_class.class_name, 'entity');
            verifyEqual(testCase, ndi.v2.blockOf(gotF, 'entity', 'local_identifier'), 'lowpass');
        end

        function testCarryUnchangedAsV1ReportsEveryOutcome(testCase)
            % The step on its own: one record carried, one changed after
            % pass 1, one absent at the end, one past the sources.
            a = makeV1Body('alpha');
            b = makeV1Body('beta');
            c = makeV1Body('gamma');
            r = did2.convert.v1_to_v2({a, b, c}, 'Validate', false);
            verifyEqual(testCase, numel(r.passthrough), 3);
            docs = r.migrated;
            % beta changed by a later step
            sb = docs{2}.toStruct();
            sb.projectvar.description = 'changed later';
            docs{2} = did2.document(sb);
            % gamma removed by a later step
            docs(3) = [];
            rec = r.passthrough;
            rec(end+1) = rec(1);
            rec(end).input_index = 99;   % a transient body, not a source
            [out, rep] = ndi.migrate.internal.carryUnchangedAsV1(docs, rec, {a, b, c});
            verifyEqual(testCase, rep.documents_inspected, 2);
            verifyEqual(testCase, rep.passed_through_pass_one, 4);
            verifyEqual(testCase, rep.carried_as_v1, 1);
            verifyEqual(testCase, rep.changed_after_pass_one, 1);
            verifyEqual(testCase, rep.absent_at_end, 1);
            verifyEqual(testCase, rep.not_a_source, 1);
            verifyEqual(testCase, {rep.changed_by_class.class_name}, {'projectvar'});
            verifyEqual(testCase, [rep.changed_by_class.count], 1);
            verifyEqual(testCase, {rep.absent_by_class.class_name}, {'projectvar'});
            verifyEqual(testCase, rep.carried_as_v1 + rep.changed_after_pass_one ...
                + rep.absent_at_end + rep.not_a_source + rep.source_unreadable ...
                + rep.source_id_mismatch, rep.passed_through_pass_one);
            expected = a;
            expected.document_class.schema_version = 'did_v1';
            verifyTrue(testCase, isequaln(out{1}.toStruct(), expected));
            % beta was carried whole by pass 1 (carry-162), so it is a v1
            % document whether or not this step carries it again
            verifyEqual(testCase, out{2}.toStruct().document_class.schema_version, 'did_v1');
        end

        function testCarryUnchangedAsV1CountsSecondPassRows(testCase)
            % [carry register] (Jess Haley, 2026-10-26): a carried document a
            % second-pass step named is counted under the register row its
            % reason cites; the rest are counted apart, and the two sum to
            % carried_as_v1. A row for a document that is not carried counts
            % nowhere; the first row named for an id wins.
            a = makeV1Body('alpha');
            b = makeV1Body('beta');
            r = did2.convert.v1_to_v2({a, b}, 'Validate', false);
            rows = struct('id', {ndi.document.idOf(a), ndi.document.idOf(a), 'not-a-document'}, ...
                'row', {'carry-080', 'carry-083', 'carry-088'});
            [~, rep] = ndi.migrate.internal.carryUnchangedAsV1(r.migrated, ...
                r.passthrough, {a, b}, rows);
            verifyEqual(testCase, rep.carried_as_v1, 2);
            verifyEqual(testCase, rep.carried_with_second_pass_row, 1);
            verifyEqual(testCase, rep.carried_without_second_pass_row, 1);
            verifyEqual(testCase, {rep.carried_by_row.row}, {'carry-080'});
            verifyEqual(testCase, [rep.carried_by_row.count], 1);
            % without rows: nothing is attributed
            [~, rep0] = ndi.migrate.internal.carryUnchangedAsV1(r.migrated, ...
                r.passthrough, {a, b});
            verifyEqual(testCase, rep0.carried_with_second_pass_row, 0);
            verifyEqual(testCase, rep0.carried_without_second_pass_row, 2);
            verifyEmpty(testCase, rep0.carried_by_row);
        end

        function testACameraRecordingCarriedAtTheEndCountsUnderCarry205(testCase)
            % [camera recordings carried until a dataset holds them] (Jess
            % Haley, 2026-12-10; did-schema#527): a v1
            % daqreader_image_epochdata_ingested stored as its v1 source at
            % the end of the batch, which no second-pass step named, is
            % counted under carry-205; another class with no row is not.
            a = makeV1Body('alpha');
            b = makeV1Body('beta');
            r = did2.convert.v1_to_v2({a, b}, 'Validate', false);
            cam = a;
            cam.document_class.class_name = 'daqreader_image_epochdata_ingested';
            [~, rep] = ndi.migrate.internal.carryUnchangedAsV1(r.migrated, ...
                r.passthrough, {cam, b});
            verifyEqual(testCase, rep.carried_as_v1, 2);
            verifyEqual(testCase, rep.carried_with_class_row, 1);
            verifyEqual(testCase, rep.carried_without_second_pass_row, 1);
            verifyEqual(testCase, rep.carried_with_second_pass_row, 0);
            verifyEqual(testCase, {rep.carried_by_row.row}, {'carry-205'});
            verifyEqual(testCase, [rep.carried_by_row.count], 1);
            % a second-pass row named for the same document wins over the class row
            rows = struct('id', {a.base.id}, 'row', {'carry-080'});
            [~, rep2] = ndi.migrate.internal.carryUnchangedAsV1(r.migrated, ...
                r.passthrough, {cam, b}, rows);
            verifyEqual(testCase, rep2.carried_with_second_pass_row, 1);
            verifyEqual(testCase, rep2.carried_with_class_row, 0);
            verifyEqual(testCase, {rep2.carried_by_row.row}, {'carry-080'});
        end

        function testADependentOfACarriedDocumentCountsUnderCarry064(testCase)
            % [dependents of a carried document carry] (Jess Haley,
            % 2026-10-26): a record whose `dependency` is itself carried as
            % v1 counts under carry-064; one whose dependency converted (or
            % is absent) keeps its own row.
            a = makeV1Body('alpha');
            b = makeV1Body('beta');
            r = did2.convert.v1_to_v2({a, b}, 'Validate', false);
            rows = struct('id', {ndi.document.idOf(a), ndi.document.idOf(b)}, ...
                'row', {'carry-096', 'carry-096'}, ...
                'dependency', {ndi.document.idOf(b), 'not-a-document'});
            [~, rep] = ndi.migrate.internal.carryUnchangedAsV1(r.migrated, ...
                r.passthrough, {a, b}, rows);
            verifyEqual(testCase, rep.carried_with_second_pass_row, 2);
            got = containers.Map({rep.carried_by_row.row}, {rep.carried_by_row.count});
            verifyEqual(testCase, got('carry-064'), 1);
            verifyEqual(testCase, got('carry-096'), 1);
        end

        function testCarryRowOfReadsTheFirstTag(testCase)
            verifyEqual(testCase, ndi.migrate.internal.carryRowOf( ...
                '[carry-080] unplaced (carried as v1): x'), 'carry-080');
            verifyEqual(testCase, ndi.migrate.internal.carryRowOf( ...
                "a: [carry-092] cannot place y [carry-064]"), 'carry-092');
            verifyEqual(testCase, ndi.migrate.internal.carryRowOf('no tag'), '');
            verifyEqual(testCase, ndi.migrate.internal.carryRowOf(''), '');
        end
    end
end

% ---- helpers --------------------------------------------------------------

function body = makeV1Changed(name)
% a did_v1 document pass 1 changes: a v1 `subject` (NDI's template,
% subject.json), which DID-matlab's subject migrator converts to one v2
% `entity`, id preserved. (It was a class no migrator names whose
% image_stack_parameters block the superclass pass reshaped; that pass and the
% identity fallback are deleted, DID-matlab #351.)
body = makeV1Body(name);
body.document_class.class_name = 'subject';
body = rmfield(body, 'projectvar');
body.base.name = name;
body.subject = struct('local_identifier', name, 'description', '');
end

function body = makeV1Body(name)
% a v1 `projectvar` as NDI's template spells it (database_documents/
% projectvar.json). It has no migrator and its route is recorded: DID-matlab
% carries it whole as v1 (did2.convert.noMigratorCarryRows, carry-162; Decided
% by Jess Haley, 2026-10-31 [classes without a migrator carry as v1]). These
% tests used `demo_a`, a class no NDI template or writer defines, which passed
% through DID-matlab's identity fallback; that fallback is deleted (DID-matlab
% #351, [early migration pieces fixed] (1)), and a class with no migrator and
% no recorded decision is quarantined (did2:convert:noMigrator).
body = struct();
body.document_class = struct( ...
    'class_name',    'projectvar', ...
    'class_version', '1.0.0', ...
    'superclasses',  struct( ...
        'class_name',    'base', ...
        'class_version', '1.0.0'));
body.depends_on = struct('name', {}, 'value', {});
body.base = struct( ...
    'id',         ['aabb1122ccdd3344_' pad16(name)], ...
    'session_id', 'aabb1122ccdd3344_9900aabbccddeeff', ...
    'name',       name, ...
    'datestamp',  '2024-06-01T12:00:00.000Z');
body.projectvar = struct('project', '', 'type', '', 'user', '', 'lab', '', ...
    'description', name, 'data', '');
end

function body = makeV1Session()
% the did_v1 `session` document ndi.session.dir writes: base.session_id is
% the session id (makeV1Body's), session.reference its name
body = struct();
body.document_class = struct( ...
    'class_name',    'session', ...
    'class_version', '1.0.0', ...
    'superclasses',  struct( ...
        'class_name',    'base', ...
        'class_version', '1.0.0'));
body.depends_on = struct('name', {}, 'value', {});
body.base = struct( ...
    'id',         'aabb1122ccdd3344_5e55100000000000', ...
    'session_id', 'aabb1122ccdd3344_9900aabbccddeeff', ...
    'name',       'session', ...
    'datestamp',  '2024-06-01T12:00:00.000Z');
body.session = struct('reference', 'test_session');
end

function s = pad16(name)
hex = lower(dec2hex(double(name)));
joined = strjoin(cellstr(hex(:)'), '');
joined = [joined repmat('0', 1, 16)];
s = joined(1:16);
end

function buildV1Sqlite(tmpFile, bodies)
dbid = mksqlite(0, 'open', tmpFile);
cleanup = onCleanup(@() mksqlite(dbid, 'close')); %#ok<NASGU>
mksqlite(dbid, ['CREATE TABLE docs (' ...
    'doc_id    TEXT    NOT NULL UNIQUE, ' ...
    'doc_idx   INTEGER NOT NULL UNIQUE, ' ...
    'json_code TEXT, ' ...
    'timestamp NUMERIC, ' ...
    'PRIMARY KEY(doc_idx AUTOINCREMENT))']);
for k = 1:numel(bodies)
    docId = sprintf('id_%04d', k);
    mksqlite(dbid, ...
        'INSERT INTO docs (doc_id, doc_idx, json_code, timestamp) VALUES (?, ?, ?, ?)', ...
        docId, k, bodies{k}, 0);
end
end

function writeDumbJsonDoc(dir, docId, version, body)
filename = sprintf('Object_id_%s_v%s.json', docId, dec2hex(version, 5));
fullPath = fullfile(dir, filename);
fid = fopen(fullPath, 'w');
fwrite(fid, body, 'char');
fclose(fid);
try fileattrib(fullPath, '+r'); catch, end
end
