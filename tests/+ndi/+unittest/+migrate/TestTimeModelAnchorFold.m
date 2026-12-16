classdef TestTimeModelAnchorFold < matlab.unittest.TestCase
%TESTTIMEMODELANCHORFOLD epochAnchorFold re-points or carries on the time model's shape.
%
%   ndi.migrate.internal.epochAnchorFold is pure struct logic, so its time-
%   model branch is driven here from hand-built bodies in the shapes
%   DID-matlab writes on did-schema #449 (did2.convert.sessionTime,
%   did2.convert.epochTime, did2.convert.epochDuringTime), and runs on any
%   schema:
%     - a bath anchored "during the session" names the session's ONE shared
%       time, which is never moved: the bath's documents are re-pointed at the
%       epoch's time on its clock (Jess Haley, 2026-12-02, R4 [a bath on an
%       epoch names the epoch's time on its clock]);
%     - an approx_ clock takes the epoch time with the 5 s clock tolerance;
%     - a row with no clock takes the epoch's "during" time ([an epoch-only
%       statement names the epoch's during time], R1);
%     - with no one such time a bath is listed in REPORT.carry under
%       carry-157 ("with no such time the bath is carried as v1 under
%       carry-157"), and a stimulus presentation under carry-196 ([a
%       presentation with no epoch time on its clock is carried], Jess Haley,
%       2026-12-03); a row with no v1 document is left on the session's time
%       and counted;
%     - the refusals are counted as in today's shape.
%   The v2 bodies are FLAT (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-15 [no nested v2 governs stored
%   documents]; Waltham-Data-Science/did-schema#569): `id` and each class's
%   fields at the top level, the session a `session_id` edge. The v1 bodies a
%   row carries (v1Bath, a stimulus_presentation) and today's-shape anchor
%   keep their blocks.
%   ndi.migrate.local's carry of REPORT.carry is tested end to end by
%   TestMigrateLocalEta/testABathOnAClockItsEpochHasNoTimeOnIsCarriedAsV1.
%   And [many onsets are data] (Jess Haley, 2026-11-30, did-schema #306): a
%   re-pointed presentation's `onset time` / `offset time` covariates become
%   offsets in seconds from the start of the epoch time it now names (an
%   epoch with t0 = 5 and onsets 6, 7 gives 1, 2; t0 = 0 leaves them), and
%   every document carrying them is counted in REPORT.onsets by outcome.

    methods (TestClassSetup)
        function needsDid(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.datetimeReading')), ...
                'did2.build.datetimeReading (DID-matlab V2) is not on the path');
        end
    end

    methods (Test)
        function testABathIsRepointedAtItsEpochsTimeOnItsClock(testCase)
            [structs, idx] = batch();
            rows = row('sess_time', 't00001', 'dev_local_time', {'dose_1', 'form_1'}, v1Bath());
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.assertNumElements(plan, 1);
            testCase.verifyEqual(plan.source_id, 'dose_1');
            testCase.verifyEqual(plan.epoch_document_id, 'ep_1');
            testCase.verifyEqual(plan.clock, 'dev_local_time');
            testCase.verifyEqual(ndi.vintage.edgeTargets(plan.body, 'time_reference_id'), {'t_dev'});
            testCase.verifyEqual(report.bath_anchors_seen, 1);
            testCase.verifyEqual(report.repointed_documents, 1);
            testCase.verifyEqual(report.refused_total, 0);
            testCase.verifyEmpty(report.carry);
            testCase.verifyTrue(report.changed);
        end

        function testAnApproxClockTakesTheTimeWithItsTolerance(testCase)
            [structs, idx] = batch();
            rows = row('sess_time', 't00001', 'approx_utc', {'dose_1'}, v1Bath());
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.assertNumElements(plan, 1);
            testCase.verifyEqual(ndi.vintage.edgeTargets(plan.body, 'time_reference_id'), {'t_utc5'});
            testCase.verifyEqual(plan.clock_tolerance_seconds, 5);
            testCase.verifyEqual(report.clock_tolerance_applied, 1);
        end

        function testARowWithNoClockTakesTheEpochsDuringTime(testCase)
            [structs, idx] = batch();
            rows = row('sess_time', 't00001', '', {'manip_1'}, []);
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.assertNumElements(plan, 1);
            testCase.verifyEqual(plan.source_id, 'manip_1');
            testCase.verifyEqual(ndi.vintage.edgeTargets(plan.body, 'time_reference_id'), {'t_during'});
            testCase.verifyEqual(report.planned_without_clock, 1);
        end

        function testABathWithNoTimeOnItsClockIsListedForTheCarry(testCase)
            [structs, idx] = batch();
            v1 = v1Bath();
            rows = row('sess_time', 't00001', 'dev_global_time', {'dose_1', 'form_1'}, v1);
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.carried_no_epoch_time, 1);
            testCase.verifyEqual(report.refused_no_epoch_time, 0);
            testCase.assertNumElements(report.carry, 1);
            testCase.verifyEqual(report.carry.bath_id, ndi.document.idOf(v1));
            testCase.verifyEqual(report.carry.row, 'carry-157');
            testCase.verifyEqual(report.carry.v1_class, 'stimulus_bath');
            testCase.verifyEqual(report.carry.document_ids, {'dose_1', 'form_1'});
            testCase.verifyTrue(startsWith(report.carry.note, '[carry-157] needs_mapping'));
            testCase.verifyEqual(report.anchors_seen, report.anchors_planned + report.refused_total);
        end

        function testAPresentationWithNoTimeOnItsClockIsListedForTheCarry(testCase)
            [structs, idx] = batch();
            v1 = struct('document_class', struct('class_name', 'stimulus_presentation'), ...
                'base', struct('id', 'manip_1', 'session_id', 'sess'), ...
                'epochid', struct('epochid', 't00001'));
            rows = row('sess_time', 't00001', 'dev_global_time', {'manip_1'}, v1);
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.carried_no_epoch_time, 1);
            testCase.verifyEqual(report.refused_no_epoch_time, 0);
            testCase.assertNumElements(report.carry, 1);
            testCase.verifyEqual(report.carry.row, 'carry-196');
            testCase.verifyEqual(report.carry.v1_class, 'stimulus_presentation');
            testCase.verifyEqual(report.carry.bath_id, 'manip_1');
            testCase.verifyTrue(startsWith(report.carry.note, '[carry-196] needs_mapping'));
        end

        function testARowWithNoV1DocumentStaysOnTheSession(testCase)
            [structs, idx] = batch();
            rows = row('sess_time', 't00001', 'dev_global_time', {'manip_1'}, []);
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.verifyEmpty(plan);
            testCase.verifyEmpty(report.carry);
            testCase.verifyEqual(report.refused_no_epoch_time, 1);
            testCase.verifyEqual(report.refused_total, 1);
        end

        function testTheRefusalsAreCounted(testCase)
            [structs, idx] = batch();
            rows = [row('sess_time', '', 'dev_local_time', {'dose_1'}, []), ...
                row('sess_time', 't00009', 'dev_local_time', {'dose_1'}, []), ...
                row('sess_time', 't00001', 'no_time', {'dose_1'}, []), ...
                row('sess_time', 't00001', 'inherited', {'dose_1'}, []), ...
                row('sess_time', 't00001', 'some_clock', {'dose_1'}, [])];
            noSession = row('sess_time', 't00001', 'dev_local_time', {'dose_1'}, []);
            noSession.session_id = '';
            rows(end+1) = noSession;
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.refused_no_epoch_string, 1);
            testCase.verifyEqual(report.refused_no_epoch_document, 1);
            testCase.verifyEqual(report.refused_clock_no_time, 1);
            testCase.verifyEqual(report.refused_clock_inherited, 1);
            testCase.verifyEqual(report.refused_clock_unknown, 1);
            testCase.verifyEqual(report.refused_no_session_id, 1);
            testCase.verifyEqual(report.refused_total, 6);
        end

        function testTodaysShapeAnchorIsNotRepointed(testCase)
            % a row whose anchor is today's relative_time_reference is moved,
            % as before, not re-pointed
            [structs, idx] = batch();
            old = struct('document_class', struct('class_name', 'relative_time_reference'), ...
                'base', struct('id', 'old_anchor', 'session_id', 'sess'), ...
                'depends_on', struct('name', 'referent_id', 'value', 'sessdoc'), ...
                'relative_time_reference', struct('value', struct('relation', ...
                struct('node', 'time:intervalDuring', 'name', 'intervalDuring'))));
            structs{end+1} = old;
            rows = row('old_anchor', 't00001', 'dev_local_time', {'dose_1'}, []);
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.assertNumElements(plan, 1);
            testCase.verifyEqual(plan.source_id, 'old_anchor');
            testCase.verifyEqual(report.repointed_documents, 0);
        end

        function testOnsetsBecomeOffsetsFromTheEpochTimesStart(testCase)
            % [many onsets are data]: epoch t0 = 5, onsets 6, 7 -> 1, 2
            [structs, idx] = onsetBatch(5, true);
            rows = row('sess_time', 't00001', 'dev_local_time', {'manip_1'}, []);
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.assertNumElements(plan, 1);
            testCase.verifyEqual(ndi.vintage.edgeTargets(plan.body, 'time_reference_id'), {'t_dev'});
            testCase.verifyEqual(covariateNumbers(plan.body, 'EMPTY:0000368'), [1 2]);
            testCase.verifyEqual(covariateNumbers(plan.body, 'EMPTY:0000369'), [1.5 2.5]);
            % a covariate that is not a time is not touched
            ctl = covariateByName(plan.body, 'control condition');
            testCase.verifyEqual(logical(ctl.logical(:)'), [false true]);
            o = report.onsets;
            testCase.verifyEqual(o.documents_with_onset_covariates, 1);
            testCase.verifyEqual(o.shifted, 1);
            testCase.verifyEqual(o.shifted_ids, {'manip_1'});
            verifyOnsetsAddUp(testCase, o);
            % the source struct is not changed
            testCase.verifyEqual(covariateNumbers(structs{end}, 'EMPTY:0000368'), [6 7]);
        end

        function testAStartOfZeroLeavesTheOnsetsAsTheyAre(testCase)
            % t0 = 0: the onsets are already offsets from the start
            [structs, idx] = onsetBatch(0, false);
            rows = row('sess_time', 't00001', 'dev_local_time', {'manip_1'}, []);
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.assertNumElements(plan, 1);
            testCase.verifyEqual(ndi.vintage.edgeTargets(plan.body, 'time_reference_id'), {'t_dev'});
            testCase.verifyEqual(covariateNumbers(plan.body, 'EMPTY:0000368'), [6 7]);
            testCase.verifyEqual(covariateNumbers(plan.body, 'EMPTY:0000369'), [6.5 7.5]);
            testCase.verifyEqual(report.onsets.start_zero, 1);
            testCase.verifyEqual(report.onsets.shifted, 0);
            verifyOnsetsAddUp(testCase, report.onsets);
        end

        function testOnsetsOnADateClockTimeAreLeftAndCounted(testCase)
            % a date start: not converted here (Proposed, not decided)
            [structs, idx] = onsetBatch(5, true);
            rows = row('sess_time', 't00001', 'approx_utc', {'manip_1'}, []);
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.assertNumElements(plan, 1);
            testCase.verifyEqual(ndi.vintage.edgeTargets(plan.body, 'time_reference_id'), {'t_utc5'});
            testCase.verifyEqual(covariateNumbers(plan.body, 'EMPTY:0000368'), [6 7]);
            testCase.verifyEqual(report.onsets.unshifted_date_clock, 1);
            testCase.verifyEqual(report.onsets.shifted, 0);
            verifyOnsetsAddUp(testCase, report.onsets);
        end

        function testOnsetsOnTheEpochsDuringTimeAreLeftAndCounted(testCase)
            % no clock: the epoch's "during" time, which has no start
            [structs, idx] = onsetBatch(5, true);
            rows = row('sess_time', 't00001', '', {'manip_1'}, []);
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.assertNumElements(plan, 1);
            testCase.verifyEqual(ndi.vintage.edgeTargets(plan.body, 'time_reference_id'), {'t_during'});
            testCase.verifyEqual(covariateNumbers(plan.body, 'EMPTY:0000368'), [6 7]);
            testCase.verifyEqual(report.onsets.unshifted_no_start, 1);
            verifyOnsetsAddUp(testCase, report.onsets);
        end

        function testOnsetsOfACarriedPresentationAreLeftAndCounted(testCase)
            [structs, idx] = onsetBatch(5, true);
            v1 = struct('document_class', struct('class_name', 'stimulus_presentation'), ...
                'base', struct('id', 'manip_1', 'session_id', 'sess'), ...
                'epochid', struct('epochid', 't00001'));
            rows = row('sess_time', 't00001', 'dev_global_time', {'manip_1'}, v1);
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.carried_no_epoch_time, 1);
            testCase.verifyEqual(report.onsets.unshifted_carried, 1);
            testCase.verifyEqual(report.onsets.shifted, 0);
            verifyOnsetsAddUp(testCase, report.onsets);
        end

        function testOnsetsOfARefusedRowAreLeftAndCounted(testCase)
            [structs, idx] = onsetBatch(5, true);
            rows = row('sess_time', 't00009', 'dev_local_time', {'manip_1'}, []);
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.refused_no_epoch_document, 1);
            testCase.verifyEqual(report.onsets.unshifted_refused, 1);
            verifyOnsetsAddUp(testCase, report.onsets);
        end

        function testTheEpochTimeLookupsAreCounted(testCase)
            % VH-Lab/NDI-matlab#1446: every row that reaches the lookup is
            % counted as found, not found (none) or not found (more than
            % one), and listed for ndi.migrate.internal.epochTimeRecheck
            [structs, idx] = batch();
            structs{end+1} = time('t_dev2', 'ep_1', struct('start', struct('seconds', 0), ...
                'end', struct('seconds', 9)), {'origin_id', 'ep_1'; 'clock_owner_id', 'dev_2'}, ...
                struct('node', 'RO:0002092', 'name', 'happens during'), []);
            rows = [row('sess_time', 't00001', 'approx_utc', {'dose_1'}, []), ...
                row('sess_time', 't00001', 'utc', {'form_1'}, []), ...
                row('sess_time', 't00001', 'dev_local_time', {'manip_1'}, []), ...
                row('sess_time', 't00009', 'utc', {'manip_1'}, [])];
            [~, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            % the fourth row stops before the lookup (no epoch document)
            testCase.verifyEqual(report.epoch_time_lookups, 3);
            testCase.verifyEqual(report.epoch_time_found, 1);
            testCase.verifyEqual(report.epoch_time_not_found_none, 1);
            testCase.verifyEqual(report.epoch_time_not_found_many, 1);
            testCase.verifyEqual(report.epoch_time_lookups, report.epoch_time_found ...
                + report.epoch_time_not_found_none + report.epoch_time_not_found_many);
            lr = report.epoch_time_lookup_rows;
            testCase.assertNumElements(lr, 3);
            testCase.verifyEqual({lr.found_id}, {'t_utc5', '', ''});
            testCase.verifyEqual([lr.hits], [1 0 2]);
            testCase.verifyEqual({lr.epoch_document_id}, {'ep_1', 'ep_1', 'ep_1'});
        end

        function testARecheckSeesTimesWrittenAfterTheFold(testCase)
            % VH-Lab/NDI-matlab#1446: the same lookups on the batch as it is
            % later: a missed time written since is found, a found time with
            % a second one on its clock is now more than one
            [structs, idx] = batch();
            rows = [row('sess_time', 't00001', 'utc', {'form_1'}, []), ...
                row('sess_time', 't00001', 'dev_local_time', {'manip_1'}, []), ...
                row('sess_time', 't00001', 'approx_utc', {'dose_1'}, [])];
            [~, report] = ndi.migrate.internal.epochAnchorFold(structs, idx, rows);
            testCase.verifyEqual(report.epoch_time_not_found_none, 1);
            testCase.verifyEqual(report.epoch_time_found, 2);
            % nothing written since: nothing changes
            r0 = ndi.migrate.internal.epochTimeRecheck(structs, report.epoch_time_lookup_rows);
            testCase.verifyEqual([r0.lookups r0.missed r0.missed_now_found r0.found r0.found_same], ...
                [3 1 0 2 2]);
            testCase.verifyEmpty(r0.changed_rows);
            dur = struct('node', 'RO:0002092', 'name', 'happens during');
            later = [structs, {time('t_utc', 'ep_1', struct('start', struct('datetime', ...
                '2021-07-23T16:28:23.123456Z'), 'end', struct('datetime', ...
                '2021-07-23T16:29:23.123456Z')), {}, dur, []), ...
                time('t_dev2', 'ep_1', struct('start', struct('seconds', 0), ...
                'end', struct('seconds', 9)), {'origin_id', 'ep_1'; 'clock_owner_id', 'dev_2'}, dur, [])}];
            r = ndi.migrate.internal.epochTimeRecheck(later, report.epoch_time_lookup_rows);
            testCase.verifyEqual(r.lookups, 3);
            testCase.verifyEqual(r.missed, 1);
            testCase.verifyEqual(r.missed_now_found, 1);
            testCase.verifyEqual(r.missed_still_missed, 0);
            testCase.verifyEqual(r.found, 2);
            testCase.verifyEqual(r.found_same, 1);
            testCase.verifyEqual(r.found_now_many, 1);
            testCase.verifyEqual(r.found_now_other + r.found_now_none, 0);
            testCase.assertNumElements(r.changed_rows, 2);
            testCase.verifyEqual({r.changed_rows.now_id}, {'t_utc', ''});
            testCase.verifyEqual([r.changed_rows.now_hits], [1 2]);
        end

        function testOnsetsNoRowReachesAreCountedAsNotRepointed(testCase)
            [structs, idx] = onsetBatch(5, true);
            [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, idx);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.onsets.documents_with_onset_covariates, 1);
            testCase.verifyEqual(report.onsets.unshifted_not_repointed, 1);
            verifyOnsetsAddUp(testCase, report.onsets);
        end
    end
