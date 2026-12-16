classdef TestMigrateSessionId < matlab.unittest.TestCase
%TESTMIGRATESESSIONID The second pass refuses to write a session where membership is not stated.
%
%   ndi.migrate.internal.withSessionId is the one place the v1 -> V_eta
%   second pass decides how a minted body records its session. Membership is
%   stated (did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess
%   Haley, 2026-11-30 [session membership is stated, not stored]); the
%   shapes that stored it on a v2 body (a base.session_id field, a
%   `session_id` edge) are removed ([configuration shape removed], [no
%   nested v2 governs stored documents], 2026-12-15; did-schema#556). Their
%   tests went with them. What a stated schema writes is tested in
%   ndi.unittest.session.TestStatedSessionMembership and
%   TestStatedSessionMigration.
%
%   Each test points the shared schema cache at a scratch folder, so it runs
%   on any CI leg and without a corpus.
%
%   Run with:  runtests('ndi.unittest.migrate.TestMigrateSessionId')
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    methods (Test)
        function testNoSchemaIsAnError(testCase)
            % a run where no schema can be loaded: the folder holds no class,
            % so there is no `document` or `base` root to state membership
            useSchemaFolder(testCase, {});
            testCase.verifyError(@() ndi.migrate.internal.withSessionId(body(), 'sess_1'), ...
                'ndi:migrate:withSessionId:sessionNotStated');
        end

        function testARootThatDeclaresSessionIdIsAnError(testCase)
            % a schema whose root keeps a session_id field (a nested v2
            % schema): the field shape is removed, so nothing is written
            useSchemaFolder(testCase, {struct('name', 'id'), ...
                struct('name', 'session_id'), struct('name', 'creation_timestamp')});
            testCase.assertFalse(ndi.v2.sessionIsStated());
            testCase.verifyError(@() ndi.migrate.internal.withSessionId(body(), 'sess_1'), ...
                'ndi:migrate:withSessionId:sessionNotStated');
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
b = struct();
b.document_class = struct('class_name', 'term_observation', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'subject_observation', 'class_version', '1.0.0'), ...
    'schema_version', 'did_v2');
b.depends_on = struct('name', {'subject_id'}, 'value', {'animal_1'});
b.base = struct('id', 'doc_1', 'session_id', 'sess_1', 'name', 'n', ...
    'creation_timestamp', '2024-01-01T00:00:00.000Z');
end
