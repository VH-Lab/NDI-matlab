classdef TestGratingRecipe < matlab.unittest.TestCase
%TESTGRATINGRECIPE ndi.migrate.internal.gratingRecipe: one NewStim parameter
%   set -> the term and parameter entries of a `method` document (did-schema
%   #88). Pure struct mapping: no database, no schema.
%
%   The variables and the waveform values are registered terms ([stimulus
%   parameter terms batch 1] (T1) and [waveform values from Wikidata], Jess
%   Haley, 2026-12-04 and 2026-12-07; Waltham-Data-Science/did-schema#89).
%   The term of every grating is "grating" (INVERTED 2026-12-11 from
%   'drifting sinusoidal grating' / 'drifting square-wave grating' /
%   'drifting grating': Decided by Jess Haley, 2026-12-11 [one grating
%   kind]), and degree and hertz carry their registered nodes (T19;
%   VH-Lab/NDI-matlab#1399; they were pinned as names).
%
%   Run with:  runtests('ndi.unittest.migrate.TestGratingRecipe')

    methods (Test)

        function testNewStimNamesMapToMethodParameters(testCase)
            r = ndi.migrate.internal.gratingRecipe(struct('imageType', 2, ...
                'angle', 45, 'sFrequency', 0.5, 'tFrequency', 2, 'contrast', 1));
            testCase.verifyEqual(kindName(r.term), 'grating');
            testCase.verifyEqual(param(r, 'Orientation'), 45);
            testCase.verifyEqual(unit(r, 'Orientation'), struct('node', 'om:degree', 'name', 'degree'));
            testCase.verifyEqual(param(r, 'Spatial Frequency'), 0.5);
            % [Hartley gratings and spatial frequency units] (2) (Jess Haley,
            % 2026-12-11): "cycles per degree" is a new EMPTY unit; it was
            % written by name, and carries its node where the registry in
            % use holds one
            u = unit(r, 'Spatial Frequency');
            testCase.verifyEqual(ndi.v2.termName(u), 'cycles per degree');
            node = ndi.migrate.internal.registryNode('cycles per degree');
            if ~isempty(node)
                testCase.verifyEqual(u.node, node);
            end
            testCase.verifyEqual(param(r, 'Temporal Frequency'), 2);
            testCase.verifyEqual(unit(r, 'Temporal Frequency'), struct('node', 'om:hertz', 'name', 'hertz'));
            testCase.verifyEqual(param(r, 'Contrast'), 1);
            testCase.verifyEqual(param(r, 'spatial waveform'), ...
                struct('node', 'wikidata:Q207527', 'name', 'sine wave'));
            % each variable is the registered term
            nodes = arrayfun(@(e) e.variable.node, r.parameters, 'UniformOutput', false);
            testCase.verifyEqual(nodes, {'NCIT:C165680', 'NCIT:C75389', 'NCIT:C25515', ...
                'NCIT:C70754', 'EMPTY:0000502'});
        end

        function testImageType1IsASquareWave(testCase)
            r = ndi.migrate.internal.gratingRecipe(struct('imageType', 1, 'angle', 0));
            % [one grating kind]: the waveform is the parameter, not the term
            testCase.verifyEqual(kindName(r.term), 'grating');
            testCase.verifyEqual(param(r, 'spatial waveform'), ...
                struct('node', 'wikidata:Q1136640', 'name', 'square wave'));
        end

        function testAnAbsentFieldIsLeftOutNotZero(testCase)
            % The deleted visual_grating value wrote 0 for every absent field,
            % which reads as a measurement.
            r = ndi.migrate.internal.gratingRecipe(struct('angle', 90));
            testCase.verifyEqual(names(r), {'Orientation'});
            testCase.verifyEqual(kindName(r.term), 'grating');
        end

        function testAStaticGratingKeepsItsZeroTemporalFrequency(testCase)
            r = ndi.migrate.internal.gratingRecipe(struct('angle', 90, 'tFrequency', 0));
            testCase.verifyEqual(param(r, 'Temporal Frequency'), 0);
        end

        function testABlankIsABlankScreenWithNoParameters(testCase)
            r = ndi.migrate.internal.gratingRecipe(struct('isblank', 1, 'angle', 0), 'blank');
            testCase.verifyEqual(kindName(r.term), 'blank screen');
            testCase.verifyEmpty(r.parameters);
        end

        function testSnakeCaseFallback(testCase)
            r = ndi.migrate.internal.gratingRecipe(struct('orientation', 135, ...
                'spatial_frequency', 0.4, 'temporal_frequency', 4));
            testCase.verifyEqual(param(r, 'Orientation'), 135);
            testCase.verifyEqual(param(r, 'Spatial Frequency'), 0.4);
            testCase.verifyEqual(param(r, 'Temporal Frequency'), 4);
        end

        function testTwoEqualParameterSetsAreEqualRecipes(testCase)
            % the dedup the caller does is isequal on the recipe
            p = struct('imageType', 2, 'angle', 45, 'sFrequency', 0.04, 'nCycles', 1);
            q = p; q.nCycles = 64;   % a field the recipe does not carry
            testCase.verifyTrue(isequal(ndi.migrate.internal.gratingRecipe(p), ...
                ndi.migrate.internal.gratingRecipe(q)));
        end

    end
end

function v = param(r, name)
v = [];
k = find(strcmp(names(r), name), 1);
if ~isempty(k); v = r.parameters(k).value; end
end

function u = unit(r, name)
u = '';
k = find(strcmp(names(r), name), 1);
if ~isempty(k); u = r.parameters(k).unit; end
end

function n = names(r)
% the variables' names (each variable is a {node, name} term)
n = arrayfun(@(e) e.variable.name, r.parameters, 'UniformOutput', false);
end

function n = kindName(t)
% a recipe's kind term: {node, name} where the term registry in use holds
% the node (ndi.migrate.internal.stimulusKindTerm), else the name
n = t;
if isstruct(t); n = t.name; end
end
