classdef test_randomPulses < matlab.unittest.TestCase
    % TEST_RANDOMPULSES - tests for ndi.time.syncrule.randomPulses
    %
    % The rule matches a shared, irregular pulse train recorded by two DAQ
    % systems on independent clocks. These tests use the mock DAQ systems in
    % this package, so no data files are needed.

    methods (TestMethodSetup)
        function clearCache(testCase) %#ok<MANU>
            ndi.time.syncrule.randomPulses.clearEventCache();
        end
    end

    methods (Static)
        function T = randomPulseTimes(n, seed)
            % RANDOMPULSETIMES - N irregular pulse times (s) from a fixed seed
            s = RandStream('mt19937ar', 'Seed', seed);
            T = cumsum(0.2 + 0.8 * rand(s, n, 1));
        end

        function node = makeNode(daqName, epochId)
            node = struct('objectname', daqName, 'epoch_id', epochId, ...
                'objectclass', 'ndi.unittest.time.syncrule.MockMFDAQ', ...
                'epoch_clock', struct('type', 'dev_local_time'), ...
                'underlying_epochs', struct('underlying', {{[epochId '_' daqName '.dat']}}));
        end

        function params = makeParams(ch1, ch2)
            params = struct('daqsystem1_name', 'daq1', 'daqsystem2_name', 'daq2', ...
                'daqsystem_ch1', ch1, 'daqsystem_ch2', ch2, ...
                'epochclocktype', 'dev_local_time', 'errorOnFailure', false);
        end
    end

    methods (Test)

        function testParseDigitalAndMarkerChannels(testCase)
            [t, n] = ndi.time.syncrule.randomPulses.parseChannel('dep1');
            testCase.verifyEqual(t, 'dep');
            testCase.verifyEqual(n, 1);
            [t, n] = ndi.time.syncrule.randomPulses.parseChannel('mk12');
            testCase.verifyEqual(t, 'mk');
            testCase.verifyEqual(n, 12);
        end

        function testParseAnalogChannelWithThreshold(testCase)
            [t, n] = ndi.time.syncrule.randomPulses.parseChannel('aep2_t1.5');
            testCase.verifyEqual(t, 'aep_t1.5');
            testCase.verifyEqual(n, 2);
            [t, n] = ndi.time.syncrule.randomPulses.parseChannel('aen3_t-0.5');
            testCase.verifyEqual(t, 'aen_t-0.5');
            testCase.verifyEqual(n, 3);
            [t, n] = ndi.time.syncrule.randomPulses.parseChannel('aimp4_t2');
            testCase.verifyEqual(t, 'aimp_t2');
            testCase.verifyEqual(n, 4);
        end

        function testParseChannelWithoutNumber(testCase)
            % No channel number: the first logical channel (NaN here; it is
            % resolved per epoch from the probe map).
            [t, n] = ndi.time.syncrule.randomPulses.parseChannel('aep_t1.5');
            testCase.verifyEqual(t, 'aep_t1.5');
            testCase.verifyTrue(isnan(n));
            [t, n] = ndi.time.syncrule.randomPulses.parseChannel('dep');
            testCase.verifyEqual(t, 'dep');
            testCase.verifyTrue(isnan(n));
        end

        function testParseRejectsBadChannels(testCase)
            bad = {'1', '_t1.5', 'aep2_t', 'aep2_tx', 'aep_t', 'dep1 ', 'ai-2'};
            for i = 1:numel(bad)
                testCase.verifyError(@() ndi.time.syncrule.randomPulses.parseChannel(bad{i}), ...
                    'NDI:syncrule:randomPulses:invalidChannel', ...
                    ['Expected an error for channel string ''' bad{i} '''.']);
            end
        end

        function testConstructorRejectsBadChannel(testCase)
            params = ndi.unittest.time.syncrule.test_randomPulses.makeParams('dep1', 'aep2_tx');
            testCase.verifyError(@() ndi.time.syncrule.randomPulses(params), ?MException);
        end

        function testVhlabConfigFileLoads(testCase)
            configFile = fullfile(ndi.common.PathConstants.CommonFolder, ...
                'sync_rules', 'vhlab', 'vhneuropixelsGLX_nidq2vhspike2_sync.json');
            rule = ndi.setup.sync.syncRuleFromConfigFile(configFile);
            testCase.verifyClass(rule, 'ndi.time.syncrule.randomPulses');
            testCase.verifyEqual(rule.parameters.daqsystem1_name, 'vhneuropixelsGLX_nidq');
            testCase.verifyEqual(rule.parameters.daqsystem2_name, 'vhspike2_sync');
            testCase.verifyEqual(rule.parameters.daqsystem_ch1, 'dep1');
            testCase.verifyEqual(rule.parameters.daqsystem_ch2, 'aep_t1.5');
            testCase.verifyFalse(logical(rule.parameters.errorOnFailure));
        end

        function testAnalogPulsesWithLateStart(testCase)
            % DAQ 2 reads the pulses from an analog channel ('aep2_t2') and
            % only sees the middle of DAQ 1's pulse train, as when the pulse
            % generator is switched on after recording starts.
            import ndi.unittest.time.syncrule.MockSession
            import ndi.unittest.time.syncrule.MockMFDAQ

            T1 = ndi.unittest.time.syncrule.test_randomPulses.randomPulseTimes(300, 1);
            scale = 1.00002;   % clock 2 runs slightly fast
            shift = 12.345;    % clock 2 started 12.345 s later
            T2 = scale * T1(60:240) - shift;

            session = MockSession();
            daq1 = MockMFDAQ('daq1', session);
            daq1 = daq1.addEpoch('e1', {'e1_daq1.dat'});
            daq2 = MockMFDAQ('daq2', session);
            daq2 = daq2.addEpoch('e1', {'e1_daq2.dat'});
            daq1 = daq1.addEvents('e1', 'dep', 1, T1);
            daq2 = daq2.addEvents('e1', 'aep_t2', 2, T2);
            session.addDAQ(daq1);
            session.addDAQ(daq2);

            rule = ndi.time.syncrule.randomPulses(ndi.unittest.time.syncrule.test_randomPulses.makeParams('dep1', 'aep2_t2'));
            node1 = ndi.unittest.time.syncrule.test_randomPulses.makeNode('daq1', 'e1');
            node2 = ndi.unittest.time.syncrule.test_randomPulses.makeNode('daq2', 'e1');

            % forward: daq1 -> daq2
            [cost, mapping] = rule.apply(node1, node2, daq1);
            testCase.verifyEqual(cost, 1);
            testCase.verifyEqual(mapping.map(T1(100)), T2(100-59), 'AbsTol', 1e-4);
            testCase.verifyEqual(mapping.map(T1(1)), scale*T1(1) - shift, 'AbsTol', 1e-4);

            % reverse: daq2 -> daq1
            [cost, mapping] = rule.apply(node2, node1, daq2);
            testCase.verifyEqual(cost, 1);
            testCase.verifyEqual(mapping.map(T2(50)), T1(50+59), 'AbsTol', 1e-4);
        end

        function testFirstLogicalChannelFromProbeMap(testCase)
            % 'aep_t2' (no channel number) reads the first channel that the
            % epoch's probe map assigns to DAQ 2; an entry for another DAQ
            % system that comes first is ignored.
            import ndi.unittest.time.syncrule.MockSession
            import ndi.unittest.time.syncrule.MockMFDAQ

            T1 = ndi.unittest.time.syncrule.test_randomPulses.randomPulseTimes(250, 1);
            T2 = T1(40:200) - 7.5;

            session = MockSession();
            daq1 = MockMFDAQ('daq1', session);
            daq1 = daq1.addEpoch('e1', {'e1_daq1.dat'});
            daq2 = MockMFDAQ('daq2', session);
            daq2 = daq2.addEpoch('e1', {'e1_daq2.dat'});
            daq1 = daq1.addEvents('e1', 'dep', 1, T1);
            daq2 = daq2.addEvents('e1', 'aep_t2', 5, T2);   % sync is on channel 5 today
            session.addDAQ(daq1);
            session.addDAQ(daq2);

            rule = ndi.time.syncrule.randomPulses( ...
                ndi.unittest.time.syncrule.test_randomPulses.makeParams('dep1', 'aep_t2'));
            node1 = ndi.unittest.time.syncrule.test_randomPulses.makeNode('daq1', 'e1');
            node2 = ndi.unittest.time.syncrule.test_randomPulses.makeNode('daq2', 'e1');
            node2.epochprobemap = [ ...
                ndi.epoch.epochprobemap_daqsystem('ctx', 1, 'stimulator', 'otherdaq:ai3', 'subject@lab.org'); ...
                ndi.epoch.epochprobemap_daqsystem('sync', 1, 'sync', 'daq2:ai5', 'subject@lab.org')];

            [cost, mapping] = rule.apply(node1, node2, daq1);
            testCase.verifyEqual(cost, 1);
            testCase.verifyEqual(mapping.map(T1(100)), T1(100) - 7.5, 'AbsTol', 1e-4);

            % On another day the cable is on channel 6: only the probe map changes.
            ndi.time.syncrule.randomPulses.clearEventCache();
            node2.epochprobemap = ndi.epoch.epochprobemap_daqsystem('sync', 1, 'sync', ...
                'daq2:ai6', 'subject@lab.org');
            [cost, ~] = rule.apply(node1, node2, daq1);
            testCase.verifyEmpty(cost, 'Channel 6 has no pulses in this mock, so no mapping.');
        end

        function testMissingProbeMapEntryGivesNoMapping(testCase)
            import ndi.unittest.time.syncrule.MockSession
            import ndi.unittest.time.syncrule.MockMFDAQ

            T1 = ndi.unittest.time.syncrule.test_randomPulses.randomPulseTimes(200, 1);
            session = MockSession();
            daq1 = MockMFDAQ('daq1', session);
            daq1 = daq1.addEpoch('e1', {'e1_daq1.dat'});
            daq2 = MockMFDAQ('daq2', session);
            daq2 = daq2.addEpoch('e1', {'e1_daq2.dat'});
            daq1 = daq1.addEvents('e1', 'dep', 1, T1);
            daq2 = daq2.addEvents('e1', 'aep_t2', 5, T1 - 3);
            session.addDAQ(daq1);
            session.addDAQ(daq2);

            node1 = ndi.unittest.time.syncrule.test_randomPulses.makeNode('daq1', 'e1');
            node2 = ndi.unittest.time.syncrule.test_randomPulses.makeNode('daq2', 'e1');
            node2.epochprobemap = ndi.epoch.epochprobemap_daqsystem('ctx', 1, 'stimulator', ...
                'otherdaq:ai5', 'subject@lab.org');

            % errorOnFailure false: no mapping, no error
            rule = ndi.time.syncrule.randomPulses( ...
                ndi.unittest.time.syncrule.test_randomPulses.makeParams('dep1', 'aep_t2'));
            [cost, mapping] = rule.apply(node1, node2, daq1);
            testCase.verifyEmpty(cost);
            testCase.verifyEmpty(mapping);

            % errorOnFailure true: a clear error
            params = ndi.unittest.time.syncrule.test_randomPulses.makeParams('dep1', 'aep_t2');
            params.errorOnFailure = true;
            rule = ndi.time.syncrule.randomPulses(params);
            testCase.verifyError(@() rule.apply(node1, node2, daq1), ...
                'NDI:syncrule:randomPulses:noLogicalChannel');
        end

        function testUnrelatedPulseTrainsGiveNoMapping(testCase)
            import ndi.unittest.time.syncrule.MockSession
            import ndi.unittest.time.syncrule.MockMFDAQ

            session = MockSession();
            daq1 = MockMFDAQ('daq1', session);
            daq1 = daq1.addEpoch('e1', {'e1_daq1.dat'});
            daq2 = MockMFDAQ('daq2', session);
            daq2 = daq2.addEpoch('e1', {'e1_daq2.dat'});
            daq1 = daq1.addEvents('e1', 'dep', 1, ndi.unittest.time.syncrule.test_randomPulses.randomPulseTimes(200, 1));
            daq2 = daq2.addEvents('e1', 'aep_t2', 2, ndi.unittest.time.syncrule.test_randomPulses.randomPulseTimes(200, 2));
            session.addDAQ(daq1);
            session.addDAQ(daq2);

            rule = ndi.time.syncrule.randomPulses(ndi.unittest.time.syncrule.test_randomPulses.makeParams('dep1', 'aep2_t2'));
            [cost, mapping] = rule.apply(ndi.unittest.time.syncrule.test_randomPulses.makeNode('daq1','e1'), ndi.unittest.time.syncrule.test_randomPulses.makeNode('daq2','e1'), daq1);
            testCase.verifyEmpty(cost);
            testCase.verifyEmpty(mapping);
        end

        function testNoPulsesGiveNoMapping(testCase)
            % An epoch where the sync channel never changes (e.g., the pulse
            % generator was off) yields no mapping rather than an error.
            import ndi.unittest.time.syncrule.MockSession
            import ndi.unittest.time.syncrule.MockMFDAQ

            session = MockSession();
            daq1 = MockMFDAQ('daq1', session);
            daq1 = daq1.addEpoch('e1', {'e1_daq1.dat'});
            daq2 = MockMFDAQ('daq2', session);
            daq2 = daq2.addEpoch('e1', {'e1_daq2.dat'});
            daq1 = daq1.addEvents('e1', 'dep', 1, ndi.unittest.time.syncrule.test_randomPulses.randomPulseTimes(200, 1));
            session.addDAQ(daq1);
            session.addDAQ(daq2);

            rule = ndi.time.syncrule.randomPulses(ndi.unittest.time.syncrule.test_randomPulses.makeParams('dep1', 'aep2_t2'));
            [cost, mapping] = rule.apply(ndi.unittest.time.syncrule.test_randomPulses.makeNode('daq1','e1'), ndi.unittest.time.syncrule.test_randomPulses.makeNode('daq2','e1'), daq1);
            testCase.verifyEmpty(cost);
            testCase.verifyEmpty(mapping);
        end

        function testPulseTimesAreCached(testCase)
            % A second apply on the same epochs reuses the cached pulse
            % times; clearEventCache forces them to be read again.
            import ndi.unittest.time.syncrule.MockSession
            import ndi.unittest.time.syncrule.MockMFDAQ

            T1 = ndi.unittest.time.syncrule.test_randomPulses.randomPulseTimes(200, 1);
            session = MockSession();
            daq1 = MockMFDAQ('daq1', session);
            daq1 = daq1.addEpoch('e1', {'e1_daq1.dat'});
            daq2 = MockMFDAQ('daq2', session);
            daq2 = daq2.addEpoch('e1', {'e1_daq2.dat'});
            daq1 = daq1.addEvents('e1', 'dep', 1, T1);
            daq2 = daq2.addEvents('e1', 'aep_t2', 2, T1 - 5);
            session.addDAQ(daq1);
            session.addDAQ(daq2);

            rule = ndi.time.syncrule.randomPulses(ndi.unittest.time.syncrule.test_randomPulses.makeParams('dep1', 'aep2_t2'));
            node1 = ndi.unittest.time.syncrule.test_randomPulses.makeNode('daq1', 'e1');
            node2 = ndi.unittest.time.syncrule.test_randomPulses.makeNode('daq2', 'e1');
            [~, mapping] = rule.apply(node1, node2, daq1);
            testCase.verifyEqual(mapping.map(T1(10)), T1(10) - 5, 'AbsTol', 1e-4);

            % Same DAQ name and epoch, but different events: the cache wins.
            daq1b = MockMFDAQ('daq1', session);
            daq1b = daq1b.addEpoch('e1', {'e1_daq1.dat'});
            daq1b = daq1b.addEvents('e1', 'dep', 1, ndi.unittest.time.syncrule.test_randomPulses.randomPulseTimes(200, 3));
            [cost, mapping] = rule.apply(node1, node2, daq1b);
            testCase.verifyEqual(cost, 1);
            testCase.verifyEqual(mapping.map(T1(10)), T1(10) - 5, 'AbsTol', 1e-4);

            % After clearing, the new (unrelated) events are read.
            ndi.time.syncrule.randomPulses.clearEventCache();
            [cost, ~] = rule.apply(node1, node2, daq1b);
            testCase.verifyEmpty(cost);
        end

    end
end
