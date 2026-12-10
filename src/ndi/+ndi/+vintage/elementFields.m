function f = elementFields(subjectDoc, ndi_session_obj, pieces)
%ELEMENTFIELDS Rebuild a v1 `element` block from its V_eta satellites.
%
%   F = ndi.vintage.elementFields(SUBJECTDOC, NDI_SESSION_OBJ) returns a
%   struct with the fields ndi.element's document constructor reads:
%       name, reference, type, direct, ndi_element_class,
%       underlying_element_id, subject_id
%
%   THIS IS THE 1 -> N READ, and it is where "the strategy is the same
%   regardless of how many documents" stops being a slogan. One v1
%   `element` became five documents; this puts the parts NDI needs back
%   together. Where each piece went:
%
%     name              -> `entity.name`, exactly (Decided by Jess Haley,
%                          2026-10-29 [element name and reference stored
%                          apart], 2026-10-30 [element name kept apart,
%                          base.name carried])
%     reference         -> what follows that name in
%                          `entity.local_identifier` '<name> | <reference>'
%                          ([element local identifier is name and
%                          reference], 2026-10-26): a number when it reads
%                          as one, else the text. Read by
%                          ndi.vintage.elementNameReferenceApart. An entity
%                          migrated before, with no `name` (or one that does
%                          not lead its local_identifier), is read from
%                          `local_identifier` alone, as before:
%                          ndi.vintage.elementNameReference ('<name> |
%                          <integer>', the old '<name> (ref <reference>)',
%                          or a bare name).
%     type              -> a `term_assertion` labelled `element type`, or,
%                          where DID-matlab PR #304 no longer writes it (a
%                          device kind with one v1 type), the device-kind
%                          assertion (`Equipment Type`) read back through
%                          ndi.vintage.elementTypeOfKind. The `element
%                          type` assertion wins when both are there
%                          (ndi.vintage.elementTypeOf). A patch or sharp
%                          electrode that never recorded (its kind and no
%                          `element type` assertion) reads the general
%                          'patch' or 'sharp' (Jess Haley, 2026-11-06,
%                          "Read back patch"). A shared kind with no
%                          `element type` assertion reads kind plus the
%                          recording or imaging mode on the element's
%                          recording observations (`method.term`,
%                          [recording mode terms]), searched only for
%                          such an element (ndi.vintage.elementTypeOf's
%                          NEEDSMODE). A sorted unit,
%                          which has neither ([cell spellings are one
%                          meaning], [cell spellings amended]), reads
%                          'spikes' from its own `entity.type` (`cell` or
%                          `group`).
%     ndi_element_class -> the `term_assertion` labelled `ndi element class`
%                          WHILE IT IS WRITTEN; where it is absent, REBUILT
%                          from what the element is, by its links
%                          (ndi.vintage.elementLinkKind) and its type
%                          (ndi.vintage.elementClassOfKind): a probe takes
%                          the class probetype2object.json names for its
%                          type, a sorted unit 'ndi.neuron', an ensemble
%                          'ndi.element.ensemble' (Decided by Jess Haley,
%                          2026-10-27 [ndi element class not kept],
%                          2026-11-10 [element recognised by its links],
%                          [ensemble has members] and [assertion wins while
%                          written]: DID-matlab's round trip runs before
%                          NDI's second pass writes `member_of`, so the links
%                          alone would misread an ensemble while the
%                          assertion is still written)
%     type (a Group)    -> for a sorted unit of type `Group` with no class
%                          assertion, rebuilt from its members ([ensemble
%                          has members]): 'ensemble' when `member_of`
%                          relations point into it, else 'spikes' (one
%                          multi-unit). With the assertion, read as before
%                          (its `element type` assertion)
%     underlying_element_id -> a `directed_relation` `derived_from`
%     subject_id (the specimen) -> the `entity_id` of the first
%                          RECORDING observation that names this element
%                          as its `instrument_id` ([probe subject read from
%                          recordings only], Jess Haley, 2026-11-30: not a
%                          unit's spike times, told apart from a probe's
%                          spike-time recording by subject, [spike times
%                          share one variable, the subject decides];
%                          ndi.migrate.internal.recordingObservation),
%                          OR the v1 subject NDI's second pass carried in
%                          the migration report for an element no statement
%                          gives it back for ([stimulator subject carried
%                          as needing information], [one-field carry in
%                          the migration report], [recording probe subject
%                          carried the same way], Jess Haley, 2026-11-19;
%                          ndi.vintage.carriedSubjects),
%                          OR the `entity_id` of the first manipulation
%                          made with it (a stimulus presentation, value
%                          kind `item`; a bath, value kind `formulation`;
%                          a per-epoch Stimulator manipulation;
%                          ndi.vintage.subjectNamingManipulations).
%                          Decided by Jess Haley, 2026-11-26 [no observes
%                          relation in v2] (did-schema
%                          did_v2_standing_wiring_plan.md): v2 has no
%                          `observes` relation; "the animal is the
%                          `entity_id` of the observations and
%                          manipulations made with the element, or, where
%                          none names it, is carried as the element's
%                          subject". An `observes` relation is not read.
%                          Whichever gives it, the subject is walked up
%                          `part_of` to the first organism ([v1 reads walk
%                          part_of to the organism], Jess Haley,
%                          2026-11-30; ndi.vintage.organismOf).
%     direct           -> NOT STORED ANYWHERE. Recovered from which
%                          lineage the migrator emitted.
%
%   THE `observes` RELATION IS NOT ALWAYS THERE, AND THIS FUNCTION USED TO
%   ASSUME IT WAS. Found on a real session, 2026-08-14. `electrode16`
%   rebuilt as
%
%       [1] electrode16   type: n-trode   direct: 0   subject_id: <none>
%
%   while `rayostim` beside it rebuilt correctly -- and the migration was
%   right both times. #30's signed model RETIRES the loose
%   `probe observes specimen` relation exactly when the typed observation
%   replaces it (+migrators_j/element.m:130-134, guarded by
%   `retireObserves`, set at jRecordingObservation.m:245 -- "the
%   instrument_id edge is now present, so `observes` may go"). A
%   stimulator returns early (`:186-187`, "the other direction; `observes`
%   stays for now"), which is why the two probes differed.
%
%   So for a recording probe the specimen moved: it is the `subject_id` of
%   the `<modality>_observation` whose `instrument_id` is this element
%   (T7 -- subject = patient, instrument = agent). Looking only for
%   `observes` read that migration as "no specimen", and then inferred
%   `direct = 0` from the same absence. TWO facts destroyed by ONE missing
%   query, and neither failed loudly.
%
%   IT IS NOT COSMETIC. `ndi.element.epochtable` branches on `direct`
%   (element.m:342) and gives a non-direct element `epochprobemap = []`,
%   which is how a probe finds its channels in the raw files; `:400`
%   refuses external observations on a direct element. A recording probe
%   that reads back as `direct = 0` cannot resolve its own channels.
%
%   RESIDUAL AMBIGUITY, RECORDED NOT FIXED. The migrator writes
%   `derived_from` for two different things -- an underlying element
%   (element.m:130, which fires whether or not `direct` is set) and a
%   NON-direct element's specimen (`:135`). This function assigns both to
%   `underlying_element_id`. The two are distinguishable only by asking
%   whether the parent is itself an element, and no case is known where it
%   matters (`ndi.probe` sets `direct` = 1 and has no underlying element),
%   so it is named here rather than guessed at.
%
%   THE NAME SPLIT. The name is read from `entity.name`, and the reference
%   is the text after [name ' | '] in `local_identifier`, so every name
%   round-trips (' | ' and ' (ref ' included, and an empty name, whose
%   identifier is ' | <reference>'), and so does a non-integer or text
%   reference. Without `name` (migrated before [element name and reference
%   stored apart]) the display form is split at the LAST ' | ' before an
%   integer, as before; DID-matlab's migrator then carried every pair that
%   split could not read back.
%
%   See also: ndi.vintage.elementSubjectDocs, ndi.vintage.elementLabel,
%             ndi.element.

props = subjectDoc.document_properties;
docId = ndi.document.idOf(props);

% ONE CALL'S CACHE (ndi.vintage.elementFieldsScope): inside a getelements /
% getprobes / epoch-table read, the fields read once (batched by
% ndi.vintage.prefetchElementFields) answer every later question about the
% same element. PIECES, when given, are the five searches' answers for this
% element, read for many elements at once by prefetchElementFields; the
% fields are built from them exactly as from the searches below.
scopeKey = '';
if ~isempty(ndi_session_obj) && ndi.vintage.elementFieldsScope('isopen')
    scopeKey = ['f|' char(ndi_session_obj.id()) '|' char(docId)];
    if nargin < 3
        [cached, hit] = ndi.vintage.elementFieldsScope('get', scopeKey);
        if hit
            f = cached;
            return;
        end
    end
end
if nargin < 3
    pieces = [];
end

f = struct('name', '', 'reference', [], 'type', '', 'direct', false, ...
    'ndi_element_class', '', 'underlying_element_id', '', 'subject_id', '');

% --- name + reference: `name` first, then local_identifier --------------
localId = '';
entityName = '';
entityType = '';
% did-schema #88 (T1): the element is an `entity`; #73: a `subject`
for blk = {'entity', 'subject'}
    if ndi.v2.hasBlock(props, blk{1}) ...
            && isfield(ndi.v2.blockStruct(props, blk{1}), 'local_identifier')
        localId = ndi.v2.blockStruct(props, blk{1}).local_identifier;
        if isfield(ndi.v2.blockStruct(props, blk{1}), 'name')
            entityName = ndi.v2.blockStruct(props, blk{1}).name;
        end
        % the type read by its block and field, so a flat document's
        % `entity_type` is found ([timestamps, entity_type and text_kind],
        % did-schema #414; ndi.v2.blockOf names it)
        entityType = ndi.v2.blockOf(props, blk{1}, 'type', '');
        break;
    end
end
% [element name and reference stored apart]: the name is `name`, the
% reference what follows [name ' | ']; without `name`, today's split
[f.name, f.reference] = ndi.vintage.elementNameReferenceApart(entityName, localId);

% --- the two kind assertions -------------------------------------------
if isempty(pieces)
    f.type = elementTypeValue(ndi_session_obj, docId, entityType);
    f.ndi_element_class = assertionValue(ndi_session_obj, docId, ...
        ndi.vintage.elementClassStatementQuery());
else
    [f.type, ~, needsMode] = ndi.vintage.elementTypeOf(pieces.typeDocs, entityType);
    if needsMode && ~isempty(ndi_session_obj)
        f.type = ndi.vintage.elementTypeOf(pieces.typeDocs, entityType, ...
            recordingModes(ndi_session_obj, docId));
    end
    f.ndi_element_class = classValueOf(pieces.classDocs);
end

% --- where no class assertion is written: the class and a Group's type,
% rebuilt from the links ----------------------------------------------------
% [element recognised by its links], [ensemble has members], [ndi element
% class not kept]; Decided by Jess Haley, 2026-11-10 [assertion wins while written]: while the assertion is
% present it wins, and the links are not read. Inside a scope the link kind
% is the session-wide answer, read once (ndi.vintage.linkedElements).
if isempty(f.ndi_element_class)
    linkKind = ndi.vintage.elementLinkKind(props, ndi_session_obj);
    if any(strcmp(linkKind, {'unit', 'ensemble'})) ...
            && strcmp(ndi.vintage.elementEntityType(props), 'group')
        if strcmp(linkKind, 'ensemble')
            f.type = 'ensemble';
        else
            f.type = 'spikes';
        end
    end
    f.ndi_element_class = ndi.vintage.elementClassOfKind(linkKind, f.type);
elseif ~isempty(ndi_session_obj) && any(strcmp(f.type, {'', 'spikes'})) ...
        && ~strcmp(f.ndi_element_class, ndi.vintage.elementClassOfKind('unit')) ...
        && strcmp(ndi.vintage.elementEntityType(props), 'group') ...
        && hasMembers(ndi_session_obj, docId)
    % [fixture terms F17-F20] F20 (Decided by Jess Haley, 2026-12-01,
    % did-schema docs/plans/did_v2_go_forward_class_audit.md): "no `element
    % type` for an ensemble" (VH-Lab/DID-matlab#568). An ensemble whose class
    % assertion is kept (a class that does not rebuild) therefore has no
    % `element type` assertion since #568, and elementTypeOf reads its Group
    % as one multi-unit ('spikes'). The `member_of` relations into it say it
    % is an ensemble ([ensemble has members]), as DID-matlab's round trip
    % (+roundtrip/element.m, hasMembers) reads it. An ensemble migrated
    % before #568 keeps its `element type` assertion and reads 'ensemble'
    % from it, as before. Asked only of a Group whose kept class is not the
    % unit class, so a multi-unit is not searched again.
    f.type = 'ensemble';
end

% --- the lineage relations ---------------------------------------------
if isempty(pieces)
    f.underlying_element_id = relationTarget(ndi_session_obj, docId, 'derived_from');
else
    f.underlying_element_id = parentOf(pieces.derivedDocs);
end

% THREE PLACES, IN THIS ORDER. The typed observation is asked about FIRST
% because it is the STRONGER signal: an observation made with an element
% settles `direct` outright. SECOND, the subject the migration carried:
% Decided by Jess Haley, 2026-11-19 [stimulator subject carried as needing
% information], [one-field carry in the migration report], [recording probe
% subject carried the same way] (did-schema did_v2_standing_wiring_plan.md;
% carry register row carry-172): where the statements made with the element
% do not give its v1 subject back, NDI's second pass holds the subject in
% the migration report's carried fields (ndi.vintage.carriedSubjects). It
% is asked before the manipulations because it is written exactly when they
% name another entity (a cohort, another animal) or several
% (ndi.migrate.internal.observesRetirement). THIRD, the manipulations made
% with the element (stimulus presentations, baths, per-epoch Stimulator
% manipulations, ndi.vintage.subjectNamingManipulations): Decided by Jess
% Haley, 2026-11-26 [no observes relation in v2] (did-schema
% did_v2_standing_wiring_plan.md): "the animal is the `entity_id` of the
% observations and manipulations made with the element, or, where none
% names it, is carried as the element's subject". No subject is carried
% only where every manipulation made with it names that one animal, so the
% first one's entity is the v1 element's subject. Until that decision an
% `observes` relation was read second; v2 has none, and it is not read.
if isempty(pieces)
    [specimen, viaObservation] = specimenViaInstrument(ndi_session_obj, docId);
    if isempty(specimen) && ~viaObservation && ~isempty(ndi_session_obj)
        specimen = ndi.vintage.carriedSubjects(ndi_session_obj, docId);
    end
    if isempty(specimen) && ~viaObservation && ~isempty(ndi_session_obj)
        specimen = specimenViaManipulation(ndi_session_obj, docId);
    end
else
    if isfield(pieces, 'observationSpecimen')
        % read as edges, recording observations only
        % (ndi.vintage.prefetchElementFields)
        specimen = pieces.observationSpecimen.entity;
        viaObservation = pieces.observationSpecimen.found;
    else
        [specimen, viaObservation] = specimenOf(recordingsOnly(pieces.observationDocs, ndi_session_obj));
    end
    if isempty(specimen) && ~viaObservation
        if isfield(pieces, 'carriedSpecimen')
            % read once for all the elements (ndi.vintage.prefetchElementFields)
            specimen = pieces.carriedSpecimen.entity;
        elseif ~isempty(ndi_session_obj)
            specimen = ndi.vintage.carriedSubjects(ndi_session_obj, docId);
        end
    end
    if isempty(specimen) && ~viaObservation
        % the manipulations made with the element (the `presentation*`
        % pieces: ndi.vintage.subjectNamingManipulations)
        if isfield(pieces, 'presentationSpecimen')
            % read as edges (ndi.vintage.prefetchElementFields)
            specimen = pieces.presentationSpecimen.entity;
        elseif isfield(pieces, 'presentationDocs')
            specimen = specimenOf(pieces.presentationDocs);
        end
    end
end
% [v1 reads walk part_of to the organism] (Decided by Jess Haley,
% 2026-11-30, did-schema docs/plans/did_v2_go_forward_class_audit.md): the
% statement's subject may be a region part of the animal (Dab's located
% statements) or of its slice; a v1 element's subject was the animal, so the
% read walks `part_of` upward to the first organism (ndi.vintage.organismOf;
% an organism, or a subject with no `part_of`, is returned unchanged).
if ~isempty(specimen) && ~isempty(ndi_session_obj)
    org = ndi.vintage.organismOf(ndi_session_obj, {specimen});
    specimen = org(specimen);
end
f.subject_id = specimen;

% `direct` is inferred from the lineage, and BOTH direct shapes count. This
% line read `~isempty(specimen)` against the `observes` relation alone,
% which made every recording probe -- the case #30 exists for -- report
% `direct = 0` with no specimen.
f.direct = viaObservation || ~isempty(specimen);
if ~isempty(scopeKey)
    ndi.vintage.elementFieldsScope('put', scopeKey, f);
end
end

function v = classValueOf(docs)
% the first class assertion's class name, as assertionValue reads it (a
% term's name, or the text of a text assertion: ndi.vintage.elementClassValue)
v = '';
if isempty(docs)
    return;
end
v = ndi.vintage.elementClassValue(docs{1});
end

function tf = hasMembers(S, id)
% a `member_of` relation whose parent is ID ([ensemble has members]), read
% as edges where the database can (as ndi.vintage.elementLinkKind reads it)
rows = edgeRows(S, elementRelationQuery('member_of') & ...
    (ndi.query('', 'depends_on', 'parent_id', id) | ...
     ndi.query('', 'depends_on', 'parent', id)), {'parent_id', 'parent'});
tf = ~isempty(rows);
end

function target = parentOf(docs)
% the first relation's parent, as relationTarget reads it
target = '';
if isempty(docs)
    return;
end
target = docs{1}.dependency_value('parent_id', 'ErrorIfNotFound', 0);
if isempty(target)
    target = docs{1}.dependency_value('parent', 'ErrorIfNotFound', 0);
end
end

function docs = recordingsOnly(docs, S)
% the recording observations among DOCS ([probe subject read from recordings
% only]; ndi.migrate.internal.recordingObservation), in their order. An
% observation of the spike-time variable (GO:0001508) is a sorted unit's
% train, not a recording, only when its subject is a sorted unit: [spike
% times share one variable, the subject decides] (Jess Haley, 2026-11-30,
% did-schema docs/plans/did_v2_go_forward_class_audit.md). Those subjects
% are read from session S, in one search.
if isempty(docs)
    docs = {};
    return;
end
R = ndi.migrate.internal.recordingObservation;
props = cellfun(@(d) ndi.v2.props(d), docs, 'UniformOutput', false);
spikeVariable = cellfun(@(p) R.hasSpikeTimesVariable(p), props);
units = containers.Map('KeyType', 'char', 'ValueType', 'logical');
if any(spikeVariable) && ~isempty(S)
    subjects = cellfun(@(p) char(ndi.migrate.internal.etaShape.aboutId(p)), ...
        props(spikeVariable), 'UniformOutput', false);
    units = R.unitIdsInSession(S, subjects);
end
keep = cellfun(@(p) R.is(p, units), props);
docs = docs(keep);
end

function [specimen, found] = specimenOf(docs)
% the first observation's entity, as specimenViaInstrument reads it
specimen = '';
found = false;
if isempty(docs)
    return;
end
found = true;
specimen = ndi.v2.edgeIds(ndi.v2.props(docs{1}), 'entity_id');
if isempty(specimen), specimen = ''; else, specimen = specimen{1}; end
end

% ===================== helpers =============================================

function v = assertionValue(ndi_session_obj, docId, statementQuery)
%ASSERTIONVALUE The value of one kind assertion, or '' when absent.
%   ABSENCE IS NOT AN ERROR HERE: the migrator writes each assertion only
%   when the source field was non-empty, so a missing one means the v1
%   element had nothing to say. Returning '' reproduces exactly what the
%   v1 read would have produced from an empty field. STATEMENTQUERY picks
%   the assertions (ndi.vintage.elementClassStatementQuery: the variable by
%   the node EMPTY:0000401 or the old name 'ndi element class', [variable
%   terms batch 1]; the value a term or, since [fixture terms F17-F20] F19,
%   text), and ndi.vintage.elementClassValue reads either value.
v = '';
q = statementQuery & ndi.v2.entityQuery(docId);
docs = ndi_session_obj.database_search(q);
if isempty(docs)
    return;
end
v = ndi.vintage.elementClassValue(docs{1});
end

function v = elementTypeValue(ndi_session_obj, docId, entityType)
%ELEMENTTYPEVALUE The v1 `type`: the `element type` assertion, else the kind,
%   else, for a sorted unit (entity type `cell` or `group`), 'spikes'.
%   Decided by Jess Haley, did-schema V_eta_go_forward_class_audit.md,
%   [element type is a device kind term], [element types batch 1] ..
%   [element types batch 4]: DID-matlab PR #304 drops the `element type`
%   assertion where the device kind alone rebuilds the v1 word. Both
%   assertions are fetched in one search; ndi.vintage.elementTypeOf picks
%   (the `element type` assertion first). '' when neither is there, as
%   before.
kindVar = ndi.vintage.equipmentTypeVariable();
q = ndi.v2.statementQuery('assertion', 'term') & ...
    (ndi.v2.fieldQuery({'statement', 'variable.name'}, 'exact_string', ...
        ndi.vintage.elementLabel('type')) | ...
     ndi.v2.fieldQuery({'statement', 'variable.node'}, 'exact_string', kindVar.node) | ...
     ndi.v2.fieldQuery({'statement', 'variable.name'}, 'exact_string', kindVar.name)) & ...
    ndi.v2.entityQuery(docId);
docs = ndi_session_obj.database_search(q);
[v, ~, needsMode] = ndi.vintage.elementTypeOf(docs, entityType);
if needsMode
    v = ndi.vintage.elementTypeOf(docs, entityType, ...
        recordingModes(ndi_session_obj, docId));
end
end

function modes = recordingModes(ndi_session_obj, elementId)
%RECORDINGMODES The method terms of the observations this element made.
%   The recording or imaging mode of a patch, sharp or imaging element is
%   the `method.term` of its recording observations (`instrument_id` the
%   element): DID-matlab resolveEpochProbemap, recordingModeMethod
%   ([element type is a device kind term], [recording mode terms], Decided
%   by Jess Haley, did-schema did_v2_go_forward_class_audit.md). Each
%   observation's method is read inline or through its `method_id`
%   (ndi.v2.methodOf). ndi.vintage.elementTypeOf keeps only the terms that
%   are a mode of the element's kind. {} when the element made none.
modes = {};
q = ndi.v2.isaQuery('observation') & ...
    ndi.query('', 'depends_on', 'instrument_id', elementId);
docs = ndi_session_obj.database_search(q);
for k = 1:numel(docs)
    m = ndi.v2.methodOf(ndi_session_obj, ndi.v2.props(docs{k}), 'interaction');
    if isstruct(m.term) && ~isempty(m.term)
        modes{end+1} = m.term; %#ok<AGROW>
    end
end
end

function [specimen, found] = specimenViaInstrument(ndi_session_obj, elementId)
%SPECIMENVIAINSTRUMENT The specimen named by the observation this element made.
%
%   T7 puts the two roles on different edges: `subject_id` is the PATIENT
%   (whose value was measured) and `instrument_id` is the AGENT (what
%   measured it). #30 migrates a raw recording as a
%   `<modality>_observation` with `subject_id` = the specimen and
%   `instrument_id` = the element -- so from the element, the specimen is
%   one hop out along the instrument edge, backwards.
%
%   FOUND is returned separately from SPECIMEN and is NOT `~isempty`:
%   an observation exists only for a DIRECT element (element.m guards the
%   call with `if isDirect`), so its presence settles `direct` even in the
%   pathological case where the specimen edge came back blank. Conflating
%   the two is the mistake this whole helper exists to undo.
%
%   `subject_observation` is queried rather than each `<modality>_observation`
%   name: the modality is chosen per element type by jRecordingModality, and
%   enumerating those here would put a second copy of that table in a second
%   repository.
%   RECORDING OBSERVATIONS ONLY. Decided by Jess Haley, 2026-11-30 [probe
%   subject read from recordings only] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): only a recording
%   observation made with the element counts, the set
%   ndi.migrate.internal.recordingAttribution re-attributes under [recording
%   attribution only for recordings] (ndi.migrate.internal.recordingObservation).
%   A sorted unit's spike-time observation names the probe as its instrument
%   and is about the unit: read as the probe's subject, 20211116's
%   never-ingested n-trode read its unit (end-to-end run 45846030741), and
%   its carried v1 subject was never asked. Neither the subject nor FOUND
%   comes from such an observation.
specimen = '';
found = false;
q = ndi.migrate.internal.recordingObservation.query() & ...
    ndi.query('', 'depends_on', 'instrument_id', elementId);
docs = recordingsOnly(ndi_session_obj.database_search(q), ndi_session_obj);
if isempty(docs)
    return;
end
found = true;
specimen = ndi.v2.edgeIds(ndi.v2.props(docs{1}), 'entity_id');
if isempty(specimen), specimen = ''; else, specimen = specimen{1}; end
end

function specimen = specimenViaManipulation(ndi_session_obj, elementId)
%SPECIMENVIAMANIPULATION The animal the manipulations made with an element name.
%   A converted stimulus presentation is a `manipulation` with value kind
%   `item`: instrument_id the stimulator (v1 `stimulus_element_id`),
%   entity_id the animal (ndi.migrate.internal.stimulusPresentationToItem);
%   a bath is a `manipulation` with value kind `formulation`, instrument_id
%   the stimulator, entity_id the stimulator's subject
%   (ndi.migrate.internal.stimulusBathToBath); a per-epoch Stimulator
%   manipulation (value kind `term`, DID-matlab resolveEpochProbemap) names
%   the row's subject. NDI's second pass carries the element's v1 subject
%   unless every manipulation made with it names that one animal
%   ([no observes relation in v2]; ndi.migrate.internal.observesRetirement),
%   so the first one's entity is the subject. '' when none.
specimen = '';
q = ndi.vintage.subjectNamingManipulations() & ...
    ndi.query('', 'depends_on', 'instrument_id', elementId);
docs = ndi_session_obj.database_search(q);
if isempty(docs)
    return;
end
specimen = specimenOf(docs);
end

function target = relationTarget(ndi_session_obj, childId, relationName)
%RELATIONTARGET The `parent` of a directed_relation whose child is CHILDID.
%   The relation name is `directed_relation.relation.name` -- an
%   ontology_term with an empty node, exactly like the kind assertions.
%   Read from the migrator rather than guessed:
%
%       +migrators_j/element.m, lineageRelation()
%           rel.directed_relation = struct('relation', jOntologyTerm('', relationName));
%           rel.depends_on = [struct('name','child', ...), struct('name','parent', ...)]
%
%   On did-schema #88 the edges are `child_id` and `parent_id`
%   (did2.build.directedRelation); both spellings are read.
%
%   The name test runs IN THE QUERY, so a session with many relations does
%   not pull them all into MATLAB to filter.
target = '';
q = ndi.query('', 'isa', 'directed_relation', '') & ...
    ndi.v2.vocabQuery({'directed_relation', 'relation'}, 'relation', relationName) & ...
    (ndi.query('', 'depends_on', 'child_id', childId) | ...   % did-schema #88
     ndi.query('', 'depends_on', 'child', childId));
docs = ndi_session_obj.database_search(q);
if isempty(docs)
    return;
end
% the parent edge by the same two names as the child edge above: did-schema
% #88 `parent_id` first, then the earlier `parent`. Reading `parent` alone
% returned '' for every #88 relation, so a migrated sorted unit had no
% underlying element and no epoch beneath its own (VH-Lab/NDI-matlab#785,
% ndi.unittest.migrate.TestReadTimeseriesEquivalence).
target = docs{1}.dependency_value('parent_id', 'ErrorIfNotFound', 0);
if isempty(target)
    target = docs{1}.dependency_value('parent', 'ErrorIfNotFound', 0);
end
end
