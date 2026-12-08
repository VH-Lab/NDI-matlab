classdef TestEpochGraphCache < matlab.unittest.TestCase
    %TESTEPOCHGRAPHCACHE Test the compressed form of an epoch graph kept in the cache
    %
    %   ndi.epoch.epochset/epochgraph stores the cost and mapping of an epoch
    %   graph in the cache with ndi.epoch.epochset.ginfo2cache and reads them
    %   back with ndi.epoch.epochset.cache2ginfo. Reading back used to fail
    %   with 'Unrecognized field name "nodes"', so that any second request for
    %   an epoch graph (for example, when ndi.session/ingest rebuilds the
    %   synchronization graph) was an error unless the cache was cleared.

    methods (Test)
        function testRoundTrip(testCase)
            % cost and mapping survive compression and expansion
            trivial = ndi.time.timemapping([1 0]);
            other = ndi.time.timemapping([2 3]);
            ginfo.cost = [1 Inf 100; Inf 1 Inf; 100 Inf 1];
            ginfo.mapping = {trivial, [], other; [], trivial, []; other, [], trivial};

            small = ndi.epoch.epochset.ginfo2cache(ginfo);
            big = ndi.epoch.epochset.cache2ginfo(small);

            testCase.verifyEqual(big.cost, ginfo.cost);
            testCase.verifySize(big.mapping, size(ginfo.mapping));
            for i = 1:numel(ginfo.mapping)
                testCase.verifyEqual(isempty(big.mapping{i}), isempty(ginfo.mapping{i}));
                if ~isempty(ginfo.mapping{i})
                    testCase.verifyEqual(big.mapping{i}.map(5), ginfo.mapping{i}.map(5));
                end
            end
        end

        function testNodesKeptIfPresent(testCase)
            % an entry that has a 'nodes' field keeps it
            ginfo.cost = 1;
            ginfo.mapping = {ndi.time.timemapping([1 0])};
            small = ndi.epoch.epochset.ginfo2cache(ginfo);
            small.nodes = struct('epoch_id', 't00001');
            big = ndi.epoch.epochset.cache2ginfo(small);
            testCase.verifyEqual(big.nodes, small.nodes);
        end

        function testUncompressedPassesThrough(testCase)
            % an entry that was stored without compression is returned as is
            ginfo.cost = [1 Inf; Inf 1];
            ginfo.mapping = cell(2);
            testCase.verifyEqual(ndi.epoch.epochset.cache2ginfo(ginfo), ginfo);
        end
    end
end
