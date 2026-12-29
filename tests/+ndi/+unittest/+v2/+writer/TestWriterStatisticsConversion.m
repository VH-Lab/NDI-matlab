classdef TestWriterStatisticsConversion < matlab.unittest.TestCase
%TESTWRITERSTATISTICSCONVERSION A value's statistics entries convert on their own unit, like the value.
%
%   [a value carries its statistics] (Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1500):
%   each entry of a quantity value's `statistics` has its own unit,
%   "checked like a condition's". [A confidence interval is two entries]
%   (Jess Haley, 2026-12-29): a lower confidence limit (STATO:0000315) and
%   an upper confidence limit (STATO:0000314), "Each limit is converted on
%   its unit like the value". The writer converts each entry given as
%   source_numeric + source_unit by the rule of did2.convert.toCanonical's
%   'Statistics' (through ctx.toCanonical): numeric and unit are written in
%   the canonical unit, the source kept; a count is not converted; an entry
%   whose numeric and source disagree is refused. A standalone value keys
%   its aggregate but not its statistics. The committed case writes a mean
%   with its SD, n and a confidence interval through did2.build into a
%   did2.database.sqlitedb.
%
%   Plans against ndi.unittest.v2.writer.fakeContext, its registry widened
%   by the statistic terms the rows name. Filtered when did2.build or a v2
%   schema whose mass cell declares `aggregate` is missing; the committed
%   case also when mksqlite or the staged-term list is missing.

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
                'the loaded mass class declares no `aggregate`');
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
            base = testCase.Ctx.terms;
            testCase.Ctx.terms = @(t) withStatisticTerms(base, t);
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = testCase.plan([part('sessions', ses, sheet('main', {'local_identifier'}, {'session_2026_12_01'})), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'}))]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end
    end

    methods (Test)
        function testEntriesConvertOnTheirOwnUnit(testCase)
            spec = bodyWeight();
            lc = {spec.lists(strcmp({spec.lists.name}, 'mass.statistics')).columns.path};
            for c = {'source_numeric', 'source_unit.name'}
                testCase.assertTrue(any(strcmp(lc, c{1})), [c{1} ' is a column of the entry']);
            end
            [r, w] = testCase.plan(part('weights', spec, meanWithSpread()));
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 1, 'the mean, its SD, its n and its interval: one statement');
            b = w.adds{1};
            testCase.verifyEqual(b.mass.aggregate.node, 'NCIT:C53319');
            s = b.mass.statistics;
            testCase.assertNumElements(s, 4, 'SD, n, and the interval as two entries');
            testCase.verifyEqual({s(1).variable.node, s(2).variable.node, s(3).variable.node, s(4).variable.node}, ...
                {'STATO:0000237', 'STATO:0000088', 'STATO:0000315', 'STATO:0000314'}, 'in @index order');
            % the SD, given in milligrams, is written in grams, its source kept
            testCase.verifyEqual(s(1).numeric, 1.3, 'AbsTol', 1e-12);
            testCase.verifyEqual(s(1).unit.node, 'om:gram');
            testCase.verifyEqual(s(1).source_numeric, 1300);
            testCase.verifyEqual(s(1).source_unit.node, 'om:milligram');
            % n is a count: not converted, no unit
            testCase.verifyEqual(s(2).count, 8);
            testCase.verifyTrue(~isfield(s(2), 'unit') || isempty(s(2).unit) || ...
                (isstruct(s(2).unit) && isempty(s(2).unit.node)), 'a count carries no unit');
            % each limit converted on its own unit
            testCase.verifyEqual(s(3).numeric, 22.0, 'AbsTol', 1e-12);
            testCase.verifyEqual(s(3).unit.node, 'om:gram');
            testCase.verifyEqual(s(4).numeric, 26.2, 'AbsTol', 1e-12);
            testCase.verifyEqual(s(4).unit.node, 'om:gram');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(part('weights', spec, meanWithSpread()));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'a re-run is unchanged');
        end

        function testANumericThatDisagreesWithItsSourceIsRefused(testCase)
            spec = bodyWeight();
            rows = meanWithSpread();
            st = rows(2);
            st.columns{end+1} = 'numeric';
            st.cells(:, end+1) = {[]};
            st.cells{1, end} = 1.4;   % 1300 milligram is 1.3 gram
            r = testCase.plan(part('weights', spec, [rows(1) st]));
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'disagree');
            testCase.verifyEqual(r.refusals(1).sheet, 'mass.statistics');
            st.cells{1, end} = 1.3;
            r = testCase.plan(part('weights', spec, [rows(1) st]));
            testCase.verifyEmpty(r.refusals, 'agreeing numbers are accepted');
        end

        function testAStandaloneValueKeysItsAggregateNotItsStatistics(testCase)
            v = ndi.v2.writer.kindSpec('value', 'mass');
            testCase.assumeTrue(any(strcmp({v.lists.name}, 'mass.statistics')), 'the value template has statistics');
            main = sheet('main', {'@row', 'mass.source_numeric', 'mass.source_unit.name', 'mass.aggregate.name'}, ...
                {'v1', 24.1, 'gram', 'Arithmetic Mean'});
            sd = @(x) sheet('mass.statistics', {'@row', '@index', 'variable.node', 'numeric', 'unit.name'}, ...
                {'v1', 1, 'STATO:0000237', x, 'gram'});
            [r, w] = testCase.plan(part('values', v, [main sd(1.3)]));
            testCase.assertEmpty(r.refusals);
            id = r.per_row(1).id;
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % a changed SD is a new version of the same value
            r = testCase.plan(part('values', v, [main sd(1.4)]), 'Reason', 'SD recomputed');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.per_row(1).id, id, 'the statistics are content');
            testCase.verifyEqual(r.outcomes.new_version, 1);
            % the median of the same numbers is another value
            main.cells{1, 4} = 'Median';
            r = testCase.plan(part('values', v, [main sd(1.3)]));
            testCase.verifyEqual(r.outcomes.create, 1, 'the aggregate is key');
            testCase.verifyNotEqual(r.per_row(1).id, id);
        end

        function testAMeanWithItsSpreadIsCommitted(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log (DID-matlab claude/v2-writer)');
            d = tempname;
            mkdir(d);
            db = did2.database.sqlitedb(fullfile(d, 'statistics.sqlite'));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() db.close());
            testCase.assumeTrue(ismember('stagedBindings', methods(db)), ...
                'the database keeps no staged-term and staged-binding lists');
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            % an assertion needs no time, so the row is only its value; its
            % variable and the two limit terms (not in the term registry yet:
            % did-schema#663) are staged by label
            spec = ndi.v2.writer.kindSpec('statement', 'assertion', 'mass');
            rows = meanWithSpread();
            rows(1).columns = [rows(1).columns(1:2), {'variable.name'}, rows(1).columns(3:4), rows(1).columns(6)];
            rows(1).cells = [rows(1).cells(1:2), {'tail weight'}, rows(1).cells(3:4), rows(1).cells(6)];
            byName = rows(2);
            byName.columns{strcmp(byName.columns, 'variable.node')} = 'variable.name';
            byName.cells(:, strcmp(byName.columns, 'variable.name')) = ...
                {'standard deviation'; 'study group population size'; 'lower confidence limit'; 'upper confidence limit'};
            staged = struct('label', {'tail weight', 'lower confidence limit', 'upper confidence limit'}, ...
                'definition', {'the weight of the tail', 'the lower limit of a confidence interval', ...
                'the upper limit of a confidence interval'});
            binding = struct('variable', 'tail weight', 'value_kind', 'mass', 'units', 'gram');
            r = ndi.v2.batch(db, struct('statements', struct('rows', rows(1), 'sheets', byName, 'spec', spec)), ...
                'StagedTerms', staged, 'StagedBindings', binding, 'By', 'tester');
            testCase.verifyEmpty(r.refusals, 'did2.build takes the aggregate and the statistics');
            testCase.assertTrue(r.committed);
            m = db.get(r.per_row(1).id).get('mass');
            testCase.verifyEqual(m.aggregate.node, 'NCIT:C53319', 'a mean');
            s = m.statistics;
            if iscell(s)
                s = [s{:}];
            end
            testCase.assertNumElements(s, 4);
            testCase.verifyEqual(s(1).numeric, 1.3, 'AbsTol', 1e-12, 'the SD, converted to grams');
            testCase.verifyEqual(s(1).unit.node, 'om:gram');
            testCase.verifyEqual(s(2).count, 8, 'n');
            testCase.verifyEqual([s(3).numeric s(4).numeric], [22.0 26.2], 'AbsTol', 1e-12, ...
                'the interval, two entries');
            testCase.verifyEqual({s(3).variable.name, s(4).variable.name}, ...
                {'lower confidence limit', 'upper confidence limit'});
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

function s = meanWithSpread()
% mouse_0001's mean body weight, 24.1 g: its SD given as 1300 mg, its n
% (8) and its 95% confidence interval [22.0, 26.2] g as two entries
s = [sheet('main', {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame', ...
        'mass.aggregate.name'}, {'w1', 'mouse_0001', 24.1, 'gram', 'session_2026_12_01', 'Arithmetic Mean'}), ...
     sheet('mass.statistics', {'@row', '@index', 'variable.node', 'source_numeric', 'source_unit.name', 'count'}, ...
        {'w1', 1, 'STATO:0000237', 1300, 'milligram', []; ...
         'w1', 2, 'STATO:0000088', [], '', 8; ...
         'w1', 3, 'STATO:0000315', 22.0, 'gram', []; ...
         'w1', 4, 'STATO:0000314', 26.2, 'gram', []})];
end

function [ok, t, why] = withStatisticTerms(base, t)
% the fake registry, and the statistic terms the rows name (did-schema
% main's registry for the first three; the two limits of [a confidence
% interval is two entries], not registered yet: did-schema#663)
[ok, filled, why] = base(t);
if ok
    t = filled;
    return;
end
reg = {'STATO:0000237', 'standard deviation'; 'STATO:0000088', 'study group population size'; ...
    'STATO:0000315', 'lower confidence limit'; 'STATO:0000314', 'upper confidence limit'; ...
    'NCIT:C53319', 'Arithmetic Mean'; 'NCIT:C28007', 'Median'};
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
