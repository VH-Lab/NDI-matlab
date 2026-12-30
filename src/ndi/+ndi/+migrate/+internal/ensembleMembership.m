function [kept, minted, report] = ensembleMembership(structs, options)
%ENSEMBLEMEMBERSHIP V_eta second pass: turn each did_v1 `ensemble` MAP document
%   into graph-native membership -- `member_of` edges from every constituent
%   neuron-subject to the ensemble group-subject. The combined
%   marked-point-process binary is NOT kept as a cache: NDI rebuilds it on
%   read from the per-neuron trains (item 3 below).
%
%   THE MODEL (did-schema `did_v2_ensemble_plan.md`): TEAM-SIGN-OFF [ensemble]
%   (jess, 2026-08-06) -- per-neuron spike times are the PRIMARY
%   archival data; the ensemble is a GROUP SUBJECT with its id preserved and NO
%   data body of its own; members are EPOCH-SCOPED `member_of` edges carrying
%   their epoch and column order; the per-epoch MAP document dissolves; and a
%   verify-before-delete (every member's per-neuron train present) gates
%   dropping the combined bytes. Its cache clause is REPLACED by "Decided by
%   Jess Haley, 2026-10-22 [no ensemble cache]": "the combined (times,
%   neuron-id) array is not kept as a cache; NDI rebuilds it on read from the
%   per-neuron trains, so no data body carries an `is_cache` marker". So this
%   pass mints no `derived_from` edge and no cache document
%   (ndi.element.ensemble/readtimeseries rebuilds the array).
%
%   STRUCTS is a cell of document body structs (from did2.document.toStruct),
%   i.e. the pass-1 output -- the same contract
%   ndi.migrate.internal.pathSPromotion takes.
%
%   THE MAP IS READ AS RAW v1. Pass 1 hands a v1 `ensemble` on UNCHANGED,
%   stamped `did_v1`, after checking it against NDI's v1 template when one is
%   set (DID-matlab did2.convert.v1_to_v2 LATER_STEP_CLASSES; Decided by Jess
%   Haley, 2026-11-01 [ensemble and generic_file keep their conversions] and
%   [ensemble and generic_file checked as v1], did-schema
%   did_v2_go_forward_class_audit.md). DID-matlab #351 deleted
%   did2.convert.universalRenames, so nothing renames it first ([migrators
%   read raw v1]). What this pass reads is NDI's own spelling
%   (ensemble.json and its writer +ndi/+element/ensemble.m buildMapDoc at
%   NDI-matlab main): `document_class.class_name` 'ensemble'; the edges as
%   v1 `depends_on` {name, value} -- `element_id`, `element_epoch_id`,
%   `neuron_id_1`, `neuron_id_2`, ...; `epochid.epochid`; `base.id`,
%   `base.session_id`, `base.datestamp`. The `ensemble` block, the `app` block
%   and `files` are not read. The other documents it reads (the neuron and
%   ensemble entities, the acquisition_epoch trains) are v2 documents pass 1
%   built, whose edges are {name, document_id}; ONE edge reader takes both
%   keys (depEntryValue). Returns KEPT (the surviving
%   bodies -- see "WHAT THIS DOES NOT DO"), MINTED (the new `directed_relation`
%   bodies, tagged schema_version 'did_v2' so they fold back through v1_to_v2),
%   and REPORT (denominator first; REPORT.changed is false when nothing was
%   minted, so the caller can skip the rebuild).
%
%   ---------------------------------------------------------------------
%   WHERE THE NEURON IDS COME FROM -- edges, NOT `neuron_names.txt`
%   ---------------------------------------------------------------------
%   The plan originally said the roster lived only inside the map document's
%   `neuron_names.txt` and therefore needed file-byte access. That premise is
%   WRONG. The ids are `depends_on` EDGES on the map document, written in
%   column order:
%
%     git show origin/main:src/ndi/+ndi/+element/ensemble.m   (buildMapDoc)
%         mapdoc = mapdoc.set_dependency_value('element_id', obj.id());
%         mapdoc = mapdoc.set_dependency_value('element_epoch_id', epochdoc.id());
%         for i = 1:numel(neuron_ids)
%             mapdoc = mapdoc.add_dependency_value_n('neuron_id', neuron_ids{i});
%         end
%         mapdoc = mapdoc.add_file('neuron_names.txt', names_tempfile);
%
%     git show origin/main:src/ndi/ndi_common/schema_documents/ensemble/ensemble_schema.json
%         "depends_on": [
%             { "name": "element_id",       "mustbenotempty": 1},
%             { "name": "element_epoch_id", "mustbenotempty": 1},
%             { "name": "neuron_id",        "mustbenotempty": 0}   <- declared
%         ]
%
%   `did.document.add_dependency_value_n` (DID-matlab +did/document.m:349)
%   appends `neuron_id_1`, `neuron_id_2`, ... so the SUFFIX INDEX *is* the
%   column index -- the same loop writes the names in the same order. Column
%   order therefore needs no file read either.
%
%   The names in `neuron_names.txt` add nothing: they are
%   `e.elementstring()` of the very elements the ids point at
%   (origin/main:+ndi/+fun/+ensemble/load.m:167), so they are recoverable from
%   the neuron-subjects.
%
%   WHY THE WRONG PREMISE SURVIVED: the TEMPLATE
%   (database_documents/ensemble/ensemble.json) declares only `element_id` and
%   `element_epoch_id`. Only the SCHEMA and the WRITER carry `neuron_id`. This
%   is the ground-truth rule -- *where template and WRITER disagree, the WRITER
%   wins* -- firing on a divergence inside NDI's own pair.
%
%   ---------------------------------------------------------------------
%   WHAT IS MINTED
%   ---------------------------------------------------------------------
%   Per (map document, neuron_id_i), deduplicated on
%   (parent, child, order, epoch), ONE edge:
%
%     member_of    directed_relation   child_id  = the neuron-subject
%                                      parent_id = the ensemble group-subject
%                                      relation {RO:0002350, member_of}
%                                      order = i - 1 (the column index,
%                                      counted from 0; `sequence` until
%                                      did-schema T20)
%                                      time_reference = the map's epoch,
%                                      when it resolves (item 2): the
%                                      relation's own inline time, framed
%                                      by the epoch (`frame_id` = the epoch
%                                      entity), origin_relation RO:0002092
%                                      "happens during", no reading
%
%   [the epoch of a relation is its time's frame] (Jess Haley, 2026-12-27:
%   "an epoch scope is a time framed by the epoch; `directed_relation.epoch_id`
%   retires"), with [a relation carries its own time] (the same day): the
%   epoch is the frame of the relation's time, not an `epoch_id` edge, and
%   `epoch_id` is no longer written. The readers (ndi.element.ensemble
%   loadaddedepochs, ndi.vintage.ensembleMembers) read both shapes
%   (ndi.v2.relationEpoch: the frame, else `epoch_id`), since corpora
%   migrated before carry `epoch_id` until they are migrated again.
%
%   Nothing else is minted. In particular there is NO `derived_from` edge and
%   NO `sampled_body` cache document for the combined binary ([no ensemble
%   cache], item 3); REPORT.derived_from_minted stays 0, kept so a reader of
%   older reports finds the field. (Until 2026-10-22 this block described a
%   `derived_from` edge from each neuron to the `acquisition_epoch` carrying
%   the combined .vhsb binary, to move later onto a `sampled_body` cache
%   document; that design was replaced by the decision.) When a map dissolves,
%   the `acquisition_epoch` holding its combined bytes (the map's
%   `element_epoch_id`) leaves KEPT with it, counted in
%   REPORT.combined_bytes_dropped / REPORT.dropped_carrier_ids; the
%   REPORT.cache_carriers_* counters still say how many such carriers the
%   batch names and how many resolved.
%
%   The relation term is taken from the built registry, not invented
%   (ndi.v2.vocabTerm('relation', 'member_of')):
%       binding_registry_meta.json  relation_bindings
%         { "relation": {"node":"RO:0002350","name":"member_of"},
%           "class":"directed_relation", "child_role":"the member",
%           "parent_role":"the group", ... }   (item 5 for timed / ordered)
%
%   ---------------------------------------------------------------------
%   WHAT THIS DOES NOT DO, AND WHY -- read before "finishing" it
%   ---------------------------------------------------------------------
%   1. THE MAP DOCUMENT DISSOLVES, PER MAP, AND NOTHING ELSE LEAVES. Decided by
%      Jess Haley, 2026-10-22 [ensemble retired] (D2): the `ensemble` class
%      retires, and a v1 map becomes its epoch-scoped `member_of` edges. A map
%      leaves KEPT only when (a) its edges carry its epoch, (b) every neuron it
%      names is a migrated entity, and (c) every one of those neurons has its
%      own per-neuron train for THIS epoch in the batch -- the signed
%      verify-before-delete, applied to the one map it protects. Otherwise the
%      map stays and is counted in exactly one REPORT.ensemble_maps_kept_*
%      bucket. Its `ensemble_name` / `value_type` / `value_description` /
%      `num_neurons` and `neuron_names.txt` go with it, as the plan says: the
%      names are the neuron entities' own, the count is the edges', and the
%      value description is the spike-time observation's variable. The
%      `acquisition_epoch` that holds the COMBINED bytes is NOT touched (item
%      3), and ndi.migrate.local reverts every dissolution in the batch if a
%      minted edge does not validate.
%      (Until 2026-10-22 this item read "IT DROPS NOTHING. KEPT == STRUCTS",
%      deferring to the plan's "do NOT phase-8-delete early".)
%
%   2. THE EDGES ARE NOT EPOCH-SCOPED AS WIRED TODAY -- and this item's OWN
%      account of why was STALE. Both blockers it named are gone; the reason
%      the edges are still unscoped is now PASS ORDER, which is a smaller and
%      different problem. Corrected here with positive evidence, because this
%      file's prose about itself is exactly the thing that goes stale in the
%      direction of "less is possible than really is".
%
%        (a) SAID: "`directed_relation` declares exactly three dependencies --
%            `child`, `parent`, `time_reference_#`. There is no `epoch_id`."
%            FALSE NOW. The slot is declared:
%
%              $ python3 -c "import json;print([x['name'] for x in json.load(
%                    open('schemas/V_eta/stable/directed_relation.json')
%                  )['depends_on']])"
%              ['child', 'parent', 'time_reference_#', 'epoch_id']
%
%        (b) SAID: "No `epoch` document exists to point at ... that mint is a
%            different family and is not built." FALSE NOW.
%            `did2.convert.epochMint` mints one `epoch` per distinct
%            (base.session_id, epoch-id string) and PUBLISHES the index this
%            hook needs -- `report.epoch_index` rows are
%            (session_id, local_identifier, epoch_document_id), where
%            `local_identifier` IS the epoch string (epochMint.m:196,317,526).
%            ndi.migrate.local already calls it and already feeds that index to
%            resolveEpochAnchorFold (local.m:675, 1447-1453).
%
%      WHAT ACTUALLY BLOCKED IT WAS PASS ORDER, AND THAT IS NOW FIXED (team
%      decision, 2026-08-11). `resolveEnsembleMembership` ran at local.m:638
%      while `epochMint` ran at local.m:675, so this pass ran BEFORE the
%      epochs it points at existed and could emit nothing but unscoped edges.
%      It is now ordered AFTER epochMint and receives a resolver built from
%      epochMint's own `epoch_index`, exactly as sub-pass (7e) valid intervals
%      is ordered ("ORDER: after (7) FOR A REAL REASON, not for symmetry. It
%      reads the `epoch` documents epochMint appends; run before them it
%      refuses every interval and changes nothing").
%
%      THE EDGE COUNTS MOVE, AND THE EXPECTED MOVEMENT IS A PREDICTION, NOT A
%      MEASUREMENT. Scoping separates the dedupe key, so an ensemble recorded
%      over N epochs with the same roster now yields N rosters of edges where
%      it previously yielded one -- which is the point (the per-epoch roster
%      is the fact the signed model exists to preserve). NO CORPUS HAS RUN
%      THIS. epochMint's own header still reads "WRITTEN 2026-08-10, NEVER
%      EXECUTED", so the next corpus run is the FIRST measurement of the two
%      passes together, and the numbers may move for reasons neither this
%      comment nor its author anticipated. Read any figure quoted for this
%      pass as a prediction until a corpus prints one.
%
%      Note the key must stay the PAIR (session_id, epoch string): epochMint
%      measured `epochid.epochid` strings REUSED ACROSS SESSIONS in 142 of
%      corpus B's 149 distinct ids, so grouping on the string alone would fuse
%      epochs from different animals. OPTIONS.EpochDocumentIdFor already takes
%      both arguments.
%
%      HOOK, unchanged and ready: pass OPTIONS.EpochDocumentIdFor, a function
%      handle `docId = f(epochidString, sessionId)` returning '' when unknown.
%      When it returns a non-empty id the edge's time is framed by that epoch
%      (a `frame_id` edge and its inline `time_reference`; an `epoch_id`
%      dependency until [the epoch of a relation is its time's frame],
%      2026-12-27) and the dedupe key separates epochs. Nothing empty is ever
%      emitted (rule: never emit an empty edge).
%
%   3. NO CACHE, AND NO CACHE PROVENANCE. Decided by Jess Haley, 2026-10-22
%      [no ensemble cache] (V_eta_ensemble_plan.md), replacing the cache
%      clause of TEAM-SIGN-OFF [ensemble]: "the combined (times, neuron-id)
%      array is not kept as a cache; NDI rebuilds it on read from the
%      per-neuron trains, so no data body carries an `is_cache` marker ... A
%      v1 ensemble's combined bytes are dropped only after every member
%      neuron's train is verified present for that epoch." So this pass mints
%      no `derived_from` edge (REPORT.derived_from_minted stays 0, kept so a
%      reader of older reports finds the field), and when a map dissolves
%      (item 1, whose conditions ARE that verification) the acquisition_epoch
%      holding its combined bytes (`element_epoch_id`) leaves KEPT with it
%      (REPORT.combined_bytes_dropped, REPORT.dropped_carrier_ids).
%      ndi.element.ensemble/readtimeseries rebuilds the array on read.
%      (Until 2026-10-22 this item kept the carrier and recorded `derived_from`
%      provenance over it, waiting on a cache marker no schema declared.)
%
%   4. A STRANDED NEURON GETS NO EDGE. An edge to an id that is not in the
%      migrated set is an ORPHAN, and orphans are the corpus gate (the
%      11,448-orphan dissolution failure). Stranded ids are COUNTED and
%      RETURNED instead.
%
%   ---------------------------------------------------------------------
%   THE VERIFY-BEFORE-DELETE GATE MEASURES TRAINS, NOT SUBJECTS
%   ---------------------------------------------------------------------
%   An earlier revision of this pass offered `neuron_edges_stranded` as the
%   verify-before-delete instrument. IT MEASURES THE WRONG THING, in the
%   reassuring direction. `neuron_edges_stranded` asks whether the neuron
%   SUBJECT is in the migrated set -- but `migrators_j.element` turns every
%   element into a bare `subject` carrying NO data:
%
%       DID-matlab +did2/+convert/+migrators_j/element.m:89-95
%           subjectDoc.document_class = struct('class_name','subject', ...
%           subjectDoc.subject = struct('local_identifier', localId, ...
%
%   The spike times live in a SEPARATE document. So every neuron-subject can
%   be present, `neuron_edges_stranded` can read 0, and the per-neuron trains
%   can be absent to the last byte -- and dropping the combined binary on that
%   zero would destroy the only surviving copy. That is this project's
%   standing failure mode (a counter that reads clean while inspecting
%   something other than the question) applied to a DATA-LOSS gate.
%
%   WHAT A PER-NEURON TRAIN ACTUALLY IS, taken from NDI's own READER rather
%   than from a template or a schema (origin/main
%   +ndi/+element/timeseries.m:56-70, the readtimeseries path):
%
%       sq = ndi.query('depends_on','depends_on','element_id',element_doc.id()) & ...
%            ndi.query('','isa','element_epoch','') & ...
%            ndi.query('epochid.epochid','exact_string',epoch_timeref.epoch,'');
%       epochdoc = E.database_search(sq);
%       f = E.database_openbinarydoc(epochdoc,'epoch_binary_data.vhsb');
%
%   i.e. a train is an `element_epoch` whose `element_id` is the neuron, whose
%   `epochid.epochid` is the epoch, carrying the binary. `element_epoch` is
%   RENAMED to `acquisition_epoch` in V_eta (base.id preserved), and its
%   migrator keeps the file block. The writer agrees with the reader:
%   +ndi/element.m:382-393 mints `element_epoch` and sets `element_id`, and
%   +ndi/+element/timeseries.m:114-116 attaches `epoch_binary_data.vhsb`.
%
%   DO NOT RE-SIMPLIFY THE THREE BUCKETS BELOW INTO ONE. The whole failure
%   this guards against is a gate that reads a clean zero on a corpus where
%   every spike train is missing, and then AUTHORISES DROPPING THE ONLY COPY
%   of the combined binary. Any collapse of these buckets -- into a single
%   "trains_missing", into a boolean, into "stranded" -- reintroduces exactly
%   that, because it makes "the data is not there" indistinguishable from
%   "the data is there and I looked in the wrong place". The buckets are the
%   instrument; their separation IS the safety property, not presentation.
%
%   TRAIN PRESENCE IS THEREFORE REPORTED IN THREE BUCKETS, because "no train
%   anywhere" and "trains exist but not under this epoch id" are different
%   findings and must not be summed:
%     neuron_trains_present_this_epoch   train for THIS map's epochid
%     neuron_trains_other_epoch_only     neuron has train(s), none this epochid
%     neuron_trains_missing_entirely     neuron has no train document at all
%   The middle bucket is expected to be non-zero in principle: the reader
%   reaches its epoch through `syncgraph.time_convert`, so an ensemble's
%   epochid and a constituent neuron's epochid need not be the same string.
%   It is reported, never silently folded into either neighbour.
%
%   THE INSTRUMENT REPORTS ITS OWN DENOMINATOR TOO -- `train_documents_seen`
%   and `train_documents_with_binary`. If the second is 0 while the first is
%   large, this pass is looking at the wrong field and every "missing train"
%   is an artefact of the instrument, not a fact about the corpus. That
%   distinction is visible from the report alone.
%
%   NOTHING IS DELETED HERE AND NO SWITCH ENABLES DELETION. The gate is
%   MEASURED and reported (`verify_before_delete_clear`); acting on it is a
%   separate, team-gated build.
%
%   5. RESOLVED, NOT OPEN -- this item said the registry row for `member_of`
%      declares `"timed": false, "ordered": false` and disagreed with the
%      signed model. IT NOW AGREES, and the disagreement is closed:
%
%        $ python3 -c "import json;[print(r) for r in json.load(open(
%              'schemas/V_eta/stable/binding_registry_meta.json'))
%              ['relation_bindings'] if r['relation']['name']=='member_of']"
%        {'relation': {'node': 'RO:0002350', 'name': 'member_of'},
%         'class': 'directed_relation', 'child_role': 'the member',
%         'parent_role': 'the group', 'child_types': ['subject'],
%         'parent_types': ['subject'], 'timed': True, 'ordered': True}
%
%      (DENOMINATOR: 26 relation_bindings rows read.) So `ordered: true`
%      licenses the `order` this pass emits, and `timed: true` licenses the
%      epoch scoping item 2 describes. Nothing here needs a team call.
%
%   STATUS: authored without local MATLAB -- CI is the first execution of
%   every line here. The membership/cache half first ran GREEN in
%   test-eta-migrate.yml run 31463051482 (13/13). The train-verification half
%   added afterwards has its own tests in the same class; read a green run as
%   proving the pair is self-consistent, not as proving either matches NDI
%   ground truth -- the corpus gate remains the real check.
%
%   See also: ndi.migrate.local, ndi.migrate.internal.pathSPromotion,
%     ndi.migrate.internal.strainAssembly,
%     DID-schema schemas/V_eta_ensemble_plan.md.

arguments
    structs cell
    options.EpochDocumentIdFor = []      % f(epochidString, sessionId) -> docId | ''
end

% the binding rows' node and name (Jess Haley 2026-10-22 [vocabulary nodes]
% L1, [derived from general]), not literals
MEMBER_OF   = ndi.v2.vocabTerm('relation', 'member_of');

