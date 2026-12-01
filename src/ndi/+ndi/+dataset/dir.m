classdef dir < ndi.dataset

    properties (GetAccess=public, SetAccess=protected)
        path    % the file path of the session
    end

    methods
        function ndi_dataset_dir_obj = dir(reference, path_name, docs)
            % ndi.dataset.dir - Create a new ndi.dataset.dir object
            %
            % D = ndi.dataset.dir(REFERENCE, PATH_NAME)
            %
            % Creates an ndi.dataset.dir object, that is, an ndi.dataset object
            % with an associated directory.
            %
            % One can also create an existing ndi.dataset.dir object with
            %
            % D = ndi.dataset.dir(PATH_NAME)
            %
            % Opening a dataset that still holds v1 documents warns once
            % ('NDI:V2:v1DocumentsPresent', ndi.database.fun.warnIfV1Documents).

            % The session opens below would each warn; the dataset warns once,
            % at the end. A creation (an empty folder) has nothing to warn
            % about, so whether the folder held a database is noted first.
            v1WarnId = 'NDI:V2:v1DocumentsPresent';
            v1WarnState = warning('query', v1WarnId);
            restoreV1Warn = onCleanup(@() warning(v1WarnState.state, v1WarnId));
            warning('off', v1WarnId);
            if nargin==1
                existedBefore = ndi.dataset.dir.holdsDatabase(reference);
            elseif nargin>=2
                % documents handed in (a download) are opened, not created
                existedBefore = ndi.dataset.dir.holdsDatabase(path_name) || ...
                    (nargin==3 && ~isempty(docs));
            else
                existedBefore = false;
            end

            if nargin==1
                path_name = reference;
                ndi.dataset.dir.mustNotBeSession(path_name);
                ndi_dataset_dir_obj.session = ndi.session.dir(path_name);
            elseif nargin==2
                ndi.dataset.dir.mustNotBeSession(path_name);
                % Mark the folder a dataset BEFORE the session open below,
                % so that, when the folder's database is v2 and holds no
                % record yet, ndi.session.dir writes the dataset's own
                % record (the `dataset` entity, ndi.session.dir.markedDataset)
                % rather than a session record. The marker is the one this
                % constructor writes at its end anyway (setObjectTypeMarker);
                % a v1 database is written exactly as before. Jess Haley
                % 2026-11-03 [v2 line reads and writes both].
                if isfolder(path_name)
                    ndiPath = fullfile(char(path_name), '.ndi');
                    if ~isfolder(ndiPath)
                        mkdir(ndiPath);
                    end
                    vlt.file.str2text(fullfile(ndiPath, ...
                        ndi.session.dir.objecttypemarkerfilename()), 'dataset');
                end
                ndi_dataset_dir_obj.session = ndi.session.dir(reference, path_name);
            elseif nargin==3 % hidden third option
                if iscell(docs) && isempty(docs)
                    clear restoreV1Warn % the two-argument open warns for itself
                    ndi_dataset_dir_obj = ndi.dataset.dir(reference, path_name);
                    return;
                end
                % Todo: Switch off specific warnings using warning ids
                warningStruct = warning('off');
                resetWarningCleanupObj = onCleanup(@() warning(warningStruct));
                datasetSessionId = ndi.cloud.sync.internal.datasetSessionIdFromDocs(docs);
                ndi_dataset_dir_obj.session = ndi.session.dir(reference, path_name, datasetSessionId);
                mystruct = struct(ndi_dataset_dir_obj.session); % don't do this but we need to here
                % These documents come from an existing dataset (e.g., one
                % downloaded from NDI Cloud) and were validated when they were
                % first added, so skip the slow per-document schema validation.
                mystruct.database.add(docs, 'Validate', false);
                clear resetWarningCleanupObj
                ndi_dataset_dir_obj.session = ndi.session.dir(reference, path_name);
            end

            % Use the session.dir's path as the path for this object
            ndi_dataset_dir_obj.path = ndi_dataset_dir_obj.session.path;

            dataset_session_info_docs = ndi_dataset_dir_obj.session.database.search(ndi.query('','isa','dataset_session_info'));
            
            correctSessionId = '';
            if ~isempty(dataset_session_info_docs)
                correctSessionId = dataset_session_info_docs{1}.session_id();
            else
                q = ndi.query('','isa','session_in_a_dataset');
                session_in_a_dataset_docs = ndi_dataset_dir_obj.session.database.search(q);
                if ~isempty(session_in_a_dataset_docs)
                    correctSessionId = session_in_a_dataset_docs{1}.session_id();
                else
                    % A v2 dataset (ndi.setup.V2.createDataset) has no
                    % session_in_a_dataset documents: its sessions are ingested
                    % `session` documents, so the dataset's own session is the
                    % one that shares its session_id with the v2 `dataset`
                    % document (a class v1 never had). Read unscoped: the
                    % folder's unique_reference.txt names whichever session was
                    % opened last, not necessarily the dataset.
                    % an entity of type dataset since 2026-10-08; a reference
                    % Data Set (a gene list's annotation or assembly, Jess
                    % Haley 2026-11-07 [gene-list history entities]) is not
                    % the dataset (ndi.v2.datasetDocuments)
                    datasetDocs = ndi.v2.datasetDocuments(ndi_dataset_dir_obj.session.database);
                    if isscalar(datasetDocs)
                        correctSessionId = datasetDocs{1}.session_id();
                    else
                        q_session = ndi.v2.isaQuery('session');
                        candidate_session_doc = ndi_dataset_dir_obj.session.database.search(q_session);
                        if isscalar(candidate_session_doc)
                           correctSessionId = candidate_session_doc{1}.session_id();
                        end
                    end
                end
            end

            if ~isempty(correctSessionId)
                % the dataset's own record: where session_id is an edge, the
                % dataset (or session) entity whose base.id IS the session id
                % (did-schema V_eta_relation_inheritance_plan.md, 2026-10-20);
                % otherwise its `session` document
                candidate_session_doc = ndi.v2.sessionRecord( ...
                    ndi_dataset_dir_obj.session.database, correctSessionId);
                if isscalar(candidate_session_doc)
                    % BOTH VINTAGES. V_eta renamed session.reference ->
                    % session.local_identifier (did-schema, signed 2026-08-13).
                    % This is a DOCUMENT FIELD read by path, not an ndi.query, so
                    % a query-shaped grep does not find it -- the daqsystem
                    % lesson. A dataset can hold a session document of either
                    % vintage, so both spellings are accepted.
                    % and from 2026-10-08 the session may be an `entity` of
                    % type session (ndi.v2.blockOf reads either block)
                    p_session = candidate_session_doc{1}.document_properties;
                    if strcmp(ndi.v2.kindOf(p_session), 'dataset')
                        % a dataset entity standing as the folder's own
                        % record: the folder's reference is the one it was
                        % written with (reference.txt, ndi.setup.V2.createDataset),
                        % as ndi.session.dir read it -- never the entity's
                        % local_identifier, which is the dataset's own
                        % (Haley decision #115)
                        ref = ndi_dataset_dir_obj.session.reference;
                    else
                        ref = ndi.v2.blockOf(p_session, 'session', 'local_identifier');
                        if isempty(ref)
                            ref = ndi.v2.blockOf(p_session, 'session', 'reference');
                        end
                    end
                    session_id = candidate_session_doc{1}.session_id();
                    ndi_dataset_dir_obj.session = ndi.session.dir(ref,ndi_dataset_dir_obj.session.path,session_id);
                    % the session list may have been built while the folder was
                    % open under another session's id (a v2 dataset's
                    % unique_reference.txt names the session opened last); rebuild
                    ndi_dataset_dir_obj.session_info = [];
                    ndi_dataset_dir_obj.session_array = [];
                else
                    error('Could not find dataset session document.');
                end
            else
                error('Could not find dataset session document.');
            end

            if ~isempty(dataset_session_info_docs)
                %disp('updating dataset to new form');
                % double-check we still need to do it
                dataset_session_info_docs2 = ndi_dataset_dir_obj.session.database.search(ndi.query('','isa','dataset_session_info'));
                if ~isempty(dataset_session_info_docs2)
                    ndi_dataset_dir_obj.repairDatasetSessionInfo(ndi_dataset_dir_obj,dataset_session_info_docs2);
                end
            end

            % Record on disk that this directory holds a dataset, so it can be
            % quickly distinguished from a plain session (for example, by an open
            % dialog) without opening it. Written unconditionally so that even an
            % empty dataset -- which has no session_in_a_dataset documents yet -- is
            % correctly marked, and so that older datasets are migrated the next time
            % they are opened. See ndi.session.dir.directorytype.
            ndi_dataset_dir_obj.session.setObjectTypeMarker('dataset');

            % One warning for the whole open (Decided by Jess Haley,
            % 2026-10-23 [warn on v1 open]).
            clear restoreV1Warn
            if existedBefore
                ndi.database.fun.warnIfV1Documents(ndi_dataset_dir_obj.session.database, ...
                    'dataset', char(ndi_dataset_dir_obj.path));
            end
        end % dir(), creator
    end % methods

    methods (Static, Access = protected)
        function tf = holdsDatabase(path)
            % HOLDSDATABASE - does PATH already hold an NDI database?
            %
            % TF = ndi.dataset.dir.holdsDatabase(PATH) is true when PATH/.ndi
            % holds a .sqlite or .json file, the test ndi.dataset uses before
            % writing a session into a folder. A folder without one is being
            % created, not opened.
            ndiDir = fullfile(char(path), '.ndi');
            tf = isfolder(ndiDir) && ~isempty([dir(fullfile(ndiDir, '*.sqlite')); ...
                dir(fullfile(ndiDir, '*.json'))]);
        end % holdsDatabase()

        function mustNotBeSession(path)
            % MUSTNOTBESESSION - error if PATH holds a plain session, not a dataset
            %
            % ndi.dataset.dir.mustNotBeSession(PATH)
            %
            % Throws an error if PATH is a directory that holds a standalone
            % ndi.session rather than an ndi.dataset. This guards the
            % ndi.dataset.dir constructor against silently opening a session as a
            % dataset (which would otherwise succeed by falling back to the session's
            % own 'session' document and would then relabel the directory as a
            % dataset).
            %
            % The check uses the fast on-disk marker inspected by
            % ndi.session.dir.directorytype:
            %
            %   'dataset' - allowed (this is a dataset).
            %   'none'    - allowed (not yet an NDI directory; a new dataset can be
            %               created here).
            %   'session' - re-checked, then rejected if it still reads 'session'.
            %               A marker written before #1015 was fixed may be wrong:
            %               ndi.session.dir/updateObjectTypeMarker searched for the
            %               dataset bookkeeping documents only among the documents
            %               of whichever session the folder opened as, and so
            %               marked downloaded datasets 'session'. The directory is
            %               opened once as an ndi.session.dir, whose
            %               updateObjectTypeMarker now searches the whole database
            %               and corrects such a marker to 'dataset'.
            %   'unknown' - a legacy NDI directory whose type was never recorded.
            %               Because a marked session is caught but an *unmarked* one
            %               would slip through and be mislabeled, an 'unknown'
            %               directory is investigated before deciding: it is opened
            %               once as an ndi.session.dir, whose
            %               updateObjectTypeMarker inspects the directory's documents
            %               for dataset bookkeeping ('session_in_a_dataset' or the
            %               legacy 'dataset_session_info') and records 'dataset' when
            %               present, otherwise 'session'. The recorded type is then
            %               re-read and applied. A populated legacy dataset is thus
            %               correctly identified and allowed; an unmarked plain
            %               session is caught here rather than mislabeled.
            %
            % Fundamental limitation: an empty dataset stores no bookkeeping
            % documents and so is indistinguishable on disk from a plain session.
            % An empty *legacy* dataset (created empty before markers existed and
            % never opened since) is therefore recorded as a session and rejected;
            % open it once with ndi.session.dir, or re-create it, to record its
            % type. Empty datasets created normally are marked 'dataset' by the
            % ndi.dataset.dir constructor and are unaffected.
            %
            % See also: ndi.session.dir.directorytype,
            %   ndi.session.dir/updateObjectTypeMarker
            t = ndi.session.dir.directorytype(path);
            if strcmp(t,'unknown')
                % Migrate the marker by opening the directory once as a session,
                % then re-read the now-recorded type. If it cannot be opened to be
                % investigated, stay lenient (leave it 'unknown', i.e. allowed).
                try
                    ndi.session.dir(path);
                    t = ndi.session.dir.directorytype(path);
                catch
                    t = 'unknown';
                end
            elseif strcmp(t,'session')
                % Re-check a 'session' marker (#1015, #974): opening the
                % directory re-runs updateObjectTypeMarker, which corrects a
                % dataset wrongly marked 'session'. If it cannot be opened, the
                % recorded 'session' stands.
                try
                    ndi.session.dir(path);
                    t = ndi.session.dir.directorytype(path);
                catch
                    t = 'session';
                end
            end
            if strcmp(t,'session')
                error('NDI:dataset:dir:NotADataset', ...
                    ['The directory ''' char(path) ''' holds an ndi.session, not an ' ...
                    'ndi.dataset. Open it with ndi.session.dir instead.']);
            end
        end % mustNotBeSession()
    end % methods (Static, Access = protected)

    methods (Static)
        function b = exists(path)
            % EXISTS - does an ndi.dataset exist at a given path?
            %
            % B = ndi.dataset.dir.exists(PATH)
            %
            % Returns true if PATH holds an ndi.dataset directory, as determined by
            % ndi.session.dir.directorytype (which inspects the .ndi folder without
            % fully opening the object). Returns false for a plain session, for a
            % non-NDI directory, and for a legacy NDI directory whose type has not
            % yet been recorded (directorytype returns 'unknown'); open such a
            % directory once to record its type.
            %
            % See also: ndi.session.dir.exists, ndi.session.dir.directorytype
            arguments
                path {mustBeTextScalar}
            end
            b = strcmp(ndi.session.dir.directorytype(path),'dataset');
        end % exists()

        function dataset_erase(ndi_dataset_dir_obj, areyousure)
            % DATABASE_ERASE - deletes the entire session database folder
            %
            % DATABASE_ERASE(NDI_DATASET_DIR_OBJ, AREYOUSURE)
            %
            %   Deletes the session in the database.
            %
            % Use with care. If AREYOUSURE is 'yes' then the
            % function will proceed. Otherwise, it will not.
            arguments
                ndi_dataset_dir_obj {mustBeA(ndi_dataset_dir_obj,'ndi.dataset.dir')}
                areyousure (1,:) char = 'no';
            end

            if strcmpi(areyousure,'yes')
                % Close all open SQLite handles first so Windows will allow the
                % did-sqlite.sqlite file to be deleted. dbid 0 closes every
                % connection (mksqlite('close') closes only dbid 1); DID
                % reopens lazily on the next operation (issue #870).
                mksqlite(0, 'close');
                rmdir(fullfile(ndi_dataset_dir_obj.path,'.ndi'),'s'); % remove database folder
            else
                disp('Not erasing session directory folder because user did not indicate they sure.');
            end
            delete(ndi_dataset_dir_obj);

        end % dataset_erase()
    end % methods (Static)
end
