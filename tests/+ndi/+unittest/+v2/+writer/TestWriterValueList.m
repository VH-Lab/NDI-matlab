classdef TestWriterValueList < matlab.unittest.TestCase
%TESTWRITERVALUELIST A statement whose value has several entries, given on its value list sheet.
%
%   A term assertion with several terms (a dataset's experimental
%   approaches, a study's factors) or a text statement with several texts
%   (a dataset's keywords) was refused by the v2 writer: a row's value cell
%   held one entry (ndi.v2.writer.columns; found by VH-Lab/NDI-matlab#1552,
%   whose current path writes such values with
%   ndi.setup.V2.entityDocuments). A value cell that holds a list (its
%   declaration has mustBeScalar false) and whose entry is flat now has a
%   VALUE LIST sheet named as the cell (`term`, `text`), one row per entry,
%   keyed to its main row by @row and ordered by @index, the way a logical
%   value's booleans are given on `logical.logical` (#1532's fix,
%   ndi.unittest.v2.writer.TestWriterListValues). A one-entry value given
%   in the main columns works as before, with the same key and id.
%
%   The key includes a value of several entries, in the order given
%   (unless the value cell's declaration says `ordered` false:
%   kindSpec's valueListOrdered); a value of one entry is not in the key,
%   so its id is unchanged.
%
%   Planned against ndi.unittest.v2.writer.fakeContext; one case commits a
%   text list to a did2.database.sqlitedb through did2.build (filtered when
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
            [r, w] = testCase.plan([part('sessions', ses, sheet('main', {'local_identifier'}, {'day_1'})), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'}))]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end
    end

    methods (Test)
        function testAListValueCellHasAValueListSheet(testCase)
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            li = find(strcmp({sp.lists.name}, 'term'), 1);
            testCase.assertNotEmpty(li, 'a term value has its value list sheet');
            testCase.verifyEqual(sp.lists(li).parent, 'main');
            testCase.verifyEqual({sp.lists(li).columns.path}, {'@row', '@index', 'node', 'name'});
            testCase.verifyTrue(all(ismember({'term.node', 'term.name'}, {sp.main.path})), ...
                'one entry is still given in the main columns');
            testCase.verifyTrue(sp.valueListOrdered, 'the term cell declares no `ordered` false');
            tx = ndi.v2.writer.kindSpec('statement', 'assertion', 'text');
            li = find(strcmp({tx.lists.name}, 'text'), 1);
            testCase.assertNotEmpty(li, 'a text value has its value list sheet');
            testCase.verifyTrue(all(ismember({'text', 'language'}, {tx.lists(li).columns.path})));
            % a cell whose entry has a list of its own, or a derived
            % canonical number, keeps one entry per row
            ms = ndi.v2.writer.kindSpec('statement', 'observation', 'mass');
            testCase.verifyFalse(any(strcmp({ms.lists.name}, 'mass')), 'a quantity has no value list');
            lg = ndi.v2.writer.kindSpec('statement', 'observation', 'logical');
            testCase.verifyFalse(any(strcmp({lg.lists.name}, 'logical')), ...
                'a logical value''s booleans are already its list (logical.logical)');
        end

        function testSeveralTermsArePlannedInIndexOrder(testCase)
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            % twoTerms(2, 1): NCBITaxon:10090 at @index 2, NCBITaxon:1 at
            % @index 1, given in that sheet order
            [r, w] = testCase.plan(part('statements', sp, testCase.twoTerms(2, 1)));
            testCase.assertEmpty(r.refusals);
            testCase.assertNumElements(w.adds, 1, 'one statement for the two terms');
            t = w.adds{1}.term;
            testCase.verifyNumElements(t, 2);
            testCase.verifyEqual({t.node}, {'NCBITaxon:1', 'NCBITaxon:10090'}, 'in @index order, not sheet order');
            testCase.verifyEqual({t.name}, {'species', 'Mus musculus'}, 'names filled from the registry');
        end

        function testAReRunIsUnchangedAndTheKeyHoldsTheList(testCase)
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            [r, w] = testCase.plan(part('statements', sp, testCase.twoTerms(1, 2)));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            first = r.per_row(1).id;
            r = testCase.plan(part('statements', sp, testCase.twoTerms(1, 2)));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'a re-run never duplicates');
            testCase.verifyEqual(r.per_row(1).id, first);
            % the other order is another value: kept as given
            r = testCase.plan(part('statements', sp, testCase.twoTerms(2, 1)));
            testCase.verifyEqual(r.outcomes.create, 1, 'the entries are keyed in the order given');
            testCase.verifyNotEqual(r.per_row(1).id, first);
        end

        function testAnUnorderedCellKeysItsEntriesAsASet(testCase)
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            sp.valueListOrdered = false;   % as a cell declared `ordered` false
            [r, w] = testCase.plan(part('statements', sp, testCase.twoTerms(1, 2)));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % (a new version needs a reason, so the call gives one)
            r = testCase.plan(part('statements', sp, testCase.twoTerms(2, 1)), 'Reason', 'reordered');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 0);
            testCase.verifyEqual(r.outcomes.unchanged + r.outcomes.new_version, 1, ...
                'the same set of entries is the same statement');
        end

        function testOneEntryKeepsItsKeyWherever(testCase)
            % one entry in the main columns, or alone on the value list
            % sheet: the same statement, and its value is not in its key
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            mainOnly = sheet('main', {'entity', 'variable.name', 'term.node'}, ...
                {'mouse_0001', 'species', 'NCBITaxon:10090'});
            [r, w] = testCase.plan(part('statements', sp, mainOnly));
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(w.adds{1}.term, struct('node', 'NCBITaxon:10090', 'name', 'Mus musculus'));
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            id = r.per_row(1).id;
            onSheet = [sheet('main', {'@row', 'entity', 'variable.name'}, {'s1', 'mouse_0001', 'species'}), ...
                sheet('term', {'@row', '@index', 'node'}, {'s1', 1, 'NCBITaxon:10090'})];
            r = testCase.plan(part('statements', sp, onSheet));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'one entry on the sheet is the same document');
            testCase.verifyEqual(r.per_row(1).id, id);
            changed = sheet('main', {'entity', 'variable.name', 'term.node'}, ...
                {'mouse_0001', 'species', 'NCBITaxon:1'});
            r = testCase.plan(part('statements', sp, changed), 'Reason', 'corrected');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.new_version, 1, ...
                'a changed single entry is a new version of the same statement, as before');
            testCase.verifyEqual(r.per_row(1).id, id);
        end

        function testAValueOnTheMainSheetAndTheListIsRefused(testCase)
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            s = testCase.twoTerms(1, 2);
            s(1).columns{end+1} = 'term.node';
            s(1).cells{1, end+1} = 'NCBITaxon:10090';
            r = testCase.plan(part('statements', sp, s));
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'value and list');
            testCase.verifyEqual(r.refusals(1).sheet, 'term');
        end

        function testAnEntryIsCheckedLikeTheMainColumns(testCase)
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            s = [sheet('main', {'@row', 'entity', 'variable.name'}, {'s1', 'mouse_0001', 'species'}), ...
                sheet('term', {'@row', '@index', 'name'}, {'s1', 1, 'Mus musculus'; 's1', 2, 'my odd mouse'})];
            r = testCase.plan(part('statements', sp, s));
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'not in registry');
            testCase.verifyEqual(r.refusals(1).sheet, 'term');
            [r, w] = testCase.plan(part('statements', sp, s), 'StagedTerms', ...
                struct('label', 'my odd mouse', 'definition', 'a mouse we cannot name yet'));
            testCase.verifyEmpty(r.refusals, 'a staged entry passes as a staged main-column term does');
            testCase.verifyEqual({w.adds{1}.term.node}, {'NCBITaxon:10090', ''});
            testCase.verifyEqual(r.staged_terms(1).fields, {'term'});
        end

        function testTheStructFormGivesSeveralEntriesOnTheSheet(testCase)
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            S = struct('entity', 'mouse_0001', 'variable', struct('name', 'species'), ...
                'term', struct('node', {'NCBITaxon:10090', 'NCBITaxon:1'}, 'name', {'', ''}));
            sh = ndi.v2.writer.readInput(S, [], sp);
            at = find(strcmp({sh.name}, 'term'), 1);
            testCase.assertNotEmpty(at, 'a struct array value goes to the value list sheet');
            testCase.verifyEqual(size(sh(at).cells, 1), 2);
            S.term = struct('node', 'NCBITaxon:10090', 'name', '');
            sh = ndi.v2.writer.readInput(S, [], sp);
            testCase.verifyFalse(any(strcmp({sh.name}, 'term')), 'one entry stays in the main columns');
            testCase.verifyTrue(any(strcmp(sh(1).columns, 'term.node')));
        end

        function testATextListIsCommitted(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log');
            d = tempname;
            mkdir(d);
            db = did2.database.sqlitedb(fullfile(d, 'lists.sqlite'));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() db.close());
            testCase.assumeTrue(ismember('stagedBindings', methods(db)), ...
                'the database keeps no staged-binding list');
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            % the staged variable is confirmed as not the registered
            % "Keyword" (EDAM:data_0968), which the writer finds like it
            % ([any field can take a suggested term]): this case is about
            % the list, not the variable
            spec = ndi.v2.writer.kindSpec('statement', 'assertion', 'text');
            main = sheet('main', {'@row', 'entity', 'variable.name'}, {'s1', 'mouse_0001', 'lab keyword'});
            texts = sheet('text', {'@row', '@index', 'text'}, {'s1', 2, 'foraging'; 's1', 1, 'chemotaxis'});
            r = ndi.v2.batch(db, struct('statements', struct('rows', main, 'sheets', texts, 'spec', spec)), ...
                'StagedTerms', struct('label', 'lab keyword', 'definition', 'a keyword the lab gives', ...
                    'no_registered_match', true), ...
                'StagedBindings', struct('variable', 'lab keyword', 'value_kind', 'text'), 'By', 'tester');
            testCase.verifyEmpty(r.refusals, 'did2.build takes the texts');
            testCase.assertTrue(r.committed);
            v = db.get(r.per_row(1).id).get('text');
            if iscell(v)
                got = cellfun(@(x) char(x.text), v, 'UniformOutput', false);
            else
                got = arrayfun(@(x) char(x.text), v, 'UniformOutput', false);
            end
            testCase.verifyEqual(reshape(got, 1, []), {'chemotaxis', 'foraging'}, 'in @index order');
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end

        function s = twoTerms(~, a, b)
            % species = {Mus musculus, species} at @index A and B
            s = [sheet('main', {'@row', 'entity', 'variable.name'}, {'s1', 'mouse_0001', 'species'}), ...
                 sheet('term', {'@row', '@index', 'node'}, {'s1', a, 'NCBITaxon:10090'; 's1', b, 'NCBITaxon:1'})];
        end
    end
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
