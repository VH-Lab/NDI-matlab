classdef TestFlatFieldRenames < matlab.unittest.TestCase
%TESTFLATFIELDRENAMES The fields renamed with the flat layout: old names on a nested schema, new names on a flat one.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-01 [field renames for consistency]: global_identifier ->
%   global_identifiers; file_pattern -> file_patterns; epoch_map_pattern ->
%   probe_map_patterns; epoch_map_format -> probe_map_class; filename ->
%   file_name; epoch_parameter_reader.file_regex -> file_patterns (a
%   one-entry list). (acquisition_reader keeps `reader_string` on the
%   did-schema flat switch: the reader design is undecided; a `format`
%   term is still read.) And [timestamps, entity_type and text_kind], the file
%   part: file_created -> file_creation_timestamp, file_modified ->
%   file_modification_timestamp (Waltham-Data-Science/did-schema#414).
%
%   The class setup loads a set that keeps epoch_file_pattern
%   (ndi.unittest.flat.useConfigurationSchema: did-schema `main` retires it,
%   so CI reads did-schema at 8f79be1d, whose class files declare the old
%   names) and takes two copies of it:
%     Tmp   the renamed fields declared under their new names (entity.json,
%           epoch_file_pattern.json, data_body.json), as did-schema `main`
%           declares them;
%     Kept  the old names declared.
%   Each copy is renamed only where it does not already declare the name it
%   is made to declare.
%   A rename is routed through the class that declares the field and made
%   only when that class declares the new name and not the old one, so a
%   field of another class with the same name keeps its name, and Kept
%   keeps the old names. These tests check NDI's choice of name
%   (ndi.v2.fieldName and the readers and writers that ask it), not a
%   build against the switched schema; documents are built by hand. Until
%   2026-12-12 the class also checked the old names on a nested schema set;
%   that layout's code is removed ([no nested v2; layout switch is
%   temporary]).
%
%   Filtered (never passed) without did2.build or a v2 DID_SCHEMA_PATH.

    properties
        Src = ''   % the loaded schema set
        Tmp = ''   % its copy, the new names declared
        Kept = ''  % its copy with the old names declared
    end

    methods (TestClassSetup)
        function fixture(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
            ndi.unittest.flat.useConfigurationSchema(testCase);
            testCase.Src = did2.schema.cache.shared().schemaPath;
            pairs = renamePairs();
            tmp = tempname;
            mkdir(tmp);
            testCase.addTeardown(@() rmdir(tmp, 's'));
            did2.schema.cache.copySchemaSet(testCase.Src, tmp);
            for k = 1:size(pairs, 1)
                renameDeclared(ndi.v2.schemaFile(tmp, [pairs{k, 3} '.json']), ...
                    pairs{k, 1}, pairs{k, 2});
            end
            testCase.Tmp = tmp;
            kept = tempname;
            mkdir(kept);
            testCase.addTeardown(@() rmdir(kept, 's'));
            did2.schema.cache.copySchemaSet(testCase.Src, kept);
            for k = 1:size(pairs, 1)
                renameDeclared(ndi.v2.schemaFile(kept, [pairs{k, 3} '.json']), ...
                    pairs{k, 2}, pairs{k, 1});
            end
            testCase.Kept = kept;
            src = testCase.Src;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
        end
    end

    methods (Test)
        function testFieldNameIsTheNewNameOnAFlatSchema(testCase)
            testCase.onSchema(testCase.Tmp);
            pairs = renamePairs();
            fprintf('flat schema: %d renamed fields\n', size(pairs, 1));
            testCase.assertGreaterThan(size(pairs, 1), 0, 'the denominator');
            for k = 1:size(pairs, 1)
                testCase.verifyEqual(ndi.v2.fieldName(pairs{k, 1}), pairs{k, 2});
                testCase.verifyEqual(ndi.v2.fieldName(pairs{k, 2}), pairs{k, 2});
            end
            testCase.verifyEqual(ndi.v2.fieldName('local_identifier'), 'local_identifier');
            % a path: its first segment is the field
            testCase.verifyEqual(ndi.v2.fieldName('filename.x'), 'file_name.x');
            testCase.verifyEqual(ndi.v2.layoutPath('data_body', 'filename'), 'file_name');
            q = ndi.v2.classFieldQuery('data_body', 'filename', 'exact_string', 'a.bin', '');
            testCase.verifyTrue(any(strcmp({q.searchstructure.field}, 'file_name')), ...
                'the flat query asks file_name');
            testCase.verifyFalse(any(strcmp({q.searchstructure.field}, 'filename')), ...
                'the flat query asks the old name');
        end

        function testARenameIsMadeOnlyThroughItsDeclaringClass(testCase)
            testCase.onSchema(testCase.Tmp);
            pairs = renamePairs();
            fprintf('flat schema: %d renamed fields checked by class\n', size(pairs, 1));
            testCase.assertGreaterThan(size(pairs, 1), 0, 'the denominator');
            for k = 1:size(pairs, 1)
                testCase.verifyEqual(ndi.v2.flatFieldName(pairs{k, 3}, pairs{k, 1}), pairs{k, 2}, ...
                    sprintf('%s.%s, through its declaring class', pairs{k, 3}, pairs{k, 1}));
                testCase.verifyEqual(ndi.v2.fieldName(pairs{k, 1}, pairs{k, 3}), pairs{k, 2});
                % a class that does not declare the field keeps the name
                other = 'acquisition_reader';
                testCase.verifyEqual(ndi.v2.flatFieldName(other, pairs{k, 1}), pairs{k, 1}, ...
                    sprintf('%s.%s was renamed though %s does not declare %s', ...
                    other, pairs{k, 1}, other, pairs{k, 2}));
            end
            % a subclass of the declaring class is renamed
            testCase.verifyEqual(ndi.v2.flatFieldName('sampled_body', 'filename'), 'file_name');
            % a flat schema that still declares the old names keeps them
            testCase.onSchema(testCase.Kept);
            for k = 1:size(pairs, 1)
                testCase.verifyEqual(ndi.v2.fieldName(pairs{k, 1}), pairs{k, 1}, ...
                    sprintf('%s: the schema still declares the old name', pairs{k, 1}));
            end
            % and a flat document is still read under either name
            e = flatEntity();
            e.global_identifiers = {'RRID:1'};
            testCase.verifyEqual(ndi.v2.blockOf(e, 'entity', 'global_identifier'), {'RRID:1'});
        end

        function testAFlatDocumentIsReadAndWrittenUnderEitherName(testCase)
            testCase.onSchema(testCase.Tmp);
            e = flatEntity();
            e.global_identifiers = {'RRID:IMSR_JAX:000664'};
            testCase.assertTrue(ndi.v2.isFlatDocument(e));
            testCase.verifyEqual(ndi.v2.blockOf(e, 'entity', 'global_identifier'), ...
                {'RRID:IMSR_JAX:000664'}, 'the old name reads the flat field');
            testCase.verifyEqual(ndi.v2.blockOf(e, 'entity', 'global_identifiers'), ...
                {'RRID:IMSR_JAX:000664'});
            e2 = ndi.v2.setBlockField(rmfield(e, 'global_identifiers'), 'entity', ...
                'global_identifier', {'RRID:1'});
            testCase.verifyTrue(isfield(e2, 'global_identifiers'), 'written under the flat name');
            testCase.verifyFalse(isfield(e2, 'global_identifier'), 'the old name was written');
        end

        function testANestedBodyIsLaidOutUnderTheFlatNames(testCase)
            testCase.onSchema(testCase.Tmp);
            b = struct();
            b.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
                'superclasses', struct('class_name', 'base'));
            b.depends_on = struct('name', {}, 'value', {});
            b.base = struct('id', 'e_1', 'creation_timestamp', '2026-12-10T00:00:00Z');
            b.entity = struct('name', 'x', 'global_identifier', {{'RRID:1'}});
            f = ndi.v2.layoutBody(b);
            testCase.verifyTrue(isfield(f, 'global_identifiers'));
            testCase.verifyFalse(isfield(f, 'global_identifier'));
        end

        function testReaderFormatTerms(testCase)
            % no schema needed: the table (EDAM terms checked on OLS4)
            [t, ok] = ndi.daq.readerFormatTerm('tiffstack');
            testCase.verifyTrue(ok);
            testCase.verifyEqual(t, struct('node', 'EDAM:format_3591', 'name', 'TIFF'));
            [t, ok] = ndi.daq.readerFormatTerm('TIF');
            testCase.verifyTrue(ok, 'reader strings compare ignoring case');
            testCase.verifyEqual(t.node, 'EDAM:format_3591');
            [t, ok] = ndi.daq.readerFormatTerm('video', 'FileExtension', '.mp4');
            testCase.verifyTrue(ok);
            testCase.verifyEqual(t.node, 'EDAM:format_3997');
            [~, ok] = ndi.daq.readerFormatTerm('video');
            testCase.verifyFalse(ok, 'the video reader alone names no one format');
            [t, ok] = ndi.daq.readerFormatTerm('RHD');
            testCase.verifyFalse(ok, 'Intan RHD has no format term yet');
            testCase.verifyEmpty(t);
        end

        function testTheReaderStringIsReadFromEitherShape(testCase)
            testCase.onSchema(testCase.Tmp);
            % what NDI writes on every schema: `reader_string`, flat here
            r = flatReader(struct('node', 'EDAM:format_3591', 'name', 'TIFF'));
            r = rmfield(r, 'format');
            r.reader_string = 'RHD';
            testCase.verifyEqual(ndi.daq.readerStringOf(ndi.document(r)), 'RHD');
            r = flatReader(struct('node', 'EDAM:format_3591', 'name', 'TIFF'));
            testCase.verifyEqual(ndi.daq.readerStringOf(ndi.document(r)), 'tiffstack');
            r = flatReader(struct('node', 'EDAM:format_3997', 'name', 'MPEG-4'));
            testCase.verifyEqual(ndi.daq.readerStringOf(ndi.document(r)), 'video');
            r = flatReader(struct('node', 'EDAM:format_1915', 'name', 'Format'));
            testCase.verifyError(@() ndi.daq.readerStringOf(ndi.document(r)), ...
                'NDI:daq:readerStringOf:unknownFormat');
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

