classdef GetFileCollectionUploadURL < ndi.cloud.api.call
%GETFILECOLLECTIONUPLOADURL Implementation for getting a bulk file upload URL.

    methods
        function this = GetFileCollectionUploadURL(args)
            %GETFILECOLLECTIONUPLOADURL Creates a new GetFileCollectionUploadURL call.
            %
            %   Inputs:
            %       'cloudDatasetID' - The ID of the dataset.
            %
            arguments
                args.cloudDatasetID (1,1) string
            end
            
            this.cloudDatasetID = args.cloudDatasetID;
            this.endpointName = 'get_file_collection_upload_url';
        end

        function [b, answer, apiResponse, apiURL] = execute(this)
            %EXECUTE Performs the API call.
            
            % Initialize outputs
            b = false;
            answer = [];

            token = ndi.cloud.authenticate();
            
            % This endpoint requires organizationId, which we get from the dataset info
            [get_b, dsetinfo, ~, ~] = ndi.cloud.api.datasets.getDataset(this.cloudDatasetID);
            if ~get_b
                apiResponse = [];
                apiURL = [];
                answer = 'Failed to retrieve dataset info to determine organization ID.';
                return;
            end
            
            apiURL = ndi.cloud.api.url('get_file_collection_upload_url', ...
                'dataset_id', this.cloudDatasetID, ...
                'organization_id', dsetinfo.organizationId);

            method = matlab.net.http.RequestMethod.GET;
            
            acceptField = matlab.net.http.HeaderField('accept','application/json');
            authorizationField = matlab.net.http.HeaderField('Authorization', ['Bearer ' token]);
            headers = [acceptField authorizationField];

            request = matlab.net.http.RequestMessage(method, headers);
            
            apiResponse = send(request, apiURL);
            
            if (apiResponse.StatusCode == 200 || apiResponse.StatusCode == 201)
                [b, answer] = this.parseSuccessBody( ...
                    double(apiResponse.StatusCode), apiResponse.Body.Data);
            else
                if isprop(apiResponse.Body, 'Data')
                    answer = apiResponse.Body.Data;
                else
                    answer = apiResponse.Body;
                end
            end
        end
    end

    methods (Static)
        function [b, answer] = parseSuccessBody(statusCode, data)
            %PARSESUCCESSBODY Interpret the body of a 200/201 response.
            %
            %   [B, ANSWER] = PARSESUCCESSBODY(STATUSCODE, DATA) returns
            %   B = true and ANSWER = struct('url', ..., 'jobId', ...) when
            %   DATA carries an upload url. jobId is "" when the server sent
            %   none, with warning
            %   NDI:CloudApi:GetFileCollectionUploadURL:MissingJobId.
            %   Without a url, B = false and ANSWER.message describes DATA.
            %
            %   Static and free of HTTP objects so tests can call it with
            %   any body (see ndi.unittest.GetFileCollectionUploadURLParseTest).

            if ~isstruct(data) || ~isfield(data, 'url') || isempty(data.url)
                % A success status without an upload URL leaves the caller
                % nothing to upload to: report it as a failure, with what
                % the server sent.
                b = false;
                answer = struct('message', sprintf(['Server returned status %d ' ...
                    'but no upload ''url''. %s'], statusCode, ...
                    ndi.cloud.api.implementation.files.GetFileCollectionUploadURL.describeBody(data)));
                return;
            end
            b = true;
            jobId = "";
            if isfield(data, 'jobId') && ~isempty(data.jobId)
                jobId = string(data.jobId);
            else
                % Uploads that do not wait for the server's extraction job
                % work without a jobId, so this is a warning, not an error.
                % But putFiles with waitForCompletion=true needs one, and
                % used to fail several layers later with only
                % NDI:CloudApi:PutFiles:MissingJobId to go on. Say here
                % what the server actually returned.
                warning('NDI:CloudApi:GetFileCollectionUploadURL:MissingJobId', ...
                    ['Server returned status %d with an upload URL but no ' ...
                    'usable ''jobId''; waiting for the bulk upload job will ' ...
                    'not be possible. %s'], statusCode, ...
                    ndi.cloud.api.implementation.files.GetFileCollectionUploadURL.describeBody(data));
            end
            answer = struct('url', string(data.url), 'jobId', jobId);
        end

        function d = describeBody(data)
            %DESCRIBEBODY One line describing a response body: its class,
            %   its field names if it is a struct, and up to 500 characters
            %   of its JSON.
            fields = "<not a struct>";
            if isstruct(data)
                fields = strjoin(string(fieldnames(data)), ',');
            end
            try
                preview = string(jsonencode(data));
            catch
                preview = "<not JSON-encodable>";
            end
            if strlength(preview) > 500
                preview = extractBefore(preview, 501) + "...";
            end
            d = sprintf('Body class=%s, fields=%s, body=%s', class(data), fields, preview);
        end
    end
end
