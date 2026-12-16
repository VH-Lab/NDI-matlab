classdef TestSecondPassTermCheck < matlab.unittest.TestCase
%TESTSECONDPASSTERMCHECK The second-pass builders whose terms are all
%   registered build with DID-matlab's T19 term check (strictMode
%   'TermRegistry') armed, and do not turn it off (VH-Lab/NDI-matlab#1399).
%
%   ndi.migrate.internal.termRegistryOff stays only where a builder still
%   writes a term the registry does not hold: the stimulus-kind method terms
%   (stimulusMethod), the control pairing's drafted label for a rule the
%   decision does not name (stimulusPresentationToItem controlCalculation;
%   the decided rule builds armed, TestControlCovariate). The setup start and
%   shutdown end covariates of a presentation and the stimulator's event
%   observations (stimulusPresentationToItem itemBody and presentationAxes,
%   ndi.migrate.local resolveStimulatorEvents) build armed since their terms
%   were registered (EMPTY:0000579-0582): [term check stays on in NDI's
%   second pass] (Jess Haley, 2026-12-16, did-schema
%   did_v2_go_forward_class_audit.md) says item 3 of [early migration pieces
%   fixed] covers NDI's second pass. The manipulation's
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

        function testThePresentationAndEventBuildersDoNotTurnTheCheckOff(testCase)
            % [term check stays on in NDI's second pass]: the four calls that
            % turned the check off (itemBody's `pending` path, presentationAxes'
            % setup and shutdown covariates, and the two in
            % resolveStimulatorEvents) are gone, and so is the `pending` path
            spi = fileread(which('ndi.migrate.internal.stimulusPresentationToItem'));
            loc = fileread(which('ndi.migrate.local'));
            for f = {{spi, 'itemBody'}, {spi, 'presentationAxes'}, ...
                    {loc, 'resolveStimulatorEvents'}}
                code = functionCode(f{1}{1}, f{1}{2});
                testCase.assertNotEmpty(code, sprintf('%s was not found', f{1}{2}));
                testCase.verifyFalse(any(contains(code, 'termRegistryOff(')), ...
                    sprintf('%s turns the term check off', f{1}{2}));
                testCase.verifyFalse(any(contains(code, 'pending')), ...
                    sprintf('%s still has a `pending` path', f{1}{2}));
            end
        end

        function testAnUnregisteredEventVariableIsRefusedWithTheCheckArmed(testCase)
            % the control for resolveStimulatorEvents: built as it builds a
            % channel's observation (the variable's node from the registry in
            % use), a variable the registry does not hold is refused with the
            % check armed, so that presentation is reverted and reported
            % rather than written with an unregistered term (item 3 of [early
            % migration pieces fixed]); a registered one builds
            armTermCheck(testCase);
            name = 'a made-up stimulator event channel';
            testCase.verifyEqual(ndi.migrate.internal.registryNode(name), '');
            testCase.verifyError(@() did2.build.statement('observation', 'stim_1', ...
                struct('node', ndi.migrate.internal.registryNode(name), 'name', name), [], ...
                'ValueKind', 'time', 'DataBody', true, 'DatumType', 'float64', ...
                'TimeReferenceIds', {'tr_1'}, 'SessionId', 'sess_1', 'Validate', false), ...
                'did2:build:unregisteredTerm');
            obs = did2.build.statement('observation', 'stim_1', ...
                struct('node', ndi.migrate.internal.registryNode('display frame time'), ...
                    'name', 'display frame time'), [], ...
                'ValueKind', 'time', 'DataBody', true, 'DatumType', 'float64', ...
                'TimeReferenceIds', {'tr_1'}, 'SessionId', 'sess_1', 'Validate', false);
            testCase.verifyEqual(char(ndi.v2.blockOf(obs, 'statement', 'variable').node), ...
                'EMPTY:0000581');
            testCase.verifyTrue(logical(did2.schema.cache.strictMode('TermRegistry')), ...
                'the check is still armed');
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

function lines = functionCode(src, name)
% the code lines (comments aside) of the local function NAME in the source
% text SRC: from its `function` line to the next `function` line
srcLines = strtrim(splitlines(src));
starts = find(startsWith(srcLines, 'function '));
k = starts(~cellfun(@isempty, regexp(srcLines(starts), ['=\s*' name '\s*\('], 'once')));
lines = {};
if isempty(k)
    return;
end
next = starts(starts > k(1));
if isempty(next)
    last = numel(srcLines);
else
    last = next(1) - 1;
end
lines = srcLines(k(1):last);
lines = lines(~startsWith(lines, '%'));
end
