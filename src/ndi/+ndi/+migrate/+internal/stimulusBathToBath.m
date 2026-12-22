function [bathBody, timeRefBody, extraBodies, anchorInfo] = stimulusBathToBath(v1Body, resolver, targetVersion)
%STIMULUSBATHTOBATH Assemble a `bath` (+ epoch time reference) from a legacy
%   stimulus_bath, using session/element context.
%
%   ---------------------------------------------------------------------
%   ON did-schema #88 (the V_eta target since 2026-10-21) -- READ THIS FIRST
%   ---------------------------------------------------------------------
%   The V_eta branch emits #88's shape, mirroring DID-matlab's
%   did2.convert.resolveDeferredBaths/makeBathVEta (the DID-side assembler of
%   the same class on #88):
%
%     bathBody     a `manipulation` with the `formulation` value kind, its
%                  value the formulation document below through a `value_id`
%                  edge and its own `value` empty -- NOT a dose: "A bath is a
%                  manipulation whose value is the formulation (pointed at
%                  through `value_id`), not a dose; a dose always has an
%                  amount" (Jess Haley, 2026-10-21). Source id PRESERVED, about
%                  the stimulator element's subject (`entity_id`), the
%                  stimulator as `instrument_id` (T7).
%     timeRefBody  a `relative_time_reference` (#88: the placeholder class
%                  `epoch_bounded_reference` is GONE, so it cannot be emitted
%                  even transiently -- it would quarantine on validation) that
%                  says "during the session": `referent_id` is the session id,
%                  which IS the session entity's base.id on #88
%                  (V_eta_relation_inheritance_plan.md item 4). The epoch is
%                  not lost: ANCHORINFO carries the stimulator's epoch string
%                  and clock, and ndi.migrate.internal.epochAnchorFold
%                  re-points the anchor at the epoch entity did2.convert.
%                  epochMint mints (id PRESERVED), which is the two-phase shape
%                  the placeholder used to give. If the fold cannot resolve the
%                  epoch, the bath stays anchored to its session -- valid, and
%                  exactly what the DID-side assembler writes.
%     extraBodies  one `chemical` per mixture row and the `formulation` naming
%                  them (`ingredient_id`, ordered; each ingredient entry holds
%                  the row's amount as a concentration with its source unit as
%                  a term). A pH or osmolarity row is a property of the whole
%                  mixture and lands on the formulation's `ph` / `osmolarity`,
%                  as DID-side does.
%     anchorInfo   struct {anchor_id, session_id, epoch_string, epoch_clock,
%                  document_ids, v1_body, clock_owner_id} for epochAnchorFold;
%                  [] when no anchor was minted. clock_owner_id is the
%                  stimulator's acquisition system for the epoch
%                  (resolver.acquisitionSystemOfElement; '' when not exactly
%                  one), whose time the fold takes when the epoch holds
%                  several on the bath's clock ([device clocks on one epoch]).
%
%   The mixture table is read with DID-side's parser (quoted names that hold
%   commas; the header row is not a chemical) -- the pre-#88 reader split on
%   every comma and read the header as a chemical named "ontologyName".
%   Its terms pass through DID-matlab's own correction tables,
%   did2.convert.bathTermCorrections ([NDI's bath converter uses the same
%   tables], Jess Haley, 2026-11-30, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486),
%   called, not copied, as did2.convert.resolveDeferredBaths calls them: a v1
%   NCIm chemical with a ChEBI row is written under its ChEBI node and
%   registered name, an NCIm-only chemical under its NCIm node and registered
%   name ([bath chemicals take ChEBI]); `OM:MolarVolumeUnit` "Molar" is written
%   as `om:molar` "molar" and `OM:Acidity` "pH" as `UO:0000196` "pH" ([bath
%   units corrected, not synonyms]); any other term as
%   did2.convert.registeredTerm gives it (unchanged when it is not
%   registered). The canonical (`molar`, `osmolar`) is still computed from the
%   unit name v1 wrote. NDI keeps no round trip of its own for a bath: the
%   round trip is DID-matlab's did2.convert.roundtrip.stimulus_bath, which
%   reverses the same tables ('v1chemical', 'v1unit'). This assembler builds
%   its documents as structs, not through did2.build, so no term check runs on
%   them here: an unregistered chemical is written as v1 gave it.
%   The bath's LOCATION (Jess Haley, 2026-10-21, replacing D3's located-by-
%   default): "Any statement about an anatomical region of a subject targets
%   that region's part entity ... A statement about the whole subject (a
%   whole-prep or whole-slice bath, i.e. the generic 'bath' location
%   NCIm:C0179246) targets the subject." So a bath at an ANATOMICAL location
%   (a Marder compartment: 'upper' UBERON:8910017-22, 'lower' UBERON:8910010)
%   gets an `anatomical location` term observation CO-ANCHORED with the bath
%   (it shares the bath's time reference), which
%   ndi.migrate.internal.pathSPromotion turns into the compartment's part
%   entity and moves the bath onto; a GENERIC bath location (node
%   NCIm:C0179246, or a name 'bath') gets none, so the bath stays on the
%   subject -- every Dabrowska bath, and Marder's 'bath', which is what
%   the Dabrowska map's sliceTetanus matches. The test is the one did2.convert.migrators_j's
%   jTreatmentRoute uses. A bath with NO anchor (no epoch, or a no_time clock)
%   has nothing to co-anchor on and gets no site observation: it stays on the
%   subject (a gap, not a decision).
%
%   ---------------------------------------------------------------------
%   STATUS: the V_eta changes below (the time-anchor guard, the `instrument_id`
%   edge and the two-phase note) were WRITTEN 2026-08-11 IN A CONTAINER WITH NO
%   MATLAB. THEY HAVE NOT BEEN EXECUTED. test-eta-migrate.yml is the first
%   thing that will have an opinion about them.
%   ---------------------------------------------------------------------
%
%   The per-document converter (did2.convert.migrators_i.stimulus_bath /
%   migrators_e.stimulus_bath) defers stimulus_bath with
%   did2:convert:needsSessionContext, because a `bath`
%   (pharmacological_manipulation) must be emitted complete and two of its
%   required parts can only be obtained by following the stimulator element:
%
%     - subject_id      : the stimulator element's subject, and
%     - time_reference  : an epoch_bounded_reference on the stimulator's epoch.
%
%   THE TIME REFERENCE IS A PASS-1 PLACEHOLDER UNDER V_eta, NOT THE FINAL MODEL.
%   ---------------------------------------------------------------------
%   The signed time-reference decision (DID-schema
%   schemas/V_eta_time_reference_model_plan.md, TEAM-SIGN-OFF [time_reference],
%   2026-08-08) collapses eight reference classes to TWO --
%   `absolute_reference` + `relative_reference` -- and its migration table
%   (line 195) retires `epoch_bounded_reference` into `relative_reference`.
%
%   This function STILL mints an `epoch_bounded_reference`, deliberately, for
%   the reason the plan itself gives:
%
%       "A pass-1 migrator knows the epoch STRING ... but not the
%        `acquisition_epoch` DOCUMENT id, so it cannot populate `relative_to`.
%        ... the string is the pass-1 handle; the edge is the pass-2
%        resolution."
%
%   `relative_reference.relative_to` is REQUIRED and the RequiredDependencies
%   strict check is ARMED, so emitting a `relative_reference` here -- where no
%   `epoch` document exists yet, because did2.convert.epochMint is step (5) of
%   the second pass and this assembler is step (1) -- would emit a blank
%   required edge and QUARANTINE the document. The placeholder carries the
%   epoch STRING and `ndi.migrate.internal.epochAnchorFold` upgrades it to a
%   `relative_reference` anchored to the minted `epoch`, base.id PRESERVED.
%   This is the same two-phase shape jSessionAnchor + resolveSessionAnchors
%   use one referent over. UNTIL THAT FOLD WAS WRITTEN, NOTHING ANYWHERE
%   CONSUMED THIS CLASS -- it was minted, fully populated, and carried straight
%   into migrated output. (Written, not yet run: see STATUS above.)
%
%   THE FOLD IS NOT UNCONDITIONAL, SO THE RETIREMENT IS NOT UNCONDITIONAL.
%   ---------------------------------------------------------------------
%   Recorded here so the next person does not re-derive it. What this function
%   mints CAN reach a database as the retired class, and the path is short:
%
%       epochMint refuses to mint an `epoch` for a session id with no `session`
%       DOCUMENT in the batch (DID-matlab +did2/+convert/epochMint.m:349-353,
%       counted as `skipped_no_session_document`)
%         -> epochAnchorFold cannot resolve the (session, epoch-string) pair,
%            refuses (`refused_no_epoch_document`) and LEAVES THE BODY ALONE
%         -> ndi.migrate.local writes it to <target>.sqlite with every other
%            migrated document (local.m, `db.add(convertResult.migrated, ...)`).
%
%   That refusal is CORRECT -- DISCOVERY MODE: a subset batch need not carry the
%   `session` document, absence is not evidence, and a guessed `relative_to`
%   would be a blank required edge and therefore a quarantine. Production is the
%   resolving case: `ndi.session.dir` creates and PERSISTS a `session` document
%   on first open, so a real session directory has one.
%
%   BOTH BRANCHES ARE PINNED FROM THIS EMITTER, THROUGH THE REAL PIPELINE, in
%   tests/+ndi/+unittest/+migrate/TestMigrateLocalEta.m --
%   `testEpochAnchorFoldsToRelativeReferenceWithItsIdPreserved` (folds; base.id
%   preserved; 0 orphans) and
%   `testWithoutASessionDocumentTheRetiredAnchorReachesTheDatabase` (refuses;
%   the retired class is in the database and its id still resolves). Those are
%   the tests to read before changing anything in the `if mintReference` block
%   below: TestEpochAnchorFold's 27 methods all run on a HAND-BUILT
%   transcription of that block and cannot see it move.
%
%   The stimulator is used ONLY as the time referent and the subject source; no
%   other connection is kept (the result is a plain `bath`, not a
%   `stimulus_bath`). This function does that session-aware assembly; it is
%   called by ndi.migrate.local on each body that v1_to_v2 deferred with reason
%   did2:convert:needsSessionContext.
%
%   Inputs:
%     v1Body        - the legacy stimulus_bath document body (struct), carrying:
%                       depends_on            : stimulus_element_id (stimulator)
%                       epochid.epochid       : the stimulator's epoch id
%                       stimulus_bath.location, stimulus_bath.mixture_table
%                       base.{id, session_id, datestamp}
%     resolver      - struct of session-aware lookups (from ndi.migrate.local):
%                       .subjectOfElement(elementId)            -> subject_id
%                       .epochClockOfElement(elementId, epochId)-> clocktype
%     targetVersion - 'did_v2' (the default and the only target; see
%                     did2.convert.isV2Set). Any other name is an error
%                     (ndi:migrate:unsupportedTarget). The V_zeta / V_epsilon
%                     `bath` shapes were deleted with did-schema #88 (did-schema
%                     OPEN_WORK #128; VH-Lab/NDI-matlab#1183), as DID-matlab's
%                     resolveDeferredBaths deleted its own.
%
%   Outputs:
%     bathBody     - the manipulation document body: a `manipulation` valued
%                    by its `formulation`.
%     timeRefBody  - the relative_time_reference document the manipulation
%                    depends_on, or [] when it declines to anchor (see
%                    NO TIMES => NO REFERENCE below). A caller must drop an
%                    empty body rather than pass it on; ndi.migrate.local's
%                    assembleDeferred does.
%
%   The bath preserves the source stimulus_bath's base.id, so inbound
%   references to the legacy document resolve to the migrated bath.
%
%   See also: ndi.migrate.local, ndi.migrate.internal.bodyResolver,
%   ndi.migrate.internal.epochAnchorFold, did2.convert.epochMint,
%   did2.convert.migrators_i.stimulus_bath.

arguments
    v1Body   (1,1) struct
    resolver (1,1) struct
    targetVersion (1,:) char = 'did_v2'
end

stimulatorId = dependencyValue(v1Body, 'stimulus_element_id');
epochId      = epochIdOf(v1Body);
sessionId    = ndi.migrate.internal.sessionOf(v1Body);
datestamp    = baseField(v1Body, 'datestamp', '');
bathId       = baseField(v1Body, 'id', '');
if isempty(bathId)
    % a bath stating no id: derived from its body, not random
    % ([migration reliability practices] (b), Jess Haley, 2026-10-26)
    bathId = did2.convert.mintId('stimulus bath', did2.convert.mintKey(v1Body));
end

% --- resolve the session/element context (the reason this is NDI-layer) -----
subjectId  = resolver.subjectOfElement(stimulatorId);
% the clock record, then the ingested epoch table of the daq system whose
% probe map names the stimulator (Decided by Jess Haley, 2026-12-18 [bath
% clock from the ingested epoch table], did-schema
% did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#701), as
% resolveDeferred's carry-157 check reads it
epochClock = resolver.epochClockOfElement(stimulatorId, epochId, ...
    'IngestedEpochTable', true);
% NO CLOCK RECORD => NOT ASSEMBLED. [one-reading quick answers] Q2 and [no
% invented values] (Jess Haley, 2026-10-26, did-schema
% did_v2_go_forward_class_audit.md; built 2026-11-26, audit batch 2 (b)): a
% bath whose epoch has no clock record for its stimulator is carried as v1,
% never anchored on an assumed 'dev_local_time'. ndi.migrate.local's
% resolveDeferred carries it (carry-157) before calling this; reaching here
% with an epoch string and no clock is a caller defect, and refused.
if ~isempty(epochId) && isempty(epochClock)
    error('ndi:migrate:bathNoClockRecord', ...
        ['stimulus_bath %s: epoch "%s" has no clock record for its stimulator ' ...
         '%s; it is carried as v1, not assembled ([one-reading quick answers] Q2).'], ...
        bathId, epochId, stimulatorId);
end
% WHOSE CLOCK. [device clocks on one epoch] (Jess Haley, 2026-10-26,
% did-schema did_v2_go_forward_class_audit.md): an epoch several systems
% read holds one time per system on a device clock. The bath's clock is its
% stimulator's acquisition system's (the daq system whose probe map names
% the stimulator for the epoch, the one [bath clock from the ingested epoch
% table] reads), so its row names that system, as a presentation's row does
% (ndi.migrate.local resolveStimulusPresentations), and epochAnchorFold takes
% that device's time when the clock alone names several ('' when not exactly
% one system, or when the resolver cannot say).
clockOwner = '';
if ~isempty(epochId) && ~isempty(epochClock) && isfield(resolver, 'acquisitionSystemOfElement')
    clockOwner = char(resolver.acquisitionSystemOfElement(stimulatorId, epochId));
end

% --- time reference (vetaBath, below) --------------------------------------
% A `relative_time_reference` "during the session", which epochAnchorFold
% re-points at the stimulator's epoch (the header's "READ THIS FIRST" block).
%
% NO TIMES => NO REFERENCE. The signed plan's rule: a reference
% that cannot name a time is a hollow document -- it validates, it is counted,
% and it says nothing, which is precisely what did2.validate.silentLoss and the
% FRAGMENT detector exist to catch. Two cases here, and both are real:
%
%   * NO EPOCH STRING. `epochid.epochid` is mustBeNonEmpty on the V_eta schema,
%     so an empty one is a QUARANTINE today; declining to mint turns a
%     quarantined document into an honest absence.
%   * epoch_clock == 'no_time'. bodyResolver.epochClockOfElement reads this
%     straight off an `element_epoch` / `epochclocktimes` document, and
%     'no_time' is NDI's way of saying the thing keeps no time at all
%     (+file/navigator.m:185 "filenavigator does not keep time"). It is an
%     epoch_clock assertion, never a timeline a time is expressed on.
%
% In both cases `time_reference_1` is simply OMITTED from the manipulation --
% it is an OPTIONAL dependency (subject_interaction declares time_reference_#
% with mustBeNonEmpty false), so the absence costs nothing and asserts nothing.
extraBodies = {};
anchorInfo  = [];

