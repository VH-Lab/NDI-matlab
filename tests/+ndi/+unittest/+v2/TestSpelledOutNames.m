classdef TestSpelledOutNames < matlab.unittest.TestCase
%TESTSPELLEDOUTNAMES NDI writes the spelled-out names the schema declares and reads either.
%
%   Decided by Jess Haley, 2026-12-28 [abbreviations spelled out] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; Waltham-Data-Science/did-schema#670,
%   VH-Lab/NDI-matlab#1503):
%       goodness.r2         -> r_squared
%       goodness.sse        -> sum_squared_error
%       tuning_curve.stddev -> standard_deviation
%       tuning_curve.stderr -> standard_error
%       pressure.mmhg       -> millimeters_of_mercury
%   and [enum values are terms] (the same date): response_transform and
%   angle_convention become ontology terms.
%
%   Code first (did-schema CLAUDE.md section 3), with DID-matlab's helpers
%   (did2.schema.slotRenames / slotName / slotOf, did2.build.declaredField):
%     * a WRITER writes the name the loaded schema declares: the Haley
%       import's border amplitude fits (ndi.setup.conv.haley.fitGoodness,
%       called by densityDocuments) write their goodness r2 / sse under the
%       names model_fit's `goodness` declares;
%     * a READER reads either: ndi.value finds a pressure value's canonical
%       field under either name.
%   NDI writes and reads no tuning_curve statistics, no response_transform
%   and no angle_convention in v2 (the v1 writer +app/oridirtuning.m writes
%   v1 documents, migrated by DID-matlab), so nothing here is about them.
%
%   The class setup copies the loaded schema set and, in the COPY only,
%   renames model_fit's goodness r2 / sse and pressure's mmhg as did-schema
%   will (a file that already declares the new name is left as it is, so the
%   test still runs once did-schema has renamed). Each test runs on the
%   loaded set and on the copy.
%
%   Filtered (never passed) without did2.build, the DID-matlab table rows
%   (did2.schema.slotRenames' `goodness` rows) or a v2 DID_SCHEMA_PATH.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   CI is the first run.

    properties
        Src = ''   % the loaded schema set
        Tmp = ''   % its copy, the sub-fields renamed
        Sid = ''
    end

    methods (TestClassSetup)
        function fixture(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.build.declaredField')), ...
                'did2.build.declaredField (VH-Lab/DID-matlab, spelled-out names) is not on the path');
            t = did2.schema.slotRenames();
            testCase.assumeTrue(any(strcmp({t.class}, 'goodness')), ...
                'did2.schema.slotRenames has no [abbreviations spelled out] rows');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'model_fit.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `model_fit`');
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
            testCase.Src = did2.schema.cache.shared().schemaPath;
            tmp = tempname;
            mkdir(tmp);
            testCase.addTeardown(@() rmdir(tmp, 's'));
            did2.schema.cache.copySchemaSet(testCase.Src, tmp);
            renames = {'model_fit.json', 'r2', 'r_squared'; ...
                       'model_fit.json', 'sse', 'sum_squared_error'; ...
                       'pressure.json', 'mmhg', 'millimeters_of_mercury'};
            for k = 1:size(renames, 1)
                n = renameSubField(ndi.v2.schemaFile(tmp, renames{k, 1}), renames{k, 2}, renames{k, 3});
                fprintf('TestSpelledOutNames: %s, %d sub-field(s) renamed %s -> %s\n', ...
                    renames{k, 1}, n, renames{k, 2}, renames{k, 3});
            end
            % pressure's default cell and its `canonical` row name the field too
            f = ndi.v2.schemaFile(tmp, 'pressure.json');
            txt = fileread(f);
            txt = regexprep(txt, '"mmhg":', '"millimeters_of_mercury":');
            txt = regexprep(txt, '"field":(\s*)"mmhg"', '"field":$1"millimeters_of_mercury"');
            writeText(f, txt);
            testCase.Tmp = tmp;
            testCase.Sid = did.ido.unique_id();
            src = testCase.Src;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
        end
    end

    methods (Test)
        function testTheCopyDeclaresTheNewNames(testCase)
            % the premise
            testCase.onSchema(testCase.Tmp);
            names = did2.build.declaredField('model_fit', 'value.goodness').names;
            for r = {{'r_squared', 'r2'}, {'sum_squared_error', 'sse'}}
                testCase.verifyTrue(any(strcmp(names, r{1}{1})), strjoin(names, ', '));
                testCase.verifyFalse(any(strcmp(names, r{1}{2})), strjoin(names, ', '));
            end
            testCase.verifyEqual(did2.schema.classCanonical('pressure'), {'millimeters_of_mercury'});
        end

        % ---- goodness.r2 / sse -> r_squared / sum_squared_error ------------------
        function testAFitGoodnessIsWrittenUnderTheDeclaredNames(testCase)
            paths = {testCase.Src, testCase.Tmp};
            for s = 1:2
                testCase.onSchema(paths{s});
                declared = did2.build.declaredField('model_fit', 'value.goodness').names;
                wantR = did2.schema.slotName('goodness', 'r2', declared);
                wantS = did2.schema.slotName('goodness', 'sse', declared);
                if s == 2
                    testCase.verifyEqual({wantR, wantS}, {'r_squared', 'sum_squared_error'});
                end
                g = ndi.setup.conv.haley.fitGoodness(0.9, 2.5, 10);
                label = sprintf('schema %d', s);
                testCase.verifyEqual(sort(fieldnames(g)), sort({wantR; wantS; 'sse_per_point'}), label);
                testCase.verifyEqual(did2.schema.slotOf(g, 'goodness', 'r2'), 0.9, label);
                testCase.verifyEqual(did2.schema.slotOf(g, 'goodness', 'sse'), 2.5, label);
                testCase.verifyEqual(g.sse_per_point, 0.25, 'AbsTol', 1e-12, label);
                % the builder takes it as the model_fit value's goodness, and
                % refuses the other names
                f = did2.build.fitEntry(did2.build.term('', 'linear regression'), ...
                    'Goodness', g, 'Target', 'model_fit.value');
                testCase.verifyEqual(did2.schema.slotOf(f.goodness, 'goodness', 'r2'), 0.9, label);
                other = setdiff({'r2', 'r_squared'}, {wantR});
                testCase.verifyError(@() did2.build.composite('model_fit', 'value.goodness', ...
                    struct(other{1}, 0.9)), 'did2:build:unknownField', label);
            end
        end

        % ---- pressure.mmhg -> millimeters_of_mercury ------------------------------
        function testAPressureValueReadsTheSameUnderEitherName(testCase)
            paths = {testCase.Src, testCase.Tmp};
            for s = 1:2
                testCase.onSchema(paths{s});
                got = cell(1, 2);
                names = {'mmhg', 'millimeters_of_mercury'};
                for k = 1:2
                    c = struct(names{k}, 760, 'source_numeric', 1, 'source_unit', ...
                        struct('node', 'om:atmosphere-standard', 'name', 'standard atmosphere'));
                    v = ndi.value('pressure', c);
                    testCase.verifyEqual(v.unit(), names{k}, sprintf('schema %d, %s', s, names{k}));
                    got{k} = v.canonical();
                end
                testCase.verifyEqual(got{1}, 760, sprintf('schema %d', s));
                testCase.verifyEqual(got{2}, got{1}, sprintf('schema %d: the same either way', s));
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

function n = renameSubField(file, oldName, newName)
% rename the sub-field OLDNAME of the class file FILE to NEWNAME, as text
% (a jsondecode / jsonencode round trip would change what is tested); the
% count renamed: 1, or 0 when the file already declares NEWNAME and not
% OLDNAME (did-schema has renamed). Anything else is an error.
if ~isfile(file)
    error('TestSpelledOutNames:anchor', 'the schema copy has no %s.', file);
end
txt = fileread(file);
pat = ['"name":(\s*)"' oldName '"'];
n = numel(regexp(txt, pat));
if n == 0 && ~isempty(regexp(txt, ['"name":\s*"' newName '"'], 'once'))
    return;
end
if n ~= 1
    error('TestSpelledOutNames:anchor', '%s names "%s" %d times, not once.', file, oldName, n);
end
writeText(file, regexprep(txt, pat, ['"name":$1"' newName '"']));
end

function writeText(file, txt)
fid = fopen(file, 'w');
if fid < 0
    error('TestSpelledOutNames:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
