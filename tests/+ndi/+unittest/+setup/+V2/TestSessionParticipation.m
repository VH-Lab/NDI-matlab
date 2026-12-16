classdef TestSessionParticipation < matlab.unittest.TestCase
%TESTSESSIONPARTICIPATION Subjects and rigs state their session: "participates in" (RO:0000056).
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-11: [every subject states its session] ("NDI writes it
%   whenever a subject is added to a session"; getsubjects finds the
%   subjects through the session index) and [every rig states its session]
%   ("NDI writes it when a rig is added to a session, and NDI's lookup of a
%   session's rigs reads it"). ndi.setup.V2.createSession and
%   ndi.session/database_add write, through
%   ndi.setup.V2.sessionParticipation, one relation from each organism or
%   culture, and from each rig's device (the device an "epoch file format"
%   assertion is about), to the session; never twice; nothing for a tissue.
%   The relation is written only where DID-matlab's migration writes it
%   (did2.convert.writesParticipation: membership stated and the relation
%   bound by the schema).
%
%   That nothing is written on a schema that stores the session was tested
%   on the configuration set (did-schema 8f79be1d), which is gone (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15 [configuration
%   shape removed]); it is tested on a scratch schema whose root declares
%   `session_id`, as TestMigrateSessionId does.
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    properties
        Dir
    end

    methods (TestClassSetup)
        function needV2(testCase)
            % the rig is stated: the device's "epoch file format" assertion
            % (rig(), below; [DAQ setup is statements about the rig], Jess
            % Haley, 2026-12-10)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
        end
    end

    methods (TestMethodSetup)
        function makeDir(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
        end
    end

    methods (Test)
        function testNothingIsWrittenWhereTheMigrationWritesNone(testCase)
            % a schema that stores the session (its root declares
            % `session_id`, ndi.v2.sessionIsStated false): no relation, as
            % DID-matlab's migration writes none there
            sid = ndi.ido.unique_id();
            org = entity('organism', 'm1', sid);
            root = tempname;
            mkdir(root);
            testCase.addTeardown(@() rmdir(root, 's'));
            fid = fopen(fullfile(root, 'base.json'), 'w');
            fwrite(fid, jsonencode(struct('classname', 'base', 'fields', {{ ...
                struct('name', 'id'), struct('name', 'session_id'), ...
                struct('name', 'name'), struct('name', 'creation_timestamp')}})));
            fclose(fid);
            src = did2.schema.cache.shared().schemaPath;
            did2.schema.cache.setSchemaPath(root);
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
            testCase.assertFalse(ndi.v2.sessionIsStated(), ...
                'the scratch schema states membership: its root declares no session_id');
            testCase.verifyFalse(writes());
            testCase.verifyEmpty(ndi.setup.V2.sessionParticipation({org}, sid));
        end

        function testCreateSessionStatesEverySubjectAndRig(testCase)
            testCase.assumeTrue(writes(), ...
                'the loaded schema does not state membership with the relation bound');
            sid = ndi.ido.unique_id();
            org = entity('organism', 'm1', sid);
            cul = entity('culture', 'plate 1', sid);
            tis = entity('tissue', 'slice 1', sid);
            dev = entity('device', 'intan1', sid);
            cfg = rig(ndi.document.idOf(dev), sid);
            [rels, report] = ndi.setup.V2.sessionParticipation({org, cul, tis, dev, cfg}, sid);
            testCase.verifyEqual(report.documents, 5, 'the denominator');
            testCase.verifyEqual(report.subjects, 2);
            testCase.verifyEqual(report.rigs, 1);
            testCase.verifyEqual(report.written, 3);
            testCase.verifyNumElements(rels, 3);

            [session, docs] = ndi.setup.V2.createSession(testCase.Dir, 'd1', 'SessionId', sid, ...
                'Documents', {org, cul, tis, dev, cfg}, 'Validate', false);
            ids = idsOf(docs);
            found = participation(session);
            testCase.verifyNumElements(found, 3, 'one relation each: organism, culture, rig');
            children = sort(cellfun(@(r) firstOf(ndi.vintage.edgeTargets(r, 'child_id')), ...
                found, 'UniformOutput', false));
            want = sort({ndi.document.idOf(org), ndi.document.idOf(cul), ndi.document.idOf(dev)});
            testCase.verifyEqual(children, want);
            for k = 1:numel(found)
                testCase.verifyEqual(ndi.vintage.edgeTargets(found{k}, 'parent_id'), {sid});
                child = firstOf(ndi.vintage.edgeTargets(found{k}, 'child_id'));
                testCase.verifyEqual(found{k}.id(), ...
                    did2.convert.mintId(['participates in|' sid], child), ...
                    'its id is the one DID-matlab''s migration derives');
                testCase.verifyTrue(any(strcmp(ids, found{k}.id())), 'returned with the written documents');
            end

            % getsubjects: the organism and the culture, through the index
            subs = session.getsubjects();
            testCase.verifyEqual(sort(idsOf(subs)), ...
                sort({ndi.document.idOf(org), ndi.document.idOf(cul)}));
            % the session's participants: the subjects and the rig's device
            testCase.verifyEqual(sort(ndi.vintage.sessionParticipants(session)), want);
        end

        function testDatabaseAddStatesASubjectOnce(testCase)
            testCase.assumeTrue(writes(), ...
                'the loaded schema does not state membership with the relation bound');
            sid = ndi.ido.unique_id();
            session = ndi.setup.V2.createSession(testCase.Dir, 'd1', 'SessionId', sid, ...
                'Validate', false);
            testCase.verifyEmpty(participation(session));
            % a subject added: its relation is written with it
            org = entity('organism', 'm2', sid);
            session.database_add(ndi.document(org));
            found = participation(session);
            testCase.verifyNumElements(found, 1);
            testCase.verifyEqual(ndi.vintage.edgeTargets(found{1}, 'child_id'), {ndi.document.idOf(org)});
            testCase.verifyEqual(idsOf(session.getsubjects()), {ndi.document.idOf(org)});
            % a subject added with its relation already beside it: not twice
            org3 = entity('organism', 'm3', sid);
            pre = ndi.setup.V2.sessionParticipation({org3}, sid);
            testCase.assertNumElements(pre, 1);
            session.database_add([{ndi.document(org3)}, ...
                cellfun(@(x) ndi.document(x), pre, 'UniformOutput', false)]);
            testCase.verifyNumElements(participation(session), 2);
            % a relation already in the database is not written again
            again = ndi.setup.V2.sessionParticipation({org3}, sid, ...
                'Exists', @(id) ~isempty(session.database_read_id(id, 'AnySession', true)));
            testCase.verifyEmpty(again);
            % a tissue is no subject
            session.database_add(ndi.document(entity('tissue', 'slice', sid)));
            testCase.verifyNumElements(participation(session), 2);
        end
    end
end

% -----------------------------------------------------------------------------
function tf = writes()
tf = false;
try
    tf = ndi.v2.sessionIsStated() && did2.convert.writesParticipation();
catch
end
end

function d = entity(handle, li, sid)
t = ndi.v2.vocabTerm('entity_type', handle);
f = struct('type', t);
if any(strcmp(handle, {'organism'}))
    f.local_identifier = li;
else
    f.name = li;
end
d = did2.build.document('entity', f, 'SessionId', sid, 'Validate', false);
end

function d = rig(deviceId, sid)
% the rig, stated: the device's "epoch file format" (EMPTY:0000548)
% assertion, which ndi.setup.V2.sessionParticipation reads as a rig
d = did2.build.statement('assertion', deviceId, ...
    did2.build.term('EMPTY:0000548', 'epoch file format'), ...
    did2.build.term('EMPTY:0000549', 'Intan RHD format'), ...
    'ValueKind', 'term', 'SessionId', sid, 'Validate', false);
end

function rels = participation(session)
rels = session.database_search(ndi.query('', 'isa', 'directed_relation', '') & ...
    ndi.v2.vocabQuery({'directed_relation', 'relation'}, 'relation', {'participates_in'}));
end

function ids = idsOf(docs)
if isempty(docs)
    ids = {};
    return;
end
if ~iscell(docs); docs = {docs}; end
ids = cellfun(@(d) char(ndi.document.idOf(d)), docs, 'UniformOutput', false);
ids = reshape(ids, 1, []);
end

function x = firstOf(c)
x = '';
if ~isempty(c); x = c{1}; end
end
