classdef TestStimulusPresentationItem < matlab.unittest.TestCase
%TESTSTIMULUSPRESENTATIONITEM Unit tests for
%   ndi.migrate.internal.stimulusPresentationToItem -- the stimulus fold in
%   the did-schema #88 shape: one standalone `method` document per distinct
%   stimulus (V_eta_method_plan.md, TEAM-SIGN-OFF [method] 2026-10-21) and
%   one `manipulation` (value kind `item`) whose `item` value is the playlist into them
%   (`item` replaces `timed_sequence`, V_eta_study_plan.md).
%
%   The documents are built with did2.build, so these tests need DID-matlab
%   V2 and a did-schema #88 set on DID_SCHEMA_PATH (the fast assembler
%   workflow provides both). No database, no session.
%
%   THE FIXTURES ARE TRANSCRIBED FROM REAL 20211116 DOCUMENTS, not from a
%   DID-side schema: 11 of 11 real documents carry block keys
%   {presentation_order, stimuli} and no inline `presentation_time` (the writer
%   moved it to presentation_time.bin, decoder.m:132), and the `stimuli` list
%   arrives in three MATLAB shapes out of jsondecode (scalar struct, cell,
%   struct array). Each is exercised below.
%
%   Run with:
%     runtests('ndi.unittest.migrate.TestStimulusPresentationItem')

    methods (TestClassSetup)
        function needTheV2Builder(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.statement')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'item.json')) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'method.json')), ...
                'DID_SCHEMA_PATH does not hold did-schema #88 (`item`, `method`)');
        end
    end

    methods (Test)

        % ================= the generic stage: nothing unplaced ==============

        function testTheGenericStageFoldsAGratingWithItsUnreadKeysAsParameters(testCase)
            % INVERTED 2026-10-29 from testTheGenericStageLeavesAGratingPresentationAsV1.
            % Decided by Jess Haley, 2026-10-27 [unread stimulus parameters
            % are method parameters] ("Q6 yes", did-schema
            % V_eta_go_forward_class_audit.md): a `parameters` key no recipe
            % reads becomes a `method` parameter entry, with a label as its
            % variable when no term fits. So by default (the generic stage,
            % [generic stage is lossless]) the 20211116 grating and blank
            % shapes FOLD: the grating's periodicstim keys beyond the five
            % gratingRecipe reads are entries on its method (periodicstim's
            % rows), and the blank's keys are entries on the blank's (its v1
            % names as labels, randState the Random Seed).
            stimuli = { gratingStim(0, 0.04, 0.5), blankStim() };
            pres = presentationBody('pres_g', [1 2], stimuli);
            bodies = { pres, ...
                responseScalar('resp_1', ndi.document.idOf(pres), 'elem_9'), ...
                docBody('element', 'elem_9', {'subject_id', 'animal_1'}) };
            r = ndi.migrate.internal.bodyResolver(bodies);
            [m, methods, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r);
            testCase.verifyNotEmpty(m, report.reason);
            testCase.verifyEmpty(report.reason);
            testCase.verifyEmpty(report.unplaced_fields);
            testCase.verifyNumElements(methods, 2);
            % the grating: the five it read, and the keys it did not
            testCase.verifyEqual(methodParam(methods{1}, 'Orientation'), 0);
            testCase.verifyEqual(methodParam(methods{1}, 'pattern high color'), [255 255 255]);
            % animType: carried on the method, not written as a label, while
            % the term registry in use holds no node for "animation type"
            % (INVERTED 2026-12-09: [stimulus parameters by a closed
            % mapping], Jess Haley, 2026-12-04; carry-201); once it does
            % ([animation and flicker definitions], Jess Haley, 2026-12-11)
            % code 4 is written as "drifting motion"
            if minted('animation type') && minted('drifting motion')
                testCase.verifyEqual(ndi.v2.blockOf(paramEntry(methods{1}, 'animation type'), ...
                    'term', 'node'), 'EMPTY:0000560');
                testCase.verifyEmpty(carriedValue(report, methods{1}, 'animType'));
            else
                testCase.verifyEmpty(paramEntry(methods{1}, 'animation type'));
                testCase.verifyEqual(carriedValue(report, methods{1}, 'animType'), 4);
            end
            testCase.verifyEqual(methodParam(methods{1}, 'viewing distance'), 57);
            testCase.verifyEqual(methodParam(methods{1}, 'color depth'), 8);
            testCase.verifyNotEmpty(paramEntry(methods{1}, 'background duration after stimulus'));
            % the registered terms reach the built document (did-schema #89)
            testCase.verifyEqual(paramEntry(methods{1}, 'Orientation').variable.node, 'NCIT:C165680');
            testCase.verifyEqual(ndi.v2.blockOf(paramEntry(methods{1}, 'spatial waveform'), 'term', 'node'), 'wikidata:Q207527');
            testCase.verifyEqual(paramEntry(methods{1}, 'profile smoothing width').variable.node, ...
                'EMPTY:0000498');
            % the blank: still 'blank screen'; what was shown through the grid
            % rows ([stimulus parameter terms batch 1] T3), its other keys
            % carried (INVERTED 2026-12-09: N and angle were pinned as labels)
            testCase.verifyEqual(ndi.v2.blockOf(methods{2}, 'method', 'term').name, 'blank screen');
            testCase.verifyEqual(methodParam(methods{2}, 'stimulus background color'), [127.5 127.5 127.5]);
            testCase.verifyEqual(paramEntry(methods{2}, 'stimulus background color').variable.node, ...
                'EMPTY:0000492');
            testCase.verifyEmpty(paramEntry(methods{2}, 'N'));
            testCase.verifyEmpty(paramEntry(methods{2}, 'angle'));
            testCase.verifyEqual(carriedValue(report, methods{2}, 'N'), 1);
            testCase.verifyEqual(carriedValue(report, methods{2}, 'angle'), 0);
            verifyNoNameOnlyParameter(testCase, methods);
            testCase.verifyNotEmpty(paramEntry(methods{2}, 'Random Seed'));
            testCase.verifyEmpty(paramEntry(methods{2}, 'isblank'), ...
                'the blank flag is the kind, not an entry');
            % a presentation whose every parameter is an entry is still folded
            pres2 = presentationBody('pres_n', [1 2], { noiseStim(1), noiseStim(2) });
            bodies2 = { pres2, ...
                responseScalar('resp_2', ndi.document.idOf(pres2), 'elem_9'), ...
                docBody('element', 'elem_9', {'subject_id', 'animal_1'}) };
            r2 = ndi.migrate.internal.bodyResolver(bodies2);
            [m2, ~, report2] = ndi.migrate.internal.stimulusPresentationToItem(pres2, r2);
            testCase.verifyNotEmpty(m2, report2.reason);
            testCase.verifyEmpty(report2.unplaced_fields);
        end

        % ================= the #88 shape ===================================

        function testSequenceOfGratingsBecomesOneItemManipulation(testCase)
            % Four stimuli (three gratings + the blank), six trials with
            % repeats -- the 225-stimulus oridir run in miniature.
            stimuli = { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5), ...
                        gratingStim(90, 0.04, 0.5), blankStim() };
            pres = presentationBody('pres_1', [1 4 2 4 3 1], stimuli);
            [m, methods, report] = emit(testCase, pres);

            testCase.verifyTrue(isItemManipulation(m), ...
                'a `manipulation` listing the `item` value kind');
            testCase.verifyEqual(numel(methods), 4);
            testCase.verifyEqual(report.stimuli_read, 4);
            testCase.verifyEqual(report.distinct_stimuli, 4);
            testCase.verifyEqual(report.trials, 6);
            testCase.verifyEqual(report.blank_stimuli, 1);

            % each stimulus is a STANDALONE `method` document {term, parameters}
            for k = 1:numel(methods)
                testCase.verifyEqual(methods{k}.document_class.class_name, 'method');
            end
            % [one grating kind] (Jess Haley, 2026-12-11): the term was
            % 'drifting sinusoidal grating'; the waveform is the parameter
            testCase.verifyEqual(ndi.v2.blockOf(methods{2}, 'method', 'term').name, 'grating');
            testCase.verifyEqual(methodParam(methods{2}, 'spatial waveform'), 'sine wave');
            testCase.verifyEqual(methodParam(methods{2}, 'Orientation'), 45);
            testCase.verifyEqual(methodParam(methods{2}, 'Spatial Frequency'), 0.04);
            testCase.verifyEqual(methodParam(methods{2}, 'Temporal Frequency'), 0.5);
            testCase.verifyEqual(methodParam(methods{2}, 'Contrast'), 1);
            testCase.verifyEqual(ndi.v2.blockOf(methods{4}, 'method', 'term').name, 'blank screen');

            % item_id names the distinct methods, in order
            testCase.verifyEqual(depValues(m, 'item_id'), ...
                cellfun(@(d) ndi.document.idOf(d), methods, 'UniformOutput', false));

            % the playlist INDEXES those, 0-based (T14), in trial order
            testCase.verifyEqual(ndi.v2.valueCell(m, 'item').item(:)', [0 3 1 3 2 0]);
            % the blank is NOT made the control: [control as covariate] (Jess
            % Haley, 2026-10-22) takes the control from a v1 control record,
            % and this presentation has none -> no control covariate, and
            % item.value.control_item is gone (data_body plan AMENDMENT 6)
            testCase.verifyFalse(isfield(ndi.v2.valueCell(m, 'item'), 'control_item'));
            testCase.verifyEmpty(covariateOf(m, 'control condition'));

            % ONE dimension: a presentation per trial
            d = dimensionsOf(m);
            testCase.verifyNumElements(d, 1);
            % Decided by Jess Haley, 2026-10-22 [presentation dimension term]
            testCase.verifyEqual(termName(d{1}.term), 'presentation of stimulus');
            testCase.verifyEqual(char(ndi.v2.blockOf(d{1}, 'term', 'node')), 'OBI:0000807');
            testCase.verifyEqual(double(d{1}.n), 6);
            % no timing in a real-shaped document -> no onset or offset
            % covariate, and no item.value.offset
            testCase.verifyEmpty(covariateOf(m, 'onset time'));
            testCase.verifyEmpty(covariateOf(m, 'offset time'));
            testCase.verifyFalse(isfield(ndi.v2.valueCell(m, 'item'), 'offset'));
            testCase.verifyFalse(ndi.v2.hasBlock(m, 'data') && isfield(ndi.v2.blockStruct(m, 'data'), 'keys'), ...
                '`keys` is gone (data_body plan AMENDMENT 6)');
            testCase.verifyEqual(report.trials_with_timing, 0);
        end

        function testTheV1IdIsPreservedOnTheManipulation(testCase)
            % "decomposed around its preserved id, not dissolved": 494 inbound
            % edges onto the 11 presentation ids of 20211116.
            pres = presentationBody('4126943ebbdf85c2_c0d0b567f5cca85b', ...
                [1 2], { gratingStim(0, 0.04, 0.5), gratingStim(90, 0.04, 0.5) });
            [m, methods] = emit(testCase, pres);
            testCase.verifyEqual(ndi.document.idOf(m), '4126943ebbdf85c2_c0d0b567f5cca85b');
            for k = 1:numel(methods)
                testCase.verifyNotEqual(ndi.document.idOf(methods{k}), ndi.document.idOf(m));
            end
        end

        function testDuplicateStimuliDedupeToOneMethodDocument(testCase)
            same = gratingStim(45, 0.04, 0.5);
            pres = presentationBody('pres_dedup', [1 2 3 2], ...
                { same, same, gratingStim(90, 0.04, 0.5) });
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyEqual(report.distinct_stimuli, 2);
            testCase.verifyEqual(numel(methods), 2);
            % v1 order [1 2 3 2] over {A A B} -> distinct {A B} -> [0 0 1 0]
            testCase.verifyEqual(ndi.v2.valueCell(m, 'item').item(:)', [0 0 1 0]);
            testCase.verifyEqual(numel(depValues(m, 'item_id')), 2);
            testCase.verifyFalse(isfield(ndi.v2.valueCell(m, 'item'), 'control_item'));
            testCase.verifyEmpty(covariateOf(m, 'control condition'), ...
                'no control record, so no control covariate');
        end

        function testStimuliDifferingInAnUnreadKeyAreTwoMethods(testCase)
            % INVERTED 2026-10-29 from testDedupIgnoresFieldsTheRecipeDoesNotCarry.
            % [unread stimulus parameters are method parameters] (Jess Haley,
            % 2026-10-27): nCycles, which gratingRecipe does not read, is now
            % an entry on the method, so two gratings that differ only in it
            % are two stimuli, not one.
            a = gratingStim(45, 0.04, 0.5); a.parameters.nCycles = 1;
            b = gratingStim(45, 0.04, 0.5); b.parameters.nCycles = 64;
            pres = presentationBody('pres_ncycles', [1 2], {a, b});
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyEqual(report.distinct_stimuli, 2);
            testCase.verifyEqual(numel(methods), 2);
            testCase.verifyEqual(methodParam(methods{1}, 'temporal cycle count'), 1);
            testCase.verifyEqual(methodParam(methods{2}, 'temporal cycle count'), 64);
            testCase.verifyEqual(ndi.v2.valueCell(m, 'item').item(:)', [0 1]);
        end

        function testAFieldOutsideTheTemplateIsCarriedUnderCarry100(testCase)
            % [unread stimulus parameters are method parameters] (Jess Haley,
            % 2026-10-27): "a field outside the template is carried under
            % carry-100". NDI's stimulus_presentation template holds
            % presentation_order, presentation_time and stimuli{parameters}.
            s = gratingStim(0, 0.04, 0.5);
            s.note = 'left eye';
            pres = presentationBody('pres_x', 1, { s });
            pres.stimulus_presentation.extra = 1;
            bodies = { pres, ...
                responseScalar('resp_1', ndi.document.idOf(pres), 'elem_9'), ...
                docBody('element', 'elem_9', {'subject_id', 'animal_1'}) };
            r = ndi.migrate.internal.bodyResolver(bodies);
            [m, methods, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r);
            testCase.verifyEmpty(m);
            testCase.verifyEmpty(methods);
            testCase.verifyTrue(startsWith(report.reason, '[carry-100]'), report.reason);
            testCase.verifyTrue(any(strcmp(report.unplaced_fields, 'stimuli.note')));
            testCase.verifyTrue(any(strcmp(report.unplaced_fields, 'stimulus_presentation.extra')));
        end

        function testHartleyGeneratorKeysAreTheInlineMethodParameters(testCase)
            % INVERTED 2026-10-30 from
            % testAHartleyGeneratorKeyTheBasisDoesNotReadIsStillCarried.
            % Decided by Jess Haley, 2026-10-30 [Hartley settings on the
            % inline method] (did-schema V_eta_go_forward_class_audit.md,
            % G35): a generator key the SHARED basis does not read (randState,
            % rect, distance, chromhigh, reps, ...) is a parameter of the
            % presentation manipulation's own inline method, so the
            % presentation is no longer carried under carry-080 for it. Run
            % through the real lossless check (LeaveUnplaced defaults true).
            pres = presentationBody('pres_hartley', 1, hartleyGeneratorStim());
            bodies = { pres, ...
                responseScalar('resp_1', ndi.document.idOf(pres), 'elem_9'), ...
                docBody('element', 'elem_9', {'subject_id', 'animal_1'}) };
            r = ndi.migrate.internal.bodyResolver(bodies);
            seq = struct('item_ids', {{'g_a', 'g_b'}}, 'order', [1 2 1]);
            [m, methods, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, seq);
            testCase.verifyEmpty(report.reason);
            testCase.verifyEmpty(report.unplaced_fields);
            testCase.verifyTrue(isItemManipulation(m));
            testCase.verifyEmpty(methods, 'the shared basis is minted by the caller');
            testCase.verifyEqual(depValues(m, 'item_id'), {'g_a', 'g_b'});
            own = struct('method', ndi.v2.blockOf(m, 'interaction', 'method'));
            % [presentation and control method terms] (1) (Jess Haley,
            % 2026-12-11): INVERTED, was 'visual stimulation'
            testCase.verifyEqual(ndi.v2.blockOf(own, 'method', 'term').name, 'presentation of stimulus');
            % the generator spec's keys beyond M, K_absmax, L_absmax, sfmax,
            % contrast and fps: rect, windowShape, distance, chromhigh,
            % chromlow, background, backdrop, reps, randState, and dispprefs'
            % one pair (windowShape carried, below)
            testCase.verifyEqual(report.hartley_own_parameters, 10);
            testCase.verifyEqual(methodParam(own, 'stimulus rectangle'), [-7 -138 793 662]);
            testCase.verifyEqual(methodParam(own, 'viewing distance'), 30);
            testCase.verifyEqual(methodParam(own, 'pattern high color'), [255 255 255]);
            testCase.verifyEqual(methodParam(own, 'pattern low color'), [0 0 0]);
            testCase.verifyEqual(methodParam(own, 'repetition count'), 1);
            testCase.verifyEqual(paramEntry(own, 'repetition count').variable.node, 'EMPTY:0000514');
            % windowShape: carried on the presentation's manipulation (its id
            % is the presentation's), not written as a label, while the term
            % registry in use holds no node for the alignment terms
            % (INVERTED 2026-12-09; carry-201); once it does, code 0 is
            % written as three values ([aperture shape split three ways],
            % [aperture alignment definitions]): Rectangle, screen-aligned,
            % central region not removed
            testCase.verifyEmpty(paramEntry(own, 'window shape'));
            verifyAperture(testCase, report, own, m, 0, 'NCIT:C48347', 'EMPTY:0000566', false);
            testCase.verifyEqual(methodParam(own, 'background duration after stimulus'), 3);
            seed = paramEntry(own, 'Random Seed');
            testCase.verifyNotEmpty(seed, 'randState is the registered Random Seed');
            testCase.verifyEqual(seed.variable.node, 'NCIT:C64220');
            testCase.verifyEqual(seed.numeric(:)', ...
                [0.8301061479240671 0.6704957765200832 0.08449867537860833]);
        end

        function testHartleyInlineMethodSharesNoVariableWithTheBasis(testCase)
            % [method shared plus own] (Jess Haley, 2026-10-22): the shared
            % methods and the inline one share no variable. The basis reads
            % M, K_absmax, L_absmax, fps, contrast and sfmax; none of them,
            % nor any basis variable, is an inline parameter.
            pres = presentationBody('pres_hartley', 1, hartleyGeneratorStim());
            seq = struct('item_ids', {{'g_a', 'g_b'}}, 'order', [1 2 1]);
            m = emit(testCase, pres, seq);
            own = struct('method', ndi.v2.blockOf(m, 'interaction', 'method'));
            for v = {'M', 'K_absmax', 'L_absmax', 'fps', 'frame rate', 'Contrast', ...
                    'sfmax', 'Orientation', 'spatial phase', 'Spatial Frequency', 'Duration'}
                testCase.verifyEmpty(paramEntry(own, v{1}), v{1});
            end
        end

        function testAHartleyStandaloneItemStillCarriesItsGeneratorKeys(testCase)
            % a presentation with no subject is a standalone item, which has
            % no method: the generator keys have no home there, so it stays
            % carried under carry-080
            pres = presentationBody('pres_hartley', 1, hartleyGeneratorStim());
            r = ndi.migrate.internal.bodyResolver({pres});
            seq = struct('item_ids', {{'g_a', 'g_b'}}, 'order', [1 2 1]);
            [m, ~, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, seq);
            testCase.verifyEmpty(m);
            testCase.verifyTrue(report.standalone);
            testCase.verifyTrue(startsWith(report.reason, '[carry-080]'), report.reason);
            testCase.verifyTrue(any(strcmp(report.unplaced_fields, 'parameters.randState')));
        end

        function testASecondValueOfABasisKeyIsStillCarried(testCase)
            % a key the basis reads once, given twice: no home decided
            % ([image raw round trip and single-read keys], G36), carry-080
            stim = hartleyGeneratorStim();
            stim.parameters.contrast = [1 0.5];
            pres = presentationBody('pres_hartley', 1, stim);
            bodies = { pres, ...
                responseScalar('resp_1', ndi.document.idOf(pres), 'elem_9'), ...
                docBody('element', 'elem_9', {'subject_id', 'animal_1'}) };
            r = ndi.migrate.internal.bodyResolver(bodies);
            seq = struct('item_ids', {{'g_a', 'g_b'}}, 'order', [1 2 1]);
            [m, ~, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, seq);
            testCase.verifyEmpty(m);
            testCase.verifyTrue(startsWith(report.reason, '[carry-080]'), report.reason);
            testCase.verifyTrue(any(strcmp(report.unplaced_fields, ...
                'parameters.contrast (more than one value)')));
        end

        % ================= edges ===========================================

        function testTheEntityTheMethodAndTheTimeMarker(testCase)
            pres = presentationBody('pres_req', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            m = emit(testCase, pres);
            testCase.verifyEqual(depValue(m, 'entity_id'), 'animal_1');
            % [presentation and control pairing variables] (Jess Haley,
            % 2026-12-09): INVERTED, was the label 'visual stimulus'
            testCase.verifyEqual(char(ndi.v2.blockOf(m, 'statement', 'variable').node), 'NCIT:C41210');
            testCase.verifyEqual(char(ndi.v2.blockOf(m, 'statement', 'variable').name), 'Stimulus');
            % [presentation and control method terms] (1) (Jess Haley,
            % 2026-12-11): INVERTED, was 'visual stimulation' (also written
            % for a sound): the registered OBI:0000807
            testCase.verifyEqual(ndi.v2.blockOf(m, 'interaction', 'method').term.name, 'presentation of stimulus');
            testCase.verifyEqual(char(ndi.v2.blockOf(m, 'interaction', 'method').term.node), 'OBI:0000807');
            % the time reference is minted by the pass ("during the session");
            % here the manipulation carries the transient marker on its own id
            testCase.verifyEmpty(depValues(m, 'time_reference_id'));
            testCase.verifyEqual(depValue(m, ...
                did2.convert.mintSessionDuring('marker')), 'pres_req');
            testCase.verifyFalse(isfield(ndi.v2.blockStruct(m, 'statement'), 'distributive') ...
                && isequal(ndi.v2.blockOf(m, 'statement', 'distributive'), true), ...
                'a single-animal manipulation is not distributive');
            verifyNoEmptyEdges(testCase, m);
        end

        % ============ [presentation app is software] =======================

        function testTheAppBecomesASoftwareEntityOnSoftwareId(testCase)
            % Decided by Jess Haley, 2026-10-26 [presentation app is software]
            % (rule R1): the v1 `app` block, which this fold used to drop,
            % is a `software` entity (name, NAME@VERSION, url) with a text
            % version assertion, referenced by the manipulation's software_id.
            % 20211116's values.
            pres = withApp(presentationBody('pres_app', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) }));
            [m, ~, report, sw] = emit(testCase, pres);
            % CHANGED 2026-12-11 ([software components are named as their
            % repo calls them], amending [software is the program at its
            % version], Decided by Jess Haley, did-schema
            % did_v2_go_forward_class_audit.md): the component that ran,
            % named as NDI-matlab names it at fa67d45d
            % (+ndi/+app/+stimulus/decoder.m: ndi.app.stimulus.decoder, not
            % v1's 'ndi_app_stimulus_decoder'), then its program (NDI-matlab,
            % from app.url, with the url) and the program's version
            % assertion, then the component "part of" the program; then the
            % OS and the interpreter, each an entity with its version
            % assertion
            testCase.verifyNumElements(sw, 8);
            e = sw{1};
            testCase.verifyEqual(e.document_class.class_name, 'entity');
            testCase.verifyEqual(ndi.v2.blockOf(e, 'entity', 'name'), 'ndi.app.stimulus.decoder');
            testCase.verifyEqual(ndi.v2.blockOf(e, 'entity', 'local_identifier'), ...
                'ndi.app.stimulus.decoder@fa67d45d0d957ce9ab3bb2e272a6799f02333996');
            p = sw{2};
            testCase.verifyEqual(ndi.v2.blockOf(p, 'entity', 'name'), 'NDI-matlab');
            testCase.verifySubstring(jsonencode(ndi.v2.blockOf(p, 'entity', 'global_identifier')), ...
                'https://github.com/VH-lab/NDI-matlab');
            testCase.verifyEqual(sw{3}.document_class.class_name, 'assertion');
            testCase.verifyEqual(depValue(sw{3}, 'entity_id'), ndi.document.idOf(p));
            testCase.verifySubstring(jsonencode(sw{3}), ...
                'fa67d45d0d957ce9ab3bb2e272a6799f02333996');
            testCase.verifyEqual(sw{4}.document_class.class_name, 'directed_relation');
            testCase.verifyEqual(depValue(sw{4}, 'child_id'), ndi.document.idOf(e));
            testCase.verifyEqual(depValue(sw{4}, 'parent_id'), ndi.document.idOf(p));
            testCase.verifySubstring(jsonencode(sw{4}), 'BFO:0000050');
            testCase.verifyEqual(depValue(m, 'software_id'), ndi.document.idOf(e));
            testCase.verifyEqual(report.software_minted, 1);
            testCase.verifyTrue(report.software_referenced);
            testCase.verifyEqual(report.software_unreferenced, 0);
            % INVERTED: the run environment was counted and not written.
            % [run environment on interactions] (Jess Haley, 2026-10-26;
            % did-schema #131) puts operating_system_id / interpreter_id on
            % `interaction`: the app's OS and interpreter are software
            % entities on the manipulation's two edges
            ids = cellfun(@(d) ndi.document.idOf(d), sw, 'UniformOutput', false);
            os = sw{strcmp(ids, depValue(m, 'operating_system_id'))};
            testCase.verifyEqual(ndi.v2.blockOf(os, 'entity', 'local_identifier'), 'MACA64@15.6.1');
            it = sw{strcmp(ids, depValue(m, 'interpreter_id'))};
            testCase.verifyEqual(ndi.v2.blockOf(it, 'entity', 'local_identifier'), 'MATLAB@24.2');
            testCase.verifyEqual(report.run_environment_written, 2);
            testCase.verifyEmpty(report.run_environment_unplaced);
            verifyNoEmptyEdges(testCase, m);
            cache = did2.schema.cache.shared();
            restore = ndi.migrate.internal.termRegistryOff(); %#ok<NASGU>
            for k = 1:numel(sw)
                testCase.verifyWarningFree(@() cache.validateDocument(sw{k}), ...
                    'a software document does not validate');
            end
        end

        function testTheRenamedAppSpellingIsOutsideTheTemplate(testCase)
            % INVERTED 2026-11-02 from testTheRenamedAppSpellingIsReadToo.
            % DID-matlab #351 deleted did2.convert.universalRenames, so a
            % presentation reaches the second pass as raw v1 and its `app`
            % block is NDI's app.json spelling (name, version, url, os,
            % os_version, interpreter, interpreter_version). `app_name` /
            % `app_version` are fields outside that template: the
            % presentation is carried under carry-100 ([rename clashes are
            % malformed], [fields outside the template are malformed], Jess
            % Haley, 2026-11-01 / 2026-10-27). Run through the real lossless
            % check (LeaveUnplaced defaults true).
            pres = presentationBody('pres_app2', 1, { gratingStim(0, 0.04, 0.5) });
            pres.app = struct('app_name', 'ndi_app_stimulus_decoder', ...
                'app_version', 'abc', 'url', '');
            bodies = { pres, ...
                responseScalar('resp_1', ndi.document.idOf(pres), 'elem_9'), ...
                docBody('element', 'elem_9', {'subject_id', 'animal_1'}) };
            r = ndi.migrate.internal.bodyResolver(bodies);
            [m, ~, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r);
            testCase.verifyEmpty(m);
            testCase.verifyTrue(startsWith(report.reason, '[carry-100]'), report.reason);
            testCase.verifyTrue(any(strcmp(report.unplaced_fields, 'app.app_name')));
            testCase.verifyTrue(any(strcmp(report.unplaced_fields, 'app.app_version')));
            % the same block in NDI's spelling is converted, its software minted
            pres.app = struct('name', 'ndi_app_stimulus_decoder', ...
                'version', 'abc', 'url', '');
            [m, ~, ~, sw] = emit(testCase, pres);
            testCase.verifyEqual(ndi.v2.blockOf(sw{1}, 'entity', 'local_identifier'), 'ndi_app_stimulus_decoder@abc');
            testCase.verifyEqual(depValue(m, 'software_id'), ndi.document.idOf(sw{1}));
        end

        function testNoAppGivesNoSoftware(testCase)
            pres = presentationBody('pres_noapp', 1, { gratingStim(0, 0.04, 0.5) });
            [m, ~, report, sw] = emit(testCase, pres);
            testCase.verifyEmpty(sw);
            testCase.verifyEmpty(depValues(m, 'software_id'));
            testCase.verifyEqual(report.software_minted, 0);
            testCase.verifyFalse(report.software_referenced);
            % a nameless app block names no program: no software_id; its OS
            % is still the run's, on operating_system_id
            pres.app = struct('name', '', 'version', '1', 'os', 'MACA64');
            [m, ~, report, sw] = emit(testCase, pres);
            testCase.verifyNumElements(sw, 1, 'the OS entity (no version stated)');
            testCase.verifyEmpty(depValues(m, 'software_id'));
            testCase.verifyEqual(depValue(m, 'operating_system_id'), ndi.document.idOf(sw{1}));
            testCase.verifyEqual(report.run_environment_written, 1);
            % an interpreter version with no interpreter names nothing
            pres.app = struct('name', '', 'interpreter_version', '24.2');
            [m, ~, report] = emit(testCase, pres);
            testCase.verifyEmpty(depValues(m, 'interpreter_id'));
            testCase.verifyEqual(report.run_environment_unplaced, {'app.interpreter_version'});
        end

        function testAStandaloneItemsSoftwareIsMintedUnreferenced(testCase)
            % an item has no software_id edge
            pres = withApp(presentationBody('pres_sa', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) }));
            r = ndi.migrate.internal.bodyResolver({pres});
            [d, ~, report, sw] = ndi.migrate.internal.stimulusPresentationToItem( ...
                pres, r, [], 'LeaveUnplaced', false);
            testCase.verifyTrue(report.standalone);
            testCase.verifyEmpty(depValues(d, 'software_id'));
            % CHANGED 2026-12-11 ([software components are named as their
            % repo calls them], Decided by Jess Haley, did-schema
            % did_v2_go_forward_class_audit.md; built in e1985edf8): was 2,
            % the program and its version assertion; now the component, its
            % program, the program's version assertion and the "part of"
            % relation (testTheAppBecomesASoftwareEntityOnSoftwareId)
            testCase.verifyNumElements(sw, 4, 'the component and its program only; no OS / interpreter edges');
            testCase.verifyFalse(report.software_referenced);
            testCase.verifyEqual(report.software_unreferenced, 1);
            testCase.verifyEqual(report.run_environment_unplaced, ...
                {'app.os', 'app.os_version', 'app.interpreter', 'app.interpreter_version'});
        end

        function testTheStimulatorBecomesInstrumentIdAndIsOmittedWhenAbsent(testCase)
            pres = presentationBody('pres_instr', 1, { gratingStim(0, 0.04, 0.5) });
            m = emit(testCase, pres);
            testCase.verifyEqual(depValue(m, 'instrument_id'), ...
                '4126943ebaa51186_40d4b41387c4b1a3');
            pres.depends_on = struct('name', {}, 'value', {});
            [m2, ~, report] = emit(testCase, pres);
            testCase.verifyEmpty(depValue(m2, 'instrument_id'));
            testCase.verifyFalse(report.instrument_resolved);
            verifyNoEmptyEdges(testCase, m2);
        end

        function testThePresentationNamesTheRigThatRecordedItsLog(testCase)
            % VH-Lab/DID-matlab#741: NDI's second pass sets the
            % presentation manipulation's `acquisition_system_id` to the rig
            % (its device entity) that recorded the stimulus log, when the
            % caller knows it ('AcquisitionSystemId'; ndi.migrate.local
            % finds it through the presentation's epoch and its daq system)
            pres = presentationBody('pres_rig', 1, { gratingStim(0, 0.04, 0.5) });
            [m, ~, report] = emit(testCase, pres, [], 'AcquisitionSystemId', 'rig_device_1');
            testCase.assertTrue(isItemManipulation(m), 'the presentation did not fold');
            testCase.verifyEqual(depValue(m, 'acquisition_system_id'), 'rig_device_1');
            testCase.verifyEqual(report.acquisition_system_id, 'rig_device_1');
            testCase.verifyEqual(depValue(m, 'instrument_id'), ...
                '4126943ebaa51186_40d4b41387c4b1a3', 'the rig is beside the stimulator, not in its place');
            % no rig known: no edge, and no empty one
            [m2, ~, report2] = emit(testCase, pres);
            testCase.verifyEmpty(depValue(m2, 'acquisition_system_id'));
            testCase.verifyEmpty(report2.acquisition_system_id);
            verifyNoEmptyEdges(testCase, m2);
        end

        function testAnIncompleteBaseIsRefusedRatherThanQuarantined(testCase)
            pres = presentationBody('pres_nodate', 1, { gratingStim(0, 0.04, 0.5) });
            pres.base.datestamp = '';
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyEmpty(m);
            testCase.verifyEmpty(methods);
            testCase.verifyNotEmpty(report.reason);
        end

        % ================= timing ==========================================

        function testInlineTimingIsOnsetAndOffsetTimeCovariates(testCase)
            % The deprecated inline form (decoder.m:154 "old way"): with every
            % trial timed, the onsets are the `onset time` covariate and the
            % ends the `offset time` covariate along the presentation
            % dimension (data_body plan AMENDMENT 6, Decided by Jess Haley,
            % 2026-10-22 [onset time]). No body: the values are inline.
            pres = presentationBody('pres_timed', [1 2 1], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            pres.stimulus_presentation.presentation_time = ...
                [trialTime(0, 4) trialTime(5, 9) trialTime(10, 14)];
            [m, ~, report] = emit(testCase, pres);
            testCase.verifyEqual(report.trials_with_timing, 3);
            d = dimensionsOf(m);
            testCase.verifyNumElements(d, 1);
            testCase.verifyEqual(double(d{1}.n), 3);
            on = covariateOf(m, 'onset time');
            testCase.verifyEqual(double(on.along(:)'), 0);
            testCase.verifyEqual(on.numeric(:)', [0 5 10]);
            testCase.verifyEqual(termName(on.unit), 'second');
            off = covariateOf(m, 'offset time');
            testCase.verifyEqual(double(off.along(:)'), 0);
            testCase.verifyEqual(off.numeric(:)', [4 9 14]);
            testCase.verifyFalse(isfield(ndi.v2.valueCell(m, 'item'), 'offset'), ...
                'item.value.offset is gone (AMENDMENT 6)');
        end

        function testTimesComeFromPresentationTimeBin(testCase)
            % Decided by Jess Haley, 2026-10-22 [presentation times from the
            % file]: the onsets and offsets are read from the v1
            % presentation_time.bin, written here by the v1 writer's own
            % function (ndi.database.fun.write_presentation_time_structure,
            % as +ndi/+app/+stimulus/decoder.m calls it), and the file stays
            % attached as the raw source.
            pres = presentationBody('pres_bin', [1 2 1], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            f = writePresentationTimeFile(testCase, [10.5 12.5 14.5], [11.5 13.5 15.5]);
            [m, ~, report] = emit(testCase, pres, [], 'PresentationTimeFile', f);
            testCase.verifyEqual(report.timing_source, 'presentation_time.bin');
            testCase.verifyEqual(report.timing_file, 'read');
            testCase.verifyEqual(report.timing_file_entries, 3);
            testCase.verifyEqual(report.timing_clocktype, 'dev_local_time');
            testCase.verifyEqual(report.trials_with_timing, 3);
            on = covariateOf(m, 'onset time');
            testCase.verifyEqual(char(on.variable.node), 'EMPTY:0000368');
            testCase.verifyEqual(double(on.along(:)'), 0);
            testCase.verifyEqual(on.numeric(:)', [10.5 12.5 14.5]);
            testCase.verifyEqual(termName(on.unit), 'second');
            off = covariateOf(m, 'offset time');
            testCase.verifyEqual(char(off.variable.node), 'EMPTY:0000369');
            testCase.verifyEqual(off.numeric(:)', [11.5 13.5 15.5]);
            % [presentation setup and events placed] (Jess Haley, 2026-12-11):
            % this file's stimopen / stimclose are 0.5 s before and after the
            % onset and offset, so they are the setup start and shutdown end
            % covariates; its stimevents (channel 1 at each onset, channel 2
            % at each offset) are planned as the stimulator's observations,
            % and until ndi.migrate.local writes them the file stays attached
            % (INVERTED: "the raw source stays attached" whatever it held)
            testCase.verifyEqual(report.setup_shutdown, 'written');
            testCase.verifyEqual(covariateOf(m, 'setup start time').numeric(:)', [10 12 14]);
            testCase.verifyEqual(covariateOf(m, 'shutdown end time').numeric(:)', [12 14 16]);
            testCase.verifyEqual(termName(covariateOf(m, 'setup start time').unit), 'second');
            ev = report.stimulus_events;
            testCase.verifyEqual([ev.channel], [1 2]);
            testCase.verifyEqual({ev.variable}, {'display frame time', 'display refresh time'});
            testCase.verifyEqual(ev(1).times, [10.5 12.5 14.5]);
            testCase.verifyEqual(ev(1).trials, [0 1 2], 'the 0-based trial of each event');
            testCase.verifyEqual(ev(2).times, [11.5 13.5 15.5]);
            testCase.verifyTrue(report.timing_file_decoded);
            testCase.verifyFalse(report.timing_file_dropped);
            testCase.verifyEqual(m.files, pres.files);
            testCase.verifyEqual(report.files_attached, 1);
        end

        function testAFileWithNothingBeyondItsTimesIsDropped(testCase)
            % Decided by Jess Haley, 2026-12-11 [presentation file decoded]:
            % "the v1 binary is no longer carried on `manipulation` or
            % `item`" once its fields are statements. Here stimopen and
            % stimclose equal each onset and offset ("no information about
            % stimulus setup or shutdown", [presentation setup and events
            % placed] (a): no covariate) and no trial has stimevents, so
            % every field is a statement and the file is dropped.
            pres = presentationBody('pres_bin_plain', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            pt = struct('clocktype', {'dev_local_time', 'dev_local_time'}, ...
                'stimopen', {1, 3}, 'onset', {1, 3}, 'offset', {2, 4}, ...
                'stimclose', {2, 4}, 'stimevents', {zeros(0, 2), zeros(0, 2)});
            f = [tempname '_presentation_time.bin'];
            ndi.database.fun.write_presentation_time_structure(f, pt);
            testCase.addTeardown(@() deleteIfThere(f));
            [m, ~, report] = emit(testCase, pres, [], 'PresentationTimeFile', f);
            testCase.verifyEqual(report.setup_shutdown, ...
                'equal to the onsets and offsets: none recorded');
            testCase.verifyEmpty(covariateOf(m, 'setup start time'));
            testCase.verifyEmpty(covariateOf(m, 'shutdown end time'));
            testCase.verifyEqual(report.stimulus_events_status, 'none in the source');
            testCase.verifyTrue(report.timing_file_decoded);
            testCase.verifyTrue(report.timing_file_dropped);
            testCase.verifyFalse(isfield(m, 'files'), 'presentation_time.bin is still attached');
            testCase.verifyEqual(report.files_attached, 0);
        end

        function testEventsOnAnotherChannelKeepTheFile(testCase)
            % [terms owed by today's decisions] names channel 1 (display frame
            % time) and channel 2 (display refresh time) only: an event on
            % channel 3 has no variable, so no event is planned, nothing is
            % lost, and the file stays attached
            pres = presentationBody('pres_bin_ch3', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            pt = struct('clocktype', {'dev_local_time', 'dev_local_time'}, ...
                'stimopen', {1, 3}, 'onset', {1, 3}, 'offset', {2, 4}, ...
                'stimclose', {2, 4}, 'stimevents', {[1.5 3], zeros(0, 2)});
            f = [tempname '_presentation_time.bin'];
            ndi.database.fun.write_presentation_time_structure(f, pt);
            testCase.addTeardown(@() deleteIfThere(f));
            [m, ~, report] = emit(testCase, pres, [], 'PresentationTimeFile', f);
            testCase.verifyEmpty(report.stimulus_events);
            testCase.verifySubstring(report.stimulus_events_status, 'not placed');
            testCase.verifyFalse(report.timing_file_decoded);
            testCase.verifyEqual(m.files, pres.files);
        end

        function testTheFileWinsOverTheInlineBlock(testCase)
            pres = presentationBody('pres_both', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            pres.stimulus_presentation.presentation_time = [trialTime(0, 4) trialTime(5, 9)];
            f = writePresentationTimeFile(testCase, [100 200], [101 201]);
            [m, ~, report] = emit(testCase, pres, [], 'PresentationTimeFile', f);
            testCase.verifyEqual(report.timing_source, 'presentation_time.bin');
            on = covariateOf(m, 'onset time');
            testCase.verifyEqual(on.numeric(:)', [100 200]);
        end

        function testAFileOfTheWrongLengthFallsBackToInline(testCase)
            pres = presentationBody('pres_short', [1 2 1], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            pres.stimulus_presentation.presentation_time = ...
                [trialTime(0, 4) trialTime(5, 9) trialTime(10, 14)];
            f = writePresentationTimeFile(testCase, [100 200], [101 201]);
            [m, ~, report] = emit(testCase, pres, [], 'PresentationTimeFile', f);
            testCase.verifyEqual(report.timing_file, '2 entr(ies) for 3 trial(s)');
            testCase.verifyEqual(report.timing_source, 'inline (deprecated writer form)');
            on = covariateOf(m, 'onset time');
            testCase.verifyEqual(on.numeric(:)', [0 5 10]);
        end

        function testAFileThatIsNotHereGivesNoTimesButStaysAttached(testCase)
            pres = presentationBody('pres_gone', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            [m, ~, report] = emit(testCase, pres, [], 'PresentationTimeFile', ...
                fullfile(tempname, 'presentation_time.bin'));
            testCase.verifyEqual(report.timing_file, 'not on this computer');
            testCase.verifyEqual(report.timing_source, 'none');
            testCase.verifyEmpty(covariateOf(m, 'onset time'));
            testCase.verifyEmpty(covariateOf(m, 'offset time'));
            testCase.verifyEqual(m.files, pres.files, 'still the raw source');
            % and with no path at all, the caller's status is reported
            [~, ~, r2] = emit(testCase, pres, [], 'PresentationTimeFileStatus', ...
                'not on this computer');
            testCase.verifyEqual(r2.timing_file, 'not on this computer');
            [~, ~, r3] = emit(testCase, pres);
            testCase.verifyEqual(r3.timing_file, 'declared, not located');
        end

        function testAPresentationFileNotAvailableIsReportedById(testCase)
            % Decided by Jess Haley, 2026-12-11 [unreadable presentation
            % file stays attached; term check after nodes] (1): a
            % presentation_time.bin that cannot be read where migration
            % runs (not on this computer, or unreadable) leaves the
            % presentation migrated from its JSON with the file still
            % attached, and the run's migration report lists it by id as
            % "presentation file not available"; a file that was read is
            % not listed
            testCase.assumeFalse(isempty(which('did2.convert.migrationReport')), ...
                'did2.convert.migrationReport (DID-matlab V2) is not on the path');
            did2.convert.migrationReport('begin');
            testCase.addTeardown(@() did2.convert.migrationReport('end'));
            stims = { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) };
            census = struct('file_not_available', 0, 'file_not_available_ids', {{}});
            % not on this computer
            gone = presentationBody('pres_gone', [1 2], stims);
            [mg, ~, rg] = emit(testCase, gone, [], 'PresentationTimeFile', ...
                fullfile(tempname, 'presentation_time.bin'));
            census = ndi.migrate.internal.presentationFileNotAvailable(census, rg, mg, 'pres_gone');
            % declared but not located (no path given), and unreadable (the
            % status the fold gives when NDI's reader throws: set here, since
            % the reader reads any bytes it is given without throwing)
            here = presentationBody('pres_nowhere', [1 2], stims);
            [mn, ~, rn] = emit(testCase, here);
            testCase.assertEqual(rn.timing_file, 'declared, not located');
            census = ndi.migrate.internal.presentationFileNotAvailable(census, rn, mn, 'pres_nowhere');
            junk = presentationBody('pres_junk', [1 2], stims);
            [mj, ~, rj] = emit(testCase, junk, [], 'PresentationTimeFile', ...
                fullfile(tempname, 'presentation_time.bin'));
            rj.timing_file = 'unreadable: Invalid file identifier.';
            census = ndi.migrate.internal.presentationFileNotAvailable(census, rj, mj, 'pres_junk');
            % read, but of the wrong length: the file was read, so it is not
            % "not available" (it falls back as before)
            short = presentationBody('pres_short', [1 2], stims);
            fs = writePresentationTimeFile(testCase, 100, 101);
            [ms, ~, rs] = emit(testCase, short, [], 'PresentationTimeFile', fs);
            testCase.assertEqual(rs.timing_file, '1 entr(ies) for 2 trial(s)');
            census = ndi.migrate.internal.presentationFileNotAvailable(census, rs, ms, 'pres_short');
            % read: not listed
            read = presentationBody('pres_read', [1 2], stims);
            f = writePresentationTimeFile(testCase, [100 200], [101 201]);
            [mr, ~, rr] = emit(testCase, read, [], 'PresentationTimeFile', f);
            testCase.assertEqual(rr.timing_file, 'read');
            census = ndi.migrate.internal.presentationFileNotAvailable(census, rr, mr, 'pres_read');

            ids = {char(did2.document.idOf(mg)), char(did2.document.idOf(mn)), ...
                char(did2.document.idOf(mj))};
            fprintf('  presentations: 5 folded; file not available: %d (%s)\n', ...
                census.file_not_available, strjoin(census.file_not_available_ids, ', '));
            testCase.verifyEqual(census.file_not_available, 3);
            testCase.verifyEqual(census.file_not_available_ids, ids);
            testCase.verifyEqual(mg.files, gone.files, 'the file stays attached');
            testCase.verifyEqual(mn.files, here.files, 'the file stays attached');
            R = did2.convert.migrationReport('collect', {mg, mn, mj, ms, mr});
            nf = R.inputs_not_found;
            testCase.verifyEqual(sort({nf.document_id}), sort(ids), ...
                'each presentation whose file could not be read is listed by id, and only those');
            testCase.verifyEqual(unique({nf.reason}), {'presentation file not available'});
            testCase.verifyEqual(unique({nf.input}), {'presentation_time.bin'});
        end

        function testNaNOffsetsInTheFileWriteOnsetsOnly(testCase)
            pres = presentationBody('pres_nanoff', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            f = writePresentationTimeFile(testCase, [1 2], [1.5 NaN]);
            [m, ~, report] = emit(testCase, pres, [], 'PresentationTimeFile', f);
            testCase.verifyEqual(report.timing_source, 'presentation_time.bin');
            testCase.verifyEqual(covariateOf(m, 'onset time').numeric(:)', [1 2]);
            testCase.verifyEmpty(covariateOf(m, 'offset time'));
        end

        function testANaNOnsetInTheFileIsNotUsed(testCase)
            pres = presentationBody('pres_nanon', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            f = writePresentationTimeFile(testCase, [NaN 2], [1.5 2.5]);
            [m, ~, report] = emit(testCase, pres, [], 'PresentationTimeFile', f);
            testCase.verifyEqual(report.timing_file, 'an onset is not a finite number');
            testCase.verifyEqual(report.timing_source, 'none');
            testCase.verifyEmpty(covariateOf(m, 'onset time'));
        end

        function testTheFileIsNotReadOnAFrameSequence(testCase)
            % On the SEQUENCE path the dimension is frames, not trials: the
            % per-trial file times do not index it.
            pres = presentationBody('pres_hartley', 1, hartleyGeneratorStim());
            seq = struct('item_ids', {{'g_a', 'g_b'}}, 'order', [1 2 1], ...
                'frame_times', [0 0.1 0.2], 'duration', 0.1);
            f = writePresentationTimeFile(testCase, 5, 6);
            [m, ~, report] = emit(testCase, pres, seq, 'PresentationTimeFile', f);
            testCase.verifyEqual(report.timing_file, 'not used: the dimension is frames');
            testCase.verifyEqual(report.timing_source, 'frameTimes (hartley_calc)');
            testCase.verifyEqual(covariateOf(m, 'onset time').numeric(:)', ...
                [0 0.1 0.2], 'AbsTol', 1e-12);
            testCase.verifyEqual(m.files, pres.files, 'the file stays attached');
        end

        function testPartialTimingWritesNoTimeCovariates(testCase)
            pres = presentationBody('pres_partial', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            half = trialTime(5, 9);
            half.offset = [];
            pres.stimulus_presentation.presentation_time = [trialTime(0, 4) half];
            [m, ~, report] = emit(testCase, pres);
            testCase.verifyEmpty(covariateOf(m, 'onset time'));
            testCase.verifyEmpty(covariateOf(m, 'offset time'));
            testCase.verifyNumElements(dimensionsOf(m), 1, ...
                'the presentation dimension is there with or without times');
            testCase.verifyFalse(isfield(ndi.v2.valueCell(m, 'item'), 'offset'));
            testCase.verifyEqual(report.trials_with_timing, 1);
        end

        % ============ inline timing fields not placed (reported) =============

        function testInlineTimingFieldsTheFoldDoesNotWriteAreReported(testCase)
            % The deprecated inline presentation_time (decoder.m's old way)
            % holds stimopen, stimclose, stimevents and clocktype beside onset
            % and offset. INVERTED 2026-12-11 (VH-Lab/NDI-matlab#1400;
            % [presentation setup and events placed], Jess Haley): they were
            % all reported not placed. Now stimopen / stimclose equal to the
            % onsets and offsets record no setup or shutdown (placed), the one
            % clocktype is the presentation's clock (placed), and only what
            % still has no home is REPORTED: here trial 2's stimevents [6 7],
            % one (time, channel) pair on channel 7, which no decided
            % variable names (INLINE TIMING FIELDS NOT PLACED in
            % stimulusPresentationToItem's help).
            pres = presentationBody('pres_inline_extra', [1 2 1], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            t = [trialTime(0, 4) trialTime(5, 9) trialTime(10, 14)];
            t(2).stimevents = [6 7];   % one trial with stimulus events
            pres.stimulus_presentation.presentation_time = t;
            [m, ~, report] = emit(testCase, pres);
            testCase.verifyEqual(report.timing_source, 'inline (deprecated writer form)');
            testCase.verifyEqual(covariateOf(m, 'onset time').numeric(:)', [0 5 10]);
            testCase.verifyEqual(report.setup_shutdown, ...
                'equal to the onsets and offsets: none recorded');
            testCase.verifyEqual(report.timing_clocktype, 'dev_local_time');
            nt = report.inline_timing_not_placed;
            fprintf('  inline fields not placed: %s\n', strjoin(arrayfun(@(e) ...
                sprintf('%s (%d)', e.field, e.trials), nt, 'UniformOutput', false), ', '));
            testCase.verifyEqual({nt.field}, {'presentation_time.stimevents'}, ...
                'the inline fields the fold writes nowhere are not all reported');
            testCase.verifyEqual(nt(1).trials, 1, 'stimevents is given by one trial only');
        end

        function testInlineSetupShutdownAndEventsArePlaced(testCase)
            % VH-Lab/NDI-matlab#1400 and [presentation setup and events
            % placed] (Jess Haley, 2026-12-11): the inline form is decoded as
            % the file is. Setup 0.5 s before each onset and shutdown 0.5 s
            % after each offset are the two covariates; the events (channel
            % 1, channel 2) are planned per channel with their trial; nothing
            % is reported not placed.
            pres = presentationBody('pres_inline_full', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            t = [trialTime(1, 2) trialTime(5, 6)];
            t(1).stimopen = 0.5; t(1).stimclose = 2.5; t(1).stimevents = [1 1; 1.1 2; 1.2 2];
            t(2).stimopen = 4.5; t(2).stimclose = 6.5; t(2).stimevents = [5 1];
            pres.stimulus_presentation.presentation_time = t;
            [m, ~, report] = emit(testCase, pres);
            testCase.verifyEqual(report.setup_shutdown, 'written');
            testCase.verifyEqual(covariateOf(m, 'setup start time').numeric(:)', [0.5 4.5]);
            testCase.verifyEqual(covariateOf(m, 'shutdown end time').numeric(:)', [2.5 6.5]);
            ev = report.stimulus_events;
            testCase.verifyEqual([ev.channel], [1 2]);
            testCase.verifyEqual(ev(1).times, [1 5]);
            testCase.verifyEqual(ev(1).trials, [0 1]);
            testCase.verifyEqual(ev(2).times, [1.1 1.2]);
            testCase.verifyEqual(ev(2).trials, [0 0]);
            testCase.verifyEmpty(report.inline_timing_not_placed);
        end

        function testASetupTimeThatIsNotANumberIsNotWritten(testCase)
            % a stimopen that is NaN where the onset is a number: no
            % covariate can hold it, so neither is written and the file
            % (here the inline field) keeps it, reported
            pres = presentationBody('pres_inline_nan', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            t = [trialTime(1, 2) trialTime(5, 6)];
            t(1).stimopen = NaN;
            pres.stimulus_presentation.presentation_time = t;
            [m, ~, report] = emit(testCase, pres);
            testCase.verifySubstring(report.setup_shutdown, 'not placed');
            testCase.verifyEmpty(covariateOf(m, 'setup start time'));
            testCase.verifyTrue(any(strcmp({report.inline_timing_not_placed.field}, ...
                'presentation_time.stimopen')));
        end

        function testWithTheFileTheWholeInlineBlockIsReportedNotPlaced(testCase)
            % presentation_time.bin is the timing source: no inline field is
            % written, onset and offset included, so all are reported
            pres = presentationBody('pres_inline_file', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            pres.stimulus_presentation.presentation_time = [trialTime(0, 4) trialTime(5, 9)];
            f = writePresentationTimeFile(testCase, [100 200], [101 201]);
            [~, ~, report] = emit(testCase, pres, [], 'PresentationTimeFile', f);
            testCase.verifyEqual(report.timing_source, 'presentation_time.bin');
            testCase.verifyEqual(sort({report.inline_timing_not_placed.field}), ...
                sort({'presentation_time.clocktype', 'presentation_time.stimopen', ...
                'presentation_time.onset', 'presentation_time.offset', ...
                'presentation_time.stimclose'}));
        end

        function testNoInlineBlockReportsNoInlineField(testCase)
            % the real-shaped document (no inline block): nothing to report
            pres = presentationBody('pres_no_inline', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            [~, ~, report] = emit(testCase, pres);
            testCase.verifyTrue(isfield(report, 'inline_timing_not_placed'), ...
                'the report has no inline_timing_not_placed list');
            testCase.verifyEmpty(report.inline_timing_not_placed);
        end

        % ================= the grating guard ===============================

        function testHartleyWithoutEnumerationIsOneHartleyStimulusMethod(testCase)
            % Decided by Jess Haley, 2026-10-22 [Hartley without enumeration]:
            % no hartley_calc -> one method, term "Hartley stimulus", its raw v1
            % parameters kept (nothing mapped to zeros, nothing refused), and
            % the presentation's notes says the gratings are not listed.
            % INVERTED 2026-12-09: M and K_absmax were pinned as label
            % entries; [stimulus parameter terms batch 2] V4 and [stimulus
            % parameters by a closed mapping] carry them (carry-201).
            % the kind here has no registered kind term; this test is of its
            % recipe, so the T19 check is off ([unreadable presentation file
            % stays attached; term check after nodes] (2): once it is on, an
            % unregistered kind is refused, which
            % testWithTheStimulusTermCheckOnAnUnregisteredKindIsRefused covers)
            prev = ndi.migrate.internal.stimulusTermCheck('-force', false);
            testCase.addTeardown(@() ndi.migrate.internal.stimulusTermCheck('-force', prev));
            pres = presentationBody('pres_hartley', 1, hartleyGeneratorStim());
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyTrue(isItemManipulation(m));
            testCase.verifyEmpty(report.reason);
            testCase.verifyEqual(report.stimulus_kinds.hartleystim, 1);
            testCase.verifyTrue(report.hartley_without_enumeration);
            testCase.verifyEqual(numel(methods), 1);
            testCase.verifyEqual(ndi.v2.blockOf(methods{1}, 'method', 'term').name, 'Hartley stimulus');
            testCase.verifyEmpty(paramEntry(methods{1}, 'M'));
            testCase.verifyEqual(carriedValue(report, methods{1}, 'M'), 200);
            testCase.verifyEqual(carriedValue(report, methods{1}, 'K_absmax'), 20);
            testCase.verifySubstring(ndi.v2.blockOf(m, 'statement', 'notes'), 'not listed in the source');
            testCase.verifyFalse(isfield(methods{1}, 'notes') ...
                || (ndi.v2.hasBlock(methods{1}, 'method') && isfield(ndi.v2.blockStruct(methods{1}, 'method'), 'notes')), ...
                'the method document carries no note');
        end

        function testASquareGratingIsImageType1AndFolds(testCase)
            sq = gratingStim(90, 0.1, 2);
            sq.parameters.imageType = 1;
            pres = presentationBody('pres_square', [1 2], { sq, blankStim() });
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyNotEmpty(m);
            testCase.verifyEqual(numel(methods), 2);
            testCase.verifyEqual(report.stimulus_kinds.grating, 1);
            % [one grating kind] (Jess Haley, 2026-12-11): the term was
            % 'drifting square-wave grating'; the waveform is the parameter
            testCase.verifyEqual(ndi.v2.blockOf(methods{1}, 'method', 'term').name, 'grating');
            testCase.verifyEqual(methodParam(methods{1}, 'spatial waveform'), 'square wave');
        end

        % ================= every kind is a method ==========================
        % Decided by Jess Haley, 2026-10-21 [non-grating stimuli as methods]
        % (V_eta_method_plan.md): a non-grating visual stimulus migrates the
        % same way as a grating -- one `method` per distinct stimulus, its term
        % naming the kind, every v1 parameter an entry. No new class.

        function testPeriodicstimImageType0BarsFoldAsFlashedBarMethods(testCase)
            % Decided by Jess Haley, 2026-10-22 [flashed bar]: imageType 0 in a
            % narrow oriented rectangle (7 px here) is a "flashed bar".
            pres = presentationBody('pres_bars', [1 2 3 1], ...
                { barStim(-196), barStim(-189), blankStim() });
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyTrue(isItemManipulation(m));
            testCase.verifyEmpty(report.reason);
            testCase.verifyEqual(report.stimulus_kinds.periodicstim_bars, 2);
            testCase.verifyEqual(report.non_grating_stimuli, 2);
            testCase.verifyEqual(numel(methods), 3);
            testCase.verifyEqual(methods{1}.document_class.class_name, 'method');
            testCase.verifyEqual(ndi.v2.blockOf(methods{1}, 'method', 'term').name, 'flashed bar');
            testCase.verifyEqual(ndi.v2.blockOf(methods{1}, 'method', 'term').node, 'EMPTY:0000366');
            testCase.verifyEqual(report.flashed_bars, 2);
            testCase.verifyEqual(report.uniform_fields_kept, 0);
            % lineoffset and windowShape are carried, each on its own method,
            % while the term registry in use holds no node for their terms
            % (INVERTED 2026-12-09: the labels 'line offset' and 'window
            % shape' were pinned; carry-201); once it does, lineoffset is
            % written in pixels ([offset terms minted and color range unit],
            % EMPTY:0000569) and windowShape as three values (below)
            testCase.verifyEmpty(paramEntry(methods{1}, 'line offset'));
            if minted('line stimulus offset from receptive field center')
                lo = 'line stimulus offset from receptive field center';
                testCase.verifyEqual(methodParam(methods{1}, lo), -196);
                testCase.verifyEqual(methodParam(methods{2}, lo), -189);
                testCase.verifyEqual(paramEntry(methods{1}, lo).variable.node, 'EMPTY:0000569');
                testCase.verifyEmpty(carriedValue(report, methods{1}, 'lineoffset'));
            else
                testCase.verifyEqual(carriedValue(report, methods{1}, 'lineoffset'), -196);
                testCase.verifyEqual(carriedValue(report, methods{2}, 'lineoffset'), -189);
            end
            testCase.verifyEqual(methodParam(methods{1}, 'spatial waveform'), 'Uniform');
            testCase.verifyEqual(ndi.v2.blockOf(paramEntry(methods{1}, 'spatial waveform'), 'term', 'node'), 'NCIT:C73944');
            testCase.verifyEqual(methodParam(methods{1}, 'Ordinal Position'), 1);
            % windowShape 2: Rectangle, orientation-aligned, central region
            % not removed ([aperture shape split three ways], [aperture
            % alignment definitions]), or carried (above)
            verifyAperture(testCase, report, methods{1}, methods{1}, 2, ...
                'NCIT:C48347', 'EMPTY:0000567', false);
            testCase.verifyEqual(methodParam(methods{1}, 'stimulus rectangle'), ...
                [-57 336 743 343]);
            testCase.verifyEqual(ndi.v2.blockOf(methods{3}, 'method', 'term').name, 'blank screen');
            testCase.verifyEqual(ndi.v2.valueCell(m, 'item').item(:)', [0 1 2 0]);
            testCase.verifyFalse(isfield(ndi.v2.valueCell(m, 'item'), 'control_item'));
            testCase.verifyEmpty(covariateOf(m, 'control condition'), ...
                'a blank is not a control without a v1 control record');
        end

        function testAWideImageType0FieldKeepsUniformLuminanceAndIsCounted(testCase)
            % [flashed bar]: short side > 50 px is not a bar
            % the kind here has no registered kind term; this test is of its
            % recipe, so the T19 check is off ([unreadable presentation file
            % stays attached; term check after nodes] (2): once it is on, an
            % unregistered kind is refused, which
            % testWithTheStimulusTermCheckOnAnUnregisteredKindIsRefused covers)
            prev = ndi.migrate.internal.stimulusTermCheck('-force', false);
            testCase.addTeardown(@() ndi.migrate.internal.stimulusTermCheck('-force', prev));
            wide = barStim(-196);
            wide.parameters.rect = [0 0 800 600];
            pres = presentationBody('pres_field', [1 2], { wide, blankStim() });
            [~, methods, report] = emit(testCase, pres);
            testCase.verifyEqual(ndi.v2.blockOf(methods{1}, 'method', 'term').name, 'uniform luminance field');
            testCase.verifyEqual(report.uniform_fields_kept, 1);
            testCase.verifyEqual(report.flashed_bars, 0);
        end

        function testAShapeMoviePresentationCarriesTheNote(testCase)
            % Decided by Jess Haley, 2026-10-22 [shape movie note]: the
            % presentation's statement.notes; the method carries none
            pres = presentationBody('pres_shape', [1 2], ...
                { shapeMovieStim('angle', 0), blankStim() });
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyTrue(report.shape_movie_note);
            testCase.verifyEqual(ndi.v2.blockOf(m, 'statement', 'notes'), ['The shape movies in this ' ...
                'presentation are recorded by their settings only (NewStim ' ...
                'shapemoviestim SMSparams); the shapes drawn on each frame ' ...
                '(nframemovies) are not in the v1 record.']);
            testCase.verifyFalse(isfield(ndi.v2.blockStruct(methods{1}, 'method'), 'notes'));
            % and a presentation without one has no note
            [m2, ~, report2] = emit(testCase, presentationBody('pres_g', [1 2], ...
                { gratingStim(0, 0.04, 0.5), blankStim() }));
            testCase.verifyFalse(report2.shape_movie_note);
            testCase.verifyTrue(~isfield(ndi.v2.blockStruct(m2, 'statement'), 'notes') || isempty(ndi.v2.blockOf(m2, 'statement', 'notes')));
        end

        function testStochasticGridNoiseFoldsAsDenseNoiseMethods(testCase)
            pres = presentationBody('pres_noise', [1 2 3 1], ...
                { noiseStim(1), noiseStim(2), noiseStim(3) });
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyTrue(isItemManipulation(m));
            testCase.verifyEmpty(report.reason);
            testCase.verifyEqual(report.stimulus_kinds.stochasticgridstim, 3);
            testCase.verifyEqual(numel(methods), 3, 'only randState differs: 3 distinct');
            d = methods{1};
            testCase.verifyEqual(ndi.v2.blockOf(d, 'method', 'term').name, 'dense noise');
            testCase.verifyEqual(methodParam(d, 'grid color set'), [0 0 0; 255 255 255]);
            testCase.verifyEqual(methodParam(d, 'grid color weights'), [1 1]);
            testCase.verifyEqual(methodParam(d, 'stimulus background color'), [128 128 128]);
            testCase.verifyEqual(methodParam(d, 'grid square size'), [50 50]);
            testCase.verifyEqual(methodParam(d, 'Number of Frames'), 100);
            testCase.verifyEqual(methodParam(d, 'frame rate'), 15);
            testCase.verifyEqual(paramEntry(d, 'frame rate').variable.node, 'wikidata:Q119565');
            testCase.verifyEqual(methodParam(d, 'grid rotation'), 0);
            testCase.verifyEqual(methodParam(d, 'color depth'), 8);
            testCase.verifyEqual(paramEntry(d, 'color depth').variable.node, 'wikidata:Q690110');
            seed = paramEntry(d, 'Random Seed');
            testCase.verifyEqual(seed.variable.node, 'NCIT:C64220');
            testCase.verifyEqual(size(seed.numeric), [3 1], 'randState is a column');
            testCase.verifyEqual(paramEntry(d, 'grid color set').unit.node, 'NCIT:C75765');
            testCase.verifyEqual(paramEntry(d, 'frame rate').unit.node, 'om:hertz');
            testCase.verifyNotEmpty(paramEntry(d, 'background duration before stimulus'));
            testCase.verifyEqual(ndi.v2.valueCell(m, 'item').item(:)', [0 1 2 0]);
        end

        function testBlinkingstimFoldsAsGridSquareFlashMethod(testCase)
            % [stimulus kinds defined] (Jess Haley, 2026-12-11): the term was
            % 'sparse noise'
            pres = presentationBody('pres_blink', 1, blinkingStim());
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyTrue(isItemManipulation(m));
            testCase.verifyEqual(report.stimulus_kinds.blinkingstim, 1);
            testCase.verifyEqual(numel(methods), 1);
            d = methods{1};
            testCase.verifyEqual(ndi.v2.blockOf(d, 'method', 'term').name, 'grid square flash');
            testCase.verifyEqual(methodParam(d, 'flashed square color'), [0 0 0]);
            testCase.verifyEqual(methodParam(d, 'presentation order'), 'Random');
            testCase.verifyEqual(ndi.v2.blockOf(paramEntry(d, 'presentation order'), 'term', 'node'), 'NCIT:C60702');
            testCase.verifyEqual(methodParam(d, 'repetition count'), 30);
            testCase.verifyEqual(methodParam(d, 'inter-flash background duration'), 0);
            testCase.verifyEqual(paramEntry(d, 'inter-flash background duration').unit.node, 'EMPTY:0000260');
            testCase.verifyEqual(methodParam(d, 'stimulus rectangle'), [200 100 600 500]);
        end

        function testShapemoviestimFoldsAsShapeMovieMethods(testCase)
            pres = presentationBody('pres_shape', [1 2 3 2], ...
                { shapeMovieStim('angle', 0), shapeMovieStim('disparity', -40), blankStim() });
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyTrue(isItemManipulation(m));
            testCase.verifyEqual(report.stimulus_kinds.shapemoviestim, 2);
            testCase.verifyEqual(numel(methods), 3);
            testCase.verifyEqual(ndi.v2.blockOf(methods{1}, 'method', 'term').name, 'shape movie');
            testCase.verifyEqual(methodParam(methods{1}, 'Orientation'), 0);
            % disparity is carried (INVERTED 2026-12-09; row T73 was open)
            % while the term registry in use holds no node for it; once it
            % does ([offset terms minted and color range unit],
            % EMPTY:0000570) it is written in cm
            testCase.verifyEmpty(paramEntry(methods{2}, 'disparity'));
            if minted('stereoscopic depth offset from screen plane')
                dp = 'stereoscopic depth offset from screen plane';
                testCase.verifyEqual(methodParam(methods{2}, dp), -40);
                testCase.verifyEqual(paramEntry(methods{2}, dp).variable.node, 'EMPTY:0000570');
                testCase.verifyEmpty(carriedValue(report, methods{2}, 'disparity'));
            else
                testCase.verifyEqual(carriedValue(report, methods{2}, 'disparity'), -40);
            end
            testCase.verifyEmpty(paramEntry(methods{2}, 'Orientation'));
            testCase.verifyEqual(methodParam(methods{2}, 'Number of Frames'), 160);
            testCase.verifyEqual(methodParam(methods{2}, 'interstimulus interval'), 0.01);
            testCase.verifyEqual(methodParam(methods{2}, 'stimulus rectangle'), [0 0 800 600]);
            testCase.verifyFalse(isfield(ndi.v2.valueCell(m, 'item'), 'control_item'));
            testCase.verifyEmpty(covariateOf(m, 'control condition'), ...
                'a blank is not a control without a v1 control record');
        end

        function testAMixedPlaylistNamesEachStimulusKind(testCase)
            % The method plan's problem 2: one sequence interleaving a grating,
            % a bar, noise and a blank -- each its own method, by its own term.
            pres = presentationBody('pres_mix', [1 2 3 4], ...
                { gratingStim(0, 0.04, 0.5), barStim(-196), noiseStim(1), blankStim() });
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyNotEmpty(m);
            testCase.verifyEmpty(report.reason);
            terms = cellfun(@(d) ndi.v2.blockOf(d, 'method', 'term').name, methods, 'UniformOutput', false);
            % [one grating kind] (Jess Haley, 2026-12-11): the grating's term
            % was 'drifting sinusoidal grating'
            testCase.verifyEqual(terms, {'grating', ...
                'flashed bar', 'dense noise', 'blank screen'});
        end

        function testAnUnrecognisedParameterSetIsRefused(testCase)
            loose = struct('parameters', struct('angle', 45, ...
                'sFrequency', 0.04, 'tFrequency', 2));
            pres = presentationBody('pres_loose', 1, loose);
            [m, ~, report] = emit(testCase, pres);
            testCase.verifyEmpty(m);
            testCase.verifyEqual(report.stimulus_kinds.unrecognised, 1);
        end

        function testKindsAreCountedEvenWhenNoAnimalResolves(testCase)
            pres = presentationBody('pres_none', [1 2], { noiseStim(1), blankStim() });
            r = ndi.migrate.internal.bodyResolver({pres});
            [m, methods, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, [], 'LeaveUnplaced', false);
            testCase.verifyNotEmpty(m, 'noise folds; with no subject, as a standalone item');
            testCase.verifyEqual(m.document_class.class_name, 'item');
            testCase.verifyEqual(numel(methods), 2);
            testCase.verifyEqual(report.stimulus_kinds.stochasticgridstim, 1);
            testCase.verifyEqual(report.stimulus_kinds.blank, 1);
            testCase.verifyTrue(report.standalone);
            testCase.verifySubstring(report.no_subject_reason, 'no responding animal');
        end

        % ================= the stimulator route ============================

        function testNoResponseAndNoEpochElementResolvesViaTheStimulator(testCase)
            pres = presentationBody('pres_stim', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            bodies = { pres, stimulatorElement(stimulatorIdOf(pres), ...
                'animal_stim', pres.base.session_id), docBody('subject', 'animal_stim') };
            r = ndi.migrate.internal.bodyResolver(bodies);
            [m, methods, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, [], 'LeaveUnplaced', false);
            testCase.verifyNotEmpty(m);
            testCase.verifyEqual(numel(methods), 2);
            testCase.verifyEqual(depValue(m, 'entity_id'), 'animal_stim');
            testCase.verifyEqual(report.animal_source, 'stimulator');
            testCase.verifyEqual(report.stimulator_subjects, 1);
            testCase.verifyEmpty(report.reason);
        end

        function testTheStimulatorRouteManipulationNamesTheSubject(testCase)
            % [no observes relation in v2] (Jess Haley, 2026-11-26, did-schema
            % did_v2_standing_wiring_plan.md): the manipulation this function
            % writes names the stimulator as instrument and its animal as
            % entity, so the stimulator's v1 subject is named by it, with
            % nothing carried, and a pass-1 `observes` relation (DID-matlab
            % element.m lineageRelation, before that decision) is removed. A
            % stimulator whose v1 subject is another animal, which no
            % presentation names, has that animal carried in the migration
            % report ([stimulator subject carried as needing information],
            % Jess Haley, 2026-11-19). INVERTED 2026-11-27 from
            % testTheStimulatorRouteManipulationRetiresObserves, which fed
            % the `observes` relation as the subject
            % (ndi.unittest.migrate.TestObservesRetirement)
            pres = presentationBody('pres_stim', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            stimId = stimulatorIdOf(pres);
            bodies = { pres, stimulatorElement(stimId, ...
                'animal_stim', pres.base.session_id), docBody('subject', 'animal_stim') };
            r = ndi.migrate.internal.bodyResolver(bodies);
            m = ndi.migrate.internal.stimulusPresentationToItem(pres, r, [], 'LeaveUnplaced', false);
            testCase.assertNotEmpty(m);
            testCase.verifyEqual(depValue(m, 'instrument_id'), stimId);
            rel = ndi.migrate.internal.etaShape.relation(stimId, 'animal_stim', ...
                struct('node', '', 'name', 'observes'), 'Id', 'observes_1', ...
                'SessionId', pres.base.session_id);
            % the stimulator as migrated: an entity, its v1 id kept
            el = ndi.migrate.internal.etaShape.entity('device', struct('name', 'stim'), ...
                'Id', stimId, 'SessionId', pres.base.session_id);
            [ids, rep, carries] = ndi.migrate.internal.observesRetirement({m, rel, el}, ...
                'ElementSubjects', containers.Map({stimId}, {'animal_stim'}));
            testCase.verifyEqual(ids, {'observes_1'});
            testCase.verifyEqual(rep.presentation_manipulations, 1);
            testCase.verifyEqual(rep.named_by_presentation, 1);
            testCase.verifyEqual(rep.observes_removed, 1);
            testCase.verifyEmpty(carries, 'the presentation names the animal: nothing to carry');
            [ids, rep, carries] = ndi.migrate.internal.observesRetirement({m, el}, ...
                'ElementSubjects', containers.Map({stimId}, {'animal_other'}));
            testCase.verifyEmpty(ids);
            testCase.verifyEqual(rep.named_by_presentation, 0, ...
                'another animal was read from the presentation');
            testCase.verifyEqual(rep.carried, 1);
            testCase.verifyEqual(rep.carried_other_entity, 1);
            testCase.assertNumElements(carries, 1);
            testCase.verifyEqual(carries.element_id, stimId);
            testCase.verifyEqual(carries.subject_id, 'animal_other');
        end

        function testTheEpochRouteIsStillPreferredWhenItFindsAnElement(testCase)
            pres = presentationBody('pres_epoch', 1, { gratingStim(0, 0.04, 0.5) });
            sid = pres.base.session_id;
            ee = docBody('element_epoch', 'ee_1', {'element_id', 'unit_1'});
            ee.base.session_id = sid;
            ee.epochid = struct('epochid', pres.epochid.epochid);
            bodies = { pres, ee, stimulatorElement('unit_1', 'animal_epoch', sid), ...
                stimulatorElement(stimulatorIdOf(pres), 'animal_stim', sid) };
            r = ndi.migrate.internal.bodyResolver(bodies);
            [m, ~, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, [], 'LeaveUnplaced', false);
            testCase.verifyEqual(depValue(m, 'entity_id'), 'animal_epoch');
            testCase.verifyEqual(report.animal_source, 'epoch');
            testCase.verifyEqual(report.stimulator_subjects, 0);
        end

        function testTheResponseRouteIsStillPreferredOverTheStimulator(testCase)
            pres = presentationBody('pres_resp', 1, { gratingStim(0, 0.04, 0.5) });
            bodies = { pres, responseScalar('resp_1', ndi.document.idOf(pres), 'elem_9'), ...
                docBody('element', 'elem_9', {'subject_id', 'animal_resp'}), ...
                stimulatorElement(stimulatorIdOf(pres), 'animal_stim', pres.base.session_id) };
            r = ndi.migrate.internal.bodyResolver(bodies);
            [m, ~, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, [], 'LeaveUnplaced', false);
            testCase.verifyEqual(depValue(m, 'entity_id'), 'animal_resp');
            testCase.verifyEqual(report.animal_source, 'response');
        end

        function testAStimulatorNamingNoSubjectGivesAStandaloneItem(testCase)
            % No response, no element in the epoch, and the stimulator names
            % no animal: decided by Jess Haley, 2026-10-21 ("a"), a standalone
            % `item`, id preserved, no manipulation and no subject claim.
            pres = presentationBody('pres_nosub', [1 2 1], ...
                { gratingStim(0, 0.04, 0.5), blankStim() });
            orphan = docBody('element', stimulatorIdOf(pres));
            orphan.base.session_id = pres.base.session_id;
            r = ndi.migrate.internal.bodyResolver({ pres, orphan });
            [d, methods, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, [], 'LeaveUnplaced', false);
            testCase.verifyTrue(report.standalone);
            testCase.verifyEqual(report.animal_source, 'none');
            testCase.verifySubstring(report.no_subject_reason, ...
                'stimulator element names no subject');
            testCase.verifyEmpty(report.reason, 'a standalone item is not a refusal');
            testCase.verifyEqual(d.document_class.class_name, 'item');
            testCase.verifyEqual(ndi.document.idOf(d), 'pres_nosub');
            testCase.verifyEqual(numel(methods), 2);
            testCase.verifyEqual(depValues(d, 'item_id'), ...
                cellfun(@(x) ndi.document.idOf(x), methods, 'UniformOutput', false));
            testCase.verifyEqual(ndi.v2.valueCell(d, 'item').item(:)', [0 1 0]);
            testCase.verifyFalse(isfield(ndi.v2.valueCell(d, 'item'), 'control_item'));
            dd = dimensionsOf(d);
            testCase.verifyNumElements(dd, 1);
            testCase.verifyEqual(double(dd{1}.n), 3);
            for gone = {'entity_id', 'instrument_id', 'time_reference_id', ...
                    did2.convert.mintSessionDuring('marker')}
                testCase.verifyEmpty(depValues(d, gone{1}), ...
                    sprintf('a standalone item carries no %s', gone{1}));
            end
            verifyNoEmptyEdges(testCase, d);
        end

        function testTheStandaloneItemValidates(testCase)
            pres = presentationBody('pres_valid', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            r = ndi.migrate.internal.bodyResolver({pres});
            [d, ~, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, [], 'LeaveUnplaced', false);
            testCase.verifyTrue(report.standalone);
            cache = did2.schema.cache.shared();
            restore = ndi.migrate.internal.termRegistryOff(); %#ok<NASGU>
            testCase.verifyWarningFree(@() cache.validateDocument(d), ...
                'the standalone item does not validate against did-schema #88');
        end

        function testEveryKindsMethodDocumentValidates(testCase)
            % [non-grating stimuli as methods]: the method documents of every
            % kind (matrix, count, text and term-struct entries included)
            % validate against did-schema #88's `method`.
            pres = presentationBody('pres_kinds', 1:6, ...
                { gratingStim(0, 0.04, 0.5), barStim(-196), noiseStim(1), ...
                  blinkingStim(), shapeMovieStim('disparity', -40), blankStim() });
            [~, methods, report] = emit(testCase, pres);
            testCase.verifyEqual(numel(methods), 6);
            testCase.verifyEmpty(report.reason);
            cache = did2.schema.cache.shared();
            restore = ndi.migrate.internal.termRegistryOff(); %#ok<NASGU>
            for k = 1:numel(methods)
                testCase.verifyWarningFree(@() cache.validateDocument(methods{k}), ...
                    sprintf('the %s method does not validate against did-schema #88', ...
                        ndi.v2.blockOf(methods{k}, 'method', 'term').name));
            end
        end

        function testNewStimGeneratorsFoldAndRoundTrip(testCase)
            % the kinds here have no registered kind term; this test is of
            % their recipes, so the T19 check is off ([unreadable
            % presentation file stays attached; term check after nodes] (2):
            % once it is on, an unregistered kind is refused, which
            % testWithTheStimulusTermCheckOnAnUnregisteredKindIsRefused covers)
            prev = ndi.migrate.internal.stimulusTermCheck('-force', false);
            testCase.addTeardown(@() ndi.migrate.internal.stimulusTermCheck('-force', prev));
            % carry-084 (did-schema #94): a NewStim kind with no recipe was
            % refused. [non-grating stimuli as methods] (Jess Haley,
            % 2026-10-21) covers every visual non-grating stimulus;
            % centersurroundstim, glidergridstim and polygonstim now have a
            % recipe. Their parameter sets are the NewStim writers' defaults
            % through NDI's JSON store (newStimDefault below). ROUND TRIP:
            % each method document gives back every v1 parameter, value for
            % value (a code from its value term; polygonstim `units` from the
            % offsets' unit, [center-surround and polygon rows]), or from its
            % carried fields in REPORT.carried_fields (carry-201, [stimulus
            % parameters by a closed mapping]: the open rows and the
            % sentinels, put back by restoreCarriedFields), and nothing else
            % but the colour depth; and validates.
            stims = {newStimDefault('centersurroundstim'), ...
                newStimDefault('glidergridstim'), newStimDefault('polygonstim'), blankStim()};
            pres = presentationBody('pres_gen', [1 2 3 4 3 2 1], stims);
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyEmpty(report.reason);
            testCase.verifyTrue(isItemManipulation(m));
            testCase.verifyEqual([report.stimulus_kinds.centersurroundstim, ...
                report.stimulus_kinds.glidergridstim, report.stimulus_kinds.polygonstim, ...
                report.stimulus_kinds.blank, report.stimulus_kinds.unrecognised, ...
                report.stimulus_kinds.ambiguous], [1 1 1 1 0 0], ...
                'the kinds count the stimuli list (4), not the playlist (7 trials)');
            testCase.verifyEqual(numel(methods), 4);
            testCase.verifyEqual(ndi.v2.valueCell(m, 'item').item(:)', [0 1 2 3 2 1 0]);
            terms = cellfun(@(d) ndi.v2.blockOf(d, 'method', 'term').name, methods, 'UniformOutput', false);
            testCase.verifyEqual(terms, {'centre-surround spot', 'glider noise', ...
                'polygon', 'blank screen'});
            maps = {centreSurroundVariables(), gliderVariables(), polygonVariables()};
            for k = 1:3
                p = stims{k}.parameters;
                map = maps{k};
                fn = fieldnames(p);
                carried = 0;   % written as entries
                nCarried = 0;  % carried fields (carry-201)
                for f = 1:numel(fn)
                    v = p.(fn{f});
                    if isempty(v); continue; end
                    if strcmp(fn{f}, 'units')
                        % no entry: the offsets' unit says it (0 degrees, 1 pixels)
                        % (a built unit is a {node, name} term, or a {name}
                        % label such as 'degree')
                        u = paramEntry(methods{k}, 'figure offset').unit;
                        inPixels = isstruct(u) && isfield(u, 'node') && strcmp(u.node, 'om:pixel');
                        testCase.verifyEqual(double(inPixels), double(v), ...
                            'polygonstim: units does not read back from the offset unit');
                        testCase.verifyEqual(char(u.name), 'degree', 'units 0: degrees');
                        testCase.verifyEmpty(paramEntry(methods{k}, 'offset units'));
                        continue;
                    end
                    row = find(strcmp(map(:, 1), fn{f}), 1);
                    testCase.verifyNotEmpty(row, ['no expected variable for ' fn{f}]);
                    if isempty(row); continue; end
                    if isempty(map{row, 2})
                        % carried: restored from the report's carried fields
                        restored = restoreFrom(report, methods{k});
                        testCase.verifyTrue(isfield(restored, fn{f}), ...
                            sprintf('%s: %s is not carried', terms{k}, fn{f}));
                        if isfield(restored, fn{f})
                            testCase.verifyEqual(double(restored.(fn{f})(:)), double(v(:)), ...
                                sprintf('%s: carried %s does not read back', terms{k}, fn{f}));
                        end
                        nCarried = nCarried + 1;
                        continue;
                    end
                    got = codeOf(methodParam(methods{k}, map{row, 2}));
                    testCase.verifyNotEmpty(got, sprintf('%s: %s not written', terms{k}, fn{f}));
                    testCase.verifyEqual(double(got(:)), double(v(:)), ...
                        sprintf('%s: %s does not read back', terms{k}, fn{f}));
                    carried = carried + 1;
                end
                prm = ndi.v2.blockOf(methods{k}, 'method', 'parameters');
                testCase.verifyEqual(numel(prm), carried + 1, ...
                    sprintf('%s: every v1 parameter and the colour depth, nothing else', terms{k}));
                testCase.verifyEqual(numel(fieldnames(restoreFrom(report, methods{k}))), nCarried, ...
                    sprintf('%s: a carried field no v1 parameter explains', terms{k}));
                testCase.verifyEqual(methodParam(methods{k}, 'color depth'), 8);
            end
            cache = did2.schema.cache.shared();
            restore = ndi.migrate.internal.termRegistryOff(); %#ok<NASGU>
            for k = 1:numel(methods)
                testCase.verifyWarningFree(@() cache.validateDocument(methods{k}), ...
                    sprintf('the %s method does not validate', terms{k}));
            end
        end

        function testSoundImageAndMovieKindsFoldAsOneMethodEach(testCase)
            % the kinds here have no registered kind term; this test is of
            % their recipes, so the T19 check is off ([unreadable
            % presentation file stays attached; term check after nodes] (2):
            % once it is on, an unregistered kind is refused, which
            % testWithTheStimulusTermCheckOnAnUnregisteredKindIsRefused covers)
            prev = ndi.migrate.internal.stimulusTermCheck('-force', false);
            testCase.addTeardown(@() ndi.migrate.internal.stimulusTermCheck('-force', prev));
            % Decided by Jess Haley, 2026-11-30 [stimulus kinds extend to any
            % recipe] (@wavsound) and [image and movie stimuli as one method]
            % (@imageseq, @flashimageseqstim, @imagebufferstim, @quicktimestim,
            % @combinemoviestim), did-schema did_v2_go_forward_class_audit.md:
            % each becomes one `method`, its settings as entries and its file
            % names as `text` entries; the presentation's notes says the
            % images are in the files. No corpus holds these kinds (B 53,144,
            % Soph 15,550, 20211116 235 stimuli, 0 unrecognised), so the
            % parameter sets are the NewStim writers' defaults through JSON.
            kinds = {'wavsound', 'imageseq', 'flashimageseqstim', ...
                'imagebufferstim', 'quicktimestim', 'combinemoviestim'};
            stims = cellfun(@newStimDefault, kinds, 'UniformOutput', false);
            pres = presentationBody('pres_files', [1 2 3 4 5 6 1], stims);
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyEmpty(report.reason);
            testCase.verifyTrue(isItemManipulation(m));
            for k = 1:numel(kinds)
                testCase.verifyEqual(report.stimulus_kinds.(kinds{k}), 1, kinds{k});
            end
            testCase.verifyEqual([report.stimulus_kinds.unrecognised, ...
                report.stimulus_kinds.ambiguous], [0 0], ...
                'a quicktimestim holds a wavsound''s fields and is not ambiguous');
            testCase.verifyEqual(numel(methods), 6);
            terms = cellfun(@(d) ndi.v2.blockOf(d, 'method', 'term').name, methods, 'UniformOutput', false);
            testCase.verifyEqual(terms, {'sound stimulus', 'image sequence', ...
                'flashed image sequence', 'buffered image sequence', 'movie', ...
                'combined movie'});
            % the file names are text entries
            testCase.verifyEqual(methodParam(methods{1}, 'File name'), 'tone.wav');
            testCase.verifyEqual(methodParam(methods{2}, 'Directory name'), 'images/seq');
            testCase.verifyEqual(methodParam(methods{3}, 'Directory name'), 'images/flash');
            testCase.verifyEqual(methodParam(methods{4}, 'Directory name'), ...
                '/Users/vhlab/Documents/depackaged');
            testCase.verifyEqual(methodParam(methods{4}, 'File name'), 'frame');
            testCase.verifyEqual(methodParam(methods{5}, 'File name'), 'clip.mov');
            testCase.verifyNotEmpty(paramEntry(methods{1}, 'File name').text);
            testCase.verifyEqual(paramEntry(methods{1}, 'File name').variable.node, 'EDAM:data_1050');
            testCase.verifyEqual(paramEntry(methods{2}, 'Directory name').variable.node, 'EDAM:data_1049');
            % settings as entries, with their units
            testCase.verifyEqual(flat(methodParam(methods{3}, 'onset time')), [0 0.0167]);
            testCase.verifyEqual(paramEntry(methods{4}, 'element duration').unit.node, ...
                'om:millisecond-Time');
            testCase.verifyEqual(methodParam(methods{4}, 'Random Seed'), 1);
            % combinemoviestim: its script has no row, so it is carried on
            % the method with its v1 value (INVERTED 2026-12-09: it was pinned
            % as a name-only entry; [stimulus parameters by a closed mapping],
            % carry-201)
            testCase.verifyEmpty(paramEntry(methods{6}, 'script'));
            testCase.verifyNotEmpty(carriedValue(report, methods{6}, 'script'), ...
                'combinemoviestim: its script is carried, whatever v1 holds');
            % the note, once, naming the five image and movie kinds present
            testCase.verifyTrue(report.image_file_note);
            testCase.verifySubstring(ndi.v2.blockOf(m, 'statement', 'notes'), ['the images themselves ' ...
                'are in those files, not in the v1 record']);
            testCase.verifySubstring(ndi.v2.blockOf(m, 'statement', 'notes'), ['imageseq, ' ...
                'flashimageseqstim, imagebufferstim, quicktimestim, combinemoviestim']);
            testCase.verifyFalse(report.rcgrating_without_enumeration);
            for k = 1:numel(methods)
                testCase.verifyFalse(isfield(ndi.v2.blockStruct(methods{k}, 'method'), 'notes'));
                verifyNoRepeatedVariable(testCase, methods{k});
            end
            cache = did2.schema.cache.shared();
            restore = ndi.migrate.internal.termRegistryOff(); %#ok<NASGU>
            for k = 1:numel(methods)
                testCase.verifyWarningFree(@() cache.validateDocument(methods{k}), ...
                    sprintf('the %s method does not validate', terms{k}));
            end
            % CONTROL: a sound alone carries no image note
            [m2, ~, report2] = emit(testCase, presentationBody('pres_wav', 1, stims(1)));
            testCase.verifyEmpty(report2.reason);
            testCase.verifyFalse(report2.image_file_note);
            testCase.verifyTrue(~isfield(ndi.v2.blockStruct(m2, 'statement'), 'notes') || isempty(ndi.v2.blockOf(m2, 'statement', 'notes')));
        end

        function testRcgratingIsOneMethodWithItsListsAndTheBaseGrating(testCase)
            % Decided by Jess Haley, 2026-11-30 [rcgrating follows Hartley
            % without enumeration]: one method, the base grating's settings
            % and the three lists as entries; the presentation's notes says
            % the flashes are not listed in v1.
            % the kind here has no registered kind term; this test is of its
            % recipe, so the T19 check is off ([unreadable presentation file
            % stays attached; term check after nodes] (2): once it is on, an
            % unregistered kind is refused, which
            % testWithTheStimulusTermCheckOnAnUnregisteredKindIsRefused covers)
            prev = ndi.migrate.internal.stimulusTermCheck('-force', false);
            testCase.addTeardown(@() ndi.migrate.internal.stimulusTermCheck('-force', prev));
            pres = presentationBody('pres_rcg', [1 1], {newStimDefault('rcgratingstim')});
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyEmpty(report.reason);
            testCase.verifyEqual(report.stimulus_kinds.rcgratingstim, 1);
            testCase.verifyEqual(numel(methods), 1);
            d = methods{1};
            testCase.verifyEqual(ndi.v2.blockOf(d, 'method', 'term').name, 'reverse-correlation grating');
            testCase.verifyEqual(flat(methodParam(d, 'Orientation')), 0:22.5:180-22.5);
            testCase.verifyEqual(flat(methodParam(d, 'Spatial Frequency')), ...
                [0.025 0.05 0.1 0.2 0.4 0.8]);
            testCase.verifyEqual(flat(methodParam(d, 'spatial phase')), 0:pi/4:2*pi-pi/4, ...
                'AbsTol', 1e-12);
            testCase.verifyEqual(methodParam(d, 'element duration'), 0.1);
            testCase.verifyEqual(methodParam(d, 'presentation order'), 'Random');
            % the base grating is carried whole (INVERTED 2026-12-09: the
            % 'base grating <name>' labels were pinned; [stimulus parameter
            % terms batch 2] V4, [stimulus parameters by a closed mapping],
            % carry-201)
            testCase.verifyEmpty(paramEntry(d, 'base grating spatial frequency'));
            testCase.verifyEmpty(paramEntry(d, 'baseps'));
            base = carriedValue(report, d, 'baseps');
            testCase.verifyEqual(base.sFrequency, 0.1);
            testCase.verifyEqual(base.imageType, 2);
            verifyNoRepeatedVariable(testCase, d);
            testCase.verifyTrue(report.rcgrating_without_enumeration);
            testCase.verifySubstring(ndi.v2.blockOf(m, 'statement', 'notes'), ...
                'are not listed in the v1 record (NewStim rcgratingstim)');
            cache = did2.schema.cache.shared();
            restore = ndi.migrate.internal.termRegistryOff(); %#ok<NASGU>
            testCase.verifyWarningFree(@() cache.validateDocument(d), ...
                'the rcgratingstim method does not validate');
        end

        function testANewStimClassWithNoRecipeIsStillRefused(testCase)
            % INVERTED 2026-11-30: this test refused @wavsound; [stimulus
            % kinds extend to any recipe] gave it one. CONTROLS that stay
            % carry-084: NewStim @blank, which "cannot be used for display"
            % and holds a foreign stimulus's parameters ([blank stimulus stays
            % carried], Jess Haley, 2026-11-30), and the composites @multistim
            % ({rect, dispprefs, stimparameters}) and @compose_ca ({rect,
            % dispprefs}), for which nothing is built here.
            foreign = struct('parameters', struct('stimid', 3, ...
                'condition', 'foreign', 'dispprefs', {{}}));
            multi = struct('parameters', struct('rect', [0 0 800 600], ...
                'dispprefs', {{}}, 'stimparameters', ...
                {{newStimDefault('wavsound').parameters, ...
                  newStimDefault('quicktimestim').parameters}}));
            compose = struct('parameters', struct('rect', [0 0 500 500], ...
                'dispprefs', {{}}));
            cases = {foreign, multi, compose};
            for k = 1:numel(cases)
                pres = presentationBody(sprintf('pres_norecipe_%d', k), 1, cases(k));
                pres.stimulus_presentation.stimuli = ...
                    {jsondecode(jsonencode(cases{k}))};
                [m, methods, report] = emit(testCase, pres);
                testCase.verifyEmpty(m);
                testCase.verifyEmpty(methods);
                testCase.verifyEqual(report.stimulus_kinds.unrecognised, 1);
                testCase.verifySubstring(report.reason, '[carry-084]');
            end
            % and one such stimulus refuses a presentation whose other
            % stimulus has a recipe
            pres = presentationBody('pres_mixed_norecipe', [1 2], ...
                {newStimDefault('wavsound'), multi});
            [m, ~, report] = emit(testCase, pres);
            testCase.verifyEmpty(m);
            testCase.verifyEqual(report.stimulus_kinds.wavsound, 1);
            testCase.verifySubstring(report.reason, '[carry-084]');
        end

        function testElementsThatResolveToNoSubjectGiveAStandaloneItem(testCase)
            % The epoch DOES record an element, it just names no subject.
            % Decided by Jess Haley, 2026-10-26 [unresolved recorded elements
            % make a standalone item] ("1 a"): a standalone `item`, as with no
            % element at all, not a carry.
            pres = presentationBody('pres_nosubj_el', 1, { gratingStim(0, 0.04, 0.5) });
            sid = pres.base.session_id;
            ee = docBody('element_epoch', 'ee_1', {'element_id', 'unit_1'});
            ee.base.session_id = sid;
            ee.epochid = struct('epochid', pres.epochid.epochid);
            el = docBody('element', 'unit_1');
            el.base.session_id = sid;
            r = ndi.migrate.internal.bodyResolver({ pres, ee, el });
            [m, ~, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, [], 'LeaveUnplaced', false);
            testCase.verifyTrue(report.standalone);
            testCase.verifyEqual(report.animal_source, 'none');
            testCase.verifySubstring(report.no_subject_reason, 'resolve to no subject');
            testCase.verifyEmpty(report.reason, 'a standalone item is not a refusal');
            testCase.verifyEqual(m.document_class.class_name, 'item');
            testCase.verifyEqual(ndi.document.idOf(m), 'pres_nosubj_el');
        end

        function testStimulatorLinksToDifferentAnimalsAreRefused(testCase)
            % Decision 4 (Jess Haley, 2026-10-21): conflicting records are not
            % a shared event -- refused and listed, NOT folded onto the
            % cohort, even when a cohort is on offer.
            pres = presentationBody('pres_two', 1, { gratingStim(0, 0.04, 0.5) });
            sid = pres.base.session_id;
            pres.depends_on(end+1) = struct('name', 'stimulus_element_id', ...
                'value', 'stimulator_2');
            bodies = { pres, ...
                stimulatorElement(stimulatorIdOf(pres), 'animal_a', sid), ...
                stimulatorElement('stimulator_2', 'animal_b', sid) };
            r = ndi.migrate.internal.bodyResolver(bodies);
            [m, ~, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, ...
                [], 'CohortIdFor', @(s) 'cohort_x', 'LeaveUnplaced', false);
            testCase.verifyEmpty(m);
            testCase.verifyEqual(report.stimulator_subjects, 2);
            testCase.verifyEqual(report.several_animals, 2);
            testCase.verifySubstring(report.reason, 'conflicting records');
        end

        function testAStimulatorInAnotherSessionIsNotFollowed(testCase)
            pres = presentationBody('pres_xsess', 1, { gratingStim(0, 0.04, 0.5) });
            bodies = { pres, stimulatorElement(stimulatorIdOf(pres), ...
                'animal_other', 'some_other_session') };
            r = ndi.migrate.internal.bodyResolver(bodies);
            [d, ~, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, [], 'LeaveUnplaced', false);
            testCase.verifyEqual(report.stimulator_subjects, 0);
            testCase.verifyTrue(report.standalone, ...
                'never followed into another session, so no subject: a standalone item');
            testCase.verifyEqual(d.document_class.class_name, 'item');
        end

        function testAPlaylistIndexOutsideTheStimuliListIsRefused(testCase)
            pres = presentationBody('pres_oor', [1 7], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            [m, ~, report] = emit(testCase, pres);
            testCase.verifyEmpty(m);
            testCase.verifyEqual(report.trials_out_of_range, 1);
        end

        % ================= the shapes jsondecode really produces ===========

        function testScalarStimulusAndScalarOrderAreHandled(testCase)
            pres = presentationBody('pres_scalar', 1, gratingStim(45, 0.04, 0.5));
            [m, methods, report] = emit(testCase, pres);
            testCase.verifyEqual(report.stimuli_read, 1);
            testCase.verifyEqual(numel(methods), 1);
            testCase.verifyEqual(double(ndi.v2.valueCell(m, 'item').item), 0);
        end

        function testAHeterogeneousStimuliCellIsHandled(testCase)
            pres = presentationBody('pres_cell', [1 2], ...
                { gratingStim(0, 0.04, 0.5), blankStim() });
            [~, methods, report] = emit(testCase, pres);
            testCase.verifyEqual(report.stimuli_read, 2);
            testCase.verifyEqual(numel(methods), 2);
        end

        function testAUniformStimuliStructArrayIsHandled(testCase)
            arr = [gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5)];
            pres = presentationBody('pres_arr', [1 2], arr);
            [~, methods, report] = emit(testCase, pres);
            testCase.verifyEqual(report.stimuli_read, 2);
            testCase.verifyEqual(numel(methods), 2);
        end

        % ================= the report ======================================

        function testTheReportCarriesItsDenominatorsEvenWhenNothingIsEmitted(testCase)
            expected = {'stimuli_read'; 'non_grating_stimuli'; 'stimulus_kinds'; ...
                'distinct_stimuli'; 'blank_stimuli'; 'trials'; ...
                'trials_out_of_range'; 'trials_with_timing'; 'timing_source'; ...
                'timing_file'; 'timing_file_entries'; 'timing_clocktype'; 'files_attached'; ...
                'timing_offsets_written_or_none'; 'setup_shutdown'; 'stimulus_events'; ...
                'stimulus_events_status'; 'timing_file_decoded'; 'timing_file_dropped'; ...
                'basis_source'; 'shared_refs'; 'frames'; ...
                'subjects_resolved'; 'sibling_subjects'; 'stimulator_subjects'; ...
                'several_animals'; 'animals'; 'distributive'; ...
                'standalone'; 'no_subject_reason'; ...
                'instrument_resolved'; 'acquisition_system_id'; ...
                'epoch_id'; 'animal_source'; ...
                'trial_positions'; 'control_records'; 'control_records_folded'; ...
                'control_true'; 'control_unfolded_reason'; ...
                'control_calculations'; 'control_converted_ids'; ...
                'control_carried'; 'software_minted'; ...
                'software_referenced'; 'software_unreferenced'; ...
                'run_environment_written'; 'run_environment_unplaced'; ...
                'flashed_bars'; 'uniform_fields_kept'; ...
                'shape_movie_note'; 'hartley_without_enumeration'; ...
                'image_file_note'; 'rcgrating_without_enumeration'; ...
                'hartley_own_parameters'; ...
                'notes_not_written_standalone'; 'entity_id'; 'unplaced_fields'; ...
                'inline_timing_not_placed'; 'carried_fields'; 'reason'};
            pres = presentationBody('pres_1', 1, { gratingStim(0, 0.04, 0.5) });
            pres.base.datestamp = '';    % refused before anything is read
            r = ndi.migrate.internal.bodyResolver({pres});
            [~, ~, refused] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, [], 'LeaveUnplaced', false);
            testCase.verifyEqual(fieldnames(refused), expected);
            pres.base.datestamp = '2025-09-11T12:48:21.932Z';
            [~, ~, ok] = emit(testCase, pres);
            testCase.verifyEqual(fieldnames(ok), expected);
            testCase.verifyEmpty(ok.reason);
            testCase.verifyEqual(ok.epoch_id, 't00001');
            % per trial, its item position
            [m, ~, rep2] = emit(testCase, pres);
            testCase.verifyEqual(rep2.trial_positions(:)', ndi.v2.valueCell(m, 'item').item(:)');
        end

        function testADocumentThatIsNotAResponseIsStillNotSweptIn(testCase)
            pres = presentationBody('pres_1', 1, { gratingStim(0, 0.04, 0.5) });
            bodies = { pres, ...
                docBody('stimulus_response_scalar_parameters_basic', 'p_1', ...
                    {'stimulus_presentation_id', 'pres_1'}, {'element_id', 'elem_9'}), ...
                docBody('element', 'elem_9', {'subject_id', 'animal_1'}) };
            r = ndi.migrate.internal.bodyResolver(bodies);
            testCase.verifyEmpty(r.subjectsForPresentation('pres_1'));
        end

        % ================= the supplied enumeration (Hartley) ==============

        function testASuppliedSequenceReplacesThePlaylistAndTheRefs(testCase)
            pres = presentationBody('pres_hartley', 1, hartleyGeneratorStim());
            seq = struct('item_ids', {{'g_a', 'g_b', 'g_c'}}, ...
                'order', [1 3 2 3 1], 'frame_times', [0 0.1 0.2 0.3 0.4], ...
                'duration', 0.1);
            [m, methods, report] = emit(testCase, pres, seq);
            testCase.verifyTrue(isItemManipulation(m));
            testCase.verifyEmpty(methods, 'the shared basis is minted by the caller');
            testCase.verifyEqual(depValues(m, 'item_id'), {'g_a', 'g_b', 'g_c'});
            testCase.verifyEqual(ndi.v2.valueCell(m, 'item').item(:)', [0 2 1 2 0]);
            testCase.verifyEqual(ndi.document.idOf(m), 'pres_hartley');
            testCase.verifyEqual(report.basis_source, 'supplied enumeration (hartley_calc)');
            testCase.verifyEqual(report.shared_refs, 3);
            testCase.verifyEqual(report.frames, 5);
            testCase.verifyEqual(report.non_grating_stimuli, 0);
            d = dimensionsOf(m);
            testCase.verifyNumElements(d, 1);
            testCase.verifyEqual(double(d{1}.n), 5, 'one presentation per frame');
            on = covariateOf(m, 'onset time');
            testCase.verifyEqual(on.numeric(:)', [0 0.1 0.2 0.3 0.4], 'AbsTol', 1e-12);
            off = covariateOf(m, 'offset time');
            testCase.verifyEqual(off.numeric(:)', [0.1 0.2 0.3 0.4 0.5], 'AbsTol', 1e-12);
            testCase.verifyFalse(isfield(ndi.v2.valueCell(m, 'item'), 'offset'));
            testCase.verifyEqual(report.trials_with_timing, 5);
        end

        function testASuppliedSequenceWithNoFrameTimesWritesNoTimeCovariate(testCase)
            pres = presentationBody('pres_hartley', 1, hartleyGeneratorStim());
            seq = struct('item_ids', {{'g_a', 'g_b'}}, 'order', [1 2 1]);
            [m, ~, report] = emit(testCase, pres, seq);
            testCase.verifyEmpty(covariateOf(m, 'onset time'));
            testCase.verifyEmpty(covariateOf(m, 'offset time'));
            testCase.verifyEqual(report.trials_with_timing, 0);
            testCase.verifyEqual(report.frames, 3);
        end

        function testASuppliedSequenceIsRefusedRatherThanRepaired(testCase)
            pres = presentationBody('pres_hartley', 1, hartleyGeneratorStim());
            [m1, ~, r1] = emit(testCase, pres, struct('item_ids', {{'g_a'}}, 'order', [1 2]));
            testCase.verifyEmpty(m1); testCase.verifyNotEmpty(r1.reason);
            [m2, ~, r2] = emit(testCase, pres, struct('item_ids', {{'g_a'}}, ...
                'order', [1 1], 'frame_times', [0 1 2]));
            testCase.verifyEmpty(m2); testCase.verifyNotEmpty(r2.reason);
            [m3, ~, r3] = emit(testCase, pres, struct('item_ids', {{}}, 'order', [1 1]));
            testCase.verifyEmpty(m3); testCase.verifyNotEmpty(r3.reason);
        end

        % ---- VH-Lab/NDI-matlab#1399: built with the T19 term check armed --

        function testAStandaloneTimedItemIsBuiltWithTheTermCheckArmed(testCase)
            % the presentation axes (OBI:0000807; onset and offset time,
            % EMPTY:0000368 / EMPTY:0000369, in om:second-Time) and the
            % standalone item are built with DID's strictMode 'TermRegistry'
            % armed; the unit is the registered term, node and name
            armTermCheck(testCase);
            pres = presentationBody('pres_armed', [1 2 1], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            pres.stimulus_presentation.presentation_time = ...
                [trialTime(0, 4) trialTime(5, 9) trialTime(10, 14)];
            r = ndi.migrate.internal.bodyResolver({pres});
            [d, ~, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, [], ...
                'LeaveUnplaced', false);
            testCase.verifyTrue(logical(did2.schema.cache.strictMode('TermRegistry')), ...
                'the check is still armed after the build');
            testCase.verifyEmpty(report.reason);
            testCase.verifyTrue(report.standalone);
            testCase.verifyEqual(report.trials_with_timing, 3);
            for name = {'onset time', 'offset time'}
                c = covariateOf(d, name{1});
                testCase.assertNotEmpty(c, name{1});
                testCase.verifyEqual(char(c.unit.node), 'om:second-Time', name{1});
                testCase.verifyEqual(char(c.unit.name), 'second', name{1});
            end
        end

        function testSetupAndShutdownAreWrittenByNodeWithTheTermCheckArmed(testCase)
            % [term check stays on in NDI's second pass] (Jess Haley,
            % 2026-12-16, did-schema did_v2_go_forward_class_audit.md;
            % VH-Lab/NDI-matlab#1399): the setup start and shutdown end
            % covariates (EMPTY:0000579 / EMPTY:0000580) are built with DID's
            % strictMode 'TermRegistry' armed, by node, and the event plan
            % names the two channel variables the stimulator's observations
            % are written with (EMPTY:0000581 / EMPTY:0000582 in the registry)
            armTermCheck(testCase);
            pres = presentationBody('pres_armed_setup', [1 2], ...
                { gratingStim(0, 0.04, 0.5), gratingStim(45, 0.04, 0.5) });
            t = [trialTime(1, 2) trialTime(5, 6)];
            t(1).stimopen = 0.5; t(1).stimclose = 2.5; t(1).stimevents = [1 1; 2 2];
            t(2).stimopen = 4.5; t(2).stimclose = 6.5; t(2).stimevents = [5 1; 6 2];
            pres.stimulus_presentation.presentation_time = t;
            [m, ~, report] = emit(testCase, pres);
            testCase.verifyTrue(logical(did2.schema.cache.strictMode('TermRegistry')), ...
                'the check is still armed after the build');
            testCase.verifyEmpty(report.reason);
            testCase.verifyEqual(report.setup_shutdown, 'written');
            su = covariateOf(m, 'setup start time');
            sd = covariateOf(m, 'shutdown end time');
            testCase.assertNotEmpty(su);
            testCase.assertNotEmpty(sd);
            testCase.verifyEqual(char(su.variable.node), 'EMPTY:0000579');
            testCase.verifyEqual(char(sd.variable.node), 'EMPTY:0000580');
            testCase.verifyEqual(su.numeric(:)', [0.5 4.5]);
            testCase.verifyEqual(sd.numeric(:)', [2.5 6.5]);
            ev = report.stimulus_events;
            testCase.verifyEqual({ev.variable}, {'display frame time', 'display refresh time'});
            testCase.verifyEqual(ndi.migrate.internal.registryNode('display frame time'), ...
                'EMPTY:0000581');
            testCase.verifyEqual(ndi.migrate.internal.registryNode('display refresh time'), ...
                'EMPTY:0000582');
        end

        function testWithTheStimulusTermCheckOnAnUnregisteredKindIsRefused(testCase)
            % [unreadable presentation file stays attached; term check after
            % nodes] (2) (Jess Haley, 2026-12-11): once the term check at
            % stimulusMethod is on, "a stimulus kind that is not registered
            % is refused and its presentation reported as not migrated
            % ([corpora first])". It is switched on here by force (it waits
            % on ndi.migrate.internal.stimulusTermCheck's list): a sound,
            % whose kind term "sound stimulus" no registry holds, is refused
            % under carry-084, naming the term; with the check off (the
            % control) the same presentation folds
            armTermCheck(testCase);
            pres = presentationBody('pres_sound_armed', [1 1], {newStimDefault('wavsound')});
            prev = ndi.migrate.internal.stimulusTermCheck('-force', false);
            testCase.addTeardown(@() ndi.migrate.internal.stimulusTermCheck('-force', prev));
            [m0, methods0, r0] = emit(testCase, pres);
            testCase.verifyEmpty(r0.reason, 'the control: with the check off the sound folds');
            testCase.verifyNotEmpty(m0);
            testCase.verifyNumElements(methods0, 1);
            ndi.migrate.internal.stimulusTermCheck('-force', true);
            [m, methods, report] = emit(testCase, pres);
            fprintf('  refused: %s\n', report.reason);
            testCase.verifyEmpty(m, 'the presentation is not migrated');
            testCase.verifyEmpty(methods);
            testCase.verifySubstring(report.reason, '[carry-084]');
            testCase.verifySubstring(report.reason, 'sound stimulus');
            testCase.verifyTrue(logical(did2.schema.cache.strictMode('TermRegistry')), ...
                'the check is still armed after the build');
        end

        function testHartleyOwnParametersAreBuiltWithTheTermCheckArmed(testCase)
            % the manipulation's inline method parameters (the generator keys
            % the shared basis does not read) are built armed
            armTermCheck(testCase);
            pres = presentationBody('pres_hartley', 1, hartleyGeneratorStim());
            bodies = { pres, ...
                responseScalar('resp_1', ndi.document.idOf(pres), 'elem_9'), ...
                docBody('element', 'elem_9', {'subject_id', 'animal_1'}) };
            r = ndi.migrate.internal.bodyResolver(bodies);
            seq = struct('item_ids', {{'g_a', 'g_b'}}, 'order', [1 2 1]);
            [m, ~, report] = ndi.migrate.internal.stimulusPresentationToItem(pres, r, seq);
            testCase.verifyTrue(logical(did2.schema.cache.strictMode('TermRegistry')), ...
                'the check is still armed after the build');
            testCase.verifyEmpty(report.reason);
            testCase.verifyTrue(isItemManipulation(m));
            testCase.verifyEqual(report.hartley_own_parameters, 10);
        end

    end
end

% ===================== driver =============================================

function [manipBody, methodBodies, report, software] = emit(~, pres, sequence, varargin)
%EMIT Run the assembler with one responding animal in scope, through the real
%   bodyResolver over a `stimulus_response_scalar` body (the class production
%   writes). VARARGIN: further name-value options for the assembler.
if nargin < 3
    sequence = [];
end
bodies = { pres, ...
    responseScalar('resp_1', ndi.document.idOf(pres), 'elem_9'), ...
    docBody('element', 'elem_9', {'subject_id', 'animal_1'}) };
r = ndi.migrate.internal.bodyResolver(bodies);
[manipBody, methodBodies, report, software] = ...
    ndi.migrate.internal.stimulusPresentationToItem(pres, r, sequence, varargin{:}, 'LeaveUnplaced', false);
end

function f = writePresentationTimeFile(testCase, onsets, offsets)
%WRITEPRESENTATIONTIMEFILE A presentation_time.bin written by the v1 writer's
%   own function, in the structure +ndi/+app/+stimulus/decoder.m builds (one
%   entry per trial: clocktype, stimopen, onset, offset, stimclose,
%   stimevents). The corpora are document-only, so this is the only way a
%   test sees the bytes.
pt = struct('clocktype', {}, 'stimopen', {}, 'onset', {}, 'offset', {}, ...
    'stimclose', {}, 'stimevents', {});
for k = 1:numel(onsets)
    pt(end+1) = struct('clocktype', 'dev_local_time', 'stimopen', onsets(k) - 0.5, ...
        'onset', onsets(k), 'offset', offsets(k), 'stimclose', offsets(k) + 0.5, ...
        'stimevents', [onsets(k) 1; offsets(k) 2]); %#ok<AGROW>
end
f = [tempname '_presentation_time.bin'];
ndi.database.fun.write_presentation_time_structure(f, pt);
testCase.addTeardown(@() deleteIfThere(f));
end

function deleteIfThere(f)
if isfile(f)
    delete(f);
end
end

function b = responseScalar(id, presentationId, elementId)
b = docBody('stimulus_response_scalar', id, ...
    {'stimulus_presentation_id', presentationId}, {'element_id', elementId});
b.document_class.superclasses = [ ...
    struct('definition', '$NDIDOCUMENTPATH/base.json'), ...
    struct('definition', '$NDIDOCUMENTPATH/stimulus/stimulus_response.json')];
end

function b = stimulatorElement(id, subjectId, sessionId)
b = docBody('element', id, {'subject_id', subjectId});
b.base.session_id = sessionId;
end

function id = stimulatorIdOf(pres)
id = depValue(pres, 'stimulus_element_id');
end

function verifyNoEmptyEdges(testCase, body)
if ~isfield(body, 'depends_on') || isempty(body.depends_on)
    return;
end
for k = 1:numel(body.depends_on)
    testCase.verifyNotEmpty(depValues(body, body.depends_on(k).name), ...
        sprintf('depends_on "%s" was emitted with an empty value', ...
            body.depends_on(k).name));
    ids = depValues(body, body.depends_on(k).name);
    for j = 1:numel(ids)
        testCase.verifyNotEmpty(ids{j}, sprintf('depends_on "%s" is empty', ...
            body.depends_on(k).name));
    end
end
end

% ===================== fixtures, from real 20211116 documents =============

function b = presentationBody(id, order, stimuli)
%PRESENTATIONBODY The real shape: block = {presentation_order, stimuli}, the
%   times in an attached file, one `stimulus_element_id` dep, an epochid block.
%   Transcribed from 4126943ebbdd014f_40c471eb4e8ea86d.json and siblings.
b = struct();
b.document_class = struct('class_name', 'stimulus_presentation');
b.depends_on = struct('name', {'stimulus_element_id'}, ...
    'value', {'4126943ebaa51186_40d4b41387c4b1a3'});
b.base = struct('id', id, ...
    'session_id', '4126943eba883b79_40dfd8222e0301f0', ...
    'name', '', 'datestamp', '2025-09-11T12:48:21.932Z');
b.epochid = struct('epochid', 't00001');
b.files = struct('file_list', {{'presentation_time.bin'}});
b.stimulus_presentation = struct();
b.stimulus_presentation.presentation_order = order;
b.stimulus_presentation.stimuli = stimuli;
end

function b = withApp(b)
% the v1 app block, as on 20211116's presentations
b.app = struct('name', 'ndi_app_stimulus_decoder', ...
    'version', 'fa67d45d0d957ce9ab3bb2e272a6799f02333996', ...
    'url', 'https://github.com/VH-lab/NDI-matlab', 'os', 'MACA64', ...
    'os_version', '15.6.1', 'interpreter', 'MATLAB', 'interpreter_version', '24.2');
end

function s = gratingStim(angle, sFrequency, tFrequency)
%GRATINGSTIM The 24-key periodic-grating parameter set, verbatim from the
%   225-stimulus document (4126943ebbdf85c2_c0d0b567f5cca85b.json, stimuli[0]);
%   only the three varying quantities are arguments.
s = struct('parameters', struct( ...
    'imageType', 2, 'animType', 4, 'flickerType', 0, ...
    'angle', angle, ...
    'chromhigh', [255 255 255], 'chromlow', [0 0 0], ...
    'sFrequency', sFrequency, 'sPhaseShift', 0, 'distance', 57, ...
    'tFrequency', tFrequency, 'barWidth', 0.5, ...
    'rect', [0 0 800 600], 'nCycles', 1, 'contrast', 1, ...
    'background', 0.5, 'backdrop', 0.5, 'barColor', 1, ...
    'nSmoothPixels', 2, 'fixedDur', 0, 'windowShape', 0, 'loops', 0, ...
    'dispprefs', {{'BGposttime', 3}}, ...
    'phaseSteps', [], 'phaseSequence', []));
end

function s = blankStim()
%BLANKSTIM The 11-key blank, verbatim from stimuli[225] of the same document.
%   `randState` is elided to its first three entries -- the value carries none
%   of it, and its length is not what any assertion here turns on.
s = struct('parameters', struct( ...
    'BG', [127.5 127.5 127.5], 'dist', 1, 'values', [127.5 127.5 127.5], ...
    'rect', [0 0 1 1], 'angle', 0, 'pixSize', [1 1], 'N', 1, 'fps', 0.5, ...
    'randState', [0.8301061479240671 0.6704957765200832 0.08449867537860833], ...
    'dispprefs', {{'BGpretime', 0, 'BGposttime', 3}}, ...
    'isblank', 1));
end

function s = hartleyGeneratorStim()
%HARTLEYGENERATORSTIM The 16-key white-noise GENERATOR spec, verbatim from
%   4126943ebbdd014f_40c471eb4e8ea86d.json -- the shape 10 of the 11 20211116
%   presentations carry, as their single stimulus. Note what is NOT here:
%   angle, sFrequency, tFrequency.
s = struct('parameters', struct( ...
    'rect', [-7 -138 793 662], 'windowShape', 0, 'distance', 30, ...
    'M', 200, 'K_absmax', 20, 'L_absmax', 20, 'sfmax', 5, 'contrast', 1, ...
    'chromhigh', [255 255 255], 'chromlow', [0 0 0], ...
    'background', 0.5, 'backdrop', 0.5, 'reps', 1, 'fps', 10, ...
    'randState', [0.8301061479240671 0.6704957765200832 0.08449867537860833], ...
    'dispprefs', {{'BGposttime', 3}}));
end

function s = barStim(lineoffset)
%BARSTIM periodicstim imageType 0, windowShape 2 (oriented rectangle), a
%   7-pixel-tall rect -- one light bar of Dab's flashed-bar map (census key set
%   "periodicstim + linenumber lineoffset", 17,260 stimuli).
s = gratingStim(0, 0.1, 0);
s.parameters.imageType = 0;
s.parameters.animType = 0;
s.parameters.windowShape = 2;
s.parameters.rect = [-57 336 743 343];
s.parameters.linenumber = 1;
s.parameters.lineoffset = lineoffset;
end

function s = noiseStim(seed)
%NOISESTIM Soph's stochasticgridstim noise: key set {BG N angle dispprefs dist
%   fps pixSize randState rect values}, N 100, pixSize [50 50], rect
%   [0 0 800 600], 2-colour B/W values, angle 0, fps 15; within a
%   presentation only randState varies.
s = struct('parameters', struct( ...
    'BG', [128 128 128], 'N', 100, 'angle', 0, ...
    'dispprefs', {{'BGpretime', 0, 'BGposttime', 0}}, ...
    'dist', [1 1], 'fps', 15, 'pixSize', [50 50], ...
    'randState', [seed 0.6704957765200832 0.08449867537860833], ...
    'rect', [0 0 800 600], 'values', [0 0 0; 255 255 255]));
end

function s = blinkingStim()
%BLINKINGSTIM Dab's blinkingstim: key set {BG bgpause dispprefs fps pixSize
%   randState random rect repeat value}; BG [128 128 128], value [0 0 0],
%   random 1, repeat 30, fps 10, bgpause 0, pixSize [40 40], a 400x400 rect.
s = struct('parameters', struct( ...
    'BG', [128 128 128], 'bgpause', 0, ...
    'dispprefs', {{'BGposttime', 3}}, ...
    'fps', 10, 'pixSize', [40 40], ...
    'randState', [0.8301061479240671 0.6704957765200832 0.08449867537860833], ...
    'random', 1, 'rect', [200 100 600 500], 'repeat', 30, 'value', [0 0 0]));
end

function s = shapeMovieStim(labelName, labelValue)
%SHAPEMOVIESTIM Dab's shapemoviestim: key set {BG N dispprefs fps isi rect
%   scale} plus the experimenter's label `angle` or `disparity`; BG [0 0 0],
%   N 160, fps 100, isi 0.01, rect [0 0 800 600], scale 1, dispprefs {}.
p = struct('BG', [0 0 0], 'N', 160, 'dispprefs', {{}}, 'fps', 100, ...
    'isi', 0.01, 'rect', [0 0 800 600], 'scale', 1);
p.(labelName) = labelValue;
s = struct('parameters', p);
end

function s = newStimDefault(className)
%NEWSTIMDEFAULT A NewStim class's own default parameter set (its
%   constructor's default_p, VH-Lab/vhlab-NewStim-matlab 0ae6822), the struct
%   NDI's NewStimStims.readmetadatafromfile takes from getparameters, sent
%   through jsonencode / jsondecode as NDI's document store does. No corpus
%   holds these classes (census of B, Dab, Soph, 20211116 and JH, 2026-11-25).
switch className
    case 'centersurroundstim'   % @centersurroundstim/centersurroundstim.m
        p = struct('center', [100 100], 'BG', 128*[1 1 1], 'FGc', 255*[1 1 1], ...
            'FGs', 0*[1 1 1], 'contrast', 1, 'lagon', 0, 'lagoff', -1, ...
            'surrlagon', 0, 'surrlagoff', -1, 'radius', 50, 'surrradius', -1, ...
            'stimduration', 0.5);
    case 'glidergridstim'       % @glidergridstim/glidergridstim.m; randState
                                % is rand('state') there, 35 x 1
        p = struct('rect', [0 0 500 100], 'angle', 0, 'BG', [128 128 128], ...
            'FG1', [0 0 0], 'FG2', [255 255 255], 'correlator', 0, ...
            'correlator_sign', 1, 'pixSize', [50 50], 'N', 100, 'fps', 15, ...
            'randState', (1:35)' / 36, 'correlator_version', 1);
    case 'polygonstim'          % @polygonstim/polygonstim.m
        p = struct('rect', [0 0 100 100], 'shape', 0, 'points', [10 5], ...
            'distance', 57, 'units', 0, 'orientation', 45, ...
            'howlong', 5, 'backdrop', [0 0 0], 'background', [0 0 0], ...
            'foreground', [255 255 255], 'contrast', 1, 'remove', [0 0], ...
            'offsetxy', [0 0], 'offsettheta', 0, 'smooth', 2);
    case 'wavsound'             % @wavsound/wavsound.m (filename a test name)
        p = struct('filename', 'tone.wav', 'background', [128 128 128]);
    case 'imageseq'             % @imageseq/setparameters.m (dirname a test name)
        p = struct('rect', [0 0 200 200], 'BG', [128 128 128], ...
            'dirname', 'images/seq', 'fps', 1, 'number_of_images', 5);
    case 'flashimageseqstim'    % @flashimageseqstim/flashimageseqstim.m
        p = struct('repeat', 5, 'repeat_interval', 0.2 - 2*0.0167, ...
            'dirname', 'images/flash', 'BG', [0 0 0], 'onsets', [0 0.0167], ...
            'durations', [0.0167 0.0167], 'rect', [0 0 800 600], 'intensity', 1);
    case 'imagebufferstim'      % @imagebufferstim/imagebufferstim.m
        p = struct('chromhigh', 255*[1 1 1], 'chromlow', [0 0 0], ...
            'rect', [0 0 1024 768], 'contrast', 1, 'background', 0.5, ...
            'loops', 0, 'imgnumber', 20, 'pause', 500, 'blankpause', 1860, ...
            'buffer', 10, 'seed', 1, 'prefix', 'frame', ...
            'dir', '/Users/vhlab/Documents/depackaged');
    case 'quicktimestim'        % @quicktimestim/quicktimestim.m (filename a test name)
        p = struct('filename', 'clip.mov', 'rect', [400 300 401 301], ...
            'background', [128 128 128]);
    case 'combinemoviestim'     % @combinemoviestim: {script, dispprefs}.
        % `script` is a stimscript OBJECT in NewStim; what NDI's JSON store
        % holds for it is not known (no corpus has one), so a struct stands
        % in and the test asks only that it is an entry
        p = struct('script', struct('stimscript', 'periodicscript'));
    case 'rcgratingstim'        % @rcgratingstim/setparameters.m default_p;
        % `baseps` is a periodicstim OBJECT in NewStim; a struct of its
        % parameters stands in (what v1 holds for it is not known)
        base = gratingStim(0, 0.1, 4);
        p = struct('baseps', base.parameters, 'reps', 1, 'order', 1, ...
            'pausebetweenreps', 1, 'dur', 0.1, ...
            'orientations', 0:22.5:180-22.5, ...
            'spatialfrequencies', [0.025 0.05 0.1 0.2 0.4 0.8], ...
            'spatialphases', 0:pi/4:2*pi-pi/4, 'randState', (1:35)' / 36);
end
p.dispprefs = {};
s = struct('parameters', jsondecode(jsonencode(p)));
end

function v = flat(x)
% a numeric value as a 1 x n row, whatever shape the document stores
v = double(x(:))';
end

function verifyNoRepeatedVariable(testCase, doc)
% a method's parameters may not repeat a variable
if ~isfield(ndi.v2.blockStruct(doc, 'method'), 'parameters'); return; end   % a method with none (all carried)
p = ndi.v2.blockOf(doc, 'method', 'parameters');
if isstruct(p); p = num2cell(p); end
names = cellfun(@(e) char(e.variable.name), p, 'UniformOutput', false);
testCase.verifyEqual(numel(unique(names)), numel(names), ...
    sprintf('%s: a variable repeats', ndi.v2.blockOf(doc, 'method', 'term').name));
end

function t = centreSurroundVariables()
% v1 field -> method variable, for the defaults' values; '' for a field
% carried (carry-201: the -1 sentinels)
t = {'center', 'stimulus center position'; 'BG', 'stimulus background color'; ...
     'FGc', 'center color'; 'FGs', 'surround color'; 'contrast', 'Contrast'; ...
     'lagon', 'center onset lag'; ...
     'lagoff', ''; ...
     'surrlagon', 'surround onset lag'; ...
     'surrlagoff', ''; ...
     'radius', 'center radius'; ...
     'surrradius', ''; ...
     'stimduration', 'Duration'};
end

function t = gliderVariables()
t = {'rect', 'stimulus rectangle'; 'angle', 'grid rotation'; ...
     'BG', 'stimulus background color'; 'FG1', 'glider grid color for value -1'; ...
     'FG2', 'glider grid color for value +1'; 'correlator', 'glider correlator'; ...
     'correlator_sign', 'glider correlator sign'; 'pixSize', 'grid square size'; ...
     'N', 'Number of Frames'; 'fps', 'frame rate'; 'randState', 'Random Seed'; ...
     'correlator_version', ''};   % carried: row T45 is open
end

function t = polygonVariables()
% `units` has no entry ([center-surround and polygon rows]): the test reads
% it back from the offsets' unit
t = {'rect', 'stimulus rectangle'; 'shape', 'polygon figure type'; ...
     'points', 'polygon figure points'; 'distance', 'viewing distance'; ...
     'orientation', 'Orientation'; ...
     'howlong', 'Duration'; 'backdrop', 'stimulus backdrop color'; ...
     'background', 'stimulus background color'; 'foreground', 'foreground color'; ...
     'contrast', 'Contrast'; 'remove', 'removed figure points'; ...
     'offsetxy', 'figure offset'; 'offsettheta', 'figure offset across orientation'; ...
     'smooth', 'image smoothing width'};
end

function v = carriedValue(report, doc, field)
% the v1 value of stimulus key FIELD carried on the document DOC
% (REPORT.carried_fields, carry-201); [] when it is not carried
v = [];
cf = report.carried_fields;
hit = find(strcmp({cf.document_id}, char(ndi.document.idOf(doc))) & ...
    strcmp({cf.field}, ['stimuli.parameters.' field]));
if isscalar(hit)
    assert(strcmp(cf(hit).carry, 'carry-201'));
    v = cf(hit).value;
end
end

function s = restoreFrom(report, doc)
% the v1 keys carried on DOC, put back (restoreCarriedFields)
cf = report.carried_fields;
s = ndi.migrate.internal.restoreCarriedFields(struct(), ...
    cf(strcmp({cf.document_id}, char(ndi.document.idOf(doc)))), 'stimuli.parameters.');
end

function verifyNoNameOnlyParameter(testCase, docs)
% [stimulus parameters by a closed mapping]: every parameter variable of
% every method document names its registered term (a node)
for k = 1:numel(docs)
    if ~ndi.v2.hasBlock(docs{k}, 'method') || ~isfield(ndi.v2.blockStruct(docs{k}, 'method'), 'parameters'); continue; end
    p = ndi.v2.blockOf(docs{k}, 'method', 'parameters');
    if isstruct(p); p = num2cell(p); end
    for j = 1:numel(p)
        v = p{j}.variable;
        testCase.verifyTrue(isstruct(v) && isfield(v, 'node') && ~isempty(v.node), ...
            sprintf('%s: parameter %s is name-only', ndi.v2.blockOf(docs{k}, 'method', 'term').name, char(v.name)));
    end
end
end

function v = codeOf(v)
% a value term read back as the NewStim code it stands for ([glider, order,
% figure and bar profile values]); any other value as it is
codes = {'negative correlation', -1; 'positive correlation', 1; ...
         'Rectangle', 0; 'Polygon', 1};
if ischar(v)
    k = find(strcmp(codes(:, 1), v), 1);
    if ~isempty(k); v = codes{k, 2}; end
end
end

function t = trialTime(onset, offset)
%TRIALTIME One entry of the DEPRECATED inline presentation_time. No production
%   document has carried this since decoder.m moved the structure into
%   presentation_time.bin; it exists here to exercise the body-tier branch.
t = struct('clocktype', 'dev_local_time', 'stimopen', onset, ...
    'onset', onset, 'offset', offset, 'stimclose', offset, 'stimevents', []);
end

function b = docBody(className, id, varargin)
b = struct();
b.document_class = struct('class_name', className);
deps = struct('name', {}, 'value', {});
for k = 1:numel(varargin)
    pair = varargin{k};
    deps(end+1) = struct('name', pair{1}, 'value', pair{2}); %#ok<AGROW>
end
b.depends_on = deps;
b.base = struct('id', id);
end

function v = depValue(b, name)
%DEPVALUE The first edge NAME's id ({name, value} in v1, {name, document_id}
%   from did2.build).
ids = depValues(b, name);
v = '';
if ~isempty(ids); v = ids{1}; end
end

function ids = depValues(b, name)
ids = {};
if ~isfield(b, 'depends_on'); return; end
for k = 1:numel(b.depends_on)
    d = b.depends_on(k);
    if ~strcmp(d.name, name); continue; end
    if isfield(d, 'document_id'); ids{end+1} = d.document_id; %#ok<AGROW>
    else; ids{end+1} = d.value; end %#ok<AGROW>
end
end

function v = methodParam(doc, variable)
%METHODPARAM The value of a `method` document's parameter VARIABLE: the
%   numeric, the count, the term's name or the text;
%   [] when absent.
v = [];
e = paramEntry(doc, variable);
if isempty(e); return; end
if isfield(e, 'numeric') && ~isempty(e.numeric); v = e.numeric;
elseif isfield(e, 'count') && ~isempty(e.count); v = e.count;
elseif isfield(e, 'term') && ~isempty(e.term) && ~isempty(ndi.v2.blockOf(e, 'term', 'name')); v = ndi.v2.blockOf(e, 'term', 'name');
elseif isfield(e, 'text') && ~isempty(e.text); v = e.text; end
end

function e = paramEntry(doc, variable)
%PARAMENTRY The entry of a `method` document whose variable's name is VARIABLE.
e = [];
if ~isfield(ndi.v2.blockStruct(doc, 'method'), 'parameters'); return; end   % a method with none
p = ndi.v2.blockOf(doc, 'method', 'parameters');
if isstruct(p); p = num2cell(p); end
for k = 1:numel(p)
    if strcmp(p{k}.variable.name, variable)
        e = p{k};
        return;
    end
end
end

function d = dimensionsOf(b)
%DIMENSIONSOF The document's data.dimensions, as a cell (AMENDMENT 6).
d = {};
if ndi.v2.hasBlock(b, 'data') && isfield(ndi.v2.blockStruct(b, 'data'), 'dimensions')
    d = ndi.v2.entries(ndi.v2.blockOf(b, 'data', 'dimensions'));
end
end

function c = covariateOf(b, name)
%COVARIATEOF The document's covariate whose variable's name is NAME, or [].
c = [];
if ~ndi.v2.hasBlock(b, 'data') || ~isfield(ndi.v2.blockStruct(b, 'data'), 'covariates'); return; end
cs = ndi.v2.entries(ndi.v2.blockOf(b, 'data', 'covariates'));
for k = 1:numel(cs)
    if strcmp(termName(cs{k}.variable), name)
        c = cs{k};
        return;
    end
end
end

function n = termName(t)
n = '';
if iscell(t) && ~isempty(t); t = t{1}; end
if isstruct(t) && isfield(t, 'name'); n = char(t(1).name);
elseif ischar(t) || isstring(t); n = char(t); end
end

function tf = minted(name)
% the term registry in use holds a node for this decided stimulus setting
% term (ndi.migrate.internal.stimulusSettingTerm reads it from there)
t = ndi.migrate.internal.stimulusSettingTerm(name);
tf = isstruct(t) && ~isempty(t.node);
end

function verifyAperture(testCase, report, doc, carrier, code, shape, alignment, removed)
% windowShape CODE on DOC: written as {shape, alignment, central region
% removed} ([aperture shape split three ways], [aperture alignment
% definitions]) where the term registry in use holds the alignment terms'
% nodes; else carried on CARRIER (carry-201)
if minted('aperture alignment') && minted('central region removed')
    testCase.verifyEqual(ndi.v2.blockOf(paramEntry(doc, 'stimulus aperture shape'), ...
        'term', 'node'), shape);
    testCase.verifyEqual(ndi.v2.blockOf(paramEntry(doc, 'aperture alignment'), ...
        'term', 'node'), alignment);
    % a logical entry holds its value in `logical`, which methodParam does not read
    e = paramEntry(doc, 'central region removed');
    testCase.verifyNotEmpty(e, 'no "central region removed" entry');
    if ~isempty(e)
        testCase.verifyEqual(logical(e.logical), removed);
    end
    testCase.verifyEmpty(carriedValue(report, carrier, 'windowShape'));
else
    testCase.verifyEqual(carriedValue(report, carrier, 'windowShape'), code);
end
end

function tf = isItemManipulation(m)
names = {m.document_class.superclasses.class_name};
tf = strcmp(m.document_class.class_name, 'manipulation') && any(strcmp(names, 'item'));
end

function armTermCheck(testCase)
% arm DID's T19 term check for this test, on a schema that has a registry
testCase.assumeTrue(did2.schema.termIndex().present, ...
    'the schema in use has no term registry: nothing to check against');
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end
