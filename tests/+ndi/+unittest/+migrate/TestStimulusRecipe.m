classdef TestStimulusRecipe < matlab.unittest.TestCase
%TESTSTIMULUSRECIPE ndi.migrate.internal.stimulusRecipe: one NewStim
%   parameter set of any recognised kind -> the {term, parameters} recipe of a
%   `method` document. Pure (no did2, no schema, no database).
%
%   Decided by Jess Haley, 2026-10-21 [non-grating stimuli as methods]
%   (did-schema V_eta_method_plan.md): a visual stimulus that is not a grating
%   migrates the same way as a grating -- its term naming the kind, every v1
%   parameter an entry, a parameter with no ontology term taking a label.
%
%   One test, testSpatialPhaseIsDegreesWithTheRadiansAsSource, also builds
%   the `method` document (ndi.migrate.internal.stimulusMethod, did2.build),
%   so it needs a V_eta schema set and is filtered without one;
%   test-eta-migrate.yml and test-eta-migrate-e2e.yml run it with one. Two
%   more, testEveryStimulusSettingTermIsRegistered and
%   testEveryTermTheRecipesWriteIsRegistered, read did-schema's term
%   registry (did2.schema.termIndex) and are filtered the same way.
%
%   THE STIMULUS SETTING TERMS (Waltham-Data-Science/did-schema#89): every
%   (kind, v1 field) row the decisions map is listed in wiredRows below and
%   asserted to carry its registered node; the rows still open and the
%   fields decided to be carried are asserted to be CARRIED (recipe.carried,
%   carry-201, [stimulus parameters by a closed mapping], Jess Haley,
%   2026-12-04), never written as a name-only variable
%   (testNoRecipeWritesANameOnlyVariable counts it over every kind's
%   fixtures); and every v1 field of every kind is read back through the
%   inverse of the mapping and the carried fields
%   (testTheWiredRowsRoundTripToV1, testCarriedKeysRoundTripThroughTheMigrationReport).
%
%   The parameter sets are the Dab / B corpus key sets (census of the corpus
%   zips, 2026-10-21), values transcribed from real documents
%   (412690002a5a4f00_c0d24bd3bf80db54, 4126900a24601cb3_40b1ac1ec3fe452c,
%   4126900d2c0ac1aa_4086d4d285fadbce, 4126900ae617f6a5_40dec51cb9f7a5ca),
%   randState elided to three entries.

    methods (Test)

        function testDenseNoiseCarriesEveryParameter(testCase)
            r = ndi.migrate.internal.stimulusRecipe(noise(), 'stochasticgridstim');
            testCase.verifyEqual(kindName(r.term), 'dense noise');
            vars = variables(r);
            for v = {'stimulus rectangle', 'stimulus background color', 'grid square size', ...
                    'Number of Frames', 'frame rate', 'Random Seed', 'grid color set', ...
                    'grid color weights', 'grid rotation', 'background duration before stimulus', ...
                    'background duration after stimulus', 'color depth'}
                testCase.verifyTrue(any(strcmp(vars, v{1})), ['missing ' v{1}]);
            end
            testCase.verifyFalse(any(strcmp(vars, 'isblank')), 'isblank is the kind, not an entry');
            e = entryOf(r, 'Random Seed');
            testCase.verifyEqual(e.form, 'matrix');
            testCase.verifyEqual(e.variable.node, 'NCIT:C64220');
            testCase.verifyEqual(size(e.value), [3 1]);
            e = entryOf(r, 'grid color set');
            testCase.verifyEqual(e.value, [0 0 0; 255 255 255]);
            testCase.verifyEqual(e.unit.node, 'NCIT:C75765');
            e = entryOf(r, 'stimulus background color');
            testCase.verifyEqual(size(e.value), [1 3], 'a flat vector is written as a row');
            e = entryOf(r, 'Number of Frames');
            testCase.verifyEqual(e.form, 'count');
            e = entryOf(r, 'color depth');
            testCase.verifyEqual([e.value, double(strcmp(e.form, 'count'))], [8 1]);
            e = entryOf(r, 'frame rate');
            testCase.verifyEqual(e.unit.node, 'om:hertz');
        end

        function testAFractionalPixSizeIsCarried(testCase)
            % INVERTED 2026-12-09 from testAFractionalPixSizeTakesNoPixelUnit,
            % which pinned the label 'grid square size (fraction of the
            % rectangle)'. [stimulus parameters by a closed mapping] (Jess Haley, 2026-12-04, did-schema
            % did_v2_go_forward_class_audit.md): a sentinel ([stimulus parameter terms
            % batch 2] V3) is carried, not written under a label
            p = noise();
            p.pixSize = [0.1 0.1];
            r = ndi.migrate.internal.stimulusRecipe(p, 'stochasticgridstim');
            testCase.verifyEmpty(entryOf(r, 'grid square size (fraction of the rectangle)'));
            testCase.verifyEmpty(entryOf(r, 'grid square size'));
            verifyCarried(testCase, r, 'pixSize', [0.1 0.1]);
        end

        function testSparseNoiseIsBlinkingstimWithRandomOrder(testCase)
            % INVERTED 2026-12-11: the term was 'sparse noise' (random 1) or
            % 'sequential grid flash' (random 0). Decided by Jess Haley,
            % 2026-12-11 [stimulus kinds defined] (1): one kind "grid square
            % flash", its order the `presentation order` parameter
            r = ndi.migrate.internal.stimulusRecipe(blinking(1), 'blinkingstim');
            testCase.verifyEqual(kindName(r.term), 'grid square flash');
            testCase.verifyEqual(entryOf(r, 'flashed square color').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'repetition count').value, 30);
            testCase.verifyEqual(entryOf(r, 'inter-flash background duration').unit.node, 'EMPTY:0000260');
            testCase.verifyEqual(entryOf(r, 'presentation order').value, ...
                struct('node', 'NCIT:C60702', 'name', 'Random'));
            testCase.verifyEqual(entryOf(r, 'grid square size').value, [40 40]);
            r0 = ndi.migrate.internal.stimulusRecipe(blinking(0), 'blinkingstim');
            testCase.verifyEqual(kindName(r0.term), 'grid square flash');
            testCase.verifyEqual(entryOf(r0, 'presentation order').value, ...
                struct('node', 'EMPTY:0000544', 'name', 'sequential order'));
        end

        function testANegativeFpsSplitsBgpauseIntoTwoSeconds(testCase)
            % [grid noise and flashed-grid rows], [sequence timing and image
            % rows] (Jess Haley, 2026-12-07): with fps < 0, bgpause(1) is how
            % long each frame is shown (T49 element duration) and bgpause(2)
            % the pause between frames (T40), both in seconds
            p = blinking(1);
            p.fps = -1;
            p.bgpause = [0.25; 0.5];
            r = ndi.migrate.internal.stimulusRecipe(p, 'blinkingstim');
            e = entryOf(r, 'element duration');
            testCase.verifyEqual(e.variable.node, 'EMPTY:0000522');
            testCase.verifyEqual([e.value, double(strcmp(e.unit.node, 'om:second-Time'))], [0.25 1]);
            e = entryOf(r, 'inter-flash background duration');
            testCase.verifyEqual(e.variable.node, 'EMPTY:0000515');
            testCase.verifyEqual([e.value, double(strcmp(e.unit.node, 'om:second-Time'))], [0.5 1]);
            testCase.verifyEmpty(entryOf(r, 'background pause'));
            verifyUniqueVariables(testCase, r);
            % INVERTED 2026-12-09 (the label 'background pause' was pinned):
            % a case no decision covers -- fps < 0 with one number, and fps
            % 0 -- is carried ([stimulus parameters by a closed mapping]),
            % not written under a label
            p.bgpause = 0.25;
            r = ndi.migrate.internal.stimulusRecipe(p, 'blinkingstim');
            testCase.verifyEmpty(entryOf(r, 'background pause'));
            testCase.verifyEmpty(entryOf(r, 'element duration'));
            verifyCarried(testCase, r, 'bgpause', 0.25);
            p.fps = 0;
            r = ndi.migrate.internal.stimulusRecipe(p, 'blinkingstim');
            testCase.verifyEmpty(entryOf(r, 'background pause'));
            verifyCarried(testCase, r, 'bgpause', 0.25);
        end

        function testShapeMovieCarriesItsDisparity(testCase)
            % INVERTED 2026-12-09 from testShapeMovieKeepsItsLabel.
            r = ndi.migrate.internal.stimulusRecipe(shape('disparity', -40), 'shapemoviestim');
            testCase.verifyEqual(kindName(r.term), 'shape movie');
            % `disparity`: T73 is carried ([stimulus parameters by a closed
            % mapping]), not a label, while the term registry in use holds no
            % node for it; once it does ([offset terms minted and color range
            % unit], EMPTY:0000570) it is written in cm
            testCase.verifyEmpty(entryOf(r, 'disparity'));
            if minted('stereoscopic depth offset from screen plane')
                e = entryOf(r, 'stereoscopic depth offset from screen plane');
                testCase.verifyEqual(e.variable.node, 'EMPTY:0000570');
                testCase.verifyEqual(e.value, -40);
            else
                verifyCarried(testCase, r, 'disparity', -40);
            end
            testCase.verifyEqual(entryOf(r, 'interstimulus interval').unit.node, 'om:second-Time');
            testCase.verifyEqual(entryOf(r, 'interstimulus interval').variable.node, 'wikidata:Q16944465');
            testCase.verifyEqual(entryOf(r, 'Number of Frames').value, 160);
            testCase.verifyEqual(entryOf(r, 'virtual pixel scale').variable.node, 'EMPTY:0000521');
            testCase.verifyEmpty(entryOf(r, 'Orientation'));
            testCase.verifyEmpty(entryOf(r, 'background duration after stimulus'), ...
                'an empty dispprefs writes nothing');
            % [B stimulus labels mapped] U1: the swept bar's orientation
            a = ndi.migrate.internal.stimulusRecipe(shape('angle', 22.5), 'shapemoviestim');
            testCase.verifyEqual(entryOf(a, 'Orientation').value, 22.5);
            testCase.verifyEqual(entryOf(a, 'Orientation').variable.node, 'NCIT:C165680');
            testCase.verifyFalse(isequal(a, r));
        end

        function testANarrowBarIsAFlashedBarAndCarriesEveryPeriodicParameter(testCase)
            % [flashed bar] (Jess Haley, 2026-10-22): a 7-px oriented rectangle
            r = ndi.migrate.internal.stimulusRecipe(bar(), 'periodicstim_bars');
            testCase.verifyEqual(r.term, struct('node', 'EMPTY:0000366', 'name', 'flashed bar'));
            % `fixedDur` is carried in every case ([animation and flicker
            % values]; INVERTED 2026-12-09: its label 'fixed duration' was pinned)
            testCase.verifyEmpty(entryOf(r, 'fixed duration'));
            verifyCarried(testCase, r, 'fixedDur', 0);
            testCase.verifyEqual(entryOf(r, 'viewing distance').unit, ...
                struct('node', 'om:centimetre', 'name', 'centimetre'));
            testCase.verifyEqual(entryOf(r, 'viewing distance').variable.node, 'EMPTY:0000496');
            % [spatial phase in degrees] (V_eta_method_plan.md): degrees
            % canonical (T14), the v1 radians kept as the source
            sp = entryOf(r, 'spatial phase');
            testCase.verifyEqual(sp.unit, struct('node', 'om:degree', 'name', 'degree'));
            testCase.verifyEqual(sp.source_unit, struct('node', 'om:radian', 'name', 'radian'));
            wide = bar(); wide.rect = [0 0 800 600];
            testCase.verifyEqual(ndi.migrate.internal.stimulusRecipe(wide, ...
                'periodicstim_bars').term, 'uniform luminance field');
            notRect = bar(); notRect.windowShape = 0;
            testCase.verifyEqual(ndi.migrate.internal.stimulusRecipe(notRect, ...
                'periodicstim_bars').term, 'uniform luminance field');
            % imageType 0 is the value term Uniform ([waveform values from Wikidata])
            testCase.verifyEqual(entryOf(r, 'spatial waveform').value, ...
                struct('node', 'NCIT:C73944', 'name', 'Uniform'));
            testCase.verifyEqual(entryOf(r, 'spatial waveform').form, 'term');
            testCase.verifyEqual(entryOf(r, 'Orientation').value, 180);
            % lineoffset: T72 is carried while the term registry in use holds
            % no node for it (INVERTED 2026-12-09: its label 'line offset'
            % was pinned); once it does ([offset terms minted and color range
            % unit], EMPTY:0000569) it is written in pixels
            testCase.verifyEmpty(entryOf(r, 'line offset'));
            if minted('line stimulus offset from receptive field center')
                testCase.verifyEqual(entryOf(r, ...
                    'line stimulus offset from receptive field center').value, -196);
            else
                verifyCarried(testCase, r, 'lineoffset', -196);
            end
            testCase.verifyEqual(entryOf(r, 'Ordinal Position').value, 1);
            testCase.verifyEqual(entryOf(r, 'pattern high color').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'stimulus rectangle').value, [20 108 820 115]);
            % 22 fields + 2 extras - dispprefs (1 pair) + 1 color depth, less
            % the carried: fixedDur always ([animation and flicker values]),
            % and animType, flickerType, windowShape and lineoffset while the
            % term registry in use holds no node for their terms; written,
            % windowShape is three entries ([aperture shape split three ways])
            pendingFields = {'animType', 'animation type', 1; 'flickerType', 'flicker type', 1; ...
                'windowShape', 'aperture alignment', 3; ...
                'lineoffset', 'line stimulus offset from receptive field center', 1};
            carriedWant = {'fixedDur'};
            n = 24 - 1 + 1 + 1 - 5;
            for k = 1:size(pendingFields, 1)
                if minted(pendingFields{k, 2})
                    n = n + pendingFields{k, 3};
                else
                    carriedWant{end+1} = pendingFields{k, 1}; %#ok<AGROW>
                end
            end
            testCase.verifyEqual(numel(r.parameters), n);
            testCase.verifyEqual(sort({r.carried.field}), sort(carriedWant));
        end

        function testAnUnmappedFieldIsCarriedNotWritten(testCase)
            % INVERTED 2026-12-09 from testAnUnmappedFieldIsStillAnEntryUnderItsV1Name.
            % [stimulus parameters by a closed mapping] (Jess Haley, 2026-12-04, did-schema
            % did_v2_go_forward_class_audit.md):
            % "a v1 field outside the table is not written as a variable but
            % kept on the stimulus as a carried v1 field and counted"
            p = shape('angle', 0);
            p.xposition = 400;
            p.note = 'left eye';
            r = ndi.migrate.internal.stimulusRecipe(p, 'shapemoviestim');
            testCase.verifyEmpty(entryOf(r, 'xposition'));
            testCase.verifyEmpty(entryOf(r, 'note'));
            verifyCarried(testCase, r, 'xposition', 400);
            verifyCarried(testCase, r, 'note', 'left eye');
        end

        function testGratingAndBlankAreGratingRecipePlusTheUnreadKeys(testCase)
            % INVERTED 2026-10-29 from testGratingAndBlankAreGratingRecipeUnchanged.
            % Decided by Jess Haley, 2026-10-27 [unread stimulus parameters
            % are method parameters] ("Q6 yes", did-schema
            % V_eta_go_forward_class_audit.md): a `parameters` key no recipe
            % reads becomes an entry, with a label as its variable when no
            % term fits. gratingRecipe's term and entries come first,
            % unchanged in value; then the keys it does not read.
            g = struct('imageType', 2, 'angle', 90, 'sFrequency', 0.1, ...
                'tFrequency', 4, 'contrast', 1);
            r = ndi.migrate.internal.stimulusRecipe(g, 'grating');
            gr = ndi.migrate.internal.gratingRecipe(g, 'grating');
            testCase.verifyEqual(r.term, gr.term);
            testCase.verifyEqual(arrayfun(@(e) nameOf(e.variable), r.parameters, ...
                'UniformOutput', false), arrayfun(@(e) nameOf(e.variable), ...
                gr.parameters, 'UniformOutput', false), ...
                'a grating with only the keys gratingRecipe reads gains no entry');
            testCase.verifyEqual(entryOf(r, 'Orientation').value, 90);
            % the keys gratingRecipe does not read: periodicstim's rows, else
            % the v1 name as a label
            g.chromhigh = [255 255 255];
            g.nCycles = 3;
            g.mystery = 'x';
            r = ndi.migrate.internal.stimulusRecipe(g, 'grating');
            testCase.verifyEqual(r.term, gr.term);
            testCase.verifyEqual(entryOf(r, 'Orientation').value, 90);
            testCase.verifyEqual(entryOf(r, 'pattern high color').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'pattern high color').unit.node, 'NCIT:C75765');
            testCase.verifyEqual(entryOf(r, 'temporal cycle count').form, 'count');
            testCase.verifyEqual(entryOf(r, 'temporal cycle count').value, 3);
            % a key no row maps is carried (INVERTED 2026-12-09: 'mystery' was
            % pinned as a text entry; [stimulus parameters by a closed mapping])
            testCase.verifyEmpty(entryOf(r, 'mystery'));
            verifyCarried(testCase, r, 'mystery', 'x');
            testCase.verifyEqual(entryOf(r, 'color depth').value, 8);
            % a blank: still 'blank screen'; randState the registered Random
            % Seed, the blank flag no entry
            b = struct('isblank', 1);
            testCase.verifyEqual(kindName(ndi.migrate.internal.stimulusRecipe(b, 'blank').term), ...
                'blank screen');
            testCase.verifyEmpty(ndi.migrate.internal.stimulusRecipe(b, 'blank').parameters);
            b.BG = [127.5 127.5 127.5];
            b.randState = [1; 2; 3];
            r = ndi.migrate.internal.stimulusRecipe(b, 'blank');
            testCase.verifyEqual(kindName(r.term), 'blank screen');
            testCase.verifyEqual(entryOf(r, 'Random Seed').variable.node, 'NCIT:C64220');
            testCase.verifyEqual(entryOf(r, 'Random Seed').value, [1; 2; 3]);
            testCase.verifyEmpty(entryOf(r, 'isblank'));
            % [stimulus parameter terms batch 1] (T3): a blank keeps what was
            % shown (BG, rect, fps) through the grid class's rows; the grid-only
            % keys it inherited, and its angle ([a blank's angle carried with
            % its grid keys]), keep their v1 names
            e = entryOf(r, 'stimulus background color');
            testCase.verifyEqual(e.variable.node, 'EMPTY:0000492');
            testCase.verifyEqual(e.value, [127.5 127.5 127.5]);
            testCase.verifyEqual(e.unit.node, 'NCIT:C75765');
            testCase.verifyEmpty(entryOf(r, 'BG'));
            b.rect = [0 0 800 600]; b.fps = 60; b.N = 1; b.angle = 30;
            b.dist = [1 1]; b.pixSize = [50 50]; b.values = [0 0 0; 255 255 255];
            r = ndi.migrate.internal.stimulusRecipe(b, 'blank');
            testCase.verifyEqual(entryOf(r, 'stimulus rectangle').variable.node, 'EMPTY:0000491');
            testCase.verifyEqual(entryOf(r, 'frame rate').variable.node, 'wikidata:Q119565');
            % INVERTED 2026-12-09: the grid-only keys were pinned as entries
            % under their v1 names; [stimulus parameter terms batch 1] (T3)
            % and [stimulus parameters by a closed mapping] carry them
            for carried = {'N', 'angle', 'dist', 'pixSize', 'values'}
                testCase.verifyEmpty(entryOf(r, carried{1}), [carried{1} ' is written']);
                verifyCarried(testCase, r, carried{1}, b.(carried{1}));
            end
            verifyUniqueVariables(testCase, r);
        end

        function testAKindWithNoRecipeIsAnError(testCase)
            testCase.verifyError(@() ndi.migrate.internal.stimulusRecipe( ...
                struct('M', 200), 'unrecognised'), 'ndi:migrate:stimulusRecipe:kind');
        end

        function testSpatialPhaseIsDegreesWithTheRadiansAsSource(testCase)
            p = bar(); p.sPhaseShift = pi / 2;
            r = ndi.migrate.internal.stimulusRecipe(p, 'periodicstim_bars');
            sp = entryOf(r, 'spatial phase');
            testCase.verifyEqual(sp.variable.node, 'EMPTY:0000497');
            testCase.verifyEqual(sp.value, 90, 'AbsTol', 1e-12);
            % [numeric shape details] (1): the v1 number is passed as a number
            testCase.verifyClass(sp.source_value, 'double');
            testCase.verifyEqual(sp.source_value, pi / 2, 'AbsTol', 1e-15);
            testCase.verifyEqual(sp.source_unit.node, 'om:radian');
            % and the method document carries it (did2.build: needs the schema)
            testCase.assumeTrue(~isempty(which('did2.schema.cache')) && ...
                did2.schema.cache.shared().hasClass('entity'), ...
                'no V_eta schema set (did-schema #88, `entity`) where did2.schema.cache looks');
            m = ndi.migrate.internal.stimulusMethod(r, 'sess_1', '2025-01-01T00:00:00.000Z');
            prm = ndi.v2.blockOf(m, 'method', 'parameters');
            if iscell(prm); prm = [prm{:}]; end
            k = find(arrayfun(@(e) strcmp(e.variable.name, 'spatial phase'), prm), 1);
            testCase.verifyNotEmpty(k);
            testCase.verifyEqual(prm(k).numeric, 90, 'AbsTol', 1e-12);
            testCase.verifyEqual(prm(k).source_numeric, pi / 2, 'AbsTol', 1e-15);
            testCase.verifyEqual(prm(k).source_unit.node, 'om:radian');
        end

        function testAHartleyStimulusCarriesItsRawParameters(testCase)
            % [Hartley without enumeration] (Jess Haley, 2026-10-22).
            % INVERTED 2026-12-09 from testAHartleyStimulusKeepsItsRawParameters:
            % [stimulus parameter terms batch 2] V4 and [stimulus parameters
            % by a closed mapping] carry a Hartley stimulus with no
            % enumeration's settings; none is written as a label
            r = ndi.migrate.internal.stimulusRecipe(struct('M', 200, 'K_absmax', 20, ...
                'sfmax', 5), 'hartleystim');
            testCase.verifyEqual(r.term, 'Hartley stimulus');
            testCase.verifyEmpty(r.parameters);
            verifyCarried(testCase, r, 'M', 200);
            verifyCarried(testCase, r, 'K_absmax', 20);
            verifyCarried(testCase, r, 'sfmax', 5);
        end

        function testHartleyGeneratorSettingsTakeTheDisplayVariables(testCase)
            % [Hartley settings on the inline method] (Jess Haley,
            % 2026-10-30): the generator keys the shared basis does not read,
            % as the presentation manipulation's inline method parameters
            r = ndi.migrate.internal.stimulusRecipe(struct( ...
                'rect', [-7 -138 793 662], 'distance', 30, ...
                'chromhigh', [255 255 255], 'reps', 2, ...
                'randState', [0.1 0.2 0.3], 'mystery', 4), 'hartley_generator');
            testCase.verifyEqual(entryOf(r, 'stimulus rectangle').value, [-7 -138 793 662]);
            testCase.verifyEqual(entryOf(r, 'stimulus rectangle').unit.node, 'om:pixel');
            testCase.verifyEqual(entryOf(r, 'viewing distance').value, 30);
            testCase.verifyEqual(entryOf(r, 'viewing distance').unit.node, 'om:centimetre');
            testCase.verifyEqual(entryOf(r, 'pattern high color').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'repetition count').form, 'count');
            testCase.verifyEqual(entryOf(r, 'repetition count').value, 2);
            testCase.verifyEqual(entryOf(r, 'repetition count').variable.node, 'EMPTY:0000514');
            seed = entryOf(r, 'Random Seed');
            testCase.verifyEqual(seed.variable.node, 'NCIT:C64220');
            testCase.verifyEqual(size(seed.value), [3 1], 'randState is a column');
            % a key no row names is carried (INVERTED 2026-12-09: it was
            % pinned as an entry under its v1 name)
            testCase.verifyEmpty(entryOf(r, 'mystery'));
            verifyCarried(testCase, r, 'mystery', 4);
        end

        % ======== NewStim generators with no corpus document (2026-11-25) ====
        % Decided by Jess Haley, 2026-10-21 [non-grating stimuli as methods]:
        % every visual non-grating stimulus is one method, its term naming
        % the kind, every v1 parameter an entry. The parameter sets are the
        % NewStim writers' own defaults (VH-Lab/vhlab-NewStim-matlab
        % 0ae6822, each constructor's default_p, read by NDI's
        % NewStimStims.readmetadatafromfile through getparameters), sent
        % through jsonencode / jsondecode as NDI's document store does.

        function testCentreSurroundSpotCarriesEveryParameter(testCase)
            p = centreSurround();
            r = ndi.migrate.internal.stimulusRecipe(p, 'centersurroundstim');
            testCase.verifyEqual(r.term, 'centre-surround spot');
            e = entryOf(r, 'stimulus center position');
            testCase.verifyEqual(e.value, [100 100]);
            testCase.verifyEqual(e.unit.node, 'om:pixel');
            testCase.verifyEqual(entryOf(r, 'center radius').value, 50);
            testCase.verifyEqual(entryOf(r, 'center color').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'center color').unit.node, 'NCIT:C75765');
            % FGs: T59 "surround color" ([center-surround and polygon rows];
            % INVERTED 2026-12-16: FGs was pinned as carried while T59 was open)
            testCase.verifyEqual(entryOf(r, 'surround color').value, [0 0 0]);
            testCase.verifyEqual(entryOf(r, 'surround color').variable.node, 'EMPTY:0000590');
            testCase.verifyEqual(entryOf(r, 'surround color').unit.node, 'NCIT:C75765');
            testCase.verifyEmpty(entryOf(r, 'surround colour'));
            verifyNotCarried(testCase, r, 'FGs');
            testCase.verifyEqual(entryOf(r, 'Duration').value, 0.5);
            testCase.verifyEqual(entryOf(r, 'Duration').unit.node, 'om:second-Time');
            testCase.verifyEqual(entryOf(r, 'center onset lag').unit.node, 'om:second-Time');
            testCase.verifyEqual(entryOf(r, 'color depth').value, 8);
            % the writer's sentinels (loadstim.m): -1 is "no surround" and
            % "never"; a sentinel is carried ([stimulus parameter terms batch
            % 2] V3; INVERTED 2026-12-09: their labels were pinned)
            testCase.verifyEmpty(entryOf(r, 'surround radius (below 0: no surround)'));
            testCase.verifyEmpty(entryOf(r, 'centre offset lag (0 or below: never)'));
            testCase.verifyEmpty(entryOf(r, 'surround offset lag (0 or below: never)'));
            testCase.verifyEmpty(entryOf(r, 'surround radius'));
            verifyCarried(testCase, r, 'surrradius', -1);
            verifyCarried(testCase, r, 'lagoff', -1);
            verifyCarried(testCase, r, 'surrlagoff', -1);
            % 12 fields + color depth (dispprefs empty: no entry), less the 3
            % carried sentinels
            testCase.verifyEqual(numel(r.parameters), 13 - 3);
            % a real surround and a real offset lag take their units and terms
            p.surrradius = 80; p.lagoff = 0.25; p.surrlagoff = 0.3;
            r = ndi.migrate.internal.stimulusRecipe(p, 'centersurroundstim');
            testCase.verifyEqual(entryOf(r, 'surround radius').unit.node, 'om:pixel');
            testCase.verifyEqual(entryOf(r, 'surround radius').variable.node, 'EMPTY:0000530');
            testCase.verifyEqual(entryOf(r, 'center offset lag').value, 0.25);
            testCase.verifyEqual(entryOf(r, 'center offset lag').unit.node, 'om:second-Time');
            testCase.verifyEqual(entryOf(r, 'center offset lag').variable.node, 'EMPTY:0000533');
            testCase.verifyEqual(entryOf(r, 'surround offset lag').variable.node, 'EMPTY:0000535');
        end

        function testGliderNoiseCarriesEveryParameter(testCase)
            p = glider();
            r = ndi.migrate.internal.stimulusRecipe(p, 'glidergridstim');
            testCase.verifyEqual(r.term, 'glider noise');
            testCase.verifyEqual(entryOf(r, 'glider grid color for value -1').value, [0 0 0]);
            testCase.verifyEqual(entryOf(r, 'glider grid color for value +1').value, [255 255 255]);
            % T43's variable is registered; its six value terms are still open,
            % so the code is written as a count, as before
            testCase.verifyEqual(entryOf(r, 'glider correlator').form, 'count');
            testCase.verifyEqual(entryOf(r, 'glider correlator').variable.node, 'EMPTY:0000518');
            testCase.verifyEqual(entryOf(r, 'glider correlator sign').value, ...
                struct('node', 'EMPTY:0000543', 'name', 'positive correlation'));
            % correlator_version: row T45 is still open, so it is carried
            % (INVERTED 2026-12-09: the label 'correlator version' was pinned)
            testCase.verifyEmpty(entryOf(r, 'correlator version'));
            verifyCarried(testCase, r, 'correlator_version', 1);
            testCase.verifyEqual(entryOf(r, 'grid square size').value, [50 50]);
            testCase.verifyEqual(entryOf(r, 'stimulus rectangle').value, [0 0 500 100]);
            testCase.verifyEqual(entryOf(r, 'frame rate').unit.node, 'om:hertz');
            seed = entryOf(r, 'Random Seed');
            testCase.verifyEqual(seed.variable.node, 'NCIT:C64220');
            testCase.verifyEqual(size(seed.value), [35 1], 'rand(''state'') is 35 x 1');
            % 12 fields + color depth (dispprefs empty: no entry), less the
            % carried correlator_version
            testCase.verifyEqual(numel(r.parameters), 13 - 1);
            p.correlator_sign = -1;
            testCase.verifyEqual(entryOf(ndi.migrate.internal.stimulusRecipe(p, ...
                'glidergridstim'), 'glider correlator sign').value, ...
                struct('node', 'EMPTY:0000542', 'name', 'negative correlation'));
        end

        function testPolygonOffsetsFollowItsUnits(testCase)
            p = polygon();
            r = ndi.migrate.internal.stimulusRecipe(p, 'polygonstim');
            testCase.verifyEqual(r.term, 'polygon');
            testCase.verifyEqual(entryOf(r, 'polygon figure points').value, [10 5]);
            testCase.verifyEqual(entryOf(r, 'polygon figure points').unit.node, 'om:pixel', ...
                'drawpoly draws points in pixels whatever units says');
            % degree carries its registered node (T19; VH-Lab/NDI-matlab#1399;
            % the name 'degree' was pinned)
            testCase.verifyEqual(entryOf(r, 'figure offset').unit, ...
                struct('node', 'om:degree', 'name', 'degree'), 'units 0: degrees');
            testCase.verifyEqual(entryOf(r, 'figure offset across orientation').unit, ...
                struct('node', 'om:degree', 'name', 'degree'));
            testCase.verifyEqual(entryOf(r, 'viewing distance').unit.node, 'om:centimetre');
            testCase.verifyEqual(entryOf(r, 'Duration').value, 5);
            % foreground: T64 "foreground color" ([center-surround and polygon
            % rows]; INVERTED 2026-12-16: it was pinned as carried while T64
            % was open)
            testCase.verifyEqual(entryOf(r, 'foreground color').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'foreground color').variable.node, 'EMPTY:0000591');
            testCase.verifyEqual(entryOf(r, 'foreground color').unit.node, 'NCIT:C75765');
            testCase.verifyEmpty(entryOf(r, 'foreground colour'));
            verifyNotCarried(testCase, r, 'foreground');
            testCase.verifyEqual(entryOf(r, 'polygon figure type').value, ...
                struct('node', 'NCIT:C48347', 'name', 'Rectangle'));
            % [center-surround and polygon rows]: `units` is not its own entry;
            % the offsets' unit says it
            testCase.verifyEmpty(entryOf(r, 'offset units'));
            testCase.verifyEmpty(entryOf(r, 'units'));
            % 15 fields - units + color depth
            testCase.verifyEqual(numel(r.parameters), 15);
            p.units = 1;
            r = ndi.migrate.internal.stimulusRecipe(p, 'polygonstim');
            testCase.verifyEqual(entryOf(r, 'figure offset').unit.node, 'om:pixel', 'units 1: pixels');
            testCase.verifyEmpty(entryOf(r, 'offset units'));
            % a polygon (shape 1): N x 2 points keep their shape
            p.shape = 1; p.points = [0 0; 10 0; 0 10];
            r = ndi.migrate.internal.stimulusRecipe(p, 'polygonstim');
            testCase.verifyEqual(entryOf(r, 'polygon figure points').value, [0 0; 10 0; 0 10]);
            testCase.verifyEqual(entryOf(r, 'polygon figure type').value, ...
                struct('node', 'NCIT:C73492', 'name', 'Polygon'));
            % with no offset to carry the unit, `units` is carried, so the v1
            % value is not lost (INVERTED 2026-12-09: the label 'offset
            % units' was pinned)
            q = rmfield(p, {'offsetxy', 'offsettheta'});
            r = ndi.migrate.internal.stimulusRecipe(q, 'polygonstim');
            testCase.verifyEmpty(entryOf(r, 'offset units'));
            verifyCarried(testCase, r, 'units', 1);
        end

        function testSoundIsAMethodWithItsFileNameAsText(testCase)
            % [stimulus kinds extend to any recipe] (Jess Haley, 2026-11-30)
            p = viaJson(struct('filename', 'tone.wav', 'background', [128 128 128], ...
                'dispprefs', {{'BGpretime', 1}}));
            r = ndi.migrate.internal.stimulusRecipe(p, 'wavsound');
            testCase.verifyEqual(r.term, 'sound stimulus');
            e = entryOf(r, 'File name');
            testCase.verifyEqual(e.form, 'text');
            testCase.verifyEqual(e.value, 'tone.wav');
            testCase.verifyEqual(e.variable.node, 'EDAM:data_1050');
            testCase.verifyEqual(entryOf(r, 'stimulus background color').unit.node, 'NCIT:C75765');
            testCase.verifyEqual(entryOf(r, 'background duration before stimulus').value, 1);
            % 2 fields + 1 display preference + color depth
            testCase.verifyEqual(numel(r.parameters), 4);
            verifyUniqueVariables(testCase, r);
        end

        function testImageAndMovieKindsTakeTheirUnitsAndFileNames(testCase)
            % [image and movie stimuli as one method] (Jess Haley, 2026-11-30)
            p = viaJson(struct('chromhigh', 255*[1 1 1], 'chromlow', [0 0 0], ...
                'rect', [0 0 1024 768], 'contrast', 1, 'background', 0.5, ...
                'loops', 0, 'imgnumber', 20, 'pause', 500, 'blankpause', 1860, ...
                'buffer', 10, 'seed', 1, 'prefix', 'frame', ...
                'dir', '/Users/vhlab/Documents/depackaged', 'dispprefs', {{}}));
            r = ndi.migrate.internal.stimulusRecipe(p, 'imagebufferstim');
            testCase.verifyEqual(r.term, 'buffered image sequence');
            testCase.verifyEqual(entryOf(r, 'element duration').unit.node, 'om:millisecond-Time');
            testCase.verifyEqual(entryOf(r, 'element duration').value, 500);
            testCase.verifyEqual(entryOf(r, 'blank duration between images').value, 1860);
            seed = entryOf(r, 'Random Seed');
            testCase.verifyEqual(seed.variable.node, 'NCIT:C64220');
            testCase.verifyEqual(seed.form, 'count');
            testCase.verifyEqual(entryOf(r, 'File name').form, 'text');
            testCase.verifyEqual(entryOf(r, 'File name').value, 'frame');
            testCase.verifyEqual(entryOf(r, 'Directory name').value, ...
                '/Users/vhlab/Documents/depackaged');
            % background keeps its number with no unit while the term registry
            % in use holds no node for the unit "fraction of the low-to-high
            % color range"; once it does ([offset terms minted and color range
            % unit], EMPTY:0000571) the number is written in that unit
            e = entryOf(r, 'stimulus background color');
            if minted('fraction of the low-to-high color range')
                testCase.verifyEqual(e.value, 0.5);
                testCase.verifyEqual(e.unit.node, 'EMPTY:0000571');
            else
                testCase.verifyEqual([e.value, double(isempty(e.unit))], [0.5 1]);
            end
            % 13 fields + color depth (dispprefs empty: no entry)
            testCase.verifyEqual(numel(r.parameters), 14);
            verifyUniqueVariables(testCase, r);
            % a field the table does not name is carried (INVERTED
            % 2026-12-09: it was pinned as an entry under its v1 name)
            p.distance = 57;
            r = ndi.migrate.internal.stimulusRecipe(p, 'imagebufferstim');
            testCase.verifyEmpty(entryOf(r, 'distance'));
            verifyCarried(testCase, r, 'distance', 57);

            q = viaJson(struct('repeat', 5, 'repeat_interval', 0.2, 'BG', [0 0 0], ...
                'dirname', 'images/flash', 'onsets', [0 0.0167], ...
                'durations', [0.0167 0.0167], 'rect', [0 0 800 600], ...
                'intensity', 1, 'dispprefs', {{}}));
            r = ndi.migrate.internal.stimulusRecipe(q, 'flashimageseqstim');
            testCase.verifyEqual(entryOf(r, 'onset time').value, [0 0.0167]);
            testCase.verifyEqual(entryOf(r, 'onset time').unit.node, 'om:second-Time');
            testCase.verifyEqual(entryOf(r, 'onset time').variable.node, 'EMPTY:0000368');
            testCase.verifyEqual(entryOf(r, 'element duration').value, [0.0167 0.0167]);
            testCase.verifyEqual(entryOf(r, 'Directory name').form, 'text');
            testCase.verifyEqual(entryOf(r, 'image intensity factor').value, 1);
            verifyUniqueVariables(testCase, r);

            q = viaJson(struct('filename', 'clip.mov', 'rect', [400 300 401 301], ...
                'background', [128 128 128], 'dispprefs', {{}}));
            r = ndi.migrate.internal.stimulusRecipe(q, 'quicktimestim');
            testCase.verifyEqual(r.term, 'movie');
            testCase.verifyEqual(entryOf(r, 'File name').value, 'clip.mov');

            q = viaJson(struct('rect', [0 0 200 200], 'BG', [128 128 128], ...
                'dirname', 'images/seq', 'fps', 1, 'number_of_images', 5, ...
                'dispprefs', {{}}));
            r = ndi.migrate.internal.stimulusRecipe(q, 'imageseq');
            testCase.verifyEqual(r.term, 'image sequence');
            testCase.verifyEqual(entryOf(r, 'image count').form, 'count');
            testCase.verifyEqual(entryOf(r, 'image count').variable.node, 'EMPTY:0000524');
            testCase.verifyEqual(entryOf(r, 'frame rate').unit.node, 'om:hertz');

            q = viaJson(struct('script', struct('stimscript', 'periodicscript'), ...
                'dispprefs', {{}}));
            r = ndi.migrate.internal.stimulusRecipe(q, 'combinemoviestim');
            testCase.verifyEqual(r.term, 'combined movie');
            % INVERTED 2026-12-09 (it was pinned as a JSON text entry): the
            % script has no row, so it is carried with its v1 value
            testCase.verifyEmpty(entryOf(r, 'script'));
            verifyCarried(testCase, r, 'script', struct('stimscript', 'periodicscript'));
        end

        function testRcgratingWritesTheListsAndCarriesTheBaseGrating(testCase)
            % [rcgrating follows Hartley without enumeration] (Jess Haley,
            % 2026-11-30): the base grating's settings and the three lists.
            % INVERTED 2026-12-09 from
            % testRcgratingCarriesTheListsAndThePrefixedBaseGrating, which
            % pinned 'base grating <name>' labels: [stimulus parameter terms
            % batch 2] V4 and [stimulus parameters by a closed mapping] carry
            % the base grating (`baseps`) whole
            p = viaJson(struct('baseps', bar(), 'reps', 2, 'order', 1, ...
                'pausebetweenreps', 1, 'dur', 0.1, ...
                'orientations', 0:22.5:180-22.5, ...
                'spatialfrequencies', [0.025 0.05 0.1 0.2 0.4 0.8], ...
                'spatialphases', 0:pi/4:2*pi-pi/4, 'randState', (1:35)' / 36, ...
                'dispprefs', {{}}));
            r = ndi.migrate.internal.stimulusRecipe(p, 'rcgratingstim');
            testCase.verifyEqual(r.term, 'reverse-correlation grating');
            testCase.verifyEqual(entryOf(r, 'Orientation').value, 0:22.5:180-22.5);
            testCase.verifyEqual(entryOf(r, 'Orientation').form, 'matrix');
            testCase.verifyEqual(entryOf(r, 'spatial phase').unit.node, 'om:radian');
            testCase.verifyEqual(entryOf(r, 'Spatial Frequency').value, [0.025 0.05 0.1 0.2 0.4 0.8]);
            testCase.verifyEqual(size(entryOf(r, 'Random Seed').value), [35 1]);
            testCase.verifyEqual(entryOf(r, 'repetition count').value, 2);
            testCase.verifyEqual(entryOf(r, 'element duration').unit.node, 'om:second-Time');
            testCase.verifyEqual(entryOf(r, 'presentation order').value, ...
                struct('node', 'NCIT:C60702', 'name', 'Random'));
            testCase.verifyEqual(entryOf(r, 'pause between repetitions').variable.node, 'EMPTY:0000520');
            % the base grating is carried whole, its v1 value unchanged
            for v = {'base grating orientation', 'base grating spatial frequency', ...
                    'base grating line offset', 'baseps', 'bit depth'}
                testCase.verifyEmpty(entryOf(r, v{1}), [v{1} ' is written']);
            end
            verifyCarried(testCase, r, 'baseps', p.baseps);
            testCase.verifyNumElements(r.carried, 1);
            verifyUniqueVariables(testCase, r);
            % 8 own fields (dispprefs empty: no entry; no colour: no depth)
            testCase.verifyEqual(numel(r.parameters), 8);
        end

        % ======== the stimulus setting terms (did-schema #89) ===============
        % The decision lines that name STIMULUS_PARAMETER_TERMS.md (Jess
        % Haley, 2026-12-04 and 2026-12-07, did-schema
        % did_v2_go_forward_class_audit.md), built in did-schema c3f23aef and
        % empty-ontology 98137676. Builds Waltham-Data-Science/did-schema#89.

        function testEachWiredRowCarriesItsRegisteredNode(testCase)
            % every (kind, v1 field) row the decisions map, on a fixture that
            % holds the field: the entry's variable is the registered term
            rows = wiredRows();
            fx = kindFixtures();
            n = 0;
            for k = 1:size(rows, 1)
                [kind, field, name, node] = rows{k, :};
                p = fx.(kind);
                testCase.assertTrue(isfield(p, field), sprintf('fixture %s lacks %s', kind, field));
                r = ndi.migrate.internal.stimulusRecipe(p, kind);
                e = entryOf(r, name);
                testCase.verifyNotEmpty(e, sprintf('%s.%s: no entry "%s"', kind, field, name));
                if isempty(e); continue; end
                testCase.verifyEqual(e.variable, struct('node', node, 'name', name), ...
                    sprintf('%s.%s', kind, field));
                n = n + 1;
            end
            fprintf('WIRED ROWS: %d (kind, v1 field) rows checked\n', n);
            testCase.verifyEqual(n, size(rows, 1));
        end

        function testNumberCodesAreValueTerms(testCase)
            % [stimulus parameter terms batch 2] V2: a NewStim number code is
            % the registered value term of that code; a code no decision names
            % is written as before
            want = {0, 'NCIT:C73944'; 1, 'wikidata:Q1136640'; 2, 'wikidata:Q207527'; ...
                    3, 'wikidata:Q1257456'; 4, 'wikidata:Q141351330'; 5, 'wikidata:Q1742397'; ...
                    6, 'EMPTY:0000545'; 7, 'EMPTY:0000546'; 8, 'EMPTY:0000547'};
            p = bar();
            for k = 1:size(want, 1)
                p.imageType = want{k, 1};
                e = entryOf(ndi.migrate.internal.stimulusRecipe(p, 'periodicstim_other'), ...
                    'spatial waveform');
                testCase.verifyEqual(e.form, 'term');
                testCase.verifyEqual(e.value.node, want{k, 2}, sprintf('imageType %d', want{k, 1}));
            end
            % a code no decision names is carried (INVERTED 2026-12-09: the
            % label 'image type' was pinned)
            p.imageType = 9;
            r = ndi.migrate.internal.stimulusRecipe(p, 'periodicstim_other');
            testCase.verifyEmpty(entryOf(r, 'spatial waveform'));
            testCase.verifyEmpty(entryOf(r, 'image type'));
            verifyCarried(testCase, r, 'imageType', 9);
            % the grating's waveform (gratingRecipe): sine and square wave
            g = ndi.migrate.internal.stimulusRecipe(struct('imageType', 1, 'angle', 0), 'grating');
            testCase.verifyEqual(entryOf(g, 'spatial waveform').value, ...
                struct('node', 'wikidata:Q1136640', 'name', 'square wave'));
            % rcgratingstim `order` and `test` ([a yes/no setting is logical])
            q = rcgrating();
            q.order = 0; q.test = 1;
            r = ndi.migrate.internal.stimulusRecipe(q, 'rcgratingstim');
            testCase.verifyEqual(entryOf(r, 'presentation order').value.node, 'EMPTY:0000544');
            e = entryOf(r, 'single-element test mode');
            testCase.verifyEqual(e.form, 'logical');
            testCase.verifyEqual(e.value, true);
            testCase.verifyEqual(e.variable.node, 'EMPTY:0000527');
            q.order = 2; q.test = 3;
            r = ndi.migrate.internal.stimulusRecipe(q, 'rcgratingstim');
            % an unknown code, and a yes/no setting that is not 0 or 1, are
            % carried (INVERTED 2026-12-09: 'random order' and 'test mode'
            % were pinned as labels)
            testCase.verifyEmpty(entryOf(r, 'random order'));
            testCase.verifyEmpty(entryOf(r, 'test mode'));
            verifyCarried(testCase, r, 'order', 2);
            verifyCarried(testCase, r, 'test', 3);
            % glider sign: an unknown sign is carried (the label 'correlator
            % sign' was pinned)
            gl = glider(); gl.correlator_sign = 0;
            r = ndi.migrate.internal.stimulusRecipe(gl, 'glidergridstim');
            testCase.verifyEmpty(entryOf(r, 'correlator sign'));
            verifyCarried(testCase, r, 'correlator_sign', 0);
        end

        function testProfileSmoothingIsAFractionOfTheCycle(testCase)
            % [distance, phase, smoothing and background time rows] (T21):
            % (nSmoothPixels + 1) / 255 in om:one, the written value the source;
            % polygonstim's `smooth` stays pixels (T21b); bar width is om:one
            p = bar(); p.nSmoothPixels = 4;
            r = ndi.migrate.internal.stimulusRecipe(p, 'periodicstim_bars');
            e = entryOf(r, 'profile smoothing width');
            testCase.verifyEqual(e.variable.node, 'EMPTY:0000498');
            testCase.verifyEqual(e.value, 5 / 255, 'AbsTol', 1e-15);
            testCase.verifyEqual(e.unit, struct('node', 'om:one', 'name', 'one'));
            testCase.verifyEqual(e.source_value, 4);
            testCase.verifyEmpty(entryOf(r, 'smoothing width'));
            testCase.verifyEqual(entryOf(r, 'bar width').unit.node, 'om:one');
            e = entryOf(ndi.migrate.internal.stimulusRecipe(polygon(), 'polygonstim'), ...
                'image smoothing width');
            testCase.verifyEqual([e.value, double(strcmp(e.unit.node, 'om:pixel'))], [2 1]);
        end

        function testOpenAndCarriedRowsAreCarried(testCase)
            % INVERTED 2026-12-09 from testOpenAndCarriedRowsAreWrittenAsBefore,
            % which pinned each of these as a name-only (label) variable.
            % Decided by Jess Haley, 2026-12-04 [stimulus parameters by a
            % closed mapping] (did-schema did_v2_go_forward_class_audit.md):
            % "a v1 field outside the table is not written as a variable but
            % kept on the stimulus as a carried v1 field and counted, so
            % nothing is lost and no unregistered name is written". Rows still
            % open in #89 (T25, T26, T27's split, T45, T72, T73) and
            % the fields decided to be carried are in recipe.carried (carry-201)
            p = bar(); p.stimnum = 7;
            r = ndi.migrate.internal.stimulusRecipe(p, 'periodicstim_bars');
            for v = {'window shape', 'fixed duration', 'line offset', 'stimulus number'}
                testCase.verifyEmpty(entryOf(r, v{1}), [v{1} ' is written as a label']);
            end
            % carried while the term registry in use holds no node for its
            % term (fixedDur always, [animation and flicker values])
            pendingFields = {'animType', 'animation type'; 'flickerType', 'flicker type'; ...
                'windowShape', 'aperture alignment'; ...
                'lineoffset', 'line stimulus offset from receptive field center'};
            verifyCarried(testCase, r, 'fixedDur', p.fixedDur);
            for k = 1:size(pendingFields, 1)
                if ~minted(pendingFields{k, 2})
                    testCase.verifyEmpty(entryOf(r, pendingFields{k, 2}), ...
                        [pendingFields{k, 2} ' is written with no node']);
                    verifyCarried(testCase, r, pendingFields{k, 1}, p.(pendingFields{k, 1}));
                end
            end
            % the low-to-high unit: the variables are registered, the number
            % is kept with no unit until the unit has its node
            if ~minted('fraction of the low-to-high color range')
                for v = {'stimulus background color', 'stimulus backdrop color', 'bar color'}
                    testCase.verifyEmpty(entryOf(r, v{1}).unit, [v{1} ': its unit is still open']);
                end
            end
            % linenumber and stimnum both mean Ordinal Position ([B stimulus
            % labels mapped] U3); on one stimulus the second is carried
            testCase.verifyEqual(entryOf(r, 'Ordinal Position').value, 1);
            verifyCarried(testCase, r, 'stimnum', 7);
            verifyUniqueVariables(testCase, r);
            % B's xposition / yposition ([B stimulus labels mapped] U2)
            g = struct('imageType', 2, 'angle', 0, 'xposition', 400, 'yposition', 300);
            r = ndi.migrate.internal.stimulusRecipe(g, 'grating');
            testCase.verifyEmpty(entryOf(r, 'xposition'));
            verifyCarried(testCase, r, 'xposition', 400);
            verifyCarried(testCase, r, 'yposition', 300);
            % a display preference other than BGpretime / BGposttime is carried
            % as 'dispprefs.<name>' (the label 'display preference custom' was
            % pinned); BGpretime keeps its registered term
            s = noise(); s.dispprefs = {'BGpretime'; 1; 'custom'; 2};
            r = ndi.migrate.internal.stimulusRecipe(s, 'stochasticgridstim');
            testCase.verifyEmpty(entryOf(r, 'display preference custom'));
            verifyCarried(testCase, r, 'dispprefs.custom', 2);
            testCase.verifyEqual(entryOf(r, 'background duration before stimulus').variable.node, ...
                'EMPTY:0000500');
            % a display preference list that is not {name, value, ...} with
            % distinct text names is carried whole, as v1 held it
            s.dispprefs = {'BGpretime'; 1; 'BGpretime'; 2};
            r = ndi.migrate.internal.stimulusRecipe(s, 'stochasticgridstim');
            testCase.verifyEmpty(entryOf(r, 'background duration before stimulus'));
            verifyCarried(testCase, r, 'dispprefs', s.dispprefs);
            s.dispprefs = {'BGpretime'; 1; 'custom'};
            r = ndi.migrate.internal.stimulusRecipe(s, 'stochasticgridstim');
            verifyCarried(testCase, r, 'dispprefs', s.dispprefs);
        end

        function testNoRecipeWritesANameOnlyVariable(testCase)
            % [stimulus parameters by a closed mapping] (Jess Haley,
            % 2026-12-04) and [every variable binding required]: no recipe
            % output has a parameter whose variable lacks a node. Over every
            % kind's fixtures (kindFixtures), the extra cases of the round
            % trip, and the cases that exercise each carry path (open rows,
            % sentinels, unknown codes, unmapped keys, display preferences,
            % the base grating, a Hartley stimulus with no enumeration).
            % DENOMINATOR first: recipes, parameters and carried keys.
            cases = carryCases();
            nRecipes = 0; nParams = 0; nCarried = 0;
            nameOnly = {};
            keys = {};
            for c = 1:size(cases, 1)
                r = ndi.migrate.internal.stimulusRecipe(cases{c, 2}, cases{c, 1});
                nRecipes = nRecipes + 1;
                for k = 1:numel(r.parameters)
                    nParams = nParams + 1;
                    v = r.parameters(k).variable;
                    if ~(isstruct(v) && isfield(v, 'node') && ~isempty(v.node))
                        nameOnly{end+1} = sprintf('%s: %s', cases{c, 1}, nameOf(v)); %#ok<AGROW>
                    end
                end
                nCarried = nCarried + numel(r.carried);
                keys = [keys, cellfun(@(f) [cases{c, 1} '.' f], {r.carried.field}, ...
                    'UniformOutput', false)]; %#ok<AGROW>
            end
            distinctKeys = unique(cellfun(@(k) k(find(k == '.', 1) + 1:end), keys, ...
                'UniformOutput', false));
            fprintf(['NAME-ONLY VARIABLES: %d recipe(s) over %d kind(s), %d parameter(s), ' ...
                '%d name-only; %d key(s) carried (%d distinct (kind, key), %d distinct ' ...
                'key): %s\n'], nRecipes, numel(unique(cases(:, 1))), nParams, ...
                numel(nameOnly), nCarried, numel(unique(keys)), numel(distinctKeys), ...
                strjoin(distinctKeys, ', '));
            testCase.verifyGreaterThan(nParams, 200, 'the denominator: parameters were read');
            testCase.verifyTrue(all(ismember(fieldnames(kindFixtures()), cases(:, 1))), ...
                'every kind is covered');
            testCase.verifyEmpty(nameOnly, strjoin(nameOnly, newline));
        end

        function testTheWiredRowsRoundTripToV1(testCase)
            % Lossless ([generic stage is lossless]): every v1 field of every
            % kind is recovered from the recipe's entries, through the inverse
            % of the decided mapping (the codes, the fraction's source, the
            % bgpause split, polygonstim `units` from the offsets' unit, the
            % radians' source), and from the carried fields (carry-201,
            % [stimulus parameters by a closed mapping]: an open row, a
            % sentinel, an unmapped key, a display preference, the base
            % grating), restored by ndi.migrate.internal.restoreCarriedFields
            % from the fields as the migration report stores them (JSON).
            % The one many-to-one inside a kind is Ordinal Position
            % (linenumber or stimnum, [B stimulus labels mapped] U3): its
            % value is recovered, and the v1 field is one of the two.
            cases = carryCases();
            nFields = 0;
            for c = 1:size(cases, 1)
                kind = cases{c, 1};
                p = cases{c, 2};
                r = ndi.migrate.internal.stimulusRecipe(p, kind);
                v1 = rebuildV1(r, kind, reportFields(r.carried));
                fn = fieldnames(p);
                for k = 1:numel(fn)
                    f = fn{k};
                    if strcmp(f, 'isblank') || isempty(p.(f))
                        continue;
                    end
                    nFields = nFields + 1;
                    if strcmp(f, 'dispprefs')
                        testCase.verifyTrue(sameDispprefs(p.(f), v1.(f)), ...
                            sprintf('%s.dispprefs: %s recovered as %s', kind, ...
                            jsonencode(p.(f)), jsonencode(v1.(f))));
                        continue;
                    end
                    if any(strcmp(f, {'linenumber', 'stimnum'})) && ~isfield(v1, f)
                        testCase.verifyEqual(v1.ordinal_position, double(p.(f)), ...
                            sprintf('%s.%s', kind, f));
                        continue;
                    end
                    testCase.verifyTrue(isfield(v1, f), sprintf('%s.%s is not recovered', kind, f));
                    if ~isfield(v1, f); continue; end
                    testCase.verifyTrue(sameValue(p.(f), v1.(f)), ...
                        sprintf('%s.%s: %s recovered as %s', kind, f, ...
                        jsonencode(p.(f)), jsonencode(v1.(f))));
                end
            end
            fprintf('ROUND TRIP: %d case(s), %d v1 field(s) compared\n', size(cases, 1), nFields);
            testCase.verifyGreaterThan(nFields, 250, 'the denominator: fields were compared');
        end

        function testCarriedKeysRoundTripThroughTheMigrationReport(testCase)
            % [one-field carry in the migration report] (Jess Haley,
            % 2026-11-19): the carried keys are listed in the run's report
            % (did2.convert.migrationReport 'carriedField', as
            % ndi.migrate.local does through stimulusPresentationToItem's
            % REPORT.carried_fields) and read back from it ('carriedFields'),
            % then put back (restoreCarriedFields): every carried key returns
            % exactly. Needs DID-matlab's carried-field API (DID-matlab #497).
            testCase.assumeTrue(~isempty(which('did2.convert.migrationReport')), ...
                'needs DID-matlab did2.convert.migrationReport');
            % a fresh run (a migration earlier in the session leaves its run
            % held; 'begin' forgets it, as every run writer's 'begin' does)
            did2.convert.migrationReport('begin');
            testCase.addTeardown(@() did2.convert.migrationReport('end'));
            cases = carryCases();
            n = 0;
            for c = 1:size(cases, 1)
                r = ndi.migrate.internal.stimulusRecipe(cases{c, 2}, cases{c, 1});
                docId = sprintf('method_%03d', c);
                for k = 1:numel(r.carried)
                    did2.convert.migrationReport('carriedField', docId, ...
                        'stimulus_presentation', ['stimuli.parameters.' r.carried(k).field], ...
                        r.carried(k).value, 'carry-201', '[carry-201] test');
                    n = n + 1;
                end
                got = did2.convert.migrationReport('carriedFields', docId);
                testCase.verifyNumElements(got, numel(r.carried), cases{c, 1});
                % as a stored report reads it back: JSON
                got = jsondecode(jsonencode(got));
                [v1, m] = ndi.migrate.internal.restoreCarriedFields(struct(), got, ...
                    'stimuli.parameters.');
                testCase.verifyEqual(m, numel(r.carried));
                for k = 1:numel(r.carried)
                    f = r.carried(k).field;
                    if startsWith(f, 'dispprefs.')
                        d = v1.dispprefs;
                        hit = find(strcmp(d(1:2:end), f(11:end)), 1);
                        testCase.verifyNotEmpty(hit, f);
                        testCase.verifyTrue(sameValue(r.carried(k).value, d{2 * hit}), f);
                    else
                        testCase.verifyTrue(sameValue(viaJson(r.carried(k).value), v1.(f)), ...
                            sprintf('%s.%s: %s recovered as %s', cases{c, 1}, f, ...
                            jsonencode(r.carried(k).value), jsonencode(v1.(f))));
                    end
                    testCase.verifyEqual(got(k).carry, 'carry-201');
                end
            end
            fprintf('CARRIED THROUGH THE REPORT: %d case(s), %d carried field(s)\n', ...
                size(cases, 1), n);
            testCase.verifyGreaterThan(n, 30, 'the denominator: fields were carried');
        end

        function testEveryStimulusSettingTermIsRegistered(testCase)
            % T19: every row of ndi.migrate.internal.stimulusSettingTerm is
            % the term did-schema's registry holds, node and name exactly
            ix = registryOrSkip(testCase);
            rows = ndi.migrate.internal.stimulusSettingTerm();
            testCase.verifyGreaterThan(size(rows, 1), 70, 'the table was read');
            bad = {};
            for k = 1:size(rows, 1)
                [tf, why] = did2.schema.termRegistered(struct('name', rows{k, 1}, ...
                    'node', rows{k, 2}), ix);
                if ~tf, bad{end+1} = why; end %#ok<AGROW>
            end
            fprintf('STIMULUS SETTING TERMS: %d row(s), %d not registered\n', size(rows, 1), numel(bad));
            testCase.verifyEmpty(bad, strjoin(bad, newline));
        end

        function testADecidedRowPendingItsNodeIsCarried(testCase)
            % The rows decided on 2026-12-07 and 2026-12-11 whose terms are
            % still to be minted ([animation and flicker definitions],
            % [aperture alignment definitions], [offset terms minted and
            % color range unit]; stimulusSettingTerm('-pending')) are wired
            % in the recipe tables but written only once their node is
            % there: until then each field is carried (carry-201), and the
            % fraction unit is left off, as before
            pending = ndi.migrate.internal.stimulusSettingTerm('-pending');
            testCase.verifyGreaterThanOrEqual(size(pending, 1), 13, 'the table was read');
            unminted = pending(cellfun(@isempty, pending(:, 2)), 1);
            p = bar();
            r = ndi.migrate.internal.stimulusRecipe(p, 'periodicstim_bars');
            if any(strcmp(unminted, 'animation type'))
                verifyCarried(testCase, r, 'animType', p.animType);
            end
            if any(strcmp(unminted, 'flicker type'))
                verifyCarried(testCase, r, 'flickerType', p.flickerType);
            end
            if any(strcmp(unminted, 'aperture alignment'))
                verifyCarried(testCase, r, 'windowShape', p.windowShape);
            end
            if any(strcmp(unminted, 'line stimulus offset from receptive field center'))
                verifyCarried(testCase, r, 'lineoffset', p.lineoffset);
            end
            if any(strcmp(unminted, 'fraction of the low-to-high color range'))
                testCase.verifyEmpty(entryOf(r, 'stimulus background color').unit);
            end
            sm = ndi.migrate.internal.stimulusRecipe(shape('disparity', -40), 'shapemoviestim');
            if any(strcmp(unminted, 'stereoscopic depth offset from screen plane'))
                verifyCarried(testCase, sm, 'disparity', -40);
            end
            verifyUniqueVariables(testCase, r);
        end

        function testEveryPendingTermIsDecidedAndItsNodeIsFilledOnceMinted(testCase)
            % a pending row's node is '' until the term is minted; once
            % did-schema's registry holds the name with a node, that node
            % must be filled in here, or the recipe goes on carrying a field
            % it could write
            ix = registryOrSkip(testCase);
            pending = ndi.migrate.internal.stimulusSettingTerm('-pending');
            bad = {};
            for k = 1:size(pending, 1)
                t = struct('name', pending{k, 1}, 'node', pending{k, 2});
                [tf, why] = did2.schema.termRegistered(t, ix);
                if ~tf && ~contains(why, 'is not in the term registry')
                    bad{end+1} = sprintf('%s: %s', pending{k, 1}, why); %#ok<AGROW>
                end
            end
            fprintf('PENDING STIMULUS TERMS: %d row(s), %d registered and not filled in\n', ...
                size(pending, 1), numel(bad));
            testCase.verifyEmpty(bad, strjoin(bad, newline));
        end

        function testTheStimulusTermCheckWaitsOnlyForCorpusKindTerms(testCase)
            % [unreadable presentation file stays attached; term check after
            % nodes] (2) (Jess Haley, 2026-12-11): the term check at
            % stimulusMethod is on once every term the corpora's stimuli
            % write has its node (ndi.migrate.internal.stimulusTermCheck).
            % For each corpus kind, the recipe's kind term is a registered
            % {node, name} exactly when it is NOT in the blocking list: a
            % row whose term the recipe now writes registered must go (that
            % edit switches the check on), and a corpus kind whose term is
            % not registered must be listed (or the check would refuse a
            % corpus presentation)
            ix = registryOrSkip(testCase);
            [armed, blocking] = ndi.migrate.internal.stimulusTermCheck();
            testCase.verifyEqual(armed, isempty(blocking), 'on exactly when nothing blocks it');
            fx = kindFixtures();
            corpusKinds = {'grating', 'blank', 'periodicstim_bars', 'stochasticgridstim', ...
                'blinkingstim', 'shapemoviestim'};
            bad = {};
            names = {};
            for c = 1:numel(corpusKinds)
                r = ndi.migrate.internal.stimulusRecipe(fx.(corpusKinds{c}), corpusKinds{c});
                t = r.term;
                registered = false;
                if isstruct(t)
                    registered = did2.schema.termRegistered(t, ix);
                    name = char(t.name);
                else
                    name = char(t);
                end
                names{end+1} = name; %#ok<AGROW>
                listed = any(strcmp(blocking(:, 1), name));
                if registered && listed
                    bad{end+1} = sprintf(['%s (%s): the recipe writes the registered term; ' ...
                        'remove it from stimulusTermCheck''s list'], name, corpusKinds{c}); %#ok<AGROW>
                elseif ~registered && ~listed
                    bad{end+1} = sprintf(['%s (%s): not written as a registered term, and ' ...
                        'not in stimulusTermCheck''s list'], name, corpusKinds{c}); %#ok<AGROW>
                end
            end
            stray = setdiff(blocking(:, 1), names);
            for k = 1:numel(stray)
                bad{end+1} = sprintf('%s: listed, but no corpus kind writes it', stray{k}); %#ok<AGROW>
            end
            fprintf('STIMULUS TERM CHECK: %d corpus kind(s), %d blocking (%s); on: %d\n', ...
                numel(corpusKinds), size(blocking, 1), strjoin(blocking(:, 1)', ', '), armed);
            testCase.verifyEmpty(bad, strjoin(bad, newline));
        end

        function testEveryTermTheRecipesWriteIsRegistered(testCase)
            % Every {node, name} a recipe writes, on a fixture of every kind
            % (the recipe's term, each variable, unit, source unit and term
            % value) is registered; a variable with no node is counted, and
            % since [stimulus parameters by a closed mapping] is carried
            % instead, so the count is 0 (testNoRecipeWritesANameOnlyVariable)
            ix = registryOrSkip(testCase);
            fx = kindFixtures();
            kinds = fieldnames(fx);
            terms = {};
            labels = 0;
            for c = 1:numel(kinds)
                r = ndi.migrate.internal.stimulusRecipe(fx.(kinds{c}), kinds{c});
                terms = [terms, termsOf(r.term)]; %#ok<AGROW>
                for k = 1:numel(r.parameters)
                    e = r.parameters(k);
                    labels = labels + double(ischar(e.variable));
                    terms = [terms, termsOf(e.variable), termsOf(e.unit), ...
                        termsOf(e.source_unit)]; %#ok<AGROW>
                    if strcmp(e.form, 'term'); terms = [terms, termsOf(e.value)]; end %#ok<AGROW>
                end
            end
            bad = {};
            for k = 1:numel(terms)
                [tf, why] = did2.schema.termRegistered(terms{k}, ix);
                if ~tf, bad{end+1} = why; end %#ok<AGROW>
            end
            bad = unique(bad);
            fprintf(['RECIPE TERMS: %d kind(s), %d term use(s), %d label variable(s), ' ...
                '%d unregistered\n'], numel(kinds), numel(terms), labels, numel(bad));
            testCase.verifyGreaterThan(numel(terms), 100);
            testCase.verifyEqual(labels, 0, 'a variable is written name-only');
            testCase.verifyEmpty(bad, strjoin(bad, newline));
        end
    end
end

function verifyCarried(testCase, r, field, value)
% FIELD is in recipe.carried (carry-201) with its v1 VALUE, unchanged
% (compared as the report stores it, JSON: a v1 vector is a column after
% jsondecode, and the fixtures are read through JSON)
hit = find(strcmp({r.carried.field}, field));
testCase.verifyNumElements(hit, 1, [field ' is carried once']);
if isscalar(hit)
    testCase.verifyEqual(jsonencode(r.carried(hit).value), jsonencode(value), ...
        [field ': the carried value']);
end
end

function verifyNotCarried(testCase, r, field)
% FIELD is written as an entry, so it is not in recipe.carried (carry-201)
testCase.verifyFalse(any(strcmp({r.carried.field}, field)), [field ' is carried']);
end

function f = reportFields(carried)
% recipe.carried as the migration report stores its carried fields (JSON)
f = struct('field', cellfun(@(x) ['stimuli.parameters.' x], {carried.field}, ...
    'UniformOutput', false), 'value', {carried.value});
f = jsondecode(jsonencode(f));
if isstruct(f); f = num2cell(f); end
end

function tf = sameDispprefs(a, b)
% the same {name, value, ...} pairs (the order of pairs is not recorded)
if isequal(a(:), b(:))
    tf = true;   % a list carried whole comes back as it was
    return;
end
tf = iscell(a) && iscell(b) && numel(a) == numel(b);
if ~tf; return; end
a = a(:); b = b(:);
for k = 1:2:numel(a)
    hit = find(strcmp(b(1:2:end), a{k}), 1);
    if isempty(hit) || ~sameValue(a{k + 1}, b{2 * hit})
        tf = false;
        return;
    end
end
end

function cases = carryCases()
% {kind, parameters}: every kind's fixture, the round trip's extra cases, and
% a case for each carry path ([stimulus parameters by a closed mapping])
fx = kindFixtures();
kinds = fieldnames(fx);
cases = [kinds, cellfun(@(k) fx.(k), kinds, 'UniformOutput', false)];
b = bar(); b.stimnum = 7; b.xposition = 400; b.note = 'left eye';
b.dispprefs = {'BGposttime'; 0; 'custom'; 2};
n = noise(); n.pixSize = [0.1; 0.1];
o = bar(); o.imageType = 9;
q = rcgrating(); q.order = 2; q.test = 3;
gl = glider(); gl.correlator_sign = 0;
pu = polygon(); pu = rmfield(pu, {'offsetxy', 'offsettheta'}); pu.units = 1;
bl = blinking(1); bl.fps = 0; bl.bgpause = 0.25;
rc = rcgrating(); rc.baseps = viaJson(bar());
cases = [cases; {'blinkingstim', negativeFps(); 'polygonstim', polygonInPixels(); ...
    'centersurroundstim', centreSurroundOn(); 'centersurroundstim', centreSurround(); ...
    'periodicstim_bars', b; 'stochasticgridstim', n; 'periodicstim_other', o; ...
    'rcgratingstim', q; 'glidergridstim', gl; 'polygonstim', pu; 'blinkingstim', bl; ...
    'rcgratingstim', rc; 'shapemoviestim', shape('disparity', -40); ...
    'combinemoviestim', viaJson(struct('script', struct('stimscript', 'periodicscript'), ...
        'dispprefs', {{}})); ...
    'stochasticgridstim', setfield(noise(), 'dispprefs', {'BGpretime'; 1; 'BGpretime'; 2})}]; %#ok<SFLD>
end

function verifyUniqueVariables(testCase, r)
v = variables(r);
testCase.verifyEqual(numel(unique(v)), numel(v), 'a variable repeats');
end

% ===================== fixtures ===========================================

function p = viaJson(p)
% NDI stores the parameters as JSON; this is what the second pass reads back
p = jsondecode(jsonencode(p));
end

function p = centreSurround()
% @centersurroundstim/centersurroundstim.m default_p, verbatim
p = struct('center', [100 100], 'BG', 128*[1 1 1], 'FGc', 255*[1 1 1], ...
    'FGs', 0*[1 1 1], 'contrast', 1, 'lagon', 0, 'lagoff', -1, ...
    'surrlagon', 0, 'surrlagoff', -1, 'radius', 50, 'surrradius', -1, ...
    'stimduration', 0.5);
p.dispprefs = {};
p = viaJson(p);
end

function p = glider()
% @glidergridstim/glidergridstim.m default_p, verbatim but randState, which
% the writer fills with rand('state') (35 x 1)
p = struct('rect', [0 0 500 100], 'angle', 0, 'BG', [128 128 128], ...
    'FG1', [0 0 0], 'FG2', [255 255 255], 'correlator', 0, ...
    'correlator_sign', 1, 'pixSize', [50 50], 'N', 100, 'fps', 15, ...
    'randState', (1:35)' / 36, 'correlator_version', 1);
p.dispprefs = {};
p = viaJson(p);
end

function p = polygon()
% @polygonstim/polygonstim.m default_p, verbatim
p = struct('rect', [0 0 100 100], 'shape', 0, 'points', [10 5], ...
    'distance', 57, 'units', 0, 'orientation', 45, ...
    'howlong', 5, 'backdrop', [0 0 0], 'background', [0 0 0], ...
    'foreground', [255 255 255], 'contrast', 1, 'remove', [0 0], ...
    'offsetxy', [0 0], 'offsettheta', 0, 'smooth', 2);
p.dispprefs = {};
p = viaJson(p);
end

function p = noise()
p = struct('BG', [128; 128; 128], 'N', 100, 'angle', 0, ...
    'dispprefs', {{'BGpretime'; 0; 'BGposttime'; 3}}, ...
    'dist', [1; 1], 'fps', 15, 'pixSize', [50; 50], ...
    'randState', [0.83; 0.67; 0.08], 'rect', [0; 0; 800; 600], ...
    'values', [0 0 0; 255 255 255], 'isblank', 0);
end

function p = blinking(random)
p = struct('BG', [128; 128; 128], 'value', [255; 255; 255], 'random', random, ...
    'repeat', 30, 'bgpause', 0, 'fps', 10, 'rect', [223; 109; 623; 509], ...
    'pixSize', [40; 40], 'randState', [0.04; 0.13; 0.47], 'dispprefs', []);
end

function p = shape(labelName, labelValue)
p = struct('rect', [0; 0; 800; 600], 'BG', [0; 0; 0], 'scale', 1, 'fps', 100, ...
    'N', 160, 'isi', 0.01, 'dispprefs', []);
p.(labelName) = labelValue;
end

function p = bar()
p = struct('imageType', 0, 'animType', 0, 'flickerType', 0, 'angle', 180, ...
    'chromhigh', [255; 255; 255], 'chromlow', [0; 0; 0], 'sFrequency', 1, ...
    'sPhaseShift', 0, 'distance', 57, 'tFrequency', 10, 'barWidth', 0.5, ...
    'rect', [20; 108; 820; 115], 'nCycles', 1, 'contrast', 1, 'background', 0.5, ...
    'backdrop', 0.5, 'barColor', 1, 'nSmoothPixels', 2, 'fixedDur', 0, ...
    'windowShape', 2, 'loops', 0, 'dispprefs', {{'BGposttime'; 0}}, ...
    'lineoffset', -196, 'linenumber', 1);
end

function v = variables(r)
v = arrayfun(@(e) nameOf(e.variable), r.parameters, 'UniformOutput', false);
end

function e = entryOf(r, name)
e = [];
for k = 1:numel(r.parameters)
    if strcmp(nameOf(r.parameters(k).variable), name)
        e = r.parameters(k);
        return;
    end
end
end

function n = nameOf(v)
if isstruct(v); n = v.name; else; n = v; end
end

% ===================== the stimulus setting terms (#89) ===================

function rows = wiredRows()
% {kind, v1 field, registered name, node}: every (kind, v1 field) row the
% decisions map to a registered term, as the recipe now writes it (the
% decision lines that name STIMULUS_PARAMETER_TERMS.md; T05 Random Seed was
% already written before #89 and is listed for completeness)
gridRows = {'rect', 'stimulus rectangle', 'EMPTY:0000491'; ...
        'BG', 'stimulus background color', 'EMPTY:0000492'; ...
        'pixSize', 'grid square size', 'EMPTY:0000508'; ...
        'N', 'Number of Frames', 'NCIT:C69267'; ...
        'fps', 'frame rate', 'wikidata:Q119565'; ...
        'randState', 'Random Seed', 'NCIT:C64220'};
periodic = {'imageType', 'spatial waveform', 'EMPTY:0000502'; ...
        'angle', 'Orientation', 'NCIT:C165680'; ...
        'chromhigh', 'pattern high color', 'EMPTY:0000494'; ...
        'chromlow', 'pattern low color', 'EMPTY:0000495'; ...
        'sFrequency', 'Spatial Frequency', 'NCIT:C75389'; ...
        'sPhaseShift', 'spatial phase', 'EMPTY:0000497'; ...
        'distance', 'viewing distance', 'EMPTY:0000496'; ...
        'tFrequency', 'Temporal Frequency', 'NCIT:C25515'; ...
        'barWidth', 'bar width', 'EMPTY:0000504'; ...
        'rect', 'stimulus rectangle', 'EMPTY:0000491'; ...
        'nCycles', 'temporal cycle count', 'EMPTY:0000506'; ...
        'contrast', 'Contrast', 'NCIT:C70754'; ...
        'background', 'stimulus background color', 'EMPTY:0000492'; ...
        'backdrop', 'stimulus backdrop color', 'EMPTY:0000493'; ...
        'barColor', 'bar color', 'EMPTY:0000505'; ...
        'nSmoothPixels', 'profile smoothing width', 'EMPTY:0000498'; ...
        'loops', 'motion reversal count', 'EMPTY:0000507'; ...
        'linenumber', 'Ordinal Position', 'NCIT:C46126'};
rows = [ ...
    kindRows('grating', [periodic(~strcmp(periodic(:, 1), 'linenumber'), :); ...
        {'stimnum', 'Ordinal Position', 'NCIT:C46126'; ...
         'randState', 'Random Seed', 'NCIT:C64220'}]); ...
    kindRows('blank', gridRows(ismember(gridRows(:, 1), {'rect', 'BG', 'fps', 'randState'}), :)); ...
    kindRows('stochasticgridstim', [gridRows; ...
        {'values', 'grid color set', 'EMPTY:0000509'; ...
         'dist', 'grid color weights', 'EMPTY:0000510'; ...
         'angle', 'grid rotation', 'EMPTY:0000511'; ...
         'dispprefs', 'background duration before stimulus', 'EMPTY:0000500'; ...
         'dispprefs', 'background duration after stimulus', 'EMPTY:0000501'}]); ...
    kindRows('blinkingstim', [gridRows(~strcmp(gridRows(:, 1), 'N'), :); ...
        {'value', 'flashed square color', 'EMPTY:0000512'; ...
         'random', 'presentation order', 'EMPTY:0000513'; ...
         'repeat', 'repetition count', 'EMPTY:0000514'; ...
         'bgpause', 'inter-flash background duration', 'EMPTY:0000515'}]); ...
    kindRows('shapemoviestim', ...
        {'rect', 'stimulus rectangle', 'EMPTY:0000491'; ...
         'BG', 'stimulus background color', 'EMPTY:0000492'; ...
         'scale', 'virtual pixel scale', 'EMPTY:0000521'; ...
         'fps', 'frame rate', 'wikidata:Q119565'; ...
         'N', 'Number of Frames', 'NCIT:C69267'; ...
         'isi', 'interstimulus interval', 'wikidata:Q16944465'; ...
         'angle', 'Orientation', 'NCIT:C165680'}); ...
    kindRows('periodicstim_bars', periodic); ...
    kindRows('periodicstim_other', periodic); ...
    kindRows('centersurroundstim', ...
        {'center', 'stimulus center position', 'EMPTY:0000528'; ...
         'radius', 'center radius', 'EMPTY:0000529'; ...
         'surrradius', 'surround radius', 'EMPTY:0000530'; ...
         'BG', 'stimulus background color', 'EMPTY:0000492'; ...
         'FGc', 'center color', 'EMPTY:0000531'; ...
         'FGs', 'surround color', 'EMPTY:0000590'; ...
         'contrast', 'Contrast', 'NCIT:C70754'; ...
         'lagon', 'center onset lag', 'EMPTY:0000532'; ...
         'lagoff', 'center offset lag', 'EMPTY:0000533'; ...
         'surrlagon', 'surround onset lag', 'EMPTY:0000534'; ...
         'surrlagoff', 'surround offset lag', 'EMPTY:0000535'; ...
         'stimduration', 'Duration', 'NCIT:C25330'}); ...
    kindRows('glidergridstim', [gridRows; ...
        {'FG1', 'glider grid color for value -1', 'EMPTY:0000516'; ...
         'FG2', 'glider grid color for value +1', 'EMPTY:0000517'; ...
         'correlator', 'glider correlator', 'EMPTY:0000518'; ...
         'correlator_sign', 'glider correlator sign', 'EMPTY:0000519'; ...
         'angle', 'grid rotation', 'EMPTY:0000511'}]); ...
    kindRows('polygonstim', ...
        {'rect', 'stimulus rectangle', 'EMPTY:0000491'; ...
         'shape', 'polygon figure type', 'EMPTY:0000536'; ...
         'points', 'polygon figure points', 'EMPTY:0000537'; ...
         'distance', 'viewing distance', 'EMPTY:0000496'; ...
         'orientation', 'Orientation', 'NCIT:C165680'; ...
         'offsetxy', 'figure offset', 'EMPTY:0000538'; ...
         'offsettheta', 'figure offset across orientation', 'EMPTY:0000539'; ...
         'howlong', 'Duration', 'NCIT:C25330'; ...
         'backdrop', 'stimulus backdrop color', 'EMPTY:0000493'; ...
         'background', 'stimulus background color', 'EMPTY:0000492'; ...
         'foreground', 'foreground color', 'EMPTY:0000591'; ...
         'contrast', 'Contrast', 'NCIT:C70754'; ...
         'remove', 'removed figure points', 'EMPTY:0000540'; ...
         'smooth', 'image smoothing width', 'EMPTY:0000499'}); ...
    kindRows('hartley_generator', ...
        [periodic(ismember(periodic(:, 1), {'rect', 'distance', 'chromhigh', ...
            'chromlow', 'background', 'backdrop'}), :); ...
         {'reps', 'repetition count', 'EMPTY:0000514'; ...
          'randState', 'Random Seed', 'NCIT:C64220'}]); ...
    kindRows('wavsound', ...
        {'filename', 'File name', 'EDAM:data_1050'; ...
         'background', 'stimulus background color', 'EMPTY:0000492'}); ...
    kindRows('imageseq', ...
        {'rect', 'stimulus rectangle', 'EMPTY:0000491'; ...
         'BG', 'stimulus background color', 'EMPTY:0000492'; ...
         'dirname', 'Directory name', 'EDAM:data_1049'; ...
         'fps', 'frame rate', 'wikidata:Q119565'; ...
         'number_of_images', 'image count', 'EMPTY:0000524'}); ...
    kindRows('flashimageseqstim', ...
        {'repeat', 'repetition count', 'EMPTY:0000514'; ...
         'repeat_interval', 'pause between repetitions', 'EMPTY:0000520'; ...
         'BG', 'stimulus background color', 'EMPTY:0000492'; ...
         'dirname', 'Directory name', 'EDAM:data_1049'; ...
         'onsets', 'onset time', 'EMPTY:0000368'; ...
         'durations', 'element duration', 'EMPTY:0000522'; ...
         'rect', 'stimulus rectangle', 'EMPTY:0000491'; ...
         'intensity', 'image intensity factor', 'EMPTY:0000526'}); ...
    kindRows('imagebufferstim', ...
        {'chromhigh', 'pattern high color', 'EMPTY:0000494'; ...
         'chromlow', 'pattern low color', 'EMPTY:0000495'; ...
         'rect', 'stimulus rectangle', 'EMPTY:0000491'; ...
         'angle', 'Orientation', 'NCIT:C165680'; ...
         'contrast', 'Contrast', 'NCIT:C70754'; ...
         'background', 'stimulus background color', 'EMPTY:0000492'; ...
         'backdrop', 'stimulus backdrop color', 'EMPTY:0000493'; ...
         'loops', 'motion reversal count', 'EMPTY:0000507'; ...
         'nCycles', 'temporal cycle count', 'EMPTY:0000506'; ...
         'imgnumber', 'image count', 'EMPTY:0000524'; ...
         'buffer', 'image buffer size', 'EMPTY:0000525'; ...
         'pause', 'element duration', 'EMPTY:0000522'; ...
         'blankpause', 'blank duration between images', 'EMPTY:0000523'; ...
         'seed', 'Random Seed', 'NCIT:C64220'; ...
         'dir', 'Directory name', 'EDAM:data_1049'; ...
         'prefix', 'File name', 'EDAM:data_1050'}); ...
    kindRows('quicktimestim', ...
        {'filename', 'File name', 'EDAM:data_1050'; ...
         'rect', 'stimulus rectangle', 'EMPTY:0000491'; ...
         'background', 'stimulus background color', 'EMPTY:0000492'}); ...
    kindRows('rcgratingstim', ...
        {'reps', 'repetition count', 'EMPTY:0000514'; ...
         'order', 'presentation order', 'EMPTY:0000513'; ...
         'pausebetweenreps', 'pause between repetitions', 'EMPTY:0000520'; ...
         'dur', 'element duration', 'EMPTY:0000522'; ...
         'orientations', 'Orientation', 'NCIT:C165680'; ...
         'spatialfrequencies', 'Spatial Frequency', 'NCIT:C75389'; ...
         'spatialphases', 'spatial phase', 'EMPTY:0000497'; ...
         'randState', 'Random Seed', 'NCIT:C64220'; ...
         'test', 'single-element test mode', 'EMPTY:0000527'})];
end

function rows = kindRows(kind, t)
rows = [repmat({kind}, size(t, 1), 1), t];
end

function fx = kindFixtures()
% one parameter set per kind, holding every field wiredRows names for it
fx = struct();
fx.grating = viaJson(struct('imageType', 2, 'angle', 90, 'sFrequency', 0.1, ...
    'tFrequency', 4, 'contrast', 1, 'animType', 4, 'flickerType', 0, ...
    'chromhigh', [255 255 255], 'chromlow', [0 0 0], 'sPhaseShift', pi / 4, ...
    'distance', 57, 'barWidth', 0.5, 'rect', [0 0 800 600], 'nCycles', 3, ...
    'background', 0.5, 'backdrop', 0.5, 'barColor', 1, 'nSmoothPixels', 2, ...
    'fixedDur', 0, 'windowShape', 0, 'loops', 0, 'stimnum', 5, ...
    'randState', [0.1; 0.2; 0.3]));
fx.blank = viaJson(struct('isblank', 1, 'BG', [128 128 128], 'rect', [0 0 800 600], ...
    'fps', 60, 'N', 1, 'angle', 0, 'dist', [1 1], 'pixSize', [50 50], ...
    'values', [0 0 0; 255 255 255], 'randState', [0.1; 0.2; 0.3]));
fx.stochasticgridstim = noise();
b = blinking(1); b.bgpause = 2;
fx.blinkingstim = b;
fx.shapemoviestim = shape('angle', 22.5);
fx.periodicstim_bars = bar();
o = bar(); o.imageType = 3; o.windowShape = 0;
fx.periodicstim_other = o;
fx.centersurroundstim = centreSurroundOn();
fx.glidergridstim = glider();
fx.polygonstim = polygon();
fx.hartley_generator = viaJson(struct('rect', [-7 -138 793 662], 'distance', 30, ...
    'chromhigh', [255 255 255], 'chromlow', [0 0 0], 'background', 0.5, ...
    'backdrop', 0.5, 'windowShape', 0, 'reps', 2, 'randState', [0.1; 0.2; 0.3]));
fx.wavsound = viaJson(struct('filename', 'tone.wav', 'background', [128 128 128], ...
    'dispprefs', {{'BGpretime', 1}}));
fx.imageseq = viaJson(struct('rect', [0 0 200 200], 'BG', [128 128 128], ...
    'dirname', 'images/seq', 'fps', 1, 'number_of_images', 5));
fx.flashimageseqstim = viaJson(struct('repeat', 5, 'repeat_interval', 0.2, ...
    'BG', [0 0 0], 'dirname', 'images/flash', 'onsets', [0 0.0167], ...
    'durations', [0.0167 0.0167], 'rect', [0 0 800 600], 'intensity', 1));
fx.imagebufferstim = viaJson(struct('chromhigh', 255*[1 1 1], 'chromlow', [0 0 0], ...
    'rect', [0 0 1024 768], 'angle', 30, 'contrast', 1, 'background', 0.5, ...
    'backdrop', 0.5, 'loops', 0, 'nCycles', 2, 'imgnumber', 20, 'pause', 500, ...
    'blankpause', 1860, 'buffer', 10, 'seed', 1, 'prefix', 'frame', ...
    'dir', '/Users/vhlab/Documents/depackaged'));
fx.quicktimestim = viaJson(struct('filename', 'clip.mov', 'rect', [400 300 401 301], ...
    'background', [128 128 128]));
fx.rcgratingstim = rcgrating();
fx.hartleystim = viaJson(struct('M', 200, 'K_absmax', 20, 'L_absmax', 20, 'sfmax', 5));
end

function p = rcgrating()
p = viaJson(struct('reps', 2, 'order', 1, 'pausebetweenreps', 1, 'dur', 0.1, ...
    'orientations', 0:22.5:180-22.5, 'spatialfrequencies', [0.025 0.05 0.1], ...
    'spatialphases', 0:pi/4:2*pi-pi/4, 'randState', (1:35)' / 36, 'test', 0));
end

function p = negativeFps()
p = blinking(0);
p.fps = -1;
p.bgpause = [0.25; 0.5];
end

function p = polygonInPixels()
p = polygon();
p.units = 1;
p.shape = 1;
p.points = [0 0; 10 0; 0 10];
end

function p = centreSurroundOn()
% the default centre-surround spot with a real surround and real offset lags
p = centreSurround();
p.surrradius = 80;
p.lagoff = 0.25;
p.surrlagoff = 0.3;
end

function v1 = rebuildV1(r, kind, carriedFields)
%REBUILDV1 The v1 fields a recipe's entries hold, read back through the
%   inverse of the decided mapping (test-side: NDI-matlab has no v1 rebuild
%   of a stimulus presentation), then the carried fields CARRIEDFIELDS (as
%   the migration report stores them) put back by
%   ndi.migrate.internal.restoreCarriedFields. Every variable is a
%   registered term ([stimulus parameters by a closed mapping]): a label
%   variable is an error here.
rows = wiredRows();
rows = rows(strcmp(rows(:, 1), kind) & ~strcmp(rows(:, 2), 'dispprefs'), :);
codes = {'imageType', {'NCIT:C73944', 'wikidata:Q1136640', 'wikidata:Q207527', ...
            'wikidata:Q1257456', 'wikidata:Q141351330', 'wikidata:Q1742397', ...
            'EMPTY:0000545', 'EMPTY:0000546', 'EMPTY:0000547'}, 0:8; ...
         'random', {'EMPTY:0000544', 'NCIT:C60702'}, [0 1]; ...
         'order', {'EMPTY:0000544', 'NCIT:C60702'}, [0 1]; ...
         'correlator_sign', {'EMPTY:0000542', 'EMPTY:0000543'}, [-1 1]; ...
         'shape', {'NCIT:C48347', 'NCIT:C73492'}, [0 1]};
% the rows written once the term registry in use holds the nodes of their
% decided terms (stimulusSettingTerm '-pending'): animType and flickerType
% by their codes ([animation and flicker values], [animation and flicker
% definitions]), and windowShape's three values back to the one code
% ([aperture shape split three ways]: rectangle, screen-aligned = 0; oval,
% screen-aligned = 1; rectangle, orientation-aligned = 2; oval,
% orientation-aligned = 3; the same with the central region removed = 6 and
% 7, [aperture alignment definitions] renaming grating-aligned)
pendingCodes = {'EMPTY:0000559', 'animType', {'NCIT:C73944', 'wikidata:Q1136640', ...
        'wikidata:Q207527', 'wikidata:Q1742397', 'EMPTY:0000560'}, 0:4; ...
    'EMPTY:0000561', 'flickerType', {'EMPTY:0000562', 'EMPTY:0000563', 'EMPTY:0000564'}, 0:2};
aperture = struct('shape', '', 'alignment', '', 'removed', []);
v1 = struct();
flashSeconds = [];
offsetUnit = [];
dispprefs = {};
for k = 1:numel(r.parameters)
    e = r.parameters(k);
    assert(isstruct(e.variable), 'a name-only variable: %s', nameOf(e.variable));
    node = e.variable.node;
    c = pendingCodes(strcmp(pendingCodes(:, 1), node), :);
    if ~isempty(c)
        v1.(c{2}) = c{4}(strcmp(c{3}, e.value.node));
        continue;
    end
    switch node
        case 'EMPTY:0000503'
            aperture.shape = e.value.node;   % stimulus aperture shape
            continue;
        case 'EMPTY:0000565'
            aperture.alignment = e.value.node;   % aperture alignment
            continue;
        case 'EMPTY:0000568'
            aperture.removed = logical(e.value);   % central region removed
            continue;
        case 'EMPTY:0000569'
            v1.lineoffset = e.value;   % [offset terms minted and color range unit]
            continue;
        case 'EMPTY:0000570'
            v1.disparity = e.value;   % [offset terms minted and color range unit]
            continue;
        case 'wikidata:Q690110'
            continue;   % the colour depth (not a v1 field)
        case 'EMPTY:0000500'
            dispprefs = [dispprefs; {'BGpretime'}; {e.value}]; %#ok<AGROW>
            continue;
        case 'EMPTY:0000501'
            dispprefs = [dispprefs; {'BGposttime'}; {e.value}]; %#ok<AGROW>
            continue;
        case 'NCIT:C46126'
            v1.ordinal_position = e.value;
            continue;
    end
    if strcmp(kind, 'blinkingstim') && strcmp(node, 'EMPTY:0000522')
        flashSeconds = e.value;   % bgpause(1) when fps < 0
        continue;
    end
    f = rows{strcmp(rows(:, 4), node), 2};
    v = e.value;
    switch e.form
        case 'term'
            c = codes(strcmp(codes(:, 1), f), :);
            if isempty(c)   % gratingRecipe's waveform: imageType
                c = codes(1, :);
                f = 'imageType';
            end
            v = c{3}(strcmp(c{2}, v.node));
        case 'logical'
            v = double(v);
    end
    if ~isempty(e.source_value)
        v = e.source_value;   % the radians of sPhaseShift, nSmoothPixels
    end
    if any(strcmp(f, {'offsetxy', 'offsettheta'}))
        offsetUnit = e.unit;
    end
    v1.(f) = v;
end
if ~isempty(aperture.shape)
    % [aperture shape split three ways]: {shape, alignment, removed} -> code
    apertureCodes = {'NCIT:C48347', 'EMPTY:0000566', false, 0; ...
        'NCIT:C48345', 'EMPTY:0000566', false, 1; ...
        'NCIT:C48347', 'EMPTY:0000567', false, 2; ...
        'NCIT:C48345', 'EMPTY:0000567', false, 3; ...
        'NCIT:C48347', 'EMPTY:0000567', true, 6; ...
        'NCIT:C48345', 'EMPTY:0000567', true, 7};
    hit = strcmp(apertureCodes(:, 1), aperture.shape) & ...
        strcmp(apertureCodes(:, 2), aperture.alignment) & ...
        cellfun(@(x) isequal(x, aperture.removed), apertureCodes(:, 3));
    assert(nnz(hit) == 1, 'windowShape: no code for %s, %s, %d', aperture.shape, ...
        aperture.alignment, aperture.removed);
    v1.windowShape = apertureCodes{hit, 4};
end
if ~isempty(flashSeconds)
    v1.bgpause = [flashSeconds, v1.bgpause];
end
if strcmp(kind, 'polygonstim') && ~isfield(v1, 'units') && ~isempty(offsetUnit)
    % [center-surround and polygon rows]: units 0 for degrees, 1 for pixels
    v1.units = double(isstruct(offsetUnit) && strcmp(offsetUnit.node, 'om:pixel'));
end
if ~isempty(dispprefs)
    v1.dispprefs = dispprefs;
end
v1 = ndi.migrate.internal.restoreCarriedFields(v1, carriedFields, 'stimuli.parameters.');
end

function tf = sameValue(a, b)
if ischar(a) || isstring(a)
    tf = strcmp(char(a), char(b));
elseif isstruct(a) || iscell(a)
    if ischar(b)
        tf = strcmp(jsonencode(a), b);
    else
        tf = strcmp(jsonencode(a), jsonencode(b));
    end
elseif isvector(a) || isscalar(a)
    tf = isequal(double(a(:)), double(b(:)));
else
    tf = isequal(double(a), double(b));
end
end

function ix = registryOrSkip(testCase)
% did2.schema and a schema set with a term registry (DID_SCHEMA_PATH), as the
% stimulus fold step of test-eta-migrate.yml provides; filtered otherwise
schemaPath = getenv('DID_SCHEMA_PATH');
testCase.assumeTrue(~isempty(which('did2.schema.termIndex')) && ~isempty(schemaPath), ...
    'no term registry: needs DID-matlab did2.schema and DID_SCHEMA_PATH');
ix = did2.schema.termIndex();
testCase.assumeTrue(ix.present, 'the schema set at DID_SCHEMA_PATH holds no term registry');
end

function t = termsOf(x)
% {node, name} terms in X (a term struct), as a cell; a name or empty: none
t = {};
if isstruct(x) && isscalar(x) && isfield(x, 'node') && ~isempty(x.node)
    t = {x};
end
end

function n = kindName(t)
% a recipe's kind term: {node, name} where the term registry in use holds
% the node (ndi.migrate.internal.stimulusKindTerm), else the name
n = t;
if isstruct(t); n = t.name; end
end

function tf = minted(name)
% the term registry in use holds a node for this decided stimulus setting
% term (ndi.migrate.internal.stimulusSettingTerm reads it from there)
t = ndi.migrate.internal.stimulusSettingTerm(name);
tf = isstruct(t) && ~isempty(t.node);
end
