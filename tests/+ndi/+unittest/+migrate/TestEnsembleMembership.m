classdef TestEnsembleMembership < matlab.unittest.TestCase
%TESTENSEMBLEMEMBERSHIP Unit tests for the V_eta ensemble second pass (pure
%   struct logic; no database, schema, or MATLAB toolbox needed).
%
%   ndi.migrate.internal.ensembleMembership turns each did_v1 `ensemble` MAP
%   document into graph-native membership: a `member_of` `directed_relation`
%   from every constituent neuron-subject to the ensemble group-subject
%   (carrying its column order in `order`), plus `derived_from` provenance
%   recording that the combined marked-point-process binary is a rebuildable
%   CACHE of those same neurons.
%
%   The roster comes from the map document's `neuron_id_#` depends_on EDGES --
%   NOT from `neuron_names.txt`. `add_dependency_value_n` appends
%   `neuron_id_1`, `neuron_id_2`, ... in the loop that writes the names
%   (origin/main:+ndi/+element/ensemble.m:274-276), so the suffix index IS the
%   column index; the tests below pin that, including when the depends_on
%   entries arrive out of order.
%
%   The pass ADDS ONLY. Nothing is dropped -- the map document, the
%   `acquisition_epoch` and its bytes all survive, because the
%   verify-before-delete gate has not run on a corpus. testNothingIsEverDropped
%   pins that.
%
%   THE GATE MEASURES TRAINS, NOT SUBJECTS. `neuron_edges_stranded` asks only
%   whether the neuron SUBJECT is present, and migrators_j.element turns an
%   element into a bare `subject` with no data -- so it can read 0 while every
%   spike train is absent, which would license destroying the only copy.
%   testSubjectPresentButTrainAbsentIsNotAClearance pins exactly that case.
%   A train is an acquisition_epoch owned by the neuron and carrying
%   `epoch_binary_data.vhsb`, which is the triple NDI's own readtimeseries
%   searches for (origin/main:+ndi/+element/timeseries.m:56-70); the fixtures
%   below are built to the did_v1 `element_epoch.json` template, not to a
%   V_eta schema.
%
%   Run with:  runtests('ndi.unittest.migrate.TestEnsembleMembership')
%
%   The fixtures/accessors are LOCAL FUNCTIONS (below the classdef), called
%   unqualified from the Test methods -- the same arrangement
%   TestPathSPromotion uses, because a class-qualified static reference fails
%   to resolve in a packaged class.

    methods (Test)

        function testTheSameInputMintsTheSameIds(testCase)
            % [migration reliability practices] (b) (Jess Haley, 2026-10-26,
            % did-schema did_v2_go_forward_class_audit.md): a document the
            % migration mints gets an id derived from its source, "so two runs
            % on the same input are identical and can be diffed". The ids must
            % not depend on the order the documents are read in either
            % (NDI-matlab #1235: database order is not data), so the input is
            % also run reversed. NEW is the ids the pass minted (not one of
            % its input ids): it must be non-empty, or this proves nothing.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            [~, a] = ndi.migrate.internal.ensembleMembership(structs);
            [~, b] = ndi.migrate.internal.ensembleMembership(structs);
            [~, r] = ndi.migrate.internal.ensembleMembership(structs(end:-1:1));
            ids = ndi.unittest.migrate.mintedIdSet(a);
            new = setdiff(ids, ndi.unittest.migrate.mintedIdSet(structs));
            testCase.verifyNotEmpty(new, 'the pass minted no new id');
            testCase.verifyEqual(ndi.unittest.migrate.mintedIdSet(b), ids);
            testCase.verifyEqual(ndi.unittest.migrate.mintedIdSet(r), ids);
        end

        function testMembershipMintedAndNoCacheProvenance(testCase)
            % RENAMED and the derived_from half INVERTED 2026-10-22 (was
            % testMembershipAndCacheProvenanceMinted): Decided by Jess Haley,
            % 2026-10-22 [no ensemble cache] -- no cache, so no derived_from
            % provenance over the combined bytes.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            [~, minted, report] = ndi.migrate.internal.ensembleMembership(structs);

            testCase.verifyTrue(report.changed);
            testCase.verifyEqual(report.member_of_minted, 2);
            testCase.verifyEqual(report.derived_from_minted, 0);

            m = ofRelation(minted, 'member_of');
            testCase.verifyEqual(numel(m), 2);
            % child_id = the neuron, parent_id = the ensemble group-subject
            testCase.verifyEqual(depValue(m{1}, 'child_id'), 'nrn_1');
            testCase.verifyEqual(depValue(m{1}, 'parent_id'), 'ens_1');
            testCase.verifyEqual(ndi.v2.blockOf(m{1}, 'directed_relation', 'relation').node, 'RO:0002350');
            % column order rides on the declared `order` ordinal
            % (`sequence` until did-schema T20; only `order` is emitted)
            % 0-based (T14): column 1 is order 0
            testCase.verifyEqual(ndi.v2.blockOf(m{1}, 'directed_relation', 'order'), 0);
            testCase.verifyEqual(ndi.v2.blockOf(m{2}, 'directed_relation', 'order'), 1);
            testCase.verifyFalse(isfield(ndi.v2.blockStruct(m{1}, 'directed_relation'), 'sequence'));

            testCase.verifyEmpty(ofRelation(minted, 'derived_from'));
        end

        function testTheMapPassOneHandsOnIsRead(testCase)
            % [ensemble and generic_file keep their conversions] and
            % [ensemble and generic_file checked as v1] (Jess Haley,
            % 2026-11-01): DID-matlab's pass 1 hands a v1 `ensemble` on
            % unchanged, stamped did_v1 (universalRenames is deleted, DID-matlab
            % #351). Run the map through did2.convert.v1_to_v2 and give THAT
            % output to this pass: it must be the raw v1 map, and it must still
            % become membership.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            map = structs{end};
            raw = rmfield(map, 'document_class');
            raw.document_class = rmfield(map.document_class, 'schema_version');
            out = did2.convert.v1_to_v2({raw}, 'Validate', false, ...
                'TargetVersion', 'did_v2');
            testCase.assertEmpty(out.quarantine);
            testCase.assertNumElements(out.migrated, 1);
            handed = out.migrated{1}.toStruct();
            testCase.verifyEqual(handed.document_class.class_name, 'ensemble');
            testCase.verifyEqual(handed.document_class.schema_version, 'did_v1');
            testCase.verifyEqual(handed.app.name, 'ndi.element.ensemble');
            testCase.verifyEqual(depValue(handed, 'neuron_id_2'), 'nrn_2');
            structs{end} = handed;
            [~, minted, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.ensemble_maps_seen, 1);
            testCase.verifyEqual(report.ensemble_maps_used, 1);
            testCase.verifyEqual(report.member_of_minted, 2);
            m = ofRelation(minted, 'member_of');
            testCase.verifyEqual(depValue(m{2}, 'child_id'), 'nrn_2');
            testCase.verifyEqual(depValue(m{2}, 'parent_id'), 'ens_1');
        end

        function testMintedRelationShapeIsVEta(testCase)
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            [~, minted, ~] = ndi.migrate.internal.ensembleMembership(structs);
            rel = minted{1};
            % regression guard copied from Path-S: `subject_relation` was
            % renamed to `relation` in V_eta, and a stale block is an
            % undeclared top-level block that quarantines.
            testCase.verifyFalse(isfield(rel, 'subject_relation'));
            supers = {rel.document_class.superclasses.class_name};
            testCase.verifyTrue(any(strcmp(supers, 'relation')));
            testCase.verifyFalse(any(strcmp(supers, 'subject_relation')));
            testCase.verifyEqual(rel.document_class.class_name, 'directed_relation');
            testCase.verifyEqual(rel.document_class.schema_version, 'did_v2');
            testCase.verifyNotEmpty(ndi.document.idOf(rel));
            % the session id is a field, or the `session_id` edge on a
            % schema that keeps it as one (did-schema #88)
            if ndi.v2.sessionIsStated()
                % membership is stated ([session membership is stated, not
                % stored]): the relation stores no session at all
                testCase.verifyEmpty(ndi.v2.edgeIds(rel, 'session_id'));
                testCase.verifyFalse(isfield(rel, 'session_id'));
            elseif isfield(ndi.v2.blockStruct(rel, 'base'), 'session_id')
                testCase.verifyEqual(rel.base.session_id, 'sess_1');
            else
                testCase.verifyEqual(depValue(rel, 'session_id'), 'sess_1');
            end
            testCase.verifyFalse((isfield(rel, 'base') && isfield(rel.base, 'name')), ...
                'V_eta documents never write base.name (#73 item 54)');
        end

        function testAnUnscopedMapIsKeptAndCounted(testCase)
            % INVERTED 2026-10-22 (was testNothingIsEverDropped): D2 (Decided
            % by Jess Haley, 2026-10-22 [ensemble retired]) dissolves a map
            % into its epoch-scoped member_of edges. With no epoch to scope
            % them by, the map is the only per-epoch record and STAYS,
            % counted; the acquisition_epoch is never touched here.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            [kept, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(numel(kept), numel(structs));
            testCase.verifyTrue(anyClass(kept, 'ensemble'));
            testCase.verifyTrue(anyClass(kept, 'acquisition_epoch'));
            testCase.verifyEqual(report.ensemble_maps_kept_not_scoped, 1);
            testCase.verifyEqual(report.ensemble_maps_dissolved, 0);
        end

        function testAScopedVerifiedMapDissolvesIntoItsEdges(testCase)
            % D2: every neuron resolved, every neuron's own train present for
            % this epoch, edges scoped by the epoch -> the map leaves; its
            % edges carry the roster, the column order and the epoch, and the
            % combined-bytes carrier goes with it ([no ensemble cache]).
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            structs{end+1} = trainBody('nrn_1', 'epoch_a');
            structs{end+1} = trainBody('nrn_2', 'epoch_a');
            [kept, minted, report] = ndi.migrate.internal.ensembleMembership( ...
                structs, 'EpochDocumentIdFor', @(e, sid) ['epochdoc_' e]);
            testCase.verifyEqual(report.ensemble_maps_dissolved, 1);
            testCase.verifyEqual(report.dissolved_map_ids, {'map_ens_1_epoch_a'});
            testCase.verifyFalse(anyClass(kept, 'ensemble'), 'the map dissolved');
            testCase.verifyEqual(numel(kept), numel(structs) - 2, 'the map and the combined bytes left');
            testCase.verifyEqual(report.combined_bytes_dropped, 1);
            testCase.verifyEqual(report.dropped_carrier_ids, {'aepoch_epoch_a'});
            ids = cellfun(@(x) ndi.document.idOf(x), kept, 'UniformOutput', false);
            testCase.verifyFalse(any(strcmp(ids, 'aepoch_epoch_a')));
            testCase.verifyTrue(all(ismember({'train_nrn_1_epoch_a', 'train_nrn_2_epoch_a'}, ids)), ...
                'the per-neuron trains stay');
            m = ofRelation(minted, 'member_of');
            testCase.verifyEqual(numel(m), 2);
            for k = 1:numel(m)
                % CHANGED for [the epoch of a relation is its time's frame]
                % (Jess Haley, 2026-12-27): the epoch is the frame of the
                % edge's own inline time, and no `epoch_id` is written
                testCase.verifyEqual(depValue(m{k}, 'frame_id'), 'epochdoc_epoch_a', ...
                    'the epoch frames the relation''s time');
                names = {m{k}.depends_on.name};
                testCase.verifyFalse(any(strcmp(names, 'epoch_id')), 'epoch_id is not written');
                tr = ndi.v2.blockOf(m{k}, 'directed_relation', 'time_reference', []);
                testCase.assertTrue(isstruct(tr) && ~isempty(tr), 'the edge carries its own time');
                testCase.verifyEqual(tr.origin_relation.node, 'RO:0002092', ...
                    'happens during its frame');
                testCase.verifyFalse(isfield(tr, 'value'), 'no reading: the epoch is the whole time');
                testCase.verifyEqual(ndi.v2.relationEpoch(m{k}), 'epochdoc_epoch_a', ...
                    'read back as the relation''s epoch');
                testCase.verifyEqual(depValue(m{k}, 'parent_id'), 'ens_1');
            end
            testCase.verifyTrue(report.changed);
        end

        function testAMapWithAMissingTrainIsKeptAndCounted(testCase)
            % The verify-before-delete is per map: one neuron with no train
            % for this epoch keeps the map, in its own bucket.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            structs{end+1} = trainBody('nrn_1', 'epoch_a');
            [kept, ~, report] = ndi.migrate.internal.ensembleMembership( ...
                structs, 'EpochDocumentIdFor', @(e, sid) ['epochdoc_' e]);
            testCase.verifyEqual(report.ensemble_maps_dissolved, 0);
            testCase.verifyEqual(report.ensemble_maps_kept_train_missing, 1);
            testCase.verifyTrue(anyClass(kept, 'ensemble'));
        end

        function testAMapWithAStrandedNeuronIsKeptAndCounted(testCase)
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            structs{end+1} = trainBody('nrn_1', 'epoch_a');
            structs = dropId(structs, 'nrn_2');
            [kept, ~, report] = ndi.migrate.internal.ensembleMembership( ...
                structs, 'EpochDocumentIdFor', @(e, sid) ['epochdoc_' e]);
            testCase.verifyEqual(report.ensemble_maps_kept_stranded, 1);
            testCase.verifyTrue(anyClass(kept, 'ensemble'));
        end

        function testColumnOrderComesFromTheEdgeSuffix(testCase)
            % depends_on order must not matter: `neuron_id_2` listed first
            % still lands in column 2.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            map = firstOfClass(structs, 'ensemble');
            map.depends_on = [dep('element_id', 'ens_1'), ...
                dep('element_epoch_id', 'aepoch_epoch_a'), ...
                dep('neuron_id_2', 'nrn_2'), ...
                dep('neuron_id_1', 'nrn_1')];
            structs = replaceClass(structs, 'ensemble', map);

            [~, minted, ~] = ndi.migrate.internal.ensembleMembership(structs);
            m = ofRelation(minted, 'member_of');
            byChild = containers.Map();
            for k = 1:numel(m)
                byChild(depValue(m{k}, 'child_id')) = ndi.v2.blockOf(m{k}, 'directed_relation', 'order');
            end
            testCase.verifyEqual(byChild('nrn_1'), 0);
            testCase.verifyEqual(byChild('nrn_2'), 1);
        end

        function testStrandedNeuronIsCountedAndGetsNoEdge(testCase)
            % A neuron whose train is not in this corpus must NOT get an edge
            % -- that edge would be an orphan, and orphans are the corpus gate.
            % It is counted instead: this is the verify-before-delete
            % instrument.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            structs = dropId(structs, 'nrn_2');

            [~, minted, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.neuron_edges_seen, 2);
            testCase.verifyEqual(report.neuron_edges_resolved, 1);
            testCase.verifyEqual(report.neuron_edges_stranded, 1);
            testCase.verifyEqual(report.stranded_neuron_ids, {'nrn_2'});
            testCase.verifyEqual(report.member_of_minted, 1);
            for k = 1:numel(minted)
                testCase.verifyNotEqual(depValue(minted{k}, 'child_id'), 'nrn_2');
                testCase.verifyNotEqual(depValue(minted{k}, 'parent_id'), 'nrn_2');
            end
        end

        function testNoGroupSubjectMintsNothing(testCase)
            % The ensemble ELEMENT becomes a group-SUBJECT with its id
            % preserved. If that subject is absent, `parent` would be an empty
            % or dangling edge -- so nothing is minted for this map.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            structs = dropId(structs, 'ens_1');

            [kept, minted, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyFalse(report.changed);
            testCase.verifyEmpty(minted);
            testCase.verifyEqual(report.ensemble_maps_seen, 1);
            testCase.verifyEqual(report.ensemble_maps_no_group, 1);
            testCase.verifyEqual(numel(kept), numel(structs));
        end

        function testMissingCacheCarrierStillMintsMembership(testCase)
            % Membership does not depend on the binary. With no resolvable
            % acquisition_epoch, member_of is still minted and derived_from is
            % not (no child to point at).
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            structs = dropId(structs, 'aepoch_epoch_a');

            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.member_of_minted, 1);
            testCase.verifyEqual(report.derived_from_minted, 0);
            testCase.verifyEqual(report.cache_carriers_seen, 1);
            testCase.verifyEqual(report.cache_carriers_resolved, 0);
        end

        function testEdgesAreDedupedWhenTheEpochCannotBeCarried(testCase)
            % Two epochs of the same ensemble with the same roster. Without an
            % epoch slot the two rosters are indistinguishable, so the edges
            % collapse instead of being emitted twice -- and the map documents
            % stay, because they are then the only durable per-epoch record.
            a = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            b = mapOnly('ens_1', 'epoch_b', {'nrn_1', 'nrn_2'});
            structs = [a, b];

            [kept, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.ensemble_maps_seen, 2);
            testCase.verifyEqual(report.member_of_minted, 2);
            testCase.verifyFalse(report.epoch_scope_available);
            testCase.verifyEqual(report.epoch_scoped_edges, 0);
            testCase.verifyEqual(numel(kept), numel(structs));
        end

        function testEpochScopeHookSeparatesEpochs(testCase)
            % When a caller can resolve an epochid string to an `epoch`
            % document (open item #60 -- not built), the edges become
            % epoch-scoped and the two rosters no longer collapse.
            a = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            b = mapOnly('ens_1', 'epoch_b', {'nrn_1', 'nrn_2'});
            structs = [a, b];
            resolver = @(epochStr, sessionId) ['epochdoc_' epochStr];

            [~, minted, report] = ndi.migrate.internal.ensembleMembership( ...
                structs, 'EpochDocumentIdFor', resolver);
            testCase.verifyTrue(report.epoch_scope_available);
            testCase.verifyEqual(report.member_of_minted, 4);
            m = ofRelation(minted, 'member_of');
            scopes = {};
            for k = 1:numel(m)
                % the epoch is the frame of the edge's time ([the epoch of a
                % relation is its time's frame])
                scopes{end+1} = depValue(m{k}, 'frame_id'); %#ok<AGROW>
            end
            testCase.verifyTrue(any(strcmp(scopes, 'epochdoc_epoch_a')));
            testCase.verifyTrue(any(strcmp(scopes, 'epochdoc_epoch_b')));
            testCase.verifyEqual(report.epoch_scoped_edges, ...
                report.member_of_minted + report.derived_from_minted);
        end

        function testEpochScopeIsAbsentNotEmptyByDefault(testCase)
            % Never emit an empty edge: with no resolver there is no `epoch_id`
            % entry at all, rather than one carrying '' -- and no frame and
            % no time, the shape the epoch takes now ([the epoch of a
            % relation is its time's frame])
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            [~, minted, ~] = ndi.migrate.internal.ensembleMembership(structs);
            for k = 1:numel(minted)
                names = {minted{k}.depends_on.name};
                testCase.verifyFalse(any(strcmp(names, 'epoch_id')));
                testCase.verifyFalse(any(strcmp(names, 'frame_id')));
                testCase.verifyEmpty(ndi.v2.blockOf(minted{k}, 'directed_relation', 'time_reference', []), ...
                    'an unscoped edge has no time');
                for j = 1:numel(minted{k}.depends_on)
                    testCase.verifyNotEmpty(minted{k}.depends_on(j).value);
                end
            end
        end

        function testReportStatesItsDenominator(testCase)
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.documents_inspected, numel(structs));
            testCase.verifyEqual(report.neuron_edges_seen, ...
                report.neuron_edges_resolved + report.neuron_edges_stranded);
        end

        % ============ verify-before-delete: TRAINS, not subjects ============
        % The gate that licenses dropping the combined marked-point-process
        % bytes. A neuron SUBJECT existing proves nothing about its spike
        % times: migrators_j.element turns an element into a bare `subject`
        % with no data, and the train is a separate acquisition_epoch. These
        % tests pin that the gate asks the data question.

        function testSubjectPresentButTrainAbsentIsNotAClearance(testCase)
            % THE DEFECT THIS BUCKET EXISTS FOR. Both neuron-subjects are
            % present, so neuron_edges_stranded is 0 -- and there is not one
            % per-neuron train in the batch. Dropping the combined binary here
            % would destroy the only copy of every spike time.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);

            testCase.verifyEqual(report.neuron_edges_stranded, 0);
            testCase.verifyEqual(report.neuron_trains_missing_entirely, 2);
            testCase.verifyEqual(sort(report.neurons_missing_train_ids), ...
                {'nrn_1', 'nrn_2'});
            testCase.verifyFalse(report.verify_before_delete_clear);
        end

        function testGateClearsOnlyWhenEveryTrainIsPresent(testCase)
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            structs{end+1} = trainBody('nrn_1', 'epoch_a');
            structs{end+1} = trainBody('nrn_2', 'epoch_a');

            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.neuron_trains_present_this_epoch, 2);
            testCase.verifyEqual(report.neuron_trains_missing_entirely, 0);
            testCase.verifyEqual(report.neuron_trains_other_epoch_only, 0);
            testCase.verifyEmpty(report.neurons_missing_train_ids);
            testCase.verifyTrue(report.verify_before_delete_clear);
        end

        function testOnePartialTrainBlocksTheGate(testCase)
            % One of two neurons has a train. The gate must NOT clear.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            structs{end+1} = trainBody('nrn_1', 'epoch_a');

            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.neuron_trains_present_this_epoch, 1);
            testCase.verifyEqual(report.neuron_trains_missing_entirely, 1);
            testCase.verifyEqual(report.neurons_missing_train_ids, {'nrn_2'});
            testCase.verifyFalse(report.verify_before_delete_clear);
        end

        function testTrainUnderAnotherEpochIsItsOwnBucket(testCase)
            % NDI reaches a neuron's epoch through syncgraph.time_convert, so
            % an ensemble's epochid and a neuron's epochid need not be the
            % same string. "has data, filed elsewhere" must not be reported as
            % "has no data" -- nor silently accepted as a clearance.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            structs{end+1} = trainBody('nrn_1', 'a_different_epoch');

            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.neuron_trains_missing_entirely, 0);
            testCase.verifyEqual(report.neuron_trains_present_this_epoch, 0);
            testCase.verifyEqual(report.neuron_trains_other_epoch_only, 1);
            testCase.verifyFalse(report.verify_before_delete_clear);
        end

        function testEpochDocumentWithNoBytesIsNotATrain(testCase)
            % An acquisition_epoch naming the neuron's epoch but carrying no
            % binary holds no spike times. It is counted as a document seen,
            % NOT as a train.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            structs{end+1} = trainBodyWithoutBytes('nrn_1', 'epoch_a');

            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.neuron_trains_missing_entirely, 1);
            testCase.verifyFalse(report.verify_before_delete_clear);
            % the ensemble's own carrier has bytes; the neuron's does not
            testCase.verifyEqual(report.train_documents_seen, 2);
            testCase.verifyEqual(report.train_documents_with_binary, 1);
        end

        function testInstrumentReportsItsOwnDenominator(testCase)
            % If train_documents_with_binary were 0 while train_documents_seen
            % was large, every "missing train" would be an artefact of this
            % pass reading the wrong field. Both numbers are published so the
            % two situations are distinguishable from the report alone.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            structs{end+1} = trainBody('nrn_1', 'epoch_a');

            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.train_documents_seen, 2);
            testCase.verifyEqual(report.train_documents_with_binary, 2);
        end

        function testStrandedSubjectAlsoBlocksTheGate(testCase)
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            structs{end+1} = trainBody('nrn_1', 'epoch_a');
            structs = dropId(structs, 'nrn_2');

            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.neuron_edges_stranded, 1);
            testCase.verifyFalse(report.verify_before_delete_clear);
        end

        function testEmptyBatchNeverReadsAsAClearance(testCase)
            % A gate that clears when nothing was inspected is the "all-zero
            % counts read as clean" failure. Absence of findings is not a pass.
            [~, ~, report] = ndi.migrate.internal.ensembleMembership({});
            testCase.verifyFalse(report.verify_before_delete_clear);

            structs = {subjectBody('nrn_1')};
            [~, ~, r2] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyFalse(r2.verify_before_delete_clear);
        end

        % ==================== the other denominators ========================

        function testDistinctEnsemblesAndEpochsAreCountedSeparately(testCase)
            % A map document is PER EPOCH, so ensemble_maps_seen over-counts
            % ensembles. Two epochs of ONE ensemble = 2 maps, 1 ensemble,
            % 2 epochs.
            a = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            b = mapOnly('ens_1', 'epoch_b', {'nrn_1'});
            structs = [a, b];

            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.ensemble_maps_seen, 2);
            testCase.verifyEqual(report.distinct_ensembles_seen, 1);
            testCase.verifyEqual(report.distinct_epochs_seen, 2);
        end

        function testMapWithNoNeuronEdgesIsCountedNotSilentlySkipped(testCase)
            % "Fell through" must be a named number, never something you have
            % to infer by subtracting two others.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            map = firstOfClass(structs, 'ensemble');
            map.depends_on = [dep('element_id', 'ens_1'), ...
                dep('element_epoch_id', 'aepoch_epoch_a')];
            structs = replaceClass(structs, 'ensemble', map);

            [~, minted, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.ensemble_maps_seen, 1);
            testCase.verifyEqual(report.ensemble_maps_used, 0);
            testCase.verifyEqual(report.ensemble_maps_no_neurons, 1);
            testCase.verifyEmpty(minted);
            testCase.verifyFalse(report.verify_before_delete_clear);
        end

        % ============ epoch scoping: WHY an edge is unscoped ================
        % The signed model requires EPOCH-SCOPED member_of edges. When the
        % epoch does not resolve the edge is still emitted (dropping it would
        % lose the roster) but it is never unscoped SILENTLY -- and the three
        % reasons are counted apart, because they have different remedies.

        function testUnresolvedEpochStillMintsButIsCountedApart(testCase)
            % A resolver that knows no epochs: the edges must survive, carry
            % NO epoch_id, and land in the `epoch_unresolved` bucket -- not in
            % `no_epoch_string`, because the document HAS an epoch string.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            resolver = @(epochStr, sessionId) '';

            [~, minted, report] = ndi.migrate.internal.ensembleMembership( ...
                structs, 'EpochDocumentIdFor', resolver);

            testCase.verifyEqual(report.member_of_minted, 1);
            testCase.verifyEqual(report.epoch_scoped_edges, 0);
            testCase.verifyEqual(report.unscoped_edges, ...
                report.member_of_minted + report.derived_from_minted);
            testCase.verifyEqual(report.maps_unscoped_epoch_unresolved, 1);
            testCase.verifyEqual(report.maps_unscoped_no_epoch_string, 0);
            testCase.verifyEqual(report.maps_unscoped_no_resolver, 0);
            testCase.verifyEqual(report.maps_epoch_scoped, 0);
            for k = 1:numel(minted)
                names = {minted{k}.depends_on.name};
                testCase.verifyFalse(any(strcmp(names, 'epoch_id')));
                testCase.verifyFalse(any(strcmp(names, 'frame_id')), 'nor a frame');
            end
        end

        function testMapWithNoEpochStringIsItsOwnReason(testCase)
            % No epochid on the document at all: a source-data fact, distinct
            % from a resolver that failed.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            map = firstOfClass(structs, 'ensemble');
            map.epochid = struct('epochid', '');
            structs = replaceClass(structs, 'ensemble', map);
            resolver = @(epochStr, sessionId) ['epochdoc_' epochStr];

            [~, ~, report] = ndi.migrate.internal.ensembleMembership( ...
                structs, 'EpochDocumentIdFor', resolver);
            testCase.verifyEqual(report.maps_unscoped_no_epoch_string, 1);
            testCase.verifyEqual(report.maps_unscoped_epoch_unresolved, 0);
            testCase.verifyEqual(report.member_of_minted, 1);
            testCase.verifyEqual(report.unscoped_edges, ...
                report.member_of_minted + report.derived_from_minted);
        end

        function testNoResolverIsItsOwnReasonNotAFailedLookup(testCase)
            % Nothing wired: a caller/order problem, and it must not be
            % reported as though an epoch failed to resolve.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.maps_unscoped_no_resolver, 1);
            testCase.verifyEqual(report.maps_unscoped_epoch_unresolved, 0);
            testCase.verifyEqual(report.maps_unscoped_no_epoch_string, 0);
            testCase.verifyFalse(report.epoch_scope_available);
        end

        function testScopedAndUnscopedEdgesAccountForEveryEdge(testCase)
            % One epoch resolves, one does not. Every emitted edge lands in
            % exactly one of the two buckets -- no edge is uncounted.
            a = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            b = mapOnly('ens_1', 'epoch_b', {'nrn_1'});
            structs = [a, b];
            resolver = @resolveOnlyA;

            [~, ~, report] = ndi.migrate.internal.ensembleMembership( ...
                structs, 'EpochDocumentIdFor', resolver);
            testCase.verifyEqual(report.maps_epoch_scoped, 1);
            testCase.verifyEqual(report.maps_unscoped_epoch_unresolved, 1);
            testCase.verifyEqual( ...
                report.epoch_scoped_edges + report.unscoped_edges, ...
                report.member_of_minted + report.derived_from_minted);
        end

        function testScopingSeparatesRostersThatWouldOtherwiseCollapse(testCase)
            % THE POINT OF THE REORDER. Two epochs, same roster: unscoped they
            % dedupe to one set of edges and the per-epoch fact is lost;
            % scoped they stay two. This pins the behaviour the signed model
            % asks for, and the count change the corpus should show.
            a = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            b = mapOnly('ens_1', 'epoch_b', {'nrn_1', 'nrn_2'});
            structs = [a, b];

            [~, ~, unscoped] = ndi.migrate.internal.ensembleMembership(structs);
            resolver = @(epochStr, sessionId) ['epochdoc_' epochStr];
            [~, ~, scoped] = ndi.migrate.internal.ensembleMembership( ...
                structs, 'EpochDocumentIdFor', resolver);

            testCase.verifyEqual(unscoped.member_of_minted, 2);
            testCase.verifyEqual(scoped.member_of_minted, 4);
            testCase.verifyEqual(scoped.maps_epoch_scoped, 2);
            testCase.verifyEqual(scoped.unscoped_edges, 0);
        end

        function testEmptyCorpusIsInertAndStillReports(testCase)
            [kept, minted, report] = ndi.migrate.internal.ensembleMembership({});
            testCase.verifyEmpty(kept);
            testCase.verifyEmpty(minted);
            testCase.verifyFalse(report.changed);
            testCase.verifyEqual(report.documents_inspected, 0);
        end

        function testCorpusWithNoEnsembleIsUntouched(testCase)
            structs = {subjectBody('nrn_1')};
            [kept, minted, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyFalse(report.changed);
            testCase.verifyEmpty(minted);
            testCase.verifyEqual(numel(kept), 1);
            testCase.verifyEqual(report.ensemble_maps_seen, 0);
        end

        % ============ the relation epoch census (report only) ==============
        % report.census_*: over the batch the pass hands on (kept + minted),
        % member_of relations framed by an epoch out of member_of inspected,
        % and directed_relation documents carrying `epoch_id` out of
        % directed_relation inspected. Counts, each with its denominator.

        function testCensusCountsFramedMemberOfOutOfInspected(testCase)
            % two scoped edges, both framed; the frame is an epoch document
            % in the batch, so both count as framed by an epoch
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            structs{end+1} = trainBody('nrn_1', 'epoch_a');
            structs{end+1} = trainBody('nrn_2', 'epoch_a');
            structs{end+1} = epochEntityBody('epochdoc_epoch_a');
            [~, ~, report] = ndi.migrate.internal.ensembleMembership( ...
                structs, 'EpochDocumentIdFor', @(e, sid) ['epochdoc_' e]);
            testCase.verifyEqual(report.epoch_scoped_edges, 2);
            testCase.verifyEqual(report.census_epoch_documents_seen, 1);
            testCase.verifyEqual(report.census_directed_relations_inspected, 2);
            testCase.verifyEqual(report.census_member_of_inspected, 2);
            testCase.verifyEqual(report.census_member_of_framed, 2);
            testCase.verifyEqual(report.census_member_of_framed_by_epoch, 2);
            testCase.verifyEqual(report.census_directed_relations_with_epoch_id, 0);
        end

        function testCensusFrameNotAnEpochInTheBatchIsFramedOnly(testCase)
            % the resolver names an id no document in the batch has: framed,
            % but not counted as framed BY AN EPOCH
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            [~, ~, report] = ndi.migrate.internal.ensembleMembership( ...
                structs, 'EpochDocumentIdFor', @(e, sid) ['epochdoc_' e]);
            testCase.verifyEqual(report.census_member_of_inspected, 2);
            testCase.verifyEqual(report.census_member_of_framed, 2);
            testCase.verifyEqual(report.census_member_of_framed_by_epoch, 0);
            testCase.verifyEqual(report.census_epoch_documents_seen, 0);
        end

        function testCensusUnscopedEdgesAreInspectedNotFramed(testCase)
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.census_member_of_inspected, 2);
            testCase.verifyEqual(report.census_member_of_framed, 0);
            testCase.verifyEqual(report.census_member_of_framed_by_epoch, 0);
        end

        function testCensusCountsARelationStillCarryingEpochId(testCase)
            % a directed_relation already in the batch with an `epoch_id`
            % edge is counted, out of every directed_relation inspected
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            structs{end+1} = oldEpochIdRelation('rel_old', 'nrn_1', 'ens_1', 'epochdoc_x');
            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.census_directed_relations_inspected, 3);
            testCase.verifyEqual(report.census_directed_relations_with_epoch_id, 1);
            testCase.verifyEqual(report.census_member_of_inspected, 3);
        end

        function testCensusOnAnEmptyBatchInspectsNothing(testCase)
            [~, ~, report] = ndi.migrate.internal.ensembleMembership({});
            testCase.verifyEqual(report.census_directed_relations_inspected, 0);
            testCase.verifyEqual(report.census_member_of_inspected, 0);
            testCase.verifyEqual(report.census_directed_relations_with_epoch_id, 0);
        end

        % ============ the gate must REACH a log ============================
        % ndi.migrate.internal.ensembleGateReport is the renderer. Before it
        % existed the gate was computed on every run and printed by nothing:
        % local.m stored it at result.secondPass.ensembleMembership and
        % printSummary printed five lines, none from any second pass. These
        % tests pin the three properties that make the rendering safe rather
        % than decorative -- absent is not zero, the buckets are never summed,
        % and NOT CLEAR always carries its reason.

        function testGateRenderStatesItsDenominatorFirst(testCase)
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1'});
            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            lines = ndi.migrate.internal.ensembleGateReport(report);
            testCase.verifyNotEmpty(lines);
            % Rule 5: the denominator is first and unconditional.
            testCase.verifyNotEmpty(strfind(lines{1}, 'DENOMINATOR:'));
            testCase.verifyNotEmpty(strfind(lines{1}, ...
                sprintf('%d document(s) inspected', numel(structs))));
        end

        function testNoReportRendersNotMeasuredAndNotAClearance(testCase)
            % A pass that did not run must be distinguishable from a corpus
            % that was inspected and found clean. Both the empty-report path
            % and the never-set path go through it.
            for r = {[], ''}
                lines = ndi.migrate.internal.ensembleGateReport(r{1});
                joined = strjoin(lines, ' ');
                testCase.verifyNotEmpty(strfind(joined, 'DENOMINATOR: NONE'));
                testCase.verifyNotEmpty(strfind(joined, 'NOT MEASURED'));
                testCase.verifyEmpty(strfind(joined, 'CLEAR'), ...
                    'a missing report must never render the word CLEAR');
            end
        end

        function testAbsentCounterRendersABSENTNeverZero(testCase)
            % THE SUBSTITUTION THIS GUARDS AGAINST: a report whose shape
            % drifted rendering as a corpus full of clean zeroes.
            report = struct('documents_inspected', 7);
            lines = ndi.migrate.internal.ensembleGateReport(report);
            joined = strjoin(lines, ' ');
            testCase.verifyNotEmpty(strfind(joined, 'ABSENT'));
            % and the verdict itself, when absent, is not a clearance
            testCase.verifyNotEmpty(strfind(joined, ...
                'ABSENT -- no verdict was computed, which is NOT a clearance'));
        end

        function testEmptyCorpusRendersNotClearBecauseNothingWasInspected(testCase)
            % An untested zero must say so. The assembler already returns
            % false here; the renderer must give the REASON, so a run with no
            % ensembles cannot read as a quiet pass.
            [~, ~, report] = ndi.migrate.internal.ensembleMembership({});
            lines = ndi.migrate.internal.ensembleGateReport(report);
            joined = strjoin(lines, ' ');
            testCase.verifyNotEmpty(strfind(joined, 'NOT CLEAR'));
            testCase.verifyNotEmpty(strfind(joined, 'nothing was inspected'));
            testCase.verifyNotEmpty(strfind(joined, 'UNTESTED, not clean'));
        end

        function testMissingTrainsAreRenderedAsTheReasonNotClear(testCase)
            % The defect the gate exists for: both subjects present, zero
            % stranded, and not one spike train in the batch.
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            lines = ndi.migrate.internal.ensembleGateReport(report);
            joined = strjoin(lines, ' ');
            testCase.verifyNotEmpty(strfind(joined, 'NOT CLEAR'));
            testCase.verifyNotEmpty(strfind(joined, ...
                '2 neuron(s) have NO train document at all'));
            testCase.verifyNotEmpty(strfind(joined, 'only surviving copy'));
        end

        function testThreeTrainBucketsAreRenderedSeparatelyAndNeverSummed(testCase)
            % Buckets: 1 present here, 1 other-epoch-only, 1 missing. Their
            % separation IS the safety property, so no total may be offered.
            structs = ensembleCorpus('ens_1', 'epoch_a', ...
                {'nrn_1', 'nrn_2', 'nrn_3'});
            structs{end+1} = trainBody('nrn_1', 'epoch_a');
            structs{end+1} = trainBody('nrn_2', 'epoch_zzz');
            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyEqual(report.neuron_trains_present_this_epoch, 1);
            testCase.verifyEqual(report.neuron_trains_other_epoch_only, 1);
            testCase.verifyEqual(report.neuron_trains_missing_entirely, 1);

            lines = ndi.migrate.internal.ensembleGateReport(report);
            joined = strjoin(lines, ' ');
            testCase.verifyNotEmpty(strfind(joined, 'DELIBERATELY NOT SUMMED'));
            testCase.verifyEmpty(strfind(joined, 'trains_total'));
            testCase.verifyEmpty(strfind(lower(joined), 'total trains'));
            % all three reasons present, none folded into a neighbour
            testCase.verifyNotEmpty(strfind(joined, 'NO train document at all'));
            testCase.verifyNotEmpty(strfind(joined, 'DIFFERENT epochid'));
        end

        function testClearVerdictRendersWithNoReasonsAndNoDeletionClaim(testCase)
            structs = ensembleCorpus('ens_1', 'epoch_a', {'nrn_1', 'nrn_2'});
            structs{end+1} = trainBody('nrn_1', 'epoch_a');
            structs{end+1} = trainBody('nrn_2', 'epoch_a');
            [~, ~, report] = ndi.migrate.internal.ensembleMembership(structs);
            testCase.verifyTrue(report.verify_before_delete_clear);

            lines = ndi.migrate.internal.ensembleGateReport(report);
            joined = strjoin(lines, ' ');
            testCase.verifyNotEmpty(strfind(joined, ...
                'VERIFY-BEFORE-DELETE: CLEAR'));
            testCase.verifyEmpty(strfind(joined, 'because:'));
            % CLEAR is a measurement, never an authorisation
            testCase.verifyNotEmpty(strfind(joined, 'Nothing here deletes bytes'));
        end

        function testInstrumentWarningFiresWhenNoEpochDocumentCarriesBytes(testCase)
            % If every epoch document in reach carries no binary, the train
            % counts describe the query, not the corpus. The header asks for
            % that distinction to be visible from the output alone.
            report = struct( ...
                'documents_inspected',              10, ...
                'ensemble_maps_used',               1, ...
                'neuron_edges_resolved',            2, ...
                'neuron_edges_stranded',            0, ...
                'neuron_trains_missing_entirely',   2, ...
                'neuron_trains_other_epoch_only',   0, ...
                'train_documents_seen',             40, ...
                'train_documents_with_binary',      0, ...
                'verify_before_delete_clear',       false);
            lines = ndi.migrate.internal.ensembleGateReport(report);
            joined = strjoin(lines, ' ');
            testCase.verifyNotEmpty(strfind(joined, 'INSTRUMENT WARNING'));
            testCase.verifyNotEmpty(strfind(joined, ...
                'a property of the query, not of the corpus'));
        end

    end
