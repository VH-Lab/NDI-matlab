classdef TestMigrateLocalEta < matlab.unittest.TestCase
%TESTMIGRATELOCALETA End-to-end V_eta (Brainstorm J) migration of the two
%   session-context second-pass items, through ndi.migrate.local with
%   Validate=true so the assembled documents actually validate against the V_eta
%   schema set:
%
%     1. stimulus_bath -> dose_manipulation (D8 retired the bath family). The
%        per-document converter defers stimulus_bath; the V_eta second pass
%        (resolveDeferred -> stimulusBathToBath) assembles a dose_manipulation on
%        the stimulator's subject over its epoch.
%     2. stimulus_presentation -> manipulation (value kind item) + method documents (did-schema #88).
%        There is no per-document migrator; resolveStimulusPresentations assembles
%        it from the recording graph (stimulus_response -> element -> subject).
%     3. THE EPOCH ANCHOR, BOTH WAYS. The bath assembler mints an
%        `epoch_bounded_reference` -- a class the signed time-reference decision
%        RETIRES (DID-schema/schemas/V_eta_time_reference_model_plan.md,
%        TEAM-SIGN-OFF [time_reference] 2026-08-08; migration table line 195
%        folds it into `relative_reference`, ids preserved). Step (5b) of
%        ndi.migrate.local (ndi.migrate.internal.epochAnchorFold) folds it.
%
%        WHY THESE TWO TESTS EXIST AT ALL, given that
%        tests/+ndi/+unittest/+migrate/TestEpochAnchorFold.m already has 27
%        methods over the same pass: EVERY BODY IN THAT FILE IS HAND-BUILT.
%        Its `anchorDoc` fixture is a TRANSCRIPTION of the emitter, and its own
%        docstring says so ("The body ndi.migrate.internal.stimulusBathToBath
%        mints under V_eta ... as it comes back out of a migrated did2.document's
%        toStruct()"). A transcription cannot catch the emitter moving: rename
%        the `epochid` block, move `epoch_clock`, or change the class version at
%        the mint site and all 27 stay green while production silently stops
%        folding. These two drive the REAL emitter through the REAL pipeline --
%        v1 sqlite -> converter deferral -> stimulusBathToBath -> v1_to_v2 ->
%        epochMint -> epochAnchorFold -> the V_eta database -- and assert on
%        what is IN that database.
%
%        The fold is CONDITIONAL, so both branches are pinned:
%          (a) with a `session` document in the batch, epochMint mints the
%              `epoch` and the anchor folds, base.id PRESERVED;
%          (b) without one, epochMint refuses (`skipped_no_session_document`),
%              the fold refuses (`refused_no_epoch_document`), and the RETIRED
%              CLASS IS WRITTEN TO THE DATABASE. (b) is not a hypothetical: it
%              is exactly the fixture testStimulusBathResolvesToDose has always
%              used, which is why the retirement looked complete while an
%              `epoch_bounded_reference` was reaching a database on every run of
%              this file.
%
%        BOTH bath fixtures here also carry the animal `subject`, and that is
%        not decoration -- it is a REPAIR the orphan assertion forced. The two
%        new tests assert `result.references.orphan_count == 0`, and on their
%        first execution (run 31504881214, c9eb31266) both reported ACTUAL 2,
%        in BOTH branches, i.e. invariant under the fold. Derived from the
%        migrators rather than guessed: `makeStimulatorElement` names
%        `subject_id = subjId`, and NO document with that id was in the batch,
%        so the two edges that carry it dangled --
%
%          did2.convert.migrators_j.element.m:164-166  lineageRelation writes
%              depends_on {child, PARENT}, parent = the specimen id
%          ndi.migrate.internal.stimulusBathToBath   dose_manipulation
%              subject_id = resolver.subjectOfElement(stimulator) = the same
%              specimen id
%
%        -- which is exactly 2, matches the count, and matches that run's
%        by_class {subject, term_assertion, directed_relation,
%        acquisition_epoch, epoch_bounded_reference, dose_manipulation} (3 v1
%        bodies in, 6 documents out, the `element` migrator contributing the
%        first three).
%
%        CONFIRMED. test-eta-migrate-e2e.yml run 31505752419 (21254481c):
%        "Running ndi.unittest.migrate.TestMigrateLocalEta ... Totals:
%        4 Passed, 0 Failed, 0 Incomplete. 5.5637 seconds testing time."
%        DENOMINATOR: 4 Test methods in this file, 4 collected, 4 run. The
%        derivation above is therefore load-bearing rather than plausible: the
%        only change between the 2-Failed run and this one is the animal
%        `subject` in the two bath fixtures. Read the green narrowly all the
%        same -- it says the graph closes on a 5-document fixture, not on a
%        corpus.
%
%        NOTE, AND IT IS A FINDING RATHER THAN A CHANGE:
%        `testStimulusBathResolvesToDose` still uses the subject-less fixture
%        and is GREEN, in the same run, with those same 2 orphans present. It
%        never asks about orphans. That test is deliberately left alone here --
%        the point is that the corpus gate's headline condition (0 quarantine
%        AND 0 orphans) had no representation at all in this file until now.
%
%   ---------------------------------------------------------------------
%   CLOSED 2026-08-11: EVERY Test METHOD IN THIS FILE NOW ASKS ABOUT ORPHANS.
%   ---------------------------------------------------------------------
%   The note above records a gap and then leaves it open, and a partially
%   represented invariant is the shape this project keeps paying for: two tests
%   asserting `orphan_count == 0` while two others run the same pipeline and
%   never ask reads, from the outside, as "the file checks orphans".
%
%       DENOMINATOR: 4 Test methods in this file.
%         2 already asserted result.references.orphan_count == 0
%             (testEpochAnchorFoldsToRelativeReferenceWithItsIdPreserved,
%              testWithoutASessionDocumentTheRetiredAnchorReachesTheDatabase)
%         2 did not, and both now do:
%             testStimulusBathResolvesToDose            -- FIXTURE REPAIRED
%             testStimulusPresentationBecomesGratingManipulation -- fixture
%                                                          already complete
%
%   testStimulusBathResolvesToDose is repaired THE SAME WAY its siblings were,
%   by adding the animal `subject` the two dangling edges name -- NOT by
%   lowering the assertion. Its fixture is now exactly the fixture
%   testWithoutASessionDocumentTheRetiredAnchorReachesTheDatabase already runs
%   ({subject, stimulator element, element_epoch, stimulus_bath}, no `session`
%   document), and that test asserted 0 orphans and passed in run 31505752419.
%   So the expected count is derived from a green sibling on the same four
%   bodies, not predicted.
%
%   testStimulusPresentationBecomesGratingManipulation already carried
%   `makeSubject(subjId)` and needed no fixture change -- only the question. Its
%   two elements both name that subject, so `element.m`'s lineageRelation
%   `parent` resolves; the presentation's id is PRESERVED onto the
%   visual_grating_manipulation (asserted three lines above the new check), so
%   the stimulus_response edge that names it resolves too. THAT IS A DERIVATION,
%   NOT A MEASUREMENT: nothing in this container can run it.
%
%   STATUS: WRITTEN WITHOUT RUNNING. `command -v matlab octave octave-cli`
%   returns nothing in the container these changes were written in, so CI was
%   their first execution.
%
%   CONFIRMED. test-eta-migrate-e2e.yml run 31509068344 (b7dfa47d4):
%       "Running ndi.unittest.migrate.TestMigrateLocalEta
%        ....
%        Done ndi.unittest.migrate.TestMigrateLocalEta
%        Totals:
%           4 Passed, 0 Failed, 0 Incomplete.
%           7.5842 seconds testing time."
%   DENOMINATOR: 4 Test methods in this file, 4 collected, 4 run, and all four
%   now assert orphan_count == 0. Read it narrowly, as before: it says the graph
%   closes on 4- and 5-document fixtures, not on a corpus.
%
%   RENAMED 2026-08-17: `testStimulusPresentationBecomesGratingManipulation`
%   is now `testStimulusPresentationBecomesATimedSequence`. The historical
%   notes above keep the old name ON PURPOSE -- they describe runs that really
%   happened under it, and rewriting them would falsify the record. The test
%   was INVERTED, not repaired: it asserted `visual_grating_manipulation`, the
%   shape V_eta_stimulus_model_plan.md supersedes, and went red the moment the
%   signed decomposition began working. See the note on the method itself.
%
%   Gated three ways, skips cleanly otherwise:
%     - mksqlite present (the v1 store is sqlite),
%     - NDI_TEST_ETA truthy, and
%     - DID_SCHEMA_PATH points at an assembled V_eta schema set.
%   The dedicated test-eta-migrate.yml e2e job satisfies all three; other
%   workflows skip it.

    properties
        SessionRoot
    end

    methods (TestClassSetup)
        function gate(testCase)
            if isempty(which('mksqlite'))
                assumeFail(testCase, 'mksqlite not on path; skipping.');
            end
            if ~etaEnabled()
                assumeFail(testCase, 'NDI_TEST_ETA not truthy; skipping V_eta e2e.');
            end
            if isempty(getenv('DID_SCHEMA_PATH'))
                assumeFail(testCase, 'DID_SCHEMA_PATH unset; need a V_eta schema set.');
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

        function testTwoRunsOnTheSameInputMintTheSameIds(testCase)
            % [migration reliability practices] (b) (Jess Haley, 2026-10-26,
            % did-schema did_v2_go_forward_class_audit.md): "a document the
            % migration mints gets an id derived from its v1 source id and its
            % role, so two runs on the same input are identical and can be
            % diffed". ONE v1 session, migrated twice through ndi.migrate.local
            % into two session folders, must give the same set of ids.
            %
            % The fixture drives the second-pass steps that mint documents:
            % the bath assembler (resolveDeferred: a manipulation, its
            % formulation and chemical, its time anchor, a site observation),
            % the site promotion (pathSPromotion: a tissue part, its
            % assertion and part_of edge), and the stimulus pass
            % (resolveStimulusPresentations: one method per distinct grating,
            % the manipulation, and -- two animals responded -- the session
            % cohort and its member_of edges). The denominators below check
            % that each of them minted something, so equal sets are not
            % equal because nothing was minted.
            %
            % Nothing is excluded: every id, preserved or minted, is compared.
            %
            % THE READ ORDER. A third run reads the same documents written in
            % the REVERSE order (NDI-matlab #1235: database order is not data)
            % and must give the same ids, and the same VALUES where a value is
            % chosen among several documents: the session cohort is made by
            % TWO distributive presentations with different datestamps, and
            % its creation timestamp (on the cohort and on its member_of
            % edges) is the earliest of them, ties by id
            % (ndi.migrate.internal.earliestByContent), whichever is read
            % first. The presentation written first carries the LATER stamp,
            % so a pass that took the first one read fails the named check.
            subjA   = 'aabb1122ccdd3344_5500000000000060';
            subjB   = 'aabb1122ccdd3344_5500000000000061';
            recA    = 'aabb1122ccdd3344_5500000000000062';
            recB    = 'aabb1122ccdd3344_5500000000000063';
            stimEl  = 'aabb1122ccdd3344_5500000000000064';
            presId  = 'aabb1122ccdd3344_5500000000000065';
            % a second organism (makeSubject names every subject 'animalA';
            % the local identifier is what tells two organisms apart)
            subjectB = makeSubject(subjB);
            subjectB.subject.local_identifier = 'animalB';
            % the second presentation, on its own epoch, which both animals
            % also responded to; written after the first, stamped before it
            presId2 = 'aabb1122ccdd3344_5500000000000068';
            epoch2 = makeElementEpoch(stimEl, 't00002', 'dev_local_time');
            epoch2.base.id = 'aabb1122ccdd3344_5500000000000069';
            pres1 = makeGratingPresentation(presId, stimEl);
            pres2 = makeGratingPresentation(presId2, stimEl);
            pres2.epochid.epochid = 't00002';
            lateStamp  = '2024-06-03T10:00:00.000Z';
            earlyStamp = '2024-05-31T08:00:00.000Z';
            pres1.base.datestamp = lateStamp;
            pres2.base.datestamp = earlyStamp;
            bodies = { ...
                jsonencode(makeSessionDoc(session())), ...
                jsonencode(makeSubject(subjA)), ...
                jsonencode(subjectB), ...
                jsonencode(makeRecordingElement(recA, subjA)), ...
                jsonencode(makeRecordingElement(recB, subjB)), ...
                jsonencode(makeStimulatorElement(stimEl, subjA)), ...
                jsonencode(makeElementEpoch(stimEl, 't00001', 'dev_local_time')), ...
                jsonencode(makeStimulusBath(stimEl, 't00001')), ...
                jsonencode(makeStimulusResponse('aabb1122ccdd3344_5500000000000066', ...
                    presId, recA)), ...
                jsonencode(makeStimulusResponse('aabb1122ccdd3344_5500000000000067', ...
                    presId, recB)), ...
                jsonencode(pres1), ...
                jsonencode(epoch2), ...
                jsonencode(makeStimulusResponse('aabb1122ccdd3344_550000000000006a', ...
                    presId2, recA)), ...
                jsonencode(makeStimulusResponse('aabb1122ccdd3344_550000000000006b', ...
                    presId2, recB)), ...
                jsonencode(pres2)};

            first = runMigrate(testCase, bodies);
            verifyEqual(testCase, did2.convert.mintId('-depth'), 0, ...
                'the first run left a did2.convert.mintId context open');
            secondRoot = tempname();
            mkdir(fullfile(secondRoot, '.ndi'));
            cleanup = onCleanup(@() rmdirQuietly(secondRoot)); %#ok<NASGU>
            buildV1Sqlite(fullfile(secondRoot, '.ndi', 'did-sqlite.sqlite'), bodies);
            second = ndi.migrate.local(secondRoot, ...
                'Validate', true, 'TargetVersion', 'did_v2', 'Backup', false);
            verifyEqual(testCase, did2.convert.mintId('-depth'), 0, ...
                'the second run left a did2.convert.mintId context open');
            thirdRoot = tempname();
            mkdir(fullfile(thirdRoot, '.ndi'));
            cleanup3 = onCleanup(@() rmdirQuietly(thirdRoot)); %#ok<NASGU>
            buildV1Sqlite(fullfile(thirdRoot, '.ndi', 'did-sqlite.sqlite'), ...
                bodies(end:-1:1));
            third = ndi.migrate.local(thirdRoot, ...
                'Validate', true, 'TargetVersion', 'did_v2', 'Backup', false);
            verifyEqual(testCase, did2.convert.mintId('-depth'), 0, ...
                'the reversed run left a did2.convert.mintId context open');

            [ids1, cls1] = idsAndClasses(first.destination);
            [ids2, cls2] = idsAndClasses(second.destination);
            [ids3, cls3] = idsAndClasses(third.destination);
            fprintf(['  [two runs] run 1: %d document(s); run 2: %d document(s); ' ...
                'reversed: %d document(s)\n'], numel(ids1), numel(ids2), numel(ids3));

            % --- DENOMINATORS FIRST: what was compared, and that it was minted
            verifyGreaterThan(testCase, numel(ids1), numel(bodies), ...
                ['the migration minted no document beyond its inputs, so equal ' ...
                 'id sets would prove nothing. ' resultDiag(first)]);
            for want = {'method', 'formulation', 'chemical', 'directed_relation'}
                verifyTrue(testCase, any(strcmp(cls1, want{1})), sprintf( ...
                    ['run 1 holds no `%s`: the step that mints it did not run on ' ...
                     'this fixture. %s'], want{1}, resultDiag(first)));
            end
            verifyNotEmpty(testCase, fieldOrEmpty(first.secondPass, 'stimulusSequence'), ...
                resultDiag(first));

            % --- THE CHECK: the same ids, and each the same class ----------
            only1 = setdiff(ids1, ids2);
            only2 = setdiff(ids2, ids1);
            verifyEmpty(testCase, only1, sprintf( ...
                '%d id(s) only in run 1 (random, not derived): %s', ...
                numel(only1), classList(only1, ids1, cls1)));
            verifyEmpty(testCase, only2, sprintf( ...
                '%d id(s) only in run 2 (random, not derived): %s', ...
                numel(only2), classList(only2, ids2, cls2)));
            [common, i1, i2] = intersect(ids1, ids2);
            sameClass = strcmp(cls1(i1), cls2(i2));
            verifyTrue(testCase, all(sameClass), sprintf( ...
                'id(s) naming a different class in the two runs: %s', ...
                strjoin(common(~sameClass), ', ')));

            % --- THE READ ORDER: the reversed run, ids and values -----------
            only1 = setdiff(ids1, ids3);
            only3 = setdiff(ids3, ids1);
            verifyEmpty(testCase, only1, sprintf( ...
                '%d id(s) only in the forward run (read order chose them): %s', ...
                numel(only1), classList(only1, ids1, cls1)));
            verifyEmpty(testCase, only3, sprintf( ...
                '%d id(s) only in the reversed run (read order chose them): %s', ...
                numel(only3), classList(only3, ids3, cls3)));
            [common, i1, i3] = intersect(ids1, ids3);
            sameClass = strcmp(cls1(i1), cls3(i3));
            verifyTrue(testCase, all(sameClass), sprintf( ...
                'id(s) naming a different class in the two read orders: %s', ...
                strjoin(common(~sameClass), ', ')));
            % denominator: both presentations went into ONE cohort
            verifyEqual(testCase, first.secondPass.stimulusSequence.cohorts_minted, 1, ...
                resultDiag(first));
            verifyEqual(testCase, ...
                first.secondPass.stimulusSequence.distributive_manipulations, 2, ...
                ['both presentations must be distributive, or the cohort has one ' ...
                 'contributor and its value is not chosen. ' resultDiag(first)]);
            rows1 = cohortRows(first.destination);
            rows2 = cohortRows(second.destination);
            rows3 = cohortRows(third.destination);
            fprintf('  [read order] cohort documents: %d (forward), %d (reversed)\n', ...
                numel(rows1), numel(rows3));
            verifyGreaterThanOrEqual(testCase, numel(rows1), 3, ...
                'the cohort and its two member_of edges were not found');
            verifyEqual(testCase, rows2, rows1, ...
                'two runs on the same input gave the cohort different timestamps');
            verifyEqual(testCase, rows3, rows1, ...
                ['the reversed input gave the cohort a different timestamp: it was ' ...
                 'taken from the presentation read first']);
            for k = 1:numel(rows1)
                verifyTrue(testCase, endsWith(rows1{k}, [' ' earlyStamp]), sprintf( ...
                    ['%s: the cohort''s timestamp is not the earliest of its ' ...
                     'presentations (%s)'], rows1{k}, earlyStamp));
            end
        end

        function testABathWithNoClockRecordIsCarriedAsV1(testCase)
            % [one-reading quick answers] Q2 and [no invented values] (Jess
            % Haley, 2026-10-26, did-schema did_v2_go_forward_class_audit.md;
            % built 2026-11-26, audit batch 2 (b)): "a bath epoch with no
            % clock record, is carried as v1 instead of defaulting to
            % `dev_local_time`". The fixture of testStimulusBathResolvesToDose
            % (the control, which converts) without the stimulator's
            % element_epoch: the bath is stored whole as v1, citing carry-157,
            % and no bath manipulation is written.
            stimId  = 'aabb1122ccdd3344_5500000000000002';
            subjId  = 'aabb1122ccdd3344_5500000000000001';
            sessId  = 'aabb1122ccdd3344_5500000000000005';
            epochId = 'epoch_t00001';
            bath = makeStimulusBath(stimId, epochId);
            bodies = { ...
                jsonencode(makeSessionDoc(sessId)), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeStimulatorElement(stimId, subjId)), ...
                jsonencode(bath)};
            result = runMigrate(testCase, bodies);
            assertNoDeferral(testCase, result);
            verifyEqual(testCase, result.references.orphan_count, 0, ...
                ['the graph does not close. ' resultDiag(result)]);
            r = result.secondPass.deferred;
            verifyEqual(testCase, r.deferred_seen, 1, ['the denominator. ' resultDiag(result)]);
            verifyEqual(testCase, r.baths_carried_no_clock, 1);
            verifyEqual(testCase, r.baths_carried_unread_unit, 0);
            verifyEqual(testCase, {r.carry_rows.id}, {ndi.document.idOf(bath)});
            verifyEqual(testCase, {r.carry_rows.row}, {'carry-157'});
            d = findById(result.destination, ndi.document.idOf(bath));
            verifyNotEmpty(testCase, d, resultDiag(result));
            if ~isempty(d)
                verifyEqual(testCase, d.document_class.class_name, 'stimulus_bath');
                verifyEqual(testCase, char(d.document_class.schema_version), 'did_v1');
            end
            verifyFalse(testCase, isfield(result.summary.by_class, 'formulation'), ...
                ['a bath formulation was written. ' resultDiag(result)]);
        end

        function testABathTakesItsClockFromTheIngestedEpochTable(testCase)
            % Decided by Jess Haley, 2026-12-18 [bath clock from the ingested
            % epoch table] (did-schema did_v2_go_forward_class_audit.md;
            % VH-Lab/DID-matlab#701): a bath takes its clock as a stimulus
            % presentation does, a clock record, then the ingested epoch
            % table of the daq system whose probe map names the element. The
            % fixture of testABathWithNoClockRecordIsCarriedAsV1 (no
            % element_epoch of the stimulator) with the stimulator's daq
            % system ingested (ingestedDaqBodies, on dev_local_time): the bath
            % is not carried (carry-157); it becomes a manipulation on the
            % epoch's dev_local_time time. That time comes from a SECOND
            % stimulator's element_epoch, as in
            % testAPresentationTakesItsClockFromTheIngestedEpochTable; it is
            % no clock record for the bath's own stimulator.
            subjId  = 'aabb1122ccdd3344_5500000000000061';
            stimId  = 'aabb1122ccdd3344_5500000000000062';
            otherSt = 'aabb1122ccdd3344_5500000000000063';
            epochId = 'epoch_t00001';
            otherStim = makeStimulatorElement(otherSt, subjId);
            otherStim.element.name = 'stim2';
            otherEpoch = makeElementEpoch(otherSt, epochId, 'dev_local_time');
            otherEpoch.base.id = 'aabb1122ccdd3344_5500000000000064';
            bath = makeStimulusBath(stimId, epochId);
            daq = ingestedDaqBodies(epochId);
            bodies = [{ ...
                jsonencode(makeSessionDoc(session())), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeStimulatorElement(stimId, subjId)), ...
                jsonencode(otherStim), jsonencode(otherEpoch)}, daq, ...
                {jsonencode(bath)}];
            result = runMigrate(testCase, bodies);
            assertNoDeferral(testCase, result);
            verifyEqual(testCase, result.references.orphan_count, 0, ...
                ['the graph does not close. ' resultDiag(result)]);
            r = result.secondPass.deferred;
            verifyEqual(testCase, r.deferred_seen, 1, ['the denominator. ' resultDiag(result)]);
            verifyEqual(testCase, r.baths_carried_no_clock, 0, resultDiag(result));
            verifyEqual(testCase, r.baths_clock_from_epochtable, 1, resultDiag(result));
            verifyEmpty(testCase, r.carry_rows, resultDiag(result));
            fold = result.secondPass.epochAnchorFold;
            verifyNotEmpty(testCase, fold, ['the fold did not run. ' resultDiag(result)]);
            if isempty(fold); return; end
            verifyEqual(testCase, fold.bath_anchors_seen, 1, resultDiag(result));
            verifyEqual(testCase, fold.carried_no_epoch_time, 0, resultDiag(result));
            dose = findByClass(result.destination, 'manipulation');
            verifyNotEmpty(testCase, dose, ['no bath manipulation. ' resultDiag(result)]);
            epochDoc = findEntity(result.destination, 'epoch');
            verifyNotEmpty(testCase, epochDoc, ['no `epoch` entity. ' resultDiag(result)]);
            if isempty(dose) || isempty(epochDoc); return; end
            ref = findById(result.destination, depValue(dose, 'time_reference_id'));
            verifyEpochTime(testCase, ref, ndi.document.idOf(epochDoc), 'dev_local_time', result);
        end

        function testABathTakesTheTimeTheIngestedArchiveGivesItsEpoch(testCase)
            % [bath clock from the ingested epoch table] (Jess Haley,
            % 2026-12-18) with R4 [a bath on an epoch names the epoch's time
            % on its clock] (2026-12-02): the fixture of
            % testABathTakesItsClockFromTheIngestedEpochTable WITHOUT the
            % second stimulator's element_epoch, so the epoch's only time on
            % dev_local_time is the one did2.convert.resolveEpochProbemap
            % mints from the ingested archive. That is Dab: one daq system,
            % no syncrule, so epochMint mints no epoch time, and in run
            % 50704024442 all 353 such baths were carried under carry-157
            % ("has no one time on its clock dev_local_time") because the
            % bath fold ran before resolveEpochProbemap. The bath fold now
            % runs after it (resolveBathEpochAnchorFold): the bath is a
            % manipulation on that time, not carried.
            subjId  = 'aabb1122ccdd3344_5500000000000061';
            stimId  = 'aabb1122ccdd3344_5500000000000062';
            epochId = 'epoch_t00001';
            bath = makeStimulusBath(stimId, epochId);
            daq = ingestedDaqBodies(epochId);
            bodies = [{ ...
                jsonencode(makeSessionDoc(session())), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeStimulatorElement(stimId, subjId))}, daq, ...
                {jsonencode(bath)}];
            result = runMigrate(testCase, bodies);
            assertNoDeferral(testCase, result);
            verifyEqual(testCase, result.references.orphan_count, 0, ...
                ['the graph does not close. ' resultDiag(result)]);
            r = result.secondPass.deferred;
            verifyEqual(testCase, r.baths_clock_from_epochtable, 1, resultDiag(result));
            fold = result.secondPass.epochAnchorFold;
            verifyNotEmpty(testCase, fold, ['the fold did not run. ' resultDiag(result)]);
            if isempty(fold); return; end
            verifyEqual(testCase, fold.bath_anchors_seen, 1, resultDiag(result));
            verifyEqual(testCase, fold.carried_no_epoch_time, 0, ...
                ['carried: the fold ran before the ingested time was minted. ' resultDiag(result)]);
            dose = findByClass(result.destination, 'manipulation');
            verifyNotEmpty(testCase, dose, ['no bath manipulation. ' resultDiag(result)]);
            epochDoc = findEntity(result.destination, 'epoch');
            verifyNotEmpty(testCase, epochDoc, ['no `epoch` entity. ' resultDiag(result)]);
            if isempty(dose) || isempty(epochDoc); return; end
            ref = findById(result.destination, depValue(dose, 'time_reference_id'));
            verifyEpochTime(testCase, ref, ndi.document.idOf(epochDoc), 'dev_local_time', result);
        end

        function testABathOnAClockItsEpochHasNoTimeOnIsCarriedAsV1(testCase)
            % Decided by Jess Haley, 2026-12-02, R4 [a bath on an epoch names
            % the epoch's time on its clock]: "with no such time the bath is
            % carried as v1 under carry-157". The stimulator's clock record
            % for the epoch is dev_global_time, which the time model does not
            % migrate until its unit is measured ([dev_global_time unit is
            % measured]); the recording element's dev_local_time mints the
            % epoch. On a time-model schema (did-schema #449) the epoch holds
            % no dev_global_time time, so NDI's second pass carries the bath
            % whole as v1, citing carry-157, in place of its dose, formulation
            % and chemical. On today's schema (the control) the bath's anchor
            % is re-pointed at the epoch on dev_global_time, as before.
            subjId  = 'aabb1122ccdd3344_5500000000000001';
            stimId  = 'aabb1122ccdd3344_5500000000000002';
            sessId  = 'aabb1122ccdd3344_5500000000000005';
            recElem = 'aabb1122ccdd3344_5500000000000011';
            epochId = 'epoch_t00001';
            stimEpoch = makeElementEpoch(stimId, epochId, 'dev_global_time');
            stimEpoch.base.id = 'aabb1122ccdd3344_5500000000000013';
            recEpoch = makeElementEpoch(recElem, epochId, 'dev_local_time');
            bath = makeStimulusBath(stimId, epochId);
            bodies = { ...
                jsonencode(makeSessionDoc(sessId)), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeRecordingElement(recElem, subjId)), ...
                jsonencode(makeStimulatorElement(stimId, subjId)), ...
                jsonencode(recEpoch), jsonencode(stimEpoch), ...
                jsonencode(bath)};
            result = runMigrate(testCase, bodies);
            assertNoDeferral(testCase, result);
            verifyEqual(testCase, result.references.orphan_count, 0, ...
                ['the graph does not close. ' resultDiag(result)]);
            epochDoc = findEntity(result.destination, 'epoch');
            verifyNotEmpty(testCase, epochDoc, ['no `epoch` entity. ' resultDiag(result)]);
            fold = result.secondPass.epochAnchorFold;
            verifyNotEmpty(testCase, fold, ['the fold did not run. ' resultDiag(result)]);
            if isempty(fold) || isempty(epochDoc); return; end
            verifyEqual(testCase, fold.bath_anchors_seen, 1, resultDiag(result));
            verifyEqual(testCase, fold.anchors_seen, fold.anchors_planned + fold.refused_total, ...
                resultDiag(result));
            verifyEqual(testCase, fold.carried_no_epoch_time, 1, resultDiag(result));
            verifyEqual(testCase, {fold.carry_rows.id}, {ndi.document.idOf(bath)}, resultDiag(result));
            verifyEqual(testCase, {fold.carry_rows.row}, {'carry-157'}, resultDiag(result));
            d = findById(result.destination, ndi.document.idOf(bath));
            verifyNotEmpty(testCase, d, ['the bath is not in the destination. ' resultDiag(result)]);
            if ~isempty(d)
                verifyEqual(testCase, d.document_class.class_name, 'stimulus_bath');
                verifyEqual(testCase, char(d.document_class.schema_version), 'did_v1');
            end
            for c = {'formulation', 'chemical'}
                verifyFalse(testCase, isfield(result.summary.by_class, c{1}), ...
                    ['a bath ' c{1} ' was written beside the carried bath. ' resultDiag(result)]);
            end
            verifyEmpty(testCase, findByClass(result.destination, 'manipulation'), ...
                ['a bath manipulation was written beside the carried bath. ' resultDiag(result)]);
        end

        function testABathWithAnUnmappedChemicalIsCarriedAsV1(testCase)
            % [NDI's bath converter carries an unmapped chemical] (Jess Haley,
            % 2026-11-30, did-schema did_v2_go_forward_class_audit.md;
            % VH-Lab/DID-matlab#486): a bath with a chemical in neither of
            % did2.convert.bathTermCorrections' tables and not a registered
            % term is carried whole as v1, citing carry-180, with a note
            % naming the chemical. The fixture of testStimulusBathResolvesToDose
            % with its stimulator's element_epoch (so the clock check passes)
            % and, besides its registered sodium chloride (the control: alone,
            % that bath converts, testStimulusBathResolvesToDose), vancomycin
            % CHEBI:28001, which did-schema main's term registry does not
            % hold and no bath table maps. CHANGED 2026-12-12: the fixture was
            % tetrodotoxin CHEBI:9506, which [bath chemicals take ChEBI] (Jess
            % Haley, 2026-11-30) registers for Marder's and Birren's bath
            % tables (did-schema #536).
            testCase.assumeTrue(did2.schema.termIndex().present, ...
                'needs a schema with a term registry (DID_SCHEMA_PATH)');
            stimId  = 'aabb1122ccdd3344_5500000000000002';
            subjId  = 'aabb1122ccdd3344_5500000000000001';
            sessId  = 'aabb1122ccdd3344_5500000000000005';
            epochId = 'epoch_t00001';
            bath = makeStimulusBath(stimId, epochId);
            bath.stimulus_bath.mixture_table = sprintf([ ...
                'ontologyName,name,value,ontologyUnit,unitName\n' ...
                'CHEBI:26710,sodium chloride,125,,mM\n' ...
                'CHEBI:28001,vancomycin,1,,uM\n']);
            [unmapped, measured] = ndi.migrate.internal.bathUnmappedChemicals(bath);
            assertTrue(testCase, measured, 'premise: the term registry is read');
            assertEqual(testCase, unmapped, {'vancomycin (CHEBI:28001)'}, ...
                'premise: only vancomycin is unmapped and unregistered');
            bodies = { ...
                jsonencode(makeSessionDoc(sessId)), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeStimulatorElement(stimId, subjId)), ...
                jsonencode(makeElementEpoch(stimId, epochId, 'dev_local_time')), ...
                jsonencode(bath)};
            result = runMigrate(testCase, bodies);
            assertNoDeferral(testCase, result);
            r = result.secondPass.deferred;
            verifyEqual(testCase, r.deferred_seen, 1, ['the denominator. ' resultDiag(result)]);
            verifyEqual(testCase, r.baths_carried_unmapped_chemical, 1);
            verifyEqual(testCase, r.baths_carried_no_clock, 0);
            verifyEqual(testCase, r.baths_carried_unread_unit, 0);
            verifyEqual(testCase, r.baths_chemicals_not_measured, 0);
            verifyEqual(testCase, {r.carry_rows.id}, {ndi.document.idOf(bath)});
            verifyEqual(testCase, {r.carry_rows.row}, {'carry-180'});
            d = findById(result.destination, ndi.document.idOf(bath));
            verifyNotEmpty(testCase, d, resultDiag(result));
            if ~isempty(d)
                verifyEqual(testCase, d.document_class.class_name, 'stimulus_bath');
                verifyEqual(testCase, char(d.document_class.schema_version), 'did_v1');
            end
            verifyFalse(testCase, isfield(result.summary.by_class, 'formulation'), ...
                ['a bath formulation was written. ' resultDiag(result)]);
            % the note, in the run's migration report
            carried = struct('document_id', {}, 'reason', {});
            for k = 1:numel(result.migrationReport)
                if isfield(result.migrationReport(k), 'carried_as_v1')
                    c = result.migrationReport(k).carried_as_v1;
                    for j = 1:numel(c)
                        carried(end+1) = struct('document_id', char(c(j).document_id), ...
                            'reason', char(c(j).reason)); %#ok<AGROW>
                    end
                end
            end
            hit = carried(strcmp({carried.document_id}, ndi.document.idOf(bath)));
            assertNumElements(testCase, hit, 1, 'the bath is in the report''s carried_as_v1');
            verifyTrue(testCase, startsWith(hit.reason, '[carry-180] needs_mapping:'), hit.reason);
            verifyTrue(testCase, contains(hit.reason, 'vancomycin (CHEBI:28001)'), hit.reason);
            verifyFalse(testCase, contains(hit.reason, 'sodium chloride'), ...
                'the registered chemical is not named');
        end

        function testStimulusBathResolvesToDose(testCase)
            % did-schema #88 (VH-Lab/did-schema#88): the bath is a `manipulation`
            % whose value kind is `formulation`, about the specimen by
            % `entity_id`, its value the `formulation` document through
            % `value_id` -- not a dose (Jess Haley, 2026-10-21); the mixture's
            % chemicals are `chemical` documents. `dose_manipulation` and
            % `subject_statement` no longer exist.
            %
            % THE `session` DOCUMENT IS NOW NEEDED FOR THE GRAPH TO CLOSE. Under
            % #88 the session is an EDGE (`session_id`) on every document, not
            % a string in `base`, so a batch without the session document has
            % one dangling `session_id` per document: e2e run 39636971875 on
            % this fixture without it reported 11 orphans over 10 documents,
            % every one a `session_id` (or the session-anchored
            % `referent_id`) naming aabb1122ccdd3344_9900aabbccddeeff. The
            % animal `subject` is still needed for the reason the notes above
            % give.
            stimId  = 'aabb1122ccdd3344_5500000000000002';
            subjId  = 'aabb1122ccdd3344_5500000000000001';
            sessId  = 'aabb1122ccdd3344_5500000000000005';
            epochId = 'epoch_t00001';
            bodies = { ...
                jsonencode(makeSessionDoc(sessId)), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeStimulatorElement(stimId, subjId)), ...
                jsonencode(makeElementEpoch(stimId, epochId, 'dev_local_time')), ...
                jsonencode(makeStimulusBath(stimId, epochId))};
            result = runMigrate(testCase, bodies);

            % no needsSessionContext deferral left behind
            assertNoDeferral(testCase, result);

            % THE CORPUS GATE'S HEADLINE CONDITION
            verifyEqual(testCase, result.references.orphan_count, 0, ...
                ['the graph does not close. ' resultDiag(result)]);

            % the bath became a dose manipulation (NOT the retired `bath`, and
            % not the pre-#88 `dose_manipulation`)
            verifyFalse(testCase, isfield(result.summary.by_class, 'bath'), ...
                'retired `bath` class leaked onto the V_eta path');
            verifyFalse(testCase, ...
                isfield(result.summary.by_class, 'dose_manipulation'), ...
                ['the pre-#88 class was written. ' resultDiag(result)]);
            for c = {'manipulation', 'formulation', 'chemical'}
                verifyTrue(testCase, isfield(result.summary.by_class, c{1}), ...
                    ['no `' c{1} '` produced from stimulus_bath. ' resultDiag(result)]);
            end

            dose = findByClass(result.destination, 'manipulation');
            verifyNotEmpty(testCase, dose, resultDiag(result));
            verifyTrue(testCase, any(strcmp( ...
                {dose.document_class.superclasses.class_name}, 'formulation')), ...
                'the manipulation does not carry the `formulation` value kind');
            verifyFalse(testCase, isfield(dose, 'dose'), 'a bath is not a dose');
            % The fixture's bath location is CNS (uberon:0001017), an anatomical
            % region, not the generic bath: "Any statement about an anatomical
            % region of a subject ... targets that region's part entity (one per
            % subject and region, shared, type tissue, part_of the subject)"
            % (Jess Haley, 2026-10-21). So the bath is about the CNS part of
            % the animal, not the animal.
            part = findById(result.destination, depValue(dose, 'entity_id'));
            verifyNotEmpty(testCase, part, ['the bath names no part. ' resultDiag(result)]);
            if ~isempty(part)
                verifyEqual(testCase, part.document_class.class_name, 'entity');
                verifyTrue(testCase, ndi.v2.vocabIs('entity_type', ndi.v2.blockOf(part, 'entity', 'type'), 'tissue'));
            end
            partOf = {};
            for r = findAllByClass(result.destination, 'directed_relation')
                rel = r{1};
                if ndi.v2.vocabIs('relation', ndi.v2.blockOf(rel, 'directed_relation', 'relation'), 'part_of') ...
                        && strcmp(depValue(rel, 'child_id'), depValue(dose, 'entity_id'))
                    partOf{end+1} = depValue(rel, 'parent_id'); %#ok<AGROW>
                end
            end
            verifyEqual(testCase, partOf, {subjId}, 'the CNS part is part_of the animal');
            verifyEmpty(testCase, findTermObservation(result.destination, ...
                'anatomical location'), 'the promoted site observation is gone');
            verifyNotEmpty(testCase, depValue(dose, 'time_reference_id'));
            verifyEqual(testCase, depValue(dose, 'instrument_id'), stimId);
            formulation = findById(result.destination, depValue(dose, 'value_id'));
            verifyNotEmpty(testCase, formulation, ...
                ['the dose names no formulation in the database. ' resultDiag(result)]);
            verifyEqual(testCase, formulation.document_class.class_name, 'formulation');
            % [bath is two statements] / [bath solution minted] (Jess Haley,
            % 2026-10-26 / 2026-10-27, did-schema
            % V_eta_go_forward_class_audit.md): the variable is the general
            % bath-solution term, EMPTY:0000409, not the first mixture row
            verifyEqual(testCase, ndi.v2.blockOf(dose, 'statement', 'variable').node, 'EMPTY:0000409');
            verifyEqual(testCase, ndi.v2.blockOf(dose, 'statement', 'variable').name, 'bath solution');
            % the chemical now lives where the value is: the formulation's one
            % ingredient, a `chemical` document. CHANGED 2026-11-30: the
            % fixture's chemical is sodium chloride, CHEBI:26710 (registered in
            % did-schema main's term registry, 28e19dbf), not muscimol
            % chebi:6904 (not registered there), which [NDI's bath converter
            % carries an unmapped chemical] (Jess Haley, 2026-11-30) carries;
            % that case is testABathWithAnUnmappedChemicalIsCarriedAsV1
            if isempty(formulation); return; end
            ingredientId = depValue(formulation, 'ingredient_id');
            verifyNotEmpty(testCase, ingredientId, ...
                ['the formulation names no ingredient. ' resultDiag(result)]);
            chem = findById(result.destination, ingredientId);
            verifyNotEmpty(testCase, chem, ...
                ['the ingredient is not in the destination. ' resultDiag(result)]);
            if isempty(chem); return; end
            verifyEqual(testCase, chem.document_class.class_name, 'chemical');
            verifyEqual(testCase, ndi.v2.valueCell(chem, 'chemical').substance.name, 'sodium chloride');
            verifyEqual(testCase, ndi.v2.valueCell(chem, 'chemical').substance.node, 'CHEBI:26710');
        end

        function testEpochAnchorFoldsToRelativeReferenceWithItsIdPreserved(testCase)
            % (a) WITH a `session` document. The whole chain, driven from the
            % real emitter. did-schema #88: the bath assembler mints a VALID
            % `relative_time_reference` "during the session" (#88 has no
            % `epoch_bounded_reference` to hold an unresolved epoch), hands the
            % epoch string and clock to the fold, epochMint mints the `epoch`
            % entity for the (session, epoch-id string) PAIR, and
            % epochAnchorFold re-points the reference at that epoch IN PLACE.
            stimId  = 'aabb1122ccdd3344_5500000000000002';
            subjId  = 'aabb1122ccdd3344_5500000000000001';
            sessId  = 'aabb1122ccdd3344_5500000000000005';
            epochId = 'epoch_t00001';
            bodies = { ...
                jsonencode(makeSessionDoc(sessId)), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeStimulatorElement(stimId, subjId)), ...
                jsonencode(makeElementEpoch(stimId, epochId, 'dev_local_time')), ...
                jsonencode(makeStimulusBath(stimId, epochId))};
            result = runMigrate(testCase, bodies);
            assertNoDeferral(testCase, result);

            % --- DENOMINATORS FIRST, off the pass's own instrument ---------
            mint = result.secondPass.epochMint;
            verifyNotEmpty(testCase, mint, 'epochMint did not run at all');
            verifyEqual(testCase, mint.session_documents_seen, 1, ...
                ['the `session` document did not survive migration, so ' ...
                 'epochMint had nothing to anchor an `epoch` to. ' resultDiag(result)]);
            verifyEqual(testCase, mint.skipped_no_session_document, 0, ...
                resultDiag(result));

            fold = result.secondPass.epochAnchorFold;
            verifyNotEmpty(testCase, fold, ...
                ['the epoch anchor fold did not run; ndi.migrate.local warns ' ...
                 'and continues when it throws. ' resultDiag(result)]);
            verifyEqual(testCase, fold.anchors_seen, 1, resultDiag(result));
            verifyEqual(testCase, fold.bath_anchors_seen, 1, resultDiag(result));
            verifyEqual(testCase, fold.anchors_planned, 1, resultDiag(result));
            verifyEqual(testCase, fold.refused_total, 0, resultDiag(result));
            verifyEqual(testCase, fold.anchors_refolded, 1, resultDiag(result));
            verifyEqual(testCase, fold.refold_quarantined, 0, resultDiag(result));
            verifyTrue(testCase, fold.folded, resultDiag(result));
            verifyEqual(testCase, fold.anchors_seen, ...
                fold.anchors_planned + fold.refused_total);

            % --- no retired or pre-#88 time class reaches the database -----
            for c = {'epoch_bounded_reference', 'relative_reference'}
                verifyFalse(testCase, isfield(result.summary.by_class, c{1}), ...
                    ['`' c{1} '` was written to the destination. ' resultDiag(result)]);
            end
            % THE TIME MODEL (did-schema #449): the bath's anchor was the
            % session's one shared time, which is never moved; the fold
            % re-pointed the dose at the epoch's time on its clock ([a
            % bath on an epoch names the epoch's time on its clock], R4)
            verifyTrue(testCase, isfield(result.summary.by_class, 'time_reference'), ...
                resultDiag(result));
            verifyFalse(testCase, isfield(result.summary.by_class, 'relative_time_reference'), ...
                resultDiag(result));
            verifyEqual(testCase, result.references.orphan_count, 0, ...
                ['the graph does not close. ' resultDiag(result)]);
            dose = findByClass(result.destination, 'manipulation');
            verifyNotEmpty(testCase, dose, resultDiag(result));
            epochDoc = findEntity(result.destination, 'epoch');
            verifyNotEmpty(testCase, epochDoc, ['no `epoch` entity. ' resultDiag(result)]);
            if isempty(dose) || isempty(epochDoc); return; end
            ref = findById(result.destination, depValue(dose, 'time_reference_id'));
            verifyEpochTime(testCase, ref, ndi.document.idOf(epochDoc), 'dev_local_time', result);
        end

        function testWithoutASessionDocumentTheAnchorStaysOnTheSession(testCase)
            % (b) WITHOUT a `session` document. RENAMED from
            % testWithoutASessionDocumentTheRetiredAnchorReachesTheDatabase:
            % under did-schema #88 there is no retired class to reach the
            % database. The bath assembler mints a VALID
            % `relative_time_reference` "during the session" from the start, so
            % when epochMint refuses (no session document) and the fold
            % refuses (no epoch), the anchor stays exactly as minted.
            %
            % What the test still forbids is the refusal being SILENT.
            %
            % ORPHANS ARE EXPECTED HERE AND ARE ALL OF ONE KIND. Under #88 the
            % session is a `session_id` EDGE on every document, so a batch with
            % no session document leaves each of those edges, and the
            % session-anchored `referent_id`, naming a document not in the
            % batch -- the discovery-mode case (a subset batch need not carry
            % the session document). The assertion is that EVERY orphan names
            % the session id and nothing else dangles.
            stimId  = 'aabb1122ccdd3344_5500000000000002';
            subjId  = 'aabb1122ccdd3344_5500000000000001';
            epochId = 'epoch_t00001';
            bodies = { ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeStimulatorElement(stimId, subjId)), ...
                jsonencode(makeElementEpoch(stimId, epochId, 'dev_local_time')), ...
                jsonencode(makeStimulusBath(stimId, epochId))};
            result = runMigrate(testCase, bodies);
            assertNoDeferral(testCase, result);

            mint = result.secondPass.epochMint;
            verifyNotEmpty(testCase, mint, resultDiag(result));
            verifyEqual(testCase, mint.session_documents_seen, 0, resultDiag(result));
            verifyEqual(testCase, mint.skipped_no_session_document, 1, ...
                ['epochMint did not refuse for the reason this test pins. ' ...
                 resultDiag(result)]);

            fold = result.secondPass.epochAnchorFold;
            verifyNotEmpty(testCase, fold, resultDiag(result));
            % the anchor was SEEN -- the pass read it and declined
            verifyEqual(testCase, fold.anchors_seen, 1, resultDiag(result));
            verifyEqual(testCase, fold.bath_anchors_seen, 1, resultDiag(result));
            verifyEqual(testCase, fold.anchors_planned, 0, resultDiag(result));
            verifyEqual(testCase, fold.refused_no_epoch_document, 1, ...
                resultDiag(result));
            verifyEqual(testCase, fold.refused_total, 1, resultDiag(result));
            verifyEqual(testCase, fold.anchors_refolded, 0, resultDiag(result));
            verifyFalse(testCase, fold.folded, resultDiag(result));

            verifyFalse(testCase, ...
                isfield(result.summary.by_class, 'epoch_bounded_reference'), ...
                resultDiag(result));
            verifyEmpty(testCase, findEntity(result.destination, 'epoch'), ...
                resultDiag(result));

            % A refusal is a no-op: the dose still names the anchor it was
            % minted with, and that anchor still says "during the session".
            dose = findByClass(result.destination, 'manipulation');
            verifyNotEmpty(testCase, dose, resultDiag(result));
            if isempty(dose); return; end
            anchor = findById(result.destination, depValue(dose, 'time_reference_id'));
            verifyNotEmpty(testCase, anchor, resultDiag(result));
            if isempty(anchor); return; end
            if did2.convert.timeModel()
                % the time model (did-schema #449): the session's one shared
                % time, framed by the session, no reading
                verifyEqual(testCase, anchor.document_class.class_name, 'time_reference');
                verifyEqual(testCase, ndi.v2.timeClock(anchor).onto, {session()});
                verifyFalse(testCase, ndi.v2.timeClock(anchor).reading);
            else
                verifyEqual(testCase, anchor.document_class.class_name, ...
                    'relative_time_reference');
                verifyEqual(testCase, depValue(anchor, 'referent_id'), session());
            end

            o = result.references.orphans;
            verifyGreaterThan(testCase, numel(o), 0, resultDiag(result));
            % where the migration writes it (did2.convert.writesParticipation),
            % the subject's "participates in" relation names the absent
            % session by its parent_id ([every subject states its session],
            % Jess Haley, 2026-12-11)
            edges = {'session_id', 'referent_id', 'frame_id'};
            if did2.convert.writesParticipation()
                edges{end+1} = 'parent_id';
            end
            % the migration record points at the dataset it migrated by
            % entity_id (did-schema did_v2_go_forward_class_audit.md
            % [migration record restored], Jess Haley, 2026-12-11); with no
            % session document that is the absent session's id
            edges{end+1} = 'entity_id';
            for k = 1:numel(o)
                verifyEqual(testCase, charField(o(k), 'edge_document_id'), session(), ...
                    ['an orphan other than the absent session document. ' ...
                     resultDiag(result)]);
                verifyTrue(testCase, ismember(charField(o(k), 'edge_name'), ...
                    edges), resultDiag(result));
            end
        end

        function testAGratingPresentationFoldsWithItsUnreadKeysAsMethodParameters(testCase)
            % INVERTED 2026-10-29 from testAGratingPresentationIsCarriedAsV1.
            % Decided by Jess Haley, 2026-10-27 [unread stimulus parameters
            % are method parameters] ("Q6 yes", did-schema
            % V_eta_go_forward_class_audit.md): a periodicstim key gratingRecipe
            % does not read is a parameter entry on the grating's `method`, so
            % the generic stage no longer refuses a grating presentation for
            % it. With its epoch minted (the element_epoch below, as in
            % testAPresentationManipulationIsAnchoredToItsEpoch) it folds.
            subjId  = 'aabb1122ccdd3344_5500000000000030';
            recElem = 'aabb1122ccdd3344_5500000000000031';
            stimEl  = 'aabb1122ccdd3344_5500000000000032';
            presId  = 'aabb1122ccdd3344_5500000000000033';
            respId  = 'aabb1122ccdd3344_5500000000000034';
            bodies = { ...
                jsonencode(makeSessionDoc(session())), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeRecordingElement(recElem, subjId)), ...
                jsonencode(makeStimulatorElement(stimEl, subjId)), ...
                jsonencode(makeElementEpoch(stimEl, 't00001', 'dev_local_time')), ...
                jsonencode(makeStimulusResponse(respId, presId, recElem)), ...
                jsonencode(makeGratingPresentation(presId, stimEl))};
            result = runMigrate(testCase, bodies);
            r = result.secondPass.stimulusSequence;
            verifyEqual(testCase, r.presentations_read, 1, resultDiag(result));
            verifyEqual(testCase, r.presentations_refused_unplaced, 0, resultDiag(result));
            verifyEqual(testCase, r.presentations_decomposed, 1, resultDiag(result));
            d = findById(result.destination, presId);
            verifyNotEmpty(testCase, d, resultDiag(result));
            if isempty(d); return; end
            verifyEqual(testCase, d.document_class.class_name, 'manipulation');
            % the two gratings' methods carry the keys gratingRecipe does not read
            % INVERTED 2026-12-09: animType was pinned as the label 'animation
            % type'. [stimulus parameters by a closed mapping] (Jess Haley,
            % 2026-12-04): a key with no registered term (animType, row T25
            % open) is carried on the method, in the run's migration report's
            % carried fields (carry-201), and counted. Once the term registry
            % in use holds the nodes of "animation type" and "drifting
            % motion" ([animation and flicker definitions], Jess Haley,
            % 2026-12-11), animType 4 is written as that term, not carried
            % (ndi.migrate.internal.stimulusSettingTerm)
            animWritten = settingMinted('animation type') && settingMinted('drifting motion');
            methods = findAllByClass(result.destination, 'method');
            carried = struct('document_id', {}, 'field', {}, 'carry', {});
            for k = 1:numel(result.migrationReport)
                if isfield(result.migrationReport(k), 'carried_fields')
                    c = result.migrationReport(k).carried_fields;
                    for j = 1:numel(c)
                        if ~startsWith(char(c(j).field), 'stimuli.parameters.')
                            continue;   % another step's carried field (an element's subject)
                        end
                        carried(end+1) = struct('document_id', char(c(j).document_id), ...
                            'field', char(c(j).field), 'carry', char(c(j).carry)); %#ok<AGROW>
                    end
                end
            end
            withUnread = 0;
            nameOnly = 0;
            for k = 1:numel(methods)
                if ~isfield(ndi.v2.blockStruct(methods{k}, 'method'), 'parameters'); continue; end
                p = ndi.v2.blockOf(methods{k}, 'method', 'parameters');
                if isstruct(p); p = num2cell(p); end
                names = cellfun(@variableName, p, 'UniformOutput', false);
                for j = 1:numel(p)
                    v = p{j}.variable;
                    nameOnly = nameOnly + ~(isstruct(v) && isfield(v, 'node') && ~isempty(v.node));
                end
                mine = carried(strcmp({carried.document_id}, char(ndi.document.idOf(methods{k}))));
                animCarried = any(strcmp({mine.field}, 'stimuli.parameters.animType'));
                animOk = ~any(strcmp(names, 'animation type')) && animCarried;
                if animWritten
                    animOk = any(strcmp(names, 'animation type')) && ~animCarried;
                end
                if any(strcmp(names, 'Orientation')) && any(strcmp(names, 'pattern high color')) ...
                        && animOk
                    withUnread = withUnread + 1;
                end
            end
            verifyEqual(testCase, withUnread, 2, ['each grating''s method writes its ' ...
                'mapped periodicstim keys and carries animType (or writes it, once ' ...
                'its terms are registered). ' resultDiag(result)]);
            verifyEqual(testCase, nameOnly, 0, 'a method parameter is written name-only');
            verifyTrue(testCase, all(strcmp({carried.carry}, 'carry-201')), ...
                'every carried stimulus key cites carry-201');
            % counted: the stimulus step's count and the report's, by row
            r = result.secondPass.stimulusSequence;
            verifyEqual(testCase, r.carried_fields, numel(carried), resultDiag(result));
            verifyGreaterThan(testCase, r.carried_fields, 0);
            byRow = result.migrationReport(1).counts.carried_fields_by_register_row;
            verifyEqual(testCase, byRow(strcmp({byRow.row}, 'carry-201')).count, ...
                numel(carried));
            verifyEqual(testCase, result.references.orphan_count, 0, resultDiag(result));
        end

        function testARawV1OntologyLabelIsCarriedOnceUnderItsV1Name(testCase)
            % DID-matlab claude/phase2-label lists `ontologyLabel` in
            % did2.convert.rawV1Classes: pass 1 hands a label over as v1 wrote
            % it (class `ontologyLabel`), and the second pass finds it under
            % either name (ndi.migrate.internal.isOntologyLabelClass, #1076).
            % Built by the writer, +setup/+conv/+haley/doImport.m: a
            % behaviour imageStack (document_id AND subject_id, so pass 1
            % carries it, carry-052) and two labels, one on the stack (carried
            % with it, carry-064) and one on the subject (handed to the second
            % pass, which cannot make an observation of an entity, so it is
            % stored as its v1 source at the end). Each label is stored ONCE,
            % as v1, under its v1 class name; the final stamp counts each once
            % (a label pass 1 recorded twice was counted once changed and once
            % carried).
            subjId  = 'aabb1122ccdd3344_5500000000000040';
            rowId   = 'aabb1122ccdd3344_5500000000000041';
            stack = ndi.document('imageStack', 'imageStack', struct( ...
                'label', ['A video recording capturing the behavior of C. ' ...
                'elegans during an experimental assay.'], ...
                'formatOntology', 'NCIT:C190180'), ...
                'imageStack_parameters', struct('dimension_order', 'YXT', ...
                'dimension_labels', 'height,width,time', ...
                'dimension_size', [1024 1024 10797], ...
                'dimension_scale', [32.93 32.93 0.3334], ...
                'dimension_scale_units', 'micrometer,micrometer,second', ...
                'data_type', 'uint8', 'data_limits', [0 255], ...
                'timestamp', 738637.4600694445, 'clocktype', 'exp_global_time'));
            stack = stack.setproperties('base.session_id', session());
            stack = stack.set_dependency_value('document_id', rowId);
            stack = stack.set_dependency_value('subject_id', subjId);
            onStack = rawLabel(stack.id(), 'EMPTY:0000129');
            onSubject = rawLabel(subjId, 'EMPTY:0000131');
            bodies = { ...
                jsonencode(makeSessionDoc(session())), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(stack.document_properties), ...
                jsonencode(onStack.document_properties), ...
                jsonencode(onSubject.document_properties)};
            result = runMigrate(testCase, bodies);
            verifyEmpty(testCase, result.quarantine, resultDiag(result));
            for lab = {onStack, onSubject}
                d = findById(result.destination, lab{1}.id());
                verifyNotEmpty(testCase, d, resultDiag(result));
                if isempty(d); continue; end
                verifyEqual(testCase, d.document_class.class_name, 'ontologyLabel');
                verifyEqual(testCase, char(d.document_class.schema_version), 'did_v1');
                verifyEqual(testCase, d.ontologyLabel, ...
                    lab{1}.document_properties.ontologyLabel, 'the v1 block');
                verifyEqual(testCase, depValue(d, 'document_id'), ...
                    lab{1}.dependency_value('document_id'), 'the label''s only join');
            end
            verifyEqual(testCase, numel(findAllByClass(result.destination, 'ontologyLabel')), 2);
            verifyEmpty(testCase, findAllByClass(result.destination, 'ontology_label'));
            olab = result.secondPass.ontologyLabelSubjects;
            verifyGreaterThanOrEqual(testCase, olab.labels_passthrough, 1, ...
                'the second pass did not find the raw label');
            verifyEqual(testCase, olab.resolved, 0);
            % counted under either spelling: the class is the one pass 1
            % recorded, which was `ontology_label` before the switch (a run
            % against DID-matlab claude/phase2 at aa34109f printed "changed
            % later, by class: ontology_label 1" for this fixture: the
            % duplicate record)
            c = result.carriedAsV1;
            labels = {'ontologyLabel', 'ontology_label'};
            verifyEqual(testCase, classCount(c.carried_by_class, labels), 2, ...
                'each label is carried, once');
            verifyEqual(testCase, classCount(c.changed_by_class, labels), 0, ...
                'a label was also counted as changed: two pass-1 records for one document');
            verifyEqual(testCase, classCount(c.absent_by_class, labels), 0);
        end

        function testStimulusPresentationBecomesAnItemManipulation(testCase)
            % did-schema #88 (V_eta_method_plan.md, TEAM-SIGN-OFF [method]
            % 2026-10-21): a presentation that carries a sequence of gratings
            % becomes ONE `manipulation` (listing the `item`
            % value kind) whose `item_id` names one standalone `method`
            % document per distinct stimulus. `visual_grating`,
            % `timed_sequence_manipulation` and `visual_grating_manipulation`
            % are gone from the schema; this test was
            % testStimulusPresentationBecomesATimedSequence until then.
            %
            % THIS FIXTURE: two gratings (45 and 90), presentation_order [1 2],
            % two trial times inline -- so the onsets become a `time` key and
            % the ends `item.value.offset`, with no body.
            subjId  = 'aabb1122ccdd3344_5500000000000010';
            recElem = 'aabb1122ccdd3344_5500000000000011';
            stimEl  = 'aabb1122ccdd3344_5500000000000012';
            presId  = 'aabb1122ccdd3344_5500000000000013';
            respId  = 'aabb1122ccdd3344_5500000000000014';
            % The session document: on did-schema #88 every document's
            % `session_id` EDGE names the session entity, whose base.id IS
            % the session id (V_eta_relation_inheritance_plan.md), so without
            % one every edge in the graph dangles. It is also the referent of
            % the manipulation's "during the session" time reference.
            bodies = { ...
                jsonencode(makeSessionDoc(session())), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeRecordingElement(recElem, subjId)), ...
                jsonencode(makeStimulatorElement(stimEl, subjId)), ...
                jsonencode(makeStimulusResponse(respId, presId, recElem)), ...
                jsonencode(makeStimulusPresentation(presId, stimEl))};
            result = runMigrate(testCase, bodies);

            manip = findById(result.destination, presId);
            verifyNotEmpty(testCase, manip, ...
                ['no document carries the presentation id. Read the run log ' ...
                 'for "Second-pass stimulus_presentation decomposition ' ...
                 'failed" FIRST: ndi.migrate.local wraps the pass in a ' ...
                 'try/catch, so a THROW and a REFUSAL both arrive here as an ' ...
                 'absence. ' resultDiag(result)]);
            verifyEqual(testCase, manip.document_class.class_name, 'manipulation', ...
                resultDiag(result));
            verifyTrue(testCase, any(strcmp( ...
                {manip.document_class.superclasses.class_name}, 'item')), ...
                'the manipulation does not list the `item` value kind');
            verifyEqual(testCase, depValue(manip, 'entity_id'), subjId);
            verifyEqual(testCase, depValue(manip, 'instrument_id'), stimEl);
            verifyEqual(testCase, ndi.v2.valueCell(manip, 'item').item(:)', [0 1]);
            % data_body plan AMENDMENT 6: one presentation dimension, the
            % onsets and ends its `onset time` / `offset time` covariates
            verifyFalse(testCase, isfield(ndi.v2.valueCell(manip, 'item'), 'offset'));
            dims = ndi.v2.entries(ndi.v2.blockOf(manip, 'data', 'dimensions'));
            verifyNumElements(testCase, dims, 1);
            verifyEqual(testCase, double(dims{1}.n), 2);
            covs = ndi.v2.entries(ndi.v2.blockOf(manip, 'data', 'covariates'));
            names = cellfun(@(c) char(c.variable.name), covs, 'UniformOutput', false);
            on = covs{strcmp(names, 'onset time')};
            off = covs{strcmp(names, 'offset time')};
            verifyEqual(testCase, on.numeric(:)', [0 5]);
            verifyEqual(testCase, off.numeric(:)', [4 9]);
            tr = depValue(manip, 'time_reference_id');
            verifyNotEmpty(testCase, tr, ...
                ['the manipulation carries no time reference: the pass mints ' ...
                 '"during the session" against the session document. ' resultDiag(result)]);
            % [presentation anchored to its epoch] (Jess Haley, 2026-10-27):
            % this presentation names no epoch, so its anchor stays on the
            % session, and the pass says why
            ea = result.secondPass.stimulusSequence.epoch_anchor;
            verifyEqual(testCase, ea.manipulations_inspected, 1, resultDiag(result));
            verifyEqual(testCase, ea.no_epoch_string, 1, resultDiag(result));
            verifyEqual(testCase, ea.anchors_handed_over, 0, resultDiag(result));

            % TWO DISTINCT STIMULI, so dedup must not collapse them (two seeds).
            % UPDATED 2026-10-25: noise stimuli (see makeStimulusPresentation).
            methods = findAllByClass(result.destination, 'method');
            verifyEqual(testCase, numel(methods), 2, sprintf( ...
                ['%d method document(s) for a 2-stimulus sequence (two noise ' ...
                 'seeds). %s'], numel(methods), resultDiag(result)));
            for k = 1:numel(methods)
                verifyEqual(testCase, ndi.v2.blockOf(methods{k}, 'method', 'term').name, 'dense noise');
            end

            % none of the classes #88 deleted
            for gone = {'visual_grating', 'visual_grating_manipulation', ...
                    'timed_sequence', 'timed_sequence_manipulation'}
                verifyFalse(testCase, isfield(result.summary.by_class, gone{1}), ...
                    sprintf('%s was emitted; did-schema #88 deletes it. %s', ...
                    gone{1}, resultDiag(result)));
            end

            % the presentation itself is consumed (assembled away)
            verifyFalse(testCase, isfield(result.summary.by_class, 'stimulus_presentation'), ...
                'stimulus_presentation was not consumed by the second pass');

            % THE CORPUS GATE'S HEADLINE CONDITION. This test was the file's
            % other silent one: it runs the presentation assembler end to end
            % and never asked whether the graph it rebuilt still closes. That
            % matters most HERE, because this is the one path that CONSUMES a
            % document other documents point at -- the stimulus_presentation is
            % gone from by_class two lines above, and the only thing standing
            % between that and a dangling `stimulus_presentation_id` is the id
            % preservation asserted on manip.base.id. This turns that from an
            % argument into a check.
            verifyEqual(testCase, result.references.orphan_count, 0, ...
                ['the graph does not close. ' resultDiag(result)]);
        end

        function testAPresentationManipulationIsAnchoredToItsEpoch(testCase)
            % Decided by Jess Haley, 2026-10-27 [presentation anchored to its
            % epoch] (did-schema V_eta_go_forward_class_audit.md, option a): the
            % manipulation's time reference names the epoch entity of the
            % epoch the presentation was in. The pass anchors it "during the
            % session" first (the epoch is minted later, by epochMint), then
            % the epoch anchor fold re-points it, id preserved.
            subjId  = 'aabb1122ccdd3344_5500000000000010';
            recElem = 'aabb1122ccdd3344_5500000000000011';
            stimEl  = 'aabb1122ccdd3344_5500000000000012';
            presId  = 'aabb1122ccdd3344_5500000000000013';
            respId  = 'aabb1122ccdd3344_5500000000000014';
            pres = makeStimulusPresentation(presId, stimEl);
            pres.document_class.superclasses = [pres.document_class.superclasses, ...
                struct('class_name', 'epochid', 'class_version', '1.0.0')];
            pres.epochid = struct('epochid', 't00001');
            bodies = { ...
                jsonencode(makeSessionDoc(session())), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeRecordingElement(recElem, subjId)), ...
                jsonencode(makeStimulatorElement(stimEl, subjId)), ...
                jsonencode(makeElementEpoch(stimEl, 't00001', 'dev_local_time')), ...
                jsonencode(makeStimulusResponse(respId, presId, recElem)), ...
                jsonencode(pres)};
            result = runMigrate(testCase, bodies);

            % --- denominators first ----------------------------------------
            ea = result.secondPass.stimulusSequence.epoch_anchor;
            verifyNotEmpty(testCase, ea, ['the stimulus pass reported no epoch ' ...
                'anchors (did it throw?). ' resultDiag(result)]);
            verifyEqual(testCase, ea.manipulations_inspected, 1, resultDiag(result));
            verifyEqual(testCase, ea.anchors_handed_over, 1, resultDiag(result));
            verifyEqual(testCase, ea.anchors_refolded, 1, resultDiag(result));
            verifyEqual(testCase, ea.anchors_left_on_session, 0, resultDiag(result));

            manip = findById(result.destination, presId);
            verifyNotEmpty(testCase, manip, resultDiag(result));
            if isempty(manip); return; end
            verifyEqual(testCase, manip.document_class.class_name, 'manipulation');
            tr = depValue(manip, 'time_reference_id');
            verifyNotEmpty(testCase, tr, resultDiag(result));
            ref = findById(result.destination, tr);
            verifyNotEmpty(testCase, ref, ['the anchor the manipulation names ' ...
                'is not in the destination. ' resultDiag(result)]);
            if isempty(ref); return; end
            epochDoc = findEntity(result.destination, 'epoch');
            verifyNotEmpty(testCase, epochDoc, ['no `epoch` entity. ' resultDiag(result)]);
            if isempty(epochDoc); return; end
            % the time model (did-schema #449): re-pointed at the epoch's
            % time on the stimulator's clock (epochAnchorFold)
            verifyEpochTime(testCase, ref, ndi.document.idOf(epochDoc), 'dev_local_time', result);
            % read from the clock record, first in the order (Jess Haley,
            % 2026-11-26, "Build it that way")
            r = result.secondPass.stimulusSequence;
            verifyEqual(testCase, r.epoch_clock_from_record, 1, resultDiag(result));
            verifyEqual(testCase, r.epoch_clock_from_file, 0);
            verifyEqual(testCase, r.epoch_clock_none, 0);

            verifyEqual(testCase, result.references.orphan_count, 0, ...
                ['the graph does not close. ' resultDiag(result)]);
        end

        function testInlineTimingFieldsNotPlacedAreCountedAndListed(testCase)
            % The deprecated inline presentation_time holds stimopen,
            % stimclose, stimevents and clocktype per trial beside onset and
            % offset. What the fold does not write must be COUNTED and LISTED
            % by document (result.secondPass.stimulusSequence, and the counts
            % in the run's migration report), never dropped silently.
            % INVERTED 2026-12-11 (VH-Lab/NDI-matlab#1400; [presentation
            % setup and events placed], Jess Haley): the fold wrote only
            % onset and offset, so all four were listed. Now stimopen /
            % stimclose (0.1 s before and after) are the setup start and
            % shutdown end covariates and the one clocktype is placed; only
            % trial 1's stimevents [6.1 6.2], one (time, channel) pair on a
            % channel no decided variable names, is listed.
            subjId  = 'aabb1122ccdd3344_5500000000000060';
            recElem = 'aabb1122ccdd3344_5500000000000061';
            stimEl  = 'aabb1122ccdd3344_5500000000000062';
            presId  = 'aabb1122ccdd3344_5500000000000063';
            respId  = 'aabb1122ccdd3344_5500000000000064';
            pres = makeStimulusPresentation(presId, stimEl);
            pres.document_class.superclasses = [pres.document_class.superclasses, ...
                struct('class_name', 'epochid', 'class_version', '1.0.0')];
            pres.epochid = struct('epochid', 't00001');
            pres.stimulus_presentation.presentation_time = struct( ...
                'clocktype', {'dev_local_time', 'dev_local_time'}, ...
                'stimopen', {5.9, 6.9}, 'onset', {6, 7}, 'offset', {6.5, 7.5}, ...
                'stimclose', {6.6, 7.6}, 'stimevents', {[6.1 6.2], []});
            bodies = { ...
                jsonencode(makeSessionDoc(session())), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeRecordingElement(recElem, subjId)), ...
                jsonencode(makeStimulatorElement(stimEl, subjId)), ...
                jsonencode(makeElementEpoch(stimEl, 't00001', 'dev_local_time')), ...
                jsonencode(makeStimulusResponse(respId, presId, recElem)), ...
                jsonencode(pres)};
            result = runMigrate(testCase, bodies);
            r = result.secondPass.stimulusSequence;
            % denominators first
            verifyEqual(testCase, r.presentations_read, 1, resultDiag(result));
            verifyEqual(testCase, r.presentations_decomposed, 1, resultDiag(result));
            verifyEqual(testCase, r.documents_with_inline_timing_not_placed, 1, resultDiag(result));
            verifyEqual(testCase, r.inline_timing_not_placed, 1, resultDiag(result));
            verifyEqual(testCase, cellstr(r.inline_timing_not_placed_names), ...
                {'presentation_time.stimevents'});
            byDoc = r.inline_timing_not_placed_by_document;
            verifyNumElements(testCase, byDoc, 1);
            if isempty(byDoc); return; end
            verifyEqual(testCase, byDoc(1).id, presId);
            trials = containers.Map(byDoc(1).fields, num2cell(byDoc(1).trials));
            verifyEqual(testCase, trials('presentation_time.stimevents'), 1);
            verifyEqual(testCase, r.timing.setup_shutdown_written, 1, resultDiag(result));
            % the run's migration report holds the counts
            found = false;
            for k = 1:numel(result.migrationReport)
                c = result.migrationReport(k).counts;
                if isfield(c, 'run'); c = c.run; end
                if isfield(c, 'stimulus_inline_timing_fields_not_placed')
                    found = true;
                    verifyEqual(testCase, c.stimulus_inline_timing_fields_not_placed, 1);
                    verifyEqual(testCase, c.stimulus_documents_with_inline_timing_not_placed, 1);
                end
            end
            verifyTrue(testCase, found, ['the run''s migration report does not count the ' ...
                'inline presentation_time fields not placed']);
        end

        function testPresentationOnsetsAreOffsetsFromItsEpochTimesStart(testCase)
            % [many onsets are data] (Jess Haley, 2026-11-30, did-schema
            % did_v2_go_forward_class_audit.md; did-schema #306): the
            % presentation's onsets are its data, as offsets from the start
            % of the one time it names. v1 wrote them as raw readings of the
            % stimulator's epoch clock; here that epoch's t0_t1 is [5 20] and
            % the onsets 6, 7 (offsets 6.5, 7.5), so once the manipulation
            % names the epoch's time (start 5) its covariates read 1, 2 and
            % 1.5, 2.5. testAPresentationManipulationIsAnchoredToItsEpoch is
            % the t0 = 0 case.
            subjId  = 'aabb1122ccdd3344_5500000000000050';
            recElem = 'aabb1122ccdd3344_5500000000000051';
            stimEl  = 'aabb1122ccdd3344_5500000000000052';
            presId  = 'aabb1122ccdd3344_5500000000000053';
            respId  = 'aabb1122ccdd3344_5500000000000054';
            pres = makeStimulusPresentation(presId, stimEl);
            pres.document_class.superclasses = [pres.document_class.superclasses, ...
                struct('class_name', 'epochid', 'class_version', '1.0.0')];
            pres.epochid = struct('epochid', 't00001');
            pres.stimulus_presentation.presentation_time = ...
                [trialTime(6, 6.5) trialTime(7, 7.5)];
            epoch = makeElementEpoch(stimEl, 't00001', 'dev_local_time');
            epoch.element_epoch.t0_t1 = [5 20];
            bodies = { ...
                jsonencode(makeSessionDoc(session())), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeRecordingElement(recElem, subjId)), ...
                jsonencode(makeStimulatorElement(stimEl, subjId)), ...
                jsonencode(epoch), ...
                jsonencode(makeStimulusResponse(respId, presId, recElem)), ...
                jsonencode(pres)};
            result = runMigrate(testCase, bodies);

            % --- denominators first ----------------------------------------
            o = result.secondPass.epochAnchorFold.onsets;
            verifyEqual(testCase, o.documents_with_onset_covariates, 1, resultDiag(result));
            verifyEqual(testCase, o.documents_with_onset_covariates, o.shifted ...
                + o.start_zero + o.unshifted_no_start + o.unshifted_date_clock ...
                + o.unshifted_unreadable + o.unshifted_refused + o.unshifted_carried ...
                + o.unshifted_not_repointed + o.unshifted_refold_reverted);

            manip = findById(result.destination, presId);
            verifyNotEmpty(testCase, manip, resultDiag(result));
            if isempty(manip); return; end
            covs = ndi.v2.entries(ndi.v2.blockOf(manip, 'data', 'covariates'));
            names = cellfun(@(c) char(c.variable.name), covs, 'UniformOutput', false);
            on = covs{strcmp(names, 'onset time')};
            off = covs{strcmp(names, 'offset time')};
            % re-pointed at the epoch's time on dev_local_time, start 5
            epochDoc = findEntity(result.destination, 'epoch');
            verifyNotEmpty(testCase, epochDoc, resultDiag(result));
            if isempty(epochDoc); return; end
            ref = findById(result.destination, depValue(manip, 'time_reference_id'));
            verifyNotEmpty(testCase, ref, resultDiag(result));
            if isempty(ref); return; end
            verifyEpochTime(testCase, ref, ndi.document.idOf(epochDoc), 'dev_local_time', result);
            verifyEqual(testCase, ndi.v2.timeClock(ref).t0, 5, resultDiag(result));
            verifyEqual(testCase, o.shifted, 1, resultDiag(result));
            verifyEqual(testCase, on.numeric(:)', [1 2], resultDiag(result));
            verifyEqual(testCase, off.numeric(:)', [1.5 2.5], resultDiag(result));
            verifyEqual(testCase, result.references.orphan_count, 0, resultDiag(result));
        end

        function testAPresentationTakesItsClockFromItsPresentationTimeFile(testCase)
            % Decided by Jess Haley, 2026-11-26 ("Build it that way", on
            % VH-Lab/NDI-matlab#1309): with no element_epoch or
            % epochclocktimes for the stimulator's epoch, the presentation's
            % clock is the `clocktype` v1 wrote in its own
            % presentation_time.bin (+ndi/+app/+stimulus/decoder.m), and the
            % manipulation stays on that clock. The file here, written by the
            % v1 writer's own function into the store, says dev_global_time;
            % the epoch is minted from the recording element's element_epoch,
            % and the stimulator has none.
            [result, presId] = runFileClockPresentation(testCase, true);
            r = result.secondPass.stimulusSequence;
            verifyEqual(testCase, r.presentations_read, 1, resultDiag(result));
            verifyEqual(testCase, r.epoch_clock_from_record, 0, resultDiag(result));
            verifyEqual(testCase, r.epoch_clock_from_file, 1, resultDiag(result));
            verifyEqual(testCase, r.epoch_clock_none, 0, resultDiag(result));
            verifyEqual(testCase, r.epoch_carried.total, 0, resultDiag(result));
            manip = findById(result.destination, presId);
            verifyNotEmpty(testCase, manip, resultDiag(result));
            if isempty(manip); return; end
            % the time model (did-schema #449): the epoch has no
            % dev_global_time time ([dev_global_time unit is measured]:
            % not migrated until measured), so the presentation is carried
            % whole as v1 under carry-196 ([a presentation with no epoch
            % time on its clock is carried], Jess Haley, 2026-12-03),
            % never left on the session's time
            verifyEqual(testCase, manip.document_class.class_name, 'stimulus_presentation', ...
                resultDiag(result));
            verifyEqual(testCase, char(manip.document_class.schema_version), 'did_v1');
            fold = result.secondPass.epochAnchorFold;
            verifyEqual(testCase, fold.carried_no_epoch_time, 1, resultDiag(result));
            verifyEqual(testCase, {fold.carry_rows.id}, {presId}, resultDiag(result));
            verifyEqual(testCase, {fold.carry_rows.row}, {'carry-196'}, resultDiag(result));
            ea = result.secondPass.stimulusSequence.epoch_anchor;
            verifyEqual(testCase, ea.anchors_left_on_session, 0, resultDiag(result));
            verifyEqual(testCase, ea.anchors_carried, 1, resultDiag(result));
            verifyEqual(testCase, result.references.orphan_count, 0, resultDiag(result));
        end

        function testAPresentationTakesItsClockFromTheIngestedEpochTable(testCase)
            % Jess Haley's decision of 2026-12-18 [stimulator clock from the
            % ingested epoch table] (did-schema
            % did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1452): with
            % no clock record for the stimulator's epoch, the clock is the
            % epochtable.epochclock of the ingested epoch table of the daq
            % system whose probe map names the stimulator, before
            % presentation_time.bin. B's shape: no element_epoch for the
            % stimulator, no epochclocktimes, no presentation_time.bin, and a
            % daqreader_mfdaq_epochdata_ingested on dev_local_time.
            [result, presId] = runIngestedClockPresentation(testCase);
            r = result.secondPass.stimulusSequence;
            verifyEqual(testCase, r.presentations_read, 1, resultDiag(result));
            verifyEqual(testCase, r.epoch_clock_from_record, 0, resultDiag(result));
            verifyEqual(testCase, r.epoch_clock_from_epochtable, 1, resultDiag(result));
            verifyEqual(testCase, r.epoch_clock_from_file, 0, resultDiag(result));
            verifyEqual(testCase, r.epoch_clock_none, 0, resultDiag(result));
            verifyEqual(testCase, r.epoch_carried.total, 0, resultDiag(result));
            manip = findById(result.destination, presId);
            verifyNotEmpty(testCase, manip, resultDiag(result));
            if isempty(manip); return; end
            verifyEqual(testCase, manip.document_class.class_name, 'manipulation', ...
                resultDiag(result));
            ref = findById(result.destination, depValue(manip, 'time_reference_id'));
            verifyNotEmpty(testCase, ref, resultDiag(result));
            if isempty(ref); return; end
            epochDoc = findEntity(result.destination, 'epoch');
            verifyNotEmpty(testCase, epochDoc, resultDiag(result));
            if isempty(epochDoc); return; end
            verifyEpochTime(testCase, ref, ndi.document.idOf(epochDoc), 'dev_local_time', result);
        end

        function testAMigratedPresentationNamesItsRig(testCase)
            % VH-Lab/DID-matlab#741 ("presentations' `acquisition_system_id`
            % ... NDI's second pass (`stimulusPresentationToItem`) builds
            % them, so the edge is set there"): the presentation's
            % manipulation names, by `acquisition_system_id`, the rig that
            % recorded its stimulus log: its epoch's daq system whose probe
            % map names the stimulator (the fixture's stim_daq, ingested),
            % whose id is its rig's device entity's ([rig v1 ids go to their
            % assertions]). The rig is B's Spike2 rig, whose channel grouping
            % file takes its navigator's id: a rig with no probe-map kind
            % cannot place that id (DID-matlab did2.convert.rigPlan,
            % rig_v1_id_not_placed), so it would be carried whole as v1 and
            % no device entity would exist to name.
            [result, presId, sysId] = runIngestedClockPresentation(testCase, true);
            r = result.secondPass.stimulusSequence;
            % denominators first
            verifyEqual(testCase, r.presentations_read, 1, resultDiag(result));
            verifyEqual(testCase, r.presentations_decomposed, 1, resultDiag(result));
            rig = findById(result.destination, sysId);
            verifyNotEmpty(testCase, rig, ['the fixture''s daq system is not in the ' ...
                'destination. ' resultDiag(result)]);
            if isempty(rig); return; end
            verifyEqual(testCase, rig.document_class.class_name, 'entity', ['the fixture''s ' ...
                'daq system is not stated as its rig''s device entity. ' resultDiag(result)]);
            manip = findById(result.destination, presId);
            verifyNotEmpty(testCase, manip, resultDiag(result));
            if isempty(manip); return; end
            verifyEqual(testCase, manip.document_class.class_name, 'manipulation', ...
                resultDiag(result));
            verifyEqual(testCase, depValue(manip, 'acquisition_system_id'), sysId, ...
                ['the presentation does not name the rig that recorded its stimulus log. ' ...
                 resultDiag(result)]);
            verifyEqual(testCase, r.presentations_naming_rig, 1, resultDiag(result));
            verifyEqual(testCase, r.presentations_rig_not_named, 0, resultDiag(result));
            verifyEqual(testCase, result.references.orphan_count, 0, ...
                ['the graph does not close. ' resultDiag(result)]);
        end

        function testTheSecondPassKeepsTheBatchsRigIndex(testCase)
            % ndi.migrate.local's second pass is a batch pass of the
            % migration (did2.convert.sessionLedger 'pass'), so the sub-batch
            % it folds through did2.convert.v1_to_v2 (here the decomposed
            % presentation) is ADDED to DID-matlab's index of the batch's v1
            % rigs instead of replacing it. epochMint reads that index for
            % each syncrule_mapping's rigs; on B the replaced index left all
            % 2,484 mappings v1, naming a removed syncgraph (2,484 orphans,
            % V_eta B run 50446893155). After the run the index still holds
            % the fixture's daq system.
            testCase.assumeTrue(~isempty(which('did2.convert.rigFileKinds')), ...
                'did2.convert.rigFileKinds (DID-matlab V2) is not on the path');
            [result, ~, sysId] = runIngestedClockPresentation(testCase);
            verifyEqual(testCase, result.secondPass.stimulusSequence.presentations_decomposed, 1, ...
                ['the presentation was not decomposed, so its sub-batch never went ' ...
                 'through v1_to_v2 and this test says nothing']);
            S = did2.convert.rigFileKinds('systems');
            ids = {};
            if ~isempty(S); ids = {S.id}; end
            verifyTrue(testCase, any(strcmp(ids, sysId)), sprintf( ...
                ['the rig index lost the batch''s daq system %s after the second ' ...
                 'pass (%d system(s) held)'], sysId, numel(ids)));
        end

        function testAPresentationWithNoClockAnywhereIsCarriedAsV1(testCase)
            % the same presentation with no presentation_time.bin in the
            % store and no clock document: nothing gives its clock, and none
            % is assumed, so it is carried whole as v1 with carry-109
            % (reason no_clock_record) (Jess Haley, 2026-11-26)
            [result, presId] = runFileClockPresentation(testCase, false);
            r = result.secondPass.stimulusSequence;
            verifyEqual(testCase, r.presentations_read, 1, resultDiag(result));
            verifyEqual(testCase, r.epoch_clock_none, 1, resultDiag(result));
            verifyEqual(testCase, r.epoch_clock_from_file, 0, resultDiag(result));
            verifyEqual(testCase, r.epoch_carried.no_clock_record, 1, resultDiag(result));
            verifyEqual(testCase, r.epoch_carried.total, 1, resultDiag(result));
            rows = r.carry_rows;
            hit = strcmp({rows.id}, presId);
            verifyEqual(testCase, sum(hit), 1, 'the carried presentation has no register row');
            if any(hit)
                verifyEqual(testCase, rows(find(hit, 1)).row, 'carry-109');
            end
            doc = findById(result.destination, presId);
            verifyNotEmpty(testCase, doc, resultDiag(result));
            if isempty(doc); return; end
            verifyEqual(testCase, doc.document_class.class_name, 'stimulus_presentation');
            verifyEqual(testCase, char(doc.document_class.schema_version), 'did_v1');
        end

        function testAPresentationWhoseEpochIsNotMintedIsCarriedAsV1(testCase)
            % Decided by Jess Haley, 2026-10-27 [epoch-less presentations
            % carry]: no document but the presentation names epoch t00002, so
            % epochMint mints no epoch for it and the manipulation could not be
            % anchored to its epoch. The presentation is carried whole as v1
            % with register row carry-109, not written anchored to the session.
            subjId  = 'aabb1122ccdd3344_5500000000000010';
            recElem = 'aabb1122ccdd3344_5500000000000011';
            stimEl  = 'aabb1122ccdd3344_5500000000000012';
            presId  = 'aabb1122ccdd3344_5500000000000013';
            respId  = 'aabb1122ccdd3344_5500000000000014';
            pres = makeStimulusPresentation(presId, stimEl);
            pres.document_class.superclasses = [pres.document_class.superclasses, ...
                struct('class_name', 'epochid', 'class_version', '1.0.0')];
            pres.epochid = struct('epochid', 't00002');
            bodies = { ...
                jsonencode(makeSessionDoc(session())), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeRecordingElement(recElem, subjId)), ...
                jsonencode(makeStimulatorElement(stimEl, subjId)), ...
                jsonencode(makeElementEpoch(stimEl, 't00001', 'dev_local_time')), ...
                jsonencode(makeStimulusResponse(respId, presId, recElem)), ...
                jsonencode(pres)};
            result = runMigrate(testCase, bodies);

            r = result.secondPass.stimulusSequence;
            verifyNotEmpty(testCase, r, resultDiag(result));
            verifyEqual(testCase, r.presentations_read, 1, resultDiag(result));
            verifyEqual(testCase, r.epoch_carried.total, 1, resultDiag(result));
            verifyEqual(testCase, r.epoch_carried.no_epoch_minted, 1, resultDiag(result));
            verifyEqual(testCase, r.presentations_decomposed, 0, resultDiag(result));
            verifyEqual(testCase, r.presentations_refused, 1, resultDiag(result));
            rows = r.carry_rows;
            hit = strcmp({rows.id}, presId);
            verifyEqual(testCase, sum(hit), 1, 'the carried presentation has no register row');
            if any(hit)
                verifyEqual(testCase, rows(find(hit, 1)).row, 'carry-109');
            end
            verifyEqual(testCase, r.epoch_anchor, [], ...
                'no manipulation was written, so no epoch anchor was handed over');

            % the presentation is in the destination whole, as v1
            doc = findById(result.destination, presId);
            verifyNotEmpty(testCase, doc, resultDiag(result));
            if isempty(doc); return; end
            verifyEqual(testCase, doc.document_class.class_name, 'stimulus_presentation');
            verifyEqual(testCase, doc.document_class.schema_version, 'did_v1');
            verifyEmpty(testCase, findAllByClass(result.destination, 'manipulation'), ...
                'a manipulation was written for the carried presentation');
            verifyEqual(testCase, result.secondPassErrors.total, 0, resultDiag(result));
        end

        function testPresentationTimesAreReadFromTheFileInTheStore(testCase)
            % Decided by Jess Haley, 2026-10-22 [presentation times from the
            % file] (did-schema V_eta_stimulus_response_model_plan.md): the
            % second pass reads each presentation's onsets and offsets from
            % the v1 presentation_time.bin, and the file stays attached to
            % the presentation's v2 document as its raw source.
            %
            % THIS FIXTURE is the current writer's shape: no inline
            % `presentation_time`, a `files` block naming the file, and the
            % bytes where the legacy backend put them on add,
            % <.ndi>/files/<uid>, written by the v1 writer's own function
            % (ndi.database.fun.write_presentation_time_structure, as
            % +ndi/+app/+stimulus/decoder.m calls it). The corpora carry no
            % binaries, so this is the only end-to-end proof that the pass
            % reaches the bytes.
            %
            % [term check stays on in NDI's second pass] (Jess Haley,
            % 2026-12-16, did-schema did_v2_go_forward_class_audit.md;
            % VH-Lab/NDI-matlab#1399): the run is made with DID's T19 term
            % check armed (its default, armed here explicitly), and the setup,
            % shutdown and event-channel terms are written by node.
            prevTerms = did2.schema.cache.strictMode('TermRegistry', true);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prevTerms));
            subjId  = 'aabb1122ccdd3344_5500000000000020';
            recElem = 'aabb1122ccdd3344_5500000000000021';
            stimEl  = 'aabb1122ccdd3344_5500000000000022';
            presId  = 'aabb1122ccdd3344_5500000000000023';
            respId  = 'aabb1122ccdd3344_5500000000000024';
            uid = 'aabb1122ccdd3344_77000000000000a1';
            pres = makeStimulusPresentation(presId, stimEl);
            pres.stimulus_presentation = rmfield(pres.stimulus_presentation, ...
                'presentation_time');
            pres.files = struct('file_list', {{'presentation_time.bin'}}, ...
                'file_info', struct('name', 'presentation_time.bin', ...
                'locations', struct('delete_original', 1, 'uid', uid, ...
                'location', '/a/path/on/the/author/computer/tmp123', ...
                'parameters', '', 'location_type', 'file', 'ingest', 1)));
            storeDir = fullfile(testCase.SessionRoot, '.ndi', 'files');
            mkdir(storeDir);
            pt = struct('clocktype', {'dev_local_time', 'dev_local_time'}, ...
                'stimopen', {0.5, 6.5}, 'onset', {1, 7}, 'offset', {3, 9}, ...
                'stimclose', {3.5, 9.5}, 'stimevents', {[1 1; 3 2], [7 1; 9 2]});
            ndi.database.fun.write_presentation_time_structure( ...
                fullfile(storeDir, uid), pt);
            bodies = { ...
                jsonencode(makeSessionDoc(session())), ...
                jsonencode(makeSubject(subjId)), ...
                jsonencode(makeRecordingElement(recElem, subjId)), ...
                jsonencode(makeStimulatorElement(stimEl, subjId)), ...
                jsonencode(makeStimulusResponse(respId, presId, recElem)), ...
                jsonencode(pres)};
            result = runMigrate(testCase, bodies);

            t = result.secondPass.stimulusSequence.timing;
            verifyEqual(testCase, t.presentations_folded, 1, resultDiag(result));
            verifyEqual(testCase, t.from_file, 1, ...
                'the times did not come from presentation_time.bin');
            verifyEqual(testCase, t.file_located, 1);
            manip = findById(result.destination, presId);
            verifyNotEmpty(testCase, manip, resultDiag(result));
            covs = ndi.v2.entries(ndi.v2.blockOf(manip, 'data', 'covariates'));
            names = cellfun(@(c) char(c.variable.name), covs, 'UniformOutput', false);
            on = covs{strcmp(names, 'onset time')};
            off = covs{strcmp(names, 'offset time')};
            verifyEqual(testCase, on.numeric(:)', [1 7]);
            verifyEqual(testCase, char(on.variable.node), 'EMPTY:0000368');
            verifyEqual(testCase, off.numeric(:)', [3 9]);
            verifyEqual(testCase, char(off.variable.node), 'EMPTY:0000369');
            dims = ndi.v2.entries(ndi.v2.blockOf(manip, 'data', 'dimensions'));
            verifyEqual(testCase, char(ndi.v2.blockOf(dims{1}, 'term', 'node')), 'OBI:0000807');
            % [presentation setup and events placed] (a) (Jess Haley,
            % 2026-12-11): stimopen 0.5 s before each onset, stimclose 0.5 s
            % after each offset
            su = covs{strcmp(names, 'setup start time')};
            sd = covs{strcmp(names, 'shutdown end time')};
            verifyEqual(testCase, su.numeric(:)', [0.5 6.5]);
            verifyEqual(testCase, sd.numeric(:)', [3.5 9.5]);
            verifyEqual(testCase, char(su.variable.node), 'EMPTY:0000579');
            verifyEqual(testCase, char(sd.variable.node), 'EMPTY:0000580');
            % (b): the stimevents, channel 1 at each onset and channel 2 at
            % each offset, are two observations about the stimulator, on the
            % presentation's time, the times in a data body with each event's
            % trial as a covariate
            ev = result.secondPass.stimulatorEvents;
            verifyEqual(testCase, ev.plans, 1, resultDiag(result));
            verifyEqual(testCase, ev.presentations_written, 1, resultDiag(result));
            verifyEqual(testCase, ev.observations_written, 2);
            verifyEqual(testCase, ev.events_written, 4);
            obs = findAllByClass(result.destination, 'observation');
            vars = cellfun(@(o) char(ndi.v2.blockOf(o, 'statement', 'variable').name), obs, ...
                'UniformOutput', false);
            frame = obs(strcmp(vars, 'display frame time'));
            refresh = obs(strcmp(vars, 'display refresh time'));
            verifyNumElements(testCase, frame, 1);
            verifyNumElements(testCase, refresh, 1);
            if ~isempty(frame) && ~isempty(refresh)
                verifyEqual(testCase, ...
                    char(ndi.v2.blockOf(frame{1}, 'statement', 'variable').node), 'EMPTY:0000581');
                verifyEqual(testCase, ...
                    char(ndi.v2.blockOf(refresh{1}, 'statement', 'variable').node), 'EMPTY:0000582');
            end
            verifyTrue(testCase, logical(did2.schema.cache.strictMode('TermRegistry')), ...
                'the term check is still armed after the run');
            if ~isempty(frame)
                verifyEqual(testCase, depValue(frame{1}, 'entity_id'), ...
                    depValue(manip, 'instrument_id'), 'the observation is about the stimulator');
                verifyEqual(testCase, depValue(frame{1}, 'time_reference_id'), ...
                    depValue(manip, 'time_reference_id'));
            end
            % [presentation file decoded]: the file is no longer attached
            % (INVERTED: it stayed attached as the raw source)
            verifyFalse(testCase, isfield(manip, 'files') && ~isempty(manip.files) && ...
                any(strcmp(cellstr(manip.files.file_list), 'presentation_time.bin')), ...
                'presentation_time.bin is still attached to the presentation');
            verifyEqual(testCase, t.file_dropped, 0, ...
                'the file waits for the events, then the events pass drops it');
            % the dimension-term census ([covariate details] 5.4): measured,
            % and this presentation's dimension has its node
            dt = result.secondPass.dimensionTerms;
            verifyTrue(testCase, isstruct(dt), 'the dimension-term census did not run');
            verifyGreaterThanOrEqual(testCase, dt.dimensions_written, 1);
            verifyEqual(testCase, result.references.orphan_count, 0, resultDiag(result));
        end

    end
end

% ===================== run helper =========================================

function verifyEpochTime(testCase, ref, epochId, clockName, result)
% the time model's epoch time (did-schema #449): a time_reference framed by
% the epoch EPOCHID whose reading is on CLOCKNAME (ndi.v2.timeClock derives it)
verifyNotEmpty(testCase, ref, ['the time the document names is not in the ' ...
    'destination. ' resultDiag(result)]);
if isempty(ref); return; end
verifyEqual(testCase, ref.document_class.class_name, 'time_reference', resultDiag(result));
r = ndi.v2.timeClock(ref);
verifyEqual(testCase, r.onto, {epochId}, ['the time is not framed by the epoch. ' ...
    resultDiag(result)]);
verifyEqual(testCase, r.clock, clockName, resultDiag(result));
end

function result = runMigrate(testCase, bodies)
srcSqlite = fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite');
buildV1Sqlite(srcSqlite, bodies);
result = ndi.migrate.local(testCase.SessionRoot, ...
    'Validate', true, 'TargetVersion', 'did_v2', 'Backup', false);
[~, dstName] = fileparts(result.destination);
verifyEqual(testCase, dstName, 'did_v2');
end

function [result, presId] = runFileClockPresentation(testCase, withFile)
%RUNFILECLOCKPRESENTATION A presentation in epoch t00001 whose stimulator has
%   no element_epoch (the recording element's mints the epoch), with or
%   without its presentation_time.bin (clocktype dev_global_time) in the store.
subjId  = 'aabb1122ccdd3344_5500000000000030';
recElem = 'aabb1122ccdd3344_5500000000000031';
stimEl  = 'aabb1122ccdd3344_5500000000000032';
presId  = 'aabb1122ccdd3344_5500000000000033';
respId  = 'aabb1122ccdd3344_5500000000000034';
uid = 'aabb1122ccdd3344_77000000000000b1';
pres = makeStimulusPresentation(presId, stimEl);
pres.stimulus_presentation = rmfield(pres.stimulus_presentation, 'presentation_time');
pres.document_class.superclasses = [pres.document_class.superclasses, ...
    struct('class_name', 'epochid', 'class_version', '1.0.0')];
pres.epochid = struct('epochid', 't00001');
pres.files = struct('file_list', {{'presentation_time.bin'}}, ...
    'file_info', struct('name', 'presentation_time.bin', ...
    'locations', struct('delete_original', 1, 'uid', uid, ...
    'location', '/a/path/on/the/author/computer/tmp456', ...
    'parameters', '', 'location_type', 'file', 'ingest', 1)));
if withFile
    storeDir = fullfile(testCase.SessionRoot, '.ndi', 'files');
    if ~isfolder(storeDir); mkdir(storeDir); end
    pt = struct('clocktype', {'dev_global_time', 'dev_global_time'}, ...
        'stimopen', {0.5, 6.5}, 'onset', {1, 7}, 'offset', {3, 9}, ...
        'stimclose', {3.5, 9.5}, 'stimevents', {[1 1; 3 2], [7 1; 9 2]});
    ndi.database.fun.write_presentation_time_structure(fullfile(storeDir, uid), pt);
end
bodies = { ...
    jsonencode(makeSessionDoc(session())), ...
    jsonencode(makeSubject(subjId)), ...
    jsonencode(makeRecordingElement(recElem, subjId)), ...
    jsonencode(makeStimulatorElement(stimEl, subjId)), ...
    jsonencode(makeElementEpoch(recElem, 't00001', 'dev_local_time')), ...
    jsonencode(makeStimulusResponse(respId, presId, recElem)), ...
    jsonencode(pres)};
result = runMigrate(testCase, bodies);
end

function [result, presId, sysId] = runIngestedClockPresentation(testCase, stated)
%RUNINGESTEDCLOCKPRESENTATION The runFileClockPresentation presentation with
%   no presentation_time.bin, and the stimulator's daq system ingested: its
%   filenavigator, daqreader and daqsystem, the epochfiles_ingested of t00001
%   whose epochprobemap names the stimulator, and that reader's
%   daqreader_mfdaq_epochdata_ingested for t00001 on dev_local_time. Shapes
%   read from B.zip (the v1 writer's documents: ndi.daq.system,
%   ndi.file.navigator ingest, ndi.daq.reader.mfdaq ingest). The probe map's
%   subjectstring is the subject's local_identifier (a row naming another
%   subject carries the stimulator, carry-170). The epoch's dev_local_time
%   time comes from a SECOND stimulator's element_epoch (the recording
%   element is ndi.element and carried, with its element_epoch, as in
%   runFileClockPresentation); that record is not the presentation's
%   stimulator's, so it is no clock record for it. STATED (default false):
%   give the daq system B's Spike2 rig file kinds (ingestedDaqBodies), so it
%   is stated as a rig rather than carried as v1.
if nargin < 2
    stated = false;
end
subjId  = 'aabb1122ccdd3344_5500000000000040';
recElem = 'aabb1122ccdd3344_5500000000000041';
stimEl  = 'aabb1122ccdd3344_5500000000000042';
presId  = 'aabb1122ccdd3344_5500000000000043';
respId  = 'aabb1122ccdd3344_5500000000000044';
otherSt = 'aabb1122ccdd3344_550000000000004a';
pres = makeStimulusPresentation(presId, stimEl);
pres.stimulus_presentation = rmfield(pres.stimulus_presentation, 'presentation_time');
pres.document_class.superclasses = [pres.document_class.superclasses, ...
    struct('class_name', 'epochid', 'class_version', '1.0.0')];
pres.epochid = struct('epochid', 't00001');
otherStim = makeStimulatorElement(otherSt, subjId);
otherStim.element.name = 'stim2';
% makeElementEpoch gives every element_epoch the same base.id; two in one
% batch must not share it (as the bath test sets stimEpoch's)
otherEpoch = makeElementEpoch(otherSt, 't00001', 'dev_local_time');
otherEpoch.base.id = 'aabb1122ccdd3344_550000000000004b';
% SYSID: the daq system's id (testTheSecondPassKeepsTheBatchsRigIndex)
[daq, sysId] = ingestedDaqBodies('t00001', stated);
bodies = { ...
    jsonencode(makeSessionDoc(session())), ...
    jsonencode(makeSubject(subjId)), ...
    jsonencode(makeRecordingElement(recElem, subjId)), ...
    jsonencode(makeStimulatorElement(stimEl, subjId)), ...
    jsonencode(makeElementEpoch(recElem, 't00001', 'dev_local_time')), ...
    jsonencode(makeStimulusResponse(respId, presId, recElem)), ...
    jsonencode(otherStim), ...
    jsonencode(otherEpoch), ...
    daq{:}, ...
    jsonencode(pres)};
result = runMigrate(testCase, bodies);
end

function [daq, sysId] = ingestedDaqBodies(epochString, stated)
%INGESTEDDAQBODIES The stimulator's daq system ingested, as JSON text: its
%   filenavigator, daqreader and daqsystem, the epochfiles_ingested of
%   EPOCHSTRING whose epochprobemap names the stimulator of
%   makeStimulatorElement (stim / 1 / stimulator, subject animalA), and that
%   reader's daqreader_mfdaq_epochdata_ingested for EPOCHSTRING on
%   dev_local_time. Shapes read from B.zip (runIngestedClockPresentation);
%   shared with the bath test of [bath clock from the ingested epoch table]
%   (Jess Haley, 2026-12-18; VH-Lab/DID-matlab#701).
%   STATED (default false): the navigator holds B's Spike2 rig file kinds
%   (reference.txt, the .smr files, vhspike2_channelgrouping.txt, its probe
%   map; the shape DID-matlab's tests/+did2/+unittest/+helpers/rigContextFor
%   gives that rig), so the migration states the daq system as a rig (its
%   navigator's id goes to the channel grouping kind). With only the .smr
%   kind there is no kind for the navigator's id, and the rig is carried
%   whole as v1 (rig_v1_id_not_placed).
if nargin < 2
    stated = false;
end
navId   = 'aabb1122ccdd3344_5500000000000045';
readId  = 'aabb1122ccdd3344_5500000000000046';
sysId   = 'aabb1122ccdd3344_5500000000000047';
efiId   = 'aabb1122ccdd3344_5500000000000048';
ingId   = 'aabb1122ccdd3344_5500000000000049';
base = @(id, name) struct('id', id, 'session_id', session(), 'name', name, ...
    'datestamp', datestamp());
% document_class as ndi.document writes it from the templates
% (v1DocumentClass): definition, validation, class_name,
% property_list_name, class_version 1, superclasses by definition
nav = struct();
nav.document_class = v1DocumentClass('filenavigator', 'daq/filenavigator', {'base'});
nav.depends_on = struct('name', {}, 'value', {});
nav.base = base(navId, '');
nav.filenavigator = struct('ndi_filenavigator_class', 'ndi.file.navigator.epochdir', ...
    'fileparameters', '{ ''.*\.smr\>'' }', ...
    'epochprobemap_class', 'ndi.epoch.epochprobemap_daqsystem', ...
    'epochprobemap_fileparameters', '');
if stated
    nav.filenavigator.fileparameters = ...
        '{ ''reference.txt'', ''.*\.smr\>'', ''vhspike2_channelgrouping.txt'' }';
    nav.filenavigator.epochprobemap_class = 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab';
    nav.filenavigator.epochprobemap_fileparameters = '{ ''vhspike2_channelgrouping.txt'' }';
end
rd = struct();
rd.document_class = v1DocumentClass('daqreader', 'daq/daqreader', {'base'});
rd.depends_on = struct('name', {}, 'value', {});
rd.base = base(readId, '');
rd.daqreader = struct('ndi_daqreader_class', 'ndi.daq.reader.mfdaq.cedspike2');
sys = struct();
sys.document_class = v1DocumentClass('daqsystem', 'daq/daqsystem', {'base'});
sys.depends_on = struct('name', {'filenavigator_id', 'daqreader_id', 'daqmetadatareader_id'}, ...
    'value', {navId, readId, ''});
sys.base = base(sysId, 'stim_daq');
sys.daqsystem = struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq');
efi = struct();
efi.document_class = v1DocumentClass('epochfiles_ingested', 'ingestion/epochfiles_ingested', {'base'});
efi.depends_on = struct('name', {'filenavigator_id'}, 'value', {navId});
efi.base = base(efiId, '');
efi.epochfiles_ingested = struct('epoch_id', epochString, ...
    'files', {{['epochid://' epochString], ['/a/path/on/the/author/computer/' epochString '/data.smr']}}, ...
    'epochprobemap', sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
    'stim\t1\tstimulator\tstim_daq:mk1\tanimalA\n']));
ing = struct();
ing.document_class = v1DocumentClass('daqreader_mfdaq_epochdata_ingested', ...
    'ingestion/daqreader_mfdaq_epochdata_ingested', ...
    {'base', 'epochid', 'ingestion/daqreader_epochdata_ingested'});
ing.depends_on = struct('name', {'daqreader_id'}, 'value', {readId});
ing.base = base(ingId, '');
ing.epochid = struct('epochid', epochString);
ing.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {{'dev_local_time'}}, 't0_t1', [0 100]));
ing.daqreader_mfdaq_epochdata_ingested = struct('parameters', ...
    struct('sample_analog_segment', 1e6, 'sample_digital_segment', 1e7));
% the archive's files, as ndi.daq.reader.mfdaq/ingest writes them (the
% Dab corpus's documents: file_list, and file_info naming each file's
% cloud location); the bytes are absent, as in the corpus zips
% (NDI-matlab #785)
fi = @(name, uid) struct('name', name, 'locations', struct('delete_original', 0, ...
    'uid', uid, 'location', ['ndic://000000000000000000000000/' uid], 'parameters', '', ...
    'location_type', 'ndicloud', 'ingest', 0));
ing.files = struct('file_list', {{'channel_list.bin', 'ai_group1_seg.nbf_#'}}, ...
    'file_info', [fi('channel_list.bin', 'aabb1122ccdd3344_550000000000004c'), ...
    fi('ai_group1_seg.nbf_1', 'aabb1122ccdd3344_550000000000004d')]);
daq = {jsonencode(nav), jsonencode(rd), jsonencode(sys), jsonencode(efi), ...
    jsonencode(ing)};
end

function dc = v1DocumentClass(className, path, supers)
%V1DOCUMENTCLASS The document_class block ndi.document writes for the NDI
%   template PATH (relative to database_documents, no .json), class
%   CLASSNAME, with the superclass templates SUPERS: as NDI origin/main's
%   templates give it and the Dab corpus's documents hold it
%   (dab_slice_tetanus_v1.json): definition, validation, class_name,
%   property_list_name, class_version 1, superclasses by definition only.
sup = struct('definition', {});
for k = 1:numel(supers)
    sup(k).definition = ['$NDIDOCUMENTPATH/' supers{k} '.json'];
end
dc = struct('definition', ['$NDIDOCUMENTPATH/' path '.json'], ...
    'validation', ['$NDISCHEMAPATH/' path '_schema.json'], ...
    'class_name', className, 'property_list_name', className, ...
    'class_version', 1, 'superclasses', sup);
end

function assertNoDeferral(testCase, result)
for k = 1:numel(result.quarantine)
    verifyEmpty(testCase, ...
        regexp(result.quarantine(k).reason, 'needsSessionContext|NDI layer', 'once'), ...
        sprintf('a document was left deferred: %s', result.quarantine(k).reason));
end
end

% ===================== v1 body builders (bath) ============================

function body = makeSessionDoc(sessDocId)
%MAKESESSIONDOC The did_v1 `session` document, from the NDI template.
%   ndi.session.dir creates and PERSISTS one on first open, so a real migration
%   has it; this fixture had never carried one, which is why the epoch mint
%   silently refused here. Shape read from the writer's own template, NOT from a
%   DID-side schema (the ground-truth rule):
%
%     NDI-matlab src/ndi/ndi_common/database_documents/session.json
%       class_name "session", superclasses [base], depends_on [],
%       "session": { "reference": "" }
%
%   `session` has NO migrator -- it passes through as `session` (DID-schema
%   V_eta_coverage_ledger.md:71, "passes through as `session` (no migrator)";
%   persist) -- and V_eta/stable/session.json makes `reference` mustBeNonEmpty,
%   so it is populated rather than left blank.
%
%   NOTE base.id here is DELIBERATELY NOT base.session_id: ndi.document.m mints
%   base.id from a fresh ndi.ido() while ndi.session's newdocument sets
%   base.session_id separately, and epochMint INDEXES the session documents
%   rather than assuming the two strings are equal (epochMint.m, "the session
%   DOCUMENT's `base.id`, which is NOT the `base.session_id` its siblings
%   carry"). A fixture that made them equal would let a broken index pass.
body = struct();
body.document_class = struct('class_name', 'session', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
body.depends_on = struct('name', {}, 'value', {});
body.base = struct('id', sessDocId, 'session_id', session(), ...
    'name', 'session', 'datestamp', datestamp());
body.session = struct('reference', 'exp_eta_1');
end

function body = makeStimulatorElement(stimId, subjId)
% The stimulator probe as NDI writes it: `ndi_element_class` is the class
% probetype2object.json maps type `stimulator` to,
% ndi.probe.timeseries.stimulator. [element types have no default] (Jess
% Haley, 2026-10-26, did-schema V_eta_go_forward_class_audit.md): "A
% registered probe type ... is a `device` ONLY when the element's
% `ndi_element_class` is `ndi.probe.*` ... Any other type, or a probe type on
% a non-probe class, is carried as v1". With the old 'ndi.element' the
% stimulator was carried (carry-063) and, by [dependents of a carried document
% carry], its element_epoch too, so no untied extent reached epochMint.
% base.name is '' because ndi.element/newdocument sets element.* only and
% never writes one; [element name kept apart, base.name carried] (Jess Haley,
% 2026-10-30, did-schema V_eta_go_forward_class_audit.md; DID-matlab #299,
% carry-149) carries an element whose base.name is non-empty, and with it,
% by [dependents of a carried document carry], its epoch and presentations.
body = struct();
body.document_class = v1DocumentClass('element', 'element', {'base'});
% depends_on as ndi.element/newdocument writes it, in NDI's element.json
% template order: underlying_element_id ([] for a probe, which has no
% underlying element: set_dependency_value(..., []), as the Dab corpus
% holds it), then subject_id. ndi.element opens a document only with both.
body.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, 'value', {[], subjId});
body.base = struct('id', stimId, 'session_id', session(), ...
    'name', '', 'datestamp', datestamp());
% direct true: ndi.probe(SESSION, NAME, REFERENCE, TYPE, SUBJECT) always
% sets direct = 1 (probe.m), and newdocument writes it (the Dab corpus's
% stimulators hold "direct": true). A stimulator with direct 0 is a shape
% no writer produces: the migrator then writes its subject as a
% derived_from parent, which ndi.element reads as an underlying element
% (ndi.vintage.elementFields, RESIDUAL AMBIGUITY).
body.element = struct('ndi_element_class', 'ndi.probe.timeseries.stimulator', 'name', 'stim', ...
    'reference', 1, 'type', 'stimulator', 'direct', true);
end

function body = makeElementEpoch(stimId, epochId, clock)
body = struct();
body.document_class = struct('class_name', 'element_epoch', 'class_version', '1.0.0', ...
    'superclasses', [ ...
        struct('class_name', 'base',    'class_version', '1.0.0'), ...
        struct('class_name', 'epochid', 'class_version', '1.0.0')]);
body.depends_on = struct('name', {'element_id'}, 'value', {stimId});
body.base = struct('id', 'aabb1122ccdd3344_5500000000000003', ...
    'session_id', session(), 'name', 'stim_epoch', 'datestamp', datestamp());
body.epochid = struct('epochid', epochId);
body.element_epoch = struct('epoch_clock', clock, 't0_t1', [0 1]);
end

function body = makeStimulusBath(stimId, epochId)
body = struct();
body.document_class = struct('class_name', 'stimulus_bath', 'class_version', '1.0.0', ...
    'superclasses', [ ...
        struct('class_name', 'base',    'class_version', '1.0.0'), ...
        struct('class_name', 'epochid', 'class_version', '1.0.0')]);
body.depends_on = struct('name', {'stimulus_element_id'}, 'value', {stimId});
body.base = struct('id', 'aabb1122ccdd3344_5500000000000004', ...
    'session_id', session(), 'name', 'bath', 'datestamp', datestamp());
body.epochid = struct('epochid', epochId);
body.stimulus_bath = struct( ...
    'location', struct('ontologyNode', 'uberon:0001017', 'name', 'CNS'), ...
    'mixture_table', 'CHEBI:26710,sodium chloride,125,,mM');
end

% ===================== v1 body builders (presentation) ====================

function body = makeSubject(subjId)
body = struct();
body.document_class = struct('class_name', 'subject', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
body.depends_on = struct('name', {}, 'value', {});
body.base = struct('id', subjId, 'session_id', session(), ...
    'name', 'animal', 'datestamp', datestamp());
body.subject = struct('local_identifier', 'animalA', 'description', '');
end

function body = makeRecordingElement(elemId, subjId)
% base.name '' as ndi.element/newdocument writes it (see makeStimulatorElement;
% a non-empty one is carry-149).
body = struct();
body.document_class = v1DocumentClass('element', 'element', {'base'});
% depends_on as ndi.element/newdocument writes it, in NDI's element.json
% template order: underlying_element_id ([] for a probe, which has no
% underlying element: set_dependency_value(..., []), as the Dab corpus
% holds it), then subject_id. ndi.element opens a document only with both.
body.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, 'value', {[], subjId});
body.base = struct('id', elemId, 'session_id', session(), ...
    'name', '', 'datestamp', datestamp());
body.element = struct('ndi_element_class', 'ndi.element', 'name', 'ctx', ...
    'reference', 1, 'type', 'lfp', 'direct', true);
end

function body = makeStimulusResponse(respId, presId, elemId)
body = struct();
body.document_class = struct('class_name', 'stimulus_response', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
body.depends_on = [ ...
    struct('name', 'stimulus_presentation_id', 'value', presId), ...
    struct('name', 'element_id',               'value', elemId)];
body.base = struct('id', respId, 'session_id', session(), ...
    'name', 'resp', 'datestamp', datestamp());
body.stimulus_response = struct('response_type', 'mean');
end

function body = makeStimulusPresentation(presId, stimEl)
% TWO NOISE STIMULI (stochasticgridstim, every parameter an entry). Written
% when [generic stage is lossless] (Jess Haley, 2026-10-25) left a grating
% presentation as v1; since [unread stimulus parameters are method parameters]
% (2026-10-27) a grating folds too (makeGratingPresentation /
% testAGratingPresentationFoldsWithItsUnreadKeysAsMethodParameters).
s1 = noiseStim(1); s2 = noiseStim(2);
body = struct();
body.document_class = struct('class_name', 'stimulus_presentation', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
body.depends_on = struct('name', {'stimulus_element_id'}, 'value', {stimEl});
body.base = struct('id', presId, 'session_id', session(), ...
    'name', 'sp', 'datestamp', datestamp());
body.stimulus_presentation = struct('presentation_order', [1 2], ...
    'presentation_time', [trialTime(0, 4) trialTime(5, 9)], 'stimuli', [s1 s2]);
end

function tf = settingMinted(name)
% the term registry in use holds a node for this decided stimulus setting
% term (ndi.migrate.internal.stimulusSettingTerm reads it from there)
t = ndi.migrate.internal.stimulusSettingTerm(name);
tf = isstruct(t) && ~isempty(t.node);
end

function body = makeGratingPresentation(presId, stimEl)
%MAKEGRATINGPRESENTATION The two-grating presentation (45 and 90 degrees).
body = makeStimulusPresentation(presId, stimEl);
body.stimulus_presentation.stimuli = [gratingStim(45) gratingStim(90)];
% the epoch string every real presentation carries (stimulus_presentation.json
% lists `epochid` as a superclass): the v1 document is carried as it stands,
% so it must be one its tombstone accepts
body.document_class.superclasses = [body.document_class.superclasses, ...
    struct('class_name', 'epochid', 'class_version', '1.0.0')];
body.epochid = struct('epochid', 't00001');
end

function s = noiseStim(seed)
%NOISESTIM A NewStim stochasticgridstim parameter set (the required fields of
%   verifystochasticgridstim.m); only randState varies.
s = struct('parameters', struct( ...
    'BG', [128 128 128], 'N', 100, 'angle', 0, ...
    'dispprefs', {{'BGpretime', 0, 'BGposttime', 0}}, ...
    'dist', [1 1], 'fps', 15, 'pixSize', [50 50], ...
    'randState', [seed 0.6704957765200832 0.08449867537860833], ...
    'rect', [0 0 800 600], 'values', [0 0 0; 255 255 255]));
end

function s = gratingStim(angle)
%GRATINGSTIM A real periodicstim parameter set (imageType 2, sine, drifting):
%   the second pass recognises the NewStim class by the required-field set its
%   verifyperiodicstim.m checks (Jess Haley, 2026-10-21), so a loose
%   {angle, sFrequency, tFrequency} struct is no longer a grating. Fields as
%   on the 20211116 225-stimulus oridir run; only `angle` varies here.
s = struct('parameters', struct( ...
    'imageType', 2, 'animType', 4, 'flickerType', 0, ...
    'angle', angle, ...
    'chromhigh', [255 255 255], 'chromlow', [0 0 0], ...
    'sFrequency', 0.5, 'sPhaseShift', 0, 'distance', 57, ...
    'tFrequency', 2, 'barWidth', 0.5, ...
    'rect', [0 0 800 600], 'nCycles', 1, 'contrast', 1, ...
    'background', 0.5, 'backdrop', 0.5, 'barColor', 1, ...
    'nSmoothPixels', 2, 'fixedDur', 0, 'windowShape', 0, 'loops', 0, ...
    'dispprefs', {{'BGposttime', 3}}));
end

function t = trialTime(onset, offset)
t = struct('onset', onset, 'offset', offset);
end

function s = session()
s = 'aabb1122ccdd3344_9900aabbccddeeff';
end

function n = variableName(e)
% a method parameter entry's variable: a term {node, name} or a label {name}
n = '';
if isstruct(e) && isfield(e, 'variable')
    v = e.variable;
    if isstruct(v) && isfield(v, 'name'); n = char(v(1).name);
    elseif ischar(v) || isstring(v); n = char(v); end
end
end

function d = rawLabel(targetId, node)
% +setup/+conv/+haley/doImport.m: ndi.document('ontologyLabel', 'ontologyLabel',
% struct('ontologyNode', ...)) + session.newdocument, then
% set_dependency_value('document_id', ...)
d = ndi.document('ontologyLabel', 'ontologyLabel', struct('ontologyNode', node));
d = d.setproperties('base.session_id', session());
d = d.set_dependency_value('document_id', targetId);
end

function n = classCount(byClass, classNames)
% the summed count for CLASSNAMES (a cellstr) in a {class_name, count} struct
% array; 0 when absent
n = 0;
if ~isstruct(byClass) || isempty(byClass) || ~isfield(byClass, 'class_name')
    return;
end
hit = ismember({byClass.class_name}, classNames);
if any(hit)
    n = sum([byClass(hit).count]);
end
end

function d = datestamp()
d = '2024-06-01T12:00:00.000Z';
end

% ===================== inspection / sqlite helpers ========================

function body = findById(dstPath, wantId)
%FINDBYID The document with this base.id, or [] -- the unambiguous lookup.
%   findByClass below returns the FIRST document of a class, which is fine while
%   a class has one instance. Once epochMint began minting epoch EXTENT
%   references there are several `relative_reference` documents per run and
%   "the first one" is whatever sqlite returns, so a test that means a SPECIFIC
%   document has to name it. Use this whenever the document under test is
%   identified by an EDGE rather than by its class.
body = [];
db = did2.database.sqlitedb(dstPath);
cleanup = onCleanup(@() db.close()); %#ok<NASGU>
ids = db.allIds();
for k = 1:numel(ids)
    doc = db.get(ids{k});
    s = doc.toStruct();
    if strcmp(ndi.document.idOf(s), wantId)
        body = s;
        return;
    end
end
end

function body = findEntity(dstPath, typeName)
%FINDENTITY The first did-schema #88 `entity` whose `type.name` is typeName.
body = [];
for b = findAllByClass(dstPath, 'entity')
    s = b{1};
    if ndi.v2.hasBlock(s, 'entity') && ~isempty(ndi.v2.blockOf(s, 'entity', 'type', [])) ...
            && isstruct(ndi.v2.blockOf(s, 'entity', 'type')) && isfield(ndi.v2.blockOf(s, 'entity', 'type'), 'name') ...
            && ndi.v2.vocabIs('entity_type', ndi.v2.blockOf(s, 'entity', 'type'), typeName)
        body = s;
        return;
    end
end
end

function bodies = findAllByClass(dstPath, className)
%FINDALLBYCLASS Every document of a class, so a COUNT can be asserted.
%   findByClass answers "is there one"; this answers "how many, and which".
bodies = {};
db = did2.database.sqlitedb(dstPath);
cleanup = onCleanup(@() db.close()); %#ok<NASGU>
ids = db.allIds();
for k = 1:numel(ids)
    doc = db.get(ids{k});
    if strcmp(doc.className(), className)
        bodies{end+1} = doc.toStruct(); %#ok<AGROW>
    end
end
end

function body = findTermObservation(dstPath, variableName)
% the first term observation whose variable is VARIABLENAME ([] when none):
% its label, or -- for the registered anatomy variables -- its node, so a
% site written as NCIT:C13717 "Anatomic Site" is found by 'anatomical location'
body = [];
nodes = struct('anatomical_location', 'NCIT:C13717', ...
    'anatomical_structure', 'UBERON:0000061');
key = strrep(variableName, ' ', '_');
for d = findAllByClass(dstPath, 'observation')
    x = d{1};
    if ~(ndi.v2.hasBlock(x, 'statement') && isfield(ndi.v2.blockStruct(x, 'statement'), 'variable')); continue; end
    v = ndi.v2.blockOf(x, 'statement', 'variable');
    byNode = isfield(nodes, key) && isfield(v, 'node') && strcmpi(v.node, nodes.(key));
    if byNode || strcmp(v.name, variableName)
        body = x;
        return;
    end
end
end

function body = findByClass(dstPath, className)
body = [];
db = did2.database.sqlitedb(dstPath);
cleanup = onCleanup(@() db.close()); %#ok<NASGU>
ids = db.allIds();
for k = 1:numel(ids)
    doc = db.get(ids{k});
    if strcmp(doc.className(), className)
        body = doc.toStruct();
        return;
    end
end
end

function v = depValue(body, name)
v = '';
if isfield(body, 'depends_on') && isstruct(body.depends_on)
    for k = 1:numel(body.depends_on)
        d = body.depends_on(k);
        if isfield(d, 'name') && strcmp(d.name, name)
            if isfield(d, 'value'); v = d.value;
            elseif isfield(d, 'document_id'); v = d.document_id; end
            return;
        end
    end
end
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

function tf = etaEnabled()
raw = lower(strtrim(getenv('NDI_TEST_ETA')));
tf = ismember(raw, {'1', 'true', 'yes', 'y', 'on'});
end

function s = resultDiag(result)
% Compact dump of what the migration actually produced, so a missing-doc
% failure names the migrated classes and every quarantine reason instead of
% just reporting `[]`.
byClass = '(none)';
if isfield(result, 'summary') && isfield(result.summary, 'by_class') ...
        && isstruct(result.summary.by_class)
    fns = fieldnames(result.summary.by_class);
    if ~isempty(fns); byClass = strjoin(fns(:)', ', '); end
end
reasons = {};
if isfield(result, 'quarantine')
    for k = 1:numel(result.quarantine)
        q = result.quarantine(k);
        cn = ''; rs = '';
        if isfield(q, 'class_name'); cn = char(q.class_name); end
        if isfield(q, 'reason');     rs = char(q.reason);     end
        reasons{end+1} = sprintf('[%s] %s', cn, rs); %#ok<AGROW>
    end
end
quar = '(none)';
if ~isempty(reasons); quar = strjoin(reasons, ' | '); end
% ORPHANS BY NAME, not by count. A bare `orphan_count = 2` says the graph does
% not close and nothing else; the three fields did2.validate.references already
% records -- which document, which edge, which missing target -- are what turns
% that into something actionable, and they were being thrown away at the point
% of failure. Printed unconditionally so a PASSING diagnostic (0 orphans) and a
% failing one are the same shape.
orph = '(none)';
if isfield(result, 'references') && isstruct(result.references) ...
        && isfield(result.references, 'orphans')
    rows = {};
    for k = 1:numel(result.references.orphans)
        o = result.references.orphans(k);
        rows{end+1} = sprintf('%s(%s).%s -> %s', ...
            charField(o, 'doc_class'), charField(o, 'doc_id'), ...
            charField(o, 'edge_name'), charField(o, 'edge_document_id')); %#ok<AGROW>
    end
    if ~isempty(rows); orph = strjoin(rows, ' | '); end
end
s = sprintf(['migrated by_class = {%s}; quarantine = {%s}; ' ...
    'orphans (%d of %d edges examined over %d docs) = {%s}'], ...
    byClass, quar, orphanCount(result), edgesExamined(result), ...
    totalDocs(result), orph);
end

function n = orphanCount(result)
n = -1;
if isfield(result, 'references') && isfield(result.references, 'orphan_count')
    n = result.references.orphan_count;
end
end

function n = edgesExamined(result)
n = -1;
if isfield(result, 'references') && isfield(result.references, 'edges_examined')
    n = result.references.edges_examined;
end
end

function n = totalDocs(result)
n = -1;
if isfield(result, 'references') && isfield(result.references, 'total_docs')
    n = result.references.total_docs;
end
end

function v = charField(s, name)
v = '';
if isstruct(s) && isfield(s, name) && (ischar(s.(name)) || isstring(s.(name)))
    v = char(s.(name));
end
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

function rows = cohortRows(dstPath)
%COHORTROWS '<id> <creation_timestamp>' for the session cohort entity and each
%   member_of edge into it, sorted: the documents whose timestamp the cohort's
%   contributors choose.
rows = {};
cohortIds = {};
ents = findAllByClass(dstPath, 'entity');
for k = 1:numel(ents)
    e = ents{k};
    if ndi.v2.hasBlock(e, 'entity') && isfield(ndi.v2.blockStruct(e, 'entity'), 'local_identifier') ...
            && startsWith(char(ndi.v2.blockOf(e, 'entity', 'local_identifier')), 'session cohort ')
        cohortIds{end+1} = char(ndi.document.idOf(e)); %#ok<AGROW>
        rows{end+1} = [char(ndi.document.idOf(e)) ' ' char(char(ndi.v2.rootField(e, 'creation_timestamp', '')))]; %#ok<AGROW>
    end
end
rels = findAllByClass(dstPath, 'directed_relation');
for k = 1:numel(rels)
    r = rels{k};
    if any(strcmp(char(depValue(r, 'parent_id')), cohortIds))
        rows{end+1} = [char(ndi.document.idOf(r)) ' ' char(char(ndi.v2.rootField(r, 'creation_timestamp', '')))]; %#ok<AGROW>
    end
end
rows = sort(rows);
end

function s = classList(which, ids, classes)
% "<id> (<class>), ..." for the ids in WHICH
parts = cell(1, numel(which));
for k = 1:numel(which)
    parts{k} = sprintf('%s (%s)', which{k}, classes{find(strcmp(ids, which{k}), 1)});
end
s = strjoin(parts, ', ');
end

function v = fieldOrEmpty(s, name)
v = [];
if isstruct(s) && isfield(s, name)
    v = s.(name);
end
end

function rmdirQuietly(d)
try
    if isfolder(d); rmdir(d, 's'); end
catch
end
end
