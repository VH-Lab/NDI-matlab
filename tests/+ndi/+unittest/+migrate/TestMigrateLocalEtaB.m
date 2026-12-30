classdef TestMigrateLocalEtaB < matlab.unittest.TestCase
%TESTMIGRATELOCALETAB Corpus B through the WHOLE V_eta pipeline.
%
%   Corpus B is the Fitzpatrick-lab tree-shrew dataset `2013_treeshrew_LGNctx`
%   (13 sessions dated 2008, subjects ts08xx@fitzpatrick_duke, plus the dataset
%   session): 12,917 v1 documents, migrated in full through ndi.migrate.local,
%   opened through ndi.session.dir, and read back through the object API.
%
%   WHY B HAS ITS OWN e2e. B holds every one of the 1,242 vhlab NewStim
%   `stimulus_presentation` documents these corpora carry (53,144 stimuli),
%   and they are what the stimulus second pass (stimulusPresentationTo-
%   TimedSequence + the NewStim class recogniser) folds or refuses. They used
%   to be checked inside TestMigrateLocalEtaDab, because Dab.zip bundles the
%   whole of B beside Dabrowska's own sessions (all 12,917 B files are byte-
%   identical members of Dab.zip; 0 depends_on edges cross between the two
%   halves). Jess Haley, 2026-10-21: the Dab tests read only the Dabrowska
%   documents, and the presentation / grating checks live HERE, on B's own zip
%   (the same B.zip DID-matlab's testCorpusB reads).
%
%   HARD ASSERTS: the corpus size, 0 quarantine, 0 orphans, 0 fragments, and
%   the 1,242 presentations the stimulus pass reads -- all measured (the B
%   documents migrated with 0 quarantine / 0 orphans inside the Dab e2e run
%   39553759047, and its fold report read 1,242 presentations).
%
%   REPORT-ONLY: the pass-1 unconverted set, the final survivor set, the
%   per-session read-back counts, the fold / refusal split and the parameter
%   census. They decide nothing (Operating Rule 4).
%
%   SKIPS, NEVER FAILS, when the environment cannot support it: no mksqlite,
%   NDI_TEST_ETA unset, DID_SCHEMA_PATH unset, or the corpus will not download.
%
%   NOT VERIFIED BY EXECUTION: there is no MATLAB in the authoring container;
%   validation runs via CI (test-eta-migrate-b.yml).

    properties
        SessionRoot
        CorpusDir
        Result
        Bodies
    end

    methods (TestClassSetup)

        function gateAndMigrate(testCase)
            if isempty(which('mksqlite'))
                assumeFail(testCase, 'mksqlite not on path; skipping.');
            end
            if ~etaEnabled()
                assumeFail(testCase, 'NDI_TEST_ETA not truthy; skipping V_eta e2e.');
            end
            if isempty(getenv('DID_SCHEMA_PATH'))
                assumeFail(testCase, 'DID_SCHEMA_PATH unset; skipping.');
            end
            try
                testCase.CorpusDir = ensureBCorpus();
            catch ME
                assumeFail(testCase, sprintf( ...
                    'could not fetch the B corpus (%s); skipping.', ...
                    ME.message));
            end

            testCase.SessionRoot = tempname();
            mkdir(testCase.SessionRoot);
            mkdir(fullfile(testCase.SessionRoot, '.ndi'));

            t = tic;
            testCase.Bodies = readCorpusBodies(testCase.CorpusDir);
            fprintf('  [B timing] readCorpusBodies: %d docs in %.1f s\n', ...
                numel(testCase.Bodies), toc(t));
            t = tic;
            buildV1Sqlite(fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite'), ...
                testCase.Bodies);
            fprintf('  [B timing] buildV1Sqlite: %.1f s\n', toc(t));

            t = tic;
            testCase.Result = ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', true, 'TargetVersion', 'did_v2', 'Backup', false);
            fprintf('  [B timing] ndi.migrate.local: %.1f s\n', toc(t));
        end

    end

    methods (TestClassTeardown)
        function cleanup(testCase)
            try
                if ~isempty(testCase.SessionRoot) && isfolder(testCase.SessionRoot)
                    rmdir(testCase.SessionRoot, 's');
                end
            catch
            end
        end
    end

    methods (Test)
        function testEpochInstrumentCensus(testCase)
            % Decided by Jess Haley, 2026-11-26 [instrument of an epoch
            % interaction is a link] (did-schema
            % did_v2_go_forward_class_audit.md): before it is built, count
            % the interactions that name an instrument_id and are not on an
            % epoch, and the devices it would make elements. Report-only.
            c = ndi.unittest.migrate.epochInstrumentCensus( ...
                testCase.Result.destination, 'B');
            verifyGreaterThan(testCase, c.documents_inspected, 0, ...
                'the census read no document from the migrated database');
        end


        function testTheMintedIdsAreWrittenForTheTwoRunsComparison(testCase)
            % One half of [migration reliability practices] (b) run across two
            % jobs: this run's destination ids and classes (sorted, as
            % testTwoRunsOnTheSameInputMintTheSameIds reads them) written as
            % JSON to NDI_B_IDS_OUT, which the workflow hands to
            % TestMigrateLocalEtaBTwoRuns with the other job's file. Not
            % asked for (NDI_B_IDS_OUT unset): nothing to write.
            out = getenv('NDI_B_IDS_OUT');
            if isempty(out)
                assumeFail(testCase, 'NDI_B_IDS_OUT unset: no ids to write');
            end
            [ids, classes] = idsAndClasses(testCase.Result.destination);
            verifyGreaterThan(testCase, numel(ids), 0, ...
                'the destination holds no document');
            fid = fopen(out, 'w');
            assert(fid > 0, 'cannot write %s', out);
            closer = onCleanup(@() fclose(fid)); %#ok<NASGU>
            fwrite(fid, jsonencode(struct('ids', {ids}, 'classes', {classes}, ...
                'documents', numel(ids))), 'char');
            fprintf('  [B two runs] %d id(s) written to %s\n', numel(ids), out);
        end

        function testTwoRunsOnTheSameInputMintTheSameIds(testCase)
            % [migration reliability practices] (b) (Jess Haley, 2026-10-26,
            % did-schema did_v2_go_forward_class_audit.md): "a document the
            % migration mints gets an id derived from its v1 source id and its
            % role, so two runs on the same input are identical and can be
            % diffed". B migrated a SECOND time, from the same v1 bodies into a
            % second session folder, must hold the same set of ids as the
            % first run (TestClassSetup), each naming the same class.
            %
            % Nothing is excluded. The count of ids found in only one run is
            % printed first, by class, whatever the verdict ("[B two runs]").
            %
            % THE SAME CHECK, TWO JOBS. B's workflow runs each migration in
            % its own job (one migration per job fits the time limit on the
            % slower runners; two in one job did not), each writing its ids
            % (testTheMintedIdsAreWrittenForTheTwoRunsComparison), and
            % TestMigrateLocalEtaBTwoRuns compares them with this same
            % ndi.unittest.migrate.verifySameMintedIds. There
            % (NDI_B_TWO_RUNS_ELSEWHERE set) this test does not migrate a
            % second time. Run anywhere else it does, as before.
            if ~isempty(getenv('NDI_B_TWO_RUNS_ELSEWHERE'))
                assumeFail(testCase, ['the two runs are compared across two jobs ' ...
                    '(TestMigrateLocalEtaBTwoRuns); NDI_B_TWO_RUNS_ELSEWHERE is set']);
            end
            secondRoot = tempname();
            mkdir(fullfile(secondRoot, '.ndi'));
            cleanup = onCleanup(@() rmdirQuietly(secondRoot)); %#ok<NASGU>
            buildV1Sqlite(fullfile(secondRoot, '.ndi', 'did-sqlite.sqlite'), ...
                testCase.Bodies);
            t = tic;
            second = ndi.migrate.local(secondRoot, ...
                'Validate', true, 'TargetVersion', 'did_v2', 'Backup', false);
            fprintf('  [B timing] second ndi.migrate.local: %.1f s\n', toc(t));

            [ids1, cls1] = idsAndClasses(testCase.Result.destination);
            [ids2, cls2] = idsAndClasses(second.destination);
            ndi.unittest.migrate.verifySameMintedIds(testCase, ids1, cls1, ids2, cls2);
        end

        function testTheWholeCorpusMigratesWithNothingQuarantinedOrDangling(testCase)
            % DENOMINATOR FIRST: a pass over zero documents quarantines zero.
            verifyEqual(testCase, numel(testCase.Bodies), 12917, sprintf( ...
                ['the B corpus did not read as 12917 documents (got %d); ' ...
                 'every assertion here would be about a different corpus'], ...
                numel(testCase.Bodies)));
            verifyGreaterThan(testCase, testCase.Result.summary.total, 0, ...
                'the migration saw no documents at all');
            verifyEmpty(testCase, testCase.Result.quarantine, ...
                quarantineDiag(testCase.Result));
            verifyEqual(testCase, testCase.Result.references.orphan_count, 0, ...
                sprintf('the migrated graph does not close: %d orphan(s). %s', ...
                    testCase.Result.references.orphan_count, ...
                    resultDiag(testCase.Result)));
            verifyGreaterThan(testCase, testCase.Result.references.edges_examined, 0, ...
                ['the reference sweep examined 0 edges, so its 0 orphans is a ' ...
                 'statement about the sweep and not about the corpus']);
        end

        function testEveryDocumentThatDidNotConvertDidSoDeliberately(testCase)
            % REPORT-ONLY census of what pass 1 handed straight back; the
            % denominator and the fragment count are asserted.
            s = testCase.Result.summary;
            fprintf(['\n  PASS-1 CONVERSION CENSUS (B)\n' ...
                     '    DENOMINATOR: %d document(s) read, %d migrated, ' ...
                     '%d quarantined\n' ...
                     '    unconverted (migrator returned its input): %d\n' ...
                     '    fragments (emitted, but hollow):           %d\n'], ...
                s.total, s.migrated_count, s.quarantine_count, ...
                s.unconverted_count, s.fragment_count);
            ndi.unittest.migrate.printClassTable(s.unconverted_by_class, '    unconverted');
            ndi.unittest.migrate.printClassTable(s.fragment_by_class,    '    fragment');
            verifyEqual(testCase, s.total, 12917, ...
                'the pass did not see 12917 documents; this figure is about a different corpus');
            verifyEqual(testCase, s.fragment_count, 0, sprintf( ...
                ['%d document(s) migrated to a FRAGMENT. A passthrough is a ' ...
                 'deferral; a fragment is silent loss.'], s.fragment_count));
        end

        function testNoV1DocumentSurvivesUnfoldedInTheFinalOutput(testCase)
            % THE BAR-2 INSTRUMENT, report-only. The census above counts pass
            % 1; it cannot see the SECOND PASSES that run afterward
            % (stimulusPresentationToTimedSequence among them), so a
            % class that reads "unconverted" there can still reach decided shape.
            % The only sound test of "is this corpus fully at decided shape" is
            % the FINAL output: a v1 SOURCE class name still labelling a
            % destination document did not fold. Measured before it is asserted.
            src = testCase.Bodies;
            dst = destinationBodies(testCase.Result.destination);
            survivors = ndi.unittest.migrate.finalV1SurvivorCensus( ...
                reshape(src, 1, []), reshape(dst, 1, []));

            fprintf(['\n  BAR-2 FINAL-OUTPUT V1 SURVIVOR CENSUS (B)\n' ...
                     '    DENOMINATOR: %d source document(s), %d destination ' ...
                     'document(s)\n' ...
                     '    v1 source class names still labelling a destination ' ...
                     'document: %d\n'], ...
                numel(src), numel(dst), numel(survivors));
            if isempty(survivors)
                fprintf('      (none -- every v1 class folded)\n');
            else
                for k = 1:numel(survivors)
                    note = 'UNFOLDED -- a Bar-2 gap unless persist or a declared deferral';
                    if any(strcmp(survivors(k).class_name, {'subject', 'session'}))
                        note = 'persist (v1 class IS the V_eta class)';
                    elseif strcmp(survivors(k).class_name, 'stimulus_response_scalar_parameters_basic')
                        note = 'SIGNED verify-before-delete deferral (#61)';
                    end
                    fprintf('      %6d  %-40s %s\n', survivors(k).count, ...
                        survivors(k).class_name, note);
                end
            end
            % A denominator that read nothing is the silentLoss failure; assert
            % it even while the survivor set itself is report-only.
            verifyEqual(testCase, numel(src), 12917, ...
                'the source census did not read 12917 documents');
            verifyGreaterThan(testCase, numel(dst), 0, ...
                'the destination census read zero documents');
        end

        function testVariableTermsInTheFinalOutput(testCase)
            % It verifies that the census LINES are printed (the totals line
            % with its denominator, the per-slot header, a row per slot) and
            % asserts NO count (did-schema #89 waits on the team reading
            % them; ndi.unittest.migrate.verifyVariableCensusPrinted). The
            % per-slot variable-term census DID-matlab prints for its corpus
            % runs (did2.unittest.helpers.printVariableTerms, DID-matlab #548),
            % over THIS run's final documents, after ndi.migrate.local and its
            % second passes: the slots only NDI writes
            % (data_body.conditions[].variable,
            % data_body.compression.parameters[].variable,
            % migration.method.parameters[].variable) read 0 entries on the DID
            % side ([unmeasured variable slots measured in NDI's runs], Jess
            % Haley, 2026-11-30, did-schema did_v2_go_forward_class_audit.md).
            % Denominator first; a slot with 0 entries prints NOT MEASURED.
            dst = destinationBodies(testCase.Result.destination);
            ndi.unittest.migrate.verifyVariableCensusPrinted(testCase, 'B (NDI, after ndi.migrate.local)', dst);
        end

        function testTheMigratedSessionOpensAndReadsBackThroughNDI(testCase)
            % THE HEADLINE. If this errors, nothing below it is meaningful. B
            % holds several sessions in ONE migrated database, so this opens ONE
            % of them (the first `session` document) and confirms NDI can reach
            % it on the did2sqlite backend. Per-session object COUNTS are
            % printed, not pinned. What IS asserted: the
            % session opens, the backend chosen is the did2 one, and anything the
            % object API returns is the right TYPE -- zero-with-no-error is the
            % pre-vintage symptom, and a wrong type is a missed rename.
            assertTrue(testCase, isfile(testCase.Result.destination), sprintf( ...
                'ndi.migrate.local reported destination %s and no file is there', ...
                testCase.Result.destination));

            migrated = destinationBodies(testCase.Result.destination);
            % did-schema #88: the session (or, for a dataset's own session,
            % the dataset) entity; its base.id is the session id
            [sessionDoc, sessionId] = ndi.unittest.migrate.largestSessionRecord(migrated, testCase.Result.destination);
            assertNotEmpty(testCase, sessionDoc, ...
                'no session or dataset record in the migrated database');
            vlt.file.str2text( ...
                fullfile(testCase.SessionRoot, '.ndi', 'unique_reference.txt'), ...
                sessionId);

            s = ndi.session.dir(testCase.SessionRoot);
            assertTrue(testCase, isa(s, 'ndi.session.dir'), ...
                'ndi.session.dir did not return a session object');

            selected = ndi.database.fun.opendatabase( ...
                fullfile(testCase.SessionRoot, '.ndi'), s.id());
            assertTrue(testCase, isa(selected, ...
                'ndi.database.implementations.database.did2sqlite'), sprintf( ...
                'opendatabase chose a "%s", not a did2sqlite', class(selected)));

            devs = s.daqsystem_load();
            if isempty(devs); devs = {}; elseif ~iscell(devs); devs = {devs}; end
            for k = 1:numel(devs)
                verifyTrue(testCase, isa(devs{k}, 'ndi.daq.system'), sprintf( ...
                    'daqsystem_load returned a "%s"', class(devs{k})));
            end

            els = s.getelements();
            if isempty(els); els = {}; elseif ~iscell(els); els = {els}; end
            for k = 1:numel(els)
                verifyTrue(testCase, isa(els{k}, 'ndi.element'), sprintf( ...
                    'getelements returned a "%s"', class(els{k})));
            end

            fprintf(['\n  READ-BACK (one of B''s session(s))\n' ...
                     '    daqsystem_load: %d object(s)\n' ...
                     '    getelements:    %d object(s)\n'], ...
                numel(devs), numel(els));
        end

        function testEpochIndexMatchesItsSource(testCase)
            % The derived epoch-table index (ndi.vintage.epochIndex; Jess
            % Haley, 2026-11-09: "Build the derived index", [2 a]) answers
            % what a fresh computation from the documents answers, for
            % every acquisition system, as built by the migration and after
            % removing and re-adding a document of every kind its rows are
            % read from (ndi.unittest.migrate.epochIndexEquivalence).
            R = ndi.unittest.migrate.epochIndexEquivalence( ...
                fileparts(testCase.Result.destination), 'B');
            testCase.verifyNotEmpty(R.checks, 'no comparison was made');
            testCase.verifyEmpty(R.mismatches, strjoin(R.mismatches, newline));
        end

        function testTheStimulatorsReadTheSameWithoutTheirManipulations(testCase)
            % Decided by Jess Haley, 2026-11-09, did-schema
            % did_v2_standing_wiring_plan.md [stimulator manipulation
            % dropped], [probe map rows compared as a set]: B's vhvis_spike2
            % rows are all stimulator rows (1,242 epochfiles_ingested), so
            % its epochs are read without a per-epoch Stimulator
            % manipulation from the wiring relation and the element. Since
            % DID-matlab #466 (1048e449) the migration writes none for B
            % (every row is wired, about its element's subject, of its
            % element's type), so old data is built on a copy: one
            % Stimulator manipulation per wiring relation and epoch, as
            % before #466. With them and with every one removed, every
            % system's ingested probe maps (as sets), its reader's v2
            % clocks and the stimulators getprobes finds, with their epoch
            % tables, are the same, and the same as the decided shape's
            % (ndi.unittest.migrate.stimulatorRowsWithoutManipulation).
            R = ndi.unittest.migrate.stimulatorRowsWithoutManipulation( ...
                fileparts(testCase.Result.destination), 'B');
            testCase.verifyEqual(R.written, 0, ...
                'the migration wrote a Stimulator manipulation for B (every B stimulator row is wired)');
            testCase.verifyGreaterThan(R.added, 0, 'no old-data Stimulator manipulation was added (nothing measured)');
            testCase.verifyGreaterThan(R.removed, 0, 'no Stimulator manipulation was removed (nothing measured)');
            testCase.verifyGreaterThan(R.stimulators, 0, 'getprobes found no stimulator (nothing measured)');
            testCase.verifyNotEmpty(R.checks, 'no comparison was made');
            testCase.verifyEmpty(R.mismatches, strjoin(R.mismatches, newline));
        end

        function testPresentationsTakeTheirClockFromTheIngestedEpochTable(testCase)
            % Jess Haley's decision of 2026-12-18 [stimulator clock from the
            % ingested epoch table] (did-schema
            % did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1452),
            % amending the order of 2026-11-26 [presentation clock read from
            % its time file]: the stimulator's clock is a clock record, then
            % the ingested epoch table of the daq system whose probe map
            % names the stimulator, then presentation_time.bin; with none it
            % is carried as v1 (carry-109). INVERTED 2026-12-18: until then
            % this test checked every presentation carried with no clock
            % (1,242 of 1,242, B run 50085027444). MEASURED on B.zip
            % (2026-12-18, the v1 JSON): no B stimulator has an element_epoch
            % or epochclocktimes for its epoch, the zip holds no binary
            % files (VH-Lab/NDI-matlab#785), and for 1,242 of 1,242
            % presentations the vhvis_spike2 epochfiles_ingested of the
            % presentation's session and epoch names the stimulator and its
            % reader's daqreader_mfdaq_epochdata_ingested names
            % dev_local_time. Whether a presentation then converts is the
            % fold's (class refusals, epoch time), counted and printed here.
            s = testCase.Result.secondPass.stimulusSequence;
            n = s.presentations_read;
            fprintf(['\n  B PRESENTATION CLOCKS: of %d read, a clock record %d, the ' ...
                'ingested epoch table %d, presentation_time.bin %d, none %d; carried ' ...
                '%d (no clock record %d)\n'], n, s.epoch_clock_from_record, ...
                s.epoch_clock_from_epochtable, s.epoch_clock_from_file, ...
                s.epoch_clock_none, s.epoch_carried.total, s.epoch_carried.no_clock_record);
            testCase.verifyGreaterThan(n, 0, 'B read no stimulus presentation (nothing measured)');
            testCase.verifyEqual(s.epoch_clock_from_file, 0, ...
                'a clock was read from a presentation_time.bin the corpus does not hold');
            testCase.verifyEqual(s.epoch_clock_from_record, 0, ...
                'a B presentation''s stimulator has a clock record for its epoch');
            testCase.verifyEqual(s.epoch_clock_from_epochtable, n, ...
                'not every B presentation took its clock from the ingested epoch table');
            testCase.verifyEqual(s.epoch_clock_none, 0, ...
                'a B presentation was found with no clock');
            testCase.verifyEqual(s.epoch_carried.no_clock_record, 0, ...
                'a B presentation was carried for no clock record (carry-109)');
            r = ndi.unittest.migrate.verifyObservesRetirement(testCase, testCase.Result, 'B');
            testCase.verifyGreaterThan(r.presentation_manipulations, 0, ...
                'no B presentation converted, though every one has a clock');
        end

        function testTimesConvertBetweenTheSpike2RigsAsV1Did(testCase)
            % did-schema did_v2_go_forward_class_audit.md, Jess Haley,
            % 2026-12-19 [a clock fact has one home] (VH-Lab/DID-matlab#707):
            % a shared recording file alignment is stated by its device
            % relation alone, and NDI rebuilds it from the relation's rule;
            % a synchronization file alignment is read from its
            % clock_alignment. MEASURED on B.zip (2026-12-19, the v1 JSON):
            % B's 2,484 syncrule_mappings are all identity mappings between
            % vhspike2 and vhvis_spike2 on the same epoch (1,242 each way),
            % a pair no filefind rule names (v1's syncgraph recorded its last
            % rule, filefind, for every mapping: NDI-matlab #1398), and each
            % of the 1,242 epochs lists 3 files under both systems. So B has
            % no clock_alignment after migration, and this is the REBUILD
            % path: in the session this test opens, every v1 mapping must
            % come back from ndi.time.syncgraph/time_convert, the time at the
            % middle of epochnode_a's t0_t1 on its clock converting to
            % epochnode_b's epoch and to polyval(mapping, t), as v1's stored
            % mapping says. (The READ path is
            % ndi.unittest.time.TestSyncgraphReadsMeasuredAlignment.)
            migrated = destinationBodies(testCase.Result.destination);
            nAlign = numel(findAllByClass(migrated, 'clock_alignment'));
            [~, sessionId] = ndi.unittest.migrate.largestSessionRecord(migrated, testCase.Result.destination);
            vlt.file.str2text(fullfile(testCase.SessionRoot, '.ndi', 'unique_reference.txt'), sessionId);
            s = ndi.session.dir(testCase.SessionRoot);
            maps = {};
            nAll = 0;
            for k = 1:numel(testCase.Bodies)
                txt = char(testCase.Bodies{k});
                if ~contains(txt, '"syncrule_mapping"')
                    continue;
                end
                b = jsondecode(txt);
                if ~strcmp(b.document_class.class_name, 'syncrule_mapping')
                    continue;
                end
                nAll = nAll + 1;
                if strcmp(b.syncrule_mapping.epochnode_a.epoch_session_id, s.id())
                    maps{end+1} = b.syncrule_mapping; %#ok<AGROW>
                end
            end
            fprintf(['\n  B CLOCK CONVERSION (a clock fact has one home)\n' ...
                     '    DENOMINATOR: %d v1 syncrule_mapping(s) in the corpus, %d in ' ...
                     'session %s; %d clock_alignment(s) in the migrated database\n'], ...
                nAll, numel(maps), s.id(), nAlign);
            testCase.verifyEqual(nAll, 2484, ...
                'B no longer carries 2,484 v1 mappings; the figures below are about a different corpus');
            testCase.verifyEqual(nAlign, 0, ...
                'a shared recording file alignment was written as a clock_alignment');
            testCase.assertNotEmpty(maps, 'the session this test opens has no v1 mapping (nothing measured)');
            systems = containers.Map('KeyType', 'char', 'ValueType', 'any');
            same = 0; failed = {};
            for k = 1:numel(maps)
                m = maps{k};
                a = m.epochnode_a; bnode = m.epochnode_b;
                try
                    sysA = systemNamed(s, systems, a.objectname);
                    sysB = systemNamed(s, systems, bnode.objectname);
                    t = mean(double(a.t0_t1(:)));
                    tr = ndi.time.timereference(sysA, ndi.time.clocktype(a.epoch_clock), a.epoch_id, 0);
                    [tOut, trOut, msg] = s.syncgraph.time_convert(tr, t, sysB, ...
                        ndi.time.clocktype(bnode.epoch_clock));
                    want = polyval(double(m.mapping(:)'), t);
                    if isempty(tOut)
                        failed{end+1} = sprintf('%s %s -> %s: no conversion (%s)', ...
                            a.objectname, a.epoch_id, bnode.objectname, msg); %#ok<AGROW>
                    elseif abs(tOut - want) > 1e-9 * max(1, abs(want)) || ~strcmp(trOut.epoch, bnode.epoch_id)
                        failed{end+1} = sprintf('%s %s -> %s: %.12g in %s, v1 %.12g in %s', ...
                            a.objectname, a.epoch_id, bnode.objectname, tOut, trOut.epoch, ...
                            want, bnode.epoch_id); %#ok<AGROW>
                    else
                        same = same + 1;
                    end
                catch ME
                    failed{end+1} = sprintf('%s %s -> %s: %s', a.objectname, a.epoch_id, ...
                        bnode.objectname, ME.message); %#ok<AGROW>
                end
            end
            fprintf('    %d of %d convert as v1 did; %d do not\n', same, numel(maps), numel(failed));
            if ~isempty(failed)
                fprintf('      %s\n', failed{1:min(10, end)});
            end
            testCase.verifyEqual(same, numel(maps), sprintf( ...
                '%d of %d v1 mappings do not convert as v1 did; first: %s', numel(failed), ...
                numel(maps), strjoin(failed(1:min(1, end)), '')));
        end

        function testACarriedSubjectReadsBackAsV1(testCase)
            % Decided by Jess Haley, 2026-11-19 [stimulator subject carried
            % as needing information], [one-field carry in the migration
            % report], [recording probe subject carried the same way]
            % (did-schema did_v2_standing_wiring_plan.md; carry register row
            % carry-172) and [no observes relation in v2] (2026-11-26): an
            % element whose statements do not give its v1 subject back reads
            % that subject from the migration report's carried fields. B's count is printed
            % (0 included); each one carried is read back.
            r = ndi.unittest.migrate.verifyObservesRetirement(testCase, testCase.Result, 'B');
            n = ndi.unittest.migrate.verifyCarriedSubjects(testCase, testCase.Result, ...
                testCase.Bodies, 'B');
            testCase.verifyEqual(n, r.carried, 'not every carried element was checked');
        end

        function testReadPhasesAreNoSlowerThanV1(testCase)
            % Jess Haley, 2026-11-06: "Speed can't be slower than v1. We
            % need to match or beat." Every session of B is read in five
            % phases (subjects, getelements, the elements' facts and epoch
            % tables, getprobes with probe epoch tables, the acquisition
            % systems' epoch tables), before migration and after, each side
            % in a freshly opened session doing the same work
            % (ndi.unittest.migrate.readPhaseTimings). NDI_PROFILE_READS=1
            % profiles the v2 phases (report-only).
            T = ndi.unittest.migrate.readPhaseTimings(testCase.Bodies, ...
                fileparts(testCase.Result.destination), 'B', ...
                'Profile', ndi.unittest.migrate.envTrue('NDI_PROFILE_READS'));
            ndi.unittest.migrate.verifyReadPhases(testCase, T);
            % the same objects on both sides, the probe map's duplicates
            % of existing probes included (Decided by Jess Haley,
            % 2026-11-10 [probes from the index keep v1's duplicates])
            for i = 1:numel(T.sessions)
                c = T.sessions(i).counts;
                if isempty(fieldnames(c)); continue; end
                testCase.verifyEqual(c.v2.elements, c.v1.elements, ...
                    sprintf('session %s: getelements count', T.sessions(i).id));
                testCase.verifyEqual(c.v2.probes, c.v1.probes, ...
                    sprintf('session %s: getprobes count', T.sessions(i).id));
            end
        end

        function testArchiveSegmentLengthsAfterTheSecondPass(testCase)
            % [archive segment lengths measured after the second pass] (Jess
            % Haley, 2026-11-12): each v1 ingested archive's
            % sample_analog_segment / sample_digital_segment, which DID's
            % whole-batch round trip defers to here, rebuilt from the final
            % v2 bodies' time chunks and compared with v1. The corpus zip
            % carries no binary files (NDI-matlab #785), so the archives stay
            % pass 1's opaque bodies and the report reads NOT MEASURED, by
            % reason; the denominator and the partition are asserted, and any
            % value measured must equal v1
            % (ndi.unittest.migrate.verifyArchiveSegmentLengths).
            ndi.unittest.migrate.verifyArchiveSegmentLengths(testCase, ...
                testCase.Result, testCase.Bodies, 'B');
        end

        function testTheSameObjectsBeforeAndAfterMigration(testCase)
            % Object-level equivalence over the whole corpus
            % (VH-Lab/NDI-matlab#785; Jess Haley, 2026-11-03, queued it):
            % every session of B, opened through ndi.session.dir before
            % migration (the same documents in a DID v1 database) and after
            % (a copy of the migrated database), must give the same
            % subjects, subject facts, elements, probes, probe epoch tables,
            % acquisition systems and their epochs, and element epochs; and
            % a document added to a migrated session must read back after
            % reopening. Every category prints its denominator first
            % (ndi.unittest.migrate.corpusObjectEquivalence). Apparatus and
            % equipment entities have no v1 subject object to compare with,
            % so they are counted, not compared.
            R = ndi.unittest.migrate.corpusObjectEquivalence(testCase.Bodies, ...
                fileparts(testCase.Result.destination), 'B', 'CountSearches', true);
            ndi.unittest.migrate.verifyObjectEquivalence(testCase, R);
            % The corpus counterpart of ndi.unittest.file.TestDatabaseHeldEpochs/
            % testAHeldEpochReadsWithTheSessionFolderEmpty: the migrated
            % session, read from its .ndi alone, lists the v1 session's
            % epochs and its folder scan finds nothing (R.heldEpochs).
            ndi.unittest.migrate.verifyHeldEpochsFolderEmpty(testCase, R);
        end

        function testTheNavigatorFindsTheMigratedIngestedEpochs(testCase)
            % did-schema #88, Decided by Jess Haley, 2026-10-22 [ingested
            % epochs found] ("B1a"): the classic navigator's ingested-epoch
            % query finds a migrated `ingestion_manifest` through
            % `epoch_file_pattern_id` (ndi.vintage.ingestedQuery), and reads
            % its epoch id, files and probe map (ndi.vintage.ingestedEpochs).
            %
            % DENOMINATORS FIRST, corpus-wide: B carries 2,484 v1
            % epochfiles_ingested documents; after migration each is an
            % ingestion_manifest, a passthrough epochfiles_ingested (kept
            % whole), or RETIRED. Since [ingested epochs keep their source
            % files] (Jess Haley, 2026-12-29, did-schema
            % docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#741)
            % DID-matlab writes no manifest: a retired source's original
            % files are by-location bodies of its epoch, and the navigator
            % lists the epoch from the database (ndi.vintage.heldEpochs):
            % 'epochid://<epoch id>' and then those files, as v1's list
            % was. Every retired source of this session must be in its
            % navigator's epoch table with exactly the files v1 listed
            % (compared by file name: a file found on this computer may be
            % presented in a per-epoch folder). Then, in the session this test opens: for
            % each acquisition system's navigator, the documents the vintage
            % query finds must be exactly that session's documents pointing at
            % the navigator, and every one must give an epoch id and appear in
            % the navigator's epoch table.
            % the source bodies are JSON TEXT (readCorpusBodies), so their
            % class is read from the text, as finalV1SurvivorCensus does
            src = testCase.Bodies(cellfun(@(x) isequal(regexp(char(x), ...
                '"class_name"\s*:\s*"([^"]+)"', 'tokens', 'once'), {'epochfiles_ingested'}), ...
                testCase.Bodies));
            migrated = destinationBodies(testCase.Result.destination);
            manifests = findAllByClass(migrated, 'ingestion_manifest');
            passthrough = findAllByClass(migrated, 'epochfiles_ingested');
            % the retired sources: v1 ids no migrated manifest or
            % passthrough keeps (a manifest kept its source's id)
            srcV1 = cellfun(@(x) jsondecode(char(x)), src, 'UniformOutput', false);
            srcIds = cellfun(@(b) char(b.base.id), srcV1, 'UniformOutput', false);
            keptIds = cellfun(@(b) char(ndi.document.idOf(b)), [manifests, passthrough], ...
                'UniformOutput', false);
            retired = srcV1(~ismember(srcIds, keptIds));
            fprintf(['\n  INGESTED EPOCHS (B1)\n' ...
                     '    DENOMINATOR: %d source epochfiles_ingested; migrated to %d ' ...
                     'ingestion_manifest + %d passthrough + %d retired\n'], ...
                numel(src), numel(manifests), numel(passthrough), numel(retired));
            verifyEqual(testCase, numel(src), 2484, ...
                'B no longer carries 2,484 ingested epochs; the figures below are about a different corpus');
            verifyEqual(testCase, numel(manifests) + numel(passthrough) + numel(retired), numel(src), ...
                'an ingested epoch neither became a manifest, passed through nor retired');
            verifyEmpty(testCase, manifests, ['[ingested epochs keep their source files]: ' ...
                'no ingestion_manifest is written']);

            [~, sessionId] = ndi.unittest.migrate.largestSessionRecord(migrated, testCase.Result.destination);
            vlt.file.str2text( ...
                fullfile(testCase.SessionRoot, '.ndi', 'unique_reference.txt'), sessionId);
            s = ndi.session.dir(testCase.SessionRoot);
            devs = s.daqsystem_load();
            if isempty(devs); devs = {}; elseif ~iscell(devs); devs = {devs}; end
            % a manifest's session: its stored one, or, where membership is
            % stated, the session index's (a v2 document stores none:
            % [session membership is stated, not stored], Jess Haley,
            % 2026-11-30; did-schema docs/did_v2_tenets.md T21)
            isMine = @(b) strcmp(ndi.v2.sessionIdOf(b), s.id());
            if ndi.v2.sessionIsStated()
                memberDb = did2.database.sqlitedb(testCase.Result.destination);
                memberDbCleanup = onCleanup(@() memberDb.close()); %#ok<NASGU>
                isMine = @(b) manifestInSession(b, s.id(), memberDb);
            end
            totalFound = 0;
            % this session's retired sources, by epoch id: each must be listed
            % by exactly one navigator, with v1's files
            retiredHere = retired(cellfun(@(b) strcmp(char(b.base.session_id), s.id()), retired));
            retiredEpochs = reshape(cellfun(@(b) char(b.epochfiles_ingested.epoch_id), retiredHere, ...
                'UniformOutput', false), 1, []);
            if ~isempty(retired)
                verifyNotEmpty(testCase, retiredHere, ['no retired source is in the session ' ...
                    'opened here; the retired epochs below would be checked on none']);
            end
            retiredListed = zeros(1, numel(retiredHere));     % tables listing it with v1's files
            retiredIdListed = zeros(1, numel(retiredHere));   % tables listing its epoch id
            for k = 1:numel(devs)
                nav = devs{k}.filenavigator;
                navId = nav.id();
                % a stated rig's manifests name its device by
                % acquisition_system_id ([rig v1 ids by own file; syncgraph
                % rebuilt] (1), Jess Haley, 2026-12-11)
                rigId = nav.acquisitionSystemId();
                expected = 0;
                for m = [manifests, passthrough]
                    b = m{1};
                    if isMine(b) && ...
                            (any(strcmp(ndi.v2.edgeIds(b, 'filenavigator_id'), navId)) || ...
                             (~isempty(rigId) && any(strcmp(ndi.v2.edgeIds(b, 'acquisition_system_id'), rigId))))
                        expected = expected + 1;
                    end
                end
                found = ndi.vintage.ingestedSearch(s, ndi.vintage.ingestedQuery(navId, s.id(), rigId));
                E = ndi.vintage.ingestedEpochs(s, found, nav.epochprobemap_class);
                withId = sum(~cellfun(@isempty, {E.epoch_id}));
                withMap = sum(~cellfun(@isempty, {E.probemap}));
                et = nav.epochtable();
                inTable = sum(ismember({E.epoch_id}, {et.epoch_id}));
                fprintf(['    %s: %d expected, %d found by the vintage query, %d with an ' ...
                         'epoch id, %d with a probe map, %d in the epoch table (of %d)\n'], ...
                    devs{k}.name, expected, numel(found), withId, withMap, inTable, numel(et));
                verifyEqual(testCase, numel(found), expected, sprintf( ...
                    '%s: the navigator''s ingested-epoch query missed or over-found', devs{k}.name));
                verifyEqual(testCase, withId, numel(found), sprintf( ...
                    '%s: an ingested epoch read with no epoch id', devs{k}.name));
                verifyEqual(testCase, inTable, numel(found), sprintf( ...
                    '%s: an ingested epoch is missing from the epoch table', devs{k}.name));
                totalFound = totalFound + numel(found);
                % a ROW of positions: retiredEpochs is a column (the corpus
                % bodies are), and `for` over a column runs once with the
                % whole column, or, when no retired epoch is in this table,
                % once with an empty one (run 52571957907 [run a]: vhintan
                % holds no epoch of this session)
                % ONE EPOCH IS SHARED BY EVERY RIG THAT RECORDED IT ([device
                % clocks on one epoch], Jess Haley, 2026-10-26): in B each
                % epoch was ingested by two rigs (vhspike2, vhvis_spike2),
                % two v1 lists with one epoch id, and both rigs' tables list
                % the epoch, each with its own files. So a source is listed
                % where a table lists its epoch WITH ITS FILES; run
                % 52611544541 [run a] counted the epoch id alone and found
                % each of 284 sources in 2 tables (142 epochs, both tables
                % of 142).
                for r = reshape(find(ismember(retiredEpochs, {et.epoch_id})), 1, [])
                    retiredIdListed(r) = retiredIdListed(r) + 1;
                    v1Files = cellstr(retiredHere{r}.epochfiles_ingested.files);
                    v1Paths = v1Files(~startsWith(v1Files, 'epochid://'));
                    got = cellstr(nav.getepochfiles(retiredEpochs{r}));
                    gotPaths = got(~startsWith(got, 'epochid://'));
                    if ~isempty(got) && strcmp(got{1}, ['epochid://' retiredEpochs{r}]) && ...
                            isequal(sort(fileNamesOf(gotPaths)), sort(fileNamesOf(v1Paths)))
                        retiredListed(r) = retiredListed(r) + 1;
                    end
                end
            end
            fprintf('    session %s: %d ingested epoch(s) found over %d system(s)\n', ...
                s.id(), totalFound, numel(devs));
            fprintf(['    RETIRED: of this session''s %d retired source(s) (%d distinct epoch(s)), ' ...
                     '%d listed with v1''s files (epochid:// first) by exactly one navigator, ' ...
                     '%d by none, %d by more than one; their epoch ids are in %d table listing(s)\n'], ...
                numel(retiredHere), numel(unique(retiredEpochs)), sum(retiredListed == 1), ...
                sum(retiredListed == 0), sum(retiredListed > 1), sum(retiredIdListed));
            verifyEqual(testCase, retiredListed, ones(1, numel(retiredHere)), strjoin([ ...
                {'a retired ingested epoch is not listed with v1''s files by exactly one navigator:'}, ...
                retiredEpochs(retiredListed ~= 1)], ' '));
            verifyTrue(testCase, all(retiredIdListed >= 1), ...
                'a retired ingested epoch is missing from every epoch table');
        end

        function testStimulusPresentationRefusalsByReason(testCase)
            % REPORT-ONLY (moved here from TestMigrateLocalEtaDab, Jess Haley
            % 2026-10-21: the 1,242 presentations are corpus B's). The second
            % pass records a REASON per refused presentation
            % (Result.secondPass.stimulusSequence.refusals), and this surfaces
            % the histogram of those reasons -- which the corpus log did not.
            % It decides nothing (Operating Rule 4): whether "no responding
            % animal" (a genuine subject-less presentation, whose home is a bare
            % `timed_sequence` -- a team call) DOMINATES, or a different reason
            % (an unresolved-linkage bug the resolver should fix) does, is the
            % measurement this exists to take. Denominator asserted; the split
            % is report-only.
            r = testCase.Result.secondPass.stimulusSequence;
            testCase.assertTrue(isstruct(r) && isfield(r, 'presentations_read'), ...
                'the migrate result carries no stimulusSequence report');

            ndi.unittest.migrate.printStimulusFoldReport(r, 'B');

            % FORK 1 is LIVE: it attributes a response-less presentation to the
            % animal recorded in its OWN session-scoped epoch (the `via epoch,
            % own session` line). THE STIMULATOR ROUTE is LIVE (Jess Haley,
            % 2026-10-21, PR #1021): when the own session-epoch records no
            % element, the presentation's `stimulus_element_id` -> stimulator
            % element -> its v1 subject. On B the 68 presentations fork 1
            % cannot attribute are recorded epochs with no sorted unit (B
            % writes element_epoch only for sorted units), NOT session-id gaps;
            % the stimulator route resolves all 68 in the research read. FORK 2
            % is MEASURED AND DISARMED (2026-08-25): cross-session it gives 2-12
            % sibling subjects and the true animal for none of the 68, so `via
            % epoch, sibling session` reads 0. The residual is characterised by
            % the reasons below; a refusal "refused by class: <NewStim class>"
            % means an animal WAS resolved but the stimuli are not gratings
            % (the class recogniser, Jess Haley 2026-10-21) -- a separate gap
            % whose value model is still open (#48).

            % Denominator only: a run that read the wrong number of
            % presentations would make the histogram a statement about
            % something else. MEASURED: B.zip holds 1242 stimulus_presentation
            % documents, and the Dab e2e (run 39553759047, which carried B)
            % read 1242. The fold / refusal split stays report-only.
            verifyEqual(testCase, r.presentations_read, 1242, ...
                ['the second pass did not read the 1242 stimulus_presentation ' ...
                 'bodies B holds, so the refusal histogram describes something else']);
        end

        function testWhatTheStimulusPresentationParametersActuallyAre(testCase)
            % REPORT-ONLY (moved here from TestMigrateLocalEtaDab). These are the
            % Fitzpatrick tree-shrew vhlab NewStim visual stimuli, NOT
            % Dabrowska's: Dabrowska's only stimulator is the drug `bath`, and
            % the earlier reading that Dab's presentations were bath events was
            % a corpus-bundling confusion (Dab.zip carries the whole of B). This dumps
            % the ACTUAL parameter field-name sets across every stimulus, and the
            % value ranges of the grating-named fields, so what the decoder wrote
            % is SEEN rather than inferred: a real grating carries angle+sf+tf
            % with varied values; a bath event mistyped as one carries a stray or
            % constant field. It decides nothing (Rule 4). The parse mirrors
            % stimulusArray/stimParameters so the sets match what the fold saw.
            gratingNames = {'angle', 'orientation', 'sFrequency', ...
                'spatial_frequency', 'sf', 'tFrequency', 'temporal_frequency', 'tf'};
            fieldSets = containers.Map('KeyType', 'char', 'ValueType', 'double');
            gCount    = containers.Map('KeyType', 'char', 'ValueType', 'double');
            gVals     = containers.Map('KeyType', 'char', 'ValueType', 'any');
            for g = 1:numel(gratingNames); gCount(gratingNames{g}) = 0; end
            nPres = 0; nStim = 0;

            for k = 1:numel(testCase.Bodies)
                j = jsondecode(testCase.Bodies{k});
                if ~(isfield(j, 'document_class') && isfield(j.document_class, 'class_name') ...
                        && strcmp(j.document_class.class_name, 'stimulus_presentation'))
                    continue;
                end
                nPres = nPres + 1;
                if ~isfield(j, 'stimulus_presentation') ...
                        || ~isfield(j.stimulus_presentation, 'stimuli')
                    continue;
                end
                raw = j.stimulus_presentation.stimuli;
                stims = {};
                if isstruct(raw)
                    for i = 1:numel(raw); stims{end+1} = raw(i); end %#ok<AGROW>
                elseif iscell(raw)
                    stims = raw;
                end
                for i = 1:numel(stims)
                    s = stims{i};
                    if ~(isstruct(s) && isscalar(s) && isfield(s, 'parameters') ...
                            && isstruct(s.parameters) && isscalar(s.parameters))
                        continue;
                    end
                    nStim = nStim + 1;
                    p = s.parameters;
                    fns = sort(fieldnames(p));
                    key = strjoin(reshape(fns, 1, []), ',');
                    if isKey(fieldSets, key); fieldSets(key) = fieldSets(key) + 1; ...
                    else; fieldSets(key) = 1; end
                    for g = 1:numel(gratingNames)
                        gn = gratingNames{g};
                        if isfield(p, gn) && ~isempty(p.(gn))
                            gCount(gn) = gCount(gn) + 1;
                            v = p.(gn);
                            if isnumeric(v) && isscalar(v)
                                if isKey(gVals, gn); acc = gVals(gn); else; acc = []; end
                                acc(end+1) = v; %#ok<AGROW>
                                gVals(gn) = acc;
                            end
                        end
                    end
                end
            end

            fprintf('\n  STIMULUS-PARAMETER CENSUS (B, #31) -- report-only\n');
            fprintf(['    DENOMINATOR: %d stimulus_presentation, %d stimulus(i) ' ...
                     'with a scalar parameters struct\n'], nPres, nStim);
            fprintf('    distinct parameter field-name set(s): %d\n', fieldSets.Count);
            ksets = keys(fieldSets);
            counts = cell2mat(values(fieldSets));
            [~, ord] = sort(counts, 'descend');
            for i = 1:min(numel(ksets), 25)
                kk = ksets{ord(i)};
                fprintf('        %6d  {%s}\n', fieldSets(kk), kk);
            end
            fprintf('    grating-named field presence + value range:\n');
            anyGrating = false;
            for g = 1:numel(gratingNames)
                gn = gratingNames{g};
                if gCount(gn) == 0; continue; end
                anyGrating = true;
                if isKey(gVals, gn) && ~isempty(gVals(gn))
                    vv = gVals(gn);
                    fprintf('        %-20s present %6d   distinct-values %d   min %g   max %g\n', ...
                        gn, gCount(gn), numel(unique(vv)), min(vv), max(vv));
                else
                    fprintf('        %-20s present %6d   (non-numeric / non-scalar values)\n', ...
                        gn, gCount(gn));
                end
            end
            if ~anyGrating
                fprintf('        (no grating-named field present on any stimulus)\n');
            end

            verifyGreaterThan(testCase, nPres, 0, ...
                'no stimulus_presentation bodies read -- census describes nothing');
        end

    end
end

% ===================== harness ============================================

function tf = etaEnabled()
v = getenv('NDI_TEST_ETA');
tf = ~isempty(v) && ~any(strcmpi(v, {'0','false','no'}));
end

function corpusDir = ensureBCorpus()
%ENSUREBCORPUS Download (once) and extract B.zip.
%   The same B.zip DID-matlab's testCorpusB reads (~18 MB). Its 12,917 json
%   documents are byte-identical to the B half of Dab.zip.
corpusURL = 'https://ndi-programming-development.s3.us-east-1.amazonaws.com/B.zip';
cacheRoot = fullfile(tempdir(), 'ndi-corpus-B');
corpusDir = fullfile(cacheRoot, 'B');
if isfolder(corpusDir) && ~isempty(dir(fullfile(corpusDir, '*.json')))
    return;
end
if ~isfolder(cacheRoot); mkdir(cacheRoot); end
zipPath = fullfile(cacheRoot, 'B.zip');
if ~isfile(zipPath)
    websave(zipPath, corpusURL);
end
unzip(zipPath, cacheRoot);
if isfolder(corpusDir) && ~isempty(dir(fullfile(corpusDir, '*.json')))
    return;
end
% Fallback: the zip may extract the json documents to cacheRoot directly, or
% under a differently-named single subdirectory. Find the directory that
% actually holds *.json and use it, rather than skipping on a name guess.
if ~isempty(dir(fullfile(cacheRoot, '*.json')))
    corpusDir = cacheRoot;
    return;
end
sub = dir(cacheRoot);
sub = sub([sub.isdir] & ~ismember({sub.name}, {'.','..'}));
for k = 1:numel(sub)
    candidate = fullfile(cacheRoot, sub(k).name);
    if ~isempty(dir(fullfile(candidate, '*.json')))
        corpusDir = candidate;
        return;
    end
end
error('ndi:corpus:noDir', ...
    'B.zip did not extract any directory holding *.json under %s', cacheRoot);
end

function bodies = readCorpusBodies(corpusDir)
%READCORPUSBODIES Every v1 document in the corpus, as JSON text.
%   `._` sidecars are macOS resource forks the zip carries; skipping them is
%   what did2.validate.sourceCensus's own reader does.
files = dir(fullfile(corpusDir, '*.json'));
files = files(~startsWith({files.name}, '._'));
bodies = cell(numel(files), 1);
for k = 1:numel(files)
    bodies{k} = fileread(fullfile(files(k).folder, files(k).name));
end
end

function buildV1Sqlite(tmpFile, bodies)
%BUILDV1SQLITE A did_v1 sqlite database holding BODIES.
%   The shape is `docs(doc_id, doc_idx, json_code, timestamp)` because that is
%   what did2.convert.readers.sqliteV1 issues (`SELECT json_code FROM docs`),
%   the same columns the real legacy backend writes.
dbid = mksqlite(0, 'open', tmpFile);
cleanup = onCleanup(@() mksqlite(dbid, 'close')); %#ok<NASGU>
mksqlite(dbid, ['CREATE TABLE docs (' ...
    'doc_id    TEXT    NOT NULL UNIQUE, ' ...
    'doc_idx   INTEGER NOT NULL UNIQUE, ' ...
    'json_code TEXT, ' ...
    'timestamp NUMERIC, ' ...
    'PRIMARY KEY(doc_idx AUTOINCREMENT))']);
% BULK INSERT IN ONE TRANSACTION -- one fsync per row outside a transaction is
% pathological at scale (the Soph run #1 timeout). Throwaway fixture DB, so
% drop the per-write durability guarantees too.
mksqlite(dbid, 'PRAGMA synchronous = OFF');
mksqlite(dbid, 'PRAGMA journal_mode = MEMORY');
mksqlite(dbid, 'BEGIN TRANSACTION');
for k = 1:numel(bodies)
    docId = sprintf('id_%06d', k);
    mksqlite(dbid, ...
        'INSERT INTO docs (doc_id, doc_idx, json_code, timestamp) VALUES (?, ?, ?, ?)', ...
        docId, k, bodies{k}, 0);
end
mksqlite(dbid, 'COMMIT');
end

function tf = manifestInSession(b, sid, db)
%MANIFESTINSESSION B can be in session SID: its stored session id when it has
%   one (a passthrough v1 document), else the session index of DB when it
%   gives B any session. An `ingestion_manifest` states no session of its
%   own: the index gives it none (DID-matlab
%   did2.database.deriveSessionMembership: a kind outside its steps has no
%   session), and NDI finds a session's manifests through the session's
%   rig, by the manifest's `acquisition_system_id` (ndi.vintage.ingestedSearch;
%   [every rig states its session], Jess Haley, 2026-12-11). Such a manifest
%   is left to the edge test of the caller, which names this session's rig
%   or navigator. NDI-matlab B run 48968881081: "vhspike2: 0 expected, 142
%   found" when a manifest with no indexed session counted as in none.
stored = char(ndi.v2.sessionIdOf(b));
if ~isempty(stored)
    tf = strcmp(stored, sid);
    return;
end
sessions = cellstr(db.sessionsOf(char(ndi.document.idOf(b))));
sessions = sessions(~cellfun(@isempty, sessions));
tf = isempty(sessions) || any(strcmp(sessions, sid));
end

function n = fileNamesOf(paths)
%FILENAMESOF The file name and extension of each path (either separator).
n = cell(size(paths));
for k = 1:numel(paths)
    p = strrep(char(paths{k}), '\', '/');
    slash = find(p == '/', 1, 'last');
    if isempty(slash); n{k} = p; else; n{k} = p(slash+1:end); end
end
n = reshape(n, 1, []);
end

function bodies = destinationBodies(dstPath)
%DESTINATIONBODIES Every document in the destination, as structs, read ONCE.
db = did2.database.sqlitedb(dstPath);
cleanup = onCleanup(@() db.close()); %#ok<NASGU>
ids = db.allIds();
bodies = cell(1, numel(ids));
for k = 1:numel(ids)
    bodies{k} = db.get(ids{k}).toStruct();
end
end

function hits = findAllByClass(bodies, className)
hits = {};
for k = 1:numel(bodies)
    b = bodies{k};
    if isfield(b,'document_class') && isfield(b.document_class,'class_name') ...
            && strcmp(b.document_class.class_name, className)
        hits{end+1} = b; %#ok<AGROW>
    end
end
end

function doc = findByClass(bodies, className)
doc = [];
hits = findAllByClass(bodies, className);
if ~isempty(hits); doc = hits{1}; end
end

function s = quarantineDiag(result)
if isempty(result.quarantine)
    s = ''; return;
end
n = numel(result.quarantine);
s = sprintf('%d document(s) quarantined; first %d:', n, min(5,n));
for i = 1:min(5,n)
    s = sprintf('%s\n    %s: %s', s, result.quarantine(i).class_name, ...
        result.quarantine(i).reason);
end
% every quarantine, by class and reason, largest first (denominator: n)
keys = arrayfun(@(q) sprintf('%s: %s', q.class_name, q.reason), ...
    result.quarantine, 'UniformOutput', false);
[u, ~, ix] = unique(keys);
c = accumarray(ix(:), 1);
[c, order] = sort(c, 'descend');
s = sprintf('%s\n  by class and reason (%d quarantined, %d distinct):', s, n, numel(u));
for i = 1:min(40, numel(u))
    s = sprintf('%s\n    %6d  %s', s, c(i), u{order(i)});
end
end

function s = resultDiag(result)
s = sprintf('[migrated %d, quarantined %d, edges %d] %s', ...
    result.summary.total, numel(result.quarantine), ...
    result.references.edges_examined, quarantineDiag(result));
end

function [ids, classes] = idsAndClasses(dstPath)
%IDSANDCLASSES Every base.id in the destination (sorted) and each one's class.
db = did2.database.sqlitedb(dstPath);
cleanup = onCleanup(@() db.close()); %#ok<NASGU>
allIds = db.allIds();
ids = cell(1, numel(allIds));
classes = cell(1, numel(allIds));
for k = 1:numel(allIds)
    st = db.get(allIds{k}).toStruct();
    ids{k} = char(ndi.document.idOf(st));
    classes{k} = char(st.document_class.class_name);
end
[ids, o] = sort(ids);
classes = classes(o);
end

function sys = systemNamed(s, cache, name)
% the session's acquisition system NAME (once each)
if isKey(cache, name)
    sys = cache(name);
    return;
end
sys = s.daqsystem_load('name', name);
if iscell(sys)
    assert(numel(sys) == 1, 'found %d systems named %s', numel(sys), name);
    sys = sys{1};
end
assert(~isempty(sys), 'no system named %s', name);
cache(name) = sys;
end

function rmdirQuietly(d)
try
    if isfolder(d); rmdir(d, 's'); end
catch
end
end