end

% ===================== fixtures + accessors (test-only) ====================

function s = ensembleCorpus(ensembleId, epochId, neuronIds)
% A migrated corpus fragment: the ensemble group-subject, one neuron-subject
% per member, the acquisition_epoch that carries the combined binary, and the
% `ensemble` map document that ties them together.
s = {subjectBody(ensembleId)};
for k = 1:numel(neuronIds)
    s{end+1} = subjectBody(neuronIds{k}); %#ok<AGROW>
end
s{end+1} = acquisitionEpochBody(['aepoch_' epochId], epochId, ensembleId);
s{end+1} = mapBody(ensembleId, epochId, neuronIds);
end

function s = mapOnly(ensembleId, epochId, neuronIds)
% A second epoch of the same ensemble: another acquisition_epoch + map, no new
% subjects.
s = {acquisitionEpochBody(['aepoch_' epochId], epochId, ensembleId), ...
     mapBody(ensembleId, epochId, neuronIds)};
end

function b = mapBody(ensembleId, epochId, neuronIds)
% The map AS PASS 1 HANDS IT ON: the raw v1 document, NDI's own spelling
% (NDI-matlab main database_documents/ensemble/ensemble.json and its writer
% +ndi/+element/ensemble.m buildMapDoc), stamped did_v1. DID-matlab's
% did2.convert.v1_to_v2 renames nothing since #351 deleted universalRenames
% ([ensemble and generic_file checked as v1], Jess Haley, 2026-11-01):
% superclasses by `definition`, edges {name, value}, `app` name/version.
b = struct();
b.document_class = v1dc('ensemble', 'ensemble/ensemble.json', ...
    {'base.json', 'epochid.json', 'app.json'});
