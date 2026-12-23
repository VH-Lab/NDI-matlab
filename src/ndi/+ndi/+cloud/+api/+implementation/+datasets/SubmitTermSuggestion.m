classdef SubmitTermSuggestion < ndi.cloud.api.call
    %SUBMITTERMSUGGESTION Sends a staged-term submission to NDI Cloud's term-suggestion relay.
    %
    %   POST /v1/datasets/{datasetId}/term-suggestions (ndi-cloud-node #177,
    %   built in #180; manuals/term-suggestion-relay.md) with the body
    %
    %       { "schemaVersion": 1, "submission": <SUBMISSION, checked>,
    %         "noPhiAttestation": true }
    %
    %   The relay stores the submission with the dataset and files one
    %   did-schema issue for it (plus empty-ontology and ndi-ontology-matlab
    %   issues when needed), assigned to Jess Haley. Only the term labels,
    %   ontology ids and nodes, the dataset id and a link back reach GitHub
    %   (egress policy github/term-suggestion@2).
    %
    %   EXECUTE, in order, and stopping at the first that fails:
    %     1. refuses unless noPhiAttestation is logical true
    %        (requireNoPhiConfirmation; NDI:cloud:termSuggestion:noPhiConfirmation);
    %     2. keeps only the keys the relay reads and checks the values its
    %        egress policy checks (termSuggestionBody;
    %        NDI:cloud:termSuggestion:invalidField);
    %     3. sends the request once (sendRequest; never retried);
    %     4. 201: B is true and ANSWER is struct with
    %          id            the stored submission's id
    %          link          the did-schema issue's URL ('' if none came back)
    %          submissionUrl the stored submission on NDI Cloud (sign-in needed)
    %          issues        struct array: kind, repository, number, url,
    %                        action, ontology
    %        403 or 422 (refused by the relay; nothing stored or sent):
    %          raises NDI:cloud:termSuggestion:refused naming the field and
    %          the reason the relay gave;
    %        any other status: B is false and ANSWER is struct with
    %          status, error, id, issues (id and issues are what a 502 says
    %          was stored and filed before GitHub failed; empty otherwise).
    %
    %   Tests replace sendRequest (ndi.test.helper.ScriptedTermSuggestionRelay).
    %
    %   See also: ndi.cloud.api.datasets.submitTermSuggestion,
    %             ndi.cloud.api.implementation.datasets.termSuggestionBody,
    %             ndi.v2.suggestTerms

    properties
        submission           % the struct ndi.v2.suggestTerms returns
        noPhiAttestation     % logical true only when the submitter confirmed no PHI
    end

    methods
        function this = SubmitTermSuggestion(args)
            %SUBMITTERMSUGGESTION Creates the API call object.
            %
            %   THIS = ndi.cloud.api.implementation.datasets.SubmitTermSuggestion( ...
            %       'cloudDatasetID', ID, 'submission', SUB, 'noPhiAttestation', TF)
            %
            %   noPhiAttestation defaults to false; only logical true sends.
            arguments
                args.cloudDatasetID (1,1) string
                args.submission (1,1) struct
                args.noPhiAttestation = false
            end
            this.cloudDatasetID = args.cloudDatasetID;
            this.submission = args.submission;
            this.noPhiAttestation = args.noPhiAttestation;
            this.endpointName = "submit_term_suggestion";
        end

        function [b, answer, apiResponse, apiURL] = execute(this)
            %EXECUTE Checks the submission, sends it once and reads the answer.
            arguments
                this (1,1) ndi.cloud.api.implementation.datasets.SubmitTermSuggestion
            end

            ndi.cloud.api.implementation.datasets.requireNoPhiConfirmation(this.noPhiAttestation);
            body = struct('schemaVersion', 1);
            body.submission = ndi.cloud.api.implementation.datasets.termSuggestionBody( ...
                this.cloudDatasetID, this.submission);
            body.noPhiAttestation = true;

            apiURL = ndi.cloud.api.url(this.endpointName, 'dataset_id', this.cloudDatasetID);
            [status, data, apiResponse] = this.sendRequest(body, apiURL);

            switch status
                case 201
                    b = true;
                    id = char(fieldOr(data, 'id', ''));
                    issues = issueList(fieldOr(data, 'issues', []));
                    link = '';
                    registry = issues(strcmp({issues.kind}, 'registry'));
                    if ~isempty(registry)
                        link = registry(1).url;
                    elseif ~isempty(issues)
                        link = issues(1).url;
                    end
                    answer = struct('id', id, 'link', link, ...
                        'submissionUrl', [char(string(apiURL)) '/' id], 'issues', issues);
                case {403, 422}
                    field = char(fieldOr(data, 'field', ''));
                    message = char(fieldOr(data, 'error', ''));
                    reason = message;
                    if ~isempty(field) && startsWith(message, [field ' '])
                        reason = message(numel(field)+2:end);
                    end
                    if isempty(field)
                        field = '(the relay named no field)';
                    end
                    hint = 'Correct that field and submit again.';
                    if strcmp(field, 'noPhiAttestation')
                        hint = ['Confirm that the submission contains no protected health ', ...
                            'information with ''ConfirmNoPHI'', true.'];
                    end
                    error('NDI:cloud:termSuggestion:refused', ...
                        ['NDI Cloud refused the term suggestion (HTTP %d); nothing was stored ', ...
                         'or sent to GitHub.\n  field:  %s\n  reason: %s\n%s'], ...
                        status, field, reason, hint);
                otherwise
                    b = false;
                    answer = struct('status', status, ...
                        'error', char(fieldOr(data, 'error', '')), ...
                        'id', char(fieldOr(data, 'id', '')), ...
                        'issues', issueList(fieldOr(data, 'issues', [])));
            end
        end
    end

    methods (Access = protected)
        function [status, data, apiResponse] = sendRequest(~, body, apiURL)
            %SENDREQUEST The one network call: POST BODY as JSON to APIURL.
            %
            %   STATUS is the HTTP status as a double and DATA the decoded
            %   JSON body (an empty struct when there is none).
            method = matlab.net.http.RequestMethod.POST;
            acceptField = matlab.net.http.HeaderField('accept', 'application/json');
            contentTypeField = matlab.net.http.field.ContentTypeField( ...
                matlab.net.http.MediaType('application/json'));
            token = ndi.cloud.authenticate();
            authorizationField = matlab.net.http.HeaderField('Authorization', ['Bearer ' char(token)]);
            request = matlab.net.http.RequestMessage(method, ...
                [acceptField contentTypeField authorizationField], ...
                matlab.net.http.MessageBody(body));
            apiResponse = send(request, apiURL);
            status = double(apiResponse.StatusCode);
            data = struct();
            if isprop(apiResponse.Body, 'Data') && isstruct(apiResponse.Body.Data)
                data = apiResponse.Body.Data;
            end
        end
    end
end

function v = fieldOr(s, name, default)
    v = default;
    if isstruct(s) && isscalar(s) && isfield(s, name) && ~isempty(s.(name))
        v = s.(name);
    end
end

function out = issueList(x)
    % the relay's issue links as a struct array with every field present
    % (jsondecode gives a cell array when only some carry `ontology`)
    out = struct('kind', {}, 'repository', {}, 'number', {}, 'url', {}, 'action', {}, 'ontology', {});
    if isempty(x)
        return;
    end
    if isstruct(x)
        x = num2cell(x);
    end
    for k = 1:numel(x)
        i = x{k};
        out(end+1) = struct('kind', char(fieldOr(i, 'kind', '')), ... %#ok<AGROW>
            'repository', char(fieldOr(i, 'repository', '')), ...
            'number', fieldOr(i, 'number', NaN), ...
            'url', char(fieldOr(i, 'url', '')), ...
            'action', char(fieldOr(i, 'action', '')), ...
            'ontology', char(fieldOr(i, 'ontology', '')));
    end
end
