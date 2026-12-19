classdef TestStatedSessionMigration < matlab.unittest.TestCase
%TESTSTATEDSESSIONMIGRATION The migration's second pass keeps each body's session where membership is stated.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley: 2026-11-30 [session membership is stated, not stored];
%   Waltham-Data-Science/did-schema#414. Where membership is stated
%   (ndi.v2.sessionIsStated) a v2 body carries no session id, and NDI's
%   second pass reads each body's session through
%   ndi.migrate.internal.sessionOf, from the run's transient map
%   (ndi.migrate.internal.bodySessions): the v1 source's base.session_id,
%   the session a builder was given (withSessionId), a DID batch pass's
%   re-migrated source, or a stated link (an epoch's `included_in`, a data
%   body's owner, an assertion's entity). Until 2026-12-12 a nested half
%   checked that nothing is recorded on a nested schema set; that layout's
%   code is removed ([no nested v2; layout switch is temporary]).
%
%   The stated schema is made as in TestStatedSessionMembership (the fixture
%   helpers below are that file's).
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    methods (Test)

        function testRecordedSessionIsRead(testCase)
            useStatedSchema(testCase);
            b = flatEntity('e_1', 'organism');
            testCase.verifyEqual(ndi.migrate.internal.sessionOf(b), '', ...
                'outside a run nothing is recorded');
            beginRun(testCase);
            testCase.verifyTrue(ndi.migrate.internal.bodySessions('stated'));
            testCase.verifyEqual(ndi.migrate.internal.sessionOf(b), '');
            ndi.migrate.internal.bodySessions('record', b, 'sess_1');
            testCase.verifyEqual(ndi.migrate.internal.sessionOf(b), 'sess_1');
            testCase.verifyEqual(ndi.migrate.internal.sessionOf(b, ''), 'sess_1', ...
                'an empty NAMED falls back to the recorded session');
            testCase.verifyEqual(ndi.migrate.internal.sessionOf(b, 'other'), 'other', ...
                'a session the body names wins');
            ndi.migrate.internal.bodySessions('record', b, '');
            testCase.verifyEqual(ndi.migrate.internal.sessionOf(b), 'sess_1', ...
                'an empty session records nothing');
        end

        function testRunEndsClearTheMap(testCase)
            useStatedSchema(testCase);
            ndi.migrate.internal.bodySessions('begin');
            ndi.migrate.internal.bodySessions('begin');   % nested
            ndi.migrate.internal.bodySessions('record', 'e_1', 'sess_1');
            ndi.migrate.internal.bodySessions('end');
            testCase.verifyEqual(ndi.migrate.internal.bodySessions('get', 'e_1'), 'sess_1', ...
                'an inner end keeps the outer run''s map');
            ndi.migrate.internal.bodySessions('end');
            testCase.verifyFalse(ndi.migrate.internal.bodySessions('active'));
            testCase.verifyEqual(ndi.migrate.internal.bodySessions('get', 'e_1'), '');
        end

        function testWithSessionIdRecords(testCase)
            useStatedSchema(testCase);
            beginRun(testCase);
            b = struct();
            b.document_class = struct('class_name', 'entity', 'schema_version', 'did_v2');
            b.base = struct('id', 'e_1', 'session_id', 'old_sess', 'name', '');
            out = ndi.migrate.internal.withSessionId(b, 'sess_1');
            testCase.verifyFalse(isfield(out.base, 'session_id'), 'still stored nowhere');
            testCase.verifyEqual(ndi.migrate.internal.sessionOf(out), 'sess_1');
        end

        function testSourcesAndBatchPasses(testCase)
            useStatedSchema(testCase);
            beginRun(testCase);
            v1 = struct('document_class', struct('class_name', 'subject', 'schema_version', 'did_v1'), ...
                'base', struct('id', 'v1_a', 'session_id', 'sess_A'));
            v1b = v1; v1b.base = struct('id', 'v1_b', 'session_id', 'sess_B');
            rows = struct('input_index', {1, 2}, 'id', {'v1_a', 'v1_b'}, ...
                'output_ids', {{'v1_a', 'minted_a'}, {'minted_b'}});
            ndi.migrate.internal.bodySessions('recordSources', {v1, v1b}, rows);
            testCase.verifyEqual(ndi.migrate.internal.bodySessions('get', 'minted_a'), 'sess_A');
            testCase.verifyEqual(ndi.migrate.internal.bodySessions('get', 'v1_a'), 'sess_A');
            testCase.verifyEqual(ndi.migrate.internal.bodySessions('get', 'minted_b'), 'sess_B');
            bp = struct('id', {'v1_b', 'v1_unknown'}, 'pass', {'p', 'p'}, ...
                'output_ids', {{'rerun_b'}, {'rerun_x'}}, 'context_ids', {{}, {}});
            ndi.migrate.internal.bodySessions('recordBatchPass', bp);
            testCase.verifyEqual(ndi.migrate.internal.bodySessions('get', 'rerun_b'), 'sess_B');
            testCase.verifyEqual(ndi.migrate.internal.bodySessions('get', 'rerun_x'), '', ...
                'a source with no recorded session gives none');
        end

        function testSweepFollowsStatedLinks(testCase)
            useStatedSchema(testCase);
            beginRun(testCase);
            sess = flatEntity('sess_1', 'session');
            other = flatEntity('sess_2', 'session');
            epoch = flatEntity('ep_1', 'epoch');
            inc = flatRelation('rel_1', 'ep_1', 'sess_1', 'included_in');
            subj = flatEntity('subj_1', 'organism');
            a = struct('document_class', struct('class_name', 'assertion', 'schema_version', 'did_v2'), ...
                'id', 'as_1', 'depends_on', struct('name', 'entity_id', 'value', 'ep_1'));
            body = struct('document_class', struct('class_name', 'opaque_body', 'schema_version', 'did_v2'), ...
                'id', 'body_1', 'depends_on', struct('name', 'owner_id', 'value', 'as_1'));
            two = flatRelation('rel_2', 'subj_1', 'sess_2', 'member_of');
            n = ndi.migrate.internal.bodySessions('sweep', {body, a, inc, epoch, sess, other, subj, two});
            g = @(id) ndi.migrate.internal.bodySessions('get', id);
            testCase.verifyEqual(g('sess_1'), 'sess_1', 'a session names itself');
            testCase.verifyEqual(g('ep_1'), 'sess_1', 'an epoch: its included_in parent''s session');
            testCase.verifyEqual(g('rel_1'), 'sess_1', 'a relation whose ends share one session');
            testCase.verifyEqual(g('as_1'), 'sess_1', 'an assertion: its entity''s session');
            testCase.verifyEqual(g('body_1'), 'sess_1', 'a data body: its owner''s session');
            testCase.verifyEqual(g('subj_1'), '', 'an entity no stated link places gets none');
            testCase.verifyEqual(g('rel_2'), '', 'a relation with an end of no session gets none');
            testCase.verifyEqual(n, 6);
        end

        function testRunSessionsAreHandedToDidsLedger(testCase)
            % ndi.migrate.internal.ledgerBodySessions: the session this run
            % recorded is noted in DID-matlab's ledger where it holds none;
            % one it holds is kept; denominator first
            useStatedSchema(testCase);
            clearDidLedger(testCase);
            r0 = ndi.migrate.internal.ledgerBodySessions({flatEntity('e_0', 'tissue')});
            testCase.verifyFalse(r0.ran, 'outside a run nothing is noted');
            testCase.verifyEqual(r0.documents, 1);
            beginRun(testCase);
            e1 = flatEntity('e_1', 'tissue');
            e2 = flatEntity('e_2', 'tissue');
            e3 = flatEntity('e_3', 'tissue');
            e4 = flatEntity('e_4', 'tissue');
            ndi.migrate.internal.bodySessions('record', e1, 'sess_1');
            ndi.migrate.internal.bodySessions('record', e2, 'sess_2');
            ndi.migrate.internal.bodySessions('record', e3, 'sess_run');
            did2.convert.sessionLedger('record', 'e_3', 'sess_did');
            r = ndi.migrate.internal.ledgerBodySessions({e1, did2.document(e2), e3, e4});
            testCase.verifyTrue(r.ran);
            testCase.verifyEqual([r.documents, r.noted, r.already_noted, r.no_session], [4 2 1 1]);
            L = @(id) did2.convert.sessionLedger('lookup', id);
            testCase.verifyEqual(L('e_1'), 'sess_1');
            testCase.verifyEqual(L('e_2'), 'sess_2', 'a did2.document is read too');
            testCase.verifyEqual(L('e_3'), 'sess_did', 'a session DID''s ledger holds is kept');
            testCase.verifyEqual(L('e_4'), '', 'a document of no session gets none');
        end

        function testMigrationRecordPlacesASecondPassBody(testCase)
            % NDI-matlab run 50474569918 (Soph read speed, shards 1-5): a run
            % of several sessions and no dataset writes one record per session
            % ([one migration document per dataset], Jess Haley, 2026-11-03),
            % and a region part the second pass minted (its session only in
            % this run's map) stopped the record with
            % did2:convert:migrationAnchor. Handed over, it is placed.
            useStatedSchema(testCase);
            clearDidLedger(testCase);
            beginRun(testCase);
            s1 = flatEntity('aabb1122ccdd3344_1100aabbccddeeff', 'session');
            s2 = flatEntity('aabb1122ccdd3344_2200aabbccddeeff', 'session');
            part = flatEntity('aabb1122ccdd3344_3300aabbccddeeff', 'tissue');
            other = flatEntity('aabb1122ccdd3344_4400aabbccddeeff', 'organism');
            did2.convert.sessionLedger('record', other, s2.id);   % placed by DID
            ndi.migrate.internal.bodySessions('record', part, s1.id);   % by NDI only
            docs = {s1, s2, part, other};
            % CONTROL: before the handover the part belongs to no session
            testCase.verifyError(@() did2.convert.migrationRecord(docs, ...
                'Validate', false, 'Version', 'test'), 'did2:convert:migrationAnchor');
            ndi.migrate.internal.ledgerBodySessions(docs);
            [records, report] = did2.convert.migrationRecord(docs, ...
                'Validate', false, 'Version', 'test');
            testCase.verifyNumElements(records, 4, 'one record and one report per session');
            testCase.verifyNumElements(report, 2);
            [anchors, order] = sort({report.anchor});
            testCase.verifyEqual(anchors, {s1.id, s2.id});
            n = arrayfun(@(x) x.counts.documents, report);
            testCase.verifyEqual(n(order), [2 2], ...
                'each session''s record counts its session and its one document');
        end
    end
end

function clearDidLedger(testCase)
% DID-matlab's ledger empty for this test and after it
did2.convert.sessionLedger('clear');
testCase.addTeardown(@() did2.convert.sessionLedger('clear'));
end

function beginRun(testCase)
% one migration run's map, ended at teardown
ndi.migrate.internal.bodySessions('begin');
testCase.addTeardown(@() ndi.migrate.internal.bodySessions('end'));
end

function s = flatEntity(id, type)
s = struct();
s.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
    'schema_version', 'did_v2');
s.id = id;
s.creation_timestamp = '2024-01-01T00:00:00.000Z';
s.type = ndi.v2.vocabTerm('entity_type', type);
s.local_identifier = id;
end

function r = flatRelation(id, child, parent, relation)
r = struct();
r.document_class = struct('class_name', 'directed_relation', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
    'schema_version', 'did_v2');
r.id = id;
r.relation = ndi.v2.vocabTerm('relation', relation);
r.depends_on = struct('name', {'child_id', 'parent_id'}, 'value', {child, parent});
end

function requireV2(testCase)
schemaPath = getenv('DID_SCHEMA_PATH');
testCase.assumeTrue(~isempty(schemaPath) && ...
    isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
    'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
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
    error('TestStatedSessionMigration:noRoot', 'the copied schema set (%s) has no root class', tmp);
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
    error('TestStatedSessionMigration:write', 'cannot write %s', file);
end
fwrite(fid, jsonencode(d, 'PrettyPrint', true));
fclose(fid);
end

