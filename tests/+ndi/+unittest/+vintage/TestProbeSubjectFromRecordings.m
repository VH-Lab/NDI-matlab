classdef TestProbeSubjectFromRecordings < matlab.unittest.TestCase
%TESTPROBESUBJECTFROMRECORDINGS An element's subject is read from its recordings only.
%
%   Decided by Jess Haley, 2026-11-30 [probe subject read from recordings
%   only] (did-schema docs/plans/did_v2_go_forward_class_audit.md): when an
%   element has no subject of its own, ndi.vintage.elementFields (its
%   specimenViaInstrument, and the prefetch path,
%   ndi.vintage.prefetchElementFields) reads the subject only from
%   recording observations made with it, the same set
%   ndi.migrate.internal.recordingAttribution uses under [recording
%   attribution only for recordings] (ndi.migrate.internal.recordingObservation).
%   A sorted unit's spike-time observation naming the probe as instrument
%   does not count. 20211116's never-ingested n-trode read its unit as its
%   subject (end-to-end run 45846030741).
%
%   The session evaluates each query against the documents below
%   (ndi.unittest.vintage.evaluatingSession).

    methods (TestMethodSetup)
        function needSchema(testCase)
            testCase.assumeTrue(~isempty(getenv('DID_SCHEMA_PATH')), ...
                'DID_SCHEMA_PATH is not set (ndi.v2.vocabQuery reads it)');
        end
    end

    methods (Test)

        function testAUnitsSpikeTimesAloneGiveNoSubject(testCase)
            % the probe's only observation is its unit's spike train: no
            % subject is read from it, and it does not make the probe direct
            S = ndi.unittest.vintage.evaluatingSession([base(), {spikeTimes('st_1', 'unit_1', 'ntrode_1')}]);
            f = ndi.vintage.elementFields(ndi.document(device('ntrode_1')), S);
            testCase.verifyEmpty(f.subject_id, 'the unit''s spike train was read as the probe''s subject');
            testCase.verifyFalse(logical(f.direct), ...
                'the unit''s spike train was read as the probe''s recording');
            b = batched(S, 'ntrode_1');
            testCase.verifyEqual(char(b.subject_id), char(f.subject_id), 'the batched read differs');
            testCase.verifyEqual(logical(b.direct), logical(f.direct), 'the batched read differs');
        end

        function testARecordingObservationGivesTheSubject(testCase)
            % the control: a recording observation made with the probe beside
            % the spike train gives the animal, one at a time and batched
            S = ndi.unittest.vintage.evaluatingSession([base(), ...
                {spikeTimes('st_1', 'unit_1', 'ntrode_1'), ...
                 recording('rec_1', 'rat_1', 'ntrode_1', 'voltage')}]);
            f = ndi.vintage.elementFields(ndi.document(device('ntrode_1')), S);
            testCase.verifyEqual(char(f.subject_id), 'rat_1');
            testCase.verifyTrue(logical(f.direct));
            b = batched(S, 'ntrode_1');
            testCase.verifyEqual(char(b.subject_id), char(f.subject_id), 'the batched read differs');
            testCase.verifyEqual(logical(b.direct), logical(f.direct), 'the batched read differs');
        end

        function testTheSpikeTrainFirstDoesNotWin(testCase)
            % order: the spike train is the database's first observation
            % made with the probe; the recording after it still answers
            S = ndi.unittest.vintage.evaluatingSession([base(), ...
                {spikeTimes('st_1', 'unit_1', 'ntrode_1'), ...
                 spikeTimes('st_2', 'unit_1', 'ntrode_1'), ...
                 recording('rec_1', 'rat_1', 'ntrode_1', 'current')}]);
            f = ndi.vintage.elementFields(ndi.document(device('ntrode_1')), S);
            testCase.verifyEqual(char(f.subject_id), 'rat_1');
        end

        function testANonRecordingObservationGivesNoSubject(testCase)
            % a term observation made with the probe (not a recording kind)
            % gives no subject either; a time observation that is not a
            % spike train (an event channel) is a recording and does
            S = ndi.unittest.vintage.evaluatingSession([base(), ...
                {termObservation('t_1', 'rat_1', 'ntrode_1')}]);
            f = ndi.vintage.elementFields(ndi.document(device('ntrode_1')), S);
            testCase.verifyEmpty(f.subject_id);
            S = ndi.unittest.vintage.evaluatingSession([base(), ...
                {recording('ev_1', 'rat_1', 'ntrode_1', 'time')}]);
            f = ndi.vintage.elementFields(ndi.document(device('ntrode_1')), S);
            testCase.verifyEqual(char(f.subject_id), 'rat_1');
        end

        function testTheDefinitionIsShared(testCase)
            % one definition for the attribution step and the readers
            R = ndi.migrate.internal.recordingObservation;
            [~, report] = ndi.migrate.internal.recordingAttribution({});
            testCase.verifyEqual(report.recording_value_kinds, R.kinds());
            for f = {'ndi.vintage.elementFields', 'ndi.vintage.prefetchElementFields', ...
                    'ndi.migrate.internal.recordingAttribution'}
                code = fileread(which(f{1}));
                testCase.verifySubstring(code, 'ndi.migrate.internal.recordingObservation', ...
                    sprintf('%s does not read the shared definition', f{1}));
            end
            testCase.verifyTrue(R.is(recording('r', 'rat_1', 'p', 'voltage')));
            testCase.verifyFalse(R.is(spikeTimes('s', 'unit_1', 'p')));
            testCase.verifyTrue(R.isRecordingKind(spikeTimes('s', 'unit_1', 'p')), ...
                'the spike train is of a recording kind: only its variable tells it apart');
            testCase.verifyFalse(R.is(termObservation('t', 'rat_1', 'p')));
        end

        function testTheSpikeTimesAreDIDMatlabs(testCase)
            % ndi.migrate.internal.recordingObservation.isSpikeTimes agrees
            % with DID-matlab's did2.convert.isSpikeTimesObservation
            testCase.assumeNotEmpty(which('did2.convert.isSpikeTimesObservation'), ...
                'DID-matlab is not on the path');
            R = ndi.migrate.internal.recordingObservation;
            for b = {spikeTimes('s', 'unit_1', 'p'), recording('r', 'rat_1', 'p', 'time'), ...
                    recording('v', 'rat_1', 'p', 'voltage'), termObservation('t', 'rat_1', 'p')}
                testCase.verifyEqual(R.isSpikeTimes(b{1}), ...
                    logical(did2.convert.isSpikeTimesObservation(b{1})), b{1}.base.id);
            end
        end
    end
