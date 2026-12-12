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
%   culture, and from each device an acquisition configuration names, to the
%   session; never twice; nothing for a tissue. The relation is written
%   only where DID-matlab's migration writes it (did2.convert.writesParticipation:
%   membership stated and the relation bound by the schema), and nothing
%   anywhere else.
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    properties
        Dir
    end

    methods (TestClassSetup)
        function needV2(testCase)
            % the rig is built in the shape the loaded schema holds: an
            % acquisition configuration naming its device, or, where
            % did-schema retires the configuration classes ([DAQ setup is
            % statements about the rig], Jess Haley, 2026-12-10), the device's
            % "epoch file format" assertion (rig(), below). The stated-
            % membership tests need the schema that states membership, so
            % the class is not pinned to the configuration schema (a pin made
            % both of them filtered: V2 import run 48944971683)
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
            % did-schema main (the session is stored), or a stated schema
            % that does not bind the relation yet: no relation
            % on a schema that writes the relation this case cannot arise;
            % it is tested on the one that keeps the configuration classes
            % and stores the session (did-schema main;
            % ndi.unittest.flat.useConfigurationSchema), so it is not filtered
            ndi.unittest.flat.useConfigurationSchema(testCase);
            testCase.assumeFalse(writes(), 'the loaded schema writes the relation');
            sid = ndi.ido.unique_id();
            org = entity('organism', 'm1', sid);
            testCase.verifyEmpty(ndi.setup.V2.sessionParticipation({org}, sid));
            session = ndi.setup.V2.createSession(testCase.Dir, 'd1', 'SessionId', sid, ...
                'Documents', {org}, 'Validate', false);
            testCase.verifyEmpty(participation(session));
            testCase.verifyEmpty(ndi.vintage.sessionRigConfigurations(session, ...
                ndi.vintage.acquisitionConfigurationQuery()));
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
            % the session's rigs: the configuration of the device that
            % participates in it
            testCase.verifyEqual(sort(ndi.vintage.sessionParticipants(session)), want);
            if ~ndi.v2.rigsAreStated()
                cfgs = ndi.vintage.sessionRigConfigurations(session, ...
                    ndi.vintage.acquisitionConfigurationQuery());
                testCase.verifyEqual(idsOf(cfgs), {ndi.document.idOf(cfg)});
            end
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

function d = configuration(deviceId, sid)
d = did2.build.document(ndi.vintage.acquisitionConfigurationClass(), struct('name', 'intan1'), ...
    'Edges', struct('device_id', deviceId, 'reader_id', ndi.ido.unique_id(), ...
    'epoch_file_pattern_id', ndi.ido.unique_id()), 'SessionId', sid, 'Validate', false);
end

function d = rig(deviceId, sid)
% the rig in the shape the loaded schema holds: its configuration, or, once
% rigs are stated, the device's "epoch file format" (EMPTY:0000548)
% assertion, which ndi.setup.V2.sessionParticipation reads as a rig
if ~ndi.v2.rigsAreStated()
    d = configuration(deviceId, sid);
    return;
end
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
