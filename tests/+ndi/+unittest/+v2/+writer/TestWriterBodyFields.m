classdef TestWriterBodyFields < matlab.unittest.TestCase
%TESTWRITERBODYFIELDS An attached file's descriptive fields and its value's data_type.
%
%   A statement row with @file or @location writes the file's body
%   (opaque_body). The current import (ndi.setup.V2.recordingDocuments,
%   ndi.setup.conv.haley.sessionDocuments) also writes the body's
%   `file_name`, `size_bytes`, `file_modification_timestamp`, `notes`,
%   `content_hash` and `hash_algorithm`, and the recording's `data_type`
%   (its pixel type). did-schema data_body.json declares the body fields
%   and value.json declares `data_type`. A statement template with the file
%   columns therefore has an optional control column per declared body field
%   ('@<name>'), parsed by its declared type and written onto the body, and
%   an optional `data_type` column (ndi.v2.writer.kindSpec). A row that
%   names @hash_algorithm MD5 or SHA-256 and gives no @content_hash gets the
%   file's hash computed. A given hash of either algorithm is checked
%   against the file. Found by VH-Lab/NDI-matlab#1555 (Haley stage 5),
%   part of VH-Lab/NDI-matlab#1463.
%
%   Plans against ndi.unittest.v2.writer.fakeContext, as TestWriterPlan
%   does. Filtered when did2.build or a v2 schema with `entity` is missing.

    properties
        Store
        Ctx
        Dir
        File
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
            testCase.File = fullfile(testCase.Dir, 'recording.tif');
            fid = fopen(testCase.File, 'w');
            fwrite(fid, 'sixteen-bit pixels');
            fclose(fid);
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = testCase.plan([part('sessions', ses, sheet('main', {'local_identifier'}, {'session_2026_12_01'})), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'}))]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end
    end

    methods (Test)
        function testTheTemplateHasTheDeclaredBodyFieldsAndDataType(testCase)
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            cols = {sp.main.path};
            want = {'@file_name', '@size_bytes', '@file_creation_timestamp', ...
                '@file_modification_timestamp', '@notes', '@content_hash', '@hash_algorithm'};
            % in the order the class files declare them (the opaque_body
            % chain, root first), as every template column is
            c = did2.schema.cache.shared();
            declared = {};
            chain = c.documentChain('opaque_body', '');
            for k = 1:numel(chain)
                s = c.getClass(chain{k});
                if isfield(s, 'fields') && ~isempty(s.fields)
                    % a cell or a struct array, either orientation: one row
                    fl = s.fields;
                    if ~iscell(fl)
                        fl = num2cell(fl);
                    end
                    names = cellfun(@(x) char(x.name), fl, 'UniformOutput', false);
                    declared = [declared, reshape(names, 1, [])]; %#ok<AGROW>
                end
            end
            inOrder = strcat('@', declared(ismember(strcat('@', declared), want)));
            testCase.verifyNumElements(inOrder, 7, 'did-schema data_body declares all seven');
            f = find(strcmp(cols, '@format'));
            testCase.verifyEqual(cols(f+1:f+numel(inOrder)), inOrder, ...
                'one column per declared body field, after @format, in declaration order');
            typ = @(p) sp.main(strcmp(cols, p)).type;
            testCase.verifyEqual(typ('@size_bytes'), 'integer', 'typed as data_body.json declares it');
            testCase.verifyEqual(typ('@file_modification_timestamp'), 'timestamp');
            testCase.verifyEqual(typ('@hash_algorithm'), 'char');
            testCase.verifyFalse(any([sp.main(ismember(cols, want)).required]), 'every one optional');
            testCase.verifyTrue(any(strcmp(cols, 'data_type')), 'data_type is a column (value.json)');
            testCase.verifyFalse(sp.main(strcmp(cols, 'data_type')).required);
            testCase.verifyFalse(any(strcmp(cols, 'external')), 'external stays derived');
            % without the file columns there is neither
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term', 'File', false);
            cols = {sp.main.path};
            testCase.verifyFalse(any(ismember(cols, want)));
            testCase.verifyFalse(any(strcmp(cols, 'data_type')), 'derived, as before');
        end

        function testALocationRowWritesItsBodyFieldsAndDataType(testCase)
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            f = testCase.File;
            info = dir(f);
            rows = sheet('main', {'entity', 'variable.name', '@location', '@format', 'data_type', ...
                '@file_name', '@size_bytes', '@file_modification_timestamp', '@notes', '@hash_algorithm'}, ...
                {'mouse_0001', 'species', f, 'TIFF', 'uint16', 'recording.tif', info.bytes, ...
                 '2026-12-01T10:00:00Z', 'The recording; the source table names it rec 1.', 'md5'});
            [r, w] = testCase.plan(part('statements', sp, rows));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 2, 'the statement and the body it owns');
            isBody = cellfun(@(b) strcmp(b.document_class.class_name, 'opaque_body'), w.adds);
            b = w.adds{isBody};
            s = w.adds{~isBody};
            testCase.verifyEqual(s.data_type, 'uint16', 'the value''s element type, as given');
            testCase.verifyTrue(s.external);
            testCase.verifyEqual(b.file_name, 'recording.tif');
            testCase.verifyEqual(double(b.size_bytes), double(info.bytes));
            testCase.verifyEqual(b.file_modification_timestamp, '2026-12-01T10:00:00Z');
            testCase.verifyEqual(b.notes, 'The recording; the source table names it rec 1.');
            testCase.verifyFalse(isfield(s, 'notes') && ~isempty(s.notes), ...
                'the body''s notes are not the statement''s');
            testCase.verifyEqual(b.hash_algorithm, 'MD5', 'the enum''s spelling');
            testCase.verifyEqual(b.content_hash, lower(ndi.fun.file.MD5(f)), ...
                'computed from the file, as the current import''s Checksums');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % a re-run writes nothing
            [r, w] = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyEmpty(w.adds);
            testCase.verifyEmpty(w.updates);
            % a changed note is a new version of the body only
            rows.cells{1, 9} = 'Re-described.';
            [r, w] = testCase.plan(part('statements', sp, rows), 'Reason', 'note');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.updates, 1, 'only the body is written again');
            testCase.verifyEqual(w.updates(1).doc.id, b.id);
            testCase.verifyEqual(w.updates(1).doc.notes, 'Re-described.');
        end

        function testAGivenHashIsCheckedAndSha256IsComputed(testCase)
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            f = testCase.File;
            sha = lower(ndi.v2.writer.sha256hex(f, true));
            rows = sheet('main', {'entity', 'variable.name', '@file', '@format', '@hash_algorithm'}, ...
                {'mouse_0001', 'species', f, 'TIFF', 'SHA-256'});
            [r, w] = testCase.plan(part('statements', sp, rows));
            testCase.verifyEmpty(r.refusals);
            isBody = cellfun(@(b) strcmp(b.document_class.class_name, 'opaque_body'), w.adds);
            testCase.verifyEqual(w.adds{isBody}.content_hash, sha, 'computed: SHA-256');
            % a given hash that is the file's is written as given
            md5 = lower(ndi.fun.file.MD5(f));
            rows = sheet('main', {'entity', 'variable.name', '@file', '@format', '@content_hash', '@hash_algorithm'}, ...
                {'mouse_0001', 'species', f, 'TIFF', md5, 'MD5'});
            [r, w] = testCase.plan(part('statements', sp, rows));
            testCase.verifyEmpty(r.refusals);
            isBody = cellfun(@(b) strcmp(b.document_class.class_name, 'opaque_body'), w.adds);
            testCase.verifyEqual(w.adds{isBody}.content_hash, md5);
            % a given hash that is not the file's is refused
            rows.cells{1, 5} = repmat('0', 1, 32);
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'hash mismatch');
            testCase.verifyEqual(r.refusals(1).column, '@content_hash');
            % a hash with no algorithm cannot be checked
            rows = sheet('main', {'entity', 'variable.name', '@file', '@format', '@content_hash'}, ...
                {'mouse_0001', 'species', f, 'TIFF', md5});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'hash without algorithm');
            % an algorithm the writer does not compute needs its hash given
            rows = sheet('main', {'entity', 'variable.name', '@file', '@format', '@hash_algorithm'}, ...
                {'mouse_0001', 'species', f, 'TIFF', 'SHA-1'});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'hash not computed');
            rows = sheet('main', {'entity', 'variable.name', '@file', '@format', '@content_hash', '@hash_algorithm'}, ...
                {'mouse_0001', 'species', f, 'TIFF', 'abc123', 'SHA-1'});
            [r, w] = testCase.plan(part('statements', sp, rows));
            testCase.verifyEmpty(r.refusals, 'a SHA-1 given is written as given');
            isBody = cellfun(@(b) strcmp(b.document_class.class_name, 'opaque_body'), w.adds);
            testCase.verifyEqual(w.adds{isBody}.content_hash, 'abc123');
        end

        function testTheFileColumnsNeedAFile(testCase)
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', '@file_name'}, ...
                {'mouse_0001', 'species', 'recording.tif'});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'body field without file');
            testCase.verifyEqual(r.refusals(1).column, '@file_name');
            rows = sheet('main', {'entity', 'variable.name', 'data_type'}, ...
                {'mouse_0001', 'species', 'uint8'});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'data type without file');
            testCase.verifyEqual(r.refusals(1).column, 'data_type');
            % a cell is parsed by the field's declared type
            rows = sheet('main', {'entity', 'variable.name', '@location', '@format', '@size_bytes'}, ...
                {'mouse_0001', 'species', testCase.File, 'TIFF', 'big'});
            r = testCase.plan(part('statements', sp, rows));
            testCase.verifyEqual(r.refusals(1).code, 'wrong type');
            testCase.verifyEqual(r.refusals(1).column, '@size_bytes');
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end
    end
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
