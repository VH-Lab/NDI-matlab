classdef TestWriterPValueCalculation < matlab.unittest.TestCase
%TESTWRITERPVALUECALCULATION A p-value is its own calculation row, its inputs the statements compared.
%
%   [a value carries its statistics] (Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1500):
%   "A test result (a p-value) is not a statistic of one value: it is its
%   own `calculation`, inputs = the statements compared, method = the test,
%   value = the p-value, test statistic and degrees of freedom in its
%   `statistics`." The writer writes it as a calculation row keyed as every
%   calculation is ([a calculation key includes its inputs and parameters],
%   [calculation inputs are ordered], Jess Haley, 2026-12-27): its
%   `input_id` names the compared statements, here two mean body weights
%   written by the same call, by the ids the preview gives them. The
%   calculation is planned after the statements it names whatever the part
%   order (ndi.v2.writer.plan).
%
%   The p-value's value kind and its terms are this test's own: the
%   decision names neither, and the term registry holds no p-value, test
%   statistic or degrees-of-freedom term yet. The value is a `fraction`
%   cell (a number with no unit) and the terms are test-only EMPTY:99991xx
%   nodes; neither is a choice of the schema.
%
%   Plans against ndi.unittest.v2.writer.fakeContext, its registry widened
%   by the terms the rows name. Filtered when did2.build or a v2 schema
%   whose fraction cell declares `statistics` is missing.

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
            spec = pValue();
            testCase.assumeTrue(any(strcmp({spec.lists.name}, 'fraction.statistics')), ...
                'the loaded fraction class declares no `statistics`');
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
            base = testCase.Ctx.terms;
            testCase.Ctx.terms = @(t) withTestTerms(base, t);
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = testCase.plan([part('sessions', ses, sheet('main', {'local_identifier'}, {'session_2026_12_01'})), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'; 'mouse_0002'}))]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end
    end

    methods (Test)
        function testAPValueIsACalculationOfTheStatementsCompared(testCase)
            % the means' ids, as a preview of them gives them
            r0 = testCase.plan(part('means', bodyWeight(), twoMeans()));
            testCase.assertEmpty(r0.refusals);
            testCase.assertEqual(r0.outcomes.create, 2);
            a = r0.per_row(1).id;
            b = r0.per_row(2).id;
            orders = {'p-values first', 'means first'};
            fprintf('part orders checked: %d\n', numel(orders));
            ids = cell(1, numel(orders));
            for k = 1:numel(orders)
                pv = part('pvalues', pValue(), tTest(a, b, 'EMPTY:9999105'));
                means = part('means', bodyWeight(), twoMeans());
                if k == 1
                    parts = [pv, means];
                else
                    parts = [means, pv];
                end
                [r, w] = testCase.plan(parts);
                testCase.verifyEmpty(r.refusals, ['the calculation finds the statements the call writes: ' orders{k}]);
                testCase.verifyEqual(r.outcomes.create, 3, orders{k});
                calc = w.adds(cellfun(@(x) strcmp(x.document_class.class_name, 'calculation'), w.adds));
                testCase.assertNumElements(calc, 1, orders{k});
                c = calc{1};
                ids{k} = c.id;
                testCase.verifyEqual(edgesOf(c, 'input_id'), {a, b}, ['inputs = the statements compared, in order: ' orders{k}]);
                testCase.verifyEqual(c.fraction.fraction, 0.012, 'AbsTol', 1e-12, 'value = the p-value');
                testCase.verifyEqual(c.method.term.node, 'EMPTY:9999105', 'method = the test');
                s = c.fraction.statistics;
                testCase.assertNumElements(s, 2, 'the test statistic and the degrees of freedom');
                testCase.verifyEqual({s(1).variable.node, s(2).variable.node}, {'EMPTY:9999103', 'EMPTY:9999104'});
                testCase.verifyEqual(s(1).numeric, 2.71, 'AbsTol', 1e-12);
                testCase.verifyEqual(s(2).numeric, 13.6, 'AbsTol', 1e-12, 'a Welch degrees of freedom is not whole');
                testCase.verifyTrue(~isfield(s, 'unit') || all(arrayfun(@(e) isempty(e.unit) || ...
                    (isstruct(e.unit) && isempty(e.unit.node)), s)), 'unitless statistics carry no unit');
            end
            testCase.verifyEqual(ids{2}, ids{1}, 'one calculation, whatever the part order');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan([part('pvalues', pValue(), tTest(a, b, 'EMPTY:9999105')), ...
                part('means', bodyWeight(), twoMeans())]);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.unchanged, 3, 'a re-run is unchanged');
        end

        function testAnotherTestOrTheOtherOrderIsAnotherCalculation(testCase)
            % keyed as every calculation: its inputs in order and its method
            r0 = testCase.plan(part('means', bodyWeight(), twoMeans()));
            testCase.assertEmpty(r0.refusals);
            a = r0.per_row(1).id;
            b = r0.per_row(2).id;
            rows = [tTest(a, b, 'EMPTY:9999105'), tTest(b, a, 'EMPTY:9999105'), tTest(a, b, 'EMPTY:9999106')];
            rows = mergeSheets(rows, {'p1', 'p2', 'p3'});
            [r, w] = testCase.plan([part('pvalues', pValue(), rows), part('means', bodyWeight(), twoMeans())]);
            testCase.verifyEmpty(r.refusals, 'three keys, no duplicate');
            calc = w.adds(cellfun(@(x) strcmp(x.document_class.class_name, 'calculation'), w.adds));
            testCase.verifyNumElements(calc, 3, 'swapped inputs, or another test: another calculation');
            testCase.verifyNumElements(unique(cellfun(@(x) x.id, calc, 'UniformOutput', false)), 3);
        end

        function testAPValueNamingNoStatementIsRefused(testCase)
            r0 = testCase.plan(part('means', bodyWeight(), twoMeans()));
            a = r0.per_row(1).id;
            missing = '0123456789abcdef_0000000000000fff';
            r = testCase.plan([part('pvalues', pValue(), tTest(a, missing, 'EMPTY:9999105')), ...
                part('means', bodyWeight(), twoMeans())]);
            testCase.verifyEqual(r.outcomes.refused, 1, 'the p-value row is refused');
            testCase.verifyEqual(r.outcomes.create, 2, 'the means plan as before');
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'unresolved');
            testCase.verifyEqual(r.refusals(1).column, 'input_id');
            testCase.verifyEqual(r.refusals(1).value, missing);
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end
    end
