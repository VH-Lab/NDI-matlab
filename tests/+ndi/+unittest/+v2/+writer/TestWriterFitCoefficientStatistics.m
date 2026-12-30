classdef TestWriterFitCoefficientStatistics < matlab.unittest.TestCase
%TESTWRITERFITCOEFFICIENTSTATISTICS A fit coefficient carries its statistics: a list inside a list.
%
%   [a value carries its statistics] (Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1500):
%   "Fit coefficients take the same `statistics` (settling the
%   standard-error part of [fit coefficients carry their uncertainty])".
%   did-schema value/model_fit.json declares `coefficients.statistics`,
%   "each entry is the shape of a quantity value's `statistics` entry,
%   `variable` the statistic's term and `unit` its own"; [a confidence
%   interval is two entries] (Jess Haley, 2026-12-29) holds for it too.
%
%   The coefficients are the list sheet `model_fit.coefficients`; their
%   statistics are the sheet `model_fit.coefficients.statistics`, whose
%   `@row` is the number of a row of the coefficients sheet, counted from 1
%   (did-schema docs/plans/did_v2_writer_spec.md section 9.3: "A list
%   inside a list entry (rare) gets its own sheet with `@row` pointing at
%   the outer sheet's row"), and whose `@index` is the entry's position in
%   that coefficient's list. Each entry given as source_numeric +
%   source_unit converts on its own unit (did2.convert.toCanonical with no
%   value kind: the unit's canonical unit); a count is not converted; an
%   entry given as numeric is kept. The struct form carries the same list
%   in place (ndi.v2.writer.structToSheets / sheetsToStruct).
%
%   The fit's variable and model are test-only terms (EMPTY:99991xx).
%   Plans against ndi.unittest.v2.writer.fakeContext, its registry widened
%   by the terms the rows name. Filtered when did2.build or a v2 schema
%   whose model_fit declares `coefficients.statistics` is missing.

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
            spec = growthFit();
            testCase.assumeTrue(any(strcmp({spec.lists.name}, 'model_fit.coefficients.statistics')), ...
                'the loaded model_fit declares no `coefficients.statistics`');
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
            base = testCase.Ctx.terms;
            testCase.Ctx.terms = @(t) withTestTerms(base, t);
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            % the fit is timed by the session its data were measured in: a
            % calculation with no inputs gives its time ([a calculation's
            % time is its data's extent], Jess Haley, 2026-12-27)
            [r, w] = testCase.plan([part('sessions', ses, sheet('main', {'local_identifier'}, {'session_2026_12_01'})), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'}))]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end
    end

    methods (Test)
        function testTheTemplateHasTheCoefficientStatisticsSheet(testCase)
            spec = growthFit();
            at = strcmp({spec.lists.name}, 'model_fit.coefficients.statistics');
            testCase.assertEqual(nnz(at), 1);
            testCase.verifyEqual(spec.lists(at).parent, 'model_fit.coefficients', ...
                'a list inside each coefficient');
            cols = {spec.lists(at).columns.path};
            for c = {'variable.node', 'variable.name', 'numeric', 'unit.name', 'source_numeric', ...
                    'source_unit.name', 'count'}
                testCase.verifyTrue(any(strcmp(cols, c{1})), [c{1} ' is a column of the entry']);
            end
            [~, info] = ndi.v2.writer.template(spec);
            names = {info.sheets.name};
            testCase.verifyTrue(any(strcmp(names, 'model_fit.coefficients.statistics')), ...
                'the template lists the sheet');
        end

        function testACoefficientCarriesItsStatistics(testCase)
            [r, w] = testCase.plan(part('fits', growthFit(), fitSheets(1300)));
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 1, 'one fit statement');
            b = w.adds{1};
            c = b.model_fit.coefficients;
            testCase.assertNumElements(c, 2, 'intercept and slope');
            testCase.verifyEqual({c(1).variable.node, c(2).variable.node}, {'STATO:0000657', 'STATO:0000656'});
            s1 = c(1).statistics;
            testCase.assertNumElements(s1, 4, 'the intercept: its SE, n and interval as two entries');
            testCase.verifyEqual(arrayfun(@(e) e.variable.node, s1, 'UniformOutput', false), ...
                {'STATO:0000037', 'STATO:0000088', 'STATO:0000315', 'STATO:0000314'}, 'in @index order');
            % the SE, given in milligrams, is written in grams, its source kept
            testCase.verifyEqual(s1(1).numeric, 1.3, 'AbsTol', 1e-12);
            testCase.verifyEqual(s1(1).unit.node, 'om:gram');
            testCase.verifyEqual(s1(1).source_numeric, 1300);
            testCase.verifyEqual(s1(1).source_unit.node, 'om:milligram');
            testCase.verifyEqual(s1(2).count, 12, 'n: a count, not converted');
            testCase.verifyEqual([s1(3).numeric s1(4).numeric], [21.5 26.7], 'AbsTol', 1e-12, ...
                'each limit converted on its own unit');
            testCase.verifyEqual(s1(3).unit.node, 'om:gram');
            s2 = c(2).statistics;
            testCase.assertNumElements(s2, 1, 'the slope: its SE only');
            testCase.verifyEqual(s2(1).numeric, 0.05, 'AbsTol', 1e-12, 'a source number with no unit: a unitless statistic');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(part('fits', growthFit(), fitSheets(1300)));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'a re-run is unchanged');
            % a coefficient's statistics are content: a changed SE is a new
            % version of the same fit
            id = r.per_row(1).id;
            r = testCase.plan(part('fits', growthFit(), fitSheets(1400)), 'Reason', 'SE recomputed');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.new_version, 1);
            testCase.verifyEqual(r.per_row(1).id, id);
        end

        function testAnEntryNamesARowOfTheCoefficientsSheet(testCase)
            sh = fitSheets(1300);
            at = strcmp({sh.name}, 'model_fit.coefficients.statistics');
            bad = {3, 'c1', 0};
            fprintf('bad @row values checked: %d\n', numel(bad));
            for k = 1:numel(bad)
                s = sh;
                s(at).cells{1, 1} = bad{k};
                r = testCase.plan(part('fits', growthFit(), s));
                testCase.assertNotEmpty(r.refusals, sprintf('@row %s', mat2str(bad{k})));
                testCase.verifyEqual(r.refusals(1).code, 'unresolved');
                testCase.verifyEqual(r.refusals(1).sheet, 'model_fit.coefficients.statistics');
                testCase.verifyEqual(r.refusals(1).column, '@row');
            end
            % without the coefficients sheet, the statistics belong to nothing
            r = testCase.plan(part('fits', growthFit(), sh(~strcmp({sh.name}, 'model_fit.coefficients'))));
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'unresolved');
            testCase.verifyEqual(r.refusals(1).sheet, 'model_fit.coefficients.statistics');
        end

        function testAnEntryWhoseNumericDisagreesIsRefused(testCase)
            sh = fitSheets(1300);
            at = strcmp({sh.name}, 'model_fit.coefficients.statistics');
            sh(at).columns{end+1} = 'numeric';
            sh(at).cells(:, end+1) = {[]};
            sh(at).cells{1, end} = 1.4;   % 1300 milligram is 1.3 gram
            r = testCase.plan(part('fits', growthFit(), sh));
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'disagree');
            testCase.verifyEqual(r.refusals(1).sheet, 'model_fit.coefficients.statistics');
            sh(at).cells{1, end} = 1.3;
            r = testCase.plan(part('fits', growthFit(), sh));
            testCase.verifyEmpty(r.refusals, 'agreeing numbers are accepted');
        end

        function testTheStructFormCarriesTheList(testCase)
            spec = growthFit();
            S = struct('at_row', 'f1', 'entity', 'mouse_0001', 'frame', 'session_2026_12_01', ...
                'model_fit', struct('coefficients', ...
                struct('variable', {struct('name', 'intercept'), struct('name', 'slope')}, ...
                       'numeric', {24.1, 0.2}, 'unit', {struct('name', 'gram'), struct('name', '')}, ...
                       'statistics', {statsOf({'STATO:0000037', 1300, 'milligram', []; ...
                                               'STATO:0000088', [], '', 12; ...
                                               'STATO:0000315', 21.5, 'gram', []; ...
                                               'STATO:0000314', 26.7, 'gram', []}), ...
                                      statsOf({'STATO:0000037', 0.05, '', []})})));
            sheets = ndi.v2.writer.readInput(S, [], spec);
            at = strcmp({sheets.name}, 'model_fit.coefficients.statistics');
            testCase.assertEqual(nnz(at), 1, 'the statistics have their own sheet');
            rc = strcmp(sheets(at).columns, '@row');
            testCase.verifyEqual(cell2mat(sheets(at).cells(:, rc))', [1 1 1 1 2], ...
                '@row is the coefficient''s row on the coefficients sheet');
            % the struct form round-trips
            back = ndi.v2.writer.sheetsToStruct(sheets);
            bc = back(1).model_fit.coefficients;
            testCase.assertNumElements(bc, 2);
            testCase.assertNumElements(bc(1).statistics, 4);
            testCase.assertNumElements(bc(2).statistics, 1);
            testCase.verifyEqual(bc(1).statistics(1).source_numeric, 1300);
            testCase.verifyEqual(bc(1).statistics(2).count, 12);
            testCase.verifyEqual(bc(2).statistics(1).source_numeric, 0.05);
            % and plans as the sheets do
            [r, w] = testCase.plan(part('fits', spec, sheets));
            testCase.assertEmpty(r.refusals);
            [~, w2] = testCase.plan(part('fits', spec, fitSheets(1300)));
            testCase.verifyEqual(w.adds{1}.id, w2.adds{1}.id, 'one fit, either form');
            testCase.verifyEqual(w.adds{1}.model_fit.coefficients(1).statistics(1).numeric, 1.3, 'AbsTol', 1e-12);
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end
    end
end

function spec = growthFit()
% a straight-line fit of mouse_0001's weight over days (test-only variable)
spec = ndi.v2.writer.kindSpec('statement', 'calculation', 'model_fit', 'Variable', ...
    struct('node', 'EMPTY:9999102', 'name', 'weight growth fit (test term)'));
end

function s = fitSheets(seMilligrams)
% intercept 24.1 g (SE given in mg, n 12, 95% interval [21.5, 26.7] g as
% two entries) and slope 0.2 (SE 0.05, unitless here)
s = [sheet('main', {'@row', 'entity', 'frame', 'model_fit.model.node', 'model_fit.equation'}, ...
        {'f1', 'mouse_0001', 'session_2026_12_01', 'EMPTY:9999107', 'y = b0 + b1*t'}), ...
     sheet('model_fit.coefficients', {'@row', '@index', 'variable.name', 'symbol', 'numeric', 'unit.name'}, ...
        {'f1', 1, 'intercept', 'b0', 24.1, 'gram'; 'f1', 2, 'slope', 'b1', 0.2, ''}), ...
     sheet('model_fit.coefficients.statistics', ...
        {'@row', '@index', 'variable.node', 'source_numeric', 'source_unit.name', 'count'}, ...
        {1, 1, 'STATO:0000037', seMilligrams, 'milligram', []; ...
         1, 2, 'STATO:0000088', [], '', 12; ...
         1, 3, 'STATO:0000315', 21.5, 'gram', []; ...
         1, 4, 'STATO:0000314', 26.7, 'gram', []; ...
         2, 1, 'STATO:0000037', 0.05, '', []})];
end

function s = statsOf(rows)
% statistics entries in the struct form: {variable node, source_numeric,
% source_unit name, count} per row, [] / '' for none (a term left blank
% keeps its columns: a blank cell is not given)
s = struct('variable', {}, 'source_numeric', {}, 'source_unit', {}, 'count', {});
for k = 1:size(rows, 1)
    s(end+1) = struct('variable', struct('node', rows{k, 1}), 'source_numeric', rows{k, 2}, ...
        'source_unit', struct('name', rows{k, 3}), 'count', rows{k, 4}); %#ok<AGROW>
end
end

function [ok, t, why] = withTestTerms(base, t)
% the fake registry, the statistic terms (did-schema main's registry for
% the SE and n; the two limits of [a confidence interval is two entries])
% and this test's own model term (EMPTY:99991xx: test-only)
[ok, filled, why] = base(t);
if ok
    t = filled;
    return;
end
reg = {'STATO:0000037', 'standard error of the mean'; 'STATO:0000088', 'study group population size'; ...
    'STATO:0000315', 'lower confidence limit'; 'STATO:0000314', 'upper confidence limit'; ...
    'EMPTY:9999107', 'straight line model (test term)'};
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
