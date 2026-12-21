classdef TestRefusalReport < matlab.unittest.TestCase
%TESTREFUSALREPORT A writer preview's refusals, sorted by hint for review.
%
%   ndi.v2.writer.refusalReport groups a writer report's refusals by the
%   hint each carries ([a refusal hints at its kind], Jess Haley,
%   2026-12-21): likely row error, likely registry gap, can't tell, another
%   variable, another hint, no hint; and writes them as Markdown, the
%   denominators first. The step before an import runs
%   (VH-Lab/NDI-matlab#1463, [the writer checks every row against its
%   binding]). Plain data: needs no database, schema or DID-matlab.

    methods (Test)
        function testRefusalsAreGroupedByTheirHint(testCase)
            r = fakeReport({ ...
                refusal('statements', 1, 'term.node', 'NCIT:C1', 'not in closed list', 'likely error'), ...
                refusal('statements', 2, 'term.node', 'NCIT:C2', 'not in closed list', 'likely gap'), ...
                refusal('statements', 3, 'term.node', 'NCIT:C3', 'not in closed list', 'likely gap'), ...
                refusal('statements', 3, 'variable.node', 'X:1', 'no binding', 'can''t tell'), ...
                refusal('statements', 4, 'mass.grams', '1', 'wrong kind', 'another variable'), ...
                refusal('statements', 5, 'term.node', 'X:2', 'odd', 'some new hint'), ...
                refusal('entities', 7, 'session', 'day_1', 'not placed', '')});
            out = ndi.v2.writer.refusalReport(r);
            testCase.verifyEqual(out.refusals, 7, 'the denominator: every refusal');
            testCase.verifyEqual({out.groups.key}, {'likely_row_error', 'likely_registry_gap', ...
                'cant_tell', 'another_variable', 'other_hint', 'no_hint'});
            testCase.verifyEqual([out.groups.count], [1 2 1 1 1 1]);
            testCase.verifyEqual(sum([out.groups.count]), out.refusals, 'every refusal is in one group');
            gap = out.groups(2);
            testCase.verifyEqual(gap.rows, 2, 'rows 2 and 3');
            testCase.verifyEqual(gap.by_code(1).code, 'not in closed list');
            testCase.verifyEqual(gap.by_code(1).count, 2);
            testCase.verifyEqual(out.groups(6).refusals(1).code, 'not placed');
            testCase.verifyEmpty(out.file);
        end

        function testARefusalWithNoHintFieldHasNoHint(testCase)
            % a writer that gives no hints yet (VH-Lab/NDI-matlab V2 before
            % #1466): every refusal is in no_hint, none is guessed from its code
            ref = struct('part', {'entities', 'statements'}, 'row', {1, 2}, 'sheet', 'main', ...
                'column', {'session', 'term.node'}, 'value', {'d', 'NCIT:C9'}, ...
                'code', {'not placed', 'not in registry'}, 'sentence', {'a', 'b'});
            out = ndi.v2.writer.refusalReport(fakeReport(num2cell(ref)));
            testCase.verifyEqual([out.groups.count], [0 0 0 0 0 2]);
        end

        function testNoRefusalsIsAnEmptyReportWithItsDenominators(testCase)
            r = fakeReport({});
            f = [tempname '.md'];
            testCase.addTeardown(@() deleteIf(f));
            out = ndi.v2.writer.refusalReport(r, f);
            testCase.verifyEqual(out.refusals, 0);
            testCase.verifyEqual([out.groups.count], zeros(1, 6));
            txt = fileread(f);
            testCase.verifySubstring(txt, '## Denominators');
            testCase.verifySubstring(txt, '| entities | main | 3 |');
            testCase.verifySubstring(txt, 'refusals: 0');
        end

        function testTheMarkdownFileListsEveryRefusalWithItsFixes(testCase)
            x = refusal('statements', 2, 'term.node', 'a|b', 'not in closed list', 'likely gap');
            x.hint_reason = 'the term is in the ontology the binding names';
            x.fixes = struct('row', 'use a listed value', 'stage', 'stage the widening');
            r = fakeReport({x, refusal('entities', 1, 'session', 'day_1', 'not placed', '')});
            f = [tempname '.md'];
            testCase.addTeardown(@() deleteIf(f));
            out = ndi.v2.writer.refusalReport(r, f, 'Haley preview', {'statements', 'term: Species'});
            testCase.verifyEqual(out.file, f);
            txt = fileread(f);
            testCase.verifySubstring(txt, '# Haley preview');
            testCase.verifySubstring(txt, '| statements | term: Species |', 'the legend names each part');
            testCase.verifySubstring(txt, '## Likely registry gap (stage the term or binding): 1');
            testCase.verifySubstring(txt, '## No hint (not a binding refusal): 1');
            testCase.verifySubstring(txt, 'a\|b', 'a | in a cell is escaped');
            testCase.verifySubstring(txt, 'the term is in the ontology the binding names');
            testCase.verifySubstring(txt, 'use a listed value');
            testCase.verifySubstring(txt, 'stage the widening');
            % the summary comes before the groups, the denominators first of all
            testCase.verifyLessThan(strfind(txt, '## Denominators'), strfind(txt, '## Summary'));
            testCase.verifyLessThan(strfind(txt, '## Denominators'), strfind(txt, '## Parts'));
        end
    end
end

function r = refusal(part, row, column, value, code, hint)
r = struct('part', part, 'row', row, 'sheet', 'main', 'column', column, 'value', value, ...
    'code', code, 'sentence', sprintf('%s: %s', column, code), 'hint', hint, 'hint_reason', '', ...
    'fixes', struct('row', '', 'stage', ''));
end

function r = fakeReport(refs)
rows = struct('part', {'entities', 'statements'}, 'sheet', 'main', 'rows', {3, 5});
if isempty(refs)
    ref = struct('part', {}, 'row', {}, 'sheet', {}, 'column', {}, 'value', {}, 'code', {}, 'sentence', {});
else
    ref = [refs{:}];
end
r = struct('rows', rows, 'outcomes', struct('create', 8, 'new_version', 0, 'unchanged', 0, ...
    'retract', 0, 'refused', 0), 'refusals', ref, 'committed', false);
end

function deleteIf(f)
if isfile(f)
    delete(f);
end
end
