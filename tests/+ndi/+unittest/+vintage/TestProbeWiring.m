classdef TestProbeWiring < matlab.unittest.TestCase
%TESTPROBEWIRING A probe's channels are read from its `connected to` relation.
%
%   Decided by Jess Haley, 2026-11-01, did-schema
%   did_v2_go_forward_class_audit.md [probe wiring is a relation] and [wiring
%   relation term]: the wiring of a probe to an acquisition system's channels
%   is a directed_relation `connected to` (RO:0002170) from the probe (child)
%   to the system (parent), timed by the epoch's time reference, one
%   condition per channel type (variable the channel-type term, value the
%   matrix of its numbers); a recording names its system by
%   `acquisition_system_id`.
%
%   The fixture is one v2 session written with ndi.setup.V2.createSession:
%   an acquisition system 'intan1', an epoch anchor, a recording observation
%   naming the system and its probe, and the probe's wiring relation (ai11-14
%   and di1). The tests read it back as NDI's readers do:
%   ndi.vintage.wiredDeviceString rebuilds v1's devicestring, and
%   ndi.vintage.systemStatements finds the system's recordings.
%
%   Filtered (never passed) when did2.build or a v2 schema with a term
%   registry is missing.
%
%   Every test runs on the session written in each numeric shape (did-schema
%   did_v2_numeric_shape_plan.md, [one shape for measured numbers], Jess
%   Haley, 2026-11-17): the wiring's channel numbers as `matrix` (old) or as
%   flat `numeric` (new), the new as did2.build.condition writes them and
%   the old by hand (the builders write only what did-schema declares, and
%   did-schema #373 removed the old list shape). The old shape
%   is refused when the wiring is read, 'ndi:v2:oldNumericShapeReMigrate'
%   ([no migrated database is kept], Jess Haley, 2026-11-19); what does not
%   read the wiring reads the same in both.

    properties (ClassSetupParameter)
        NumericShape = struct('old', 'old', 'new', 'new')
    end

    properties
        Dir
        Session
        Ids
        Shape
    end

    methods (TestClassSetup)
        function writeSession(testCase, NumericShape)
            % the fixture's rigs are in the configuration shape (written as
            % acquisition configurations, or v1 daqsystems whose file kinds
            % have no decided format term, so they are not stated), which
            % did-schema retires on the flat-switch branch ([DAQ setup is
            % statements about the rig], [clock alignment setup is statements
            % about the rigs], Jess Haley, 2026-12-10); tested on a schema
            % that keeps it, as the other configuration-shape fixtures are
            % (NDI 08b7778dd, DID-matlab 5283210a)
            ndi.unittest.flat.useConfigurationSchema(testCase);
            testCase.assumeTrue(~isempty(which('did2.build.directedRelation')), ...
                'did2.build (DID-matlab V2) is not on the path');
            if strcmp(NumericShape, 'new')
                testCase.assumeTrue(~isempty(which('did2.build.numericShape')), ...
                    'no DID-matlab builders that write the new numeric shape');
            end
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'term_registry_meta.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with a term registry');

            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
            sid = char(ndi.ido.unique_id());
            T = @(node) ndi.setup.V2.registeredTerm(node);
            S = {'SessionId', sid, 'Validate', false};

            % the rig's device, as DID-matlab's migration mints it for a v1
            % daqsystem and NDI's v2 writers write it (did-schema
            % [device id required and named by the rig]: device_id required)
            sysId = char(ndi.ido.unique_id());
            rig = ndi.setup.V2.rigDevice('intan1', sysId, sid);
            sys = did2.build.document(ndi.vintage.acquisitionConfigurationClass(), struct('name', 'intan1'), ...
                'Edges', struct('reader_id', 'reader_test', ...
                'epoch_file_pattern_id', 'pattern_test', 'device_id', ndi.document.idOf(rig{1})), ...
                'Id', sysId, S{:});
            % the time model (did-schema #449): the epoch's during time
            anchor = did2.convert.epochDuringTime('epoch_test', sid);
            probeId = 'probe_test';
            obs = did2.build.statement('observation', 'subject_test', T('PATO:0000008'), [], ...
                'DataBody', true, 'InstrumentId', probeId, ...
                'AcquisitionSystemId', ndi.document.idOf(sys), ...
                'TimeReferenceIds', {ndi.document.idOf(anchor)}, S{:}, 'ValueKind', 'velocity');
            shapeArgs = {};
            if ~isempty(which('did2.build.numericShape'))
                shapeArgs = {'Shape', 'new'};
            end
            conds = did2.build.list( ...
                did2.build.condition(T('EMPTY:0000370'), 'Matrix', [11 12 13 14], shapeArgs{:}), ...
                did2.build.condition(T('EMPTY:0000372'), 'Matrix', 1, shapeArgs{:}));
            % the wiring names the rig's device, not the configuration
            % (did-schema did_v2_standing_wiring_plan.md, Jess
            % Haley, 2026-11-19 [acquisition system is a device entity]: "a
            % probe's `connected to` wiring points at that device entity");
            % where membership is stated the device states its session
            % ([every rig states its session]) and the wiring takes it, while
            % a configuration is in no session
            wire = did2.build.directedRelation(probeId, ndi.document.idOf(rig{1}), ...
                T('RO:0002170'), 'TimeReferenceIds', {ndi.document.idOf(anchor)}, ...
                'Fields', struct('conditions', {conds}), S{:});
            if strcmp(NumericShape, 'old')
                % the same wiring with its channel numbers as `matrix`, the
                % old shape, written by hand: DID-matlab's builders write only
                % what did-schema declares, and did-schema removed the old
                % list shape (numeric shape plan section 9 step 4, #373)
                wire = ndi.v2.setBlockField(wire, 'directed_relation', 'conditions', { ...
                    struct('variable', T('EMPTY:0000370'), 'matrix', [11 12 13 14]), ...
                    struct('variable', T('EMPTY:0000372'), 'matrix', 1)});   % either layout
            end
            txt = jsonencode(ndi.v2.blockOf(wire, 'directed_relation', 'conditions'));
            testCase.assertTrue(contains(txt, ['"' ifNew(NumericShape, 'numeric', 'matrix') '"']) ...
                && ~contains(txt, ['"' ifNew(NumericShape, 'matrix', 'numeric') '"']), ...
                sprintf('the wiring is written in the %s numeric shape', NumericShape));

            sessionDir = fullfile(testCase.Dir, 'session');
            mkdir(sessionDir);
            docs = {sys, rig{1}, anchor, obs, wire};
            if ndi.v2.sessionIsStated()
                % where membership is stated the recording is in the session
                % through its time's frame, the epoch, which must then exist
                % and state its session (ndi.setup.V2.epochSessionLink)
                epochType = did2.convert.registeredTerm( ...
                    did2.build.vocabulary('entity_type', 'epoch'), 'recording epoch');
                epoch = did2.build.document('entity', ...
                    struct(ndi.v2.flatFieldName('entity', 'type'), epochType, 'local_identifier', 'epoch_test'), ...
                    'Id', 'epoch_test', S{:});
                docs = [docs, {epoch}, ndi.setup.V2.epochSessionLink(epoch, sid)];
            end
            testCase.Session = ndi.setup.V2.createSession(sessionDir, 'probe wiring', ...
                'SessionId', sid, 'Documents', docs, 'Validate', false);
            testCase.Ids = struct('system', ndi.document.idOf(sys), 'observation', ndi.document.idOf(obs), ...
                'probe', probeId, 'session', sid);
            testCase.Shape = NumericShape;
        end
    end

    methods (Test)
        function testTheDevicestringIsRebuiltFromTheRelation(testCase)
            S = testCase.Session;
            st = S.database_search(ndi.query('base.id', 'exact_string', testCase.Ids.observation, ''));
            testCase.assertNumElements(st, 1, 'the recording observation was written');
            read = @() ndi.vintage.wiredDeviceString(S, st{1}, testCase.Ids.system, ...
                testCase.Ids.probe, struct('doc', containers.Map()));
            if strcmp(testCase.Shape, 'old')
                testCase.verifyError(read, 'ndi:v2:oldNumericShapeReMigrate', ...
                    'a wiring in the old numeric shape is refused');
                return;
            end
            testCase.verifyEqual(read(), 'intan1:ai11-14;di1');
        end

        function testAProbeWithNoRelationGivesTheSystemNameAlone(testCase)
            S = testCase.Session;
            st = S.database_search(ndi.query('base.id', 'exact_string', testCase.Ids.observation, ''));
            s = ndi.vintage.wiredDeviceString(S, st{1}, testCase.Ids.system, ...
                'another_probe', struct('doc', containers.Map()));
            testCase.verifyEqual(s, 'intan1');
        end

        function testAnUnknownSystemGivesNothing(testCase)
            S = testCase.Session;
            st = S.database_search(ndi.query('base.id', 'exact_string', testCase.Ids.observation, ''));
            s = ndi.vintage.wiredDeviceString(S, st{1}, 'no_such_system', ...
                testCase.Ids.probe, struct('doc', containers.Map()));
            testCase.verifyEmpty(s);
        end

        function testTheSystemFindsItsRecordingByItsOwnEdge(testCase)
            S = testCase.Session;
            % the session term a reader ANDs in, as ndi.file.navigator.bodies
            % builds it: base.session_id where the session is stored, none
            % where membership is stated (the search is scoped by
            % member_of_session; did-schema [session membership is stated,
            % not stored], Jess Haley, 2026-11-30)
            inSession = ndi.v2.sessionScopeQuery(testCase.Ids.session);
            found = ndi.vintage.systemStatements(S, testCase.Ids.system, inSession);
            docs = [found{:}];
            ids = cellfun(@(d) d.id(), docs, 'UniformOutput', false);
            testCase.verifyEqual(ids, {testCase.Ids.observation}, ...
                'the one recording, found once, by acquisition_system_id');
        end
    end
end

function x = ifNew(shape, a, b)
if strcmp(shape, 'new'), x = a; else, x = b; end
end
