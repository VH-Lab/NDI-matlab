classdef CachingSearchSession < handle
%CACHINGSEARCHSESSION An evaluating session that holds the v1-read cache and counts its searches.
%
%   S = ndi.unittest.vintage.CachingSearchSession(BODIES). S.database_search(Q)
%   answers as ndi.unittest.vintage.evaluatingSession(BODIES) does and adds
%   one to S.Searches. Like an ndi.session, S is a handle with the hidden
%   property vintageReadCache, so ndi.vintage.readCache keeps its entries on
%   it. S.add(BODY) and S.remove(ID) change BODIES and start a new write
%   generation before and after, as ndi.database/add and ndi.database/remove
%   do (ndi.vintage.readCacheGeneration).
%
%   See also ndi.vintage.readCache, ndi.unittest.vintage.TestReadCache.

    properties
        Bodies = {}
        Searches = 0
        SessionId = 'sess_1'
    end
    properties (Hidden, Transient)
        vintageReadCache = []
    end

    methods
        function obj = CachingSearchSession(bodies)
            obj.Bodies = bodies;
        end

        function d = database_search(obj, q)
            obj.Searches = obj.Searches + 1;
            E = ndi.unittest.vintage.evaluatingSession(obj.Bodies);
            d = E.database_search(q);
        end

        function i = id(obj)
            i = obj.SessionId;
        end

        function add(obj, body)
            ndi.vintage.readCacheGeneration('bump');
            obj.Bodies{end+1} = body;
            ndi.vintage.readCacheGeneration('bump');
        end

        function remove(obj, id)
            ndi.vintage.readCacheGeneration('bump');
            keep = ~cellfun(@(b) strcmp(char(ndi.document.idOf(b)), id), obj.Bodies);
            obj.Bodies = obj.Bodies(keep);
            ndi.vintage.readCacheGeneration('bump');
        end
    end
end