deps = [dep('element_id', ensembleId), ...
        dep('element_epoch_id', ['aepoch_' epochId])];
for k = 1:numel(neuronIds)
    deps(end+1) = dep(sprintf('neuron_id_%d', k), neuronIds{k}); %#ok<AGROW>
end
b.depends_on = deps;
b.base = base(['map_' ensembleId '_' epochId]);
b.epochid = struct('epochid', epochId);
b.app = struct('name', 'ndi.element.ensemble', 'version', '1.0', 'url', '', ...
    'os', '', 'os_version', '', 'interpreter', '', 'interpreter_version', '');
b.files = struct('file_list', {{'neuron_names.txt'}});
b.ensemble = struct('ensemble_name', 'V1', 'value_type', 'spiketimes', ...
    'value_description', '', 'num_neurons', numel(neuronIds), ...
    'clocktype', 'dev_local_time');
end

function x = v1dc(name, definition, superDefinitions)
% a v1 document_class as NDI writes it (superclasses name only their
% `definition`), with the did_v1 stamp pass 1 adds
x = struct('definition', ['$NDIDOCUMENTPATH/' definition], ...
    'validation', ['$NDISCHEMAPATH/' strrep(definition, '.json', '_schema.json')], ...
    'class_name', name, 'property_list_name', name, 'class_version', 1, ...
    'superclasses', struct('definition', ...
        cellfun(@(d) ['$NDIDOCUMENTPATH/' d], superDefinitions, 'UniformOutput', false)), ...
    'schema_version', 'did_v1');
