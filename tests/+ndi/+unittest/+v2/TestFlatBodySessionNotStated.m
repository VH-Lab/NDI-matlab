classdef TestFlatBodySessionNotStated < matlab.unittest.TestCase
%TESTFLATBODYSESSIONNOTSTATED ndi.unittest.fixtures.flatBody (was ndi.v2.layoutBody) refuses a schema that does not state session membership.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-11-30 [session membership is stated, not stored]; 2026-12-15
%   [configuration shape removed] and [no nested v2 governs stored
%   documents]: a v2 document's session is stated, never stored, so the
%   shapes that stored it (a root `session_id` field; a `session_id` edge)
%   are removed. The layout fixture (ndi.v2.layoutBody until NDI-matlab #1432) wrote the session as a `session_id` edge
%   on a schema whose root kept one; that branch is gone, and a schema whose
%   root declares session_id is the error
%   ndi:unittest:fixtures:flatBody:sessionNotStated, as it is for
%   ndi.migrate.internal.withSessionId (TestMigrateSessionId). On the stated
%   schema the session is dropped (TestStatedSessionMembership/
%   testLayoutBodyStoresNoSession).
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    methods (TestClassSetup)
        function needDid2(testCase)
            testCase.assumeTrue(~isempty(which('did2.schema.cache')), ...
                'did2.schema.cache (DID-matlab V2) is not on the path');
        end
    end

    methods (Test)
        function testNoSchemaLeavesTheBodyAlone(testCase)
            % a folder with no class: the cache states membership (no root
            % declares session_id; DID-matlab cache/sessionIsStated) and holds
            % no class, so the body is not laid out (CI run 49755401443: no
            % error is raised here, unlike withSessionId, which checks for a
            % loaded root separately)
            useSchemaFolder(testCase, {});
            b = body();
            testCase.verifyEqual(ndi.unittest.fixtures.flatBody(b), b);
        end

        function testARootThatDeclaresSessionIdIsAnError(testCase)
            % a schema whose root keeps a session_id field: no layout stores
            % the session, so the body is not laid out
            useSchemaFolder(testCase, {struct('name', 'id'), ...
                struct('name', 'session_id'), struct('name', 'creation_timestamp')});
            testCase.assertFalse(ndi.v2.sessionIsStated());
            testCase.verifyError(@() ndi.unittest.fixtures.flatBody(body()), ...
                'ndi:unittest:fixtures:flatBody:sessionNotStated');
        end
    end
end

% ===================== fixtures ==========================================

function useSchemaFolder(testCase, rootFields)
%USESCHEMAFOLDER Load a scratch schema: empty, or a lone base.json with ROOTFIELDS.
root = tempname;
mkdir(root);
testCase.addTeardown(@() rmdir(root, 's'));
if ~isempty(rootFields)
    fid = fopen(fullfile(root, 'base.json'), 'w');
    fwrite(fid, jsonencode(struct('classname', 'base', 'fields', {rootFields})));
    fclose(fid);
end
src = did2.schema.cache.shared().schemaPath;
did2.schema.cache.setSchemaPath(root);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
prev = getenv('DID_SCHEMA_PATH');
testCase.addTeardown(@() setenv('DID_SCHEMA_PATH', prev));
setenv('DID_SCHEMA_PATH', root);
end

function b = body()
% an entity with class blocks and its session in base.session_id
b = struct();
b.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
    'schema_version', 'did_v2');
b.depends_on = struct('name', 'session_id', 'value', 'sess_1');
b.base = struct('id', 'e_1', 'session_id', 'sess_1', ...
    'creation_timestamp', '2024-01-01T00:00:00.000Z');
b.entity = struct('local_identifier', 'animal_1');
end
