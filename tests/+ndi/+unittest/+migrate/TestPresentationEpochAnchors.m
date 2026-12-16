classdef TestPresentationEpochAnchors < matlab.unittest.TestCase
%TESTPRESENTATIONEPOCHANCHORS A stimulus presentation's manipulation is
%   anchored to the epoch entity of the epoch the presentation was in.
%
%   Decided by Jess Haley, 2026-10-27 [presentation anchored to its epoch]
%   (did-schema V_eta_go_forward_class_audit.md, option a, no new field).
%   ndi.migrate.internal.presentationEpochAnchors names each manipulation's
%   "during the session" anchor (minted by did2.convert.mintSessionDuring)
%   with the presentation's epoch; ndi.migrate.internal.epochAnchorFold
%   re-points the manipulation at that epoch's time on its clock (the time
%   model, did-schema #449; the anchor itself, the session's one shared time,
%   is never moved). TestMigrateLocalEta
%   (testAPresentationManipulationIsAnchoredToItsEpoch) drives the whole
%   chain through ndi.migrate.local.

    methods (Test)
        function testOneAnchorPerManipulationWithAnEpoch(testCase)
            m = {manip('m1', 'ref1'), manip('m2', 'ref2')};
            info = [epochInfo('sess1', 't00001', 'dev_local_time'), ...
                    epochInfo('sess1', 't00002', 'utc')];
            [a, r] = ndi.migrate.internal.presentationEpochAnchors(m, info);
            testCase.verifyEqual(r.manipulations_inspected, 2);
            testCase.verifyEqual(r.anchors_handed_over, 2);
            testCase.verifyEqual({a.anchor_id}, {'ref1', 'ref2'});
            testCase.verifyEqual({a.epoch_string}, {'t00001', 't00002'});
            testCase.verifyEqual({a.epoch_clock}, {'dev_local_time', 'utc'});
            testCase.verifyEqual({a.session_id}, {'sess1', 'sess1'});
        end

        function testNoEpochStringAndNoReferenceAreCounted(testCase)
            m = {manip('m1', 'ref1'), manip('m2', ''), manip('m3', 'ref3')};
            info = [epochInfo('sess1', '', 'dev_local_time'), ...
                    epochInfo('sess1', 't00002', 'dev_local_time'), ...
                    epochInfo('sess1', 't00003', 'dev_local_time')];
            [a, r] = ndi.migrate.internal.presentationEpochAnchors(m, info);
            testCase.verifyEqual(r.manipulations_inspected, 3);
            testCase.verifyEqual(r.no_epoch_string, 1);
            testCase.verifyEqual(r.no_session_reference, 1);
            testCase.verifyEqual(r.anchors_handed_over, 1);
            testCase.verifyEqual(a(1).anchor_id, 'ref3');
            testCase.verifyEqual(r.manipulations_inspected, r.anchors_handed_over ...
                + r.no_epoch_string + r.no_session_reference);
        end

        function testNoManipulationsGivesAnEmptyAnchorList(testCase)
            [a, r] = ndi.migrate.internal.presentationEpochAnchors({}, ...
                struct('session_id', {}, 'epoch_string', {}, 'epoch_clock', {}));
            testCase.verifyEmpty(a);
            testCase.verifyEqual(r.manipulations_inspected, 0);
            testCase.verifyTrue(isfield(a, 'anchor_id'));
        end

        function testMismatchedInputsAreAnError(testCase)
            testCase.verifyError(@() ndi.migrate.internal.presentationEpochAnchors( ...
                {manip('m1', 'ref1')}, struct('session_id', {}, ...
                'epoch_string', {}, 'epoch_clock', {})), ...
                'NDI:migrate:presentationEpochAnchors:size');
        end

        function testTheFoldRepointsTheManipulationAtItsEpochsTime(testCase)
            % the session's shared time mintSessionDuring gives a
            % manipulation (did2.convert.sessionTime), handed to
            % epochAnchorFold with the epoch epochMint minted for the PAIR:
            % the manipulation, id preserved, now names the epoch's time on
            % the presentation's clock; the session's time is not moved
            needsDid(testCase);
            m = {manipFlat('m1', 'sess_time_1', 'sess1')};
            [a, ~] = ndi.migrate.internal.presentationEpochAnchors(m, ...
                epochInfo('sess1', 't00001', 'dev_local_time'));
            docs = [{sessionTime('sess_time_1', 'sess1', 'session_doc'), ...
                deviceTime('t_dev_A', 'sess1', 'epoch_doc_A')}, m];
            idx = struct('session_id', 'sess1', 'local_identifier', 't00001', ...
                'epoch_document_id', 'epoch_doc_A');
            [plan, report] = ndi.migrate.internal.epochAnchorFold(docs, idx, a);
            testCase.verifyEqual(report.bath_anchors_seen, 1);
            testCase.assertNumElements(plan, 1);
            b = plan(1).body;
            testCase.verifyEqual(ndi.document.idOf(b), 'm1');
            testCase.verifyEqual(ndi.vintage.edgeTargets(b, 'time_reference_id'), {'t_dev_A'});
            testCase.verifyEqual(plan(1).epoch_document_id, 'epoch_doc_A');
            testCase.verifyEqual(plan(1).clock, 'dev_local_time');
            testCase.verifyEqual(report.repointed_documents, 1);
        end

        function testAnEpochNotMintedLeavesTheManipulationOnItsSession(testCase)
            needsDid(testCase);
            m = {manipFlat('m1', 'sess_time_1', 'sess1')};
            [a, ~] = ndi.migrate.internal.presentationEpochAnchors(m, ...
                epochInfo('sess1', 't00009', 'dev_local_time'));
            docs = [{sessionTime('sess_time_1', 'sess1', 'session_doc'), ...
                deviceTime('t_dev_A', 'sess1', 'epoch_doc_A')}, m];
            idx = struct('session_id', 'sess1', 'local_identifier', 't00001', ...
                'epoch_document_id', 'epoch_doc_A');
            [plan, report] = ndi.migrate.internal.epochAnchorFold(docs, idx, a);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.refused_no_epoch_document, 1);
        end
    end
