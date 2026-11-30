classdef recordingObservation
%RECORDINGOBSERVATION What a recording observation is: one definition for the
%   attribution step and the readers.
%
%   R = ndi.migrate.internal.recordingObservation;
%     R.kinds()              the value kinds of a recording observation
%     R.isRecordingKind(S)   S (a document struct) is an `observation` of one
%                            of those kinds
%     R.isSpikeTimes(S)      S is a sorted unit's spike-time observation
%     R.is(S)                S is a recording observation: a recording kind,
%                            and not a unit's spike times
%     R.query()              an ndi.query for the observations of a recording
%                            kind (a superset of R.is: a search cannot leave
%                            out the spike times)
%     R.spikeTimesQuery()    an ndi.query for the spike-time observations,
%                            the ones a caller removes from R.query()'s answer
%
%   THE DECISIONS.
%     [recording attribution only for recordings] (Decided by Jess Haley,
%       2026-11-26, did-schema docs/plans/did_v2_go_forward_class_audit.md):
%       ndi.migrate.internal.recordingAttribution re-attributes only
%       recording observations; a probe's location (a `term` observation)
%       stays about the probe.
%     [probe subject read from recordings only] (Decided by Jess Haley,
%       2026-11-30, same document): when an element has no subject of its
%       own, ndi.vintage.elementFields (and ndi.vintage.prefetchElementFields)
%       reads the subject only from recording observations made with it,
%       the same set recordingAttribution uses. A sorted unit's spike-time
%       observation naming the probe as instrument does not count: it is
%       about the unit, not the animal (20211116's never-ingested n-trode
%       read its unit as its subject, end-to-end run 45846030741).
%
%   THE KINDS are DID-matlab's: the `kinds` its isRecordingObservation reads
%   in did2.convert.epochMint and did2.convert.resolveEpochProbemap, the
%   mixins +migrators_j/private/jRecordingModality.m and localModality emit
%   (TestRecordingAttribution pins the list against both files).
%
%   THE SPIKE TIMES are DID-matlab's did2.convert.isSpikeTimesObservation:
%   an `observation` of value kind `time` whose variable is GO:0001508
%   "action potential" by node ([spike trains as epoch bodies], [spike train
%   variable], Jess Haley, 2026-10-21). jRecordingModality gives a `spikes`
%   element the `time` kind, so the kind alone does not tell a unit's train
%   from a recording. TestRecordingObservation checks the two agree.
%
%   See also ndi.migrate.internal.recordingAttribution,
%   ndi.vintage.elementFields, ndi.vintage.prefetchElementFields.

    methods (Static)
        function k = kinds()
            k = {'voltage', 'current', 'time', 'acceleration', 'temperature', 'intensity'};
        end

        function n = spikeTimesVariableNode()
            n = 'GO:0001508';
        end

        function tf = isRecordingKind(s)
            S = ndi.migrate.internal.etaShape;
            tf = strcmp(S.direction(s), 'observation') ...
                && any(strcmp(S.valueKind(s), ndi.migrate.internal.recordingObservation.kinds()));
        end

        function tf = isSpikeTimes(s)
            S = ndi.migrate.internal.etaShape;
            tf = false;
            if ~strcmp(S.direction(s), 'observation') || ~strcmp(S.valueKind(s), 'time')
                return;
            end
            v = S.variable(s);
            tf = strcmpi(strtrim(char(v.node)), ...
                ndi.migrate.internal.recordingObservation.spikeTimesVariableNode());
        end

        function tf = is(s)
            R = ndi.migrate.internal.recordingObservation;
            tf = R.isRecordingKind(s) && ~R.isSpikeTimes(s);
        end

        function q = query()
            k = ndi.migrate.internal.recordingObservation.kinds();
            qs = cellfun(@(x) ndi.v2.statementQuery('observation', x), k, 'UniformOutput', false);
            q = ndi.v2.anyOf(qs);
        end

        function q = spikeTimesQuery()
            q = ndi.v2.statementQuery('observation', 'time') & ...
                ndi.query('statement.variable.node', 'exact_string', ...
                    ndi.migrate.internal.recordingObservation.spikeTimesVariableNode(), '');
        end
    end
end
