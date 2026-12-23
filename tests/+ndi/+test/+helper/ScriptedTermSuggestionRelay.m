classdef ScriptedTermSuggestionRelay < ndi.cloud.api.implementation.datasets.SubmitTermSuggestion
% SCRIPTEDTERMSUGGESTIONRELAY - a SubmitTermSuggestion that answers with a canned response.
%
% Overrides the sendRequest seam, so nothing reaches the network or the
% real relay. It records every body and URL it was given (sentBodies,
% sentURLs, callCount) and answers each call with STATUS and DATA (DATA as
% the decoded JSON body the relay would send).

    properties
        status = 201
        data = struct()
        callCount = 0
        sentBodies = {}
        sentURLs = {}
    end

    methods
        function this = ScriptedTermSuggestionRelay(status, data, varargin)
            this@ndi.cloud.api.implementation.datasets.SubmitTermSuggestion(varargin{:});
            this.status = status;
            this.data = data;
        end
    end

    methods (Access = protected)
        function [status, data, apiResponse] = sendRequest(this, body, apiURL)
            this.callCount = this.callCount + 1;
            this.sentBodies{end+1} = body;
            this.sentURLs{end+1} = apiURL;
            status = this.status;
            data = this.data;
            apiResponse = [];
        end
    end
end