end

% ===================== the documents =======================================

function f = batched(S, id)
scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
d = ndi.document(device(id));
ndi.vintage.prefetchElementFields(S, {d}, false);
f = ndi.vintage.elementFields(d, S);
end

function b = base()
% the animal, the probe and its sorted unit (derived_from the probe)
E = ndi.migrate.internal.etaShape;
b = {organism('rat_1'), device('ntrode_1'), ...
    E.entity('cell', struct('local_identifier', 'unit_1 | 1', 'name', 'unit_1'), ...
        'Id', 'unit_1', 'SessionId', 'sess_1', 'Datestamp', ds()), ...
    E.relation('unit_1', 'ntrode_1', ndi.v2.vocabTerm('relation', 'derived_from'), ...
        'Id', 'd_unit_1', 'SessionId', 'sess_1', 'Datestamp', ds())};
end

function t = ds()
t = '2026-01-01T00:00:00.000Z';
end

function p = organism(id)
p = ndi.migrate.internal.etaShape.entity('organism', ...
    struct('local_identifier', [id '@lab.example']), 'Id', id, 'SessionId', 'sess_1', 'Datestamp', ds());
end

function p = device(id)
p = ndi.migrate.internal.etaShape.entity('device', ...
    struct('local_identifier', [id ' | 1'], 'name', id), 'Id', id, 'SessionId', 'sess_1', 'Datestamp', ds());
end

function p = recording(id, entityId, instrumentId, kind)
% a recording observation, as DID-matlab's resolveEpochProbemap writes it
p = ndi.migrate.internal.etaShape.statement('observation', kind, entityId, ...
    struct('node', '', 'name', kind), [], 'Id', id, 'InstrumentId', instrumentId, ...
    'SessionId', 'sess_1', 'Datestamp', ds());
end

function p = spikeTimes(id, unitId, instrumentId)
% a sorted unit's spike train: value kind time, variable GO:0001508
p = ndi.migrate.internal.etaShape.statement('observation', 'time', unitId, ...
    struct('node', 'GO:0001508', 'name', 'action potential'), [], 'Id', id, ...
    'InstrumentId', instrumentId, 'SessionId', 'sess_1', 'Datestamp', ds());
end

function p = termObservation(id, entityId, instrumentId)
p = ndi.migrate.internal.etaShape.statement('observation', 'term', entityId, ...
    struct('node', 'NCIT:C13717', 'name', 'Anatomic Site'), ...
    struct('node', 'UBERON:0001880', 'name', 'bed nucleus of stria terminalis'), ...
    'Id', id, 'InstrumentId', instrumentId, 'SessionId', 'sess_1', 'Datestamp', ds());
end