end

% =====================================================================

function [structs, idx] = onsetBatch(t0, asCell)
% batch() with the epoch's device-clock time starting at T0, and manip_1 a
% presentation's manipulation whose onset / offset covariates are v1's raw
% readings (6, 7 and 6.5, 7.5), as stimulusPresentationToItem writes them.
% ASCELL: the covariates as a cell (a control covariate beside them, the
% shape jsondecode gives for mixed entries), else a struct array.
[structs, idx] = batch();
for k = 1:numel(structs)
    if strcmp(ndi.document.idOf(structs{k}), 't_dev')
        structs{k}.value.start.seconds = t0;
        structs{k}.value.('end').seconds = t0 + 9;
    end
end
on = struct('variable', struct('node', 'EMPTY:0000368', 'name', 'onset time'), ...
    'along', 0, 'numeric', [6 7], 'unit', 'second');
off = struct('variable', struct('node', 'EMPTY:0000369', 'name', 'offset time'), ...
    'along', 0, 'numeric', [6.5 7.5], 'unit', 'second');
m = structs{6};
structs(6) = [];
if asCell
    ctl = struct('variable', struct('node', 'XCO:0000099', 'name', 'control condition'), ...
        'along', 0, 'logical', [false true]);
    m.covariates = {on, off, ctl};