end

function m = manip(id, refId)
% a manipulation body after did2.convert.mintSessionDuring
m = struct();
m.document_class = struct('class_name', 'manipulation', 'class_version', '1.0.0', ...
    'schema_version', 'did_v2');
m.base = struct('id', id, 'creation_timestamp', '2024-01-01T00:00:00.000Z');
if isempty(refId)
    m.depends_on = struct('name', {'entity_id'}, 'value', {'subj1'});
else
    m.depends_on = struct('name', {'entity_id', 'time_reference_id'}, ...
        'value', {'subj1', refId});
end
end

function s = epochInfo(sessionId, epochString, clock)
s = struct('session_id', sessionId, 'epoch_string', epochString, ...
    'epoch_clock', clock);
end

function needsDid(testCase)
% ndi.v2.timeClock reads a time through DID-matlab V2
testCase.assumeTrue(~isempty(which('did2.build.datetimeReading')), ...
    'did2.build.datetimeReading (DID-matlab V2) is not on the path');
end

function m = manipFlat(id, timeId, sessionId)
% a presentation's manipulation, flat, naming the session's shared time
m = struct();
m.document_class = struct('class_name', 'manipulation', 'class_version', '1.0.0', ...
    'schema_version', 'did_v2');
m.id = id;
m.depends_on = struct('name', {'entity_id', 'time_reference_id', 'session_id'}, ...
    'value', {'subj1', timeId, sessionId});
end

function t = sessionTime(id, sessionId, sessionDocId)
% the session's one shared time (did2.convert.sessionTime): framed by the
% session, no reading
t = timeDoc(id, sessionId, sessionDocId, struct(), {});
end

function t = deviceTime(id, sessionId, epochDocId)
% an epoch's time on a device's clock (did2.convert.epochTime): seconds from
% the epoch, counted by the device
t = timeDoc(id, sessionId, epochDocId, ...
    struct('start', struct('seconds', 0), 'end', struct('seconds', 9)), ...
    {'origin_id', epochDocId; 'clock_owner_id', 'dev_1'});
end

function t = timeDoc(id, sessionId, frameId, value, edges)
t = struct();
t.document_class = struct('class_name', 'time_reference');
t.id = id;
dep = struct('name', 'frame_id', 'value', frameId);
for k = 1:size(edges, 1)
    dep(end+1) = struct('name', edges{k, 1}, 'value', edges{k, 2}); %#ok<AGROW>
end
dep(end+1) = struct('name', 'session_id', 'value', sessionId);
t.depends_on = dep;
t.origin_relation = struct('node', 'RO:0002092', 'name', 'happens during');
if ~isempty(fieldnames(value)); t.value = value; end
end
