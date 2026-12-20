function verifySameMintedIds(testCase, ids1, cls1, ids2, cls2)
%VERIFYSAMEMINTEDIDS Two migrations of one input hold the same ids, each of
%   the same class ([migration reliability practices] (b), Jess Haley,
%   2026-10-26, did-schema did_v2_go_forward_class_audit.md: "a document the
%   migration mints gets an id derived from its v1 source id and its role, so
%   two runs on the same input are identical and can be diffed").
%
%   ndi.unittest.migrate.verifySameMintedIds(TESTCASE, IDS1, CLS1, IDS2, CLS2)
%   IDS* are the sorted base.ids of each run's destination, CLS* each one's
%   class. Nothing is excluded. The counts are printed first, by class,
%   whatever the verdict ("[B two runs]"). Used by
%   TestMigrateLocalEtaB/testTwoRunsOnTheSameInputMintTheSameIds (two runs in
%   one job) and TestMigrateLocalEtaBTwoRuns (each run in its own job).
ids1 = reshape(cellstr(ids1), 1, []);
ids2 = reshape(cellstr(ids2), 1, []);
cls1 = reshape(cellstr(cls1), 1, []);
cls2 = reshape(cellstr(cls2), 1, []);
only1 = setdiff(ids1, ids2);
only2 = setdiff(ids2, ids1);
[common, i1, i2] = intersect(ids1, ids2);
sameClass = strcmp(cls1(i1), cls2(i2));
fprintf(['  [B two runs] DENOMINATOR: run 1 %d id(s), run 2 %d id(s); ' ...
    '%d in both; %d only in run 1, %d only in run 2; %d in both ' ...
    'naming a different class\n'], numel(ids1), numel(ids2), ...
    numel(common), numel(only1), numel(only2), sum(~sameClass));
printByClass('only in run 1', only1, ids1, cls1);
printByClass('only in run 2', only2, ids2, cls2);

verifyGreaterThan(testCase, numel(ids1), 0, ...
    'the first run''s destination holds no document');
verifyEmpty(testCase, only1, sprintf( ...
    '%d id(s) only in run 1: not derived from their source', numel(only1)));
verifyEmpty(testCase, only2, sprintf( ...
    '%d id(s) only in run 2: not derived from their source', numel(only2)));
verifyTrue(testCase, all(sameClass), sprintf( ...
    '%d id(s) name a different class in the two runs', sum(~sameClass)));
end

function printByClass(label, which, ids, classes)
% the ids in WHICH counted by class, and the first few of each
if isempty(which)
    fprintf('  [B two runs] %s: none\n', label);
    return;
end
[~, loc] = ismember(which, ids);
c = classes(loc);
[u, ~, g] = unique(c);
for k = 1:numel(u)
    hit = which(g == k);
    fprintf('  [B two runs] %s: %d %s (e.g. %s)\n', label, numel(hit), u{k}, ...
        strjoin(hit(1:min(3, numel(hit))), ', '));
end
end
