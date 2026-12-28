classdef TestTimeModelRead < matlab.unittest.TestCase
%TESTTIMEMODELREAD NDI reads an epoch's times in both shapes (time-model step 5).
%
%   did-schema #449 replaces `relative_time_reference` and
%   `absolute_time_reference` with one `time_reference` (did-schema #306):
%   no clock term, value.start / value.end each `seconds` or an ISO
%   `datetime`, edges frame_id, origin_id, clock_owner_id. NDI must keep
%   reading today's shape and read the new one (siblings first, did-schema
%   CLAUDE.md section 3). These tests drive the readers on documents in the
%   shapes DID-matlab writes (did2.convert.epochTime: seconds from the
%   epoch for dev_local_time, a zoneless datetime from v1's datenum for
%   exp_global_time, `Z` for utc), as plain structs, so they need no schema
%   and run on either.
%
%   Pinned decisions (Jess Haley): [time readings have no clock term]
%   (the clock is derived from origin, owner and the reading), [a datenum
%   is written to microseconds] and [epoch date clocks fixed in the
%   time-model pass] (v1's datenum comes back exactly, VH-Lab/DID-matlab
%   #567), [origin relations are RO and BFO terms], T6 [an epoch's main
%   clock is its seconds clock] (the fixed clock order) and T7 [every epoch
%   clock time names its system's device] (attribution by clock_owner_id).
%   An approx_ clock (clock_tolerance 5 s on utc, dev_global_time or
%   exp_global_time) reads back with its prefix, as DID-matlab's round trip
%   rebuilds it (did-schema #306, [epoch date clocks fixed in the time-model
%   pass]: "NDI's readers return v1's epoch table exactly").
%
%   Filtered (never passed) when did2.build.datetimeReading (DID-matlab V2,
%   #575) is not on the path.

    properties (Constant)
        DevT = [0 79.951065917968748]
        ExpT = [738328.64514620253 738328.64607156208]
    end

    methods (TestClassSetup)
        function needsDid(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.datetimeReading')), ...
                'did2.build.datetimeReading (DID-matlab V2) is not on the path');
        end
    end

    methods (Test)

        function testTodaysShapeReadsAsBefore(testCase)
            r = ndi.v2.timeClock(oldTime('a1', 'ep', 'dev_local_time', 2, 5));
            testCase.verifyTrue(r.ok);
            testCase.verifyEqual(r.shape, 'old');
            testCase.verifyEqual(r.clock, 'dev_local_time');
            testCase.verifyEqual([r.t0 r.t1], [2 7]);   % start plus duration
            testCase.verifyEqual(r.onto, {'ep'});
        end

        function testADeviceClockReadingIsDevLocalTime(testCase)
            P = ndi.unittest.vintage.TestTimeModelRead;
            r = ndi.v2.timeClock(newTime('t1', 'ep', 'Seconds', P.DevT, ...
                'Origin', 'ep', 'Owner', 'dev'));
            testCase.verifyTrue(r.ok);
            testCase.verifyEqual(r.shape, 'new');
            testCase.verifyEqual(r.clock, 'dev_local_time');
            testCase.verifyEqual([r.t0 r.t1], P.DevT);
            testCase.verifyEqual(r.onto, {'ep'});
            testCase.verifyEqual(r.owner, 'dev');
        end

        function testADateClockReadsBackV1sDatenumExactly(testCase)
            % exact for a datenum written to microseconds, day and time of
            % day apart (did2.convert.isoOfDatenum's write)
            P = ndi.unittest.vintage.TestTimeModelRead;
            txt = {isoOf(P.ExpT(1)), isoOf(P.ExpT(2))};
            r = ndi.v2.timeClock(newTime('t2', 'ep', 'Datetime', txt));
            testCase.verifyTrue(r.ok);
            testCase.verifyEqual(r.clock, 'exp_global_time');
            testCase.verifyEqual([r.t0 r.t1], P.ExpT);   % bit for bit
            rng(7);
            x = 738000 + 2000 * rand(1, 200);
            for k = 1:numel(x)
                r = ndi.v2.timeClock(newTime('t', 'ep', 'Datetime', {isoOf(x(k)), isoOf(x(k))}));
                testCase.assertEqual(r.t0, x(k), sprintf('datenum %.17g', x(k)));
            end
        end

        function testAUtcDateIsUtc(testCase)
            P = ndi.unittest.vintage.TestTimeModelRead;
            r = ndi.v2.timeClock(newTime('t3', 'ep', 'Datetime', ...
                {[isoOf(P.ExpT(1)) 'Z'], [isoOf(P.ExpT(2)) 'Z']}));
            testCase.verifyEqual(r.clock, 'utc');
            testCase.verifyEqual([r.t0 r.t1], P.ExpT);
        end

        function testSecondsFromTheOwnersClockIsDevGlobalTime(testCase)
            r = ndi.v2.timeClock(newTime('t4', 'ep', 'Seconds', [10 20], ...
                'Origin', 'dev', 'Owner', 'dev'));
            testCase.verifyEqual(r.clock, 'dev_global_time');
        end

        function testSecondsFromASessionHasNoV1Clock(testCase)
            % [session- and interaction-relative times have no v1 clock]
            r = ndi.v2.timeClock(newTime('t5', 'ep', 'Seconds', [10 20], 'Origin', 'sess'));
            testCase.verifyFalse(r.ok);
        end

        function testCountingFromAnOriginsEndHasNoV1Clock(testCase)
            % BFO:0000062 "preceded by": the number counts from the origin's end
            r = ndi.v2.timeClock(newTime('t6', 'ep', 'Seconds', [10 20], 'Origin', 'ep', ...
                'Relation', struct('node', 'BFO:0000062', 'name', 'preceded by')));
            testCase.verifyFalse(r.ok);
        end

        function testADuringTimeHasNoClock(testCase)
            r = ndi.v2.timeClock(newTime('t7', 'ep'));
            testCase.verifyFalse(r.ok);
            testCase.verifyFalse(r.reading);
            testCase.verifyEqual(r.shape, 'new');
            testCase.verifyEqual(r.onto, {'ep'});
        end

        function testAnApproxUtcReadsBackWithItsPrefix(testCase)
            % [epoch date clocks fixed in the time-model pass]: "NDI's readers
            % return v1's epoch table exactly". v1's approx_utc is migrated as
            % utc with clock_tolerance 5 s (did2.convert.epochTime) and comes
            % back as approx_utc, as DID-matlab's round trip rebuilds it
            % (did2.convert.roundtrip.daqreader_mfdaq_epochdata_ingested)
            P = ndi.unittest.vintage.TestTimeModelRead;
            p = newTime('ta1', 'ep', 'Datetime', {[isoOf(P.ExpT(1)) 'Z'], [isoOf(P.ExpT(2)) 'Z']});
            p.time_reference.clock_tolerance = struct('seconds', 5);
            r = ndi.v2.timeClock(p);
            testCase.verifyTrue(r.ok);
            testCase.verifyEqual(r.clock, 'approx_utc');
            testCase.verifyEqual([r.t0 r.t1], P.ExpT);   % the numbers are unchanged
        end

        function testAnApproxExpGlobalTimeReadsBackWithItsPrefix(testCase)
            P = ndi.unittest.vintage.TestTimeModelRead;
            p = newTime('ta2', 'ep', 'Datetime', {isoOf(P.ExpT(1)), isoOf(P.ExpT(2))});
            p.time_reference.clock_tolerance = struct('seconds', 5);
            r = ndi.v2.timeClock(p);
            testCase.verifyTrue(r.ok);
            testCase.verifyEqual(r.clock, 'approx_exp_global_time');
            testCase.verifyEqual([r.t0 r.t1], P.ExpT);
        end

        function testAnApproxDevGlobalTimeReadsBackWithItsPrefix(testCase)
            p = newTime('ta3', 'ep', 'Seconds', [10 20], 'Origin', 'dev', 'Owner', 'dev');
            p.time_reference.clock_tolerance = struct('seconds', 5);
            r = ndi.v2.timeClock(p);
            testCase.verifyEqual(r.clock, 'approx_dev_global_time');
            testCase.verifyEqual([r.t0 r.t1], [10 20]);
        end

        function testTodaysShapeReadsAnApproxClockWithItsPrefix(testCase)
            % today's relative_time_reference keeps clock_tolerance on its
            % time_reference block, where the round trip reads it
            for c = {'utc', 'exp_global_time', 'dev_global_time'}
                p = oldTime('a2', 'ep', c{1}, 738328.5, 0.001);
                p.time_reference = struct('clock_tolerance', struct('seconds', 5));
                r = ndi.v2.timeClock(p);
                testCase.verifyEqual(r.clock, ['approx_' c{1}], c{1});
                testCase.verifyEqual([r.t0 r.t1], [738328.5 738328.501], c{1});
            end
        end

        function testAnInlineApproxTimeReadsWithItsPrefix(testCase)
            P = ndi.unittest.vintage.TestTimeModelRead;
            t = newTime('t_utc', 'ep', 'Datetime', {[isoOf(P.ExpT(1)) 'Z'], [isoOf(P.ExpT(2)) 'Z']}, ...
                'Owner', 'dev');
            t.time_reference.clock_tolerance = struct('seconds', 5);
            r = ndi.v2.timeClock(inlineObservation(t));
            testCase.verifyTrue(r.ok);
            testCase.verifyEqual(r.clock, 'approx_utc');
        end

        function testOnlyAFiveSecondToleranceOnAGlobalClockIsApprox(testCase)
            % the exact cases are unchanged: no tolerance, a tolerance other
            % than 5 s, and 5 s on dev_local_time (NDI has no
            % approx_dev_local_time clock type to rebuild)
            P = ndi.unittest.vintage.TestTimeModelRead;
            utc = {[isoOf(P.ExpT(1)) 'Z'], [isoOf(P.ExpT(2)) 'Z']};
            r = ndi.v2.timeClock(newTime('te1', 'ep', 'Datetime', utc));
            testCase.verifyEqual(r.clock, 'utc');
            p = newTime('te2', 'ep', 'Datetime', utc);
            p.time_reference.clock_tolerance = struct('seconds', 1);
            testCase.verifyEqual(ndi.v2.timeClock(p).clock, 'utc');
            p = newTime('te3', 'ep', 'Datetime', utc);
            p.time_reference.clock_tolerance = struct('seconds', 0);
            testCase.verifyEqual(ndi.v2.timeClock(p).clock, 'utc');
            p = newTime('te4', 'ep', 'Seconds', P.DevT, 'Origin', 'ep', 'Owner', 'dev');
            p.time_reference.clock_tolerance = struct('seconds', 5);
            testCase.verifyEqual(ndi.v2.timeClock(p).clock, 'dev_local_time');
            r = ndi.v2.timeClock(oldTime('a3', 'ep', 'exp_global_time', 738328.5, 0.001));
            testCase.verifyEqual(r.clock, 'exp_global_time');
        end

        function testAnApproxSeriesReadsItsClockWithItsPrefix(testCase)
            % through ndi.vintage.epochSeries: the epoch table names v1's clock
            P = ndi.unittest.vintage.TestTimeModelRead;
            own = newTime('t_dev', 'ep', 'Seconds', P.DevT, 'Origin', 'ep', 'Owner', 'dev');
            exp = newTime('t_exp', 'ep', 'Datetime', {isoOf(P.ExpT(1)), isoOf(P.ExpT(2))}, ...
                'Owner', 'dev');
            exp.time_reference.clock_tolerance = struct('seconds', 5);
            [obs, lookup] = seriesFixture(own);
            s = ndi.vintage.epochSeries({obs}, lookup, ...
                'FramedBy', @(ids) containers.Map({'ep'}, {{exp, own}}));
            testCase.assertNumElements(s, 1);
            testCase.verifyEqual(cellfun(@(c) c.type, s.epoch_clock, 'UniformOutput', false), ...
                {'dev_local_time', 'approx_exp_global_time'});
            testCase.verifyEqual(s.t0_t1, {P.DevT, P.ExpT});
        end

        function testTimeOfReadsAnInstantWithItsCellTolerance(testCase)
            % [a time's start and end are time or datetime cells]: a datetime
            % cell with `Z` is an instant; its own tolerance is read
            p = newTime('ti', 'sess', 'Datetime', {'2021-07-23T16:28:23Z', '2021-07-23T16:29:23Z'});
            p.time_reference.value.start.tolerance = struct('minus', 60, 'plus', 60);
            p.time_reference.value.start.approximate = true;
            r = ndi.v2.timeOf([], p);
            testCase.verifyEqual(r.kind, 'absolute');
            testCase.verifyEqual(r.resolved_by, 'value');
            testCase.verifyEqual(r.start, datetime(2021, 7, 23, 16, 28, 23, 'TimeZone', 'UTC'));
            testCase.verifyEqual(r.end, datetime(2021, 7, 23, 16, 29, 23, 'TimeZone', 'UTC'));
            testCase.verifyEqual(r.tolerance, [60 60]);
            testCase.verifyTrue(r.approximate);
            testCase.verifyEqual(r.relation, 'happens during');
        end

        function testTimeOfNeverConvertsALocalDateTimeToUtc(testCase)
            % [a date reading is an ISO date-time, zone only when known]
            p = newTime('tl', 'ep', 'Datetime', {'2021-07-23T16:28:23', '2021-07-23T16:29:23'});
            r = ndi.v2.timeOf([], p);
            testCase.verifyEqual(r.kind, 'absolute');
            testCase.verifyTrue(isnat(r.start));
            testCase.verifyEqual(r.local_start, datetime(2021, 7, 23, 16, 28, 23));
            testCase.verifyEqual(r.local_end, datetime(2021, 7, 23, 16, 29, 23));
            testCase.verifyEqual(r.resolved_by, '');
        end

        function testTimeOfResolvesSecondsFromTheirOrigin(testCase)
            % [what a time is measured from]: seconds count from origin_id
            % (else the frame), resolved through the origin's own time
            origin = newTime('t0', 'sess', 'Datetime', {'2021-07-23T16:00:00Z', '2021-07-23T17:00:00Z'});
            p = newTime('ts', 'ep', 'Seconds', [10 20], 'Origin', 't0', 'Owner', 'dev');
            p.time_reference.clock_tolerance = struct('seconds', 5);
            cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            cache('doc:t0') = origin;
            r = ndi.v2.timeOf([], p, 0, cache);
            testCase.verifyEqual(r.kind, 'relative');
            testCase.verifyEqual(r.referent_id, 't0');
            testCase.verifyEqual(r.clock_owner_id, 'dev');
            testCase.verifyEqual([r.start_offset r.end_offset], [10 20]);
            testCase.verifyEqual(r.resolved_by, 'offset');
            testCase.verifyEqual(r.start, datetime(2021, 7, 23, 16, 0, 10, 'TimeZone', 'UTC'));
            testCase.verifyEqual(r.end, datetime(2021, 7, 23, 16, 0, 20, 'TimeZone', 'UTC'));
            testCase.verifyTrue(r.approximate);
            testCase.verifyEqual(r.tolerance, [5 5]);
        end

        function testTimeOfReadsATimeWithNoReadingAsItsFramesExtent(testCase)
            frame = newTime('t0', 'sess', 'Datetime', {'2021-07-23T16:00:00Z', '2021-07-23T17:00:00Z'});
            p = newTime('td', 't0');
            cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            cache('doc:t0') = frame;
            r = ndi.v2.timeOf([], p, 0, cache);
            testCase.verifyEqual(r.kind, 'relative');
            testCase.verifyEqual(r.referent_id, 't0');
            testCase.verifyEqual(r.resolved_by, 'relation');
            testCase.verifyEqual(r.start, frame_start());
            testCase.verifyTrue(r.approximate);
        end

        function testTimeOfDoesNotResolveCountingFromAnOriginsEnd(testCase)
            origin = newTime('t0', 'sess', 'Datetime', {'2021-07-23T16:00:00Z', '2021-07-23T17:00:00Z'});
            p = newTime('tb', 'ep', 'Seconds', [10 20], 'Origin', 't0', ...
                'Relation', struct('node', 'BFO:0000062', 'name', 'preceded by'));
            cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            cache('doc:t0') = origin;
            r = ndi.v2.timeOf([], p, 0, cache);
            testCase.verifyEqual(r.relation, 'preceded by');
            testCase.verifyTrue(isnat(r.start));
            testCase.verifyEqual(r.resolved_by, '');
        end

        function testTimeOfLeavesAnUnresolvableOriginUnresolved(testCase)
            % the origin is not in the cache and the container holds nothing:
            % offsets are read, the instant is not
            p = newTime('tu', 'ep', 'Seconds', [1 2], 'Origin', 'missing');
            cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            cache('doc:missing') = [];
            r = ndi.v2.timeOf([], p, 0, cache);
            testCase.verifyEqual([r.start_offset r.end_offset], [1 2]);
            testCase.verifyTrue(isnat(r.start));
        end

        function testTheClockOrderIsFixedAndMatchesDid(testCase)
            names = {'utc', 'exp_global_time', 'approx_utc', 'dev_local_time', ...
                'dev_global_time', 'zzz', 'approx_exp_global_time'};
            got = names(ndi.v2.epochClockOrder(names));
            testCase.verifyEqual(got, {'dev_local_time', 'dev_global_time', ...
                'exp_global_time', 'approx_exp_global_time', 'utc', 'approx_utc', 'zzz'});
            if ~isempty(which('did2.convert.epochClockOrder'))
                testCase.verifyEqual(ndi.v2.epochClockOrder(names), ...
                    did2.convert.epochClockOrder(names), 'DID-matlab''s order (#587)');
            end
        end

        function testASeriesReadsItsOwnersClocksInTheFixedOrder(testCase)
            % Dab's epoch: v1 epoch_clock {dev_local_time, exp_global_time};
            % the time model writes one time per clock, owned by the rig's
            % device, framed by the epoch, in no order
            P = ndi.unittest.vintage.TestTimeModelRead;
            own = newTime('t_dev', 'ep', 'Seconds', P.DevT, 'Origin', 'ep', 'Owner', 'dev');
            exp = newTime('t_exp', 'ep', 'Datetime', {isoOf(P.ExpT(1)), isoOf(P.ExpT(2))}, ...
                'Owner', 'dev');
            other = newTime('t_oth', 'ep', 'Seconds', [0 5], 'Origin', 'ep', 'Owner', 'dev2');
            [obs, lookup] = seriesFixture(own);
            framed = @(ids) containers.Map({'ep'}, {{exp, other, own}});
            s = ndi.vintage.epochSeries({obs}, lookup, 'FramedBy', framed);
            testCase.assertNumElements(s, 1);
            testCase.verifyEqual(s.epoch_id, 't00001');
            testCase.verifyEqual(cellfun(@(c) c.type, s.epoch_clock, 'UniformOutput', false), ...
                {'dev_local_time', 'exp_global_time'});
            testCase.verifyEqual(s.t0_t1, {P.DevT, P.ExpT});
            testCase.verifyEmpty(s.clock_problem);
        end

        function testAnUntiedSeriesReadsTheTimesWithNoOwner(testCase)
            P = ndi.unittest.vintage.TestTimeModelRead;
            own = newTime('t_dev', 'ep', 'Seconds', P.DevT, 'Origin', 'ep');
            tied = newTime('t_exp', 'ep', 'Datetime', {isoOf(P.ExpT(1)), isoOf(P.ExpT(2))}, ...
                'Owner', 'dev');
            [obs, lookup] = seriesFixture(own);
            s = ndi.vintage.epochSeries({obs}, lookup, ...
                'FramedBy', @(ids) containers.Map({'ep'}, {{tied, own}}));
            testCase.verifyEqual(cellfun(@(c) c.type, s.epoch_clock, 'UniformOutput', false), ...
                {'dev_local_time'});
        end

        function testAnInlineTimeIsReadAsASharedTime(testCase)
            % [an interaction's time is shared or inline, and names its
            % frame] (Jess Haley, 2026-12-10): an interaction's inline time
            % names its frame by the interaction's own frame_id, and reads
            % as the shared time it could have been
            P = ndi.unittest.vintage.TestTimeModelRead;
            obs = inlineObservation(newTime('t_dev', 'ep', 'Seconds', P.DevT, ...
                'Origin', 'ep', 'Owner', 'dev'));
            r = ndi.v2.timeClock(obs);
            testCase.verifyTrue(r.ok);
            testCase.verifyEqual(r.shape, 'new');
            testCase.verifyEqual(r.onto, {'ep'}, 'the interaction''s own frame');
            testCase.verifyEqual(r.clock, 'dev_local_time');
            testCase.verifyEqual([r.t0 r.t1], P.DevT);
            testCase.verifyEqual(r.owner, 'dev');
        end

        function testARelationsInlineTimeIsReadAsASharedTime(testCase)
            % [a relation carries its own time] (Jess Haley, 2026-12-27): a
            % directed relation's inline time names its frame by the
            % relation's own frame_id and reads as an interaction's does
            P = ndi.unittest.vintage.TestTimeModelRead;
            rel = inlineRelation(newTime('t_dev', 'ep', 'Seconds', P.DevT, ...
                'Origin', 'ep', 'Owner', 'dev'));
            r = ndi.v2.timeClock(rel);
            testCase.verifyTrue(r.ok);
            testCase.verifyEqual(r.shape, 'new');
            testCase.verifyEqual(r.onto, {'ep'}, 'the relation''s own frame');
            testCase.verifyEqual(r.clock, 'dev_local_time');
            testCase.verifyEqual([r.t0 r.t1], P.DevT);
            testCase.verifyEqual(r.owner, 'dev');
            [d, blk] = ndi.v2.inlineTime(rel);
            testCase.verifyEqual(d.document_class.class_name, 'time_reference');
            testCase.verifyEqual(blk.origin_relation.node, 'RO:0002092');
            testCase.verifyEqual(ndi.v2.relationEpoch(rel), 'ep', 'its time''s frame is its epoch');
        end

        function testARelationsInlineDateReadsAsItsSharedTime(testCase)
            % ndi.relation.time reads the inline time as the time_reference
            % it could have been (ndi.v2.timeOf on each, the same result)
            shared = newTime('t_utc', 'ep', 'Datetime', {'2021-07-23T16:00:00Z', '2021-07-23T16:05:00Z'});
            rel = inlineRelation(shared);
            t = ndi.relation.time([], rel);
            want = ndi.v2.timeOf([], shared);
            testCase.assertNotEmpty(t, 'the relation has a time');
            testCase.verifyEqual(t.kind, 'absolute');
            testCase.verifyEqual(t.start, want.start);
            testCase.verifyEqual(t.end, want.end);
            testCase.verifyEqual(t.start, frame_start());
        end

        function testARelationWithASharedTimeIsNotAnInlineTime(testCase)
            % a relation has one time ([a directed relation has one time]):
            % with a time_reference_id it is the document it names
            P = ndi.unittest.vintage.TestTimeModelRead;
            rel = inlineRelation(newTime('t_dev', 'ep', 'Seconds', P.DevT, 'Origin', 'ep', 'Owner', 'dev'));
            rel.depends_on(end+1) = struct('name', 'time_reference_id', 'value', 't_dev');
            testCase.verifyEmpty(ndi.v2.inlineTime(rel));
            r = ndi.v2.timeClock(rel);
            testCase.verifyFalse(r.ok);
            testCase.verifyEmpty(r.shape);
        end

        function testAnInteractionWithASharedTimeIsNotATime(testCase)
            % its time is the document it names, read on its own
            P = ndi.unittest.vintage.TestTimeModelRead;
            own = newTime('t_dev', 'ep', 'Seconds', P.DevT, 'Origin', 'ep', 'Owner', 'dev');
            obs = seriesFixture(own);
            obs.document_class.superclasses = struct('class_name', {'interaction', 'statement'});
            r = ndi.v2.timeClock(obs);
            testCase.verifyFalse(r.ok);
            testCase.verifyEmpty(r.shape);
        end

        function testASeriesWithAnInlineTimeIsFoundByItsEpoch(testCase)
            % an epoch search reads an inline frame as it reads a shared
            % time's: the observation is a series of the epoch it frames
            P = ndi.unittest.vintage.TestTimeModelRead;
            own = newTime('t_dev', 'ep', 'Seconds', P.DevT, 'Origin', 'ep', 'Owner', 'dev');
            [~, lookup] = seriesFixture(own);
            obs = inlineObservation(own);
            s = ndi.vintage.epochSeries({obs}, lookup);
            testCase.assertNumElements(s, 1);
            testCase.verifyEqual(s.epoch_id, 't00001');
            testCase.verifyEqual(s.epoch_doc_id, 'ep');
            testCase.verifyEqual(s.epoch_clock{1}.type, 'dev_local_time');
            testCase.verifyEqual(s.t0_t1{1}, P.DevT);
        end

        function testWithoutFramedByASeriesReadsItsOwnClock(testCase)
            P = ndi.unittest.vintage.TestTimeModelRead;
            own = newTime('t_dev', 'ep', 'Seconds', P.DevT, 'Origin', 'ep', 'Owner', 'dev');
            [obs, lookup] = seriesFixture(own);
            s = ndi.vintage.epochSeries({obs}, lookup);
            testCase.assertNumElements(s, 1);
            testCase.verifyEqual(s.epoch_clock{1}.type, 'dev_local_time');
            testCase.verifyEqual(s.t0_t1{1}, P.DevT);
        end

    end
end

% =====================================================================

function txt = isoOf(x)
% a v1 datenum written as DID-matlab writes it (did2.convert.isoOfDatenum):
% the day and the microsecond of the day apart
day = floor(x);
us = round((x - day) * 86400e6);
dv = datevec(day);
txt = sprintf('%04d-%02d-%02dT%02d:%02d:%09.6f', dv(1), dv(2), dv(3), ...
    floor(us / 3.6e9), floor(mod(us, 3.6e9) / 6e7), mod(us, 6e7) / 1e6);
end

function p = oldTime(id, referent, clockName, start, duration)
p = struct();
p.document_class = struct('class_name', 'relative_time_reference');
p.base = struct('id', id, 'session_id', 'sess');
p.depends_on = struct('name', 'referent_id', 'value', referent);
p.relative_time_reference = struct('value', struct( ...
    'clock', struct('node', '', 'name', clockName), ...
    'start', struct('seconds', start), 'duration', struct('seconds', duration)));
end

function p = newTime(id, frame, varargin)
% a time_reference as did2.build.timeReference writes it
o = struct('Seconds', [], 'Datetime', {{}}, 'Origin', '', 'Owner', '', ...
    'Relation', struct('node', 'RO:0002092', 'name', 'happens during'));
for k = 1:2:numel(varargin)
    o.(varargin{k}) = varargin{k + 1};
end
p = struct();
p.document_class = struct('class_name', 'time_reference');
p.base = struct('id', id, 'session_id', 'sess');
dep = struct('name', 'frame_id', 'value', frame);
if ~isempty(o.Origin); dep(end+1) = struct('name', 'origin_id', 'value', o.Origin); end
if ~isempty(o.Owner); dep(end+1) = struct('name', 'clock_owner_id', 'value', o.Owner); end
p.depends_on = dep;
tr = struct('origin_relation', o.Relation);
if ~isempty(o.Seconds)
    tr.value = struct('start', struct('seconds', o.Seconds(1)), ...
        'end', struct('seconds', o.Seconds(2)));
elseif ~isempty(o.Datetime)
    tr.value = struct('start', struct('datetime', o.Datetime{1}), ...
        'end', struct('datetime', o.Datetime{2}));
end
p.time_reference = tr;
end

function [obs, lookup] = seriesFixture(own)
obs = struct();
obs.document_class = struct('class_name', 'observation');
obs.base = struct('id', 'ee_1', 'session_id', 'sess');
obs.depends_on = [struct('name', 'entity_id', 'value', 'el_neuron'), ...
    struct('name', 'time_reference_id', 'value', ndi.document.idOf(own))];
ep = struct();
ep.document_class = struct('class_name', 'entity');
ep.base = struct('id', 'ep', 'session_id', 'sess');
ep.entity = struct('type', struct('node', 'EMPTY:0000383', 'name', 'recording epoch'), ...
    'local_identifier', 't00001');
ep.depends_on = struct('name', 'session_id', 'value', 'sess');
docs = containers.Map({ndi.document.idOf(own), 'ep'}, {own, ep});
lookup = @(id) lookupIn(docs, id);
end

function obs = inlineObservation(t)
% an observation whose time is INLINE: the time T's block as the
% interaction's own `time_reference`, T's frame, origin and owner edges on
% the observation, no time_reference_id
obs = struct();
obs.document_class = struct('class_name', 'observation', 'superclasses', ...
    struct('class_name', {'interaction', 'statement'}));
obs.base = struct('id', 'ee_inline', 'session_id', 'sess');
obs.depends_on = [struct('name', 'entity_id', 'value', 'el_neuron'), t.depends_on];
obs.interaction = struct('time_reference', t.time_reference);
end

function rel = inlineRelation(t)
% a `member of` directed relation whose time is INLINE ([a relation carries
% its own time]): T's block as the relation's own `time_reference`, T's
% frame, origin and owner edges on the relation, no time_reference_id
rel = struct();
rel.document_class = struct('class_name', 'directed_relation', 'superclasses', ...
    struct('class_name', {'relation', 'document'}));
rel.base = struct('id', 'rr_inline', 'session_id', 'sess');
rel.depends_on = [struct('name', 'child_id', 'value', 'el_neuron'), ...
    struct('name', 'parent_id', 'value', 'el_ensemble'), t.depends_on];
rel.directed_relation = struct('relation', struct('node', 'RO:0002350', 'name', 'member of'), ...
    'time_reference', t.time_reference);
end

function d = lookupIn(m, id)
d = [];
if isKey(m, id); d = m(id); end
end

function t = frame_start()
t = datetime(2021, 7, 23, 16, 0, 0, 'TimeZone', 'UTC');
end
