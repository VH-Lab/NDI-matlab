classdef TestRecordingAttribution < matlab.unittest.TestCase
%TESTRECORDINGATTRIBUTION ndi.migrate.internal.recordingAttribution, over structs.
%
%   The resolver is pure struct logic -- no converter, no schema, no database --
%   so it is tested directly, in milliseconds, rather than only through the PRED
%   corpus. The corpus test proves it runs on real documents; this one proves it
%   REFUSES correctly, which a corpus that happens to contain no ambiguous probe
%   can never show.
%
%   THE FIXTURES ARE BUILT FROM THE TWO EMITTERS' OWN SHAPES, not from the
%   resolver's expectations:
%       element   private/jRecordingObservation.m:211-212
%                 subject_id = the SPECIMEN, instrument_id = the electrode
%       pyraview  migrators_j/pyraview.m
%                 subject_id = element_id (the probe-as-subject), NO instrument
%   A fixture written from the resolver would agree with the resolver about
%   everything including its mistakes.

    methods (Static)
        function b = donor(probeId, specimenId, varNode)
            %DONOR element's shape: an observation that names both.
            if nargin < 3
                varNode = 'NDIC:voltage';
            end
            b = struct();
            b.document_class = struct('class_name', 'voltage_observation', ...
                'class_version', '1.0.0');
            b.depends_on = [ ...
                struct('name', 'subject_id',       'value', specimenId), ...
                struct('name', 'instrument_id',    'value', probeId), ...
                struct('name', 'time_reference_1', 'value', 'tr-1')];
            b.base = struct('id', ['donor-' probeId], 'session_id', 's1', ...
                'name', 'migrated_recording_observation');
            b.subject_statement = struct('variable', ...
                struct('node', varNode, 'name', 'voltage'), ...
                'storage_mode', 'body');
        end

        function b = candidate(probeId, id, varNode)
            %CANDIDATE pyraview's shape: subject is the probe, no instrument.
            if nargin < 2
                id = 'cand-1';
            end
            if nargin < 3
                varNode = '';       % pyraview writes a LABEL, not a term
            end
            b = struct();
            b.document_class = struct('class_name', 'voltage_observation', ...
                'class_version', '1.0.0');
            b.depends_on = [ ...
                struct('name', 'subject_id',       'value', probeId), ...
                struct('name', 'time_reference_1', 'value', 'tr-1')];
            b.base = struct('id', id, 'session_id', 's1', ...
                'name', 'migrated_signal');
            b.subject_statement = struct('variable', ...
                struct('node', varNode, 'name', 'ctx_1'), ...
                'storage_mode', 'body');
        end
    end

    methods (Static)
        function b = probeLocation(probeId, id)
            %PROBELOCATION DID-matlab +migrators_j/probe_location.m's shape on
            %   did-schema #88: an `observation` with value kind `term` about
            %   the probe (entity_id = probe_id), variable NCIT:C13717
            %   "Anatomic Site", the atlas term its value, NO instrument.
            if nargin < 2
                id = 'loc-1';
            end
            sc = {'interaction', 'statement', 'base', 'term', 'value', 'data'};
            b = struct();
            b.document_class = struct('class_name', 'observation', ...
                'class_version', '1.0.0', 'superclasses', ...
                struct('class_name', sc, 'class_version', '1.0.0'));
            b.depends_on = [ ...
                struct('name', 'entity_id',         'value', probeId), ...
                struct('name', 'time_reference_id', 'value', 'tr-1')];
            b.base = struct('id', id, 'session_id', 's1');
            b.statement = struct('variable', ...
                struct('node', 'NCIT:C13717', 'name', 'Anatomic Site'));
            b.term = struct('value', ...
                struct('node', 'UBERON:0001880', 'name', 'bed nucleus of stria terminalis'));
        end

        function b = as88(b)
            %AS88 The same observation in did-schema #88's spelling: the
            %   `observation` direction + the `voltage` kind, `entity_id`,
            %   `time_reference_id`, the variable on the `statement` block.
            sc = {'interaction', 'statement', 'base', 'voltage', 'value', 'data'};
            b.document_class = struct('class_name', 'observation', ...
                'class_version', '1.0.0', 'superclasses', ...
                struct('class_name', sc, 'class_version', '1.0.0'));
            for k = 1:numel(b.depends_on)
                switch b.depends_on(k).name
                    case 'subject_id'
                        b.depends_on(k).name = 'entity_id';
                    case 'time_reference_1'
                        b.depends_on(k).name = 'time_reference_id';
                end
            end
            b.statement = struct('variable', b.subject_statement.variable);
            b = rmfield(b, 'subject_statement');
        end
    end

    methods (Test)

        function aProbeLocationStaysAboutTheProbe(testCase)
            % Jess Haley, 2026-11-26 ("Yes": limit recordingAttribution to
            % recording observations; a probe's location observation stays
            % about the probe). A probe_location term observation has no
            % instrument, and the probe has both a v1 subject (adapted
            % 2026-11-30 from its `observes` relation, for [no observes
            % relation in v2]) and a recording-observation donor naming its
            % specimen: it is still NOT re-attributed, and it is counted as
            % skipped, by value kind.
            loc = testCase.probeLocation('probe-1');
            structs = {loc, ...
                       testCase.as88(testCase.donor('probe-1', 'mouse-7'))};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs, ...
                'ElementSubjects', subjectsOf('probe-1', 'mouse-7'));
            testCase.verifyEmpty(plan);
            testCase.verifyFalse(report.changed);
            testCase.verifyEqual(report.observations, 2);
            testCase.verifyEqual(report.donors, 1);
            testCase.verifyEqual(report.without_instrument, 1);
            testCase.verifyEqual(report.candidates, 0);
            testCase.verifyEqual(report.attributed, 0);
            testCase.verifyEqual(report.skipped_not_a_recording, 1);
            testCase.verifyEqual(report.skipped_not_a_recording_by_kind, ...
                struct('term', 1));
            % the input is untouched: still about the probe, no instrument
            testCase.verifyEqual(dep(structs{1}, 'entity_id'), 'probe-1');
            testCase.verifyEmpty(dep(structs{1}, 'instrument_id'));
        end

        function aRecordingBesideAProbeLocationIsStillAttributed(testCase)
            % PRED's case with a probe location beside it: the pyraview
            % recording (value kind voltage) about the probe is attributed to
            % the specimen through the element's v1 subject (was its
            % `observes`, before [no observes relation in v2]); the probe's
            % location is not, and stays about the probe.
            structs = {testCase.as88(testCase.candidate('probe-1', 'pyr-1')), ...
                       testCase.probeLocation('probe-1', 'loc-1')};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs, ...
                'ElementSubjects', subjectsOf('probe-1', 'mouse-7'));
            testCase.verifyEqual(report.observations, 2);
            testCase.verifyEqual(report.without_instrument, 2);
            testCase.verifyEqual(report.candidates, 1);
            testCase.verifyEqual(report.skipped_not_a_recording, 1);
            testCase.verifyEqual(report.attributed, 1);
            testCase.verifyEqual(report.attributed_via_element_subject, 1);
            testCase.verifyEqual(numel(plan), 1);
            testCase.verifyEqual(plan(1).source_id, 'pyr-1');
            testCase.verifyEqual(dep(plan(1).body, 'entity_id'), 'mouse-7');
            testCase.verifyEqual(dep(plan(1).body, 'instrument_id'), 'probe-1');
        end

        function everyRecordingKindIsACandidateAndNothingElse(testCase)
            % each recording value kind, with no instrument, is a candidate;
            % a kind outside the list (term, text, mass) is skipped
            kinds = {'voltage', 'current', 'time', 'acceleration', ...
                     'temperature', 'intensity', 'term', 'text', 'mass'};
            structs = {};
            for k = 1:numel(kinds)
                b = testCase.as88(testCase.candidate('probe-1', ['c-' kinds{k}]));
                b.document_class.superclasses(4).class_name = kinds{k};
                structs{end+1} = b; %#ok<AGROW>
            end
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs, ...
                'ElementSubjects', subjectsOf('probe-1', 'mouse-7'));
            testCase.verifyEqual(report.without_instrument, 9);
            testCase.verifyEqual(report.candidates, 6);
            testCase.verifyEqual(report.attributed, 6);
            testCase.verifyEqual(report.skipped_not_a_recording, 3);
            testCase.verifyEqual(report.skipped_not_a_recording_by_kind, ...
                struct('term', 1, 'text', 1, 'mass', 1));
            testCase.verifyEqual(sort({plan.source_id}), ...
                sort(strcat('c-', kinds(1:6))));
        end

        function aUnitsSpikeTimesAreNotARecording(testCase)
            % [probe subject read from recordings only] (Jess Haley,
            % 2026-11-30): one definition of a recording observation for
            % this step and the readers (ndi.migrate.internal.recordingObservation).
            % A sorted unit's spike train is of value kind `time`, a
            % recording kind, with variable GO:0001508 "action potential".
            % INVERTED 2026-11-30 by [spike times share one variable, the
            % subject decides] (Jess Haley, same document): it asserted the
            % VARIABLE alone made the observation the unit's (its spike
            % train was about the probe). Now its SUBJECT does: about a
            % sorted unit (a `cell` in the batch) it is skipped (by_kind
            % spike_times); the same variable about the probe (no unit) is a
            % probe's spike-time recording, a candidate. The control: a
            % `time` observation with another variable is still a candidate.
            st = testCase.as88(testCase.candidate('unit-1', 'st-1'));
            st.document_class.superclasses(4).class_name = 'time';
            st.statement.variable = struct('node', 'GO:0001508', 'name', 'action potential');
            pst = testCase.as88(testCase.candidate('probe-1', 'st-2'));
            pst.document_class.superclasses(4).class_name = 'time';
            pst.statement.variable = struct('node', 'GO:0001508', 'name', 'action potential');
            ev = testCase.as88(testCase.candidate('probe-1', 'ev-1'));
            ev.document_class.superclasses(4).class_name = 'time';
            [plan, report] = ndi.migrate.internal.recordingAttribution( ...
                {unitEntity('unit-1', 'CL:0000000', 'cell'), st, pst, ev}, ...
                'ElementSubjects', subjectsOf('probe-1', 'mouse-7'));
            testCase.verifyEqual(report.without_instrument, 3);
            testCase.verifyEqual(report.candidates, 2);
            testCase.verifyEqual(report.skipped_not_a_recording, 1);
            testCase.verifyEqual(report.skipped_not_a_recording_by_kind, ...
                struct('spike_times', 1));
            testCase.verifyEqual(sort({plan.source_id}), {'ev-1', 'st-2'});
            testCase.verifyEqual(report.spike_variable_observations, 2);
            testCase.verifyEqual(report.spike_variable_unit_subject, 1);
            testCase.verifyEqual(report.spike_variable_other_subject, 1);
        end

        function aMultiUnitsSpikeTimesAreNotARecording(testCase)
            % a sorted multi-unit is a Group ([sorter labels map]): its
            % train is skipped as a cell's is
            st = testCase.as88(testCase.candidate('mu-1', 'st-1'));
            st.document_class.superclasses(4).class_name = 'time';
            st.statement.variable = struct('node', 'GO:0001508', 'name', 'action potential');
            [plan, report] = ndi.migrate.internal.recordingAttribution( ...
                {unitEntity('mu-1', 'NCIT:C43359', 'Group'), st}, ...
                'ElementSubjects', subjectsOf('probe-1', 'mouse-7'));
            testCase.verifyEqual(report.candidates, 0);
            testCase.verifyEqual(report.skipped_not_a_recording_by_kind, ...
                struct('spike_times', 1));
            testCase.verifyEmpty(plan);
        end

        function aProbesSpikeTimeRecordingIsADonor(testCase)
            % [spike times share one variable, the subject decides]: the v1
            % probe-map `spikes` row's observation (GO:0001508, value kind
            % time, about the animal, the probe as instrument; DID-matlab
            % resolveEpochProbemap) still counts as a recording for
            % attribution: the probe's pyraview takes the animal from it.
            % The control: with no donor the pyraview is refused.
            d = testCase.as88(testCase.donor('probe-1', 'mouse-7'));
            d.document_class.superclasses(4).class_name = 'time';
            d.statement.variable = struct('node', 'GO:0001508', 'name', 'action potential');
            c = testCase.as88(testCase.candidate('probe-1', 'pv-1'));
            [plan, report] = ndi.migrate.internal.recordingAttribution({d, c});
            testCase.verifyEqual(report.donors, 1);
            testCase.verifyEqual(report.candidates, 1);
            testCase.verifyEqual(report.attributed, 1);
            testCase.verifyEqual(report.spike_variable_observations, 1);
            testCase.verifyEqual(report.spike_variable_other_subject, 1);
            testCase.assertNumElements(plan, 1);
            testCase.verifyEqual(plan.specimen_id, 'mouse-7');
            [~, report] = ndi.migrate.internal.recordingAttribution({c});
            testCase.verifyEqual(report.refused_no_donor, 1);
            testCase.verifyEqual(report.attributed, 0);
        end

        function aSpikeTrainOnlyProbeGetsNoDonor(testCase)
            % Decided by Jess Haley, 2026-11-30 [attribution donors are
            % recordings] (did-schema
            % docs/plans/did_v2_go_forward_class_audit.md): a probe is paired
            % with a subject only through recording observations
            % (ndi.migrate.internal.recordingObservation). A unit's
            % spike-train observation (value kind `time`, variable
            % GO:0001508, about the unit) naming the probe as instrument is
            % not a donor: the pyraview recording about the probe is refused
            % (no donor), not re-attributed to the unit.
            % The unit is in the batch, as a migrated batch always holds it
            % (a `cell` entity, DID-matlab +migrators_j/element.m): under
            % [spike times share one variable, the subject decides] (Jess
            % Haley, 2026-11-30) the train is a unit's because its subject
            % is a sorted unit, not by its variable alone.
            st = spikeTrain(testCase, 'probe-1', 'unit-1');
            structs = {st, testCase.as88(testCase.candidate('probe-1', 'pyr-1')), ...
                       unitEntity('unit-1', 'CL:0000000', 'cell')};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEmpty(plan, 'a unit''s spike train donated a subject');
            testCase.verifyEqual(report.observations, 2);
            testCase.verifyEqual(report.donors, 0);
            testCase.verifyEqual(report.donors_not_a_recording, 1);
            testCase.verifyEqual(report.donors_not_a_recording_by_kind, ...
                struct('spike_times', 1));
            testCase.verifyEqual(report.candidates, 1);
            testCase.verifyEqual(report.refused_no_donor, 1);
            testCase.verifyEqual(report.attributed, 0);
            % with the element's v1 subject, that is the donor, not the unit
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs, ...
                'ElementSubjects', subjectsOf('probe-1', 'mouse-7'));
            testCase.verifyEqual(report.attributed_via_element_subject, 1);
            testCase.verifyEqual(dep(plan(1).body, 'entity_id'), 'mouse-7');
        end

        function aRecordingDonatesBesideASpikeTrain(testCase)
            % the control for aSpikeTrainOnlyProbeGetsNoDonor: a recording
            % observation (voltage, about the animal, the probe its
            % instrument) donates; the unit's spike train beside it makes the
            % probe neither ambiguous nor the unit's (the unit is in the
            % batch, as in aSpikeTrainOnlyProbeGetsNoDonor)
            structs = {spikeTrain(testCase, 'probe-1', 'unit-1'), ...
                       testCase.as88(testCase.donor('probe-1', 'mouse-7')), ...
                       testCase.as88(testCase.candidate('probe-1', 'pyr-1')), ...
                       unitEntity('unit-1', 'CL:0000000', 'cell')};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEqual(report.donors, 1);
            testCase.verifyEqual(report.donors_not_a_recording, 1);
            testCase.verifyEqual(report.refused_ambiguous_probe, 0);
            testCase.verifyEqual(report.attributed, 1);
            testCase.verifyEqual(report.attributed_via_element_subject, 0);
            testCase.verifyEqual(dep(plan(1).body, 'entity_id'), 'mouse-7');
            testCase.verifyEqual(dep(plan(1).body, 'instrument_id'), 'probe-1');
            % and the recording alone donates the same
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs(2:3));
            testCase.verifyEqual(report.donors, 1);
            testCase.verifyEqual(report.donors_not_a_recording, 0);
            testCase.verifyEqual(dep(plan(1).body, 'entity_id'), 'mouse-7');
        end

        function theRecordingKindsAreDIDMatlabs(testCase)
            % the list is not this file's: it is the `kinds` DID-matlab's
            % isRecordingObservation reads in did2.convert.epochMint and
            % did2.convert.resolveEpochProbemap (the mixins jRecordingModality
            % and localModality emit). Read from their source, so the lists
            % cannot drift.
            [~, report] = ndi.migrate.internal.recordingAttribution({});
            for f = {'did2.convert.epochMint', 'did2.convert.resolveEpochProbemap'}
                file = which(f{1});
                testCase.assertNotEmpty(file, [f{1} ' is not on the path']);
                text = fileread(file);
                tok = regexp(text, '\nkinds = \{([^}]*)\};', 'tokens');
                testCase.assertNotEmpty(tok, ['no `kinds = {...};` in ' f{1}]);
                for t = 1:numel(tok)
                    theirs = regexp(tok{t}{1}, '''([^'']*)''', 'tokens');
                    theirs = cellfun(@(c) c{1}, theirs, 'UniformOutput', false);
                    testCase.verifyEqual(sort(report.recording_value_kinds), ...
                        sort(theirs), ['the recording value kinds differ from ' f{1}]);
                end
            end
        end

        function aStimulatorsEventsStayAboutTheStimulator(testCase)
            % [presentation setup and events placed] (b) (Jess Haley,
            % 2026-12-11): a stimulator's event channels are observations
            % ABOUT the stimulator ("display frame time" EMPTY:0000581,
            % "display refresh time" EMPTY:0000582; value kind `time`, no
            % instrument), not recordings: with the stimulator's v1 subject
            % known they are still not moved onto the animal (NDI-matlab
            % #1518, V_eta end-to-end at a6ef3966). The control: a `time`
            % observation with another variable about the same element is
            % still a candidate, attributed through the v1 subject.
            fr = testCase.as88(testCase.candidate('stim-1', 'ev-frame'));
            fr.document_class.superclasses(4).class_name = 'time';
            fr.statement.variable = struct('node', 'EMPTY:0000581', 'name', 'display frame time');
            rf = testCase.as88(testCase.candidate('stim-1', 'ev-refresh'));
            rf.document_class.superclasses(4).class_name = 'time';
            rf.statement.variable = struct('node', 'EMPTY:0000582', 'name', 'display refresh time');
            ctl = testCase.as88(testCase.candidate('stim-1', 'ev-other'));
            ctl.document_class.superclasses(4).class_name = 'time';
            [plan, report] = ndi.migrate.internal.recordingAttribution({fr, rf, ctl}, ...
                'ElementSubjects', subjectsOf('stim-1', 'mouse-7'));
            testCase.verifyEqual(report.without_instrument, 3);
            testCase.verifyEqual(report.candidates, 1);
            testCase.verifyEqual(report.skipped_not_a_recording, 2);
            testCase.verifyEqual(report.skipped_not_a_recording_by_kind, ...
                struct('stimulator_events', 2));
            testCase.verifyEqual({plan.source_id}, {'ev-other'});
            R = ndi.migrate.internal.recordingObservation;
            testCase.verifyTrue(R.isStimulatorEvents(fr));
            testCase.verifyTrue(R.isStimulatorEvents(rf));
            testCase.verifyFalse(R.isStimulatorEvents(ctl));
        end

        function withoutEpochFilesTheElementsV1SubjectIsTheDonor(testCase)
            % Decided by Jess Haley, 2026-10-21 [preview attribution without
            % epoch files]: no per-epoch recording observation exists (PRED
            % carries no epoch files), so the element gives the specimen.
            % INVERTED 2026-11-27 for [no observes relation in v2] (Jess
            % Haley, 2026-11-26, did-schema did_v2_standing_wiring_plan.md):
            % the element's v1 `subject_id` is read directly, not its
            % `observes` relation (v2 has none). The control: an `observes`
            % relation alone gives no specimen.
            structs = {testCase.as88(testCase.candidate('probe-1'))};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs, ...
                'ElementSubjects', subjectsOf('probe-1', 'mouse-7'));
            testCase.verifyEqual(report.element_subjects, 1);
            testCase.verifyEqual(report.attributed, 1);
            testCase.verifyEqual(report.attributed_via_element_subject, 1);
            testCase.verifyEqual(report.refused_no_donor, 0);
            testCase.verifyTrue(plan(1).via_element_subject);
            testCase.verifyEqual(dep(plan(1).body, 'entity_id'), 'mouse-7');
            testCase.verifyEqual(dep(plan(1).body, 'instrument_id'), 'probe-1');
            % the control: the relation is not read
            [plan, report] = ndi.migrate.internal.recordingAttribution( ...
                [structs, {observes('probe-1', 'mouse-7')}]);
            testCase.verifyEmpty(plan, 'an `observes` relation was read as the donor');
            testCase.verifyEqual(report.refused_no_donor, 1);
        end

        function aRecordingObservationDonorWinsOverTheV1Subject(testCase)
            % the per-epoch observation, when there is one, decides
            structs = {testCase.as88(testCase.donor('probe-1', 'mouse-7')), ...
                       testCase.as88(testCase.candidate('probe-1'))};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs, ...
                'ElementSubjects', subjectsOf('probe-1', 'mouse-9'));
            testCase.verifyEqual(report.attributed, 1);
            testCase.verifyEqual(report.attributed_via_element_subject, 0);
            testCase.verifyEqual(dep(plan(1).body, 'entity_id'), 'mouse-7');
        end

        function aProbeWithNoDonorAndNoV1SubjectIsStillRefused(testCase)
            % (a v1 id with two subjects is not in the map:
            % ndi.migrate.internal.v1ElementSubjects; it was
            % aProbeObservingTwoSpecimensIsRefused, refused_ambiguous_observes)
            structs = {testCase.as88(testCase.candidate('probe-1'))};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs, ...
                'ElementSubjects', subjectsOf('probe-2', 'mouse-7'));
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.refused_no_donor, 1);
        end

        function theEightyEightShapeIsAttributedInItsOwnSpelling(testCase)
            % pass 1 on did-schema #88: the probe moves to instrument_id and
            % the specimen becomes the `entity_id`; no `subject_id` appears
            structs = {testCase.as88(testCase.donor('probe-1', 'mouse-7')), ...
                       testCase.as88(testCase.candidate('probe-1'))};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEqual(report.observations, 2);
            testCase.verifyEqual(report.attributed, 1);
            testCase.verifyEqual(dep(plan(1).body, 'entity_id'), 'mouse-7');
            testCase.verifyEqual(dep(plan(1).body, 'instrument_id'), 'probe-1');
            testCase.verifyEmpty(dep(plan(1).body, 'subject_id'));
            testCase.verifyEqual(dep(plan(1).body, 'time_reference_id'), 'tr-1');
            % INVERTED 2026-10-25 ([generic stage is lossless], Jess Haley):
            % the candidate's own label 'ctx_1' used to be overwritten by the
            % donor's term; it is a v1 value and is kept
            testCase.verifyEqual(plan(1).body.statement.variable.name, 'ctx_1');
            testCase.verifyEqual(report.variable_carried, 0);
        end

        function theDenominatorIsReportedUnconditionally(testCase)
            % Rule 5, and on the EMPTY input too -- "nothing to do" and "this
            % never ran" must not print the same.
            [~, report] = ndi.migrate.internal.recordingAttribution({});
            testCase.verifyEqual(report.documents_inspected, 0);
            testCase.verifyEqual(report.observations, 0);
            testCase.verifyEqual(report.candidates, 0);
            testCase.verifyEqual(report.attributed, 0);
            testCase.verifyEqual(report.without_instrument, 0);
            testCase.verifyEqual(report.skipped_not_a_recording, 0);
            testCase.verifyEqual(report.skipped_not_a_recording_by_kind, struct());
            testCase.verifyEqual(report.donors_not_a_recording, 0);
            testCase.verifyEqual(report.donors_not_a_recording_by_kind, struct());
            testCase.verifyFalse(report.changed);
        end

        function theProbeMovesToInstrumentAndTheSpecimenBecomesTheSubject(testCase)
            structs = {testCase.donor('probe-1', 'mouse-7'), ...
                       testCase.candidate('probe-1')};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEqual(report.observations, 2);
            testCase.verifyEqual(report.donors, 1);
            testCase.verifyEqual(report.candidates, 1);
            testCase.verifyEqual(report.attributed, 1);
            testCase.verifyEqual(numel(plan), 1);
            testCase.verifyEqual(plan(1).specimen_id, 'mouse-7');
            testCase.verifyEqual(plan(1).instrument_id, 'probe-1');
            testCase.verifyEqual(dep(plan(1).body, 'subject_id'), 'mouse-7');
            testCase.verifyEqual(dep(plan(1).body, 'instrument_id'), 'probe-1');
        end

        function theIdIsPreservedSoIncomingEdgesKeepResolving(testCase)
            % base.id PRESERVED is what lets `time_reference_#` and any
            % `derived_from` pointing at this observation survive the swap.
            structs = {testCase.donor('probe-1', 'mouse-7'), ...
                       testCase.candidate('probe-1', 'obs-42')};
            plan = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEqual(plan(1).source_id, 'obs-42');
            testCase.verifyEqual(ndi.document.idOf(plan(1).body), 'obs-42');
        end

        function everythingElseOnTheDocumentIsUntouched(testCase)
            structs = {testCase.donor('probe-1', 'mouse-7'), ...
                       testCase.candidate('probe-1')};
            plan = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEqual(dep(plan(1).body, 'time_reference_1'), 'tr-1');
            testCase.verifyEqual(plan(1).body.subject_statement.storage_mode, ...
                'body');
            testCase.verifyEqual(plan(1).body.base.name, 'migrated_signal');
        end

        function theBodyIsTaggedSoTheConverterShortCircuits(testCase)
            % Without the v2 stamp (schema_version 'did_v2') the caller's v1_to_v2 would try to
            % MIGRATE an already-migrated body instead of validating it.
            structs = {testCase.donor('probe-1', 'mouse-7'), ...
                       testCase.candidate('probe-1')};
            plan = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEqual(plan(1).body.document_class.schema_version, ...
                'did_v2');
        end

        function noDonorMeansREFUSED_notInvented(testCase)
            % THE IMPORTANT REFUSAL. With no signed emitter having attributed
            % this probe, the pass must leave the document alone rather than
            % re-deriving a specimen from somewhere else and disagreeing with
            % the emitter that owns the model.
            structs = {testCase.candidate('probe-unknown')};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.refused_no_donor, 1);
            testCase.verifyEqual(report.attributed, 0);
            testCase.verifyFalse(report.changed);
        end

        function twoSpecimensForOneProbeIsREFUSED_notPickedByOrder(testCase)
            % Should be impossible; if it happens, a refusal with a count is the
            % honest output. Declaration order must never decide a specimen.
            structs = {testCase.donor('probe-1', 'mouse-7'), ...
                       testCase.donor('probe-1', 'mouse-9'), ...
                       testCase.candidate('probe-1')};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.refused_ambiguous_probe, 1);
            testCase.verifyEqual(report.ambiguous_probes, {'probe-1'});
        end

        function anObservationThatAlreadyNamesAnInstrumentIsNotACandidate(testCase)
            % element's own document must pass through untouched -- it is the
            % donor, not a thing to re-attribute.
            structs = {testCase.donor('probe-1', 'mouse-7')};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.donors, 1);
            testCase.verifyEqual(report.candidates, 0);
        end

        function aSubjectlessObservationIsREFUSED(testCase)
            b = testCase.candidate('probe-1');
            b.depends_on(1).value = '';
            [plan, report] = ndi.migrate.internal.recordingAttribution( ...
                {testCase.donor('probe-1', 'mouse-7'), b});
            testCase.verifyEmpty(plan);
            testCase.verifyEqual(report.refused_no_subject, 1);
        end

        function aNonObservationIsIgnoredEntirely(testCase)
            other = struct('document_class', ...
                struct('class_name', 'subject', 'class_version', '1.0.0'), ...
                'base', struct('id', 'x', 'session_id', 's1', 'name', 'n'));
            [~, report] = ndi.migrate.internal.recordingAttribution({other});
            testCase.verifyEqual(report.documents_inspected, 1);
            testCase.verifyEqual(report.observations, 0);
        end

        function aLabelledVariableKeepsItsLabel(testCase)
            % INVERTS anUnresolvedVariableTakesTheDonorsTerm, which asserted the
            % pyraview signal LABEL ('ctx_1', empty node) overwritten by the
            % donor's term. [generic stage is lossless] (Jess Haley,
            % 2026-10-25, audit item 7): the label is a v1 value, so it stays;
            % the observation is still attributed to the specimen.
            structs = {testCase.donor('probe-1', 'mouse-7', 'NDIC:voltage'), ...
                       testCase.candidate('probe-1', 'cand-1', '')};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEqual(report.attributed, 1);
            testCase.verifyEqual(report.variable_carried, 0);
            testCase.verifyEqual(plan(1).body.subject_statement.variable.name, 'ctx_1');
            testCase.verifyEmpty(plan(1).body.subject_statement.variable.node);
        end

        function anEmptyVariableTakesTheDonorsTerm(testCase)
            % nothing to lose: an observation whose variable has neither node
            % nor name takes the donor's term
            c = testCase.candidate('probe-1', 'cand-1', '');
            c.subject_statement.variable.name = '';
            structs = {testCase.donor('probe-1', 'mouse-7', 'NDIC:voltage'), c};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEqual(report.variable_carried, 1);
            testCase.verifyEqual(plan(1).body.subject_statement.variable.node, ...
                'NDIC:voltage');
        end

        function aPopulatedVariableIsNEVEROverwritten(testCase)
            % The counterpart, and the one that matters: this pass has no
            % standing to decide a vocabulary question. If the candidate already
            % names a term, it keeps it even if the donor disagrees.
            structs = {testCase.donor('probe-1', 'mouse-7', 'NDIC:voltage'), ...
                       testCase.candidate('probe-1', 'cand-1', 'NDIC:current')};
            [plan, report] = ndi.migrate.internal.recordingAttribution(structs);
            testCase.verifyEqual(report.variable_carried, 0);
            testCase.verifyEqual(plan(1).body.subject_statement.variable.node, ...
                'NDIC:current');
        end

    end
