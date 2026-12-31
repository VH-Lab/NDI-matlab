classdef TestWriterPieces < matlab.unittest.TestCase
%TESTWRITERPIECES The plain pieces of the v2 batch writer: cells, keys, ids, sheets.
%
%   ndi.v2.writer.parseCell (did-schema docs/plans/did_v2_writer_spec.md
%   section 9.2), canonicalJson and mintId (sections 4.1, 4.2, 6.1), the
%   struct form and its sheets (section 9.4), and the template converters
%   toTable / toStruct, similarTerms (section 10: the registered terms
%   shown with an unregistered or staged term), and markUnsupported ([an
%   unsupported ontology files a lookup issue]), and bindingShapes /
%   bindingShape (a binding row's class/value-kind pairings, top-level or in
%   `shapes`: did-schema [shared variables are split by measurement]).
%   testTheRegistrysRowsHaveShapes reads the did-schema registry when
%   DID_SCHEMA_PATH holds one (filtered otherwise), and
%   testTheOntologyPackageLooksUpThePrefixesOfIssue23 reads
%   ndi-ontology-matlab's prefix list (filtered when it is not on the
%   path); testASynonymIsCheckedUnderItsSpelling writes a registry cut to
%   a temporary folder; no other test here needs a database, a schema or a
%   sibling.
%   canonicalValue (a value cell's canonical number: how a conversion's
%   refusal becomes the writer's refusal) runs on a stand-in conversion
%   here; TestWriterPlan runs it on did2.convert.toCanonical itself;
%   canonicalAgreement (a given canonical number against its source).
%   Builds part of Jess Haley's [v2 writer design] (2026-12-18).

    methods (Test)
        function testAWritesInputFilesAreListedWithTheirHashes(testCase)
            % ndi.v2.writer.inputList ([files belong to the data they hold],
            % [mapping tables travel with the dataset], Jess Haley,
            % 2026-12-27; VH-Lab/NDI-matlab#1499): name, SHA-256, original
            % path and copy for every input, InputFile first
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
            f = {fullfile(d, 'mice.csv'), fullfile(d, 'probe_map.tsv'), fullfile(d, 'reshape.json')};
            txt = {'local_identifier\nmouse_0001\n', 'probe\tchannel\n', '{"lab":"x"}'};
            for k = 1:3
                fid = fopen(f{k}, 'w'); fprintf(fid, txt{k}); fclose(fid);
            end
            L = ndi.v2.writer.inputList(f{1}, ...
                struct('path', f(2:3), 'copy', {true, true}));
            testCase.verifyEqual({L.name}, {'mice.csv', 'probe_map.tsv', 'reshape.json'});
            testCase.verifyEqual({L.path}, f);
            testCase.verifyEqual({L.sha256}, cellfun(@(x) ndi.v2.writer.sha256hex(x, true), f, ...
                'UniformOutput', false));
            testCase.verifyEqual([L.copy], [false true true]);
            % a list of paths; the same file twice is listed once
            L = ndi.v2.writer.inputList('', [f, f(1)]);
            testCase.verifyNumElements(L, 3);
            L = ndi.v2.writer.inputList(f{1}, struct('path', f{1}, 'copy', true));
            testCase.verifyNumElements(L, 1);
            testCase.verifyTrue(L.copy, 'copy is kept when either asks');
            % the one-file form alone
            L = ndi.v2.writer.inputList(f{1}, []);
            testCase.verifyEqual(L.name, 'mice.csv');
            testCase.verifyEmpty(ndi.v2.writer.inputList('', []));
            % a wrong hash is never recorded
            h = ndi.v2.writer.sha256hex(f{2}, true);
            wrong = h;
            wrong(1) = char('0' + ('0' == h(1)));
            testCase.verifyError(@() ndi.v2.writer.inputList('', struct('path', f{2}, 'sha256', wrong)), ...
                'ndi:v2:writer:inputHashDiffers');
            L = ndi.v2.writer.inputList('', struct('path', f{2}, 'sha256', upper(h)));
            testCase.verifyEqual(L.sha256, h, 'the right hash, in any case');
            % a file not here: recorded by the hash given, never by none,
            % and never kept
            gone = fullfile(d, 'gone.csv');
            L = ndi.v2.writer.inputList('', struct('path', gone, 'sha256', h));
            testCase.verifyEqual(L.path, gone);
            testCase.verifyEqual(L.name, 'gone.csv');
            testCase.verifyError(@() ndi.v2.writer.inputList('', gone), 'ndi:v2:writer:noInputFile');
            testCase.verifyError(@() ndi.v2.writer.inputList('', ...
                struct('path', gone, 'sha256', h, 'copy', true)), 'ndi:v2:writer:noInputFile');
            testCase.verifyError(@() ndi.v2.writer.inputList('', struct('name', 'x.csv', 'sha256', 'abc')), ...
                'ndi:v2:writer:badInput');
            testCase.verifyError(@() ndi.v2.writer.inputList('', struct('path', f{1}, 'role', 'map')), ...
                'ndi:v2:writer:badInput');
            testCase.verifyError(@() ndi.v2.writer.inputList(f, []), 'ndi:v2:writer:badInput', ...
                'InputFile is one path');
        end

        function testACommitsInputsAreReadInEveryShape(testCase)
            % ndi.v2.writer.commitInputs reads the input list a commit log
            % row holds (VH-Lab/DID-matlab#753) and the one-file form; it
            % never reads data from `notes`, which is prose for people
            a = repmat('a', 1, 64);
            b = repmat('b', 1, 64);
            row = struct('input_name', 'mice.csv', 'input_sha256', a, 'notes', '');
            L = ndi.v2.writer.commitInputs(row);
            testCase.verifyEqual(L, struct('name', 'mice.csv', 'sha256', a, 'path', '', 'copy', false));
            row.inputs = struct('name', {'one', 'two', 'three'}, 'sha256', {a, b, a}, ...
                'path', {'/p/1', '/p/2', '/p/3'}, 'copy', {false, false, true});
            L = ndi.v2.writer.commitInputs(row);
            testCase.verifyEqual({L.name}, {'one', 'two', 'three'}, 'a kept list wins');
            testCase.verifyEqual({L.sha256}, {a, b, a});
            testCase.verifyEqual({L.path}, {'/p/1', '/p/2', '/p/3'});
            testCase.verifyEqual([L.copy], [false false true]);
            row = struct('input_name', '', 'input_sha256', '', 'notes', ...
                ['{"inputs":[{"name":"map.tsv","sha256":"' b '","path":"/x/map.tsv","copy":false}]}']);
            testCase.verifyEmpty(ndi.v2.writer.commitInputs(row), ...
                'notes are never read as data, even when they look like an input list');
        end

        function testAGivenCanonicalNumberMustAgreeWithItsSource(testCase)
            % ndi.v2.writer.canonicalAgreement: relative 1e-9, two NaNs
            % agree, another column or another size disagrees
            cellv = struct('grams', 22.7, 'source_numeric', 22700, ...
                'source_unit', struct('node', 'om:milligram', 'name', 'milligram'));
            code = ndi.v2.writer.canonicalAgreement(cellv, 'mass', 'grams', 22700 * 0.001);
            testCase.verifyEmpty(code);
            code = ndi.v2.writer.canonicalAgreement(cellv, 'mass', 'grams', 22.7 * (1 + 1e-12));
            testCase.verifyEmpty(code, 'a rounding difference');
            [code, sentence] = ndi.v2.writer.canonicalAgreement(cellv, 'mass', 'grams', 22.7 * (1 + 1e-6));
            testCase.verifyEqual(code, 'disagree');
            testCase.verifySubstring(sentence, 'mass.grams');
            testCase.verifySubstring(sentence, 'milligram');
            [code, sentence] = ndi.v2.writer.canonicalAgreement(cellv, 'mass', 'kilograms', 0.0227);
            testCase.verifyEqual(code, 'disagree', 'the row gives another column than its unit converts to');
            testCase.verifySubstring(sentence, 'mass.kilograms');
            cellv.grams = [1 NaN];
            testCase.verifyEmpty(ndi.v2.writer.canonicalAgreement(cellv, 'mass', 'grams', [1 NaN]));
            testCase.verifyEqual(ndi.v2.writer.canonicalAgreement(cellv, 'mass', 'grams', [1 2]), 'disagree');
            testCase.verifyEqual(ndi.v2.writer.canonicalAgreement(cellv, 'mass', 'grams', 1), 'disagree', ...
                'another size');
            cellv.grams = 0;
            testCase.verifyEmpty(ndi.v2.writer.canonicalAgreement(cellv, 'mass', 'grams', 0));
        end

        function testACanonicalValueRefusalSaysWhyAndWhatToGive(testCase)
            % ndi.v2.writer.canonicalValue reads did2.convert.toCanonical's
            % CONVERSION ([units convert through the registry]); a stand-in
            % CONVERT gives each outcome here
            u = struct('node', 'om:x', 'name', 'x');
            ok = @(field) @(v, ~, ~) deal(v * 2, struct('node', 'om:y', 'name', 'y'), ...
                struct('field', field, 'factor', 2, 'reason', '', 'identifier', ''));
            no = @(id, why) @(~, ~, ~) deal([], [], ...
                struct('field', '', 'factor', [], 'reason', why, 'identifier', ['did2:convert:toCanonical:' id]));
            [leaf, v, code, sentence] = ndi.v2.writer.canonicalValue(3, u, 'k', 'c', {'a', 'b'}, ok('b'));
            testCase.verifyEqual({leaf, v, code, sentence}, {'b', 6, '', ''}, ...
                'the column the conversion names, the converted number');
            [leaf, v, code, sentence] = ndi.v2.writer.canonicalValue(3, u, 'k', 'c', {'a', 'b'}, ok('z'));
            testCase.verifyEqual({leaf, v, code}, {'', [], 'wrong unit'}, 'a column the cell does not have');
            testCase.verifySubstring(sentence, 'c.a or c.b');
            [~, ~, code, sentence] = ndi.v2.writer.canonicalValue(3, u, 'k', 'c', {'a'}, ...
                no('wrongKind', 'unit om:x (x) converts to om:z (z), which is not a canonical unit of value kind k'));
            testCase.verifyEqual(code, 'wrong unit');
            testCase.verifySubstring(sentence, 'converts to om:z (z)', 'the conversion''s reason');
            testCase.verifySubstring(sentence, 'c.a', 'and the column to give instead');
            ids = {'unknownUnit', 'unconvertible', 'noCanonical', 'noRegistry'};
            for k = 1:numel(ids)
                [~, ~, code, sentence] = ndi.v2.writer.canonicalValue(3, u, 'k', 'c', {'a'}, no(ids{k}, 'because'));
                testCase.verifyEqual(code, 'no conversion', ids{k});
                testCase.verifySubstring(sentence, 'because', ids{k});
            end
            % no value kind: nothing shows the unit is the cell's quantity
            never = @(~, ~, ~) error('test:called', 'the conversion is not asked');
            [leaf, ~, code] = ndi.v2.writer.canonicalValue(3, u, '', 'c', {'a'}, never);
            testCase.verifyEqual({leaf, code}, {'', 'no conversion'});
        end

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

        function testSha256OfNoBytesAndOfOneByte(testCase)
            % no bytes reach Java as no array (MATLAB:Java:NonScalarArg
            % before the empty case was handled; ndi.vintage.heldEpochs
            % hashes an empty set of excluded epoch ids), and one byte as a
            % scalar: both give the standard digests
            testCase.verifyEqual(ndi.v2.writer.sha256hex(''), ...
                'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855', 'SHA-256 of ""');
            testCase.verifyEqual(ndi.v2.writer.sha256hex('a'), ...
                'ca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb', 'SHA-256 of "a"');
            f = [tempname '.bin'];
            fid = fopen(f, 'w');
            fclose(fid);
            testCase.addTeardown(@() delete(f));
            testCase.verifyEqual(ndi.v2.writer.sha256hex(f, true), ...
                'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855', 'SHA-256 of an empty file');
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

        function testARepeatableEdgeIsOneListSheetRowPerTarget(testCase)
            % the struct form names a repeatable edge's targets in the field
            % named as its id column, which is also its list sheet's name
            % (ndi.v2.writer.columns): a cellstr or a struct array there is
            % the edge's sheet, one row per target, @index from 1, never a
            % list of plain values (a `value` column, or one entry per
            % character of an id), whether or not LISTNAMES names the sheet
            edges = struct('column', {'item_id', 'item', 'item_session'}, 'sheet', 'item_id');
            S = struct('at_row', {'a', 'b', 'c'}, ...
                'item_id', {{'id_1', 'id_2', 'id_3'}, struct('item_id', {'id_4', 'id_5'}), 'id_6'});
            for lists = {{'item_id'}, {}}
                sh = ndi.v2.writer.structToSheets(S, lists{1}, edges);
                testCase.verifyEqual({sh.name}, {'main', 'item_id'});
                testCase.verifyEqual(sh(1).columns, {'@row', 'item_id'});
                testCase.verifyEqual(sh(1).cells(:, 2)', {[], [], 'id_6'}, ...
                    'one id is the main sheet''s cell; several are the edge''s sheet');
                testCase.verifyEqual(sh(2).columns, {'@row', '@index', 'item_id'});
                testCase.verifyEqual(sh(2).cells, {'a', 1, 'id_1'; 'a', 2, 'id_2'; 'a', 3, 'id_3'; ...
                    'b', 1, 'id_4'; 'b', 2, 'id_5'}, 'one row per target, in order');
            end
            % a string array of ids, and a cell of one id, are targets too
            sh = ndi.v2.writer.structToSheets(struct('item_id', {{"id_7"}}), {'item_id'}, edges);
            testCase.verifyEqual(sh(2).cells, {1, 1, 'id_7'});
            % entries naming entities: the local_identifier and session on one row
            S = struct('at_row', 'r', 'item_id', struct('item', {'mouse_1', 'mouse_2'}, ...
                'item_session', {'day_1', 'day_2'}));
            sh = ndi.v2.writer.structToSheets(S, {'item_id'}, edges);
            testCase.verifyEqual(sh(2).columns, {'@row', '@index', 'item', 'item_session'});
            testCase.verifyEqual(sh(2).cells, {'r', 1, 'mouse_1', 'day_1'; 'r', 2, 'mouse_2', 'day_2'});
        end

        function testAnEdgesLocalAndSessionCellsPairUpOnItsSheet(testCase)
            % parallel cells in an edge's local_identifier and session
            % columns: the first pair in the main sheet, the k-th pair on
            % one row of the edge's sheet (not one row per column)
            edges = struct('column', {'frame_id', 'frame', 'frame_session'}, 'sheet', 'frame_id');
            S = struct('at_row', 'r', 'frame', {{'e1', 'e2', 'e3'}}, ...
                'frame_session', {{'s1', 's2', 's3'}});
            sh = ndi.v2.writer.structToSheets(S, {'frame_id'}, edges);
            testCase.verifyEqual(sh(1).columns, {'@row', 'frame', 'frame_session'});
            testCase.verifyEqual(sh(1).cells, {'r', 'e1', 's1'});
            testCase.verifyEqual(sh(2).name, 'frame_id');
            testCase.verifyEqual(sh(2).cells, {'r', 2, 'e2', 's2'; 'r', 3, 'e3', 's3'});
        end

        function testABlankFieldTheTemplateDoesNotDeclareIsLeftOut(testCase)
            % the struct form with a template (ndi.v2.writer.readInput): a
            % struct array gives every entry every field, so a parameter
            % with no unit has `unit` blank where its siblings have
            % `unit.node` and `unit.name`; that blank column is no column
            % of the template and is left out (a blank cell is absent,
            % writer spec 6.1 and 9.2). A column the template does not
            % declare that holds a value stays, for the writer to refuse.
            cols = struct('path', {'variable.node', 'variable.name', 'unit.node', 'unit.name'}, ...
                'role', 'field');
            spec = struct('main', {struct('path', {'@row', 'name', 'term.node', 'term.name'}, ...
                    'role', {'control', 'field', 'term', 'term'})}, ...
                'lists', struct('name', 'parameters', 'columns', {cols}), ...
                'valueCell', '');
            params = struct('variable', {struct('node', 'V:1', 'name', 'v'), struct('node', 'V:2', 'name', 'w')}, ...
                'unit', {struct('node', 'U:1', 'name', 'u'), []});
            S = struct('name', 'm', 'term', [], 'notes', '', 'parameters', params);
            sh = ndi.v2.writer.readInput(S, [], spec);
            testCase.verifyEqual(sh(1).columns, {'name'}, 'the blank term and notes are absent');
            testCase.verifyEqual(sh(2).name, 'parameters');
            testCase.verifyEqual(sh(2).columns, {'@row', '@index', 'variable.node', 'variable.name', ...
                'unit.node', 'unit.name'}, 'no `unit` column');
            testCase.verifyEqual(sh(2).cells(:, 5)', {'U:1', []});
            S.notes = 'a note';
            sh = ndi.v2.writer.readInput(S, [], spec);
            testCase.verifyEqual(sh(1).columns, {'name', 'notes'}, 'a value is kept, for the writer to refuse');
            % the struct form without a template is as given
            sh = ndi.v2.writer.structToSheets(S, {'parameters'});
            testCase.verifyTrue(any(strcmp(sh(2).columns, 'unit')));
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

        function testSimilarRegisteredTermsAreRanked(testCase)
            % the suggestions shown with an unregistered or staged term
            % (writer spec section 10; the ranking is a builder's choice)
            terms = struct('node', {'NCIT:C81328', 'UO:0000106', 'NCIT:C25190', 'NCIT:C45293'}, ...
                'name', {'Body Weight', 'hertz', 'Person', 'Species'}, ...
                'synonyms', {{'body mass'}, {'Hz', 'spikes per second'}, {}, {}});
            s = ndi.v2.writer.similarTerms('Body_Mass', terms);
            testCase.verifyEqual({s.node}, {'NCIT:C81328'});
            testCase.verifyEqual(s.match, 'synonym', 'case, spaces and underscores ignored');
            testCase.verifyEqual(s.via, 'body mass');
            s = ndi.v2.writer.similarTerms('body-weight', terms);
            testCase.verifyEqual(s(1).match, 'name');
            s = ndi.v2.writer.similarTerms('spikes', terms);
            testCase.verifyEqual(s(1).name, 'hertz');
            testCase.verifyEqual(s(1).match, 'words', 'every word of the label is a word of a synonym');
            s = ndi.v2.writer.similarTerms('personnel', terms);
            testCase.verifyEqual(s(1).name, 'Person');
            testCase.verifyEqual(s(1).match, 'contains');
            testCase.verifyEmpty(ndi.v2.writer.similarTerms('zebrafish', terms), 'no match, no suggestion');
            testCase.verifyEmpty(ndi.v2.writer.similarTerms('', terms));
            % best match first, then the closer length
            terms(end+1) = struct('node', 'EMPTY:1', 'name', 'body weight gain', 'synonyms', {{}});
            s = ndi.v2.writer.similarTerms('body weight', terms);
            testCase.verifyEqual({s.name}, {'Body Weight', 'body weight gain'});
            testCase.verifyEqual({s.match}, {'name', 'words'});
            testCase.verifyNumElements(ndi.v2.writer.similarTerms('body weight', terms, 1), 1);
        end

        function testAStagedTermFromAnOntologyNdiCannotLookUpIsMarked(testCase)
            % [an unsupported ontology files a lookup issue] (Jess Haley,
            % 2026-12-21) and [lookups for every prefix did-schema knows]
            % (Jess Haley, 2026-12-26): unsupported means ndi-ontology-matlab
            % has no lookup for it; a prefix did-schema knows no longer
            % counts by itself. The list is mocked: CL and NCBITaxon are
            % looked up; ORCID (a did-schema prefix) is not in this list.
            prefixes = struct('lookup', {{'CL', 'NCBITaxon'}}, 'lookupMessage', '');
            terms = struct('label', {'a', 'b', 'c', 'd', 'e', 'f'}, ...
                'ontology', {'CL', 'FBbt', 'EMPTY', '', 'ncbitaxon', 'ORCID'}, ...
                'unsupported', false);
            t = ndi.v2.writer.markUnsupported(terms, prefixes);
            testCase.verifyFalse(t(1).unsupported, 'a supported prefix is not flagged');
            testCase.verifyTrue(t(2).unsupported, 'a prefix not in the lookup list is unsupported');
            testCase.verifyFalse(t(3).unsupported, 'an EMPTY term is supported (empty-ontology files it)');
            testCase.verifyFalse(t(4).unsupported, 'no ontology, nothing to look up');
            testCase.verifyFalse(t(5).unsupported, 'prefixes compare ignoring case');
            testCase.verifyTrue(t(6).unsupported, ...
                'a prefix did-schema knows but the lookup list lacks is unsupported');
            % a `known` list in PREFIXES (the old shape) is not read
            old = struct('lookup', {{'CL'}}, 'lookupMessage', '', 'known', {{'orcid'}});
            t = ndi.v2.writer.markUnsupported(terms(6), old);
            testCase.verifyTrue(t.unsupported, 'did-schema''s prefixes are not a lookup list');
            % EMPTY is supported even if the lookup list lacked it
            t = ndi.v2.writer.markUnsupported(terms(3), struct('lookup', {{'CL'}}, ...
                'lookupMessage', ''));
            testCase.verifyFalse(t.unsupported);
            % the lookup list not read: not measured, never "supported"
            unread = struct('lookup', [], 'lookupMessage', 'not on the path');
            t = ndi.v2.writer.markUnsupported(terms, unread);
            testCase.verifyEmpty(t(1).unsupported, 'not measured');
            testCase.verifyEmpty(t(2).unsupported, 'not measured');
            testCase.verifyFalse(t(3).unsupported);
            testCase.verifyFalse(t(4).unsupported);
            testCase.verifyEmpty(t(6).unsupported, ...
                'not measured, even for a prefix did-schema knows');
        end

        function testASynonymIsCheckedUnderItsSpelling(testCase)
            % a staged ontology written as a did-schema synonym is checked
            % under the prefix did-schema spells it as (PREFIXES.spelling,
            % which ndi.v2.writer.context sets to the same
            % ndi.v2.prefixSpelling CTX.ontologyLookup spells ONT with), so
            % the relay files no lookup issue for a prefix that has a lookup.
            % The registry is a cut of did-schema's, written here.
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
            fid = fopen(fullfile(d, 'CURIE_lookups_meta.json'), 'w');
            fwrite(fid, ['{"prefixes": {' ...
                '"ncbitaxon": {"spelling": "NCBITaxon", "synonyms": ["taxon", "NCBIT"]},' ...
                '"rrid": {"spelling": "RRID", "synonyms": []},' ...
                '"cellosaurus": {"spelling": "RRID", "synonyms": ["CVCL"],' ...
                '  "written_as": {"prefix": "rrid", "id_prefix": "CVCL_"}},' ...
                '"addgene": {"spelling": "RRID", "synonyms": [],' ...
                '  "written_as": {"prefix": "rrid", "id_prefix": "Addgene_"}},' ...
                '"placeholder": {"spelling": "placeholder", "synonyms": []}' ...
                '}}'], 'char');
            fclose(fid);
            ix = ndi.v2.curiePrefixes(d);
            spell = @(o) ndi.v2.prefixSpelling(o, ix);
            prefixes = struct('lookup', {{'NCBITaxon', 'RRID', 'CL'}}, 'lookupMessage', '', ...
                'spelling', spell, 'spellingNames', double(ix.names.Count));
            names = {'taxon', 'cellosaurus', 'addgene', 'CVCL', 'ZZZ', 'placeholder', 'cl', 'EMPTY', ''};
            terms = struct('label', names, 'ontology', names, 'unsupported', false);
            t = ndi.v2.writer.markUnsupported(terms, prefixes);
            testCase.verifyFalse(t(1).unsupported, 'taxon is checked as NCBITaxon');
            testCase.verifyFalse(t(2).unsupported, 'cellosaurus is checked as RRID');
            testCase.verifyFalse(t(3).unsupported, 'addgene is checked as RRID');
            testCase.verifyFalse(t(4).unsupported, 'CVCL is checked as RRID');
            testCase.verifyTrue(t(5).unsupported, 'an unknown prefix is still unsupported');
            testCase.verifyTrue(t(6).unsupported, 'placeholder stays unsupported');
            testCase.verifyFalse(t(7).unsupported, 'a prefix did-schema does not know, as written');
            testCase.verifyFalse(t(8).unsupported);
            testCase.verifyFalse(t(9).unsupported);
            testCase.verifyEqual({t.ontology}, names, 'the staged ontology is kept as staged');
            % the spelling the lookup is asked under
            testCase.verifyEqual(spell('taxon'), 'NCBITaxon');
            testCase.verifyEqual(spell('cellosaurus'), 'RRID');
            % without the synonyms (no did-schema list read), as written
            unread = ndi.v2.curiePrefixes('');
            prefixes.spelling = @(o) ndi.v2.prefixSpelling(o, unread);
            t = ndi.v2.writer.markUnsupported(terms(1:2), prefixes);
            testCase.verifyTrue(t(1).unsupported, 'no list read: taxon is checked as written');
            testCase.verifyTrue(t(2).unsupported, 'no list read: cellosaurus is checked as written');
        end

        function testTheOntologyPackageLooksUpThePrefixesOfIssue23(testCase)
            % [lookups for every prefix did-schema knows] (Jess Haley,
            % 2026-12-26; Waltham-Data-Science/ndi-ontology-matlab#23,
            % built in ndi-ontology-matlab#24): with ndi-ontology-matlab's
            % own list (ndi.ontology.getPrefixOntologyMappings, as
            % ndi.v2.writer.context reads it), the prefixes #23 names are
            % supported, except placeholder, which names nothing to look up.
            testCase.assumeNotEmpty(which('ndi.ontology'), 'ndi-ontology-matlab is not on the path');
            m = ndi.ontology.getPrefixOntologyMappings();
            lookup = reshape(arrayfun(@(x) char(x.prefix), m, 'UniformOutput', false), 1, []);
            testCase.assertNotEmpty(lookup, 'denominator: the lookup list holds no prefix');
            looked = {'doi', 'orcid', 'ror', 'pubmed', 'pmc', 'swh', 'emapa', 'fbbi', ...
                'fbdv', 'genepio', 'nbo', 'wbbt', 'wbphenotype', 'allen_ccf_v3', ...
                'openminds', 'ndicloud'};
            names = [looked, {'placeholder'}];
            terms = struct('label', names, 'ontology', names, 'unsupported', false);
            t = ndi.v2.writer.markUnsupported(terms, struct('lookup', {lookup}, 'lookupMessage', ''));
            for k = 1:numel(looked)
                testCase.verifyFalse(t(k).unsupported, ...
                    sprintf('%s has a lookup in ndi-ontology-matlab (#24)', looked{k}));
            end
            testCase.verifyTrue(t(end).unsupported, 'placeholder stays without a lookup');
        end

        function testABindingRowsShapesAreReadInBothForms(testCase)
            % did-schema [shared variables are split by measurement] (Jess
            % Haley, 2026-12-26; did-schema#644, #648): a row has a
            % top-level class and value_kind, or `shapes`, never both
            legacy = jsondecode(['{"variable": {"node": "NCIT:C43531", "name": "Developmental Stage"}, ' ...
                '"class": ["observation", "calculation"], "value_kind": "term"}']);
            s = ndi.v2.writer.bindingShapes(legacy);
            testCase.verifyNumElements(s, 1);
            testCase.verifyEqual(s.class, {'observation', 'calculation'});
            testCase.verifyEqual(s.value_kind, 'term');
            s = ndi.v2.writer.bindingShapes(jsondecode(['{"variable": {"node": "x", "name": "y"}, ' ...
                '"class": "assertion", "value_kind": "term"}']));
            testCase.verifyEqual(s.class, {'assertion'}, 'one class name');
            s = ndi.v2.writer.bindingShapes(neuralResponseRow());
            testCase.verifyNumElements(s, 2);
            testCase.verifyEqual(s(1).class, {'calculation'});
            testCase.verifyEqual(s(1).value_kind, 'harmonic_component');
            testCase.verifyNumElements(s(2).class, 6);
            testCase.verifyEqual(s(2).class{1}, 'tuning_curve_calculation');
            testCase.verifyEqual(s(2).value_kind, 'tuning_curve');
            testCase.verifyEmpty(ndi.v2.writer.bindingShapes(struct('variable', struct('node', 'x', 'name', 'y'))), ...
                'a row with neither form has no shapes');
        end

        function testABindingIsNarrowedToThePairingAUseTakes(testCase)
            s = ndi.v2.writer.bindingShapes(neuralResponseRow());
            R = struct('found', true, 'value_kind', s(1).value_kind, 'class', {s(1).class}, 'shapes', s);
            tuning = {'orientation_direction_tuning_calculation', 'tuning_curve_calculation', ...
                'calculation', 'interaction', 'statement'};
            is = @(k) @(x) strcmp(x, k);
            N = ndi.v2.writer.bindingShape(R, tuning, is('tuning_curve'));
            testCase.verifyEqual(N.value_kind, 'tuning_curve', 'a tuning calculator''s tuning curve');
            testCase.verifyTrue(any(strcmp(N.class, 'orientation_direction_tuning_calculation')));
            N = ndi.v2.writer.bindingShape(R, {'calculation', 'interaction', 'statement'}, is('harmonic_component'));
            testCase.verifyEqual(N.value_kind, 'harmonic_component');
            testCase.verifyEqual(N.class, {'calculation'});
            N = ndi.v2.writer.bindingShape(R, {'calculation', 'interaction', 'statement'}, is('mass'));
            testCase.verifyEqual(N.value_kind, 'harmonic_component', ...
                'a bound class with another value kind keeps that class''s pairing (a new value kind)');
            N = ndi.v2.writer.bindingShape(R, {'observation', 'interaction', 'statement'}, is('tuning_curve'));
            testCase.verifyEqual(N.value_kind, 'tuning_curve');
            testCase.verifyNumElements(N.class, 7, 'no pairing covers the class: every bound class is listed');
            N = ndi.v2.writer.bindingShape(R, {}, is('tuning_curve'));
            testCase.verifyEqual(N.value_kind, 'tuning_curve', 'an entry has no class: its value kind picks');
            one = R;
            one.shapes = s(1);
            testCase.verifyEqual(ndi.v2.writer.bindingShape(one, tuning, is('tuning_curve')), one, ...
                'one pairing: unchanged');
            plain = rmfield(R, 'shapes');
            testCase.verifyEqual(ndi.v2.writer.bindingShape(plain, tuning, is('tuning_curve')), plain, ...
                'no shapes: unchanged');
        end

        function testTheRegistrysRowsHaveShapes(testCase)
            % every subject_statement_bindings row of the loaded did-schema
            % registry reads as one or more pairings; once did-schema#648
            % lands, neural response (EMPTY:0000398) reads as its two. Passes
            % before #648 (no such row) and after.
            p = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(p) && isfile(ndi.v2.schemaFile(p, 'binding_registry_meta.json')), ...
                'DID_SCHEMA_PATH has no binding_registry_meta.json');
            reg = jsondecode(fileread(ndi.v2.schemaFile(p, 'binding_registry_meta.json')));
            rows = reg.subject_statement_bindings;
            if isstruct(rows)
                rows = num2cell(rows);
            end
            testCase.assertNotEmpty(rows);
            nr = [];
            for k = 1:numel(rows)
                s = ndi.v2.writer.bindingShapes(rows{k});
                testCase.verifyNotEmpty(s, sprintf('row %d reads as no pairing', k));
                for j = 1:numel(s)
                    testCase.verifyNotEmpty(s(j).class, sprintf('row %d, pairing %d: no class', k, j));
                    testCase.verifyNotEmpty(s(j).value_kind, sprintf('row %d, pairing %d: no value kind', k, j));
                end
                if strcmp(char(rows{k}.variable.node), 'EMPTY:0000398')
                    nr = s;
                end
            end
            if isempty(nr)
                testCase.log(1, 'no neural response row in this registry (did-schema#648 not merged)');
                return;
            end
            testCase.verifyEqual({nr.value_kind}, {'harmonic_component', 'tuning_curve'});
            R = struct('found', true, 'value_kind', nr(1).value_kind, 'class', {nr(1).class}, 'shapes', nr);
            N = ndi.v2.writer.bindingShape(R, {'contrast_tuning_calculation', 'tuning_curve_calculation', ...
                'calculation', 'interaction', 'statement'}, @(x) strcmp(x, 'tuning_curve'));
            testCase.verifyEqual(N.value_kind, 'tuning_curve');
        end
    end
end

function row = neuralResponseRow()
% did-schema#648's neural response row, as jsondecode reads it
row = jsondecode(['{"variable": {"node": "EMPTY:0000398", "name": "neural response"}, ' ...
    '"shapes": [{"class": "calculation", "value_kind": "harmonic_component"}, ' ...
    '{"class": ["tuning_curve_calculation", "orientation_direction_tuning_calculation", ' ...
    '"contrast_tuning_calculation", "spatial_frequency_tuning_calculation", ' ...
    '"temporal_frequency_tuning_calculation", "speed_tuning_calculation"], ' ...
    '"value_kind": "tuning_curve"}], "kind_defining": false, "term_valued": false}']);
end
