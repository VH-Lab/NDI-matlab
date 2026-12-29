classdef TestWriterListValues < matlab.unittest.TestCase
%TESTWRITERLISTVALUES A list sheet of plain values reaches did2.build as the field it fills.
%
%   A list of booleans (a logical value's `logical`, the list sheet
%   `logical.logical`) or of numbers was joined as a cell array and refused
%   by did2.build: '"logical(1).logical" must be true/false, got cell.
%   (did2:build:typeMismatch)' (found by the Haley writer equivalence test,
%   ndi.unittest.setup.V2.TestHaleyWriterEquivalence). It is now a logical
%   or a double row vector; a text list (global_identifiers) stays a cell,
%   and a list of structs a struct array (ndi.v2.writer.joinEntries).
%
%   The join is tested alone; a logical list is planned against
%   ndi.unittest.v2.writer.fakeContext and committed to a
%   did2.database.sqlitedb through did2.build. Those cases are filtered
%   when did2.build, a v2 schema with `logical`, mksqlite or the staged
%   binding list is missing.

    methods (Test)
        function testEntriesJoinAsTheFieldTheyFill(testCase)
            j = @ndi.v2.writer.joinEntries;
            x = j({true, false, true});
            testCase.verifyClass(x, 'logical');
            testCase.verifyEqual(x, [true false true], 'booleans: a logical row vector');
            testCase.verifyEqual(j({false}), false, 'one boolean: a logical');
            x = j({int32(3), 2.5, 0});
            testCase.verifyClass(x, 'double');
            testCase.verifyEqual(x, [3 2.5 0], 'numbers: a double row vector');
            testCase.verifyEqual(j({7}), 7);
            testCase.verifyEqual(j({'RRID:IMSR_JAX:000664', 'MGI:3028467'}), ...
                {'RRID:IMSR_JAX:000664', 'MGI:3028467'}, 'text stays a cell');
            testCase.verifyEqual(j({'RRID:IMSR_JAX:000664'}), {'RRID:IMSR_JAX:000664'}, 'one text: a cell');
            s = j({struct('a', 1), struct('a', 2, 'b', 'x')});
            testCase.verifyClass(s, 'struct');
            testCase.verifyNumElements(s, 2, 'structs: a struct array, fields joined');
            testCase.verifyEqual(s(1).b, []);
            testCase.verifyEqual(j({true, 2}), {true, 2}, 'a mixed list stays a cell, for the builder to refuse');
            testCase.verifyEqual(j({[1 2], 3}), {[1 2], 3}, 'non-scalar entries stay a cell');
            testCase.verifyEqual(j({}), []);
        end

        function testALogicalListIsPlannedAsBooleans(testCase)
            testCase.needSchema();
            [ctx, store] = ndi.unittest.v2.writer.fakeContext();
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = ndi.v2.writer.plan([part('sessions', ses, sheet('main', {'local_identifier'}, {'day_1'})), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'}))], ctx, struct());
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(store, w);
            spec = ndi.v2.writer.kindSpec('statement', 'observation', 'logical');
            testCase.assertTrue(any(strcmp({spec.lists.name}, 'logical.logical')), ...
                'a logical value''s booleans are a list sheet');
            [r, w] = ndi.v2.writer.plan(part('lights', spec, testCase.lightsRows('day_1')), ctx, ...
                struct('StagedTerms', testCase.lightsTerm(), 'StagedBindings', testCase.lightsBinding()));
            testCase.assertEmpty(r.refusals);
            b = w.adds{1};
            testCase.verifyClass(b.logical.logical, 'logical');
            testCase.verifyEqual(b.logical.logical, [true false], 'in @index order');
        end

        function testALogicalListIsCommitted(testCase)
            testCase.needSchema();
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log (DID-matlab claude/v2-writer)');
            d = tempname;
            mkdir(d);
            db = did2.database.sqlitedb(fullfile(d, 'lists.sqlite'));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() db.close());
            testCase.assumeTrue(ismember('stagedBindings', methods(db)), ...
                'the database keeps no staged-binding list (DID-matlab claude/writer-staged-terms)');
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            % an assertion: a statement that is no interaction needs no time
            % (interaction_has_time), so the row is only about its booleans
            spec = ndi.v2.writer.kindSpec('statement', 'assertion', 'logical');
            main = testCase.lightsRows();
            r = ndi.v2.batch(db, struct('statements', struct('rows', main(1), 'sheets', main(2), 'spec', spec)), ...
                'StagedTerms', testCase.lightsTerm(), 'StagedBindings', testCase.lightsBinding(), 'By', 'tester');
            testCase.verifyEmpty(r.refusals, 'did2.build takes the booleans');
            testCase.assertTrue(r.committed);
            v = db.get(r.per_row(1).id).get('logical');
            testCase.verifyEqual(reshape(logical(v.logical), 1, []), [true false]);
        end
    end

    methods
        function needSchema(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            testCase.assumeTrue(did2.schema.cache.shared().hasClass('logical'), 'the loaded schema has no logical');
        end

        function s = lightsRows(~, frame)
            % one observation whose value is two booleans, in @index order
            % (given out of order); FRAME, when given, its session
            main = sheet('main', {'@row', 'entity', 'variable.name'}, {'s1', 'mouse_0001', 'lights on'});
            if nargin > 1
                main.columns{end+1} = 'frame';
                main.cells{1, end+1} = frame;
            end
            s = [main, ...
                 sheet('logical.logical', {'@row', '@index', 'value'}, {'s1', 2, false; 's1', 1, true})];
        end

        function t = lightsTerm(~)
            t = struct('label', 'lights on', 'definition', 'whether the room lights were on');
        end

        function b = lightsBinding(~)
            b = struct('variable', 'lights on', 'value_kind', 'logical');
        end
    end
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
