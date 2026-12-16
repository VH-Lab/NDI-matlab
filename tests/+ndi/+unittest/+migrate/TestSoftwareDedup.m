classdef TestSoftwareDedup < matlab.unittest.TestCase
%TESTSOFTWAREDEDUP Unit tests for the V_eta `software` dedup second pass (pure
%   struct logic; no database).
%
%   ndi.migrate.internal.softwareDedup merges the duplicate `software` ENTITIES
%   that pass 1 cannot avoid minting -- a single-document migrator sees one
%   source document and cannot know another already minted the same program --
%   and retargets every edge that pointed at the ones removed. Merge key is
%   (scope, entity name, version), the version being the text of the entity's
%   version assertion (did-schema #88).
%
%   ---------------------------------------------------------------------
%   WHAT THESE FIXTURES ARE BUILT FROM
%   ---------------------------------------------------------------------
%   Every fixture is a FLAT v2 document (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-15 [no nested v2 governs stored documents];
%   Waltham-Data-Science/did-schema#569): the envelope, the root's `id` and
%   creation timestamp, and each class's fields at the top level, under the
%   names the loaded schema gives them (ndi.v2.flatFieldName,
%   ndi.v2.valueCellName). A document's session is a `session_id` edge, which
%   ndi.v2.sessionIdOf reads, so the session-scoped cases still have a
%   session to compare. The shapes come from the writers, not from a schema:
%     - software:  did-matlab +did2/+convert/+migrators_j/private/jSoftware.m
%                  (an `entity` of type software, its NAME@VERSION handle and
%                  its URL as a string identifier, then, when a version is
%                  given, a text assertion of it, IAO:0000129 'version
%                  number')
%     - `software_id` edge on a calculator leaf: private/jCalculation.m
%     - `reader_id` edge:  migrators_j/daqsystem.m, whose target is the
%                          software entity migrators_j/daqreader.m produced
%                          WITH THE v1 ID PRESERVED. That id preservation is
%                          the whole reason the pinning rule exists, so it is
%                          reproduced here rather than paraphrased.
%   The pre-#88 `software` class (a `software` block with name and version),
%   which the pass no longer reads, is not built here: it is retired, and no
%   writer on the migration path emits it.
%
%   Run with:  runtests('ndi.unittest.migrate.TestSoftwareDedup')
%
%   Fixtures/accessors are LOCAL FUNCTIONS below the classdef -- the same
%   arrangement TestPathSPromotion had to adopt after class-qualified static
%   helpers failed to resolve inside the package.

    methods (Test)

        % ============================================================ merging

        function testTwoMintsOfOneProgramCollapseToOne(testCase)
            % The headline case: two calculator outputs in one session naming
            % ndi.calc.vis.oridir @ 1.2 mint two identical entities (each with
            % its version assertion) in pass 1.
            structs = [ ...
                softwareDocs('sw_a', 'sess_1', 'ndi.calc.vis.oridir', '1.2', ''), ...
                softwareDocs('sw_b', 'sess_1', 'ndi.calc.vis.oridir', '1.2', ''), ...
                {leafBody('leaf_a', 'sess_1', 'sw_a')}, ...
                {leafBody('leaf_b', 'sess_1', 'sw_b')}];

            [kept, report] = ndi.migrate.internal.softwareDedup(structs);

            testCase.verifyTrue(report.changed);
            testCase.verifyEqual(report.documents_inspected, 6);
            testCase.verifyEqual(report.software_seen, 2);
            testCase.verifyEqual(report.merge_groups, 1);
            testCase.verifyEqual(report.software_merged_away, 1);
            testCase.verifyEqual(report.software_surviving, 1);
            % the merged-away entity goes, and its version assertion with it
            testCase.verifyEqual(report.version_assertions_dropped, 1);
            testCase.verifyEqual(numel(kept), 4);

            % ONE survivor, and BOTH leaves point at it.
            sw = softwareOf(kept);
            testCase.verifyEqual(numel(sw), 1);
            survivorId = ndi.document.idOf(sw{1});
            testCase.verifyEqual(depValue(firstWithId(kept, 'leaf_a'), 'software_id'), ...
                survivorId);
            testCase.verifyEqual(depValue(firstWithId(kept, 'leaf_b'), 'software_id'), ...
                survivorId);
            % exactly one edge had to move
            testCase.verifyEqual(report.edges_retargeted, 1);
        end

        function testSurvivorIsDeterministicNotOrderDependent(testCase)
            % Migration output must not depend on the order documents came out
            % of a database. Same bodies, reversed, must give the same
            % survivor.
            a = softwareDocs('sw_zzz', 'sess_1', 'prog', '1', '');
            b = softwareDocs('sw_aaa', 'sess_1', 'prog', '1', '');
            fwd = ndi.migrate.internal.softwareDedup([a, b]);
            rev = ndi.migrate.internal.softwareDedup([b, a]);
            testCase.verifyEqual(idOfSoftware(fwd), 'sw_aaa');
            testCase.verifyEqual(idOfSoftware(rev), 'sw_aaa');
        end

        function testDifferentSessionsDoNotMergeButAreCounted(testCase)
            % With no dataset in the batch the key's scope is the session:
            % merging across sessions would put documents of session B on an
            % entity of session A. That is a modelling call, so the pass
            % MEASURES it instead.
            structs = [ ...
                softwareDocs('sw_a', 'sess_1', 'ndi.calc.vis.oridir', '1.2', ''), ...
                softwareDocs('sw_b', 'sess_2', 'ndi.calc.vis.oridir', '1.2', '')];
            [kept, report] = ndi.migrate.internal.softwareDedup(structs);
            testCase.verifyFalse(report.changed);
            testCase.verifyEqual(numel(softwareOf(kept)), 2);
            % the measurement, which is the point of the test
            testCase.verifyEqual(report.cross_session_groups, 1);
            testCase.verifyEqual(report.cross_session_collapsible, 1);
        end

        function testNamelessSoftwareNeverMerges(testCase)
            % "Both nameless" is not evidence of being the same program.
            structs = [ ...
                softwareDocs('sw_a', 'sess_1', '', '', ''), ...
                softwareDocs('sw_b', 'sess_1', '', '', '')];
            [kept, report] = ndi.migrate.internal.softwareDedup(structs);
            testCase.verifyFalse(report.changed);
            testCase.verifyEqual(report.unnamed_seen, 2);
            testCase.verifyEqual(numel(softwareOf(kept)), 2);
        end

        % ======================================================== retargeting

        function testRetargetsAnEdgeThatIsNotCalledSoftwareId(testCase)
            % THE REASON RETARGETING IS BY TARGET ID. Seven V_eta edges declare
            % must_refer_to_document_class == "software" and one of them is
            % `acquisition_system.reader_id` (did_v1 daqreader dissolves into a
            % software entity). A name-based sweep would have skipped it and
            % left a dangling reference.
            structs = [ ...
                softwareDocs('sw_a', 'sess_1', 'ndi.daq.reader.mfdaq.intan', '', ''), ...
                softwareDocs('sw_b', 'sess_1', 'ndi.daq.reader.mfdaq.intan', '', ''), ...
                {acquisitionSystemBody('sys_1', 'sess_1', 'sw_b')}];

            [kept, report] = ndi.migrate.internal.softwareDedup(structs);

            testCase.verifyTrue(report.changed);
            % sw_b is PINNED (an inbound edge that is not software_id), so it
            % survives and sw_a is the one merged away.
            testCase.verifyEqual(report.software_pinned, 1);
            testCase.verifyEqual(idOfSoftware(kept), 'sw_b');
            testCase.verifyEqual( ...
                depValue(firstWithId(kept, 'sys_1'), 'reader_id'), 'sw_b');
            % nothing had to move -- the pinned entity was already the target
            testCase.verifyEqual(report.edges_retargeted, 0);
        end

        function testPinnedEntityIsNeverMergedAway(testCase)
            % An id-preserved entity (daqreader.m keeps the v1 document id
            % deliberately) may be referred to by means this pass cannot see --
            % CLAUDE.md: "a `depends_on` sweep is not a reference check ... grep
            % for the NAME too". So a pinned entity is always the survivor,
            % whatever its id sorts as. Here the pinned id sorts LAST, which is
            % what would break a naive smallest-id rule.
            structs = [ ...
                softwareDocs('sw_aaa', 'sess_1', 'prog', '', ''), ...
                softwareDocs('sw_zzz', 'sess_1', 'prog', '', ''), ...
                {acquisitionSystemBody('sys_1', 'sess_1', 'sw_zzz')}];
            [kept, report] = ndi.migrate.internal.softwareDedup(structs);
            testCase.verifyTrue(report.changed);
            testCase.verifyEqual(idOfSoftware(kept), 'sw_zzz');
            testCase.verifyEqual(report.software_merged_away, 1);
        end

        function testTwoPinnedEntitiesOnOneKeyAreLeftAlone(testCase)
            % Both ids are load-bearing and this pass cannot decide which one to
            % destroy. Report the collision; change nothing.
            structs = [ ...
                softwareDocs('sw_a', 'sess_1', 'prog', '', ''), ...
                softwareDocs('sw_b', 'sess_1', 'prog', '', ''), ...
                {acquisitionSystemBody('sys_1', 'sess_1', 'sw_a')}, ...
                {acquisitionSystemBody('sys_2', 'sess_1', 'sw_b')}];
            [kept, report] = ndi.migrate.internal.softwareDedup(structs);
            testCase.verifyFalse(report.changed);
            testCase.verifyEqual(report.software_pinned, 2);
            testCase.verifyEqual(report.pinned_key_collisions, 1);
            testCase.verifyEqual(report.merge_groups, 0);
            testCase.verifyEqual(numel(softwareOf(kept)), 2);
        end

        function testRetargetsAnEdgeSpelledDocumentId(testCase)
            % Both spellings are live on this path: a raw v1 body carries
            % `value`, a body did2.build wrote carries `document_id`.
            % Rewriting the wrong one leaves the edge silently unchanged.
            leaf = leafBody('leaf_a', 'sess_1', 'sw_b');
            leaf.depends_on = struct('name', 'software_id', 'document_id', 'sw_b');
            structs = [ ...
                softwareDocs('sw_a', 'sess_1', 'prog', '1', ''), ...
                softwareDocs('sw_b', 'sess_1', 'prog', '1', ''), ...
                {leaf}];
            [kept, report] = ndi.migrate.internal.softwareDedup(structs);
            testCase.verifyTrue(report.changed);
            testCase.verifyEqual(report.edges_retargeted, 1);
            k = firstWithId(kept, 'leaf_a');
            testCase.verifyEqual(k.depends_on(1).document_id, 'sw_a');
        end

        % ================================================= survivor repair

        function testSurvivorGetsTheDedupHandleRepaired(testCase)
            % local_identifier is a CONVENIENCE, not the key -- and it was
            % missing from two of the three pass-1 minters until the 2026-08-10
            % consolidation. The survivor's handle is recomposed from the merge
            % key so a corpus migrated before that consolidation still ends up
            % consistent.
            a = softwareDocs('sw_a', 'sess_1', 'prog', '1.2', '');
            a{1} = rmfield(a{1}, 'local_identifier');
            b = softwareDocs('sw_b', 'sess_1', 'prog', '1.2', '');
            b{1} = rmfield(b{1}, 'local_identifier');
            [kept, report] = ndi.migrate.internal.softwareDedup([a, b]);
            sw = softwareOf(kept);
            testCase.verifyEqual(numel(sw), 1);
            testCase.verifyEqual(sw{1}.local_identifier, 'prog@1.2');
            testCase.verifyEqual(report.local_identifier_repaired, 1);
        end

        function testGlobalIdentifiersAreUnionedNotDropped(testCase)
            % Two mints of one program can carry different URLs (a homepage from
            % one app block, a repository from another). Both are facts about
            % the same software; keeping only the survivor's would be silent
            % loss, and re-deriving one would be invention.
            a = softwareDocs('sw_a', 'sess_1', 'prog', '1', 'https://a.example');
            b = softwareDocs('sw_b', 'sess_1', 'prog', '1', 'https://b.example');
            kept = ndi.migrate.internal.softwareDedup([a, b]);
            sw = softwareOf(kept);
            testCase.verifyEqual(numel(sw), 1);
            vals = sort(sw{1}.(gidField()));
            testCase.verifyEqual(vals, {'https://a.example', 'https://b.example'});
        end

        function testIdenticalGlobalIdentifiersCollapse(testCase)
            a = softwareDocs('sw_a', 'sess_1', 'prog', '1', 'https://a.example');
            b = softwareDocs('sw_b', 'sess_1', 'prog', '1', 'https://a.example');
            kept = ndi.migrate.internal.softwareDedup([a, b]);
            sw = softwareOf(kept);
            testCase.verifyEqual(numel(sw), 1);
            testCase.verifyEqual(sw{1}.(gidField()), {'https://a.example'});
        end

        % ================================================== the instrument

        function testReportCarriesItsDenominatorEvenWhenNothingMatched(testCase)
            % Operating rule 5. A body set with no `software` at all must still
            % report how much it read, so "found nothing" and "read nothing" are
            % distinguishable from the report alone.
            leaf = leafBody('leaf_a', 'sess_1', 'sw_missing');
            [~, report] = ndi.migrate.internal.softwareDedup({leaf});
            testCase.verifyEqual(report.documents_inspected, 1);
            testCase.verifyEqual(report.software_seen, 0);
            % AND the edge denominator, which is the half that is easy to get
            % wrong: the edge walk has to run BEFORE the no-software early
            % return, or "looked at everything, matched nothing" reports the
            % same 0 as "looked at nothing". The leaf has two edges, its
            % session and its software.
            testCase.verifyEqual(numel(leaf.depends_on), 2, 'the fixture');
            testCase.verifyEqual(report.edges_examined, 2);
            testCase.verifyFalse(report.changed);
        end

        function testEmptyInputStillReportsAZeroDenominator(testCase)
            [kept, report] = ndi.migrate.internal.softwareDedup({});
            testCase.verifyEmpty(kept);
            testCase.verifyEqual(report.documents_inspected, 0);
            testCase.verifyFalse(report.changed);
        end

        function testEdgesExaminedCountsEveryEdgeNotJustSoftwareOnes(testCase)
            % edges_examined is the denominator for edges_retargeted, so it has
            % to be the count of edges LOOKED AT, not of edges that matched.
            leaf = leafBody('leaf_a', 'sess_1', 'sw_a');
            leaf.depends_on(end+1) = struct('name', 'subject_id', 'value', 'subj_1');
            structs = [softwareDocs('sw_a', 'sess_1', 'prog', '1', ''), {leaf}];
            % the entity's session (1); its version assertion's entity and
            % session (2); the leaf's session, software and subject (3)
            nEdges = sum(cellfun(@(s) numel(s.depends_on), structs));
            testCase.verifyEqual(nEdges, 6, 'the fixture');
            [~, report] = ndi.migrate.internal.softwareDedup(structs);
            testCase.verifyEqual(report.edges_examined, 6);
        end


        function testComponentsMergeAtOneProgramVersionAndPartOfIsKeptOnce(testCase)
            % [software components are named as their repo calls them]
            % (Decided by Jess Haley, 2026-12-11, did-schema
            % did_v2_go_forward_class_audit.md): a calculator is a software
            % entity "part of" its program's software entity, which carries
            % the version. The relation's ends are references, not pins; a
            % component takes its program's version, so two copies at one
            % program version merge and a third at another stays apart; the
            % relation, once its ends merged, is kept once.
            [pa, pva] = software88('prog_a', 'sess_1', 'NDI-matlab', 'fa67');
            [pb, pvb] = software88('prog_b', 'sess_1', 'NDI-matlab', 'fa67');
            [pc, pvc] = software88('prog_c', 'sess_1', 'NDI-matlab', '74f4');
            ca = componentBody('comp_a', 'sess_1', 'ndi.app.stimulus.decoder', 'fa67');
            cb = componentBody('comp_b', 'sess_1', 'ndi.app.stimulus.decoder', 'fa67');
            cc = componentBody('comp_c', 'sess_1', 'ndi.app.stimulus.decoder', '74f4');
            ra = partOfBody('rel_a', 'sess_1', 'comp_a', 'prog_a');
            rb = partOfBody('rel_b', 'sess_1', 'comp_b', 'prog_b');
            rc = partOfBody('rel_c', 'sess_1', 'comp_c', 'prog_c');
            la = leafBody('leaf_a', 'sess_1', 'comp_a');
            lb = leafBody('leaf_b', 'sess_1', 'comp_b');
            lc = leafBody('leaf_c', 'sess_1', 'comp_c');
            [kept, report] = ndi.migrate.internal.softwareDedup( ...
                {pa, pva, pb, pvb, pc, pvc, ca, cb, cc, ra, rb, rc, la, lb, lc});
            testCase.verifyEqual(report.software_seen, 6);
            testCase.verifyEqual(report.software_pinned, 0, ...
                'a "part of" end is a reference, not a pin');
            testCase.verifyEqual(report.part_of_relations_seen, 3);
            testCase.verifyEqual(report.software_merged_away, 2, 'prog_b and comp_b');
            testCase.verifyEqual(report.part_of_relations_dropped, 1, 'rel_b, once its ends merged');
            testCase.verifyEmpty(firstWithId(kept, 'comp_b'));
            testCase.verifyEmpty(firstWithId(kept, 'prog_b'));
            testCase.verifyEmpty(firstWithId(kept, 'rel_b'));
            testCase.verifyNotEmpty(firstWithId(kept, 'comp_c'), 'another program version stays apart');
            testCase.verifyNotEmpty(firstWithId(kept, 'prog_c'));
            testCase.verifyEqual(depValue(firstWithId(kept, 'leaf_b'), 'software_id'), 'comp_a');
            testCase.verifyEqual(depValue(firstWithId(kept, 'leaf_c'), 'software_id'), 'comp_c');
            testCase.verifyEqual(depValue(firstWithId(kept, 'rel_a'), 'child_id'), 'comp_a');
            testCase.verifyEqual(depValue(firstWithId(kept, 'rel_a'), 'parent_id'), 'prog_a');
            testCase.verifyEqual(depValue(firstWithId(kept, 'rel_c'), 'parent_id'), 'prog_c');
        end

        function testEightyEightSoftwareEntitiesMergeOnNameAndVersion(testCase)
            % did-schema #88: software is an `entity` of type software whose
            % version is a text assertion about it (DID-side jSoftware). Two
            % mints of one program merge; the merged-away entity's version
            % assertion goes with it; the calculation's edges move.
            [a, va] = software88('sw_a', 'sess_1', 'ndi.calc.vis.oridir', '1.2');
            [b, vb] = software88('sw_b', 'sess_1', 'ndi.calc.vis.oridir', '1.2');
            leaf = leafBody('leaf_1', 'sess_1', 'sw_b');
            leaf.depends_on(end+1) = struct('name', 'interpreter_id', 'value', 'sw_b');
            [kept, report] = ndi.migrate.internal.softwareDedup({a, va, b, vb, leaf});
            testCase.verifyEqual(report.software_seen, 2);
            testCase.verifyEqual(report.software_pinned, 0, ...
                'a version assertion or an interpreter edge is not a pin');
            testCase.verifyEqual(report.software_merged_away, 1);
            testCase.verifyEqual(report.version_assertions_dropped, 1);
            testCase.verifyEmpty(firstWithId(kept, 'sw_b'));
            testCase.verifyEmpty(firstWithId(kept, 'sw_b_version'));
            testCase.verifyNotEmpty(firstWithId(kept, 'sw_a_version'));
            l = firstWithId(kept, 'leaf_1');
            testCase.verifyEqual(depValue(l, 'software_id'), 'sw_a');
            testCase.verifyEqual(depValue(l, 'interpreter_id'), 'sw_a');
        end

        function testInADatasetOneProgramIsOneEntityAtTheDatasetLevel(testCase)
            % Decided by Jess Haley, 2026-10-21: "When a dataset is migrated,
            % shared entities (strains, software, people, organizations,
            % instruments, products) move to the dataset level as in native v2
            % imports [...] one entity per distinct thing in the dataset's
            % database, with session documents pointing at it and merged-away
            % ids remapped so every link still resolves". With a `dataset`
            % entity in the batch the two sessions' mints merge, the survivor
            % and its version are stored with the dataset, and session 2's
            % calculation points at the survivor.
            [a, va] = software88('sw_a', 'sess_1', 'ndi.calc.vis.oridir', '1.2');
            [b, vb] = software88('sw_b', 'sess_2', 'ndi.calc.vis.oridir', '1.2');
            leaf = leafBody('leaf_2', 'sess_2', 'sw_b');
            [kept, report] = ndi.migrate.internal.softwareDedup( ...
                {datasetEntity('ds_1'), a, va, b, vb, leaf});
            testCase.verifyEqual(report.scope, 'dataset');
            testCase.verifyEqual(report.dataset_id, 'ds_1');
            testCase.verifyEqual(report.software_merged_away, 1);
            testCase.verifyEqual(report.cross_session_collapsible, 1);
            testCase.verifyEmpty(firstWithId(kept, 'sw_b'));
            testCase.verifyEqual(depValue(firstWithId(kept, 'leaf_2'), 'software_id'), 'sw_a');
            % the session document that points at it stays in its session
            testCase.verifyEqual(ndi.v2.sessionIdOf(firstWithId(kept, 'leaf_2')), 'sess_2');
            if ndi.v2.sessionIsStated()
                % Decided by Jess Haley, 2026-12-10 [dataset-level documents
                % have no session membership]: where membership is stated
                % the one entity is not moved and no session is written for
                % it (TestSoftwareDedupFlat checks the stated case on bodies
                % with no session at all)
                testCase.verifyEqual(ndi.v2.sessionIdOf(firstWithId(kept, 'sw_a')), 'sess_1', ...
                    'not moved: nothing is written');
                testCase.verifyEqual(report.moved_to_dataset_level, 0);
                testCase.verifyEqual(report.dataset_level_not_moved, 2);
                testCase.verifyEqual(report.dataset_level_move, 'stated: not moved');
            else
                testCase.verifyEqual(ndi.v2.sessionIdOf(firstWithId(kept, 'sw_a')), 'ds_1');
                testCase.verifyEqual(ndi.v2.sessionIdOf(firstWithId(kept, 'sw_a_version')), 'ds_1');
                testCase.verifyEqual(report.moved_to_dataset_level, 2);
            end
        end

        function testObjectSoftwareStaysInEachSession(testCase)
            % Decided by Jess Haley, 2026-10-22, H1 (a): the software an NDI
            % object is rebuilt from (here an acquisition_system's
            % `software_id`, the edge ndi.vintage.objectClass follows) stays
            % in EACH session -- a linked session opened from its own folder
            % cannot see dataset documents. Descriptive software (the
            % calculation's) still goes to the dataset level.
            [o1, vo1] = software88('sw_o1', 'sess_1', 'ndi.daq.system.mfdaq', '');
            [o2, vo2] = software88('sw_o2', 'sess_2', 'ndi.daq.system.mfdaq', '');
            s1 = objectBody('acquisition_system', 'sys_1', 'sess_1', 'software_id', 'sw_o1');
            s2 = objectBody('acquisition_system', 'sys_2', 'sess_2', 'software_id', 'sw_o2');
            [a, va] = software88('sw_a', 'sess_1', 'ndi.calc.vis.oridir', '1.2');
            [b, vb] = software88('sw_b', 'sess_2', 'ndi.calc.vis.oridir', '1.2');
            leaf = leafBody('leaf_2', 'sess_2', 'sw_b');
            [kept, report] = ndi.migrate.internal.softwareDedup( ...
                {datasetEntity('ds_1'), o1, vo1, o2, vo2, s1, s2, a, va, b, vb, leaf});
            testCase.verifyEqual(report.scope, 'dataset');
            testCase.verifyEqual(report.object_software, 2);
            if ndi.v2.sessionIsStated()
                % [dataset-level documents have no session membership] (Jess
                % Haley, 2026-12-10) supersedes H1 (a) where membership is
                % stated: no software is an object-rebuild key, so the two
                % sessions' mints of the object software are one entity too,
                % in every session that uses it, and it is not moved
                testCase.verifyEqual(report.object_software_rule, 'merged (stated)');
                testCase.verifyEqual(report.software_merged_away, 2);
                testCase.verifyEmpty(firstWithId(kept, 'sw_o2'));
                testCase.verifyEqual(depValue(firstWithId(kept, 'sys_2'), 'software_id'), 'sw_o1');
                testCase.verifyEqual(ndi.v2.sessionIdOf(firstWithId(kept, 'sw_o1')), 'sess_1', ...
                    'not moved: nothing is written');
            else
                testCase.verifyEqual(report.object_software_rule, 'kept in each session');
                testCase.verifyEqual(report.software_merged_away, 1, 'the calculation software only');
                testCase.verifyEqual(ndi.v2.sessionIdOf(firstWithId(kept, 'sw_o1')), 'sess_1');
                testCase.verifyEqual(ndi.v2.sessionIdOf(firstWithId(kept, 'sw_o2')), 'sess_2');
                testCase.verifyEqual(ndi.v2.sessionIdOf(firstWithId(kept, 'sw_o2_version')), 'sess_2');
                testCase.verifyEqual(depValue(firstWithId(kept, 'sys_2'), 'software_id'), 'sw_o2');
            end
            if ndi.v2.sessionIsStated()
                % [dataset-level documents have no session membership]
                % (Jess Haley, 2026-12-10): not moved where membership is stated
                testCase.verifyEqual(ndi.v2.sessionIdOf(firstWithId(kept, 'sw_a')), 'sess_1');
            else
                testCase.verifyEqual(ndi.v2.sessionIdOf(firstWithId(kept, 'sw_a')), 'ds_1');
            end
            testCase.verifyEqual(depValue(firstWithId(kept, 'leaf_2'), 'software_id'), 'sw_a');
            % within ONE session, two mints of the object software still merge
            [o3, vo3] = software88('sw_o3', 'sess_1', 'ndi.daq.system.mfdaq', '');
            s3 = objectBody('acquisition_system', 'sys_3', 'sess_1', 'software_id', 'sw_o3');
            [kept2, r2] = ndi.migrate.internal.softwareDedup( ...
                {datasetEntity('ds_1'), o1, vo1, o3, vo3, s1, s3});
            testCase.verifyEqual(r2.software_merged_away, 1);
            testCase.verifyEqual(depValue(firstWithId(kept2, 'sys_3'), 'software_id'), 'sw_o1');
            testCase.verifyEqual(ndi.v2.sessionIdOf(firstWithId(kept2, 'sw_o1')), 'sess_1');
        end

        function testALoneSessionKeepsItsSoftware(testCase)
            % "a lone session with no dataset keeps them in the session"
            [a, va] = software88('sw_a', 'sess_1', 'ndi', '1.2');
            [kept, report] = ndi.migrate.internal.softwareDedup({a, va});
            testCase.verifyEqual(report.scope, 'session');
            testCase.verifyEqual(report.moved_to_dataset_level, 0);
            testCase.verifyEqual(ndi.v2.sessionIdOf(firstWithId(kept, 'sw_a')), 'sess_1');
        end

        function testEightyEightDifferentVersionsDoNotMerge(testCase)
            % version is HALF the key. Two releases of one program are two
            % pieces of software.
            [a, va] = software88('sw_a', 'sess_1', 'ndi', '1.2');
            [b, vb] = software88('sw_b', 'sess_1', 'ndi', '1.3');
            [kept, report] = ndi.migrate.internal.softwareDedup({a, va, b, vb});
            testCase.verifyFalse(report.changed);
            testCase.verifyEqual(report.software_merged_away, 0);
            testCase.verifyEqual(numel(softwareOf(kept)), 2);
            testCase.verifyEqual(numel(kept), 4);
        end

        function testEightyEightIdentifiersAreUnionedAsStrings(testCase)
            [a, va] = software88('sw_a', 'sess_1', 'ndi', '1.2');
            [b, vb] = software88('sw_b', 'sess_1', 'ndi', '1.2');
            a.(gidField()) = {'https://github.com/VH-Lab/NDI-matlab'};
            b.(gidField()) = {'swh:1:dir:0'};
            [kept, ~] = ndi.migrate.internal.softwareDedup({a, va, b, vb});
            s = firstWithId(kept, 'sw_a');
            testCase.verifyEqual(s.(gidField()), ...
                {'https://github.com/VH-Lab/NDI-matlab', 'swh:1:dir:0'});
            testCase.verifyEqual(s.local_identifier, 'ndi@1.2');
        end
    end
end

% ===================== fixtures ==========================================
% Flat v2 documents (did-schema [no nested v2 governs stored documents], Jess
% Haley, 2026-12-15; did-schema#569): fields at the top level under the names
% the loaded schema gives them; the session is a `session_id` edge.

function docs = softwareDocs(id, sessionId, name, version, url)
%SOFTWAREDOCS What private/jSoftware.m emits, flat: the software entity (its
%   handle NAME, or NAME@VERSION; URL a string identifier), then, when
%   VERSION is given, its version assertion.
localId = name;
if ~isempty(version)
    localId = [name '@' version];
end
f = struct('name', name, 'local_identifier', localId);
if ~isempty(url)
    f.global_identifier = {url};
end
docs = {flatEntity(id, sessionId, struct('node', 'IAO:0000010', 'name', 'software'), f)};
if ~isempty(version)
    docs{end+1} = versionAssertion(id, sessionId, version);
end
end

function [s, v] = software88(id, sessionId, name, version)
%SOFTWARE88 What DID-side jSoftware emits on did-schema #88, flat: an `entity`
%   of type software (name, NAME@VERSION handle) and a text assertion about it
%   carrying the version (IAO:0000129 'version number').
s = flatEntity(id, sessionId, struct('node', 'IAO:0000010', 'name', 'software'), ...
    struct('name', name, 'local_identifier', [name '@' version]));
v = versionAssertion(id, sessionId, version);
end

function v = versionAssertion(id, sessionId, version)
%VERSIONASSERTION The text assertion of a software entity's version, flat.
v = struct();
v.document_class = struct('class_name', 'assertion', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'statement', ndi.v2.rootClassName(), ...
        'text', 'value', 'data'}, 'class_version', '1.0.0'), 'schema_version', 'did_v2');
v.depends_on = [struct('name', 'entity_id', 'value', id), sessionEdge(sessionId)];
v.id = [id '_version'];
v.(stampField()) = '2024-01-01T00:00:00.000Z';
v.variable = struct('node', 'IAO:0000129', 'name', 'version number');
v.(ndi.v2.valueCellName('text')) = struct('text', version);
end

function s = componentBody(id, sessionId, name, version)
%COMPONENTBODY A software component as DID-side jSoftwareComponent and NDI's
%   appSoftware write it ([software components are named as their repo calls
%   them], Jess Haley, 2026-12-11): an `entity` of type software, its handle
%   NAME@VERSION, with no version assertion (the version is the program's).
s = flatEntity(id, sessionId, struct('node', 'IAO:0000010', 'name', 'software'), ...
    struct('name', name, 'local_identifier', [name '@' version]));
end

function r = partOfBody(id, sessionId, childId, parentId)
%PARTOFBODY A component "part of" (BFO:0000050) its program.
r = struct();
r.document_class = struct('class_name', 'directed_relation', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', ndi.v2.rootClassName(), 'class_version', '1.0.0'), ...
    'schema_version', 'did_v2');
r.depends_on = [struct('name', {'child_id', 'parent_id'}, 'value', {childId, parentId}), ...
    sessionEdge(sessionId)];
r.id = id;
r.(stampField()) = '2024-01-01T00:00:00.000Z';
r.relation = struct('node', 'BFO:0000050', 'name', 'part of');
r.order = -1;
end

function d = datasetEntity(id)
%DATASETENTITY A did-schema #88 `entity` of type dataset, flat; its id is the
%   dataset's session id, as the native v2 import writes it
%   (ndi.v2.sessionIdOf reads a dataset entity's own id as its session).
d = flatEntity(id, '', struct('node', 'NCIT:C47824', 'name', 'dataset'), ...
    struct('name', 'ds'));
end

function s = objectBody(className, id, sessionId, edgeName, softwareId)
%OBJECTBODY A document an NDI object is rebuilt from, pointing at its software
%   by the edge ndi.vintage.map names (`object_edge`).
s = flatDoc(className, {ndi.v2.rootClassName()}, id, ...
    [struct('name', edgeName, 'value', softwareId), sessionEdge(sessionId)]);
end

function s = leafBody(id, sessionId, softwareId)
%LEAFBODY A calculator leaf carrying the `software_id` edge jCalculation writes.
s = flatDoc('tuning_curve_calculation', {'subject_calculation'}, id, ...
    [sessionEdge(sessionId), struct('name', 'software_id', 'value', softwareId)]);
end

function s = acquisitionSystemBody(id, sessionId, readerId)
%ACQUISITIONSYSTEMBODY The `reader_id` edge migrators_j/daqsystem.m writes.
%   Its target is the software entity migrators_j/daqreader.m produced WITH
%   THE v1 ID PRESERVED -- the case the pinning rule exists for.
s = flatDoc('acquisition_system', {'entity'}, id, ...
    [struct('name', 'reader_id', 'value', readerId), sessionEdge(sessionId)]);
end

function s = flatEntity(id, sessionId, type, fields)
%FLATENTITY A flat `entity` of TYPE (a term) with FIELDS (entity fields by
%   their #88 names; written under their flat names, ndi.v2.flatFieldName).
s = flatDoc('entity', {ndi.v2.rootClassName()}, id, sessionEdge(sessionId));
s.(ndi.v2.flatFieldName('entity', 'type')) = type;
names = fieldnames(fields);
for k = 1:numel(names)
    s.(ndi.v2.flatFieldName('entity', names{k})) = fields.(names{k});
end
end

function s = flatDoc(className, supers, id, deps)
%FLATDOC The envelope and the root's fields of a flat document.
s = struct();
s.document_class = struct('class_name', className, 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', supers, 'class_version', '1.0.0'), ...
    'schema_version', 'did_v2');
s.depends_on = deps;
s.id = id;
s.(stampField()) = '2024-01-01T00:00:00.000Z';
end

function e = sessionEdge(sessionId)
%SESSIONEDGE The `session_id` edge to SESSIONID (none when it is empty).
e = struct('name', {}, 'value', {});
if ~isempty(sessionId)
    e = struct('name', 'session_id', 'value', sessionId);
end
end

function n = stampField()
% the creation timestamp under the name the root declares
n = ndi.v2.flatFieldName('base', 'creation_timestamp');
end

function n = gidField()
% the entity's identifiers under the name the loaded schema gives them
n = ndi.v2.flatFieldName('entity', 'global_identifier');
end

% ===================== accessors =========================================

function out = softwareOf(bodies)
%SOFTWAREOF The software entities among BODIES (type node IAO:0000010).
out = {};
typeField = ndi.v2.flatFieldName('entity', 'type');
for k = 1:numel(bodies)
    b = bodies{k};
    if strcmp(b.document_class.class_name, 'entity') && isfield(b, typeField) ...
            && strcmp(b.(typeField).name, 'software')
        out{end+1} = b; %#ok<AGROW>
    end
end
end

function id = idOfSoftware(bodies)
sw = softwareOf(bodies);
assert(~isempty(sw), 'no software entity survived');
id = ndi.document.idOf(sw{1});
end

function b = firstWithId(bodies, id)
b = [];
for k = 1:numel(bodies)
    if strcmp(ndi.document.idOf(bodies{k}), id)
        b = bodies{k}; return;
    end
end
end

function v = depValue(s, name)
%DEPVALUE Read an edge accepting BOTH live spellings (`value` on a raw v1
%   body, `document_id` on one did2.build wrote).
v = '';
if ~isstruct(s) || ~isfield(s, 'depends_on') || ~isstruct(s.depends_on)
    return;
end
for k = 1:numel(s.depends_on)
    d = s.depends_on(k);
    if ~isfield(d, 'name') || ~strcmp(d.name, name)
        continue;
    end
    for key = {'document_id', 'value', 'id'}
        f = key{1};
        if isfield(d, f) && ~isempty(d.(f))
            v = char(d.(f)); return;
        end
    end
end
end