if ~did2.convert.isV2Set(targetVersion)   % 'did_v2' ([V_eta not kept as an alias])
    error('ndi:migrate:unsupportedTarget', ...
        ['stimulusBathToBath assembles did_v2 only; TargetVersion "%s" has ' ...
         'no bath model (the earlier schema sets were deleted, did-schema #88).'], ...
        targetVersion);
end
[bathBody, timeRefBody, extraBodies, anchorInfo] = vetaBath(v1Body, ...
    stimulatorId, epochId, sessionId, datestamp, bathId, subjectId, epochClock, ...
    clockOwner);
end

function [dose, anchor, extra, anchorInfo] = vetaBath(v1Body, stimulatorId, ...
        epochId, sessionId, datestamp, bathId, subjectId, epochClock, clockOwner)
%VETABATH The did-schema #88 bath: manipulation valued by a formulation + chemicals,
%   anchored "during the session" until epochAnchorFold re-points the anchor at
%   the stimulator's epoch (see the header).
S = ndi.migrate.internal.etaShape;
common = {'SessionId', sessionId, 'Datestamp', datestamp};

% NO TIMES => NO REFERENCE. The signed plan's rule: a reference that cannot
% name a time is a hollow document. A `no_time` clock, or no epoch string at
% all, mints none (the dose then has no time reference; `time_reference_id` is
% min_count 1 on interactions, so validation reports it rather than this
% function hiding it).
anchor = [];
anchorInfo = [];
trIds = {};
if ~isempty(epochId) && ~strcmp(epochClock, 'no_time')
    if did2.convert.timeModel()
        % THE TIME MODEL (did-schema #449, #306): the session's one shared
        % time (did2.convert.sessionTime; [shared times have content-derived
        % ids]), which epochAnchorFold never moves: it re-points this bath's
        % documents (anchorInfo.document_ids) at the epoch's time on its
        % clock ([a bath on an epoch names the epoch's time on its clock],
        % Jess Haley, 2026-12-02)
        anchor = did2.convert.sessionTime(char(sessionId));
    else
        anchor = S.relativeTimeReference(sessionId, struct('relation', ...
            S.term('time:intervalDuring', 'intervalDuring')), common{:});
    end
    trIds = {ndi.document.idOf(anchor)};
    anchorInfo = struct('anchor_id', ndi.document.idOf(anchor), 'session_id', sessionId, ...
        'epoch_string', epochId, 'epoch_clock', epochClock, 'document_ids', {{}}, ...
        'v1_body', v1Body, 'clock_owner_id', clockOwner);
end

mixture = parseMixture88(v1Body);
extra = {};
ids = {};
entries = {};
props = struct();
gaps = struct('field', {}, 'reason', {});
for i = 1:numel(mixture)
    chem = mixture(i).chemical;
    if isempty(chem.node) && isempty(chem.name)
        continue;
    end
    a = mixture(i).amount;
    % [bath units corrected, not synonyms] (Jess Haley, 2026-11-30), through
    % DID-matlab's table ([NDI's bath converter uses the same tables], Jess
    % Haley, 2026-11-30): the unit as written; the canonicals below still read
    % the unit name v1 wrote
    unitTerm = did2.convert.bathTermCorrections('unit', ...
        a.source_unit.node, a.source_unit.name);
    if strcmpi(chem.name, 'pH') && isfinite(a.source_value)
        props.ph = struct('ph', a.source_value, did2.build.sourceNumericField(), a.source_value, ...
            'source_unit', unitTerm, 'approximate', false);
        continue;
    end
    if any(strcmpi(chem.name, {'osm', 'osmolarity'})) && isfinite(a.source_value)
        props.osmolarity = struct(did2.build.sourceNumericField(), a.source_value, ...
            'source_unit', unitTerm, 'approximate', false);
        if isempty(a.source_unit.node) && isempty(a.source_unit.name)
            % no unit stated: none written (as an ingredient's concentration)
            props.osmolarity = rmfield(props.osmolarity, 'source_unit');
        end
        % [bath concentration prefixes convert to molar] (Jess Haley,
        % 2026-11-12), as DID-matlab resolveDeferredBaths reads it (PR #456):
        % a unit that is osmolar with a known SI prefix gets the canonical
        % `osmolar` (osmoles per litre, arithmetic only); any other unit (a
        % bare "mOsm" says neither per litre nor per kg; "mOsm/kg" is
        % osmolality) or none is a gap in the run's migration report
        [osm, osmOk] = ndi.migrate.internal.bathPrefixedValue( ...
            a.source_value, a.source_unit.name, 'osmolar');
        if osmOk
            props.osmolarity.osmolar = osm;
        else
            gaps(end+1) = struct('field', 'formulation.value.osmolarity.osmolar', ...
                'reason', sprintf(['the source states the osmolarity %s in the ' ...
                'unit "%s", which is not osmoles per litre with a known prefix, ' ...
                'so no canonical value is computed'], ...
                num2str(a.source_value, 17), strtrim(char(a.source_unit.name)))); %#ok<AGROW>
        end
        continue;
    end
    c = struct();
    c.document_class = S.docClass('chemical');
    c.depends_on = S.noEdges();
    c = S.rootFields(c, '', datestamp);
    % [bath chemicals take ChEBI] (Jess Haley, 2026-11-30), through
    % DID-matlab's table ([NDI's bath converter uses the same tables])
    sub = did2.convert.bathTermCorrections('chemical', chem.node, chem.name);
    c = S.put(c, 'chemical', struct('value', struct('substance', sub)));   % flat (did-schema #569)
    c = ndi.migrate.internal.withSessionId(c, sessionId);
    extra{end+1} = c; %#ok<AGROW>
    ids{end+1} = ndi.document.idOf(c); %#ok<AGROW>
    e = struct();
    if isfinite(a.source_value)
        conc = struct(did2.build.sourceNumericField(), a.source_value, 'approximate', false);
        if ~isempty(a.source_unit.node) || ~isempty(a.source_unit.name)
            conc.source_unit = unitTerm;
        end
        % the canonical slot: a molar unit with a known SI prefix, the number
        % converted to molar ([bath concentration prefixes convert to molar],
        % Jess Haley, 2026-11-12). A unit that cannot be read so carries the
        % bath before it gets here (ndi.migrate.local's resolveDeferred,
        % bathUnreadUnitRows); a number with no unit has no canonical and is
        % a gap ([canonical absent only as needs info]), as DID-matlab
        % resolveDeferredBaths writes both (PR #456)
        [m, ok] = ndi.migrate.internal.bathPrefixedValue( ...
            a.source_value, a.source_unit.name, 'molar');
        if ok
            conc.molar = m;
        elseif isempty(strtrim(char(a.source_unit.name)))
            gaps(end+1) = struct('field', sprintf( ...
                'formulation.value.ingredients(%d).concentration.canonical', ...
                numel(entries) + 1), 'reason', sprintf(['the source states the ' ...
                'number %s with no unit, so no canonical value is computed'], ...
                num2str(a.source_value, 17))); %#ok<AGROW>
        end
        e.concentration = conc;
    end
    entries{end+1} = e; %#ok<AGROW>
end
fv = props;
f = struct();
f.document_class = S.docClass('formulation');
f.depends_on = S.noEdges();
for k = 1:numel(ids)
    f = S.addEdge(f, 'ingredient_id', ids{k});
end
f = S.rootFields(f, '', datestamp);
% `ingredients` is a STRUCT ARRAY, as the schema declares it and as did2.build
% writes it. Left a cell of per-row structs, the value rule
% (value_inline_or_body) reads it as blank and quarantines the formulation, so
% the bath's `value_id` names nothing (e2e run 39668356516).
fv.ingredients = rowsToStructArray(entries);
f = S.put(f, 'formulation', struct('value', fv));   % flat (did-schema #569)
f = ndi.migrate.internal.withSessionId(f, sessionId);
extra{end+1} = f;
% the gaps go in the run's migration report under the formulation's id
% ([gap accepted when the report lists it]), as did2.build.document's 'Gaps'
% option lists them for DID-matlab's assembler
for k = 1:numel(gaps)
    did2.convert.migrationReport('gap', ndi.document.idOf(f), 'formulation', ...
        did2.build.gapPath(gaps(k).field, 'formulation'), gaps(k).reason);   % the schema's layout
end

% A bath is NOT a dose: "A bath is a manipulation whose value is the
% formulation (pointed at through `value_id`), not a dose; a dose always has an
% amount" (Jess Haley, 2026-10-21; did-schema V_eta_go_forward_class_audit.md).
% So the manipulation's value kind is `formulation`, its own `value` stays
% empty, and the formulation document above is its value through `value_id`
% (DID-matlab resolveDeferredBaths, ff6d542, builds the same shape).
% The variable is the general bath-solution term, not the first mixture row:
% Decided by Jess Haley, 2026-10-26 [bath is two statements] ("the generic
% stage, a manipulation 'the subject sat in this solution': variable a general
% bath-solution term, value the whole formulation, written for every bath";
% "The variable is no longer the first mixture row") and 2026-10-27 [bath
% solution minted] (EMPTY:0000409 "bath solution"; did-schema
% V_eta_go_forward_class_audit.md, term registry row). The ingredient really
% changed is the dataset map's separate manipulation, not this one.
dose = S.statement('manipulation', 'formulation', subjectId, bathSolutionVariable(), [], ...
    'Id', bathId, 'InstrumentId', stimulatorId, 'TimeReferenceIds', trIds, ...
    'Edges', {'value_id', ndi.document.idOf(f)}, common{:});

% an anatomical bath location: the site observation pathSPromotion promotes
loc = locationTerm(v1Body);
if ~isempty(trIds) && ~isempty([char(loc.node) char(loc.name)]) && ~isGenericBath(loc)
    extra{end+1} = S.statement('observation', 'term', subjectId, ...
        S.anatomicalLocationVariable(), loc, ...
        'TimeReferenceIds', trIds, common{:});
end
if ~isempty(anchorInfo)
    % the bath's documents (the dose, its formulation and chemicals, the
    % site observation): epochAnchorFold re-points those that name the
    % anchor, or, in the time model with no epoch time on the bath's clock,
    % carries the bath whole as v1 in their place (carry-157); v1_body is
    % the v1 document it carries
    ids = {char(ndi.document.idOf(dose))};
    for k = 1:numel(extra)
        if isstruct(extra{k}) && ~isempty(ndi.document.idOf(extra{k}))   % either layout
            ids{end+1} = char(ndi.document.idOf(extra{k})); %#ok<AGROW>
        end
    end
    anchorInfo.document_ids = ids;
end
end

function tf = isGenericBath(loc)
%ISGENERICBATH The whole-prep / whole-slice bath location: node NCIm:C0179246
%   (compared as a CURIE key, so the prefix's spelling does not matter) or a
%   name 'bath' -- did2.convert.migrators_j's jTreatmentRoute test, the
%   registry-label half left out (a pure assembler loads no registry).
node = strtrim(char(loc.node));
tf = strcmpi(strtrim(char(loc.name)), 'bath');
if ~tf && ~isempty(node)
    tf = strcmpi(curieKeyOf(node), curieKeyOf('NCIm:C0179246'));
end
end

function k = curieKeyOf(node)
try
    k = char(did2.schema.curieKey(node));
catch
    k = lower(node);
end
end

function mixture = parseMixture88(body)
%PARSEMIXTURE88 The bath's mixture_table rows as NDI's writer serialises them:
%   a CSV with a HEADER row (ontologyName,name,value,ontologyUnit,unitName) and
%   double-quoted names that may hold commas. Each row is {chemical {node,name},
%   amount {source_value, source_unit {node,name}}}; the header is not a row.
%   The same reader as DID-matlab did2.convert.resolveDeferredBaths.
mixture = struct('chemical', {}, 'amount', {});
if ~(isfield(body, 'stimulus_bath') && isstruct(body.stimulus_bath) ...
        && isfield(body.stimulus_bath, 'mixture_table'))
    return;
end
raw = body.stimulus_bath.mixture_table;
if ~(ischar(raw) || (isstring(raw) && isscalar(raw)))
    return;
end
lines = regexp(char(raw), '\r?\n', 'split');
for i = 1:numel(lines)
    line = strtrim(lines{i});
    if isempty(line); continue; end
    cols = csvFields(line);
    if numel(cols) < 5 || isempty(cols{1}); continue; end
    if strcmpi(cols{1}, 'ontologyName'); continue; end      % the header row
    chemical = struct('node', cols{1}, 'name', cols{2});
    amount = struct('source_value', str2double(cols{3}), ...
        'source_unit', struct('node', cols{4}, 'name', cols{5}), 'approximate', false);
    mixture(end+1) = struct('chemical', chemical, 'amount', amount); %#ok<AGROW>
end
end

function cols = csvFields(line)
%CSVFIELDS Split one CSV line on commas outside double quotes; a quoted field
%   loses its quotes and "" inside it is one ". Empty fields (",,", a trailing
%   ",") are kept, so a row's column count is its comma count + 1.
cols = {};
cur = '';
inQuote = false;
k = 1;
while k <= numel(line)
    ch = line(k);
    if inQuote
        if ch == '"'
            if k < numel(line) && line(k + 1) == '"'
                cur(end+1) = '"'; %#ok<AGROW>
                k = k + 1;
            else
                inQuote = false;
            end
        else
            cur(end+1) = ch; %#ok<AGROW>
        end
    elseif ch == '"'
        inQuote = true;
    elseif ch == ','
        cols{end+1} = strtrim(cur); %#ok<AGROW>
        cur = '';
    else
        cur(end+1) = ch; %#ok<AGROW>
    end
    k = k + 1;
end
cols{end+1} = strtrim(cur);
end

function variable = bathSolutionVariable()
%BATHSOLUTIONVARIABLE The variable of every migrated bath manipulation (V_eta):
%   EMPTY:0000409 "bath solution", as the term registry names it ([bath is two
%   statements], [bath solution minted], Jess Haley, 2026-10-26 / 2026-10-27).
variable = struct('node', 'EMPTY:0000409', 'name', 'bath solution');
end

% ===================== helpers =============================================

function v = dependencyValue(body, name)
v = '';
if isfield(body, 'depends_on') && isstruct(body.depends_on)
    for k = 1:numel(body.depends_on)
        d = body.depends_on(k);
        if isfield(d, 'name') && strcmp(d.name, name)
            if isfield(d, 'value');       v = d.value;
            elseif isfield(d, 'document_id'); v = d.document_id; end
        end
    end
end
end

function e = epochIdOf(body)
e = '';
if isfield(body, 'epochid') && isstruct(body.epochid) ...
        && isfield(body.epochid, 'epochid')
    e = body.epochid.epochid;
end
end

function v = baseField(body, name, default)
% the root's field in either layout (ndi.v2.rootField: `base.<name>` nested,
% top-level flat; did-schema #414)
v = default;
x = ndi.v2.rootField(body, name, []);
if isempty(x)
    return;
end
v = x;
end

function term = locationTerm(body)
term = struct('node', '', 'name', '');
if isfield(body, 'stimulus_bath') && isstruct(body.stimulus_bath) ...
        && isfield(body.stimulus_bath, 'location') ...
        && isstruct(body.stimulus_bath.location)
    loc = body.stimulus_bath.location;
    if isfield(loc, 'node');             term.node = loc.node;
    elseif isfield(loc, 'ontologyNode'); term.node = loc.ontologyNode; end
    if isfield(loc, 'name');             term.name = loc.name; end
end
end

function out = rowsToStructArray(rows)
%ROWSTOSTRUCTARRAY A cell of per-row structs as one struct array. A row that
%   lacks a field another row has (an ingredient with no amount beside one
%   with a concentration) gets that field empty, so no row is dropped.
out = struct([]);
if isempty(rows)
    return;
end
names = {};
for k = 1:numel(rows)
    names = union(names, fieldnames(rows{k}), 'stable');
end
for k = 1:numel(rows)
    r = rows{k};
    for j = 1:numel(names)
        if ~isfield(r, names{j})
            r.(names{j}) = [];
        end
    end
    r = orderfields(r, names);
    if isempty(out)
        out = r;
    else
        out(end+1) = r; %#ok<AGROW>
    end
end
end