end

function b = epochEntityBody(id)
% an epoch document as epochMint mints it: an `entity` whose type is the
% {node, name} term DID-matlab did2.convert.epochMint writes (registeredTerm
% of the epoch node, 'recording epoch'). did2.build.vocabulary returns the
% NODE only, not a term.
b = subjectBody(id);
b.entity = struct('type', did2.convert.registeredTerm( ...
    did2.build.vocabulary('entity_type', 'epoch'), 'recording epoch'), ...
    'local_identifier', id);
end

function b = oldEpochIdRelation(id, childId, parentId, epochDocId)
% a member_of directed_relation in the retired shape: an `epoch_id` edge
b = struct();
b.document_class = dc('directed_relation', {'base'});
b.depends_on = [dep('child_id', childId), dep('parent_id', parentId), ...
    dep('epoch_id', epochDocId)];
b.base = base(id);
b.directed_relation = struct('relation', ndi.v2.vocabTerm('relation', 'member_of'));
end

function b = subjectBody(id)
% migrators_j.element on did-schema #88: an `entity`, id preserved
b = struct();
b.document_class = dc('entity', {'base'});
b.depends_on = struct('name', {}, 'value', {});
b.base = base(id);
b.entity = struct('type', struct('node', '', 'name', 'device'), ...
    'local_identifier', id);
