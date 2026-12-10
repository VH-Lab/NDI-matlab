classdef TestSoftwareDedupFlat < matlab.unittest.TestCase
%TESTSOFTWAREDEDUPFLAT The `software` dedup merges flat documents on a flat schema.
%
%   ndi.migrate.internal.softwareDedup merges two mints of one program only
%   when nothing of the merged-away one is lost: its entity fields must equal
%   the survivor's (mergeLosesNothing). On the flat layout
%   (Waltham-Data-Science/did-schema#414) ndi.v2.blockStruct is the whole
%   document, id, creation timestamp and edges included, so a comparison of
%   it never matched and nothing merged: on did-schema
%   claude/flat-kind-cells the NDI e2e run 48536685380 printed "[20211116]
%   software merge after pass 1: 4516 documents inspected, 1084 software
%   seen, 0 merged away" where did-schema main's run 48536782232 printed
%   "1068 merged away".
%
%   These tests build flat software entities by hand on a flat schema (the
%   loaded one when it is flat; otherwise a copy of the nested set with
%   `"layout": "flat"`, as TestFlatLayoutReadBoth makes it) and check that
%     - two mints of one program, with different ids and creation
%       timestamps, merge, and the edge to the merged-away one moves;
%     - two of one name whose entity fields differ (notes) do not merge.
%
%   Filtered (never passed) without DID-matlab's isFlat
%   (VH-Lab/DID-matlab#576) or a v2 DID_SCHEMA_PATH.

    properties
        Src = ''
    end

    methods (TestClassSetup)
        function flatSchema(testCase)
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
            loaded = did2.schema.cache.shared();
            testCase.assumeTrue(ismethod(loaded, 'isFlat'), ...
                'DID-matlab has no isFlat (VH-Lab/DID-matlab#576)');
            if loaded.isFlat()
                return;     % a flat run: the loaded schema is the premise
            end
            testCase.Src = loaded.schemaPath;
            tmp = tempname;
            mkdir(tmp);
            testCase.addTeardown(@() rmdir(tmp, 's'));
            did2.schema.cache.copySchemaSet(testCase.Src, tmp);
            setFlat(fullfile(tmp, 'did_schema_meta.json'));
            did2.schema.cache.setSchemaPath(tmp);
            src = testCase.Src;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
        end
    end

    methods (Test)

        function testTwoFlatMintsOfOneProgramMerge(testCase)
            testCase.assertTrue(ndi.v2.isFlat(), 'the premise is a flat schema');
            a = flatSoftware('sw_a', 'sess_1', 'ndi.calc.vis.oridir', '2024-01-01T00:00:00.000Z');
            b = flatSoftware('sw_b', 'sess_1', 'ndi.calc.vis.oridir', '2024-01-02T00:00:00.000Z');
            testCase.assertTrue(ndi.v2.isFlatDocument(a), 'the fixture is read flat');
            leaf = flatLeaf('leaf_1', 'sess_1', 'sw_b');
            [kept, report] = ndi.migrate.internal.softwareDedup({a, b, leaf});
            testCase.verifyEqual(report.documents_inspected, 3, 'the denominator');
            testCase.verifyEqual(report.software_seen, 2);
            testCase.verifyEqual(report.not_merged_content_differs, 0, ...
                'the ids, timestamps and edges of a flat document are not its entity fields');
            testCase.verifyEqual(report.software_merged_away, 1);
            testCase.verifyEqual(numel(kept), 2);
            ids = cellfun(@(s) char(ndi.document.idOf(s)), kept, 'UniformOutput', false);
            testCase.verifyTrue(any(strcmp(ids, 'sw_a')), 'the lower id survives');
            testCase.verifyFalse(any(strcmp(ids, 'sw_b')));
            l = kept{strcmp(ids, 'leaf_1')};
            testCase.verifyEqual(ndi.v2.edgeIds(l, 'software_id'), {'sw_a'});
        end

        function testFlatEntitiesWhoseFieldsDifferDoNotMerge(testCase)
            testCase.assertTrue(ndi.v2.isFlat(), 'the premise is a flat schema');
            a = flatSoftware('sw_a', 'sess_1', 'ndi.calc.vis.oridir', '2024-01-01T00:00:00.000Z');
            b = flatSoftware('sw_b', 'sess_1', 'ndi.calc.vis.oridir', '2024-01-01T00:00:00.000Z');
            b.notes = 'a note only this one carries';
            [kept, report] = ndi.migrate.internal.softwareDedup({a, b});
            testCase.verifyEqual(report.software_seen, 2);
            testCase.verifyEqual(report.software_merged_away, 0);
            testCase.verifyEqual(report.not_merged_content_differs, 1);
            testCase.verifyEqual(numel(kept), 2);
        end
    end
end

function s = flatSoftware(id, sessionId, name, stamp)
% a did-schema #88 `entity` of type software as the flat layout holds it:
% the envelope, the root's id and timestamp, the entity's fields top-level,
% and the session as an edge (ndi.v2.layoutBody)
s = struct();
s.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
    'schema_version', 'did_v2');
s.depends_on = struct('name', 'session_id', 'value', sessionId);
s.id = id;
s.creation_timestamp = stamp;
s.type = struct('node', '', 'name', 'software');
s.name = name;
s.local_identifier = name;
end

function s = flatLeaf(id, sessionId, softwareId)
% a flat calculation naming its software by `software_id`
s = struct();
s.document_class = struct('class_name', 'calculation', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'interaction', 'statement', 'base'}, ...
        'class_version', '1.0.0'), 'schema_version', 'did_v2');
s.depends_on = struct('name', {'session_id', 'software_id'}, 'value', {sessionId, softwareId});
s.id = id;
s.creation_timestamp = '2024-01-01T00:00:00.000Z';
end

function setFlat(file)
% add "layout": "flat" as the first key of did_schema_meta.json (a text
% insertion, as TestFlatLayoutReadBoth makes it)
if ~isfile(file)
    error('TestSoftwareDedupFlat:anchor', ...
        'the copied schema set has no did_schema_meta.json (%s)', file);
end
txt = fileread(file);
if contains(txt, '"layout"')
    error('TestSoftwareDedupFlat:anchor', '%s already has a "layout" key', file);
end
[s, e] = regexp(txt, '^\s*\{', 'once');
if isempty(s)
    error('TestSoftwareDedupFlat:anchor', '%s does not start with {', file);
end
txt = [txt(1:e) newline '    "layout": "flat",' txt(e+1:end)];
fid = fopen(file, 'w');
if fid < 0
    error('TestSoftwareDedupFlat:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
