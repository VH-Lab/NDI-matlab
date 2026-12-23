function url = url(endpointName, options)
    %URL - a function that returns the URL for a named api endpoint
    %
    % URL = ndi.cloud.api.URL(TYPE) returns the URL for the api
    
    arguments
        endpointName (1,1) string
        options.dataset_id (1,1) string = ""
        options.user_id (1,1) string = ""
        options.document_id (1,1) string = ""
        options.ndi_document_id (1,1) string = ""
        options.file_uid (1,1) string = ""
        options.organization_id (1,1) string = ""
        options.session_id (1,1) string = ""
        options.stage_id (1,1) string = ""
        options.job_id (1,1) string = ""
        options.feedback_id (1,1) string = ""
        options.state (1,1) string = ""
        options.page (1,1) double = 1
        options.page_size (1,1) double = 20
    end
    options = processOptions(options);

    apiEnvironment = getenv('CLOUD_API_ENVIRONMENT');
    if isempty(apiEnvironment)
        apiEnvironment = 'prod';
    end

    switch apiEnvironment
        case 'prod'
            apiBaseUrl = "https://api.ndi-cloud.com/v1";
        case 'dev'
            apiBaseUrl = "https://dev-api.ndi-cloud.com/v1";
        otherwise
            error('NDICloud:GetURL:UnknownApiEnvironment', ...
                ['Expected value for cloud api environment to be `prod` ', ...
                'or `dev`, but got %s instead.'], apiEnvironment)
    end
    persistent endpointMap
    if isempty(endpointMap)
        try
            endpointMap = dictionary();
        catch
            endpointMap = containers.Map("KeyType", "char", "ValueType", "char");
        end
        endpointMap("login")                          = "/auth/login";
        endpointMap("logout")                         = "/auth/logout";
        endpointMap("resend_confirmation")            = "/auth/confirmation/resend";
        endpointMap("verify_user")                    = "/auth/verify";
        endpointMap("change_password")                = "/auth/password";
        endpointMap("reset_password")                 = "/auth/password/forgot";
        endpointMap("set_new_password")               = "/auth/password/confirm";
        endpointMap("create_user")                    = "/users";
        endpointMap("get_current_user")               = "/users/me";
        endpointMap("get_user")                       = "/users/{userId}";
        endpointMap("get_dataset")                    = "/datasets/{datasetId}";
        % Keyset-paginated. The limit and opaque `after` cursor are appended as
        % query parameters by the implementation class (ListFiles), not
        % templated here, because replacePathParameter asserts every templated
        % parameter is non-empty and the cursor is empty on the first page.
        endpointMap("list_dataset_files")             = "/datasets/{datasetId}/files";
        endpointMap("update_dataset")                 = "/datasets/{datasetId}";
        endpointMap("delete_dataset")                 = "/datasets/{datasetId}";
        endpointMap("undelete_dataset")               = "/datasets/{datasetId}/undelete";
        endpointMap("list_datasets")                  = "/organizations/{organizationId}/datasets?page={page}&pageSize={pageSize}";
        endpointMap("list_deleted_datasets")          = "/datasets/deleted?page={page}&pageSize={pageSize}";
        endpointMap("create_dataset")                 = "/organizations/{organizationId}/datasets";
        endpointMap("get_published")                  = "/datasets/published?page={page}&pageSize={pageSize}";
        endpointMap("get_unpublished")                = "/datasets/unpublished?page={page}&pageSize={pageSize}";
        endpointMap("get_file_upload_url")            = "/datasets/{organizationId}/{datasetId}/files/{file_uid}";
        endpointMap("get_file_collection_upload_url") = "/datasets/{organizationId}/{datasetId}/files/bulk";
        endpointMap("get_file_details")               = "/datasets/{datasetId}/files/{file_uid}/detail";
        endpointMap("lookup_dataset_files")           = "/datasets/{datasetId}/files/lookup";
        endpointMap("get_bulk_upload_status")         = "/bulk-uploads/{jobId}";
        endpointMap("list_dataset_bulk_uploads")      = "/datasets/{datasetId}/bulk-uploads?state={state}";
        % Signed download URLs for the files a document references. The
        % optional query parameters (limit, cursor, fileSeries) are appended by
        % the implementation classes rather than templated here, because
        % replacePathParameter below asserts every templated parameter is
        % non-empty.
        endpointMap("get_signed_url_set")             = "/datasets/{datasetId}/documents/{documentId}/signed-url-set";
        % The same set, addressed by NDI document id instead of the cloud
        % _id. Separate ROUTES rather than one route that accepts either:
        % the namespace is stated by the path and never inferred from the
        % value's shape, so a change to did.ido's format cannot quietly
        % turn into a 404. See ndi-cloud-node#136, NDI-matlab#968.
        endpointMap("get_ndi_signed_url_set")         = "/datasets/{datasetId}/ndi-documents/{ndiDocumentId}/signed-url-set";
        endpointMap("create_ndi_signed_url_set_job")  = "/datasets/{datasetId}/ndi-documents/{ndiDocumentId}/signed-url-set-jobs";
        endpointMap("create_signed_url_set_job")      = "/datasets/{datasetId}/documents/{documentId}/signed-url-set-jobs";
        endpointMap("get_signed_url_set_job")         = "/signed-url-set-jobs/{jobId}";
        % File-tier control. See ndi-cloud-node manuals/file-tier-design.md.
        endpointMap("create_file_tier_job")           = "/datasets/{datasetId}/file-tier-jobs";
        endpointMap("get_file_tier_job")              = "/file-tier-jobs/{jobId}";
        endpointMap("create_dataset_branch")          = "/datasets/{datasetId}/branch";
        endpointMap("get_branches")                   = "/datasets/{datasetId}/branches";
        endpointMap("submit_dataset")                 = "/datasets/{datasetId}/submit";
        endpointMap("publish_dataset")                = "/datasets/{datasetId}/publish";
        endpointMap("unpublish_dataset")              = "/datasets/{datasetId}/unpublish";
        endpointMap("acquire_write_lock")             = "/datasets/{datasetId}/write-lock";
        endpointMap("release_write_lock")             = "/datasets/{datasetId}/write-lock";
        endpointMap("refresh_write_lock")             = "/datasets/{datasetId}/write-lock";
        endpointMap("get_write_lock")                 = "/datasets/{datasetId}/write-lock";
        endpointMap("document_count")                 = "/datasets/{datasetId}/document-count";
        endpointMap("document_class_counts")          = "/datasets/{datasetId}/document-class-counts";
        endpointMap("get_document")                   = "/datasets/{datasetId}/documents/{documentId}";
        endpointMap("update_document")                = "/datasets/{datasetId}/documents/{documentId}";
        endpointMap("delete_document")                = "/datasets/{datasetId}/documents/{documentId}";
        endpointMap("list_deleted_documents")         = "/datasets/{datasetId}/documents/deleted?page={page}&pageSize={pageSize}";
        endpointMap("bulk_delete_documents")          = "/datasets/{datasetId}/documents/bulk-delete";
        endpointMap("bulk_upload_documents")          = "/datasets/{datasetId}/documents/bulk-upload";
        endpointMap("bulk_download_documents")        = "/datasets/{datasetId}/documents/bulk-download";
        endpointMap("bulk_fetch_documents")           = "/datasets/{datasetId}/documents/bulk-fetch";
        endpointMap("list_dataset_documents")         = "/datasets/{datasetId}/documents?page={page}&pageSize={pageSize}";
        endpointMap("add_document")                   = "/datasets/{datasetId}/documents";
        endpointMap("search_datasets")                = "/datasets/search";
        endpointMap("ndiquery")                       = "/ndiquery?page={page}&pageSize={pageSize}";

        % MATLAB BYOL license endpoints (all share the /users/me/matlab-license path).
        % The implementation classes append a ?release=... query when needed.
        endpointMap("get_matlab_license")             = "/users/me/matlab-license";
        endpointMap("set_matlab_license")             = "/users/me/matlab-license";
        endpointMap("allocate_matlab_license_mac")    = "/users/me/matlab-license";
        endpointMap("clear_matlab_license")           = "/users/me/matlab-license";

        % Compute endpoints
        endpointMap("start_compute_session")          = "/compute/start";
        endpointMap("get_compute_session")            = "/compute/{sessionId}";
        endpointMap("abort_compute_session")          = "/compute/{sessionId}";
        endpointMap("trigger_compute_stage")          = "/compute/{sessionId}/stage/{stageId}";
        % Advance a compute session to the next stage; advancing past the
        % last stage finalizes the session. There is no /finalize route.
        endpointMap("advance_compute_session")        = "/compute/{sessionId}/advance";
        endpointMap("list_compute_sessions")          = "/compute";

        % In-app problem reports (ndi-cloud-node#158). Reporters can withdraw
        % their own reports; triage happens in the admin site.
        endpointMap("submit_feedback")                = "/feedback";
        endpointMap("delete_feedback")                = "/feedback/{feedbackId}";

        % Term-suggestion relay (ndi-cloud-node#177, manuals/term-suggestion-relay.md):
        % staged terms and bindings, filed as did-schema issues by NDI Cloud.
        endpointMap("submit_term_suggestion")         = "/datasets/{datasetId}/term-suggestions";

        % Admin endpoints (ndi-cloud-node admin.router.ts). The server answers
        % 403 unless the caller's account has isAdmin set. The optional search
        % and paging query parameters (q, page, limit) of the list endpoints
        % are appended by the implementation classes, because
        % replacePathParameter asserts every templated parameter is non-empty.
        endpointMap("admin_list_organizations")       = "/admin/organizations";
        endpointMap("admin_create_organization")      = "/admin/organizations";
        endpointMap("admin_get_organization")         = "/admin/organizations/{organizationId}";
        endpointMap("admin_update_organization")      = "/admin/organizations/{organizationId}";
        endpointMap("admin_add_organization_member")  = "/admin/organizations/{organizationId}/members";
        endpointMap("admin_remove_organization_member") = "/admin/organizations/{organizationId}/members/{userId}";
        endpointMap("admin_list_users")               = "/admin/users";
        endpointMap("admin_get_user")                 = "/admin/users/{userId}";
        endpointMap("admin_reassign_dataset_organization") = "/admin/datasets/{datasetId}/organization";
    end

    endpointPath = endpointMap(endpointName);

    tokens = regexp(endpointPath, '\{([^}]+)\}', 'tokens'); % Capture path names
    tokens = [tokens{:}];

    for i = 1:numel(tokens)
        try
            endpointPath = replacePathParameter(endpointPath, tokens{i}, options);
        catch
            throwAsCaller( getMissingParameterException(tokens{i}, endpointName) )
        end
    end

    url = matlab.net.URI( apiBaseUrl + endpointPath );
end

function endpointPath = replacePathParameter(endpointPath, parameterName, params)
    parameterValue = params.(parameterName);
    if isstring(parameterValue)
        assert(~isempty( char(parameterValue) ))
    elseif isnumeric(parameterValue)
        parameterValue = sprintf('%d', parameterValue);
    end
    endpointPath = strrep(endpointPath, sprintf('{%s}', parameterName), parameterValue);
end

function options = processOptions(options)
    % Todo: Should not be necessary
    options = renameStructField(options, 'file_uid', 'uid');
    options = renameStructField(options, 'dataset_id', 'datasetId');
    options = renameStructField(options, 'document_id', 'documentId');
    options = renameStructField(options, 'ndi_document_id', 'ndiDocumentId');
    options = renameStructField(options, 'organization_id', 'organizationId');
    options = renameStructField(options, 'user_id', 'userId');
    options = renameStructField(options, 'page_size', 'pageSize');
    options = renameStructField(options, 'session_id', 'sessionId');
    options = renameStructField(options, 'stage_id', 'stageId');
    options = renameStructField(options, 'job_id', 'jobId');
    options = renameStructField(options, 'feedback_id', 'feedbackId');

    function s = renameStructField(s, oldname, newname)
        s.(newname) = s.(oldname);
    end
end

function ME = getMissingParameterException(parameterName, endpointName)
    ME = MException(...
        'NDI:CloudApiUrl:MissingPathParameter', ...
        '"%s" is a required parameter for the "%s" endpoint', parameterName, endpointName);
end
