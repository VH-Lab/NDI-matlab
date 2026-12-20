classdef TestMigrateLocalEtaBTwoRuns < matlab.unittest.TestCase
%TESTMIGRATELOCALETABTWORUNS B migrated in two jobs mints the same ids.
%
%   [migration reliability practices] (b) (Jess Haley, 2026-10-26, did-schema
%   did_v2_go_forward_class_audit.md): "a document the migration mints gets an
%   id derived from its v1 source id and its role, so two runs on the same
%   input are identical and can be diffed". B's workflow
%   (.github/workflows/test-eta-migrate-b.yml) migrates B once in each of two
%   jobs, on two runners; each writes its destination's ids and classes
%   (TestMigrateLocalEtaB/testTheMintedIdsAreWrittenForTheTwoRunsComparison).
%   This class reads the two files (NDI_B_IDS_A, NDI_B_IDS_B) and applies the
%   check TestMigrateLocalEtaB/testTwoRunsOnTheSameInputMintTheSameIds applies
%   to two runs in one job (ndi.unittest.migrate.verifySameMintedIds).
%
%   With neither variable set it skips (run outside that workflow). With one
%   set, or a file missing or empty, it FAILS: the comparison was asked for
%   and cannot be made, which is never a pass.

    methods (Test)
        function testTheTwoJobsMintedTheSameIds(testCase)
            a = getenv('NDI_B_IDS_A');
            b = getenv('NDI_B_IDS_B');
            if isempty(a) && isempty(b)
                assumeFail(testCase, 'NDI_B_IDS_A / NDI_B_IDS_B unset: not in the B workflow');
            end
            [ids1, cls1] = readIds(testCase, a, 'NDI_B_IDS_A');
            [ids2, cls2] = readIds(testCase, b, 'NDI_B_IDS_B');
            ndi.unittest.migrate.verifySameMintedIds(testCase, ids1, cls1, ids2, cls2);
        end
    end
end

function [ids, classes] = readIds(testCase, file, name)
assertNotEmpty(testCase, file, sprintf('%s is unset: the other run''s ids are missing', name));
assertTrue(testCase, isfile(file), sprintf('%s: %s does not exist (did that job write it?)', name, file));
s = jsondecode(fileread(file));
ids = reshape(cellstr(s.ids), 1, []);
classes = reshape(cellstr(s.classes), 1, []);
assertEqual(testCase, numel(ids), double(s.documents), sprintf('%s: id count does not match', name));
assertEqual(testCase, numel(classes), numel(ids), sprintf('%s: one class per id', name));
fprintf('  [B two runs] %s: %d id(s) from %s\n', name, numel(ids), file);
end
