classdef TestSubjectStrainAssembly < matlab.unittest.TestCase
%TESTSUBJECTSTRAINASSEMBLY Unit tests for the V_eta subject-attached strain
%   second pass, #78 (pure struct logic; no database, schema, or toolbox).
%
%   ndi.migrate.internal.subjectStrainAssembly takes the did_v1 bodies AND the
%   migrated bodies, because everything it adds lives in a document other than
%   the one that needs it. On did-schema #88's shape
%   (V_eta_entity_composition_plan.md secs. 1, 4, 5) it mints one DEDUPLICATED
%   strain ENTITY (`entity`, type `strain`) per distinct strain with its
%   species / genetic strain type as ASSERTIONS about it, REPLACES the
%   subject's own `strain` assertion by an `instance_of` relation (subject ->
%   strain, keeping the assertion's id), wires the pedigree as `derived_from`
%   relations, moves the `genetic strain type` assertion onto the strain and
%   drops the duplicate `species` assertion.
%
%   ---------------------------------------------------------------------
%   WHERE THE FIXTURES COME FROM -- the WRITER, never a DID-side schema
%   ---------------------------------------------------------------------
%   The did_v1 half is what `openMINDSobj2ndi_document(strainObj, sessionId,
%   'subject', subjectId)` produces, read from NDI origin/main:
%
%     +ndi/+database/+fun/openMINDSobj2struct.m
%         every child object becomes its OWN document and the parent's field
%         becomes {'ndi://<childNdiId>'} -- a CELL, which is why
%         `fields.species` and `fields.backgroundStrain` are cellstr here
%     +ndi/+database/+fun/openMINDSobj2ndi_document.m
%         for i=1:numel(s)                          <- parent AND every child
%         add_dependency_value_n(...,'openminds',id_here,'ErrorIfNotFound',0)
%         set_dependency_value(d{i},'openminds','','ErrorIfNotFound',0)
%                                                   <- a leaf gets an EMPTY dep
%         if ~isempty(dependency_name)
%             d{i} = d{i}.set_dependency_value(dependency_name,dependency_value);
%                                    <- subject_id on EVERY document, parent
%                                       and children alike. That one line is
%                                       why a subject ends up with a `species`,
%                                       a `genetic strain type` and one
%                                       `strain` assertion PER ANCESTOR.
%
%   The strain objects themselves are the four production
%   SubjectInformationCreators:
%
%     +setup/+conv/+dabrowska/SubjectInformationCreator.m getStrain (:160-186)
%         st_sd = Strain('name',"SD",'species',sp,'ontologyIdentifier',
%                        "RRID:RGD_70508",'geneticStrainType',"wildtype")
%         st_trans.name = 'OTR-IRES-Cre'; st_trans.backgroundStrain = st_sd;
%         -- all three objects are constructed INSIDE the method, so every
%            table row mints fresh documents. That is the duplication this
%            pass exists to collapse.
%     +setup/+conv/+hunsberger/SubjectInformationCreator.m :70-107
%         strain.backgroundStrain = [ArcCreERT2,eYFP];   <- a real F1 cross,
%         ArcCreERT2.backgroundStrain = SvEv;               a DAG, not a tree
%         eYFP.backgroundStrain       = SvEv;
%     +setup/+NDIMaker/subjectMaker.m :265-274
%         species / strain / biologicalSex are THREE SEPARATE calls, so the
%         species object serialised inside the strain graph and the standalone
%         species document are two documents with two ids. That is the
%         duplicate `species` assertion.
%
%   The migrated half is what did2.convert.migrators_j.openminds_subject emits
%   on #88 (DID-matlab port-88: `jStatement(preBody, 'term_assertion', ...,
%   'Id', preBody.base.id)` through did2.build.statement): ONE `assertion`
%   with the `term` value kind per source document, the source id PRESERVED
%   (what this pass joins on), an `entity_id` edge to the subject and nothing
%   else (the openminds_# links are gone by then), the variable from the
%   openMINDS type on the `statement` block and the value on the `term` block.
%   The subject is an `entity` of type `organism` (migrators_j.subject).
%   testPreEightyEightAssertionsAreStillRead feeds the pre-#88 spelling too.
%
%   Run with:  runtests('ndi.unittest.migrate.TestSubjectStrainAssembly')
%
%   Fixtures/accessors are LOCAL FUNCTIONS below the classdef, as in
%   TestStrainAssembly and TestPathSPromotion.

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
            %
            % VALUES as well as ids: each strain group's documents take their
            % datestamp from the group's representative, chosen by content
            % (the earliest v1 datestamp, ties by id;
            % ndi.migrate.internal.earliestByContent), never from the Strain
            % document read first. So the rat read FIRST is given the LATER
            % datestamp: a pass that took the first one read gives the two
            % orders different values, and the earliest is checked by name.
            %
            % Two more choices among several documents, also by content:
            % - WHICH duplicate species assertion survives: rat1 is given a
            %   second subject-level species assertion, written LAST and
            %   stamped EARLIEST, so the earliest (ties by id) is not the one
            %   read first in either order; the kept set must be the same;
            % - the strain's global_identifier: the same in both orders, and
            %   with no `openminds:` id in either ([lab-made strain ids are an
            %   accepted loss too], Jess Haley, 2026-11-19).
            [v1, mig] = twoRatsSameGenotype();
            extra = assertionDoc('rat1_species_extra', 'sess_A', 'rat1', ...
                'species', 'NCBITaxon:10116', 'Rattus norvegicus');
            if isfield(extra, 'base')   % nested; flat keeps it at the top level (did-schema #414)
                extra.base.creation_timestamp = '2024-05-01T00:00:00.000Z';
            else
                extra.(stampName(extra)) = '2024-05-01T00:00:00.000Z';
            end
            mig{end+1} = extra;
            early = '2024-06-01T12:00:00.000Z';
            late  = '2024-06-02T09:30:00.000Z';
            for k = 1:numel(v1)
                if startsWith(ndi.document.idOf(v1{k}), 'rat1_')
                    v1{k}.base.datestamp = late;
                else
                    v1{k}.base.datestamp = early;
                end
            end
            [keptA, a, repA] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            [keptB, b] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            [keptR, r] = ndi.migrate.internal.subjectStrainAssembly( ...
                v1(end:-1:1), mig(end:-1:1));
            ids = ndi.unittest.migrate.mintedIdSet(a);
            new = setdiff(ids, [ndi.unittest.migrate.mintedIdSet(v1), ...
                ndi.unittest.migrate.mintedIdSet(mig)]);
            testCase.verifyNotEmpty(new, 'the pass minted no new id');
            testCase.verifyEqual(ndi.unittest.migrate.mintedIdSet(b), ids);
            testCase.verifyEqual(ndi.unittest.migrate.mintedIdSet(r), ids);
            stamps = ndi.unittest.migrate.mintedIdStamps(a);
            testCase.verifyEqual(ndi.unittest.migrate.mintedIdStamps(b), stamps, ...
                'two runs on the same input gave a minted document another timestamp');
            testCase.verifyEqual(ndi.unittest.migrate.mintedIdStamps(r), stamps, ...
                ['the reversed input gave a minted document another timestamp: ' ...
                 'a value was taken from the document read first']);
            strains = strainEntities(a);
            testCase.verifyNotEmpty(strains, 'the pass minted no strain entity');
            for k = 1:numel(strains)
                testCase.verifyEqual(char(char(ndi.v2.rootField(strains{k}, 'creation_timestamp', ''))), early, ...
                    sprintf(['strain entity %s: not the earliest datestamp of ' ...
                     'the Strain documents it was assembled from'], ...
                    char(ndi.document.idOf(strains{k}))));
            end
            % the species survivor: denominators, then the same kept set
            testCase.verifyEqual(repA.species_duplicate_groups, 2, ...
                'the fixture no longer has two duplicate species groups');
            keptIds = ndi.unittest.migrate.mintedIdSet(keptA);
            testCase.verifyEqual(ndi.unittest.migrate.mintedIdSet(keptB), keptIds);
            testCase.verifyEqual(ndi.unittest.migrate.mintedIdSet(keptR), keptIds, ...
                ['the reversed input kept another set of documents: the ' ...
                 'surviving species assertion was the one read first']);
            testCase.verifyTrue(anyId(keptA, 'rat1_species_extra'), ...
                'the earliest-stamped species assertion did not survive');
            testCase.verifyFalse(anyId(keptA, 'rat1_species'), ...
                'a later-stamped duplicate species assertion survived');
            testCase.verifyTrue(anyId(keptA, 'rat2_species'));
            % the openminds ids: the fixture still holds two lab-made ids on
            % one strain's members, and neither is written, in either order
            testCase.verifyEqual(repA.openminds_ids_not_kept, 2, ...
                'the fixture no longer gives one strain two lab-made openminds ids');
            creA = strainNamed(a, 'OTR-IRES-Cre');
            creR = strainNamed(r, 'OTR-IRES-Cre');
            testCase.verifyEqual(isfield(ndi.v2.blockStruct(creR, 'entity'), ndi.v2.fieldName('global_identifier')), ...
                isfield(ndi.v2.blockStruct(creA, 'entity'), ndi.v2.fieldName('global_identifier')));
            if isfield(ndi.v2.blockStruct(creA, 'entity'), ndi.v2.fieldName('global_identifier'))
                testCase.verifyEqual(ndi.v2.blockOf(creR, 'entity', 'global_identifier'), ...
                    ndi.v2.blockOf(creA, 'entity', 'global_identifier'), ...
                    ['the reversed input ordered the strain''s ' ...
                     'global_identifier differently']);
            end
            verifyNoOpenmindsIds(testCase, a);
            verifyNoOpenmindsIds(testCase, r);
            testCase.verifyEqual(did2.convert.mintId('-depth'), 0, ...
                'the pass left a mintId context open');
        end

        % ---------------- minting and dedup ----------------------------

        function testOneStrainEntityPerDistinctStrain(testCase)
            % Two rats, same genotype: dabrowska's getStrain built OTR-IRES-Cre
            % and its SD background TWICE, so four Strain documents describe
            % two strains.
            [v1, mig] = twoRatsSameGenotype();
            [~, minted, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);

            testCase.verifyTrue(report.changed);
            testCase.verifyEqual(report.strain_docs_seen, 4);
            testCase.verifyEqual(report.strains_candidate, 4);
            testCase.verifyEqual(report.distinct_strains, 2);
            testCase.verifyEqual(report.strains_minted, 2);
            testCase.verifyEqual(report.strain_docs_collapsed, 2);
            e = strainEntities(minted);
            testCase.verifyEqual(numel(e), 2);
            names = sort(cellfun(@(b) ndi.v2.blockOf(b, 'entity', 'name'), e, 'UniformOutput', false));
            testCase.verifyEqual(names, {'OTR-IRES-Cre', 'SD'});
        end

        function testMintedStrainIsAnEntityOfTypeStrain(testCase)
            [~, minted, ~] = runOn(@twoRatsSameGenotype);
            sd = strainNamed(minted, 'SD');
            testCase.verifyEqual(sd.document_class.class_name, 'entity');
            testCase.verifyEqual(sd.document_class.schema_version, 'did_v2');
            % the root as the schema names it: `base`, `document` after the flat
            % switch (ndi.v2.rootClassName; did-schema #414)
            testCase.verifyEqual({sd.document_class.superclasses.class_name}, {ndi.v2.rootClassName()});
            testCase.verifyTrue(ndi.v2.vocabIs('entity_type', ndi.v2.blockOf(sd, 'entity', 'type'), 'strain'));
            testCase.verifyEqual(ndi.v2.blockOf(sd, 'entity', 'name'), 'SD');
            testCase.verifyFalse(isfield(sd, 'strain'));
            testCase.verifyFalse((isfield(sd, 'base') && isfield(sd.base, 'name')), ...
                'V_eta documents never write base.name (#73 item 54)');
            if ~ndi.v2.sessionIsStated()
                testCase.verifyNotEmpty(sessionOf(sd));
            else
                testCase.verifyEmpty(sessionOf(sd), 'where membership is stated a v2 body stores no session');
            end
        end

        function testSpeciesAndGeneticStrainTypeAreAssertedOfTheStrain(testCase)
            [~, minted, report] = runOn(@twoRatsSameGenotype);
            sd = strainNamed(minted, 'SD');
            sp = assertionsAbout(minted, ndi.document.idOf(sd), 'Species');
            testCase.verifyNumElements(sp, 1);
            testCase.verifyEqual(ndi.v2.blockOf(sp{1}, 'statement', 'variable').node, 'NCIT:C45293');
            testCase.verifyEqual({sp{1}.document_class.superclasses.class_name}, ...
                {'statement', ndi.v2.rootClassName(), 'term', 'value', 'data'});
            testCase.verifyEqual(ndi.v2.valueCell(sp{1}, 'term').node, 'NCBITaxon:10116');
            testCase.verifyEqual(ndi.v2.valueCell(sp{1}, 'term').name, 'Rattus norvegicus');
            g = assertionsAbout(minted, ndi.document.idOf(sd), 'genetic strain type');
            testCase.verifyNumElements(g, 1);
            testCase.verifyEqual(ndi.v2.blockOf(g{1}, 'statement', 'variable').node, 'EMPTY:0000347');
            testCase.verifyEqual(ndi.v2.valueCell(g{1}, 'term').name, 'wildtype');
            % 2 strains x (species + genetic strain type)
            testCase.verifyEqual(report.strain_assertions_minted, 4);
        end

        function testIdIsNotPreservedOnTheStrainButKeptByTheRelation(testCase)
            [v1, mig] = twoRatsSameGenotype();
            [~, minted, ~] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            sourceIds = cellfun(@(b) ndi.document.idOf(b), v1, 'UniformOutput', false);
            e = strainEntities(minted);
            for k = 1:numel(e)
                testCase.verifyFalse(any(strcmp(sourceIds, ndi.document.idOf(e{k}))), ...
                    'a minted strain reused a source id that is still in use');
            end
            r = docWithId(minted, 'rat1_strain');
            testCase.verifyEqual(r.document_class.class_name, 'directed_relation');
        end

        function testTheSubjectIsAnInstanceOfItsStrain(testCase)
            % #88 sec. 5: the subject's own strain assertion becomes an
            % instance_of relation subject -> strain, and two rows share one
            % strain
            [kept, minted, report] = runOn(@twoRatsSameGenotype);
            testCase.verifyEqual(report.instance_of_minted, 2);
            r1 = relations(minted, 'rat1', 'instance_of');
            r2 = relations(minted, 'rat2', 'instance_of');
            testCase.verifyNumElements(r1, 1);
            testCase.verifyNumElements(r2, 1);
            cre = strainNamed(minted, 'OTR-IRES-Cre');
            testCase.verifyEqual(depValue(r1{1}, 'parent_id'), ndi.document.idOf(cre));
            testCase.verifyEqual(depValue(r2{1}, 'parent_id'), ndi.document.idOf(cre));
            testCase.verifyEqual(ndi.document.idOf(r1{1}), 'rat1_strain');
            testCase.verifyFalse(anyId(kept, 'rat1_strain'), ...
                'the replaced strain assertion must not survive beside its relation');
            testCase.verifyFalse(anyId(kept, 'rat2_strain'));
        end

        function testInstanceOfNamesADocumentThatExists(testCase)
            [~, minted, ~] = runOn(@twoRatsSameGenotype);
            mintedIds = cellfun(@(b) ndi.document.idOf(b), minted, 'UniformOutput', false);
            for k = 1:numel(minted)
                if ~strcmp(minted{k}.document_class.class_name, 'directed_relation')
                    continue;
                end
                testCase.verifyTrue(any(strcmp(mintedIds, depValue(minted{k}, 'parent_id'))));
            end
        end

        % ---------------- pedigree --------------------------------------

        function testPedigreeBecomesDerivedFromRelation(testCase)
            [~, minted, report] = runOn(@twoRatsSameGenotype);
            cre = strainNamed(minted, 'OTR-IRES-Cre');
            sd  = strainNamed(minted, 'SD');
            r = relations(minted, ndi.document.idOf(cre), 'derived_from');
            testCase.verifyNumElements(r, 1);
            testCase.verifyEqual(depValue(r{1}, 'parent_id'), ndi.document.idOf(sd));
            testCase.verifyEqual(ndi.v2.blockOf(r{1}, 'directed_relation', 'relation').node, ndi.v2.vocabTerm('relation', 'derived_from').node);   % [derived from general]
            testCase.verifyTrue(ndi.v2.vocabIs('relation', ndi.v2.blockOf(r{1}, 'directed_relation', 'relation'), 'derived_from'));
            testCase.verifyEmpty(relations(minted, ndi.document.idOf(sd), 'derived_from'));
            testCase.verifyEqual(report.background_edges, 1);
            testCase.verifyEqual(report.background_unresolved, 0);
            testCase.verifyEqual(report.background_refs_seen, 2);
        end

        function testTwoParentCrossKeepsTheWriterSOrder(testCase)
            [~, minted, ~] = runOn(@hunsbergerCross);
            cross = strainNamed(minted, 'ArcCreERT2 x eYFP');
            arc   = strainNamed(minted, 'ArcCreERT2');
            eyfp  = strainNamed(minted, 'eYFP');
            r = relations(minted, ndi.document.idOf(cross), 'derived_from');
            testCase.verifyNumElements(r, 2);
            testCase.verifyEqual(depValue(r{1}, 'parent_id'), ndi.document.idOf(arc));
            testCase.verifyEqual(depValue(r{2}, 'parent_id'), ndi.document.idOf(eyfp));
        end

        function testSharedBackgroundIsStoredOnceAsADag(testCase)
            [~, minted, report] = runOn(@hunsbergerCross);
            testCase.verifyEqual(report.distinct_strains, 4);
            svev = strainNamed(minted, '129S/SvEv');
            arc  = strainNamed(minted, 'ArcCreERT2');
            eyfp = strainNamed(minted, 'eYFP');
            ra = relations(minted, ndi.document.idOf(arc), 'derived_from');
            re = relations(minted, ndi.document.idOf(eyfp), 'derived_from');
            testCase.verifyEqual(depValue(ra{1}, 'parent_id'), ndi.document.idOf(svev));
            testCase.verifyEqual(depValue(re{1}, 'parent_id'), ndi.document.idOf(svev));
            testCase.verifyEqual(report.pedigree_cycles, 0);
        end

        function testUnresolvableParentProducesNoRelation(testCase)
            [v1, mig] = twoRatsSameGenotype();
            [v1, mig] = dropDocument(v1, mig, 'rat1_sd');
            [v1, mig] = dropDocument(v1, mig, 'rat2_sd');
            [~, minted, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            cre = strainNamed(minted, 'OTR-IRES-Cre');
            testCase.verifyEmpty(relations(minted, ndi.document.idOf(cre), 'derived_from'));
            testCase.verifyEqual(report.background_edges, 0);
            testCase.verifyEqual(report.background_unresolved, 2);
        end

        function testPedigreeCycleIsCountedNotRecursedForever(testCase)
            [v1, mig] = cyclicPedigree();
            [~, minted, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyGreaterThanOrEqual(report.pedigree_cycles, 1);
            testCase.verifyEqual(report.distinct_strains, 2);
            testCase.verifyEqual(numel(strainEntities(minted)), 2);
        end

        % ---------------- genetic strain type ----------------------------

        function testGeneticStrainTypeAssertionMovesOntoTheStrain(testCase)
            % each rat's OWN strain is OTR-IRES-Cre, so its `knockin` moves;
            % SD is an ancestor reachable through derived_from, so its
            % `wildtype` assertion leaves the rat too (Jess Haley, 2026-10-21)
            [kept, minted, report] = runOn(@twoRatsSameGenotype);
            testCase.verifyEqual(report.gst_fragments_seen, 4);
            testCase.verifyEqual(report.gst_assertions_removed, 4);
            testCase.verifyEqual(report.gst_kept_not_the_subjects_strain, 0);
            testCase.verifyFalse(anyId(kept, 'rat1_gst_cre'));
            testCase.verifyFalse(anyId(kept, 'rat1_gst_sd'));
            sd = strainNamed(minted, 'SD');
            gsd = assertionsAbout(minted, ndi.document.idOf(sd), 'genetic strain type');
            testCase.verifyEqual(ndi.v2.valueCell(gsd{1}, 'term').name, 'wildtype');
            cre = strainNamed(minted, 'OTR-IRES-Cre');
            g = assertionsAbout(minted, ndi.document.idOf(cre), 'genetic strain type');
            testCase.verifyEqual(ndi.v2.valueCell(g{1}, 'term').name, 'knockin');
        end

        function testTheSubjectCanStillReachTheGeneticStrainType(testCase)
            [~, minted, ~] = runOn(@twoRatsSameGenotype);
            r = relations(minted, 'rat1', 'instance_of');
            target = depValue(r{1}, 'parent_id');
            g = assertionsAbout(minted, target, 'genetic strain type');
            testCase.verifyNumElements(g, 1);
            testCase.verifyEqual(ndi.v2.valueCell(g{1}, 'term').name, 'knockin');
        end

        function testGeneticStrainTypeAssertionIsKeptWhenTheValueDisagrees(testCase)
            [v1, mig] = twoRatsSameGenotype();
            mig = retermAssertion(mig, 'rat1_gst_cre', '', 'something else');
            [kept, ~, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.gst_kept_value_not_on_strain, 1);
            testCase.verifyTrue(anyId(kept, 'rat1_gst_cre'));
        end

        function testGeneticStrainTypeAssertionIsKeptWhenPinned(testCase)
            [v1, mig] = twoRatsSameGenotype();
            mig{end+1} = relationDoc('rel_1', 'sess_A', 'rat1_gst_cre');
            [kept, ~, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.gst_kept_pinned, 1);
            testCase.verifyTrue(anyId(kept, 'rat1_gst_cre'));
        end

        function testGeneticStrainTypeSharedWithAnUnassembledStrainIsKept(testCase)
            [v1, mig] = twoRatsSameGenotype();
            [v1, mig] = addStrainSharingGst(v1, mig);
            [kept, ~, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.strains_incomplete, 1);
            testCase.verifyEqual(report.gst_kept_shared_with_unassembled, 1);
            testCase.verifyTrue(anyId(kept, 'rat1_gst_cre'));
        end

        function testInlineGeneticStrainTypeLeavesNothingToMove(testCase)
            [kept, minted, report] = runOn(@inlineGeneticStrainType);
            testCase.verifyEqual(report.gst_fragments_seen, 0);
            testCase.verifyEqual(report.gst_assertions_removed, 0);
            % the subject and its species stay; the strain assertion became
            % the instance_of relation
            testCase.verifyEqual(numel(kept), 2);
            n2 = strainNamed(minted, 'N2');
            g = assertionsAbout(minted, ndi.document.idOf(n2), 'genetic strain type');
            testCase.verifyEqual(ndi.v2.valueCell(g{1}, 'term').name, 'wildtype');
            testCase.verifyEqual(ndi.v2.valueCell(g{1}, 'term').node, '');
        end

        % ---------------- species -----------------------------------------

        function testDuplicateSpeciesAssertionIsDeduped(testCase)
            [kept, ~, report] = runOn(@twoRatsSameGenotype);
            testCase.verifyEqual(report.species_fragments_seen, 2);
            testCase.verifyEqual(report.species_duplicate_groups, 2);
            testCase.verifyEqual(report.species_assertions_removed, 2);
            testCase.verifyTrue(anyId(kept, 'rat1_species'));
            testCase.verifyFalse(anyId(kept, 'rat1_species_child'));
        end

        function testNonDuplicateSpeciesAssertionIsNeverTouched(testCase)
            [v1, mig] = twoRatsSameGenotype();
            mig = retermAssertion(mig, 'rat1_species_child', ...
                'NCBITaxon:10090', 'Mus musculus');
            [kept, ~, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.species_assertions_removed, 1);
            testCase.verifyTrue(anyId(kept, 'rat1_species'));
            testCase.verifyTrue(anyId(kept, 'rat1_species_child'));
        end

        function testDuplicateSpeciesWithNoStrainFragmentIsOnlyCounted(testCase)
            [v1, mig] = twoRatsSameGenotype();
            mig{end+1} = assertionDoc('rat1_species_extra', 'sess_A', 'rat1', ...
                'species', 'NCBITaxon:10116', 'Rattus norvegicus');
            [kept, ~, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.duplicate_species_groups_out_of_scope, 0);
            testCase.verifyFalse(anyId(kept, 'rat1_species_extra'));

            [v1b, migb] = duplicateSpeciesWithNoStrainFragment();
            [keptb, ~, reportb] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1b, migb);
            testCase.verifyEqual(reportb.duplicate_species_groups_out_of_scope, 1);
            testCase.verifyEqual(reportb.species_assertions_removed, 0);
            testCase.verifyTrue(anyId(keptb, 'other_species_a'));
            testCase.verifyTrue(anyId(keptb, 'other_species_b'));
        end

        function testSubjectlessSpeciesAssertionsAreNeverGrouped(testCase)
            [v1, mig] = twoRatsSameGenotype();
            mig = resubject(mig, 'rat1_species', '');
            mig = resubject(mig, 'rat1_species_child', '');
            [kept, ~, ~] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyTrue(anyId(kept, 'rat1_species'));
            testCase.verifyTrue(anyId(kept, 'rat1_species_child'));
        end

        % ---------------- what is left alone -------------------------------

        function testNamelessStrainIsLeftExactlyAsPassOneEmittedIt(testCase)
            % a strain entity requires `name` (entity_type_bindings)
            [v1, mig] = strainWithNoName();
            [kept, minted, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyFalse(report.changed);
            testCase.verifyEmpty(minted);
            testCase.verifyEqual(report.strains_incomplete, 1);
            testCase.verifyEqual(numel(report.incomplete_reasons), 1);
            testCase.verifyEqual(report.instance_of_minted, 0);
            testCase.verifyTrue(anyId(kept, 'lone_strain'));
        end

        function testStrainWithNoSpeciesStillAssembles(testCase)
            % species was a required FIELD of the pre-#88 `strain` class; on
            % #88 it is an assertion, so its absence leaves no species
            % assertion rather than refusing the strain
            [v1, mig] = strainWithNoSpecies();
            [~, minted, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.strains_minted, 1);
            x = strainNamed(minted, 'X');
            testCase.verifyEmpty(assertionsAbout(minted, ndi.document.idOf(x), 'Species'));
            testCase.verifyNumElements( ...
                assertionsAbout(minted, ndi.document.idOf(x), 'genetic strain type'), 1);
            testCase.verifyEqual(report.instance_of_minted, 1);
        end

        function testStrainAlreadyTurnedIntoAnEntityIsSkipped(testCase)
            [v1, mig] = twoRatsSameGenotype();
            mig = reclass(mig, 'rat1_strain', 'entity');
            [~, ~, report] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.strain_docs_not_a_term_assertion, 1);
            testCase.verifyEqual(report.strains_candidate, 3);
        end

        function testStrainAbsentFromTheMigratedSetIsCounted(testCase)
            [v1, mig] = twoRatsSameGenotype();
            mig = dropMigrated(mig, 'rat2_strain');
            [~, ~, report] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.strain_docs_not_in_migrated_set, 1);
            testCase.verifyEqual(report.strains_candidate, 3);
        end

        function testBareOpenmindsStrainBelongsToTheOtherPass(testCase)
            [v1, mig] = bareOpenmindsStrain();
            [kept, minted, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.strain_under_other_openminds_class, 1);
            testCase.verifyEqual(report.strain_docs_seen, 0);
            testCase.verifyFalse(report.changed);
            testCase.verifyEmpty(minted);
            testCase.verifyEqual(numel(kept), numel(mig));
        end

        % ---------------- ancestor strain assertions -----------------------
        % Decided by Jess Haley, 2026-10-21: "A subject keeps only its
        % `instance_of` link to its own strain; the ancestor-strain assertions
        % on the subject are dropped wherever the pedigree resolved into
        % `derived_from` links between strains (an unresolved parent's
        % assertion stays)."

        function testAncestorAssertionsAreDroppedWhereThePedigreeResolved(testCase)
            % the mouse is an instance of the CROSS only; its three ancestors
            % are reached cross -> arc/eyfp -> svev, so their assertions go
            [kept, minted, report] = runOn(@hunsbergerCross);
            testCase.verifyEqual(report.background_strain_assertions_on_subject, 3);
            testCase.verifyEqual(report.background_strain_assertions_removed, 3);
            testCase.verifyEqual(report.background_kept_unreachable, 0);
            testCase.verifyEqual(report.background_kept_pinned, 0);
            testCase.verifyFalse(anyId(kept, 'm1_svev'));
            testCase.verifyFalse(anyId(kept, 'm1_arc'));
            testCase.verifyFalse(anyId(kept, 'm1_eyfp'));
            testCase.verifyFalse(anyId(kept, 'm1_cross'));
            r = relations(minted, 'm1', 'instance_of');
            testCase.verifyNumElements(r, 1);
            cross = strainNamed(minted, 'ArcCreERT2 x eYFP');
            testCase.verifyEqual(depValue(r{1}, 'parent_id'), ndi.document.idOf(cross));
            testCase.verifyEqual(report.instance_of_minted, 1);
            % no `strain` assertion about the mouse is left at all
            testCase.verifyEmpty(assertionsAbout(kept, 'm1', 'strain'));
            % and both genetic strain types left the mouse with them
            testCase.verifyFalse(anyId(kept, 'm1_gst'));
            testCase.verifyFalse(anyId(kept, 'm1_gst_wt'));
        end

        function testTheDroppedAncestorIsStillReachableFromTheSubject(testCase)
            [~, minted, ~] = runOn(@hunsbergerCross);
            r = relations(minted, 'm1', 'instance_of');
            here = {depValue(r{1}, 'parent_id')};
            reached = here;
            while ~isempty(here)
                nxt = {};
                for k = 1:numel(here)
                    rr = relations(minted, here{k}, 'derived_from');
                    for q = 1:numel(rr)
                        nxt{end+1} = depValue(rr{q}, 'parent_id'); %#ok<AGROW>
                    end
                end
                here = setdiff(unique(nxt), reached);
                reached = [reached, here]; %#ok<AGROW>
            end
            svev = strainNamed(minted, '129S/SvEv');
            testCase.verifyTrue(any(strcmp(reached, ndi.document.idOf(svev))));
        end

        function testAnUnresolvedParentKeepsItsAncestorsAssertion(testCase)
            % eYFP cannot be assembled (no name), so cross -> eYFP is not a
            % derived_from link; 129S/SvEv is still reached through ArcCreERT2,
            % so only eYFP's own assertion stays -- and it is not a candidate
            % at all, so it is left by construction.
            [v1, mig] = hunsbergerCross();
            v1 = renameStrain(v1, 'm1_eyfp', '');
            [kept, ~, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.background_unresolved, 1);
            testCase.verifyTrue(anyId(kept, 'm1_eyfp'));
            testCase.verifyFalse(anyId(kept, 'm1_arc'));
            testCase.verifyFalse(anyId(kept, 'm1_svev'));
            testCase.verifyEqual(report.background_strain_assertions_removed, 2);
        end

        function testAnAncestorBehindAnUnresolvedLinkStays(testCase)
            % Arc and eYFP both unassembled: svev is still an ancestor
            % candidate, but no derived_from chain reaches it from the cross
            [v1, mig] = hunsbergerCross();
            v1 = renameStrain(v1, 'm1_arc', '');
            v1 = renameStrain(v1, 'm1_eyfp', '');
            [kept, ~, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyTrue(anyId(kept, 'm1_arc'));
            testCase.verifyTrue(anyId(kept, 'm1_eyfp'));
            testCase.verifyTrue(anyId(kept, 'm1_svev'));
            testCase.verifyEqual(report.background_strain_assertions_removed, 0);
        end

        function testAPinnedAncestorAssertionStays(testCase)
            [v1, mig] = hunsbergerCross();
            mig{end+1} = relationDoc('rel_1', 'sess_H', 'm1_arc');
            [kept, ~, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.background_kept_pinned, 1);
            testCase.verifyTrue(anyId(kept, 'm1_arc'));
            testCase.verifyFalse(anyId(kept, 'm1_svev'));
        end

        function testACyclicPedigreeLosesNoStrainAssertion(testCase)
            % both strains are each other's ancestor, so the subject has no
            % own strain and nothing is reachable from one: both stay
            [v1, mig] = cyclicPedigree();
            [kept, ~, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.instance_of_minted, 0);
            testCase.verifyEqual(report.background_kept_unreachable, 2);
            testCase.verifyTrue(anyId(kept, 'c_a'));
            testCase.verifyTrue(anyId(kept, 'c_b'));
        end

        function testEveryAncestorAssertionIsAccountedFor(testCase)
            [v1, mig] = hunsbergerCross();
            mig{end+1} = relationDoc('rel_1', 'sess_H', 'm1_arc');
            [~, ~, report] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.background_strain_assertions_on_subject, ...
                report.background_strain_assertions_removed ...
                + report.background_kept_unreachable ...
                + report.background_kept_pinned);
        end

        % ---------------- measured, not acted on ---------------------------

        function testCrossSessionMergeIsMeasuredAndNotPerformed(testCase)
            [~, minted, report] = runOn(@sameStrainTwoSessions);
            testCase.verifyEqual(report.distinct_strains, 2);
            e = strainEntities(minted);
            testCase.verifyEqual(numel(e), 2);
            testCase.verifyEqual(report.cross_session_groups, 1);
            testCase.verifyEqual(report.cross_session_collapsible, 1);
            sessions = sort(cellfun(@(b) sessionOf(b), e, 'UniformOutput', false));
            verifyStoredSession(testCase, sessions, {'sess_A', 'sess_B'});
        end

        function testInADatasetOneStrainIsOneEntityAtTheDatasetLevel(testCase)
            % Decided by Jess Haley, 2026-10-21: shared entities move to the
            % dataset level when a dataset is migrated; one entity per
            % distinct thing; session documents point at it.
            [v1, mig] = sameStrainTwoSessions();
            mig{end+1} = datasetEntity('ds_1');
            [~, minted, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.scope, 'dataset');
            testCase.verifyEqual(report.dataset_id, 'ds_1');
            testCase.verifyEqual(report.distinct_strains, 1);
            testCase.verifyEqual(report.cross_session_collapsible, 1);
            testCase.verifyEqual(report.cross_session_merged, 1);
            e = strainEntities(minted);
            testCase.verifyEqual(numel(e), 1);
            verifyStoredSession(testCase, sessionOf(e{1}), 'ds_1');
            % its assertions live with it
            g = assertionsAbout(minted, ndi.document.idOf(e{1}), 'species');
            verifyStoredSession(testCase, sessionOf(g{1}), 'ds_1');
            % each worm, in its own session, is an instance_of the one strain
            for w = {'worm_sess_A', 'worm_sess_B'}
                r = relations(minted, w{1}, 'instance_of');
                testCase.verifyNumElements(r, 1);
                testCase.verifyEqual(depValue(r{1}, 'parent_id'), ndi.document.idOf(e{1}));
                verifyStoredSession(testCase, sessionOf(r{1}), strrep(w{1}, 'worm_', ''));
            end
        end

        function testWithTwoDatasetEntitiesTheScopeStaysTheSession(testCase)
            [v1, mig] = sameStrainTwoSessions();
            mig{end+1} = datasetEntity('ds_1');
            mig{end+1} = datasetEntity('ds_2');
            [~, ~, report] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.scope, 'session');
            testCase.verifyEqual(report.distinct_strains, 2);
            testCase.verifyEqual(report.cross_session_merged, 0);
        end

        % ---------------- identifiers --------------------------------------

        function testGlobalIdentifierIsACurie(testCase)
            [~, minted, ~] = runOn(@twoRatsSameGenotype);
            sd = strainNamed(minted, 'SD');
            testCase.verifyEqual(ndi.v2.blockOf(sd, 'entity', 'global_identifier'), {'RRID:RGD_70508'});
            [~, minted2, ~] = runOn(@inlineGeneticStrainType);
            n2 = strainNamed(minted2, 'N2');
            testCase.verifyEqual(ndi.v2.blockOf(n2, 'entity', 'global_identifier'), {'WormBase:WBStrain00000001'});
        end

        function testStrainLeftoversArePlacedOnTheStrain(testCase)
            % Decided by Jess Haley, 2026-10-27 [openMINDS strain leftovers]
            % and 2026-10-30 [openMINDS strain leftovers settled] (did-schema
            % V_eta_go_forward_class_audit.md, G49): a digitalIdentifier
            % document's identifier joins global_identifier (the reference
            % itself is never written as an identifier); a CGC stock number
            % is a Catalog Number text assertion; an inline 'inbred'
            % breedingType is NCIT:C28422; lookupLabel is not stored.
            [~, minted, report] = runOn(@strainWithLeftovers);
            n2 = strainNamed(minted, 'N2');
            testCase.verifyEqual(ndi.v2.blockOf(n2, 'entity', 'global_identifier'), ...
                {'WormBase:WBStrain00000001', 'RRID:WB-STRAIN:WBStrain00000001'});
            c = assertionsAbout(minted, ndi.document.idOf(n2), 'Catalog Number');
            testCase.verifyNumElements(c, 1);
            testCase.verifyEqual(ndi.v2.blockOf(c{1}, 'statement', 'variable').node, 'NCIT:C99286');
            testCase.verifyEqual(ndi.v2.valueCell(c{1}, 'text').text, 'N2');
            b = assertionsAbout(minted, ndi.document.idOf(n2), 'breeding');
            testCase.verifyNumElements(b, 1);
            testCase.verifyEqual(ndi.v2.blockOf(b{1}, 'statement', 'variable').node, 'NCIT:C42877');
            testCase.verifyEqual(ndi.v2.valueCell(b{1}, 'term').node, 'NCIT:C28422');
            testCase.verifyEqual(report.leftover_fields_unplaced, 0);
        end

        function testAnUnresolvedLeftoverIsCounted(testCase)
            % this pass carries nothing for an unread field (it never did);
            % a leftover it cannot place is counted with its reason
            [v1, mig] = strainWithLeftovers();
            v1 = v1(~cellfun(@(b) strcmp(ndi.document.idOf(b), 'w1_rrid'), v1));
            [~, minted, report] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            n2 = strainNamed(minted, 'N2');
            testCase.verifyEqual(ndi.v2.blockOf(n2, 'entity', 'global_identifier'), {'WormBase:WBStrain00000001'});
            testCase.verifyEqual(report.leftover_fields_unplaced, 1);
            testCase.verifySubstring(report.leftover_unplaced_reasons{1}, 'digitalIdentifier');
        end

        function testIdentifierlessStrainStillAssembles(testCase)
            % no ontology id and no openminds_id: nothing to write
            [v1, mig] = twoRatsSameGenotype();
            v1 = clearOpenmindsIds(v1);
            [~, minted, report] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            cre = strainNamed(minted, 'OTR-IRES-Cre');
            testCase.verifyFalse(isfield(ndi.v2.blockStruct(cre, 'entity'), ndi.v2.fieldName('global_identifier')));
            testCase.verifyEqual(report.openminds_ids_not_kept, 0);
        end

        function testLabMadeStrainIdIsAnAcceptedLoss(testCase)
            % [lab-made strain ids are an accepted loss too] (Jess Haley,
            % 2026-11-19, did-schema did_v2_go_forward_class_audit.md,
            % replacing the last clause of [openMINDS subject leftovers]): no
            % `openminds:<id>` is written on any strain entity's
            % `global_identifier`. OTR-IRES-Cre has no ontology node and the
            % writer gave each row's Strain its own id: both are read and
            % counted as not kept, and the entity has no identifier at all.
            [~, minted, report] = runOn(@twoRatsSameGenotype);
            cre = strainNamed(minted, 'OTR-IRES-Cre');
            testCase.verifyFalse(isfield(ndi.v2.blockStruct(cre, 'entity'), ndi.v2.fieldName('global_identifier')), ...
                'a lab-made strain entity was given a global_identifier');
            testCase.verifyEqual(report.openminds_ids_not_kept, 2, ...
                'the two lab-made openminds ids were not counted as the loss');
            verifyNoOpenmindsIds(testCase, minted);
        end

        function testOpenmindsIdDoesNotSplitTheDedup(testCase)
            % the per-row ids differ, the strain is the same: still 2 entities
            [~, minted, report] = runOn(@twoRatsSameGenotype);
            testCase.verifyEqual(report.distinct_strains, 2);
            testCase.verifyNumElements(strainEntities(minted), 2);
        end

        function testControlledStrainDoesNotCarryItsOpenmindsId(testCase)
            % SD has an ontology node (RRID:RGD_70508): its id is rebuilt from
            % the term, not written ([openMINDS subject leftovers])
            [~, minted, ~] = runOn(@twoRatsSameGenotype);
            sd = strainNamed(minted, 'SD');
            testCase.verifyEqual(ndi.v2.blockOf(sd, 'entity', 'global_identifier'), {'RRID:RGD_70508'});
        end

        function testAnAlternateIdentifierMakesAStrainNotLabMade(testCase)
            % the same lab-made predicate as DID-matlab's
            % (migrators_j.openminds_subject): any of preferredOntologyIdentifier,
            % ontologyIdentifier, interlexIdentifier, alternateIdentifier
            [v1, mig] = twoRatsSameGenotype();
            for k = 1:numel(v1)
                if endsWith(ndi.document.idOf(v1{k}), '_strain')
                    v1{k}.openminds.fields.interlexIdentifier = 'ILX:0000001';
                end
            end
            [~, minted, report] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            cre = strainNamed(minted, 'OTR-IRES-Cre');
            if isfield(ndi.v2.blockStruct(cre, 'entity'), ndi.v2.fieldName('global_identifier'))
                testCase.verifyFalse(any(startsWith(ndi.v2.blockOf(cre, 'entity', 'global_identifier'), 'openminds:')));
            end
            testCase.verifyEqual(report.openminds_ids_not_kept, 0);
        end

        % ------- [strain fields checked after the second pass] -----------
        % Decided by Jess Haley, 2026-11-19 (did-schema
        % did_v2_go_forward_class_audit.md): DID defers a Strain's
        % openminds_<n> child edges, geneticStrainType, species,
        % backgroundStrain and description to the second pass, and NDI
        % checks them after it (ndi.migrate.internal.strainFieldsAfterSecondPass).

        function testStrainFieldsAfterTheSecondPassMatchV1(testCase)
            inMigrationRun(testCase);
            [v1, mig] = twoRatsSameGenotype();
            v1 = describeStrain(v1, 'rat1_strain', 'a Cre line');
            v1 = describeStrain(v1, 'rat2_strain', 'a Cre line');
            [kept, minted] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            R = ndi.migrate.internal.strainFieldsAfterSecondPass([kept, minted], v1);
            % denominators: 4 Strains (2 rows x OTR-IRES-Cre + SD)
            testCase.verifyEqual(R.v1_strains_inspected, 4);
            testCase.verifyEqual(R.mapped_by_instance_of, 2, ...
                'the subjects'' own strains are not found through their instance_of');
            testCase.verifyEqual(R.mapped_by_name, 2, ...
                'the ancestor SD strains are not found by name in their session');
            testCase.verifyEqual(R.not_mapped_no_entity + R.not_mapped_ambiguous, 0);
            testCase.verifyEqual(R.state, 'measured');
            testCase.verifyEqual(R.name.compared, 4);
            testCase.verifyEqual(R.description.compared, 2);
            testCase.verifyEqual(R.description.v1_absent, 2);
            testCase.verifyEqual(R.species.compared, 4);
            testCase.verifyEqual(R.genetic_strain_type.compared, 4);
            testCase.verifyEqual(R.background_strain.compared, 2);
            testCase.verifyEqual(R.background_strain.v1_absent, 2);
            % child edges: SD has 2 (species, gst), OTR-IRES-Cre 3 (+ SD)
            testCase.verifyEqual(R.child_edges.total, 10);
            testCase.verifyEqual(R.child_edges.to_compared_field, 10);
            for f = {'name', 'description', 'species', 'genetic_strain_type', 'background_strain'}
                testCase.verifyEqual(R.(f{1}).differ, 0, f{1});
                testCase.verifyEqual(R.(f{1}).v2_only, 0, f{1});
            end
            testCase.verifyEmpty(R.differences);
        end

        function testStrainFieldCheckFindsALostDescription(testCase)
            [v1, mig] = twoRatsSameGenotype();
            v1 = describeStrain(v1, 'rat1_strain', 'a Cre line');
            v1 = describeStrain(v1, 'rat2_strain', 'a Cre line');
            [kept, minted] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            for k = 1:numel(minted)
                if ndi.v2.isFlatDocument(minted{k})   % the entity's notes, in either layout
                    if strcmp(minted{k}.document_class.class_name, 'entity') && isfield(minted{k}, 'notes')
                        minted{k} = rmfield(minted{k}, 'notes');
                    end
                elseif isfield(minted{k}, 'entity') && isfield(minted{k}.entity, 'notes')
                    minted{k}.entity = rmfield(minted{k}.entity, 'notes');
                end
            end
            R = ndi.migrate.internal.strainFieldsAfterSecondPass([kept, minted], v1);
            testCase.verifyEqual(R.description.compared, 2);
            testCase.verifyEqual(R.description.differ, 2, ...
                'a description the strain entity lost was not found');
            testCase.verifyTrue(any(strcmp({R.differences.field}, 'description')));
        end

        function testStrainFieldCheckFindsAWrongSpecies(testCase)
            inMigrationRun(testCase);
            [v1, mig] = twoRatsSameGenotype();
            [kept, minted] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            cre = strainNamed(minted, 'OTR-IRES-Cre');
            S = ndi.migrate.internal.etaShape;
            n = 0;
            for k = 1:numel(minted)
                m = minted{k};
                if ~S.isStatement(m, 'assertion', 'term'); continue; end
                v = S.variable(m);
                if strcmp(S.aboutId(m), ndi.document.idOf(cre)) && strcmpi(v.node, 'NCIT:C45293')
                    t = ndi.v2.valueCell(minted{k}, 'term');   % either layout
                    t(1).node = 'NCBITaxon:10090';
                    minted{k} = ndi.v2.setBlockField(minted{k}, 'term', 'value', t);
                    n = n + 1;
                end
            end
            testCase.assertEqual(n, 1, 'the fixture''s strain has no single species assertion');
            R = ndi.migrate.internal.strainFieldsAfterSecondPass([kept, minted], v1);
            testCase.verifyEqual(R.species.compared, 4);
            testCase.verifyEqual(R.species.differ, 2, ...
                'a species the strain entity does not carry was not found');
        end

        function testStrainFieldCheckFindsALostBackground(testCase)
            inMigrationRun(testCase);
            [v1, mig] = twoRatsSameGenotype();
            [kept, minted] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            S = ndi.migrate.internal.etaShape;
            keep = ~cellfun(@(m) strcmp(S.relationName(m), 'derived_from'), minted);
            testCase.assertLessThan(nnz(keep), numel(minted), 'the fixture has no derived_from');
            R = ndi.migrate.internal.strainFieldsAfterSecondPass([kept, minted(keep)], v1);
            testCase.verifyEqual(R.background_strain.compared, 2);
            testCase.verifyEqual(R.background_strain.differ, 2);
        end

        function testStrainFieldCheckCountsAStrainWithNoEntity(testCase)
            % a Strain with no name is not assembled ([strainWithNoName]):
            % nothing carries its deferred fields, and the check says so
            [v1, mig] = strainWithNoName();
            [kept, minted] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            R = ndi.migrate.internal.strainFieldsAfterSecondPass([kept, minted], v1);
            testCase.verifyEqual(R.v1_strains_inspected, 1);
            testCase.verifyEqual(R.not_mapped_no_entity, 1);
            testCase.verifyEqual(R.state, 'not measured');
            testCase.verifyNumElements(R.differences, 1);
        end

        function testStrainFieldCheckCountsAStrainCarriedAsV1(testCase)
            % [Dab Cre subjects carried until the import] (Decided by Jess
            % Haley, 2026-12-01; carry-182, VH-Lab/DID-matlab#568): a Strain
            % whose own document the migration carried whole as v1 (stamped
            % 'did_v1') is carried, in the partition, not "no entity"
            sess = 'sess_A';
            cre = omDoc('cre_strain', sess, '', 'Strain', ...
                struct('name', 'CRF-Cre', 'geneticStrainType', 'transgenic'), {});
            carried = cre;
            carried.document_class.schema_version = 'did_v1';
            R = ndi.migrate.internal.strainFieldsAfterSecondPass({carried}, {cre});
            testCase.verifyEqual(R.v1_strains_inspected, 1);
            testCase.verifyEqual(R.carried_documents_seen, 1);
            testCase.verifyEqual(R.carried_as_v1, 1);
            testCase.verifyEqual(R.not_mapped_no_entity, 0);
            testCase.verifyEmpty(R.differences);
            % the same Strain NOT carried (absent from the destination) is
            % still lost: carried is read from the stamp, not from its name
            R = ndi.migrate.internal.strainFieldsAfterSecondPass({}, {cre});
            testCase.verifyEqual(R.carried_as_v1, 0);
            testCase.verifyEqual(R.not_mapped_no_entity, 1);
            % a document with the Strain's name but another id does not count
            other = carried;
            other.base.id = 'someone_else';
            R = ndi.migrate.internal.strainFieldsAfterSecondPass({other}, {cre});
            testCase.verifyEqual(R.carried_as_v1, 0);
            testCase.verifyEqual(R.not_mapped_no_entity, 1);
        end

        % ---------------- denominators ------------------------------------

        function testReportStatesItsDenominatorsFirst(testCase)
            [v1, mig] = twoRatsSameGenotype();
            [~, ~, report] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            fn = fieldnames(report);
            testCase.verifyEqual(fn{1}, 'v1_bodies_inspected');
            testCase.verifyEqual(fn{2}, 'documents_inspected');
            testCase.verifyEqual(report.v1_bodies_inspected, numel(v1));
            testCase.verifyEqual(report.documents_inspected, numel(mig));
            testCase.verifyEqual(report.strain_docs_seen, ...
                report.strains_candidate + report.strains_incomplete ...
                + report.strain_docs_not_in_migrated_set ...
                + report.strain_docs_not_a_term_assertion);
            testCase.verifyEqual(report.strains_candidate, ...
                report.instance_of_minted ...
                + report.background_strain_assertions_on_subject ...
                + report.strain_assertions_without_subject);
        end

        function testEveryGeneticStrainTypeFragmentIsAccountedFor(testCase)
            [v1, mig] = twoRatsSameGenotype();
            mig{end+1} = relationDoc('rel_1', 'sess_A', 'rat1_gst_cre');
            mig = retermAssertion(mig, 'rat2_gst_cre', '', 'disagrees');
            [~, ~, report] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.gst_fragments_seen, ...
                report.gst_assertions_removed ...
                + report.gst_kept_value_not_on_strain ...
                + report.gst_kept_shared_with_unassembled ...
                + report.gst_kept_wrong_subject ...
                + report.gst_kept_not_the_subjects_strain ...
                + report.gst_kept_pinned ...
                + report.gst_kept_not_a_term_assertion);
            testCase.verifyEqual(report.gst_kept_pinned, 1);
            testCase.verifyEqual(report.gst_kept_value_not_on_strain, 1);
            % the two SD fragments leave with the SD assertions they belong to
            testCase.verifyEqual(report.gst_kept_not_the_subjects_strain, 0);
            testCase.verifyEqual(report.gst_assertions_removed, 2);
        end

        function testEmptyInputIsInertAndStillReports(testCase)
            [kept, minted, report] = ...
                ndi.migrate.internal.subjectStrainAssembly({}, {});
            testCase.verifyEmpty(kept);
            testCase.verifyEmpty(minted);
            testCase.verifyFalse(report.changed);
            testCase.verifyEqual(report.v1_bodies_inspected, 0);
            testCase.verifyEqual(report.documents_inspected, 0);
            testCase.verifyEqual(report.strain_docs_seen, 0);
        end

        function testNoOpenmindsBodyIsNotTheSameZeroAsNoStrain(testCase)
            [~, mig] = twoRatsSameGenotype();
            [~, ~, report] = ...
                ndi.migrate.internal.subjectStrainAssembly({subjectDoc('rat1')}, mig);
            testCase.verifyEqual(report.v1_openminds_bodies, 0);
            testCase.verifyEqual(report.strain_docs_seen, 0);

            [v1b, migb] = speciesOnlySubject();
            [~, ~, r2] = ndi.migrate.internal.subjectStrainAssembly(v1b, migb);
            testCase.verifyEqual(r2.v1_openminds_subject_bodies, 1);
            testCase.verifyEqual(r2.strain_docs_seen, 0);
        end

        function testSnakeCaseFieldKeysAlsoResolve(testCase)
            [v1, mig] = twoRatsSameGenotype();
            for k = 1:numel(v1)
                v1{k} = snakeifyFields(v1{k});
            end
            [~, minted, report] = ...
                ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.strains_minted, 2);
            cre = strainNamed(minted, 'OTR-IRES-Cre');
            sd  = strainNamed(minted, 'SD');
            r = relations(minted, ndi.document.idOf(cre), 'derived_from');
            testCase.verifyEqual(depValue(r{1}, 'parent_id'), ndi.document.idOf(sd));
        end

        function testEbrainsAndOmiTypeIrisBothMatch(testCase)
            [v1, mig] = twoRatsSameGenotype();
            for k = 1:numel(v1)
                v1{k}.openminds.openminds_type = strrep( ...
                    v1{k}.openminds.openminds_type, ...
                    'openminds.om-i.org/types', 'openminds.ebrains.eu/core');
                v1{k}.openminds.matlab_type = '';
            end
            [~, ~, report] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.strain_docs_seen, 4);
            testCase.verifyEqual(report.strains_minted, 2);
        end

        function testPreEightyEightAssertionsAreStillRead(testCase)
            % pass-1 output from a pre-#88 DID-matlab: term_assertion,
            % subject_id, subject_statement. Read the same way; written #88.
            % The fixture's #88 assertions are flat; the pre-#88 body is
            % nested (base, subject_statement and term blocks), so it is
            % built here from each one's fields.
            [v1, mig] = twoRatsSameGenotype();
            for k = 1:numel(mig)
                if strcmp(mig{k}.document_class.class_name, 'assertion')
                    a = mig{k};
                    pre = struct();
                    pre.document_class = a.document_class;
                    pre.document_class.class_name = 'term_assertion';
                    pre.document_class.superclasses = struct( ...
                        'class_name', 'subject_assertion', 'class_version', '1.0.0');
                    pre.depends_on = dep('subject_id', depValue(a, 'entity_id'));
                    pre.base = struct('id', a.id, 'session_id', sessionOf(a), ...
                        'creation_timestamp', a.(stampName(a)));
                    pre.subject_statement = struct('variable', a.variable);
                    pre.term = struct('value', a.(ndi.v2.valueCellName('term')));
                    mig{k} = pre;
                end
            end
            [~, minted, report] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
            testCase.verifyEqual(report.strains_minted, 2);
            testCase.verifyEqual(report.instance_of_minted, 2);
            testCase.verifyEqual(report.species_assertions_removed, 2);
            r = relations(minted, 'rat1', 'instance_of');
            testCase.verifyNumElements(r, 1);
        end

    end
end


function [kept, minted, report] = runOn(fixtureFcn)
%RUNON Run the pass over a fixture. Takes a FUNCTION HANDLE, not the fixture's
%   output: `runOn(fixture())` would pass only the first of the two returns,
%   silently handing the pass an empty migrated set.
[v1, mig] = fixtureFcn();
[kept, minted, report] = ndi.migrate.internal.subjectStrainAssembly(v1, mig);
end

function [v1, mig] = twoRatsSameGenotype()
% dabrowska, two OTR-IRES-Cre rats in one session. getStrain
% (SubjectInformationCreator.m:160-186) constructs st_sd and st_trans INSIDE
% the method, so each row mints its own documents:
%   st_trans 'OTR-IRES-Cre', geneticStrainType "knockin", backgroundStrain st_sd
%   st_sd    'SD', ontologyIdentifier "RRID:RGD_70508", geneticStrainType "wildtype"
% subjectMaker.m:265-274 writes the species in a SEPARATE call, so the species
% object appears twice per subject under two ids.
v1 = {};
mig = {};
for r = 1:2
    p   = sprintf('rat%d', r);
    sub = p;
    sess = 'sess_A';

    % --- did_v1 -------------------------------------------------------
    v1{end+1} = omDoc([p '_species'], sess, sub, 'Species', ...
        struct('name', 'Rattus norvegicus', ...
               'preferredOntologyIdentifier', 'NCBITaxon:10116'), {});
    v1{end+1} = omDoc([p '_species_child'], sess, sub, 'Species', ...
        struct('name', 'Rattus norvegicus', ...
               'preferredOntologyIdentifier', 'NCBITaxon:10116'), {});
    v1{end+1} = omDoc([p '_gst_cre'], sess, sub, 'GeneticStrainType', ...
        struct('name', 'knockin'), {});
    v1{end+1} = omDoc([p '_gst_sd'], sess, sub, 'GeneticStrainType', ...
        struct('name', 'wildtype'), {});
    v1{end+1} = omDoc([p '_sd'], sess, sub, 'Strain', ...
        struct('name', 'SD', ...
               'species', {{['ndi://' p '_species_child']}}, ...
               'geneticStrainType', {{['ndi://' p '_gst_sd']}}, ...
               'ontologyIdentifier', 'RRID:RGD_70508'), ...
        {[p '_species_child'], [p '_gst_sd']});
    v1{end+1} = omDoc([p '_strain'], sess, sub, 'Strain', ...
        struct('name', 'OTR-IRES-Cre', ...
               'species', {{['ndi://' p '_species_child']}}, ...
               'geneticStrainType', {{['ndi://' p '_gst_cre']}}, ...
               'backgroundStrain', {{['ndi://' p '_sd']}}), ...
        {[p '_species_child'], [p '_gst_cre'], [p '_sd']});

    % --- what pass 1 made of them -------------------------------------
    mig{end+1} = subjectDoc(sub);
    mig{end+1} = assertionDoc([p '_species'], sess, sub, 'species', ...
        'NCBITaxon:10116', 'Rattus norvegicus');
    mig{end+1} = assertionDoc([p '_species_child'], sess, sub, 'species', ...
        'NCBITaxon:10116', 'Rattus norvegicus');
    mig{end+1} = assertionDoc([p '_gst_cre'], sess, sub, ...
        'genetic strain type', '', 'knockin');
    mig{end+1} = assertionDoc([p '_gst_sd'], sess, sub, ...
        'genetic strain type', '', 'wildtype');
    mig{end+1} = assertionDoc([p '_sd'], sess, sub, 'strain', ...
        'RRID:RGD_70508', 'SD');
    mig{end+1} = assertionDoc([p '_strain'], sess, sub, 'strain', '', ...
        'OTR-IRES-Cre');
end
end

function [v1, mig] = hunsbergerCross()
% hunsberger/SubjectInformationCreator.m:70-107 -- the real F1 cross.
sess = 'sess_H'; sub = 'm1';
spec = struct('name', 'Mus musculus', ...
    'preferredOntologyIdentifier', 'NCBITaxon:10090');
v1 = { ...
    omDoc('m1_species_child', sess, sub, 'Species', spec, {}), ...
    omDoc('m1_gst', sess, sub, 'GeneticStrainType', ...
        struct('name', 'transgenic'), {}), ...
    omDoc('m1_gst_wt', sess, sub, 'GeneticStrainType', ...
        struct('name', 'wildtype'), {}), ...
    omDoc('m1_svev', sess, sub, 'Strain', ...
        struct('name', '129S/SvEv', ...
               'species', {{'ndi://m1_species_child'}}, ...
               'geneticStrainType', {{'ndi://m1_gst_wt'}}, ...
               'ontologyIdentifier', 'NCIT:C37334'), ...
        {'m1_species_child', 'm1_gst_wt'}), ...
    omDoc('m1_arc', sess, sub, 'Strain', ...
        struct('name', 'ArcCreERT2', ...
               'species', {{'ndi://m1_species_child'}}, ...
               'geneticStrainType', {{'ndi://m1_gst'}}, ...
               'ontologyIdentifier', 'EMPTY:00000284', ...
               'backgroundStrain', {{'ndi://m1_svev'}}), ...
        {'m1_species_child', 'm1_gst', 'm1_svev'}), ...
    omDoc('m1_eyfp', sess, sub, 'Strain', ...
        struct('name', 'eYFP', ...
               'species', {{'ndi://m1_species_child'}}, ...
               'geneticStrainType', {{'ndi://m1_gst'}}, ...
               'ontologyIdentifier', 'EMPTY:00000287', ...
               'backgroundStrain', {{'ndi://m1_svev'}}), ...
        {'m1_species_child', 'm1_gst', 'm1_svev'}), ...
    omDoc('m1_cross', sess, sub, 'Strain', ...
        struct('name', 'ArcCreERT2 x eYFP', ...
               'species', {{'ndi://m1_species_child'}}, ...
               'geneticStrainType', {{'ndi://m1_gst'}}, ...
               'ontologyIdentifier', 'EMPTY:00000288', ...
               'backgroundStrain', {{'ndi://m1_arc', 'ndi://m1_eyfp'}}), ...
        {'m1_species_child', 'm1_gst', 'm1_arc', 'm1_eyfp'})};

mig = { ...
    subjectDoc(sub), ...
    assertionDoc('m1_species_child', sess, sub, 'species', ...
        'NCBITaxon:10090', 'Mus musculus'), ...
    assertionDoc('m1_gst', sess, sub, 'genetic strain type', '', 'transgenic'), ...
    assertionDoc('m1_gst_wt', sess, sub, 'genetic strain type', '', 'wildtype'), ...
    assertionDoc('m1_svev', sess, sub, 'strain', 'NCIT:C37334', '129S/SvEv'), ...
    assertionDoc('m1_arc', sess, sub, 'strain', 'EMPTY:00000284', 'ArcCreERT2'), ...
    assertionDoc('m1_eyfp', sess, sub, 'strain', 'EMPTY:00000287', 'eYFP'), ...
    assertionDoc('m1_cross', sess, sub, 'strain', 'EMPTY:00000288', ...
        'ArcCreERT2 x eYFP')};
end

function [v1, mig] = sameStrainTwoSessions()
% The same N2 strain written under two sessions -- haley writes one strain
% object per session (doImport.m runs per session).
v1 = {}; mig = {};
sessions = {'sess_A', 'sess_B'};
for s = 1:2
    sess = sessions{s};
    sub  = ['worm_' sess];
    p    = ['w' num2str(s)];
    v1{end+1} = omDoc([p '_species_child'], sess, sub, 'Species', ...
        struct('name', 'Caenorhabditis elegans', ...
               'preferredOntologyIdentifier', 'NCBITaxon:6239'), {});
    v1{end+1} = omDoc([p '_strain'], sess, sub, 'Strain', ...
        struct('name', 'N2', ...
               'species', {{['ndi://' p '_species_child']}}, ...
               'geneticStrainType', 'wild type', ...
               'ontologyIdentifier', 'WBStrain:00000001'), ...
        {[p '_species_child']});
    mig{end+1} = subjectDoc(sub);
    mig{end+1} = assertionDoc([p '_species_child'], sess, sub, 'species', ...
        'NCBITaxon:6239', 'Caenorhabditis elegans');
    mig{end+1} = assertionDoc([p '_strain'], sess, sub, 'strain', ...
        'WBStrain:00000001', 'N2');
end
end

function [v1, mig] = inlineGeneticStrainType()
% haley/SubjectInformationCreator.m:80 assigns the CHAR 'wild type'; dabrowska
% assigns "wildtype". Inline means no fragment document at all.
sess = 'sess_A'; sub = 'w1';
v1 = { ...
    omDoc('w1_species_child', sess, sub, 'Species', ...
        struct('name', 'Caenorhabditis elegans', ...
               'preferredOntologyIdentifier', 'NCBITaxon:6239'), {}), ...
    omDoc('w1_strain', sess, sub, 'Strain', ...
        struct('name', 'N2', ...
               'species', {{'ndi://w1_species_child'}}, ...
               'geneticStrainType', 'wildtype', ...
               'ontologyIdentifier', 'WBStrain:00000001'), ...
        {'w1_species_child'})};
mig = { ...
    subjectDoc(sub), ...
    assertionDoc('w1_species_child', sess, sub, 'species', ...
        'NCBITaxon:6239', 'Caenorhabditis elegans'), ...
    assertionDoc('w1_strain', sess, sub, 'strain', 'WBStrain:00000001', 'N2')};
end

function [v1, mig] = strainWithLeftovers()
% inlineGeneticStrainType's N2 with the openMINDS Strain fields [openMINDS
% strain leftovers] places: a digitalIdentifier (an RRID document), a
% stockNumber (a StockNumber document whose vendor is CGC), an inline
% breedingType and a lookupLabel
sess = 'sess_A'; sub = 'w1';
v1 = { ...
    omDoc('w1_species_child', sess, sub, 'Species', ...
        struct('name', 'Caenorhabditis elegans', ...
               'preferredOntologyIdentifier', 'NCBITaxon:6239'), {}), ...
    omDoc('w1_rrid', sess, sub, 'RRID', ...
        struct('identifier', 'RRID:WB-STRAIN:WBStrain00000001'), {}), ...
    omDoc('w1_org', sess, sub, 'Organization', ...
        struct('shortName', 'CGC', 'fullName', 'Caenorhabditis Genetics Center'), {}), ...
    omDoc('w1_stock', sess, sub, 'StockNumber', ...
        struct('identifier', 'N2', 'vendor', {{'ndi://w1_org'}}), {'w1_org'}), ...
    omDoc('w1_strain', sess, sub, 'Strain', ...
        struct('name', 'N2', ...
               'species', {{'ndi://w1_species_child'}}, ...
               'geneticStrainType', 'wildtype', ...
               'ontologyIdentifier', 'WBStrain:00000001', ...
               'digitalIdentifier', {{'ndi://w1_rrid'}}, ...
               'stockNumber', {{'ndi://w1_stock'}}, ...
               'breedingType', 'inbred', ...
               'lookupLabel', 'N2 (C. elegans)'), ...
        {'w1_species_child', 'w1_rrid', 'w1_stock'})};
mig = { ...
    subjectDoc(sub), ...
    assertionDoc('w1_species_child', sess, sub, 'species', ...
        'NCBITaxon:6239', 'Caenorhabditis elegans'), ...
    assertionDoc('w1_strain', sess, sub, 'strain', 'WBStrain:00000001', 'N2')};
end

function [v1, mig] = speciesOnlySubject()
% An openminds_subject batch with no Strain in it at all.
sess = 'sess_A'; sub = 'r1';
v1  = {omDoc('r1_species', sess, sub, 'Species', ...
    struct('name', 'Rattus norvegicus', ...
           'preferredOntologyIdentifier', 'NCBITaxon:10116'), {})};
mig = {subjectDoc(sub), assertionDoc('r1_species', sess, sub, 'species', ...
    'NCBITaxon:10116', 'Rattus norvegicus')};
end

function [v1, mig] = strainWithNoSpecies()
sess = 'sess_A'; sub = 'r1';
v1  = {omDoc('lone_strain', sess, sub, 'Strain', ...
    struct('name', 'X', 'geneticStrainType', 'wildtype'), {})};
mig = {subjectDoc(sub), ...
    assertionDoc('lone_strain', sess, sub, 'strain', '', 'X')};
end

function [v1, mig] = strainWithNoName()
sess = 'sess_A'; sub = 'r1';
v1  = {omDoc('lone_strain', sess, sub, 'Strain', ...
    struct('geneticStrainType', 'wildtype'), {})};
mig = {subjectDoc(sub), ...
    assertionDoc('lone_strain', sess, sub, 'strain', '', 'X')};
end

function [v1, mig] = bareOpenmindsStrain()
% haley/doImport.m:87 -- the BARE call, no dependency_type. These belong to
% ndi.migrate.internal.strainAssembly and are still `openminds` passthroughs.
b = omDoc('op50_doc', 'sess_A', '', 'Strain', ...
    struct('name', 'Escherichia coli OP50', ...
           'geneticStrainType', 'wild type', ...
           'ontologyIdentifier', 'NCBITaxon:637912'), {});
b.document_class.class_name = 'openminds';
b.depends_on = dep('openminds', '');
v1 = {b};

m = b;
m.document_class.schema_version = 'did_v2';
mig = {m};
end

function [v1, mig] = cyclicPedigree()
% Not a shape any writer produces -- a guard, so a malformed graph cannot make
% the key recursion run forever.
sess = 'sess_A'; sub = 'r1';
spec = struct('name', 'Rattus norvegicus', ...
    'preferredOntologyIdentifier', 'NCBITaxon:10116');
v1 = { ...
    omDoc('c_species', sess, sub, 'Species', spec, {}), ...
    omDoc('c_a', sess, sub, 'Strain', ...
        struct('name', 'A', 'species', {{'ndi://c_species'}}, ...
               'geneticStrainType', 'wildtype', ...
               'backgroundStrain', {{'ndi://c_b'}}), {'c_species', 'c_b'}), ...
    omDoc('c_b', sess, sub, 'Strain', ...
        struct('name', 'B', 'species', {{'ndi://c_species'}}, ...
               'geneticStrainType', 'wildtype', ...
               'backgroundStrain', {{'ndi://c_a'}}), {'c_species', 'c_a'})};
mig = { ...
    subjectDoc(sub), ...
    assertionDoc('c_species', sess, sub, 'species', 'NCBITaxon:10116', ...
        'Rattus norvegicus'), ...
    assertionDoc('c_a', sess, sub, 'strain', '', 'A'), ...
    assertionDoc('c_b', sess, sub, 'strain', '', 'B')};
end

function [v1, mig] = duplicateSpeciesWithNoStrainFragment()
% Two identical species assertions on one subject with NO strain anywhere --
% a duplicate this family did not cause. Counted, untouched. A Strain is
% present on a DIFFERENT subject so the pass has work to do at all.
[v1, mig] = inlineGeneticStrainType();
sess = 'sess_A';
v1{end+1}  = omDoc('other_species_a', sess, 'w2', 'Species', ...
    struct('name', 'Caenorhabditis elegans', ...
           'preferredOntologyIdentifier', 'NCBITaxon:6239'), {});
v1{end+1}  = omDoc('other_species_b', sess, 'w2', 'Species', ...
    struct('name', 'Caenorhabditis elegans', ...
           'preferredOntologyIdentifier', 'NCBITaxon:6239'), {});
mig{end+1} = subjectDoc('w2');
mig{end+1} = assertionDoc('other_species_a', sess, 'w2', 'species', ...
    'NCBITaxon:6239', 'Caenorhabditis elegans');
mig{end+1} = assertionDoc('other_species_b', sess, 'w2', 'species', ...
    'NCBITaxon:6239', 'Caenorhabditis elegans');
end

function [v1, mig] = addStrainSharingGst(v1, mig)
% A Strain that references rat1's GeneticStrainType fragment but cannot be
% assembled itself (no name -- the one field a strain entity requires), so
% the fragment must be retained.
sess = 'sess_A'; sub = 'rat1';
v1{end+1}  = omDoc('shared_strain', sess, sub, 'Strain', ...
    struct('geneticStrainType', {{'ndi://rat1_gst_cre'}}), ...
    {'rat1_gst_cre'});
mig{end+1} = assertionDoc('shared_strain', sess, sub, 'strain', '', 'Y');
end

% ===================== document builders ==================================

function b = omDoc(id, sessionId, subjectId, typeName, fields, childRefs)
%OMDOC A did_v1 `openminds_subject` body, exactly as
%   openMINDSobj2ndi_document writes one: the `openminds` mixin block, an
%   `openminds_1..n` dependency per ndi:// child (or ONE EMPTY `openminds` dep
%   for a leaf), and `subject_id` on every document of the flattened graph.
b = struct();
b.document_class = dc('openminds_subject', {'base', 'openminds'});
deps = struct('name', {}, 'value', {});
if isempty(childRefs)
    deps(end+1) = dep('openminds', '');
else
    for k = 1:numel(childRefs)
        deps(end+1) = dep(sprintf('openminds_%d', k), childRefs{k}); %#ok<AGROW>
    end
end
deps(end+1) = dep('subject_id', subjectId);
b.depends_on = deps;
b.base = base(id, sessionId);
b.openminds = struct( ...
    'openminds_type', ['https://openminds.om-i.org/types/' typeName], ...
    'matlab_type', matlabTypeFor(typeName), ...
    'openminds_id', ['https://openminds.om-i.org/instances/' id], ...
    'fields', fields);
b.openminds_subject = struct();
end

function t = matlabTypeFor(typeName)
switch typeName
    case 'Strain'
        t = 'openminds.core.research.Strain';
    otherwise
        t = ['openminds.controlledterms.' typeName];
end
end

% The migrated (v2) fixtures below are FLAT documents (did-schema
% docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
% 2026-12-15 [no nested v2 governs stored documents];
% Waltham-Data-Science/did-schema#569): the envelope, the root's `id` and
% creation timestamp, and each class's fields at the top level under the
% names the loaded schema gives them (ndi.v2.flatFieldName,
% ndi.v2.valueCellName). The session each was written in is a `session_id`
% edge, which ndi.v2.sessionIdOf reads. The did_v1 bodies (omDoc) keep their
% class blocks: a v1 document is nested.

function b = assertionDoc(id, sessionId, subjectId, variableName, node, name)
%ASSERTIONDOC What did2.convert.migrators_j.openminds_subject emits on
%   did-schema #88, flat: an `assertion` with the `term` value kind, the
%   source id PRESERVED (the join this pass depends on), ONE `entity_id` edge
%   to the subject, the statement's variable and the `term` cell.
b = flatDoc('assertion', {'statement', ndi.v2.rootClassName(), 'term', 'value', 'data'}, ...
    id, [dep('entity_id', subjectId), sessionEdge(sessionId)]);
b.document_class.schema_version = 'did_v2';
b.variable = struct('node', '', 'name', variableName);
b.(ndi.v2.valueCellName('term')) = struct('node', node, 'name', name);
end

function d = datasetEntity(id)
%DATASETENTITY A did-schema #88 `entity` of type dataset, flat. Its id is
%   the dataset's session id: ndi.v2.sessionIdOf reads a dataset entity's own
%   id as its session.
d = flatDoc('entity', {ndi.v2.rootClassName()}, id, struct('name', {}, 'value', {}));
d.document_class.schema_version = 'did_v2';
d.(ndi.v2.flatFieldName('entity', 'type')) = struct('node', 'NCIT:C47824', 'name', 'dataset');
d.name = 'ds';
end

function b = subjectDoc(id)
%SUBJECTDOC What did2.convert.migrators_j.subject emits on #88, flat: an
%   `entity` of type `organism`, id preserved.
b = flatDoc('entity', {ndi.v2.rootClassName()}, id, sessionEdge('sess_A'));
b.document_class.schema_version = 'did_v2';
b.(ndi.v2.flatFieldName('entity', 'type')) = struct('node', '', 'name', 'organism');
b.local_identifier = id;
end

function b = relationDoc(id, sessionId, targetId)
%RELATIONDOC Any document with an inbound edge onto TARGETID -- the "pinned"
%   case. Nothing is removed that anything points at. Flat.
b = flatDoc('directed_relation', {'relation', ndi.v2.rootClassName()}, id, ...
    [dep('child_id', targetId), dep('parent_id', 'someone_else'), sessionEdge(sessionId)]);
b.relation = struct('node', 'BFO:0000050', 'name', 'part_of');
end

function b = flatDoc(className, supers, id, deps)
%FLATDOC The envelope and the root's fields of a flat v2 document.
b = struct();
b.document_class = dc(className, supers);
b.depends_on = deps;
b.id = id;
b.(ndi.v2.flatFieldName('base', 'creation_timestamp')) = '2024-06-01T12:00:00.000Z';
end

function e = sessionEdge(sessionId)
%SESSIONEDGE The `session_id` edge to SESSIONID (none when it is empty).
e = struct('name', {}, 'value', {});
if ~isempty(sessionId)
    e = dep('session_id', sessionId);
end
end

function d = dep(name, value)
d = struct('name', name, 'value', value);
end

function x = base(id, sessionId)
x = struct('id', id, 'session_id', sessionId, 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
end

function x = dc(name, supers)
sc = struct('class_name', {}, 'class_version', {});
for i = 1:numel(supers)
    sc(i) = struct('class_name', supers{i}, 'class_version', '1.0.0');
end
x = struct('class_name', name, 'class_version', '1.0.0', 'superclasses', sc);
end

% ===================== fixture mutators ===================================

function s = snakeifyFields(s)
map = {'geneticStrainType', 'genetic_strain_type'; ...
       'backgroundStrain',  'background_strain'; ...
       'ontologyIdentifier', 'ontology_identifier'; ...
       'preferredOntologyIdentifier', 'preferred_ontology_identifier'};
if ~isfield(s, 'openminds') || ~isstruct(s.openminds) ...
        || ~isfield(s.openminds, 'fields') || ~isstruct(s.openminds.fields)
    return;
end
f = s.openminds.fields;
for k = 1:size(map, 1)
    if isfield(f, map{k,1})
        f.(map{k,2}) = f.(map{k,1});
        f = rmfield(f, map{k,1});
    end
end
s.openminds.fields = f;
end

function mig = retermAssertion(mig, id, node, name)
for k = 1:numel(mig)
    if strcmp(ndi.document.idOf(mig{k}), id)
        mig{k} = ndi.v2.setBlockField(mig{k}, 'term', 'value', struct('node', node, 'name', name));
        return;
    end
end
error('fixture has no document %s', id);
end

function v1 = renameStrain(v1, id, name)
%RENAMESTRAIN Set a did_v1 Strain's `fields.name`; '' makes it unassemblable
%   (a strain entity requires a name), i.e. an unresolved parent.
for k = 1:numel(v1)
    if strcmp(ndi.document.idOf(v1{k}), id)
        v1{k}.openminds.fields.name = name;
        return;
    end
end
error('fixture has no document %s', id);
end

function verifyNoOpenmindsIds(testCase, minted)
%VERIFYNOOPENMINDSIDS No strain entity in MINTED carries an `openminds:` id
%   ([openMINDS minted ids are an accepted loss], [lab-made strain ids are an
%   accepted loss too]). States its denominator: there is at least one strain.
strains = strainEntities(minted);
testCase.verifyNotEmpty(strains, 'no strain entity to inspect');
for k = 1:numel(strains)
    e = ndi.v2.blockStruct(strains{k}, 'entity');
    gf = ndi.v2.fieldName('global_identifier');   % global_identifiers on a flat schema
    if ~isfield(e, gf); continue; end
    g = e.(gf);
    if ischar(g); g = {g}; end
    testCase.verifyFalse(any(startsWith(g, 'openminds:', 'IgnoreCase', true)), ...
        sprintf('strain entity %s carries an openminds id', char(ndi.document.idOf(strains{k}))));
end
end

function v1 = describeStrain(v1, id, text)
%DESCRIBESTRAIN Give the did_v1 Strain ID the openMINDS `description` TEXT.
for k = 1:numel(v1)
    if strcmp(ndi.document.idOf(v1{k}), id)
        v1{k}.openminds.fields.description = text;
        return;
    end
end
error('fixture has no document %s', id);
end

function v1 = clearOpenmindsIds(v1)
%CLEAROPENMINDSIDS Blank every did_v1 body's `openminds.openminds_id`.
for k = 1:numel(v1)
    if isfield(v1{k}, 'openminds')
        v1{k}.openminds.openminds_id = '';
    end
end
end

function mig = resubject(mig, id, subjectId)
% the assertion's `entity_id` edge names SUBJECTID; its other edges (its
% session) stay
for k = 1:numel(mig)
    if strcmp(ndi.document.idOf(mig{k}), id)
        d = mig{k}.depends_on;
        d(strcmp({d.name}, 'entity_id')) = [];
        mig{k}.depends_on = [dep('entity_id', subjectId), d];
        return;
    end
end
error('fixture has no document %s', id);
end

function mig = reclass(mig, id, className)
for k = 1:numel(mig)
    if strcmp(ndi.document.idOf(mig{k}), id)
        mig{k}.document_class.class_name = className;
        return;
    end
end
error('fixture has no document %s', id);
end

function mig = dropMigrated(mig, id)
keep = true(1, numel(mig));
for k = 1:numel(mig)
    if strcmp(ndi.document.idOf(mig{k}), id); keep(k) = false; end
end
mig = mig(keep);
end

function [v1, mig] = dropDocument(v1, mig, id)
keep = true(1, numel(v1));
for k = 1:numel(v1)
    if strcmp(ndi.document.idOf(v1{k}), id); keep(k) = false; end
end
v1 = v1(keep);
mig = dropMigrated(mig, id);
end

% ===================== accessors ==========================================

function out = strainEntities(minted)
out = {};
for k = 1:numel(minted)
    m = minted{k};
    if strcmp(m.document_class.class_name, 'entity') ...
            && ndi.v2.vocabIs('entity_type', ndi.v2.blockOf(m, 'entity', 'type'), 'strain')
        out{end+1} = m; %#ok<AGROW>
    end
end
end

function b = strainNamed(minted, name)
b = [];
e = strainEntities(minted);
for k = 1:numel(e)
    if strcmp(ndi.v2.blockOf(e{k}, 'entity', 'name'), name)
        b = e{k};
        return;
    end
end
error('no minted strain named %s', name);
end

function out = assertionsAbout(list, entityId, variableName)
out = {};
for k = 1:numel(list)
    b = list{k};
    if strcmp(b.document_class.class_name, 'assertion') ...
            && strcmp(depValue(b, 'entity_id'), entityId) ...
            && strcmpi(ndi.v2.blockOf(b, 'statement', 'variable').name, variableName)
        out{end+1} = b; %#ok<AGROW>
    end
end
end

function out = relations(list, childId, relationName)
out = {};
for k = 1:numel(list)
    b = list{k};
    if strcmp(b.document_class.class_name, 'directed_relation') ...
            && strcmp(depValue(b, 'child_id'), childId) ...
            && ndi.v2.vocabIs('relation', ndi.v2.blockOf(b, 'directed_relation', 'relation'), relationName)
        out{end+1} = b; %#ok<AGROW>
    end
end
end

function inMigrationRun(testCase)
% The assembly and the check run here as ndi.migrate.local runs them: inside
% one migration run (ndi.migrate.internal.bodySessions 'begin' ... 'end').
% Where membership is stated a minted body stores no session (did-schema
% did_v2_go_forward_class_audit.md, Jess Haley, 2026-11-30
% [session membership is stated, not stored]); the run keeps the session each
% body was built for, and ndi.migrate.internal.sessionOf reads it there, so an
% ancestor strain is found by its name in its session. On a schema that
% stores the session nothing is recorded and nothing changes.
ndi.migrate.internal.bodySessions('begin');
testCase.addTeardown(@() ndi.migrate.internal.bodySessions('end'));
end

function sid = sessionOf(b)
if isfield(ndi.v2.blockStruct(b, 'base'), 'session_id')
    sid = b.base.session_id;
else
    sid = depValue(b, 'session_id');
end
end

function b = docWithId(list, id)
b = [];
for k = 1:numel(list)
    if strcmp(ndi.document.idOf(list{k}), id)
        b = list{k};
        return;
    end
end
error('no document with id %s', id);
end

function tf = anyId(list, id)
tf = false;
for k = 1:numel(list)
    if strcmp(ndi.document.idOf(list{k}), id)
        tf = true;
        return;
    end
end
end

function v = depValue(b, name)
v = '';
if isempty(b) || ~isstruct(b) || ~isfield(b, 'depends_on') ...
        || ~isstruct(b.depends_on)
    return;
end
for k = 1:numel(b.depends_on)
    d = b.depends_on(k);
    if ~isfield(d, 'name') || ~strcmp(d.name, name); continue; end
    if isfield(d, 'value')
        v = d.value;
    elseif isfield(d, 'document_id')
        v = d.document_id;
    end
    return;
end
end

function n = stampName(p)
% the creation timestamp's field in a flat document
n = 'creation_timestamp';
if isfield(p, 'document_creation_timestamp'), n = 'document_creation_timestamp'; end
end

function verifyStoredSession(testCase, actual, expected, varargin)
% the session a minted body STORES: EXPECTED on a schema that stores the
% session; none where membership is stated (ndi.v2.sessionIsStated: a v2
% body carries no session id, and the session index derives its sessions)
if ndi.v2.sessionIsStated()
    if iscell(actual)
        testCase.verifyTrue(all(cellfun(@isempty, actual)), varargin{:});
    else
        testCase.verifyEmpty(actual, varargin{:});
    end
else
    testCase.verifyEqual(actual, expected, varargin{:});
end
end
