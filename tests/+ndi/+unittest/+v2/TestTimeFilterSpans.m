classdef TestTimeFilterSpans < matlab.unittest.TestCase
%TESTTIMEFILTERSPANS The time filters compare spans in the time model.
%
%   Decided by Jess Haley, 2026-12-04 [time filters compare spans] (T5, "A"):
%   ndi.v2.timeFilter treats a time written at a precision as the span it
%   covers (a minute-precise 14:05 is 14:05:00-14:05:59), widened by any
%   stated tolerance; a comparison holds only when the data support it at
%   that precision ('=3h' when 3 h is inside the possible length, '>3h' and
%   '<3h' only when every possible length is beyond it); a time given only
%   by its relation to another (an origin and BFO:0000063 "precedes") is a
%   bound. On today's shape the filters read the stored instants exactly, as
%   before.
%
%   The documents are hand-written structs in the shapes did2.build writes,
%   held in the cache ndi.v2.timeFilter reads through, so the tests need no
%   database and no schema. Filtered (never passed) when
%   did2.build.datetimeReading (DID-matlab V2) is not on the path.

    methods (TestClassSetup)
        function needsDid(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.datetimeReading')), ...
                'did2.build.datetimeReading (DID-matlab V2) is not on the path');
        end
    end

    methods (Test)

        function testADurationIsComparedAtItsPrecision(testCase)
            % starved from 12:17 (written to the minute, +-60 s) to 15:17:10
            % (a video time, exact): the possible length is about 2 h 58 min
            % to 3 h 02 min, so "3 h as stated" holds and "> 3 h" does not
            t = newTime('t1', {'2022-02-04T12:17', '2022-02-04T15:17:10'});
            t.time_reference.value.start.tolerance = struct('minus', 60, 'plus', 60);
            t.time_reference.value.start.approximate = true;
            [docs, cache] = fixture({t}, {statementAt('s1', 't1')});
            f = @(d, tolerant) ndi.v2.timeFilter([], docs, struct('duration', d), tolerant, cache);
            testCase.verifyTrue(f('=3h', false), '3 h is inside the possible length');
            testCase.verifyTrue(f('>=3h', false));
            testCase.verifyTrue(f('<=3h', false));
            testCase.verifyFalse(f('>3h', false), 'not every possible length is over 3 h');
            testCase.verifyFalse(f('<3h', false), 'not every possible length is under 3 h');
            testCase.verifyTrue(f('>3h', true), 'tolerant: some possible length is over 3 h');
            testCase.verifyTrue(f('<3h', true), 'tolerant: some possible length is under 3 h');
            testCase.verifyFalse(f('>4h', true), 'no possible length is over 4 h');
            testCase.verifyTrue(f('>2h', false), 'every possible length is over 2 h');
        end

        function testAMinuteIsTheWholeMinute(testCase)
            % 14:05 written to the minute, no tolerance: 14:05:00 to 14:06:00
            t = newTime('t2', {'2022-02-04T14:05'});
            [docs, cache] = fixture({t}, {statementAt('s2', 't2')});
            f = @(n, q, tolerant) ndi.v2.timeFilter([], docs, struct(n, q), tolerant, cache);
            testCase.verifyTrue(f('at', '2022-02-04T14:05:30', false), 'inside the minute');
            testCase.verifyFalse(f('at', '2022-02-04T14:07', false));
            testCase.verifyFalse(f('before', '2022-02-04T14:05:30', false), ...
                'it may end after 14:05:30');
            testCase.verifyTrue(f('before', '2022-02-04T14:06', false), 'the whole minute is before 14:06');
            testCase.verifyTrue(f('before', '2022-02-04T14:05:30', true), 'tolerant: it may');
            testCase.verifyTrue(f('after', '2022-02-04T14:04:59', false));
            testCase.verifyFalse(f('after', '2022-02-04T14:05:30', false), 'it may start before 14:05:30');
            testCase.verifyTrue(f('after', '2022-02-04T14:05:30', true), 'tolerant: it may');
            testCase.verifyTrue(f('during', '2022-02-04', false), 'a whole day');
        end

        function testAToleranceWidensTheSpan(testCase)
            % 14:05:00 written to the second, up to 5 min early
            t = newTime('t3', {'2022-02-04T14:05:00'});
            t.time_reference.value.start.tolerance = struct('minus', 300, 'plus', 0);
            [docs, cache] = fixture({t}, {statementAt('s3', 't3')});
            f = @(n, q) ndi.v2.timeFilter([], docs, struct(n, q), false, cache);
            testCase.verifyTrue(f('at', '2022-02-04T14:01'), 'within the tolerance');
            testCase.verifyFalse(f('after', '2022-02-04T14:01'), 'it may have been 14:00');
            testCase.verifyTrue(f('after', '2022-02-04T13:59'));
            testCase.verifyTrue(f('before', '2022-02-04T14:05:01'));
        end

        function testPrecedesIsABound(testCase)
            % a pour known only to precede the seeding (origin the seeding's
            % time, BFO:0000063, no reading)
            seed = newTime('seed', {'2022-02-02T10:00'});
            pour = newTime('pour', {});
            pour.depends_on(end+1) = struct('name', 'origin_id', 'value', 'seed');
            pour.time_reference.origin_relation = struct('node', 'BFO:0000063', 'name', 'precedes');
            [docs, cache] = fixture({seed, pour}, {statementAt('s4', 'pour')});
            f = @(n, q) ndi.v2.timeFilter([], docs, struct(n, q), false, cache);
            testCase.verifyTrue(f('before', '2030-01-01'), 'the bound decides it');
            testCase.verifyTrue(f('before', '2022-02-02T10:01'), ...
                'it ended before the seeding''s minute was over');
            testCase.verifyFalse(f('before', '2022-02-02T10:00:30'), ...
                'the seeding may have been after 10:00:30: undecided');
            testCase.verifyFalse(f('after', '2030-01-01'), 'it ended before the seeding');
            [k, info] = ndi.v2.timeFilter([], docs, struct('at', '2022-02-02T09:00'), false, cache);
            testCase.verifyFalse(k, 'a bound cannot place it');
            testCase.verifyEqual(info.bound, 1);
        end

        function testTodaysShapeIsReadExactly(testCase)
            % absolute_time_reference: the stored instants, as before
            p = struct();
            p.document_class = struct('class_name', 'absolute_time_reference');
            p.base = struct('id', 'old', 'session_id', 'sess');
            p.depends_on = struct('name', 'session_id', 'value', 'sess');
            p.absolute_time_reference = struct('value', struct( ...
                'start', struct('utc', '2022-02-04T20:17:00.000Z', 'source_timezone', 'America/Los_Angeles'), ...
                'end', struct('utc', '2022-02-04T23:17:10.000Z')));
            [docs, cache] = fixture({p}, {statementAt('s5', 'old')});
            f = @(d) ndi.v2.timeFilter([], docs, struct('duration', d), false, cache);
            testCase.verifyTrue(f('>3h'), 'today''s shape: 3 h 10 s, exactly');
            testCase.verifyFalse(f('=3h'));
            g = @(n, q) ndi.v2.timeFilter([], docs, struct(n, q), false, cache);
            testCase.verifyTrue(g('before', '2022-02-04T15:17:11'));
            testCase.verifyFalse(g('before', '2022-02-04T15:17:09'));
        end
    end
end

% -------------------------------------------------------------------------

function p = newTime(id, readings)
% a time_reference as did2.build.timeReference writes it: datetime cells in
% the lab's zone, framed by the session
p = struct();
p.document_class = struct('class_name', 'time_reference');
p.base = struct('id', id, 'session_id', 'sess');
p.depends_on = struct('name', 'frame_id', 'value', 'sess');
tr = struct('origin_relation', struct('node', '', 'name', ''));
if ~isempty(readings)
    v = struct('start', struct('datetime', readings{1}, 'zone', 'America/Los_Angeles'));
    if numel(readings) > 1
        v.end = struct('datetime', readings{2}, 'zone', 'America/Los_Angeles');
    end
    tr.value = v;
end
p.time_reference = tr;
end

function s = statementAt(id, timeId)
s = struct();
s.document_class = struct('class_name', 'observation');
s.base = struct('id', id, 'session_id', 'sess');
s.depends_on = struct('name', 'time_reference_id', 'value', timeId);
end

function [docs, cache] = fixture(times, docs)
% a cache holding every document the filter reads, and the session as absent
cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
cache('doc:sess') = [];
for k = 1:numel(times)
    cache(['doc:' ndi.document.idOf(times{k})]) = times{k};
end
end
