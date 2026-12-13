function cache = useConfigurationSchema(testCase)
%USECONFIGURATIONSCHEMA Run the rest of a test on a schema that keeps the configuration classes.
%
%   CACHE = ndi.unittest.flat.useConfigurationSchema(TESTCASE)
%
%   For the tests whose fixture is written in the configuration shape:
%   `acquisition_configuration`, `acquisition_reader`, `epoch_file_pattern`,
%   `epoch_parameter_reader`, `clock_alignment_configuration` and
%   `clock_alignment_policy` as persist classes. did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10 [DAQ setup is
%   statements about the rig] and [clock alignment setup is statements
%   about the rigs] retire them; NDI reads both shapes and writes the one the
%   loaded schema holds (ndi.v2.rigsAreStated), so both are tested: these
%   tests on a schema that keeps the classes, the stated-rig tests on one
%   that retires them.
%
%   When the loaded schema keeps them, nothing changes. When it retires
%   them, this switches to the set DID_CONFIGURATION_SCHEMA_PATH names: the
%   CI workflows assemble did-schema at 8f79be1d, the last `main` commit
%   that keeps the classes (and their neighbours in the shape the
%   configuration writers write). It is read FLAT, as every v2 schema set
%   is ([no nested v2; layout switch is temporary], Jess Haley,
%   2026-12-01): until the nested-v2 code was removed (did-schema #414) this
%   set was read nested, as DID_NESTED_SCHEMA_PATH. Its root declares the
%   `session_id` edge, so membership is not stated there: DID-matlab's
%   session index places each document by that edge
%   (did2.database.deriveSessionMembership, step 0). Teardowns switch back
%   (the shared cache and DID_SCHEMA_PATH, which a reset of the shared cache
%   reads). An unset variable, or a set that retires the classes too, is an
%   ERROR, never a skip.
%
%   NDI's copy of DID-matlab's did2.unittest.helpers.useConfigurationSchema.
%
%   See also ndi.v2.rigsAreStated.
cache = [];
if ~ndi.v2.rigsAreStated()   % false too where did2 is not on the path
    return;
end
p = getenv('DID_CONFIGURATION_SCHEMA_PATH');
if isempty(p) || ~isfolder(p)
    error('useConfigurationSchema:noConfigurationSchema', ...
        ['the loaded schema retires the configuration classes and ' ...
         'DID_CONFIGURATION_SCHEMA_PATH (%s) names no folder; this test needs ' ...
         'a schema that keeps them'], p);
end
src = did2.schema.cache.shared().schemaPath;
prevEnv = getenv('DID_SCHEMA_PATH');
did2.schema.cache.setSchemaPath(p);
setenv('DID_SCHEMA_PATH', p);
testCase.addTeardown(@() setenv('DID_SCHEMA_PATH', prevEnv));
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
cache = did2.schema.cache.shared();
if ndi.v2.rigsAreStated()
    error('useConfigurationSchema:noConfigurationSchema', ...
        ['DID_CONFIGURATION_SCHEMA_PATH (%s) retires the configuration classes ' ...
         'too; this test needs a schema that keeps them'], p);
end
end