end

function b = acquisitionEpochBody(id, epochId, elementId)
% The migrated `element_epoch`: element_id + epochid.epochid + the binary.
% Shape taken from the did_v1 template
% (origin/main:src/ndi/ndi_common/database_documents/element_epoch.json --
% depends_on element_id, files.file_list ["epoch_binary_data.vhsb"],
% superclasses base + epochid), which is the document NDI's readtimeseries
% path searches for at +ndi/+element/timeseries.m:56-70.
b = struct();
b.document_class = dc('acquisition_epoch', {'base', 'epochid'});
b.depends_on = dep('element_id', elementId);
b.base = base(id);
b.epochid = struct('epochid', epochId);
b.acquisition_epoch = struct('clocks', struct('clock', 'dev_local_time'));
b.files = struct('file_list', {{'epoch_binary_data.vhsb'}});
end

function b = trainBody(neuronId, epochId)
% A PER-NEURON SPIKE TRAIN: the same acquisition_epoch shape, but owned by
% the neuron rather than by the ensemble. This is the thing the
% verify-before-delete gate must find before the combined bytes may go.
b = acquisitionEpochBody(['train_' neuronId '_' epochId], epochId, neuronId);
end

function b = trainBodyWithoutBytes(neuronId, epochId)
% An epoch document for the neuron that carries NO binary -- it names an
% epoch but holds no spike times, so it is not a train.
b = trainBody(neuronId, epochId);
% NOTE: `struct('file_list', {{}})` would build a 0x0 STRUCT ARRAY -- struct()
% distributes over cell values, and {} has zero elements. Assign the field
% instead, which is the only way to get a 1x1 struct with an empty cell field.
b.files = struct();
b.files.file_list = {};
end

