classdef TestEpochAnchorFold < matlab.unittest.TestCase
%TESTEPOCHANCHORFOLD The instrument and the key of ndi.migrate.internal.epochAnchorFold.
%
%   Pure struct logic: no database, no schema cache, no converter. The fold
%   re-points the documents a bath or a presentation anchored to the
%   session's one shared time at the time of the epoch did2.convert.epochMint
%   minted for the same (session, epoch-id string) pair, on v1's clock. Its
%   time-model behaviour (clocks, tolerances, carries, onsets) is tested in
%   TestTimeModelAnchorFold; this file pins what every run depends on:
%
%   * The denominators are reported first and unconditionally, and every row
%     handed over is either planned or refused (anchors_seen = anchors_planned
%     + refused_total; no third bucket).
%   * THE KEY IS THE PAIR (session id, epoch-id string), never the string: an
%     `epochid.epochid` string is reused across sessions (`t00070` restarts in
%     every session directory), so a string key would fuse epochs belonging to
%     different sessions.
%   * A row whose anchor is not a `time_reference` document in the batch is
%     counted as refused_anchor_not_a_time and moves nothing.
%   * A re-pointed document keeps its id; only its `time_reference_id` edge
%     moves.
%
%   REWRITTEN for Waltham-Data-Science/did-schema#569: this file used to drive
%   the fold's rebuild of a pass-1 `epoch_bounded_reference` into a
%   `relative_time_reference`, and its move of a "during the session"
%   `relative_time_reference`. Both wrote a retired class (did-schema `main`
%   holds one time class, `time_reference`: Decided by Jess Haley,
%   2026-11-30 [one time reference class]) and were removed with their
%   fixtures; the tests of the key and of the instrument are kept here on the
%   time model's shape.
%
%   Run with:  runtests('ndi.unittest.migrate.TestEpochAnchorFold')

    methods (TestClassSetup)
        function needsDid(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.datetimeReading')), ...
                'did2.build.datetimeReading (DID-matlab V2) is not on the path');
        end
    end

    methods (Test)

        % ---------------- denominators ----------------------------------

        function testEmptyInputStillReportsItsDenominators(testCase)
            [plan, report] = ndi.migrate.internal.epochAnchorFold({});
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.documents_inspected, 0);
            testCase.verifyEqual(report.epoch_index_rows, 0);
            testCase.verifyEqual(report.anchors_seen, 0);
            testCase.verifyEqual(report.anchors_planned, 0);
            testCase.verifyEqual(report.refused_anchor_not_a_time, 0);
            testCase.verifyEqual(report.refused_total, 0);
            testCase.verifyFalse(report.changed);
        end

        function testDenominatorsCountWhatWasActuallyRead(testCase)
            [docs, idx] = batch();
            rows = row('sess_time', 't00001', 'dev_local_time', {'dose_1'});
            [plan, report] = ndi.migrate.internal.epochAnchorFold(docs, idx, rows);
            testCase.verifyEqual(report.documents_inspected, numel(docs));
            testCase.verifyEqual(report.documents_unreadable, 0);
            testCase.verifyEqual(report.epoch_index_rows, numel(idx));
            testCase.verifyEqual(report.epoch_index_pairs_usable, 1);
            testCase.verifyEqual(report.bath_anchors_handed_over, 1);
            testCase.verifyEqual(report.anchors_seen, 1);
            testCase.verifyNumElements(plan, 1);
        end

        function testAnUnreadableDocumentIsCounted(testCase)
            [docs, idx] = batch();
            docs{end+1} = 'not a struct';
            [~, report] = ndi.migrate.internal.epochAnchorFold(docs, idx);
            testCase.verifyEqual(report.documents_inspected, numel(docs));
            testCase.verifyEqual(report.documents_unreadable, 1);
        end

        function testSeenEqualsPlannedPlusRefused(testCase)
            % every row is planned or refused; there is no third bucket
            [docs, idx] = batch();
            rows = [row('sess_time', 't00001', 'dev_local_time', {'dose_1'}), ...
                row('sess_time', 't00009', 'dev_local_time', {'dose_1'}), ...
                row('sess_time', 't00001', 'no_time', {'dose_1'}), ...
                row('not_in_batch', 't00001', 'dev_local_time', {'dose_1'})];
            [plan, report] = ndi.migrate.internal.epochAnchorFold(docs, idx, rows);
            testCase.verifyNumElements(plan, 1);
            testCase.verifyEqual(report.anchors_seen, 4);
            testCase.verifyEqual(report.anchors_seen, ...
                report.anchors_planned + report.refused_total);
            testCase.verifyEqual(report.refused_total, ...
                report.refused_no_epoch_string ...
                + report.refused_no_session_id ...
                + report.refused_no_epoch_document ...
                + report.refused_clock_no_time ...
                + report.refused_clock_inherited ...
                + report.refused_clock_unknown ...
                + report.refused_anchor_not_a_time ...
                + report.refused_no_epoch_time ...
                + report.carried_no_epoch_time);
        end

        % ---------------- a row the time model cannot read ---------------

        function testAnAnchorThatIsNotATimeIsCountedAndMovesNothing(testCase)
            % the anchor is a document of another class (here the retired
            % relative_time_reference, which nothing writes any more), or no
            % document of the batch at all: seen, refused, nothing re-pointed
            [docs, idx] = batch();
            old = struct('document_class', struct('class_name', 'relative_time_reference'), ...
                'id', 'old_anchor', ...
                'depends_on', [struct('name', 'referent_id', 'value', 'sessdoc'), ...
                struct('name', 'session_id', 'value', 'sess')]);
            docs{end+1} = old;
            rows = [row('old_anchor', 't00001', 'dev_local_time', {'dose_1'}), ...
                row('not_in_batch', 't00001', 'dev_local_time', {'dose_1'})];
            [plan, report] = ndi.migrate.internal.epochAnchorFold(docs, idx, rows);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.anchors_seen, 2);
            testCase.verifyEqual(report.bath_anchors_seen, 2);
            testCase.verifyEqual(report.refused_anchor_not_a_time, 2);
            testCase.verifyEqual(report.refused_total, 2);
            testCase.verifyEqual(report.repointed_documents, 0);
            testCase.verifyFalse(report.changed);
        end

        function testARowNamingNoDocumentsIsCountedAndMovesNothing(testCase)
            [docs, idx] = batch();
            rows = row('sess_time', 't00001', 'dev_local_time', {});
            [plan, report] = ndi.migrate.internal.epochAnchorFold(docs, idx, rows);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.refused_anchor_not_a_time, 1);
            testCase.verifyEqual(report.anchors_seen, report.refused_total);
        end

        % ---------------- the key is the pair ----------------------------

        function testSameEpochStringInAnotherSessionDoesNotResolve(testCase)
            % 't00001' exists in session 'sess' only; the same string in
            % 'sess_other' names no epoch
            [docs, idx] = batch();
            r = row('sess_time', 't00001', 'dev_local_time', {'dose_1'});
            r.session_id = 'sess_other';
            [plan, report] = ndi.migrate.internal.epochAnchorFold(docs, idx, r);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.refused_no_epoch_document, 1);
        end

        function testTwoSessionsSharingAnEpochStringResolveSeparately(testCase)
            [docs, idx] = batch();
            % a second session whose epoch has the same string, its own epoch
            % entity and its own device-clock time
            docs{end+1} = time('t_dev_2', 'ep_2', ...
                struct('start', struct('seconds', 0), 'end', struct('seconds', 9)), ...
                {'origin_id', 'ep_2'; 'clock_owner_id', 'dev_2'}, 'sess_2');
            dose2 = docs{3};
            dose2.id = 'dose_2';
            dose2.depends_on(1).value = 'sess_time_2';
            dose2.depends_on(2).value = 'sess_2';
            docs{end+1} = dose2;
            docs{end+1} = time('sess_time_2', 'sessdoc_2', struct(), {}, 'sess_2');
            idx(end+1) = struct('session_id', 'sess_2', 'local_identifier', 't00001', ...
                'epoch_document_id', 'ep_2');
            r2 = row('sess_time_2', 't00001', 'dev_local_time', {'dose_2'});
            r2.session_id = 'sess_2';
            rows = [row('sess_time', 't00001', 'dev_local_time', {'dose_1'}), r2];
            [plan, report] = ndi.migrate.internal.epochAnchorFold(docs, idx, rows);
            testCase.assertNumElements(plan, 2);
            testCase.verifyEqual(report.epoch_index_pairs_usable, 2);
            byId = containers.Map({plan.source_id}, num2cell(1:2));
            testCase.verifyEqual(plan(byId('dose_1')).epoch_document_id, 'ep_1');
            testCase.verifyEqual(plan(byId('dose_2')).epoch_document_id, 'ep_2');
            testCase.verifyEqual(ndi.vintage.edgeTargets(plan(byId('dose_1')).body, ...
                'time_reference_id'), {'t_dev'});
            testCase.verifyEqual(ndi.vintage.edgeTargets(plan(byId('dose_2')).body, ...
                'time_reference_id'), {'t_dev_2'});
        end

        function testAHalfKeyIndexRowIsNotUsable(testCase)
            [docs, ~] = batch();
            idx = struct('session_id', 'sess', 'local_identifier', 't00001', ...
                'epoch_document_id', '');
            rows = row('sess_time', 't00001', 'dev_local_time', {'dose_1'});
            [plan, report] = ndi.migrate.internal.epochAnchorFold(docs, idx, rows);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.epoch_index_pairs_usable, 0);
            testCase.verifyEqual(report.refused_no_epoch_document, 1);
        end

        % ---------------- what the plan is ------------------------------

        function testTheIdIsPreservedAndOnlyTheTimeEdgeMoves(testCase)
            [docs, idx] = batch();
            rows = row('sess_time', 't00001', 'dev_local_time', {'dose_1'});
            plan = ndi.migrate.internal.epochAnchorFold(docs, idx, rows);
            testCase.assertNumElements(plan, 1);
            testCase.verifyEqual(plan.source_id, 'dose_1');
            testCase.verifyEqual(ndi.document.idOf(plan.body), 'dose_1');
            testCase.verifyEqual(ndi.vintage.edgeTargets(plan.body, 'time_reference_id'), {'t_dev'});
            % the other edges are untouched
            testCase.verifyEqual(ndi.vintage.edgeTargets(plan.body, 'session_id'), {'sess'});
            % the input is left as it was
            testCase.verifyEqual(ndi.vintage.edgeTargets(docs{3}, 'time_reference_id'), {'sess_time'});
        end
    end
