classdef GetFile < ndi.cloud.api.call
%GETFILE A utility class for downloading a file from a pre-signed URL.
%   This class handles the low-level HTTP GET request required to download
%   a file's contents from a URL. It supports using both MATLAB's native
%   `websave` function and the system's `curl` command-line tool.
%
%   Downloads made with curl are attempted up to `maxAttempts` times when the
%   connection fails (reset, timeout, truncated transfer; see
%   isRetryableCurlStatus). HTTP errors such as 403 or 404 are not retried:
%   callers act on them, for example to discard an expired signed URL.

    properties
        downloadURL (1,1) string
        downloadedFile (1,1) string
        useCurl (1,1) logical
        maxAttempts (1,1) double {mustBeInteger, mustBePositive} = 3 % curl attempts, including the first
        retryPause (1,1) double {mustBeNonnegative} = 2 % seconds before the first retry; doubles each time
        commandRunner (1,1) function_handle = @system % runs the curl command; replaced in tests
    end

    methods
        function this = GetFile(args)
            %GETFILE Construct a new GetFile object.
            arguments
                args.downloadURL (1,1) string
                args.downloadedFile (1,1) string
                args.useCurl (1,1) logical = true
            end
            this.downloadURL = args.downloadURL;
            this.downloadedFile = args.downloadedFile;
            this.useCurl = args.useCurl;
        end

        function [b, answer, apiResponse, apiURL] = execute(this)
            %EXECUTE Performs the file download using the selected method.

            if this.useCurl
                % --- Method 1: Use curl system command ---
                [b, answer, apiResponse, apiURL] = this.executeWithCurl();
            else
                % --- Method 2: Use native MATLAB websave ---
                [b, answer, apiResponse, apiURL] = this.executeWithWebsave();
            end
        end

        function [b, answer, apiResponse, apiURL] = executeWithWebsave(this)
            % Implementation using MATLAB's native websave
            b = false;
            answer = [];
            apiResponse = [];
            apiURL = this.downloadURL;

            try
                options = weboptions('ContentType', 'binary', 'Timeout', 60);
                websave(this.downloadedFile, this.downloadURL, options);
                b = true;
                answer = ['File downloaded successfully to ' this.downloadedFile];
            catch ME
                apiResponse = ME;
                answer = ['Error downloading file: ' ME.message];
            end
        end

        function [b, answer, apiResponse, apiURL] = executeWithCurl(this)
            % Implementation using a system call to curl
            b = false;
            apiURL = this.downloadURL; % Return the URL as a string

            % Our payloads are already compressed archives (.zip, .nbf.tgz).
            % Asking the gateway to apply HTTP compression on top of that
            % buys nothing and has produced corrupt archives on both Mac
            % and Linux (stream decoders fail on already-compressed bytes).
            % Request identity encoding so the raw file is delivered as-is.
            % Use -f so HTTP errors surface as non-zero exit codes instead
            % of writing a server error body into the destination file.

            % downloadURL is server-supplied (taken verbatim from the
            % getFileDetails API response) and is interpolated inside double
            % quotes below. Validate both interpolated values before building
            % the shell command so a crafted URL/path cannot inject commands.
            ndi.cloud.api.implementation.files.assertSafeCurlArgs(...
                this.downloadURL, this.downloadedFile);

            % Reset LD_LIBRARY_PATH for the subprocess so the OS curl loads
            % the OS libraries instead of MATLAB's bundled ones (a MATLAB
            % upgrade can otherwise break this system call). See
            % ndi.common.systemCurlEnvPrefix. The prefix is prepended outside
            % sprintf so a '%' in the library path cannot corrupt the format
            % string.
            envPrefix = ndi.common.systemCurlEnvPrefix();
            % Give up on a connection that takes over 30 s to open, or a
            % transfer that stays under 1 KB/s for 120 s, rather than hang.
            % There is no limit on total time, so large files are unaffected.
            % curl's own --retry is not used because it does not retry
            % connection resets, and --retry-all-errors would retry HTTP
            % errors and needs curl 7.71 or later.
            command = [envPrefix sprintf(['curl -fsSL --connect-timeout 30 ' ...
                '--speed-limit 1024 --speed-time 120 ' ...
                '-H "Accept-Encoding: identity" -o "%s" "%s"'], ...
                this.downloadedFile, this.downloadURL)];

            fileExistedBefore = isfile(this.downloadedFile);

            for attempt = 1:this.maxAttempts
                [status, result] = this.commandRunner(command);
                if ~this.isRetryableCurlStatus(status)
                    break; % success, or an error that a retry will not fix
                end
                if attempt < this.maxAttempts
                    pause(this.retryPause * 2^(attempt-1));
                end
            end

            b = (status == 0);

            % A transfer that dies part way leaves a truncated file behind,
            % which callers that skip existing files would take for a
            % finished download. Leave a file that was there before alone:
            % curl may have failed without touching it.
            if ~b && ~fileExistedBefore && isfile(this.downloadedFile)
                delete(this.downloadedFile);
            end

            answer = result;

            % Create a simple struct for the response
            apiResponse = struct('StatusCode', 'N/A (cURL)', 'StatusLine', "Exit Status: " + status);
        end
    end

    methods (Static)
        function tf = isRetryableCurlStatus(status)
            %ISRETRYABLECURLSTATUS True if a curl exit status is a connection failure.
            %   TF = isRetryableCurlStatus(STATUS)
            %
            %   HTTP errors (22) and local errors such as a failed write (23)
            %   return false.
            retryable = [ ...
                 6, ... % could not resolve host
                 7, ... % could not connect
                16, ... % HTTP/2 framing error
                18, ... % transfer ended early
                28, ... % timed out or stalled
                35, ... % TLS handshake failed (includes connection reset)
                52, ... % server sent nothing
                55, ... % send failure
                56, ... % receive failure (includes connection reset)
                92];    % HTTP/2 stream error
            tf = ismember(status, retryable);
        end
    end
end
