classdef TestV2MakerRows < matlab.unittest.TestCase
%TESTV2MAKERROWS NDI's v2 makers as row builders: the rows, without a database.
%
%   ndi.v2.writer.probeRows and ndi.v2.writer.epochRows turn a new probe and
%   a new recording epoch into the rows of the writer templates that hold
%   their final v2 shape ([the makers are row builders], Jess Haley,
%   2026-12-31; [ingest writes v2 directly], 2026-11-17;
%   VH-Lab/NDI-matlab#1264). Plain code: the tables migration reads
%   (device kinds, recording modality and variable, recording mode) are
%   given here, so the test needs no DID-matlab and no schema.
%   TestWriterMakers writes the same rows into a database.

    methods (Test)
        function testAProbeIsADeviceWithItsKind(testCase)
            [s, r] = ndi.v2.writer.probeRows(probes(), testCase.probeOptions{:});
            testCase.verifyEqual(r.rows, 2, 'the denominator: every probe given');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(s.devices.main.columns, {'@row', 'local_identifier', 'name', 'session'});
            testCase.verifyEqual(s.devices.main.cells, {'p1', 'ctx | 1', 'ctx', 'day_1'; ...
                'p2', 'cell | 2', 'cell', 'day_1'});
            testCase.verifyEqual(s.kinds.main.columns, ...
                {'@row', 'entity', 'entity_session', 'term.node', 'term.name'});
            testCase.verifyEqual(s.kinds.main.cells(:, 2:4), {'ctx | 1', 'day_1', 'K:ntrode'; ...
                'cell | 2', 'day_1', 'K:pipette'}, 'the device kind of each type');
            testCase.verifyEqual({r.probes.local_identifier}, {'ctx | 1', 'cell | 2'});
        end

        function testAProbeGivenTwiceIsOneDevice(testCase)
            p = probes();
            p(3) = p(1);
            [s, r] = ndi.v2.writer.probeRows(p, testCase.probeOptions{:});
            testCase.verifyEqual(r.rows, 3);
            testCase.verifyEqual(r.devices, 2);
            testCase.verifySize(s.devices.main.cells, [2 4]);
            p(3).type = 'patch-Vm';
            [s, r] = ndi.v2.writer.probeRows(p, testCase.probeOptions{:});
            testCase.verifyEqual(r.refusals(1).code, 'disagree');
            testCase.verifyEmpty(s.devices.main.cells, 'all or nothing');
        end

        function testATypeWithNoDeviceKindIsRefusedNotGuessed(testCase)
            p = probes();
            p(2).type = 'spikes';
            [s, r] = ndi.v2.writer.probeRows(p, testCase.probeOptions{:});
            testCase.verifyNumElements(r.refusals, 1);
            testCase.verifyEqual(r.refusals(1).code, 'no device kind');
            testCase.verifyEqual(r.refusals(1).row, 2);
            testCase.verifyEmpty(s.devices.main.cells);
            testCase.verifyEmpty(s.kinds.main.cells);
        end

        function testAnEpochWritesItsTimesAndOneObservationPerProbe(testCase)
            [s, r] = ndi.v2.writer.epochRows(epoch(), testCase.epochOptions{:});
            testCase.verifyEqual(r.rows, 1, 'the denominator: every epoch given');
            testCase.verifyEqual(r.files, 2, 'and every file');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(s.epochs.main.cells, {'e1', 't00001', 'day_1'});
            % "during the epoch" first, then one time per placed clock
            t = s.times.main;
            col = @(name) t.cells(:, strcmp(t.columns, name));
            testCase.verifyEqual(r.times, 3);
            testCase.verifyEqual(col('frame'), {'t00001'; 't00001'; 't00001'}, 'every time framed by the epoch');
            testCase.verifyEqual(col('origin_relation.name'), repmat({'happens during'}, 3, 1));
            testCase.verifyEqual(col('origin_id'), {''; '@entity:e1'; ''}, ...
                'the device clock counts from the epoch');
            testCase.verifyEqual(col('clock_owner_id'), {''; 'RIG'; 'RIG'});
            testCase.verifyEqual(col('value.start.seconds'), {[]; 0; []});
            testCase.verifyEqual(col('value.end.seconds'), {[]; 12.5; []});
            testCase.verifyEqual(col('value.start.datetime'), {''; ''; '2020-01-01T10:00:00'});
            testCase.verifyEqual(col('value.start.zone'), {''; ''; 'Z'});
            % one observation per recording probe, grouped by kind and variable
            testCase.verifyEqual(r.recordings, 2);
            testCase.verifyNumElements(s.recordings, 2);
            testCase.verifyEqual({s.recordings.valueKind}, {'voltage', 'current'});
            m = s.recordings(1).main;
            c = @(name) m.cells{1, strcmp(m.columns, name)};
            testCase.verifyEqual(c('entity'), 'mouse_0001');
            testCase.verifyEqual(c('instrument'), 'ctx | 1');
            testCase.verifyEqual(c('instrument_session'), 'day_1');
            testCase.verifyEqual(c('acquisition_system_id'), 'RIG');
            testCase.verifyEqual(c('method.term.node'), 'M:n-trode');
            testCase.verifyEqual(c('time_reference_id'), '@time:t1', 'timed by "during the epoch"');
            testCase.verifyEqual(c('@location'), {'/data/t1.rhd', '/data/t1.epochprobemap'}, ...
                'the epoch''s files, listed');
            testCase.verifyEqual(c('@format'), {'F:rhd', 'F:map'});
            m2 = s.recordings(2).main;
            testCase.verifyEqual(m2.cells{1, strcmp(m2.columns, '@location')}, ...
                {'/data/t1.rhd', '/data/t1.epochprobemap'}, 'every observation lists the same files');
            % the stimulator: a manipulation with its device kind's term
            testCase.verifyEqual(r.stimulations, 1);
            st = s.stimulations(1);
            testCase.verifyEqual(st.term.node, 'SNOMEDCT:36645008');
            testCase.verifyEqual(st.main.cells{1, strcmp(st.main.columns, 'instrument')}, 'led | 1');
            testCase.verifyFalse(any(strcmp(st.main.columns, '@location')), 'a manipulation holds no file');
        end

        function testWhatAnEpochHoldsThatNoRowWritesIsListed(testCase)
            % [epoch sync commits without a preview]: everything it could
            % not place is reported, and none of it written
            e = epoch();
            e.times(end+1) = struct('clock', 'dev_global_time', 't0', 0, 't1', 1);
            e.probes(end+1) = struct('probe', 'odd | 1', 'type', 'mystery', 'subject', 'mouse_0001');
            e.probes(end+1) = struct('probe', 'lone | 1', 'type', 'n-trode', 'subject', '');
            [s, r] = ndi.v2.writer.epochRows(e, testCase.epochOptions{:});
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.times, 3, 'the global clock is not written');
            testCase.verifyEqual(r.recordings, 2);
            testCase.verifyEqual({r.unwritten.what}, {'clock', 'probe', 'probe'});
            testCase.verifyEqual({r.unwritten.item}, {'dev_global_time', 'odd | 1', 'lone | 1'});
            testCase.verifySize(s.recordings(1).main.cells, [1 12], ...
                'one row; its twelfth column is @data (the native ingest, #1270)');
        end

        function testFilesNoObservationHoldsAreListed(testCase)
            e = epoch();
            e.probes = e.probes(3);   % the stimulator only
            [s, r] = ndi.v2.writer.epochRows(e, testCase.epochOptions{:});
            testCase.verifyEmpty(s.recordings);
            testCase.verifyEqual({r.unwritten.what}, {'file', 'file'});
            testCase.verifyEqual({r.unwritten.item}, {'/data/t1.rhd', '/data/t1.epochprobemap'});
        end

        function testAProbeInSeveralRowsIsOneObservation(testCase)
            e = epoch();
            e.probes(end+1) = e.probes(1);
            [~, r] = ndi.v2.writer.epochRows(e, testCase.epochOptions{:});
            testCase.verifyEqual(r.recordings, 2);
            e.probes(end).type = 'patch-I';
            [s, r] = ndi.v2.writer.epochRows(e, testCase.epochOptions{:});
            testCase.verifyEqual(r.refusals(1).code, 'disagree');
            testCase.verifyEmpty(s.epochs.main.cells, 'all or nothing');
        end

        function testAnEpochGivenTwiceIsRefused(testCase)
            e = [epoch(), epoch()];
            [s, r] = ndi.v2.writer.epochRows(e, testCase.epochOptions{:});
            testCase.verifyEqual(r.rows, 2);
            testCase.verifyEqual(r.refusals(1).code, 'duplicate');
            testCase.verifyEmpty(s.times.main.cells);
        end

        function testASubjectMayBeNamedById(testCase)
            e = epoch();
            e.probes = struct('probe', 'ctx | 1', 'type', 'n-trode', 'subject', '', 'subject_id', 'SUBJECTID');
            [s, ~] = ndi.v2.writer.epochRows(e, testCase.epochOptions{:});
            m = s.recordings(1).main;
            testCase.verifyEqual(m.cells{1, strcmp(m.columns, 'entity_id')}, 'SUBJECTID');
            testCase.verifyEqual(m.cells{1, strcmp(m.columns, 'entity')}, '');
        end
    end

    methods
        function o = probeOptions(~)
            kinds = {'n-trode', 'K:ntrode', 'Electrode'; 'patch-Vm', 'K:pipette', 'Pipette'; ...
                'patch-I', 'K:pipette', 'Pipette'};
            o = {'Kinds', kinds, 'Handle', @handle};
        end

        function o = epochOptions(~)
            o = {'Modality', @modality, 'Variable', @(n) struct('node', ['V:' n], 'name', n), ...
                'Mode', @(t) struct('node', ['M:' t], 'name', t), ...
                'StimulatorTerm', @(t) struct('node', 'SNOMEDCT:36645008', 'name', 'Stimulator')};
        end
    end
