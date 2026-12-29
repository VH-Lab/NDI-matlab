classdef TestWriterStoredNotInInput < matlab.unittest.TestCase
%TESTWRITERSTOREDNOTININPUT The v2 writer's preview lists stored documents whose rows left the input.
%
%   [Rows that left the folder are listed] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27;
%   VH-Lab/NDI-matlab#1507): "on a re-run the writer's preview lists stored
%   documents whose rows are no longer in the input, count first; a
%   corrected time (time is in a statement's key, so the fix makes a second
%   statement) is shown side by side with the old statement; the writer
%   never retracts on its own, and a person retracts with a reason."
%
%   The report's stored_not_in_input (ndi.v2.writer.plan) gives its
%   denominator (inspected) and count first; a part's scope is what its rows
%   name (an entity part's type in its key scope, a statement part's
%   entities, ...), so a stored document outside it is not listed. An
%   entity part is "not measured" when the context cannot list entities
%   of a type, never "none".
%
%   Rows are planned against ndi.unittest.v2.writer.fakeContext on the
%   loaded did-schema class files. Filtered when did2.build or a v2 schema
%   with `entity` is missing.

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
        function testAnEntityWhoseRowLeftIsListedNotRetracted(testCase)
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            three = sheet('main', {'local_identifier'}, {'mouse_0001'; 'mouse_0002'; 'mouse_0003'});
            [r, w] = testCase.plan(part('mice', org, three));
            testCase.assertEmpty(r.refusals);
            L = r.stored_not_in_input;
            testCase.verifyTrue(L.measured);
            testCase.verifyEqual([L.inspected L.count], [0 0], 'a first run: nothing stored');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            gone = r.per_row(3).id;
            two = sheet('main', {'local_identifier'}, {'mouse_0001'; 'mouse_0002'});
            [r, w] = testCase.plan(part('mice', org, two));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.unchanged, 2);
            L = r.stored_not_in_input;
            testCase.verifyEqual(L.inspected, 3, 'the denominator: the stored mice of the scope');
            testCase.verifyEqual(L.count, 1);
            testCase.assertNumElements(L.documents, 1);
            testCase.verifyEqual(L.documents(1).id, gone);
            testCase.verifyEqual(L.documents(1).label, 'mouse_0003');
            testCase.verifyEqual(L.documents(1).class, 'entity');
            testCase.verifyEqual(L.documents(1).version, 1);
            testCase.verifyEqual(L.by_part(1).part, 'mice');
            testCase.verifyEqual([L.by_part(1).inspected L.by_part(1).count], [3 1]);
            testCase.verifyEmpty(w.retracts, 'the writer never retracts on its own');
            testCase.verifyEmpty(w.adds);
            testCase.verifyEmpty(w.updates);
            % a retracted one is not listed: a person retracted it
            r = testCase.plan(part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0003'})), ...
                'Mode', 'retract', 'Reason', 'never existed');
            testCase.verifyFalse(r.stored_not_in_input.measured, 'a retraction lists nothing');
            [r, w] = testCase.plan(part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0003'})), ...
                'Mode', 'retract', 'Reason', 'never existed');
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(part('mice', org, two));
            testCase.verifyEqual(r.stored_not_in_input.count, 0);
            testCase.verifyEqual(r.stored_not_in_input.inspected, 3, 'still inspected, not listed');
        end

        function testAnotherTypeOrSessionIsOutsideTheScope(testCase)
            % a part of sessions does not list the mice; a session-keyed
            % part lists only the entities of the sessions its rows name
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            mat = ndi.v2.writer.kindSpec('entity', 'material entity');
            sess = sheet('main', {'local_identifier'}, {'day_1'; 'day_2'});
            plates = sheet('main', {'local_identifier', 'session'}, ...
                {'plate_1', 'day_1'; 'plate_2', 'day_1'; 'plate_3', 'day_2'});
            [r, w] = testCase.plan([part('sessions', ses, sess), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'})), ...
                part('plates', mat, plates)]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan([part('sessions', ses, sess), ...
                part('plates', mat, sheet('main', {'local_identifier', 'session'}, {'plate_1', 'day_1'}))]);
            testCase.verifyEmpty(r.refusals);
            L = r.stored_not_in_input;
            testCase.verifyEqual(L.count, 1, 'plate_2 left day_1; mouse_0001 and plate_3 are outside');
            testCase.verifyEqual(L.documents(1).label, 'plate_2');
            testCase.verifyEqual(L.documents(1).part, 'plates');
            testCase.verifyEqual([L.by_part.count], [0 1]);
            testCase.verifyEqual([L.by_part.inspected], [2 2], 'two sessions; the plates of day_1');
        end

        function testAnEntityPartIsNotMeasuredWithoutTheLookup(testCase)
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            rows = sheet('main', {'local_identifier'}, {'mouse_0001'; 'mouse_0002'});
            [r, w] = testCase.plan(part('mice', org, rows));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            testCase.Ctx = rmfield(testCase.Ctx, 'entitiesOf');
            r = testCase.plan(part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'})));
            testCase.verifyFalse(r.stored_not_in_input.by_part(1).measured, ...
                'not measured, never "none"');
            testCase.verifyEqual(r.stored_not_in_input.by_part(1).inspected, 0);
        end

        function testACorrectedTimeIsShownBesideTheOldStatement(testCase)
            testCase.seedMiceAndSession();
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
                struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
            cols = {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame', ...
                'time_reference.origin_relation.name', 'time_reference.value.start.seconds'};
            bw = sheet('main', cols, ...
                {'w1', 'mouse_0001', 24.1, 'gram', 'session_2026_12_01', 'happens during', 0; ...
                 'w2', 'mouse_0002', 22.7, 'gram', 'session_2026_12_01', 'happens during', 0});
            [r, w] = testCase.plan(part('weights', obs, bw));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            old = r.per_row(1).id;
            % the weighing time of w1 was wrong: the fix is a second statement
            bw.cells{1, 7} = 30;
            [r, w] = testCase.plan(part('weights', obs, bw));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual([r.outcomes.create r.outcomes.unchanged], [1 1], ...
                'time is in the key: a corrected time makes a second statement');
            L = r.stored_not_in_input;
            testCase.verifyEqual(L.inspected, 2, 'the stored statements about the two mice');
            testCase.verifyEqual(L.count, 1);
            testCase.assertNumElements(L.documents, 1);
            testCase.verifyEqual(L.documents(1).id, old);
            testCase.assertNumElements(L.documents(1).beside, 1, 'shown side by side with the fix');
            testCase.verifyEqual(L.documents(1).beside(1).row, 1);
            testCase.verifyEqual(L.documents(1).beside(1).label, 'w1');
            testCase.verifyEqual(L.documents(1).beside(1).id, r.per_row(1).id);
            testCase.verifyEmpty(w.retracts, 'the old statement is not retracted');
            % a row about only one mouse: the other mouse's statement is
            % outside the scope; a changed value is a new version, not a leaver
            one = sheet('main', cols(1:7), {'w2', 'mouse_0002', 22.9, 'gram', 'session_2026_12_01', 'happens during', 0});
            r = testCase.plan(part('weights', obs, one), 'Reason', 'reweighed');
            testCase.verifyEqual(r.outcomes.new_version, 1);
            testCase.verifyEqual(r.stored_not_in_input.count, 0);
            testCase.verifyEqual(r.stored_not_in_input.inspected, 1);
        end

        function testARelationWhoseRowLeftIsListed(testCase)
            % stored: mouse_0001 an alternative for mouse_0002 and for
            % mouse_0003, and mouse_0002 for mouse_0001; the input keeps
            % only the first: the second (its child named by a row) is
            % listed, the third (its child named by no row) is outside the
            % scope
            testCase.seedMiceAndSession();
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = testCase.plan(part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0003'})));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            alt = ndi.v2.writer.kindSpec('relation', 'alternative for');
            rows = sheet('main', {'child', 'parent', 'order'}, ...
                {'mouse_0001', 'mouse_0002', 1; 'mouse_0001', 'mouse_0003', 2; 'mouse_0002', 'mouse_0001', 1});
            [r, w] = testCase.plan(part('alternatives', alt, rows));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            gone = r.per_row(2).id;
            keep = sheet('main', {'child', 'parent', 'order'}, {'mouse_0001', 'mouse_0002', 1});
            [r, w] = testCase.plan(part('alternatives', alt, keep));
            testCase.verifyEmpty(r.refusals);
            L = r.stored_not_in_input;
            testCase.verifyEqual(L.inspected, 2, 'the stored relations whose child a row names');
            testCase.verifyEqual(L.count, 1);
            testCase.assertNumElements(L.documents, 1);
            testCase.verifyEqual(L.documents(1).id, gone);
            testCase.verifyEqual(L.documents(1).class, 'directed_relation');
            testCase.verifyEmpty(L.documents(1).beside, 'no row of the call is it but for a time');
            testCase.verifyEmpty(w.retracts);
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
    end
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
