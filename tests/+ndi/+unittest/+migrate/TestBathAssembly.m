classdef TestBathAssembly < matlab.unittest.TestCase
%TESTBATHASSEMBLY Unit tests for ndi.migrate.internal.stimulusBathToBath (pure
%   struct assembly with a mock resolver; no database, schema, or toolbox needed).
%
%   Under V_eta the bath / pharmacological_manipulation family is retired (D8): a
%   deferred stimulus_bath assembles into a `manipulation` whose value is the
%   bath's `formulation`, through `value_id` -- not a dose: "A bath is a
%   manipulation whose value is the formulation (pointed at through
%   `value_id`), not a dose; a dose always has an amount" (Jess Haley,
%   2026-10-21) -- on the resolved subject over the stimulator's epoch,
%   mirroring did2.convert.resolveDeferredBaths.makeBathVEta (DID-matlab
%   ff6d542). Older targets still assemble a `bath`.
%
%   Run with:  runtests('ndi.unittest.migrate.TestBathAssembly')

    methods (Test)

        function testEveryDocumentIsCompleteAsBuilt(testCase)
            % [early migration pieces fixed] (2) (Jess Haley, 2026-10-26):
            % "`ensureClassBlocks` padding goes: the builder produces a
            % complete document". Nothing after the bath assembler adds a
            % block, so every document it writes carries a block for its class
            % and for each class its superclass list names.
            % The premise is the nested layout (a flat document has no blocks,
            % did-schema #414): on a flat run the nested set at
            % DID_NESTED_SCHEMA_PATH is loaded for this test
            ndi.unittest.flat.useNestedSchema(testCase);
            v1 = stimulusBathDoc('stim_1', 't00001');
            r  = mockResolver('animal_1', 'dev_local_time');
            [dose, timeRef, extra] = ...
                ndi.migrate.internal.stimulusBathToBath(v1, r, 'did_v2');
            docs = [{dose, timeRef}, extra];
            testCase.verifyGreaterThan(numel(extra), 0, 'the denominator');
            for k = 1:numel(docs)
                d = docs{k};
                if isempty(d); continue; end
                dc = d.document_class;
                names = [{dc.class_name}, {dc.superclasses.class_name}];
                for j = 1:numel(names)
                    testCase.verifyTrue(isfield(d, names{j}) && isstruct(d.(names{j})), ...
                        sprintf('%s lacks the "%s" block', dc.class_name, names{j}));
                end
            end
        end

        function testABathWithNoClockRecordIsNotAssembled(testCase)
            % [one-reading quick answers] Q2 / [no invented values] (Jess
            % Haley, 2026-10-26; built 2026-11-26, audit batch 2 (b)): a bath
            % whose stimulator has no clock record for its epoch (the
            % resolver's '') is carried as v1 by ndi.migrate.local
            % (carry-157) and never assembled on an assumed clock; reaching
            % the assembler with it is refused.
            v1 = stimulusBathDoc('stim_1', 't00001');
            testCase.verifyError(@() ndi.migrate.internal.stimulusBathToBath( ...
                v1, mockResolver('animal_1', ''), 'did_v2'), ...
                'ndi:migrate:bathNoClockRecord');
            % the control: the same bath with a clock record assembles, on it
            [~, ~, ~, anchorInfo] = ndi.migrate.internal.stimulusBathToBath( ...
                v1, mockResolver('animal_1', 'exp_global_time'), 'did_v2');
            testCase.verifyEqual(anchorInfo.epoch_clock, 'exp_global_time');
        end

        function testOsmAndSaturationRowsAreNotRead(testCase)
            % [Dab bath units are Dabrowska's] (Decided by Jess Haley,
            % 2026-11-03): a row stated in "osm" or "saturation" is not read by
            % the generic stage (ndi.migrate.local's resolveDeferred carries
            % the bath as v1, carry-155); rows in a read unit are not named
            hdr = sprintf('ontologyName,name,value,ontologyUnit,unitName\n');
            acsf = [hdr ...
                sprintf('NCIm:C0037494,"sodium chloride",0.1225,OM:MolarVolumeUnit,Molar\n') ...
                sprintf('NCIm:C4048290,"pH",7.4,OM:Acidity,pH\n') ...
                sprintf('NCIm:CL1445492,"carbogen",1,NCIm:C0522534,saturation\n') ...
                sprintf('NCIm:C0439186,"osm",0.29,NCIm:C0439186,osm\n')];
            b = struct('stimulus_bath', struct('mixture_table', acsf));
            testCase.verifyEqual(ndi.migrate.internal.bathUnreadUnitRows(b), ...
                {'carbogen: 1 saturation', 'osm: 0.29 osm'});
            b.stimulus_bath.mixture_table = [hdr ...
                sprintf('NCIm:C0037494,"sodium chloride",0.1225,OM:MolarVolumeUnit,Molar\n')];
            testCase.verifyEmpty(ndi.migrate.internal.bathUnreadUnitRows(b));
            testCase.verifyEmpty(ndi.migrate.internal.bathUnreadUnitRows(struct()));
        end

        function testVetaIsAManipulationValuedByItsFormulation(testCase)
            % did-schema #88: the `manipulation` direction + the `formulation`
            % kind, its value the formulation document through `value_id`
            % (Jess Haley, 2026-10-21: a bath is not a dose),
            % the mixture as a standalone `formulation` of `chemical`s, and a
            % VALID "during the session" anchor whose epoch rides in anchorInfo
            v1 = stimulusBathDoc('stim_1', 't00001');
            r  = mockResolver('animal_1', 'dev_local_time');
            [dose, timeRef, extra, anchorInfo] = ...
                ndi.migrate.internal.stimulusBathToBath(v1, r, 'did_v2');

            testCase.verifyEqual(dose.document_class.class_name, 'manipulation');
            testCase.verifyEqual({dose.document_class.superclasses.class_name}, ...
                {'interaction', 'statement', ndi.v2.rootClassName(), 'formulation', 'value', 'data'});
            testCase.verifyEqual(ndi.document.idOf(dose), 'bath_1');          % source id preserved
            testCase.verifyEqual(depValue(dose, 'entity_id'), 'animal_1');
            testCase.verifyEmpty(depValue(dose, 'subject_id'));
            % [bath is two statements] / [bath solution minted] (Jess Haley,
            % 2026-10-26 / 2026-10-27): the variable is the general bath-
            % solution term, not the first mixture row (muscimol here)
            testCase.verifyEqual(ndi.v2.blockOf(dose, 'statement', 'variable').node, 'EMPTY:0000409');
            testCase.verifyEqual(ndi.v2.blockOf(dose, 'statement', 'variable').name, 'bath solution');

            % the formulation and its one chemical
            classes = cellfun(@(b) b.document_class.class_name, extra, ...
                'UniformOutput', false);
            % + the site observation: the fixture's location is CNS, an
            % anatomical region (see testAnAnatomicalBathLocationIsACoAnchoredSite)
            testCase.verifyEqual(sort(classes), {'chemical', 'formulation', 'observation'});
            f = extra{strcmp(classes, 'formulation')};
            c = extra{strcmp(classes, 'chemical')};
            testCase.verifyEqual(depValue(dose, 'value_id'), ndi.document.idOf(f));
            testCase.verifyEmpty(depValue(dose, 'formulation_id'));
            % its own value stays empty: the formulation document holds it.
            % The kind's block is there, empty, because the document is
            % complete as built ([early migration pieces fixed] (2))
            if ndi.v2.isFlatDocument(dose)
                % flat (did-schema #414): no blocks, and an empty value is no cell
                testCase.verifyEmpty(ndi.v2.valueCell(dose, 'formulation'));
            else
                testCase.verifyEqual(dose.formulation, struct());
            end
            testCase.verifyFalse(isfield(dose, 'dose'));
            testCase.verifyEqual(depValue(f, 'ingredient_id'), ndi.document.idOf(c));
            testCase.verifyEqual(ndi.v2.valueCell(c, 'chemical').substance.name, 'muscimol');
            testCase.verifyEqual(ndi.v2.valueCell(c, 'chemical').substance.node, 'chebi:6904');
            % a struct array, as the schema declares it (a cell reads as blank
            % to the value rule and quarantined the formulation)
            testCase.verifyClass(ndi.v2.valueCell(f, 'formulation').ingredients, 'struct');
            testCase.verifyNumElements(ndi.v2.valueCell(f, 'formulation').ingredients, 1);
            conc = ndi.v2.valueCell(f, 'formulation').ingredients(1).concentration;
            testCase.verifyEqual(conc.source_numeric, 5);
            testCase.verifyEqual(conc.source_unit.name, 'mM');
            % [bath concentration prefixes convert to molar] (Jess Haley,
            % 2026-11-12): the canonical in molar
            testCase.verifyEqual(conc.molar, 0.005);

            % the anchor: valid on #88, during the session, epoch handed over.
            % On a schema with the time model (did-schema #449) it is the
            % session's one shared time (did2.convert.sessionTime), framed by
            % the session with no reading, and the documents naming it are
            % handed over for the fold to re-point
            if did2.convert.timeModel()
                testCase.verifyEqual(timeRef.document_class.class_name, 'time_reference');
                testCase.verifyEqual(ndi.vintage.edgeTargets(timeRef, 'frame_id'), {'sess_09'});
                testCase.verifyFalse(ndi.v2.timeClock(timeRef).reading);
                testCase.verifyEqual(ndi.document.idOf(timeRef), ...
                    char(ndi.document.idOf(did2.convert.sessionTime('sess_09'))));
                testCase.verifyTrue(any(strcmp(anchorInfo.document_ids, ndi.document.idOf(dose))));
            else
                testCase.verifyEqual(timeRef.document_class.class_name, ...
                    'relative_time_reference');
                testCase.verifyEqual(depValue(timeRef, 'referent_id'), 'sess_09');
            end
            testCase.verifyEqual(depValue(dose, 'time_reference_id'), ndi.document.idOf(timeRef));
            testCase.verifyEqual(anchorInfo.anchor_id, ndi.document.idOf(timeRef));
            testCase.verifyEqual(anchorInfo.epoch_string, 't00001');
            testCase.verifyEqual(anchorInfo.epoch_clock, 'dev_local_time');
            testCase.verifyEqual(anchorInfo.session_id, 'sess_09');

            testCase.verifyFalse(isfield(dose, 'bath'));
            testCase.verifyFalse(isfield(dose, 'pharmacological_manipulation'));
            testCase.verifyFalse(isfield(dose, 'subject_statement'));
        end
        % ---- WHERE THE BATH IS (Jess Haley, 2026-10-21) ------------------
        % "Any statement about an anatomical region of a subject ... targets
        % that region's part entity ... A statement about the whole subject (a
        % whole-prep or whole-slice bath, i.e. the generic 'bath' location
        % NCIm:C0179246) targets the subject." The assembler hands
        % pathSPromotion a co-anchored site for an anatomical location and
        % nothing for the generic bath.

        function testAnAnatomicalBathLocationIsACoAnchoredSite(testCase)
            % a Marder compartment bath ('lower', marder_bathtargets.json)
            v1 = stimulusBathDoc('stim_1', 't00001');
            v1.stimulus_bath.location = struct('ontologyNode', 'UBERON:8910010', ...
                'name', 'lower compartment');
            r  = mockResolver('prep_1', 'dev_local_time');
            [dose, timeRef, extra] = ...
                ndi.migrate.internal.stimulusBathToBath(v1, r, 'did_v2');
            site = siteOf(extra);
            testCase.verifyNumElements(site, 1);
            site = site{1};
            testCase.verifyEqual(ndi.v2.blockOf(site, 'statement', 'variable').node, 'NCIT:C13717');
            testCase.verifyEqual(ndi.v2.blockOf(site, 'statement', 'variable').name, 'Anatomic Site');
            testCase.verifyEqual(ndi.v2.valueCell(site, 'term').node, 'UBERON:8910010');
            testCase.verifyEqual(depValue(site, 'entity_id'), 'prep_1');
            testCase.verifyEqual(depValue(site, 'time_reference_id'), ndi.document.idOf(timeRef));
            testCase.verifyEqual(depValue(dose, 'time_reference_id'), ndi.document.idOf(timeRef));

            % and Path S puts the bath on the compartment's part
            [kept, minted, changed] = ndi.migrate.internal.pathSPromotion( ...
                [{dose, timeRef}, extra], 'Mode', 'sites');
            testCase.verifyTrue(changed);
            part = minted{cellfun(@(b) strcmp(b.document_class.class_name, 'entity'), minted)};
            testCase.verifyTrue(ndi.v2.vocabIs('entity_type', ndi.v2.blockOf(part, 'entity', 'type'), 'tissue'));
            bath = kept{cellfun(@(b) strcmp(ndi.document.idOf(b), 'bath_1'), kept)};
            testCase.verifyEqual(depValue(bath, 'entity_id'), ndi.document.idOf(part));
            testCase.verifyEmpty(siteOf(kept), 'the site is superseded by the part');
        end

        function testTheGenericBathTargetsTheWholeSubject(testCase)
            % Dabrowska's every bath, and Marder's 'bath': no site, so Path S
            % leaves the bath on the subject (which is what sliceTetanus reads)
            for loc = {struct('ontologyNode', 'NCIm:C0179246', 'name', 'Baths, Water, Laboratory'), ...
                       struct('ontologyNode', 'ncim:C0179246', 'name', ''), ...
                       struct('ontologyNode', '', 'name', 'bath')}
                v1 = stimulusBathDoc('stim_1', 't00001');
                v1.stimulus_bath.location = loc{1};
                r  = mockResolver('slice_animal', 'dev_local_time');
                [dose, timeRef, extra] = ...
                    ndi.migrate.internal.stimulusBathToBath(v1, r, 'did_v2');
                testCase.verifyEmpty(siteOf(extra));
                [kept, minted, changed] = ndi.migrate.internal.pathSPromotion( ...
                    [{dose, timeRef}, extra]);
                testCase.verifyFalse(changed);
                testCase.verifyEmpty(minted);
                bath = kept{cellfun(@(b) strcmp(ndi.document.idOf(b), 'bath_1'), kept)};
                testCase.verifyEqual(depValue(bath, 'entity_id'), 'slice_animal');
            end
        end

        function testABathWithNoAnchorGetsNoSite(testCase)
            % nothing to co-anchor on: the bath stays on the subject (a gap)
            v1 = stimulusBathDoc('stim_1', 't00001');
            r  = mockResolver('animal_1', 'no_time');
            [~, ~, extra] = ndi.migrate.internal.stimulusBathToBath(v1, r, 'did_v2');
            testCase.verifyEmpty(siteOf(extra));
        end

        function testVetaCarriesTheStimulatorAsInstrument(testCase)
            % T7: the instrument of an interaction is an edge on the
            % interaction. This is what keeps the stimulator's identity when
            % ndi.migrate.internal.epochAnchorFold drops the anchor's
            % `element_id` -- `relative_reference` declares only `relative_to`,
            % so without this edge the fold would LOSE which element's epoch the
            % bath sat in. The stimulator is an element, and migrators_j.element
            % promotes an element to a `subject` with its id PRESERVED.
            v1 = stimulusBathDoc('stim_1', 't00001');
            r  = mockResolver('animal_1', 'dev_local_time');
            dose = ndi.migrate.internal.stimulusBathToBath(v1, r, 'did_v2');
            testCase.verifyEqual(depValue(dose, 'instrument_id'), 'stim_1');
        end

        % ---- NO TIMES => NO REFERENCE (V_eta only) ----------------------
        % The signed plan's rule. A reference that cannot name a time is a
        % hollow document: it validates, it is counted, and it says nothing.

        function testVetaEmitsNoAnchorForANoTimeClock(testCase)
            v1 = stimulusBathDoc('stim_1', 't00001');
            r  = mockResolver('animal_1', 'no_time');
            [dose, timeRef, ~, anchorInfo] = ...
                ndi.migrate.internal.stimulusBathToBath(v1, r, 'did_v2');
            testCase.verifyEmpty(timeRef);
            testCase.verifyEmpty(anchorInfo);
            testCase.verifyEmpty(depValue(dose, 'time_reference_id'));
            testCase.verifyEqual(depValue(dose, 'entity_id'), 'animal_1');
        end
        function testVetaEmitsNoAnchorWhenThereIsNoEpochString(testCase)
            v1 = stimulusBathDoc('stim_1', 't00001');
            v1.epochid = struct('epochid', '');
            r  = mockResolver('animal_1', 'dev_local_time');
            [dose, timeRef] = ...
                ndi.migrate.internal.stimulusBathToBath(v1, r, 'did_v2');
            testCase.verifyEmpty(timeRef);
            testCase.verifyEmpty(depValue(dose, 'time_reference_id'));
        end

        function testVetaReadsTheWritersMixtureTable(testCase)
            % NDI writes a HEADER row and double-quotes a name holding commas;
            % pH is a property of the whole mixture, not an ingredient
            v1 = stimulusBathDoc('stim_1', 't00001');
            v1.stimulus_bath.mixture_table = sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
                'CHEBI:1,"sodium phosphate, monobasic",0.0012,UO:0000062,Molar\n' ...
                'CHEBI:2,pH,7.4,,\n']);
            r  = mockResolver('animal_1', 'dev_local_time');
            [~, ~, extra] = ndi.migrate.internal.stimulusBathToBath(v1, r, 'did_v2');
            classes = cellfun(@(b) b.document_class.class_name, extra, ...
                'UniformOutput', false);
            testCase.verifyEqual(sum(strcmp(classes, 'chemical')), 1);
            c = extra{strcmp(classes, 'chemical')};
            testCase.verifyEqual(ndi.v2.valueCell(c, 'chemical').substance.name, ...
                'sodium phosphate, monobasic');
            f = extra{strcmp(classes, 'formulation')};
            testCase.verifyEqual(ndi.v2.valueCell(f, 'formulation').ph.ph, 7.4);
            conc = ndi.v2.valueCell(f, 'formulation').ingredients(1).concentration;
            testCase.verifyEqual(conc.molar, 0.0012);
            testCase.verifyEqual(conc.source_unit.node, 'UO:0000062');
        end
        function testTheFormulationPassesTheValueRule(testCase)
            % e2e run 39668356516: the formulation was quarantined by
            % value_inline_or_body ("its `value` is empty") because its
            % ingredients were a cell. A row with an amount and a row without
            % one must both survive, and the document must validate.
            testCase.assumeTrue(~isempty(which('did2.convert.v1_to_v2')) ...
                && ~isempty(getenv('DID_SCHEMA_PATH')), ...
                'needs DID-matlab and a V_eta schema set (DID_SCHEMA_PATH)');
            v1 = stimulusBathDoc('stim_1', 't00001');
            v1.stimulus_bath.mixture_table = sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
                'chebi:6904,muscimol,5,,mM\n' ...
                'chebi:26710,sodium chloride,,,\n']);
            r  = mockResolver('animal_1', 'dev_local_time');
            [~, ~, extra] = ndi.migrate.internal.stimulusBathToBath(v1, r, 'did_v2');
            classes = cellfun(@(b) b.document_class.class_name, extra, ...
                'UniformOutput', false);
            f = extra{strcmp(classes, 'formulation')};
            testCase.verifyNumElements(ndi.v2.valueCell(f, 'formulation').ingredients, 2);
            testCase.verifyEqual(ndi.v2.valueCell(f, 'formulation').ingredients(1).concentration.source_numeric, 5);
            testCase.verifyEqual(numel(depValues(f, 'ingredient_id')), 2);
            % folded as ndi.migrate.local folds it: nothing may quarantine
            % (the old shape quarantined with did2:validation:valueNowhere)
            res = did2.convert.v1_to_v2({f}, 'TargetVersion', 'did_v2', 'Verbose', false);
            testCase.verifyEmpty(res.quarantine, 'the formulation was quarantined');
            testCase.verifyNumElements(res.migrated, 1);
        end

        % ---- [bath concentration prefixes convert to molar] --------------
        % Jess Haley, 2026-11-12 (did-schema did_v2_go_forward_class_audit.md):
        % "A bath concentration in a molar unit with a known SI prefix gets its
        % canonical value in M; a spelling that cannot be parsed is carried for
        % mapping." The same rules as DID-matlab resolveDeferredBaths
        % (VH-Lab/DID-matlab PR #456): an osmolarity in osmoles per litre with
        % a known prefix gets `osmolar`; any other osmolarity unit, and an
        % ingredient number with no unit, are gaps in the run's report.

        function testPrefixedValueReadsMolarAndOsmolarSpellings(testCase)
            pv = @ndi.migrate.internal.bathPrefixedValue;
            cases = { ...
                5,    'mM',          'molar',   0.005; ...
                0.1225, 'Molar',     'molar',   0.1225; ...
                2,    'M',           'molar',   2; ...
                10,   'uM',          'molar',   1e-5; ...
                10,   [char(181) 'M'], 'molar', 1e-5; ...
                3,    'nM',          'molar',   3e-9; ...
                1,    'mmol/L',      'molar',   1e-3; ...
                1,    'millimolar',  'molar',   1e-3; ...
                290,  'mOsm/L',      'osmolar', 0.29; ...
                290,  'mOsM',        'osmolar', 0.29; ...
                0.3,  'Osm/L',       'osmolar', 0.3};
            for k = 1:size(cases, 1)
                [v, ok] = pv(cases{k, 1}, cases{k, 2}, cases{k, 3});
                testCase.verifyTrue(ok, cases{k, 2});
                testCase.verifyEqual(v, cases{k, 4}, cases{k, 2});
            end
            % not read: a symbol in the wrong case, a mass unit, an amount of
            % osmoles with no volume, osmolality, no unit, a unit read as the
            % other base
            for u = {'MM', 'mg/ml', '%', 'mOsm', 'osm', 'mOsm/kg', '', 'mOsm/L'}
                base = 'molar';
                if strcmp(u{1}, 'mOsm') || strcmp(u{1}, 'osm') || strcmp(u{1}, 'mOsm/kg')
                    base = 'osmolar';
                end
                [v, ok] = pv(1, u{1}, base);
                testCase.verifyFalse(ok, [u{1} ' as ' base]);
                testCase.verifyEmpty(v);
            end
            [~, ok] = pv(1, 'mM', 'osmolar');
            testCase.verifyFalse(ok, 'mM is not osmolar');
        end

        function testAnUnparsableConcentrationUnitCarriesTheBath(testCase)
            % bathUnreadUnitRows names the rows ndi.migrate.local's
            % resolveDeferred carries a bath for (carry-155): an ingredient in
            % a unit not read as molar; a molar-prefixed row, a pH row, an
            % osmolarity row and a row with no unit are not named
            hdr = sprintf('ontologyName,name,value,ontologyUnit,unitName\n');
            b = struct('stimulus_bath', struct('mixture_table', [hdr ...
                sprintf('chebi:6904,muscimol,5,,mg/ml\n') ...
                sprintf('NCIm:C0037494,"sodium chloride",125,,mM\n') ...
                sprintf('NCIm:C4048290,"pH",7.4,OM:Acidity,pH\n') ...
                sprintf('NCIm:C0439186,"osmolarity",290,,mOsm\n') ...
                sprintf('CHEBI:2,"glucose",10,,\n')]));
            testCase.verifyEqual(ndi.migrate.internal.bathUnreadUnitRows(b), ...
                {'muscimol: 5 mg/ml'});
            % osm / saturation rows first, then the unparsed ones
            b.stimulus_bath.mixture_table = [hdr ...
                sprintf('chebi:6904,muscimol,5,,mg/ml\n') ...
                sprintf('NCIm:CL1445492,"carbogen",1,NCIm:C0522534,saturation\n')];
            testCase.verifyEqual(ndi.migrate.internal.bathUnreadUnitRows(b), ...
                {'carbogen: 1 saturation', 'muscimol: 5 mg/ml'});
            % every molar spelling is read: nothing carried
            b.stimulus_bath.mixture_table = [hdr ...
                sprintf('NCIm:C0037494,"sodium chloride",0.1225,OM:MolarVolumeUnit,Molar\n') ...
                sprintf('CHEBI:1,"TTX",1,,uM\n')];
            testCase.verifyEmpty(ndi.migrate.internal.bathUnreadUnitRows(b));
        end

        function testPrefixedUnitsGetTheirCanonicals(testCase)
            % mM, uM and Molar ingredients get `molar`; an osmolarity in
            % mOsm/L gets `osmolar`; nothing is a gap
            did2.convert.migrationReport('begin');
            cleanup = onCleanup(@() did2.convert.migrationReport('end')); %#ok<NASGU>
            f = formulationOf(testCase, sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
                'NCIm:C0037494,"sodium chloride",125,,mM\n' ...
                'CHEBI:1,"TTX",1,,uM\n' ...
                'NCIm:C0032825,"potassium chloride",0.0035,OM:MolarVolumeUnit,Molar\n' ...
                'NCIm:C0439186,"osmolarity",290,,mOsm/L\n']));
            ing = ndi.v2.valueCell(f, 'formulation').ingredients;
            testCase.verifyNumElements(ing, 3);
            testCase.verifyEqual(ndi.v2.blockOf(ing(1), 'concentration', 'molar'), 0.125);
            testCase.verifyEqual(ndi.v2.blockOf(ing(1), 'concentration', 'source_numeric'), 125);
            testCase.verifyEqual(ndi.v2.blockOf(ing(1), 'concentration', 'source_unit').name, 'mM');
            testCase.verifyEqual(ndi.v2.blockOf(ing(2), 'concentration', 'molar'), 1e-6);
            testCase.verifyEqual(ndi.v2.blockOf(ing(3), 'concentration', 'molar'), 0.0035);
            osm = ndi.v2.valueCell(f, 'formulation').osmolarity;
            testCase.verifyEqual(osm.osmolar, 0.29);
            testCase.verifyEqual(osm.source_numeric, 290);
            testCase.verifyEqual(osm.source_unit.name, 'mOsm/L');
            testCase.verifyEmpty(did2.convert.migrationReport('gaps', ndi.document.idOf(f)));
        end

        function testAnUnreadOsmolarityAndAUnitlessNumberAreGaps(testCase)
            % a bare mOsm states neither per litre nor per kg: no `osmolar`,
            % a gap; an ingredient number with no unit: no canonical, a gap
            % (the gap names '<cell>.canonical', as jDoseBodies does)
            did2.convert.migrationReport('begin');
            cleanup = onCleanup(@() did2.convert.migrationReport('end')); %#ok<NASGU>
            f = formulationOf(testCase, sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
                'NCIm:C0037494,"sodium chloride",125,,mM\n' ...
                'CHEBI:2,"glucose",10,,\n' ...
                'NCIm:C0439186,"osmolarity",290,,mOsm\n']));
            ing = ndi.v2.valueCell(f, 'formulation').ingredients;
            testCase.verifyEqual(ndi.v2.blockOf(ing(1), 'concentration', 'molar'), 0.125);
            c2 = ing(2).concentration;
            testCase.verifyEqual(c2.source_numeric, 10);
            testCase.verifyFalse(isfield(c2, 'source_unit') && ~isempty(c2.source_unit), ...
                'no unit stated, none written');
            testCase.verifyFalse(isfield(c2, 'molar') && ~isempty(c2.molar));
            osm = ndi.v2.valueCell(f, 'formulation').osmolarity;
            testCase.verifyFalse(isfield(osm, 'osmolar'));
            testCase.verifyEqual(osm.source_unit.name, 'mOsm');
            gaps = did2.convert.migrationReport('gaps', ndi.document.idOf(f));
            % the paths in the loaded schema's layout (did2.build.gapPath:
            % as written on a nested schema, flat on a flat one; did-schema #414)
            testCase.verifyEqual(sort({gaps.field}), sort({ ...
                did2.build.gapPath('formulation.value.ingredients(2).concentration.canonical', 'formulation'), ...
                did2.build.gapPath('formulation.value.osmolarity.osmolar', 'formulation')}));
        end

        function testAnOsmolarityWithNoUnitWritesNoUnit(testCase)
            did2.convert.migrationReport('begin');
            cleanup = onCleanup(@() did2.convert.migrationReport('end')); %#ok<NASGU>
            f = formulationOf(testCase, sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
                'NCIm:C0037494,"sodium chloride",125,,mM\n' ...
                'NCIm:C0439186,"osm",0.29,,\n']));
            osm = ndi.v2.valueCell(f, 'formulation').osmolarity;
            testCase.verifyFalse(isfield(osm, 'source_unit'));
            testCase.verifyFalse(isfield(osm, 'osmolar'));
            gaps = did2.convert.migrationReport('gaps', ndi.document.idOf(f));
            testCase.verifyEqual({gaps.field}, ...
                {did2.build.gapPath('formulation.value.osmolarity.osmolar', 'formulation')});   % the schema's layout
        end

        function testCanonicalsAndGapsPassTheValidator(testCase)
            % folded as ndi.migrate.local folds it, under the run's report: a
            % prefixed canonical, an osmolar canonical, and the listed gaps
            % all validate (under DID-matlab V2's validator and under PR
            % #456's, which refuses a several-canonical cell with a number,
            % no canonical and no gap)
            testCase.assumeTrue(~isempty(which('did2.convert.v1_to_v2')) ...
                && ~isempty(getenv('DID_SCHEMA_PATH')), ...
                'needs DID-matlab and a V_eta schema set (DID_SCHEMA_PATH)');
            did2.convert.migrationReport('begin');
            cleanup = onCleanup(@() did2.convert.migrationReport('end')); %#ok<NASGU>
            tables = { ...
                sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
                    'NCIm:C0037494,"sodium chloride",125,,mM\n' ...
                    'CHEBI:1,"TTX",1,,uM\n' ...
                    'NCIm:C0439186,"osmolarity",290,,mOsm/L\n']), ...
                sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
                    'NCIm:C0037494,"sodium chloride",125,,mM\n' ...
                    'CHEBI:2,"glucose",10,,\n' ...
                    'NCIm:C0439186,"osmolarity",290,,mOsm\n'])};
            for k = 1:numel(tables)
                f = formulationOf(testCase, tables{k});
                res = did2.convert.v1_to_v2({f}, 'TargetVersion', 'did_v2', 'Verbose', false);
                reasons = '';
                if ~isempty(res.quarantine)
                    reasons = strjoin(cellfun(@char, {res.quarantine.reason}, ...
                        'UniformOutput', false), ' | ');
                end
                testCase.verifyEmpty(res.quarantine, sprintf( ...
                    'table %d: the formulation was quarantined: %s', k, reasons));
                testCase.verifyNumElements(res.migrated, 1);
            end
        end

        % ---- [NDI's bath converter uses the same tables] -----------------
        % Jess Haley, 2026-11-30 (did-schema did_v2_go_forward_class_audit.md;
        % VH-Lab/DID-matlab#486): NDI's bath converter writes a bath's terms
        % through DID-matlab's did2.convert.bathTermCorrections, as
        % did2.convert.resolveDeferredBaths does: [bath chemicals take ChEBI]
        % and [bath units corrected, not synonyms].

        function testABathTakesDidsChemicalAndUnitTables(testCase)
            testCase.assumeTrue(~isempty(which('did2.convert.bathTermCorrections')), ...
                'needs DID-matlab V2 (did2.convert.bathTermCorrections, DID-matlab #554)');
            T = did2.convert.bathTermCorrections('tables');
            testCase.assertTrue(any(strcmp({T.chemicals.v1_node}, 'NCIm:C0037494') ...
                & strcmp({T.chemicals.node}, 'CHEBI:26710')), ...
                'premise: the table maps sodium chloride to CHEBI:26710');
            testCase.assertTrue(any(strcmp({T.ncim_only.node}, 'NCIm:C0069860')), ...
                'premise: [Thr4, Gly7]-oxytocin is an NCIm-only row');
            rows = { ...
                'NCIm:C0037494', 'sodium chloride',            '0.1225', 'OM:MolarVolumeUnit', 'Molar'; ...
                'CHEBI:86158',   'calcium chloride dihydrate', '0.002',  'OM:MolarVolumeUnit', 'Molar'; ...
                'NCIm:C0069860', '[Thr4, Gly7]-oxytocin',      '1e-06',  'OM:MolarVolumeUnit', 'Molar'; ...
                'CHEBI:1',       'TTX',                        '1',      '',                   'uM'; ...
                'NCIm:C0032825', 'potassium chloride',         '3.5',    'OM:MolarVolumeUnit', 'mM'};
            tbl = sprintf('ontologyName,name,value,ontologyUnit,unitName\n');
            for k = 1:size(rows, 1)
                tbl = [tbl, sprintf('%s,"%s",%s,%s,%s\n', rows{k, :})]; %#ok<AGROW>
            end
            tbl = [tbl, sprintf('NCIm:C4048290,"pH",7.4,OM:Acidity,pH\n')];
            v1 = stimulusBathDoc('stim_1', 't00001');
            v1.stimulus_bath.mixture_table = tbl;
            [~, ~, extra] = ndi.migrate.internal.stimulusBathToBath(v1, ...
                mockResolver('animal_1', 'dev_local_time'), 'did_v2');
            classes = cellfun(@(b) b.document_class.class_name, extra, 'UniformOutput', false);
            chems = extra(strcmp(classes, 'chemical'));
            testCase.assertNumElements(chems, size(rows, 1), 'one chemical per ingredient row (the denominator)');
            f = extra{strcmp(classes, 'formulation')};
            ing = ndi.v2.valueCell(f, 'formulation').ingredients;
            testCase.assertNumElements(ing, size(rows, 1));
            sub = cellfun(@(c) ndi.v2.valueCell(c, 'chemical').substance, chems, 'UniformOutput', false);

            % a v1 NCIm chemical with a ChEBI row: its ChEBI node
            testCase.verifyEqual(sub{1}.node, 'CHEBI:26710');
            testCase.verifyEqual(lower(sub{1}.name), 'sodium chloride');
            % control: an already-ChEBI chemical is unchanged
            testCase.verifyEqual(sub{2}.node, 'CHEBI:86158');
            testCase.verifyEqual(sub{2}.name, 'calcium chloride dihydrate');
            % an NCIm-only chemical keeps its NCIm node
            testCase.verifyEqual(sub{3}.node, 'NCIm:C0069860');
            % INVERTED 2026-11-30 ([NDI's bath converter carries an unmapped
            % chemical], Jess Haley): a chemical in neither table and not
            % registered (CHEBI:1 "TTX"; did-schema main's registry, 28e19dbf,
            % holds no CHEBI:1) is carried: ndi.migrate.local carries the bath
            % citing carry-180 before this assembler runs, on
            % bathUnmappedChemicals, which names it and no other row here (the
            % registered CHEBI:86158 and the table rows are written). The
            % assembler itself, given the bath, still writes the term the
            % table gives.
            if did2.schema.termIndex().present
                testCase.verifyEqual(ndi.migrate.internal.bathUnmappedChemicals(v1), ...
                    {'TTX (CHEBI:1)'});
            end
            testCase.verifyEqual(sub{4}.node, 'CHEBI:1');
            testCase.verifyEqual(sub{5}.node, 'CHEBI:32588');
            % the same tables, called, not copied: every chemical is what
            % DID-matlab's helper writes for its v1 term
            for k = 1:size(rows, 1)
                want = did2.convert.bathTermCorrections('chemical', rows{k, 1}, rows{k, 2});
                testCase.verifyEqual(sub{k}.node, char(want.node), rows{k, 2});
                testCase.verifyEqual(sub{k}.name, char(want.name), rows{k, 2});
            end

            % the unit: OM:MolarVolumeUnit "Molar" is om:molar "molar"; the
            % canonical is still read from v1's unit name
            u1 = ndi.v2.blockOf(ing(1), 'concentration', 'source_unit');
            testCase.verifyEqual(u1.node, 'om:molar');
            testCase.verifyEqual(u1.name, 'molar');
            testCase.verifyEqual(ndi.v2.blockOf(ing(1), 'concentration', 'molar'), 0.1225);
            testCase.verifyEqual(ndi.v2.blockOf(ing(2), 'concentration', 'source_unit').node, 'om:molar');
            % control: a unit with no node is left as written
            testCase.verifyEqual(ndi.v2.blockOf(ing(4), 'concentration', 'source_unit').name, 'uM');
            testCase.verifyEqual(ndi.v2.blockOf(ing(4), 'concentration', 'molar'), 1e-6);
            % control: OM:MolarVolumeUnit under another name ("mM") states
            % another unit and is written as given
            testCase.verifyEqual(ndi.v2.blockOf(ing(5), 'concentration', 'source_unit').node, 'OM:MolarVolumeUnit');
            testCase.verifyEqual(ndi.v2.blockOf(ing(5), 'concentration', 'source_unit').name, 'mM');
            testCase.verifyEqual(ndi.v2.blockOf(ing(5), 'concentration', 'molar'), 0.0035);
            % the pH row's unit: OM:Acidity "pH" is UO:0000196 "pH"
            ph = ndi.v2.valueCell(f, 'formulation').ph;
            testCase.verifyEqual(ph.ph, 7.4);
            testCase.verifyEqual(ph.source_unit.node, 'UO:0000196');
            testCase.verifyEqual(ph.source_unit.name, 'pH');

            % the round trip (DID-matlab's did2.convert.roundtrip.stimulus_bath;
            % NDI has none of its own for a bath) reverses what was written
            back = did2.convert.bathTermCorrections('v1chemical', sub{1}.node, sub{1}.name);
            testCase.verifyEqual(char(back.node), 'NCIm:C0037494');
            testCase.verifyEqual(char(back.name), 'sodium chloride');
            back = did2.convert.bathTermCorrections('v1chemical', sub{3}.node, sub{3}.name);
            testCase.verifyEqual(char(back.node), 'NCIm:C0069860');
            testCase.verifyEqual(char(back.name), '[Thr4, Gly7]-oxytocin');
            back = did2.convert.bathTermCorrections('v1unit', u1.node, u1.name);
            testCase.verifyEqual(char(back.node), 'OM:MolarVolumeUnit');
            testCase.verifyEqual(char(back.name), 'Molar');
            back = did2.convert.bathTermCorrections('v1unit', ph.source_unit.node, ph.source_unit.name);
            testCase.verifyEqual(char(back.node), 'OM:Acidity');
            testCase.verifyEqual(char(back.name), 'pH');
        end

        function testAChemicalInNoTableAndNotRegisteredIsUnmapped(testCase)
            % [NDI's bath converter carries an unmapped chemical] (Jess Haley,
            % 2026-11-30): bathUnmappedChemicals names the chemicals
            % ndi.migrate.local carries a bath for (carry-180). Fixtures
            % checked against did-schema main's term registry (28e19dbf):
            % CHEBI:86158 "calcium chloride dihydrate" and NCIm:C0069860 are
            % registered; CHEBI:28001 (vancomycin, in no bath table) is not;
            % the vasotocin antagonist's node `NCIm:` names nothing.
            % NCIm:C0037494 is a ChEBI-mapped row. CHANGED 2026-12-12: the
            % unregistered fixture was tetrodotoxin CHEBI:9506, which
            % [bath chemicals take ChEBI] (Jess Haley, 2026-11-30) registers
            % for Marder's and Birren's bath tables (did-schema #536).
            testCase.assumeTrue(did2.schema.termIndex().present, ...
                'needs a schema with a term registry (DID_SCHEMA_PATH)');
            hdr = sprintf('ontologyName,name,value,ontologyUnit,unitName\n');
            b = stimulusBathDoc('stim_1', 't00001');
            % the control: every chemical mapped or registered, none named
            b.stimulus_bath.mixture_table = [hdr ...
                sprintf('NCIm:C0037494,"sodium chloride",0.1225,OM:MolarVolumeUnit,Molar\n') ...
                sprintf('CHEBI:86158,"calcium chloride dihydrate",0.002,OM:MolarVolumeUnit,Molar\n') ...
                sprintf('NCIm:C0069860,"[Thr4, Gly7]-oxytocin",1e-06,OM:MolarVolumeUnit,Molar\n') ...
                sprintf('NCIm:C4048290,"pH",7.4,OM:Acidity,pH\n') ...
                sprintf('NCIm:C0439186,"osmolarity",290,,mOsm/L\n')];
            [rows, measured] = ndi.migrate.internal.bathUnmappedChemicals(b);
            testCase.verifyTrue(measured);
            testCase.verifyEmpty(rows);
            % an unregistered chemical and one with an empty node are named
            b.stimulus_bath.mixture_table = [b.stimulus_bath.mixture_table ...
                sprintf('CHEBI:28001,"vancomycin",1,,uM\n') ...
                sprintf('NCIm:,"vasotocin antagonist",1,,uM\n')];
            testCase.verifyEqual(ndi.migrate.internal.bathUnmappedChemicals(b), ...
                {'vancomycin (CHEBI:28001)', 'vasotocin antagonist (NCIm:)'});
            % no mixture table: nothing to name
            testCase.verifyEmpty(ndi.migrate.internal.bathUnmappedChemicals(struct()));
        end

        function testDidV2IsTheOnlyTarget(testCase)
            % VH-Lab/NDI-matlab#1183 (did-schema OPEN_WORK #128): the V_zeta /
            % V_epsilon `bath` shapes are gone. An earlier schema-set name is
            % refused, never assembled in an old shape.
            v1 = stimulusBathDoc('stim_1', 't00001');
            r  = mockResolver('animal_1', 'dev_local_time');
            for target = {'V_zeta', 'V_epsilon', 'V_eta'}
                testCase.verifyError(@() ...
                    ndi.migrate.internal.stimulusBathToBath(v1, r, target{1}), ...
                    'ndi:migrate:unsupportedTarget', target{1});
            end
        end

        function testTheDefaultTargetIsDidV2(testCase)
            % called without a target, the assembler builds the did_v2 shape:
            % a manipulation valued by its formulation, never a `bath`
            v1 = stimulusBathDoc('stim_1', 't00001');
            r  = mockResolver('animal_1', 'dev_local_time');
            byDefault = ndi.migrate.internal.stimulusBathToBath(v1, r);
            explicit  = ndi.migrate.internal.stimulusBathToBath(v1, r, 'did_v2');
            testCase.verifyEqual(byDefault.document_class.class_name, ...
                explicit.document_class.class_name);
            testCase.verifyNotEqual(byDefault.document_class.class_name, 'bath');
            testCase.verifyEqual(ndi.document.idOf(byDefault), ndi.document.idOf(explicit));
        end

    end
end

% ===================== fixtures / helpers =================================

function v1 = stimulusBathDoc(stimId, epochId)
v1 = struct();
v1.document_class = struct('class_name', 'stimulus_bath', 'class_version', '1.0.0', ...
    'superclasses', [ ...
        struct('class_name', 'base',    'class_version', '1.0.0'), ...
        struct('class_name', 'epochid', 'class_version', '1.0.0')]);
v1.depends_on = struct('name', {'stimulus_element_id'}, 'value', {stimId});
v1.base = struct('id', 'bath_1', 'session_id', 'sess_09', ...
    'name', 'bath', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.epochid = struct('epochid', epochId);
v1.stimulus_bath = struct( ...
    'location', struct('ontologyNode', 'uberon:0001017', 'name', 'CNS'), ...
    'mixture_table', 'chebi:6904,muscimol,5,,mM');
end

function f = formulationOf(testCase, mixtureTable)
% the formulation stimulusBathToBath assembles for a bath of MIXTURETABLE
v1 = stimulusBathDoc('stim_1', 't00001');
v1.stimulus_bath.mixture_table = mixtureTable;
r  = mockResolver('animal_1', 'dev_local_time');
[~, ~, extra] = ndi.migrate.internal.stimulusBathToBath(v1, r, 'did_v2');
classes = cellfun(@(b) b.document_class.class_name, extra, 'UniformOutput', false);
testCase.assertEqual(sum(strcmp(classes, 'formulation')), 1);
f = extra{strcmp(classes, 'formulation')};
end

function out = siteOf(bodies)
% the `anatomical location` observations among BODIES
out = {};
for k = 1:numel(bodies)
    b = bodies{k};
    if strcmp(b.document_class.class_name, 'observation') && ndi.v2.hasBlock(b, 'statement') ...
            && (strcmpi(ndi.v2.blockOf(b, 'statement', 'variable').node, 'NCIT:C13717') ...
                || strcmp(ndi.v2.blockOf(b, 'statement', 'variable').name, 'anatomical location'))
        out{end+1} = b; %#ok<AGROW>
    end
end
end

function r = mockResolver(subjectId, epochClock)
% the session-aware lookups ndi.migrate.local supplies; fixed values here.
r = struct( ...
    'subjectOfElement',     @(elementId) subjectId, ...
    'epochClockOfElement',  @(elementId, epochId) epochClock);
end

function v = depValue(body, name)
v = '';
for k = 1:numel(body.depends_on)
    if strcmp(body.depends_on(k).name, name)
        v = body.depends_on(k).value;
        return;
    end
end
end

function v = depValues(body, name)
% every value of the edge NAME (an edge may repeat)
v = {};
for k = 1:numel(body.depends_on)
    if iscell(body.depends_on); d = body.depends_on{k}; else; d = body.depends_on(k); end
    if strcmp(d.name, name)
        if isfield(d, 'value'); v{end+1} = d.value; else; v{end+1} = d.document_id; end %#ok<AGROW>
    end
end
end