function pairs = renamePairs()
% {old name, new name, declaring class}
pairs = {'global_identifier', 'global_identifiers',          'entity'; ...
         'file_pattern',      'file_patterns',               'epoch_file_pattern'; ...
         'epoch_map_pattern', 'probe_map_patterns',          'epoch_file_pattern'; ...
         'epoch_map_format',  'probe_map_class',             'epoch_file_pattern'; ...
         'filename',          'file_name',                   'data_body'; ...
         'file_created',      'file_creation_timestamp',     'data_body'; ...
         'file_modified',     'file_modification_timestamp', 'data_body'};
end

function renameDeclared(file, oldName, newName)
% rename the field OLDNAME the class file declares (a text edit of its one
% `"name": "<old>"`; the file must hold exactly one), as
% ndi.unittest.v2.TestFlatFieldNames does. A file that already declares
% NEWNAME, and not OLDNAME, is left as it is.
if ~isfile(file)
    error('TestFlatFieldRenames:anchor', 'no class file %s', file);
end
txt = fileread(file);
pat = ['"name": "' oldName '"'];
if ~contains(txt, pat) && numel(strfind(txt, ['"name": "' newName '"'])) == 1
    return;
end
n = numel(strfind(txt, pat));
if n ~= 1
    error('TestFlatFieldRenames:anchor', '%s holds %d of %s, not 1', file, n, pat);
end
txt = strrep(txt, pat, ['"name": "' newName '"']);
fid = fopen(file, 'w');
if fid < 0
    error('TestFlatFieldRenames:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end

function e = flatEntity()
e = struct();
e.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base'));
e.depends_on = struct('name', {}, 'value', {});
e.id = 'e_1';
e.creation_timestamp = '2026-12-10T00:00:00Z';
e.name = 'x';
end

function r = flatReader(term)
r = struct();
r.document_class = struct('class_name', 'acquisition_reader', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base'));
r.depends_on = struct('name', {}, 'value', {});
r.id = 'r_1';
r.creation_timestamp = '2026-12-10T00:00:00Z';
r.format = term;
end