end

function p = probes()
p = struct('session', {'day_1', 'day_1'}, 'name', {'ctx', 'cell'}, 'reference', {1, 2}, ...
    'type', {'n-trode', 'patch-Vm'});
end

function e = epoch()
e = struct('session', 'day_1', 'epoch', 't00001', 'rig_id', 'RIG', ...
    'times', struct('clock', {'dev_local_time', 'utc'}, 't0', {0, '2020-01-01T10:00:00'}, ...
        't1', {12.5, '2020-01-01T10:00:12.5'}), ...
    'files', struct('path', {'/data/t1.rhd', '/data/t1.epochprobemap'}, 'format', {'F:rhd', 'F:map'}), ...
    'probes', struct('probe', {'ctx | 1', 'cell | 2', 'led | 1'}, 'type', {'n-trode', 'patch-I', 'stimulator'}, ...
        'subject', {'mouse_0001', 'mouse_0001', 'mouse_0001'}));
end

function [localId, problem] = handle(name, reference)
localId = sprintf('%s | %d', name, reference);
problem = '';
end

function [entries, disposition] = modality(type)
none = struct('class', {}, 'mixin', {}, 'variable', {});
switch type
    case 'n-trode'
        entries = struct('class', 'observation', 'mixin', 'voltage', 'variable', 'voltage');
        disposition = 'recording';
    case 'patch-I'
        entries = struct('class', 'observation', 'mixin', 'current', 'variable', 'current');
        disposition = 'recording';
    case 'stimulator'
        entries = none;
        disposition = 'stimulator';
    otherwise
        entries = none;
        disposition = 'unresolved';
end
end
