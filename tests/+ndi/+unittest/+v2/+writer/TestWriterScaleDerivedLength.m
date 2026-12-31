classdef TestWriterScaleDerivedLength < matlab.unittest.TestCase
%TESTWRITERSCALEDERIVEDLENGTH A length counted in pixels, written in metres from an image's scale.
%
%   Jess Haley, 2026-12-31: a scale-derived length (the Haley bacterial
%   patch radii: the pixel count times the image's scale) is written in
%   metres, marked approximate, with the source in pixels. The writer
%   accepts a length in metres whose source_unit is pixel (om:pixel) when
%   the value is marked approximate AND names the image scale it used;
%   every other source unit that does not convert stays refused. The value
%   names its scale by `coordinate_system_id`: the image's coordinate
%   system, whose axes' spacing is one pixel in metres
%   (ndi.setup.conv.haley.geometryDocuments). The writer checks the metres
%   are the pixels times that spacing. Found by VH-Lab/NDI-matlab#1562 (the
%   writer refused 4 patch radii: "length.source_unit pixel (om:pixel) does
%   not convert"); part of VH-Lab/NDI-matlab#1463.
%
%   Rows are planned against ndi.unittest.v2.writer.fakeContext, units
%   converted by did2.convert.toCanonical over the loaded registry.
%   Filtered when did2.build, did2.convert.toCanonical or a v2 schema with
%   `entity` and `coordinate_system` is missing.

    properties
        Store
        Ctx
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.convert.toCanonical')), ...
                'did2.convert.toCanonical (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            c = did2.schema.cache.shared();
            testCase.assumeTrue(c.hasClass('coordinate_system'), 'the schema has no coordinate_system');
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
        function testAnApproximateLengthNamingItsScaleIsWritten(testCase)
            % the coordinate system stored, then the radius naming it
            cid = testCase.storeFrame(pixel(), pixel());
            [r, w] = testCase.planRadius(radiusRow(12 * pixel(), 12, true, cid));
            testCase.verifyEmpty(r.refusals, refusalText(r));
            testCase.assertNumElements(w.adds, 1);
            b = w.adds{1};
            testCase.verifyEqual(edgeOf(b, 'coordinate_system_id'), cid, 'it names the scale it used');
            testCase.verifyEqual(b.length.meters, 12 * pixel(), 'RelTol', 1e-12, 'metres, as given');
            testCase.verifyEqual(b.length.source_numeric, 12, 'the source in pixels');
            testCase.verifyEqual(b.length.source_unit.node, 'om:pixel');
            testCase.verifyTrue(logical(b.length.approximate));
        end

        function testTheScaleMayBeACoordinateSystemOfTheSameCall(testCase)
            cs = ndi.v2.writer.kindSpec('coordinate_system');
            frames = frameSheets(testCase.mouse(), pixel(), pixel());
            r = ndi.v2.writer.plan(part('frames', cs, frames), testCase.Ctx, struct());
            testCase.assertEmpty(r.refusals, refusalText(r));
            cid = r.per_row(1).id;
            [r, w] = ndi.v2.writer.plan([part('radii', radiusSpec(), radiusRow(3 * pixel(), 3, true, cid)), ...
                part('frames', cs, frames)], testCase.Ctx, struct());
            testCase.verifyEmpty(r.refusals, refusalText(r));
            testCase.verifyEqual(r.outcomes.create, 2);
            testCase.verifyNumElements(w.adds, 2);
        end

        function testALengthNotMarkedApproximateIsRefused(testCase)
            cid = testCase.storeFrame(pixel(), pixel());
            [r, w] = testCase.planRadius(radiusRow(12 * pixel(), 12, false, cid));
            testCase.assertNumElements(r.refusals, 1, refusalText(r));
            testCase.verifyEqual(r.refusals(1).code, 'wrong unit');
            testCase.verifyEqual(r.refusals(1).column, 'length.source_unit');
            testCase.verifySubstring(r.refusals(1).sentence, 'not marked approximate');
            testCase.verifyEmpty(w.adds);
            % left blank is not approximate either
            row = radiusRow(12 * pixel(), 12, true, cid);
            row.cells{strcmp(row.columns, 'length.approximate')} = [];
            r = testCase.planRadius(row);
            testCase.verifyTrue(any(strcmp({r.refusals.code}, 'wrong unit')), refusalText(r));
        end

        function testALengthNamingNoScaleIsRefused(testCase)
            row = radiusRow(12 * pixel(), 12, true, '');
            [r, w] = testCase.planRadius(row);
            testCase.assertNumElements(r.refusals, 1, refusalText(r));
            testCase.verifyEqual(r.refusals(1).code, 'wrong unit');
            testCase.verifySubstring(r.refusals(1).sentence, 'names no coordinate system');
            testCase.verifyEmpty(w.adds);
        end

        function testALengthThatIsNotThePixelsTimesTheScaleIsRefused(testCase)
            cid = testCase.storeFrame(pixel(), pixel());
            [r, w] = testCase.planRadius(radiusRow(13 * pixel(), 12, true, cid));
            testCase.assertNumElements(r.refusals, 1, refusalText(r));
            testCase.verifyEqual(r.refusals(1).code, 'disagree');
            testCase.verifyEmpty(w.adds);
        end

        function testAScaleWithTwoSpacingsIsRefused(testCase)
            % a pixel twice as tall as it is wide: no one scale for a length
            cid = testCase.storeFrame(pixel(), 2 * pixel());
            [r, w] = testCase.planRadius(radiusRow(12 * pixel(), 12, true, cid));
            testCase.assertNumElements(r.refusals, 1, refusalText(r));
            testCase.verifyEqual(r.refusals(1).code, 'wrong unit');
            testCase.verifySubstring(r.refusals(1).sentence, 'different spacings');
            testCase.verifyEmpty(w.adds);
        end

        function testAnotherUnitThatDoesNotConvertStaysRefused(testCase)
            % a length in seconds, approximate and naming a scale: refused
            cid = testCase.storeFrame(pixel(), pixel());
            row = radiusRow(12 * pixel(), 12, true, cid);
            row.cells{strcmp(row.columns, 'length.source_unit.name')} = 'second';
            [r, w] = testCase.planRadius(row);
            codes = {r.refusals.code};
            testCase.verifyTrue(any(strcmp(codes, 'wrong unit')), refusalText(r));
            testCase.verifyEmpty(w.adds);
        end
    end

    methods
        function [r, w] = planRadius(testCase, rows)
            [r, w] = ndi.v2.writer.plan(part('radii', radiusSpec(), rows), testCase.Ctx, struct());
        end

        function id = mouse(testCase)
            id = '';
            ks = keys(testCase.Store);
            for k = 1:numel(ks)
                b = testCase.Store(ks{k});
                if isfield(b, 'local_identifier') && strcmp(b.local_identifier, 'mouse_0001')
                    id = ks{k};
                end
            end
        end

        function cid = storeFrame(testCase, dx, dy)
            % a coordinate system on the mouse whose x and y axes step DX and
            % DY metres per pixel, stored
            cs = ndi.v2.writer.kindSpec('coordinate_system');
            [r, w] = ndi.v2.writer.plan(part('frames', cs, frameSheets(testCase.mouse(), dx, dy)), ...
                testCase.Ctx, struct());
            testCase.assertEmpty(r.refusals, refusalText(r));
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            cid = r.per_row(1).id;
        end
    end
end

function m = pixel()
% one pixel at the Haley scale of 33 pixels per millimetre, in metres
m = 1e-3 / 33;
end

function sp = radiusSpec()
sp = ndi.v2.writer.kindSpec('statement', 'observation', 'length', 'Variable', ...
    struct('node', 'PATO:0002390', 'name', 'radius'));
end

function s = radiusRow(meters, pixels, approximate, cid)
s = sheet('main', {'entity', 'length.meters', 'length.source_numeric', 'length.source_unit.name', ...
    'length.approximate', 'frame', 'coordinate_system_id'}, ...
    {'mouse_0001', meters, pixels, 'pixel', approximate, 'session_2026_12_01', cid});
end

function s = frameSheets(referent, dx, dy)
s = [sheet('main', {'@row', 'referent_id', 'reference_point.name'}, ...
        {'c1', referent, 'image upper-left corner'}), ...
    sheet('axes', {'@row', '@index', 'axis.name', 'positive_direction.name', 'spacing.meters'}, ...
        {'c1', 1, 'x-axis', 'image right', dx; 'c1', 2, 'y-axis', 'image down', dy})];
end

function t = refusalText(r)
t = '';
for k = 1:numel(r.refusals)
    t = sprintf('%s%s %s: %s\n', t, r.refusals(k).code, r.refusals(k).column, r.refusals(k).sentence);
end
end

function id = edgeOf(b, name)
id = '';
if isfield(b, 'depends_on') && ~isempty(b.depends_on)
    d = b.depends_on;
    if iscell(d), d = [d{:}]; end
    at = find(strcmp({d.name}, name), 1);
    if ~isempty(at)
        id = d(at).document_id;
    end
end
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
