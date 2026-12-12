classdef MockRuleGraphSession < handle
    %MOCKRULEGRAPHSESSION A session stand-in for ndi.time.syncgraph/buildgraphinfo.
    %
    %   Holds the DAQ systems daqsystem_load returns, an empty `cache` (so
    %   the syncgraph's cache calls are no-ops) and finds no saved
    %   syncrule_mapping documents (database_search returns {}). Used by
    %   ndi.unittest.time.TestSyncgraphRecordsMatchingRule.
    properties
        cache = []
        DAQs = {}
    end
    methods
        function d = daqsystem_load(obj, varargin) %#ok<INUSD>
            d = obj.DAQs;
        end
        function docs = database_search(obj, varargin) %#ok<INUSD>
            docs = {};
        end
    end
end
