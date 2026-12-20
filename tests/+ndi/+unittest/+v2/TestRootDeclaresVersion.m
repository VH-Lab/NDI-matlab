classdef TestRootDeclaresVersion < matlab.unittest.TestCase
%TESTROOTDECLARESVERSION A hand-written v2 body is version 1 where the schema
%   says so: ndi.v2.rootDeclares and ndi.migrate.internal.etaShape.rootFields
%   (did-schema [documents are versioned], Jess Haley, 2026-12-18:
%   "every migrated document is version 1").
%
%   Filtered (never passed) when did2 (DID-matlab V2) or a v2 schema is missing.

    methods (TestClassSetup)
        function needSchema(testCase)
            testCase.assumeTrue(~isempty(which('did2.schema.cache')), ...
                'did2 (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods (Test)
        function testTheRootsFieldsAreKnown(testCase)
            testCase.verifyTrue(ndi.v2.rootDeclares('id'));
            testCase.verifyFalse(ndi.v2.rootDeclares('no_such_root_field'));
        end

        function testRootFieldsWritesVersionOneWhereTheRootDeclaresIt(testCase)
            body = ndi.migrate.internal.etaShape.rootFields(struct(), ...
                'aaaa1111bbbb2222_cccc3333dddd4444', '2024-06-01T12:00:00.000Z');
            testCase.verifyEqual(body.id, 'aaaa1111bbbb2222_cccc3333dddd4444');
            if ndi.v2.rootDeclares('version')
                testCase.verifyEqual(body.version, 1);
            else
                testCase.verifyFalse(isfield(body, 'version'), ...
                    'a schema whose root declares no version gets none');
            end
        end
    end
end
