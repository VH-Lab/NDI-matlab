classdef TestLayoutCounts < matlab.unittest.TestCase
%TESTLAYOUTCOUNTS Search results counted by layout, and the per-search count line.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley: 2026-11-30 [flat document layout is the target] ("one
%   translation layer for both layouts with counts by layout"); 2026-12-01
%   [no nested v2; layout switch is temporary]; 2026-12-02 [a query may join
%   v1 and v2 documents], [search counts by layout built in NDI search]
%   ("N v2 matched, M carried v1 not searched"). Waltham-Data-Science/did-schema#414.
%
%   Document structs only: ndi.v2.layoutCounts reads each document's own
%   shape and stamp, and asks no schema.

    methods (Test)
        function testEachLayoutIsCountedAndTheDenominatorComesFirst(testCase)
            docs = {v1Doc('a'), v1Doc('b'), unstampedV1Doc('c'), v2NestedDoc('d'), ...
                v2FlatDoc('e'), v2FlatDoc('f'), v2FlatDoc('g')};
            C = ndi.v2.layoutCounts(docs);
            testCase.verifyEqual(C.total, 7);
            testCase.verifyEqual(C.v1_nested, 3, 'stamped did_v1, or not stamped (a v1 template)');
            testCase.verifyEqual(C.v2_nested, 1);
            testCase.verifyEqual(C.v2_flat, 3);
            testCase.verifyEqual(C.other, 0);
            testCase.verifyEqual(C.v1_nested + C.v2_nested + C.v2_flat + C.other, C.total);
            testCase.verifyEqual(C.report, ...
                '7 matched: 3 did_v2 flat, 1 did_v2 nested, 3 did_v1 nested');
            names = fieldnames(C);
            testCase.verifyEqual(names{1}, 'total', 'the denominator first');
        end

        function testNoResultIsZeroSaidNotOmitted(testCase)
            C = ndi.v2.layoutCounts({});
            testCase.verifyEqual(C.total, 0);
            testCase.verifyEqual(C.report, '0 matched: 0 did_v2 flat, 0 did_v2 nested, 0 did_v1 nested');
            C = ndi.v2.layoutCounts([]);
            testCase.verifyEqual(C.total, 0);
        end

        function testWhatIsNeitherLayoutIsOther(testCase)
            odd = v2FlatDoc('x');
            odd.document_class.schema_version = 'V_eta';   % not a stamp any more
            noShape = rmfield(v2FlatDoc('y'), 'id');        % a v2 stamp, neither shape
            flatV1 = rmfield(v1Doc('z'), 'base');           % did_v1 with no base block
            C = ndi.v2.layoutCounts({odd, noShape, flatV1, 'not a document'});
            testCase.verifyEqual(C.total, 4);
            testCase.verifyEqual(C.other, 4);
            testCase.verifySubstring(C.report, ', 4 other');
        end

        function testNdiDocumentsAreCountedByTheirProperties(testCase)
            docs = {ndi.document(v1Doc('a')), ndi.document(v2FlatDoc('b'))};
            C = ndi.v2.layoutCounts(docs);
            testCase.verifyEqual([C.total, C.v1_nested, C.v2_flat], [2 1 1]);
        end

        function testTheMatchedCountLine(testCase)
            census = struct('not_searched_total', 1605);
            testCase.verifyEqual(ndi.v2.matchedCounts(3, census), ...
                '3 v2 matched, 1,605 carried v1 not searched');
            testCase.verifyEqual(ndi.v2.matchedCounts(0, struct('not_searched_total', 0)), ...
                '0 v2 matched, 0 carried v1 not searched');
            testCase.verifyEqual(ndi.v2.matchedCounts(2172, struct('not_searched_total', 1)), ...
                '2,172 v2 matched, 1 carried v1 not searched');
        end
    end
end

function s = v1Doc(id)
s = struct('document_class', struct('class_name', 'sorting_parameters', ...
    'schema_version', 'did_v1', 'superclasses', struct('definition', {})), ...
    'depends_on', struct('name', {}, 'value', {}), ...
    'base', struct('id', id, 'session_id', 'sess', 'name', 'n', 'datestamp', ''));
end

function s = unstampedV1Doc(id)
s = v1Doc(id);
s.document_class = rmfield(s.document_class, 'schema_version');
end

function s = v2NestedDoc(id)
s = struct('document_class', struct('class_name', 'entity', 'schema_version', 'did_v2', ...
    'superclasses', struct('definition', {})), ...
    'depends_on', struct('name', {}, 'document_id', {}), ...
    'base', struct('id', id, 'datestamp', ''), ...
    'entity', struct('local_identifier', 'mouse@lab'));
end

function s = v2FlatDoc(id)
s = struct('document_class', struct('class_name', 'entity', 'schema_version', 'did_v2', ...
    'superclasses', struct('definition', {})), ...
    'depends_on', struct('name', {}, 'document_id', {}), ...
    'id', id, 'document_creation_timestamp', '', 'local_identifier', 'mouse@lab');
end
