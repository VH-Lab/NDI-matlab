classdef TestSuggestTermsFile < matlab.unittest.TestCase
%TESTSUGGESTTERMSFILE ndi.v2.suggestTerms saves the submission to a file.
%
%   Jess Haley, 2026-12-21, [term suggestions go through NDI Cloud]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md): "`ndi.v2.suggestTerms`
%   builds the submission and, for now, saves it to a file"
%   (VH-Lab/NDI-matlab#1451, its suggestTerms piece). 'File' writes the
%   submission as JSON and sends nothing; a file already there is refused
%   unless 'Overwrite' is true.
%
%   Filtered when mksqlite, did2.build, the commit log, the staged-term list
%   or a v2 schema with `entity` is missing.

    properties
        Db
        Dir
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log (DID-matlab claude/v2-writer)');
            testCase.assumeTrue(ismember('stagedTerms', methods('did2.database.sqlitedb')), ...
                'the database keeps no staged-term list (DID-matlab claude/writer-staged-terms)');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods (TestMethodSetup)
        function stagedTermInADatabase(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.Db = did2.database.sqlitedb(fullfile(testCase.Dir, 'writer.sqlite'));
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
            testCase.addTeardown(@() testCase.Db.close());
            db = testCase.Db;
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            row = struct('entity', 'mouse_0001', 'variable', struct('name', 'Species'), ...
                'term', struct('name', 'my odd mouse'));
            staged = struct('label', 'my odd mouse', 'definition', 'a mouse we cannot name yet', ...
                'ontology', 'NCBITaxon', 'node', '');
            r = ndi.statement.create(db, row, 'Direction', 'assertion', 'ValueKind', 'term', ...
                'StagedTerms', staged, 'By', 'tester');
            testCase.assertTrue(r.committed);
        end
    end

    methods (Test)
        function testTheSubmissionIsSavedAsJson(testCase)
            f = fullfile(testCase.Dir, 'term_suggestions.json');
            [sub, submitted] = ndi.v2.suggestTerms(testCase.Db, 'File', f);
            testCase.verifyEmpty(submitted, 'saving sends nothing');
            testCase.assertTrue(isfile(f));
            got = jsondecode(fileread(f));
            testCase.verifyEqual(got.listed, sub.listed, 'denominators first, as returned');
            testCase.verifyEqual(got.listed, 1);
            testCase.verifyNumElements(got.terms, 1);
            testCase.verifyEqual({got.terms(1).label, got.terms(1).definition, got.terms(1).ontology}, ...
                {'my odd mouse', 'a mouse we cannot name yet', 'NCBITaxon'});
            testCase.verifyEqual(jsondecode(jsonencode(sub)), got, 'the file is the submission returned');
        end

        function testAFileAlreadyThereIsRefusedUnlessOverwrite(testCase)
            f = fullfile(testCase.Dir, 'term_suggestions.json');
            fid = fopen(f, 'w');
            fprintf(fid, 'not a submission');
            fclose(fid);
            testCase.verifyError(@() ndi.v2.suggestTerms(testCase.Db, 'File', f), ...
                'ndi:v2:suggestTerms:fileExists');
            testCase.verifyEqual(fileread(f), 'not a submission', 'nothing replaced');
            ndi.v2.suggestTerms(testCase.Db, 'File', f, 'Overwrite', true);
            got = jsondecode(fileread(f));
            testCase.verifyEqual(got.terms(1).label, 'my odd mouse');
        end
    end
end
