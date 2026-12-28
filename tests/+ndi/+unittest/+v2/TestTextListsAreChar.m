classdef TestTextListsAreChar < matlab.unittest.TestCase
%TESTTEXTLISTSARECHAR NDI writes and reads a list of text the same whether the schema types it `string` or `char`.
%
%   Decided by Jess Haley, 2026-12-27 [one consistency batch] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; the 2026-12-27 v2 schema
%   review's D7; Waltham-Data-Science/did-schema#670, VH-Lab/NDI-matlab#1503):
%   the three fields did-schema types `string` (entity.global_identifiers,
%   ingestion_manifest.file_paths, a covariate's `text`) become `char` with
%   mustBeScalar false, as every other list is its primitive, code first.
%   DID-matlab builds and validates both spellings the same
%   (VH-Lab/DID-matlab#760, did2.unittest.testTextListsAreChar). NDI holds
%   no check of its own on the `string` type: its readers take the values
%   as given (ndi.v2.blockOf, ndi.vintage.manifestFiles), and the writer's
%   template reads a list of plain values by mustBeScalar and parses `char`
%   and `string` cells alike (ndi.v2.writer.columns, ndi.v2.writer.parseCell).
%   These tests hold NDI to that:
%     * an entity NDI builds (ndi.setup.V2.entityDocuments) carries the same
%       identifiers on both, and validates on both;
%     * the writer's template (ndi.v2.writer.kindSpec) gives the same
%       identifier list sheet on both, and its cells parse the same.
%
%   The class setup copies the loaded schema set and, in the COPY only,
%   retypes every field declared `"type": "string"` to `"char"`. The
%   denominator (declarations retyped, class files touched) is printed
%   first. Once did-schema retypes the fields, the copy holds no `string`
%   and both sides are the real schema.
%
%   Filtered (never passed) without did2.build or a v2 DID_SCHEMA_PATH.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   CI is the first run.

    properties
        Src = ''   % the loaded schema set
        Tmp = ''   % its copy, `string` retyped `char`
        Sid = ''
    end

    methods (TestClassSetup)
        function fixture(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
            testCase.Src = did2.schema.cache.shared().schemaPath;
            tmp = tempname;
            mkdir(tmp);
            testCase.addTeardown(@() rmdir(tmp, 's'));
            did2.schema.cache.copySchemaSet(testCase.Src, tmp);
            [files, n] = retypeStringFields(tmp);
            fprintf(['TestTextListsAreChar: %d `string` declaration(s) retyped `char` in ' ...
                '%d class file(s) of the copy: %s\n'], n, numel(files), strjoin(files, ', '));
            testCase.Tmp = tmp;
            testCase.Sid = did.ido.unique_id();
            src = testCase.Src;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
        end
    end

    methods (Test)
        function testTheCopyTypesTheIdentifiersChar(testCase)
            % the premise: on the copy, global_identifiers is a `char` list
            testCase.onSchema(testCase.Tmp);
            def = fieldDefOf(did2.schema.cache.shared().getClass('entity'), 'global_identifiers');
            testCase.assertNotEmpty(def, 'entity declares no global_identifiers');
            testCase.verifyEqual(char(def.type), 'char');
            testCase.verifyFalse(logical(def.mustBeScalar));
        end

        function testAnEntitysIdentifiersAreTheSameOnBoth(testCase)
            ids = struct('scheme', {'ORCID', 'doi'}, ...
                'value', {'0000-0002-1825-0097', '10.1234/abc'});
            got = cell(1, 2);
            count = zeros(1, 2);
            paths = {testCase.Src, testCase.Tmp};
            id = did.ido.unique_id();
            for s = 1:2
                testCase.onSchema(paths{s});
                % validated (entityDocuments' default): a `char` list is
                % accepted where a `string` one was
                docs = ndi.setup.V2.entityDocuments('person', ...
                    struct('name', 'Ada Lovelace', 'global_identifier', ids), struct(), ...
                    'SessionId', testCase.Sid, 'Id', id);
                count(s) = numel(docs);
                gid = ndi.v2.blockOf(docs{1}, 'entity', 'global_identifiers', {});
                got{s} = reshape(cellstr(gid), 1, []);
                testCase.verifyNumElements(got{s}, 2, sprintf('schema %d: %s', s, strjoin(got{s}, ', ')));
            end
            testCase.verifyEqual(got{2}, got{1}, 'the same identifiers on both');
            testCase.verifyEqual(count(2), count(1), 'the same documents on both');
        end

        function testTheTemplatesIdentifierSheetIsTheSameOnBoth(testCase)
            sheet = cell(1, 2);
            paths = {testCase.Src, testCase.Tmp};
            for s = 1:2
                testCase.onSchema(paths{s});
                spec = ndi.v2.writer.kindSpec('entity', 'organism');
                at = find(strcmp({spec.lists.name}, 'global_identifiers'), 1);
                testCase.assertNotEmpty(at, sprintf('schema %d: no global_identifiers list sheet (%s)', ...
                    s, strjoin({spec.lists.name}, ', ')));
                sheet{s} = spec.lists(at);
                testCase.verifyFalse(any(strcmp({spec.main.path}, 'global_identifiers')), ...
                    sprintf('schema %d: the list is a main-sheet column', s));
            end
            testCase.verifyEqual(sheet{2}.parent, sheet{1}.parent);
            testCase.verifyEqual({sheet{2}.columns.path}, {sheet{1}.columns.path});
            % its value column: text on both, parsed the same
            v = cell(1, 2);
            for s = 1:2
                col = sheet{s}.columns(strcmp({sheet{s}.columns.path}, 'value'));
                testCase.assertNumElements(col, 1, sprintf('schema %d: one value column', s));
                testCase.verifyTrue(any(strcmp(char(col.type), {'char', 'string'})), char(col.type));
                [v{s}, present, code] = ndi.v2.writer.parseCell('  ORCID:0000-0002-1825-0097 ', col);
                testCase.verifyTrue(present);
                testCase.verifyEmpty(code, sprintf('schema %d', s));
            end
            testCase.verifyEqual(v{2}, v{1});
            testCase.verifyEqual(v{1}, 'ORCID:0000-0002-1825-0097');
        end
    end

    methods
        function onSchema(testCase, p)
            did2.schema.cache.setSchemaPath(p);
            src = testCase.Src;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
        end
    end
end

function d = fieldDefOf(cls, name)
% the declaration of the top-level field NAME of the class struct CLS ([] when none)
d = [];
fs = cls.fields;
if isstruct(fs), fs = num2cell(fs); end
for k = 1:numel(fs)
    if isfield(fs{k}, 'name') && strcmp(char(fs{k}.name), name)
        d = fs{k};
        return;
    end
end
end

function [files, n] = retypeStringFields(folder)
% retype every `"type": "string"` declaration of the class files of the
% copy at FOLDER (did2.schema.cache.classFilesIn: class files only, not the
% registries) to `"char"`, as text (a jsondecode / jsonencode round trip
% would change what is tested), as DID-matlab's testTextListsAreChar does;
% FILES the files changed, N the declarations
files = {};
n = 0;
classFiles = did2.schema.cache.classFilesIn(folder);
names = classFiles.keys();
pat = '"type":(\s*)"string"';
for k = 1:numel(names)
    f = classFiles(names{k});
    txt = fileread(f);
    m = numel(regexp(txt, pat));
    if m == 0
        continue;
    end
    txt = regexprep(txt, pat, '"type":$1"char"');
    fid = fopen(f, 'w');
    if fid < 0
        error('TestTextListsAreChar:write', 'cannot write %s', f);
    end
    fwrite(fid, txt);
    fclose(fid);
    files{end+1} = names{k}; %#ok<AGROW>
    n = n + m;
end
end
