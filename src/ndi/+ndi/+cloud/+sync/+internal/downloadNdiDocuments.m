function downloadedNdiDocuments = downloadNdiDocuments(cloudDatasetId, cloudDocumentIds, ndiDataset, syncOptions)
% DOWNLOADNDIDOCUMENTS Downloads a collection of NDI documents and their files.
%
%   ndi.cloud.sync.internal.DOWNLOADEDNDIDOCUMENTS = ndi.cloud.sync.internal.DOWNLOADNDIDOCUMENTS(...
%       CLOUDDATASETID, CLOUDDOCUMENTIDS, NDIDATASET, SYNCOPTIONS)
%
%   This function downloads document metadata from the cloud, and if
%   syncOptions.SyncFiles is true, it also downloads the associated data files
%   to a local staging location and updates document file information.
%   Finally, it adds the documents to the local NDI dataset if provided
%
%   Inputs:
%       cloudDatasetId (1,1) string - The ID of the dataset on the cloud.
%       cloudDocumentIds (cellstr or string array) - A list of
%           cloud-specific document IDs to download.
%       ndiDataset (1,1) ndi.dataset - Optional: The local NDI dataset object.
%       syncOptions (1,1) ndi.cloud.sync.SyncOptions - Synchronization options.
%
%   Outputs:
%       downloadedNdiDocuments (cell): A cell array of the ndi.document objects
%           that were downloaded and added to the dataset.
%
%   See also: ndi.cloud.download.downloadDocumentCollection,
%             ndi.cloud.sync.internal.getFileUidsFromDocuments,
%             ndi.cloud.download.downloadDatasetFiles,
%             ndi.cloud.sync.internal.updateFileInfoForRemoteFiles,
%             ndi.cloud.sync.internal.updateFileInfoForLocalFiles

    arguments
        cloudDatasetId (1,1) string
        cloudDocumentIds (1,:) string % string array of document IDs. Cell arrays will be converted.
        ndiDataset ndi.dataset = ndi.dataset.empty
        syncOptions (1,1) ndi.cloud.sync.SyncOptions = ndi.cloud.sync.SyncOptions()
    end
    
    downloadedNdiDocuments = {}; % Initialize to empty cell

    if isempty(cloudDocumentIds)
        if syncOptions.Verbose
            fprintf('No document IDs provided to download.\n');
        end
        return;
    end

    if syncOptions.Verbose
        if cloudDocumentIds == ""
            fprintf('Attempting to download all documents...\n');
        else
            fprintf('Attempting to download %d documents...\n', numel(cloudDocumentIds));
        end
    end

    % 1. Download documents
    % This function should return a cell array of ndi.document objects
    newNdiDocuments = ndi.cloud.download.downloadDocumentCollection(cloudDatasetId, cloudDocumentIds);

    if isempty(newNdiDocuments)
        warning('No documents were retrieved from the cloud for the given IDs.\n');
        return;
    end
    if syncOptions.Verbose
        fprintf('Successfully retrieved metadata for %d documents.\n', numel(newNdiDocuments));
    end

    % Only the completely-empty case was checked above. A *partial* result --
    % ask for 50, get 47 -- passed through without a word, which is exactly
    % what the silent pagination in issue #817 produces. Say so, or the
    % caller reports a download that did not happen. An empty-string request
    % means "download everything", so there is no requested count to compare.
    isDownloadAllRequest = isscalar(cloudDocumentIds) && cloudDocumentIds == "";
    if ~isDownloadAllRequest && numel(newNdiDocuments) < numel(cloudDocumentIds)
        warning('NDI:cloud:sync:PartialDownload', ...
            ['Requested %d documents from the cloud but received %d. ' ...
             'The remaining documents were not downloaded.'], ...
            numel(cloudDocumentIds), numel(newNdiDocuments));
    end

    % 2. Handle associated data files
    if syncOptions.SyncFiles
        if syncOptions.Verbose
            fprintf('SyncFiles is true. Processing associated data files...\n');
        end
        if isempty(ndiDataset)
            rootFilesFolder = tempdir();
        else
            rootFilesFolder = ndiDataset.path;
        end

        % Todo: Ensure proper cleanup if anything goes wrong before files
        % are ingested to database.
        filesTargetFolder = fullfile(rootFilesFolder, ndi.cloud.sync.internal.Constants.FileSyncLocation);

        fileUidsToDownload = ndi.cloud.sync.internal.getFileUidsFromDocuments(newNdiDocuments);

        if ~isempty(fileUidsToDownload)
            if syncOptions.Verbose
                fprintf('Found %d unique file UIDs to download for these documents.\n', numel(fileUidsToDownload));
                fprintf('Ensuring download directory exists: %s\n', filesTargetFolder);
            end
            if ~isfolder(filesTargetFolder)
                mkdir(filesTargetFolder);
            end
            
            % This function should download files to the filesTargetFolder
            ndi.cloud.download.downloadDatasetFiles(...
                cloudDatasetId, ...
                filesTargetFolder, ...
                fileUidsToDownload, ...
                "Verbose", syncOptions.Verbose);
            if syncOptions.Verbose
                fprintf('Completed downloading data files.\n');
            end
            
            % Update document file info to point to local files
            if syncOptions.Verbose
                fprintf('Updating document file info to point to local files.\n');
            end
        else
            if syncOptions.Verbose
                fprintf('No associated files found for these documents, or files already local.\n');
                fprintf('Updating document file info (SyncMode.Local, but no new files to point to).\n');
            end
        end
        % cloudDatasetId is threaded through so
        % reconstructSeriesIngestLocations can build the 'ndic://' locations
        % of the reconstructed series ingest_locations (NDI-matlab#958).
        documentUpdateFcn = @(doc) ...
            ndi.cloud.sync.internal.updateFileInfoForLocalFiles(doc, filesTargetFolder, cloudDatasetId);
    else
        if syncOptions.Verbose
            fprintf('"SyncFiles" option is false. Updating document file info to reflect remote files.\n');
        end
        % Build the uploaded-uid map ONCE from the paginated whole-dataset
        % listing (NDI-matlab#1004's listFilesAll). Threaded into
        % updateFileInfoForRemoteFiles so per-doc rewrites can validate
        % uids and per-series manifest fetches can skip uids the server
        % does not report as uploaded. Empty map on failure preserves
        % the previous no-check behavior.
        uploadedUidMap = buildUploadedUidMap(cloudDatasetId, syncOptions.Verbose);
        documentUpdateFcn = @(doc) ...
            ndi.cloud.sync.internal.updateFileInfoForRemoteFiles(doc, cloudDatasetId, ...
                'uploadedUidMap', uploadedUidMap);
    end

    % 3. Update file info for documents based on local / remote location
    newNdiDocuments = ndi.docs.docfun(documentUpdateFcn, newNdiDocuments);

    % 4. Add documents to the local dataset
    if ~isempty(ndiDataset)
        if syncOptions.Verbose
            fprintf('Adding %d processed documents to the local dataset...\n', ...
                numel(newNdiDocuments));
        end
        % RestoreDeletedId: a document fetched from the cloud is the same
        % document the remote holds, so if it was once here and deleted
        % locally, bringing it back is a restore, not a re-use of its id.
        % Without this DID refuses it (DID:SQLITEDB:DELETED_DOC) and a
        % mirror after a local delete fails (#1238).
        ndiDataset.database_add(newNdiDocuments, 'RestoreDeletedId', true);
        if syncOptions.Verbose
            fprintf('Documents added to the dataset.\n');
        end
    end

    if nargout > 0
        downloadedNdiDocuments = newNdiDocuments;
    end
end

function m = buildUploadedUidMap(cloudDatasetId, verbose)
    % One paginated whole-dataset listing (listFilesAll from NDI-matlab#1004),
    % into a containers.Map of uid -> uploaded logical. Any failure returns
    % an empty map, which the downstream code treats as "no check" --
    % preserves the pre-#1007 behavior. Verbose mode reports the count so
    % the "Updating document file info..." step has a denominator to show.
    arguments
        cloudDatasetId {mustBeText}
        verbose (1,1) logical
    end
    m = containers.Map('KeyType','char','ValueType','logical');
    try
        if verbose
            fprintf('Fetching cloud file listing for uid validation ...\n');
        end
        [ok, listing] = ndi.cloud.api.files.listFilesAll(cloudDatasetId);
        if ~ok
            if verbose
                fprintf(['Could not fetch cloud file listing; skipping ', ...
                    'uid validation (per-doc opens will surface any misses).\n']);
            end
            return
        end
        for i = 1:numel(listing)
            uidChar = char(string(listing(i).uid));
            if isempty(uidChar), continue, end
            m(uidChar) = logical(listing(i).uploaded);
        end
        if verbose
            uploadedCount = sum(cellfun(@logical, m.values));
            fprintf('Cloud dataset lists %d file(s); %d uploaded.\n', ...
                m.Count, uploadedCount);
        end
    catch err
        if verbose
            fprintf('Uid map build failed: %s. Continuing without validation.\n', err.message);
        end
        m = containers.Map('KeyType','char','ValueType','logical');
    end
end
