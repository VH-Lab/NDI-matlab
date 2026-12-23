classdef TermSuggestionRelayMockTest < matlab.unittest.TestCase
% TERMSUGGESTIONRELAYMOCKTEST - the client of NDI Cloud's term-suggestion relay, against a fake.
%
% ndi.cloud.api.datasets.submitTermSuggestion sends the submission
% ndi.v2.suggestTerms builds to POST /v1/datasets/{id}/term-suggestions
% (ndi-cloud-node manuals/term-suggestion-relay.md). What matters is what
% a working relay will not show: that nothing is sent without the
% submitter's no-PHI confirmation ([a term suggestion from an unpublished
% dataset needs the submitter's no-PHI confirmation], Jess Haley,
% 2026-12-22), that only the keys the relay reads are sent, and that a 403
% or 422 refusal reaches the user with its field and reason.
%
% Runs through the sendRequest seam against
% ndi.test.helper.ScriptedTermSuggestionRelay; nothing reaches the
% network. Tests that call the public wrapper or ndi.v2.suggestTerms do so
% only on paths that refuse before any request is built.

    properties (Constant)
        DatasetId = "0123456789abcdef01234567"
        SubmissionId = "fedcba9876543210fedcba98"
        % the keys the relay reads (ndi-cloud-node
        % api/src/services/term.suggestion.validation.ts)
        SubmissionKeys = {'documents', 'scanned', 'retracted', 'v1_not_scanned', 'listed', ...
            'terms', 'unused', 'bindings'}
        TermKeys = {'label', 'definition', 'ontology', 'node', 'unsupported', 'staged_by', ...
            'staged_at', 'listed', 'registry', 'fields', 'documents', 'example', 'similar'}
        BindingKeys = {'variable', 'field', 'kind', 'value_kind', 'class', 'units', ...
            'ontologies', 'values', 'staged_by', 'staged_at', 'documents'}
    end

    methods (Static)
        function sub = submission()
            % the shape ndi.v2.writer.suggestTerms returns, plus keys the
            % relay does not read (which must not be sent)
            term = struct('label', 'percent active', ...
                'definition', 'Fraction of the recording a cell fires.', ...
                'ontology', 'EMPTY', 'node', '', 'staged_by', 'someone@example.org', ...
                'staged_at', '2026-12-23T00:00:00Z', 'listed', true, ...
                'registry', 'not in registry', 'fields', {{'conditions.variable'}}, ...
                'documents', 3, ...
                'example', struct('id', 'doc1', 'class', 'observation', 'path', '$.conditions[0].variable'), ...
                'similar', struct('node', {}, 'name', {}, 'match', {}, 'via', {}), ...
                'notRead', 'x');
            binding = struct('variable', struct('node', '', 'name', 'percent active'), ...
                'field', '', 'kind', 'staged variable', 'value_kind', 'quantity', ...
                'class', {{'observation'}}, ...
                'units', {{struct('node', 'UO:0000187', 'name', 'percent')}}, ...
                'ontologies', {{'UO'}}, 'values', {{}}, 'staged_by', 'someone@example.org', ...
                'staged_at', '2026-12-23T00:00:00Z', 'documents', 3, 'notRead', 'y');
            sub = struct('documents', 10, 'scanned', 10, 'retracted', 0, 'v1_not_scanned', 0, ...
                'listed', 1, 'terms', term, 'unused', {{}}, 'bindings', binding, ...
                'notRead', 'z');
        end

        function call = relay(status, data, varargin)
            call = ndi.test.helper.ScriptedTermSuggestionRelay(status, data, ...
                'cloudDatasetID', ndi.unittest.TermSuggestionRelayMockTest.DatasetId, varargin{:});
        end

        function created = createdAnswer()
            % 201 as the relay's controller sends it: issueLinks(), where
            % only an ontology-lookup issue carries `ontology`
            issues = {struct('kind', 'registry', 'repository', 'Waltham-Data-Science/did-schema', ...
                    'number', 700, 'url', 'https://github.com/Waltham-Data-Science/did-schema/issues/700', ...
                    'action', 'opened'), ...
                struct('kind', 'ontology-lookup', 'repository', 'Waltham-Data-Science/ndi-ontology-matlab', ...
                    'number', 20, 'url', 'https://github.com/Waltham-Data-Science/ndi-ontology-matlab/issues/20', ...
                    'action', 'commented', 'ontology', 'TESTONT')};
            created = struct('id', char(ndi.unittest.TermSuggestionRelayMockTest.SubmissionId));
            created.issues = issues;
        end
    end

    methods
        function message = errorMessage(testCase, fcn, id)
            % run FCN, check it raises ID, and return the message
            message = '';
            try
                fcn();
                testCase.verifyFail(sprintf('expected the error %s', id));
            catch ME
                testCase.verifyEqual(ME.identifier, id, ME.message);
                message = ME.message;
            end
        end
    end

    methods (Test)

        function testNoConfirmationRefusesLocallyAndSendsNothing(testCase)
            call = ndi.unittest.TermSuggestionRelayMockTest.relay(201, struct(), ...
                'submission', ndi.unittest.TermSuggestionRelayMockTest.submission());
            msg = testCase.errorMessage(@() call.execute(), ...
                'NDI:cloud:termSuggestion:noPhiConfirmation');
            testCase.verifySubstring(msg, 'ConfirmNoPHI');
            testCase.verifySubstring(msg, 'protected health information');
            testCase.verifyEqual(call.callCount, 0, 'nothing may be sent without the confirmation');
        end

        function testOnlyLogicalTrueIsConfirmation(testCase)
            for v = {false, 1, 'yes', "true", []}
                call = ndi.unittest.TermSuggestionRelayMockTest.relay(201, struct(), ...
                    'submission', ndi.unittest.TermSuggestionRelayMockTest.submission(), 'noPhiAttestation', v{1});
                testCase.errorMessage(@() call.execute(), 'NDI:cloud:termSuggestion:noPhiConfirmation');
                testCase.verifyEqual(call.callCount, 0);
            end
        end

        function testWrapperRefusesWithoutConfirmation(testCase)
            % the default is to refuse; this path stops before any request
            testCase.errorMessage(@() ndi.cloud.api.datasets.submitTermSuggestion( ...
                ndi.unittest.TermSuggestionRelayMockTest.DatasetId, ndi.unittest.TermSuggestionRelayMockTest.submission()), ...
                'NDI:cloud:termSuggestion:noPhiConfirmation');
            testCase.errorMessage(@() ndi.cloud.api.datasets.submitTermSuggestion( ...
                ndi.unittest.TermSuggestionRelayMockTest.DatasetId, ndi.unittest.TermSuggestionRelayMockTest.submission(), ...
                'ConfirmNoPHI', false), 'NDI:cloud:termSuggestion:noPhiConfirmation');
        end

        function testSuggestTermsSubmitRefusesBeforeReading(testCase)
            % WHERE is not a database: the refusal must come before it is read
            testCase.errorMessage(@() ndi.v2.suggestTerms(struct(), 'Submit', true, ...
                'CloudDatasetId', ndi.unittest.TermSuggestionRelayMockTest.DatasetId), ...
                'NDI:cloud:termSuggestion:noPhiConfirmation');
        end

        function testConfirmedBodyCarriesAttestationAndOnlyReadKeys(testCase)
            call = ndi.unittest.TermSuggestionRelayMockTest.relay(201, ndi.unittest.TermSuggestionRelayMockTest.createdAnswer(), ...
                'submission', ndi.unittest.TermSuggestionRelayMockTest.submission(), 'noPhiAttestation', true);
            call.execute();
            testCase.verifyEqual(call.callCount, 1);
            json = jsonencode(call.sentBodies{1});
            testCase.verifySubstring(json, '"noPhiAttestation":true');
            body = jsondecode(json);
            testCase.verifyEqual(sort(fieldnames(body)), sort({'schemaVersion'; 'submission'; 'noPhiAttestation'}));
            testCase.verifyEqual(body.schemaVersion, 1);
            testCase.verifyTrue(body.noPhiAttestation);
            s = body.submission;
            testCase.verifyEmpty(setdiff(fieldnames(s), ndi.unittest.TermSuggestionRelayMockTest.SubmissionKeys));
            testCase.verifyEmpty(setdiff(fieldnames(s.terms(1)), ndi.unittest.TermSuggestionRelayMockTest.TermKeys));
            testCase.verifyEmpty(setdiff(fieldnames(s.bindings(1)), ndi.unittest.TermSuggestionRelayMockTest.BindingKeys));
            testCase.verifyEqual(s.terms(1).label, 'percent active');
            testCase.verifyEqual(s.terms(1).definition, 'Fraction of the recording a cell fires.');
            testCase.verifyEqual(s.bindings(1).units(1).node, 'UO:0000187');
            % one term is still a JSON array, not an object
            testCase.verifySubstring(json, '"terms":[{');
            testCase.verifySubstring(json, '"bindings":[{');
            testCase.verifySubstring(char(string(call.sentURLs{1})), ...
                char("/v1/datasets/" + ndi.unittest.TermSuggestionRelayMockTest.DatasetId + "/term-suggestions"));
        end

        function testLabelTheRelayWouldRefuseIsRefusedLocally(testCase)
            cases = {'TEST, smoke term!', 'may only use letters'; ...
                repmat('a', 1, 65), 'longer than 64 characters'; ...
                'subject 1234567', '6 or more digits'; ...
                'two  spaces', 'single spaces'};
            for k = 1:size(cases, 1)
                sub = ndi.unittest.TermSuggestionRelayMockTest.submission();
                sub.terms(1).label = cases{k, 1};
                call = ndi.unittest.TermSuggestionRelayMockTest.relay(201, struct(), ...
                    'submission', sub, 'noPhiAttestation', true);
                msg = testCase.errorMessage(@() call.execute(), 'NDI:cloud:termSuggestion:invalidField');
                testCase.verifySubstring(msg, 'terms[0].label');
                testCase.verifySubstring(msg, cases{k, 2});
                testCase.verifyEqual(call.callCount, 0);
            end
        end

        function testUnsupportedIsSentAndMustBeTrueOrFalse(testCase)
            % [an unsupported ontology files a lookup issue]: the flag is
            % sent; a flag not measured ([]) or not logical is refused
            % before anything is sent (the relay's bool(), 400)
            sub = ndi.unittest.TermSuggestionRelayMockTest.submission();
            sub.terms(1).ontology = 'FBbt';
            sub.terms(1).unsupported = true;
            call = ndi.unittest.TermSuggestionRelayMockTest.relay(201, ndi.unittest.TermSuggestionRelayMockTest.createdAnswer(), ...
                'submission', sub, 'noPhiAttestation', true);
            call.execute();
            testCase.verifyEqual(call.callCount, 1);
            testCase.verifySubstring(jsonencode(call.sentBodies{1}), '"unsupported":true');
            for v = {[], 2, 'true'}
                sub.terms(1).unsupported = v{1};
                call = ndi.unittest.TermSuggestionRelayMockTest.relay(201, struct(), ...
                    'submission', sub, 'noPhiAttestation', true);
                msg = testCase.errorMessage(@() call.execute(), 'NDI:cloud:termSuggestion:invalidField');
                testCase.verifySubstring(msg, 'terms[0].unsupported');
                testCase.verifyEqual(call.callCount, 0);
            end
        end

        function testMalformedIdsAreRefusedLocally(testCase)
            sub = ndi.unittest.TermSuggestionRelayMockTest.submission();
            sub.bindings(1).units = {struct('node', 'percent', 'name', 'percent')};
            call = ndi.unittest.TermSuggestionRelayMockTest.relay(201, struct(), 'submission', sub, 'noPhiAttestation', true);
            msg = testCase.errorMessage(@() call.execute(), 'NDI:cloud:termSuggestion:invalidField');
            testCase.verifySubstring(msg, 'bindings[0].units[0].node');
            testCase.verifyEqual(call.callCount, 0);

            call = ndi.test.helper.ScriptedTermSuggestionRelay(201, struct(), ...
                'cloudDatasetID', "My dataset", 'submission', ndi.unittest.TermSuggestionRelayMockTest.submission(), ...
                'noPhiAttestation', true);
            msg = testCase.errorMessage(@() call.execute(), 'NDI:cloud:termSuggestion:invalidField');
            testCase.verifySubstring(msg, 'datasetId');
            testCase.verifyEqual(call.callCount, 0);
        end

        function test403SurfacesFieldAndReason(testCase)
            answer = struct('error', ['noPhiAttestation must be true: confirm that the submission ', ...
                'contains no protected health information before it is posted to public GitHub issues'], ...
                'field', 'noPhiAttestation');
            call = ndi.unittest.TermSuggestionRelayMockTest.relay(403, answer, ...
                'submission', ndi.unittest.TermSuggestionRelayMockTest.submission(), 'noPhiAttestation', true);
            msg = testCase.errorMessage(@() call.execute(), 'NDI:cloud:termSuggestion:refused');
            testCase.verifySubstring(msg, 'HTTP 403');
            testCase.verifySubstring(msg, 'field:  noPhiAttestation');
            testCase.verifySubstring(msg, 'reason: must be true: confirm that the submission');
            testCase.verifyEqual(call.callCount, 1, 'a refusal is not retried');
        end

        function test422SurfacesFieldAndReason(testCase)
            answer = struct('error', 'terms[0].label looks like it holds a credential', ...
                'field', 'terms[0].label');
            call = ndi.unittest.TermSuggestionRelayMockTest.relay(422, answer, ...
                'submission', ndi.unittest.TermSuggestionRelayMockTest.submission(), 'noPhiAttestation', true);
            msg = testCase.errorMessage(@() call.execute(), 'NDI:cloud:termSuggestion:refused');
            testCase.verifySubstring(msg, 'HTTP 422');
            testCase.verifySubstring(msg, 'field:  terms[0].label');
            testCase.verifySubstring(msg, 'reason: looks like it holds a credential');
            testCase.verifyEqual(call.callCount, 1, 'a refusal is not retried');
        end

        function testSuccessReturnsIdAndLink(testCase)
            call = ndi.unittest.TermSuggestionRelayMockTest.relay(201, ndi.unittest.TermSuggestionRelayMockTest.createdAnswer(), ...
                'submission', ndi.unittest.TermSuggestionRelayMockTest.submission(), 'noPhiAttestation', true);
            [b, r] = call.execute();
            testCase.verifyTrue(b);
            testCase.verifyEqual(r.id, char(ndi.unittest.TermSuggestionRelayMockTest.SubmissionId));
            testCase.verifyEqual(r.link, 'https://github.com/Waltham-Data-Science/did-schema/issues/700');
            testCase.verifyTrue(endsWith(r.submissionUrl, ...
                "/v1/datasets/" + ndi.unittest.TermSuggestionRelayMockTest.DatasetId + "/term-suggestions/" + ...
                ndi.unittest.TermSuggestionRelayMockTest.SubmissionId), r.submissionUrl);
            testCase.verifyNumElements(r.issues, 2);
            testCase.verifyEqual({r.issues.kind}, {'registry', 'ontology-lookup'});
            testCase.verifyEqual(r.issues(2).ontology, 'TESTONT');
            testCase.verifyEqual(r.issues(1).ontology, '');
        end

        function testOtherFailureReturnsWhatWasFiledWithoutRetrying(testCase)
            answer = ndi.unittest.TermSuggestionRelayMockTest.createdAnswer();
            answer.error = 'GitHub answered 500';
            answer.issues = answer.issues(1);
            call = ndi.unittest.TermSuggestionRelayMockTest.relay(502, answer, ...
                'submission', ndi.unittest.TermSuggestionRelayMockTest.submission(), 'noPhiAttestation', true);
            [b, r] = call.execute();
            testCase.verifyFalse(b);
            testCase.verifyEqual(r.status, 502);
            testCase.verifyEqual(r.error, 'GitHub answered 500');
            testCase.verifyEqual(r.id, char(ndi.unittest.TermSuggestionRelayMockTest.SubmissionId));
            testCase.verifyNumElements(r.issues, 1);
            testCase.verifyEqual(call.callCount, 1);
        end
    end
end
