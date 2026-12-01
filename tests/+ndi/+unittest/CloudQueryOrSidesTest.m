classdef CloudQueryOrSidesTest < matlab.unittest.TestCase
% CLOUDQUERYORSIDESTEST - the /ndiquery request body gives every 'or' array sides
%
% NDI Cloud's ndiquery requires each side of an 'or' to be a JSON array
% (ndi-cloud-node api/src/dal/ndi_query_translator.ts, case 'or':
% assertArray(param1, ...)), and answers HTTP 400 "or requires param1 to be
% an array" otherwise. did.query/or stores a single-term side as a 1x1
% struct, which jsonencode writes as an object (VH-Lab/NDI-matlab#1346).
%
% These tests check the JSON that ndi.cloud.api.implementation.documents.
% NdiQuery posts, through NdiQuery.requestBody, which EXECUTE uses to build
% the body. No network: nothing here authenticates or sends a request.

    properties (Constant)
        Scope = "public"
    end

    methods (Test)

        function testSingleTermOrGetsArraySides(testCase)
            q = did.query('', 'isa', 'session') | did.query('', 'isa', 'subject');
            json = testCase.encode(q);

            expected = ['{"scope":"public","searchstructure":[' ...
                '{"field":"","operation":"or",' ...
                '"param1":[{"field":"","operation":"isa","param1":"session","param2":""}],' ...
                '"param2":[{"field":"","operation":"isa","param1":"subject","param2":""}]}]}'];
            testCase.verifyEqual(json, expected);

            % The pre-#1346 encoding wrote these sides as objects.
            testCase.verifyNotEqual(testCase.oldEncode(q), expected);
        end

        function testNestedOrGetsArraySidesAtEachLevel(testCase)
            a = did.query('', 'isa', 'session');
            b = did.query('', 'isa', 'subject');
            c = did.query('', 'isa', 'probe');

            % (a | b) | c: the outer param1 is one term, itself an 'or'.
            json = testCase.encode((a | b) | c);
            expected = ['{"scope":"public","searchstructure":[' ...
                '{"field":"","operation":"or",' ...
                '"param1":[{"field":"","operation":"or",' ...
                    '"param1":[{"field":"","operation":"isa","param1":"session","param2":""}],' ...
                    '"param2":[{"field":"","operation":"isa","param1":"subject","param2":""}]}],' ...
                '"param2":[{"field":"","operation":"isa","param1":"probe","param2":""}]}]}'];
            testCase.verifyEqual(json, expected);

            % a | (b | c): the nested 'or' on the other side.
            json = testCase.encode(a | (b | c));
            expected = ['{"scope":"public","searchstructure":[' ...
                '{"field":"","operation":"or",' ...
                '"param1":[{"field":"","operation":"isa","param1":"session","param2":""}],' ...
                '"param2":[{"field":"","operation":"or",' ...
                    '"param1":[{"field":"","operation":"isa","param1":"subject","param2":""}],' ...
                    '"param2":[{"field":"","operation":"isa","param1":"probe","param2":""}]}]}]}'];
            testCase.verifyEqual(json, expected);

            % Three levels, inside an AND with a plain term.
            q = did.query('base.name', 'exact_string', 'x') & ((a | b) | (c | a));
            body = ndi.cloud.api.implementation.documents.NdiQuery.requestBody( ...
                testCase.Scope, q.searchstructure);
            testCase.verifyEqual(numel(body.searchstructure), 2);
            testCase.verifyOrSidesAreTermArrays(body.searchstructure);
        end

        function testMultiTermSidesAreUnchanged(testCase)
            a = did.query('', 'isa', 'session');
            b = did.query('base.name', 'exact_string', 'x');
            c = did.query('', 'isa', 'probe');
            d = did.query('base.name', 'contains_string', 'y');
            q = (a & b) | (c & d);

            json = testCase.encode(q);
            expected = ['{"scope":"public","searchstructure":[' ...
                '{"field":"","operation":"or",' ...
                '"param1":[{"field":"","operation":"isa","param1":"session","param2":""},' ...
                          '{"field":"base.name","operation":"exact_string","param1":"x","param2":""}],' ...
                '"param2":[{"field":"","operation":"isa","param1":"probe","param2":""},' ...
                          '{"field":"base.name","operation":"contains_string","param1":"y","param2":""}]}]}'];
            testCase.verifyEqual(json, expected);
            % Byte for byte what the pre-#1346 encoding sent.
            testCase.verifyEqual(json, testCase.oldEncode(q));
        end

        function testQueriesWithoutOrAreUnchanged(testCase)
            % One term, an AND of terms, and a term whose params are cells:
            % only 'or' sides are reshaped.
            qs = { did.query('', 'isa', 'session'), ...
                   did.query('', 'isa', 'session') & did.query('base.name', 'exact_string', 'x'), ...
                   did.query(struct('field', 'depends_on', ...
                        'operation', 'hasanysubfield_exact_string', ...
                        'param1', {{'name', 'value'}}, 'param2', {{'element_id', 'abc'}})) };
            for i = 1:numel(qs)
                testCase.verifyEqual(testCase.encode(qs{i}), testCase.oldEncode(qs{i}), ...
                    sprintf('query %d', i));
            end
            testCase.verifyEqual(testCase.encode(qs{1}), ...
                '{"scope":"public","searchstructure":[{"field":"","operation":"isa","param1":"session","param2":""}]}');
        end

        function testNdiQuerySubjectSearchOrSidesAreArrays(testCase)
            % ndi.query rewrites isa subject into subjectSearch, which holds
            % 'or' terms of its own; every one gets array sides.
            q = ndi.query('', 'isa', 'session') | ndi.query('', 'isa', 'subject');
            body = ndi.cloud.api.implementation.documents.NdiQuery.requestBody( ...
                testCase.Scope, q.searchstructure);
            testCase.verifyOrSidesAreTermArrays(body.searchstructure);
            json = jsonencode(body);
            testCase.verifyEmpty(regexp(json, '"param[12]":\{', 'once'), ...
                'an or side was encoded as an object');
        end

        function testSearchstructureUnchangedInQuery(testCase)
            % The query object is not modified; local searches see the
            % same searchstructure as before.
            q = did.query('', 'isa', 'session') | did.query('', 'isa', 'subject');
            before = q.searchstructure;
            ndi.cloud.api.implementation.documents.NdiQuery.requestBody( ...
                testCase.Scope, q.searchstructure);
            testCase.verifyEqual(q.searchstructure, before);
            testCase.verifyTrue(isstruct(q.searchstructure.param1));
        end
    end

    methods (Access = private)
        function json = encode(testCase, q)
            body = ndi.cloud.api.implementation.documents.NdiQuery.requestBody( ...
                testCase.Scope, q.searchstructure);
            json = jsonencode(body);
        end

        function json = oldEncode(testCase, q)
            % The body NdiQuery.execute built before #1346: the top level
            % as a cell of terms, nothing below it.
            body = struct('scope', testCase.Scope);
            body.searchstructure = num2cell(q.searchstructure);
            json = jsonencode(body);
        end

        function verifyOrSidesAreTermArrays(testCase, terms)
            testCase.verifyTrue(iscell(terms), 'a term list is not a cell');
            for i = 1:numel(terms)
                t = terms{i};
                testCase.verifyTrue(isstruct(t) && isscalar(t), 'a term is not a scalar struct');
                if isstruct(t) && strcmp(char(t.operation), 'or')
                    testCase.verifyTrue(iscell(t.param1), 'or param1 is not an array');
                    testCase.verifyTrue(iscell(t.param2), 'or param2 is not an array');
                    if iscell(t.param1)
                        testCase.verifyOrSidesAreTermArrays(t.param1);
                    end
                    if iscell(t.param2)
                        testCase.verifyOrSidesAreTermArrays(t.param2);
                    end
                end
            end
        end
    end
end
