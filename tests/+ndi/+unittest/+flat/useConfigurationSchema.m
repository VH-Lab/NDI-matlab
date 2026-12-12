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
%   about the rigs] retire them (did-schema `main` holds them in retiring/);
%   NDI reads both shapes and writes the one the loaded schema holds
%   (ndi.v2.rigsAreStated), so both are tested: these tests on a schema that
%   keeps the classes, the stated-rig tests on one that retires them.
%
%   When the loaded schema keeps them, nothing changes. When it retires
%   them, the loaded set is copied to a temporary folder
%   (did2.schema.cache.copySchemaSet) and, in the COPY only, those classes
%   are taken off the `retired` list of class_disposition_meta.json (and a
%   class file the loaded set left out, as an assembled set leaves out the
%   retire classes, is copied in from DID_RETIRING_SCHEMA_PATH); the
%   copy becomes the shared schema (and DID_SCHEMA_PATH), with teardowns
%   that put the loaded set back and delete the copy. The classes are the
%   loaded ones, so the documents are flat, as every v2 document is ([no
%   nested v2; layout switch is temporary], Jess Haley, 2026-12-01). Until
%   2026-12-12 this loaded a nested schema set (DID_NESTED_SCHEMA_PATH),
%   removed with the nested-v2 code. A copy that still retires them is an
%   ERROR, never a skip.
%
%   NDI's copy of DID-matlab's did2.unittest.helpers.useConfigurationSchema.
%
%   See also ndi.v2.rigsAreStated.
cache = [];
if ~ndi.v2.rigsAreStated()   % false too where did2 is not on the path
    return;
end
cache = did2.schema.cache.shared();
keep = {'acquisition_configuration', 'acquisition_reader', 'epoch_file_pattern', ...
    'epoch_parameter_reader', 'clock_alignment_configuration', 'clock_alignment_policy'};
src = cache.schemaPath;
prevEnv = getenv('DID_SCHEMA_PATH');
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
% An assembled set leaves the retire classes out (NDI's
% assemble_did_schema_set.sh: final classes only); the workflows name
% did-schema's schemas/did_v2/retiring/ in DID_RETIRING_SCHEMA_PATH.
retiring = getenv('DID_RETIRING_SCHEMA_PATH');
for k = 1:numel(keep)
    name = [keep{k} '.json'];
    if ~isempty(dir(fullfile(tmp, '**', name)))
        continue;
    end
    from = fullfile(retiring, name);
    if isempty(retiring) || ~isfile(from)
        error('useConfigurationSchema:noConfigurationClass', ...
            ['the loaded schema set has no %s, and DID_RETIRING_SCHEMA_PATH ' ...
            '(%s) does not hold it'], name, retiring);
    end
    copyfile(from, fullfile(tmp, name));
end
file = fullfile(tmp, 'class_disposition_meta.json');
if ~isfile(file)
    error('useConfigurationSchema:noDisposition', ...
        'the copied schema set has no class_disposition_meta.json (%s)', file);
end
meta = jsondecode(fileread(file));
rows = meta.retired;
if isstruct(rows)
    rows = num2cell(rows);
end
names = cellfun(@(r) char(r.class_name), rows, 'UniformOutput', false);
meta.retired = rows(~ismember(names, keep));
if isempty(meta.retired)
    meta.retired = {};
end
fid = fopen(file, 'w');
if fid < 0
    error('useConfigurationSchema:write', 'cannot write %s', file);
end
fwrite(fid, jsonencode(meta));
fclose(fid);
did2.schema.cache.setSchemaPath(tmp);
setenv('DID_SCHEMA_PATH', tmp);
testCase.addTeardown(@() setenv('DID_SCHEMA_PATH', prevEnv));
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
cache = did2.schema.cache.shared();
if ndi.v2.rigsAreStated()
    error('useConfigurationSchema:noConfigurationSchema', ...
        'the copy at %s still retires the configuration classes', tmp);
end
end
