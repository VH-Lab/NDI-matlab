classdef TestHartleyFrameTimes < matlab.unittest.TestCase
%TESTHARTLEYFRAMETIMES A Hartley calculation's frame-time copy is dropped
%   only where the presentation's file was read and its frame events rebuild
%   it.
%
%   Decided by Jess Haley, 2026-12-12 [hartley frame times rebuilt once the
%   file is readable] (did-schema did_v2_go_forward_class_audit.md), building
%   [calculator gaps closed] (3) and keeping [hartley copies kept while files
%   absent]. Drives ndi.migrate.internal.hartleyFrameTimes on hand-written
%   flat v2 structs (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-15 [no nested v2 governs stored
%   documents]; Waltham-Data-Science/did-schema#569: `id` and the class's
%   fields at the top level, the session a `session_id` edge): a
%   receptive_field_calculation whose method
%   holds the frame times as DID-matlab's hartley_calc writes them (variable
%   EMPTY:0000368 "onset time", the v1 vector as JSON text), and a stimulator
%   event plan as ndi.migrate.local's resolveStimulusPresentations makes it.
%
%   UNVERIFIED when written: no MATLAB where it was written; CI is its first
%   run.

    methods (Test)

        function testARebuiltCopyIsDropped(testCase)
            T = ndi.unittest.migrate.TestHartleyFrameTimes;
            times = [10.0 10.0167 10.0333 10.05];
            [out, rep] = ndi.migrate.internal.hartleyFrameTimes( ...
                {T.calc('rf_1', 'pres_1', times)}, T.plan('pres_1', times), {'pres_1'});
            testCase.verifyEqual(rep.documents_inspected, 1, 'the denominator');
            testCase.verifyEqual(rep.calculations_with_copy, 1);
            testCase.verifyEqual(rep.dropped, 1);
            testCase.verifyEqual(rep.dropped_ids, {'rf_1'});
            m = ndi.v2.blockOf(out{1}, 'interaction', 'method', []);
            vars = arrayfun(@(e) char(e.variable.node), m.parameters, 'UniformOutput', false);
            testCase.verifyFalse(any(strcmp(vars, 'EMPTY:0000368')), 'the copy is gone');
            testCase.verifyTrue(any(strcmp(vars, 'EMPTY:0000999')), 'the other parameter stays');
        end

        function testAFileNotReadKeepsTheCopy(testCase)
            % [hartley copies kept while files absent]: the presentation's
            % events were not written (its file was not read)
            T = ndi.unittest.migrate.TestHartleyFrameTimes;
            times = [10.0 10.0167];
            [out, rep] = ndi.migrate.internal.hartleyFrameTimes( ...
                {T.calc('rf_1', 'pres_1', times)}, T.plan('pres_1', times), {});
            testCase.verifyEqual(rep.dropped, 0);
            testCase.verifyEqual(rep.kept_file_not_read, 1);
            testCase.verifyEqual(out{1}, T.calc('rf_1', 'pres_1', times), 'unchanged');
        end

        function testACopyThatDoesNotMatchIsCarriedWithItsTwinAndBodies(testCase)
            % "a calculation whose rebuild does not match is carried as v1"
            % (carry-212): the pass names the statement pair (hartley_calc's
            % null-probability twin shares every edge) and the bodies they
            % own; ndi.migrate.local swaps them for the v1 source
            T = ndi.unittest.migrate.TestHartleyFrameTimes;
            ft = [10.0 10.0167 10.04];
            twin = T.calc('rf_1p', 'pres_1', ft);
            other = T.calc('rf_2', 'pres_9', ft);
            body = T.body('sb_1', 'rf_1p');
            [out, rep] = ndi.migrate.internal.hartleyFrameTimes( ...
                {T.calc('rf_1', 'pres_1', ft), twin, other, body}, ...
                T.plan('pres_1', [10.0 10.0167 10.0333]), {'pres_1'});
            testCase.verifyEqual(rep.dropped, 0);
            testCase.verifyEqual(rep.mismatch, 2, 'the statement and its twin');
            testCase.assertNumElements(rep.carry, 1, 'one carry for the pair');
            testCase.verifyEqual(sort(rep.carry(1).calc_ids), {'rf_1', 'rf_1p'});
            testCase.verifyEqual(sort(rep.carry(1).remove_ids), {'rf_1', 'rf_1p', 'sb_1'});
            testCase.verifyEqual(out{1}, T.calc('rf_1', 'pres_1', ft), 'unchanged here');
        end
    end

    methods (Static)
        function s = calc(id, presentationId, frameTimes)
            s = struct();
            s.document_class = struct('class_name', 'receptive_field_calculation', ...
                'superclasses', struct('class_name', {'calculation', 'interaction', 'statement'}));
            s.id = id;
            s.depends_on = [struct('name', 'entity_id', 'value', 'el_1'), ...
                struct('name', 'input_id', 'value', presentationId), ...
                struct('name', 'session_id', 'value', 'sess')];
            p1 = struct('variable', struct('node', 'EMPTY:0000368', 'name', 'onset time'), ...
                'text', jsonencode(frameTimes(:)'));
            p2 = struct('variable', struct('node', 'EMPTY:0000999', 'name', 'X sample'), ...
                'text', '4');
            s.method = struct('term', struct('node', 'EDAM:operation_2945', ...
                'name', 'Data analysis'), 'parameters', [p1, p2]);
        end

        function b = body(id, ownerId)
            b = struct();
            b.document_class = struct('class_name', 'sampled_body');
            b.id = id;
            b.depends_on = struct('name', {'owner_id', 'session_id'}, 'value', {ownerId, 'sess'});
        end

        function p = plan(presentationId, frameTimes)
            % channel 1 (display frames) and channel 2 (refresh), as
            % stimulusPresentationToItem's stimulusEventPlan reports them
            ch = struct('channel', {1, 2}, 'variable', {'display frame time', ...
                'display refresh time'}, 'times', {frameTimes(:)', frameTimes(:)' + 0.001}, ...
                'trials', {zeros(1, numel(frameTimes)), zeros(1, numel(frameTimes))});
            p = struct('presentation_id', presentationId, 'session_id', 'sess', ...
                'datestamp', '', 'raw_onsets', frameTimes(1), 'channels', ch);
        end
    end
end