function x = dc(name, supers)
sc = struct('class_name', {}, 'class_version', {});
for i = 1:numel(supers)
    sc(i) = struct('class_name', supers{i}, 'class_version', '1.0.0');
end
x = struct('class_name', name, 'class_version', '1.0.0', ...
    'superclasses', sc, 'schema_version', 'did_v2');
end

function x = dep(name, value)
x = struct('name', name, 'value', value);
end

function x = base(id)
x = struct('id', id, 'session_id', 'sess_1', 'name', 'n', ...
    'datestamp', '2024-01-01T00:00:00.000Z');
end

function out = ofRelation(bodies, relationName)
% every minted directed_relation carrying RELATIONNAME, in mint order
out = {};
for k = 1:numel(bodies)
    b = bodies{k};
    if ~strcmp(b.document_class.class_name, 'directed_relation'); continue; end
    if ndi.v2.vocabIs('relation', ndi.v2.blockOf(b, 'directed_relation', 'relation'), relationName)
        out{end+1} = b; %#ok<AGROW>
    end
end
end

function tf = anyClass(bodies, className)
tf = false;
for k = 1:numel(bodies)
    if strcmp(bodies{k}.document_class.class_name, className)
        tf = true; return;
    end
end
end

function b = firstOfClass(bodies, className)
b = [];
for k = 1:numel(bodies)
    if strcmp(bodies{k}.document_class.class_name, className)
        b = bodies{k}; return;
    end
end
end

function bodies = replaceClass(bodies, className, newBody)
for k = 1:numel(bodies)
    if strcmp(bodies{k}.document_class.class_name, className)
        bodies{k} = newBody; return;
    end
end
end

function bodies = dropId(bodies, id)
out = {};
for k = 1:numel(bodies)
    if strcmp(ndi.document.idOf(bodies{k}), id); continue; end
    out{end+1} = bodies{k}; %#ok<AGROW>
end
bodies = out;
end

function docId = resolveOnlyA(epochStr, sessionId) %#ok<INUSD>
% A resolver that knows 'epoch_a' and nothing else. Matches the hook's
% signature f(epochidString, sessionId) so it can be passed as @resolveOnlyA
% rather than wrapped in an anonymous function.
docId = '';
if strcmp(epochStr, 'epoch_a')
    docId = 'epochdoc_epoch_a';
end
end

function v = depValue(s, name)
v = '';
for k = 1:numel(s.depends_on)
    if strcmp(s.depends_on(k).name, name)
        v = s.depends_on(k).value; return;
    end
end
end
