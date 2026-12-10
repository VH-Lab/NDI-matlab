function nested = useNestedSchema(testCase)
%USENESTEDSCHEMA Make the loaded v2 schema a NESTED schema set for the length of a test, whichever schema the run loaded.
%
%   NESTED = ndi.unittest.flat.useNestedSchema(TESTCASE) returns the shared
%   did2 schema cache (did2.schema.cache.shared) unchanged when the loaded
%   schema set is nested. When it says `"layout": "flat"` (did-schema #469,
%   the switch of did-schema #414), it makes the nested set at
%   DID_NESTED_SCHEMA_PATH the shared schema (did2.schema.cache.setSchemaPath)
%   and DID_SCHEMA_PATH, and returns its cache; teardowns registered on
%   TESTCASE put the loaded set and DID_SCHEMA_PATH back.
%
%   For the tests whose premise is a nested schema (a nested schema beside a
%   flat copy of it, or the nested `base.session_id` field shape): on a flat
%   run they load the nested set they need instead of being filtered, so the
%   incomplete list is the same on either schema. The CI workflows assemble
%   did-schema `main` (nested until the switch) into DID_NESTED_SCHEMA_PATH.
%   With the loaded set flat and no nested set at that path (unset, missing,
%   or itself flat), this is an ERROR naming what is missing, never a skip.
%
%   NDI's copy of DID-matlab's did2.unittest.helpers.useNestedSchema
%   (VH-Lab/DID-matlab#622), which is not on NDI's test path; this one also
%   sets DID_SCHEMA_PATH, which NDI's readers ask (ndi.v2.schemaFile).
%
%   See also did2.schema.cache/isFlat, ndi.v2.isFlat.
loaded = did2.schema.cache.shared();
if ~loaded.isFlat()
    nested = loaded;
    return;
end
p = getenv('DID_NESTED_SCHEMA_PATH');
if isempty(p) || ~isfolder(p)
    error('useNestedSchema:noNestedSchema', ...
        ['the loaded schema set (%s) is flat, and this test needs a nested one: ' ...
         'set DID_NESTED_SCHEMA_PATH to an assembled nested schema set (the CI ' ...
         'workflows assemble did-schema main there); it is "%s"'], loaded.schemaPath, p);
end
src = loaded.schemaPath;
prevEnv = getenv('DID_SCHEMA_PATH');
did2.schema.cache.setSchemaPath(p);
setenv('DID_SCHEMA_PATH', p);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
testCase.addTeardown(@() setenv('DID_SCHEMA_PATH', prevEnv));
nested = did2.schema.cache.shared();
if nested.isFlat()
    error('useNestedSchema:notNested', ...
        'DID_NESTED_SCHEMA_PATH (%s) is a flat schema set too; this test needs a nested one', p);
end
end
