classdef TestWriterFramelessTime < matlab.unittest.TestCase
%TESTWRITERFRAMELESSTIME A time_reference row whose reading is a date may have no frame.
%
%   [Every time names its frame] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27):
%   "a time with no frame is refused unless its reading is a calendar
%   date"; the schema's rule time_names_frame_unless_date: "every end it
%   gives is a `datetime` (a calendar date or a date-time)". The writer
%   accepts such a time_reference row with no frame and finds it again by
%   its reading alone (with its origin and origin_relation, keyed as every
%   time is), among the stored frameless times. A frameless time whose
%   reading is not a date (seconds, or no reading) is still refused
%   ('not framed'). Builder's choice of how it is found; no meaning change.
%
%   Rows are planned against ndi.unittest.v2.writer.fakeContext. Filtered
%   when did2.build or a v2 schema with `entity` is missing.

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
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
        end
    end

    methods (Test)
        function testAFramelessDateTimeIsWrittenAndFoundAgain(testCase)
            tr = ndi.v2.writer.kindSpec('time_reference');
            cols = {tr.main.path};
            testCase.assertTrue(any(strcmp(cols, 'value.start.datetime')), 'a time template has a datetime reading');
            rows = sheet('main', {'@row', 'value.start.datetime', 'value.end.datetime'}, ...
                {'stay', '2026-12-01T09:30', '2026-12-01T10:30'});
            [r, w] = testCase.plan(part('times', tr, rows));
            testCase.verifyEmpty(r.refusals, 'a date-time needs no frame');
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.assertNumElements(w.adds, 1);
            testCase.verifyEmpty(edgesOf(w.adds{1}, 'frame_id'), 'written with no frame');
            id = r.per_row(1).id;
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w] = testCase.plan(part('times', tr, rows));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'found again by its reading');
            testCase.verifyEqual(r.per_row(1).id, id);
            testCase.verifyEmpty(w.adds);
            % another reading is another time
            other = rows;
            other.cells{1, 3} = '2026-12-01T11:00';
            r = testCase.plan(part('times', tr, other));
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyNotEqual(r.per_row(1).id, id);
            % a calendar date alone is a date reading too
            r = testCase.plan(part('times', tr, sheet('main', {'value.start.datetime'}, {'2026-12-02'})));
            testCase.verifyEmpty(r.refusals, 'a calendar date needs no frame');
            testCase.verifyEqual(r.outcomes.create, 1);
        end

        function testTheSameFramelessReadingTwiceInOneCallIsOneKey(testCase)
            tr = ndi.v2.writer.kindSpec('time_reference');
            rows = sheet('main', {'@row', 'value.start.datetime', 'value.end.datetime'}, ...
                {'a', '2026-12-01T09:30', '2026-12-01T10:30'; 'b', '2026-12-01T09:30', '2026-12-01T10:30'});
            r = testCase.plan(part('times', tr, rows));
            testCase.verifyEqual(r.outcomes.refused, 2, 'both rows named');
            testCase.verifyEqual(unique({r.refusals.code}), {'duplicate'});
        end

        function testAFramedTimeIsNotTheFramelessOne(testCase)
            % a stored time with a frame and the same reading is another
            % time: a frameless row does not find it
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            [r, w] = testCase.plan(part('sessions', ses, sheet('main', {'local_identifier'}, {'day_1'})));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            tr = ndi.v2.writer.kindSpec('time_reference');
            framed = sheet('main', {'frame', 'origin_relation.name', 'value.start.datetime'}, ...
                {'day_1', 'happens during', '2026-12-01T09:30'});
            [r, w] = testCase.plan(part('times', tr, framed));
            testCase.assertEmpty(r.refusals);
            framedId = r.per_row(1).id;
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(part('times', tr, sheet('main', {'value.start.datetime'}, {'2026-12-01T09:30'})));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyNotEqual(r.per_row(1).id, framedId);
        end

        function testAFramelessTimeThatIsNotADateIsRefused(testCase)
            tr = ndi.v2.writer.kindSpec('time_reference');
            sentence = ['A time row needs its frame (frame or frame_id: an epoch, a session, a study ' ...
                'or the dataset), or a re-run cannot find it.'];
            % a seconds reading
            r = testCase.plan(part('times', tr, sheet('main', {'origin_relation.name', 'value.start.seconds'}, ...
                {'happens during', 5})));
            testCase.verifyEqual(r.outcomes.refused, 1);
            testCase.verifyEqual(r.refusals(1).code, 'not framed');
            testCase.verifyEqual(r.refusals(1).sentence, sentence, 'the same text as before');
            % a date start with a seconds end: not every end is a date
            r = testCase.plan(part('times', tr, sheet('main', {'value.start.datetime', 'value.end.seconds'}, ...
                {'2026-12-01T09:30', 30})));
            testCase.verifyEqual(r.outcomes.refused, 1);
            testCase.verifyEqual(r.refusals(1).code, 'not framed');
            % no reading at all
            r = testCase.plan(part('times', tr, sheet('main', {'origin_relation.name'}, {'happens during'})));
            testCase.verifyEqual(r.outcomes.refused, 1);
            testCase.verifyEqual(r.refusals(1).code, 'not framed');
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

function ids = edgesOf(b, name)
ids = {};
d = b.depends_on;
if iscell(d)
    d = [d{:}];
end
for k = 1:numel(d)
    if strcmp(char(d(k).name), name)
        ids{end+1} = char(d(k).document_id); %#ok<AGROW>
    end
end
end
