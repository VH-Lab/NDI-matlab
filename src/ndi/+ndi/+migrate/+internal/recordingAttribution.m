function [plan, report] = recordingAttribution(structs, options)
%RECORDINGATTRIBUTION Re-attribute a raw recording to the SPECIMEN it came from.
%
%   [PLAN, REPORT] = RECORDINGATTRIBUTION(STRUCTS, 'ElementSubjects', SUBJECTS)
%   finds migrated
%   modality observations (did-schema #88: an `observation` with a modality
%   value kind -- see ONLY RECORDINGS ARE CANDIDATES below, about its `entity_id`; before #88 a `<modality>_observation`
%   about its `subject_id` -- both are read, and an edit keeps the spelling
%   the document already has) that name a PROBE as their subject and no
%   instrument at all, and plans the signed attribution for each: `subject_id`
%   becomes the specimen, and the probe moves to `instrument_id` (T7).
%
%   ---------------------------------------------------------------------
%   THE GAP, AS A MEASUREMENT
%   ---------------------------------------------------------------------
%   TEAM-SIGN-OFF [raw recording observation], 2026-08-10: "a raw continuous
%   recording IS a typed `<modality>_observation` of the SPECIMEN: `subject_id`
%   = the specimen, `instrument_id` = the electrode/probe in the instrument role
%   (T7)".
%
%   That model is BUILT -- in `migrators_j/element.m`, via jRecordingObservation
%   -- and it is not built in `migrators_j/pyraview.m`, which emits a SECOND
%   observation of the same physical signal keyed the other way. PRED shows both
%   at once, and the difference is the instrument edge:
%
%       element    subject_id = the SPECIMEN, instrument_id = the electrode
%       pyraview   subject_id = element_id (the probe-as-subject), NO instrument
%
%   So "all voltage recorded from mouse #7" answers over element's document and
%   silently misses pyraview's, though they describe one recording.
%
%   ---------------------------------------------------------------------
%   WHY THIS CANNOT BE A MIGRATOR FIX, WHICH IS THE WHOLE REASON IT IS HERE
%   ---------------------------------------------------------------------
%   The specimen is NOT IN THE PYRAVIEW DOCUMENT. On NDI origin/main the v1
%   template declares exactly one dependency:
%
%       database_documents/data/pyraview.json    depends_on: ['element_id']
%
%   pyraview.m reads `firstNonEmpty(element_id, subject_id)`, and that second
%   branch is DEAD CODE for any real document -- there is no `subject_id` to
%   fall back to. The animal is two hops away and the second hop lives on
%   another document entirely:
%
%       pyraview.element_id -> element
%       element.subject_id  -> the specimen        (element.json, origin/main)
%
%   A single-document migrator cannot see the element document, so what pyraview
%   emits is the only thing it COULD emit. This is the same shape as
%   `distance_metadata` and `ontology_table_row`, and it is resolved the same
%   way: in the pass that can see the whole migrated graph.
%
%   ---------------------------------------------------------------------
%   THE DONOR MAP -- WHY THE ELEMENT DOCUMENT IS NEVER READ
%   ---------------------------------------------------------------------
%   The obvious implementation walks `pyraview -> element -> subject` over the
%   v1 bodies. This does not, and the reason is that the answer is ALREADY IN
%   THE MIGRATED SET: element's own observation states `(instrument = probe,
%   subject = specimen)` as a fact about the very same probe. So the map is
%   built from documents that already carry an instrument edge and applied to
%   documents that carry none.
%
%   That choice has a property worth the paragraph: it CANNOT invent an
%   attribution the signed emitter did not already make. If element.m never ran,
%   never resolved, or was itself unsure, there is no donor and this pass
%   refuses -- rather than re-deriving a specimen link from v1 and quietly
%   disagreeing with the emitter that owns the model. Two implementations of
%   "whose recording is this" that disagree is worse than one that is missing.
%
%   A probe mapping to TWO different specimens is AMBIGUOUS and is refused, not
%   resolved by picking one. It should be impossible (a probe records one
%   specimen) and if it ever happens the honest output is a refusal with a
%   count.
%
%   ---------------------------------------------------------------------
%   WHAT THIS DOES NOT DO
%   ---------------------------------------------------------------------
%   It does not FOLD the two observations together. After this pass PRED still
%   holds two `voltage_observation` documents; they now agree about the subject
%   and the instrument, and differ only in the data bodies hanging off them
%   (element's raw trace, pyraview's resolution pyramid). Whether the pyramid
%   should hang off element's observation instead of minting its own is a
%   MODELLING question the signature does not answer, and it is left open
%   deliberately -- see the caller's report and DID-schema `V_eta_OPEN_WORK.md`.
%   Making the two agree is what turns that question from an archaeology
%   exercise into a visible duplicate.
%
%   `variable` is carried from the donor ONLY when the candidate's own is
%   unresolved (empty node). pyraview sets `variable` to the signal LABEL with
%   an empty node; element sets it from the modality map. Overwriting a
%   populated term would be this pass deciding a vocabulary question it has no
%   standing to decide.
%
%   SUBJECTS (optional) is a containers.Map from a v1 element's id to its v1
%   `depends_on subject_id` (ndi.migrate.internal.v1ElementSubjects of the
%   migration input): where no recording observation is the donor, the
%   element's v1 subject is (THE ELEMENT'S v1 SUBJECT, below).
%
%   ---------------------------------------------------------------------
%   ONLY RECORDINGS ARE CANDIDATES
%   ---------------------------------------------------------------------
%   Jess Haley, 2026-11-26 ("Yes": limit recordingAttribution to recording
%   observations, as its header says; a probe's location observation stays
%   about the probe). A candidate is an observation with no instrument WHOSE
%   VALUE KIND IS A RECORDING MODALITY: one of the kinds DID-matlab's
%   recording-observation emitters write -- the `mixin`s of
%   +migrators_j/private/jRecordingModality.m and resolveEpochProbemap's
%   localModality, listed as `kinds` in epochMint's and resolveEpochProbemap's
%   isRecordingObservation (voltage, current, time, acceleration, temperature,
%   intensity). TestRecordingAttribution pins the list below against those two
%   files. A unit's spike-time observation (value kind `time`, variable
%   GO:0001508) is not a recording either -- the variable together with its
%   SUBJECT, a sorted unit (cell or Group) in this batch: [spike times share
%   one variable, the subject decides] (Jess Haley, 2026-11-30), under which a
%   probe's own spike-time recording (the v1 probe-map `spikes` row) takes
%   GO:0001508 too, about the animal, and IS a recording. The observations
%   with the spike-time variable are counted by subject
%   (and, by [presentation setup and events placed] (b), a stimulator's event
%   channel observation, "display frame time" / "display refresh time", is
%   about the stimulator and is no recording: skipped, by_kind
%   stimulator_events)
%   (spike_variable_observations, spike_variable_unit_subject,
%   spike_variable_other_subject). The definition is
%   ndi.migrate.internal.recordingObservation, which ndi.vintage.elementFields
%   reads too ([probe subject read from recordings only], Jess Haley,
%   2026-11-30). Any other observation with no instrument is NOT a recording: a
%   `probe_location` term observation (+migrators_j/probe_location.m: "The
%   observation is a fact about the PROBE and stays one") is left about the
%   probe, and counted in `skipped_not_a_recording`, by value kind. Before
%   this, every instrument-less observation was a candidate, and Dab's 400
%   probe locations were rewritten to be about the animal (Dab run
%   45745085379: "400 observation(s): 0 donor(s), 400 candidate(s)").
%
%   ---------------------------------------------------------------------
%   ONLY RECORDINGS ARE DONORS
%   ---------------------------------------------------------------------
%   Decided by Jess Haley, 2026-11-30 [attribution donors are recordings]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md): a probe is
%   paired with a subject only through RECORDING observations, the same
%   ndi.migrate.internal.recordingObservation definition the candidate filter
%   and the readers use. An observation that names the probe as instrument
%   but is not a recording -- a sorted unit's spike-train observation
%   (`time`, GO:0001508), whose subject is the unit -- donates no subject:
%   it is counted in `donors_not_a_recording`, by value kind, and is not
%   read. Before this, a unit's spike train made the unit the probe's
%   specimen, or (beside the animal's recording) made the probe ambiguous.
%
%   STATUS: WRITTEN 2026-08-13 IN A CONTAINER WITH NO MATLAB. NOT EXECUTED HERE.
%
%   See also NDI.MIGRATE.INTERNAL.EPOCHANCHORFOLD,
%   NDI.MIGRATE.INTERNAL.ONTOLOGYLABELSUBJECTS

arguments
    structs cell
    options.ElementSubjects = containers.Map('KeyType', 'char', 'ValueType', 'char')
end

plan = struct('source_id', {}, 'body', {}, 'specimen_id', {}, ...
              'instrument_id', {}, 'via_element_subject', {});

% RULE 5: every counter initialised BEFORE any early return, so a pass that
% refuses everything reports the same shape as one that resolves everything. A
% field that appears only on the success path is a counter that cannot report a
% zero -- and a zero is exactly what a reader needs to distinguish "nothing to
% do" from "this did not run".
report = struct( ...
    'documents_inspected',      numel(structs), ...
    'observations',             0, ...
    'donors',                   0, ...   % carry an instrument edge, recordings
    'donors_not_a_recording',   0, ...   % carry an instrument edge, not recordings: not read
    'donors_not_a_recording_by_kind', struct(), ...
    'without_instrument',       0, ...   % carry none: candidates + skipped
    'candidates',               0, ...   % carry none, of a recording kind
    'skipped_not_a_recording',  0, ...   % carry none, of another kind
    'skipped_not_a_recording_by_kind', struct(), ...
    'recording_value_kinds',    {recordingValueKinds()}, ...
    'attributed',               0, ...
    'variable_carried',         0, ...
    'refused_no_donor',         0, ...
    'element_subjects',         double(options.ElementSubjects.Count), ...   % v1 direct elements with a subject
    'attributed_via_element_subject', 0, ...   % no donor: the element's v1 subject
    'refused_no_subject',       0, ...
    'refused_self_reference',   0, ...
    'refused_ambiguous_probe',  0, ...
    'ambiguous_probes',         {{}}, ...
    ... % [spike times share one variable, the subject decides] (Jess Haley,
    ... % 2026-11-30): every observation of value kind time with variable
    ... % GO:0001508, with or without an instrument, by its subject
    'spike_variable_observations',  0, ...
    'spike_variable_unit_subject',  0, ...   % a sorted unit's train
    'spike_variable_other_subject', 0, ...   % a recording (the animal, ...)
    'changed',                  false);

if isempty(structs)
    return;
end

% ---- pass 1: partition the observations, and build the donor map ------------
donorSpecimen = containers.Map('KeyType', 'char', 'ValueType', 'char');
donorVariable = containers.Map('KeyType', 'char', 'ValueType', 'any');
ambiguous     = containers.Map('KeyType', 'char', 'ValueType', 'logical');
candidates    = {};

% THE ELEMENT'S v1 SUBJECT. Decided by Jess Haley, 2026-10-21 [preview
% attribution without epoch files] (did-schema
% V_eta_recording_observation_plan.md): when a corpus has no epoch files, so
% no per-epoch recording observation exists to be the donor, a pyraview's
% observation takes its specimen from the element. That was the element's
% `observes` relation until Jess Haley's decision of 2026-11-26 [no observes
% relation in v2] (did-schema did_v2_standing_wiring_plan.md): v2 has no
% `observes` relation, and NDI's second pass reads the v1 `subject_id`
% directly (SUBJECTS; a v1 id with two subjects is not listed there,
% ndi.migrate.internal.v1ElementSubjects).
elementSubjectOf = options.ElementSubjects;

% the sorted units of the batch: what tells a unit's spike train from a
% recording with the same variable ([spike times share one variable, the
% subject decides])
R = ndi.migrate.internal.recordingObservation;
units = R.unitIds(structs);

for k = 1:numel(structs)
    body = structs{k};
    if ~isObservation(body)
        continue;
    end
    report.observations = report.observations + 1;
    if R.hasSpikeTimesVariable(body)
        report.spike_variable_observations = report.spike_variable_observations + 1;
        if R.isSpikeTimes(body, units)
            report.spike_variable_unit_subject = report.spike_variable_unit_subject + 1;
        else
            report.spike_variable_other_subject = report.spike_variable_other_subject + 1;
        end
    end
    instrumentId = depValue(body, 'instrument_id');
    subjectId    = ndi.migrate.internal.etaShape.aboutId(body);
    if ~isempty(instrumentId)
        if ~R.is(body, units)
            % [attribution donors are recordings] (Jess Haley, 2026-11-30):
            % only a recording observation pairs the probe with a subject; a
            % unit's spike train naming the probe as instrument does not (a
            % unit's train: the spike-time variable AND a subject that is a
            % sorted unit in this batch, [spike times share one variable,
            % the subject decides]; a probe's spike-time recording about the
            % animal is a recording, and donates)
            report.donors_not_a_recording = report.donors_not_a_recording + 1;
            report.donors_not_a_recording_by_kind = bumpKind( ...
                report.donors_not_a_recording_by_kind, kindOf(body, units));
            continue;
        end
        report.donors = report.donors + 1;
        if isempty(subjectId)
            continue;   % a donor with no specimen states nothing; ignore it
        end
        if isKey(donorSpecimen, instrumentId) ...
                && ~strcmp(donorSpecimen(instrumentId), subjectId)
            % TWO specimens for one probe. Refuse the probe entirely rather
            % than letting declaration order pick a winner.
            ambiguous(instrumentId) = true;
        else
            donorSpecimen(instrumentId) = subjectId;
            donorVariable(instrumentId) = getVariable(body);
        end
        continue;
    end
    report.without_instrument = report.without_instrument + 1;
    if ~R.is(body, units)
        % not a recording (a probe's location, a term, a text, a unit's
        % spike times, ...): what it is about is not this pass's to change.
        % The one definition the readers use too
        % (ndi.migrate.internal.recordingObservation; [probe subject read
        % from recordings only], Jess Haley, 2026-11-30).
        report.skipped_not_a_recording = report.skipped_not_a_recording + 1;
        report.skipped_not_a_recording_by_kind = bumpKind( ...
            report.skipped_not_a_recording_by_kind, kindOf(body, units));
        continue;
    end
    report.candidates = report.candidates + 1;
    candidates{end+1} = body; %#ok<AGROW>
end

report.ambiguous_probes = sort(keys(ambiguous));

% ---- pass 2: plan an attribution per candidate ------------------------------
for k = 1:numel(candidates)
    body     = candidates{k};
    probeId  = ndi.migrate.internal.etaShape.aboutId(body);
    if isempty(probeId)
        report.refused_no_subject = report.refused_no_subject + 1;
        continue;
    end
    if isKey(ambiguous, probeId)
        report.refused_ambiguous_probe = report.refused_ambiguous_probe + 1;
        continue;
    end
    viaSubject = false;
    if isKey(donorSpecimen, probeId)
        specimenId = donorSpecimen(probeId);
    elseif isKey(elementSubjectOf, probeId)
        % no per-epoch recording observation names this probe (no epoch
        % files): the element's v1 subject is the donor
        specimenId = elementSubjectOf(probeId);
        viaSubject = true;
    else
        % The common, correct refusal: this observation's subject is not a probe
        % any signed emitter has attributed. Leaving it alone is right.
        report.refused_no_donor = report.refused_no_donor + 1;
        continue;
    end
    if strcmp(specimenId, probeId)
        report.refused_self_reference = report.refused_self_reference + 1;
        continue;
    end

    out = body;
    out = ndi.migrate.internal.etaShape.setAbout(out, specimenId);
    out = setDep(out, 'instrument_id', probeId);
    % [generic stage is lossless] (Jess Haley, 2026-10-25, audit item 7): the
    % donor's term replaces the variable only when the observation's own
    % variable is EMPTY (no node and no name). A label (pyraview's signal
    % name, e.g. 'ctx_1') is a v1 value: it is kept, never overwritten.
    if ~viaSubject && isUnresolvedVariable(out) && isempty(nameOf(getVariable(out)))
        donorVar = donorVariable(probeId);
        if ~isempty(donorVar) && ~isempty(nodeOf(donorVar))
            if ndi.v2.isFlatDocument(out)
                out.variable = donorVar;   % flat: top level (did-schema #414)
            else
                out.(variableBlock(out)).variable = donorVar;
            end
            report.variable_carried = report.variable_carried + 1;
        end
    end
    % Tag so did2.convert.v1_to_v2 SHORT-CIRCUITS (isAlreadyTarget) to
    % validate instead of trying to migrate an already
    % migrated body -- the footing ontologyLabelSubjects and pathSPromotion use.
    % the v2 stamp (Jess Haley, 2026-10-25 [document stamps]: 'did_v2')
    out.document_class.schema_version = did2.schema.v2Stamp();

    % VIA_ELEMENT_SUBJECT: the specimen came from the probe's v1 subject,
    % not from a recording observation. NDI's later
    % ndi.migrate.internal.observesRetirement does not count such an
    % observation as the probe's recording observation ([recording probe
    % subject carried the same way], Jess Haley, 2026-11-19)
    plan(end+1) = struct( ...
        'source_id',     baseField(body, 'id'), ...
        'body',          out, ...
        'specimen_id',   specimenId, ...
        'instrument_id', probeId, ...
        'via_element_subject', viaSubject); %#ok<AGROW>
    report.attributed = report.attributed + 1;
    if viaSubject
        report.attributed_via_element_subject = report.attributed_via_element_subject + 1;
    end
end

report.changed = ~isempty(plan);
end

% ===================== helpers =========================================

function kinds = recordingValueKinds()
%RECORDINGVALUEKINDS The value kinds of a recording observation: DID-matlab's
%   `kinds` in did2.convert.epochMint and did2.convert.resolveEpochProbemap
%   (isRecordingObservation), the mixins jRecordingModality / localModality
%   emit, held in ndi.migrate.internal.recordingObservation. Pinned against
%   both files by TestRecordingAttribution.
kinds = ndi.migrate.internal.recordingObservation.kinds();
end

function kind = kindOf(body, units)
% an observation's value kind for a by-kind count; a unit's spike times are
% 'spike_times' (the spike-time variable about a sorted unit in UNITS,
% [spike times share one variable, the subject decides]); a stimulator's
% event channels are 'stimulator_events' ([presentation setup and events
% placed] (b): about the stimulator)
kind = ndi.migrate.internal.etaShape.valueKind(body);
if ndi.migrate.internal.recordingObservation.isSpikeTimes(body, units)
    kind = 'spike_times';
elseif ndi.migrate.internal.recordingObservation.isStimulatorEvents(body)
    kind = 'stimulator_events';
end
end

function byKind = bumpKind(byKind, kind)
if isempty(kind)
    f = 'no_value_kind';
else
    f = matlab.lang.makeValidName(kind);
end
if isfield(byKind, f)
    byKind.(f) = byKind.(f) + 1;
else
    byKind.(f) = 1;
end
end

function tf = isObservation(body)
% the `observation` direction on did-schema #88 (any value kind), or a
% pre-#88 `<kind>_observation` leaf
tf = strcmp(ndi.migrate.internal.etaShape.direction(body), 'observation');
end

function name = className(body)
name = '';
if isfield(body, 'document_class') && isstruct(body.document_class) ...
        && isfield(body.document_class, 'class_name')
    name = char(body.document_class.class_name);
end
end

function value = depValue(body, name)
value = '';
if ~isfield(body, 'depends_on') || ~isstruct(body.depends_on)
    return;
end
for k = 1:numel(body.depends_on)
    d = body.depends_on(k);
    if isfield(d, 'name') && strcmp(char(d.name), name)
        value = ndi.migrate.internal.etaShape.entryValue(d);
        return;
    end
end
end

function body = setDep(body, name, value)
body = ndi.migrate.internal.etaShape.setEdge(body, name, value);
end

function v = getVariable(body)
v = [];
if ndi.v2.isFlatDocument(body)
    v = ndi.v2.blockOf(body, 'statement', 'variable', []);   % flat (did-schema #414)
    return;
end
blk = variableBlock(body);
if ~isempty(blk) && isfield(body.(blk), 'variable')
    v = body.(blk).variable;
end
end

function blk = variableBlock(body)
% `statement` on did-schema #88, `subject_statement` before
blk = '';
for b = {'statement', 'subject_statement'}
    if ndi.v2.hasBlock(body, b{1})
        blk = b{1};
        return;
    end
end
end

function node = nodeOf(v)
node = '';
if isstruct(v) && isfield(v, 'node')
    node = char(v.node);
end
end

function n = nameOf(t)
%NAMEOF A term's name, '' when it has none.
n = '';
if isstruct(t) && isscalar(t) && isfield(t, 'name') && ~isempty(t.name)
    n = strtrim(char(t.name));
end
end

function tf = isUnresolvedVariable(body)
%ISUNRESOLVEDVARIABLE An empty ontology node -- a label, not a term.
tf = isempty(nodeOf(getVariable(body)));
end

function value = baseField(body, name)
% the root's field in either layout (ndi.v2.rootField: `base.<name>` nested,
% top-level flat; did-schema #414)
value = '';
x = ndi.v2.rootField(body, name, []);
if isempty(x)
    return;
end
value = char(x);
end
