classdef SearchOnlySession < handle
%SEARCHONLYSESSION A container that answers database_search over a fixed list of documents.
%
%   S = ndi.unittest.vintage.SearchOnlySession(DOCS) holds DOCS (a cell of
%   document-property structs). S.database_search(Q) returns, as
%   ndi.documents, the ones the ndi.query Q matches, evaluated in memory by
%   the did2 backend's own translation of Q
%   (ndi.database.implementations.database.did2sqlite.toDid2Query, then
%   did2.query/matches), in DOCS order. It is a class, not a struct of
%   function handles, so readers that test ismethod(container,
%   'database_search') (ndi.v2.timeOf) search it.
%
%   For TestEpochSearchesReadSharedTimes.

    properties
        docs = {}
    end

    methods
        function obj = SearchOnlySession(docs)
            obj.docs = reshape(docs, 1, []);
        end

        function hits = database_search(obj, q)
            q2 = ndi.database.implementations.database.did2sqlite.toDid2Query(q);
            hits = {};
            for k = 1:numel(obj.docs)
                if q2.matches(obj.docs{k})
                    hits{end+1} = ndi.document(obj.docs{k}); %#ok<AGROW>
                end
            end
        end

        function i = id(~)
            i = 'sess';
        end
    end
end
