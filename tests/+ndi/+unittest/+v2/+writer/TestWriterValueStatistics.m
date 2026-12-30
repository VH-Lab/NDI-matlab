classdef TestWriterValueStatistics < matlab.unittest.TestCase
%TESTWRITERVALUESTATISTICS A value's aggregate and statistics, through the v2 writer.
%
%   [a value carries its statistics] (Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1500):
%   every quantity value kind's cell has an optional `aggregate` (a term:
%   what the value is, mean, median, maximum, ...; absent = a single
%   measurement), part of the statement's key, and an optional `statistics`
%   list (what is reported alongside the value: standard deviation, sample
%   size, ...), each entry in the shared entry shape. The writer's template
%   takes `aggregate` as two main columns and `statistics` as the list sheet
%   `<cell>.statistics` (ndi.v2.writer.columns); ndi.v2.writer.plan keys
%   the aggregate (keyOf) and compares the statistics as content.
%
%   The cases: a mean ± SD is one statement with its aggregate and one
%   statistics entry, and a re-run is unchanged; a changed SD is a new
%   version of the same statement, the preview naming what changed; a
%   mean and a median of the same thing are two statements, and a single
%   measurement a third; a `time` value declares an aggregate too
%   ([a time can carry its statistics]), so its template has the column.
%
%   Plans against ndi.unittest.v2.writer.fakeContext, whose term registry
%   is widened here by the statistic terms the rows name (did-schema main
%   schemas/registry/did_v2_term_registry.json). Filtered when did2.build or
%   a v2 schema whose mass cell declares `aggregate` is missing.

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
            spec = ndi.v2.writer.kindSpec('statement', 'observation', 'mass');
            testCase.assumeTrue(any(strcmp({spec.main.path}, 'mass.aggregate.node')), ...
                'the loaded mass class declares no `aggregate` (did-schema #679 not loaded)');
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
            base = testCase.Ctx.terms;
            testCase.Ctx.terms = @(t) withStatisticTerms(base, t);
            testCase.seedMiceAndSession();
        end
    end

    methods (Test)
        function testTheTemplateHasAggregateAndStatisticsColumns(testCase)
            spec = bodyWeight();
            cols = {spec.main.path};
            testCase.verifyTrue(any(strcmp(cols, 'mass.aggregate.node')));
            testCase.verifyTrue(any(strcmp(cols, 'mass.aggregate.name')));
            agg = spec.main(strcmp(cols, 'mass.aggregate.node'));
            testCase.verifyFalse(agg.required, 'absent = a single measurement');
            testCase.verifyTrue(any(strcmp({agg.allowed.node}, 'NCIT:C53319')), 'mean is on its list');
            testCase.verifyTrue(any(strcmp({agg.allowed.node}, 'NCIT:C28007')), 'median is on its list');
            testCase.verifyFalse(any(strncmp(cols, 'mass.statistics', 15)), ...
                'statistics are a list: a second sheet, not main columns');
            li = find(strcmp({spec.lists.name}, 'mass.statistics'), 1);
            testCase.assertNotEmpty(li, 'mass.statistics is a list sheet');
            testCase.verifyEqual(spec.lists(li).parent, 'main');
            lc = {spec.lists(li).columns.path};
            testCase.verifyEqual(lc(1:2), {'@row', '@index'});
            for c = {'variable.node', 'variable.name', 'numeric', 'unit.node', 'unit.name', 'count'}
                testCase.verifyTrue(any(strcmp(lc, c{1})), [c{1} ' is a column of the entry']);
            end
            v = spec.lists(li).columns(strcmp(lc, 'variable.node'));
            testCase.verifyTrue(v.required, 'an entry names its statistic');
            n = spec.lists(li).columns(strcmp(lc, 'count'));
            testCase.verifyEqual(n.type, 'integer array', ...
                'a count is one cell (one per position of a series), not a sheet inside a sheet');
            testCase.verifyFalse(any(strcmp({spec.lists.name}, 'mass.statistics.count')));
        end

        function testAMeanAndItsSDAreOneStatement(testCase)
            spec = bodyWeight();
            [main, stats] = meanAndSD(1.3);
            [r, w] = testCase.plan(part('statements', spec, [main stats]));
            testCase.verifyEqual(r.rows(1).rows, 1, 'denominator first');
            testCase.verifyEqual(r.rows(2).sheet, 'mass.statistics');
            testCase.verifyEqual(r.rows(2).rows, 1);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 1, 'the mean and its SD are one statement');
            testCase.assertNumElements(w.adds, 1);
            b = w.adds{1};
            testCase.verifyEqual(b.mass.grams, 24.1, 'AbsTol', 1e-12);
            testCase.verifyEqual(b.mass.aggregate.node, 'NCIT:C53319', 'the aggregate, by name to node');
            testCase.verifyEqual(b.mass.aggregate.name, 'Arithmetic Mean');
            testCase.assertNumElements(b.mass.statistics, 1, 'one statistics entry');
            e = b.mass.statistics(1);
            testCase.verifyEqual(e.variable.node, 'STATO:0000237');
            testCase.verifyEqual(e.variable.name, 'standard deviation', 'the other half from the registry');
            testCase.verifyEqual(e.numeric, 1.3);
            testCase.verifyEqual(e.unit.node, 'om:gram');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % a re-run is unchanged
            [r, w] = testCase.plan(part('statements', spec, [main stats]));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'a re-run never duplicates');
            testCase.verifyEqual(r.outcomes.create, 0);
            testCase.verifyEmpty(w.adds);
            testCase.verifyEmpty(w.updates);
        end

        function testAChangedSDIsANewVersionOfTheSameStatement(testCase)
            spec = bodyWeight();
            [main, stats] = meanAndSD(1.3);
            [r, w] = testCase.plan(part('statements', spec, [main stats]));
            testCase.assertEmpty(r.refusals);
            id = r.per_row(1).id;
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [~, stats2] = meanAndSD(1.4);
            r = testCase.plan(part('statements', spec, [main stats2]));
            testCase.verifyEqual(r.refusals(1).code, 'no reason', 'a new version needs a reason');
            [r, w] = testCase.plan(part('statements', spec, [main stats2]), 'Reason', 'SD recomputed');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual([r.outcomes.create r.outcomes.new_version], [0 1], ...
                'the statistics are content, not key');
            testCase.verifyEqual(r.per_row(1).id, id, 'the same statement');
            testCase.verifyTrue(any(strcmp({r.per_row(1).changed.path}, 'mass.statistics.numeric')), ...
                'the preview names the changed statistic');
            c = r.per_row(1).changed(strcmp({r.per_row(1).changed.path}, 'mass.statistics.numeric'));
            testCase.verifyEqual(c.old, '1.3');
            testCase.verifyEqual(c.new, '1.4');
            testCase.assertNumElements(w.updates, 1);
            testCase.verifyEqual(w.updates(1).doc.mass.statistics(1).numeric, 1.4);
        end

        function testAMeanAndAMedianAreTwoStatements(testCase)
            spec = bodyWeight();
            cols = {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame', ...
                'mass.aggregate.name'};
            main = sheet('main', cols, ...
                {'w1', 'mouse_0001', 24.1, 'gram', 'session_2026_12_01', 'Arithmetic Mean'; ...
                 'w2', 'mouse_0001', 23.8, 'gram', 'session_2026_12_01', 'Median'});
            stats = sheet('mass.statistics', {'@row', '@index', 'variable.node', 'count'}, ...
                {'w1', 1, 'STATO:0000088', 8; 'w2', 1, 'STATO:0000088', '8'});
            [r, w] = testCase.plan(part('statements', spec, [main stats]));
            testCase.verifyEqual(r.rows(1).rows, 2, 'denominator first');
            testCase.verifyEmpty(r.refusals, 'two aggregates of one thing are not duplicates');
            testCase.verifyEqual(r.outcomes.create, 2, 'a mean and a median are two statements');
            testCase.assertNumElements(r.per_row, 2);
            testCase.verifyNotEqual(r.per_row(1).id, r.per_row(2).id);
            testCase.verifyEqual(w.adds{1}.mass.aggregate.node, 'NCIT:C53319');
            testCase.verifyEqual(w.adds{2}.mass.aggregate.node, 'NCIT:C28007');
            testCase.verifyEqual(w.adds{1}.mass.statistics.count, 8, 'a sample size is a count');
            testCase.verifyEqual(w.adds{2}.mass.statistics.count, 8, 'a count given as text');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % a re-run finds each by its own key
            r = testCase.plan(part('statements', spec, [main stats]));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.unchanged, 2);
            % the same thing with no aggregate (a single measurement) is a third
            single = sheet('main', cols(1:5), {'w3', 'mouse_0001', 24.0, 'gram', 'session_2026_12_01'});
            [r, w] = testCase.plan(part('statements', spec, single));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 1, 'a single measurement is not the mean');
            testCase.verifyFalse(isfield(w.adds{1}.mass, 'aggregate'), 'no aggregate is written');
            % two means of one thing in one call are one key: both refused
            main.cells{2, 6} = 'Arithmetic Mean';
            r = testCase.plan(part('statements', spec, [main stats]));
            testCase.verifyEqual(r.outcomes.refused, 2);
            testCase.verifyEqual(unique({r.refusals.code}), {'duplicate'});
        end

        function testACountMustBeWholeNumbers(testCase)
            spec = bodyWeight();
            [main, ~] = meanAndSD(1.3);
            stats = sheet('mass.statistics', {'@row', '@index', 'variable.node', 'count'}, ...
                {'w1', 1, 'STATO:0000088', '[8, 7.5]'});
            [r, w] = testCase.plan(part('statements', spec, [main stats]));
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'wrong type');
            testCase.verifyEqual(r.refusals(1).sheet, 'mass.statistics');
            testCase.verifyEqual(r.refusals(1).column, 'count');
            testCase.verifyEmpty(w.adds, 'a call with a refusal writes nothing');
        end

        function testATimeValueHasAnAggregateColumn(testCase)
            % `time` declares aggregate and statistics (did-schema #698,
            % [a time can carry its statistics], Jess Haley 2026-12-29): the
            % template has the aggregate column and the statistics list, and
            % a row giving an aggregate is not refused as an unknown column.
            % (This test said the opposite while #679 gave them to the
            % quantity kinds only.)
            spec = ndi.v2.writer.kindSpec('statement', 'observation', 'time');
            cols = {spec.main.path};
            testCase.assertTrue(any(strcmp(cols, 'time.seconds')), 'the time cell is in the template');
            testCase.verifyTrue(any(strcmp(cols, 'time.aggregate.node')), 'time declares an aggregate');
            testCase.verifyTrue(any(strcmp(cols, 'time.aggregate.name')));
            testCase.verifyTrue(any(strcmp({spec.lists.name}, 'time.statistics')), ...
                'and statistics');
            main = sheet('main', {'@row', 'entity', 'variable.name', 'time.seconds', 'frame', ...
                'time.aggregate.name'}, ...
                {'t1', 'mouse_0001', 'Body Weight', 2, 'session_2026_12_01', 'Arithmetic Mean'});
            r = testCase.plan(part('statements', spec, main));
            if isempty(r.refusals)
                hit = false;
            else
                hit = any(strcmp({r.refusals.code}, 'unknown column') & ...
                    strcmp({r.refusals.column}, 'time.aggregate.name'));
            end
            testCase.verifyFalse(hit, 'the aggregate column is declared, not refused');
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

