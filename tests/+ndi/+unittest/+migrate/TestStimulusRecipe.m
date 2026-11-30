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
%   test-eta-migrate.yml and test-eta-migrate-e2e.yml run it with one.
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
            for v = {'stimulus rectangle', 'background colour', 'grid square size', ...
                    'frame count', 'frame rate', 'Random Seed', 'colour palette', ...
                    'colour weights', 'grid rotation', 'background duration before stimulus', ...
                    'background duration after stimulus', 'bit depth'}
                testCase.verifyTrue(any(strcmp(vars, v{1})), ['missing ' v{1}]);
            end
            testCase.verifyFalse(any(strcmp(vars, 'isblank')), 'isblank is the kind, not an entry');
            e = entryOf(r, 'Random Seed');
            testCase.verifyEqual(e.form, 'matrix');
            testCase.verifyEqual(e.variable.node, 'NCIT:C64220');
            testCase.verifyEqual(size(e.value), [3 1]);
            e = entryOf(r, 'colour palette');
            testCase.verifyEqual(e.value, [0 0 0; 255 255 255]);
            testCase.verifyEqual(e.unit.node, 'NCIT:C75765');
            e = entryOf(r, 'background colour');
            testCase.verifyEqual(size(e.value), [1 3], 'a flat vector is written as a row');
            e = entryOf(r, 'frame count');
            testCase.verifyEqual(e.form, 'count');
            e = entryOf(r, 'bit depth');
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
            testCase.verifyEqual(entryOf(r, 'square colour').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'repetitions').value, 30);
            testCase.verifyEqual(entryOf(r, 'background pause').unit.node, 'EMPTY:0000260');
            testCase.verifyEqual(entryOf(r, 'grid square size').value, [40 40]);
            r0 = ndi.migrate.internal.stimulusRecipe(blinking(0), 'blinkingstim');
            testCase.verifyEqual(r0.term, 'sequential grid flash');
        end

        function testANegativeFpsPutsBgpauseInSeconds(testCase)
            p = blinking(1);
            p.fps = -1;
            r = ndi.migrate.internal.stimulusRecipe(p, 'blinkingstim');
            testCase.verifyEqual(entryOf(r, 'background pause').unit.node, 'om:second-Time');
        end

        function testShapeMovieKeepsItsLabel(testCase)
            r = ndi.migrate.internal.stimulusRecipe(shape('disparity', -40), 'shapemoviestim');
            testCase.verifyEqual(r.term, 'shape movie');
            testCase.verifyEqual(entryOf(r, 'disparity').value, -40);
            testCase.verifyEqual(entryOf(r, 'inter-stimulus interval').unit.node, 'om:second-Time');
            testCase.verifyEqual(entryOf(r, 'frame count').value, 160);
            testCase.verifyEmpty(entryOf(r, 'angle'));
            testCase.verifyEmpty(entryOf(r, 'background duration after stimulus'), ...
                'an empty dispprefs writes nothing');
            a = ndi.migrate.internal.stimulusRecipe(shape('angle', 22.5), 'shapemoviestim');
            testCase.verifyEqual(entryOf(a, 'angle').value, 22.5);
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
            testCase.verifyEqual(entryOf(r, 'image type').value, 0);
            testCase.verifyEqual(entryOf(r, 'orientation').value, 180);
            testCase.verifyEqual(entryOf(r, 'line offset').value, -196);
            testCase.verifyEqual(entryOf(r, 'line number').value, 1);
            testCase.verifyEqual(entryOf(r, 'high colour').value, [255 255 255]);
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
            testCase.verifyEqual(entryOf(r, 'orientation').value, 90);
            % the keys gratingRecipe does not read: periodicstim's rows, else
            % the v1 name as a label
            g.chromhigh = [255 255 255];
            g.nCycles = 3;
            g.mystery = 'x';
            r = ndi.migrate.internal.stimulusRecipe(g, 'grating');
            testCase.verifyEqual(r.term, gr.term);
            testCase.verifyEqual(entryOf(r, 'orientation').value, 90);
            testCase.verifyEqual(entryOf(r, 'high colour').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'high colour').unit.node, 'NCIT:C75765');
            testCase.verifyEqual(entryOf(r, 'cycle count').form, 'count');
            testCase.verifyEqual(entryOf(r, 'cycle count').value, 3);
            testCase.verifyEqual(entryOf(r, 'mystery').form, 'text');
            testCase.verifyEqual(entryOf(r, 'bit depth').value, 8);
            % a blank: still 'blank screen'; its keys as labels, randState
            % the registered Random Seed, the blank flag no entry
            b = struct('isblank', 1);
            testCase.verifyEqual(ndi.migrate.internal.stimulusRecipe(b, 'blank').term, ...
                'blank screen');
            testCase.verifyEmpty(ndi.migrate.internal.stimulusRecipe(b, 'blank').parameters);
            b.BG = [127.5 127.5 127.5];
            b.randState = [1; 2; 3];
            r = ndi.migrate.internal.stimulusRecipe(b, 'blank');
            testCase.verifyEqual(r.term, 'blank screen');
            testCase.verifyEqual(entryOf(r, 'BG').value, [127.5 127.5 127.5]);
            testCase.verifyEqual(entryOf(r, 'Random Seed').variable.node, 'NCIT:C64220');
            testCase.verifyEqual(entryOf(r, 'Random Seed').value, [1; 2; 3]);
            testCase.verifyEmpty(entryOf(r, 'isblank'));
        end

        function testAKindWithNoRecipeIsAnError(testCase)
            testCase.verifyError(@() ndi.migrate.internal.stimulusRecipe( ...
                struct('M', 200), 'unrecognised'), 'ndi:migrate:stimulusRecipe:kind');
        end

        function testSpatialPhaseIsDegreesWithTheRadiansAsSource(testCase)
            p = bar(); p.sPhaseShift = pi / 2;
            r = ndi.migrate.internal.stimulusRecipe(p, 'periodicstim_bars');
            sp = entryOf(r, 'spatial phase');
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
            testCase.verifyEqual(entryOf(r, 'high colour').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'repetitions').form, 'count');
            testCase.verifyEqual(entryOf(r, 'repetitions').value, 2);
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
            e = entryOf(r, 'centre position');
            testCase.verifyEqual(e.value, [100 100]);
            testCase.verifyEqual(e.unit.node, 'om:pixel');
            testCase.verifyEqual(entryOf(r, 'centre radius').value, 50);
            testCase.verifyEqual(entryOf(r, 'centre colour').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'centre colour').unit.node, 'NCIT:C75765');
            testCase.verifyEqual(entryOf(r, 'surround colour').value, [0 0 0]);
            testCase.verifyEqual(entryOf(r, 'stimulus duration').value, 0.5);
            testCase.verifyEqual(entryOf(r, 'stimulus duration').unit.node, 'om:second-Time');
            testCase.verifyEqual(entryOf(r, 'centre onset lag').unit.node, 'om:second-Time');
            testCase.verifyEqual(entryOf(r, 'bit depth').value, 8);
            % the writer's sentinels (loadstim.m): -1 is "no surround" and
            % "never"; the number is kept, with no unit and its meaning named
            e = entryOf(r, 'surround radius (below 0: no surround)');
            testCase.verifyEqual([e.value, double(isempty(e.unit))], [-1 1]);
            e = entryOf(r, 'centre offset lag (0 or below: never)');
            testCase.verifyEqual([e.value, double(isempty(e.unit))], [-1 1]);
            testCase.verifyNotEmpty(entryOf(r, 'surround offset lag (0 or below: never)'));
            testCase.verifyEmpty(entryOf(r, 'surround radius'));
            % 12 fields + bit depth (dispprefs empty: no entry)
            testCase.verifyEqual(numel(r.parameters), 13);
            % a real surround and a real offset lag take their units
            p.surrradius = 80; p.lagoff = 0.25;
            r = ndi.migrate.internal.stimulusRecipe(p, 'centersurroundstim');
            testCase.verifyEqual(entryOf(r, 'surround radius').unit.node, 'om:pixel');
            testCase.verifyEqual(entryOf(r, 'centre offset lag').value, 0.25);
            testCase.verifyEqual(entryOf(r, 'centre offset lag').unit.node, 'om:second-Time');
        end

        function testGliderNoiseCarriesEveryParameter(testCase)
            p = glider();
            r = ndi.migrate.internal.stimulusRecipe(p, 'glidergridstim');
            testCase.verifyEqual(r.term, 'glider noise');
            testCase.verifyEqual(entryOf(r, 'colour 1 (grid value -1)').value, [0 0 0]);
            testCase.verifyEqual(entryOf(r, 'colour 2 (grid value 1)').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'glider correlator').form, 'count');
            testCase.verifyEqual(entryOf(r, 'correlator sign').value, 1);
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
                'glidergridstim'), 'correlator sign').value, -1);
        end

        function testPolygonOffsetsFollowItsUnits(testCase)
            p = polygon();
            r = ndi.migrate.internal.stimulusRecipe(p, 'polygonstim');
            testCase.verifyEqual(r.term, 'polygon');
            testCase.verifyEqual(entryOf(r, 'polygon points').value, [10 5]);
            testCase.verifyEqual(entryOf(r, 'polygon points').unit.node, 'om:pixel', ...
                'drawpoly draws points in pixels whatever units says');
            testCase.verifyEqual(entryOf(r, 'offset').unit, 'degree', 'units 0: degrees');
            testCase.verifyEqual(entryOf(r, 'orthogonal offset').unit, 'degree');
            testCase.verifyEqual(entryOf(r, 'viewing distance').unit.node, 'om:centimetre');
            testCase.verifyEqual(entryOf(r, 'stimulus duration').value, 5);
            testCase.verifyEqual(entryOf(r, 'foreground colour').value, [255 255 255]);
            testCase.verifyEqual(entryOf(r, 'polygon shape').form, 'count');
            % 15 fields + bit depth
            testCase.verifyEqual(numel(r.parameters), 16);
            p.units = 1;
            r = ndi.migrate.internal.stimulusRecipe(p, 'polygonstim');
            testCase.verifyEqual(entryOf(r, 'offset').unit.node, 'om:pixel', 'units 1: pixels');
            % a polygon (shape 1): N x 2 points keep their shape
            p.shape = 1; p.points = [0 0; 10 0; 0 10];
            r = ndi.migrate.internal.stimulusRecipe(p, 'polygonstim');
            testCase.verifyEqual(entryOf(r, 'polygon points').value, [0 0; 10 0; 0 10]);
        end

        function testSoundIsAMethodWithItsFileNameAsText(testCase)
            % [stimulus kinds extend to any recipe] (Jess Haley, 2026-11-30)
            p = viaJson(struct('filename', 'tone.wav', 'background', [128 128 128], ...
                'dispprefs', {{'BGpretime', 1}}));
            r = ndi.migrate.internal.stimulusRecipe(p, 'wavsound');
            testCase.verifyEqual(r.term, 'sound stimulus');
            e = entryOf(r, 'sound file name');
            testCase.verifyEqual(e.form, 'text');
            testCase.verifyEqual(e.value, 'tone.wav');
            testCase.verifyEqual(entryOf(r, 'background colour').unit.node, 'NCIT:C75765');
            testCase.verifyEqual(entryOf(r, 'background duration before stimulus').value, 1);
            % 2 fields + 1 display preference + bit depth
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
            testCase.verifyEqual(entryOf(r, 'image duration').unit.node, 'om:millisecond-Time');
            testCase.verifyEqual(entryOf(r, 'image duration').value, 500);
            testCase.verifyEqual(entryOf(r, 'blank duration between images').value, 1860);
            seed = entryOf(r, 'Random Seed');
            testCase.verifyEqual(seed.variable.node, 'NCIT:C64220');
            testCase.verifyEqual(seed.form, 'count');
            testCase.verifyEqual(entryOf(r, 'image file name prefix').form, 'text');
            testCase.verifyEqual(entryOf(r, 'image directory name').value, ...
                '/Users/vhlab/Documents/depackaged');
            % 13 fields + bit depth (dispprefs empty: no entry)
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
            testCase.verifyEqual(entryOf(r, 'image onset times').value, [0 0.0167]);
            testCase.verifyEqual(entryOf(r, 'image onset times').unit.node, 'om:second-Time');
            testCase.verifyEqual(entryOf(r, 'image directory name').form, 'text');
            verifyUniqueVariables(testCase, r);

            q = viaJson(struct('filename', 'clip.mov', 'rect', [400 300 401 301], ...
                'background', [128 128 128], 'dispprefs', {{}}));
            r = ndi.migrate.internal.stimulusRecipe(q, 'quicktimestim');
            testCase.verifyEqual(r.term, 'movie');
            testCase.verifyEqual(entryOf(r, 'movie file name').value, 'clip.mov');

            q = viaJson(struct('rect', [0 0 200 200], 'BG', [128 128 128], ...
                'dirname', 'images/seq', 'fps', 1, 'number_of_images', 5, ...
                'dispprefs', {{}}));
            r = ndi.migrate.internal.stimulusRecipe(q, 'imageseq');
            testCase.verifyEqual(r.term, 'image sequence');
            testCase.verifyEqual(entryOf(r, 'image count').form, 'count');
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
            testCase.verifyEqual(entryOf(r, 'orientations').value, 0:22.5:180-22.5);
            testCase.verifyEqual(entryOf(r, 'orientations').form, 'matrix');
            testCase.verifyEqual(entryOf(r, 'spatial phases').unit.node, 'om:radian');
            testCase.verifyEqual(size(entryOf(r, 'Random Seed').value), [35 1]);
            testCase.verifyEqual(entryOf(r, 'repetitions').value, 2);
            testCase.verifyEqual(entryOf(r, 'flash duration').unit.node, 'om:second-Time');
            % the base grating: periodicstim's rows, prefixed
            testCase.verifyEqual(entryOf(r, 'base grating orientation').value, 180);
            testCase.verifyEqual(entryOf(r, 'base grating spatial frequency').value, 1);
            testCase.verifyEqual(entryOf(r, 'base grating line offset').value, -196);
            testCase.verifyEqual(entryOf(r, 'base grating spatial phase').unit.node, 'om:degree');
            testCase.verifyEmpty(entryOf(r, 'baseps'));
            testCase.verifyEmpty(entryOf(r, 'orientation'), 'the base orientation is prefixed');
            testCase.verifyNotEmpty(entryOf(r, 'bit depth'));
            verifyUniqueVariables(testCase, r);
            % 8 own fields + 23 base fields + 1 base display preference + bit depth
            testCase.verifyEqual(numel(r.parameters), 8 + 23 + 1 + 1);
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