end

% =====================================================================

function [docs, idx] = batch()
% the session's shared time `sess_time`, the epoch ep_1's device-clock time
% `t_dev`, and a bath's dose naming the session's time (flat, as the time
% model's writers store them)
sess = time('sess_time', 'sessdoc', struct(), {}, 'sess');
dev = time('t_dev', 'ep_1', struct('start', struct('seconds', 0), 'end', struct('seconds', 9)), ...
    {'origin_id', 'ep_1'; 'clock_owner_id', 'dev_1'}, 'sess');
dose = struct('document_class', struct('class_name', 'manipulation', ...
    'superclasses', struct('class_name', {'interaction', 'statement', ...
    ndi.v2.rootClassName(), 'dose', 'value', 'data'})), ...
    'id', 'dose_1', ...
    'depends_on', [struct('name', 'time_reference_id', 'value', 'sess_time'), ...
    struct('name', 'session_id', 'value', 'sess')]);
docs = {sess, dev, dose};
idx = struct('session_id', 'sess', 'local_identifier', 't00001', 'epoch_document_id', 'ep_1');
end

function t = time(id, frame, value, edges, sessionId)
t = struct();
t.document_class = struct('class_name', 'time_reference');
t.id = id;
dep = struct('name', 'frame_id', 'value', frame);
for k = 1:size(edges, 1)
    dep(end+1) = struct('name', edges{k, 1}, 'value', edges{k, 2}); %#ok<AGROW>
end
dep(end+1) = struct('name', 'session_id', 'value', sessionId);
t.depends_on = dep;
t.origin_relation = struct('node', 'RO:0002092', 'name', 'happens during');
if ~isempty(fieldnames(value)); t.value = value; end
end

function r = row(anchorId, epochString, clockName, ids)
r = struct('anchor_id', anchorId, 'session_id', 'sess', 'epoch_string', epochString, ...
    'epoch_clock', clockName, 'document_ids', {ids}, 'v1_body', []);
end
