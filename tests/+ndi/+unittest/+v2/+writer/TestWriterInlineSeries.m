classdef TestWriterInlineSeries < matlab.unittest.TestCase
%TESTWRITERINLINESERIES A statement whose value is an inline series, one number per position.
%
%   did-schema main declares the canonical field and `source_numeric` of
%   every quantity value cell `series: true` (did_v2_numeric_shape_plan.md
%   [one shape for measured numbers], section 8 answer 4: "a series is ONE
%   cell whose canonical field and `source_numeric` are arrays, with one
%   `source_unit`, one `approximate` and one `tolerance`"). The v2 writer's
%   value column took one finite number, so a row could not give such a
%   value inline (VH-Lab/NDI-matlab#1560, found by #1559: a Haley density
%   estimate along its encounters, `intensity.intensity`).
%
%   A series leaf of the statement's own value cell is now a main column of
%   type '<type> series' (ndi.v2.writer.columns): one number, a JSON array
%   of numbers, or a numeric vector in the struct form, as did-schema
%   docs/plans/did_v2_writer_spec.md section 9.2 says ("A series is one
%   cell holding a JSON array in the canonical (or source_numeric) column,
%   with one unit"). A missing reading is NaN in place ([series readings
%   share a source record] (2), Jess Haley, 2026-11-17): NaN or null in the
%   array. The canonical series is derived from source_numeric and
%   source_unit as one number is. The series is not in the statement's key
%   (it is one value, as one number is), so a corrected reading is a new
%   version of the same statement.
%
%   Planned against ndi.unittest.v2.writer.fakeContext; one case commits a
%   series to a did2.database.sqlitedb through did2.build (filtered when
%   mksqlite, the commit log or the staged-binding list is missing).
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
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = testCase.plan([part('sessions', ses, sheet('main', {'local_identifier'}, {'session_2026_12_01'})), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'}))]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end
    end

    methods (Test)
        function testASeriesLeafIsASeriesColumn(testCase)
            sp = bodyWeight();
            g = col(sp, 'mass.grams');
            s = col(sp, 'mass.source_numeric');
            testCase.verifyEqual(g.type, 'double series', 'the canonical field is declared series');
            testCase.verifyEqual(s.type, 'double series', 'source_numeric is declared series');
            testCase.verifyNotEmpty(g.derived_from, 'the canonical series is still derived from its source');
            testCase.verifyEqual(col(sp, 'mass.tolerance.minus').type, 'double', ...
                'the tolerance is one per value, not a series');
            testCase.verifyFalse(any(strcmp({sp.lists.name}, 'mass')), ...
                'a series is one cell, not a list sheet');
            it = ndi.v2.writer.kindSpec('statement', 'calculation', 'intensity');
            testCase.verifyEqual(col(it, 'intensity.intensity').type, 'double series', ...
                'intensity.intensity (#1560) is a series column');
        end

        function testASeriesCellIsParsed(testCase)
            c = struct('path', 'mass.grams', 'type', 'double series', 'minimum', []);
            [v, p, code] = ndi.v2.writer.parseCell('[1, 2.5, 3]', c);
            testCase.verifyEqual({v, p, code}, {[1 2.5 3], true, ''});
            v = ndi.v2.writer.parseCell('[0.5, null, NaN]', c);
            testCase.verifyEqual(isnan(v), [false true true], 'null and NaN are missing readings, in place');
            testCase.verifyEqual(v(1), 0.5);
            v = ndi.v2.writer.parseCell([1; NaN; 3], c);
            testCase.verifySize(v, [1 3], 'a vector is read as a row');
            testCase.verifyTrue(isnan(v(2)));
            [v, p] = ndi.v2.writer.parseCell(' 24.1 ', c);
            testCase.verifyEqual({v, p}, {24.1, true}, 'one number works as before');
            [v, p] = ndi.v2.writer.parseCell('NaN', c);
            testCase.verifyTrue(p && isnan(v), 'the text NaN is a missing reading');
            [~, p] = ndi.v2.writer.parseCell(NaN, c);
            testCase.verifyFalse(p, 'a lone numeric NaN is a blank cell, as in every column');
            bad = {'[1, Inf]', '[[1, 2], [3, 4]]', 'abc', '[1, "a"]', '[]'};
            for k = 1:numel(bad)
                [~, ~, code] = ndi.v2.writer.parseCell(bad{k}, c);
                testCase.verifyEqual(code, 'wrong type', bad{k});
            end
            [~, ~, code] = ndi.v2.writer.parseCell([1 2; 3 4], c);
            testCase.verifyEqual(code, 'wrong type', 'a matrix is not a series');
            n = struct('path', 'count.count', 'type', 'integer series', 'minimum', 0);
            v = ndi.v2.writer.parseCell('[3, null, 4]', n);
            testCase.verifyEqual(v(~isnan(v)), [3 4]);
            [~, ~, code] = ndi.v2.writer.parseCell('[3, 4.5]', n);
            testCase.verifyEqual(code, 'wrong type', 'an integer series holds whole numbers');
            [~, ~, code] = ndi.v2.writer.parseCell('[3, -1]', n);
            testCase.verifyEqual(code, 'below minimum');
        end

        function testASeriesIsDerivedWithItsMissingReadingsInPlace(testCase)
            [r, w] = testCase.plan(part('statements', bodyWeight(), ...
                weights('[24100, NaN, 22700]', 'milligram')));
            testCase.assertEmpty(r.refusals);
            testCase.assertNumElements(w.adds, 1, 'one statement for the series');
            m = w.adds{1}.mass;
            testCase.verifyEqual(m.source_numeric(~isnan(m.source_numeric)), [24100 22700]);
            testCase.verifyEqual(isnan(m.grams), [false true false], 'positions stay aligned');
            testCase.verifyEqual(m.grams([1 3]), [24.1 22.7], 'AbsTol', 1e-12, ...
                'each reading converted on the one source_unit');
            testCase.verifyEqual(m.source_unit.node, 'om:milligram', 'one unit for the series');
        end

        function testAGivenCanonicalSeriesMustAgree(testCase)
            rows = sheet('main', {'entity', 'mass.source_numeric', 'mass.source_unit.name', 'mass.grams', 'frame'}, ...
                {'mouse_0001', '[24100, null]', 'milligram', '[24.1, null]', 'session_2026_12_01'});
            r = testCase.plan(part('statements', bodyWeight(), rows));
            testCase.verifyEmpty(r.refusals, 'the same readings, a missing one in the same place');
            rows.cells{1, 4} = '[24.1]';
            r = testCase.plan(part('statements', bodyWeight(), rows));
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'disagree', 'a series of another length disagrees');
        end

        function testTheSeriesIsNotInTheKey(testCase)
            sp = bodyWeight();
            [r, w] = testCase.plan(part('statements', sp, weights('[24.1, 23.9, 24.4]', 'gram')));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            id = r.per_row(1).id;
            r = testCase.plan(part('statements', sp, weights('[24.1, 23.9, 24.4]', 'gram')));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'a re-run never duplicates');
            testCase.verifyEqual(r.per_row(1).id, id);
            r = testCase.plan(part('statements', sp, weights('[24.1, NaN, 24.4]', 'gram')), ...
                'Reason', 'a reading was wrong');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.new_version, 1, ...
                'a corrected reading is a new version of the same statement');
            testCase.verifyEqual(r.per_row(1).id, id);
        end

        function testTheStructFormGivesAVector(testCase)
            sp = bodyWeight();
            S = struct('entity', 'mouse_0001', 'frame', 'session_2026_12_01', ...
                'mass', struct('source_numeric', [24100 NaN 22700], ...
                    'source_unit', struct('node', '', 'name', 'milligram')));
            sh = ndi.v2.writer.readInput(S, [], sp);
            testCase.verifyNumElements(sh, 1, 'the vector stays in the main sheet');
            [r, w] = testCase.plan(part('statements', sp, sh));
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(isnan(w.adds{1}.mass.grams), [false true false]);
            [r2, w2] = testCase.plan(part('statements', sp, weights('[24100, null, 22700]', 'milligram')));
            testCase.assertEmpty(r2.refusals);
            testCase.verifyEqual(r2.per_row(1).id, r.per_row(1).id, ...
                'the struct form and a JSON-array cell are the same statement');
            testCase.verifyTrue(isequaln(w2.adds{1}.mass.grams, w.adds{1}.mass.grams), ...
                'with the same value');
        end

        function testASeriesIsCommitted(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log');
            d = tempname;
            mkdir(d);
            db = did2.database.sqlitedb(fullfile(d, 'series.sqlite'));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() db.close());
            testCase.assumeTrue(ismember('stagedBindings', methods(db)), ...
                'the database keeps no staged-binding list');
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            % the staged variable and binding as testAStagedVariableAndItsBindingAreListedAndPassLater
            % (TestWriterDatabase) gives them: this case is about the series
            row = struct('entity', 'mouse_0001', 'variable', struct('name', 'tail length'), ...
                'mass', struct('source_numeric', [3 NaN 5], 'source_unit', struct('name', 'gram')));
            opts = {'Direction', 'assertion', 'ValueKind', 'mass'};
            r = ndi.statement.create(db, row, opts{:}, ...
                'StagedTerms', struct('label', 'tail length', 'definition', 'how long the tail is'), ...
                'StagedBindings', struct('variable', 'tail length', 'value_kind', 'mass', 'units', 'gram'), ...
                'By', 'tester');
            testCase.verifyEmpty(r.refusals, 'did2.build takes the series, NaN in place');
            testCase.assertTrue(r.committed);
            m = db.get(r.per_row(1).id).get('mass');
            testCase.verifyTrue(isequaln(reshape(double(m.grams), 1, []), [3 NaN 5]), ...
                'the canonical series, its missing reading in place');
            testCase.verifyTrue(isequaln(reshape(double(m.source_numeric), 1, []), [3 NaN 5]));
            testCase.verifyEqual(m.source_unit.node, 'om:gram', 'one source_unit');
            n = numel(db.commits());
            % a later call passes on the stored lists alone
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'a re-run of the stored series is unchanged');
            testCase.verifyNumElements(db.commits(), n, 'and commits nothing');
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end
    end
end

function sp = bodyWeight()
sp = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
    struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
end

function s = weights(series, unit)
% one Body Weight row of mouse_0001 whose source numbers are the JSON array SERIES
s = sheet('main', {'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
    {'mouse_0001', series, unit, 'session_2026_12_01'});
end

function c = col(spec, path)
c = spec.main(strcmp({spec.main.path}, path));
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
