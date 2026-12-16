classdef GetFileCollectionUploadURLParseTest < matlab.unittest.TestCase
% GETFILECOLLECTIONUPLOADURLPARSETEST - how a 200/201 body is interpreted.
%
% A live server always returns a url and a jobId, so it cannot show what
% happens when it does not (issue #1425): a missing jobId used to come back
% as "" with no word, and a missing url threw on string(data.url). These
% tests call the static parseSuccessBody/describeBody directly, with no
% network. The live happy path is in tests/+ndi/+unittest/+cloud/FilesTest.m.
%
% Authored without a local MATLAB runtime; needs MATLAB to validate/run.

    properties (Constant)
        WarnId = 'NDI:CloudApi:GetFileCollectionUploadURL:MissingJobId'
    end

    methods (Test)

        function testUrlAndJobIdReturnedWithoutWarning(testCase)
            data = struct('url', 'https://example.test/put', 'jobId', 'job-1');
            [b, answer] = testCase.verifyWarningFree(@() parse(200, data));
            testCase.verifyTrue(b);
            testCase.verifyEqual(answer.url, "https://example.test/put");
            testCase.verifyEqual(answer.jobId, "job-1");
        end

        function testMissingJobIdWarnsAndReturnsEmptyJobId(testCase)
            data = struct('url', 'https://example.test/put');
            [b, answer] = testCase.verifyWarning(@() parse(201, data), testCase.WarnId);
            testCase.verifyTrue(b, 'a url alone is still a usable upload target');
            testCase.verifyEqual(answer.jobId, "");
            testCase.verifyEqual(answer.url, "https://example.test/put");
        end

        function testEmptyJobIdWarns(testCase)
            data = struct('url', 'https://example.test/put', 'jobId', '');
            [~, answer] = testCase.verifyWarning(@() parse(200, data), testCase.WarnId);
            testCase.verifyEqual(answer.jobId, "");
        end

        function testMissingUrlFailsWithMessage(testCase)
            data = struct('jobId', 'job-1');
            [b, answer] = parse(200, data);
            testCase.verifyFalse(b);
            testCase.verifyTrue(contains(answer.message, "no upload 'url'"));
            testCase.verifyTrue(contains(answer.message, "status 200"));
            testCase.verifyTrue(contains(answer.message, "fields=jobId"));
        end

        function testNonStructBodyFailsWithMessage(testCase)
            [b, answer] = parse(200, 'unexpected text');
            testCase.verifyFalse(b);
            testCase.verifyTrue(contains(answer.message, "class=char"));
            testCase.verifyTrue(contains(answer.message, "<not a struct>"));
        end

        function testDescribeBodyTruncatesLongBodies(testCase)
            d = describe(struct('url', repmat('a', 1, 2000)));
            testCase.verifyTrue(endsWith(string(d), "..."));
            testCase.verifyLessThan(strlength(string(d)), 600);
        end

        function testDescribeBodyHandlesUnencodableBody(testCase)
            d = describe(@sin);
            testCase.verifyTrue(contains(d, "<not JSON-encodable>"));
        end

    end
end

function [b, answer] = parse(statusCode, data)
    import ndi.cloud.api.implementation.files.GetFileCollectionUploadURL
    [b, answer] = GetFileCollectionUploadURL.parseSuccessBody(statusCode, data);
end

function d = describe(data)
    import ndi.cloud.api.implementation.files.GetFileCollectionUploadURL
    d = GetFileCollectionUploadURL.describeBody(data);
end
