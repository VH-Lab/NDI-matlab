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
%     - two of one name whose entity fields differ (notes) do not merge;
%     - where membership is stated (ndi.v2.sessionIsStated; a stated copy
%       when the loaded flat schema still declares a root session_id), two
%       sessions' mints of one program in a dataset merge into ONE entity
%       that is NOT moved: no session id is written for it, and the
%       documents of both sessions point at it. That is the decided
%       behaviour (Decided by Jess Haley, 2026-12-10 [dataset-level
%       documents have no session membership], did-schema
%       docs/plans/did_v2_go_forward_class_audit.md: software has no session
%       membership of its own and is in every session that uses it), not a
%       weakened expectation.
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

        function testWhereMembershipIsStatedOneEntityIsNotMoved(testCase)
            % [dataset-level documents have no session membership] (Jess
            % Haley, 2026-12-10): the bodies carry no session (membership is
            % stated); two sessions' mints of one program merge into one
            % entity, nothing is moved and no session is written
            useStatedSchema(testCase);
            ds = flatDataset('ds_1');
            a = statedSoftware('sw_a', 'ndi.calc.vis.oridir');
            b = statedSoftware('sw_b', 'ndi.calc.vis.oridir');
            l1 = statedLeaf('leaf_1', 'sw_a');
            l2 = statedLeaf('leaf_2', 'sw_b');
            [kept, report] = ndi.migrate.internal.softwareDedup({ds, a, b, l1, l2});
            testCase.verifyEqual(report.documents_inspected, 5, 'the denominator');
            testCase.verifyEqual(report.scope, 'dataset');
            testCase.verifyEqual(report.software_seen, 2);
            testCase.verifyEqual(report.software_merged_away, 1, 'one entity');
            ids = cellfun(@(x) char(ndi.document.idOf(x)), kept, 'UniformOutput', false);
            testCase.verifyTrue(any(strcmp(ids, 'sw_a')));
            testCase.verifyFalse(any(strcmp(ids, 'sw_b')));
            % both sessions' documents point at the one entity
            testCase.verifyEqual(ndi.v2.edgeIds(kept{strcmp(ids, 'leaf_1')}, 'software_id'), {'sw_a'});
            testCase.verifyEqual(ndi.v2.edgeIds(kept{strcmp(ids, 'leaf_2')}, 'software_id'), {'sw_a'});
            % not moved: no session id written, by edge or field
            sw = kept{strcmp(ids, 'sw_a')};
            testCase.verifyEmpty(ndi.v2.edgeIds(sw, 'session_id'), 'no session_id edge');
            testCase.verifyFalse(isfield(sw, 'base') && isstruct(sw.base) && ...
                isfield(sw.base, 'session_id'), 'no base.session_id');
            testCase.verifyEqual(report.moved_to_dataset_level, 0);
            testCase.verifyEqual(report.dataset_level_not_moved, 1);
            testCase.verifyEqual(report.dataset_level_move, 'stated: not moved');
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

function s = statedSoftware(id, name)
% a flat software entity where membership is stated: no session edge
s = struct();
s.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
    'schema_version', 'did_v2');
s.depends_on = struct('name', {}, 'value', {});
s.id = id;
s.creation_timestamp = '2024-01-01T00:00:00.000Z';
% the entity type under the name the loaded schema declares (entity_type
% after the switch; `type` on a flat copy of a schema that still declares it)
s.(ndi.v2.flatFieldName('entity', 'type')) = struct('node', 'IAO:0000010', 'name', 'software');
s.name = name;
s.local_identifier = name;
end

function d = flatDataset(id)
% the dataset entity, flat, with no session
d = struct();
d.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
    'schema_version', 'did_v2');
d.depends_on = struct('name', {}, 'value', {});
d.id = id;
d.creation_timestamp = '2024-01-01T00:00:00.000Z';
d.(ndi.v2.flatFieldName('entity', 'type')) = struct('node', 'NCIT:C47824', 'name', 'dataset');
d.name = 'ds';
end

function s = statedLeaf(id, softwareId)
% a flat calculation naming its software, with no session edge
s = struct();
s.document_class = struct('class_name', 'calculation', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'interaction', 'statement', 'base'}, ...
        'class_version', '1.0.0'), 'schema_version', 'did_v2');
s.depends_on = struct('name', 'software_id', 'value', softwareId);
s.id = id;
s.creation_timestamp = '2024-01-01T00:00:00.000Z';
end

function useStatedSchema(testCase)
% the loaded (flat) schema when it states membership; else a copy of it with
% no `session_id` field or edge on its root (as TestStatedSessionMembership
% makes it)
testCase.assertTrue(ndi.v2.isFlat(), 'the premise is a flat schema');
if ndi.v2.sessionIsStated()
    return;
end
loaded = did2.schema.cache.shared();
src = loaded.schemaPath;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
stripped = 0;
roots = {'base.json', 'document.json'};
for k = 1:numel(roots)
    f = ndi.v2.schemaFile(tmp, roots{k});
    if isfile(f)
        stripSessionId(f);
        stripped = stripped + 1;
    end
end
if stripped == 0
    error('TestSoftwareDedupFlat:noRoot', 'the copied schema set (%s) has no root class', tmp);
end
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
testCase.assertTrue(ndi.v2.sessionIsStated(), 'the fixture schema states membership');
end

function stripSessionId(file)
% the root class with no `session_id` field or edge
d = jsondecode(fileread(file));
lists = {'fields', 'depends_on'};
for k = 1:numel(lists)
    if ~isfield(d, lists{k}) || isempty(d.(lists{k}))
        continue;
    end
    l = d.(lists{k});
    if iscell(l)
        keep = cellfun(@(x) ~(isfield(x, 'name') && strcmp(char(x.name), 'session_id')), l);
    else
        keep = ~strcmp(arrayfun(@(x) char(x.name), l, 'UniformOutput', false), 'session_id');
    end
    l = l(keep);
    if isempty(l)
        l = {};
    end
    d.(lists{k}) = l;
end
fid = fopen(file, 'w');
if fid < 0
    error('TestSoftwareDedupFlat:write', 'cannot write %s', file);
end
fwrite(fid, jsonencode(d, 'PrettyPrint', true));
fclose(fid);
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
