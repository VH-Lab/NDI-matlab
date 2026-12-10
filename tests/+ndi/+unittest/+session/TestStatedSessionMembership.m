classdef TestStatedSessionMembership < matlab.unittest.TestCase
%TESTSTATEDSESSIONMEMBERSHIP No NDI writer stores a session id on a v2 document where membership is stated.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley: 2026-11-30 [session membership is stated, not stored]; 2026-12-09
%   [session query is member_of_session]; Waltham-Data-Science/did-schema#414.
%   On a flat schema whose root declares no `session_id` field or edge
%   (ndi.v2.sessionIsStated), the writers that put a session id on a v2 body
%   (ndi.migrate.internal.withSessionId, ndi.v2.layoutBody,
%   ndi.document/set_session_id) write none, ndi.session/database_add takes a
%   v2 document with none, and the readers' extra session terms
%   (ndi.v2.sessionScopeQuery) leave the scoping to database_search's
%   `member_of_session`.
%
%   The stated schema is the loaded one when it already is (the switch
%   branch); otherwise a copy of the loaded set made flat, with `session_id`
%   taken off its root. The nested half runs on the nested set
%   (ndi.unittest.flat.useNestedSchema), where nothing changes.
%
%   Filtered (never passed) without DID-matlab's isFlat
%   (VH-Lab/DID-matlab#576) or a v2 DID_SCHEMA_PATH.
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    methods (Test)

        function testNestedSchemaIsNotStated(testCase)
            requireV2(testCase);
            ndi.unittest.flat.useNestedSchema(testCase);
            testCase.verifyFalse(ndi.v2.sessionIsStated());
            q = ndi.v2.sessionScopeQuery('sess_1');
            testCase.verifyEqual(numel(q.searchstructure), 1);
            testCase.verifyEqual(char(q.searchstructure(1).field), 'base.session_id');
            testCase.verifyEqual(char(q.searchstructure(1).param1), 'sess_1');
        end

        function testStatedSchemaIsStated(testCase)
            useStatedSchema(testCase);
            testCase.verifyTrue(ndi.v2.isFlat());
            testCase.verifyTrue(ndi.v2.sessionIsStated());
            q = ndi.v2.sessionScopeQuery('sess_1');
            testCase.verifyEmpty(q.searchstructure, ...
                'no base.session_id term: database_search scopes by member_of_session');
        end

        function testWithSessionIdWritesNoSession(testCase)
            useStatedSchema(testCase);
            b = struct();
            b.document_class = struct('class_name', 'entity', 'schema_version', 'did_v2');
            b.base = struct('id', 'e_1', 'session_id', 'old_sess', 'name', '');
            b.depends_on = struct('name', {'session_id', 'subject_id'}, ...
                'value', {'old_sess', 'animal_1'});
            out = ndi.migrate.internal.withSessionId(b, 'sess_1');
            testCase.verifyFalse(isfield(out.base, 'session_id'), 'no base.session_id');
            testCase.verifyEmpty(ndi.v2.edgeIds(out, 'session_id'), 'no session_id edge');
            testCase.verifyEqual(ndi.v2.edgeIds(out, 'subject_id'), {'animal_1'}, ...
                'the other edges stay');
        end

        function testWithSessionIdLeavesAV1BodyAlone(testCase)
            % a did_v1 body (carried as v1) keeps base.session_id: stated
            % membership is a v2 rule
            useStatedSchema(testCase);
            b = struct();
            b.document_class = struct('class_name', 'subject', 'schema_version', 'did_v1');
            b.base = struct('id', 's_1', 'session_id', 'sess_1', 'name', '');
            b.depends_on = struct('name', {}, 'value', {});
            out = ndi.migrate.internal.withSessionId(b, 'sess_1');
            testCase.verifyEqual(out, b, 'a v1 body is returned unchanged');
        end

        function testWithSessionIdWritesAV1BodysSession(testCase)
            % a did_v1 body keeps base.session_id on every schema, so a move
            % (softwareDedup's dataset level) writes it, in place
            useStatedSchema(testCase);
            b = struct();
            b.document_class = struct('class_name', 'subject', 'schema_version', 'did_v1');
            b.base = struct('id', 's_1', 'session_id', 'sess_1', 'name', '');
            b.depends_on = struct('name', {}, 'value', {});
            out = ndi.migrate.internal.withSessionId(b, 'ds_1');
            testCase.verifyEqual(out.base.session_id, 'ds_1', 'base.session_id written');
            testCase.verifyEqual(fieldnames(out.base), fieldnames(b.base), 'field order kept');
            testCase.verifyEqual(out.depends_on, b.depends_on, 'no edge added');
        end

        function testLayoutBodyStoresNoSession(testCase)
            useStatedSchema(testCase);
            b = struct();
            b.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
                'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
                'schema_version', 'did_v2');
            b.depends_on = struct('name', 'session_id', 'value', 'sess_1');
            b.base = struct('id', 'e_1', 'session_id', 'sess_1', ...
                'creation_timestamp', '2024-01-01T00:00:00.000Z');
            b.entity = struct('local_identifier', 'animal_1', ...
                'type', ndi.v2.vocabTerm('entity_type', 'organism'));
            out = ndi.v2.layoutBody(b);
            testCase.verifyFalse(isfield(out, 'base'), 'the body is flat');
            testCase.verifyEqual(out.id, 'e_1');
            testCase.verifyFalse(isfield(out, 'session_id'), 'no session_id field');
            testCase.verifyEmpty(ndi.v2.edgeIds(out, 'session_id'), 'no session_id edge');
            testCase.verifyEqual(ndi.v2.sessionIdOf(out), '', ...
                'an organism stores no session; the index states it');
        end

        function testASessionEntityNamesItself(testCase)
            useStatedSchema(testCase);
            s = struct();
            s.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
                'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
                'schema_version', 'did_v2');
            s.id = 'sess_1';
            s.creation_timestamp = '2024-01-01T00:00:00.000Z';
            s.type = ndi.v2.vocabTerm('entity_type', 'session');
            s.local_identifier = 'S1';
            testCase.verifyEqual(ndi.v2.sessionIdOf(s), 'sess_1');
        end

        function testStatedDocumentsAreNotRefused(testCase)
            useStatedSchema(testCase);
            s = struct();
            s.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
                'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
                'schema_version', 'did_v2');
            s.id = 'e_1';
            s.creation_timestamp = '2024-01-01T00:00:00.000Z';
            s.type = ndi.v2.vocabTerm('entity_type', 'organism');
            s.local_identifier = 'animal_1';
            d = ndi.document(s);
            testCase.verifyEqual(d.session_id(), '');
            testCase.verifyTrue(ndi.session.statedDocuments({d}, {''}), ...
                'a v2 document with no session id is stated');
            d2 = d.set_session_id('sess_1');
            testCase.verifyEqual(d2.document_properties, d.document_properties, ...
                'set_session_id stores nothing on a stated v2 document');
        end

        function testEdgeTargetsNamesEveryEdge(testCase)
            % what database_rm counts a kept dependent's dangling edges with
            useStatedSchema(testCase);
            s = struct();
            s.document_class = struct('class_name', 'assertion', 'class_version', '1.0.0', ...
                'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
                'schema_version', 'did_v2');
            s.id = 'a_1';
            s.creation_timestamp = '2024-01-01T00:00:00.000Z';
            s.depends_on = struct('name', {'entity_id', 'method_id', 'empty_id'}, ...
                'value', {'e_1', 'm_1', ''});
            ids = ndi.session.edgeTargets(ndi.document(s));
            testCase.verifyEqual(ids, {'e_1', 'm_1'}, 'every named target, no empty one');
        end

        function testRemovalClosureKeepsWhatOnlyAKeptDependentReaches(testCase)
            % database_rm removes R. A depends on R but is also in another
            % session, so ownedDependents has already dropped it. C (owned
            % by this session) depends only on A: nothing C names is
            % removed, so C must NOT be removed. B depends on R and D on B:
            % both are removed (the fixed point reaches D through B).
            useStatedSchema(testCase);
            C = edgeDoc('c_1', {'a_1'});
            B = edgeDoc('b_1', {'r_1'});
            D = edgeDoc('d_1', {'b_1'});
            out = ndi.session.removalClosure({D, C, B}, {'r_1'});
            ids = cellfun(@(d) d.id(), out, 'UniformOutput', false);
            testCase.verifyEqual(ids, {'d_1', 'b_1'}, ...
                'D and B are removed, in order; C, reached only through kept A, is not');
            testCase.verifyEmpty(ndi.session.removalClosure({C}, {'r_1'}), ...
                'C alone, its only target kept: nothing removed');
        end
    end
