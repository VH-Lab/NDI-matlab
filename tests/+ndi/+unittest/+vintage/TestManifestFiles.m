classdef TestManifestFiles < matlab.unittest.TestCase
%TESTMANIFESTFILES ndi.vintage.manifestFiles reads a migrated
%   ingestion_manifest's file list under `file_paths` or `files`.
%
%   [manifest file list is file_paths] (Decided by Jess Haley, 2026-12-01,
%   did-schema did_v2_go_forward_class_audit.md; Waltham-Data-Science/
%   did-schema#414): ingestion_manifest stores its file list as `file_paths`,
%   the files' original paths at ingestion; v1's leading 'epochid://<epoch_id>'
%   entry is dropped and "NDI's reader restores it in memory, NDI first".
%   NDI reads both names before did-schema renames the field (siblings
%   first). The documents are written by hand, nested, as a stored manifest
%   holds them: no schema, session or database is needed.
%
%   UNVERIFIED: written without MATLAB; CI is the first place these run.

    methods (Test)
        function testFilePathsGetTheEpochEntryBack(testCase)
            p = struct('ingestion_manifest', struct('file_paths', ...
                {{'/data/a.rhd'; '/data/a.dat'}}));
            f = ndi.vintage.manifestFiles(p, 't00001');
            testCase.verifyEqual(f, {'epochid://t00001'; '/data/a.rhd'; '/data/a.dat'});
            testCase.verifyTrue(ndi.file.navigator.isingested(f));
            testCase.verifyEqual(ndi.file.navigator.ingestedfiles_epochid(f), 't00001');
        end

        function testOneFilePathIsAList(testCase)
            p = struct('ingestion_manifest', struct('file_paths', '/data/a.rhd'));
            f = ndi.vintage.manifestFiles(p, 'e1');
            testCase.verifyEqual(f, {'epochid://e1'; '/data/a.rhd'});
        end

        function testTheOldFilesFieldIsReadAsStored(testCase)
            p = struct('ingestion_manifest', struct('files', ...
                {{'epochid://t00001'; '/data/a.rhd'}}));
            f = ndi.vintage.manifestFiles(p, 'ignored');
            testCase.verifyEqual(f, {'epochid://t00001'; '/data/a.rhd'});
        end

        function testAStatedOldListIsReadAsStored(testCase)
            % a manifest written before the rename states `files` (v1's list,
            % leading entry included); it is read as stored
            p = struct('ingestion_manifest', struct('file_paths', {{'/x'}}, ...
                'files', {{'epochid://old'; '/y'}}));
            testCase.verifyEqual(ndi.vintage.manifestFiles(p, 'e2'), {'epochid://old'; '/y'});
        end

        function testNoListGivesTheEpochEntry(testCase)
            % a v1 list holding only 'epochid://e3' becomes an empty
            % file_paths, which the builder leaves out: the entry comes back
            p = struct('ingestion_manifest', struct('other', 1));
            testCase.verifyEqual(ndi.vintage.manifestFiles(p, 'e3'), {'epochid://e3'});
        end
    end
end