kept   = structs;
minted = {};

report = struct();
report.documents_inspected      = numel(structs);
report.ensemble_maps_seen       = 0;
report.ensemble_maps_used       = 0;
report.ensemble_maps_no_group   = 0;   % element_id missing or not a migrated subject
report.ensemble_maps_no_neurons = 0;   % map carries no usable neuron_id_# edge
report.distinct_ensembles_seen  = 0;   % distinct group ids (a map is PER EPOCH)
report.distinct_epochs_seen     = 0;   % distinct epochid.epochid strings
report.neuron_edges_seen        = 0;
report.neuron_edges_resolved    = 0;
report.neuron_edges_stranded    = 0;
report.stranded_neuron_ids      = {};
% --- verify-before-delete: TRAINS, not subjects (see header) --------------
report.train_documents_seen         = 0;  % acquisition_epoch docs in the batch
report.train_documents_with_binary  = 0;  % ... carrying epoch_binary_data.vhsb
report.neuron_trains_present_this_epoch = 0;
report.neuron_trains_other_epoch_only   = 0;
report.neuron_trains_missing_entirely   = 0;
report.neurons_missing_train_ids        = {};
report.verify_before_delete_clear       = false;
report.cache_carriers_seen      = 0;   % distinct element_epoch_id values
report.cache_carriers_resolved  = 0;   % ... that are present in the migrated set
report.member_of_minted         = 0;
report.derived_from_minted      = 0;
report.epoch_scoped_edges       = 0;
report.unscoped_edges           = 0;   % emitted, but NOT epoch-scoped
% Why a map could not be scoped -- three distinct facts, never summed.
report.maps_epoch_scoped              = 0;
report.maps_unscoped_no_resolver      = 0;  % caller wired no resolver
report.maps_unscoped_no_epoch_string  = 0;  % document carries no epochid
report.maps_unscoped_epoch_unresolved = 0;  % epochid named no minted epoch
report.epoch_scope_available    = ~isempty(options.EpochDocumentIdFor);
% D2 (Decided by Jess Haley, 2026-10-22 [ensemble retired]): the MAP document
% dissolves into its epoch-scoped member_of edges, per map, only when that
% map's own verify-before-delete holds. Every map is in exactly one bucket.
report.ensemble_maps_dissolved          = 0;
report.ensemble_maps_kept_not_scoped    = 0;  % no epoch to scope its edges by
report.ensemble_maps_kept_stranded      = 0;  % a neuron is not in the batch
report.ensemble_maps_kept_train_missing = 0;  % a neuron has no train this epoch
report.ensemble_maps_kept_no_neurons    = 0;  % no neuron_id_# edge at all
report.ensemble_maps_kept_no_group      = 0;  % element_id is no migrated entity
report.dissolved_map_ids                = {};
% every map kept is carried as v1 at the end of ndi.migrate.local; its carry
% register row ([carry register], Jess Haley, 2026-10-26)
report.carry_rows = struct('id', {}, 'row', {});
report.combined_bytes_dropped           = 0;  % carriers dropped with their map
report.dropped_carrier_ids              = {};
report.changed                  = false;
% THE RELATION EPOCH CENSUS (report only; changes nothing). Over the batch
% this pass hands on (KEPT plus MINTED), each count with its denominator:
% how many `member_of` relations are framed by an epoch (a `frame_id` edge
% to an epoch document in the batch), and how many directed_relation
% documents still carry the retired `epoch_id` ([the epoch of a relation is
% its time's frame], Jess Haley, 2026-12-27). Set by relationEpochCensus.
report.census_directed_relations_inspected   = 0;
report.census_directed_relations_with_epoch_id = 0;
report.census_member_of_inspected            = 0;
report.census_member_of_framed               = 0;   % any frame_id edge
report.census_member_of_framed_by_epoch      = 0;   % ... to an epoch document in the batch
report.census_epoch_documents_seen           = 0;

if isempty(structs)
    return;
end

% index the whole migrated set once: id -> class name
idClass = containers.Map('KeyType', 'char', 'ValueType', 'char');
for i = 1:numel(structs)
    bid = baseField(structs{i}, 'id', '');
    if ~isempty(bid)
        idClass(bid) = classNameOf(structs{i});
    end
end

% index every per-neuron TRAIN in the batch: elementId -> the epochid strings
% it carries data for. Mirrors NDI's own readtimeseries triple (header) --
% an acquisition_epoch, its `element_id`, and a binary payload.
trainEpochs = containers.Map('KeyType', 'char', 'ValueType', 'any');
for i = 1:numel(structs)
    if ~isTrainCarrier(structs{i})
        continue;
    end
    report.train_documents_seen = report.train_documents_seen + 1;
    if ~hasBinaryPayload(structs{i})
        continue;   % an epoch document with no bytes is not a train
    end
    report.train_documents_with_binary = report.train_documents_with_binary + 1;
    ownerId = depVal(structs{i}, 'element_id');
    if isempty(ownerId)
        continue;
    end
    ep = epochIdString(structs{i});
    if isKey(trainEpochs, ownerId)
        trainEpochs(ownerId) = [trainEpochs(ownerId), {ep}];
    else
        trainEpochs(ownerId) = {ep};
    end
end

seenEdge      = containers.Map('KeyType', 'char', 'ValueType', 'logical');
seenCarrier   = containers.Map('KeyType', 'char', 'ValueType', 'logical');
seenStranded  = containers.Map('KeyType', 'char', 'ValueType', 'logical');
seenGroup     = containers.Map('KeyType', 'char', 'ValueType', 'logical');
seenEpoch     = containers.Map('KeyType', 'char', 'ValueType', 'logical');
seenNoTrain   = containers.Map('KeyType', 'char', 'ValueType', 'logical');

for i = 1:numel(structs)
    s = structs{i};
    if ~strcmp(classNameOf(s), 'ensemble')
        continue;
    end
    report.ensemble_maps_seen = report.ensemble_maps_seen + 1;

    groupId = depVal(s, 'element_id');
    % The ensemble ELEMENT became a group-SUBJECT with its id preserved
    % (did2.convert.migrators_j.element: `subjectDoc.base = preBody.base`), so
    % element_id resolves to a `subject` in the migrated set.
    if isempty(groupId) || ~isSubject(idClass, groupId)
        report.ensemble_maps_no_group = report.ensemble_maps_no_group + 1;
        % carry-register: carry-099
        report.ensemble_maps_kept_no_group = report.ensemble_maps_kept_no_group + 1;
        report.carry_rows(end+1) = struct('id', char(baseField(s, 'id', '')), 'row', 'carry-099');
        continue;
    end

    % A map document is PER EPOCH, so ensemble_maps_seen over-counts ensembles.
    % Both denominators are reported rather than one standing in for the other.
    if ~isKey(seenGroup, groupId)
        seenGroup(groupId) = true;
        report.distinct_ensembles_seen = report.distinct_ensembles_seen + 1;
    end
    mapEpochStr = epochIdString(s);
    if ~isempty(mapEpochStr) && ~isKey(seenEpoch, mapEpochStr)
        seenEpoch(mapEpochStr) = true;
        report.distinct_epochs_seen = report.distinct_epochs_seen + 1;
    end

    sessionId = ndi.migrate.internal.sessionOf(s);
    ds        = baseField(s, 'creation_timestamp', '');
    if isempty(ds); ds = baseField(s, 'datestamp', ''); end
    [epochKey, epochStatus] = epochScope(s, sessionId, options.EpochDocumentIdFor);
    switch epochStatus
        case 'scoped'
            report.maps_epoch_scoped = report.maps_epoch_scoped + 1;
        case 'no_resolver'
            report.maps_unscoped_no_resolver = ...
                report.maps_unscoped_no_resolver + 1;
        case 'no_epoch_string'
            report.maps_unscoped_no_epoch_string = ...
                report.maps_unscoped_no_epoch_string + 1;
        case 'unresolved'
            report.maps_unscoped_epoch_unresolved = ...
                report.maps_unscoped_epoch_unresolved + 1;
    end

    % the cache carrier: the migrated acquisition_epoch that holds the combined
    % marked-point-process binary (element_epoch -> acquisition_epoch is a
    % RENAME, base.id preserved, so this edge still resolves).
    carrierId = depVal(s, 'element_epoch_id');
    carrierOk = false;
    if ~isempty(carrierId)
        if ~isKey(seenCarrier, carrierId)
            seenCarrier(carrierId) = true;
            report.cache_carriers_seen = report.cache_carriers_seen + 1;
            if isKey(idClass, carrierId)
                report.cache_carriers_resolved = report.cache_carriers_resolved + 1;
            end
        end
        carrierOk = isKey(idClass, carrierId);
    end

    neurons = neuronEdges(s);
    if isempty(neurons)
        % counted rather than silently skipped: this map contributes no
        % membership at all, and "fell through" must never be inferable only
        % by subtracting two other counters.
        report.ensemble_maps_no_neurons = report.ensemble_maps_no_neurons + 1;
        % carry-register: carry-099
        report.ensemble_maps_kept_no_neurons = report.ensemble_maps_kept_no_neurons + 1;
        report.carry_rows(end+1) = struct('id', char(baseField(s, 'id', '')), 'row', 'carry-099');
        continue;
    end
    report.ensemble_maps_used = report.ensemble_maps_used + 1;
    mapStranded = false;
    mapTrainMissing = false;

    for k = 1:numel(neurons)
        report.neuron_edges_seen = report.neuron_edges_seen + 1;
        neuronId = neurons(k).id;
        column   = neurons(k).column;

        % A neuron element became a subject with its id preserved, so an
        % unresolvable id means the train is NOT in this corpus. Emitting an
        % edge to it would be an orphan; count it for the verify-before-delete
        % gate instead.
        if ~isSubject(idClass, neuronId)
            mapStranded = true;
            report.neuron_edges_stranded = report.neuron_edges_stranded + 1;
            if ~isKey(seenStranded, neuronId)
                seenStranded(neuronId) = true;
                report.stranded_neuron_ids{end+1} = neuronId; %#ok<AGROW>
            end
            continue;
        end
        report.neuron_edges_resolved = report.neuron_edges_resolved + 1;

        % VERIFY-BEFORE-DELETE. The subject exists; does its TRAIN? Three
        % buckets, never summed -- see the header.
        if ~isKey(trainEpochs, neuronId)
            mapTrainMissing = true;
            report.neuron_trains_missing_entirely = ...
                report.neuron_trains_missing_entirely + 1;
            if ~isKey(seenNoTrain, neuronId)
                seenNoTrain(neuronId) = true;
                report.neurons_missing_train_ids{end+1} = neuronId; %#ok<AGROW>
            end
        elseif ~isempty(mapEpochStr) && any(strcmp(trainEpochs(neuronId), mapEpochStr))
            report.neuron_trains_present_this_epoch = ...
                report.neuron_trains_present_this_epoch + 1;
        else
            mapTrainMissing = true;
            % the neuron has data, but not filed under this map's epochid.
            % NDI reaches a neuron's epoch through syncgraph.time_convert, so
            % the two strings need not agree; this is reported, not folded in.
            report.neuron_trains_other_epoch_only = ...
                report.neuron_trains_other_epoch_only + 1;
        end

        mKey = ['m|' groupId '|' neuronId '|' int2str(column) '|' epochKey];
        if ~isKey(seenEdge, mKey)
            seenEdge(mKey) = true;
            % `order` counts from 0 (T14; did-schema directed_relation.order,
            % [author order from 0]); v1's neuron_id_N column is 1-based
            % its id derived from the edge it is (MKEY: ensemble, neuron,
            % column, epoch), not random ([migration reliability practices]
            % (b), Jess Haley, 2026-10-26)
            minted{end+1} = relationBody(neuronId, groupId, MEMBER_OF, ...
                column - 1, epochKey, sessionId, ds, 'migrated_ensemble_member', ...
                did2.convert.mintId('ensemble member_of', mKey)); %#ok<AGROW>
            report.member_of_minted = report.member_of_minted + 1;
            if ~isempty(epochKey)
                report.epoch_scoped_edges = report.epoch_scoped_edges + 1;
            else
                % Emitted, but carrying no epoch: membership is preserved
                % (dropping it would lose the roster outright) while the
                % per-epoch fact is NOT. Counted, never silent.
                report.unscoped_edges = report.unscoped_edges + 1;
            end
        end

        % NO `derived_from` cache-provenance edge: Decided by Jess Haley,
        % 2026-10-22 [no ensemble cache] -- the combined array is not kept as
        % a cache at all; NDI rebuilds it on read from the per-neuron trains
        % (ndi.element.ensemble/readtimeseries).
    end

    % D2: does THIS map dissolve? Only when everything it says is now said by
    % edges that carry its epoch, and every per-neuron train it rests on is
    % in the batch for that epoch (the signed verify-before-delete, per map).
    % carry-register: carry-099 (the three kept buckets)
    if isempty(epochKey)
        report.ensemble_maps_kept_not_scoped = report.ensemble_maps_kept_not_scoped + 1;
        report.carry_rows(end+1) = struct('id', char(baseField(s, 'id', '')), 'row', 'carry-099');
    elseif mapStranded
        report.ensemble_maps_kept_stranded = report.ensemble_maps_kept_stranded + 1;
        report.carry_rows(end+1) = struct('id', char(baseField(s, 'id', '')), 'row', 'carry-099');
    elseif mapTrainMissing
        report.ensemble_maps_kept_train_missing = report.ensemble_maps_kept_train_missing + 1;
        report.carry_rows(end+1) = struct('id', char(baseField(s, 'id', '')), 'row', 'carry-099');
    else
        report.ensemble_maps_dissolved = report.ensemble_maps_dissolved + 1;
        report.dissolved_map_ids{end+1} = baseField(s, 'id', ''); %#ok<AGROW>
        % [no ensemble cache]: the combined bytes go with the map, now that
        % every member's own train for this epoch is verified present
        if carrierOk && isKey(idClass, carrierId) ...
                && any(strcmp(idClass(carrierId), {'acquisition_epoch', 'element_epoch'}))
            report.combined_bytes_dropped = report.combined_bytes_dropped + 1;
            report.dropped_carrier_ids{end+1} = carrierId; %#ok<AGROW>
        end
    end
end

% the dissolved maps leave KEPT; nothing else does
if ~isempty(report.dissolved_map_ids)
    keepIdx = true(1, numel(kept));
    for i = 1:numel(kept)
        keepIdx(i) = ~any(strcmp(baseField(kept{i}, 'id', ''), ...
            [report.dissolved_map_ids, report.dropped_carrier_ids]));
    end
    kept = kept(keepIdx);
end

% The verify-before-delete verdict. It is a MEASUREMENT -- nothing in this
% file deletes anything, and no option enables deletion. `false` when nothing
% was inspected, so an empty batch can never read as a clearance.
report.verify_before_delete_clear = ...
    report.ensemble_maps_used > 0 && ...
    report.neuron_edges_resolved > 0 && ...
    report.neuron_edges_stranded == 0 && ...
    report.neuron_trains_missing_entirely == 0 && ...
    report.neuron_trains_other_epoch_only == 0;

report.changed = ~isempty(minted) || ~isempty(report.dissolved_map_ids);
report = relationEpochCensus([reshape(kept, 1, []), reshape(minted, 1, [])], report);
end

function report = relationEpochCensus(bodies, report)
%RELATIONEPOCHCENSUS Count, over BODIES, the directed_relation documents and
%   those still carrying an `epoch_id` edge or field, and the `member_of`
%   relations and those framed by an epoch. Every count states what it
%   inspected (report.census_*_inspected). Reads only; changes nothing.
epochIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for i = 1:numel(bodies)
    if isEpochBody(bodies{i})
        bid = baseField(bodies{i}, 'id', '');
        if ~isempty(bid)
            epochIds(char(bid)) = true;
        end
    end
end
report.census_epoch_documents_seen = double(epochIds.Count);
for i = 1:numel(bodies)
    s = bodies{i};
    if ~isDirectedRelation(s)
        continue;
    end
    report.census_directed_relations_inspected = ...
        report.census_directed_relations_inspected + 1;
    if carriesEpochId(s)
        report.census_directed_relations_with_epoch_id = ...
            report.census_directed_relations_with_epoch_id + 1;
    end
    if ~isMemberOf(s)
        continue;
    end
    report.census_member_of_inspected = report.census_member_of_inspected + 1;
    frames = ndi.v2.edgeIds(s, 'frame_id');
    if isempty(frames)
        continue;
    end
    report.census_member_of_framed = report.census_member_of_framed + 1;
    if any(cellfun(@(f) isKey(epochIds, char(f)), frames))
        report.census_member_of_framed_by_epoch = ...
            report.census_member_of_framed_by_epoch + 1;
    end
end
end

function tf = isDirectedRelation(s)
tf = strcmp(classNameOf(s), 'directed_relation');
if ~tf && isfield(s, 'document_class') && isstruct(s.document_class) ...
        && isfield(s.document_class, 'superclasses') ...
        && isstruct(s.document_class.superclasses) ...
        && isfield(s.document_class.superclasses, 'class_name')
    tf = any(strcmp({s.document_class.superclasses.class_name}, 'directed_relation'));
end
end

function tf = carriesEpochId(s)
% an `epoch_id` depends_on edge with a value, or an `epoch_id` field in the
% directed_relation block (either layout)
tf = ~isempty(ndi.v2.edgeIds(s, 'epoch_id'));
if ~tf
    v = ndi.v2.blockOf(s, 'directed_relation', 'epoch_id', []);
    tf = ~isempty(v);
end
end

function tf = isMemberOf(s)
tf = false;
t = ndi.v2.blockOf(s, 'directed_relation', 'relation', []);
if ~isempty(t)
    try
        tf = any(logical(ndi.v2.vocabIs('relation', t, 'member_of')));
    catch
        tf = false;
    end
end
end

function tf = isEpochBody(s)
% an `epoch` document, or an `entity` whose type is epoch (as epochMint and
% ndi.migrate.internal.expectedEpochPairs read it)
c = classNameOf(s);
tf = strcmp(c, 'epoch');
if ~tf && strcmp(c, 'entity')
    try
        t = ndi.v2.blockOf(s, 'entity', 'type', []);
        tf = ~isempty(t) && any(logical(did2.build.isVocabulary(t, 'entity_type', 'epoch')));
    catch
        tf = false;
    end
end
end

% ===================== builders ========================================

function body = relationBody(childId, parentId, relTerm, order, epochDocId, ...
        sessionId, ds, ~, id)
%RELATIONBODY One `directed_relation` (did-schema #88: `child_id` /
%   `parent_id`, no base.name). Emits only NON-EMPTY edges: the epoch is
%   written only when OPTIONS.EpochDocumentIdFor supplied a real id (item 2 of
%   the header), as the frame of the relation's own inline time ([the epoch
%   of a relation is its time's frame], Jess Haley, 2026-12-27): a
%   `frame_id` edge to the epoch and a `time_reference` block with no
%   reading, "happens during" its frame (RO:0002092, the origin relation
%   migration writes on every time it makes: did2.convert.originRelation),
%   so the time names its frame as a time must. `epoch_id` is not written.
%   The slots are declared and OPTIONAL on directed_relation, so an unscoped
%   edge cannot quarantine under #37 RequiredDependencies.
time = [];
frames = {};
if ~isempty(epochDocId)
    frames = {epochDocId};
    time = struct('origin_relation', struct('node', 'RO:0002092', 'name', 'happens during'));
end
body = ndi.migrate.internal.etaShape.relation(childId, parentId, relTerm, ...
    'Id', id, 'Order', order, 'FrameIds', frames, 'Time', time, ...
    'SessionId', sessionId, 'Datestamp', ds);
end

% ===================== struct accessors ================================

function [key, status] = epochScope(s, sessionId, resolverFcn)
%EPOCHSCOPE The epoch DOCUMENT id for this map, and WHY when there is none.
%   An unscoped edge is not one fact but three, and they have different
%   remedies: no resolver wired (a caller/order problem), no epoch string on
%   the document (a source-data fact), or a string that named no minted epoch
%   (an epochMint coverage gap). Collapsing them into one empty string is how
%   "it did not resolve" becomes indistinguishable from "there was nothing to
%   resolve".
key = '';
epochStr = epochIdString(s);
if isempty(resolverFcn)
    status = 'no_resolver';
    return;
end
if isempty(epochStr)
    status = 'no_epoch_string';
    return;
end
try
    key = char(resolverFcn(epochStr, sessionId));
catch
    key = '';   % a resolver that throws is a resolver that did not resolve
end
if isempty(key)
    status = 'unresolved';
else
    status = 'scoped';
end
end

function out = neuronEdges(s)
%NEURONEDGES The `neuron_id_#` edges, with their 1-based column index.
%   add_dependency_value_n appends `neuron_id_1`, `neuron_id_2`, ... in the
%   loop order that also writes neuron_names.txt, so the suffix IS the column.
out = struct('id', {}, 'column', {});
if ~isfield(s, 'depends_on') || ~isstruct(s.depends_on)
    return;
end
for k = 1:numel(s.depends_on)
    d = s.depends_on(k);
    if ~isfield(d, 'name'); continue; end
    tok = regexp(char(d.name), '^neuron_id_(\d+)$', 'tokens', 'once');
    if isempty(tok); continue; end
    v = depEntryValue(d);
    if isempty(v); continue; end     % never mint an edge for an empty value
    out(end+1) = struct('id', v, 'column', str2double(tok{1})); %#ok<AGROW>
end
if ~isempty(out)
    [~, order] = sort([out.column]);
    out = out(order);
end
end

function tf = isTrainCarrier(s)
%ISTRAINCARRIER True for a document that can hold an element's epoch data.
%   `element_epoch` is RENAMED to `acquisition_epoch` in V_eta with base.id
%   preserved. Pass-1 output carries the V_eta name; the did_v1 name is
%   accepted too so this instrument cannot silently read zero if it is ever
%   pointed at an unmigrated batch -- a false "no trains" would block a
%   deletion, never permit one.
c = classNameOf(s);
tf = strcmp(c, 'acquisition_epoch') || strcmp(c, 'element_epoch');
end

function tf = hasBinaryPayload(s)
%HASBINARYPAYLOAD True when the epoch document actually carries bytes.
%   NDI attaches `epoch_binary_data.vhsb`
%   (+ndi/+element/timeseries.m:114-116) and the template declares it under
%   `files.file_list`; both spellings are accepted because the
%   restated-tombstone defect showed the two are not reliably distinguished
%   across the tree.
tf = false;
for blk = {'files', 'file'}
    name = blk{1};
    if isfield(s, name) && isstruct(s.(name)) && isfield(s.(name), 'file_list')
        fl = s.(name).file_list;
        if ~isempty(fl)
            tf = true; return;
        end
    end
end
end

function e = epochIdString(s)
%EPOCHIDSTRING The `epochid.epochid` join key, or '' when absent.
e = '';
if isfield(s, 'epochid') && isstruct(s.epochid) && isfield(s.epochid, 'epochid') ...
        && ~isempty(s.epochid.epochid)
    e = char(s.epochid.epochid);
end
end

function tf = isSubject(idClass, id)
%ISSUBJECT The id names a migrated entity (did-schema #88 `entity`; `subject`
%   before #88). An element became one, id preserved.
tf = ~isempty(id) && isKey(idClass, id) && any(strcmp(idClass(id), {'entity', 'subject'}));
end

function c = classNameOf(s)
c = '';
if isfield(s, 'document_class') && isstruct(s.document_class) ...
        && isfield(s.document_class, 'class_name')
    c = char(s.document_class.class_name);
end
end

function v = depEntryValue(d)
% `value` is the v1 key (the raw map); `document_id` the key a v2 document
% pass 1 built carries (the acquisition_epoch trains' `element_id`)
v = '';
if isfield(d, 'value') && ~isempty(d.value)
    v = char(d.value);
elseif isfield(d, 'document_id') && ~isempty(d.document_id)
    v = char(d.document_id);
end
end

function v = depVal(s, name)
v = '';
if isfield(s, 'depends_on') && isstruct(s.depends_on)
    for k = 1:numel(s.depends_on)
        d = s.depends_on(k);
        if isfield(d, 'name') && strcmp(d.name, name)
            v = depEntryValue(d);
            return;
        end
    end
end
end

function v = baseField(s, name, default)
% the root's field in either layout (ndi.v2.rootField: `base.<name>` nested,
% top-level flat; did-schema #414)
v = default;
x = ndi.v2.rootField(s, name, []);
if isempty(x)
    return;
end
v = x;
end
