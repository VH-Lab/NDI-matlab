classdef JsonReadStub < handle
%JSONREADSTUB A session stand-in over one did2 database that counts whole-document searches.
%
%   S = ndi.unittest.v2.JsonReadStub(DB) answers the two session methods
%   ndi.vintage.docsById uses: DATABASE_READ_JSON_IDS (DB.jsonById, read by
%   key) and DATABASE_SEARCH (DB.search, every document decoded whole),
%   counting the searches in S.Searches. A test reads S.Searches to see
%   whether documents were read by key or fell through to a search
%   (TestFlatLayoutReadBoth/testDocsByIdReadsFlatEntitiesByKey).

    properties
        Db
        Searches = 0
    end

    methods
        function obj = JsonReadStub(db)
            obj.Db = db;
        end

        function rows = database_read_json_ids(obj, ids, paths)
            rows = obj.Db.jsonById(ids, paths);
        end

        function docs = database_search(obj, q)
            obj.Searches = obj.Searches + 1;
            found = obj.Db.search(ndi.database.implementations.database.did2sqlite.toDid2Query(q));
            docs = cellfun(@(d) ndi.document(d.toStruct()), found, 'UniformOutput', false);
        end
    end
end
