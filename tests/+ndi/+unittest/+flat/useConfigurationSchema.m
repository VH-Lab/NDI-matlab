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
%   set was read nested, as DID_NESTED_SCHEMA_PATH. Teardowns switch back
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
% a copy whose root declares no session_id edge: membership is stated, as on
% did-schema main ([session membership is stated, not stored], Jess Haley,
% 2026-11-30). The set at 8f79be1d predates that; with its edge the session
% index (DID-matlab's sqlitedb, stated only since did-schema #414 dropped
% documents.session_id) would place none of the documents these tests write
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(p, tmp);
stateMembership(ndi.v2.rootSchemaFile(tmp));
did2.schema.cache.setSchemaPath(tmp);
setenv('DID_SCHEMA_PATH', tmp);
testCase.addTeardown(@() setenv('DID_SCHEMA_PATH', prevEnv));
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
cache = did2.schema.cache.shared();
if ndi.v2.rigsAreStated()
    error('useConfigurationSchema:noConfigurationSchema', ...
        ['DID_CONFIGURATION_SCHEMA_PATH (%s) retires the configuration classes ' ...
         'too; this test needs a schema that keeps them'], p);
end
end

function stateMembership(file)
% drop the root class's one `session_id` edge from FILE (a text edit of its
% `depends_on`, which holds only that edge at 8f79be1d); nothing when it
% declares none, and an error when it holds the edge beside others
if ~isfile(file)
    error('useConfigurationSchema:noRoot', 'the copied set has no root class file (%s)', file);
end
txt = fileread(file);
if isempty(regexp(txt, '"name"\s*:\s*"session_id"', 'once'))
    return;   % already stated: no edge to drop
end
out = regexprep(txt, '"depends_on"\s*:\s*\[\s*\{\s*"name"\s*:\s*"session_id"[^}]*\}\s*\]', ...
    '"depends_on": []', 'once');
if strcmp(out, txt)
    error('useConfigurationSchema:anchor', ...
        '%s: the session_id edge is not the only entry of depends_on', file);
end
fid = fopen(file, 'w');
if fid < 0
    error('useConfigurationSchema:write', 'cannot write %s', file);
end
fwrite(fid, out);
fclose(fid);
end
