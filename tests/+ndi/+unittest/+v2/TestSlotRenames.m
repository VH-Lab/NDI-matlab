classdef TestSlotRenames < matlab.unittest.TestCase
%TESTSLOTRENAMES NDI reads the three D8 names under either spelling and writes what the schema declares.
%
%   Decided by Jess Haley, 2026-12-28 [three renames finished] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; the 2026-12-27 v2 schema
%   review's D8; Waltham-Data-Science/did-schema#670, VH-Lab/NDI-matlab#1503):
%       datetime.source_value -> source_text
%       formulation.type      -> formulation_type
%       label.name            -> label.label
%
%   Code first (did-schema CLAUDE.md section 3, "a removed or renamed
%   field"), with DID-matlab's helpers (VH-Lab/DID-matlab#760):
%     * a WRITER writes the name the loaded schema declares
%       (did2.schema.slotName): ndi.setup.V2.datasetMetadata's formulation
%       type; a datetime cell's source text, which NDI writes through
%       did2.build.timeValue (ndi.setup.V2.utcReference);
%     * a READER reads the new name, else the old (did2.schema.slotOf):
%       ndi.v2.searchStatements' formulation filter, and a label cell in
%       ndi.value (canonical, terms) and ndi.v2.statementValue.
%
%   The class setup copies the loaded schema set and, in the COPY only,
%   renames the three sub-fields as did-schema will (a class file that
%   already declares the new name is left as it is, so the test still runs
%   once did-schema has renamed). Each test runs on the loaded set and on
%   the copy, and requires the same result on both.
%
%   Filtered (never passed) without did2.build, did2.schema.slotOf or a v2
%   DID_SCHEMA_PATH.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   CI is the first run.

    properties
        Src = ''   % the loaded schema set
        Tmp = ''   % its copy, the three sub-fields renamed
        Sid = ''
    end

    methods (TestClassSetup)
        function fixture(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.schema.slotOf')), ...
                'did2.schema.slotOf (VH-Lab/DID-matlab#760) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'label.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `label`');
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
            testCase.Src = did2.schema.cache.shared().schemaPath;
            tmp = tempname;
            mkdir(tmp);
            testCase.addTeardown(@() rmdir(tmp, 's'));
            did2.schema.cache.copySchemaSet(testCase.Src, tmp);
            renames = {'datetime.json', 'source_value', 'source_text'; ...
                       'formulation.json', 'type', 'formulation_type'; ...
                       'label.json', 'name', 'label'};
            for k = 1:size(renames, 1)
                n = renameSubField(ndi.v2.schemaFile(tmp, renames{k, 1}), renames{k, 2}, renames{k, 3});
                fprintf('TestSlotRenames: %s, %d sub-field(s) renamed %s -> %s\n', ...
                    renames{k, 1}, n, renames{k, 2}, renames{k, 3});
            end
            testCase.Tmp = tmp;
            testCase.Sid = did.ido.unique_id();
            src = testCase.Src;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
        end
    end

    methods (Test)
        function testTheCopyDeclaresTheNewNames(testCase)
            % the premise: on the copy the three cells declare the new names
            testCase.onSchema(testCase.Tmp);
            for r = {{'datetime', 'source_text', 'source_value'}, ...
                     {'formulation', 'formulation_type', 'type'}, ...
                     {'label', 'label', 'name'}}
                names = did2.build.cellSlotNames(r{1}{1});
                testCase.verifyTrue(any(strcmp(names, r{1}{2})), ...
                    sprintf('%s: %s', r{1}{1}, strjoin(names, ', ')));
                testCase.verifyFalse(any(strcmp(names, r{1}{3})), ...
                    sprintf('%s: %s', r{1}{1}, strjoin(names, ', ')));
            end
        end

        % ---- formulation.type -> formulation_type ------------------------------
        function testAFormulationTypeIsWrittenUnderTheDeclaredName(testCase)
            spec = haleySpec();
            fprintf('TestSlotRenames: %d formulation(s) in the Haley spec\n', numel(asCell(spec.formulations)));
            testCase.assertNotEmpty(spec.formulations, 'the denominator');
            got = cell(1, 2);
            paths = {testCase.Src, testCase.Tmp};
            for s = 1:2
                testCase.onSchema(paths{s});
                want = did2.schema.slotName('formulation', 'type', did2.build.cellSlotNames('formulation'));
                if s == 2
                    testCase.verifyEqual(want, 'formulation_type');
                end
                r = ndi.setup.V2.datasetMetadata(spec, did.ido.unique_id());
                docs = r.documents;
                isForm = cellfun(@(d) strcmp(ndi.v2.leafName(d), 'formulation'), docs);
                form = docs(isForm);
                testCase.verifyNumElements(form, numel(asCell(spec.formulations)));
                other = setdiff({'type', 'formulation_type'}, {want});
                types = {};
                for k = 1:numel(form)
                    c = ndi.v2.valueCell(form{k}, 'formulation');
                    testCase.verifyFalse(isfield(c, other{1}), ...
                        sprintf('schema %d: `%s` written', s, other{1}));
                    if isfield(c, want)
                        types{end+1} = ndi.v2.termName(did2.schema.slotOf(c, 'formulation', 'type')); %#ok<AGROW>
                    end
                end
                testCase.verifyNotEmpty(types, sprintf('schema %d: no formulation type written', s));
                got{s} = sort(types);
            end
            testCase.verifyEqual(got{2}, got{1}, 'the same types on both');
        end

        function testAFormulationTypeIsReadUnderEitherName(testCase)
            t = struct('node', 'EMPTY:0000266', 'name', 'S medium');
            testCase.verifyEqual(did2.schema.slotOf(struct('type', t), 'formulation', 'type'), t);
            testCase.verifyEqual(did2.schema.slotOf(struct('formulation_type', t), 'formulation', 'type'), t);
        end

        % ---- label.name -> label.label -----------------------------------------
        function testALabelValueReadsTheSameUnderEitherName(testCase)
            a = ndi.value('label', struct('name', '7'));
            b = ndi.value('label', struct('label', '7'));
            testCase.verifyEqual(a.canonical(), "7");
            testCase.verifyEqual(b.canonical(), a.canonical());
            ta = a.terms();
            tb = b.terms();
            testCase.verifyNumElements(ta, 1);
            testCase.verifyNumElements(tb, numel(ta));
            testCase.verifyEqual(tb(1).name, ta(1).name);
            % a list of labels
            a = ndi.value('label', struct('name', {'1', '2'}));
            b = ndi.value('label', struct('label', {'1', '2'}));
            testCase.verifyEqual(b.canonical(), a.canonical());
            testCase.verifyEqual(a.canonical(), ["1", "2"]);
            % a `label` field of another kind is not renamed
            v = ndi.value('text', struct('label', 'x'));
            testCase.verifyEqual(v.canonical(), struct('label', 'x'));
        end

        function testALabelStatementIsWrittenAndReadUnderTheDeclaredName(testCase)
            paths = {testCase.Src, testCase.Tmp};
            for s = 1:2
                testCase.onSchema(paths{s});
                slot = did2.schema.slotName('label', 'name', did2.build.cellSlotNames('label'));
                if s == 2
                    testCase.verifyEqual(slot, 'label');
                end
                obs = labelStatement(testCase, struct(slot, '7'));
                [k, v, t] = ndi.v2.statementValue(obs);
                testCase.verifyEqual(k, 'term', sprintf('schema %d', s));
                testCase.verifyEqual(t, '7', sprintf('schema %d', s));
                testCase.verifyEqual(char(v.name), '7', sprintf('schema %d', s));
                % the builder refuses the other name, so a writer must follow
                % the schema
                other = setdiff({'name', 'label'}, {slot});
                testCase.verifyError(@() labelStatement(testCase, struct(other{1}, '7')), ...
                    'did2:build:unknownField');
            end
        end

        % ---- datetime.source_value -> source_text ------------------------------
        function testADatetimeSourceTextIsWrittenUnderTheDeclaredName(testCase)
            testCase.assumeTrue(did2.convert.timeModel(), 'the loaded schema has no time model');
            paths = {testCase.Src, testCase.Tmp};
            for s = 1:2
                testCase.onSchema(paths{s});
                declared = did2.build.timeSlots('datetime');
                testCase.assumeTrue(any(ismember({'source_value', 'source_text'}, declared)), ...
                    sprintf('a time end declares no source text: %s', strjoin(declared, ', ')));
                want = did2.schema.slotName('datetime', 'source_value', declared);
                if s == 2
                    testCase.verifyEqual(want, 'source_text', strjoin(declared, ', '));
                end
                d = ndi.setup.V2.utcReference(datetime(2026, 1, 5, 10, 0, 0), 'UTC', testCase.Sid, ...
                    'SourceText', '5 Jan 2026 10:00', 'Format', 'yyyy-MM-dd''T''HH:mm');
                v = ndi.v2.blockStruct(d, 'time_reference').value;
                testCase.verifyTrue(isfield(v.start, want), sprintf('schema %d: no %s', s, want));
                other = setdiff({'source_value', 'source_text'}, {want});
                testCase.verifyFalse(isfield(v.start, other{1}), sprintf('schema %d: %s written', s, other{1}));
                testCase.verifyEqual(did2.schema.slotOf(v.start, 'datetime', 'source_value'), ...
                    '5 Jan 2026 10:00');
                testCase.verifyEqual(v.start.datetime, '2026-01-05T10:00');
            end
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

function spec = haleySpec()
specFile = fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), 'import_V2_spec.json');
spec = jsondecode(fileread(specFile));
end

