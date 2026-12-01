classdef  didsqlite < ndi.database
    % didsqlite - a database based on sqlite

    properties
        db        % did.sqlitedb
    end

    properties (Constant)
        % BRANCH - the one DID branch every read and write here uses (#316).
        % It is 'a' because every existing NDI database holds its documents
        % on a branch named 'a'; changing it would leave those databases
        % unreadable (the constructor refuses a database without it), so
        % existing databases are not renamed.
        branch = 'a'
    end

    methods

        function ndi_didsqlite_obj = didsqlite(varargin)
            % ndi.database.implementations.database.didsqlite make a new ndi.database.implementations.database.didsqlite object
            %
            % NDI_DIDSQLITE_OBJ = ndi.database.implementation.database.didsqlite(...
            %     PATH, SESSION_UNIQUE_REFERENCE, COMMAND, ...)
            %
            % Creates a new ndi.database.implementations.database.didsqlite object.
            %
            % COMMAND can either be 'Load' or 'New'. The second argument
            % should be the full pathname of the location where the files
            % should be stored on disk.
            %
            % See also: did.database, did.implementations.sqlitedb
            ndi_didsqlite_obj = ndi_didsqlite_obj@ndi.database(varargin{:});
            database_filename = fullfile(ndi_didsqlite_obj.path, 'did-sqlite.sqlite');
            ndi_didsqlite_obj.db = did.implementations.sqlitedb(database_filename);
            if ~isfolder(ndi_didsqlite_obj.file_directory)
                mkdir(ndi_didsqlite_obj.file_directory);
            end
            bid = ndi_didsqlite_obj.db.all_branch_ids();
            if isempty(bid)
                % No branches at all, so there is no current branch either,
                % and the branch is necessarily a root. The parent argument
                % is omitted deliberately: since DID-matlab #164 an omitted
                % or empty parent means "the current branch", not "no
                % parent", so this guard is what makes the branch a root
                % rather than some other branch's child. Do not widen it to
                % a plain ~ismember check.
                ndi_didsqlite_obj.db.add_branch(ndi_didsqlite_obj.branch);
            elseif ~ismember(ndi_didsqlite_obj.branch, bid)
                % The database exists and has branches, but not the one every
                % other method here uses (BRANCH). Creating it now would attach it
                % to whatever the current branch happens to be, so say what is
                % wrong instead of leaving DID to raise
                % DID:Database:InvalidBranch on the next read.
                error('NDI:Database:MissingBranch', ...
                    ['The DID database at %s has branches %s but not ''%s'', ' ...
                     'which ndi.database.implementations.database.didsqlite requires.'], ...
                    database_filename, strjoin(bid, ', '), ndi_didsqlite_obj.branch);
            end
        end % ndi.database.implementations.database.didsqlite()
    end

    methods % public
        function docids = alldocids(ndi_didsqlite_obj)
            % ALLDOCIDS - return all document unique reference numbers for the database
            %
            % DOCIDS = ALLDOCIDS(NDI_DIDSQLITE_OBJ)
            %
            % Return all document unique reference strings as a cell array of strings. If there
            % are no documents, empty is returned.
            %
            docids = ndi_didsqlite_obj.db.get_doc_ids(ndi_didsqlite_obj.branch);
        end % alldocids()
    end

    methods (Access=protected)

        function [hCleanup, filename] = do_open_database(ndi_didsqlite_obj)
            [hCleanup, filename] = ndi_didsqlite_obj.db.open();
        end

        function ndi_didsqlite_obj = do_add(ndi_didsqlite_obj, ndi_document_obj, add_parameters)
            % A file location marked for ingestion that is not a local path is
            % retrieved through the same handler do_openbinarydoc uses. DID
            % downloads nothing itself, so without this an ndic:// location
            % marked ingest cannot be fetched at add time. Remote ingestion is
            % rare -- ingest defaults to 0 for 'url' and 'ndicloud' locations.
            %
            % add_parameters.Validate (default true) controls DID's schema
            % validation, which can be skipped for documents already known to
            % be valid (e.g., downloaded from NDI Cloud).
            doValidate = true;
            if isstruct(add_parameters) && isfield(add_parameters,'Validate')
                doValidate = logical(add_parameters.Validate);
            end
            %
            % DID retires the id of a document removed from every branch and
            % refuses it ever after. A caller restoring that same document --
            % the cloud sync re-downloading one deleted locally (#1238) --
            % sets RestoreDeletedId, which DID honours with OnDeletedId.
            % Passed only when set, so the default call is unchanged.
            extraArgs = {};
            if isstruct(add_parameters) && isfield(add_parameters,'RestoreDeletedId') ...
                    && add_parameters.RestoreDeletedId
                extraArgs = {'OnDeletedId','restore'};
            end
            ndi_didsqlite_obj.db.add_docs(ndi_document_obj,ndi_didsqlite_obj.branch, ...
                'customFileHandler', @download_file_from_cloud, ...
                'Validate', doValidate, extraArgs{:});
        end % do_add

        function [ndi_document_obj] = do_read(ndi_didsqlite_obj, ndi_document_id)
            [ndi_document_obj] = ndi_didsqlite_obj.db.get_docs(ndi_document_id);
            % Wrap each stored body in an ndi.document. Nothing is converted:
            % a v1 body is read as stored (see
            % ndi.database.internal.applyReadNormalization).
            if iscell(ndi_document_obj)
                for i=1:numel(ndi_document_obj)
                    ndi_document_obj{i} = ndi.database.internal.applyReadNormalization(ndi_document_obj{i});
                end
            else
                ndi_document_obj = ndi.database.internal.applyReadNormalization(ndi_document_obj);
            end
        end % do_read

        function ndi_didsqlite_obj = do_remove(ndi_didsqlite_obj, ndi_document_id, options)
            % did.database/remove_docs defaults to OnMissing='error'. NDI's
            % removals default to 'ignore' instead: a document someone else
            % already deleted still satisfies the request that it be gone.
            % Callers that need to hear about it pass ErrIfNotFound=1 to
            % ndi.session/database_rm, which maps to 'error' here.
            arguments
                ndi_didsqlite_obj
                ndi_document_id
                options.OnMissing {mustBeMember(options.OnMissing,{'ignore','warn','error'})} = 'ignore'
            end
            ndi_didsqlite_obj.db.remove_docs(ndi_document_id,ndi_didsqlite_obj.branch, ...
                'OnMissing',options.OnMissing);
        end % do_remove

        function [ndi_document_objs] = do_search(ndi_didsqlite_obj, searchoptions, searchparams)
            if ~isa(searchparams,'ndi.query') & ~isa(searchparams,'did.query')
                error(['We need an ndi.query or did.query']);
            end

            ndi_document_objs = {};
            searchparams = v1SubjectSearch(searchparams);
            [doc_ids] = ndi_didsqlite_obj.db.search(searchparams,ndi_didsqlite_obj.branch);
            ndi_document_objs = {};
            for i=1:numel(doc_ids)
                ndi_document_objs{i} = ndi_didsqlite_obj.do_read(doc_ids{i});
            end
        end % do_search()

        function [ndi_binarydoc_obj] = do_openbinarydoc(ndi_didsqlite_obj, ndi_document_id, filename)
            ndi_binarydoc_obj = ndi_didsqlite_obj.db.open_doc(ndi_document_id, filename, ...
                'customFileHandler', @download_file_from_cloud);
            ndi_binarydoc_obj.fopen(); % should be open but didsqlite does not open it
        end % do_openbinarydoc()

        function [tf, file_path] = check_exist_binarydoc(ndi_didsqlite_obj, ndi_document_id, filename)
            [tf, file_path] = ndi_didsqlite_obj.db.exist_doc(ndi_document_id, filename);
        end % check_exist_binarydoc()

        function [ndi_binarydoc_matfid_obj] = do_closebinarydoc(ndi_didsqlite_obj, ndi_binarydoc_matfid_obj)
            % DO_CLOSEBINARYDOC - close and unlock an NDI_BINARYDOC_MATFID_OBJ
            %
            % NDI_BINARYDOC_OBJ = DO_CLOSEBINARYDOC(NDI_DIDSQLITE_OBJ, NDI_BINARYDOC_MATFID_OBJ, KEY, NDI_DOCUMENT_ID)
            %
            % Close and unlock the binary file associated with NDI_BINARYDOC_OBJ.
            %
            ndi_didsqlite_obj.db.close_doc(ndi_binarydoc_matfid_obj);
        end % do_closebinarydoc()

        function [file_dir] = file_directory(ndi_didsqlite_obj)
            % FILE_DIRECTORY - return the file directory where ingested files are stored
            %
            % FILE_DIR = FILE_DIRECTORY(NDI_DIDSQLITE_OBJ)
            %
            % Return the full path of the directory where binary files for the database documents
            % are stored.
            %
            file_dir = [ndi_didsqlite_obj.path filesep 'files'];
        end % file_directory
    end
end

function download_file_from_cloud(destPath, sourcePath, context)
    % DOWNLOAD_FILE_FROM_CLOUD - retrieve an ndic:// file for DID
    %
    % DOWNLOAD_FILE_FROM_CLOUD(DESTPATH, SOURCEPATH, [CONTEXT])
    %
    % Satisfies did.database's customFileHandler contract: retrieve the file
    % identified by SOURCEPATH and leave it at DESTPATH. SOURCEPATH must be an
    % 'ndic://<datasetId>/<fileUid>' reference; the download URL is minted
    % fresh here because pre-signed URLs expire, which is why documents store
    % the durable identifier rather than a URL.
    %
    % CONTEXT is the per-call struct DID's dispatchCustomFileHandler passes
    % when a handler declares three or more inputs (DID-matlab#186): it
    % carries the caller's documentId and, for a series member, the
    % series name and the MEMBER'S OWN UID. When present those are used to
    % look the uid up in a per-document signed-URL cache -- one API round
    % trip per DOCUMENT (or per fileSeries scope) instead of one per uid,
    % closing DID #173's step 3 for the read path. Falls back to per-uid
    % getFileDetails when no context is given or the batch call cannot
    % answer -- so a 2-arg handler-shaped caller, and any uid missing
    % from the batch response, still work.
    %
    % WHICH UID IS BEING ASKED FOR. On an ordinary file, SOURCEPATH names
    % it and its uid is the one in the ndic:// reference. On a SERIES
    % MEMBER it is not: a member has no location of its own, so DID passes
    % the SERIES MANIFEST's location as SOURCEPATH and names the member in
    % context.uid (DID-matlab#188), with context.seriesName marking that it
    % is a member at all. Parsing the uid out of SOURCEPATH there
    % fetches the manifest a second time and stores it under the member's
    % uid, so every later read of that member returns the manifest --
    % quietly, and forever. DID guards against exactly this, comparing what
    % a handler returns against the manifest it already holds and refusing
    % a match with DID:SQLITEDB:FileSeries:HandlerReturnedManifest, which is
    % what this handler tripped on every member fetch before the context
    % was read. So the member's uid comes from the context; every other
    % call still takes it from sourcePath.
    %
    % Previously a nested function inside do_openbinarydoc. It is file-local so
    % that do_add can pass the same handler.

    if nargin < 3
        context = struct();
    end

    if startsWith(sourcePath, 'ndic://')
        cloudPath = split( extractAfter(sourcePath, 'ndic://'), "/" );
        cloudDatasetId = cloudPath{1};
        ndiFileUid = cloudPath{2};

        % Try the per-document batch cache first. Empty documentId
        % (2-arg dispatch, or an older DID) makes this a no-op that
        % returns "".
        [docId, seriesName, contextUid] = readContext(context);

        % Take the uid from the context only for a SERIES MEMBER, which is
        % what a non-empty seriesName marks. There sourcePath's uid is
        % definitively the wrong one -- it names the manifest -- so there is
        % nothing to weigh.
        %
        % Deliberately not "prefer context.uid whenever it is present". On an
        % ordinary file DID also passes a uid (its files-table row), and it
        % should equal the one in the ndic:// location, since
        % updateFileInfoForRemoteFiles builds that location out of
        % locations(1).uid. Should. If the two ever disagreed, the ndic://
        % one is the identifier the CLOUD was told about and the one a URL
        % can be minted for, so the context's would be the wrong uid to ask
        % with -- and this is the live download path for every file NDI
        % fetches, not just series members. Confining the change to the case
        % that is broken leaves the case that works alone.
        if strlength(seriesName) > 0 && strlength(contextUid) > 0
            ndiFileUid = char(contextUid);
        end
        % A single-file fetch (a series manifest, or any doc-level
        % attachment) arrives here with seriesName="" -- there is no
        % member being asked for. Going through the per-document batch
        % scope to answer one uid is pure loss: for a lightsheet-scale
        % pyramid document that scope names 15k+ files, so the batch
        % endpoint spends 60-90 s signing a set the caller has no use
        % for, delaying the ONE URL the download actually needs by more
        % than a minute. Same reasoning ndi.cloud.sync.internal
        % .fetchManifest uses for the internal manifest fetch; the DID
        % handler path has to make the same choice or the pyramid
        % pathology reappears whenever DID reads a series member (DID
        % fetches the manifest via the handler with seriesName="" before
        % it fetches any members). See Waltham-Data-Science/
        % NDI-python#320 and NDI-matlab#1010.
        if strlength(seriesName) == 0
            batchDocId = "";
        else
            batchDocId = docId;
        end
        % diskCache=true because DID is the production reopen-a-dataset
        % path: a scientist who reopens the same lightsheet the next
        % morning must not pay the ~85 min signed-URL-set job again.
        % Signals lookup only for a scoped call (empty documentId
        % dispatches to the batch's early return and no disk read
        % happens). See ndi.cloud.download.internal.signedUrlDiskCache.
        fromDiskCache = strlength(batchDocId) > 0;
        fileUrl = ndi.cloud.download.internal.batchSignedUrlLookup( ...
            string(cloudDatasetId), batchDocId, seriesName, string(ndiFileUid), ...
            'diskCache', fromDiskCache);

        if strlength(fileUrl) == 0
            % No batch URL for this uid -- either no document context,
            % or the batch call failed, or the returned map did not name
            % this uid. Fall back to the per-uid mint, which is exactly
            % what this handler did before #952.
            [success, answer, ~] = ndi.cloud.api.files.getFileDetails(cloudDatasetId, ndiFileUid);
            if ~success
                error(['Failed to get file details: ' answer.message]);
            end
            fileUrl = answer.downloadUrl;
            fromDiskCache = false; % per-uid mint; nothing to invalidate.
        end
        [success2, answer2] = ndi.cloud.api.files.getFile(char(fileUrl), destPath, 'useCurl', true);
        if ~success2
            % An S3 403 on a URL that WAS served from the disk cache
            % says the cached scope has gone stale (token revoked, or
            % the object rotated). Drop the scope so the next read
            % refetches -- otherwise we'd 403 our way through every
            % subsequent uid in the same scope. Mirrors the in-memory
            % scope-forget the batch would do on refresh. Best-effort;
            % a failed forget is not fatal to the error we're raising.
            if fromDiskCache && localIsS3Forbidden(answer2)
                try %#ok<TRYNC>
                    ndi.cloud.download.internal.signedUrlDiskCache.forget( ...
                        string(cloudDatasetId), docId, seriesName);
                end
            end
            error(['Failed to download file from cloud: ' answer2]);
        end
    else
        error('NDI:Didsqlite:UnsupportedFileLocationType', ...
            ['The source path "%s" uses an unsupported file location type. ' ...
            'Expected a path starting with "ndic://".'], ...
            sourcePath);
    end
end

function [docId, seriesName, uid] = readContext(context)
    % Pull documentId, seriesName and uid from the DID handler context, if
    % the fields are present. Missing values become "" so the batch
    % lookup can treat them uniformly, and so the caller can test uid
    % with strlength rather than a field check of its own.
    docId = "";
    seriesName = "";
    uid = "";
    if isstruct(context)
        if isfield(context,'documentId') && ~isempty(context.documentId)
            docId = string(context.documentId);
        end
        if isfield(context,'seriesName') && ~isempty(context.seriesName)
            seriesName = string(context.seriesName);
        end
        if isfield(context,'uid') && ~isempty(context.uid)
            uid = string(context.uid);
        end
    end
end

function tf = localIsS3Forbidden(answer)
    % S3 returns 403 on a rotated/revoked signed URL. curl -f surfaces
    % that as an exit-22 message like
    %   curl: (22) The requested URL returned error: 403
    % (Or "403 Forbidden" on some curl builds.) websave's message
    % contains "403" too when it makes it that far. Match \b403\b.
    arguments
        answer % char, string, an error-like struct, or anything else (gives false)
    end
    tf = false;
    if isempty(answer)
        return
    end
    txt = '';
    if ischar(answer)
        txt = answer;
    elseif isstring(answer) && isscalar(answer)
        txt = char(answer);
    elseif isstruct(answer) && isfield(answer, 'message') && ~isempty(answer.message)
        txt = char(string(answer.message));
    end
    if isempty(txt)
        return
    end
    tf = ~isempty(regexp(txt, '\<403\>', 'once'));
end

function q = v1SubjectSearch(q)
    % V1SUBJECTSEARCH - put back plain `isa subject` on a v1 database
    %
    % ndi.query('', 'isa', 'subject') leaves out subjects whose subject.type
    % is not biological (ndi.query.subjectSearch). This database searches in
    % SQL, where '~exact_string' needs the field to exist, so it would also
    % leave out every v1 subject, none of which has a subject.type. A v1
    % subject always was a biological subject, so here the plain search is
    % the right one. v2 sessions are did2sqlite and keep the rewrite.
    arguments
        q {mustBeA(q, "did.query")}
    end
    ss = q.searchstructure;
    [ss, changed] = swapSubjectSearch(ss, ndi.query.subjectSearch(), ...
        did.query('', 'isa', 'subject').searchstructure);
    if changed
        q = did.query(ss);
    end
end

function [ss, changed] = swapSubjectSearch(ss, rewritten, plain)
    arguments
        ss % a search structure; anything that is not a struct is left alone
        rewritten struct
        plain struct
    end
    changed = false;
    if ~isstruct(ss)
        return
    end
    if isequal(ss, rewritten)
        ss = plain;
        changed = true;
        return
    end
    for k = 1:numel(ss)
        if isequal(ss(k), rewritten)
            ss(k) = plain;
            changed = true;
        elseif strcmpi(strrep(ss(k).operation, '~', ''), 'or')
            [p1, c1] = swapSubjectSearch(ss(k).param1, rewritten, plain);
            [p2, c2] = swapSubjectSearch(ss(k).param2, rewritten, plain);
            if c1 || c2
                ss(k).param1 = p1;
                ss(k).param2 = p2;
                changed = true;
            end
        end
    end
end
