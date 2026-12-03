classdef TestEpochGroupTimes < matlab.unittest.TestCase
%TESTEPOCHGROUPTIMES The times framed by a standing group of epochs, for the wiring readers.
%
%   [a wiring names its epoch group through its time] and [one epoch group
%   per distinct epoch set] (Decided by Jess Haley, 2026-12-02, did-schema
%   did_v2_go_forward_class_audit.md; DID-matlab #484 W1, W2): on the time
%   model DID-matlab's migration times a probe's `connected to` wiring held
%   for several epochs by a time whose frame_id is the standing group of
%   those epochs (RO:0002092, no reading), each epoch `member_of`
%   (RO:0002350) the group. ndi.vintage.epochGroupTimes maps such a time to
%   the member epochs a reader asked about; ndi.vintage.ingestedEpochs,
%   epochSeriesOf and the second pass's ingestedArchiveBodies take those
%   times as anchors onto the epoch, beside its own.
%
%   The documents here are hand-written structs in the nested layout, so the
%   test runs whatever schema is loaded. ndi.vintage.sessionEpochGroupTimes
%   searches only on a schema with the time model; on did-schema main it
%   returns nothing and the readers do what they did.
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    methods (Test)

        function testAGroupTimeMapsToItsMemberEpochs(testCase)
            docs = ndi.unittest.vintage.TestEpochGroupTimes.batch();
            m = ndi.vintage.epochGroupTimes(docs, {'ep1', 'ep2', 'ep3'});
            testCase.verifyEqual(sort(m.keys), {'t_g12'}, ...
                'only the time framed by a group of these epochs');
            testCase.verifyEqual(m('t_g12'), {'ep1', 'ep2'}, ...
                'the members, in the order asked');
        end

        function testOnlyTheEpochsAskedAbout(testCase)
            docs = ndi.unittest.vintage.TestEpochGroupTimes.batch();
            m = ndi.vintage.epochGroupTimes(docs, {'ep2'});
            testCase.verifyEqual(m('t_g12'), {'ep2'});
            m = ndi.vintage.epochGroupTimes(docs, {'ep3'});
            testCase.verifyEqual(m.Count, uint64(0), 'ep3 is in no group');
        end

        function testTodaysShapeHasNoGroupTime(testCase)
            % an epoch anchor and a wiring timed by it, no member_of: nothing
            docs = {ndi.unittest.vintage.TestEpochGroupTimes.time('t_ep1', 'ep1'), ...
                ndi.unittest.vintage.TestEpochGroupTimes.relation('w1', 'probe', 'rig', 'RO:0002170', 't_ep1')};
            m = ndi.vintage.epochGroupTimes(docs, {'ep1'});
            testCase.verifyEqual(m.Count, uint64(0));
            testCase.verifyEqual(ndi.vintage.epochGroupTimes({}, {'ep1'}).Count, uint64(0));
        end

        function testAnotherRelationTermIsNotMembership(testCase)
            docs = {ndi.unittest.vintage.TestEpochGroupTimes.relation('r1', 'ep1', 'g', 'RO:0002170', ''), ...
                ndi.unittest.vintage.TestEpochGroupTimes.time('t_g', 'g')};
            m = ndi.vintage.epochGroupTimes(docs, {'ep1'});
            testCase.verifyEqual(m.Count, uint64(0));
        end
    end

    methods (Static)
        function docs = batch()
            % epochs ep1 and ep2 member_of group g12, a time framed by g12 and
            % a wiring timed by it; ep3 alone with its own anchor
            R = @ndi.unittest.vintage.TestEpochGroupTimes.relation;
            T = @ndi.unittest.vintage.TestEpochGroupTimes.time;
            docs = {R('m1', 'ep1', 'g12', 'RO:0002350', ''), ...
                R('m2', 'ep2', 'g12', 'RO:0002350', ''), ...
                T('t_g12', 'g12'), T('t_ep3', 'ep3'), ...
                R('w1', 'probe', 'rig', 'RO:0002170', 't_g12')};
        end

        function d = relation(id, child, parent, node, timeId)
            d = struct();
            d.document_class = struct('class_name', 'directed_relation');
            d.base = struct('id', id, 'session_id', 'sess');
            deps = struct('name', {'child_id', 'parent_id'}, 'value', {child, parent});
            if ~isempty(timeId)
                deps(end+1) = struct('name', 'time_reference_id', 'value', timeId);
            end
            d.depends_on = deps;
            d.directed_relation = struct('relation', struct('node', node, 'name', ''));
        end

        function d = time(id, frame)
            d = struct();
            d.document_class = struct('class_name', 'time_reference');
            d.base = struct('id', id, 'session_id', 'sess');
            d.depends_on = struct('name', 'frame_id', 'value', frame);
            d.time_reference = struct('origin_relation', struct('node', 'RO:0002092', ...
                'name', 'happens during'));
        end
    end
end
