classdef TestSyncgraphRecordsMatchingRule < matlab.unittest.TestCase
    %TESTSYNCGRAPHRECORDSMATCHINGRULE syncRuleG names the rule that made each mapping.
    %
    %   VH-Lab/NDI-matlab#1398. ndi.time.syncgraph/addepoch keeps the
    %   cheapest rule's index in `match` while it loops over the rules, but
    %   stored the loop variable K after the loop: every mapping then named
    %   the graph's LAST rule. In corpus B every syncrule_mapping is a
    %   filematch identity mapping between vhspike2 and vhvis_spike2, yet
    %   each named the graph's filefind rule (listed after filematch).
    %
    %   THE FIXTURE reproduces that order with two DAQ systems that share a
    %   file (ndi.unittest.time.MockNodeDAQ, in a
    %   ndi.unittest.time.MockRuleGraphSession): rule 1 is a filematch that
    %   matches (1 common file needed), rule 2 a filematch that does not (5
    %   needed). The mapping between the two nodes must name rule 1. Before
    %   the fix it named rule 2. With the rules in the other order it must
    %   name rule 2 (the matching one is then last), and a pair no rule
    %   maps names no rule (0).

    methods (Test)
        function testTheMatchingRuleIsRecordedNotTheLast(testCase)
            G = testCase.build({1, 5});
            testCase.verifyEqual(numel(G.syncRuleIDs), 2, 'expected two rules');
            testCase.verifyTrue(isfinite(G.G(1, 2)), 'the shared file made no mapping');
            testCase.verifyEqual(G.syncRuleG(1, 2), 1, ...
                'syncRuleG names a rule other than the one that made the mapping (#1398)');
            testCase.verifyEqual(G.syncRuleG(2, 1), 1, ...
                'the reverse mapping names a rule other than the one that made it (#1398)');
        end

        function testTheMatchingRuleIsRecordedWhenItIsLast(testCase)
            G = testCase.build({5, 1});
            testCase.verifyEqual(G.syncRuleG(1, 2), 2);
            testCase.verifyEqual(G.syncRuleG(2, 1), 2);
        end

        function testNoRuleMatchesNoRuleIsRecorded(testCase)
            G = testCase.build({5, 6});
            testCase.verifyTrue(isinf(G.G(1, 2)), 'a mapping was made with no matching rule');
            testCase.verifyEqual(G.syncRuleG(1, 2), 0);
            testCase.verifyEqual(G.syncRuleG(2, 1), 0);
        end
    end

    methods (Access = private)
        function G = build(testCase, thresholds) %#ok<INUSL>
            % the graph of two DAQ systems sharing one file, with one
            % filematch rule per threshold, in that order
            S = ndi.unittest.time.MockRuleGraphSession();
            S.DAQs = {ndi.unittest.time.MockNodeDAQ('daqA', {'/data/shared.smr', '/data/a.txt'}), ...
                ndi.unittest.time.MockNodeDAQ('daqB', {'/data/shared.smr', '/data/b.txt'})};
            sg = ndi.time.syncgraph(S);
            for k = 1:numel(thresholds)
                sg = sg.addrule(ndi.time.syncrule.filematch( ...
                    struct('number_fullpath_matches', thresholds{k})));
            end
            G = sg.buildgraphinfo();
        end
    end
end
