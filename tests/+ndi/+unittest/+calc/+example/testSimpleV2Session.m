classdef testSimpleV2Session < matlab.unittest.TestCase
%TESTSIMPLEV2SESSION ndi.calc.example.simple writes and reads v1 demo documents in a V2 session.
%
%   Decided by Jess Haley, 2026-12-10 [demo stays v1] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): a v1 `demo` (`demoNDI`)
%   document is carried whole as v1 in every V2 session, and NDI's example
%   calculator keeps reading and writing it as v1; the V2 `demo` class
%   retires. ndi.calc.example.simple writes its self-test inputs with
%   ndi.document('demoNDIMock', ...), a v1 document, and finds them again with
%   ndi.query('', 'isa', 'demoNDIMock', '') & ndi.query('demoNDI.value',
%   'exact_number', V, ''). Into a v2 (did2) database a v1 write is checked
%   against NDI's own v1 template and stamped did_v1 ([v1 writes into a V2
%   session], Jess Haley, 2026-10-29; ndi.database.internal.stampV1Write), so
%   nothing in the calculator depends on a V2 `demo` class: this holds on a
%   did-schema that still declares `demo` and on one that retires it.
%
%   testSimple runs the same self-tests in a v1 session (buildSession).
%
%   Filtered (never passed) when did2.build or a v2 schema with `entity` is
%   missing, as TestSessionWriterV2 is.

    properties
        Dir
        Session
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
        end
    end

    methods (TestMethodSetup)
        function makeV2Session(testCase)
            % an empty v2 database: ndi.session.dir writes the v2 session
            % record into it (TestSessionWriterV2) and opens it as a V2 session
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
            ndiDir = fullfile(testCase.Dir, '.ndi');
            mkdir(ndiDir);
            dbFile = fullfile(ndiDir, ...
                ndi.database.implementations.database.did2sqlite.DEFAULTFILENAME());
            db = did2.database.sqlitedb(dbFile);
            db.close();
            vlt.file.str2text(fullfile(ndiDir, 'unique_reference.txt'), ndi.ido.unique_id());
            vlt.file.str2text(fullfile(ndiDir, 'reference.txt'), 'demo_v2');
            testCase.Session = ndi.session.dir(testCase.Dir);
            testCase.assertTrue(testCase.Session.writesV2(), ...
                'the session is not a V2 session; every assertion below would be about a v1 one');
        end
    end

    methods (Test)
        function testDemoMockIsWrittenAndReadAsV1(testCase)
            % written exactly as ndi.calc.example.simple/generate_mock_docs does
            S = testCase.Session;
            v.value = 5;
            doc = ndi.document('demoNDIMock', 'demoNDI', v) + S.newdocument();
            fname = fullfile(S.path, 'test1_dummy.txt');
            vlt.file.str2text(fname, 'dummy content');
            doc = doc.add_file('filename1.ext', fname);
            S.database_add(doc);

            % read with the calculator's own queries
            q1 = ndi.query('', 'isa', 'demoNDIMock', '');
            found = S.database_search(q1 & ndi.query('demoNDI.value', 'exact_number', 5, ''));
            testCase.assertNumElements(found, 1, ...
                'the calculator''s query does not find the demo document it wrote');
            p = found{1}.document_properties;
            testCase.verifyEqual(char(p.document_class.class_name), 'demoNDIMock');
            testCase.verifyTrue(did2.schema.isV1Stamp(p, 'Explicit', true), ...
                'the demo document is stored as a v1 document (stamped did_v1)');
            testCase.verifyFalse(did2.schema.isV2Stamp(p), ...
                'the demo document was stored as a v2 document');
            testCase.verifyEqual(p.demoNDI.value, 5);
            testCase.verifyEqual(ndi.document.idOf(p), doc.id());
            testCase.verifyEmpty(S.database_search(q1 & ...
                ndi.query('demoNDI.value', 'exact_number', 10, '')), ...
                'a query for another value found the document');
            % nothing written as a V2 `demo`
            testCase.verifyEmpty(S.database_search(ndi.query('', 'isa', 'demo', '')), ...
                'a V2 `demo` document was written');
        end

        function testSelfTestsRunInAV2Session(testCase)
            % the calculator's own self-tests, in a V2 session
            C = ndi.calc.example.simple(testCase.Session);
            C.verifySelfTests(testCase, 'requireDistinct', true);
            found = testCase.Session.database_search(ndi.query('', 'isa', 'demoNDIMock', ''));
            testCase.verifyNumElements(found, 2, ...
                'the self-tests write one demoNDIMock per test (numberOfSelfTests = 2)');
            for k = 1:numel(found)
                testCase.verifyTrue(did2.schema.isV1Stamp(found{k}.document_properties, ...
                    'Explicit', true), 'a self-test demo document is not stored as v1');
            end
        end
    end
end
