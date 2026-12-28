classdef TestWriterPyramid < matlab.unittest.TestCase
%TESTWRITERPYRAMID The v2 writer's pyramid option, on the class files and an in-memory store.
%
%   A statement row gives its value as an array (`@data`,
%   ndi.v2.writer.sampledData): its statement gets the full-resolution
%   `sampled_body`, and its `pyramid` adds one `redundant` `sampled_body`
%   per level, owned by the same statement, its reduction in its
%   `conditions`. Builds the writer option of did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [pyramids are a data-body
%   option] (Jess Haley, 2026-12-21), with [a pyramid level is a reduction
%   of the full data], [pyramid levels are coarser versions of the signal
%   they sit on], [anti-aliased decimation is a reduction], [the pyramid
%   reduction terms] (2026-12-22), [the statistics a pyramid level names]
%   and [a decimated level names its filter] (2026-12-26), as
%   ndi.unittest.v2.writer.TestWriterPlan tests the rest of the plan
%   (VH-Lab/NDI-matlab#1007).
%
%   The registry's condition_bindings are checked by DID-matlab's
%   did2.schema.conditionBindingProblems (DID-matlab #736) on the rows
%   ndi.unittest.v2.writer.fakeContext copies from did-schema main.
%
%   The suggestion of [the makers suggest pyramid levels for big data]
%   (Jess Haley, 2026-12-22): a big @data body given without a pyramid
%   writes no level and is listed in the report's pyramid_suggestions; the
%   person passes the levels back ('suggested' takes them as they are), gives
%   their own, or says 'none'.
%
%   Filtered when did2.build, did2.schema.conditionBindingProblems or a v2
%   schema with `entity` is missing.

    properties
        Store
        Ctx
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.schema.conditionBindingProblems')), ...
                'did2.schema.conditionBindingProblems (DID-matlab #736) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = ndi.v2.writer.plan([part('sessions', ses, sheet('main', {'local_identifier'}, ...
                {'session_2026_12_01'})), part('mice', org, sheet('main', {'local_identifier'}, ...
                {'mouse_0001'}))], testCase.Ctx, struct());
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end
    end

    methods (Test)
        function testAMeanLevelIsARedundantBodyOfTheSameStatement(testCase)
            v = (1:100)';
            [r, w] = testCase.planData(v, struct('factor', 10, 'statistic', 'mean'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 3, 'the statement, its full body and one level, in one commit');
            [st, full, levels] = split(w.adds);
            testCase.verifyTrue(st.external, 'the statement''s value is in its bodies');
            testCase.verifyEqual(st.data_type, 'float64', 'the one place the element type lives');
            testCase.verifyFalse(isfield(st, 'term'), 'and it writes no value cell');
            testCase.verifyFalse(full.redundant, 'the full-resolution body is the measurement');
            testCase.verifyEmpty(full.conditions);
            testCase.verifyEqual(full.dimensions{1}.n, 100);
            testCase.verifyEqual(readBack(full, 'double'), v);
            testCase.verifyNumElements(levels, 1);
            lv = levels{1};
            testCase.verifyEqual(owner(lv), st.id, 'the level is a body of the same statement');
            testCase.verifyEqual(owner(full), st.id);
            testCase.verifyTrue(lv.redundant, 'a level adds nothing beyond the full body');
            testCase.verifyEqual(lv.dimensions{1}.n, 10, 'its own dimensions give its size');
            testCase.verifyEqual(lv.dimensions{1}.term.node, 'om:Time');
            testCase.verifyNumElements(lv.conditions, 1);
            testCase.verifyEqual(lv.conditions{1}.variable.node, 'STATO:0000039');
            testCase.verifyEqual(lv.conditions{1}.term.node, 'NCIT:C53319');
            testCase.verifyEqual(readBack(lv, 'double'), (5.5:10:95.5)', 'AbsTol', 1e-12, ...
                'the mean of each block of 10 samples');
            c = lv.covariates{1};
            testCase.verifyEqual(c.spacing, 0.01, 'AbsTol', 1e-15, 'one sample per 10 ms');
            testCase.verifyEqual(c.origin, 0.0045, 'AbsTol', 1e-15, 'at the centre of its first block');
            testCase.verifyNotEqual(lv.id, full.id);
            testCase.verifyEqual(sort(r.per_row(1).documents), sort({st.id, full.id, lv.id}));
            % a re-run with the same data writes nothing: every id is stable
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w2] = testCase.planData(v, struct('factor', 10, 'statistic', 'mean'));
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyEmpty(w2.adds);
            testCase.verifyEmpty(w2.updates);
            % changed data: new versions of the bodies, not of the statement
            [r, w2] = testCase.planData(v * 2, struct('factor', 10, 'statistic', 'mean'), ...
                'Reason', 'recalibrated');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEmpty(w2.adds);
            ids = arrayfun(@(u) u.doc.id, w2.updates, 'UniformOutput', false);
            testCase.verifyEqual(sort(ids), sort({full.id, lv.id}), ...
                'the full body and its level are new versions; the statement is unchanged');
        end

        function testAnEnvelopeLevelHasALengthTwoDimensionAndNoStatistic(testCase)
            v = [3 1 4 1 5 9 2 6 5 3 5 8]';
            [r, w] = testCase.planData(v, struct('factor', 4, 'statistic', 'envelope'));
            testCase.verifyEmpty(r.refusals);
            [~, ~, levels] = split(w.adds);
            lv = levels{1};
            testCase.verifyTrue(lv.redundant);
            testCase.verifyEmpty(lv.conditions, ...
                '[the statistics a pyramid level names]: an envelope carries no statistic term');
            testCase.verifyNumElements(lv.dimensions, 2);
            testCase.verifyEqual(lv.dimensions{1}.n, 3);
            testCase.verifyEqual(lv.dimensions{2}.n, 2, 'the min/max dimension of length 2');
            testCase.verifyEqual(lv.dimensions{2}.term.node, 'STATO:0000039');
            testCase.verifyEqual(lv.datum_order, 'F');
            env = lv.covariates{end};
            testCase.verifyEqual(env.along, 1, 'the covariate along the added dimension (0-based)');
            testCase.verifyEqual({env.term.node}, {'STATO:0000150', 'STATO:0000151'}, ...
                ['minimum and maximum from STATO ([one term for maximum], Jess Haley, 2026-12-27; ' ...
                 'it was maximum from NCIT, [the pyramid reduction terms])']);
            testCase.verifyEqual({env.term.name}, {'minimum observed value', 'maximum observed value'});
            testCase.verifyEqual(readBack(lv, 'double'), [1; 2; 3; 4; 9; 8], ...
                'the minima, then the maxima, of each block of 4 (column-major)');
        end

        function testADecimationLevelNamesItsFilter(testCase)
            t = (0:9999)' / 1000;
            v = sin(2 * pi * 5 * t);
            lev = struct('factor', 10, 'statistic', 'decimation', 'filter', ...
                struct('type', 'Finite Impulse Response filter', 'order', 64, 'cutoff', 40));
            [r, w] = testCase.planData(v, lev);
            testCase.verifyEmpty(r.refusals);
            [~, ~, levels] = split(w.adds);
            lv = levels{1};
            c = lv.conditions;
            vars = cellfun(@(x) x.variable.node, c, 'UniformOutput', false);
            testCase.verifyEqual(vars, {'STATO:0000039', 'EMPTY:0000596', 'EMPTY:0000394', 'NCIT:C94895'}, ...
                '[a decimated level names its filter]: type, order and cutoff beside the statistic');
            testCase.verifyEqual(c{1}.term.node, 'EMPTY:0000595');
            testCase.verifyEqual(c{2}.term.node, 'wikidata:Q117785', 'the registered filter type');
            testCase.verifyEqual(c{3}.count, 64);
            testCase.verifyEqual(c{4}.numeric, 40);
            testCase.verifyEqual(c{4}.unit.node, 'om:hertz');
            x = readBack(lv, 'double');
            testCase.verifyNumElements(x, 1000);
            kept = v(1:10:end);
            testCase.verifyEqual(x(100:900), kept(100:900), 'AbsTol', 5e-3, ...
                'a 5 Hz sine passes a 40 Hz low-pass, every 10th sample kept, unshifted');
            cov = lv.covariates{1};
            testCase.verifyEqual(cov.origin, 0, 'the kept sample is the block''s first');
            testCase.verifyEqual(cov.spacing, 0.01, 'AbsTol', 1e-15);
        end

        function testADecimationLevelMissingItsFilterIsRefused(testCase)
            v = (1:100)';
            [r, w] = testCase.planData(v, struct('factor', 10, 'statistic', 'decimation'));
            testCase.verifyEqual(r.outcomes.refused, 1);
            testCase.verifyEqual(r.refusals(1).code, 'missing filter');
            testCase.verifyEqual(r.refusals(1).column, '@data.pyramid(1).filter');
            testCase.verifyTrue(contains(r.refusals(1).sentence, 'filter order'));
            testCase.verifyEmpty(w.adds, 'nothing is written for the row');
            % a filter with no order is refused too
            lev = struct('factor', 10, 'statistic', 'decimation', 'filter', ...
                struct('type', 'Butterworth filter', 'cutoff', 40));
            r = testCase.planData(v, lev);
            testCase.verifyEqual(r.refusals(1).code, 'missing filter');
            testCase.verifyTrue(contains(r.refusals(1).sentence, 'filter order'));
            testCase.verifyFalse(contains(r.refusals(1).sentence, 'filter type'));
            % a cutoff above the level's Nyquist frequency would alias
            lev.filter.order = 4;
            lev.filter.cutoff = 80;
            r = testCase.planData(v, lev);
            testCase.verifyEqual(r.refusals(1).code, 'cutoff above Nyquist');
        end

        function testAStatisticOffTheListIsRefusedOnARedundantBody(testCase)
            v = (1:100)';
            % the writer's own list: Standard Deviation is registered, and
            % not a statistic a level may name
            [r, w] = testCase.planData(v, struct('factor', 10, 'statistic', 'NCIT:C53322'));
            testCase.verifyEqual(r.refusals(1).code, 'statistic not on the list');
            testCase.verifyEqual(r.refusals(1).column, '@data.pyramid(1).statistic');
            testCase.verifyEmpty(w.adds);
            % and the registry's: with a condition_bindings list that has
            % no Median, a median level is refused by
            % did2.schema.conditionBindingProblems on its redundant body
            testCase.Ctx.conditionProblems = @(c, chain, doc) ...
                did2.schema.conditionBindingProblems(c, chain, registryWithoutMedian(), doc);
            [r, w] = testCase.planData(v, struct('factor', 10, 'statistic', 'median'));
            testCase.verifyEqual(r.refusals(1).code, 'condition binding');
            testCase.verifyEqual(r.refusals(1).column, '@data.pyramid(1)');
            testCase.verifyTrue(contains(r.refusals(1).sentence, 'statistic'));
            testCase.verifyEmpty(w.adds);
            % the closed list governs only a redundant body: the full body
            % carries no conditions, and a mean level still passes
            [r, w] = testCase.planData(v, struct('factor', 10, 'statistic', 'mean'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 3);
        end

        function testEveryStatisticOnTheListIsComputedFromTheFullData(testCase)
            % [a pyramid level is a reduction of the full data]; a block
            % past the end is reduced over the samples it has
            v = [4 8 1 1 2 9 3]';
            words = {'mean', 'maximum', 'minimum', 'sum', 'mode', 'nearest', 'median'};
            want = {[13/3; 4; 3], [8; 9; 3], [1; 1; 3], [13; 12; 3], [1; 1; 3], [4; 1; 3], [4; 2; 3]};
            lev = struct('factor', repmat({3}, 1, 7), 'statistic', words);
            [r, w] = testCase.planData(v, lev);
            testCase.verifyEmpty(r.refusals);
            [~, ~, levels] = split(w.adds);
            testCase.verifyNumElements(levels, 7, 'one body per level');
            for k = 1:numel(levels)
                testCase.verifyEqual(readBack(levels{k}, 'double'), want{k}, 'AbsTol', 1e-12, words{k});
            end
            ids = cellfun(@(b) b.id, levels, 'UniformOutput', false);
            testCase.verifyNumElements(unique(ids), 7, 'each level has its own id');
            % reordering the list keeps each level's id (its role is its factor
            % and statistic, not its place)
            [~, w2] = testCase.planData(v, lev(end:-1:1));
            [~, ~, levels2] = split(w2.adds);
            testCase.verifyEqual(sort(cellfun(@(b) b.id, levels2, 'UniformOutput', false)), sort(ids));
        end

        function testABigTimeSeriesIsSuggestedLevelsAndGetsNone(testCase)
            % [the makers suggest pyramid levels for big data] (Jess Haley,
            % 2026-12-22): a million samples per channel or more is
            % suggested levels, at a fixed factor (10), until the coarsest
            % fits a screen width (at most 2,000); "nothing is added
            % without them"
            v = zeros(1e6, 1);
            [r, w] = testCase.planData(v, []);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 2, 'the statement and its full body; no level');
            testCase.verifyNumElements(r.pyramid_suggestions, 1);
            sg = r.pyramid_suggestions(1);
            testCase.verifyEqual(sg.row, 1);
            testCase.verifyEqual(sg.size, 1e6);
            testCase.verifyFalse(sg.accepted);
            testCase.verifyNotEmpty(sg.reason);
            testCase.verifyEqual([sg.levels.factor], [10 100 1000], 'the coarsest: 1,000 samples');
            testCase.verifyEqual(unique({sg.levels.statistic}), {'envelope'});
            % a body just under the threshold is not suggested levels
            r = testCase.planData(zeros(999999, 1), []);
            testCase.verifyEmpty(r.pyramid_suggestions);
        end

        function testThePersonAcceptsOrOverridesTheSuggestion(testCase)
            v = zeros(1e6, 1);
            r = testCase.planData(v, []);
            sugg = r.pyramid_suggestions(1).levels;
            % passing the suggestion back writes its levels
            [r, w] = testCase.planData(v, sugg);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 5, 'the statement, its full body and 3 levels');
            testCase.verifyEmpty(r.pyramid_suggestions, 'the person''s own list is not suggested again');
            [~, ~, levels] = split(w.adds);
            n = sort(cellfun(@(b) b.dimensions{1}.n, levels));
            testCase.verifyEqual(n, [1000 10000 100000]);
            % 'suggested' takes the suggestion as it is, and says so
            [r, w2] = testCase.planData(v, 'suggested');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w2.adds, 5);
            testCase.verifyTrue(r.pyramid_suggestions(1).accepted);
            testCase.verifyEqual(sort(cellfun(@(b) b.id, w2.adds, 'UniformOutput', false)), ...
                sort(cellfun(@(b) b.id, w.adds, 'UniformOutput', false)), 'the same documents');
            % an override: the person's own list
            [r, w] = testCase.planData(v, struct('factor', 1000, 'statistic', 'mean'));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 3);
            testCase.verifyEmpty(r.pyramid_suggestions);
            % 'none': no level, and no suggestion
            [r, w] = testCase.planData(v, 'none');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 2);
            testCase.verifyEmpty(r.pyramid_suggestions);
        end

        function testAFrameIndexedTrackIsNotSuggestedLevels(testCase)
            % Haley's position and distance tracks (ndi.setup.conv.haley.
            % trackDocuments) are keyed by video frame, a covariate counted
            % in frames, not seconds: a long track is not a time series by
            % the rule, so it is never suggested levels
            n = 2e6;
            frame = struct('node', 'EMPTY:0000309', 'name', 'video frame');
            d = ndi.v2.writer.sampledData(zeros(n, 1, 2), ...
                {struct('term', frame, 'n', n), struct('term', 'Body Part', 'n', 1), ...
                 struct('term', 'Coordinate', 'n', 2)}, ...
                'Covariates', {struct('variable', frame, 'along', 0, 'origin', 0, 'spacing', 1, ...
                    'unit', struct('node', 'EMPTY:0000260', 'name', 'frame'))});
            rows = sheet('main', {'entity', 'variable.name', '@data'}, {'mouse_0001', 'species', d});
            [r, w] = ndi.v2.writer.plan(part('statements', dataSpec(), rows), testCase.Ctx, struct());
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 2);
            testCase.verifyEmpty(r.pyramid_suggestions);
        end

        function testABigImageIsSuggestedLevelsPerSide(testCase)
            % more than 4,096 on a side: halved per level until at most
            % 1,024 on a side; a side that already fits is not reduced
            um = struct('node', 'om:micrometre', 'name', 'micrometre');
            x = struct('node', 'STATO:0000006', 'name', 'x-axis');
            y = struct('node', 'STATO:0000008', 'name', 'y-axis');
            d = ndi.v2.writer.sampledData(zeros(4100, 2, 'uint8'), ...
                {struct('term', x, 'n', 4100), struct('term', y, 'n', 2)}, ...
                'Covariates', {struct('variable', x, 'along', 0, 'origin', 0, 'spacing', 1, 'unit', um), ...
                               struct('variable', y, 'along', 1, 'origin', 0, 'spacing', 1, 'unit', um)});
            rows = sheet('main', {'entity', 'variable.name', '@data'}, {'mouse_0001', 'species', d});
            r = ndi.v2.writer.plan(part('statements', dataSpec(), rows), testCase.Ctx, struct());
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(r.pyramid_suggestions, 1);
            lv = r.pyramid_suggestions(1).levels;
            testCase.verifyEqual(vertcat(lv.factor), [2 1; 4 1; 8 1]);
            testCase.verifyEqual(unique({lv.statistic}), {'Median'}, ...
                '[the default pyramid reductions]: an image of numbers takes the median');
            % the rule itself: a deep stack, a mask, and a stack that fits
            [lv, why] = ndi.v2.writer.suggestPyramid([2048 2048 8], {'space', 'space', 'space'}, 'uint16');
            testCase.verifyEqual(vertcat(lv.factor), [2 2 1], 'more than 4096 x 4096 in all');
            testCase.verifyTrue(contains(why, 'deep stack'));
            lv = ndi.v2.writer.suggestPyramid([8192 6000], {'space', 'space'}, 'logical');
            testCase.verifyEqual(vertcat(lv.factor), [2 2; 4 4; 8 8]);
            testCase.verifyEqual(unique({lv.statistic}), {'Mode'}, 'a mask takes the mode');
            testCase.verifyEmpty(ndi.v2.writer.suggestPyramid([1024 1024 100], ...
                {'space', 'space', 'space'}, 'uint16'), 'every side already fits a screen');
            testCase.verifyEmpty(ndi.v2.writer.suggestPyramid([5e6 4], {'other', 'other'}, 'double'), ...
                'a dimension that is neither time nor space never makes a body big');
        end

        function testAnIntegerImageIsSuggestedMedianLevelsInItsOwnType(testCase)
            % [the default pyramid reductions]: an image's suggested levels
            % are the median, the lower of the two middle values on an even
            % block, so every value is one the block holds, and every level
            % is stored in the image's element type
            for cls = {'int8', 'uint16'}
                c = cls{1};
                % rows alternate 1 and 3: every block of 2, 4 or 8 rows
                % holds as many 1s as 3s, so its lower median is 1 (a mean
                % would be 2)
                img = repmat(cast([1; 3], c), 2050, 2);
                [r, w] = testCase.planImage(img, []);
                testCase.verifyEmpty(r.refusals);
                testCase.verifyNumElements(w.adds, 2, 'no level is written without the person');
                lv = r.pyramid_suggestions(1).levels;
                testCase.verifyEqual(vertcat(lv.factor), [2 1; 4 1; 8 1], c);
                testCase.verifyEqual(unique({lv.statistic}), {'Median'}, c);
                [r, w] = testCase.planImage(img, 'suggested');
                testCase.verifyEmpty(r.refusals);
                [st, full, levels] = split(w.adds);
                testCase.verifyEqual(st.data_type, c, 'the one element type of every body');
                testCase.verifyEqual(readBack(full, [c '=>' c]), img(:));
                testCase.verifyNumElements(levels, 3);
                for k = 1:numel(levels)
                    b = levels{k};
                    testCase.verifyEqual(b.conditions{1}.term.node, 'NCIT:C28007', 'the median');
                    n = b.dimensions{1}.n * b.dimensions{2}.n;
                    testCase.verifyEqual(fileBytes(b), n * bytesOf(c), ...
                        [c ': the level is stored in the image''s type']);
                    x = readBack(b, [c '=>' c]);
                    testCase.verifyClass(x, c);
                    testCase.verifyEqual(x, ones(n, 1, c), ...
                        [c ': the lower median of {1,3,...} is 1, a value the block holds']);
                end
            end
            % a 2x2 block {1,1,3,3}: the lower median, 1
            [r, w] = testCase.planImage(uint16([1 3; 1 3]), ...
                struct('factor', [2 2], 'statistic', 'median'));
            testCase.verifyEmpty(r.refusals);
            [~, ~, levels] = split(w.adds);
            testCase.verifyNumElements(levels, 1);
            testCase.verifyEqual(readBack(levels{1}, 'uint16=>uint16'), uint16(1));
            testCase.verifyEqual(fileBytes(levels{1}), 2, 'one uint16');
        end

        function testAMeanLevelOfAnIntegerBodyKeepsItsType(testCase)
            % every level, with any statistic, is stored in its source's
            % element type: a mean of integers is rounded back to the type
            v = uint16([1 2 4 4 10 20])';
            [r, w] = testCase.planData(v, struct('factor', 2, 'statistic', 'mean'));
            testCase.verifyEmpty(r.refusals);
            [st, ~, levels] = split(w.adds);
            testCase.verifyEqual(st.data_type, 'uint16');
            testCase.verifyNumElements(levels, 1);
            testCase.verifyEqual(fileBytes(levels{1}), 3 * 2, 'three uint16 values');
            x = readBack(levels{1}, 'uint16=>uint16');
            testCase.verifyClass(x, 'uint16');
            testCase.verifyEqual(x, uint16([2; 4; 15]), 'the means 1.5, 4 and 15, rounded');
            % a mask keeps mode, and its level is logical
            [lv] = ndi.v2.writer.suggestPyramid([8192 2], {'space', 'space'}, 'logical');
            testCase.verifyEqual(unique({lv.statistic}), {'Mode'}, 'a mask takes the mode');
            [r, w] = testCase.planData(logical([1 1 0 0 1 0])', struct('factor', 3, 'statistic', 'mode'));
            testCase.verifyEmpty(r.refusals);
            [st, ~, levels] = split(w.adds);
            testCase.verifyEqual(st.data_type, 'bool');
            testCase.verifyEqual(fileBytes(levels{1}), 2, 'two one-byte values');
            testCase.verifyEqual(readBack(levels{1}, 'uint8'), [1; 0]);
        end

        function testARowGivesDataInTheStructForm(testCase)
            % at_data holds the sampledData struct, never expanded into columns
            d = ndi.v2.writer.sampledData((1:4)', {timeDimension(4)}, 'Covariates', {timeCovariate()}, ...
                'Pyramid', struct('factor', 2, 'statistic', 'max'));
            sp = dataSpec();
            sh = ndi.v2.writer.readInput(struct('entity', 'mouse_0001', ...
                'variable', struct('name', 'species'), 'at_data', d), [], sp);
            testCase.verifyTrue(any(strcmp(sh(1).columns, '@data')));
            testCase.verifyTrue(isstruct(sh(1).cells{1, strcmp(sh(1).columns, '@data')}));
            [r, w] = ndi.v2.writer.plan(part('statements', sp, sh), testCase.Ctx, struct());
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(w.adds, 3);
        end

        function testARegisteredDimensionTermPasses(testCase)
            % [dimension terms go through the term check] (Jess Haley,
            % 2026-12-27): a dimension's term and a covariate's variable
            % are checked like a template cell's; a registered one named
            % by its name alone is written as the registry has it
            d = ndi.v2.writer.sampledData((1:4)', {struct('term', 'time', 'n', 4)}, ...
                'Covariates', {struct('variable', struct('node', '', 'name', 'time'), 'along', 0, ...
                    'origin', 0, 'spacing', 0.001, 'unit', struct('node', 'om:second-Time', 'name', 'second'))});
            [r, w] = testCase.planCell(d);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEmpty(r.staged_terms);
            [~, full] = split(w.adds);
            testCase.verifyEqual(full.dimensions{1}.term, struct('node', 'om:Time', 'name', 'time'));
            testCase.verifyEqual(full.covariates{1}.variable, struct('node', 'om:Time', 'name', 'time'));
        end

        function testAnUnknownDimensionTermIsRefusedWithMatches(testCase)
            % neither registered nor staged: the usual refusal, with the
            % registered terms like it
            d = ndi.v2.writer.sampledData((1:4)', {struct('term', 'body mass', 'n', 4)}, ...
                'Covariates', {timeCovariate()});
            [r, w] = testCase.planCell(d);
            testCase.verifyEqual(r.refusals(1).code, 'not in registry');
            testCase.verifyEqual(r.refusals(1).column, '@data.dimensions(1).term');
            testCase.verifyTrue(contains(r.refusals(1).sentence, '"Body Weight" (NCIT:C81328, synonym match)'), ...
                r.refusals(1).sentence);
            testCase.verifyEmpty(w.adds);
            % a covariate's variable is checked the same way
            d = ndi.v2.writer.sampledData((1:4)', {timeDimension(4)}, 'Covariates', ...
                {struct('variable', struct('node', '', 'name', 'body mass'), 'along', 0, ...
                    'origin', 0, 'spacing', 0.001, 'unit', struct('node', 'om:second-Time', 'name', 'second'))});
            [r, w] = testCase.planCell(d);
            testCase.verifyEqual(r.refusals(1).code, 'not in registry');
            testCase.verifyEqual(r.refusals(1).column, '@data.covariates(1).variable');
            testCase.verifyEmpty(w.adds);
            % and a node the registry does not hold
            d = ndi.v2.writer.sampledData((1:4)', ...
                {struct('term', struct('node', 'EMPTY:9999999', 'name', ''), 'n', 4)});
            r = testCase.planCell(d);
            testCase.verifyEqual(r.refusals(1).code, 'not in registry');
        end

        function testACovariateUnitIsChecked(testCase)
            % a covariate's unit goes through the same check as a
            % template's unit cell ([dimension terms go through the term
            % check], [every term is checked]): a registered unit passes,
            % named alone it is written as the registry has it
            cov = timeCovariate();
            cov.unit = 'second';
            d = ndi.v2.writer.sampledData((1:4)', {timeDimension(4)}, 'Covariates', {cov});
            [r, w] = testCase.planCell(d);
            testCase.verifyEmpty(r.refusals);
            [~, full] = split(w.adds);
            testCase.verifyEqual(full.covariates{1}.unit, struct('node', 'om:second-Time', 'name', 'second'));
            % an unknown unit is refused, with the registered terms like it
            cov.unit = struct('node', '', 'name', 'grams');
            d = ndi.v2.writer.sampledData((1:4)', {timeDimension(4)}, 'Covariates', {cov});
            [r, w] = testCase.planCell(d);
            testCase.verifyEqual(r.refusals(1).code, 'not in registry');
            testCase.verifyEqual(r.refusals(1).column, '@data.covariates(1).unit');
            testCase.verifyTrue(contains(r.refusals(1).sentence, '"gram" (om:gram, contains match)'), ...
                r.refusals(1).sentence);
            testCase.verifyEmpty(w.adds);
        end

        function testAStagedDimensionTermIsStagedAndListed(testCase)
            % a staged label passes as {node: "", name: <label>} and is
            % listed for submission with the field and row that use it
            label = 'whisker pad sector';
            d = ndi.v2.writer.sampledData((1:4)', {struct('term', label, 'n', 4)});
            staged = struct('label', label, 'definition', 'one sector of the whisker pad');
            [r, w] = testCase.planCell(d, 'StagedTerms', staged);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyNumElements(r.staged_terms, 1);
            e = r.staged_terms(1);
            testCase.verifyEqual(e.label, label);
            testCase.verifyEqual(e.fields, {'@data.dimensions(1).term'});
            testCase.verifyEqual(e.rows, {'statements:1'});
            testCase.verifyFalse(e.listed, 'not yet on the database''s staged-term list');
            [~, full] = split(w.adds);
            testCase.verifyEqual(full.dimensions{1}.term, struct('node', '', 'name', label));
            % without the staging it is refused
            r = testCase.planCell(d);
            testCase.verifyEqual(r.refusals(1).code, 'not in registry');
        end
    end

    methods
        function [r, w] = planData(testCase, v, pyramid, varargin)
            d = ndi.v2.writer.sampledData(v, {timeDimension(numel(v))}, ...
                'Covariates', {timeCovariate()}, 'Pyramid', pyramid);
            rows = sheet('main', {'entity', 'variable.name', '@data'}, {'mouse_0001', 'species', d});
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(part('statements', dataSpec(), rows), testCase.Ctx, o);
        end

        function [r, w] = planCell(testCase, d, varargin)
            rows = sheet('main', {'entity', 'variable.name', '@data'}, {'mouse_0001', 'species', d});
            [r, w] = ndi.v2.writer.plan(part('statements', dataSpec(), rows), testCase.Ctx, struct(varargin{:}));
        end

        function [r, w] = planImage(testCase, img, pyramid)
            um = struct('node', 'om:micrometre', 'name', 'micrometre');
            x = struct('node', 'STATO:0000006', 'name', 'x-axis');
            y = struct('node', 'STATO:0000008', 'name', 'y-axis');
            d = ndi.v2.writer.sampledData(img, ...
                {struct('term', x, 'n', size(img, 1)), struct('term', y, 'n', size(img, 2))}, ...
                'Covariates', {struct('variable', x, 'along', 0, 'origin', 0, 'spacing', 1, 'unit', um), ...
                               struct('variable', y, 'along', 1, 'origin', 0, 'spacing', 1, 'unit', um)}, ...
                'Pyramid', pyramid);
            rows = sheet('main', {'entity', 'variable.name', '@data'}, {'mouse_0001', 'species', d});
            [r, w] = ndi.v2.writer.plan(part('statements', dataSpec(), rows), testCase.Ctx, struct());
        end
    end
end

function sp = dataSpec()
% the @file case's statement (TestWriterPlan testARowAttachesAFile), with
% its value given as an array
sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term', 'Data', true);
end

function d = timeDimension(n)
d = struct('term', struct('node', 'om:Time', 'name', 'time'), 'n', n);
end

function c = timeCovariate()
% sampled at 1 kHz from 0 s
c = struct('variable', struct('node', 'om:Time', 'name', 'time'), 'along', 0, ...
    'origin', 0, 'spacing', 0.001, 'unit', struct('node', 'om:second-Time', 'name', 'second'));
end

function [st, full, levels] = split(adds)
st = [];
full = [];
levels = {};
for k = 1:numel(adds)
    b = adds{k};
    if ~strcmp(b.document_class.class_name, 'sampled_body')
        st = b;
    elseif b.redundant
        levels{end+1} = b; %#ok<AGROW>
    else
        full = b;
    end
end
end

function id = owner(b)
id = b.depends_on(strcmp({b.depends_on.name}, 'owner_id')).document_id;
end

function x = readBack(b, precision)
f = b.files.file_info(1).locations(1).location;
fid = fopen(f, 'r', 'ieee-le');
x = fread(fid, Inf, precision);
fclose(fid);
end

function n = fileBytes(b)
f = dir(b.files.file_info(1).locations(1).location);
n = f.bytes;
end

function n = bytesOf(cls)
n = numel(typecast(zeros(1, cls), 'uint8'));
end

function reg = registryWithoutMedian()
t = @(n, m) struct('node', n, 'name', m);
stats = [t('NCIT:C53319', 'Arithmetic Mean'), t('NCIT:C25564', 'Maximum'), ...
    t('STATO:0000151', 'maximum observed value'), ...
    t('STATO:0000150', 'minimum observed value'), t('NCIT:C25697', 'Sum'), ...
    t('NCIT:C53320', 'Mode'), t('wikidata:Q4202129', 'nearest-neighbor interpolation'), ...
    t('EMPTY:0000595', 'anti-aliased decimation')];
reg = struct('condition_bindings', {{struct('variable', t('STATO:0000039', 'statistic'), ...
    'class', 'data_body', 'value_form', 'term', 'values', stats, ...
    'values_when', struct('field', 'redundant', 'equals', true))}});
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