end

function value = dep(body, name)
value = '';
for k = 1:numel(body.depends_on)
    if strcmp(body.depends_on(k).name, name)
        value = body.depends_on(k).value;
        return;
    end
end
end

function e = unitEntity(id, node, name)
% a sorted unit as DID-matlab's +migrators_j/element.m writes it: an
% `entity` of type cell (a single unit) or Group (a multi-unit)
e = struct();
e.document_class = struct('class_name', 'entity', 'class_version', '1.0.0');
e.depends_on = struct('name', 'session_id', 'value', 's1');
e.base = struct('id', id, 'session_id', 's1');
e.entity = struct('type', struct('node', node, 'name', name), ...
    'local_identifier', [id ' | 1']);
end

function b = spikeTrain(testCase, probeId, unitId)
% a sorted unit's spike-train observation (did2.convert.isSpikeTimesObservation:
% value kind `time`, variable GO:0001508), about the unit, the probe its
% instrument, did-schema #88 shape
b = testCase.as88(testCase.donor(probeId, unitId));
b.document_class.superclasses(4).class_name = 'time';
b.statement.variable = struct('node', 'GO:0001508', 'name', 'action potential');
b.base.id = ['st-' unitId];
end

function m = subjectsOf(elementId, subjectId)
% the v1 element subjects (ndi.migrate.internal.v1ElementSubjects' map)
m = containers.Map({elementId}, {subjectId});
end

function r = observes(childId, parentId)
% a pass-1 `observes` relation as DID-matlab wrote it before [no observes
% relation in v2], did-schema #88 shape
r = struct();
r.document_class = struct('class_name', 'directed_relation', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'relation', 'base'}, 'class_version', '1.0.0'));
r.depends_on = [struct('name', 'child_id', 'value', childId), ...
    struct('name', 'parent_id', 'value', parentId), ...
    struct('name', 'session_id', 'value', 's1')];
r.base = struct('id', ['obs-' childId '-' parentId]);
r.relation = struct();
r.directed_relation = struct('relation', struct('node', '', 'name', 'observes'));
end
