classdef TestWriterFillValue < matlab.unittest.TestCase
%TESTWRITERFILLVALUE The v2 writer's @fill_value column, on the class files and an in-memory store.
%
%   A statement row that gives its value as an array (`@data`,
%   ndi.v2.writer.sampledData) may give its sampled_body's fill value in
%   the optional `@fill_value` control column: did-schema
%   data_body/sampled_body.json declares `fill_value` (char, "ONE value,
%   written as a literal read according to the owner's `data_type`"). The
%   writer checks the literal against the array's type
%   (ndi.v2.writer.fillLiteral), writes it on the full-resolution body
%   through did2.build.sampledBody 'FillValue', and refuses it on a row
%   with no @data. Found by VH-Lab/NDI-matlab#1562 (the Haley nearest-patch
%   maps, fill value 255 and 65535); part of VH-Lab/NDI-matlab#1463.
%
%   An integer array keeps its type and declares its fill value, with the
%   reason in the body's notes (Jess Haley, 2026-12-31: the Haley
%   nearest-patch track stays uint8, or uint16, with fill_value 255 or
%   65535 for untracked frames and the reason in notes; T14: "in an array,
%   NaN (or the body's fill_value) at that position, integer slots included
%   ... the reason is in notes"). sampledData 'Notes' is the body's notes;
%   'Missing' marks the positions with no value, which get the fill value,
%   and the writer refuses a fill value a real value takes.
%
%   ndi.unittest.v2.writer.TestWriterDatabase
%   testAFillValueIsWrittenOnTheArraysBody runs the same through did2.build
%   and a real database.
%
%   Filtered when did2.build or a v2 schema with `entity` and a
%   sampled_body that declares `fill_value` is missing.

    properties
        Store
        Ctx
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            c = did2.schema.cache.shared();
            testCase.assumeTrue(c.hasClass('sampled_body'), 'the schema has no sampled_body');
            own = c.getClass('sampled_body').fields;
            if isstruct(own), own = num2cell(own); end
            testCase.assumeTrue(any(cellfun(@(f) strcmp(char(f.name), 'fill_value'), own)), ...
                'the schema''s sampled_body declares no fill_value');
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = ndi.v2.writer.plan([part('sessions', ses, sheet('main', {'local_identifier'}, ...
                {'session_2026_12_01'})), part('mice', org, sheet('main', {'local_identifier'}, ...
                {'mouse_0001'}))], testCase.Ctx, struct());
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end
    end

    methods (Test)
        function testTheColumnIsTheDeclarationsAndOnlyWithData(testCase)
            sp = dataSpec();
            paths = {sp.main.path};
            k = find(strcmp(paths, '@fill_value'));
            testCase.verifyNumElements(k, 1, 'one @fill_value column');
            testCase.verifyEqual(k, find(strcmp(paths, '@data')) + 1, 'right after @data');
            col = sp.main(k);
            testCase.verifyEqual(col.role, 'control');
            testCase.verifyEqual(col.type, 'char', 'sampled_body.json declares fill_value char');
            testCase.verifyFalse(col.required);
            testCase.verifySubstring(col.documentation, 'data_type');
            noData = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            testCase.verifyFalse(any(strcmp({noData.main.path}, '@fill_value')), ...
                'a template without @data has no fill value column');
        end

        function testAFillValueIsWrittenOnTheFullBodyOnly(testCase)
            testCase.assumeTrue(~isempty(which('did2.schema.conditionBindingProblems')), ...
                'did2.schema.conditionBindingProblems (DID-matlab #736) is not on the path');
            v = uint8([0 1 2 255 3 4 255 5])';
            [r, w] = testCase.planData(v, '255', struct('factor', 2, 'statistic', 'mean'));
            testCase.verifyEmpty(r.refusals);
            [st, full, levels] = split(w.adds);
            testCase.verifyEqual(st.data_type, 'uint8');
            testCase.verifyEqual(full.fill_value, '255', 'the literal, on the array''s body');
            testCase.verifyNumElements(levels, 1);
            testCase.verifyFalse(isfield(levels{1}, 'fill_value'), ...
                'a pyramid level is a reduction of the full body and carries no fill value');
            % a re-run with the same fill value writes nothing
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w2] = testCase.planData(v, '255', struct('factor', 2, 'statistic', 'mean'));
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyEmpty(w2.adds);
            testCase.verifyEmpty(w2.updates);
            % a changed fill value is a new version of the full body only
            [r, w2] = testCase.planData(v, '0', struct('factor', 2, 'statistic', 'mean'), ...
                'Reason', 'the fill value is 0');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEmpty(w2.adds);
            ids = arrayfun(@(u) u.doc.id, w2.updates, 'UniformOutput', false);
            testCase.verifyEqual(ids, {full.id}, 'the statement and the level are unchanged');
            testCase.verifyEqual(w2.updates(1).doc.fill_value, '0');
        end

        function testANumberCellAndNaNAreWrittenInOneSpelling(testCase)
            [r, w] = testCase.planData(uint16([1 65535 2])', 65535, 'none');
            testCase.verifyEmpty(r.refusals);
            [~, full] = split(w.adds);
            testCase.verifyEqual(full.fill_value, '65535', 'a number cell is written as its literal');
            [r, w] = testCase.planData([1; NaN; 2], 'nan', 'none');
            testCase.verifyEmpty(r.refusals);
            [~, full] = split(w.adds);
            testCase.verifyEqual(full.fill_value, 'NaN');
            [r, w] = testCase.planData(int16([-1 2])', '-0032768', 'none');
            testCase.verifyEmpty(r.refusals);
            [~, full] = split(w.adds);
            testCase.verifyEqual(full.fill_value, '-32768', 'no leading zeros');
        end

        function testNoFillValueWritesNone(testCase)
            [r, w] = testCase.planData((1:4)', '', 'none');
            testCase.verifyEmpty(r.refusals);
            [~, full] = split(w.adds);
            testCase.verifyFalse(isfield(full, 'fill_value'), 'a blank cell writes no fill value');
        end

        function testAFillValueNotOfTheArraysTypeIsRefused(testCase)
            cases = {uint8((1:3)'), '256'; uint8((1:3)'), '-1'; int16((1:3)'), '1.5'; ...
                (1:3)', 'missing'; logical([1 0 1])', '2'};
            for k = 1:size(cases, 1)
                [r, w] = testCase.planData(cases{k, 1}, cases{k, 2}, 'none');
                testCase.verifyNumElements(r.refusals, 1, sprintf('fill value "%s"', cases{k, 2}));
                testCase.verifyEqual(r.refusals(1).code, 'bad fill value');
                testCase.verifyEqual(r.refusals(1).column, '@fill_value');
                testCase.verifyEmpty(w.adds, 'nothing is written');
            end
        end

        function testAFillValueWithoutDataIsRefused(testCase)
            rows = sheet('main', {'entity', 'variable.name', '@fill_value'}, ...
                {'mouse_0001', 'species', '255'});
            [r, w] = ndi.v2.writer.plan(part('statements', dataSpec(), rows), testCase.Ctx, struct());
            codes = {r.refusals.code};
            testCase.verifyTrue(any(strcmp(codes, 'fill value without data')), strjoin(codes, ', '));
            testCase.verifyEmpty(w.adds);
            % and in the struct form, whose at_fill_value asks for the
            % @data column (ndi.v2.writer.part), so it is refused by name
            p = ndi.v2.writer.part('statement', 'statements', struct('entity', 'mouse_0001', ...
                'variable', struct('name', 'species'), 'at_fill_value', '255'), ...
                'Direction', 'assertion', 'ValueKind', 'term');
            testCase.verifyTrue(any(strcmp({p.spec.main.path}, '@fill_value')));
        end

        function testAFillValueWithFilesFormDataIsRefused(testCase)
            % a body given as files (ndi.v2.writer.sampledData 'Files') takes
            % no fill value: the cell is refused, never dropped
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
            f = fullfile(d, 'member0');
            fid = fopen(f, 'w');
            fwrite(fid, uint8([1 255 2]), 'uint8');
            fclose(fid);
            body = ndi.v2.writer.sampledData([], {timeDimension(3)}, 'Files', {f}, ...
                'Covariates', {timeCovariate()}, 'DataType', 'uint8');
            rows = sheet('main', {'entity', 'variable.name', '@data', '@fill_value'}, ...
                {'mouse_0001', 'species', body, '255'});
            [r, w] = ndi.v2.writer.plan(part('statements', dataSpec(), rows), testCase.Ctx, struct());
            testCase.verifyNumElements(r.refusals, 1);
            testCase.verifyEqual(r.refusals(1).code, 'fill value with files');
            testCase.verifyEqual(r.refusals(1).column, '@fill_value');
            testCase.verifyEmpty(w.adds, 'nothing is written');
            testCase.verifyTrue(isfile(f), 'the file is left where it is');
        end

        function testTheStructFormGivesTheFillValue(testCase)
            d = ndi.v2.writer.sampledData(uint8([1 255 2])', {timeDimension(3)}, ...
                'Covariates', {timeCovariate()}, 'Pyramid', 'none');
            sp = dataSpec();
            sh = ndi.v2.writer.readInput(struct('entity', 'mouse_0001', ...
                'variable', struct('name', 'species'), 'at_data', d, 'at_fill_value', '255'), [], sp);
            testCase.verifyTrue(any(strcmp(sh(1).columns, '@fill_value')));
            [r, w] = ndi.v2.writer.plan(part('statements', sp, sh), testCase.Ctx, struct());
            testCase.verifyEmpty(r.refusals);
            [~, full] = split(w.adds);
            testCase.verifyEqual(full.fill_value, '255');
        end

        function testAnIntegerTrackDeclaresItsFillValueAndWhy(testCase)
            % the nearest-patch track: uint8 patch indexes, 255 where the
            % source did not track the worm, the reason in the body's notes
            why = 'The nearest patch per video frame: a 0-based index; 255 where the source did not track the worm.';
            v = uint8([0 1 255 2 255])';
            d = ndi.v2.writer.sampledData(v, {timeDimension(5)}, 'Covariates', {timeCovariate()}, ...
                'Pyramid', 'none', 'Notes', why);
            [r, w] = testCase.planCell(d, '255');
            testCase.verifyEmpty(r.refusals);
            [st, full] = split(w.adds);
            testCase.verifyEqual(st.data_type, 'uint8', 'the track stays integer');
            testCase.verifyEqual(full.fill_value, '255');
            testCase.verifyEqual(full.notes, why, 'the reason is in notes');
            testCase.verifyEqual(readBack(full, 'uint8=>uint8'), v);
        end

        function testMissingPositionsTakeTheFillValue(testCase)
            v = uint16([0 1 2 3])';
            missing = logical([0 1 0 1])';
            d = ndi.v2.writer.sampledData(v, {timeDimension(4)}, 'Covariates', {timeCovariate()}, ...
                'Pyramid', 'none', 'Missing', missing, 'Notes', '65535 where no value was obtained.');
            [r, w] = testCase.planCell(d, '65535');
            testCase.verifyEmpty(r.refusals);
            [~, full] = split(w.adds);
            testCase.verifyEqual(full.fill_value, '65535');
            testCase.verifyEqual(readBack(full, 'uint16=>uint16'), uint16([0 65535 2 65535])', ...
                'the missing positions hold the fill value');
            % a float array's missing positions hold NaN
            d = ndi.v2.writer.sampledData([1; 2; 3], {timeDimension(3)}, 'Covariates', {timeCovariate()}, ...
                'Pyramid', 'none', 'Missing', logical([0 0 1])');
            [r, w] = testCase.planCell(d, 'NaN');
            testCase.verifyEmpty(r.refusals);
            [~, full] = split(w.adds);
            testCase.verifyTrue(isequaln(readBack(full, 'double'), [1; 2; NaN]));
        end

        function testAFillValueARealValueTakesIsRefused(testCase)
            % 255 is a real index at position 2, which Missing does not mark
            d = ndi.v2.writer.sampledData(uint8([0 255 2 7])', {timeDimension(4)}, ...
                'Covariates', {timeCovariate()}, 'Pyramid', 'none', 'Missing', logical([0 0 0 1])');
            [r, w] = testCase.planCell(d, '255');
            testCase.assertNumElements(r.refusals, 1);
            testCase.verifyEqual(r.refusals(1).code, 'fill value collides');
            testCase.verifyEqual(r.refusals(1).column, '@fill_value');
            testCase.verifySubstring(r.refusals(1).sentence, 'linear index 2');
            testCase.verifyEmpty(w.adds, 'nothing is written');
            % NaN in a float array where Missing marks nothing
            d = ndi.v2.writer.sampledData([1; NaN; 3], {timeDimension(3)}, ...
                'Covariates', {timeCovariate()}, 'Pyramid', 'none', 'Missing', logical([0 0 1])');
            [r, w] = testCase.planCell(d, 'NaN');
            testCase.assertNumElements(r.refusals, 1);
            testCase.verifyEqual(r.refusals(1).code, 'fill value collides');
            testCase.verifyEmpty(w.adds);
        end

        function testMissingWithoutAFillValueOrOfAnotherSizeIsRefused(testCase)
            d = ndi.v2.writer.sampledData(uint8([0 1 2])', {timeDimension(3)}, ...
                'Covariates', {timeCovariate()}, 'Pyramid', 'none', 'Missing', logical([0 1 0])');
            [r, w] = testCase.planCell(d, '');
            testCase.assertNumElements(r.refusals, 1);
            testCase.verifyEqual(r.refusals(1).code, 'missing without fill value');
            testCase.verifyEmpty(w.adds);
            d = ndi.v2.writer.sampledData(uint8([0 1 2])', {timeDimension(3)}, ...
                'Covariates', {timeCovariate()}, 'Pyramid', 'none', 'Missing', [false true]);
            [r, w] = testCase.planCell(d, '255');
            testCase.assertNumElements(r.refusals, 1);
            testCase.verifyEqual(r.refusals(1).code, 'bad data');
            testCase.verifySubstring(r.refusals(1).sentence, 'Missing');
            testCase.verifyEmpty(w.adds);
        end

        function testTheLiteralIsExactForEveryIntegerType(testCase)
            f = @ndi.v2.writer.fillLiteral;
            testCase.verifyEqual(f('9223372036854775807', 'int64'), '9223372036854775807');
            testCase.verifyEqual(f('-9223372036854775808', 'int64'), '-9223372036854775808');
            [lit, why] = f('9223372036854775808', 'int64');
            testCase.verifyEmpty(lit);
            testCase.verifySubstring(why, 'outside the range');
            testCase.verifyEqual(f('18446744073709551615', 'uint64'), '18446744073709551615');
            [~, why] = f('18446744073709551616', 'uint64');
            testCase.verifySubstring(why, 'outside the range');
            testCase.verifyEqual(f('-0', 'uint8'), '0');
            testCase.verifyEqual(f('+7', 'int8'), '7');
            testCase.verifyEqual(f('-Inf', 'float32'), '-Inf');
            [~, why] = f('1e39', 'float32');
            testCase.verifySubstring(why, 'outside the range');
            testCase.verifyEqual(f('1e39', 'float64'), '1e39');
            testCase.verifyEqual(f(true, 'bool'), '1');
            testCase.verifyEqual(f('False', 'bool'), '0');
            testCase.verifyEqual(f(uint8(255), 'uint8'), '255');
        end
    end

    methods
        function [r, w] = planCell(testCase, d, fill)
            rows = sheet('main', {'entity', 'variable.name', '@data', '@fill_value'}, ...
                {'mouse_0001', 'species', d, fill});
            [r, w] = ndi.v2.writer.plan(part('statements', dataSpec(), rows), testCase.Ctx, struct());
        end

        function [r, w] = planData(testCase, v, fill, pyramid, varargin)
            d = ndi.v2.writer.sampledData(v, {timeDimension(numel(v))}, ...
                'Covariates', {timeCovariate()}, 'Pyramid', pyramid);
            rows = sheet('main', {'entity', 'variable.name', '@data', '@fill_value'}, ...
                {'mouse_0001', 'species', d, fill});
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(part('statements', dataSpec(), rows), testCase.Ctx, o);
        end
    end
end

function sp = dataSpec()
sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term', 'Data', true);
end

function d = timeDimension(n)
d = struct('term', struct('node', 'om:Time', 'name', 'time'), 'n', n);
end

function c = timeCovariate()
% sampled at 1 kHz from 0 s
c = struct('variable', struct('node', 'om:Time', 'name', 'time'), 'along', 0, ...
    'origin', 0, 'spacing', 0.001, 'unit', struct('node', 'om:second-Time', 'name', 'second'));
end

function [st, full, levels] = split(adds)
st = [];
full = [];
levels = {};
for k = 1:numel(adds)
    b = adds{k};
    if ~strcmp(b.document_class.class_name, 'sampled_body')
        st = b;
    elseif b.redundant
        levels{end+1} = b; %#ok<AGROW>
    else
        full = b;
    end
end
end

function x = readBack(b, precision)
% the body's bytes as written (little-endian, column-major)
f = b.files.file_info(1).locations(1).location;
fid = fopen(f, 'r', 'ieee-le');
x = fread(fid, Inf, precision);
fclose(fid);
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
