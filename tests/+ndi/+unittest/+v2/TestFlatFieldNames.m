classdef TestFlatFieldNames < matlab.unittest.TestCase
%TESTFLATFIELDNAMES The fields renamed for the flat layout are read and written under their flat names.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Waltham-Data-Science/did-schema#414, decisions of Jess Haley:
%   2026-12-01 [timestamps, entity_type and text_kind] (entity.type ->
%   entity_type), [data_body flag is external] (value.data_body ->
%   external), [document_creation_timestamp] (creation_timestamp ->
%   document_creation_timestamp); 2026-11-30 [flat document layout is the
%   target].
%
%   did-schema `main` declares the flat names. The class setup makes two
%   copies of the loaded set:
%     FLAT     the three declarations renamed BACK to the old names, in the
%              copy only (entity.json `entity_type`, value.json `external`,
%              the root's `document_creation_timestamp`): a flat schema
%              that has not renamed them;
%     RENAMED  the loaded set as it is.
%   The tests check that
%     - on FLAT the old names are kept (the schema declares them);
%     - on RENAMED the flat names are used: by ndi.v2.flatFieldName, by the
%       query paths (layoutPath, classFieldQuery, vocabQuery), by
%       ndi.v2.layoutBody when it writes a hand-built body flat, and
%       ndi.v2.blockOf and ndi.v2.isExternal read either name;
%     - a field of another class with the same name is not renamed.
%   Until 2026-12-12 the class also checked the old names on a nested
%   schema set; that layout's code is removed ([no nested v2; layout switch
%   is temporary]).
%
%   Filtered (never passed) without did2.build or a v2 DID_SCHEMA_PATH.

    properties
        Src = ''          % the loaded schema set
        Flat = ''         % its copy with the old names
        Renamed = ''      % its copy as it is (the flat names)
        Entity = struct() % a hand-built entity body in blocks, as layoutBody takes it
    end

    methods (TestClassSetup)
        function fixture(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
            testCase.Src = did2.schema.cache.shared().schemaPath;
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
            f = did2.build.document('entity', struct( ...
                'type', did2.build.term('', 'organism'), ...
                'local_identifier', 'mouse 7@flat.lab'), 'SessionId', char(did.ido.unique_id()));
            % the same entity as a hand-built body in blocks (ndi.v2.layoutBody's input)
            testCase.Entity = struct('document_class', f.document_class, ...
                'depends_on', f.depends_on, ...
                'base', struct('id', f.id, 'creation_timestamp', f.document_creation_timestamp), ...
                'entity', struct('type', f.entity_type, 'local_identifier', f.local_identifier));

            testCase.Flat = copyOf(testCase, testCase.Src);
            renameDeclared(ndi.v2.schemaFile(testCase.Flat, 'entity.json'), 'entity_type', 'type');
            renameDeclared(ndi.v2.schemaFile(testCase.Flat, 'value.json'), 'external', 'data_body');
            renameDeclared(ndi.v2.schemaFile(testCase.Flat, 'document.json'), ...
                'document_creation_timestamp', 'creation_timestamp');
            testCase.Renamed = copyOf(testCase, testCase.Src);
            src = testCase.Src;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
        end
    end

    methods (Test)

        function testAFlatSchemaThatStillDeclaresTheOldNamesKeepsThem(testCase)
            testCase.onSchema(testCase.Flat);
            names = renamedFields();
            for k = 1:size(names, 1)
                testCase.verifyEqual(ndi.v2.flatFieldName(names{k, 1}, names{k, 2}), names{k, 2}, ...
                    sprintf('%s.%s: the schema still declares it', names{k, 1}, names{k, 2}));
            end
            testCase.verifyEqual(ndi.v2.layoutPath('entity', 'type.node'), 'type.node');
            f = ndi.v2.layoutBody(testCase.Entity);
            testCase.verifyTrue(isfield(f, 'type') && ~isfield(f, 'entity_type'));
        end

        function testTheRenamedSchemaUsesTheFlatNames(testCase)
            testCase.onSchema(testCase.Renamed);
            names = renamedFields();
            fprintf('renamed flat schema: %d renamed fields checked\n', size(names, 1));
            testCase.assertGreaterThan(size(names, 1), 0, 'the denominator');
            for k = 1:size(names, 1)
                testCase.verifyEqual(ndi.v2.flatFieldName(names{k, 1}, names{k, 2}), names{k, 3}, ...
                    sprintf('%s.%s', names{k, 1}, names{k, 2}));
            end
            % a field of another class with the same name keeps its name
            testCase.verifyEqual(ndi.v2.flatFieldName('directed_relation', 'type'), 'type');
            testCase.verifyEqual(ndi.v2.flatFieldName('entity', 'local_identifier'), 'local_identifier');
            % the query paths
            testCase.verifyEqual(ndi.v2.layoutPath('entity', 'type.node'), 'entity_type.node');
            q = ndi.v2.classFieldQuery('entity', 'type.node', 'exact_string', 'x', '');
            fields = {q.searchstructure.field};
            testCase.verifyTrue(any(strcmp(fields, 'entity_type.node')), strjoin(fields, ', '));
            testCase.verifyFalse(any(strcmp(fields, 'type.node')), 'the old flat name is not asked');
            v = ndi.v2.vocabQuery({'entity', 'type'}, 'entity_type', 'organism');
            vf = flatFields(v.searchstructure);
            vf = vf(~cellfun(@isempty, vf));
            testCase.verifyNotEmpty(vf);
            testCase.verifyTrue(all(startsWith(vf, 'entity_type.')), strjoin(vf, ', '));
        end

        function testLayoutBodyWritesTheFlatNames(testCase)
            testCase.onSchema(testCase.Renamed);
            n = testCase.Entity;
            f = ndi.v2.layoutBody(n);
            testCase.verifyTrue(isfield(f, 'entity_type'), 'entity.type is written entity_type');
            testCase.verifyFalse(isfield(f, 'type'));
            testCase.verifyEqual(f.entity_type, n.entity.type);
            testCase.verifyTrue(isfield(f, 'document_creation_timestamp'));
            testCase.verifyFalse(isfield(f, 'creation_timestamp'));
            testCase.verifyEqual(f.id, n.base.id);
            % the reads
            testCase.verifyTrue(ndi.v2.isFlatDocument(f));
            testCase.verifyEqual(ndi.v2.blockOf(f, 'entity', 'type'), n.entity.type);
            testCase.verifyEqual(ndi.v2.rootField(f, 'creation_timestamp'), ...
                f.document_creation_timestamp);
            % a flat document still holding the old name is read too
            old = f;
            old.type = old.entity_type;
            old = rmfield(old, 'entity_type');
            testCase.verifyEqual(ndi.v2.blockOf(old, 'entity', 'type'), n.entity.type);
            % the data-body flag on a hand-built value body
            v = struct('document_class', struct('class_name', 'term'), ...
                'depends_on', struct('name', {}, 'value', {}), ...
                'base', struct('id', 'v1', 'creation_timestamp', '2026-12-10T00:00:00.000Z'), ...
                'value', struct('data_body', true));
            fv = ndi.v2.layoutBody(v);
            testCase.verifyTrue(isfield(fv, 'external') && isequal(fv.external, true), ...
                'value.data_body is written external');
            testCase.verifyFalse(isfield(fv, 'data_body'));
            testCase.verifyTrue(ndi.v2.isExternal(fv));
            testCase.verifyTrue(ndi.v2.blockOf(fv, 'value', 'data_body', false));
        end

        function testFindNewestReadsTheFlatStamp(testCase)
            testCase.onSchema(testCase.Renamed);
            a = ndi.v2.layoutBody(testCase.Entity);
            b = a;
            b.id = 'later';
            b.document_creation_timestamp = '2099-01-01T00:00:00.000Z';
            [d, i] = ndi.document.find_newest({ndi.document(a), ndi.document(b)});
            testCase.verifyEqual(i, 2);
            testCase.verifyEqual(d.id(), 'later');
        end
    end

    methods (Access = private)
        function onSchema(testCase, p)
            % switch the shared schema cache to P for this test, then back
            did2.schema.cache.setSchemaPath(p);
            src = testCase.Src;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
        end
    end
end

function names = renamedFields()
% {class read through, old name, flat name}
names = {
    'entity',  'type',               'entity_type'
    'value',   'data_body',          'external'
    'base',    'creation_timestamp', 'document_creation_timestamp'
    'entity',  'creation_timestamp', 'document_creation_timestamp'};
end

function tmp = copyOf(testCase, src)
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
end

function out = flatFields(ss)
% the field of every term of a search structure, the operands of each `or`
out = {};
for k = 1:numel(ss)
    if strcmp(ss(k).operation, 'or')
        out = [out, flatFields(ss(k).param1), flatFields(ss(k).param2)]; %#ok<AGROW>
    else
        out{end+1} = ss(k).field; %#ok<AGROW>
    end
end
end

function renameDeclared(file, oldName, newName)
% rename the field OLDNAME the class file declares (a text edit of its one
% `"name": "<old>"`; the file must hold exactly one)
if ~isfile(file)
    error('TestFlatFieldNames:anchor', 'no class file %s', file);
end
txt = fileread(file);
pat = ['"name": "' oldName '"'];
n = numel(strfind(txt, pat));
if n ~= 1
    error('TestFlatFieldNames:anchor', '%s holds %d of %s, not 1', file, n, pat);
end
txt = strrep(txt, pat, ['"name": "' newName '"']);
writeText(file, txt);
end

function writeText(file, txt)
fid = fopen(file, 'w');
if fid < 0
    error('TestFlatFieldNames:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
