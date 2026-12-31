classdef TestInlineWiringTime < matlab.unittest.TestCase
%TESTINLINEWIRINGTIME A wiring that carries its time inline, framed by its epoch group, is read.
%
%   [a relation carries its own time] (Jess Haley, 2026-12-27) and [a wiring
%   names its epoch group through its time] (2026-12-02): the v2 writer's
%   wiring rows (ndi.v2.writer.wiringRows, written by epoch sync and the
%   native v2 ingest, VH-Lab/NDI-matlab#1270) time a probe's `connected to`
%   (RO:0002170) inline, its frame_id the rig setup's standing epoch group,
%   with no time_reference_id. Migration times it by a separate time
%   document framed by the group. The probe-map readers
%   (ndi.vintage.ingestedEpochs, ndi.vintage.wiredDeviceString) read both:
%   ndi.vintage.relationTimes gives a relation's times either way, and
%   ndi.vintage.sessionEpochGroupTimes lists each group beside the times it
%   frames. Without this, the wiring was not found, the row's devicestring
%   was the rig's name alone ('intan1'), ndi.daq.daqsystemstring read no
%   device name from it, and ndi.probe/buildepochtable gave the probe no
%   epoch (TestNativeIngest).
%
%   The documents are hand-written structs (flat layout, each carrying its
%   own document_properties), so the test needs no database. The channel
%   type's handle is read from the loaded registry.

    methods (TestClassSetup)
        function needSchema(testCase)
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods (Test)
        function testARelationsTimesAreStoredOrInline(testCase)
            inline = ndi.unittest.vintage.TestInlineWiringTime.wiring({'frame_id', 'group1'});
            testCase.verifyEqual(ndi.vintage.relationTimes(inline), {'group1'});
            stored = ndi.unittest.vintage.TestInlineWiringTime.wiring({'time_reference_id', 't_g1'});
            testCase.verifyEqual(ndi.vintage.relationTimes(stored), {'t_g1'});
        end

        function testTheGroupIsAnAnchorBesideItsTimes(testCase)
            % sessionEpochGroupTimes' first output stays time documents only
            % (TestEpochSearchesReadSharedTimes); the group comes as the
            % second, and ndi.vintage.groupAnchors gives the readers both
            testCase.assumeTrue(did2.schema.cache.shared().hasTimeModel(), ...
                'ndi.vintage.sessionEpochGroupTimes searches only on a schema with the time model');
            T = ndi.unittest.vintage.TestEpochSearchesReadSharedTimes;
            S = ndi.unittest.vintage.SearchOnlySession(T.batch());
            [m, groups] = ndi.vintage.sessionEpochGroupTimes(S, {'ep'});
            testCase.verifyEqual(sort(m.keys), {'t_g12'});
            testCase.verifyEqual(sort(groups.keys), {'g12'});
            testCase.verifyEqual(groups('g12'), {'ep'});
            a = ndi.vintage.groupAnchors(S, {'ep'});
            testCase.verifyEqual(sort(a.keys), {'g12', 't_g12'});
            testCase.verifyEqual(a('g12'), {'ep'});
        end

        function testTheIndexKeysAnInlineWiringByItsGroup(testCase)
            rel = ndi.unittest.vintage.TestInlineWiringTime.wiring({'frame_id', 'group1'});
            W = ndi.vintage.wiringIndex({rel});
            testCase.verifyEqual(W.anchors{1}, {'group1'});
            testCase.verifyTrue(isKey(W.firstWiring, ['probe1' char(0) 'rig1' char(0) 'group1']));
        end

        function testTheDeviceStringNamesTheWiredChannels(testCase)
            rel = ndi.unittest.vintage.TestInlineWiringTime.wiring({'frame_id', 'group1'});
            W = ndi.vintage.wiringIndex({rel});
            sys = ndi.unittest.vintage.TestInlineWiringTime.withProps(struct('id', 'rig1', ...
                'document_class', struct('class_name', 'entity'), 'name', 'intan1', ...
                'entity_type', struct('node', 'OBI:0000968', 'name', 'device'), ...
                'depends_on', struct('name', {}, 'value', {})));
            docs = containers.Map('KeyType', 'char', 'ValueType', 'any');
            docs('rig1') = sys;
            cache = struct('doc', docs, 'relations', W);
            s = ndi.vintage.wiredDeviceString([], [], 'rig1', 'probe1', cache, {'during1', 'group1'});
            testCase.verifyEqual(s, 'intan1:ai1', 'the epoch''s group is one of its anchors');
            s = ndi.vintage.wiredDeviceString([], [], 'rig1', 'probe1', ...
                struct('doc', docs, 'relations', W), {'during1'});
            testCase.verifyEqual(s, 'intan1', 'an epoch outside the group has no wiring here');
        end
    end

    methods (Static)
        function d = wiring(timeEdge)
            dep = struct('name', {'child_id', 'parent_id', timeEdge{1}}, ...
                'value', {'probe1', 'rig1', timeEdge{2}});
            d = ndi.unittest.vintage.TestInlineWiringTime.withProps(struct('id', 'rel1', ...
                'document_class', struct('class_name', 'directed_relation'), 'depends_on', dep, ...
                'relation', struct('node', 'RO:0002170', 'name', 'connected to'), ...
                'conditions', struct('variable', struct('node', 'EMPTY:0000370', ...
                'name', 'analog input channel'), 'numeric', 1)));
        end

        function d = withProps(p)
            % read as properties (ndi.v2.props) and as a document (.document_properties)
            d = p;
            d.document_properties = p;
        end
    end
end
