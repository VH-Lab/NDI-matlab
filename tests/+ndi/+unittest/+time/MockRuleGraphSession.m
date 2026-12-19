classdef MockRuleGraphSession < handle
    %MOCKRULEGRAPHSESSION A session stand-in for ndi.time.syncgraph/buildgraphinfo.
    %
    %   Holds the DAQ systems daqsystem_load returns, an empty `cache` (so
    %   the syncgraph's cache calls are no-ops) and finds no saved
    %   syncrule_mapping documents (database_search returns {}). Used by
    %   ndi.unittest.time.TestSyncgraphRecordsMatchingRule.
    %
    %   With SEARCH set (a function handle Q -> cell of ndi.document, e.g.
    %   an ndi.unittest.vintage.evaluatingSession's database_search),
    %   database_search answers through it instead: the measured clock
    %   alignments a test gives (ndi.unittest.time.TestSyncgraphReadsMeasuredAlignment).
    properties
        cache = []
        DAQs = {}
        Search = []
    end
    methods
        function d = daqsystem_load(obj, varargin) %#ok<INUSD>
            d = obj.DAQs;
        end
        function docs = database_search(obj, varargin)
            docs = {};
            if ~isempty(obj.Search) && ~isempty(varargin)
                docs = obj.Search(varargin{1});
            end
        end
    end
end