else
    m.covariates = [on, off];
end
structs{end+1} = m;
end

function v = covariateNumbers(b, node)
v = [];
c = b.covariates;
if ~iscell(c); c = num2cell(c); end
for k = 1:numel(c)
    if strcmp(c{k}.variable.node, node)
        v = double(c{k}.numeric(:)');
        return;
    end
end
end

function c = covariateByName(b, name)
c = [];
cs = b.covariates;
if ~iscell(cs); cs = num2cell(cs); end
for k = 1:numel(cs)
    if strcmp(cs{k}.variable.name, name)
        c = cs{k};
        return;
    end
end
end

function verifyOnsetsAddUp(testCase, o)
% the denominator: every document carrying an onset or offset covariate is
% in exactly one bucket
testCase.verifyEqual(o.documents_with_onset_covariates, o.shifted + o.start_zero ...
    + o.unshifted_no_start + o.unshifted_date_clock + o.unshifted_unreadable ...
    + o.unshifted_refused + o.unshifted_carried + o.unshifted_not_repointed ...
    + o.unshifted_refold_reverted);
end

function [structs, idx] = batch()
% the session's shared time, the epoch's times (during, dev_local_time,
% approx utc) and a bath's dose and formulation naming the session's time
dur = struct('node', 'RO:0002092', 'name', 'happens during');
sess = time('sess_time', 'sessdoc', struct(), {}, dur, []);
during = time('t_during', 'ep_1', struct(), {}, dur, []);
dev = time('t_dev', 'ep_1', struct('start', struct('seconds', 0), 'end', struct('seconds', 9)), ...
    {'origin_id', 'ep_1'; 'clock_owner_id', 'dev_1'}, dur, []);
utc5 = time('t_utc5', 'ep_1', struct('start', struct('datetime', '2021-07-23T16:28:23.123456Z'), ...
    'end', struct('datetime', '2021-07-23T16:29:23.123456Z')), {}, dur, 5);
% a manipulation with the dose value kind: `data` (where covariates are
% declared) is in its chain, as the kind's mixins are listed after the
% direction's (did-schema V_eta_entity_composition_plan.md sec. 1)
dose = struct('document_class', struct('class_name', 'manipulation', ...
    'superclasses', struct('class_name', {'interaction', 'statement', ...
    ndi.v2.rootClassName(), 'dose', 'value', 'data'})), ...
    'id', 'dose_1', ...
    'depends_on', [struct('name', 'time_reference_id', 'value', 'sess_time'), ...
    struct('name', 'value_id', 'value', 'form_1'), ...
    struct('name', 'session_id', 'value', 'sess')]);
manip = dose;
manip.id = 'manip_1';
form = struct('document_class', struct('class_name', 'formulation'), ...
    'id', 'form_1', ...
    'depends_on', struct('name', 'session_id', 'value', 'sessdoc'));
structs = {sess, during, dev, utc5, dose, manip, form};
idx = struct('session_id', 'sess', 'local_identifier', 't00001', 'epoch_document_id', 'ep_1');
end

function t = time(id, frame, value, edges, rel, tol)
t = struct();
t.document_class = struct('class_name', 'time_reference');
t.id = id;
dep = struct('name', 'frame_id', 'value', frame);
for k = 1:size(edges, 1)
    dep(end+1) = struct('name', edges{k, 1}, 'value', edges{k, 2}); %#ok<AGROW>
end
dep(end+1) = struct('name', 'session_id', 'value', 'sess');
t.depends_on = dep;
t.origin_relation = rel;
if ~isempty(fieldnames(value)); t.value = value; end
if ~isempty(tol); t.clock_tolerance = struct('seconds', tol); end
end

function r = row(anchorId, epochString, clockName, ids, v1)
r = struct('anchor_id', anchorId, 'session_id', 'sess', 'epoch_string', epochString, ...
    'epoch_clock', clockName, 'document_ids', {ids}, 'v1_body', v1);
end

function v1 = v1Bath()
v1 = struct('document_class', struct('class_name', 'stimulus_bath', 'schema_version', ''), ...
    'base', struct('id', 'bath_v1', 'session_id', 'sess'), ...
    'epochid', struct('epochid', 't00001'));
end
