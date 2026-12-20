classdef TestRecipeParameterList < matlab.unittest.TestCase
%TESTRECIPEPARAMETERLIST ndi.migrate.internal.recipeParameterList builds each
%   distinct list once, and a reused list is the list a build returns.
%
%   B's 1,242 presentations make 53,144 method documents whose parameter
%   lists mostly repeat; the stimulus pass of ndi.migrate.local spent most of
%   its time in did2.build.parameter. The function keeps each list (and each
%   entry) it built, keyed by the bytes of its input and the term registry's
%   strict mode. These tests check that a reused list is identical to a
%   fresh build, that '-clear' empties the memo, that nothing is kept while
%   did2.build.unregisteredTerms collects, and that a build that errors is
%   not kept (it errors again).

    methods (TestClassSetup)
        function needsDid(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.parameter')), ...
                'did2.build.parameter (DID-matlab V2) is not on the path');
        end
    end

    methods (TestMethodSetup)
        function clearMemo(testCase)
            ndi.migrate.internal.recipeParameterList('-clear');
            testCase.addTeardown(@() ndi.migrate.internal.recipeParameterList('-clear'));
            % the stimulus pass builds with the term registry off
            % (stimulusPresentationToItem, ndi.migrate.internal.termRegistryOff)
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
        end
    end

    methods (Test)
        function testAReusedListIsTheBuiltList(testCase)
            e = entries();
            fresh = buildWithoutMemo(e);
            first = ndi.migrate.internal.recipeParameterList(e);
            n = ndi.migrate.internal.recipeParameterList('-count');
            second = ndi.migrate.internal.recipeParameterList(e);
            testCase.verifyEqual(first, fresh);
            testCase.verifyEqual(second, fresh);
            testCase.verifyGreaterThan(n, 0, 'nothing was kept');
            testCase.verifyEqual(ndi.migrate.internal.recipeParameterList('-count'), n, ...
                'an equal list was built again');
            % a list sharing one entry reuses the entry and is still built right
            e2 = e(1);
            e2.value = 7;
            mixed = [e2, e(2)];
            testCase.verifyEqual(ndi.migrate.internal.recipeParameterList(mixed), ...
                buildWithoutMemo(mixed));
        end

        function testClearEmptiesTheMemo(testCase)
            ndi.migrate.internal.recipeParameterList(entries());
            testCase.verifyGreaterThan(ndi.migrate.internal.recipeParameterList('-count'), 0);
            ndi.migrate.internal.recipeParameterList('-clear');
            testCase.verifyEqual(ndi.migrate.internal.recipeParameterList('-count'), 0);
        end

        function testNothingIsKeptWhileUnregisteredTermsAreCollected(testCase)
            prev = did2.build.unregisteredTerms('-collect', true);
            testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prev));
            e = entries();
            testCase.verifyEqual(ndi.migrate.internal.recipeParameterList(e), ...
                buildWithoutMemo(e));
            testCase.verifyEqual(ndi.migrate.internal.recipeParameterList('-count'), 0);
        end

        function testAnEmptyListIsEmpty(testCase)
            testCase.verifyEmpty(ndi.migrate.internal.recipeParameterList(entries([])));
        end

        function testABuildThatErrorsIsNotKept(testCase)
            prev = did2.schema.cache.strictMode('TermRegistry', true);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
            e = entries();
            e(1).variable = did2.build.term('EMPTY:9999999', 'not a registered term');
            try
                buildWithoutMemo(e);
                testCase.assumeFail('this schema does not refuse the unregistered variable');
            catch
            end
            testCase.verifyError(@() ndi.migrate.internal.recipeParameterList(e), ...
                'did2:build:unregisteredTerm');
            testCase.verifyError(@() ndi.migrate.internal.recipeParameterList(e), ...
                'did2:build:unregisteredTerm');
        end
    end
end

function e = entries(which)
% two recipe entries in stimulusRecipe's shape: a count and a text setting
e = struct('variable', {did2.build.term('EMPTY:0000368', 'onset time'), ...
    did2.build.term('EMPTY:0000369', 'offset time')}, ...
    'unit', {[], []}, 'form', {'count', 'text'}, 'value', {3, 'abc'});
if nargin == 1
    e = e(which);
end
end

function params = buildWithoutMemo(entries)
% what recipeParameterList built before it kept anything
out = {};
for k = 1:numel(entries)
    p = entries(k);
    switch p.form
        case 'count'
            args = {'Count', p.value};
        case 'text'
            args = {'Text', p.value};
        otherwise
            args = {'Value', p.value};
    end
    out{end+1} = did2.build.parameter(p.variable, args{:}); %#ok<AGROW>
end
params = [];
if ~isempty(out)
    params = did2.build.list(out{:});
end
end
