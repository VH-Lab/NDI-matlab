classdef TestVariableCensusPrinted < matlab.unittest.TestCase
%TESTVARIABLECENSUSPRINTED The corpus runs' check that the per-slot variable-term census was printed.
%   ndi.unittest.migrate.variableCensusLinesMissing is what the corpus
%   end-to-end classes (TestMigrateLocalEtaB, ...Dab, ...20211116, ...PRED,
%   ...Soph, ...JHStrains) use, through verifyVariableCensusPrinted, to fail a run that
%   printed no census ([unmeasured variable slots measured in NDI's runs],
%   Jess Haley, 2026-11-30, did-schema did_v2_go_forward_class_audit.md;
%   did-schema #89). These tests pin that it accepts every printed census,
%   whatever its counts, and rejects text that is not one. The fixture text is
%   the format of DID-matlab tests/+did2/+unittest/+helpers/printVariableTerms.m
%   as printed in NDI run 46559918143 (Dab).

    methods (Test)
        function testAPrintedCensusHasEveryLine(testCase)
            out = census('FIX', ['--- VARIABLE TERMS IN FINAL DOCUMENTS (FIX): 36615 document(s), ' ...
                '11888 variable(s); empty node 0; unregistered 0 ---']);
            testCase.verifyEmpty(ndi.unittest.migrate.variableCensusLinesMissing(out, 'FIX'));
        end

        function testCountsDoNotMatterOnlyLines(testCase)
            % nonzero counts, and a census that read no variable at all, are
            % both printed censuses
            out = census('FIX', ['--- VARIABLE TERMS IN FINAL DOCUMENTS (FIX): 10 document(s), ' ...
                '7 variable(s); empty node 3; unregistered 4 ---']);
            testCase.verifyEmpty(ndi.unittest.migrate.variableCensusLinesMissing(out, 'FIX'));
            out = census('FIX', ['--- VARIABLE TERMS IN FINAL DOCUMENTS (FIX): NOT MEASURED ' ...
                '(3 document(s) walked, 0 variables read) ---']);
            testCase.verifyEmpty(ndi.unittest.migrate.variableCensusLinesMissing(out, 'FIX'));
        end

        function testACensusThatMeasuredNothingIsMissingItsLines(testCase)
            out = sprintf(['\n--- VARIABLE TERMS IN FINAL DOCUMENTS (FIX): NOT MEASURED ' ...
                '(did2.unittest.helpers.printVariableTerms is not on the path: x) ---\n']);
            m = ndi.unittest.migrate.variableCensusLinesMissing(out, 'FIX');
            testCase.verifyNumElements(m, 13, 'the totals line, the header and the 11 slot rows');
            out = sprintf(['\n--- VARIABLE TERMS IN FINAL DOCUMENTS (FIX): NOT MEASURED ' ...
                '(0 final documents walked, 0 unreadable) ---\n']);
            testCase.verifyNotEmpty(ndi.unittest.migrate.variableCensusLinesMissing(out, 'FIX'));
        end

        function testAnotherCorpusOrADroppedRowIsMissing(testCase)
            out = census('FIX', ['--- VARIABLE TERMS IN FINAL DOCUMENTS (FIX): 5 document(s), ' ...
                '1 variable(s); empty node 0; unregistered 0 ---']);
            m = ndi.unittest.migrate.variableCensusLinesMissing(out, 'OTHER');
            testCase.verifyNumElements(m, 1);
            testCase.verifySubstring(m{1}, 'totals line');
            cut = regexprep(out, '\n\s*migration\.method\.parameters\[\]\.variable[^\n]*', '');
            m = ndi.unittest.migrate.variableCensusLinesMissing(cut, 'FIX');
            testCase.verifyNumElements(m, 1);
            testCase.verifySubstring(m{1}, 'migration.method.parameters[].variable');
        end

        function testTheRealPrinterPrintsEveryLine(testCase)
            % The census the corpus runs print, over two fixture documents:
            % needs DID-matlab (its tests helper) and a V_eta schema set,
            % which test-eta-migrate-e2e.yml provides and run-tests.yml does not.
            testCase.assumeTrue(~isempty(which('did2.schema.cache')) && ...
                did2.schema.cache.shared().hasClass('entity'), ...
                'no V_eta schema set (did-schema #88, `entity`) where did2.schema.cache looks');
            v = struct('node', 'EMPTY:9999999', 'name', 'not registered');
            docs = {struct('statement', struct('variable', v)), ...
                struct('migration', struct('method', struct('parameters', struct('variable', v))))};
            rep = ndi.unittest.migrate.verifyVariableCensusPrinted(testCase, 'FIX', docs);
            testCase.verifyNotEmpty(rep, 'the helper ran and returned its report');
        end
    end
end

function out = census(corpus, totals)
% A census as printVariableTerms prints it, with TOTALS as its totals line.
rows = { ...
    'statement.variable',                                   7148, 7148, 7148, '0', '0'; ...
    'statement.conditions[].variable',                      7148, 0, 0, '-', 'NOT MEASURED (0 entries read)'; ...
    'directed_relation.conditions[].variable',              5123, 4737, 4737, '0', '0'; ...
    'data_body.conditions[].variable',                      6417, 0, 0, '-', 'NOT MEASURED (0 entries read)'; ...
    'data_body.compression.parameters[].variable',          6417, 0, 0, '-', 'NOT MEASURED (0 entries read)'; ...
    'data.covariates[].variable',                           13565, 0, 0, '-', 'NOT MEASURED (0 entries read)'; ...
    'method.parameters[].variable',                         0, 0, 0, '-', 'NOT MEASURED (0 entries read)'; ...
    'interaction.method.parameters[].variable',             5212, 0, 0, '-', 'NOT MEASURED (0 entries read)'; ...
    'migration.method.parameters[].variable',               1, 1, 2, '0', '0'; ...
    'relation.method.parameters[].variable',                5123, 1, 1, '0', '0'; ...
    'clock_alignment_configuration.method.parameters[].variable', 0, 0, 0, '-', 'NOT MEASURED (0 entries read)'};
out = sprintf('\n  VARIABLE-TERM CENSUS (%s), after ndi.migrate.local: 1 final document(s) given; helper x (y)\n', corpus);
out = [out sprintf('\n%s\n', totals)];
out = [out sprintf(['  per slot: %d slot(s); denominators first (block docs = documents ' ...
    'carrying the slot''s class block; docs = documents with an entry at the slot)\n'], size(rows, 1))];
out = [out sprintf('  %-60s %10s %8s %8s %10s  %s\n', 'slot', 'block docs', 'docs', ...
    'entries', 'empty node', 'unregistered')];
for k = 1:size(rows, 1)
    out = [out sprintf('  %-60s %10d %8d %8d %10s  %s\n', rows{k, :})]; %#ok<AGROW>
end
end
