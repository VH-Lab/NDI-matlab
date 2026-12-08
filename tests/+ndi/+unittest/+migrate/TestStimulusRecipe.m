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
%   carried fields are asserted to be written as before; and every v1 field
%   of every kind is read back through the inverse of the mapping
%   (testTheWiredRowsRoundTripToV1).
%
%   The parameter sets are the Dab / B corpus key sets (census of the corpus
%   zips, 2026-10-21), values transcribed from real documents
%   (412690002a5a4f00_c0d24bd3bf80db54, 4126900a24601cb3_40b1ac1ec3fe452c,
%   4126900d2c0ac1aa_4086d4d285fadbce, 4126900ae617f6a5_40dec51cb9f7a5ca),
%   randState elided to three entries.

    methods (Test)

        function testDenseNoiseCarriesEveryParameter(testCase)
            r = ndi.migrate.internal.stimulusRecipe(noise(), 'stochasticgridstim');
            testCase.verifyEqual(r.term, 'dense noise');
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

        function testAFractionalPixSizeTakesNoPixelUnit(testCase)
            p = noise();
            p.pixSize = [0.1 0.1];
            r = ndi.migrate.internal.stimulusRecipe(p, 'stochasticgridstim');
            e = entryOf(r, 'grid square size (fraction of the rectangle)');
            testCase.verifyNotEmpty(e);
            testCase.verifyEmpty(e.unit);
        end

        function testSparseNoiseIsBlinkingstimWithRandomOrder(testCase)
            r = ndi.migrate.internal.stimulusRecipe(blinking(1), 'blinkingstim');
            testCase.verifyEqual(r.term, 'sparse noise');
            testCase.verifyEqual(entryOf(r, 'flashed square color').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'repetition count').value, 30);
            testCase.verifyEqual(entryOf(r, 'inter-flash background duration').unit.node, 'EMPTY:0000260');
            testCase.verifyEqual(entryOf(r, 'presentation order').value, ...
                struct('node', 'NCIT:C60702', 'name', 'Random'));
            testCase.verifyEqual(entryOf(r, 'grid square size').value, [40 40]);
            r0 = ndi.migrate.internal.stimulusRecipe(blinking(0), 'blinkingstim');
            testCase.verifyEqual(r0.term, 'sequential grid flash');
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
            % a case no decision covers keeps the old label and unit: fps < 0
            % with one number, and fps 0
            p.bgpause = 0.25;
            r = ndi.migrate.internal.stimulusRecipe(p, 'blinkingstim');
            testCase.verifyEqual(entryOf(r, 'background pause').unit.node, 'om:second-Time');
            testCase.verifyEmpty(entryOf(r, 'element duration'));
            p.fps = 0;
            r = ndi.migrate.internal.stimulusRecipe(p, 'blinkingstim');
            testCase.verifyEqual(entryOf(r, 'background pause').unit.node, 'EMPTY:0000260');
        end

        function testShapeMovieKeepsItsLabel(testCase)
            r = ndi.migrate.internal.stimulusRecipe(shape('disparity', -40), 'shapemoviestim');
            testCase.verifyEqual(r.term, 'shape movie');
            % `disparity` keeps its label: row T73 is still open in #89
            testCase.verifyEqual(entryOf(r, 'disparity').value, -40);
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
            testCase.verifyEqual(entryOf(r, 'fixed duration').unit, ...
                struct('node', 'EMPTY:0000260', 'name', 'frame'));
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
            % lineoffset keeps its label: row T72 is held with T73 in #89
            testCase.verifyEqual(entryOf(r, 'line offset').value, -196);
            testCase.verifyEqual(entryOf(r, 'Ordinal Position').value, 1);
            testCase.verifyEqual(entryOf(r, 'pattern high color').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'stimulus rectangle').value, [20 108 820 115]);
            % 22 fields + 2 extras - dispprefs (1 pair) + 1 bit depth
            testCase.verifyEqual(numel(r.parameters), 24 - 1 + 1 + 1);
        end

        function testAnUnmappedFieldIsStillAnEntryUnderItsV1Name(testCase)
            p = shape('angle', 0);
            p.xposition = 400;
            p.note = 'left eye';
            r = ndi.migrate.internal.stimulusRecipe(p, 'shapemoviestim');
            testCase.verifyEqual(entryOf(r, 'xposition').value, 400);
            testCase.verifyEqual(entryOf(r, 'note').form, 'text');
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
            testCase.verifyEqual(entryOf(r, 'mystery').form, 'text');
            testCase.verifyEqual(entryOf(r, 'color depth').value, 8);
            % a blank: still 'blank screen'; randState the registered Random
            % Seed, the blank flag no entry
            b = struct('isblank', 1);
            testCase.verifyEqual(ndi.migrate.internal.stimulusRecipe(b, 'blank').term, ...
                'blank screen');
            testCase.verifyEmpty(ndi.migrate.internal.stimulusRecipe(b, 'blank').parameters);
            b.BG = [127.5 127.5 127.5];
            b.randState = [1; 2; 3];
            r = ndi.migrate.internal.stimulusRecipe(b, 'blank');
            testCase.verifyEqual(r.term, 'blank screen');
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
            for carried = {'N', 'angle', 'dist', 'pixSize', 'values'}
                testCase.verifyNotEmpty(entryOf(r, carried{1}), [carried{1} ' keeps its v1 name']);
            end
            % a blank's `angle` is written (before #89 it was skipped as a key
            % gratingRecipe reads, and written nowhere)
            testCase.verifyEqual(entryOf(r, 'angle').value, 30);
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
            prm = m.method.parameters;
            if iscell(prm); prm = [prm{:}]; end
            k = find(arrayfun(@(e) strcmp(e.variable.name, 'spatial phase'), prm), 1);
            testCase.verifyNotEmpty(k);
            testCase.verifyEqual(prm(k).numeric, 90, 'AbsTol', 1e-12);
            testCase.verifyEqual(prm(k).source_numeric, pi / 2, 'AbsTol', 1e-15);
            testCase.verifyEqual(prm(k).source_unit.node, 'om:radian');
        end

        function testAHartleyStimulusKeepsItsRawParameters(testCase)
            % [Hartley without enumeration] (Jess Haley, 2026-10-22)
            r = ndi.migrate.internal.stimulusRecipe(struct('M', 200, 'K_absmax', 20, ...
                'sfmax', 5), 'hartleystim');
            testCase.verifyEqual(r.term, 'Hartley stimulus');
            testCase.verifyEqual(entryOf(r, 'M').value, 200);
            testCase.verifyEqual(entryOf(r, 'K_absmax').value, 20);
            testCase.verifyEqual(entryOf(r, 'sfmax').value, 5);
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
            % a key no row names is still an entry, its v1 name a label
            testCase.verifyEqual(entryOf(r, 'mystery').value, 4);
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
            % FGs keeps its label: row T59 "surround color" is still open
            testCase.verifyEqual(entryOf(r, 'surround colour').value, [0 0 0]);
            testCase.verifyEqual(entryOf(r, 'Duration').value, 0.5);
            testCase.verifyEqual(entryOf(r, 'Duration').unit.node, 'om:second-Time');
            testCase.verifyEqual(entryOf(r, 'center onset lag').unit.node, 'om:second-Time');
            testCase.verifyEqual(entryOf(r, 'color depth').value, 8);
            % the writer's sentinels (loadstim.m): -1 is "no surround" and
            % "never"; the number is kept, with no unit and its meaning named
            e = entryOf(r, 'surround radius (below 0: no surround)');
            testCase.verifyEqual([e.value, double(isempty(e.unit))], [-1 1]);
            e = entryOf(r, 'centre offset lag (0 or below: never)');
            testCase.verifyEqual([e.value, double(isempty(e.unit))], [-1 1]);
            testCase.verifyNotEmpty(entryOf(r, 'surround offset lag (0 or below: never)'));
            testCase.verifyEmpty(entryOf(r, 'surround radius'));
            % 12 fields + color depth (dispprefs empty: no entry)
            testCase.verifyEqual(numel(r.parameters), 13);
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
            % correlator_version keeps its label: row T45 is still open
            testCase.verifyEqual(entryOf(r, 'correlator version').value, 1);
            testCase.verifyEqual(entryOf(r, 'grid square size').value, [50 50]);
            testCase.verifyEqual(entryOf(r, 'stimulus rectangle').value, [0 0 500 100]);
            testCase.verifyEqual(entryOf(r, 'frame rate').unit.node, 'om:hertz');
            seed = entryOf(r, 'Random Seed');
            testCase.verifyEqual(seed.variable.node, 'NCIT:C64220');
            testCase.verifyEqual(size(seed.value), [35 1], 'rand(''state'') is 35 x 1');
            % 12 fields + bit depth (dispprefs empty: no entry)
            testCase.verifyEqual(numel(r.parameters), 13);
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
            testCase.verifyEqual(entryOf(r, 'figure offset').unit, 'degree', 'units 0: degrees');
            testCase.verifyEqual(entryOf(r, 'figure offset across orientation').unit, 'degree');
            testCase.verifyEqual(entryOf(r, 'viewing distance').unit.node, 'om:centimetre');
            testCase.verifyEqual(entryOf(r, 'Duration').value, 5);
            % foreground keeps its label: row T64 is still open
            testCase.verifyEqual(entryOf(r, 'foreground colour').value, [255 255 255]);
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
            % with no offset to carry the unit, `units` keeps its entry, so
            % the v1 value is not lost
            q = rmfield(p, {'offsetxy', 'offsettheta'});
            r = ndi.migrate.internal.stimulusRecipe(q, 'polygonstim');
            testCase.verifyEqual(entryOf(r, 'offset units').value, 1);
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
            % background keeps its number with no unit: the unit "fraction of
            % the low-to-high color range" is still open
            e = entryOf(r, 'stimulus background color');
            testCase.verifyEqual([e.value, double(isempty(e.unit))], [0.5 1]);
            % 13 fields + color depth (dispprefs empty: no entry)
            testCase.verifyEqual(numel(r.parameters), 14);
            verifyUniqueVariables(testCase, r);
            % a field the table does not name keeps its v1 name
            p.distance = 57;
            r = ndi.migrate.internal.stimulusRecipe(p, 'imagebufferstim');
            testCase.verifyEqual(entryOf(r, 'distance').value, 57);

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
            testCase.verifyEqual(entryOf(r, 'script').form, 'text', ...
                'a struct value with no row is kept as its JSON text');
        end

        function testRcgratingCarriesTheListsAndThePrefixedBaseGrating(testCase)
            % [rcgrating follows Hartley without enumeration] (Jess Haley,
            % 2026-11-30): the base grating's settings and the three lists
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
            % the base grating is carried with its old labels ([stimulus
            % parameter terms batch 2] V4): periodicstim's old rows, prefixed
            testCase.verifyEqual(entryOf(r, 'base grating orientation').value, 180);
            testCase.verifyEqual(entryOf(r, 'base grating spatial frequency').value, 1);
            testCase.verifyEqual(entryOf(r, 'base grating line offset').value, -196);
            testCase.verifyEqual(entryOf(r, 'base grating spatial phase').unit.node, 'om:degree');
            testCase.verifyEmpty(entryOf(r, 'baseps'));
            testCase.verifyEqual(entryOf(r, 'base grating image type').value, 0);
            testCase.verifyEqual(entryOf(r, 'base grating smoothing width').value, 2);
            testCase.verifyEmpty(entryOf(r, 'orientation'), 'the base orientation is prefixed');
            testCase.verifyNotEmpty(entryOf(r, 'bit depth'), 'the base grating''s colour depth keeps its label');
            verifyUniqueVariables(testCase, r);
            % 8 own fields + 23 base fields + 1 base display preference + bit depth
            testCase.verifyEqual(numel(r.parameters), 8 + 23 + 1 + 1);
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
            p.imageType = 9;
            r = ndi.migrate.internal.stimulusRecipe(p, 'periodicstim_other');
            testCase.verifyEmpty(entryOf(r, 'spatial waveform'));
            testCase.verifyEqual(entryOf(r, 'image type').value, 9);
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
            testCase.verifyEqual(entryOf(r, 'random order').value, 2, 'an unknown code as before');
            testCase.verifyEqual(entryOf(r, 'test mode').value, 3, 'not yes/no: as before');
            % glider sign: an unknown sign as before
            gl = glider(); gl.correlator_sign = 0;
            r = ndi.migrate.internal.stimulusRecipe(gl, 'glidergridstim');
            testCase.verifyEqual(entryOf(r, 'correlator sign').value, 0);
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

        function testOpenAndCarriedRowsAreWrittenAsBefore(testCase)
            % Rows still open in #89 (T25, T26, T27's split, T45, T59, T64, T72,
            % T73, the glider values, the low-to-high unit) and the fields
            % decided to be carried keep the variable, unit and form they had
            p = bar(); p.stimnum = 7;
            r = ndi.migrate.internal.stimulusRecipe(p, 'periodicstim_bars');
            for v = {'animation type', 'flicker type', 'window shape', 'fixed duration', 'line offset'}
                e = entryOf(r, v{1});
                testCase.verifyNotEmpty(e, v{1});
                testCase.verifyTrue(ischar(e.variable), [v{1} ' is still a label']);
            end
            testCase.verifyEqual(entryOf(r, 'fixed duration').unit.node, 'EMPTY:0000260');
            for v = {'stimulus background color', 'stimulus backdrop color', 'bar color'}
                testCase.verifyEmpty(entryOf(r, v{1}).unit, [v{1} ': its unit is still open']);
            end
            % linenumber and stimnum both mean Ordinal Position ([B stimulus
            % labels mapped] U3); on one stimulus the second keeps its label
            testCase.verifyEqual(entryOf(r, 'Ordinal Position').value, 1);
            testCase.verifyEqual(entryOf(r, 'stimulus number').value, 7);
            verifyUniqueVariables(testCase, r);
            % the sentinels keep their labels ([stimulus parameter terms batch 2] V3)
            n = noise(); n.pixSize = [0.1 0.1];
            testCase.verifyNotEmpty(entryOf(ndi.migrate.internal.stimulusRecipe(n, ...
                'stochasticgridstim'), 'grid square size (fraction of the rectangle)'));
            % B's xposition / yposition keep their v1 names ([B stimulus labels mapped] U2)
            g = struct('imageType', 2, 'angle', 0, 'xposition', 400, 'yposition', 300);
            r = ndi.migrate.internal.stimulusRecipe(g, 'grating');
            testCase.verifyEqual([entryOf(r, 'xposition').value, entryOf(r, 'yposition').value], [400 300]);
            % shapemoviestim disparity, glider correlator_version, FGs, foreground
            testCase.verifyTrue(ischar(entryOf(ndi.migrate.internal.stimulusRecipe( ...
                shape('disparity', 1), 'shapemoviestim'), 'disparity').variable));
            testCase.verifyTrue(ischar(entryOf(ndi.migrate.internal.stimulusRecipe( ...
                glider(), 'glidergridstim'), 'correlator version').variable));
            testCase.verifyTrue(ischar(entryOf(ndi.migrate.internal.stimulusRecipe( ...
                centreSurround(), 'centersurroundstim'), 'surround colour').variable));
            testCase.verifyTrue(ischar(entryOf(ndi.migrate.internal.stimulusRecipe( ...
                polygon(), 'polygonstim'), 'foreground colour').variable));
            % a display preference other than BGpretime / BGposttime keeps its name
            s = noise(); s.dispprefs = {'BGpretime'; 1; 'custom'; 2};
            r = ndi.migrate.internal.stimulusRecipe(s, 'stochasticgridstim');
            testCase.verifyEqual(entryOf(r, 'display preference custom').value, 2);
            testCase.verifyEqual(entryOf(r, 'background duration before stimulus').variable.node, ...
                'EMPTY:0000500');
        end

        function testTheWiredRowsRoundTripToV1(testCase)
            % Lossless ([generic stage is lossless]): every v1 field of every
            % kind is recovered from the recipe's entries, through the inverse
            % of the decided mapping (the codes, the fraction's source, the
            % bgpause split, polygonstim `units` from the offsets' unit, the
            % radians' source). The one many-to-one inside a kind is Ordinal
            % Position (linenumber or stimnum, [B stimulus labels mapped] U3):
            % its value is recovered, and the v1 field is one of the two.
            fx = kindFixtures();
            kinds = fieldnames(fx);
            extra = {'blinkingstim', negativeFps(); 'polygonstim', polygonInPixels(); ...
                     'centersurroundstim', centreSurroundOn()};
            cases = [kinds, cellfun(@(k) fx.(k), kinds, 'UniformOutput', false); extra];
            for c = 1:size(cases, 1)
                kind = cases{c, 1};
                p = cases{c, 2};
                r = ndi.migrate.internal.stimulusRecipe(p, kind);
                v1 = rebuildV1(r, kind);
                fn = fieldnames(p);
                for k = 1:numel(fn)
                    f = fn{k};
                    if any(strcmp(f, {'isblank', 'dispprefs', 'baseps'})) || isempty(p.(f))
                        continue;
                    end
                    if any(strcmp(f, {'linenumber', 'stimnum'}))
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

        function testEveryTermTheRecipesWriteIsRegistered(testCase)
            % Every {node, name} a recipe writes, on a fixture of every kind
            % (the recipe's term, each variable, unit, source unit and term
            % value) is registered; a name with no node is a label and is
            % counted, not checked (open and carried rows keep labels)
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
            testCase.verifyEmpty(bad, strjoin(bad, newline));
        end
    end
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

function v1 = rebuildV1(r, kind)
%REBUILDV1 The v1 fields a recipe's entries hold, read back through the
%   inverse of the decided mapping (test-side: NDI-matlab has no v1 rebuild
%   of a stimulus presentation). Labels are the old variables: an open or
%   carried row's label, or the v1 name itself.
rows = wiredRows();
rows = rows(strcmp(rows(:, 1), kind) & ~strcmp(rows(:, 2), 'dispprefs'), :);
old = {'animation type', 'animType'; 'flicker type', 'flickerType'; ...
    'window shape', 'windowShape'; 'fixed duration', 'fixedDur'; ...
    'line offset', 'lineoffset'; 'stimulus number', 'stimnum'; ...
    'image type', 'imageType'; 'surround colour', 'FGs'; ...
    'foreground colour', 'foreground'; 'correlator version', 'correlator_version'; ...
    'offset units', 'units'; 'background pause', 'bgpause'; ...
    'surround radius (below 0: no surround)', 'surrradius'; ...
    'centre offset lag (0 or below: never)', 'lagoff'; ...
    'surround offset lag (0 or below: never)', 'surrlagoff'; ...
    'grid square size (fraction of the rectangle)', 'pixSize'; ...
    'correlator sign', 'correlator_sign'; 'polygon shape', 'shape'; ...
    'test mode', 'test'; 'smoothing width', 'nSmoothPixels'};
codes = {'imageType', {'NCIT:C73944', 'wikidata:Q1136640', 'wikidata:Q207527', ...
            'wikidata:Q1257456', 'wikidata:Q141351330', 'wikidata:Q1742397', ...
            'EMPTY:0000545', 'EMPTY:0000546', 'EMPTY:0000547'}, 0:8; ...
         'random', {'EMPTY:0000544', 'NCIT:C60702'}, [0 1]; ...
         'order', {'EMPTY:0000544', 'NCIT:C60702'}, [0 1]; ...
         'correlator_sign', {'EMPTY:0000542', 'EMPTY:0000543'}, [-1 1]; ...
         'shape', {'NCIT:C48347', 'NCIT:C73492'}, [0 1]};
v1 = struct();
flashSeconds = [];
offsetUnit = [];
for k = 1:numel(r.parameters)
    e = r.parameters(k);
    if isstruct(e.variable)
        node = e.variable.node;
        if any(strcmp(node, {'wikidata:Q690110', 'EMPTY:0000500', 'EMPTY:0000501'}))
            continue;   % the colour depth (not a v1 field), the display preferences
        end
        if strcmp(node, 'NCIT:C46126')
            v1.ordinal_position = e.value;
            continue;
        end
        if strcmp(kind, 'blinkingstim') && strcmp(node, 'EMPTY:0000522')
            flashSeconds = e.value;   % bgpause(1) when fps < 0
            continue;
        end
        f = rows{strcmp(rows(:, 4), node), 2};
    else
        f = e.variable;
        hit = strcmp(old(:, 1), f);
        if any(hit); f = old{hit, 2}; end
        if strcmp(kind, 'rcgratingstim') && strcmp(f, 'random order'); f = 'order'; end
        if strcmp(kind, 'blinkingstim') && strcmp(f, 'random order'); f = 'random'; end
        if any(strcmp(f, {'bit depth', 'background duration before stimulus', ...
                'background duration after stimulus'}))
            continue;
        end
    end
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
if ~isempty(flashSeconds)
    v1.bgpause = [flashSeconds, v1.bgpause];
end
if strcmp(kind, 'polygonstim') && ~isfield(v1, 'units') && ~isempty(offsetUnit)
    % [center-surround and polygon rows]: units 0 for degrees, 1 for pixels
    v1.units = double(isstruct(offsetUnit) && strcmp(offsetUnit.node, 'om:pixel'));
end
end

function tf = sameValue(a, b)
if ischar(a) || isstring(a)
    tf = strcmp(char(a), char(b));
elseif isstruct(a)
    tf = strcmp(jsonencode(a), b);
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
