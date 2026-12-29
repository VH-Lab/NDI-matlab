function tmp = timeFrameRuleSchema(testCase)
%TIMEFRAMERULESCHEMA Load a copy of the schema set that checks a time names its frame.
%
%   TMP = ndi.unittest.v2.timeFrameRuleSchema(TESTCASE) copies the loaded
%   schema set (did2.schema.cache.shared().schemaPath) to a temporary folder,
%   declares DID-matlab's rule `time_names_frame_unless_date` on
%   `time_reference` and on `directed_relation` in the COPY (unless the class
%   declares it already), and loads the copy. Teardowns on TESTCASE load the
%   original set again and delete the copy.
%
%   The rule is DID-matlab's (+did2/+build/private/checkRules.m, V2 at
%   VH-Lab/DID-matlab#764): a time with no `frame_id` is refused unless its
%   reading is a calendar date. did-schema declares it on `time_reference`
%   after the siblings follow (CLAUDE.md sec. 3; did-schema#656). Decided by
%   Jess Haley, 2026-12-27 [every time names its frame] and 2026-12-29 [an
%   origin is not a frame] (did-schema did_v2_go_forward_class_audit.md;
%   VH-Lab/NDI-matlab#1527).
%
%   The test is never skipped for a missing anchor in the class file: that is
%   an error. The caller checks, with a time that has an origin and no frame,
%   that the copy refuses it (the premise).

arguments
    testCase (1,1) matlab.unittest.TestCase
end
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
name = 'time_names_frame_unless_date';
declareRule(ndi.v2.schemaFile(tmp, 'time_reference.json'), name);
declareRule(ndi.v2.schemaFile(tmp, 'directed_relation.json'), name);
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
end

function declareRule(file, name)
% add NAME to the top-level `rules` of the class file FILE, unless it is
% there. Inserted as text: a jsondecode / jsonencode round trip would change
% what is tested.
if ~isfile(file)
    error('ndi:unittest:v2:timeFrameRuleSchema:noFile', 'No class file %s in the copy.', file);
end
txt = fileread(file);
s = jsondecode(txt);
if isfield(s, 'rules') && ~isempty(s.rules)
    items = s.rules;
    if isstruct(items); items = num2cell(items); end
    if any(cellfun(@(r) isstruct(r) && isfield(r, 'name') && strcmp(r.name, name), items))
        return;
    end
end
item = sprintf(['{"name": "%s", "fields": [], ' ...
    '"statement": "declared for ndi.unittest.v2.timeFrameRuleSchema"}'], name);
[~, e] = regexp(txt, '\n    "rules":\s*\[', 'once');
if isempty(e)
    [~, e] = regexp(txt, '^\s*\{', 'once');
    if isempty(e)
        error('ndi:unittest:v2:timeFrameRuleSchema:anchor', '%s does not start with "{".', file);
    end
    txt = [txt(1:e) newline '    "rules": [' item '],' txt(e+1:end)];
else
    rest = txt(e+1:end);
    if isempty(regexp(rest, '^\s*\]', 'once'))
        item = [item ', '];
    end
    txt = [txt(1:e) item rest];
end
fid = fopen(file, 'w');
if fid < 0
    error('ndi:unittest:v2:timeFrameRuleSchema:write', 'Cannot write %s.', file);
end
fwrite(fid, txt);
fclose(fid);
end
