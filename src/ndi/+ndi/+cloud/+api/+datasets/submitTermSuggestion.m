function [b, result, apiResponse, apiURL] = submitTermSuggestion(cloudDatasetID, submission, options)
%SUBMITTERMSUGGESTION Send staged terms and bindings to NDI Cloud's term-suggestion relay.
%
%   [B, RESULT, APIRESPONSE, APIURL] = ndi.cloud.api.datasets.submitTermSuggestion( ...
%       CLOUDDATASETID, SUBMISSION, 'ConfirmNoPHI', true)
%
%   Sends SUBMISSION (the struct ndi.v2.suggestTerms returns) to
%   POST /v1/datasets/{CLOUDDATASETID}/term-suggestions. NDI Cloud keeps the
%   whole submission with the dataset and files one issue in
%   Waltham-Data-Science/did-schema for it (and, when needed, one in
%   empty-ontology and one per unsupported ontology in ndi-ontology-matlab),
%   assigned to Jess Haley, who accepts or rejects each row. Those issues
%   are public and carry only each term's label, its ontology ids and node,
%   the dataset id and a link back to the stored submission; the
%   definitions, example documents, field paths and everything else stay
%   on NDI Cloud. The caller must be signed in and able to write to the
%   dataset; it need not be published.
%
%   Nothing is sent unless 'ConfirmNoPHI' is logical true: the submitter's
%   explicit confirmation that the submission contains no protected health
%   information. Without it this refuses locally, before any network call
%   (NDI:cloud:termSuggestion:noPhiConfirmation). A value the relay would
%   refuse (a label over 64 characters or with punctuation, a malformed
%   ontology id, ...) is also refused locally, naming the field
%   (NDI:cloud:termSuggestion:invalidField).
%
%   Inputs:
%       cloudDatasetID - The NDI Cloud id of the dataset (24 hex characters).
%       submission     - The struct ndi.v2.suggestTerms returns.
%
%   Name-Value Pairs:
%       ConfirmNoPHI   - Logical true to confirm the submission contains no
%                        protected health information. Default false
%                        (refuses). 1, 'yes' or "true" do not count.
%
%   Outputs:
%       b           - True when the relay stored and filed the submission (201).
%       result      - On success: struct with id (the stored submission),
%                     link (the did-schema issue), submissionUrl (the stored
%                     submission on NDI Cloud) and issues (every issue filed
%                     or commented on: kind, repository, number, url, action,
%                     ontology). On any other failure: struct with status,
%                     error, and id and issues (what a 502 had already
%                     stored and filed).
%       apiResponse - The full matlab.net.http.ResponseMessage object.
%       apiURL      - The URL that was called.
%
%   A 403 or 422 from the relay (refused; nothing stored or sent) raises
%   NDI:cloud:termSuggestion:refused naming the field and the relay's
%   reason. Nothing is retried.
%
%   Example:
%       sub = ndi.v2.suggestTerms(ds);
%       [b, r] = ndi.cloud.api.datasets.submitTermSuggestion(cloudId, sub, 'ConfirmNoPHI', true);
%       web(r.link)
%
%   See also: ndi.v2.suggestTerms,
%             ndi.cloud.api.implementation.datasets.SubmitTermSuggestion

    arguments
        cloudDatasetID (1,1) string
        submission (1,1) struct
        options.ConfirmNoPHI = false
    end

    % 1. Create an instance of the implementation class.
    api_call = ndi.cloud.api.implementation.datasets.SubmitTermSuggestion( ...
        'cloudDatasetID', cloudDatasetID, ...
        'submission', submission, ...
        'noPhiAttestation', options.ConfirmNoPHI);

    % 2. Call the execute method and return its outputs directly.
    [b, result, apiResponse, apiURL] = api_call.execute();

end
