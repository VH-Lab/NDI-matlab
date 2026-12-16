function [plan, report] = epochAnchorFold(migratedStructs, epochIndex, bathAnchors)
%EPOCHANCHORFOLD Fold the NDI path's `epoch_bounded_reference` placeholders into
%   `relative_reference`, anchored to the `epoch` document did2.convert.epochMint
%   minted for the SAME (session, epoch-id string) PAIR.
%
%   ON did-schema #88: the output is a `relative_time_reference` naming its
%   referent by `referent_id`. The placeholder class is gone from #88, so the
%   bath assembler (ndi.migrate.internal.stimulusBathToBath) now mints a VALID
%   "during the session" `relative_time_reference` and hands its epoch string
%   and clock over as BATHANCHORS (struct array {anchor_id, session_id,
%   epoch_string, epoch_clock}); this fold re-points each such anchor at the
%   epoch entity for that (session, epoch string) pair, id PRESERVED, with the
%   same clock rules as the placeholders. Refused bath anchors stay anchored to
%   their session and are counted under the same refusal reasons.
%
%   ---------------------------------------------------------------------
%   STATUS: written 2026-08-11 in a container with no MATLAB. FIRST EXECUTED the
%   same day by test-eta-migrate.yml run 31463051482 (af840428f), which is where
%   the line above this one -- "NOTHING IN THIS FILE HAS BEEN EXECUTED" -- stopped
%   being true. TestEpochAnchorFold drove it 22 times: 21 assertions green, and
%   the single red one was an off-by-one in the TEST's expected denominator (it
%   said 4 documents over a 3-document fixture), not a defect here. NO LINE OF
%   THIS FILE WAS CHANGED IN RESPONSE. Still unexecuted against a real corpus:
%   green here means self-consistent with a test by the same author, nothing more.
%
%   AND THAT LAST SENTENCE WAS THE HOLE. Every one of TestEpochAnchorFold's 27
%   methods drives this function from a HAND-BUILT body (its `anchorDoc`
%   fixture, which its own docstring calls a transcription of the emitter), so
%   the emitter could move -- rename the `epochid` block, relocate
%   `epoch_clock`, change the class version -- and all 27 would stay green while
%   production stopped folding. Two end-to-end tests now drive the REAL emitter
%   through the REAL pipeline (v1 sqlite -> deferral -> stimulusBathToBath ->
%   v1_to_v2 -> epochMint -> here -> the V_eta database), one per branch of the
%   conditional below:
%     tests/+ndi/+unittest/+migrate/TestMigrateLocalEta.m
%       testEpochAnchorFoldsToRelativeReferenceWithItsIdPreserved
%       testWithoutASessionDocumentTheRetiredAnchorReachesTheDatabase
%   Written in a container with NO MATLAB; CI is their first execution.
%   ---------------------------------------------------------------------
%
%   WHY THIS EXISTS
%   ---------------------------------------------------------------------
%   `ndi.migrate.internal.stimulusBathToBath` is the ONLY site in either repo
%   that mints an `epoch_bounded_reference` DOCUMENT. Measured, working trees of
%   both repositories, 2026-08-11, BEFORE the commit that added this file:
%
%       $ cd NDI-matlab && grep -rn "epoch_bounded_reference" . | grep -v '^./.git/'
%       DENOMINATOR: 8 files, 21 lines.  Exactly ONE constructs a document
%                    class: +migrate/+internal/stimulusBathToBath, in the
%                    `if mintReference` block.
%                    The other 20 lines are comments, workflow prose and the
%                    four assertions in TestBathAssembly / TestMigrateLocalZeta
%                    / TestMigrateLocalEpsilon.
%
%       $ cd DID-matlab && grep -rn "epoch_bounded_reference" . | grep -v '^./.git/'
%       DENOMINATOR: 8 files, 15 lines.  ZERO construct a document class.
%                    +migrators_j/syncrule_mapping.m:182 writes the STRING
%                    'epoch_bounded_reference' into an INLINE `time_reference`
%                    sub-structure's `kind` field -- a field value, not a class.
%                    The rest are comments.
%
%   RE-MEASURED 2026-08-11, tracked files only (`git grep`, so the counts cannot
%   be inflated by a build directory), AFTER the commit that added this file and
%   after the end-to-end tests below. The two figures above are kept as the
%   BEFORE reading rather than overwritten -- the point of that measurement was
%   the state at the moment the gap was found -- but do not quote them as
%   current, because both have moved:
%
%       $ git -C NDI-matlab grep -c "epoch_bounded_reference" | wc -l   -> 11 files
%       $ git -C NDI-matlab grep -n  "epoch_bounded_reference" | wc -l  -> 62 lines
%       $ git -C DID-matlab grep -c "epoch_bounded_reference" | wc -l   -> 10 files
%       $ git -C DID-matlab grep -n  "epoch_bounded_reference" | wc -l  -> 18 lines
%
%   THE LOAD-BEARING PART IS UNCHANGED, and it is the only part that was ever a
%   claim about behaviour rather than about text. Mint sites, re-derived by
%   searching for the construction itself rather than for the name:
%
%       $ git -C NDI-matlab grep -n "'class_name', 'epoch_bounded_reference'"
%       src/ndi/+ndi/+migrate/+internal/stimulusBathToBath.m:166:   <- the emitter
%       tests/+ndi/+unittest/+migrate/TestEpochAnchorFold.m:437:    <- this pass's
%                                                                     OWN hand-built
%                                                                     fixture, not a
%                                                                     production site
%
%       $ git -C DID-matlab grep -n "'class_name', 'epoch_bounded_reference'"
%       (no output)
%
%   So: still exactly ONE production mint site, still ZERO in DID-matlab. The
%   growth in the line counts is comments and the new tests.
%
%   ---------------------------------------------------------------------
%   THE TWO SENTENCES ABOVE ARE FALSE AS OF 2026-08-15, AND THE WAY THEY WENT
%   FALSE IS THE POINT: A SECOND EMITTER LANDED IN THE OTHER REPOSITORY AND
%   NOTHING BROUGHT THE NEWS BACK.
%   ---------------------------------------------------------------------
%   `migrators_j/pyraview.m` now mints an `epoch_bounded_reference` HANDLE, so
%   "the ONLY site in either repo" and "ZERO in DID-matlab" are both wrong. It
%   uses `classBlock(...)` rather than a literal `'class_name', ...` pair, which
%   is why the grep above still returns no output for DID-matlab -- the census
%   was written against ONE construction idiom and a second idiom is invisible
%   to it. That is the `valid_interval` writer-check failure exactly
%   (`session.newdocument` vs `ndi.document`), arriving here through the
%   CONSTRUCTOR SHAPE instead of the class name. Re-derived 2026-08-15, both
%   idioms, tracked files only:
%
%       $ git grep -n "'class_name', 'epoch_bounded_reference'\|classBlock('epoch_bounded_reference'" -- '*.m'
%       NDI-matlab  src/ndi/+ndi/+migrate/+internal/stimulusBathToBath.m:166
%                   tests/+ndi/+unittest/+migrate/TestEpochAnchorFold.m:439
%       DID-matlab  src/did/+did2/+convert/+migrators_j/pyraview.m:177
%
%       DENOMINATOR (mentions, tracked files, not mint sites):
%         NDI 12 files / 81 lines   (was 11 / 62)
%         DID 11 files / 26 lines   (was 10 / 18)
%
%   SO THERE ARE TWO PRODUCTION MINT SITES, ONE PER REPOSITORY, AND THIS PASS
%   FOLDS BOTH. That is not luck: it keys on the CLASS, not on the emitter, and
%   `ndi.migrate.local` runs it over the whole migrated batch after
%   `did2.convert.epochMint`, so a DID-side handle is in reach by the time it
%   runs. Pinned end-to-end on real PRED documents by
%   tests/+ndi/+unittest/+migrate/TestMigrateLocalEtaPRED.m:205, which asserts
%   `epoch_bounded_reference` is ABSENT from `summary.by_class` while `:208`
%   and `:211` assert `epoch` and `relative_reference` are present.
%
%   WHAT A READER SHOULD TAKE FROM THIS, since the behaviour did not change:
%   the wrong half was a UNIQUENESS claim, and a uniqueness claim decays the
%   moment anyone anywhere adds an emitter. It cannot be maintained by the
%   author of the file it lives in. Do not re-assert "the only site" here --
%   re-run the two-idiom grep above.
%
%   And nothing folded it. `did2.convert.resolveSessionAnchors` -- the batch pass
%   that collapses the retiring reference family -- matches exactly two class
%   names and neither is this one:
%
%       $ grep -n "strcmp(anchorClass{k}, 'session_" resolveSessionAnchors.m
%       284:    isRelative = strcmp(anchorClass{k}, 'session_relative_reference');
%       285:    isBounded  = strcmp(anchorClass{k}, 'session_bounded_reference');
%
%   (Those two lines read 244/245 when this header was written; the numbers
%   moved when that file's own header was corrected, the code did not. Re-derive
%   with the grep above rather than trusting either number.)
%
%   That file's own header already named this gap in its own words -- and now
%   names the CLOSING of it, corrected on this branch (DID-matlab 5a39dde),
%   because the sentence it carried, "that nothing folds", stopped being true
%   the moment this file was wired in. It survived because the DID corpus gate does
%   not run the NDI assembler at all: it runs the coarse
%   `did2.convert.resolveDeferredBaths`, which NDI deliberately replaces
%   (stimulusBathToBath: "the LIVE-session counterpart of the coarse
%   did2.convert.resolveDeferredBaths.makeBathVeta"). Two pipelines, one
%   concept, different output classes, and no comparison between them.
%
%   WHAT THE SIGNED DECISION SAYS
%   ---------------------------------------------------------------------
%   DID-schema/schemas/V_eta_time_reference_model_plan.md, line 468:
%
%       TEAM-SIGN-OFF [time_reference]: jess@walthamdatascience.com /
%       2026-08-08 -- 8 classes collapse to absolute_reference +
%       relative_reference; anchor and extent are separated (start + duration,
%       NOT start + end); every value-level `approximate` is deleted; `clock`
%       becomes a bound ontology_term over FOUR terms and the approx_ prefix
%       de-encodes to an explicit clock_tolerance on the root.
%
%   and its migration table (line 195) lists `epoch_bounded_reference` among the
%   six folding into `relative_reference`, ids preserved.
%
%   WHY A BATCH PASS AND NOT A CHANGE AT THE MINT SITE
%   ---------------------------------------------------------------------
%   Exactly the wall `did2.convert.resolveSessionAnchors` documents, one referent
%   over:
%
%     * `relative_reference.relative_to` is REQUIRED (mustBeNonEmpty, team call,
%       fork A of the plan), and the RequiredDependencies strict check is now
%       ARMED, so a blank required edge is a QUARANTINE, not a silent pass.
%     * The referent for an epoch-scoped anchor is the `epoch` document.
%     * `epoch` documents DO NOT EXIST when stimulusBathToBath runs. The
%       assembler is step (1) of ndi.migrate.local's V_eta second pass
%       (local.m, the `resolveDeferred` call); epochMint is step (5) (the
%       `did2.convert.epochMint` call), and this pass is step (5b) between
%       epochMint and the session anchor fold.
%       A find-or-create over the whole corpus cannot be done from one document
%       -- epochMint's own header says why (a per-document mint is a duplicate
%       factory).
%
%   So pass 1 mints the placeholder it CAN fill and this pass upgrades it,
%   which is the shape the plan itself prescribes:
%
%       "A pass-1 migrator knows the epoch STRING (from the inherited `epochid`
%        block) but not the `acquisition_epoch` DOCUMENT id, so it cannot
%        populate `relative_to`. ... The existing schema already hints at the
%        pattern -- `epoch_bounded_reference` carries both the `epochid`
%        superclass and a dependency. So: the string is the pass-1 handle; the
%        edge is the pass-2 resolution."
%              -- V_eta_time_reference_model_plan.md, "Pass 1 vs pass 2"
%
%   THE KEY IS THE PAIR (base.session_id, epoch-id string). NEVER THE STRING.
%   ---------------------------------------------------------------------
%   This pass does NOT re-derive the epoch mapping. It CONSUMES the index
%   epochMint publishes on `result.epoch_mint.epoch_index`, whose rows are
%   {session_id, local_identifier, epoch_document_id} and whose key is already
%   the pair. Re-deriving it here would be a second implementation of a key
%   whose failure mode is silent. Quoted from epochMint's own header, which is
%   where the measurement lives (corpus run 31415147934, `02854c7`,
%   did2.validate.sourceCensus over 6 corpora / 221,827 v1 documents / 0
%   unreadable):
%
%       "an `epochid.epochid` string is REUSED ACROSS SESSIONS (`t00070`
%        restarts in every session directory). In corpus B that is 142 of 149
%        distinct ids -- almost the whole corpus. Grouping on the string alone
%        would FUSE epochs belonging to different sessions, which is a silent
%        merge of recordings from different animals."
%
%   epochMint carries the size of that difference in its own report as
%   `pairs_minus_strings`. I have not run a corpus, so I do not restate the
%   number here; read it off the run. One key, one implementation, and this
%   pass reads that key rather than re-deriving it.
%
%   WHAT IT REFUSES, AND WHY EVERY REFUSAL IS COUNTED
%   ---------------------------------------------------------------------
%   A refusal leaves the document EXACTLY as it is -- still an
%   `epoch_bounded_reference`, still valid, still pointed at by the manipulation
%   that depends on it. That is the state the corpus is green in today, so a
%   refusal cannot regress anything; a guess could. Refusals:
%
%     * no epoch-id string on the body            -> nothing to look up
%     * no `base.session_id`                      -> half a key is not a key
%     * the (session, string) pair is not in the  -> DISCOVERY MODE: a subset
%       index                                        batch need not contain the
%                                                    session document epochMint
%                                                    needs, and absence is not
%                                                    evidence
%     * `epoch_clock` is 'no_time'                -> NO TIMES => NO REFERENCE.
%                                                    The plan's rule. This one
%                                                    should never be seen: the
%                                                    mint site now declines to
%                                                    emit a reference at all in
%                                                    that case. It is counted
%                                                    here so that if it ever IS
%                                                    seen, it is a number.
%     * `epoch_clock` is 'inherited'              -> the plan drops the term
%                                                    because `relative_to`
%                                                    already IS that pointer,
%                                                    and marks the call
%                                                    ABSENCE-BASED. Refuse
%                                                    rather than translate.
%     * any other unrecognised clock string       -> refuse, never map to a
%                                                    neighbour
%
%   THE CLOCK DE-ENCODING (CHANGE 4 of the signed walkthrough)
%   ---------------------------------------------------------------------
%   Nine did_v1 clocktypes become four terms plus an explicit tolerance. The
%   five seconds is in a DOCSTRING in NDI, not in any field:
%
%       +ndi/+time/clocktype.m:21  'approx_utc'  | ... (within 5 seconds)
%       +ndi/+time/clocktype.m:23  'approx_exp_global_time' | ... (within 5s)
%       +ndi/+time/clocktype.m:26  'approx_dev_global_time' | ... (within 5 s)
%
%   so this pass transcribes it, which is what the plan calls for
%   ("transcription, not invention"). `clock_tolerance` goes on the ROOT
%   (`time_reference`), not inside the value -- the team caught that placement
%   error during the walkthrough. NO `source_unit` / `source_value` is written
%   on it: the source wrote a clocktype NAME, not a number in a unit, and
%   filling a source slot would claim a provenance that does not exist (the
%   distance_metadata assumed-shape error).
%
%   THE `relation` IS 'during', AND THAT IS READ, NOT ASSUMED
%   ---------------------------------------------------------------------
%   `epoch_bounded_reference` declares no `relation` field, so there is nothing
%   on the document to read; the class name is the assertion ("bounded by this
%   epoch"). The positive evidence that 'during' is the intended reading is the
%   COARSE COUNTERPART of this very assembler, which does declare one:
%
%       $ grep -n "relation" DID-matlab/src/did/+did2/+convert/resolveDeferredBaths.m
%       188:anchorBody.session_relative_reference = struct('relation', 'during');
%       237:anchorBody.session_relative_reference = struct('relation', 'during');
%
%   resolveDeferredBaths is the pass NDI substitutes stimulusBathToBath for
%   (stimulusBathToBath's "LIVE-session counterpart" comment), building the
%   same bath from the same source with
%   a coarser anchor -- so its relation is this document's relation, measured on
%   the other side of the substitution rather than picked. It maps to
%   `time:intervalDuring` through the same OWL-Time vocabulary
%   resolveSessionAnchors.owlTimeTerm uses, where `during` is also what all 14
%   live v1 emitter call sites carry.
%
%   NO `start` AND NO `duration` ARE WRITTEN. The source document has no
%   offsets, and the plan is explicit that their ABSENCE is the imprecision --
%   a reference carrying invented or NaN metrics is the hollow document
%   did2.validate.silentLoss and the FRAGMENT detector exist to catch.
%
%   ---------------------------------------------------------------------
%   [PLAN, REPORT] = ndi.migrate.internal.epochAnchorFold(MIGRATEDSTRUCTS,
%   EPOCHINDEX)
%
%     MIGRATEDSTRUCTS  cell of migrated document body STRUCTS (the caller does
%                      the toStruct(); this function touches no did2 class, no
%                      schema and no database, so it is unit-testable on plain
%                      structs).
%     EPOCHINDEX       struct array {session_id, local_identifier,
%                      epoch_document_id} -- exactly
%                      `result.epoch_mint.epoch_index`.
%
%     PLAN             struct array, one entry per foldable anchor:
%                      {source_id, body, epoch_document_id, clock,
%                       clock_tolerance_seconds}. `body` is a ready V_eta
%                      `relative_reference` body with base.id PRESERVED.
%     REPORT           the instrument. Every field is defined before a single
%                      document is read, so "did not run" and "ran and found
%                      nothing" are different readings of the same struct.
%
%   See also: ndi.migrate.local, ndi.migrate.internal.stimulusBathToBath,
%   did2.convert.epochMint.

arguments
    migratedStructs cell
    epochIndex struct = struct('session_id', {}, 'local_identifier', {}, ...
                               'epoch_document_id', {})
    bathAnchors struct = struct('anchor_id', {}, 'session_id', {}, ...
                                'epoch_string', {}, 'epoch_clock', {})
end
% THE TIME MODEL (did-schema #449, #306; ndi.migrate.local's second pass on a
% schema that declares it, did2.convert.timeModel). The "during the session"
% anchor a bath or a presentation was given is then the session's ONE shared
% time (did2.convert.sessionTime, [shared times have content-derived ids]),
% so it is never moved: the documents that name it (BATHANCHORS' optional
% `document_ids`) are re-pointed instead, at the epoch's time on v1's
% epoch_clock -- the time_reference framed by the epoch entity minted for
% the (session, epoch string) pair whose reading is on that clock (and whose
% clock_tolerance is the approx_ 5 s when v1's clock was approx_). Decided
% by Jess Haley, 2026-12-02 [a bath on an epoch names the epoch's time on
% its clock] (R4); a presentation is re-pointed the same way ([presentation
% anchored to its epoch], 2026-10-27, which this keeps in the time model's
% terms). A row with no clock names the epoch's "during" time (no reading;
% [an epoch-only statement names the epoch's during time], R1). PLAN then
% holds each changed document, its id preserved, under source_id. When the
% epoch holds no one such time the documents are left on the session's time
% and counted (refused_no_epoch_time), except a row with a `v1_body`, which
% REPORT.carry lists {bath_id (the v1 id), v1_class, document_ids, v1_body,
% row, note} and ndi.migrate.local carries whole as v1 in place of its
% documents (carried_no_epoch_time):
%   a stimulus_bath under carry-157: R4, "with no such time the bath is
%     carried as v1 under carry-157";
%   a stimulus_presentation under carry-196: Decided by Jess Haley,
%     2026-12-03 [a presentation with no epoch time on its clock is
%     carried], the same way, never left on the session's time.
% A row with no v1 body is left on the session's time and counted.
%
% MANY ONSETS ARE DATA (Decided by Jess Haley, 2026-11-30 [many onsets are
% data], did-schema did_v2_go_forward_class_audit.md; tracked in
% Waltham-Data-Science/did-schema#306): "a statement with many timed
% occurrences (e.g. 300 stimulus presentations) has one time covering the
% whole run, and the occurrences' onsets are its data, in a data body, as
% offsets from that time's start". v1 wrote a presentation's onsets and
% offsets as raw readings of the stimulator's epoch clock
% (+ndi/+app/+stimulus/decoder.m, readtimeseriesepoch; nothing subtracted),
% and ndi.migrate.internal.stimulusPresentationToItem writes them unchanged as
% the `onset time` (EMPTY:0000368) / `offset time` (EMPTY:0000369)
% covariates, before the presentation has its epoch's time. So the
% subtraction is done HERE, where that time is known: a document the time
% model re-points at an epoch's time on a device clock (seconds, start = v1
% t0_t1(1), did2.convert.epochTime 'StartSeconds') has each onset and offset
% covariate value replaced by (value - start). Its values are left as they
% are, and counted by why, when the time it ends up naming has no start (a
% "during" time), when the start is a date (Proposed, not decided: whether a
% date-clock bin holds datenums is not verified), when it is not re-pointed
% (refused, carried as v1, or not handed to the fold), or when a value is
% not a number. REPORT.onsets is that instrument; its denominator is every
% inspected document carrying an onset or offset covariate, and
%   documents_with_onset_covariates = shifted + start_zero + unshifted_*.

% DENOMINATOR FIRST, AND UNCONDITIONALLY.
report = struct( ...
    'documents_inspected',            numel(migratedStructs), ...
    'documents_unreadable',           0, ...
    'epoch_index_rows',               numel(epochIndex), ...
    'epoch_index_pairs_usable',       0, ...
    'anchors_seen',                   0, ...
    'bath_anchors_handed_over',       numel(bathAnchors), ...
    'bath_anchors_seen',              0, ...
    'anchors_planned',                0, ...
    'planned_without_clock',          0, ...
    'clock_tolerance_applied',        0, ...
    'refused_no_epoch_string',        0, ...
    'refused_no_session_id',          0, ...
    'refused_no_epoch_document',      0, ...
    'refused_clock_no_time',          0, ...
    'refused_clock_inherited',        0, ...
    'refused_clock_unknown',          0, ...
    'refused_no_epoch_time',          0, ...
    'carried_no_epoch_time',          0, ...
    'repointed_documents',            0, ...
    'carry',                          struct('bath_id', {}, 'v1_class', {}, ...
                                          'document_ids', {}, 'v1_body', {}, ...
                                          'row', {}, 'note', {}), ...
    'refused_total',                  0, ...
    'epoch_time_lookups',             0, ...  % rows that looked an epoch time up (#1446)
    'epoch_time_found',               0, ...  % ... and found exactly one
    'epoch_time_not_found_none',      0, ...  % ... and found none
    'epoch_time_not_found_many',      0, ...  % ... and found more than one
    'epoch_time_lookup_rows',         struct('anchor_id', {}, ...
                                          'epoch_document_id', {}, 'clock', {}, ...
                                          'clock_tolerance_seconds', {}, ...
                                          'found_id', {}, 'hits', {}), ...
    'onsets',                         onsetReport(), ...
    'changed',                        false);

plan = struct('source_id', {}, 'body', {}, 'epoch_document_id', {}, ...
    'clock', {}, 'clock_tolerance_seconds', {});

if isempty(migratedStructs)
    return;
end

% --- index the epochs by the PAIR -----------------------------------------
% Built from epochMint's own rows, so the key here cannot drift from the key
% that minted them.
epochByPair = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:numel(epochIndex)
    sid = charOf(epochIndex(k), 'session_id');
    lid = charOf(epochIndex(k), 'local_identifier');
    epochDocumentId = charOf(epochIndex(k), 'epoch_document_id');
    if isempty(sid) || isempty(lid) || isempty(epochDocumentId)
        continue;   % half a key names no epoch
    end
    key = pairKey(sid, lid);
    if isKey(epochByPair, key)
        continue;
    end
    epochByPair(key) = epochDocumentId;
end
report.epoch_index_pairs_usable = double(epochByPair.Count);

% --- fold every anchor that resolves honestly ------------------------------
for k = 1:numel(migratedStructs)
    b = migratedStructs{k};
    if ~isstruct(b) || ~isscalar(b)
        report.documents_unreadable = report.documents_unreadable + 1;
        continue;
    end
    if ~strcmp(classNameOf(b), 'epoch_bounded_reference')
        continue;
    end
    report.anchors_seen = report.anchors_seen + 1;

    epochString = epochStringOf(b);
    if isempty(epochString)
        report.refused_no_epoch_string = report.refused_no_epoch_string + 1;
        continue;
    end
    sessionId = ndi.migrate.internal.sessionOf(b);
    if isempty(sessionId)
        report.refused_no_session_id = report.refused_no_session_id + 1;
        continue;
    end
    key = pairKey(sessionId, epochString);
    if ~isKey(epochByPair, key)
        % DISCOVERY MODE, or a session with no `session` document for epochMint
        % to anchor to. Absence is not evidence; leave the anchor alone.
        report.refused_no_epoch_document = report.refused_no_epoch_document + 1;
        continue;
    end

    [clockName, toleranceSeconds, verdict] = clockTerm(epochClockOf(b));
    switch verdict
        case 'no_time'
            report.refused_clock_no_time = report.refused_clock_no_time + 1;
            continue;
        case 'inherited'
            report.refused_clock_inherited = report.refused_clock_inherited + 1;
            continue;
        case 'unknown'
            report.refused_clock_unknown = report.refused_clock_unknown + 1;
            continue;
    end

    epochDocId = epochByPair(key);
    [body, hadClock] = rebuildAsRelativeReference(b, epochDocId, clockName, ...
        toleranceSeconds);
    if ~hadClock
        report.planned_without_clock = report.planned_without_clock + 1;
    end
    if toleranceSeconds > 0
        report.clock_tolerance_applied = report.clock_tolerance_applied + 1;
    end

    plan(end+1) = struct( ...
        'source_id',               baseField(b, 'id'), ...
        'body',                    body, ...
        'epoch_document_id',       epochDocId, ...
        'clock',                   clockName, ...
        'clock_tolerance_seconds', toleranceSeconds); %#ok<AGROW>
end

% --- the time model: re-point the documents that name the session's time -
[plan, report, timeModelRows, onsetSeen] = repointOnEpochTimes(plan, report, ...
    migratedStructs, bathAnchors, epochByPair);
report.onsets = onsetsNotRepointed(report.onsets, migratedStructs, onsetSeen);

% --- the #88 bath anchors: valid "during the session" references whose epoch
% string and clock were handed over by the bath assembler -------------------
bathById = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(bathAnchors)
    if timeModelRows(k); continue; end
    bathById(charOf(bathAnchors(k), 'anchor_id')) = k;
end
for k = 1:numel(migratedStructs)
    b = migratedStructs{k};
    if ~isstruct(b) || ~isscalar(b) || bathById.Count == 0
        continue;
    end
    if ~strcmp(classNameOf(b), 'relative_time_reference')
        continue;
    end
    id = baseField(b, 'id');
    if isempty(id) || ~isKey(bathById, id)
        continue;
    end
    info = bathAnchors(bathById(id));
    report.anchors_seen = report.anchors_seen + 1;
    report.bath_anchors_seen = report.bath_anchors_seen + 1;

    epochString = charOf(info, 'epoch_string');
    if isempty(epochString)
        report.refused_no_epoch_string = report.refused_no_epoch_string + 1;
        continue;
    end
    sessionId = charOf(info, 'session_id');
    if isempty(sessionId)
        report.refused_no_session_id = report.refused_no_session_id + 1;
        continue;
    end
    key = pairKey(sessionId, epochString);
    if ~isKey(epochByPair, key)
        report.refused_no_epoch_document = report.refused_no_epoch_document + 1;
        continue;
    end
    [clockName, toleranceSeconds, verdict] = clockTerm(charOf(info, 'epoch_clock'));
    switch verdict
        case 'no_time'
            report.refused_clock_no_time = report.refused_clock_no_time + 1;
            continue;
        case 'inherited'
            report.refused_clock_inherited = report.refused_clock_inherited + 1;
            continue;
        case 'unknown'
            report.refused_clock_unknown = report.refused_clock_unknown + 1;
            continue;
    end
    epochDocId = epochByPair(key);
    [body, hadClock] = reanchor(b, epochDocId, clockName, toleranceSeconds);
    if ~hadClock
        report.planned_without_clock = report.planned_without_clock + 1;
    end
    if toleranceSeconds > 0
        report.clock_tolerance_applied = report.clock_tolerance_applied + 1;
    end
    plan(end+1) = struct( ...
        'source_id',               id, ...
        'body',                    body, ...
        'epoch_document_id',       epochDocId, ...
        'clock',                   clockName, ...
        'clock_tolerance_seconds', toleranceSeconds); %#ok<AGROW>
end

report.anchors_planned = numel(plan);
report.refused_total = report.refused_no_epoch_string ...
    + report.refused_no_session_id ...
    + report.refused_no_epoch_document ...
    + report.refused_clock_no_time ...
    + report.refused_clock_inherited ...
    + report.refused_clock_unknown ...
    + report.refused_no_epoch_time ...
    + report.carried_no_epoch_time;   % not re-pointed: carried as v1 instead
report.changed = report.anchors_planned > 0;
end

% ===================== the time model =====================================

function [plan, report, isTm, onsetSeen] = repointOnEpochTimes(plan, report, structs, rows, epochByPair)
% see THE TIME MODEL and MANY ONSETS ARE DATA in the header
isTm = false(1, numel(rows));
onsetSeen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
if isempty(rows) || ~isfield(rows, 'document_ids')
    return;
end
byId = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(structs)
    b = structs{k};
    if ~isstruct(b) || ~isscalar(b); continue; end
    id = baseField(b, 'id');
    if isempty(id); continue; end
    byId(id) = k;
end
% epoch -> its times, read the way ndi.migrate.internal.epochTimeRecheck
% reads them again after resolveEpochProbemap (VH-Lab/NDI-matlab#1446)
timesOf = ndi.migrate.internal.epochTimesByEpoch(structs);
changed = containers.Map('KeyType', 'char', 'ValueType', 'any');
epochOf = containers.Map('KeyType', 'char', 'ValueType', 'any');   % epoch time -> {epoch, clock, tol}
for k = 1:numel(rows)
    a = rows(k);
    anchorId = charOf(a, 'anchor_id');
    if isempty(a.document_ids) || ~isKey(byId, anchorId) ...
            || ~strcmp(classNameOf(structs{byId(anchorId)}), 'time_reference')
        continue;   % today's shape: the anchor is moved (below)
    end
    isTm(k) = true;
    report.anchors_seen = report.anchors_seen + 1;
    report.bath_anchors_seen = report.bath_anchors_seen + 1;
    rowIds = reshape(cellstr(a.document_ids), 1, []);
    epochString = charOf(a, 'epoch_string');
    sessionId = charOf(a, 'session_id');
    if isempty(epochString)
        report.refused_no_epoch_string = report.refused_no_epoch_string + 1;
        [report.onsets, onsetSeen] = onsetsLeft(report.onsets, onsetSeen, ...
            rowIds, structs, byId, 'unshifted_refused');
        continue;
    end
    if isempty(sessionId)
        report.refused_no_session_id = report.refused_no_session_id + 1;
        [report.onsets, onsetSeen] = onsetsLeft(report.onsets, onsetSeen, ...
            rowIds, structs, byId, 'unshifted_refused');
        continue;
    end
    key = pairKey(sessionId, epochString);
    if ~isKey(epochByPair, key)
        report.refused_no_epoch_document = report.refused_no_epoch_document + 1;
        [report.onsets, onsetSeen] = onsetsLeft(report.onsets, onsetSeen, ...
            rowIds, structs, byId, 'unshifted_refused');
        continue;
    end
    [clockName, toleranceSeconds, verdict] = clockTerm(charOf(a, 'epoch_clock'));
    if ~strcmp(verdict, 'ok')
        [report.onsets, onsetSeen] = onsetsLeft(report.onsets, onsetSeen, ...
            rowIds, structs, byId, 'unshifted_refused');
    end
    switch verdict
        case 'no_time'
            report.refused_clock_no_time = report.refused_clock_no_time + 1;
            continue;
        case 'inherited'
            report.refused_clock_inherited = report.refused_clock_inherited + 1;
            continue;
        case 'unknown'
            report.refused_clock_unknown = report.refused_clock_unknown + 1;
            continue;
    end
    epochDocId = epochByPair(key);
    [hit, cand] = ndi.migrate.internal.epochTimeHits(timesOf, epochDocId, ...
        clockName, toleranceSeconds);
    % THE LOOKUP, counted (VH-Lab/NDI-matlab#1446): every row that reaches
    % it, whether it found the epoch's one time on the clock, and the row
    % itself, which ndi.migrate.local looks up again after
    % resolveEpochProbemap (ndi.migrate.internal.epochTimeRecheck)
    report.epoch_time_lookups = report.epoch_time_lookups + 1;
    found = '';
    if isscalar(hit)
        report.epoch_time_found = report.epoch_time_found + 1;
        found = hit{1};
    elseif isempty(hit)
        report.epoch_time_not_found_none = report.epoch_time_not_found_none + 1;
    else
        report.epoch_time_not_found_many = report.epoch_time_not_found_many + 1;
    end
    report.epoch_time_lookup_rows(end+1) = struct('anchor_id', anchorId, ...
        'epoch_document_id', epochDocId, 'clock', clockName, ...
        'clock_tolerance_seconds', toleranceSeconds, 'found_id', found, ...
        'hits', numel(hit));
    if ~isscalar(hit)
        v1 = [];
        if isfield(a, 'v1_body'); v1 = a.v1_body; end
        if isstruct(v1) && isscalar(v1) && ~isempty(ndi.document.idOf(v1))
            % no one such time: carried whole as v1, a bath ([a bath on an
            % epoch names the epoch's time on its clock], R4) or a
            % presentation ([a presentation with no epoch time on its clock
            % is carried], 2026-12-03)
            v1class = classNameOf(v1);
            if strcmp(v1class, 'stimulus_presentation')
                % carry-register: carry-196
                carryRow = 'carry-196';
                tag = 'a presentation with no epoch time on its clock is carried';
            else
                % carry-register: carry-157
                carryRow = 'carry-157';
                tag = 'a bath on an epoch names the epoch''s time on its clock';
            end
            report.carried_no_epoch_time = report.carried_no_epoch_time + 1;
            [report.onsets, onsetSeen] = onsetsLeft(report.onsets, onsetSeen, ...
                rowIds, structs, byId, 'unshifted_carried');
            report.carry(end+1) = struct('bath_id', char(ndi.document.idOf(v1)), 'v1_class', v1class, ...
                'document_ids', {reshape(cellstr(a.document_ids), 1, [])}, 'v1_body', v1, ...
                'row', carryRow, 'note', sprintf(['[%s] needs_mapping: epoch "%s" ' ...
                'has no one time on its clock %s ([%s])'], carryRow, epochString, ...
                charOf(a, 'epoch_clock'), tag));
        else
            report.refused_no_epoch_time = report.refused_no_epoch_time + 1;
            [report.onsets, onsetSeen] = onsetsLeft(report.onsets, onsetSeen, ...
                rowIds, structs, byId, 'unshifted_refused');
        end
        continue;
    end
    if isempty(clockName)
        report.planned_without_clock = report.planned_without_clock + 1;
    end
    if toleranceSeconds > 0
        report.clock_tolerance_applied = report.clock_tolerance_applied + 1;
    end
    ids = rowIds;
    hitTime = cand(strcmp({cand.id}, hit{1}));
    for j = 1:numel(ids)
        if isKey(changed, ids{j})
            b = changed(ids{j});
        elseif isKey(byId, ids{j})
            b = structs{byId(ids{j})};
        else
            continue;
        end
        [b, did] = renameEdge(b, 'time_reference_id', anchorId, hit{1});
        if did
            % [many onsets are data]: offsets from the start of the time it
            % now names
            if ~isKey(onsetSeen, ids{j})
                [b, outcome] = onsetsFromStart(b, hitTime(1));
                if ~isempty(outcome)
                    onsetSeen(ids{j}) = true;
                    report.onsets.(outcome) = report.onsets.(outcome) + 1;
                    if strcmp(outcome, 'shifted')
                        report.onsets.shifted_ids{end+1} = ids{j};
                    end
                end
            end
            changed(ids{j}) = b;
        end
    end
    epochOf(hit{1}) = {epochDocId, clockName, toleranceSeconds};
end
keys = changed.keys;
for j = 1:numel(keys)
    b = changed(keys{j});
    info = {'', '', 0};
    t = ndi.vintage.edgeTargets(b, 'time_reference_id');
    if ~isempty(t) && isKey(epochOf, t{1}); info = epochOf(t{1}); end
    plan(end+1) = struct('source_id', keys{j}, 'body', b, 'epoch_document_id', info{1}, ...
        'clock', info{2}, 'clock_tolerance_seconds', info{3}); %#ok<AGROW>
end
report.repointed_documents = numel(keys);
end

% ===================== many onsets are data ===============================

function r = onsetReport()
% REPORT.onsets, every counter defined before a document is read (see MANY
% ONSETS ARE DATA in the header)
r = struct( ...
    'documents_with_onset_covariates', 0, ...  % the denominator
    'shifted',                         0, ...  % values now (value - start), start ~= 0
    'start_zero',                      0, ...  % start 0: values already offsets, untouched
    'unshifted_no_start',              0, ...  % the time named has no start ("during")
    'unshifted_date_clock',            0, ...  % the start is a date (Proposed, not decided)
    'unshifted_unreadable',            0, ...  % a value is not a number
    'unshifted_refused',               0, ...  % its row was refused; left on the session's time
    'unshifted_carried',               0, ...  % carried as v1 (carry-196 / carry-157)
    'unshifted_not_repointed',         0, ...  % no time-model row re-pointed it
    'unshifted_refold_reverted',       0, ...  % filled by ndi.migrate.local: the re-fold quarantined
    'shifted_ids',                     {{}});
end

function [r, seen] = onsetsLeft(r, seen, ids, structs, byId, why)
% Count the documents of a row that is not re-pointed, under WHY, when they
% carry an onset or offset covariate (each document once).
for j = 1:numel(ids)
    if isKey(seen, ids{j}) || ~isKey(byId, ids{j}); continue; end
    if ~hasOnsetCovariate(structs{byId(ids{j})}); continue; end
    seen(ids{j}) = true;
    r.(why) = r.(why) + 1;
end
end

function r = onsetsNotRepointed(r, structs, seen)
% The denominator, and the documents no time-model row reached.
for k = 1:numel(structs)
    b = structs{k};
    if ~isstruct(b) || ~isscalar(b) || ~hasOnsetCovariate(b); continue; end
    r.documents_with_onset_covariates = r.documents_with_onset_covariates + 1;
    id = baseField(b, 'id');
    if isempty(id) || ~isKey(seen, id)
        r.unshifted_not_repointed = r.unshifted_not_repointed + 1;
    end
end
end

function [b, outcome] = onsetsFromStart(b, t)
% B with its onset and offset covariates made offsets from the start of T
% (one entry of repointOnEpochTimes's times: clock, reading, t0). OUTCOME is
% '' when B carries no such covariate, else the REPORT.onsets counter.
outcome = '';
if ~hasOnsetCovariate(b); return; end
if ~t.reading || isempty(t.t0) || ~isnumeric(t.t0) || ~isscalar(t.t0) || ~isfinite(t.t0)
    outcome = 'unshifted_no_start';
    return;
end
if ~any(strcmp(t.clock, {'dev_local_time', 'dev_global_time'}))
    % a date start (exp_global_time, utc). Proposed (not decided): offset
    % seconds = (onset - start datenum) * 86400, once it is verified that a
    % date-clock presentation_time.bin holds datenums
    outcome = 'unshifted_date_clock';
    return;
end
covs0 = ndi.v2.blockOf(b, 'data', 'covariates', []);   % either layout
covs = covs0;
wasCell = iscell(covs);
if ~wasCell; covs = num2cell(covs); end
for k = 1:numel(covs)
    if ~isOnsetCovariate(covs{k}); continue; end
    if ~valuesReadable(covs{k})
        outcome = 'unshifted_unreadable';
        return;   % B unchanged: all or none
    end
end
start = double(t.t0);
if start == 0
    outcome = 'start_zero';
    return;
end
for k = 1:numel(covs)
    c = covs{k};
    if ~isOnsetCovariate(c); continue; end
    if isfield(c, 'numeric') && ~isempty(c.numeric)
        c.numeric = double(c.numeric) - start;
    end
    if isfield(c, 'quantity') && isstruct(c.quantity) && isfield(c.quantity, 'value') ...
            && ~isempty(c.quantity.value)
        c.quantity.value = double(c.quantity.value) - start;   % the old numeric shape
    end
    covs{k} = c;
end
if wasCell
    b = ndi.v2.setBlockField(b, 'data', 'covariates', covs);   % either layout
else
    b = ndi.v2.setBlockField(b, 'data', 'covariates', reshape([covs{:}], size(covs0)));
end
outcome = 'shifted';
end

function tf = hasOnsetCovariate(b)
tf = false;
if ~isstruct(b) || ~isscalar(b)
    return;
end
covs = ndi.v2.blockOf(b, 'data', 'covariates', []);   % either layout
if isempty(covs)
    return;
end
if ~iscell(covs)
    if ~isstruct(covs); return; end
    covs = num2cell(covs);
end
for k = 1:numel(covs)
    if isOnsetCovariate(covs{k}); tf = true; return; end
end
end

function tf = isOnsetCovariate(c)
% EMPTY:0000368 'onset time' / EMPTY:0000369 'offset time' ([onset and offset
% terms]), by node, else by name; and 'setup start time' / 'shutdown end
% time', by name, node or not ([presentation setup and events placed] and
% [terms owed by today's decisions] (2), (3), Jess Haley, 2026-12-11: the
% presentation's v1 stimopen / stimclose, raw readings of the same clock as
% its onsets, so they are shifted with them; their nodes are still to be
% minted)
tf = false;
setupNames = {'setup start time', 'shutdown end time'};
if ~isstruct(c) || ~isscalar(c) || ~isfield(c, 'variable'); return; end
v = c.variable;
if iscell(v) && ~isempty(v); v = v{1}; end
if isstruct(v) && ~isempty(v)
    v = v(1);
    if isfield(v, 'name') && ~isempty(v.name) && any(strcmp(char(v.name), setupNames))
        tf = true;
        return;
    end
    if isfield(v, 'node') && ~isempty(v.node)
        tf = any(strcmp(char(v.node), {'EMPTY:0000368', 'EMPTY:0000369'}));
        return;
    end
    if isfield(v, 'name') && ~isempty(v.name)
        tf = any(strcmp(char(v.name), {'onset time', 'offset time'}));
    end
elseif ischar(v) || (isstring(v) && isscalar(v))
    tf = any(strcmp(char(v), [{'onset time', 'offset time'}, setupNames]));
end
end

function tf = valuesReadable(c)
% the covariate's values are numbers, in the new shape's `numeric` or the old
% shape's `quantity.value`, and in no other form
tf = false;
n = [];
if isfield(c, 'numeric'); n = c.numeric; end
if isempty(n) && isfield(c, 'quantity') && isstruct(c.quantity) && isfield(c.quantity, 'value')
    n = c.quantity.value;
end
if isempty(n) || ~isnumeric(n) || ~isreal(n); return; end
others = {'origin', 'spacing', 'count', 'term', 'text', 'logical', 'matrix', 'key'};
for k = 1:numel(others)
    if isfield(c, others{k}) && ~isempty(c.(others{k})); return; end
end
tf = true;
end

function [b, did] = renameEdge(b, name, from, to)
% B with its NAME edge(s) that point at FROM pointed at TO
did = false;
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
d = b.depends_on;
wasCell = iscell(d);
if isstruct(d); d = num2cell(d); end
for k = 1:numel(d)
    e = d{k};
    if ~isstruct(e) || ~isfield(e, 'name') || ~strcmp(char(e.name), name); continue; end
    for f = {'document_id', 'value'}
        if isfield(e, f{1}) && strcmp(char(e.(f{1})), from)
            e.(f{1}) = to;
            did = true;
        end
    end
    d{k} = e;
end
if ~wasCell
    d = [d{:}];
end
b.depends_on = d;
end

% ===================== the rebuild ========================================

function [b, hadClock] = rebuildAsRelativeReference(b, epochDocId, clockName, ...
    toleranceSeconds)
%REBUILDASRELATIVEREFERENCE The retired body -> a V_eta relative time
%   reference: did-schema #88's `relative_time_reference` (`relative_reference`
%   before), naming its referent by `referent_id` (`relative_to` before).
%   THE base.id IS NOT TOUCHED, so every `time_reference_#` edge pointing at
%   this document keeps resolving -- the same guarantee resolveSessionAnchors
%   makes, and the reason the calculator fold produced 0 orphans.

b.document_class = ndi.migrate.internal.etaShape.docClass('relative_time_reference');

% The `element_id` edge is REPLACED, not kept: `relative_time_reference`
% declares exactly one dependency and an undeclared edge trips the strict-fields check
% (+did2/+schema/cache.m). The stimulator is not lost -- stimulusBathToBath now
% carries it on the manipulation as `instrument_id` (T7), which is where the
% instrument of an interaction belongs and which does not depend on this fold
% running.
% The session id is put back where the schema in use keeps it: on a schema
% where it is a `session_id` edge, replacing depends_on would drop it.
sessionId = ndi.migrate.internal.sessionOf(b);
b.depends_on = struct('name', 'referent_id', 'value', epochDocId);
b = ndi.migrate.internal.withSessionId(b, sessionId);

value = struct('relation', struct('node', 'time:intervalDuring', ...
                                  'name', 'intervalDuring'));
hadClock = ~isempty(clockName);
if hadClock
    % The clock's decided node and the name the schema lists (Decided by Jess
    % Haley, 2026-10-26 [clock terms get nodes], did-schema
    % V_eta_go_forward_class_audit.md: utc wikidata:Q1536, dev_local_time
    % EMPTY:0000403, dev_global_time EMPTY:0000404, exp_global_time
    % EMPTY:0000405). The schema's binding still lists EMPTY nodes; a node in
    % no member is admitted by its name (DID-matlab did2.schema.cache), so
    % this cannot be refused, and once the schema fills the nodes
    % ndi.v2.vocabTerm writes its label with no change here.
    value.clock = ndi.v2.vocabTerm('clock', clockName);
end

% CAPTURED BEFORE THE rmfield BELOW DESTROYS IT. The extent copy further down
% reads this local, not the body: the class block is removed a few lines from
% here, so reading `b.epoch_bounded_reference` after that point is a silent
% no-op -- which is exactly what the first version of this edit did.
carriedExtent = struct();
if isfield(b, 'epoch_bounded_reference') ...
        && isstruct(b.epoch_bounded_reference) ...
        && isfield(b.epoch_bounded_reference, 'value') ...
        && isstruct(b.epoch_bounded_reference.value)
    carriedExtent = b.epoch_bounded_reference.value;
end

% The old class block and the `epochid` mixin both go: the string was the pass-1
% handle and the edge is its resolution, so keeping both would store one fact
% twice with nothing saying which is authoritative.
if isfield(b, 'epoch_bounded_reference')
    b = rmfield(b, 'epoch_bounded_reference');
end
if isfield(b, 'epochid')
    b = rmfield(b, 'epochid');
end
% The deprecated root flag goes with it (CHANGE 2: every value-level
% `approximate` is deleted; the absence IS the imprecision).
if isfield(b, 'time_reference')
    b = rmfield(b, 'time_reference');
end
if toleranceSeconds > 0
    % Back onto the ROOT, carrying only what the source actually stated.
    b.time_reference = struct('clock_tolerance', ...
        struct('seconds', toleranceSeconds));
else
    % no tolerance stated: the root block is written empty, so the document
    % is complete as built ([early migration pieces fixed] (2), Jess Haley,
    % 2026-10-26: "the builder produces a complete document"; before,
    % DID-matlab's ensureClassBlocks added it), as DID-matlab
    % resolveValidIntervals writes it
    b.time_reference = struct();
end

% ---- CARRY THE EXTENT, IF THE HANDLE STATED ONE -------------------------
% STEP 2 OF THE SIGNED [epoch extent] BUILD. Until 2026-08-13 this function
% built `value` entirely from scratch -- relation, and a clock when one was
% named -- and the handle had nothing else to give: `epoch_bounded_reference`
% declared only `epoch_clock`. It now carries a `value` copied verbatim from
% relative_reference's own (did-schema 1cfa3f0), so pyraview's epoch extent
% finally has transport, and WITHOUT THESE LINES THE FOLD WOULD SILENTLY
% DISCARD IT -- the numbers would arrive and be dropped one step short.
%
% START AND DURATION ONLY. `relation` and `clock` are decided HERE, from the
% did_v1 clocktype vocabulary (clockTerm/1 above), and the handle must not be
% able to override that: it is a transport, not an authority. Copying its
% relation would let a pass-1 body dictate an OWL-Time term the signed model
% assigns.
for fn = {'start', 'duration'}
    if isfield(carriedExtent, fn{1}) && isstruct(carriedExtent.(fn{1}))
        value.(fn{1}) = carriedExtent.(fn{1});
    end
end

b.relative_time_reference = struct('value', value);
end

% ===================== vocabulary =========================================

function [b, hadClock] = reanchor(b, epochDocId, clockName, toleranceSeconds)
%REANCHOR A #88 `relative_time_reference` that said "during the session" now
%   names the epoch entity: `referent_id` -> the epoch, the clock and its
%   tolerance set the same way as for a placeholder. base.id and the relation
%   are untouched.
sessionId = ndi.migrate.internal.sessionOf(b);
b.depends_on = struct('name', 'referent_id', 'value', epochDocId);
b = ndi.migrate.internal.withSessionId(b, sessionId);
value = struct();
if isfield(b, 'relative_time_reference') && isstruct(b.relative_time_reference) ...
        && isfield(b.relative_time_reference, 'value') ...
        && isstruct(b.relative_time_reference.value)
    value = b.relative_time_reference.value;
end
if ~isfield(value, 'relation') || isempty(value.relation)
    value.relation = struct('node', 'time:intervalDuring', 'name', 'intervalDuring');
end
hadClock = ~isempty(clockName);
if hadClock
    value.clock = ndi.v2.vocabTerm('clock', clockName);   % [clock terms get nodes]
end
if isfield(b, 'time_reference')
    b = rmfield(b, 'time_reference');
end
if toleranceSeconds > 0
    b.time_reference = struct('clock_tolerance', ...
        struct('seconds', toleranceSeconds));
else
    b.time_reference = struct();   % complete as built (see above)
end
b.relative_time_reference = struct('value', value);
b.document_class.schema_version = did2.schema.v2Stamp();   % the v2 stamp (Jess Haley, 2026-10-25 [document stamps]: 'did_v2')
end


function [clockName, toleranceSeconds, verdict] = clockTerm(raw)
%CLOCKTERM did_v1's nine clocktypes -> the four signed terms + a tolerance.
%   CHANGE 4 of the signed walkthrough. The `approx_` prefix is mode-in-a-name
%   (T13) hiding a NUMBER in a docstring (T14); it de-encodes to data rather
%   than folding into a boolean, which would lose the five seconds.
verdict = 'ok';
toleranceSeconds = 0;
clockName = '';
raw = char(raw);
if isempty(raw)
    % epoch_clock is mustBeNonEmpty on the source class, so a validated document
    % cannot get here. If one does, fold WITHOUT a clock rather than refuse:
    % there is no timeline stated, and inventing one would be the invented-field
    % pattern. Counted as planned_without_clock. Handled BEFORE the switch --
    % switching on a 0x0 char is a shape this code should not have to rely on.
    return;
end
switch raw
    case {'utc', 'dev_local_time', 'dev_global_time', 'exp_global_time'}
        clockName = raw;
    case 'approx_utc'
        clockName = 'utc';              toleranceSeconds = 5;
    case 'approx_dev_global_time'
        clockName = 'dev_global_time';  toleranceSeconds = 5;
    case 'approx_exp_global_time'
        clockName = 'exp_global_time';  toleranceSeconds = 5;
    case 'no_time'
        verdict = 'no_time';
    case 'inherited'
        verdict = 'inherited';
    otherwise
        verdict = 'unknown';
end
end

% ===================== body helpers =======================================

function key = pairKey(sessionId, epochString)
%PAIRKEY The mint key, length-prefixed so no separator can be forged.
%   CHARACTER-FOR-CHARACTER did2.convert.epochMint's own pairKey (its line 535).
%   The map built here is local, so it need only be self-consistent -- but a key
%   that differs from the minting key by even a separator is exactly the kind of
%   near-miss that reads as "the epoch is missing" forever, so it is copied
%   rather than reinvented. epochMint's note, which applies unchanged:
%   `[sessionId '|' epochString]` would let a session id ending in '|' collide
%   with another pair; cheap to prevent, expensive to notice.
key = sprintf('%d:%s|%s', numel(sessionId), sessionId, epochString);
end

function name = classNameOf(b)
name = '';
if isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'class_name')
    name = char(b.document_class.class_name);
end
end

function v = baseField(b, name)
% the root's field in either layout (ndi.v2.rootField: `base.<name>` nested,
% top-level flat; did-schema #414)
v = '';
x = ndi.v2.rootField(b, name, []);
if isempty(x)
    return;
end
if ischar(x) || (isstring(x) && isscalar(x))
    v = char(x);
end
end

function e = epochStringOf(b)
% The did_v1 `epochid` mixin, in both spellings the rest of this tree accepts.
% NOT a wider read: this pass only ever sees documents IT put the block on.
e = '';
for blk = {'epochid', 'epoch_id'}
    if ~isfield(b, blk{1}) || ~isstruct(b.(blk{1}))
        continue;
    end
    for f = {'epochid', 'epoch_id', 'epochId'}
        if isfield(b.(blk{1}), f{1})
            raw = b.(blk{1}).(f{1});
            if (ischar(raw) || (isstring(raw) && isscalar(raw))) && ~isempty(raw)
                e = char(raw);
                return;
            end
        end
    end
end
end

function c = epochClockOf(b)
c = '';
if isfield(b, 'epoch_bounded_reference') ...
        && isstruct(b.epoch_bounded_reference) ...
        && isfield(b.epoch_bounded_reference, 'epoch_clock')
    raw = b.epoch_bounded_reference.epoch_clock;
    if ischar(raw) || (isstring(raw) && isscalar(raw))
        c = char(raw);
    end
end
end

function v = charOf(s, name)
v = '';
if isstruct(s) && isfield(s, name)
    raw = s.(name);
    if ischar(raw) || (isstring(raw) && isscalar(raw))
        v = char(raw);
    end
end
end
