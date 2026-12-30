classdef TestMigrateLocalEtaDab < matlab.unittest.TestCase
%TESTMIGRATELOCALETADAB The Dabrowska documents through the WHOLE V_eta pipeline.
%
%   The FOURTH corpus to get the PRED / 20211116 / Soph treatment, and the
%   one that exercises a path none of the others do: Dabrowska's 14,644 v1
%   documents, migrated in full through ndi.migrate.local, opened through
%   ndi.session.dir, and read back through the object API.
%
%   DAB.ZIP IS TWO DATASETS, AND THIS TEST READS ONE OF THEM (Jess Haley,
%   2026-10-21). The zip holds 27,561 documents: Dabrowska's (the session
%   `Dabrowska_Electrophysiology`, 14,641, plus the `dabrowska_2025` dataset
%   session, 3) and the WHOLE of corpus B, the Fitzpatrick tree-shrew dataset
%   `2013_treeshrew_LGNctx` (13 sessions dated 2008 plus its dataset session,
%   12,917, byte-identical to B.zip). No depends_on edge crosses between the
%   two halves. keepDabrowskaBodies filters B out at READ time, from the
%   existing zip, by session: it keeps the `dabrowska_2025` dataset session
%   and the sessions it lists. B's checks (the 1,242 stimulus_presentation
%   and the grating census) live in TestMigrateLocalEtaB.
%
%   WHY DAB IS WORTH ITS OWN e2e. Dabrowska holds 17 v1 classes and is the
%   only corpus that holds `ontologyTableRow` at scale (6,205 docs).
%   Since [table rows carried as v1] (Jess Haley, 2026-10-30, did-schema
%   V_eta_go_forward_class_audit.md) every one of those rows is carried whole
%   as v1: the generic migration resolves no subject and fans out no
%   statements, so this corpus is where "every row carried" is checked. Dab
%   also carries the bath / slice / optogenetic-tetanus path (stimulus_bath
%   1,605, openminds_stimulus 635, treatment 49), ingestion (3,209 docs) and
%   openMINDS (2,344). Its Bar-1 (0 quarantine / 0 orphans) is gated independently on
%   the DID-matlab side (test-corpus.yml); what THIS workflow uniquely adds is
%   the NDI second passes + object-layer read-back on Dab's real documents.
%
%   GENERIC STAGE + DABROWSKA MAP (Decided by Jess Haley, 2026-10-25
%   [sliceTetanus to Dab map]; 2026-10-26 [dataset map edits V2]; did-schema
%   did_v2_go_forward_class_audit.md). The slices and tetanus runs are no
%   longer made by ndi.migrate.local's second pass: the generic stage leaves
%   the baths and recordings on the animal and carries the 635 approach
%   documents as v1, and the Dabrowska map (ndi.setup.conv.dabrowska.applyMap)
%   makes them afterwards, on a COPY of the migrated session (MappedRoot).
%   The object equivalence and the other generic checks read the generic
%   output (SessionRoot); the slice / tetanus checks read the mapped copy and
%   pin the census the second-pass step printed before the move (run
%   42163755800), so generic stage + map reproduces that output.
%
%   HARD ASSERTS, because Dab's DID side already proves them clean: the corpus
%   size (14,644 kept of 27,561 read, 12,917 excluded -- all three measured
%   from the zip), 0 quarantine, 0 orphans, 0 fragments, and every
%   `ontologyTableRow` carried ([table rows carried as v1]) -- the point of
%   running over the whole corpus rather than a fixture.
%
%   REPORT-ONLY ON THIS FIRST LANDING for the census + navigation + fan-out
%   count methods, DELIBERATELY (same discipline as the Soph landing). Dab's
%   exact pass-1 unconverted set, final survivor set, per-session read-back
%   counts are MEASURED here before
%   they are pinned -- arming a gate against a guessed document set would
%   either pass vacuously or fail on a persist-legitimate survivor.
%
%   SKIPS, NEVER FAILS, when the environment cannot support it: no mksqlite,
%   NDI_TEST_ETA unset, DID_SCHEMA_PATH unset, or the corpus will not download.
%   "Could not run" and "ran and found a defect" are different results and
%   must stay distinguishable.
%
%   NOT VERIFIED BY EXECUTION: there is no MATLAB in the authoring container;
%   validation runs via CI.

    properties
        SessionRoot
        CorpusDir
        Result
        Bodies
        MappedRoot      % a copy of SessionRoot with the Dabrowska map applied
        MapReport       % ndi.setup.conv.dabrowska.applyMap's report
        ReadCount       % documents in the zip, before the B filter
        ExcludedCount   % documents the B filter dropped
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
                testCase.CorpusDir = ensureDabCorpus();
            catch ME
                assumeFail(testCase, sprintf( ...
                    'could not fetch the Dab corpus (%s); skipping.', ...
                    ME.message));
            end

            testCase.SessionRoot = tempname();
            mkdir(testCase.SessionRoot);
            mkdir(fullfile(testCase.SessionRoot, '.ndi'));

            % PHASE TIMING, kept from the Soph landing so a future timeout is
            % localised from the log rather than guessed.
            t = tic;
            allBodies = readCorpusBodies(testCase.CorpusDir);
            testCase.ReadCount = numel(allBodies);
            fprintf('  [Dab timing] readCorpusBodies: %d docs in %.1f s\n', ...
                testCase.ReadCount, toc(t));
            t = tic;
            testCase.Bodies = keepDabrowskaBodies(allBodies);
            testCase.ExcludedCount = testCase.ReadCount - numel(testCase.Bodies);
            clear allBodies;
            fprintf('  [Dab timing] keepDabrowskaBodies: kept %d, excluded %d (corpus B), in %.1f s\n', ...
                numel(testCase.Bodies), testCase.ExcludedCount, toc(t));
            t = tic;
            buildV1Sqlite(fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite'), ...
                testCase.Bodies);
            fprintf('  [Dab timing] buildV1Sqlite: %.1f s\n', toc(t));

            t = tic;
            testCase.Result = ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', true, 'TargetVersion', 'did_v2', 'Backup', false);
            fprintf('  [Dab timing] ndi.migrate.local: %.1f s\n', toc(t));

            % THE DABROWSKA MAP, on a copy, so the generic output stays what
            % the generic checks (and the object equivalence) read.
            t = tic;
            testCase.MappedRoot = tempname();
            copyfile(testCase.SessionRoot, testCase.MappedRoot);
            testCase.MapReport = ndi.setup.conv.dabrowska.applyMap( ...
                testCase.MappedRoot, testCase.Bodies);
            fprintf('  [Dab timing] copy + ndi.setup.conv.dabrowska.applyMap: %.1f s\n', toc(t));
        end

    end

    methods (TestClassTeardown)
        function cleanup(testCase)
            try
                if ~isempty(testCase.SessionRoot) && isfolder(testCase.SessionRoot)
                    rmdir(testCase.SessionRoot, 's');
                end
                if ~isempty(testCase.MappedRoot) && isfolder(testCase.MappedRoot)
                    rmdir(testCase.MappedRoot, 's');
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
                testCase.Result.destination, 'Dab');
            verifyGreaterThan(testCase, c.documents_inspected, 0, ...
                'the census read no document from the migrated database');
        end


        function testTheWholeCorpusMigratesWithNothingQuarantinedOrDangling(testCase)
            % DENOMINATOR FIRST. A pass over zero documents quarantines zero
            % documents, and that reading prints the same digit as a clean
            % migration -- so the corpus size is asserted before anything else.
            % MEASURED from Dab.zip (python zip listing, 2026-10-21): 27,561
            % documents, 14,644 in the two Dabrowska sessions, 12,917 in the 14
            % corpus-B sessions.
            verifyEqual(testCase, [testCase.ReadCount testCase.ExcludedCount], ...
                [27561 12917], sprintf( ...
                ['Dab.zip did not read as 27561 documents with 12917 of corpus B ' ...
                 'filtered out (read %d, excluded %d)'], ...
                testCase.ReadCount, testCase.ExcludedCount));
            verifyEqual(testCase, numel(testCase.Bodies), 14644, sprintf( ...
                ['the Dabrowska half did not read as 14644 documents (got %d); ' ...
                 'every assertion here would be about a different corpus'], ...
                numel(testCase.Bodies)));
            verifyGreaterThan(testCase, testCase.Result.summary.total, 0, ...
                'the migration saw no documents at all');

            % HARD: the whole corpus migrates with nothing quarantined.
            verifyEmpty(testCase, testCase.Result.quarantine, ...
                quarantineDiag(testCase.Result));

            % THE GRAPH CLOSES. The fan-out mints subjects + typed statements
            % that reference each other and the row's ontology terms; a dangling
            % edge among 6,205 fanned-out rows would show here.
            verifyEqual(testCase, testCase.Result.references.orphan_count, 0, ...
                sprintf('the migrated graph does not close: %d orphan(s). %s', ...
                    testCase.Result.references.orphan_count, ...
                    resultDiag(testCase.Result)));
            verifyGreaterThan(testCase, testCase.Result.references.edges_examined, 0, ...
                ['the reference sweep examined 0 edges, so its 0 orphans is a ' ...
                 'statement about the sweep and not about the corpus']);
        end

        function testEveryDocumentThatDidNotConvertDidSoDeliberately(testCase)
            % REPORT-ONLY ON THIS FIRST LANDING (see the class header). The
            % pass-1 conversion census names every class a single-document
            % migrator handed straight back; the deliberate-vs-accidental split
            % is read from THIS run's output before it is pinned. The
            % denominator IS asserted -- a census that read nothing is the
            % silentLoss failure and must not masquerade as "all converted".
            s = testCase.Result.summary;

            fprintf(['\n  PASS-1 CONVERSION CENSUS (Dab)\n' ...
                     '    DENOMINATOR: %d document(s) read, %d migrated, ' ...
                     '%d quarantined\n' ...
                     '    unconverted (migrator returned its input): %d\n' ...
                     '    fragments (emitted, but hollow):           %d\n'], ...
                s.total, s.migrated_count, s.quarantine_count, ...
                s.unconverted_count, s.fragment_count);
            ndi.unittest.migrate.printClassTable(s.unconverted_by_class, '    unconverted');
            ndi.unittest.migrate.printClassTable(s.fragment_by_class,    '    fragment');

            verifyEqual(testCase, s.total, 14644, ...
                'the pass did not see 14644 documents; this figure is about a different corpus');

            % A FRAGMENT IS NEVER DELIBERATE -- a document the migrator DID emit
            % that carries nothing (the isFragment failure). 0 on Dab's DID side.
            verifyEqual(testCase, s.fragment_count, 0, sprintf( ...
                ['%d document(s) migrated to a FRAGMENT. A passthrough is a ' ...
                 'deferral; a fragment is silent loss.'], s.fragment_count));
        end

        function testNoV1DocumentSurvivesUnfoldedInTheFinalOutput(testCase)
            % THE BAR-2 INSTRUMENT, report-only on this first landing. The
            % census above counts pass 1; it cannot see the SECOND PASSES that
            % run afterward (stimulusPresentationToTimed-
            % Sequence, resolveDeferredBaths, resolveResponseParameters), so a
            % class that reads "unconverted" there can still reach decided shape.
            % The only sound test of "is this corpus fully at decided shape" is
            % the FINAL output: a v1 SOURCE class name still labelling a
            % destination document did not fold. Measured before it is asserted.
            src = testCase.Bodies;
            dst = destinationBodies(testCase.Result.destination);
            survivors = ndi.unittest.migrate.finalV1SurvivorCensus( ...
                reshape(src, 1, []), reshape(dst, 1, []));

            fprintf(['\n  BAR-2 FINAL-OUTPUT V1 SURVIVOR CENSUS (Dab)\n' ...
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
            verifyEqual(testCase, numel(src), 14644, ...
                'the source census did not read 14644 documents');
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
            ndi.unittest.migrate.verifyVariableCensusPrinted(testCase, 'Dab (NDI, after ndi.migrate.local)', dst);
        end

        function testTheMigratedSessionOpensAndReadsBackThroughNDI(testCase)
            % THE HEADLINE. If this errors, nothing below it is meaningful. Dab
            % holds two sessions in ONE migrated database, so this opens ONE of
            % them -- the `session` document whose session holds the most
            % migrated documents (Dabrowska_Electrophysiology; the other is the
            % 3-document `dabrowska_2025` dataset session, whose read-back
            % would be empty by construction) -- and confirms NDI can reach
            % it on the did2sqlite backend. Per-session object COUNTS are
            % printed, not pinned, on this first landing. What IS asserted: the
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

            fprintf(['\n  READ-BACK (one of Dab''s session(s))\n' ...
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
                fileparts(testCase.Result.destination), 'Dab');
            testCase.verifyNotEmpty(R.checks, 'no comparison was made');
            testCase.verifyEmpty(R.mismatches, strjoin(R.mismatches, newline));
        end

        function testTheStimulatorsReadTheSameWithoutTheirManipulations(testCase)
            % Decided by Jess Haley, 2026-11-09, did-schema
            % did_v2_standing_wiring_plan.md [stimulator manipulation
            % dropped], [probe map rows compared as a set]: on a copy of the
            % GENERIC migrated output, with old data added (one Stimulator
            % manipulation per wiring relation and epoch that has none, as
            % DID-matlab wrote before #466; the migration still writes the
            % 12 bath rows naming another subject) and then with every
            % per-epoch Stimulator manipulation removed, every system's
            % ingested probe maps (as sets), its reader's v2 clocks and the
            % stimulators getprobes finds, with their epoch tables, are the
            % same, and the same as the decided shape's
            % (ndi.unittest.migrate.stimulatorRowsWithoutManipulation).
            %
            % The generic output only, not the Dabrowska map's (MappedRoot):
            % did-schema docs/plans/did_v2_go_forward_class_audit.md [Dab gets
            % a v2 import] (Jess Haley, 2026-11-12): Dab gets a per-dataset v2
            % import instead of the map on migrated output, the map is not
            % extended, and the nested-day "another animal" re-attribution
            % moves to that import. On the mapped output the one bath with two
            % slices (bath_221202_BNSTI_SCN_a, 11 nested-date epochs; the map's
            % "element observes-relations ... ambiguous 1") had its per-epoch
            % slice only on the manipulation (run 42743091429).
            R = ndi.unittest.migrate.stimulatorRowsWithoutManipulation( ...
                fileparts(testCase.Result.destination), 'Dab (generic)');
            testCase.verifyGreaterThan(R.added, 0, 'no old-data Stimulator manipulation was added (nothing measured)');
            testCase.verifyGreaterThan(R.removed, 0, 'no Stimulator manipulation was removed (nothing measured)');
            testCase.verifyGreaterThan(R.stimulators, 0, 'getprobes found no stimulator (nothing measured)');
            testCase.verifyNotEmpty(R.checks, 'no comparison was made');
            testCase.verifyEmpty(R.mismatches, strjoin(R.mismatches, newline));
        end

        function testObservesRetirementIsCounted(testCase)
            % Decided by Jess Haley, 2026-11-26 [no observes relation in v2]
            % (did-schema did_v2_standing_wiring_plan.md): v2 has no
            % `observes` relation; NDI's second pass reads each element's v1
            % `subject_id` directly, and the animal is the `entity_id` of
            % the observations and manipulations made with the element, or,
            % where none names it, is carried as the element's subject
            % ([one-field carry in the migration report], 2026-11-19).
            % Dab holds no presentations. Of its 1,605 baths, 1,172 are
            % carried for their units (carry-155, [Dab bath units are
            % Dabrowska's]). Until 2026-12-22 the other 433 were not left as
            % bath manipulations either (carry-157 for no clock record; after
            % [bath clock from the ingested epoch table] still not, run job
            % 155664707086, 2026-12-19), so this test expected 0 baths and 0
            % elements named by one.
            % CHANGED 2026-12-22 for Decided by Jess Haley, 2026-12-18 [bath
            % clock from the ingested epoch table] (did-schema
            % did_v2_go_forward_class_audit.md: "baths take their clock in
            % the same order as stimulus presentations: a clock record, then
            % the ingested epoch table of the daq system whose probe map
            % names the element, then the existing fallbacks"), whose NDI
            % build VH-Lab/NDI-matlab#1465 (the bath's clock_owner_id) lets
            % the epoch anchor fold keep them: a bath with a table clock that
            % no chemical check carries (carry-180) is now a bath
            % manipulation (value kind formulation). Dab run 50970900445: 432
            % baths with a table clock, 79 carried for an unmapped chemical,
            % 353 bath manipulations (bath anchors seen 353, 0 carried for no
            % epoch time) naming 128 instruments. The expected count is read
            % from resolveDeferred's and the epoch anchor fold's own reports
            % (no Dab bath has a clock record, so every bath the chemical
            % check reaches has a table clock), not hard-coded; the elements
            % a bath names now read their subject from it (named_by_bath),
            % and the rest of the stimulators' subjects are still carried
            % (read back from the carried fields, checked below). The bath
            % rule itself is TestObservesRetirement's.
            % INVERTED 2026-11-27 for [no observes relation in v2]: until
            % then this test counted the `observes` relations retired on a
            % presentation, on a bath, and with the subject carried
            % (retired_by_presentation, retired_by_bath, retired_carried:
            % 0, 0, 200 in Dab run 45916451788); it now counts the elements
            % named by each statement and carried, and that no `observes`
            % relation is left (verifyObservesRetirement).
            r = ndi.unittest.migrate.verifyObservesRetirement(testCase, testCase.Result, 'Dab');
            testCase.verifyEqual(r.named_by_presentation, 0, ...
                'a Dab element''s subject was read from a presentation Dab does not hold');
            [converted, d, fold] = convertedDabBaths(testCase, testCase.Result);
            fprintf(['    baths converted ([bath clock from the ingested epoch table]): ' ...
                '%d of %d deferral(s) (table clock %d, carried for an unmapped chemical %d, ' ...
                'for no epoch time %d; bath anchors seen %d); bath manipulations %d ' ...
                'naming %d instrument(s); elements named by a bath %d\n'], converted, ...
                d.deferred_seen, d.baths_clock_from_epochtable, ...
                d.baths_carried_unmapped_chemical, fold.carried_no_epoch_time, ...
                fold.bath_anchors_seen, r.bath_manipulations, r.bath_instruments, r.named_by_bath);
            testCase.verifyGreaterThan(converted, 0, ...
                'no Dab bath takes its clock from the ingested epoch table (nothing measured)');
            testCase.verifyEqual(fold.bath_anchors_seen, converted, ...
                'the epoch anchor fold saw a different number of baths than resolveDeferred converted');
            testCase.verifyEqual(r.bath_manipulations, converted, ...
                ['the Dab bath manipulations are not the baths [bath clock from the ingested ' ...
                 'epoch table] converts (table clock, not carried for an unmapped chemical ' ...
                 'or for no epoch time)']);
            testCase.verifyGreaterThan(r.named_by_bath, 0, ...
                'no Dab element''s subject was read from the bath manipulations made with it');
            testCase.verifyLessThanOrEqual(r.named_by_bath, r.bath_instruments, ...
                'more elements were named by a bath than the baths name instruments');
            testCase.verifyGreaterThan(r.carried, 0, ...
                'no Dab element''s subject was carried (nothing measured)');
            % [one-field carry in the migration report]: an element whose
            % statements do not give its v1 subject back reads that subject
            % from the carried fields (0 included)
            n = ndi.unittest.migrate.verifyCarriedSubjects(testCase, testCase.Result, ...
                testCase.Bodies, 'Dab');
            testCase.verifyEqual(n, r.carried, 'not every carried element was checked');
        end

        function testReadPhasesAreNoSlowerThanV1(testCase)
            % Jess Haley, 2026-11-06: "Speed can't be slower than v1. We
            % need to match or beat." Every session of Dab is read in five
            % phases (subjects, getelements, the elements' facts and epoch
            % tables, getprobes with probe epoch tables, the acquisition
            % systems' epoch tables), before migration and after, each side
            % in a freshly opened session doing the same work
            % (ndi.unittest.migrate.readPhaseTimings). NDI_PROFILE_READS=1
            % profiles the v2 phases (report-only).
            T = ndi.unittest.migrate.readPhaseTimings(testCase.Bodies, ...
                fileparts(testCase.Result.destination), 'Dab', ...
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

        function testStrainsAfterTheSecondPass(testCase)
            % [openMINDS minted ids are an accepted loss], [lab-made strain
            % ids are an accepted loss too] and [strain fields checked after
            % the second pass] (Jess Haley, 2026-11-19, did-schema
            % did_v2_go_forward_class_audit.md): one strain entity per strain
            % name per session, one instance_of per subject, no openminds:
            % id on a strain, and every v1 Strain's species, genetic strain
            % type, background strain, description and child edges carried
            % by the strain entity the second pass rebuilt
            % (ndi.unittest.migrate.verifyStrainsAfterSecondPass).
            ndi.unittest.migrate.verifyStrainsAfterSecondPass(testCase, ...
                testCase.Result, testCase.Bodies, ...
                destinationBodies(testCase.Result.destination), 'Dab');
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
                testCase.Result, testCase.Bodies, 'Dab');
        end

        function testTheSameObjectsBeforeAndAfterMigration(testCase)
            % Object-level equivalence over the whole corpus
            % (VH-Lab/NDI-matlab#785; Jess Haley, 2026-11-03, queued it):
            % every session of Dab, opened through ndi.session.dir before
            % migration (the same documents in a DID v1 database) and after
            % (a copy of the migrated database), must give the same
            % subjects, subject facts, elements, probes, probe epoch tables,
            % acquisition systems and their epochs, and element epochs; and
            % a document added to a migrated session must read back after
            % reopening. Every category prints its denominator first
            % (ndi.unittest.migrate.corpusObjectEquivalence). Apparatus and
            % equipment entities have no v1 subject object to compare with,
            % so they are counted, not compared. Probe epoch tables: 12 of
            % Dab's 762 probes, evenly spaced (all 762 did not finish in
            % 180 minutes, run 41721521588); every acquisition-system epoch
            % table, probe maps included, is still read whole.
            %
            % RUNS AGAIN since the migrated epoch-read speed fix (Jess
            % Haley, 2026-11-06: "Yes, build the speed fix now"). It was
            % skipped while one acquisition system's epoch table was rebuilt
            % from about 13 database searches per ingested epoch (0.86 s +
            % 2 x 0.34 s per epoch over 1,604 epochs, run 41876678241) and
            % getprobes did not return in 4.5 hours (run 41823644325). The
            % epochs are now read a kind of document at a time
            % (ndi.vintage.ingestedEpochs 'Batch', ndi.vintage.ingestedArchives)
            % and did2 starts a session-scoped search from its edge
            % (DID-matlab compileQuery). 'CountSearches' prints, report-only,
            % the searches per epoch one epoch at a time and batched.
            R = ndi.unittest.migrate.corpusObjectEquivalence(testCase.Bodies, ...
                fileparts(testCase.Result.destination), 'Dab', ...
                'MaxProbeEpochTables', 12, 'CountSearches', true);
            ndi.unittest.migrate.verifyObjectEquivalence(testCase, R);
            % The corpus counterpart of ndi.unittest.file.TestDatabaseHeldEpochs/
            % testAHeldEpochReadsWithTheSessionFolderEmpty: the migrated
            % session, read from its .ndi alone, lists the v1 session's
            % epochs and its folder scan finds nothing (R.heldEpochs).
            ndi.unittest.migrate.verifyHeldEpochsFolderEmpty(testCase, R);
        end

        function testBathsInOsmOrSaturationAreCarriedAsV1(testCase)
            % Decided by Jess Haley, 2026-11-03 [Dab bath units are
            % Dabrowska's] (did-schema did_v2_go_forward_class_audit.md): the
            % Dabrowska bath rows stated in "osm" and "saturation" (the aCSF and
            % cutting solution, +dabrowska/dabrowska_mixtures.json) are not read
            % by the generic stage; each such bath is carried whole as v1
            % (carry-155) until the Dabrowska dataset map states their meaning.
            % The slices and tetanus runs below are minted from the v1 bath
            % stimulators, so they do not depend on the baths converting.
            expected = {};
            for k = 1:numel(testCase.Bodies)
                txt = testCase.Bodies{k};
                if ~contains(txt, '"stimulus_bath"'); continue; end
                b = jsondecode(txt);
                if ~isempty(ndi.migrate.internal.bathUnreadUnitRows(b))
                    expected{end+1} = ndi.document.idOf(b); %#ok<AGROW>
                end
            end
            r = testCase.Result.secondPass.deferred;
            assertNotEmpty(testCase, r, 'resolveDeferred reported nothing');
            fprintf(['\n  BATHS IN OSM / SATURATION (Dab)\n    deferrals read %d; v1 baths ' ...
                'with such a row %d; carried as v1 %d\n'], r.deferred_seen, ...
                numel(expected), r.baths_carried_unread_unit);
            verifyGreaterThan(testCase, numel(expected), 0, ...
                'no Dab bath has an osm or saturation row: this checks nothing');
            verifyEqual(testCase, r.baths_carried_unread_unit, numel(expected));
            % the carry-155 rows exactly; since audit batch 2 (b) (2026-11-26)
            % the step also records carry-157 rows, checked by
            % testBathsTakeTheirClockFromTheIngestedEpochTable
            is155 = strcmp({r.carry_rows.row}, 'carry-155');
            verifyEqual(testCase, sort({r.carry_rows(is155).id}), sort(expected));
            % CHANGED 2026-12-19 for [bath clock from the ingested epoch
            % table] (Jess Haley, 2026-12-18; VH-Lab/DID-matlab#701): the
            % baths that now pass the clock check reach the chemical check, so
            % the step also records carry-180 rows ([NDI's bath converter
            % carries an unmapped chemical], 2026-11-30): 79 in Dab run job
            % 155664707086 on e15ccbfff ("a chemical no table maps and the
            % term registry does not hold (carry-180): 79 of 1605").
            verifyTrue(testCase, all(ismember({r.carry_rows.row}, ...
                {'carry-155', 'carry-157', 'carry-180'})));
            dst = destinationBodies(testCase.Result.destination);
            stamp = containers.Map('KeyType', 'char', 'ValueType', 'char');
            for k = 1:numel(dst)
                b = dst{k};
                if strcmp(b.document_class.class_name, 'stimulus_bath')
                    stamp(ndi.document.idOf(b)) = char(b.document_class.schema_version);
                end
            end
            for k = 1:numel(expected)
                verifyTrue(testCase, isKey(stamp, expected{k}) ...
                    && strcmp(stamp(expected{k}), 'did_v1'), ...
                    sprintf('bath %s is not stored as a v1 document', expected{k}));
            end
        end

        function testBathsTakeTheirClockFromTheIngestedEpochTable(testCase)
            % [one-reading quick answers] Q2 and [no invented values] (Jess
            % Haley, 2026-10-26, did-schema did_v2_go_forward_class_audit.md;
            % built in NDI 2026-11-26, audit batch 2 (b)): a bath whose epoch
            % has no clock record for its stimulator is carried as v1
            % (carry-157), not anchored on an assumed 'dev_local_time'.
            % INVERTED 2026-12-19 for Jess Haley's decision of 2026-12-18
            % [bath clock from the ingested epoch table] (did-schema
            % did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#701): a
            % clock record, then the ingested epoch table of the daq system
            % whose probe map names the stimulator, then the fallbacks, as for
            % stimulus presentations. Until then this test
            % (testBathsWithNoClockRecordAreCarriedAsV1) expected every bath
            % the unit check does not carry to be carried here, because no
            % (stimulator, epoch) pair of a Dab bath has an element_epoch or
            % an epochclocktimes (1,605 of 1,605, measured 2026-11-26): 433,
            % as DID-matlab's resolveDeferredBaths carried them (#325). Now a
            % bath is carried here only when the ingested epoch table gives
            % no clock either. Measured 2026-12-19 on the Dab v1 bodies (the
            % resolver under Octave): 1,604 of 1,605 baths have a matching
            % table naming dev_local_time and exp_global_time; the one that
            % does not has no epochfiles_ingested for its epoch. EXPECTED is
            % computed from the v1 bodies directly (ingestedTableClocks), not
            % through the resolver under test.
            clockKeys = containers.Map('KeyType', 'char', 'ValueType', 'logical');
            baths = {};
            for k = 1:numel(testCase.Bodies)
                txt = testCase.Bodies{k};
                if contains(txt, '"element_epoch"') || contains(txt, '"epochclocktimes"')
                    b = jsondecode(txt);
                    cn = b.document_class.class_name;
                    ep = '';
                    if isfield(b, 'epochid') && isfield(b.epochid, 'epochid')
                        ep = char(b.epochid.epochid);
                    end
                    if strcmp(cn, 'element_epoch') && isfield(b, 'element_epoch') ...
                            && ~isempty(b.element_epoch.epoch_clock)
                        clockKeys([char(edgeOf(b, 'element_id')) '|' ep]) = true;
                    elseif strcmp(cn, 'epochclocktimes') && isfield(b, 'epochclocktimes') ...
                            && ~isempty(b.epochclocktimes.clocktype)
                        clockKeys(['*|' ep]) = true;
                    end
                elseif contains(txt, '"stimulus_bath"')
                    baths{end+1} = jsondecode(txt); %#ok<AGROW>
                end
            end
            tableKeys = ingestedTableClocks(testCase.Bodies);
            expected = {};
            fromTable = {};
            for k = 1:numel(baths)
                b = baths{k};
                if ~isempty(ndi.migrate.internal.bathUnreadUnitRows(b))
                    continue;   % carry-155 first
                end
                ep = char(b.epochid.epochid);
                st = char(edgeOf(b, 'stimulus_element_id'));
                if ~isempty(ep) && ~isempty(st) && ~isKey(clockKeys, [st '|' ep]) ...
                        && ~isKey(clockKeys, ['*|' ep])
                    if isKey(tableKeys, [st '|' ep])
                        fromTable{end+1} = char(ndi.document.idOf(b)); %#ok<AGROW>
                    else
                        expected{end+1} = char(ndi.document.idOf(b)); %#ok<AGROW>
                    end
                end
            end
            r = testCase.Result.secondPass.deferred;
            assertNotEmpty(testCase, r, 'resolveDeferred reported nothing');
            fprintf(['\n  BATHS WITH NO CLOCK RECORD (Dab)\n    baths read %d; deferrals ' ...
                'read %d; with no clock record but an ingested epoch table %d ' ...
                '(clock from the table %d); with neither %d; carried as v1 ' ...
                '(carry-157) %d\n'], numel(baths), r.deferred_seen, ...
                numel(fromTable), r.baths_clock_from_epochtable, numel(expected), ...
                r.baths_carried_no_clock);
            verifyGreaterThan(testCase, numel(baths), 0, 'the denominator: no Dab bath was read');
            verifyGreaterThan(testCase, numel(fromTable), 0, ...
                'no Dab bath has an ingested epoch table: this checks nothing');
            verifyEqual(testCase, r.baths_clock_from_epochtable, numel(fromTable));
            verifyEqual(testCase, r.baths_carried_no_clock, numel(expected));
            is157 = strcmp({r.carry_rows.row}, 'carry-157');
            verifyEqual(testCase, sort({r.carry_rows(is157).id}), sort(expected));
            % what became of the baths with a table clock, printed for the
            % record (2026-12-19): the chemical check (carry-180) and the
            % epoch anchor fold (no epoch time on their clock, carry-157)
            fold = testCase.Result.secondPass.epochAnchorFold;
            if isstruct(fold) && isfield(fold, 'bath_anchors_seen') ...
                    && isfield(fold, 'carried_no_epoch_time')
                fprintf(['    with a table clock %d: carried for an unmapped chemical ' ...
                    '(carry-180) %d of the step''s %d; epoch anchor fold: bath anchors ' ...
                    'seen %d, carried for no epoch time (carry-157) %d\n'], ...
                    numel(fromTable), r.baths_carried_unmapped_chemical, ...
                    r.deferred_seen, fold.bath_anchors_seen, fold.carried_no_epoch_time);
            end
            dst = destinationBodies(testCase.Result.destination);
            stamp = containers.Map('KeyType', 'char', 'ValueType', 'char');
            for k = 1:numel(dst)
                b = dst{k};
                if strcmp(b.document_class.class_name, 'stimulus_bath')
                    stamp(ndi.document.idOf(b)) = char(b.document_class.schema_version);
                end
            end
            for k = 1:numel(expected)
                verifyTrue(testCase, isKey(stamp, expected{k}) ...
                    && strcmp(stamp(expected{k}), 'did_v1'), ...
                    sprintf('bath %s is not stored as a v1 document', expected{k}));
            end
        end

        function testElementsWhoseProbeMapsNameAnotherSubjectAreCarriedAsV1(testCase)
            % Decided by Jess Haley, 2026-11-26 [element whose probe maps
            % name another subject is malformed] (did-schema
            % did_v2_go_forward_class_audit.md; built by DID-matlab's
            % +migrators_j/element.m, carry-170): a v1 element whose epoch
            % probe maps name a subject other than its own `subject_id` is
            % malformed v1 and is carried whole. In Dab these are the 4
            % two-subject recording probes carry-170 already carried and the
            % two bath stimulators bath_230616_BNSTIII_a and
            % bath_230620_BNSTIII_a (VH-Lab/NDI-matlab#1309), which are then
            % no longer read back twice by verifyCarriedSubjects (which stays
            % as strict as it is, testObservesRetirementIsCounted). EXPECTED
            % is computed from the v1 bodies directly, joining a probe-map row
            % to its element by (session, name, reference) as DID-matlab's
            % probemapSubjects does, not through the migrator under test.
            subjName = containers.Map('KeyType', 'char', 'ValueType', 'char');
            rowSubjects = containers.Map('KeyType', 'char', 'ValueType', 'any');
            els = {};
            for k = 1:numel(testCase.Bodies)
                txt = testCase.Bodies{k};
                if ~(contains(txt, '"element"') || contains(txt, '"subject"') ...
                        || contains(txt, 'epochprobemap'))
                    continue;
                end
                b = jsondecode(txt);
                if ~isfield(b, 'document_class'); continue; end
                switch char(b.document_class.class_name)
                    case 'subject'
                        subjName(char(ndi.document.idOf(b))) = strtrim(char(b.subject.local_identifier));
                    case 'element'
                        els{end+1} = b; %#ok<AGROW>
                    case 'epochfiles_ingested'
                        pm = b.epochfiles_ingested.epochprobemap;
                        if ~ischar(pm) || isempty(pm); continue; end
                        rows = probemapRows(pm);
                        for r = 1:numel(rows)
                            row = rows{r};
                            if isempty(row{3}); continue; end
                            key = strjoin({strtrim(char(b.base.session_id)), row{1}, row{2}}, char(9));
                            if isKey(rowSubjects, key)
                                rowSubjects(key) = unique([rowSubjects(key), row(3)], 'stable');
                            else
                                rowSubjects(key) = row(3);
                            end
                        end
                end
            end
            expected = {};
            names = {};
            for k = 1:numel(els)
                b = els{k};
                sj = strtrim(char(edgeOf(b, 'subject_id')));
                if isempty(sj) || ~isKey(subjName, sj); continue; end
                key = strjoin({strtrim(char(b.base.session_id)), strtrim(char(b.element.name)), ...
                    refAsText(b.element.reference)}, char(9));
                if ~isKey(rowSubjects, key); continue; end
                named = rowSubjects(key);
                if any(~strcmp(named, subjName(sj)) & ~strcmp(named, sj))
                    expected{end+1} = char(ndi.document.idOf(b)); %#ok<AGROW>
                    names{end+1} = strtrim(char(b.element.name)); %#ok<AGROW>
                end
            end
            fprintf(['\n  ELEMENTS WHOSE PROBE MAPS NAME ANOTHER SUBJECT (Dab)\n    elements read %d; ' ...
                'named by a probe-map row with a subject %d; naming another subject %d: %s\n'], ...
                numel(els), numel(rowSubjects.keys), numel(expected), strjoin(names, ', '));
            verifyGreaterThan(testCase, numel(els), 0, 'the denominator: no Dab element was read');
            for nm = {'bath_230616_BNSTIII_a', 'bath_230620_BNSTIII_a'}
                verifyTrue(testCase, any(strcmp(names, nm{1})), ...
                    sprintf('%s: its probe-map rows no longer name a second subject', nm{1}));
            end
            dst = destinationBodies(testCase.Result.destination);
            stamp = containers.Map('KeyType', 'char', 'ValueType', 'char');
            for k = 1:numel(dst)
                b = dst{k};
                if any(strcmp(expected, char(ndi.document.idOf(b))))
                    stamp(char(ndi.document.idOf(b))) = char(b.document_class.schema_version);
                end
            end
            for k = 1:numel(expected)
                verifyTrue(testCase, isKey(stamp, expected{k}) ...
                    && strcmp(stamp(expected{k}), 'did_v1'), ...
                    sprintf('element %s (%s) is not stored as a v1 document', expected{k}, names{k}));
            end
        end

        function testTheGenericStageLeavesTheSlicesToTheMap(testCase)
            % [sliceTetanus to Dab map] (Jess Haley, 2026-10-25): the generic
            % stage makes no slice and no tetanus run, and carries the 635
            % before/after approach documents whole as v1 (carry-165).
            verifyFalse(testCase, isfield(testCase.Result.secondPass, 'sliceTetanus'), ...
                'ndi.migrate.local still reports a slice / tetanus step');
            dst = destinationBodies(testCase.Result.destination);
            tet = 0; slices = 0; approachV1 = 0; approachOther = 0;
            for k = 1:numel(dst)
                b = dst{k};
                cn = b.document_class.class_name;
                if strcmp(cn, 'manipulation') && isTetanusVariable(b)
                    tet = tet + 1;
                elseif strcmp(cn, 'entity') && ~isempty(entityTypeOf(b)) ...
                        && ndi.v2.vocabIs('entity_type', entityTypeOf(b), 'tissue') ...
                        && startsWith(entityNotes(b), 'brain slice')
                    slices = slices + 1;
                elseif strcmp(cn, 'openminds_stimulus')
                    if strcmp(char(b.document_class.schema_version), 'did_v1')
                        approachV1 = approachV1 + 1;
                    else
                        approachOther = approachOther + 1;
                    end
                end
            end
            fprintf(['\n  GENERIC STAGE (Dab), before the map: %d document(s); tetanus ' ...
                'manipulations %d, slices %d; openminds_stimulus as v1 %d, other %d\n'], ...
                numel(dst), tet, slices, approachV1, approachOther);
            verifyGreaterThan(testCase, numel(dst), 0, 'the generic destination read zero documents');
            verifyEqual(testCase, [tet slices approachV1 approachOther], [0 0 635 0]);
        end

        function testTheMapReproducesTheSecondPassStep(testCase)
            % The census the second-pass step printed on the Dab corpus before
            % the move (run 42163755800, NDI-matlab c94cc5ed1, "SLICE /
            % TETANUS (Dabrowska)"), field by field: generic stage + map must
            % reproduce it ([sliceTetanus to Dab map]). The migrated-document
            % denominator is printed, not pinned: the map reads the finished
            % database, the step read the batch part-way through the pass.
            %
            % MOVED BY 1592 for [stimulator manipulation dropped] (Jess Haley,
            % 2026-11-09, did-schema did_v2_standing_wiring_plan.md; built by
            % DID-matlab #466, 1048e449): the generic stage no longer writes
            % the per-epoch Stimulator manipulation (a term_manipulation) for
            % a stimulator row its wiring and element hold. Dab had 1604 (the
            % 1604 removed by testTheStimulatorsReadTheSameWithoutTheirManipulations
            % in run 44033836518, before #466); 12 are still written (bath
            % rows naming another subject; 12 removed in run 44066834018).
            % The step re-attributed 1592 of them, none of the 12, so the
            % epoch statements examined and matched, the documents
            % re-attributed and the term_manipulation re-attributions each
            % drop by 1592 (run 44066834018: 3617, 3591, 4190, 0); every
            % other field is the step's.
            %
            % MOVED BY 201 for [Dab stimulators with deferred baths read the
            % animal] (Jess Haley, 2026-11-19, did-schema
            % did_v2_go_forward_class_audit.md; answer "A"), after [bath
            % manipulation retires observes] and [stimulator subject carried
            % as needing information] (VH-Lab/NDI-matlab#1279): NDI's second
            % pass now retires all 202 stimulators' `observes` relations
            % before the map runs (run 44489261942: 147 retired by a bath,
            % 55 with the animal carried in the migration report), so the map
            % finds no element `observes` relation to move to a slice
            % (examined, matched, ambiguous: 202, 201, 1 -> 0, 0, 0; those
            % three counters were removed with the map's `observes` branch
            % for [no observes relation in v2], Jess Haley, 2026-11-26) and
            % re-attributes 201 fewer documents (4190 -> 3989, the same in
            % reattributions_applied). The 147 still read their slice: the
            % map moved their baths (formulation_manipulation 433, as
            % before; 0 since the MOVED BY 433 note below). The 55 whose only baths are carried as v1 (the
            % OSM/saturation deferrals) read the animal, carried, until those
            % baths are imported. Every other field is unchanged.
            %
            % MOVED for [recording attribution only for recordings] and [Dab
            % map re-parents region parts under slices] (Jess Haley,
            % 2026-11-26, did-schema did_v2_go_forward_class_audit.md; this
            % branch, VH-Lab/NDI-matlab#1308). The probe locations now stay
            % observations about the probe, so the generic stage's 'located'
            % step puts the 4737 located statements (3158 observations, 1579
            % manipulations, Dab run 45764708268) on 166 BNST parts of the
            % animals. The map matches each such statement as it matched the
            % same statement about the animal (epoch statements examined,
            % matched, unmatched and the by-class counts below are the step's,
            % unchanged) and moves it onto its slice's BNST part, so the chain
            % is animal -> slice -> region:
            %   * the 400 probe locations are no longer statements about the
            %     animal, so none is an unanchored statement to move
            %     (unanchored examined, matched, ambiguous 400, 398, 2 -> 0,
            %     0, 0; term_observation 398 -> 0; documents re-attributed
            %     and re-attributions applied -398);
            %   * one BNST part per slice: 201 slices hold a located
            %     statement (203 slices, less the two whose patch probes are
            %     carried as v1 with their 25 epochs: Vm_/I_230616_BNSTIII_a
            %     and Vm_/I_230620_BNSTIII_a), each 3 documents (entity, kind
            %     assertion, part_of; no laterality on Dab): documents minted
            %     and minted folded +603;
            %   * every one of the 166 animal parts moves (31 over several
            %     slices: 27 over two, 4 over three, read from the v1 probe
            %     maps), and its 3 documents go: documents removed and
            %     removals applied +498.
            r = testCase.MapReport;
            assertNotEmpty(testCase, r, 'the Dabrowska map did not run');
            verifyGreaterThan(testCase, r.migrated_documents_read, 0, ...
                'the map read zero migrated documents');
            % the baths [bath clock from the ingested epoch table] converts
            % (see the MOVED BY +baths note below), read from the generic
            % stage's own reports, as `loc` below is
            baths = convertedDabBaths(testCase, testCase.Result);
            fprintf('\n  DAB MAP: %d bath manipulation(s) from the generic stage to re-attribute\n', baths);
            before = struct( ...
                'v1_documents_read', 14644, 'epoch_index_entries', 1605, ...
                'stimulators', 202, 'slice_bath_stimulators', 202, ...
                'stimulators_not_a_slice_bath', 0, 'stimulators_animal_mismatch', 0, ...
                'slices', 203, 'new_animals', 1, 'epochs_on_a_nested_date', 11, ...
                'new_animal_strain_assertions_copied', 1, ...
                'epoch_statements_examined', 5209 - 1592 + 1579 - 433 + baths, ...
                'epoch_statements_matched', 5183 - 1592 + 1579 - 433 + baths, ...
                'epoch_statements_unmatched', 26, ...
                'unanchored_statements_examined', 0, 'unanchored_statements_matched', 0, ...
                'unanchored_statements_ambiguous', 0, ...
                'approach_labels', 635, 'runs_examined', 56, ...
                'tetanus_manipulations', 56, 'tetanus_on_new_animal', 1, ...
                'tetanus_with_target_region', 55, 'tetanus_without_target_region', 1, ...
                'tetanus_with_parameters', 9, 'tetanus_without_parameters', 47, ...
                'labels_rebuilt', 635, 'labels_not_rebuilt', 0, 'approach_labels_removed', 635, ...
                'treatment_manipulations_found', 0, ...
                'documents_minted', 520 + 3 * 201, 'minted_folded', 520 + 3 * 201, ...
                'minted_quarantined', 0, ...
                'documents_reattributed', 5782 - 1592 - 201 + 1579 - 433 - 398 + baths, ...
                'documents_removed', 635 + 3 * 166, ...
                'removals_withheld_still_referenced', 0, ...
                'reattributions_applied', 5782 - 1592 - 201 + 1579 - 433 - 398 + baths, ...
                'removals_applied', 635 + 3 * 166, ...
                'replacements_refused_have_files', 0, ...
                'region_parts_of_an_organism', 166, 'region_parts_moved_under_slices', 166, ...
                'region_parts_split_over_slices', 31, ...
                'region_parts_left_animal_has_no_slice', 0, ...
                'region_parts_left_no_statement_on_a_slice', 0, ...
                'region_parts_left_some_statements_stay', 0, ...
                'region_parts_left_named_by_another_document', 0, ...
                'slice_region_parts_minted', 201, ...
                'region_part_statements', 4737, 'region_part_statements_moved', 4737, ...
                'region_part_statements_left_animal_has_no_slice', 0, ...
                'region_part_statements_left_unmatched', 0, ...
                'region_part_statements_left_ambiguous', 0, ...
                'region_part_statements_left_not_tied_to_a_slice', 0);
            % the generic stage's own counts are the denominators of the move
            loc = testCase.Result.secondPass.regionPartsLocated;
            assertNotEmpty(testCase, loc, 'the generic stage reported no located step');
            verifyEqual(testCase, r.region_parts_of_an_organism, loc.parts_minted, ...
                'the map did not find every part the located step made');
            verifyEqual(testCase, r.region_part_statements, ...
                loc.observations_retargeted + loc.manipulations_retargeted, ...
                'the map did not find every statement the located step moved');
            % MOVED BY 1 for DID-matlab #506 (2bdc9f81; [openMINDS minted ids are
            % an accepted loss], Jess Haley, 2026-11-19): the openMINDS subject
            % Strains now convert, so each subject is an `instance_of` its
            % strain entity, and the one new animal gets a copy of its outer
            % animal's (new_animal_strain_assertions_copied 0 -> 1,
            % documents_minted and minted_folded 519 -> 520; Dab run
            % 44656739351). Before #506 the Strains were carried as v1 and no
            % instance_of existed to copy.
            % term_manipulation: 1592 before #466, none now (see above)
            % MOVED BY 1579 for [non-specimen channel groups get their own
            % owner] (Jess Haley, 2026-11-17, did-schema
            % did_v2_go_forward_class_audit.md; built by DID-matlab #515,
            % 243801fb): an ingested `ao` group's owner is a manipulation of
            % the subject, instrument the wired stimulator. Dab writes one
            % voltage_manipulation per stimulator epoch (1579, the same epochs
            % as its 1579 voltage and current observations), and the map
            % re-attributes it to the slice like the epoch's other subject
            % statements: epoch statements examined and matched, documents
            % re-attributed and re-attributions applied each +1579, and
            % voltage_manipulation 1579 in the by-class table (Dab run
            % 44906459934 on 8ca26dbd).
            % MOVED BY 433 for [one-reading quick answers] Q2 (Jess Haley,
            % 2026-10-26; built in NDI 2026-11-26, audit batch 2 (b)): the
            % 433 Dab baths with no clock record for their stimulator's epoch
            % (then testBathsWithNoClockRecordAreCarriedAsV1) are carried as v1
            % (carry-157), so no bath manipulation is written for the map to
            % re-attribute: epoch statements examined and matched, documents
            % re-attributed and re-attributions applied each -433, and
            % formulation_manipulation 433 -> 0 (Dab run 45766472707 on
            % 869fb064: 4763, 4737, 5336, 5336, 0).
            % NOT MOVED for [bath clock from the ingested epoch table] (Jess
            % Haley, 2026-12-18; VH-Lab/DID-matlab#701), measured 2026-12-19
            % in Dab run job 155664707086 on e15ccbfff: 432 of those 433
            % baths now take their clock from the ingested epoch table
            % (testBathsTakeTheirClockFromTheIngestedEpochTable), 79 of them
            % are carried for an unmapped chemical (carry-180), and none of
            % the rest is left a bath manipulation: these counts and
            % testObservesRetirementIsCounted (bath_manipulations 0,
            % named_by_bath 0) passed unchanged in that run. The step count
            % fell from 19385 to 18578 documents at resolveEpochAnchorFold,
            % the fold carrying the assembled baths (carry-157); the count
            % the fold carries is printed by
            % testBathsTakeTheirClockFromTheIngestedEpochTable.
            % MOVED BY +baths (2026-12-22) for the same decision, [bath clock
            % from the ingested epoch table] (Jess Haley, 2026-12-18), once its
            % NDI build VH-Lab/NDI-matlab#1465 (the bath's clock_owner_id)
            % let the epoch anchor fold keep those baths: the baths with a
            % table clock that no chemical check carries are bath
            % manipulations again (formulation, 353 in Dab run 50970900445),
            % and the map re-attributes each to its slice as the second-pass
            % step re-attributed the 433 before the MOVED BY 433 note (V2
            % decision 1 of sliceTetanus: "The baths on it ... are
            % re-attributed from the animal to the slice"). So epoch
            % statements examined and matched, documents re-attributed and
            % re-attributions applied each +baths, unmatched unchanged, and
            % formulation_manipulation 0 -> baths in the by-class table.
            % BATHS is read from the generic stage's reports
            % (convertedDabBaths), not pinned: run 50970900445 gave 5116,
            % 5090, 5090, 5090 and formulation_manipulation 353.
            % MOVED BY 13 for the probe-map subject rule (Jess Haley,
            % 2026-11-26, on #1309: "This is malformed v1", then "Yes";
            % built by DID-matlab's +migrators_j/element.m, carry-170): the
            % two bath stimulators whose rows name a second rat
            % (bath_230616_BNSTIII_a, bath_230620_BNSTIII_a) are carried as v1
            % elements, and the epoch statements made with them that the map
            % does not match grow by 13 (examined and unmatched +13; other
            % manipulations 1591 -> 1604 in the observes census; Dab run
            % 45843345435 on 800da5ac: 4776, 39).
            % MOVED BY -13 for [no stimulator manipulation on a carried row]
            % (Jess Haley, 2026-11-30, did-schema
            % did_v2_go_forward_class_audit.md; built by DID-matlab #557,
            % 43785a0c; VH-Lab/DID-matlab#486): the 25 bath rows of those two
            % carried stimulators no longer write a manipulation, because
            % their epochfiles_ingested is carried whole as v1, so the 13 the
            % map examined and left unmatched are gone (other manipulations
            % 1604 -> 1579, interactions 5237 -> 5212; Dab run 46501044661 on
            % 50270309: 4763, 26).
            % (MERGED 2026-11-30: with the probe locations no longer
            % statements about the animal, term_observation 398 -> 0, as in
            % the MOVED note for [recording attribution only for recordings]
            % above; formulation_manipulation 0 per the MOVED BY 433 note,
            % BATHS per the MOVED BY +baths note.)
            byClass = struct( ...
                'formulation_manipulation', baths, ...
                'voltage_manipulation', 1579, ...
                'voltage_observation', 1579, ...
                'current_observation', 1579);
            f = fieldnames(before);
            for k = 1:numel(f)
                verifyEqual(testCase, r.(f{k}), before.(f{k}), sprintf( ...
                    '%s: the map gives %g, the second-pass step gave %g', ...
                    f{k}, r.(f{k}), before.(f{k})));
            end
            got = r.reattributed_by_class;
            cls = union(fieldnames(got), fieldnames(byClass));
            for k = 1:numel(cls)
                a = 0; if isfield(got, cls{k}); a = got.(cls{k}); end
                e = 0; if isfield(byClass, cls{k}); e = byClass.(cls{k}); end
                verifyEqual(testCase, a, e, sprintf('re-attributed %s', cls{k}));
            end
            verifyEqual(testCase, r.database_documents_after, ...
                r.database_documents_before + r.minted_folded - r.removals_applied, ...
                'the mapped database does not hold before + minted - removed documents');

            % THE CHAIN, read from the mapped database ([slice region chain]):
            % every statement about a region part is about a part of a slice,
            % and the slice is part_of an organism; no region part is left on
            % an animal.
            mapped = destinationBodies( ...
                ndi.database.implementations.database.did2sqlite.FILEIN( ...
                fullfile(testCase.MappedRoot, '.ndi')));
            S = ndi.migrate.internal.etaShape;
            byId = containers.Map('KeyType', 'char', 'ValueType', 'any');
            parentOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
            isPart = containers.Map('KeyType', 'char', 'ValueType', 'logical');
            for k = 1:numel(mapped)
                b = mapped{k};
                byId(ndi.document.idOf(b)) = b;
                if strcmp(S.className(b), 'directed_relation') && strcmp(S.relationName(b), 'part_of')
                    [ch, pa] = S.relationEnds(b);
                    parentOf(ch) = pa;
                elseif S.isStatement(b, 'assertion', 'term') && S.isVariable(b, 'anatomical structure')
                    isPart(S.aboutId(b)) = true;
                end
            end
            isSlice = @(id) isKey(byId, id) && isSliceBody(byId(id));
            isOrganism = @(id) isKey(byId, id) && S.isEntity(byId(id), {'organism'});
            onChain = 0; offChain = 0; parts = containers.Map('KeyType', 'char', 'ValueType', 'logical');
            for k = 1:numel(mapped)
                b = mapped{k};
                if ~any(strcmp(S.direction(b), {'observation', 'manipulation'})); continue; end
                e = S.aboutId(b);
                if ~isKey(isPart, e); continue; end
                if isKey(parentOf, e) && isSlice(parentOf(e)) && isKey(parentOf, parentOf(e)) ...
                        && isOrganism(parentOf(parentOf(e)))
                    onChain = onChain + 1;
                    parts(e) = true;
                else
                    offChain = offChain + 1;
                end
            end
            leftOnAnimal = 0;
            ps = isPart.keys;
            for k = 1:numel(ps)
                if isKey(parentOf, ps{k}) && isOrganism(parentOf(ps{k}))
                    leftOnAnimal = leftOnAnimal + 1;
                end
            end
            fprintf(['\n  SLICE REGION CHAIN (mapped Dab): %d document(s) read; statements about a ' ...
                'region part: on animal -> slice -> region %d, elsewhere %d; parts on the chain %d; ' ...
                'region parts left on an animal %d\n'], numel(mapped), onChain, offChain, ...
                double(parts.Count), leftOnAnimal);
            verifyGreaterThan(testCase, numel(mapped), 0, 'the mapped database read zero documents');
            verifyEqual(testCase, [onChain offChain], [4737 0]);
            verifyEqual(testCase, double(parts.Count), 201);
            verifyEqual(testCase, leftOnAnimal, 0);
        end

        function testSlicesAndTetanusRunsRebuildEveryApproachLabel(testCase)
            % DECIDED BY JESS HALEY 2026-10-21 (dabrowska/V2_decisions.md):
            % each brain slice is an entity `part_of` its animal; one
            % optogenetic-tetanus manipulation per recording run, on the
            % slice, timed by a RELATIVE reference on exp_global_time
            % (relative_to the last "before" epoch; start = that recording's
            % length, duration = the gap to the first "after" recording);
            % the 635 before/after approach documents are dropped because the
            % window rebuilds them (T6). The Nov 28 run filed under the Dec 02
            % animal is its own animal, slice and run.
            %
            % THE LOSSLESS CHECK IS DONE HERE FROM THE DATABASE, not from the
            % pass's report: every v1 label is rebuilt from the windows the
            % database holds and the v1 epoch times.
            r = testCase.MapReport;
            assertNotEmpty(testCase, r, 'the Dabrowska map did not run');
            fprintf(['\n  SLICE / TETANUS REPORT\n    tetanus %d, slices %d, new animals %d, ' ...
                'labels rebuilt %d/%d, approach docs removed %d, minted quarantined %d\n'], ...
                r.tetanus_manipulations, r.slices, r.new_animals, r.labels_rebuilt, ...
                r.approach_labels, r.approach_labels_removed, r.minted_quarantined);
            verifyEqual(testCase, r.minted_quarantined, 0, 'a minted slice/tetanus document quarantined');
            verifyEqual(testCase, r.approach_labels, 635, 'the pass did not read 635 approach labels');
            verifyEqual(testCase, r.tetanus_manipulations, 56, 'expected 56 tetanus runs (55 stimulators + the Nov 28 run)');
            verifyEqual(testCase, r.slices, 203, 'expected 203 slices (202 bath stimulators + the Nov 28 slice)');
            verifyEqual(testCase, r.new_animals, 1, 'expected one new animal (the Nov 28 run)');
            verifyEqual(testCase, [r.tetanus_with_parameters r.tetanus_without_parameters], [9 47], ...
                'expected 9 runs whose TLS folder states 10 Hz / 20 s and 47 plain TLS');
            verifyEqual(testCase, [r.tetanus_with_target_region r.tetanus_without_target_region], [55 1], ...
                'expected a target region on every run but the Nov 28 one (no treatment record)');
            verifyEqual(testCase, r.labels_not_rebuilt, 0, 'the pass itself could not rebuild a label');

            % the MAPPED copy (generic stage + Dabrowska map)
            migrated = destinationBodies( ...
                ndi.database.implementations.database.did2sqlite.FILEIN( ...
                fullfile(testCase.MappedRoot, '.ndi')));
            byId = containers.Map('KeyType', 'char', 'ValueType', 'any');
            for k = 1:numel(migrated)
                byId(ndi.document.idOf(migrated{k})) = migrated{k};
            end
            % did-schema #88 writes no base.name, so the minted documents are
            % told apart by what they ARE (ndi.migrate.internal.sliceTetanus):
            %   tetanus  a manipulation whose variable is EMPTY:0000358
            %            "optogenetic tetanus stimulation"
            %   slice    a tissue entity described as a "brain slice ..."
            %   part_of  a part_of relation whose child is such a slice
            %   animal   an organism described as filed under another animal
            %            ("... nested inside the other animal's date folder")
            tet = {}; sliceIds = {}; animals = 0; survivors = 0;
            for k = 1:numel(migrated)
                b = migrated{k};
                cn = b.document_class.class_name;
                if strcmp(cn, 'manipulation') && isTetanusVariable(b)
                    tet{end+1} = b; %#ok<AGROW>
                elseif strcmp(cn, 'entity') && ~isempty(entityTypeOf(b))
                    desc = entityNotes(b);   % [one free-text field: notes]
                    if ndi.v2.vocabIs('entity_type', entityTypeOf(b), 'tissue') && startsWith(desc, 'brain slice')
                        sliceIds{end+1} = ndi.document.idOf(b); %#ok<AGROW>
                    elseif ndi.v2.vocabIs('entity_type', entityTypeOf(b), 'organism') && contains(desc, 'nested inside')
                        animals = animals + 1;
                    end
                end
                if strcmp(cn, 'openminds_stimulus')
                    survivors = survivors + 1;
                end
            end
            slices = numel(sliceIds);
            sliceParts = 0;
            for k = 1:numel(migrated)
                b = migrated{k};
                if strcmp(b.document_class.class_name, 'directed_relation') ...
                        && ndi.v2.vocabIs('relation', ndi.v2.blockOf(b, 'directed_relation', 'relation', []), 'part_of') ...
                        && any(strcmp(edgeOf(b, 'child_id'), sliceIds))
                    sliceParts = sliceParts + 1;
                end
            end
            fprintf(['  IN THE DATABASE: tetanus manipulations %d, slices %d (part_of %d), ' ...
                'new animals %d, openminds_stimulus left %d\n'], numel(tet), slices, ...
                sliceParts, animals, survivors);
            verifyEqual(testCase, [numel(tet) slices sliceParts animals survivors], [56 203 203 1 0]);

            % ---- the windows, as stored ---------------------------------
            % #88: the window is the manipulation's time_reference_id, a
            % relative_time_reference whose referent_id is the EPOCH entity
            % (its local_identifier the v1 epoch id, its session_id edge the
            % session), its start counted from the epoch's start.
            % The time model (did-schema #449; [times are linked from the
            % time, not the epoch], [a time states its relation to its
            % origin], Jess Haley, 2026-12-02): the window is a
            % `time_reference` whose origin_id is the last labelled epoch and
            % whose origin_relation is BFO:0000062 "preceded by", so its
            % seconds count from the epoch's END (value start 0, end the
            % gap's length; sliceTetanus). Both shapes are read.
            win = struct('stim', {}, 'session', {}, 'epoch', {}, 'start', {}, ...
                'duration', {}, 'fromEnd', {});
            % an epoch's session: its session_id edge where the schema stores
            % it; where membership is stated, the session it is included_in
            % (T21: an epoch is part of its session; [membership is
            % included_in on every schema], Jess Haley, 2026-12-10)
            includedIn = containers.Map('KeyType', 'char', 'ValueType', 'char');
            for k = 1:numel(migrated)
                b = migrated{k};
                if strcmp(b.document_class.class_name, 'directed_relation') ...
                        && ndi.v2.vocabIs('relation', ndi.v2.blockOf(b, 'directed_relation', 'relation', []), 'included_in')
                    c = edgeOf(b, 'child_id');
                    if ~isempty(c); includedIn(char(c)) = char(edgeOf(b, 'parent_id')); end
                end
            end
            for k = 1:numel(tet)
                m = tet{k};
                ref = byId(edgeOf(m, 'time_reference_id'));
                if strcmp(ref.document_class.class_name, 'relative_time_reference')   % #88
                    ep = byId(edgeOf(ref, 'referent_id'));
                    v = ref.relative_time_reference.value;
                    ndi.unittest.migrate.verifyClock(testCase, v.clock, 'exp_global_time');   % by node [clock terms get nodes]
                    st = v.start.seconds; du = v.duration.seconds; fromEnd = false;
                else                                                                     % the time model
                    verifyEqual(testCase, ref.document_class.class_name, 'time_reference', ...
                        'a tetanus window is neither a relative_time_reference nor a time_reference');
                    ep = byId(edgeOf(ref, 'origin_id'));
                    tr = ndi.v2.blockStruct(ref, 'time_reference');   % either layout
                    verifyEqual(testCase, char(tr.origin_relation.node), 'BFO:0000062', ...
                        'a tetanus window counts from its epoch''s end ("preceded by")');
                    st = tr.value.start.seconds;
                    du = tr.value.('end').seconds - st; fromEnd = true;
                end
                epSession = edgeOf(ep, 'session_id');
                if isempty(epSession) && isKey(includedIn, char(ndi.document.idOf(ep)))
                    epSession = includedIn(char(ndi.document.idOf(ep)));
                end
                win(end+1) = struct('stim', edgeOf(m, 'instrument_id'), ...
                    'session', epSession, 'epoch', ndi.v2.blockOf(ep, 'entity', 'local_identifier', ''), ...
                    'start', st, 'duration', du, 'fromEnd', fromEnd); %#ok<AGROW>
            end

            % ---- the v1 epoch times and labels ---------------------------
            t0t1 = containers.Map(); labels = {};
            for k = 1:numel(testCase.Bodies)
                txt = testCase.Bodies{k};
                if contains(txt, '"daqreader_mfdaq_epochdata_ingested"') && contains(txt, 'exp_global_time')
                    b = jsondecode(txt);
                    et = b.daqreader_epochdata_ingested.epochtable;
                    i = find(strcmp(cellstr(et.epochclock), 'exp_global_time'), 1);
                    t0t1([b.base.session_id '|' b.epochid.epochid]) = [et.t0_t1(1, i) et.t0_t1(2, i)];
                elseif contains(txt, '"openminds_stimulus"') && contains(txt, 'optogenetic tetanus')
                    b = jsondecode(txt);
                    labels{end+1} = b; %#ok<AGROW>
                end
            end
            rebuilt = 0; wrong = 0;
            for k = 1:numel(labels)
                b = labels{k};
                d = b.depends_on; if iscell(d); d = [d{:}]; end
                stim = d(strcmp({d.name}, 'stimulus_element_id')).value;
                t = t0t1([b.base.session_id '|' b.epochid.epochid]);
                truth = 'before';
                if endsWith(b.openminds.fields.name, 'after optogenetic tetanus'); truth = 'after'; end
                best = Inf; pred = '';
                for w = 1:numel(win)
                    if ~strcmp(win(w).stim, stim) || ~strcmp(win(w).session, b.base.session_id); continue; end
                    ref = t0t1([win(w).session '|' win(w).epoch]);
                    ws = ref(1 + win(w).fromEnd) + win(w).start / 86400;   % from the epoch's end on the time model
                    we = ws + win(w).duration / 86400;
                    dist = abs(t(1) - ws);
                    if dist < best
                        best = dist;
                        if t(2) <= ws + 1e-3/86400; pred = 'before';
                        elseif t(1) >= we - 1e-3/86400; pred = 'after';
                        else; pred = ''; end
                    end
                end
                if strcmp(pred, truth); rebuilt = rebuilt + 1; else; wrong = wrong + 1; end
            end
            fprintf('  LABELS REBUILT FROM THE DATABASE WINDOWS: %d/%d (wrong %d)\n', ...
                rebuilt, numel(labels), wrong);
            verifyEqual(testCase, [numel(labels) rebuilt], [635 635], ...
                'not every before/after label rebuilds from the stored tetanus windows');
        end

        function testEveryOntologyRowIsCarried(testCase)
            % INVERTED from the fan-out test. Decided by Jess Haley,
            % 2026-10-30 [table rows carried as v1] (did-schema
            % V_eta_go_forward_class_audit.md): the generic migration carries
            % every v1 `ontologyTableRow` whole as v1; it resolves no subject
            % and fans out no statements. So every source row is still a
            % table row in the destination, under its own id. The DENOMINATOR
            % is asserted first: a carry test that read zero source rows
            % would be vacuous, and Dab is the corpus that holds them.
            nSrc = 0;
            srcIds = {};
            for k = 1:numel(testCase.Bodies)
                j = jsondecode(testCase.Bodies{k});
                if isfield(j,'document_class') && isfield(j.document_class,'class_name') ...
                        && strcmp(j.document_class.class_name, 'ontologyTableRow')
                    nSrc = nSrc + 1;
                    srcIds{end+1} = ndi.document.idOf(j); %#ok<AGROW>
                end
            end

            dst = destinationBodies(testCase.Result.destination);
            rows = [findAllByClass(dst, 'ontologyTableRow'), ...
                    findAllByClass(dst, 'ontology_table_row')];
            dstIds = cellfun(@(b) ndi.document.idOf(b), rows, 'UniformOutput', false);
            nCarried = sum(ismember(srcIds, dstIds));

            fprintf(['\n  ONTOLOGY TABLE ROWS (Dab, [table rows carried as v1])\n' ...
                     '    DENOMINATOR: %d source `ontologyTableRow` document(s)\n' ...
                     '    carried as a table row, same id:   %d\n' ...
                     '    table rows in the destination:     %d\n'], ...
                nSrc, nCarried, numel(rows));

            verifyGreaterThan(testCase, nSrc, 0, ...
                ['no `ontologyTableRow` documents in the Dab corpus -- the ' ...
                 'carry test would be vacuous, and Dab is the corpus that ' ...
                 'is supposed to hold them']);
            verifyEqual(testCase, nCarried, nSrc, ...
                ['[table rows carried as v1]: every source ontologyTableRow ' ...
                 'must reach the destination as a table row under its own id']);
            count = testCase.Result.secondPass.ontologyRowsCarried;
            verifyNotEmpty(testCase, count, ...
                'the second-pass table-row count did not run');
            verifyEqual(testCase, count.v1_ontology_rows, nSrc);
            verifyEqual(testCase, count.rows_not_carried, 0);
        end

    end
end

% ===================== harness ============================================

function [n, d, fold] = convertedDabBaths(testCase, result)
%CONVERTEDDABBATHS The Dab baths left as bath manipulations, from the second pass's own reports.
%   Decided by Jess Haley, 2026-12-18 [bath clock from the ingested epoch
%   table] (did-schema did_v2_go_forward_class_audit.md; built in NDI by
%   VH-Lab/NDI-matlab#1465): a bath with no clock record takes its clock from
%   the ingested epoch table, then passes the chemical check (carry-180) and
%   the epoch anchor fold (carry-157 for no epoch time). No Dab bath has a
%   clock record (testBathsTakeTheirClockFromTheIngestedEpochTable), so the
%   baths converted are the table-clock baths less those two carries. N is
%   0 when nothing is measured; the callers check it.
d = result.secondPass.deferred;
fold = result.secondPass.epochAnchorFold;
testCase.assertTrue(isstruct(d) && isfield(d, 'baths_clock_from_epochtable') ...
    && isfield(d, 'baths_carried_unmapped_chemical'), ...
    'resolveDeferred reported no bath clocks (nothing measured)');
testCase.assertTrue(isstruct(fold) && isfield(fold, 'bath_anchors_seen') ...
    && isfield(fold, 'carried_no_epoch_time'), ...
    'the epoch anchor fold reported no bath anchors (nothing measured)');
n = d.baths_clock_from_epochtable - d.baths_carried_unmapped_chemical ...
    - fold.carried_no_epoch_time;
end

function tf = etaEnabled()
v = getenv('NDI_TEST_ETA');
tf = ~isempty(v) && ~any(strcmpi(v, {'0','false','no'}));
end

function corpusDir = ensureDabCorpus()
%ENSUREDABCORPUS Download (once) and extract Dab.zip.
%   Same URL shape and cache layout as the PRED / 20211116 / Soph helpers.
%   Dab.zip is ~35 MB, so the download is quick; the migration at scale is
%   why this is a dispatched job.
corpusURL = 'https://ndi-programming-development.s3.us-east-1.amazonaws.com/Dab.zip';
cacheRoot = fullfile(tempdir(), 'ndi-corpus-Dab');
corpusDir = fullfile(cacheRoot, 'Dab');
if isfolder(corpusDir) && ~isempty(dir(fullfile(corpusDir, '*.json')))
    return;
end
if ~isfolder(cacheRoot); mkdir(cacheRoot); end
zipPath = fullfile(cacheRoot, 'Dab.zip');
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
    'Dab.zip did not extract any directory holding *.json under %s', cacheRoot);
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

function bodies = keepDabrowskaBodies(bodies)
%KEEPDABROWSKABODIES Drop corpus B out of Dab.zip, by session, at read time.
%   Dab.zip bundles the Dabrowska dataset with the whole of corpus B (the
%   Fitzpatrick tree-shrew dataset `2013_treeshrew_LGNctx`). Keep the documents
%   whose base.session_id is the `dabrowska_2025` dataset session or one of the
%   sessions its `session_in_a_dataset` documents list; drop the rest. Selects
%   POSITIVELY (what is Dabrowska's), so a third dataset added to the zip later
%   would be dropped rather than silently tested. Errors when the dataset
%   session is absent: a filter that keeps nothing is a defect, not a skip.
datasetRef = 'dabrowska_2025';
decoded = cell(size(bodies));
sessionOf = cell(size(bodies));
for k = 1:numel(bodies)
    j = jsondecode(bodies{k});
    decoded{k} = j;
    sessionOf{k} = '';
    if isfield(j, 'base') && isfield(j.base, 'session_id')
        sessionOf{k} = j.base.session_id;
    end
end
keep = {};
for k = 1:numel(decoded)
    j = decoded{k};
    if isfield(j, 'document_class') && strcmp(j.document_class.class_name, 'session') ...
            && isfield(j, 'session') && isfield(j.session, 'reference') ...
            && strcmp(j.session.reference, datasetRef)
        keep{end+1} = sessionOf{k}; %#ok<AGROW>
    end
end
if isempty(keep)
    error('ndi:corpus:noDabrowskaDataset', ...
        'Dab.zip holds no `session` document with reference "%s"', datasetRef);
end
for k = 1:numel(decoded)
    j = decoded{k};
    if isfield(j, 'document_class') ...
            && strcmp(j.document_class.class_name, 'session_in_a_dataset') ...
            && any(strcmp(sessionOf{k}, keep)) ...
            && isfield(j, 'session_in_a_dataset')
        keep{end+1} = j.session_in_a_dataset.session_id; %#ok<AGROW>
    end
end
keep = unique(keep);
fprintf('  Dabrowska sessions kept: %s\n', strjoin(keep, ', '));
bodies = bodies(ismember(sessionOf, keep));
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

function doc = largestSession(bodies)
%LARGESTSESSION The `session` document whose session holds the most documents.
counts = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(bodies)
    b = bodies{k};
    if isfield(b, 'base') && isfield(b.base, 'session_id') && ischar(b.base.session_id)
        sid = b.base.session_id;
        if isKey(counts, sid); counts(sid) = counts(sid) + 1; else; counts(sid) = 1; end
    end
end
doc = []; best = -1;
sessions = findAllByClass(bodies, 'session');
for k = 1:numel(sessions)
    sid = sessions{k}.base.session_id;
    n = 0;
    if isKey(counts, sid); n = counts(sid); end
    if n > best; best = n; doc = sessions{k}; end
end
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

function tf = isSliceBody(b)
% a Dabrowska slice the map minted: a tissue entity whose notes say so
tf = ndi.migrate.internal.etaShape.isEntity(b, {'tissue'}) ...
    && startsWith(entityNotes(b), 'brain slice');
end

function t = entityTypeOf(b)
% the entity's `type` term, either layout ([] when none)
t = ndi.v2.blockOf(b, 'entity', 'type', []);
end

function s = entityNotes(b)
% the entity's notes, either layout ('' when none)
s = ndi.v2.notesOf(ndi.v2.blockStruct(b, 'entity'));
end

function tf = isTetanusVariable(b)
% the statement's variable is EMPTY:0000358 "optogenetic tetanus stimulation"
v = ndi.v2.blockOf(b, 'statement', 'variable', []);   % either layout
tf = isstruct(v) && isscalar(v) && isfield(v, 'node') && strcmp(v.node, 'EMPTY:0000358');
end

function rows = probemapRows(s)
%PROBEMAPROWS {name, reference, subjectstring} of each row of a serialized
% v1 epochprobemap (tab-separated; a header row is skipped), as DID-matlab's
% probemapSubjects reads it.
rows = {};
lines = strsplit(char(s), newline, 'CollapseDelimiters', false);
lines = lines(~cellfun(@(l) isempty(strtrim(l)), lines));
if isempty(lines); return; end
h = strtrim(strsplit(lines{1}, char(9), 'CollapseDelimiters', false));
if isequal(lower(h), {'name', 'reference', 'type', 'devicestring', 'subjectstring'})
    lines = lines(2:end);
end
for i = 1:numel(lines)
    c = strsplit(lines{i}, char(9), 'CollapseDelimiters', false);
    c(end+1:5) = {''};
    rows{end+1} = {strtrim(c{1}), strtrim(c{2}), strtrim(c{5})}; %#ok<AGROW>
end
end

function t = refAsText(r)
%REFASTEXT A v1 element reference as text, an integer as int2str writes it.
t = '';
if ischar(r) || (isstring(r) && isscalar(r))
    t = strtrim(char(r));
elseif (isnumeric(r) || islogical(r)) && isscalar(r)
    if r == round(r); t = int2str(r); else; t = num2str(r, 17); end
end
end

function hits = ingestedTableClocks(texts)
%INGESTEDTABLECLOCKS '<element id>|<epoch id>' -> true for each v1 element
%   whose epoch an ingested epoch table gives a clock, read from the v1 JSON
%   TEXTS directly ([bath clock from the ingested epoch table], Jess Haley,
%   2026-12-18): an epochfiles_ingested of that epoch in the element's
%   session whose epochprobemap has a row with the element's name, reference
%   and type; a daqsystem naming its filenavigator; that system's
%   daqreader's daqreader_*_epochdata_ingested for the epoch, naming
%   dev_local_time or exactly one clock.
hits = containers.Map('KeyType', 'char', 'ValueType', 'logical');
els = {}; efis = {}; readers = containers.Map('KeyType', 'char', 'ValueType', 'any');
tables = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(texts)
    t = texts{k};
    if ~(contains(t, '"element"') || contains(t, '"epochfiles_ingested"') ...
            || contains(t, '"daqsystem"') || contains(t, '"daqreader_epochdata_ingested"'))
        continue;
    end
    b = jsondecode(t);
    cn = b.document_class.class_name;
    if strcmp(cn, 'element') && isfield(b, 'element')
        els{end+1} = b; %#ok<AGROW>
    elseif strcmp(cn, 'epochfiles_ingested')
        efis{end+1} = b; %#ok<AGROW>
    elseif isfield(b, 'daqsystem')
        nav = char(edgeOf(b, 'filenavigator_id'));
        if isKey(readers, nav); readers(nav) = [readers(nav), {char(edgeOf(b, 'daqreader_id'))}];
        else; readers(nav) = {char(edgeOf(b, 'daqreader_id'))}; end
    elseif isfield(b, 'daqreader_epochdata_ingested')
        c = b.daqreader_epochdata_ingested.epochtable.epochclock;
        if ischar(c); c = {c}; end
        key = [char(edgeOf(b, 'daqreader_id')) '|' char(b.epochid.epochid)];
        if isKey(tables, key); tables(key) = [tables(key), c(:)'];
        else; tables(key) = c(:)'; end
    end
end
% session|epoch|name|reference|type -> the clocks found
rowClocks = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(efis)
    b = efis{k};
    ep = char(b.epochfiles_ingested.epoch_id);
    nav = char(edgeOf(b, 'filenavigator_id'));
    if ~isKey(readers, nav); continue; end
    clocks = {};
    rs = readers(nav);
    for r = 1:numel(rs)
        if isKey(tables, [rs{r} '|' ep]); clocks = [clocks, tables([rs{r} '|' ep])]; end %#ok<AGROW>
    end
    if isempty(clocks); continue; end
    lines = strsplit(char(b.epochfiles_ingested.epochprobemap), newline);
    lines = lines(~cellfun(@(x) isempty(strtrim(x)), lines));
    if numel(lines) < 2; continue; end
    h = strtrim(strsplit(lines{1}, char(9)));
    iN = find(strcmp(h, 'name'), 1); iR = find(strcmp(h, 'reference'), 1);
    iT = find(strcmp(h, 'type'), 1);
    if isempty(iN) || isempty(iR) || isempty(iT); continue; end
    for q = 2:numel(lines)
        c = strtrim(strsplit(lines{q}, char(9)));
        if numel(c) < max([iN iR iT]); continue; end
        rk = strjoin({char(b.base.session_id), ep, c{iN}, c{iR}, c{iT}}, '|');
        if isKey(rowClocks, rk); rowClocks(rk) = [rowClocks(rk), clocks];
        else; rowClocks(rk) = clocks; end
    end
end
% each element's epochs whose clocks give one clock
byProbe = containers.Map('KeyType', 'char', 'ValueType', 'any');
rks = keys(rowClocks);
for k = 1:numel(rks)
    parts = strsplit(rks{k}, '|');
    pk = strjoin(parts([1 3 4 5]), '|');
    entry = struct('epoch', parts{2}, 'clocks', {unique(rowClocks(rks{k}))});
    if isKey(byProbe, pk); byProbe(pk) = [byProbe(pk), entry]; else; byProbe(pk) = entry; end
end
for k = 1:numel(els)
    b = els{k};
    ref = b.element.reference;
    if isnumeric(ref); ref = num2str(ref); end
    pk = strjoin({char(b.base.session_id), strtrim(char(b.element.name)), strtrim(char(ref)), ...
        strtrim(char(b.element.type))}, '|');
    if ~isKey(byProbe, pk); continue; end
    entries = byProbe(pk);
    for e = 1:numel(entries)
        c = entries(e).clocks;
        if any(strcmp(c, 'dev_local_time')) || numel(c) == 1
            hits([char(b.base.id) '|' entries(e).epoch]) = true;
        end
    end
end
end

function v = edgeOf(b, name)
%EDGEOF The value of one depends_on edge of a struct body, '' when absent.
v = '';
d = b.depends_on;
if iscell(d); d = [d{:}]; end
for k = 1:numel(d)
    if strcmp(d(k).name, name)
        if isfield(d(k), 'value'); v = d(k).value; else; v = d(k).document_id; end
        return;
    end
end
end
