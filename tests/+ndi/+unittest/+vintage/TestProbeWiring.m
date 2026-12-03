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
                'epoch_file_pattern_id', 'pattern_test', 'device_id', rig{1}.base.id), ...
                'Id', sysId, S{:});
            if did2.convert.timeModel()
                % the time model (did-schema #449): the epoch's during time
                anchor = did2.convert.epochDuringTime('epoch_test', sid);
            else
                anchor = did2.build.relativeTimeReference('epoch_test', ...
                    'Relation', 'intervalDuring', S{:});
            end
            probeId = 'probe_test';
            obs = did2.build.statement('observation', 'subject_test', T('PATO:0000008'), [], ...
                'DataBody', true, 'InstrumentId', probeId, ...
                'AcquisitionSystemId', sys.base.id, ...
                'TimeReferenceIds', {anchor.base.id}, S{:}, 'ValueKind', 'velocity');
            shapeArgs = {};
            if ~isempty(which('did2.build.numericShape'))
                shapeArgs = {'Shape', 'new'};
            end
            conds = did2.build.list( ...
                did2.build.condition(T('EMPTY:0000370'), 'Matrix', [11 12 13 14], shapeArgs{:}), ...
                did2.build.condition(T('EMPTY:0000372'), 'Matrix', 1, shapeArgs{:}));
            wire = did2.build.directedRelation(probeId, sys.base.id, ...
                T('RO:0002170'), 'TimeReferenceIds', {anchor.base.id}, ...
                'Fields', struct('conditions', {conds}), S{:});
            if strcmp(NumericShape, 'old')
                % the same wiring with its channel numbers as `matrix`, the
                % old shape, written by hand: DID-matlab's builders write only
                % what did-schema declares, and did-schema removed the old
                % list shape (numeric shape plan section 9 step 4, #373)
                wire.directed_relation.conditions = { ...
                    struct('variable', T('EMPTY:0000370'), 'matrix', [11 12 13 14]), ...
                    struct('variable', T('EMPTY:0000372'), 'matrix', 1)};
            end
            txt = jsonencode(wire.directed_relation.conditions);
            testCase.assertTrue(contains(txt, ['"' ifNew(NumericShape, 'numeric', 'matrix') '"']) ...
                && ~contains(txt, ['"' ifNew(NumericShape, 'matrix', 'numeric') '"']), ...
                sprintf('the wiring is written in the %s numeric shape', NumericShape));

            sessionDir = fullfile(testCase.Dir, 'session');
            mkdir(sessionDir);
            testCase.Session = ndi.setup.V2.createSession(sessionDir, 'probe wiring', ...
                'SessionId', sid, 'Documents', {sys, rig{1}, anchor, obs, wire}, 'Validate', false);
            testCase.Ids = struct('system', sys.base.id, 'observation', obs.base.id, ...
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
            inSession = ndi.query('base.session_id', 'exact_string', testCase.Ids.session, '');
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
