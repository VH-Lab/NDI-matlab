function cache = useConfigurationSchema(testCase)
%USECONFIGURATIONSCHEMA Run the rest of a test on a schema that keeps the configuration classes.
%
%   CACHE = ndi.unittest.flat.useConfigurationSchema(TESTCASE)
%
%   For the tests whose fixture is written in the configuration shape:
%   `acquisition_configuration`, `acquisition_reader`, `epoch_file_pattern`,
%   `epoch_parameter_reader`, `clock_alignment_configuration` and
%   `clock_alignment_policy` as persist classes (did-schema `main` today).
%   did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10
%   [DAQ setup is statements about the rig] and [clock alignment setup is
%   statements about the rigs] retire them on the flat-switch branch; NDI
%   reads both shapes and writes the one the loaded schema holds
%   (ndi.v2.rigsAreStated), so both are tested: these tests on a schema that
%   keeps the classes, the stated-rig tests on one that retires them.
%
%   When the loaded schema keeps them, nothing changes. When it retires
%   them, this loads the nested set DID_NESTED_SCHEMA_PATH (did-schema main,
%   which the CI workflows assemble; ndi.unittest.flat.useNestedSchema),
%   with teardowns that put the loaded set back, and ERRORS (never skips)
%   when that set retires them too.
%
%   NDI's copy of DID-matlab's did2.unittest.helpers.useConfigurationSchema.
%
%   See also ndi.unittest.flat.useNestedSchema, ndi.v2.rigsAreStated.
cache = [];
if ~ndi.v2.rigsAreStated()   % false too where did2 is not on the path
    return;
end
cache = did2.schema.cache.shared();
p = getenv('DID_NESTED_SCHEMA_PATH');
if isempty(p) || ~isfolder(p)
    error('useConfigurationSchema:noConfigurationSchema', ...
        ['the loaded schema set (%s) retires the configuration classes, and this ' ...
         'test needs a set that keeps them: set DID_NESTED_SCHEMA_PATH to one (the CI ' ...
         'workflows assemble did-schema main there); it is "%s"'], cache.schemaPath, p);
end
src = cache.schemaPath;
prevEnv = getenv('DID_SCHEMA_PATH');
did2.schema.cache.setSchemaPath(p);
setenv('DID_SCHEMA_PATH', p);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
testCase.addTeardown(@() setenv('DID_SCHEMA_PATH', prevEnv));
cache = did2.schema.cache.shared();
if ndi.v2.rigsAreStated()
    error('useConfigurationSchema:noConfigurationSchema', ...
        'DID_NESTED_SCHEMA_PATH (%s) retires the configuration classes too; this test needs a schema that keeps them', p);
end
end
