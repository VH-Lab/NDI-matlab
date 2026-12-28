classdef TestPyramidStatisticTerms < matlab.unittest.TestCase
%TESTPYRAMIDSTATISTICTERMS The terms ndi.v2.writer.pyramidLevels reads a level's statistic by.
%
%   [one term for maximum] (Decided by Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1502):
%   maximum moves from NCIT:C25564 'Maximum' to STATO:0000151 'maximum
%   observed value', and minimum is STATO:0000150 'minimum observed value'.
%   Code reads both maximum terms (the read-both step): a level given either
%   term is the same level. It is written with STATO:0000151 (the writer
%   step).
%
%   ndi.v2.writer.pyramidLevels is plain code (no schema, database or
%   toolbox), so these tests call it directly.

    methods (Test)
        function testEitherMaximumTermIsTheSameLevel(testCase)
            v = [4 8 1 1 2 9 3]';
            ref = level(testCase, v, 'max');
            testCase.verifyEqual(ref.values, [8; 9; 3], 'the maximum of each block of 3');
            testCase.verifyEqual(ref.statistic, term('STATO:0000151', 'maximum observed value'), ...
                'written with STATO:0000151 ([one term for maximum], the writer step of #1502)');
            given = {'maximum', 'NCIT:C25564', 'STATO:0000151', 'stato:0000151', ...
                'maximum observed value', 'Maximum', term('NCIT:C25564', 'Maximum'), term('NCIT:C25564', ''), ...
                term('STATO:0000151', 'maximum observed value'), term('STATO:0000151', '')};
            for k = 1:numel(given)
                lv = level(testCase, v, given{k});
                testCase.verifyEqual(lv, ref, sprintf('statistic %s', describe(given{k})));
            end
        end

        function testANodeAndANameThatDisagreeAreRefused(testCase)
            % as before: a node with another term's name names nothing
            v = [4 8 1 1 2 9 3]';
            bad = {term('STATO:0000151', 'Maximum'), term('NCIT:C25564', 'maximum observed value')};
            for k = 1:numel(bad)
                [levels, problems] = ndi.v2.writer.pyramidLevels(v, ...
                    struct('factor', 3, 'statistic', bad{k}), axesOf());
                testCase.verifyEmpty(levels, describe(bad{k}));
                testCase.verifyEqual(problems(1).code, 'statistic not on the list', describe(bad{k}));
            end
        end

        function testAMinimumNamedSTATO0000150IsTheMinimum(testCase)
            v = [4 8 1 1 2 9 3]';
            ref = level(testCase, v, 'min');
            testCase.verifyEqual(ref.values, [1; 1; 3], 'the minimum of each block of 3');
            testCase.verifyEqual(ref.statistic, term('STATO:0000150', 'minimum observed value'));
            given = {'minimum', 'STATO:0000150', 'minimum observed value', ...
                term('STATO:0000150', 'minimum observed value'), term('STATO:0000150', '')};
            for k = 1:numel(given)
                lv = level(testCase, v, given{k});
                testCase.verifyEqual(lv, ref, sprintf('statistic %s', describe(given{k})));
            end
        end

        function testAMaskTakesEitherMaximumTerm(testCase)
            % logical data takes maximum; STATO:0000151 is that maximum
            v = logical([1 0 0 0 1 0]');
            ref = level(testCase, v, 'NCIT:C25564');
            lv = level(testCase, v, 'STATO:0000151');
            testCase.verifyEqual(lv, ref);
            testCase.verifyClass(lv.values, 'logical');
            testCase.verifyEqual(lv.values, [true; true]);
        end
    end
end

function lv = level(testCase, v, statistic)
[levels, problems] = ndi.v2.writer.pyramidLevels(v, ...
    struct('factor', 3, 'statistic', {statistic}), axesOf());
testCase.assertEmpty(problems, sprintf('statistic %s was refused', describe(statistic)));
testCase.assertNumElements(levels, 1);
lv = levels(1);
end

function ax = axesOf()
ax = struct('spacing_s', {[]});
end

function t = term(node, name)
t = struct('node', node, 'name', name);
end

function s = describe(x)
if isstruct(x)
    s = sprintf('{%s, %s}', x.node, x.name);
else
    s = char(x);
end
end
