classdef TestRetractedLinkTarget < matlab.unittest.TestCase
%TESTRETRACTEDLINKTARGET A link that reaches a retracted document shows it, with its reason.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-18 [v2 writer design]: "retracted documents are hidden from
%   searches by default, shown with their reason when a link reaches one";
%   2026-12-20 [a retraction lists its dependents]: "dependents that stay
%   show the retraction's reason through the link". Part of the build
%   tracked in VH-Lab/NDI-matlab#1451.
%
%   ndi.v2.getDocument and ndi.v2.getDocuments (what NDI follows an id
%   edge with) return a retracted document, its `retracted` true and its
%   reason in `version_reason` (ndi.v2.retraction); database_search, and
%   database_search_with_dataset without 'IncludeRetracted', still leave it
%   out.
%
%   Filtered (never passed) when did2.build, a v2 schema with `entity`, or
%   a DID-matlab whose database keeps versions is missing.

    properties
        Dir
    end

    methods (TestClassSetup)
        function needVersions(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            testCase.assumeTrue(any(strcmp(methods('did2.database.sqlitedb'), 'update')), ...
                'this DID-matlab''s did2.database.sqlitedb keeps no versions');
        end
    end

    methods (TestMethodSetup)
        function makeDir(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
        end
    end

    methods (Test)
        function testALinkShowsARetractedTargetWithItsReason(testCase)
            [S, id] = testCase.sessionWithRetractedMouse('wrong animal');
            q = ndi.v2.idQuery('exact_string', id, '');

            % a plain search hides it
            testCase.verifyEmpty(S.database_search(q), 'a search shows a retracted document');
            testCase.verifyEmpty(S.database_search_with_dataset(q), ...
                'a search with the dataset shows a retracted document');
            % the link's read keeps it
            testCase.verifyNumElements(S.database_search_with_dataset(q, 'IncludeRetracted', true), 1);

            d = ndi.v2.getDocument(S, id);
            testCase.assertNotEmpty(d, 'a link to a retracted document reached nothing');
            testCase.verifyEqual(char(d.id()), id);
            [tf, reason] = ndi.v2.retraction(d);
            testCase.verifyTrue(tf, 'the document a link reached is not marked retracted');
            testCase.verifyEqual(reason, 'wrong animal');

            m = ndi.v2.getDocuments(S, {id});
            testCase.assertTrue(isKey(m, id), 'getDocuments does not reach a retracted document');
            [tf, reason] = ndi.v2.retraction(m(id));
            testCase.verifyTrue(tf);
            testCase.verifyEqual(reason, 'wrong animal');
        end

        function testACurrentDocumentIsNotMarkedRetracted(testCase)
            S = ndi.setup.V2.createSession(testCase.Dir, 'd1');
            d = testCase.mouse(S, 'mouse2');
            id = char(ndi.document.idOf(d));
            S.database_add(ndi.document(d));
            got = ndi.v2.getDocument(S, id);
            testCase.assertNotEmpty(got);
            [tf, reason] = ndi.v2.retraction(got);
            testCase.verifyFalse(tf);
            testCase.verifyEqual(reason, '');
        end

        function testAnAbsentIdIsStillEmpty(testCase)
            S = ndi.setup.V2.createSession(testCase.Dir, 'd1');
            missing = char(ndi.ido.unique_id());
            testCase.verifyEmpty(ndi.v2.getDocument(S, missing));
            m = ndi.v2.getDocuments(S, {missing});
            testCase.verifyFalse(isKey(m, missing));
        end
    end

    methods
        function [S, id] = sessionWithRetractedMouse(testCase, reason)
            S = ndi.setup.V2.createSession(testCase.Dir, 'd1');
            testCase.assertTrue(S.writesV2());
            d = testCase.mouse(S, 'mouse1');
            id = char(ndi.document.idOf(d));
            S.database_add(ndi.document(d));
            % 'Validate', false as TestDid2SqliteVersions: a v2 schema whose
            % root does not declare `version` yet still runs the test
            r = S.database_retract(id, 'BasedOn', 1, 'Reason', reason, 'Validate', false);
            testCase.assertTrue(logical(r.document_properties.retracted));
        end

        function d = mouse(~, S, local)
            d = did2.build.document('entity', struct('type', ndi.v2.vocabTerm('entity_type', 'organism'), ...
                'local_identifier', local), 'SessionId', S.id());
        end
    end
end
