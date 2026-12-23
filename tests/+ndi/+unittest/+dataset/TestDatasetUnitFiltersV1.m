classdef TestDatasetUnitFiltersV1 < matlab.unittest.TestCase
%TESTDATASETUNITFILTERSV1 A v1 dataset's search keeps its v1 meaning under the new filters.
%
%   [NDI reads by dataset, with units as filters] (Jess Haley, 2026-12-22)
%   adds study, session and epoch filters to ndi.dataset/database_search.
%   A v1 database keeps no membership cache: there 'Session' is
%   base.session_id, as a v1 session searches, and 'Study' and 'Epoch'
%   refuse (NDI:dataset:noUnitIndex) rather than answer "none". With no
%   filter the search is unchanged.
%
%   UNVERIFIED: written without MATLAB; CI is the first place these run.

    properties
        Dir
        Dataset
    end

    methods (TestMethodSetup)
        function newDataset(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
            testCase.Dataset = ndi.dataset.dir('ds_unit_filters_v1', testCase.Dir);
            testCase.assumeFalse(isV2(testCase.Dataset), ...
                'a new dataset folder opened with a v2 database here');
        end
    end

    methods (Test)
        function testStudyAndEpochNeedAUnitIndex(testCase)
            q = ndi.query('', 'isa', 'base', '');
            testCase.verifyError(@() testCase.Dataset.database_search(q, 'Study', 'x'), ...
                'NDI:dataset:noUnitIndex');
            testCase.verifyError(@() testCase.Dataset.database_search(q, 'Epoch', 'x'), ...
                'NDI:dataset:noUnitIndex');
        end

        function testASessionFilterIsTheSessionId(testCase)
            q = ndi.query('', 'isa', 'base', '');
            id = testCase.Dataset.id();
            viaFilter = idsOf(testCase.Dataset.database_search(q, 'Session', id));
            viaField = idsOf(testCase.Dataset.database_search( ...
                q & ndi.query('base.session_id', 'exact_string', id, '')));
            testCase.verifyEqual(sort(viaFilter), sort(viaField));
            testCase.verifyEmpty(testCase.Dataset.database_search(q, 'Session', ...
                'aaaaaaaaaaaaaaaa_0000000000000000'));
        end
    end

end

function tf = isV2(ds)
% ndi.dataset/v2WriterDb refuses a dataset with no v2 database
tf = true;
try
    ds.v2WriterDb();
catch
    tf = false;
end
end

function ids = idsOf(docs)
ids = cellfun(@(d) char(d.id()), docs, 'UniformOutput', false);
ids = reshape(ids, 1, []);
end
