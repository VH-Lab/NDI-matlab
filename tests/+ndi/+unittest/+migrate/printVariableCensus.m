function rep = printVariableCensus(corpusName, finalDocs)
%PRINTVARIABLECENSUS Print DID-matlab's per-slot variable-term census over NDI's final migrated documents.
%
%   REP = ndi.unittest.migrate.printVariableCensus(CORPUSNAME, FINALDOCS)
%   prints, for the documents of a migrated database AFTER ndi.migrate.local
%   (its second passes included), the variable-term census DID-matlab prints
%   for its own corpus runs: a totals line (documents walked first, the
%   denominator), then one row per bound `variable` slot, a slot with 0
%   entries reading NOT MEASURED.
%
%   WHY IT RUNS HERE ([unmeasured variable slots measured in NDI's runs], Jess
%   Haley, 2026-11-30, did-schema docs/plans/did_v2_go_forward_class_audit.md).
%   DID-matlab's corpus census reads 0 entries in three slots on every corpus,
%   because DID-only runs do not write them:
%     data_body.conditions[].variable              (NDI's second pass,
%     data_body.compression.parameters[].variable   ndi.migrate.internal.ingestedArchiveBodies)
%     migration.method.parameters[].variable       (ndi.migrate.local, via
%                                                   did2.convert.migrationRecord)
%   did-schema switches variable bindings to `required` only once every slot
%   is measured ([variable terms registered before required], [every variable
%   slot measured before required], did-schema #89), so NDI's migrated corpora
%   are measured too.
%
%   THE LOGIC IS DID-MATLAB'S, NOT A COPY. It calls
%   did2.unittest.helpers.printVariableTerms (DID-matlab
%   tests/+did2/+unittest/+helpers/printVariableTerms.m, which calls
%   variableTermsInFinal.m; the eleven slots are DID-matlab #548). NDI's CI
%   puts DID-matlab's `src` on the path, not its `tests`, so when the helper is
%   not already resolvable this adds the `tests` folder of the DID-matlab that
%   did2.convert.v1_to_v2 resolves to (at the END of the path, so it shadows
%   nothing). A DID-matlab whose helper predates the per-slot rows (#548)
%   prints only the totals line; that is said, and the per-slot rows read NOT
%   MEASURED.
%
%   REPORT ONLY. It never throws and asserts nothing. When the helper cannot be
%   found or the walk fails it prints NOT MEASURED and the reason. REP is the
%   helper's report, or [] when nothing was measured.

rep = [];
try
    helper = 'did2.unittest.helpers.printVariableTerms';
    where = 'already on the path';
    if isempty(which(helper))
        where = addDidTests();
    end
    if isempty(which(helper))
        fprintf(['\n--- VARIABLE TERMS IN FINAL DOCUMENTS (%s): NOT MEASURED ' ...
            '(%s is not on the path: %s) ---\n'], corpusName, helper, where);
        return;
    end
    fprintf('\n  VARIABLE-TERM CENSUS (%s), after ndi.migrate.local: %d final document(s) given; helper %s (%s)\n', ...
        corpusName, numel(finalDocs), which(helper), where);
    rep = did2.unittest.helpers.printVariableTerms(corpusName, finalDocs);
    if ~isempty(rep) && ~isfield(rep, 'slots')
        fprintf(['  per slot: NOT MEASURED (this DID-matlab''s variableTermsInFinal ' ...
            'predates the per-slot rows, DID-matlab #548)\n']);
    end
catch err
    fprintf('\n--- VARIABLE TERMS IN FINAL DOCUMENTS (%s): NOT MEASURED (%s) ---\n', ...
        corpusName, err.message);
end
end

function where = addDidTests()
% The `tests` folder of the DID-matlab whose did2.convert.v1_to_v2 is in use:
% <root>/src/did/+did2/+convert/v1_to_v2.m -> <root>/tests.
where = 'did2.convert.v1_to_v2 is not on the path';
f = which('did2.convert.v1_to_v2');
if isempty(f); return; end
root = f;
for k = 1:5
    root = fileparts(root);
end
t = fullfile(root, 'tests');
if ~isfolder(fullfile(t, '+did2', '+unittest', '+helpers'))
    where = sprintf('no DID-matlab tests helpers under %s', t);
    return;
end
addpath(t, '-end');
where = sprintf('added %s to the end of the path', t);
end
