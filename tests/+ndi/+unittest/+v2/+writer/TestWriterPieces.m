classdef TestWriterPieces < matlab.unittest.TestCase
%TESTWRITERPIECES The plain pieces of the v2 batch writer: cells, keys, ids, sheets.
%
%   ndi.v2.writer.parseCell (did-schema docs/plans/did_v2_writer_spec.md
%   section 9.2), canonicalJson and mintId (sections 4.1, 4.2, 6.1), the
%   struct form and its sheets (section 9.4), and the template converters
%   toTable / toStruct. None of these needs a database or a schema.
%   Builds part of Jess Haley's [v2 writer design] (2026-12-18).

    methods (Test)
        function testCellsParseByDeclaredType(testCase)
            c = @(t) struct('path', 'x', 'type', t, 'minimum', []);
            [v, p, code] = ndi.v2.writer.parseCell(' 24.1 ', c('double'));
            testCase.verifyEqual(v, 24.1);
            testCase.verifyTrue(p);
            testCase.verifyEmpty(code);
            [~, ~, code] = ndi.v2.writer.parseCell('2.5', c('integer'));
            testCase.verifyEqual(code, 'wrong type');
            [~, ~, code] = ndi.v2.writer.parseCell('-1', struct('path', 'x', 'type', 'double', 'minimum', 0));
            testCase.verifyEqual(code, 'below minimum');
            testCase.verifyTrue(ndi.v2.writer.parseCell('YES', c('boolean')));
            [~, ~, code] = ndi.v2.writer.parseCell('maybe', c('boolean'));
            testCase.verifyEqual(code, 'wrong type');
            [~, ~, code] = ndi.v2.writer.parseCell('2026-12-01T09:30', c('iso8601'));
            testCase.verifyEmpty(code, 'a datetime cell at minute precision, no zone');
            [~, ~, code] = ndi.v2.writer.parseCell('2026-12-01T09:30Z', c('iso8601'));
            testCase.verifyEqual(code, 'wrong type', 'the zone is its own column');
            [~, ~, code] = ndi.v2.writer.parseCell('2026-12-01T09:30:00Z', c('timestamp'));
            testCase.verifyEmpty(code);
            testCase.verifyEqual(ndi.v2.writer.parseCell('[1,2,3]', c('matrix')), [1 2 3]);
            testCase.verifyEqual(ndi.v2.writer.parseCell('abc', c('number_or_text')), 'abc');
            testCase.verifyEqual(ndi.v2.writer.parseCell('7', c('number_or_text')), 7);
            [~, p] = ndi.v2.writer.parseCell('  ', c('char'));
            testCase.verifyFalse(p, 'a blank cell is absent');
            [~, p] = ndi.v2.writer.parseCell(NaN, c('double'));
            testCase.verifyFalse(p, 'a missing number is absent');
            [~, ~, code] = ndi.v2.writer.parseCell('abc', c('did_uid'));
            testCase.verifyEqual(code, 'wrong type');
            [~, ~, code] = ndi.v2.writer.parseCell('x', c('no_such_type'));
            testCase.verifyEqual(code, 'wrong type', 'a type the writer does not parse is refused, not guessed');
        end

        function testCanonicalJsonSortsKeys(testCase)
            a = ndi.v2.writer.canonicalJson(struct('b', 1, 'a', struct('d', [1 2], 'c', 'x')));
            b = ndi.v2.writer.canonicalJson(struct('a', struct('c', 'x', 'd', [1 2]), 'b', 1));
            testCase.verifyEqual(a, '{"a":{"c":"x","d":[1,2]},"b":1}');
            testCase.verifyEqual(a, b);
        end

        function testIdsAreMintedFromTheKey(testCase)
            id = ndi.v2.writer.mintId('entity', '{"a":1}');
            testCase.verifyMatches(id, '^[0-9a-f]{16}_[0-9a-f]{16}$', 'did.ido form');
            testCase.verifyEqual(ndi.v2.writer.mintId('entity', '{"a":1}'), id, 'the same key, the same id');
            testCase.verifyNotEqual(ndi.v2.writer.mintId('entity', '{"a":2}'), id);
            % the second half is the first 16 hex digits of SHA-256('writer|entity|{"a":1}')
            h = ndi.v2.writer.sha256hex('writer|entity|{"a":1}');
            testCase.verifyEqual(id, [h(17:32) '_' h(1:16)]);
            testCase.verifyEqual(ndi.v2.writer.sha256hex('abc'), ...
                'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad', 'SHA-256 of "abc"');
        end

        function testStructFormRoundTripsThroughSheets(testCase)
            S = struct('at_row', {'m1', 'm2'}, 'local_identifier', {'a', 'b'}, ...
                'mass', {struct('grams', 1, 'tolerance', struct('minus', 0.1)), ...
                         struct('grams', 2, 'tolerance', struct('minus', 0.2))}, ...
                'conditions', {struct('variable', struct('name', 'fasting'), 'logical', {true, false}), []}, ...
                'frame', {{'s1', 's2'}, 's3'});
            sh = ndi.v2.writer.structToSheets(S, {'conditions'}, struct('column', 'frame', 'sheet', 'frame_id'));
            testCase.verifyEqual({sh.name}, {'main', 'frame_id', 'conditions'});
            testCase.verifyEqual(sh(1).columns, {'@row', 'local_identifier', 'mass.grams', 'mass.tolerance.minus', 'frame'});
            testCase.verifyEqual(size(sh(2).cells, 1), 1, 'the second frame of row m1 goes to the edge''s sheet');
            testCase.verifyEqual(size(sh(3).cells, 1), 2);
            S2 = ndi.v2.writer.sheetsToStruct(sh);
            testCase.verifyEqual(S2(2).mass.tolerance.minus, 0.2);
            testCase.verifyNumElements(S2(1).conditions, 2);
            testCase.verifyEqual(S2(1).at_row, 'm1');
        end

        function testTablesConvertToTheStructFormAndBack(testCase)
            T = cell2table({'m1', 'mouse_0001', 'Mouse 1'; 'm2', 'mouse_0002', 'Mouse 2'});
            T.Properties.VariableNames = {'@row', 'local_identifier', 'name'};
            G = cell2table({'m1', 1, 'RRID:IMSR_JAX:000664'});
            G.Properties.VariableNames = {'@row', '@index', 'value'};
            S = ndi.v2.writer.toStruct(T, {'global_identifiers', G});
            testCase.verifyEqual(S(1).local_identifier, 'mouse_0001');
            testCase.verifyEqual(S(1).global_identifiers, {'RRID:IMSR_JAX:000664'});
            [T2, sheets] = ndi.v2.writer.toTable(S);
            testCase.verifyEqual(T2.Properties.VariableNames, {'@row', 'local_identifier', 'name'});
            testCase.verifyEqual(sheets{1, 1}, 'global_identifiers');
        end
    end
end