end

function spec = bodyWeight()
spec = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
    struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
end

function spec = pValue()
% a test-only p-value variable; the value kind is this test's (see the help)
spec = ndi.v2.writer.kindSpec('statement', 'calculation', 'fraction', 'Variable', ...
    struct('node', 'EMPTY:9999101', 'name', 'p-value (test term)'));
end

function s = twoMeans()
% the mean body weights of mouse_0001 and mouse_0002, each with its SD and n
s = [sheet('main', {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame', ...
        'mass.aggregate.name'}, ...
        {'m1', 'mouse_0001', 24.1, 'gram', 'session_2026_12_01', 'Arithmetic Mean'; ...
         'm2', 'mouse_0002', 22.3, 'gram', 'session_2026_12_01', 'Arithmetic Mean'}), ...
     sheet('mass.statistics', {'@row', '@index', 'variable.node', 'numeric', 'unit.name', 'count'}, ...
        {'m1', 1, 'STATO:0000237', 1.3, 'gram', []; 'm1', 2, 'STATO:0000088', [], '', 8; ...
         'm2', 1, 'STATO:0000237', 1.1, 'gram', []; 'm2', 2, 'STATO:0000088', [], '', 8})];
end

function s = tTest(a, b, method)
% the p-value of a test (METHOD) comparing statements A and B, about the
% session they were measured in: t = 2.71 on 13.6 degrees of freedom
s = [sheet('main', {'@row', 'entity', 'fraction.fraction', 'method.term.node', 'input_id'}, ...
        {'p1', 'session_2026_12_01', 0.012, method, a}), ...
     sheet('input_id', {'@row', '@index', 'input_id'}, {'p1', 2, b}), ...
     sheet('fraction.statistics', {'@row', '@index', 'variable.node', 'numeric'}, ...
        {'p1', 1, 'EMPTY:9999103', 2.71; 'p1', 2, 'EMPTY:9999104', 13.6})];
end

function out = mergeSheets(sets, labels)
% several one-row tTest sets as one set of sheets, row k labelled LABELS{k}
out = sets(1:3);
for k = 1:3
    out(k).cells = cell(0, numel(out(k).columns));
end
for s = 1:numel(labels)
    for k = 1:3
        c = sets(3 * (s - 1) + k).cells;
        c(:, 1) = {labels{s}};
        out(k).cells = [out(k).cells; c];
    end
end
end

function ids = edgesOf(b, name)
d = b.depends_on;
if iscell(d)
    d = [d{:}];
end
ids = {d(strcmp({d.name}, name)).document_id};
end

function [ok, t, why] = withTestTerms(base, t)
% the fake registry, the statistic terms the means name, and this test's
% own terms (EMPTY:99991xx: test-only, no registry row)
[ok, filled, why] = base(t);
if ok
    t = filled;
    return;
end
reg = {'STATO:0000237', 'standard deviation'; 'STATO:0000088', 'study group population size'; ...
    'NCIT:C53319', 'Arithmetic Mean'; ...
    'EMPTY:9999103', 't statistic (test term)'; 'EMPTY:9999104', 'degrees of freedom (test term)'; ...
    'EMPTY:9999105', 'two-sample t-test (test term)'; 'EMPTY:9999106', 'rank-sum test (test term)'};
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