end

function d = edgeDoc(id, targets)
% a v2 assertion whose depends_on edges name TARGETS
s = struct();
s.document_class = struct('class_name', 'assertion', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
    'schema_version', 'did_v2');
s.id = id;
s.creation_timestamp = '2024-01-01T00:00:00.000Z';
names = arrayfun(@(k) sprintf('entity_id_%d', k), 1:numel(targets), 'UniformOutput', false);
s.depends_on = struct('name', names, 'value', targets);
d = ndi.document(s);
end

function requireV2(testCase)
schemaPath = getenv('DID_SCHEMA_PATH');
testCase.assumeTrue(~isempty(schemaPath) && ...
    isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
    'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
testCase.assumeTrue(ismethod(did2.schema.cache.shared(), 'isFlat'), ...
    'DID-matlab has no isFlat (VH-Lab/DID-matlab#576)');
end

function useStatedSchema(testCase)
% the loaded schema when it is stated; else a flat copy with no root session_id
requireV2(testCase);
if ndi.v2.sessionIsStated()
    return;
end
loaded = did2.schema.cache.shared();
src = loaded.schemaPath;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
if ~loaded.isFlat()
    setFlat(fullfile(tmp, 'did_schema_meta.json'));
end
roots = {'base.json', 'document.json'};
stripped = 0;
for k = 1:numel(roots)
    f = ndi.v2.schemaFile(tmp, roots{k});
    if isfile(f)
        stripSessionId(f);
        stripped = stripped + 1;
    end
end
if stripped == 0
    error('TestStatedSessionMembership:noRoot', 'the copied schema set (%s) has no root class', tmp);
end
prevEnv = getenv('DID_SCHEMA_PATH');
did2.schema.cache.setSchemaPath(tmp);
setenv('DID_SCHEMA_PATH', tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
testCase.addTeardown(@() setenv('DID_SCHEMA_PATH', prevEnv));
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
    error('TestStatedSessionMembership:write', 'cannot write %s', file);
end
fwrite(fid, jsonencode(d, 'PrettyPrint', true));
fclose(fid);
end

function setFlat(file)
% add "layout": "flat" as the first key of did_schema_meta.json (as
% TestSoftwareDedupFlat makes it)
if ~isfile(file)
    error('TestStatedSessionMembership:anchor', ...
        'the copied schema set has no did_schema_meta.json (%s)', file);
end
txt = fileread(file);
if contains(txt, '"layout"')
    error('TestStatedSessionMembership:anchor', '%s already has a "layout" key', file);
end
[s, e] = regexp(txt, '^\s*\{', 'once');
if isempty(s)
    error('TestStatedSessionMembership:anchor', '%s does not start with {', file);
end
txt = [txt(1:e) newline '    "layout": "flat",' txt(e+1:end)];
fid = fopen(file, 'w');
if fid < 0
    error('TestStatedSessionMembership:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