function c = asCell(x)
if isstruct(x), c = num2cell(x); elseif iscell(x), c = x; else, c = {}; end
end

function obs = labelStatement(testCase, cell)
% a label observation with CELL inline and a shared time, as DID-matlab's
% testSlotRenames builds one
obs = did2.build.statement('observation', did.ido.unique_id(), ...
    did2.build.term('', 'time'), cell, ...
    'TimeReferenceIds', {did.ido.unique_id()}, ...
    'SessionId', testCase.Sid, 'ValueKind', 'label', 'Validate', false);
if isa(obs, 'did2.document'); obs = obs.documentProperties; end
end

function n = renameSubField(file, oldName, newName)
% rename the sub-field OLDNAME of the class file FILE to NEWNAME, as text
% (a jsondecode / jsonencode round trip would change what is tested); the
% count renamed: 1, or 0 when the file already declares NEWNAME and not
% OLDNAME (did-schema has renamed). Anything else is an error.
if ~isfile(file)
    error('TestSlotRenames:anchor', 'the schema copy has no %s.', file);
end
txt = fileread(file);
pat = ['"name":(\s*)"' oldName '"'];
n = numel(regexp(txt, pat));
if n == 0 && ~isempty(regexp(txt, ['"name":\s*"' newName '"'], 'once'))
    return;
end
if n ~= 1
    error('TestSlotRenames:anchor', '%s names "%s" %d times, not once.', file, oldName, n);
end
txt = regexprep(txt, pat, ['"name":$1"' newName '"']);
fid = fopen(file, 'w');
if fid < 0
    error('TestSlotRenames:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