function spec = bodyWeight()
spec = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
    struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
end

function [main, stats] = meanAndSD(sd)
% mouse_0001's mean body weight, 24.1 g, with its standard deviation SD g
main = sheet('main', {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame', ...
    'mass.aggregate.name'}, {'w1', 'mouse_0001', 24.1, 'gram', 'session_2026_12_01', 'Arithmetic Mean'});
stats = sheet('mass.statistics', {'@row', '@index', 'variable.node', 'numeric', 'unit.name'}, ...
    {'w1', 1, 'STATO:0000237', sd, 'gram'});
end

function [ok, t, why] = withStatisticTerms(base, t)
% the fake registry, and the statistic terms the rows name (did-schema main
% schemas/registry/did_v2_term_registry.json)
[ok, filled, why] = base(t);
if ok
    t = filled;
    return;
end
reg = {'STATO:0000237', 'standard deviation'; 'STATO:0000037', 'standard error of the mean'; ...
    'STATO:0000088', 'study group population size'};
node = strtrim(char(t.node));
name = strtrim(char(t.name));
if ~isempty(node)
    at = find(strcmp(reg(:, 1), node), 1);
else
    at = find(strcmp(reg(:, 2), name), 1);
end
if isempty(at) || (~isempty(node) && ~isempty(name) && ~strcmp(name, reg{at, 2}))
    return;
end
t = struct('node', reg{at, 1}, 'name', reg{at, 2});
ok = true;
why = '';
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
