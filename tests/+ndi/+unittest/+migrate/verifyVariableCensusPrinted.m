function rep = verifyVariableCensusPrinted(testCase, corpusName, finalDocs)
%VERIFYVARIABLECENSUSPRINTED Print the per-slot variable-term census and verify its lines were printed.
%
%   REP = ndi.unittest.migrate.verifyVariableCensusPrinted(TESTCASE, CORPUSNAME, FINALDOCS)
%   runs ndi.unittest.migrate.printVariableCensus(CORPUSNAME, FINALDOCS) over
%   a corpus's final documents after ndi.migrate.local, echoes what it printed
%   to the log, and verifies that every census line was printed: the totals
%   line with its denominator, the per-slot header, and one row per bound
%   `variable` slot (ndi.unittest.migrate.variableCensusLinesMissing).
%
%   It verifies that the lines are PRINTED, NOT WHAT THEY SAY. No count is
%   asserted: did-schema #89 switches a corpus's variable bindings to
%   `required` only once the team has read these numbers ([variable terms
%   registered before required], [unmeasured variable slots measured in NDI's
%   runs], Jess Haley, 2026-11-19 and 2026-11-30, did-schema
%   did_v2_go_forward_class_audit.md). What fails is a run that printed no
%   census: before this check, a census that could not find DID-matlab's
%   helper printed NOT MEASURED and the test still passed.

rep = [];
out = evalc('rep = ndi.unittest.migrate.printVariableCensus(corpusName, finalDocs);');
fprintf('%s', out);
missing = ndi.unittest.migrate.variableCensusLinesMissing(out, corpusName);
testCase.verifyEmpty(missing, sprintf(['the variable-term census for %s did not print: %s'], ...
    corpusName, strjoin(missing, '; ')));
end
