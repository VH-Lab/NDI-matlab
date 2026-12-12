classdef TestSecondPassTermCheck < matlab.unittest.TestCase
%TESTSECONDPASSTERMCHECK The second-pass builders whose terms are all
%   registered build with DID-matlab's T19 term check (strictMode
%   'TermRegistry') armed, and do not turn it off (VH-Lab/NDI-matlab#1399).
%
%   ndi.migrate.internal.termRegistryOff stays only where a builder still
%   writes a term the registry does not hold: the stimulus-kind method terms
%   (stimulusMethod), the control pairing's drafted label for a rule the
%   decision does not name (stimulusPresentationToItem controlCalculation;
%   the decided rule builds armed, TestControlCovariate), and, only when written,
%   the setup start and shutdown end covariates of a presentation and the
%   stimulator's event observations (itemBody, ndi.migrate.local
%   resolveStimulatorEvents): decided terms still to be minted ([terms owed
%   by today's decisions], Jess Haley, 2026-12-11). The manipulation's
%   inline method is the registered OBI:0000807 since [presentation and
%   control method terms] (2026-12-11), so itemManipulation builds with the
%   check as the caller set it.
%   The other re-armed builds are tested with the check armed in
%   TestIngestedStimulusBodies, TestIngestedArchiveBodies and
%   TestStimulusPresentationItem, beside their fixtures.
%
%   Needs did2.build and a did-schema with a term registry on DID_SCHEMA_PATH.

    methods (TestClassSetup)
        function needTheV2Builder(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.statement')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(did2.schema.cache.shared().hasClass('entity'), ...
                'no V_eta schema set (`entity`) where did2.schema.cache looks');
        end
    end

    methods (Test)

        function testTheRearmedBuildersDoNotTurnTheCheckOff(testCase)
            % the files whose every build is checked: no call to
            % termRegistryOff is left in them (comments aside)
            for f = {'softwareEntity', 'sessionCohort', 'ingestedStimulusBodies', ...
                    'ingestedArchiveBodies'}
                src = fileread(which(['ndi.migrate.internal.' f{1}]));
                lines = strtrim(splitlines(src));
                code = lines(~startsWith(lines, '%'));
                testCase.verifyFalse(any(contains(code, 'termRegistryOff(')), ...
                    sprintf('%s turns the term check off', f{1}));
            end
        end

        function testASoftwareEntityIsBuiltWithTheCheckArmed(testCase)
            armTermCheck(testCase);
            [docs, swId, key] = ndi.migrate.internal.softwareEntity('NDI-matlab', '1.2.3', ...
                'https://github.com/VH-Lab/NDI-matlab', 'sess_1', '2025-09-11T12:48:21.932Z');
            testCase.verifyTrue(logical(did2.schema.cache.strictMode('TermRegistry')), ...
                'the check is still armed after the build');
            testCase.verifyNumElements(docs, 2, 'the entity and its version assertion');
            testCase.verifyNotEmpty(swId);
            testCase.verifyEqual(key, 'NDI-matlab@1.2.3');
            testCase.verifyEqual(char(ndi.v2.blockOf(docs{2}, 'statement', 'variable').node), ...
                'IAO:0000129');
        end

        function testASessionCohortIsBuiltWithTheCheckArmed(testCase)
            armTermCheck(testCase);
            docs = ndi.migrate.internal.sessionCohort('cohort_1', 'sess_1', ...
                {'animal_1', 'animal_2'}, '2025-09-11T12:48:21.932Z');
            testCase.verifyTrue(logical(did2.schema.cache.strictMode('TermRegistry')), ...
                'the check is still armed after the build');
            testCase.verifyNumElements(docs, 3);
            testCase.verifyTrue(ndi.v2.vocabIs('entity_type', ...
                ndi.v2.blockOf(docs{1}, 'entity', 'type'), 'group'));
        end

        function testTheArmedCheckRefusesAnUnregisteredTerm(testCase)
            % the control: with the check armed, the builder these sites call
            % refuses a term the registry does not hold, so the tests above
            % would fail if one of them wrote such a term
            armTermCheck(testCase);
            testCase.verifyError(@() did2.build.statement('assertion', 'x_1', ...
                did2.build.term('', 'a made-up second-pass variable'), ...
                did2.build.valueCell('text', {'v'}, 'Canonical', 'text'), ...
                'ValueKind', 'text', 'SessionId', 'sess_1', 'Validate', false), ...
                'did2:build:unregisteredTerm');
        end
    end
end

function armTermCheck(testCase)
% arm the T19 term check for this test, on a schema that has a registry
testCase.assumeTrue(did2.schema.termIndex().present, ...
    'the schema in use has no term registry: nothing to check against');
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end
