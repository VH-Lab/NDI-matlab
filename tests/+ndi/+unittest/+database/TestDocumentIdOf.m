classdef TestDocumentIdOf < matlab.unittest.TestCase
%TESTDOCUMENTIDOF ndi.document.idOf reads a document's id in either layout.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley: 2026-11-30 [flat document layout is the target] (the id at a
%   top-level `id`, no `base` block); 2026-12-01 [no nested v2; layout
%   switch is temporary] ("documents will either be v1 nested or v2 flat");
%   2026-12-02 [base.id read through the switch window].
%   Waltham-Data-Science/did-schema#414, step 1 (siblings first).
%
%   The tests use document structs only, so they need neither DID-matlab's
%   did2 package nor a schema; the did2.document case is filtered when did2
%   is not on the path.

    methods (Test)
        function testANestedDocumentIsReadAtBaseId(testCase)
            s = nestedDoc('41268ab4a8e2a0f0_c0d7c7d6b1a1f2e3');
            testCase.verifyEqual(ndi.document.idOf(s), '41268ab4a8e2a0f0_c0d7c7d6b1a1f2e3');
        end

        function testAFlatDocumentIsReadAtId(testCase)
            s = flatDoc('41268ab4a8e2a0f0_aaaaaaaaaaaaaaaa');
            testCase.verifyEqual(ndi.document.idOf(s), '41268ab4a8e2a0f0_aaaaaaaaaaaaaaaa');
        end

        function testABaseBlockWinsOverATopLevelId(testCase)
            % a nested document that happens to hold a field called `id`
            % (as a did_v1 class may) is read at base.id: only a document
            % with no `base` block is flat
            s = nestedDoc('nested_id');
            s.id = 'some field';
            testCase.verifyEqual(ndi.document.idOf(s), 'nested_id');
        end

        function testNeitherIsEmpty(testCase)
            testCase.verifyEqual(ndi.document.idOf(struct('a', 1)), '');
            testCase.verifyEqual(ndi.document.idOf(struct('base', struct('name', 'x'))), '');
            testCase.verifyEqual(ndi.document.idOf([]), '');
            testCase.verifyEqual(ndi.document.idOf('not a document'), '');
            two = [nestedDoc('a'), nestedDoc('b')];
            testCase.verifyEqual(ndi.document.idOf(two), '', 'a struct array is not one document');
        end

        function testAStringIdIsReturnedAsChar(testCase)
            s = flatDoc("string_id");
            testCase.verifyClass(ndi.document.idOf(s), 'char');
            testCase.verifyEqual(ndi.document.idOf(s), 'string_id');
        end

        function testAnNdiDocumentInEitherLayout(testCase)
            n = ndi.document(nestedDoc('nested_obj'));
            f = ndi.document(flatDoc('flat_obj'));
            testCase.verifyEqual(ndi.document.idOf(n), 'nested_obj');
            testCase.verifyEqual(ndi.document.idOf(f), 'flat_obj');
            testCase.verifyEqual(ndi.document.idOf(f), f.id(), 'idOf and ndi.document/id agree');
            testCase.verifyEqual(ndi.document.idOf(n), n.id());
        end

        function testFindDocByIdFindsAFlatDocument(testCase)
            docs = {ndi.document(nestedDoc('n1')), ndi.document(flatDoc('f1')), ...
                ndi.document(nestedDoc('n2'))};
            [d, i] = ndi.document.find_doc_by_id(docs, 'f1');
            testCase.verifyEqual(i, 2);
            testCase.verifyEqual(d.id(), 'f1');
            [d, i] = ndi.document.find_doc_by_id(docs, 'n2');
            testCase.verifyEqual(i, 3);
            testCase.verifyEqual(d.id(), 'n2');
            [d, i] = ndi.document.find_doc_by_id(docs, 'none');
            testCase.verifyEmpty(d);
            testCase.verifyEmpty(i);
        end

        function testADid2Document(testCase)
            testCase.assumeFalse(isempty(which('did2.document')), 'did2 is not on the path');
            testCase.assumeTrue(any(strcmp(methods('did2.document'), 'idOf')), ...
                'DID-matlab has no did2.document.idOf (VH-Lab/DID-matlab#576)');
            for s = {nestedDoc('nested_d2'), flatDoc('flat_d2')}
                d = did2.document(s{1});
                testCase.verifyEqual(ndi.document.idOf(d), did2.document.idOf(s{1}), ...
                    'the same rule as did2.document.idOf');
            end
        end
    end
end

function s = nestedDoc(id)
% a nested v1 document; its class is a stand-in. `subject`, not `demo`:
% [demo class retires; v1 demo deferred] (Decided by Jess Haley, 2026-12-11,
% did-schema docs/plans/did_v2_go_forward_class_audit.md) retires `demo`
s = struct('document_class', struct('class_name', 'subject', 'schema_version', 'did_v1', ...
    'superclasses', struct('definition', {})), ...
    'depends_on', struct('name', {}, 'value', {}), ...
    'base', struct('id', id, 'session_id', 'sess', 'name', 'n', 'datestamp', ''));
end

function s = flatDoc(id)
s = struct('document_class', struct('class_name', 'entity', 'schema_version', 'did_v2', ...
    'superclasses', struct('definition', {})), ...
    'depends_on', struct('name', {}, 'document_id', {}), ...
    'id', id, 'document_creation_timestamp', '2026-12-08T00:00:00Z', ...
    'local_identifier', 'mouse 1@flat.lab');
end
