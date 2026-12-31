classdef TestWriterCalculationTimeAndEpochTable < matlab.unittest.TestCase
%TESTWRITERCALCULATIONTIMEANDEPOCHTABLE A calculation's time is its data's extent; epochs from a table.
%
%   Two decisions of 2026-12-27 (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1494):
%
%   [a calculation's time is its data's extent] (Jess Haley): "a
%   calculation's time is the stretch of data it was computed from, framed
%   by the epoch(s) its inputs come from; the date the computation ran is
%   in the write's provenance, with no new field." A calculation row that
%   gives no time takes its inputs' time when they share one; when their
%   times differ it takes the shared "during the epoch(s)" time of the
%   epochs its inputs come from, the document migration shares (its id as
%   DID-matlab did2.convert.epochDuringTime and resolveCalculationTimes
%   mint it), written once when no stored document has that id; and it is
%   refused ('no data extent') when neither can be said
%   (ndi.v2.writer.plan calculationTime).
%
%   [epochs from a table] (Jess Haley): "the dataset's reshaping script
%   writes epoch rows ...; it writes the same documents as epoch sync, and
%   per-epoch facts name their epoch by session + epoch name." An epoch row
%   is keyed by its session + local_identifier and writes its isPartOf that
%   session ([recording epochs are keyed by session]); a per-epoch row names
%   its epoch by `frame` + `frame_session`, a bare epoch name is not found,
%   and ndi.v2.writer.sessionSteps puts such a row in 'rows naming epochs'.
%
%   Plans against ndi.unittest.v2.writer.fakeContext. Filtered when
%   did2.build or a v2 schema with `entity` is missing.

    properties
        Store
        Ctx
        Epochs   % the epoch ids: t00001 of day_1, t00001 of day_2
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
            % sessions day_1 and day_2, mouse_0001, and an epoch t00001 in
            % each session, from an epoch table
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = testCase.plan([part('sessions', ses, sheet('main', {'local_identifier'}, {'day_1'; 'day_2'})), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'}))]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w] = testCase.plan(epochTable());
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            testCase.Epochs = {r.per_row.id};
        end
    end

    methods (Test)
        function testAnEpochTableWritesEpochsKeyedBySession(testCase)
            % a fresh store: the epoch table's rows, keyed by session +
            % local_identifier, each isPartOf its own session
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            [r, w] = testCase.plan(part('sessions', ses, sheet('main', {'local_identifier'}, {'day_1'; 'day_2'})));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [steps, where] = ndi.v2.writer.sessionSteps(epochTable());
            testCase.verifyEqual(where, {'epochs'}, 'an epoch table is the epochs step');
            testCase.verifyEqual(steps(2).rows, 2, 'its rows: the denominator');
            [r, w] = testCase.plan(epochTable());
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 2, 't00001 of two sessions is two epochs');
            testCase.verifyNotEqual(r.per_row(1).id, r.per_row(2).id);
            testCase.verifyNumElements(w.adds, 4, 'each epoch and its isPartOf');
            for k = 1:2
                e = w.adds{cellfun(@(b) strcmp(b.id, r.per_row(k).id), w.adds)};
                testCase.verifyEqual(e.local_identifier, 't00001');
                testCase.verifyEqual(e.entity_type.node, 'EMPTY:0000383');
                rel = w.adds{cellfun(@(b) strcmp(b.id, r.per_row(k).documents{2}), w.adds)};
                testCase.verifyEqual(rel.relation.node, 'schema:isPartOf');
                testCase.verifyEqual(edgeOf(rel, 'child_id'), r.per_row(k).id);
                testCase.verifyEqual(edgeOf(rel, 'parent_id'), testCase.idOfSession(sprintf('day_%d', k)), ...
                    'isPartOf its own session');
            end
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(epochTable());
            testCase.verifyEqual(r.outcomes.unchanged, 2, 'a re-run of the table is unchanged');
        end

        function testAPerEpochRowNamesItsEpochBySessionAndName(testCase)
            obs = bodyWeight();
            rows = sheet('main', {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', ...
                'frame', 'frame_session'}, ...
                {'w1', 'mouse_0001', 24.1, 'gram', 't00001', 'day_1'; ...
                 'w2', 'mouse_0001', 24.3, 'gram', 't00001', 'day_2'});
            [r, w] = testCase.plan(part('weights', obs, rows));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 2);
            for k = 1:2
                b = w.adds{cellfun(@(x) strcmp(x.id, r.per_row(k).id), w.adds)};
                testCase.verifyEqual(edgeOf(b, 'frame_id'), testCase.Epochs{k}, ...
                    sprintf('row %d is framed by t00001 of day_%d', k, k));
            end
            % a bare epoch name is not looked for in the sessions: refused,
            % and the refusal says to give its session
            bare = sheet('main', {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
                {'w3', 'mouse_0001', 24.5, 'gram', 't00001'});
            r = testCase.plan(part('weights', obs, bare));
            testCase.verifyEqual(r.outcomes.refused, 1);
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'unresolved');
            testCase.verifyEqual(r.refusals(1).column, 'frame');
            testCase.verifySubstring(r.refusals(1).sentence, 'frame_session');
            % the import's steps: a row naming its epoch within a session
            % comes after the epochs; one framed by its session does not
            daily = sheet('main', {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
                {'d1', 'mouse_0001', 24.0, 'gram', 'day_1'});
            [~, where] = ndi.v2.writer.sessionSteps([epochTable(), part('weights', obs, rows), ...
                part('daily', obs, daily)]);
            testCase.verifyEqual(where, {'epochs', 'rows naming epochs', 'entities and rigs'});
        end

        function testTwoCalculationsWhoseDataExtentsDiffer(testCase)
            [o1, o2, t1, t2] = testCase.seedInputs();
            calc = rateCalc();
            staged = calcBinding();
            rows = sheet('main', calcCols(), {'c1', 'mouse_0001', 24.1, 'gram', o1; ...
                                              'c2', 'mouse_0001', 24.1, 'gram', o2});
            [r, w] = testCase.plan(part('calcs', calc, rows), 'StagedBindings', staged);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 2, 'two inputs, two extents: two calculations');
            c1 = byId(w, r.per_row(1).id);
            c2 = byId(w, r.per_row(2).id);
            testCase.verifyEqual(edgeOf(c1, 'time_reference_id'), t1, ...
                'its input''s time: 0-30 s of t00001 of day_1');
            testCase.verifyEqual(edgeOf(c2, 'time_reference_id'), t2, ...
                'its input''s time: 0-60 s of t00001 of day_2');
            testCase.verifyEmpty(edgesOf(c1, 'frame_id'), 'a shared time is not repeated inline');
            % a re-run derives the same times: unchanged
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r2, w2] = testCase.plan(part('calcs', calc, rows), 'StagedBindings', staged);
            testCase.verifyEmpty(r2.refusals);
            testCase.verifyEqual(r2.outcomes.unchanged, 2);
            testCase.verifyEqual({r2.per_row.id}, {r.per_row.id});
            testCase.verifyEmpty(w2.adds);
        end

        function testInputsFromTwoEpochsTakeTheirSharedTime(testCase)
            % inputs whose times differ: the shared time of the epochs they
            % come from, with no reading, "happens during", by the id
            % migration gives it (did2.convert.resolveCalculationTimes
            % duringEpochs: a pure function of the sorted epoch ids)
            [o1, o2] = testCase.seedInputs();
            want = did2.convert.contentId('epochs during', ...
                struct('base', struct('id', strjoin(sort(testCase.Epochs), '|'))));
            rows = [sheet('main', calcCols(), {'both', 'mouse_0001', 24.1, 'gram', o1}), ...
                    sheet('input_id', {'@row', '@index', 'input_id'}, {'both', 2, o2})];
            [r, w] = testCase.plan(part('calcs', rateCalc(), rows), 'StagedBindings', calcBinding());
            testCase.verifyEmpty(r.refusals);
            c = byId(w, r.per_row(1).id);
            testCase.verifyEqual(edgesOf(c, 'input_id'), {o1, o2}, 'its inputs, in order');
            testCase.verifyEqual(edgesOf(c, 'time_reference_id'), {want}, 'the shared time, migration''s id');
            testCase.verifyEmpty(edgesOf(c, 'frame_id'), 'not framed inline');
            testCase.verifyFalse(isfield(c, 'time_reference') && ~isempty(c.time_reference), 'no inline time');
            % the row writes the time, a second document listed with it
            testCase.verifyEqual(r.per_row(1).documents, {r.per_row(1).id, want});
            t = byId(w, want);
            testCase.verifyEqual(t.document_class.class_name, 'time_reference');
            testCase.verifyEqual(sort(edgesOf(t, 'frame_id')), sort(testCase.Epochs), 'framed by both epochs');
            testCase.verifyEqual(t.origin_relation.node, 'RO:0002092');
            testCase.verifyFalse(isfield(t, 'value'), 'no reading on a time of several epochs');
            % two calculations of one call that need the time: written once
            two = [sheet('main', calcCols(), {'ab', 'mouse_0001', 24.1, 'gram', o1; ...
                                               'ba', 'mouse_0001', 24.1, 'gram', o2}), ...
                   sheet('input_id', {'@row', '@index', 'input_id'}, {'ab', 2, o2; 'ba', 2, o1})];
            [r2, w2] = testCase.plan(part('calcs', rateCalc(), two), 'StagedBindings', calcBinding());
            testCase.verifyEmpty(r2.refusals);
            testCase.verifyNotEqual(r2.per_row(1).id, r2.per_row(2).id, 'the other order: another calculation');
            for k = 1:2
                testCase.verifyEqual(edgesOf(byId(w2, r2.per_row(k).id), 'time_reference_id'), {want});
            end
            testCase.verifyEqual(nnz(cellfun(@(b) strcmp(b.id, want), w2.adds)), 1, 'the time is written once');
            testCase.verifyNumElements(w2.adds, 3, 'two calculations and their time');
            % once stored, the time is found by its id: a re-run writes nothing
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w2);
            [r3, w3] = testCase.plan(part('calcs', rateCalc(), two), 'StagedBindings', calcBinding());
            testCase.verifyEmpty(r3.refusals);
            testCase.verifyEqual(r3.outcomes.unchanged, 2);
            testCase.verifyEmpty(w3.adds);
        end

        function testAStructFormRepeatableEdgeIsItsListSheet(testCase)
            % the struct form names a repeatable edge's targets in the field
            % named as the edge (ndi.v2.writer.readInput): a cellstr, or a
            % struct array of entries, is the edge's list sheet, one row
            % per target, and writes the calculation the sheets write
            [o1, o2] = testCase.seedInputs();
            sheets = [sheet('main', calcCols(), {'both', 'mouse_0001', 24.1, 'gram', o1}), ...
                      sheet('input_id', {'@row', '@index', 'input_id'}, {'both', 2, o2})];
            [r0, ~] = testCase.plan(part('calcs', rateCalc(), sheets), 'StagedBindings', calcBinding());
            testCase.assertEmpty(r0.refusals);
            mass = struct('source_numeric', 24.1, 'source_unit', struct('name', 'gram'));
            forms = {{o1, o2}, struct('input_id', {o1, o2})};
            for k = 1:numel(forms)
                S = struct('at_row', 'both', 'entity', 'mouse_0001', 'mass', mass, ...
                    'input_id', {forms{k}});
                sh = ndi.v2.writer.readInput(S, [], rateCalc());
                testCase.verifyEqual({sh.name}, {'main', 'input_id'});
                testCase.verifyFalse(any(strcmp(sh(1).columns, 'input_id')));
                testCase.verifyEqual(sh(2).cells, {'both', 1, o1; 'both', 2, o2}, ...
                    'one row per target, in order');
                [r, w] = testCase.plan(part('calcs', rateCalc(), sh), 'StagedBindings', calcBinding());
                testCase.verifyEmpty(r.refusals);
                testCase.verifyEqual(r.per_row(1).id, r0.per_row(1).id, 'the calculation the sheets write');
                testCase.verifyEqual(edgesOf(byId(w, r.per_row(1).id), 'input_id'), {o1, o2}, ...
                    'its inputs, in order');
            end
            % one id is the main sheet's cell
            S = struct('at_row', 'one', 'entity', 'mouse_0001', 'mass', mass, 'input_id', o1);
            sh = ndi.v2.writer.readInput(S, [], rateCalc());
            testCase.verifyNumElements(sh, 1);
            testCase.verifyEqual(sh(1).cells{strcmp(sh(1).columns, 'input_id')}, o1);
        end

        function testTwoReadingsOfOneEpochTakeTheEpochsTime(testCase)
            % inputs at two readings of one epoch: "during the epoch", the
            % id did2.convert.epochDuringTime gives that epoch's time
            [o1, ~, ~, ~, o3] = testCase.seedInputs();
            want = did2.convert.contentId('epoch during', struct('base', struct('id', testCase.Epochs{1})));
            rows = [sheet('main', calcCols(), {'c13', 'mouse_0001', 24.1, 'gram', o1}), ...
                    sheet('input_id', {'@row', '@index', 'input_id'}, {'c13', 2, o3})];
            [r, w] = testCase.plan(part('calcs', rateCalc(), rows), 'StagedBindings', calcBinding());
            testCase.verifyEmpty(r.refusals);
            c = byId(w, r.per_row(1).id);
            testCase.verifyEqual(edgesOf(c, 'time_reference_id'), {want});
            testCase.verifyEqual(edgesOf(byId(w, want), 'frame_id'), testCase.Epochs(1));
        end

        function testAnInlineTimeIsTakenWithItsFrame(testCase)
            % an input timed inline (framed by t00001 of day_2, no reading):
            % the calculation takes the same inline time and frame
            obs = bodyWeight();
            [r, w] = testCase.plan(part('weights', obs, sheet('main', {'@row', 'entity', ...
                'mass.source_numeric', 'mass.source_unit.name', 'frame', 'frame_session'}, ...
                {'w1', 'mouse_0001', 24.1, 'gram', 't00001', 'day_2'})));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            o = r.per_row(1).id;
            [r, w] = testCase.plan(part('calcs', rateCalc(), sheet('main', calcCols(), ...
                {'c1', 'mouse_0001', 24.1, 'gram', o})), 'StagedBindings', calcBinding());
            testCase.verifyEmpty(r.refusals);
            c = byId(w, r.per_row(1).id);
            testCase.verifyEqual(edgesOf(c, 'frame_id'), testCase.Epochs(2));
            testCase.verifyEmpty(edgesOf(c, 'time_reference_id'));
        end

        function testAGivenTimeIsKept(testCase)
            [o1] = testCase.seedInputs();
            cols = [calcCols(), {'frame', 'frame_session'}];
            [r, w] = testCase.plan(part('calcs', rateCalc(), sheet('main', cols, ...
                {'c1', 'mouse_0001', 24.1, 'gram', o1, 't00001', 'day_2'})), 'StagedBindings', calcBinding());
            testCase.verifyEmpty(r.refusals);
            c = byId(w, r.per_row(1).id);
            testCase.verifyEqual(edgesOf(c, 'frame_id'), testCase.Epochs(2), 'the row''s own time');
            testCase.verifyEmpty(edgesOf(c, 'time_reference_id'), 'not its input''s');
        end

        function testNoDataExtentIsRefused(testCase)
            [o1] = testCase.seedInputs();
            % an input timed by its session, beside one timed in an epoch:
            % their times differ and not every one is framed by an epoch
            obs = bodyWeight();
            [r, w] = testCase.plan(part('weights', obs, sheet('main', {'@row', 'entity', ...
                'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
                {'d1', 'mouse_0001', 24.0, 'gram', 'day_1'})));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            daily = r.per_row(1).id;
            rows = [sheet('main', calcCols(), {'mix', 'mouse_0001', 24.1, 'gram', o1}), ...
                    sheet('input_id', {'@row', '@index', 'input_id'}, {'mix', 2, daily})];
            cases = {'inputs framed by an epoch and by a session', 'no inputs and no time'};
            fprintf('refused cases checked: %d\n', numel(cases));
            r = testCase.plan(part('calcs', rateCalc(), rows), 'StagedBindings', calcBinding());
            testCase.verifyEqual(r.outcomes.refused, 1, cases{1});
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'no data extent', cases{1});
            testCase.verifySubstring(r.refusals(1).sentence, 'not a recording epoch');
            none = sheet('main', {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name'}, ...
                {'n1', 'mouse_0001', 24.1, 'gram'});
            r = testCase.plan(part('calcs', rateCalc(), none), 'StagedBindings', calcBinding());
            testCase.verifyEqual(r.outcomes.refused, 1, cases{2});
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'no data extent', cases{2});
            testCase.verifyEqual(r.refusals(1).column, 'input_id', cases{2});
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end

        function [o1, o2, t1, t2, o3] = seedInputs(testCase)
            % three shared times, 0-30 s of t00001 of day_1, 0-60 s of
            % t00001 of day_2 and 30-60 s of t00001 of day_1, and a body
            % weight observation timed by each
            tr = ndi.v2.writer.kindSpec('time_reference');
            [r, w] = testCase.plan(part('times', tr, sheet('main', {'@row', 'frame', 'frame_session', ...
                'origin_relation.name', 'value.start.seconds', 'value.end.seconds'}, ...
                {'t1', 't00001', 'day_1', 'happens during', 0, 30; ...
                 't2', 't00001', 'day_2', 'happens during', 0, 60; ...
                 't3', 't00001', 'day_1', 'happens during', 30, 60})));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            t1 = r.per_row(1).id;
            t2 = r.per_row(2).id;
            t3 = r.per_row(3).id;
            testCase.assertEqual(edgeOf(testCase.Store(t1), 'frame_id'), testCase.Epochs{1});
            testCase.assertEqual(edgeOf(testCase.Store(t2), 'frame_id'), testCase.Epochs{2});
            [r, w] = testCase.plan(part('weights', bodyWeight(), sheet('main', {'@row', 'entity', ...
                'mass.source_numeric', 'mass.source_unit.name', 'time_reference_id'}, ...
                {'o1', 'mouse_0001', 24.1, 'gram', t1; 'o2', 'mouse_0001', 24.3, 'gram', t2; ...
                 'o3', 'mouse_0001', 24.2, 'gram', t3})));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            o1 = r.per_row(1).id;
            o2 = r.per_row(2).id;
            o3 = r.per_row(3).id;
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
    end
end

function p = epochTable()
% epochs from a table: t00001 in day_1 and in day_2
p = part('epochs', ndi.v2.writer.kindSpec('entity', 'recording epoch'), ...
    sheet('main', {'@row', 'local_identifier', 'session'}, {'e1', 't00001', 'day_1'; 'e2', 't00001', 'day_2'}));
end

function spec = bodyWeight()
spec = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
    struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
end

function spec = rateCalc()
% a calculation of the body weight from the observations it names (the
% fake registry's one bound quantity; staged for the calculation class)
spec = ndi.v2.writer.kindSpec('statement', 'calculation', 'mass', 'Variable', ...
    struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
end

function s = calcBinding()
s = struct('variable', 'Body Weight', 'class', 'calculation');
end

function c = calcCols()
c = {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'input_id'};
end

function b = byId(w, id)
b = w.adds{cellfun(@(x) strcmp(x.id, id), w.adds)};
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end

function id = edgeOf(b, name)
id = '';
ids = edgesOf(b, name);
if ~isempty(ids)
    id = ids{1};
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
