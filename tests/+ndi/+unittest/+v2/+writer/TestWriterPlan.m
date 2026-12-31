classdef TestWriterPlan < matlab.unittest.TestCase
%TESTWRITERPLAN The v2 batch writer's plan, on the class files and an in-memory store.
%
%   Each test builds templates from the loaded did-schema class files
%   (ndi.v2.writer.kindSpec, DID_SCHEMA_PATH) and plans rows against
%   ndi.unittest.v2.writer.fakeContext, applying a plan's writes with
%   fakeApply as a commit would. The cases are the worked examples of
%   did-schema docs/plans/did_v2_writer_spec.md section 13 (three mice; body
%   weight with a derived canonical number and conditions; mice in a
%   cohort), with their refusals, re-runs and changed versions, and the
%   decided writer rules: [v2 writer design], [documents are versioned],
%   [alternatives are ranked relations] (2026-12-18), [every entity row has
%   a local identifier], [a statement key includes its conditions and value
%   links], [a retraction lists its dependents] (2026-12-20), [a row
%   attaches a file with an @file column], [dataset-level entities are keyed
%   by dataset], [order is never part of a relation key] (2026-12-21), all
%   Jess Haley. Placement (writer spec Q1/Q5) follows [time places
%   statements, participation places entities] (Jess Haley, 2026-12-22): a
%   session-keyed entity row writes `participates in` to its session, or to
%   the epoch its `epoch` column names; a group is placed through its
%   members; a new session-keyed entity nothing places is refused.
%   [Retracting an entity retracts the relations that place it] (Jess
%   Haley, 2026-12-26): its participation and its membership go with it,
%   listed first; a relation others hold to it still refuses. [Recording
%   epochs are keyed by session] and [a calculation key includes its inputs
%   and parameters] (Jess Haley, 2026-12-27): an epoch is keyed by its
%   session + local_identifier and its session column writes its isPartOf
%   that session; a calculation's key adds its inputs and its method's
%   parameters. [Calculation inputs are ordered] (Jess Haley, 2026-12-27):
%   the inputs are keyed in the order given, so {a, b} and {b, a} are two
%   calculations, whether the schema declares `input_id` ordered or not
%   (the test runs on a copy of the loaded schema with each declaration).
%
%   [A relation carries its own time] (Jess Haley, 2026-12-27): a relation
%   row may carry an inline time (the columns a statement's inline time
%   uses), and the time is part of its key, so the same member in a group
%   in two epochs (each a time framed by its epoch: [the epoch of a
%   relation is its time's frame]) is two relations; a re-run of the same
%   time is unchanged. A time_reference row writes a shared moment, keyed
%   by its frame, origin, origin_relation and reading.
%
%   Staged terms (spec section 10): a term the registry does not hold
%   passes only when the call stages it, is written as {node: "", name:
%   <label>}, and is reported with the fields and rows that use it and the
%   registered terms like it; one label holds one definition. The decisions
%   of 2026-12-21 (Jess Haley): [a listed staged term passes], [any field
%   can take a suggested term] (confirm no registered match, then an
%   existing ontology term), [staging an exact match is refused], [a staged
%   variable stages its binding], [bindings can be staged], [adding a value
%   to a fixed list is a widening], [every staged variable stages its
%   binding], [a refusal hints at its kind].
%
%   Units convert through did2.convert.toCanonical ([units convert through
%   the registry], Jess Haley, 2026-12-21): the registry's canonical_unit
%   and factor, into the canonical column the unit converts to; a unit of
%   another quantity is refused (those cases are filtered when DID-matlab's
%   toCanonical is not on the path).
%
%   Filtered when did2.build or a v2 schema with `entity` is missing.

    properties
        Store
        Ctx
    end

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

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
        end
    end

    methods (Test)
        function testAnEntityTemplateHasItsColumns(testCase)
            spec = ndi.v2.writer.kindSpec('entity', 'organism');
            cols = {spec.main.path};
            testCase.verifyEqual(cols(1:3), {'@row', '@reason', 'local_identifier'}, ...
                'control columns, then the key');
            for derived = {'id', 'version', 'version_reason', 'version_by', 'retracted', ...
                    'document_creation_timestamp', 'entity_type.node', 'entity_type.name'}
                testCase.verifyFalse(any(strcmp(cols, derived{1})), [derived{1} ' is derived, not a column']);
            end
            testCase.verifyFalse(any(strcmp(cols, 'session')), 'an organism is keyed by dataset');
            testCase.verifyTrue(any(strcmp({spec.lists.name}, 'global_identifiers')), 'a list is a second sheet');
            g = ndi.v2.writer.kindSpec('entity', 'Group');
            testCase.verifyTrue(any(strcmp({g.main.path}, 'session')), 'a group is keyed by its owning session');
            testCase.verifyFalse(any(strcmp({g.main.path}, 'epoch')), 'a group is placed by its members');
            m = ndi.v2.writer.kindSpec('entity', 'material entity');
            testCase.verifyEqual({m.main(3:5).path}, {'local_identifier', 'session', 'epoch'}, ...
                'a session-keyed entity: its key, its session, and the epoch it may take part in');
            testCase.verifyFalse(m.main(5).required, 'the epoch is optional');
            [T, info] = ndi.entity.template('organism');
            testCase.verifyEqual(T.Properties.VariableNames, cols);
            testCase.verifyEqual(T.Properties.UserData.ndi_writer_spec.fixed(1).value.node, 'COB:0000022');
            testCase.verifyNotEmpty(info.sheets);
        end

        function testAStatementTemplateDerivesTheCanonicalNumber(testCase)
            spec = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', 'Body Weight');
            cols = {spec.main.path};
            testCase.verifyEqual(cols(1:5), {'@row', '@reason', '@file', '@location', '@format'}, ...
                'the control columns ([a file row can leave the file in place]: @location)');
            % then the attached file's body's descriptive fields, then the
            % key columns
            k = find(strcmp(cols, 'entity_id'), 1);
            testCase.verifyTrue(all(strcmp({spec.main(6:k-1).role}, 'control')), ...
                'only the body''s control columns come between @format and the key');
            testCase.verifyEqual(cols(k:k+2), {'entity_id', 'entity', 'entity_session'}, 'the key columns first');
            g = find(strcmp(cols, 'mass.grams'));
            s = find(strcmp(cols, 'mass.source_numeric'));
            testCase.verifyGreaterThan(g, s, 'the canonical column comes after the source columns');
            testCase.verifyNotEmpty(spec.main(g).derived_from);
            testCase.verifyFalse(spec.main(g).required);
            testCase.verifyFalse(any(strcmp(cols, 'variable.node')), 'Variable fixes the variable');
            testCase.verifyTrue(any(strcmp(cols, 'method_local')), ...
                'the bare method edge does not take the method block''s name');
            testCase.verifyTrue(any(strcmp({spec.lists.name}, 'conditions')));
            testCase.verifyTrue(any(strcmp({spec.lists.name}, 'frame_id')), 'a repeatable edge has a sheet');
        end

        function testThreeMiceThenARerunThenAChangedNote(testCase)
            spec = ndi.v2.writer.kindSpec('entity', 'organism');
            main = sheet('main', {'@row', 'local_identifier', 'name', 'notes'}, ...
                {'m1', 'mouse_0001', 'Mouse 1', ''; 'm2', 'mouse_0002', 'Mouse 2', 'ear tag lost on day 3'; ...
                 'm3', 'mouse_0003', 'Mouse 3', ''});
            gid = sheet('global_identifiers', {'@row', '@index', 'value'}, {'m1', 1, 'RRID:IMSR_JAX:000664'});
            [r, w] = testCase.plan(part('entities', spec, [main gid]));
            testCase.verifyEqual(r.rows(1).rows, 3, 'denominator first');
            testCase.verifyEqual(r.outcomes.create, 3);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(w.adds{1}.global_identifiers, {'RRID:IMSR_JAX:000664'});
            testCase.verifyEqual(w.adds{1}.entity_type.node, 'COB:0000022');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w] = testCase.plan(part('entities', spec, [main gid]));
            testCase.verifyEqual(r.outcomes.unchanged, 3, 'a re-run never duplicates');
            testCase.verifyEmpty(w.adds);
            main.cells{2, 4} = 'ear tag replaced';
            r = testCase.plan(part('entities', spec, [main gid]));
            testCase.verifyEqual(r.refusals(1).code, 'no reason', 'a new version needs a reason');
            [r, w] = testCase.plan(part('entities', spec, [main gid]), 'Reason', 'corrected note');
            testCase.verifyEqual([r.outcomes.unchanged r.outcomes.new_version], [2 1]);
            testCase.verifyEqual(r.per_row(2).changed(1).path, 'notes');
            testCase.verifyEqual(w.updates(1).BasedOn, 1, 'based on the version it compared with');
        end

        function testBodyWeightIsKeyedByEntityVariableTimeAndConditions(testCase)
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
                struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
            sess = sheet('main', {'local_identifier', 'name'}, {'session_2026_12_01', 'Dec 1'});
            mice = sheet('main', {'local_identifier'}, {'mouse_0001'; 'mouse_0002'});
            bw = sheet('main', {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
                {'w1', 'mouse_0001', 24.1, 'gram', 'session_2026_12_01'; ...
                 'w2', 'mouse_0002', 22700, 'milligram', 'session_2026_12_01'});
            cond = sheet('conditions', {'@row', '@index', 'variable.name', 'logical'}, ...
                {'w1', 1, 'fasting', true; 'w2', 1, 'fasting', 'yes'});
            parts = [part('sessions', ses, sess), part('mice', org, mice), part('statements', obs, [bw cond])];
            [r, w] = testCase.plan(parts);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 5, 'a row may point at an entity the same call creates');
            b = w.adds{5};
            testCase.verifyEqual(b.mass.grams, 22.7, 'AbsTol', 1e-12, 'canonical grams from 22700 milligram');
            testCase.verifyEqual(b.mass.source_numeric, 22700);
            testCase.verifyEqual(b.conditions.variable.node, 'ZECO:0000114', 'the other half from the registry');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(parts);
            testCase.verifyEqual(r.outcomes.unchanged, 5);
            % the same entity, variable and time with other conditions is another statement
            cond.cells{2, 4} = false;
            r = testCase.plan([part('sessions', ses, sess), part('mice', org, mice), part('statements', obs, [bw cond])]);
            testCase.verifyEqual([r.outcomes.unchanged r.outcomes.create], [4 1]);
            % the same key twice in one call is refused, both rows named
            bw.cells(2, :) = bw.cells(1, :);
            bw.cells{2, 1} = 'w2';
            cond.cells{2, 4} = true;
            r = testCase.plan(part('statements', obs, [bw cond]));
            testCase.verifyEqual(r.outcomes.refused, 2);
            testCase.verifyEqual(unique({r.refusals.code}), {'duplicate'});
        end

        function testAStatementKeyIncludesItsValueLink(testCase)
            % [a statement key includes its conditions and value links]
            % (Jess Haley, 2026-12-20): two rows the same but for the value
            % document they link (`value_id`, an identifying edge
            % ndi.v2.writer.kindSpec gives every statement) are two
            % statements; the same link twice is one key
            testCase.seedMiceAndSession();
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
                struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
            testCase.assertTrue(any(strcmp(obs.identifyingEdges, 'value_id')), ...
                'value_id is not an identifying edge of a statement');
            testCase.assertTrue(any(strcmp({obs.main.path}, 'value_id')), 'no value_id column');
            v1 = testCase.seedValue('0123456789abcdef_0000000000000001');
            v2 = testCase.seedValue('0123456789abcdef_0000000000000002');
            cols = {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame', 'value_id'};
            bw = sheet('main', cols, ...
                {'w1', 'mouse_0001', 24.1, 'gram', 'session_2026_12_01', v1; ...
                 'w2', 'mouse_0001', 24.1, 'gram', 'session_2026_12_01', v2});
            [r, w] = testCase.plan(part('statements', obs, bw));
            testCase.verifyEqual(r.rows(1).rows, 2, 'denominator first');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 2, 'a different value link is another statement');
            testCase.assertNumElements(r.per_row, 2);
            testCase.verifyNotEqual(r.per_row(1).id, r.per_row(2).id);
            testCase.verifyEqual(edgeOf(w.adds{1}, 'value_id'), v1);
            testCase.verifyEqual(edgeOf(w.adds{2}, 'value_id'), v2);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % a re-run finds each by its own key
            r = testCase.plan(part('statements', obs, bw));
            testCase.verifyEqual(r.outcomes.unchanged, 2);
            % the same link twice: one key, both rows refused
            bw.cells{2, 6} = v1;
            r = testCase.plan(part('statements', obs, bw));
            testCase.verifyEqual(r.outcomes.refused, 2);
            testCase.verifyEqual(unique({r.refusals.code}), {'duplicate'});
        end

        function testALocalIdentifierTwoEntitiesHoldIsRefusedAsAmbiguous(testCase)
            % [v2 writer design] (Jess Haley, 2026-12-18): "an ambiguous or
            % unresolved value is refused with its row number" (plan.m
            % resolveLocal): two stored organisms with one local_identifier
            % in the dataset's scope make a bare edge column ambiguous
            testCase.seedMiceAndSession();
            first = testCase.idOfLocal('mouse_0001');
            testCase.assertNotEmpty(first);
            twin = testCase.Store(first);
            twin.id = '0123456789abcdef_00000000000000aa';
            testCase.Store(twin.id) = twin;
            alt = ndi.v2.writer.kindSpec('relation', 'alternative for');
            rows = sheet('main', {'@row', 'child', 'parent', 'order'}, {'a1', 'mouse_0001', 'mouse_0002', 1});
            r = testCase.plan(part('relations', alt, rows));
            testCase.verifyEqual(r.rows(1).rows, 1, 'denominator first');
            testCase.verifyEqual(r.outcomes.refused, 1);
            testCase.verifyEqual(r.outcomes.create, 0);
            testCase.assertNumElements(r.refusals, 1);
            testCase.verifyEqual(r.refusals(1).code, 'ambiguous');
            testCase.verifyEqual(r.refusals(1).column, 'child');
            testCase.verifyEqual(r.refusals(1).value, 'mouse_0001');
            testCase.verifyEqual(r.refusals(1).row, 1, 'the refusal names its row');
            testCase.verifyTrue(contains(r.refusals(1).sentence, '2 entities have local_identifier "mouse_0001"'), ...
                r.refusals(1).sentence);
            % naming one of them by id is not ambiguous
            rows = sheet('main', {'@row', 'child_id', 'parent', 'order'}, {'a1', first, 'mouse_0002', 1});
            r = testCase.plan(part('relations', alt, rows));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 1);
        end

        function testMiceInACohort(testCase)
            testCase.seedMiceAndSession();
            rel = ndi.v2.writer.kindSpec('relation', 'member of');
            rows = sheet('main', {'@row', 'child', 'parent', 'parent_session', 'order'}, ...
                {'r1', 'mouse_0001', 'cohort_A', 'session_2026_12_01', 0; ...
                 'r2', 'mouse_0002', 'cohort_A', 'session_2026_12_01', 1});
            r = testCase.plan(part('relations', rel, rows));
            testCase.verifyEqual(r.outcomes.refused, 2);
            testCase.verifyEqual(r.refusals(1).code, 'unresolved');
            testCase.verifyEqual(r.refusals(1).column, 'parent');
            grp = ndi.v2.writer.kindSpec('entity', 'Group');
            g = sheet('main', {'local_identifier', 'session', 'name'}, {'cohort_A', 'session_2026_12_01', 'Cohort A'});
            r = testCase.plan([part('groups', grp, g), part('relations', rel, rows)]);
            testCase.verifyEqual(r.refusals(1).code, 'not placed', ...
                'interim Q1: a new session-keyed entity is placed by the same call');
            place = ndi.v2.writer.kindSpec('relation', 'part of');
            p = sheet('main', {'child', 'child_session', 'parent'}, ...
                {'cohort_A', 'session_2026_12_01', 'session_2026_12_01'});
            [r, w] = testCase.plan([part('groups', grp, g), part('relations', rel, rows), part('placing', place, p)]);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 4);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan([part('groups', grp, g), part('relations', rel, rows), part('placing', place, p)]);
            testCase.verifyEqual(r.outcomes.unchanged, 4, 'the group is found in its session again');
            % [order is never part of a relation key]: another position in
            % `member of` is a new version of the same relation, not a second one
            rows.cells{1, 5} = 7;
            r = testCase.plan(part('relations', rel, rows), 'Reason', 'moved');
            testCase.verifyEqual([r.outcomes.create r.outcomes.new_version r.outcomes.unchanged], [0 1 1]);
            testCase.verifyEqual(r.per_row(1).changed(1).path, 'order');
        end

        function testARelationsInlineTimeIsPartOfItsKey(testCase)
            % [a relation carries its own time], [the epoch of a relation is
            % its time's frame] (Jess Haley, 2026-12-27): plate_1 in
            % cohort_A in epochs ep_1 and ep_2, each a time framed by its
            % epoch, are two `member of` relations, not one; the same rows
            % again are unchanged
            testCase.seedSessionsAndEpoch();
            testCase.seedPlateInCohort();
            epo = ndi.v2.writer.kindSpec('entity', 'recording epoch');
            [r, w] = testCase.plan(part('epochs', epo, sheet('main', {'local_identifier', 'session'}, {'ep_2', 'day_1'})));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            mem = ndi.v2.writer.kindSpec('relation', 'member of');
            cols = {mem.main.path};
            for c = {'frame', 'frame_session', 'frame_id', 'origin_id', 'clock_owner_id', ...
                    'time_reference.origin_relation.name', 'time_reference.value.start.seconds'}
                testCase.assertTrue(any(strcmp(cols, c{1})), sprintf('a relation template has %s', c{1}));
            end
            rows = sheet('main', {'@row', 'child', 'child_session', 'parent', 'parent_session', ...
                'frame', 'frame_session', 'time_reference.origin_relation.name'}, ...
                {'m1', 'plate_1', 'day_1', 'cohort_A', 'day_1', 'ep_1', 'day_1', 'happens during'; ...
                 'm2', 'plate_1', 'day_1', 'cohort_A', 'day_1', 'ep_2', 'day_1', 'happens during'});
            [r, w] = testCase.plan(part('members', mem, rows));
            testCase.verifyEmpty(r.refusals, 'two times are two keys, not a duplicate');
            testCase.verifyEqual(r.outcomes.create, 2, ...
                'two relations, and neither is the stored untimed membership');
            testCase.assertNumElements(w.adds, 2);
            testCase.verifyNotEqual(r.per_row(1).id, r.per_row(2).id);
            testCase.verifyEqual(edgeOf(w.adds{1}, 'frame_id'), testCase.idOfLocal('ep_1'), ...
                'the first is framed by ep_1');
            testCase.verifyEqual(edgeOf(w.adds{2}, 'frame_id'), testCase.idOfLocal('ep_2'));
            testCase.verifyEqual(w.adds{1}.time_reference.origin_relation.node, 'RO:0002092');
            testCase.verifyEqual(ndi.v2.relationEpoch(w.adds{2}), testCase.idOfLocal('ep_2'), ...
                'the reader finds the epoch as its time''s frame');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w] = testCase.plan(part('members', mem, rows));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.unchanged, 2, 'the same times re-run are unchanged');
            testCase.verifyEmpty(w.adds);
            testCase.verifyEmpty(w.updates);
            % the same epoch twice in one call is one key: refused, both rows named
            rows.cells{2, 6} = 'ep_1';
            r = testCase.plan(part('members', mem, rows));
            testCase.verifyEqual(r.outcomes.refused, 2);
            testCase.verifyEqual(unique({r.refusals.code}), {'duplicate'});
        end

        function testARelationsInlineReadingIsPartOfItsKey(testCase)
            % two readings in one frame are two relations; a changed order
            % at one reading is a new version of that one ([order is never
            % part of a relation key])
            testCase.seedMiceAndSession();
            alt = ndi.v2.writer.kindSpec('relation', 'alternative for');
            rows = sheet('main', {'@row', 'child', 'parent', 'order', 'frame', ...
                'time_reference.origin_relation.name', 'time_reference.value.start.seconds'}, ...
                {'a1', 'mouse_0001', 'mouse_0002', 1, 'session_2026_12_01', 'happens during', 0; ...
                 'a2', 'mouse_0001', 'mouse_0002', 1, 'session_2026_12_01', 'happens during', 10});
            [r, w] = testCase.plan(part('alternatives', alt, rows));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 2, 'two readings, two relations');
            testCase.assertNumElements(w.adds, 2);
            testCase.verifyEqual(w.adds{2}.time_reference.value.start.seconds, 10);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            ids = {r.per_row.id};
            r = testCase.plan(part('alternatives', alt, rows));
            testCase.verifyEqual(r.outcomes.unchanged, 2);
            testCase.verifyEqual({r.per_row.id}, ids, 'found again by their times');
            rows.cells{2, 4} = 2;
            r = testCase.plan(part('alternatives', alt, rows), 'Reason', 're-ranked at 10 s');
            testCase.verifyEqual([r.outcomes.unchanged r.outcomes.new_version r.outcomes.create], [1 1 0]);
            testCase.verifyEqual(r.per_row(2).id, ids{2}, 'the same relation, a new version');
            % the same pair with no time is a third relation, keyed as before
            r = testCase.plan(part('alternatives', alt, sheet('main', {'child', 'parent', 'order'}, ...
                {'mouse_0001', 'mouse_0002', 1})));
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyFalse(any(strcmp(r.per_row(1).id, ids)));
        end

        function testATimeReferenceRowWritesASharedMoment(testCase)
            % [a relation carries its own time]: "the writer gets a
            % time_reference row for shared moments", keyed by frame,
            % origin, origin_relation and reading
            testCase.seedSessionsAndEpoch();
            tr = ndi.v2.writer.kindSpec('time_reference');
            testCase.verifyEqual(tr.className, 'time_reference');
            cols = {tr.main.path};
            for c = {'frame', 'frame_session', 'frame_id', 'origin_id', 'clock_owner_id', ...
                    'origin_relation.name', 'value.start.seconds', 'value.end.seconds'}
                testCase.assertTrue(any(strcmp(cols, c{1})), sprintf('a time template has %s', c{1}));
            end
            rows = sheet('main', {'@row', 'frame', 'origin_relation.name', 'value.start.seconds', 'value.end.seconds'}, ...
                {'t1', 'day_1', 'happens during', 0, 30; ...
                 't2', 'day_1', 'happens during', 30, 60});
            [r, w] = testCase.plan(part('times', tr, rows));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 2, 'two readings, two times');
            testCase.assertNumElements(w.adds, 2);
            testCase.verifyEqual(w.adds{1}.document_class.class_name, 'time_reference');
            testCase.verifyEqual(edgeOf(w.adds{1}, 'frame_id'), testCase.idOfSession('day_1'));
            testCase.verifyEqual(w.adds{2}.value.start.seconds, 30);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            ids = {r.per_row.id};
            [r, w] = testCase.plan(part('times', tr, rows));
            testCase.verifyEqual(r.outcomes.unchanged, 2, 'found again by frame and reading');
            testCase.verifyEqual({r.per_row.id}, ids);
            testCase.verifyEmpty(w.adds);
            % another frame is another time, at the same reading
            other = sheet('main', {'frame', 'frame_session', 'origin_relation.name', 'value.start.seconds', 'value.end.seconds'}, ...
                {'ep_1', 'day_1', 'happens during', 0, 30});
            r = testCase.plan(part('times', tr, other));
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyFalse(any(strcmp(r.per_row(1).id, ids)));
            % a time with no frame is refused: a re-run could not find it
            r = testCase.plan(part('times', tr, sheet('main', {'origin_relation.name', 'value.start.seconds'}, ...
                {'happens during', 5})));
            testCase.verifyEqual(r.outcomes.refused, 1);
            testCase.verifyEqual(r.refusals(1).code, 'not framed');
            % the same time twice in one call is refused, both rows named
            rows.cells(2, 2:end) = rows.cells(1, 2:end);
            r = testCase.plan(part('times', tr, rows));
            testCase.verifyEqual(r.outcomes.refused, 2);
            testCase.verifyEqual(unique({r.refusals.code}), {'duplicate'});
        end

        function testARelationNamesATimeOfTheSameCall(testCase)
            % a shared moment and the relation that holds from it, in one
            % call: the time row is planned first, whatever the part order,
            % so the relation row's time_reference_id finds it; the shared
            % time is the relation's key
            testCase.seedMiceAndSession();
            tr = ndi.v2.writer.kindSpec('time_reference');
            times = sheet('main', {'frame', 'origin_relation.name', 'value.start.seconds'}, ...
                {'session_2026_12_01', 'happens during', 120});
            r = testCase.plan(part('times', tr, times));
            testCase.assertEmpty(r.refusals);
            tid = r.per_row(1).id;
            alt = ndi.v2.writer.kindSpec('relation', 'alternative for');
            rel = sheet('main', {'child', 'parent', 'time_reference_id'}, {'mouse_0001', 'mouse_0002', tid});
            [r, w] = testCase.plan([part('alternatives', alt, rel), part('times', tr, times)]);
            testCase.verifyEmpty(r.refusals, 'the relation finds the time the call writes');
            testCase.verifyEqual(r.outcomes.create, 2);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan([part('alternatives', alt, rel), part('times', tr, times)]);
            testCase.verifyEqual(r.outcomes.unchanged, 2);
        end

        function testAReRankedAlternativeIsANewVersion(testCase)
            testCase.seedMiceAndSession();
            alt = ndi.v2.writer.kindSpec('relation', 'alternative for');
            rows = sheet('main', {'child', 'parent', 'order'}, {'mouse_0001', 'mouse_0002', 1});
            [r, w] = testCase.plan(part('relations', alt, rows));
            testCase.verifyEqual(r.outcomes.create, 1);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            rows.cells{1, 3} = 2;
            r = testCase.plan(part('relations', alt, rows), 'Reason', 're-ranked');
            testCase.verifyEqual(r.outcomes.new_version, 1, ...
                '"alternative for": order is a rank, content, not key');
        end

        function testADatasetLevelEntityIsKeyedByDataset(testCase)
            % [dataset-level entities are keyed by dataset] (Jess Haley,
            % 2026-12-21): a person has no owning session; its key is
            % dataset + local_identifier, as an organism's is
            spec = ndi.v2.writer.kindSpec('entity', 'Person');
            testCase.verifyTrue(spec.datasetKeyed);
            testCase.verifyFalse(any(strcmp({spec.main.path}, 'session')), 'no session column');
            spec.fixed(1).value = struct('node', 'NCIT:C25190', 'name', 'Person');
            people = sheet('main', {'local_identifier', 'name'}, {'jhaley', 'Jess Haley'});
            [r, w] = testCase.plan(part('people', spec, people));
            testCase.verifyEmpty(r.refusals, 'no session is needed and no placing document');
            testCase.verifyEqual(r.outcomes.create, 1);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(part('people', spec, people));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'found again by dataset + local_identifier');
            % an edge reaches it by local_identifier with no _session column
            testCase.seedMiceAndSession();
            rel = ndi.v2.writer.kindSpec('relation', 'alternative for');
            r = testCase.plan(part('relations', rel, sheet('main', {'child', 'parent'}, {'mouse_0001', 'jhaley'})));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 1);
        end

        function testAStrainAndAProductAreKeyedByDataset(testCase)
            % [dataset-level entities are keyed by dataset] (Jess Haley,
            % 2026-12-21) names strains: a strain has no owning session, so
            % one strain is one entity across the dataset, keyed by dataset
            % + local_identifier (ndi.v2.writer.datasetKeyedTypes)
            testCase.verifyTrue(any(strcmp(ndi.v2.writer.datasetKeyedTypes(getenv('DID_SCHEMA_PATH')), ...
                'NCIT:C14419')), 'Organism Strain is dataset-keyed');
            spec = ndi.v2.writer.kindSpec('entity', 'Organism Strain');
            testCase.verifyTrue(spec.datasetKeyed);
            testCase.verifyFalse(any(strcmp({spec.main.path}, 'session')), 'no session column');
            spec.fixed(1).value = struct('node', 'NCIT:C14419', 'name', 'Organism Strain');
            strains = sheet('main', {'local_identifier', 'name'}, {'C57BL/6J', 'C57BL/6J'});
            [r, w] = testCase.plan(part('strains', spec, strains));
            testCase.verifyEmpty(r.refusals, 'no session and no placing document are needed');
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyEqual(w.adds{1}.entity_type.node, 'NCIT:C14419');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(part('strains', spec, strains));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'found again by dataset + local_identifier');
            % a product too ([a product is dataset-level], Jess Haley, 2026-12-22)
            testCase.verifyTrue(any(strcmp(ndi.v2.writer.datasetKeyedTypes(getenv('DID_SCHEMA_PATH')), ...
                'schema:Product')), 'Product is dataset-keyed');
            prod = ndi.v2.writer.kindSpec('entity', 'Product');
            testCase.verifyTrue(prod.datasetKeyed);
            testCase.verifyFalse(any(strcmp({prod.main.path}, 'session')), 'no session column');
            prod.fixed(1).value = struct('node', 'schema:Product', 'name', 'Product');
            items = sheet('main', {'local_identifier', 'name'}, {'JAX:000664', 'C57BL/6J from JAX'});
            [r, w] = testCase.plan(part('products', prod, items));
            testCase.verifyEmpty(r.refusals, 'no session and no placing document are needed');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(part('products', prod, items));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'one product across the dataset');
            % a study is dataset-level ([the four experimental units], Jess
            % Haley, 2026-12-22): keyed by dataset, with no session column
            testCase.verifyTrue(any(strcmp(ndi.v2.writer.datasetKeyedTypes(getenv('DID_SCHEMA_PATH')), ...
                'NCIT:C63536')), 'Study is dataset-keyed');
            study = ndi.v2.writer.kindSpec('entity', 'Study');
            testCase.verifyTrue(study.datasetKeyed);
            testCase.verifyFalse(any(strcmp({study.main.path}, 'session')), 'no session column');
            study.fixed(1).value = struct('node', 'NCIT:C63536', 'name', 'Study');
            st = sheet('main', {'local_identifier', 'name'}, {'study_1', 'Food search'});
            [r, w] = testCase.plan(part('studies', study, st));
            testCase.verifyEmpty(r.refusals, 'no session and no placing document are needed');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(part('studies', study, st));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'one study across the dataset');
        end

        function testARetractionListsItsDependents(testCase)
            testCase.seedMiceAndSession();
            rel = ndi.v2.writer.kindSpec('relation', 'alternative for');
            [~, w] = testCase.plan(part('relations', rel, sheet('main', {'child', 'parent'}, {'mouse_0001', 'mouse_0002'})));
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            ret = sheet('main', {'local_identifier'}, {'mouse_0002'});
            r = testCase.plan(part('entities', org, ret), 'Mode', 'retract', 'Reason', 'wrong animal');
            testCase.verifyEqual(r.refusals(1).code, 'has dependents');
            testCase.verifyNumElements(r.per_row(1).dependents, 1);
            r = testCase.plan(part('entities', org, ret), 'Mode', 'retract');
            testCase.verifyTrue(any(strcmp({r.refusals.code}, 'no reason')), 'a retraction needs a reason');
            [r, w] = testCase.plan(part('entities', org, ret), 'Mode', 'retract', 'Reason', 'wrong animal', ...
                'KeepDependents', true);
            testCase.verifyEqual(r.outcomes.retract, 1);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % a link that reaches it is refused, with its reason
            r = testCase.plan(part('relations', rel, sheet('main', {'child', 'parent'}, {'mouse_0001', 'mouse_0002'})));
            testCase.verifyEqual(r.refusals(1).code, 'target retracted', ...
                'a retracted organism is found by key, then refused as a target');
            testCase.verifyTrue(~isempty(strfind(r.refusals(1).sentence, 'wrong animal')), ...
                'shown with its reason'); %#ok<STREMP>
            % it may be written again, as a new version with a reason
            r = testCase.plan(part('entities', org, ret), 'Reason', 'restored');
            testCase.verifyEqual(r.outcomes.new_version, 1);
            r = testCase.plan(part('entities', org, ret), 'Mode', 'retract', 'Reason', 'x');
            testCase.verifyEqual(r.refusals(1).code, 'already retracted');
        end

        function testModesCreateAndRetractRefuseWhatTheyCannotDo(testCase)
            testCase.seedMiceAndSession();
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            r = testCase.plan(part('entities', org, sheet('main', {'local_identifier'}, {'mouse_0001'})), 'Mode', 'create');
            testCase.verifyEqual(r.refusals(1).code, 'exists');
            r = testCase.plan(part('entities', org, sheet('main', {'local_identifier'}, {'nobody'})), ...
                'Mode', 'retract', 'Reason', 'x');
            testCase.verifyEqual(r.refusals(1).code, 'not found');
            r = testCase.plan(part('entities', org, sheet('main', {'local_identifier'}, {''})));
            testCase.verifyEqual(r.refusals(1).code, 'missing key', '[every entity row has a local identifier]');
            r = testCase.plan(part('entities', org, sheet('main', {'local_identifier', 'nosuch'}, {'x', 1})));
            testCase.verifyEqual(r.refusals(1).code, 'unknown column');
            testCase.verifyFalse(r.committed);
        end

        function testTermsAreRegisteredOrStaged(testCase)
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, {'mouse_0001', 'species', 'my odd mouse'});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'not in registry');
            [r, w] = testCase.plan(part('statements', sp, rows), 'StagedTerms', ...
                struct('label', 'my odd mouse', 'definition', 'a mouse we cannot name yet'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.staged_terms(1).label, 'my odd mouse');
            testCase.verifyEqual(w.adds{1}.term.node, '', 'a staged term is {node: "", name: label}');
        end

        function testAStagedTermIsReportedWithItsFieldsAndRows(testCase)
            % writer spec section 10: the staged terms the plan uses, the
            % fields and rows using each, as the database's list keeps them
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, ...
                {'mouse_0001', 'species', 'my odd mouse'; 'mouse_0002', 'species', 'my odd mouse'});
            staged = struct('label', 'my odd mouse', 'definition', 'a mouse we cannot name yet', ...
                'ontology', 'NCBITaxon', 'node', '');
            [r, w] = testCase.plan(part('statements', sp, rows), 'StagedTerms', staged);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(r.staged_terms, 1, 'one entry per staged label');
            e = r.staged_terms(1);
            testCase.verifyEqual({e.label, e.definition, e.ontology, e.node}, ...
                {'my odd mouse', 'a mouse we cannot name yet', 'NCBITaxon', ''});
            testCase.verifyFalse(e.listed, 'not yet on the database''s staged-term list');
            testCase.verifyEqual(e.fields, {'term'});
            testCase.verifyEqual(e.rows, {'statements:1', 'statements:2'});
            testCase.verifyNumElements(w.adds, 2);
            testCase.verifyEqual(cellfun(@(b) b.term.node, w.adds, 'UniformOutput', false), {'', ''});
            % a staged label the call does not use is not reported
            staged(2) = struct('label', 'unused', 'definition', 'x', 'ontology', '', 'node', '');
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', staged);
            testCase.verifyEqual({r.staged_terms.label}, {'my odd mouse'});
        end

        function testAnUnregisteredTermNamesRegisteredTermsLikeIt(testCase)
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, {'mouse_0001', 'species', 'body mass'});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'not in registry', 'a synonym is not the registered term');
            testCase.verifyTrue(contains(r.refusals(1).sentence, '"Body Weight" (NCIT:C81328, synonym match)'), ...
                r.refusals(1).sentence);
        end

        function testStagingAnExactMatchIsRefused(testCase)
            % [staging an exact match is refused] (Jess Haley, 2026-12-21)
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, {'mouse_0001', 'species', 'body mass'});
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', ...
                struct('label', 'body mass', 'definition', 'the mass of the body', 'no_registered_match', true));
            testCase.verifyEqual(r.refusals(1).code, 'registered match', 'a synonym, even confirmed');
            testCase.verifyTrue(contains(r.refusals(1).sentence, '"Body Weight" (NCIT:C81328)'), r.refusals(1).sentence);
            testCase.verifyEqual(r.staged_terms(1).similar(1).match, 'synonym');
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', ...
                struct('label', 'BODY_WEIGHT', 'definition', 'x'));
            testCase.verifyEqual(r.refusals(1).code, 'not in registry', ...
                'the rows name "body mass", not the staged label');
        end

        function testAWeakerMatchNeedsTheStagerToConfirmNoneFits(testCase)
            % [any field can take a suggested term]: the registered terms that
            % may match are shown, and the stager confirms none does
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, {'mouse_0001', 'species', 'body mass index'});
            t = struct('label', 'body mass index', 'definition', 'weight over height squared');
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', t);
            testCase.verifyEqual(r.refusals(1).code, 'confirm no match');
            testCase.verifyTrue(contains(r.refusals(1).sentence, 'no_registered_match'));
            testCase.verifyEqual(r.staged_terms(1).similar(1).match, 'words');
            t.no_registered_match = true;
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', t);
            testCase.verifyEmpty(r.refusals, 'confirmed: staged');
            t.no_registered_match = 'no';
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', t);
            testCase.verifyEqual(r.refusals(1).code, 'confirm no match', '"no" is not a confirmation');
        end

        function testAnExistingOntologyTermComesBeforeANewOne(testCase)
            % [any field can take a suggested term]: then a term in an existing
            % ontology, and only then a new term (T19's order)
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, {'mouse_0001', 'species', 'house mouse'});
            t = struct('label', 'house mouse', 'definition', 'the mouse', 'ontology', 'NCBITaxon');
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', t);
            testCase.verifyEqual(r.refusals(1).code, 'ontology term found');
            testCase.verifyTrue(contains(r.refusals(1).sentence, 'NCBITaxon:10090'), r.refusals(1).sentence);
            testCase.verifyEqual(r.staged_terms(1).ontology_search.state, 'found');
            t.no_ontology_match = true;
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', t);
            testCase.verifyEmpty(r.refusals, 'confirmed it is not the meaning: staged');
            rows.cells{1, 3} = 'zebra mouse';
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', ...
                struct('label', 'zebra mouse', 'definition', 'x', 'ontology', 'NCBITaxon'));
            testCase.verifyEqual(r.refusals(1).code, 'ontology term found', 'several found is shown too');
            rows.cells{1, 3} = 'wild mouse';
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', ...
                struct('label', 'wild mouse', 'definition', 'x', 'ontology', 'NCBITaxon'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.staged_terms(1).ontology_search.state, 'not found');
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', ...
                struct('label', 'wild mouse', 'definition', 'x'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.staged_terms(1).ontology_search.state, 'not searched', ...
                'no ontology named: reported as not searched, never as not found');
        end

        function testAListedStagedTermPasses(testCase)
            % [a listed staged term passes] (Jess Haley, 2026-12-21)
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, {'mouse_0001', 'species', 'my odd mouse'});
            stored = struct('label', 'my odd mouse', 'definition', 'a mouse we cannot name yet', 'resolved_node', '');
            testCase.Ctx = ndi.unittest.v2.writer.fakeContext(testCase.Store, stored);
            [r, w] = testCase.plan(part('statements', sp, rows));
            testCase.verifyEmpty(r.refusals, 'listed open: no need to stage it again');
            testCase.verifyTrue(r.staged_terms(1).listed);
            testCase.verifyEqual(w.adds{1}.term, struct('node', '', 'name', 'my odd mouse'));
            stored.resolved_node = 'NCBITaxon:10090';
            testCase.Ctx = ndi.unittest.v2.writer.fakeContext(testCase.Store, stored);
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'not in registry', 'a resolved label is not open');
        end

        function testAStagedVariableStagesItsBinding(testCase)
            % [any field can take a suggested term] (a variable included) and
            % [a staged variable stages its binding] (Jess Haley, 2026-12-21)
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'observation', 'mass');
            rows = sheet('main', {'entity', 'variable.name', 'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
                {'mouse_0001', 'tail length', 3, 'gram', 'session_2026_12_01'});
            t = struct('label', 'tail length', 'definition', 'how long the tail is');
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', t);
            testCase.verifyEqual(r.refusals(1).code, 'binding needed');
            b = struct('variable', 'tail length', 'value_kind', 'mass', 'units', 'gram');
            [r, w] = testCase.plan(part('statements', sp, rows), 'StagedTerms', t, 'StagedBindings', b);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(w.adds{1}.variable, struct('node', '', 'name', 'tail length'));
            sb = r.staged_bindings(1);
            testCase.verifyEqual({sb.kind, sb.value_kind}, {'staged variable', 'mass'});
            testCase.verifyEqual(sb.class, {'observation'}, 'no class given: the rows'' direction');
            testCase.verifyEqual(sb.units{1}.node, 'om:gram');
            testCase.verifyTrue(sb.commit);
            testCase.verifyEqual(sb.rows, {'statements:1'});
            rows.cells{1, 4} = 'milligram';
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', t, 'StagedBindings', b);
            testCase.verifyEqual(r.refusals(1).code, 'unit not in binding');
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', t, 'StagedBindings', ...
                struct('variable', 'tail length', 'value_kind', 'mass'));
            testCase.verifyEqual(r.refusals(1).code, 'binding needs unit', 'at least value kind and unit');
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', t, 'StagedBindings', ...
                struct('variable', 'tail length', 'units', 'gram'));
            testCase.verifyEqual(r.refusals(1).code, 'binding needs value kind');
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', t, 'StagedBindings', ...
                struct('variable', 'tail length', 'value_kind', 'length', 'units', 'milligram'));
            testCase.verifyEqual(r.refusals(1).code, 'binding differs');
            r = testCase.plan(part('statements', sp, rows), 'StagedBindings', b);
            testCase.verifyEqual(r.refusals(1).code, 'not in registry', ...
                'a staged binding''s variable is registered or staged');
        end

        function testABindingCanBeWidenedButNotGivenANewValueKind(testCase)
            % [bindings can be staged] (Jess Haley, 2026-12-21)
            testCase.seedMiceAndSession();
            % another direction
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'mass');
            rows = sheet('main', {'entity', 'variable.name', 'mass.source_numeric', 'mass.source_unit.name'}, ...
                {'mouse_0001', 'Body Weight', 24, 'gram'});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'direction not in binding');
            r = testCase.plan(part('statements', sp, rows), 'StagedBindings', ...
                struct('variable', 'Body Weight', 'class', 'assertion'));
            testCase.verifyEmpty(r.refusals);
            sb = r.staged_bindings(1);
            testCase.verifyEqual(sb.kind, 'widening');
            testCase.verifyEqual(sb.value_kind, 'mass', 'the registered value kind');
            testCase.verifyEqual(sb.adds.class, {'assertion'});
            testCase.verifyTrue(sb.commit);
            % another source unit
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass');
            rows = sheet('main', {'entity', 'variable.name', 'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
                {'mouse_0001', 'Body Weight', 0.024, 'kilogram', 'session_2026_12_01'});
            r = testCase.plan(part('statements', obs, rows));
            testCase.verifyEqual(r.refusals(1).code, 'unit not in binding');
            r = testCase.plan(part('statements', obs, rows), 'StagedBindings', ...
                struct('variable', 'Body Weight', 'units', 'kilogram'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.staged_bindings(1).adds.units{1}.node, 'om:kilogram');
            % a binding that adds nothing is not staged
            rows.cells{1, 4} = 'gram';
            r = testCase.plan(part('statements', obs, rows), 'StagedBindings', ...
                struct('variable', 'Body Weight', 'class', 'observation'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.staged_bindings(1).kind, 'covered');
            testCase.verifyFalse(r.staged_bindings(1).commit);
            % a wider ontology for a term
            ts = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, {'mouse_0001', 'species', 'TIFF'});
            r = testCase.plan(part('statements', ts, rows));
            testCase.verifyEqual(r.refusals(1).code, 'outside ontology');
            r = testCase.plan(part('statements', ts, rows), 'StagedBindings', ...
                struct('variable', 'species', 'ontologies', 'EDAM'));
            testCase.verifyEmpty(r.refusals);
            % a new value kind for an existing variable is refused, with guidance
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, {'mouse_0001', 'Body Weight', 'Mus musculus'});
            r = testCase.plan(part('statements', ts, rows));
            testCase.verifyEqual(r.refusals(1).code, 'new value kind');
            testCase.verifyTrue(contains(r.refusals(1).sentence, 'a term from an existing ontology'), r.refusals(1).sentence);
            testCase.verifyTrue(contains(r.refusals(1).sentence, 'more specific variable'));
            r = testCase.plan(part('statements', ts, rows), 'StagedBindings', ...
                struct('variable', 'Body Weight', 'value_kind', 'term'));
            testCase.verifyTrue(any(strcmp({r.refusals.code}, 'new value kind')), 'staging it is refused too');
            testCase.verifyTrue(any([r.refusals.row] == 0), 'the staged binding itself, at row 0');
        end

        function testAFixedListTakesAStagedValueAsAWidening(testCase)
            % [adding a value to a fixed list is a widening] (Jess Haley, 2026-12-21)
            testCase.seedMiceAndSession();
            rel = ndi.v2.writer.kindSpec('relation');
            rows = sheet('main', {'child', 'parent', 'relation.name'}, {'mouse_0001', 'mouse_0002', 'grafted onto'});
            r = testCase.plan(part('relations', rel, rows));
            testCase.verifyEqual(r.refusals(1).code, 'not in closed list');
            testCase.verifyEqual(r.refusals(1).hint, 'can''t tell', 'no listed relation is like it');
            testCase.verifyTrue(startsWith(r.refusals(1).fixes.row, 'change the row'));
            testCase.verifyTrue(contains(r.refusals(1).fixes.stage, 'field "relation"'));
            [r, w] = testCase.plan(part('relations', rel, rows), 'StagedTerms', ...
                struct('label', 'grafted onto', 'definition', 'a tissue grafted onto another'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(w.adds{1}.relation, struct('node', '', 'name', 'grafted onto'));
            sb = r.staged_bindings(1);
            testCase.verifyEqual({sb.field, sb.kind}, {'relation', 'widening'});
            testCase.verifyEqual(sb.adds.values{1}.name, 'grafted onto', 'the staged value stages its widening');
            testCase.verifyTrue(sb.commit);
            testCase.verifyEqual(sb.documents, {r.per_row(1).id}, 'the relation is the widening''s user');
            testCase.verifyEqual(r.staged_terms(1).label, 'grafted onto', 'and is a staged term: a release waits');
            % a registered term outside the list needs a staged widening
            rows.cells{1, 3} = 'microscope';
            r = testCase.plan(part('relations', rel, rows));
            testCase.verifyEqual(r.refusals(1).code, 'not in closed list');
            r = testCase.plan(part('relations', rel, rows), 'StagedBindings', ...
                struct('field', 'relation', 'values', 'microscope'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.staged_bindings(1).values{1}.node, 'OBI:0400169');
            testCase.verifyEqual(r.staged_bindings(1).documents, {r.per_row(1).id}, ...
                'a registered value the list does not hold: its row is the widening''s user');
            % a value like a listed one: a likely error
            rows.cells{1, 3} = 'member';
            r = testCase.plan(part('relations', rel, rows));
            testCase.verifyEqual(r.refusals(1).hint, 'likely error');
            testCase.verifyTrue(contains(r.refusals(1).hint_reason, 'member of'), r.refusals(1).hint_reason);
        end

        function testAStagedEntityTypeIsAWidening(testCase)
            testCase.seedMiceAndSession();
            ent = ndi.v2.writer.kindSpec('entity');
            e = sheet('main', {'local_identifier', 'session', 'entity_type.name'}, ...
                {'org_1', 'session_2026_12_01', 'organoid'});
            place = ndi.v2.writer.kindSpec('relation', 'part of');
            p = sheet('main', {'child', 'child_session', 'parent'}, {'org_1', 'session_2026_12_01', 'session_2026_12_01'});
            r = testCase.plan([part('entities', ent, e), part('placing', place, p)]);
            testCase.verifyTrue(any(strcmp({r.refusals.code}, 'not in closed list')));
            [r, w] = testCase.plan([part('entities', ent, e), part('placing', place, p)], 'StagedTerms', ...
                struct('label', 'organoid', 'definition', 'a tissue grown in culture'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(w.adds{1}.entity_type, struct('node', '', 'name', 'organoid'));
            testCase.verifyEqual(r.staged_bindings(1).field, 'entity_type');
        end

        function testAVariablesListedValuesTakeAStagedValue(testCase)
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, {'mouse_0001', 'Equipment Type', 'lick sensor'});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'not in registry', 'neither registered nor staged');
            t = struct('label', 'lick sensor', 'definition', 'a sensor on the lick spout');
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', t);
            testCase.verifyEmpty(r.refusals);
            sb = r.staged_bindings(1);
            testCase.verifyEqual(sb.variable.node, 'NCIT:C178920');
            testCase.verifyEqual(sb.adds.values{1}.name, 'lick sensor');
            rows.cells{1, 3} = 'TIFF';
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'not in closed list', 'a registered term outside the list');
            r = testCase.plan(part('statements', sp, rows), 'StagedBindings', ...
                struct('variable', 'Equipment Type', 'values', 'TIFF'));
            testCase.verifyEmpty(r.refusals);
        end

        function testAConditionsStagedVariableStagesItsBinding(testCase)
            % [every staged variable stages its binding] (Jess Haley, 2026-12-21)
            testCase.seedMiceAndSession();
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
                struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
            bw = sheet('main', {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
                {'w1', 'mouse_0001', 24.1, 'gram', 'session_2026_12_01'});
            cond = sheet('conditions', {'@row', '@index', 'variable.name', 'logical'}, {'w1', 1, 'cage enrichment', true});
            t = struct('label', 'cage enrichment', 'definition', 'toys in the cage');
            r = testCase.plan(part('statements', obs, [bw cond]), 'StagedTerms', t);
            testCase.verifyEqual(r.refusals(1).code, 'binding needed');
            testCase.verifyEqual(r.refusals(1).sheet, 'conditions');
            testCase.verifyEqual(r.refusals(1).hint, 'likely gap');
            r = testCase.plan(part('statements', obs, [bw cond]), 'StagedTerms', t, 'StagedBindings', ...
                struct('variable', 'cage enrichment', 'value_kind', 'logical'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.staged_bindings(1).kind, 'staged variable');
            r = testCase.plan(part('statements', obs, [bw cond]), 'StagedTerms', t, 'StagedBindings', ...
                struct('variable', 'cage enrichment', 'value_kind', 'mass', 'units', 'gram'));
            testCase.verifyEqual(r.refusals(1).code, 'binding differs', 'a logical entry, a mass binding');
            % a registered condition variable keeps its value kind
            cond.cells{1, 3} = 'Body Weight';
            r = testCase.plan(part('statements', obs, [bw cond]));
            testCase.verifyEqual(r.refusals(1).code, 'new value kind');
            testCase.verifyEqual(r.refusals(1).hint, 'another variable');
        end

        function testABindingRefusalHintsAtItsKind(testCase)
            % [a refusal hints at its kind] (Jess Haley, 2026-12-21)
            testCase.seedMiceAndSession();
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass');
            rows = sheet('main', {'entity', 'variable.name', 'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
                {'mouse_0001', 'Body Weight', 0.024, 'kilogram', 'session_2026_12_01'});
            hintOf = @(r) r.refusals(strcmp({r.refusals.code}, 'unit not in binding')).hint;
            r = testCase.plan(part('statements', obs, rows));
            testCase.verifyEqual(hintOf(r), 'likely gap', 'kilogram: the same quantity as gram');
            rows.cells{1, 4} = 'second';
            r = testCase.plan(part('statements', obs, rows));
            testCase.verifyEqual(hintOf(r), 'likely error', 'second: another quantity');
            rows.cells{1, 4} = 'frame';
            r = testCase.plan(part('statements', obs, rows));
            testCase.verifyEqual(hintOf(r), 'likely error', 'frame: no canonical unit, the quantity unknown');
            u = r.refusals(strcmp({r.refusals.code}, 'unit not in binding'));
            testCase.verifyTrue(contains(u.hint_reason, 'no canonical unit'), u.hint_reason);
            testCase.verifyTrue(contains(u.sentence, 'Hint: likely error'), 'the hint is in the sentence too');
            % a direction: an assertion of a timed variable is a likely error
            as = ndi.v2.writer.kindSpec('statement', 'assertion', 'mass');
            rows = sheet('main', {'entity', 'variable.name', 'mass.source_numeric', 'mass.source_unit.name'}, ...
                {'mouse_0001', 'Body Weight', 24, 'gram'});
            r = testCase.plan(part('statements', as, rows));
            testCase.verifyEqual(r.refusals(1).hint, 'likely error');
            testCase.verifyTrue(contains(r.refusals(1).hint_reason, 'T21'));
            ot = ndi.v2.writer.kindSpec('statement', 'observation', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name', 'frame'}, ...
                {'mouse_0001', 'species', 'Mus musculus', 'session_2026_12_01'});
            r = testCase.plan(part('statements', ot, rows));
            testCase.verifyEqual(r.refusals(1).code, 'direction not in binding');
            testCase.verifyEqual(r.refusals(1).hint, 'can''t tell', 'an observation of an assertion-only variable');
            % a term outside the ontologies: the same label in an allowed one
            ts = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.node', 'term.name'}, ...
                {'mouse_0001', 'species', 'NCIT:C14238', 'Mus musculus'});
            r = testCase.plan(part('statements', ts, rows));
            testCase.verifyEqual(r.refusals(1).code, 'outside ontology');
            testCase.verifyEqual(r.refusals(1).hint, 'likely error');
            testCase.verifyTrue(contains(r.refusals(1).hint_reason, 'NCBITaxon:10090'), r.refusals(1).hint_reason);
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, {'mouse_0001', 'species', 'TIFF'});
            r = testCase.plan(part('statements', ts, rows));
            testCase.verifyEqual(r.refusals(1).hint, 'can''t tell');
            % every binding refusal lists both fixes; another refusal has no hint
            testCase.verifyTrue(startsWith(r.refusals(1).fixes.row, 'change the row'));
            testCase.verifyTrue(startsWith(r.refusals(1).fixes.stage, 'stage this widening'));
            rows.cells{1, 3} = 'no such term';
            r = testCase.plan(part('statements', ts, rows));
            testCase.verifyEqual(r.refusals(1).code, 'not in registry');
            testCase.verifyEmpty(r.refusals(1).hint);
        end

        function testAStoredStagedBindingChecksLaterRows(testCase)
            % "the writer checks rows using the variable against that staged
            % binding until both are registered"
            testCase.seedMiceAndSession();
            stored = struct('variable', struct('node', 'NCIT:C81328', 'name', 'Body Weight'), ...
                'kind', 'widening', 'value_kind', 'mass', 'class', {{'assertion'}}, ...
                'ontologies', {{}}, 'units', {{}}, 'resolved_at', '');
            testCase.Ctx = ndi.unittest.v2.writer.fakeContext(testCase.Store, [], stored);
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'mass');
            rows = sheet('main', {'entity', 'variable.name', 'mass.source_numeric', 'mass.source_unit.name'}, ...
                {'mouse_0001', 'Body Weight', 24, 'gram'});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEmpty(r.refusals, 'the stored widening admits assertions');
            testCase.verifyTrue(r.staged_bindings(1).listed);
            testCase.verifyFalse(r.staged_bindings(1).commit, 'already listed, not staged again');
            testCase.verifyEqual(r.staged_bindings(1).documents, {r.per_row(1).id}, ...
                'its user is named, so the database records it ([adding a value to a fixed list is a widening])');
            r = testCase.plan(part('statements', sp, rows), 'StagedBindings', ...
                struct('variable', 'Body Weight', 'value_kind', 'count'));
            testCase.verifyTrue(any(strcmp({r.refusals.code}, 'new value kind')));
        end

        function testAShapedBindingPairsEachClassWithItsValueKind(testCase)
            % did-schema [shared variables are split by measurement] (Jess
            % Haley, 2026-12-26; Waltham-Data-Science/did-schema#644, #648):
            % a binding row may list class/value-kind pairings in `shapes`;
            % a row is checked against the pairing its class and value kind
            % take. The fake's "shaped test variable" takes assertions of a
            % term and observations of a mass (fakeContext).
            testCase.seedMiceAndSession();
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass');
            obsRows = sheet('main', {'entity', 'variable.name', 'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
                {'mouse_0001', 'shaped test variable', 0.024, 'gram', 'session_2026_12_01'});
            r = testCase.plan(part('statements', obs, obsRows));
            testCase.verifyEmpty(r.refusals, 'an observation of a mass: the second pairing');
            ts = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, ...
                {'mouse_0001', 'shaped test variable', 'Mus musculus'});
            r = testCase.plan(part('statements', ts, rows));
            testCase.verifyEmpty(r.refusals, 'an assertion of a term: the first pairing');
            % a bound class with another value kind is a new value kind
            ot = ndi.v2.writer.kindSpec('statement', 'observation', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name', 'frame'}, ...
                {'mouse_0001', 'shaped test variable', 'Mus musculus', 'session_2026_12_01'});
            r = testCase.plan(part('statements', ot, rows));
            testCase.verifyEqual(r.refusals(1).code, 'new value kind');
            testCase.verifyTrue(contains(r.refusals(1).sentence, 'mass'), ...
                'the observation pairing''s value kind is named');
            as = ndi.v2.writer.kindSpec('statement', 'assertion', 'mass');
            rows = sheet('main', {'entity', 'variable.name', 'mass.source_numeric', 'mass.source_unit.name'}, ...
                {'mouse_0001', 'shaped test variable', 24, 'gram'});
            r = testCase.plan(part('statements', as, rows));
            testCase.verifyEqual(r.refusals(1).code, 'new value kind');
            % a staged binding is compared with the pairing of its value kind,
            % not the row's first one
            r = testCase.plan(part('statements', obs, obsRows), 'StagedBindings', ...
                struct('variable', 'shaped test variable', 'value_kind', 'mass', 'class', 'observation'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.staged_bindings(1).kind, 'covered');
            testCase.verifyFalse(r.staged_bindings(1).commit);
            r = testCase.plan(part('statements', obs, obsRows), 'StagedBindings', ...
                struct('variable', 'shaped test variable', 'value_kind', 'count'));
            testCase.verifyTrue(any(strcmp({r.refusals.code}, 'new value kind')), ...
                'a value kind no pairing has is refused');
        end

        function testAStagedTermIsWrittenWithNoNode(testCase)
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.node', 'term.name'}, ...
                {'mouse_0001', 'species', 'EMPTY:9999999', 'my odd mouse'});
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', ...
                struct('label', 'my odd mouse', 'definition', 'a mouse we cannot name yet', 'node', 'EMPTY:9999999'));
            testCase.verifyEqual(r.refusals(1).code, 'not in registry');
            testCase.verifyTrue(contains(r.refusals(1).sentence, 'leave .node blank'), r.refusals(1).sentence);
            testCase.verifyEmpty(r.staged_terms);
        end

        function testOneLabelHoldsOneDefinition(testCase)
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, {'mouse_0001', 'species', 'my odd mouse'});
            two = struct('label', {'my odd mouse', 'my odd mouse'}, 'definition', {'one meaning', 'another'});
            testCase.verifyError(@() testCase.plan(part('statements', sp, rows), 'StagedTerms', two), ...
                'ndi:v2:writer:badStagedTerm');
            % the database already holds the label: its definition must agree
            stored = struct('label', 'my odd mouse', 'definition', 'a mouse we cannot name yet');
            testCase.Ctx = ndi.unittest.v2.writer.fakeContext(testCase.Store, stored);
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', stored);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.staged_terms(1).listed);
            r = testCase.plan(part('statements', sp, rows), 'StagedTerms', ...
                struct('label', 'my odd mouse', 'definition', 'some other mouse'));
            testCase.verifyEqual(r.refusals(1).code, 'staged differently');
            testCase.verifyEqual(r.refusals(1).row, 1);
            testCase.verifyTrue(contains(r.refusals(1).sentence, 'a mouse we cannot name yet'));
        end

        function testARowAttachesAFile(testCase)
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name', '@file', '@format'}, ...
                {'mouse_0001', 'species', 'Mus musculus', fullfile(tempdir, 'no_such_file.tif'), 'TIFF'});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'missing file', 'a missing file refuses the commit');
            f = [tempname '.tif'];
            fid = fopen(f, 'w'); fwrite(fid, 'abc'); fclose(fid);
            testCase.addTeardown(@() delete(f));
            rows.cells{1, 4} = f;
            % a value in a data body writes no value cell (did-schema value.json
            % rules value_inline_or_body and one_kind_cell; [the one-kind-cell
            % rule], Jess Haley, 2026-12-03): the row with an inline term too is
            % refused
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'value and file');
            rows.cells{1, 3} = '';
            [r, w] = testCase.plan(part('statements', sp, rows));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 2, 'the statement and the body it owns, in one commit');
            testCase.verifyEqual(sort({r.documents.class}), {'assertion', 'opaque_body'});
            isBody = cellfun(@(b) strcmp(b.document_class.class_name, 'opaque_body'), w.adds);
            st = w.adds{~isBody};
            b = w.adds{isBody};
            testCase.verifyTrue(st.external, 'the statement''s value is in its body');
            testCase.verifyFalse(isfield(st, 'term'), 'and it writes no value cell');
            testCase.verifyEqual(b.depends_on(1).name, 'owner_id');
            testCase.verifyEqual(b.depends_on(1).document_id, st.id, 'the body points up at its statement');
            testCase.verifyEqual(b.format.node, 'EDAM:format_3591', 'the format is a registered term');
            testCase.verifyEqual(b.files.file_info(1).locations(1).uid, testCase.Ctx.fileUid(f));
            testCase.verifyEqual(sort(r.per_row(1).documents), sort({st.id, b.id}));
            % a re-run with the same file writes nothing: both ids are stable
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w] = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyEmpty(w.adds);
            testCase.verifyEmpty(w.updates);
            testCase.verifyEqual(r.per_row(1).id, st.id, 'the same statement id');
            % @format is required, and is a term like any other ([every term
            % is checked], Jess Haley, 2026-12-22)
            rows.cells{1, 5} = '';
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'missing format');
            rows.cells{1, 5} = 'no such format';
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'not in registry');
            testCase.verifyEqual(r.refusals(1).column, '@format');
        end

        function testRetractingAStatementRetractsTheBodiesItOwns(testCase)
            % [retracting a statement retracts the bodies it owns] (Jess
            % Haley, 2026-12-22): no KeepDependents is needed, and the
            % preview lists the bodies first
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            f = [tempname '.tif'];
            fid = fopen(f, 'w'); fwrite(fid, 'abc'); fclose(fid);
            testCase.addTeardown(@() delete(f));
            rows = sheet('main', {'entity', 'variable.name', '@file', '@format'}, ...
                {'mouse_0001', 'species', f, 'TIFF'});
            [r, w] = testCase.plan(part('statements', sp, rows));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            sid = r.per_row(1).id;
            bid = r.per_row(1).documents{~strcmp(r.per_row(1).documents, sid)};
            [r, w] = testCase.plan(part('statements', sp, rows), 'Mode', 'retract', 'Reason', 'wrong file');
            testCase.verifyEmpty(r.refusals, 'an owned body is not a dependent that blocks');
            testCase.verifyEqual(r.outcomes.retract, 1);
            testCase.verifyEqual(r.per_row(1).dependents, {bid}, 'the owned body is listed');
            testCase.verifyEqual(r.per_row(1).documents, {bid, sid}, 'the body first, then the statement');
            testCase.verifyEqual({w.retracts.id}, {bid, sid});
            testCase.verifyEqual([w.retracts.BasedOn], [1 1]);
            % a retraction names the statement: its file need not exist
            delete(f);
            r = testCase.plan(part('statements', sp, rows), 'Mode', 'retract', 'Reason', 'wrong file');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.per_row(1).documents, {bid, sid});
            fid = fopen(f, 'w'); fwrite(fid, 'abc'); fclose(fid);
        end

        function testARowCanLeaveItsFileInPlace(testCase)
            % [a file row can leave the file in place] (Jess Haley,
            % 2026-12-27, VH-Lab/NDI-matlab#1499): @location records the
            % file where it is, as ndi.setup.V2.attachFile 'Ingest', false
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            testCase.verifyTrue(any(strcmp({sp.main.path}, '@location')), ...
                'a statement template has the @location column');
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
            f = fullfile(d, 'recording.bin');
            fid = fopen(f, 'w'); fwrite(fid, 'raw bytes'); fclose(fid);
            rows = sheet('main', {'entity', 'variable.name', '@location', '@format'}, ...
                {'mouse_0001', 'species', fullfile(d, 'no_such_file.bin'), 'TIFF'});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'missing file');
            testCase.verifyEqual(r.refusals(1).column, '@location');
            % a relative path is recorded in full, from the current folder
            here = pwd;
            cd(d);
            testCase.addTeardown(@() cd(here));
            rows.cells{1, 3} = 'recording.bin';
            full = fullfile(pwd, 'recording.bin');
            [r, w] = testCase.plan(part('statements', sp, rows));
            cd(here);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 2, 'the statement and the body it owns');
            isBody = cellfun(@(b) strcmp(b.document_class.class_name, 'opaque_body'), w.adds);
            b = w.adds{isBody};
            L = b.files.file_info(1).locations(1);
            testCase.verifyEqual(L.ingest, 0, 'not copied into the database');
            testCase.verifyEqual(L.location, full, 'recorded at its full path');
            testCase.verifyEqual(L.uid, testCase.Ctx.fileUid(f), 'the uid is from its bytes');
            testCase.verifyTrue(w.adds{~isBody}.external);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % a re-run with the same file at the same place writes nothing
            rows.cells{1, 3} = full;
            [r, w] = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyEmpty(w.adds);
            testCase.verifyEmpty(w.updates);
            % the same bytes at another place: the location is where the
            % body is read from, so it is a new version of the same body
            g = fullfile(d, 'moved.bin');
            copyfile(f, g);
            rows.cells{1, 3} = g;
            [r, w] = testCase.plan(part('statements', sp, rows), 'Reason', 'recording moved');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEmpty(w.adds);
            testCase.verifyNumElements(w.updates, 1, 'only the body is written again');
            testCase.verifyEqual(w.updates(1).doc.id, b.id, 'the same body');
            testCase.verifyEqual(w.updates(1).doc.files.file_info(1).locations(1).location, g);
            testCase.verifyEqual(r.per_row(1).changed(1).path, '@location');
            % the same file given by @file instead: copied in, the same body
            rows = sheet('main', {'entity', 'variable.name', '@file', '@format'}, ...
                {'mouse_0001', 'species', f, 'TIFF'});
            [r, w] = testCase.plan(part('statements', sp, rows), 'Reason', 'copied in');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.updates, 1);
            testCase.verifyEqual(w.updates(1).doc.id, b.id);
            testCase.verifyEqual(w.updates(1).doc.files.file_info(1).locations(1).ingest, 1);
            % a row attaches its file one way
            rows = sheet('main', {'entity', 'variable.name', '@file', '@location', '@format'}, ...
                {'mouse_0001', 'species', f, f, 'TIFF'});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'file and location');
            testCase.verifyEqual(r.refusals(1).column, '@location');
        end

        function testRetractingAnEntityRetractsTheRelationsThatPlaceIt(testCase)
            % [retracting an entity retracts the relations that place it]
            % (Jess Haley, 2026-12-26, VH-Lab/NDI-matlab#1451): its
            % participation in a session or epoch and its membership in a
            % group go with it, without KeepDependents, listed first
            testCase.seedSessionsAndEpoch();
            [pin, mem] = testCase.seedPlateInCohort();
            mat = ndi.v2.writer.kindSpec('entity', 'material entity');
            ret = sheet('main', {'local_identifier', 'session'}, {'plate_1', 'day_1'});
            [r, w] = testCase.plan(part('plates', mat, ret), 'Mode', 'retract', 'Reason', 'wrong plate');
            testCase.verifyEmpty(r.refusals, 'a placing relation is not a dependent that blocks');
            testCase.verifyEqual(r.outcomes.retract, 1);
            pid = r.per_row(1).id;
            testCase.verifyEqual(sort(r.per_row(1).dependents), sort({pin, mem}), 'both are listed');
            testCase.verifyEqual(sort(r.per_row(1).documents(1:2)), sort({pin, mem}), ...
                'the relations first');
            testCase.verifyEqual(r.per_row(1).documents{3}, pid, 'then the entity');
            testCase.verifyEqual(w.retracts(3).id, pid);
            testCase.verifyEqual(sort({w.retracts(1:2).id}), sort({pin, mem}));
            testCase.verifyEqual([w.retracts.BasedOn], [1 1 1]);
            testCase.verifyEqual({w.retracts.Reason}, repmat({'wrong plate'}, 1, 3), ...
                'the relations carry the entity''s reason');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            for id = {pin, mem, pid}
                b = testCase.Store(id{1});
                testCase.verifyTrue(b.retracted);
            end
        end

        function testAPlacingRelationRetractedByItsOwnRowIsRetractedOnce(testCase)
            testCase.seedSessionsAndEpoch();
            [pin, ~] = testCase.seedPlateInCohort();
            mat = ndi.v2.writer.kindSpec('entity', 'material entity');
            pins = ndi.v2.writer.kindSpec('relation', 'participates in');
            ret = sheet('main', {'local_identifier', 'session'}, {'plate_1', 'day_1'});
            rr = sheet('main', {'child', 'child_session', 'parent'}, {'plate_1', 'day_1', 'day_1'});
            [r, w] = testCase.plan([part('plates', mat, ret), part('in', pins, rr)], ...
                'Mode', 'retract', 'Reason', 'wrong plate');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.retract, 2);
            ids = {w.retracts.id};
            testCase.verifyNumElements(ids, numel(unique(ids)), 'no document is retracted twice');
            testCase.verifyEqual(sum(strcmp(ids, pin)), 1);
        end

        function testRelationsOthersHoldToAnEntityStillRefuseItsRetraction(testCase)
            % Builder's choice: a relation whose PARENT is the entity (a
            % member of this group) is not its placing relation; it stays a
            % dependent that refuses unless retracted too, or KeepDependents
            testCase.seedSessionsAndEpoch();
            [~, mem] = testCase.seedPlateInCohort();
            grp = ndi.v2.writer.kindSpec('entity', 'Group');
            ret = sheet('main', {'local_identifier', 'session'}, {'cohort_A', 'day_1'});
            [r, w] = testCase.plan(part('groups', grp, ret), 'Mode', 'retract', 'Reason', 'no cohort');
            testCase.verifyEqual(r.refusals(1).code, 'has dependents');
            testCase.verifySubstring(r.refusals(1).sentence, mem);
            testCase.verifyEqual(r.per_row(1).dependents, {mem});
            testCase.verifyEmpty(w.retracts);
            [r, w] = testCase.plan(part('groups', grp, ret), 'Mode', 'retract', 'Reason', 'no cohort', ...
                'KeepDependents', true);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual({w.retracts.id}, {r.per_row(1).id}, 'the membership stays');
            % retracting the member in the same call takes its membership
            % with it, so the group's retraction is not refused
            mat = ndi.v2.writer.kindSpec('entity', 'material entity');
            plate = sheet('main', {'local_identifier', 'session'}, {'plate_1', 'day_1'});
            [r, w] = testCase.plan([part('plates', mat, plate), part('groups', grp, ret)], ...
                'Mode', 'retract', 'Reason', 'no cohort');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.retract, 2);
            testCase.verifyEqual(sum(strcmp({w.retracts.id}, mem)), 1);
        end

        function testAStatementAboutAnEntityStillRefusesItsRetraction(testCase)
            % an organism with a stored participation and an `alternative
            % for` link: the participation goes with it and is listed
            % first; the link still refuses
            testCase.seedMiceAndSession();
            pins = ndi.v2.writer.kindSpec('relation', 'participates in');
            alt = ndi.v2.writer.kindSpec('relation', 'alternative for');
            [r, w] = testCase.plan([part('in', pins, sheet('main', {'child', 'parent'}, ...
                    {'mouse_0002', 'session_2026_12_01'})), ...
                part('alt', alt, sheet('main', {'child', 'parent'}, {'mouse_0001', 'mouse_0002'}))]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            pin = r.per_row(1).id;
            aid = r.per_row(2).id;
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            ret = sheet('main', {'local_identifier'}, {'mouse_0002'});
            r = testCase.plan(part('entities', org, ret), 'Mode', 'retract', 'Reason', 'wrong animal');
            testCase.verifyEqual(r.refusals(1).code, 'has dependents');
            testCase.verifyEqual(r.per_row(1).dependents, {pin, aid}, 'the participation first');
            testCase.verifySubstring(r.refusals(1).sentence, '1 current document(s)');
            testCase.verifyTrue(isempty(strfind(r.refusals(1).sentence, pin)), ...
                'the participation does not refuse'); %#ok<STREMP>
            [r, w] = testCase.plan(part('entities', org, ret), 'Mode', 'retract', 'Reason', 'wrong animal', ...
                'KeepDependents', true);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual({w.retracts.id}, {pin, r.per_row(1).id});
        end

        function testASessionColumnWritesTheParticipationThatPlacesIt(testCase)
            % writer spec Q5, [time places statements, participation places
            % entities] (Jess Haley, 2026-12-22): "`participates in` a
            % session or an epoch, for any entity". A plate (a material
            % entity) is written with its participates in relation to its
            % session, the row's second document, and found there again.
            testCase.seedSessionsAndEpoch();
            mat = ndi.v2.writer.kindSpec('entity', 'material entity');
            p = sheet('main', {'local_identifier', 'session', 'name'}, {'plate_1', 'day_1', 'Plate 1'});
            [r, w] = testCase.plan(part('plates', mat, p));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 1, 'one row');
            testCase.verifyNumElements(w.adds, 2, 'the plate and its participation');
            rel = w.adds{2};
            testCase.verifyEqual(rel.relation.node, 'RO:0000056');
            testCase.verifyEqual(edgeOf(rel, 'child_id'), w.adds{1}.id);
            testCase.verifyEqual(edgeOf(rel, 'parent_id'), testCase.idOfLocal('day_1'));
            testCase.verifyEqual(r.per_row(1).documents, {w.adds{1}.id, rel.id});
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w] = testCase.plan(part('plates', mat, p));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'found in its session again');
            testCase.verifyEmpty(w.adds);
            % a participates in row of the call is not written twice
            p2 = sheet('main', {'local_identifier', 'session', 'name'}, {'plate_2', 'day_1', 'Plate 2'});
            pin = ndi.v2.writer.kindSpec('relation', 'participates in');
            rr = sheet('main', {'child', 'child_session', 'parent'}, {'plate_2', 'day_1', 'day_1'});
            [r, w] = testCase.plan([part('plates', mat, p2), part('relations', pin, rr)]);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 2, 'the plate and the one relation its row of the call states');
        end

        function testAnEpochColumnPlacesTheEntityInTheEpoch(testCase)
            % an entity may participate directly in an epoch; it is then in
            % the epoch's session too (membership passes upward)
            testCase.seedSessionsAndEpoch();
            mat = ndi.v2.writer.kindSpec('entity', 'material entity');
            p = sheet('main', {'local_identifier', 'session', 'epoch', 'name'}, {'plate_3', 'day_1', 'ep_1', 'Plate 3'});
            [r, w] = testCase.plan(part('plates', mat, p));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(edgeOf(w.adds{2}, 'parent_id'), testCase.idOfLocal('ep_1'), ...
                'the participation goes to the epoch');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(part('plates', mat, p));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'found in the session, through its epoch');
            % an epoch of another session, or an entity that is no epoch, is refused
            % an epoch of another session is refused. CHANGED for [recording
            % epochs are keyed by session] (Jess Haley, 2026-12-27): the
            % `epoch` column is looked up in the row's session, so day_2 has
            % no epoch ep_1 ('unresolved'); with epochs keyed by dataset it
            % was found and then refused as 'epoch not in session'
            p.cells(1, :) = {'plate_4', 'day_2', 'ep_1', 'Plate 4'};
            [r, w] = testCase.plan(part('plates', mat, p));
            testCase.verifyEqual(r.refusals(1).code, 'unresolved');
            testCase.verifyEqual(r.refusals(1).column, 'epoch');
            testCase.verifyEmpty(w.adds);
            % an entity of the session that is no epoch is refused
            p.cells(1, :) = {'plate_5', 'day_1', 'plate_3', 'Plate 5'};
            r = testCase.plan(part('plates', mat, p));
            testCase.verifyEqual(r.refusals(1).code, 'not an epoch');
            % an epoch new in the call, placed in the session by its own
            % session column (it writes the isPartOf), and found by the
            % plate's epoch column though the plate's part comes first
            epo = ndi.v2.writer.kindSpec('entity', 'recording epoch');
            p.cells(1, :) = {'plate_6', 'day_1', 'ep_2', 'Plate 6'};
            r = testCase.plan([part('plates', mat, p), ...
                part('epochs', epo, sheet('main', {'local_identifier', 'session'}, {'ep_2', 'day_1'}))]);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 2);
            % or by an isPartOf row of the call, which is then not written twice
            ipo = ndi.v2.writer.kindSpec('relation', 'isPartOf');
            [r, w] = testCase.plan([part('epochs', epo, sheet('main', {'local_identifier', 'session'}, {'ep_2', 'day_1'})), ...
                part('in', ipo, sheet('main', {'child', 'child_session', 'parent'}, {'ep_2', 'day_1', 'day_1'})), ...
                part('plates', mat, p)]);
            testCase.verifyEmpty(r.refusals);
            isPart = cellfun(@(b) strcmp(b.document_class.class_name, 'directed_relation') && ...
                strcmp(b.relation.node, 'schema:isPartOf'), w.adds);
            testCase.verifyEqual(nnz(isPart), 1, 'one isPartOf: the row of the call states it');
        end

        function testRecordingEpochsAreKeyedBySession(testCase)
            % [recording epochs are keyed by session] (Jess Haley,
            % 2026-12-27): an epoch's key is its session + local_identifier,
            % so `t00001` in two sessions is two epochs (epoch names repeat
            % across sessions: DID-matlab did2.convert.epochMint counts 142
            % of corpus B's 149 epoch names in more than one session). The
            % row's required `session` column writes the epoch's isPartOf
            % (schema:isPartOf) that session; an epoch has no `epoch` column.
            epo = ndi.v2.writer.kindSpec('entity', 'recording epoch');
            testCase.verifyFalse(epo.datasetKeyed, 'an epoch is not keyed by dataset');
            testCase.verifyFalse(any(strcmp(ndi.v2.writer.datasetKeyedTypes(getenv('DID_SCHEMA_PATH')), ...
                'EMPTY:0000383')), 'the recording epoch is not a dataset-keyed type');
            cols = {epo.main.path};
            at = find(strcmp(cols, 'session'), 1);
            testCase.assertNotEmpty(at, 'an epoch has a session column');
            testCase.verifyTrue(epo.main(at).required, 'and it is required');
            testCase.verifySubstring(epo.main(at).documentation, 'isPartOf');
            testCase.verifyFalse(any(strcmp(cols, 'epoch')), 'an epoch has no epoch column');
            testCase.seedSessionsAndEpoch();
            rows = sheet('main', {'@row', 'local_identifier', 'session'}, ...
                {'e1', 't00001', 'day_1'; 'e2', 't00001', 'day_2'});
            [r, w] = testCase.plan(part('epochs', epo, rows));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 2, 'two epochs, not one');
            testCase.assertNumElements(r.per_row, 2);
            testCase.verifyNotEqual(r.per_row(1).id, r.per_row(2).id);
            eids = {r.per_row.id};
            testCase.verifyNumElements(w.adds, 4, 'each epoch and its isPartOf');
            for k = 1:2
                testCase.assertNumElements(r.per_row(k).documents, 2);
                rel = w.adds{cellfun(@(b) strcmp(b.id, r.per_row(k).documents{2}), w.adds)};
                testCase.verifyEqual(rel.relation.node, 'schema:isPartOf', 'placed by isPartOf');
                testCase.verifyEqual(edgeOf(rel, 'child_id'), r.per_row(k).id);
                testCase.verifyEqual(edgeOf(rel, 'parent_id'), testCase.idOfSession(sprintf('day_%d', k)), ...
                    'in its own session');
            end
            participates = cellfun(@(b) strcmp(b.document_class.class_name, 'directed_relation') && ...
                strcmp(b.relation.node, 'RO:0000056'), w.adds);
            testCase.verifyFalse(any(participates), 'an epoch writes no participation');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % re-writing session 1's t00001 is unchanged
            [r, w] = testCase.plan(part('epochs', epo, sheet('main', {'local_identifier', 'session'}, ...
                {'t00001', 'day_1'})));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyEmpty(w.adds);
            testCase.verifyEmpty(w.updates);
            % an epoch row without a session is refused
            r = testCase.plan(part('epochs', epo, sheet('main', {'local_identifier'}, {'t00002'})));
            testCase.verifyEqual(r.outcomes.refused, 1);
            testCase.verifyEqual(r.refusals(1).code, 'missing key');
            testCase.verifyEqual(r.refusals(1).column, 'session');
            % an entity's epoch column finds the epoch of its own session
            mat = ndi.v2.writer.kindSpec('entity', 'material entity');
            [r, w] = testCase.plan(part('plates', mat, sheet('main', {'local_identifier', 'session', 'epoch'}, ...
                {'plate_e1', 'day_1', 't00001'; 'plate_e2', 'day_2', 't00001'})));
            testCase.verifyEmpty(r.refusals);
            pin = cellfun(@(b) strcmp(b.document_class.class_name, 'directed_relation'), w.adds);
            parents = cellfun(@(b) edgeOf(b, 'parent_id'), w.adds(pin), 'UniformOutput', false);
            testCase.verifyEqual(sort(parents), sort(eids), ...
                'each plate participates in its own session''s t00001');
        end

        function testACalculationKeyIncludesItsInputsAndParameters(testCase)
            % [a calculation key includes its inputs and parameters] (Jess
            % Haley, 2026-12-27): two calculations of one variable about one
            % entity that differ only in their inputs, or only in a method
            % parameter, are two documents; the same inputs in the same
            % order, and the same parameters (in any order), are one. The
            % inputs' order is part of the key ([calculation inputs are
            % ordered], 2026-12-27; on both declarations of `input_id`:
            % testACalculationKeyUsesItsInputsInTheirGivenOrder)
            testCase.seedMiceAndSession();
            a = testCase.seedStatement('0123456789abcdef_00000000000000a1');
            b = testCase.seedStatement('0123456789abcdef_00000000000000b2');
            calc = ndi.v2.writer.kindSpec('statement', 'calculation', 'mass', 'Variable', ...
                struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
            staged = struct('variable', 'Body Weight', 'class', 'calculation');
            cols = {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'input_id'};
            % only the inputs differ: two documents
            rows = sheet('main', cols, {'c1', 'mouse_0001', 24.1, 'gram', a; 'c2', 'mouse_0001', 24.1, 'gram', b});
            [r, w] = testCase.plan(part('calcs', calc, rows), 'StagedBindings', staged);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 2, 'other inputs: another calculation');
            testCase.verifyNotEqual(r.per_row(1).id, r.per_row(2).id);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w] = testCase.plan(part('calcs', calc, rows), 'StagedBindings', staged);
            testCase.verifyEqual(r.outcomes.unchanged, 2, 'each found again by its own inputs');
            testCase.verifyEmpty(w.adds);
            % the inputs are ordered: {a, b} and {b, a} are two keys, and
            % neither is {a} or {b} alone ([calculation inputs are ordered])
            two = sheet('main', cols, {'s1', 'mouse_0001', 24.1, 'gram', a; 's2', 'mouse_0001', 24.1, 'gram', b});
            more = sheet('input_id', {'@row', '@index', 'input_id'}, {'s1', 2, b; 's2', 2, a});
            r = testCase.plan(part('calcs', calc, [two more]), 'StagedBindings', staged);
            testCase.verifyEmpty(r.refusals, 'the same inputs in two orders are not a duplicate');
            testCase.verifyEqual(r.outcomes.create, 2, 'each order is another calculation');
            testCase.verifyNotEqual(r.per_row(1).id, r.per_row(2).id);
            % the same order twice in one call is one key
            dup = sheet('main', cols, {'d1', 'mouse_0001', 24.1, 'gram', a; 'd2', 'mouse_0001', 24.1, 'gram', a});
            dmore = sheet('input_id', {'@row', '@index', 'input_id'}, {'d1', 2, b; 'd2', 2, b});
            r = testCase.plan(part('calcs', calc, [dup dmore]), 'StagedBindings', staged);
            testCase.verifyEqual(r.outcomes.refused, 2, 'the same inputs in the same order twice is one key');
            testCase.verifyEqual(unique({r.refusals.code}), {'duplicate'});
            % only a method parameter differs: two documents
            pcols = {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'input_id'};
            prow = sheet('main', pcols, {'p1', 'mouse_0002', 24.1, 'gram', a; 'p2', 'mouse_0002', 24.1, 'gram', a});
            par = sheet('method.parameters', {'@row', '@index', 'variable.name', 'count'}, ...
                {'p1', 1, 'fasting', 3; 'p2', 1, 'fasting', 4});
            [r, w] = testCase.plan(part('calcs', calc, [prow par]), 'StagedBindings', staged);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 2, 'another parameter: another calculation');
            testCase.verifyNotEqual(r.per_row(1).id, r.per_row(2).id);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % identical: one document, unchanged on a re-write
            [r, w] = testCase.plan(part('calcs', calc, [prow par]), 'StagedBindings', staged);
            testCase.verifyEqual(r.outcomes.unchanged, 2);
            testCase.verifyEmpty(w.adds);
            same = sheet('main', pcols, {'q1', 'mouse_0002', 24.1, 'gram', a; 'q2', 'mouse_0002', 24.1, 'gram', a});
            qpar = sheet('method.parameters', {'@row', '@index', 'variable.name', 'count'}, ...
                {'q1', 1, 'fasting', 3; 'q2', 1, 'fasting', 3});
            r = testCase.plan(part('calcs', calc, [same qpar]), 'StagedBindings', staged);
            testCase.verifyEqual(r.outcomes.refused, 2, 'identical calculations are one key');
            testCase.verifyEqual(unique({r.refusals.code}), {'duplicate'});
            % the parameters' order is not part of the key
            two = sheet('method.parameters', {'@row', '@index', 'variable.name', 'count'}, ...
                {'p1', 1, 'fasting', 3; 'p1', 2, 'Body Weight', 1});
            one = sheet('main', pcols, {'p1', 'mouse_0002', 24.1, 'gram', a});
            [~, w] = testCase.plan(part('calcs', calc, [one two]), 'StagedBindings', staged);
            swapped = sheet('method.parameters', {'@row', '@index', 'variable.name', 'count'}, ...
                {'p1', 1, 'Body Weight', 1; 'p1', 2, 'fasting', 3});
            [~, w2] = testCase.plan(part('calcs', calc, [one swapped]), 'StagedBindings', staged);
            testCase.assertNotEmpty(w.adds);
            testCase.assertNotEmpty(w2.adds);
            testCase.verifyEqual(w2.adds{1}.id, w.adds{1}.id, 'one key in either order');
        end

        function testACalculationKeyUsesItsInputsInTheirGivenOrder(testCase)
            % [calculation inputs are ordered] (Jess Haley, 2026-12-27): a
            % calculation's key uses its `input_id` in the order given, so
            % "A minus B" and "B minus A" are two calculations, and each is
            % found again, unchanged, on a re-run. The writer keys by the
            % given order whatever the schema declares: the case runs on a
            % copy of the loaded schema set with `input_id` declared
            % `ordered: false` and again with `ordered: true` (did-schema
            % main declares false until Waltham-Data-Science/did-schema#666).
            src = did2.schema.cache.shared().schemaPath;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
            declarations = [false true];
            fprintf('input_id declarations checked: %d\n', numel(declarations));
            for declared = declarations
                tmp = tempname;
                mkdir(tmp);
                testCase.addTeardown(@() rmdir(tmp, 's'));
                did2.schema.cache.copySchemaSet(src, tmp);
                declareInputsOrdered(ndi.v2.schemaFile(tmp, 'calculation.json'), declared);
                did2.schema.cache.setSchemaPath(tmp);
                testCase.assertEqual(inputsDeclaredOrdered(did2.schema.cache.shared()), declared, ...
                    'the copy declares input_id as this case asks');
                label = sprintf(' (input_id declared ordered: %d)', declared);
                [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
                testCase.seedMiceAndSession();
                a = testCase.seedStatement('0123456789abcdef_00000000000000a1');
                b = testCase.seedStatement('0123456789abcdef_00000000000000b2');
                calc = ndi.v2.writer.kindSpec('statement', 'calculation', 'mass', 'Variable', ...
                    struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
                staged = struct('variable', 'Body Weight', 'class', 'calculation');
                cols = {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'input_id'};
                main = sheet('main', cols, {'ab', 'mouse_0001', 24.1, 'gram', a; 'ba', 'mouse_0001', 24.1, 'gram', b});
                more = sheet('input_id', {'@row', '@index', 'input_id'}, {'ab', 2, b; 'ba', 2, a});
                [r, w] = testCase.plan(part('calcs', calc, [main more]), 'StagedBindings', staged);
                testCase.verifyEmpty(r.refusals, ['swapped inputs are not a duplicate' label]);
                testCase.verifyEqual(r.outcomes.create, 2, ['swapped inputs: two calculations' label]);
                testCase.verifyNotEqual(r.per_row(1).id, r.per_row(2).id, ['two ids' label]);
                % each document keeps its inputs in the order given
                byId = containers.Map(cellfun(@(x) x.id, w.adds, 'UniformOutput', false), w.adds);
                testCase.assertTrue(isKey(byId, r.per_row(1).id) && isKey(byId, r.per_row(2).id), ...
                    ['both calculations are written' label]);
                testCase.verifyEqual(edgesOf(byId(r.per_row(1).id), 'input_id'), {a, b}, ['A then B' label]);
                testCase.verifyEqual(edgesOf(byId(r.per_row(2).id), 'input_id'), {b, a}, ['B then A' label]);
                ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
                % the same order again: each found by its own key, unchanged
                [r2, w2] = testCase.plan(part('calcs', calc, [main more]), 'StagedBindings', staged);
                testCase.verifyEmpty(r2.refusals, ['re-run' label]);
                testCase.verifyEqual(r2.outcomes.unchanged, 2, ['the same order is unchanged on a re-run' label]);
                testCase.verifyEqual({r2.per_row.id}, {r.per_row.id}, ['the same ids on a re-run' label]);
                testCase.verifyEmpty(w2.adds, ['nothing written on a re-run' label]);
            end
        end

        function testAGroupIsPlacedByItsMembers(testCase)
            % writer spec Q1, [time places statements, participation places
            % entities]: "a group follows its members". A cohort writes no
            % participation of its own; it is placed by a `member of` row
            % of the same call whose member is placed in the cohort's session.
            testCase.seedSessionsAndEpoch();
            grp = ndi.v2.writer.kindSpec('entity', 'Group');
            mem = ndi.v2.writer.kindSpec('relation', 'member of');
            pin = ndi.v2.writer.kindSpec('relation', 'participates in');
            g = sheet('main', {'local_identifier', 'session', 'name'}, {'cohort_A', 'day_1', 'Cohort A'});
            m = sheet('main', {'child', 'parent', 'parent_session'}, ...
                {'mouse_0001', 'cohort_A', 'day_1'; 'mouse_0002', 'cohort_A', 'day_1'});
            r = testCase.plan([part('groups', grp, g), part('members', mem, m)]);
            testCase.verifyEqual(r.refusals(1).code, 'not placed', 'no member is in day_1');
            testCase.verifySubstring(r.refusals(1).sentence, 'members');
            pm = sheet('main', {'child', 'parent'}, {'mouse_0001', 'day_1'});
            [r, w] = testCase.plan([part('groups', grp, g), part('members', mem, m), part('in', pin, pm)]);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 4, 'the cohort, two memberships, one participation');
            gid = w.adds{1}.id;
            own = cellfun(@(b) strcmp(b.document_class.class_name, 'directed_relation') && ...
                strcmp(b.relation.node, 'RO:0000056') && strcmp(edgeOf(b, 'child_id'), gid), w.adds);
            testCase.verifyFalse(any(own), 'a group writes no participation of its own');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan([part('groups', grp, g), part('members', mem, m), part('in', pin, pm)]);
            testCase.verifyEqual(r.outcomes.unchanged, 4, 'the cohort is found in its members'' session');
            % a stored member placed in the session places a new group
            g.cells(1, :) = {'cohort_B', 'day_1', 'Cohort B'};
            m2 = sheet('main', {'child', 'parent', 'parent_session'}, {'mouse_0001', 'cohort_B', 'day_1'});
            r = testCase.plan([part('groups', grp, g), part('members', mem, m2)]);
            testCase.verifyEmpty(r.refusals);
        end

        function testAnEntityStoredWithoutItsParticipationGetsIt(testCase)
            % an entity written before its participation (placed then by a
            % containment relation) gets the relation on a re-run, as a new
            % version of the row that writes only the relation
            testCase.seedSessionsAndEpoch();
            mat = ndi.v2.writer.kindSpec('entity', 'material entity');
            po = ndi.v2.writer.kindSpec('relation', 'part of');
            p = sheet('main', {'local_identifier', 'session', 'name'}, {'plate_L', 'day_1', 'Plate L'});
            [~, w] = testCase.plan(part('plates', mat, p));
            ndi.unittest.v2.writer.fakeApply(testCase.Store, struct('adds', {w.adds(1)}, ...
                'updates', w.updates, 'retracts', w.retracts));
            [~, w2] = testCase.plan(part('placing', po, sheet('main', {'child_id', 'parent'}, ...
                {w.adds{1}.id, 'day_1'})));
            testCase.assertNumElements(w2.adds, 1);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w2);
            r = testCase.plan(part('plates', mat, p));
            testCase.verifyEqual(r.refusals(1).code, 'no reason', 'a new version needs a reason');
            [r, w] = testCase.plan(part('plates', mat, p), 'Reason', 'placed by participation');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.per_row(1).outcome, 'new version');
            testCase.verifyEqual(r.per_row(1).changed(1).path, '@participation');
            testCase.verifyEmpty(w.updates, 'the plate itself is not versioned');
            testCase.verifyNumElements(w.adds, 1);
            testCase.verifyEqual(w.adds{1}.relation.node, 'RO:0000056');
            % Mode create writes the participation of a new row too
            p.cells(1, :) = {'plate_7', 'day_1', 'Plate 7'};
            [r, w] = testCase.plan(part('plates', mat, p), 'Mode', 'create');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 2);
        end

        function testSourceUnitsConvertThroughToCanonical(testCase)
            % [units convert through the registry] (Jess Haley, 2026-12-21):
            % the writer converts a source number through
            % did2.convert.toCanonical, the registry's canonical_unit and
            % factor, into the canonical column the unit converts to; a unit
            % of another quantity, or one the registry does not hold, is
            % refused, never written with a factor alone
            testCase.assumeTrue(~isempty(which('did2.convert.toCanonical')), ...
                'did2.convert.toCanonical (DID-matlab V2) is not on the path');
            conv = testCase.Ctx.toCanonical;
            unit = @(n, m) struct('node', n, 'name', m);
            % the registry's factor: milligram converts to gram, x0.001
            [leaf, v, code] = ndi.v2.writer.canonicalValue(22700, unit('om:milligram', 'milligram'), ...
                'mass', 'mass', {'grams'}, conv);
            testCase.verifyEmpty(code);
            testCase.verifyEqual(leaf, 'grams');
            testCase.verifyEqual(v, 22.7, 'AbsTol', 1e-12);
            % a time in millimetre: millimetre converts to metre, not to second
            [leaf, v, code, sentence] = ndi.v2.writer.canonicalValue(5, unit('om:millimetre', 'millimetre'), ...
                'time', 'time', {'seconds'}, conv);
            testCase.verifyEqual(code, 'wrong unit');
            testCase.verifyEmpty(leaf);
            testCase.verifyEmpty(v);
            testCase.verifySubstring(sentence, 'om:metre', 'the sentence says what the unit converts to');
            testCase.verifySubstring(sentence, 'time.seconds', 'and which column to give instead');
            % a unit the registry does not hold
            [~, ~, code, sentence] = ndi.v2.writer.canonicalValue(3, unit('', 'furlong'), ...
                'mass', 'mass', {'grams'}, conv);
            testCase.verifyEqual(code, 'no conversion');
            testCase.verifySubstring(sentence, 'not in the term registry');
            % percent is a fraction x0.01, except where the kind's canonical
            % unit is percent itself (humidity)
            [leaf, v, code] = ndi.v2.writer.canonicalValue(30, unit('om:percent', 'percent'), ...
                'fraction', 'fraction', {'fraction'}, conv);
            testCase.verifyEmpty(code);
            testCase.verifyEqual(leaf, 'fraction');
            testCase.verifyEqual(v, 0.3, 'AbsTol', 1e-12, 'a percent into a fraction cell is x0.01, not 30');
            [leaf, v, code] = ndi.v2.writer.canonicalValue(40, unit('om:percent', 'percent'), ...
                'humidity', 'humidity', {'percent_relative_humidity'}, conv);
            testCase.verifyEmpty(code);
            testCase.verifyEqual(leaf, 'percent_relative_humidity');
            testCase.verifyEqual(v, 40, 'humidity''s canonical unit is percent: factor 1');
            [~, ~, code] = ndi.v2.writer.canonicalValue(30, unit('om:percent', 'percent'), ...
                'time', 'time', {'seconds'}, conv);
            testCase.verifyEqual(code, 'wrong unit', 'a percent into a time cell');
        end

        function testAKindWithSeveralCanonicalColumnsTakesTheOneItsUnitConvertsTo(testCase)
            % concentration has several canonical columns; toCanonical names
            % the one whose unit the source unit converts to, so the writer
            % no longer refuses "give the one this number is in"
            testCase.assumeTrue(~isempty(which('did2.convert.toCanonical')), ...
                'did2.convert.toCanonical (DID-matlab V2) is not on the path');
            sp = ndi.v2.writer.kindSpec('statement', 'observation', 'concentration');
            canon = sp.main(~cellfun(@isempty, {sp.main.derived_from}));
            leaves = erase({canon.path}, [sp.valueCell '.']);
            testCase.assertGreaterThan(numel(leaves), 1, 'concentration has one canonical column here');
            unit = @(n, m) struct('node', n, 'name', m);
            [leaf, v, code] = ndi.v2.writer.canonicalValue(2, unit('om:gramPerLitre', 'gram per litre'), ...
                'concentration', sp.valueCell, leaves, testCase.Ctx.toCanonical);
            testCase.verifyEmpty(code);
            testCase.verifyEqual(leaf, 'grams_per_liter');
            testCase.verifyEqual(v, 2);
            [~, ~, code] = ndi.v2.writer.canonicalValue(2, unit('om:kilogram', 'kilogram'), ...
                'concentration', sp.valueCell, leaves, testCase.Ctx.toCanonical);
            testCase.verifyEqual(code, 'wrong unit', 'a mass is not a concentration');
            % through the plan: a staged variable bound to concentration in molar
            testCase.seedMiceAndSession();
            rows = sheet('main', {'entity', 'variable.name', 'concentration.source_numeric', ...
                'concentration.source_unit.name', 'frame'}, ...
                {'mouse_0001', 'tail glucose', 0.005, 'molar', 'session_2026_12_01'});
            t = struct('label', 'tail glucose', 'definition', 'glucose in the tail blood');
            b = struct('variable', 'tail glucose', 'value_kind', 'concentration', 'units', 'molar');
            [r, w] = testCase.plan(part('statements', sp, rows), 'StagedTerms', t, 'StagedBindings', b);
            testCase.verifyEmpty(r.refusals);
            testCase.assertNumElements(w.adds, 1);
            testCase.verifyEqual(w.adds{1}.concentration.molar, 0.005, 'AbsTol', 1e-15);
            testCase.verifyEqual(w.adds{1}.concentration.source_numeric, 0.005, 'the source value is kept');
            testCase.verifyFalse(isfield(w.adds{1}.concentration, 'grams_per_liter'), 'one column, not all');
        end

        function testTheWriterRefusesAUnitOfAnotherQuantity(testCase)
            % a mass in millimetre, through the plan: the staged binding takes
            % the unit, but millimetre converts to metre, not gram
            testCase.assumeTrue(~isempty(which('did2.convert.toCanonical')), ...
                'did2.convert.toCanonical (DID-matlab V2) is not on the path');
            testCase.seedMiceAndSession();
            sp = ndi.v2.writer.kindSpec('statement', 'observation', 'mass');
            rows = sheet('main', {'entity', 'variable.name', 'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
                {'mouse_0001', 'tail length', 3, 'millimetre', 'session_2026_12_01'});
            t = struct('label', 'tail length', 'definition', 'how long the tail is');
            b = struct('variable', 'tail length', 'value_kind', 'mass', 'units', 'millimetre');
            [r, w] = testCase.plan(part('statements', sp, rows), 'StagedTerms', t, 'StagedBindings', b);
            codes = {r.refusals.code};
            testCase.verifyTrue(any(strcmp(codes, 'wrong unit')), ...
                sprintf('refusal codes: %s', strjoin(codes, ', ')));
            at = find(strcmp(codes, 'wrong unit'), 1);
            if ~isempty(at)
                testCase.verifyEqual(r.refusals(at).column, 'mass.source_unit');
            end
            testCase.verifyEqual(r.outcomes.refused, 1);
            testCase.verifyEmpty(w.adds, 'nothing is written');
            % a percent into a fraction cell is x0.01 (not 30)
            fr = ndi.v2.writer.kindSpec('statement', 'observation', 'fraction');
            rows = sheet('main', {'entity', 'variable.name', 'fraction.source_numeric', ...
                'fraction.source_unit.name', 'frame'}, ...
                {'mouse_0001', 'tail fraction', 30, 'percent', 'session_2026_12_01'});
            t = struct('label', 'tail fraction', 'definition', 'how much of the tail remains');
            b = struct('variable', 'tail fraction', 'value_kind', 'fraction', 'units', 'percent');
            [r, w] = testCase.plan(part('statements', fr, rows), 'StagedTerms', t, 'StagedBindings', b);
            testCase.verifyEmpty(r.refusals);
            testCase.assertNumElements(w.adds, 1);
            testCase.verifyEqual(w.adds{1}.fraction.fraction, 0.3, 'AbsTol', 1e-12);
            testCase.verifyEqual(w.adds{1}.fraction.source_numeric, 30);
            testCase.verifyEqual(w.adds{1}.fraction.source_unit.node, 'om:percent');
        end

        function testACanonicalColumnGivenWithItsSourceMustAgree(testCase)
            % a row that gives the canonical column and source_numeric /
            % source_unit is checked through toCanonical: it agrees within a
            % relative 1e-9 (a rounded factor is not a disagreement), and is
            % refused 'disagree' otherwise
            testCase.assumeTrue(~isempty(which('did2.convert.toCanonical')), ...
                'did2.convert.toCanonical (DID-matlab V2) is not on the path');
            testCase.seedMiceAndSession();
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
                struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
            cols = {'entity', 'mass.grams', 'mass.source_numeric', 'mass.source_unit.name', 'frame'};
            rows = sheet('main', cols, {'mouse_0001', 22.7, 22700, 'milligram', 'session_2026_12_01'});
            [r, w] = testCase.plan(part('statements', obs, rows));
            testCase.verifyEmpty(r.refusals, '22.7 g is 22700 mg');
            testCase.assertNumElements(w.adds, 1);
            testCase.verifyEqual(w.adds{1}.mass.grams, 22.7, 'the given number is written');
            rows.cells{1, 2} = 22.7 * (1 + 1e-12);
            r = testCase.plan(part('statements', obs, rows));
            testCase.verifyEmpty(r.refusals, 'a rounding difference is not a disagreement');
            rows.cells{1, 2} = 23;
            [r, w] = testCase.plan(part('statements', obs, rows));
            testCase.assertNumElements(r.refusals, 1);
            testCase.verifyEqual(r.refusals(1).code, 'disagree');
            testCase.verifyEqual(r.refusals(1).column, 'mass.source_unit');
            testCase.verifySubstring(r.refusals(1).sentence, 'mass.grams');
            testCase.verifyEmpty(w.adds, 'nothing is written');
        end

        function testANamedCalculatorsCellConvertsAgainstTheKindThatDeclaresIt(testCase)
            % kindSpec records the value kind that declares the value cell
            % (did2.schema.cache.valueCellField's third output); the plan
            % converts against it when the row's value kind is '' (a named
            % calculator). No calculator on did-schema main has a cell with
            % source_numeric, so the conversion is shown on a mass cell and
            % the field on a named calculator's spec
            testCase.assumeTrue(~isempty(which('did2.convert.toCanonical')), ...
                'did2.convert.toCanonical (DID-matlab V2) is not on the path');
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass');
            testCase.verifyEqual(obs.valueCellKind, 'mass');
            canon = obs.main(~cellfun(@isempty, {obs.main.derived_from}));
            leaves = erase({canon.path}, [obs.valueCell '.']);
            [leaf, v, code] = ndi.v2.writer.canonicalValue(22700, ...
                struct('node', 'om:milligram', 'name', 'milligram'), obs.valueCellKind, ...
                obs.valueCell, leaves, testCase.Ctx.toCanonical);
            testCase.verifyEmpty(code);
            testCase.verifyEqual(leaf, 'grams');
            testCase.verifyEqual(v, 22.7, 'AbsTol', 1e-12);
            c = did2.schema.cache.shared();
            if c.hasClass('contrast_sensitivity_calculation')
                calc = ndi.v2.writer.kindSpec('statement', 'contrast_sensitivity_calculation');
                testCase.verifyEmpty(calc.valueKind);
                testCase.verifyEqual(calc.valueCell, 'contrast_sensitivity');
                testCase.verifyNotEmpty(calc.valueCellKind, 'the kind that declares a named calculator''s cell');
            end
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end

        function seedMiceAndSession(testCase)
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = testCase.plan([part('sessions', ses, sheet('main', {'local_identifier'}, {'session_2026_12_01'})), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'; 'mouse_0002'}))]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end

        function seedSessionsAndEpoch(testCase)
            % sessions day_1 and day_2, mice 0001 and 0002, epoch ep_1 part of day_1
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            % (an epoch is keyed by its session, and its session column writes
            % its isPartOf: [recording epochs are keyed by session])
            epo = ndi.v2.writer.kindSpec('entity', 'recording epoch');
            [r, w] = testCase.plan([part('sessions', ses, sheet('main', {'local_identifier'}, {'day_1'; 'day_2'})), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'; 'mouse_0002'})), ...
                part('epochs', epo, sheet('main', {'local_identifier', 'session'}, {'ep_1', 'day_1'}))]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end

        function [pin, mem] = seedPlateInCohort(testCase)
            % plate_1 in day_1 (its participates in, written by its session
            % column) and a member of cohort_A, which it places
            mat = ndi.v2.writer.kindSpec('entity', 'material entity');
            grp = ndi.v2.writer.kindSpec('entity', 'Group');
            memSpec = ndi.v2.writer.kindSpec('relation', 'member of');
            p = sheet('main', {'local_identifier', 'session', 'name'}, {'plate_1', 'day_1', 'Plate 1'});
            g = sheet('main', {'local_identifier', 'session', 'name'}, {'cohort_A', 'day_1', 'Cohort A'});
            m = sheet('main', {'child', 'child_session', 'parent', 'parent_session'}, ...
                {'plate_1', 'day_1', 'cohort_A', 'day_1'});
            [r, w] = testCase.plan([part('plates', mat, p), part('groups', grp, g), part('members', memSpec, m)]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            pin = r.per_row(1).documents{2};
            mem = r.per_row(3).id;
            b = testCase.Store(pin);
            testCase.assertEqual(b.relation.node, 'RO:0000056');
            b = testCase.Store(mem);
            testCase.assertEqual(b.relation.node, 'RO:0002350');
        end

        function id = seedValue(testCase, id)
            % a standalone value document (a mass), stored as a commit would
            testCase.Store(id) = struct('document_class', struct('class_name', 'mass', ...
                'superclasses', struct('class_name', {'value', 'document'})), ...
                'depends_on', struct('name', {}, 'document_id', {}), 'id', id, ...
                'document_creation_timestamp', '2026-12-21T09:00:00.000Z', 'version', 1, ...
                'mass', struct('grams', 24.1));
        end

        function id = seedStatement(testCase, id)
            % a stored observation, an input a calculation may name, timed
            % during session_2026_12_01 (seedMiceAndSession): a calculation
            % that names it, and gives no time of its own, takes that time
            % ([a calculation's time is its data's extent], Jess Haley,
            % 2026-12-27)
            testCase.Store(id) = struct('document_class', struct('class_name', 'observation', ...
                'superclasses', struct('class_name', {'interaction', 'statement', 'document'})), ...
                'depends_on', struct('name', 'frame_id', 'document_id', testCase.idOfSession('session_2026_12_01')), 'id', id, ...
                'document_creation_timestamp', '2026-12-21T09:00:00.000Z', 'version', 1, ...
                'variable', struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
        end

        function id = idOfSession(testCase, local)
            % the stored session entity with this local_identifier
            id = '';
            ks = keys(testCase.Store);
            for k = 1:numel(ks)
                b = testCase.Store(ks{k});
                if isfield(b, 'local_identifier') && strcmp(b.local_identifier, local) ...
                        && isfield(b, 'entity_type') && strcmp(b.entity_type.node, 'NCIT:C67447')
                    id = ks{k};
                end
            end
        end

        function id = idOfLocal(testCase, local)
            id = '';
            ks = keys(testCase.Store);
            for k = 1:numel(ks)
                b = testCase.Store(ks{k});
                if isfield(b, 'local_identifier') && strcmp(b.local_identifier, local)
                    id = ks{k};
                end
            end
        end
    end
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end

function id = edgeOf(b, name)
id = '';
for k = 1:numel(b.depends_on)
    if strcmp(b.depends_on(k).name, name)
        id = b.depends_on(k).document_id;
    end
end
end

function ids = edgesOf(b, name)
% every target of edge NAME of body B, in the order the body holds them
ids = {};
d = b.depends_on;
if iscell(d)
    d = [d{:}];
end
for k = 1:numel(d)
    if strcmp(char(d(k).name), name)
        ids{end+1} = char(d(k).document_id); %#ok<AGROW>
    end
end
end

function declareInputsOrdered(file, tf)
% set the `ordered` of calculation.json's `input_id` edge to TF (a text edit
% of its one `"ordered": true|false`; the file must hold exactly one), so a
% test runs on either declaration whatever did-schema main holds
txt = fileread(file);
pat = '"ordered":\s*(true|false)';
n = numel(regexp(txt, pat, 'match'));
if n ~= 1
    error('TestWriterPlan:anchor', '%s holds %d "ordered" declarations, not 1', file, n);
end
words = {'false', 'true'};
txt = regexprep(txt, pat, ['"ordered": ' words{tf + 1}]);
fid = fopen(file, 'w');
if fid < 0
    error('TestWriterPlan:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end

function tf = inputsDeclaredOrdered(c)
% the `ordered` the loaded calculation class declares on `input_id`
tf = [];
s = c.getClass('calculation');
d = s.depends_on;
if ~iscell(d)
    d = num2cell(d);
end
for k = 1:numel(d)
    if strcmp(char(d{k}.name), 'input_id')
        tf = isfield(d{k}, 'ordered') && ~isempty(d{k}.ordered) && logical(d{k}.ordered);
    end
end
end
