classdef session < handle % & ndi.documentservice & % ndi.ido Matlab does not allow these subclasses because they are not handle
    % NDI.SESSION - NDI.SESSION object class

    properties (GetAccess=public, SetAccess = protected)
        reference         % A string reference for the session
        identifier        % A unique identifier
    end
    properties (GetAccess=public, SetAccess = protected, Transient)
        syncgraph         % An ndi.time.syncgraph object related to this session
        cache             % An ndi.cache object for the session's use
    end
    properties (GetAccess={?session, ?ndi.dataset}, SetAccess = protected, Transient)
        database          % An ndi.database associated with this session
        autoclose_listeners % A map of listeners for auto-closing binary documents
    end
    properties (GetAccess={?session, ?ndi.dataset}, SetAccess={?session, ?ndi.dataset}, Transient)
        % datasetDatabase - for a LINKED session opened through an ndi.dataset,
        % the dataset's own database ([] otherwise), so that
        % database_search_with_dataset reaches the dataset-level documents
        % (a strain, a study, a person) a session in its own folder does not hold
        datasetDatabase = []
    end
    properties (Hidden, Transient)
        % vintageReadCache - the in-memory cache of the v1-style reads
        % (ndi.vintage.readCache: part_of parents, group members), rebuilt
        % after any document is added or removed (Jess Haley,
        % 2026-12-10 [v1 reads cache part_of parents and group members],
        % did-schema docs/plans/did_v2_go_forward_class_audit.md)
        vintageReadCache = []
    end
    methods

        function ndi_session_obj = session(reference)
            % ndi.session - Create a new ndi.session object
            %
            %   NDI_SESSION_OBJ=ndi.session(REFERENCE)
            %
            % Creates a new ndi.session object. The session has a unique
            % reference REFERENCE. This class is an abstract class and typically
            % an end user will open a specific subclass such as ndi.session.dir.
            %
            % ndi.session objects can access 0 or more ndi.daq.system objects.
            %
            % See also: ndi.session/DAQSYSTEM_ADD, ndi.session/DAQSYSTEM_RM,
            %   ndi.session/GETPATH, ndi.session/GETREFERENCE

            ndi_session_obj.reference = reference;
            ndi_session_obj.database = [];
            ndiido = ndi.ido();
            ndi_session_obj.identifier = ndiido.id();
            ndi_session_obj.syncgraph = ndi.time.syncgraph(ndi_session_obj);
            ndi_session_obj.cache = ndi.cache();
            ndi_session_obj.autoclose_listeners = containers.Map('KeyType','char','ValueType','any');
        end

        function identifier = id(ndi_session_obj)
            % ID - return the identifier of an ndi.session object
            %
            % IDENTIFIER = ID(NDI_SESSION_OBJ)
            %
            % Returns the unique identifier of an ndi.session object.
            %
            identifier = ndi_session_obj.identifier;
        end % id()

        %%%%%% REFERENCE METHODS

        function refstr = unique_reference_string(ndi_session_obj)
            % UNIQUE_REFERENCE_STRING - return the unique reference string for this session
            %
            % REFSTR = UNIQUE_REFERENCE_STRING(NDI_SESSION_OBJ)
            %
            % Returns the unique reference string for the ndi.session.
            % REFSTR is a combination of the REFERENCE property of NDI_SESSION_OBJ
            % and the UNIQUE_REFERENCE property of NDI_SESSION_OBJ, joined with a '_'.
            %
            % If you just want the reference (not unique) just access the reference
            % property (NDI_SESSION_OBJ.reference).
            %
            warning('unique_reference_string deprecated, use id() instead.');
            dbstack
            refstr = [ndi_session_obj.reference '_' ndi_session_obj.identifier];
        end % unique_reference_string()

        %%%%%% DEVICE METHODS

        function ndi_session_obj = daqsystem_add(ndi_session_obj, dev)
            %DAQSYSTEM_ADD - Add a sampling device to a ndi.session object
            %
            %   NDI_SESSION_OBJ = DAQSYSTEM_ADD(NDI_SESSION_OBJ, DEV)
            %
            % Adds the device DEV to the ndi.session NDI_SESSION_OBJ
            %
            % The devices can be accessed by referencing NDI_SESSION_OBJ.device
            %
            % See also: DAQSYSTEM_RM, ndi.session

            if ~isa(dev,'ndi.daq.system')
                error(['dev is not a ndi.daq.system']);
            end
            % search if the daqsystem_obj already exists in the database(based on daqsystem name and session_id)
            % if so, pass; otherwise, create a new document from this daqsystem_obj and add it to the database

            % make sure this daqsystem matches our session
            dev = dev.setsession(ndi_session_obj);

            sq = dev.searchquery();
            search_result = ndi_session_obj.database_search(sq);
            % The DUPLICATE check on add: a v1 daqsystem of the same name
            % (base.name). The configuration documents a migrated session
            % once held by name are gone (did-schema
            % did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15
            % [configuration shape removed]).
            sq1 = ndi.vintage.isaQuery('daqsystem') & ...
                ndi.query('base.name','exact_string',dev.name,'');
            search_result1 = ndi_session_obj.database_search(sq1);
            if (numel(search_result) == 0) & (numel(search_result1) == 0)
                % no match was found, can add to the database
                doc_set = dev.newdocument();
                ndi_session_obj.database_add(doc_set);
            else
                error(['dev or dev with same name already exists in the database.']);
            end
        end

        function ndi_session_obj = daqsystem_rm(ndi_session_obj, dev)
            % DAQSYSTEM_RM - Remove a sampling device from an ndi.session object
            %
            % NDI_SESSION_OBJ = DAQSYSTEM_RM(NDI_SESSION_OBJ, DEV)
            %
            % Removes the device DEV from the device list.
            %
            % See also: DAQSYSTEM_ADD, ndi.session

            if ~isa(dev,'ndi.daq.system')
                error(['dev is not a ndi.daq.system']);
            end
            % anchor the name: 'name' is a regular expression, and an unanchored
            % one would also match other daqsystems whose names contain dev.name
            daqsys = ndi_session_obj.daqsystem_load('name',['^' regexptranslate('escape',dev.name) '$']);
            if ~isempty(daqsys)
                if ~iscell(daqsys)
                    daqsys = {daqsys};
                end
                docs = ndi_session_obj.database_search(daqsys{1}.searchquery());
                % Collect the daqsystem documents together with the documents
                % they depend on, then remove them in a SINGLE database_rm
                % call. Removing a dependency on its own first cascades through
                % database_rm's dependent-document search and takes the
                % daqsystem document with it, so the follow-up removal of that
                % same document was a second delete of an id that was already
                % gone. That used to be swallowed inside did.database; it now
                % raises DID:SQLITEDB:NO_SUCH_DOC. One call also lets
                % database_rm de-duplicate the whole set.
                docs_to_remove = docs(:)';
                for k=1:numel(docs) % should be 1 only, but keep deleting even if not
                    for i=1:numel(docs{k}.document_properties.depends_on)
                        dochere = ndi_session_obj.database_search(...
                            ndi.v2.idQuery('exact_string', ndi.document.i_readDependencyTarget(docs{k}.document_properties.depends_on(i)), ''));
                        docs_to_remove = cat(2, docs_to_remove, dochere(:)');
                    end
                end
                % database_rm can process single or a cell list of ndi_document_obj(s)
                ndi_session_obj.database_rm(docs_to_remove);
            else
                error(['No daqsystem named ' dev.name ' found.']);
            end
        end % daqsystem_rm()

        function dev = daqsystem_load(ndi_session_obj, varargin)
            % DAQSYSTEM_LOAD - Load daqsystem objects from an ndi.session
            %
            % DEV = DAQSYSTEM_LOAD(NDI_SESSION_OBJ, PARAM1, VALUE1, PARAM2, VALUE2, ...)
            %         or
            % DEV = DAQSYSTEM_LOAD(NDI_SESSION_OBJ)
            %
            % Returns the ndi.daq.system objects in the ndi.session with metadata parameters PARAMS1 that matches
            % VALUE1, PARAMS2 that matches VALUE2, etc.
            %
            % One can also search for 'name' as a parameter; this will be automatically changed to search
            % for database documents with fields 'base.name' equal to the corresponding value.
            %
            % A 'name' that matches every name, such as '(.*)' or '.*', is dropped from the
            % search rather than sent to the database as a regular expression: every
            % daqsystem has a name, so the result is the same, and a regular expression
            % search is slow on large databases. DAQSYSTEM_LOAD(NDI_SESSION_OBJ,'name','(.*)')
            % is therefore the same search as DAQSYSTEM_LOAD(NDI_SESSION_OBJ).
            %
            % If more than one object is requested, then DEV will be a cell list of matching objects.
            % Otherwise, the object will be a single element. If there are no matches, empty ([]) is returned.
            %
            dev = {};
            % The v1 daqsystem documents here; a v2 session's rigs are its
            % stated rigs (ndi.daq.statedRigs, below). The configuration
            % documents V_eta once wrote for a rig are gone (did-schema
            % did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15
            % [configuration shape removed]).
            % No session term here: database_search scopes the search to this
            % session (inSessionQuery: stated membership on a v2 database, a
            % flat v2 document having no base.session_id; base.session_id
            % on a v1 one).
            q = ndi.vintage.isaQuery('daqsystem');
            if numel(varargin)>0
                rest = {};
                for i=1:2:numel(varargin)
                    isName = strcmpi(varargin{i},'name');
                    if (isName || strcmp(varargin{i},'base.name')) && i<numel(varargin) && ...
                            ndi.session.isMatchAllRegexp(varargin{i+1})
                        % Matches every name, so skip the slow regexp: every
                        % daqsystem has a base.name.
                        continue
                    end
                    if isName
                        % A v1 daqsystem's name is its base.name. The value
                        % is a regular expression, as ndi.query's name/value
                        % form made it: getprobes asks for '(.*)'. (A stated
                        % rig's name is its device's, matched in
                        % ndi.daq.statedRigs below.)
                        q = q & ndi.query('base.name','regexp',varargin{i+1},'');
                    else
                        rest(end+1:end+2) = varargin(i:i+1);
                    end
                end
                if ~isempty(rest)
                    q = q & ndi.query(rest);
                end
            end
            dev_doc = ndi_session_obj.database_search(q);
            % dev is cell list of ndi.document objects
            for i=1:numel(dev_doc)
                dev{i} = ndi.database.fun.ndi_document2ndi_object(dev_doc{i},ndi_session_obj);
            end
            % rigs stated only by their epoch file formats, built in code
            % (ndi.daq.statedRigs; [DAQ setup is statements about the rig],
            % [reader lookup in NDI code], Jess Haley, 2026-12-10/11). Asked
            % only with no search parameter but 'name'.
            onlyName = all(cellfun(@(k) any(strcmpi(k, {'name', 'base.name'})), varargin(1:2:end)));
            if onlyName && ndi.daq.reader.isv2database(ndi_session_obj)
                rx = '';
                for i = 1:2:numel(varargin)
                    if ~ndi.session.isMatchAllRegexp(varargin{i+1})
                        rx = varargin{i+1};
                    end
                end
                stated = ndi.daq.statedRigs(ndi_session_obj, 'NameRegexp', rx);
                dev = [dev, reshape(stated, 1, [])];
            end

            if numel(dev)==1
                dev = dev{1};
            end
        end % daqsystem_load()

        function ndi_session_obj = daqsystem_clear(ndi_session_obj)
            % DAQSYSTEM_CLEAR - remove all DAQSYSTEM objects from an ndi.session
            %
            % NDI_SESSION_OBJ = DAQSYSTEM_CLEAR(NDI_SESSION_OBJ)
            %
            % Permanently removes all ndi.daq.system objects from an ndi.session.
            %
            % Be sure you mean it!
            %
            dev = ndi_session_obj.daqsystem_load('name','(.*)');
            if ~isempty(dev) & ~iscell(dev)
                dev = {dev};
            end
            for i=1:numel(dev)
                ndi_session_obj = ndi_session_obj.daqsystem_rm(dev{i});
            end

        end % daqsystem_clear();

        % ndi.documentservice methods

        function ndi_document_obj = newdocument(ndi_session_obj, document_type, varargin)
            % NEWDOCUMENT - create a new ndi.database document of type ndi.document
            %
            % NDI_DOCUMENT_OBJ = NEWDOCUMENT(NDI_SESSION_OBJ, [DOCUMENT_TYPE], 'PROPERTY1', VALUE1, ...)
            %
            % Creates an empty database document NDI_DOCUMENT_OBJ. DOCUMENT_TYPE is
            % an optional argument and can be any type that confirms to the .json
            % files in $NDI_COMMON/database_documents/*, a URL to such a file, or
            % a full path filename. If DOCUMENT_TYPE is not specified, it is taken
            % to be 'base'.
            %
            % If additional PROPERTY values are specified, they are set to the VALUES indicated.
            %
            % Example: mydoc = ndi_session_obj.newdocument('base','base.name','myname');
            %
            if nargin<2
                document_type = 'base';
            end
            inputs = cat(2,varargin,{'base.session_id', ndi_session_obj.id()});
            ndi_document_obj = ndi.document(document_type, inputs);
        end %newdocument()

        function sq = searchquery(ndi_session_obj)
            % SEARCHQUERY - return a search query for database objects in this session
            %
            % SQ = SEARCHQUERY(NDI_SESSION_OBJ)
            %
            % Returns a search query that will match all ndi.document objects that were generated
            % by this session.
            %
            % SQ = {'base.session_id', ndi_session_obj.id()};
            %
            % Example: mydoc = ndi_session_obj.newdocument('base','base.name','myname');
            %
            sq = {'base.session_id', ndi_session_obj.id()};
        end %searchquery()

        % ndi.database / ndi.document methods

        function tf = writesV2(ndi_session_obj)
            % WRITESV2 - does this session's database take v2 documents?
            %
            % TF = WRITESV2(NDI_SESSION_OBJ)
            %
            % True when the session's database is a v2 (did2sqlite) database.
            % A writer that knows its session uses this to write v2 documents
            % into a V2 database and v1 documents into a v1 one. Decided by
            % Jess Haley, 2026-10-29 [v1 writes into a V2 session] (did-schema
            % did_v2_go_forward_class_audit.md): "the end state is that every
            % NDI writer writes V2 documents".
            %
            tf = isa(ndi_session_obj.database, ...
                'ndi.database.implementations.database.did2sqlite');
        end % writesV2()

        function ndi_session_obj = database_add(ndi_session_obj, document, options)
            %DATABASE_ADD - Add an ndi.document to an ndi.session object
            %
            % NDI_SESSION_OBJ = DATABASE_ADD(NDI_SESSION_OBJ, NDI_DOCUMENT_OBJ, ...)
            %
            % Adds the ndi.document NDI_DOCUMENT_OBJ to the ndi.session NDI_SESSION_OBJ.
            % NDI_DOCUMENT_OBJ can also be a cell array of ndi.document objects, which will all be added
            % in turn.
            %
            % This function also takes parameters as name/value pairs that modify its behavior:
            % Parameter (default)        | Description
            % --------------------------------------------------------------------------------
            % RestoreDeletedId (false)   | Allow a document whose ID was previously deleted
            %                            |   from this session to be added again. Use only
            %                            |   when restoring that same document, e.g. from the
            %                            |   cloud (issue #1238).
            %
            % The database can be queried by calling NDI_SESSION_OBJ/SEARCH
            %
            % See also: DATABASE_RM, ndi.session, ndi.database, ndi.session/SEARCH

            arguments
                ndi_session_obj (1,1) ndi.session
                document
                options.RestoreDeletedId (1,1) logical = false
            end

            if ~iscell(document)
                document = {document};
            end

            current_session_id = ndi_session_obj.id();
            session_id_list = cellfun(@(x) session_id(x),document,'UniformOutput',false);
            I = ~strcmp(session_id_list,current_session_id);
            J = strcmp(session_id_list,ndi.session.empty_id);
            % Where membership is stated (ndi.v2.sessionIsStated), a v2
            % document carries no session id: it belongs to this session by
            % what it states, and the database's session index records that
            % on add (did-schema [session membership is stated, not stored],
            % Jess Haley, 2026-11-30). It is neither refused nor given one.
            S = ndi.session.statedDocuments(document, session_id_list);
            I = I & ~S;
            J = J & ~S;
            E = find(I&~J); % these are non-empty, non-matching documents
            if ~isempty(E)
                error([int2str(numel(E)) ' ndi.document objects, including that with id==' ...
                    document{E(1)}.id() ', does not match session''s id ' current_session_id]);
            end
            Ji = find(J);
            for j=1:numel(Ji)
                document{Ji(j)}=document{Ji(j)}.set_session_id(current_session_id);
            end
            % One home per document (did-schema
            % did_v2_go_forward_class_audit.md, Decided by Jess Haley,
            % 2026-12-26 [linked-session search follows home-database
            % writes]; VH-Lab/NDI-matlab#1477): a LINKED session opened
            % through its dataset does not add a second copy of a document
            % the dataset's database already holds. Refused before anything
            % is written, as one database refuses an id it already stores.
            atHome = ndi_session_obj.inDatasetDatabase(document);
            if any(atHome)
                k = find(atHome, 1);
                error('NDI:session:storedInDatasetDatabase', ...
                    ['%d of the documents to add, including id %s, are already stored in the ' ...
                     'database of this session''s dataset: a document has one home. Write a ' ...
                     'new version there (database_update) instead of adding it again here.'], ...
                    sum(atHome), char(document{k}.id()));
            end
            % A subject (organism or culture) or a rig (the device an
            % acquisition configuration names) added where membership is
            % stated gets its "participates in" (RO:0000056) relation to
            % this session, unless it is among DOCUMENT or in the database
            % already (did-schema did_v2_go_forward_class_audit.md, Decided
            % by Jess Haley, 2026-12-11 [every subject states its session],
            % [every rig states its session]: "NDI writes it whenever a
            % subject is added to a session"; ndi.setup.V2.sessionParticipation).
            % A dataset's own session (its id is the Data Set entity's) is
            % not a Session, and gets none.
            % The check for an existing one reads both databases a LINKED
            % session opened through its dataset reaches, its folder's and
            % the dataset's (did-schema did_v2_go_forward_class_audit.md,
            % Decided by Jess Haley, 2026-12-27 [the participation check
            % reads both databases]: "so the linked view never shows one
            % subject twice"; VH-Lab/NDI-matlab#1477): by the relation's
            % derived id, and by any stored `participates in` from the
            % entity to this session, whatever its id.
            if any(S) && ~ndi_session_obj.isDatasetSession()
                rels = ndi.setup.V2.sessionParticipation(document(S), current_session_id, ...
                    'Exists', @(id) ndi_session_obj.participationIdStored(id), ...
                    'Stored', @(entityId) ndi_session_obj.storedRelationsOf(entityId));
                for k = 1:numel(rels)
                    document{end+1} = ndi.document(rels{k}); %#ok<AGROW>
                end
            end
            ndi_session_obj.database.add(document, ...
                'RestoreDeletedId', options.RestoreDeletedId);
        end % database_add()

        function [ndi_session_obj, report] = database_rm(ndi_session_obj, doc_unique_id, options)
            % DATABASE_RM - Remove an ndi.document with a given document ID from an ndi.session object
            %
            % NDI_SESSION_OBJ = DATABASE_RM(NDI_SESSION_OBJ, DOC_UNIQUE_ID)
            %   or
            % NDI_SESSION_OBJ = DATABASE_RM(NDI_SESSION_OBJ, DOC)
            %
            % Removes an ndi.document with document id DOC_UNIQUE_ID from the
            % NDI_SESSION_OBJ.database. In the second form, if an ndi.document or cell array of
            % NDI_DOCUMENTS is passed for DOC, then the document unique ids are retrieved and they
            % are removed in turn.  If DOC/DOC_UNIQUE_ID is empty, no action is taken.
            %
            % This function also takes parameters as name/value pairs that modify its behavior:
            % Parameter (default)        | Description
            % --------------------------------------------------------------------------------
            % ErrIfNotFound (false)      | Produce an error if an ID to be deleted is not found.
            %
            % The default is deliberately forgiving: the point of a removal is
            % that the document ends up gone, so an id someone else already
            % deleted is treated as success. Pass ErrIfNotFound=true when the
            % caller needs to know it asked for something that was not there.
            %
            % EACH DOCUMENT IS REMOVED FROM ITS HOME DATABASE, the one that
            % holds it (HOMEDATABASE; did-schema
            % did_v2_go_forward_class_audit.md, Decided by Jess Haley,
            % 2026-12-26 [linked-session search follows home-database
            % writes]: "Writes route by home database first";
            % VH-Lab/NDI-matlab#1477). For a LINKED session opened through its
            % dataset, a document of this session that only the dataset's
            % database holds is removed there, not looked for in the
            % session's folder (where it would be reported missing, or with
            % the default ErrIfNotFound=false, silently left). Given by id,
            % such a document is found when the dataset's session index lists
            % it as a member of this session. Its membership is read from its
            % home database's index (STATEDMEMBER, OWNEDDEPENDENTS). Any other
            % session has one database and nothing changes.
            %
            % [NDI_SESSION_OBJ, REPORT] = DATABASE_RM(...) also returns what
            % was done with the dependents, denominator first:
            %   dependents_found     dependents found (findalldependencies)
            %   dependents_removed   removed with the documents
            %   dependents_kept      kept because they are also a stated
            %                        member of another session, or depend
            %                        only on such a kept one (only where
            %                        membership is stated; ownedDependents)
            %   dangling_edges       depends_on edges of the kept dependents
            %                        that name a removed document
            %   kept_ids             the ids of the kept dependents
            % A kept dependent's edge to a removed document is left dangling;
            % DATABASE_RM warns (NDISESSION:danglingDependents) when there is
            % any.
            %
            % See also: DATABASE_ADD, ndi.session

            % Declared rather than read out of varargin with vlt.data.assign:
            % that assigns dynamically, so static analysis saw ErrIfNotFound as
            % the constant it was initialised to and called the 'error' branch
            % below unreachable. This also matches ndi.dataset/database_rm,
            % which already declares the same option and forwards it here.
            arguments
                ndi_session_obj (1,1) ndi.session
                doc_unique_id
                options.ErrIfNotFound (1,1) logical = false
            end

            if options.ErrIfNotFound
                onMissing = 'error';
            else
                onMissing = 'ignore';
            end

            report = struct('dependents_found', 0, 'dependents_removed', 0, ...
                'dependents_kept', 0, 'dangling_edges', 0, 'kept_ids', {{}});
            if isempty(doc_unique_id)
                return;
            end % nothing to do

            doc_list = ndi.session.docinput2docs(ndi_session_obj, doc_unique_id);
            % an id this session's search does not find may name a member of
            % this session that the dataset's database holds (HOMEDATABASE)
            doc_list = [reshape(doc_list, 1, []), ...
                ndi_session_obj.datasetMembersById(doc_unique_id, doc_list)];
            [b,errmsg] = ndi_session_obj.validate_documents(doc_list);
            if ~b
                error(errmsg);
            end

            if iscell(doc_list)
                dependent_docs = ndi.database.fun.findalldependencies(ndi_session_obj,[],doc_list{:});
                % Where membership is stated, a dependent found through this
                % session's search may also belong to another session (a
                % subject seen in two sessions, a method both use, a relation
                % that falls back to every session of its ends). Only the
                % dependents whose stated memberships are ALL in this session
                % are removed with it (did-schema
                % did_v2_go_forward_class_audit.md, Decided by Jess Haley,
                % 2026-11-30 [session membership is stated, not stored]: "a
                % session's delete or export acts only on documents whose
                % stated memberships are all in it"; 2026-12-02 [a timed
                % relation falls back to all its ends' sessions]: "deletion
                % still needs all memberships in the session"). A document
                % named in DOC_UNIQUE_ID itself is still removed. Elsewhere
                % each document has one session and nothing changes.
                found_docs = dependent_docs;
                root_ids = cellfun(@(d) d.id(), doc_list, 'UniformOutput', false);
                dependent_docs = ndi_session_obj.ownedDependents(dependent_docs, root_ids);
                if numel(dependent_docs)>1
                    warning('NDISESSION:deletingDependents',['Also deleting ' int2str(numel(dependent_docs)) ' dependent docs.']);
                end
                % Remove each document id exactly once, dependents first. A
                % document can appear both in doc_list and among the dependents
                % found for another doc in doc_list -- removing a daqsystem's
                % daqreader also finds the daqsystem -- and doc_list itself can
                % repeat an id. did.database/remove_docs used to swallow every
                % failure from its removal loop; it now honours OnMissing
                % (default 'error'), so deleting an id that is already gone
                % raises DID:SQLITEDB:NO_SUCH_DOC instead of passing silently.
                remove_list = cat(2, dependent_docs(:)', doc_list(:)');
                removed_ids = {};
                for i=1:numel(remove_list)
                    id_here = remove_list{i}.id();
                    if any(strcmp(id_here, removed_ids))
                        continue;
                    end
                    removed_ids{end+1} = id_here; %#ok<AGROW>
                end
                % One batch, dependents first: a backend that removes a
                % batch at once does so (ndi.database/remove; did-schema
                % #414, Decided by Jess Haley, 2026-12-03 [the session index
                % has a batch remove]).
                % the dependents kept (members of another session too): an
                % edge of one to a removed document is left dangling; count
                % and warn, never silently
                report.dependents_found = numel(found_docs);
                report.dependents_removed = numel(dependent_docs);
                found_ids = cellfun(@(d) d.id(), found_docs, 'UniformOutput', false);
                kept_ids = setdiff(found_ids, removed_ids, 'stable');
                report.dependents_kept = numel(kept_ids);
                report.kept_ids = reshape(kept_ids, 1, []);
                for i = 1:numel(found_docs)
                    if ~any(strcmp(found_ids{i}, kept_ids))
                        continue;
                    end
                    report.dangling_edges = report.dangling_edges + ...
                        sum(ismember(ndi.session.edgeTargets(found_docs{i}), removed_ids));
                end
                if report.dangling_edges > 0
                    warning('NDISESSION:danglingDependents', ['Kept %d dependent doc(s) ' ...
                        'that also belong to another session; %d of their depends_on ' ...
                        'edge(s) now name a removed document.'], ...
                        report.dependents_kept, report.dangling_edges);
                end
                % each id from its home database (HOMEDATABASE): this
                % session's own first, so an id neither holds is reported
                % (ErrIfNotFound) before anything is removed from the
                % dataset's
                atHome = ndi_session_obj.inDatasetDatabase(removed_ids);
                ndi_session_obj.database.remove(removed_ids(~atHome), 'OnMissing', onMissing);
                if any(atHome)
                    ndi_session_obj.datasetDatabase.remove(removed_ids(atHome), 'OnMissing', onMissing);
                end
            else
                error(['Did not think we could get here..notify steve.']);
            end
        end % database_rm

        function [ndi_document_obj, counts] = database_search(ndi_session_obj, searchparameters)
            % DATABASE_SEARCH - Search for an ndi.document in a database of an ndi.session object
            %
            % NDI_DOCUMENT_OBJ = DATABASE_SEARCH(NDI_SESSION_OBJ, SEARCHPARAMETERS)
            %
            % Given search parameters, which are a cell list {'PARAM1', VALUE1, 'PARAM2, VALUE2, ...},
            % the database associated with the ndi.session object is searched.
            %
            % Matches are returned in a cell list NDI_DOCUMENT_OBJ.
            %
            % [NDI_DOCUMENT_OBJ, COUNTS] = DATABASE_SEARCH(...) also returns
            % the matches counted by the layout each is stored in
            % (ndi.v2.layoutCounts: total first, then did_v2 flat, did_v2
            % nested, did_v1 nested, other, and a one-line report). A query
            % may match v1 and v2 documents together (did-schema #414,
            % Decided by Jess Haley, 2026-12-02 [a query may join v1 and v2
            % documents]); the counts say how many of each it returned
            % (2026-11-30 [flat document layout is the target]: "one
            % translation layer for both layouts with counts by layout").
            % Nothing is counted unless COUNTS is asked for.
            %
            % THE SESSION VIEW OF ITS DATASET. NDI reads by dataset, and a
            % session is a filter over it (did-schema
            % did_v2_go_forward_class_audit.md, Decided by Jess Haley,
            % 2026-12-22 [NDI reads by dataset, with units as filters]:
            % "`ndi.session.database_search` keeps its signature as the
            % session-filtered view"). On a v2 database this search IS the
            % dataset's search filtered to this session:
            % ndi.dataset/database_search(Q, 'Session', <this id>) applies
            % the same restriction (the session index, did2
            % `member_of_session`, which holds what is placed in the
            % session's epochs too: membership passes upward). A session
            % opened from its dataset searches the dataset's database; a
            % session opened from its own folder (local work) searches the
            % database in its folder; a LINKED session opened through its
            % dataset searches its folder's database AND the dataset's, each
            % restricted to this session, each document once (option (b) of
            % did-schema [linked-session search follows home-database
            % writes], Jess Haley, 2026-12-26: a linked session's
            % `database_search` "includes the dataset database's members of
            % that session"; VH-Lab/NDI-matlab#1477), so it equals
            % ndi.dataset/database_search(Q, 'Session', <this id>). The
            % documents of
            % the dataset that are in no session of it (a person, a study,
            % a strain nothing in the session uses) are reached through the
            % dataset: DATABASE_SEARCH_WITH_DATASET, or
            % ndi.dataset/database_search with no filter.
            %
            arguments
                ndi_session_obj (1,1) ndi.session
                searchparameters {mustBeA(searchparameters,{'ndi.query','did.query'})}
            end
            % A v2 database finds the session's documents by STATED
            % membership, the did2 `member_of_session` operator answered from
            % its session_membership index (Decided by Jess Haley,
            % 2026-12-09 [session query is member_of_session], did-schema
            % did_v2_go_forward_class_audit.md, #414; built in DID-matlab
            % #618): a flat v2 document has no base.session_id, and a
            % supporting document belongs to every session that uses it. A
            % carried v1 document still matches through its own
            % base.session_id. A v1 database keeps the base.session_id query.
            q = ndi_session_obj.inSessionQuery(searchparameters);
            ndi_document_obj = ndi_session_obj.database.search(q);
            if ndi_session_obj.linkedView()
                ndi_document_obj = ndi.session.withOnce(ndi_document_obj, ...
                    ndi_session_obj.datasetDatabase.search(q));
            end
            if nargout > 1
                counts = ndi.v2.layoutCounts(ndi_document_obj);
            end
        end % database_search();

        function tf = isDatasetSession(ndi_session_obj)
            % ISDATASETSESSION - is this the session a dataset keeps its own documents in?
            %
            % TF = ISDATASETSESSION(NDI_SESSION_OBJ) is true when the document
            % whose id is this session's id is a Data Set entity (a dataset's
            % own session takes the dataset's id), false otherwise, also when
            % there is no such document yet.
            tf = false;
            d = ndi_session_obj.database_read_id(ndi_session_obj.id(), 'AnySession', true);
            if isempty(d)
                return;
            end
            t = did2.document.entityTypeOf(ndi.v2.props(d));
            tf = ~isempty(t) && strcmp(ndi.v2.vocabHandle('entity_type', t), 'dataset');
        end % isDatasetSession()

        function doc = database_read_id(ndi_session_obj, id, options)
            % DATABASE_READ_ID - the session's document with an id, read by its key
            %
            % DOC = DATABASE_READ_ID(NDI_SESSION_OBJ, ID)
            %
            % The ndi.document with base.id ID in this session, or [] when
            % there is none: the answer DATABASE_SEARCH(ndi.v2.idQuery(
            % 'exact_string', ID, '')) gives, read on a v2 database by the
            % documents table's key (did2.database.sqlitedb/get) with no query
            % to compile, translate or recheck; elsewhere by that search. A
            % document of another session is []. For element lookups by id
            % (ndi.vintage.elementDoc; Jess Haley, 2026-11-06: "Speed can't
            % be slower than v1").
            %
            % A LINKED session opened through its dataset also reads, when
            % its folder has no such document of this session, the dataset's
            % database by key, keeping a document that database's session
            % index lists in this session (option (b) of [linked-session
            % search follows home-database writes], as DATABASE_SEARCH).
            %
            % DOC = DATABASE_READ_ID(..., 'AnySession', true) is the document
            % with that id in this session's database whatever its session:
            % the answer the session database's own search
            % (ndi_session_obj.database.search, no session restriction) gives,
            % as DATABASE_SEARCH_WITH_DATASET reads it first. On another
            % database it is [] (the caller then searches).
            arguments
                ndi_session_obj (1,1) ndi.session
                id
                options.AnySession (1,1) logical = false
            end
            doc = [];
            id = char(id);
            db = ndi_session_obj.database;
            if options.AnySession && ~isa(db, 'ndi.database.implementations.database.did2sqlite')
                return;
            end
            if isa(db, 'ndi.database.implementations.database.did2sqlite')
                sid = char(ndi_session_obj.id());
                doc = ndi.session.readIdIn(db, id, sid, options.AnySession);
                if isempty(doc) && ~options.AnySession && ndi_session_obj.linkedView()
                    doc = ndi.session.readIdIn(ndi_session_obj.datasetDatabase, id, sid, false);
                end
                return;
            end
            hits = ndi_session_obj.database_search(ndi.v2.idQuery('exact_string', id, ''));
            if isscalar(hits)
                doc = hits{1};
            end
        end % database_read_id()

        function tf = database_has_id(ndi_session_obj, id)
            % DATABASE_HAS_ID - is there a document of this session with an id?
            %
            % TF = DATABASE_HAS_ID(NDI_SESSION_OBJ, ID)
            %
            % True when DATABASE_READ_ID(NDI_SESSION_OBJ, ID) would return a
            % document. On a v2 database it is answered from the documents
            % table and its indexes without decoding the document
            % (database_search_values with no paths); elsewhere by
            % DATABASE_READ_ID. For ndi.element/id (Jess Haley, 2026-11-06:
            % "Speed can't be slower than v1").
            arguments
                ndi_session_obj (1,1) ndi.session
                id
            end
            db = ndi_session_obj.database;
            if isa(db, 'ndi.database.implementations.database.did2sqlite') ...
                    && ismethod(db.db, 'sessionOfId')
                % by key: the document's existence and the session
                % database_read_id would check (did2.schema.cache.sessionIdOf)
                tf = ndi.session.hasIdIn(db, char(id), char(ndi_session_obj.id()));
                if ~tf && ndi_session_obj.linkedView() && ismethod(ndi_session_obj.datasetDatabase.db, 'sessionOfId')
                    % option (b): the dataset database's members of this session
                    tf = ndi.session.hasIdIn(ndi_session_obj.datasetDatabase, ...
                        char(id), char(ndi_session_obj.id()));
                end
                return;
            end
            rows = ndi_session_obj.database_search_values( ...
                ndi.v2.idQuery('exact_string', char(id), ''), {});
            if isstruct(rows)
                tf = ~isempty(rows);
                return;
            end
            tf = ~isempty(ndi_session_obj.database_read_id(id));
        end % database_has_id()

        function edges = database_search_edges(ndi_session_obj, searchparameters, names)
            % DATABASE_SEARCH_EDGES - the named edges of the documents a search matches
            %
            % EDGES = DATABASE_SEARCH_EDGES(NDI_SESSION_OBJ, SEARCHPARAMETERS, NAMES)
            %
            % For the documents DATABASE_SEARCH(SEARCHPARAMETERS) would return,
            % in its order, their depends_on entries whose name is in NAMES
            % (a cellstr), as a struct array with fields doc_id, name and
            % document_id, read without decoding the documents
            % (did2.database.sqlitedb/searchEdges). EDGES is [] (not an empty
            % struct) when the session's database cannot answer this way (a
            % v1 database, or a DID-matlab without searchEdges); the caller
            % then searches the documents as before.
            %
            % For readers that need only ids (ndi.vintage.prefetchElementFields;
            % Jess Haley, 2026-11-06: "Speed can't be slower than v1").
            arguments
                ndi_session_obj (1,1) ndi.session
                searchparameters {mustBeA(searchparameters,{'ndi.query','did.query'})}
                names
            end
            edges = [];
            db = ndi_session_obj.database;
            if ~isa(db, 'ndi.database.implementations.database.did2sqlite') ...
                    || ~ismethod(db.db, 'searchEdges')
                return;
            end
            q2 = ndi_session_obj.inSessionQuery(searchparameters);
            edges = db.db.searchEdges(q2, names);
            if ndi_session_obj.linkedView()
                % option (b): the dataset database's members of this session
                % too (a document's edges are read from one database: the
                % first that returned it)
                other = ndi_session_obj.datasetDatabase;
                if ~ismethod(other.db, 'searchEdges')
                    edges = [];
                    return;
                end
                more = other.db.searchEdges(q2, names);
                edges = ndi.session.rowsOnce(edges, more);
            end
        end % database_search_edges()

        function q = inSessionQuery(ndi_session_obj, searchparameters)
            % INSESSIONQUERY - SEARCHPARAMETERS restricted to this session
            %
            % Q = INSESSIONQUERY(NDI_SESSION_OBJ, SEARCHPARAMETERS)
            %
            % On a v2 database (ndi.database.implementations.database.did2sqlite
            % whose DID-matlab knows the operator), the did2.query
            % SEARCHPARAMETERS AND member_of_session(<this session's id>):
            % stated session membership ([session query is
            % member_of_session], Jess Haley, 2026-12-09). Otherwise
            % SEARCHPARAMETERS AND base.session_id = <this session's id>, as
            % before.
            arguments
                ndi_session_obj (1,1) ndi.session
                searchparameters {mustBeA(searchparameters,{'ndi.query','did.query','did2.query'})}
            end
            db = ndi_session_obj.database;
            if isa(db, 'ndi.database.implementations.database.did2sqlite') ...
                    && ndi.session.membershipQueryKnown()
                q = ndi.database.implementations.database.did2sqlite.toDid2Query( ...
                    searchparameters) & did2.query('', 'member_of_session', ndi_session_obj.id());
            else
                q = searchparameters & ndi.query('base.session_id','exact_string',ndi_session_obj.id());
            end
        end % inSessionQuery()

        function q = valuesScopeQuery(ndi_session_obj, searchparameters)
            % VALUESSCOPEQUERY - the session scope of DATABASE_SEARCH_VALUES / _JSON
            %
            % Q = VALUESSCOPEQUERY(NDI_SESSION_OBJ, SEARCHPARAMETERS): where
            % membership is stated (ndi.v2.sessionIsStated), scoped as
            % database_search is (INSESSIONQUERY: member_of_session, a flat
            % v2 document storing no session id); on any other schema
            % SEARCHPARAMETERS AND base.session_id = <this session's id>,
            % exactly as before.
            if ndi.v2.sessionIsStated()
                q = ndi_session_obj.inSessionQuery(searchparameters);
            else
                q = searchparameters & ndi.query('base.session_id','exact_string',ndi_session_obj.id());
            end
        end % valuesScopeQuery()

        function tf = statedMember(ndi_session_obj, doc)
            % STATEDMEMBER - is a document a stated member of this session (or of none)?
            %
            % TF = STATEDMEMBER(NDI_SESSION_OBJ, DOC): DOC (an ndi.document or
            % an id) is a member of this session in the database's session
            % index, or of no session at all (as an empty session id matches
            % any session in VALIDATE_DOCUMENTS). False when the database
            % keeps no session index. The index asked is that of the
            % document's home database (HOMEDATABASE): for a LINKED session
            % opened through its dataset, the dataset's, for a document only
            % the dataset's database holds.
            tf = false;
            db = ndi_session_obj.homeDatabase(doc);
            if ~isa(db, 'ndi.database.implementations.database.did2sqlite') ...
                    || ~ismethod(db.db, 'sessionsOf')
                return;
            end
            sids = db.sessionsOf(doc);
            tf = isempty(sids) || any(strcmp(sids, ndi_session_obj.id()));
        end % statedMember()

        function docs = ownedDependents(ndi_session_obj, docs, rootIds)
            % OWNEDDEPENDENTS - the documents of DOCS that this session alone holds
            %
            % DOCS = OWNEDDEPENDENTS(NDI_SESSION_OBJ, DOCS, ROOTIDS): where membership
            % is stated (ndi.v2.sessionIsStated) and the database keeps a
            % session index, DOCS (a cell of ndi.documents) less those that
            % are also a stated member of another session: the 'Owned'
            % rule of ndi.v2.sessionMembers, asked per document. What
            % DATABASE_RM removes along with a document ([session membership
            % is stated, not stored]: "a session's delete or export acts only
            % on documents whose stated memberships are all in it"). A
            % document with no membership is kept in DOCS, as before.
            % Of those, only the ones that still depend on something being
            % removed are returned (ndi.session.removalClosure, from
            % ROOTIDS, the ids DATABASE_RM was asked to remove): a document
            % found only through a kept dependent (one also in another
            % session) names nothing that is removed, so it stays.
            % Anywhere else DOCS is returned unchanged.
            if nargin < 3
                rootIds = {};
            end
            if isempty(docs) || ~ndi.v2.sessionIsStated()
                return;
            end
            db = ndi_session_obj.database;
            if ~isa(db, 'ndi.database.implementations.database.did2sqlite') ...
                    || ~ismethod(db.db, 'sessionsOf')
                return;
            end
            me = ndi_session_obj.id();
            keep = true(1, numel(docs));
            % each document's memberships are read from its home database
            % (HOMEDATABASE): the dataset's, for a document of a LINKED
            % session that only the dataset's database holds
            atHome = ndi_session_obj.inDatasetDatabase(docs);
            for i = 1:numel(docs)
                if atHome(i)
                    sids = cellstr(ndi_session_obj.datasetDatabase.sessionsOf(docs{i}));
                else
                    sids = cellstr(db.sessionsOf(docs{i}));
                end
                keep(i) = all(strcmp(sids, me));
            end
            docs = docs(keep);
            docs = ndi.session.removalClosure(docs, rootIds);
        end % ownedDependents()

        function rows = database_search_values(ndi_session_obj, searchparameters, paths, varargin)
            % DATABASE_SEARCH_VALUES - text values of the documents a search matches
            %
            % ROWS = DATABASE_SEARCH_VALUES(NDI_SESSION_OBJ, SEARCHPARAMETERS, PATHS)
            %
            % For the documents DATABASE_SEARCH(SEARCHPARAMETERS) would return,
            % in its order, a struct array with fields doc_id and values (the
            % text at each dot-path in PATHS, '' where none), read without
            % decoding the documents where the database can
            % (did2.database.sqlitedb/searchValues). ROWS is [] when the
            % session's database cannot answer this way; the caller then
            % searches the documents as before.
            arguments
                ndi_session_obj (1,1) ndi.session
                searchparameters {mustBeA(searchparameters,{'ndi.query','did.query'})}
                paths
            end
            arguments (Repeating)
                varargin
            end
            rows = [];
            db = ndi_session_obj.database;
            if ~isa(db, 'ndi.database.implementations.database.did2sqlite') ...
                    || ~ismethod(db.db, 'searchValues')
                return;
            end
            q2 = ndi.database.implementations.database.did2sqlite.toDid2Query( ...
                ndi_session_obj.valuesScopeQuery(searchparameters));
            % VARARGIN: searchValues' name/value options ('AllElements')
            rows = db.db.searchValues(q2, paths, varargin{:});
            if ndi_session_obj.linkedView()
                % option (b): the dataset database's members of this session too
                other = ndi_session_obj.datasetDatabase;
                if ~ismethod(other.db, 'searchValues')
                    rows = [];
                    return;
                end
                rows = ndi.session.rowsOnce(rows, other.db.searchValues(q2, paths, varargin{:}));
            end
        end % database_search_values()

        function varargout = database_derived(ndi_session_obj, action, varargin)
            % DATABASE_DERIVED - the database's derived-row store (DID-matlab did2.database.sqlitedb)
            %
            % TF = DATABASE_DERIVED(S, 'available'): the session's database
            %   keeps derived rows (a v2 database, and a DID-matlab whose
            %   sqlitedb has derivedRowsAvailable -- a static method, so
            %   methods() is asked, not ismethod).
            % TF = DATABASE_DERIVED(S, 'takesAllEdges'): its searchEdges
            %   takes '*' (sqlitedb.searchEdgesTakesAllNames).
            % ROWS = DATABASE_DERIVED(S, 'getMany', NS, SCOPE, KEYS, VERSION)
            % DATABASE_DERIVED(S, 'putMany', NS, SCOPE, KEYS, VALUES, VERSION, DEPS)
            % DATABASE_DERIVED(S, 'clear', NS)
            % N = DATABASE_DERIVED(S, 'count', NS)
            %   forward to sqlitedb's derivedGetMany / derivedPutMany /
            %   derivedClear / derivedCount. For ndi.vintage.epochIndex
            %   (Jess Haley, 2026-11-09: "Build the derived index"), the only
            %   writer of these rows.
            db = ndi_session_obj.database;
            isV2 = isa(db, 'ndi.database.implementations.database.did2sqlite') ...
                && isa(db.db, 'did2.database.sqlitedb');
            switch action
                case 'available'
                    varargout{1} = isV2 && any(strcmp(methods('did2.database.sqlitedb'), 'derivedRowsAvailable')) ...
                        && did2.database.sqlitedb.derivedRowsAvailable();
                case 'takesAllEdges'
                    varargout{1} = isV2 && any(strcmp(methods('did2.database.sqlitedb'), 'searchEdgesTakesAllNames')) ...
                        && did2.database.sqlitedb.searchEdgesTakesAllNames();
                case 'getMany'
                    varargout{1} = db.db.derivedGetMany(varargin{:});
                case 'putMany'
                    db.db.derivedPutMany(varargin{:});
                case 'clear'
                    db.db.derivedClear(varargin{:});
                case 'count'
                    varargout{1} = db.db.derivedCount(varargin{:});
                otherwise
                    error('NDI:session:database_derived:badAction', 'Unknown action "%s".', action);
            end
        end % database_derived()

        % ---- versions (a v2 session) ----------------------------------------
        %
        % did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
        % 2026-12-18 [documents are versioned]; did-schema #420. A document's
        % id is its stable identity and every write is an immutable version.
        % Thin wrappers over the session's did2 database
        % (ndi.database.implementations.database.did2sqlite, which forwards
        % to DID-matlab's did2.database.sqlitedb); each errors with
        % NDI:session:notVersioned on a session whose database is not v2.
        %
        % A write (and a read) of ONE document's versions goes to its home
        % database (HOMEDATABASE: for a LINKED session opened through its
        % dataset, the dataset's, for a document only the dataset's database
        % holds; did-schema [linked-session search follows home-database
        % writes], Jess Haley, 2026-12-26; VH-Lab/NDI-matlab#1477). Releases
        % are a database's own list (DATABASE_RELEASE, DATABASE_RELEASES,
        % DATABASE_READ_AS_OF, DATABASE_CHANGES_SINCE) and stay on the
        % session's own database.

        function v = database_version(ndi_session_obj, id)
            % DATABASE_VERSION - the version number of a stored document
            v = ndi_session_obj.versionedDatabase(id).currentVersion(id);
        end % database_version()

        function doc = database_update(ndi_session_obj, document, varargin)
            % DATABASE_UPDATE - write a new version of a stored document
            %
            % DOC = DATABASE_UPDATE(S, DOCUMENT, 'BasedOn', N, 'Reason', TEXT, 'By', WHO)
            % stores DOCUMENT (an ndi.document with the id of a stored v2
            % document) as version N+1; refused unless N is the current
            % version, with a reason. DOC is the stored version.
            doc = ndi_session_obj.versionedDatabase(document).update(document, varargin{:});
        end % database_update()

        function doc = database_retract(ndi_session_obj, id, varargin)
            % DATABASE_RETRACT - withdraw a document with a reason; it is not deleted
            %
            % DOC = DATABASE_RETRACT(S, ID, 'BasedOn', N, 'Reason', TEXT, 'By', WHO)
            doc = ndi_session_obj.versionedDatabase(id).retract(id, varargin{:});
        end % database_retract()

        function rows = database_history(ndi_session_obj, id)
            % DATABASE_HISTORY - every kept version of a document, oldest first
            rows = ndi_session_obj.versionedDatabase(id).history(id);
        end % database_history()

        function doc = database_read_version(ndi_session_obj, id, version)
            % DATABASE_READ_VERSION - a document as it was at VERSION
            doc = ndi_session_obj.versionedDatabase(id).readVersion(id, version);
        end % database_read_version()

        function report = database_release(ndi_session_obj, name, varargin)
            % DATABASE_RELEASE - freeze the current (id, version) list as release NAME ('Note', TEXT)
            report = ndi_session_obj.versionedDatabase().createRelease(name, varargin{:});
        end % database_release()

        function rows = database_releases(ndi_session_obj)
            % DATABASE_RELEASES - every release of the session's database
            rows = ndi_session_obj.versionedDatabase().releases();
        end % database_releases()

        function doc = database_read_as_of(ndi_session_obj, release, id)
            % DATABASE_READ_AS_OF - a document as the release RELEASE lists it
            doc = ndi_session_obj.versionedDatabase().readAsOf(release, id);
        end % database_read_as_of()

        function report = database_changes_since(ndi_session_obj, release)
            % DATABASE_CHANGES_SINCE - REPORT ONLY: what changed since the release RELEASE
            report = ndi_session_obj.versionedDatabase().changesSince(release);
        end % database_changes_since()

        function rows = database_search_json(ndi_session_obj, searchparameters, paths)
            % DATABASE_SEARCH_JSON - parts of the documents a search matches, decoded but not rebuilt
            %
            % ROWS = DATABASE_SEARCH_JSON(NDI_SESSION_OBJ, SEARCHPARAMETERS, PATHS)
            %
            % For the documents DATABASE_SEARCH(SEARCHPARAMETERS) would return,
            % in its order, a struct array with fields doc_id and values: a
            % cell of the value at each dot-path in PATHS as jsondecode reads
            % it from the stored document, without rebuilding the document
            % (did2.database.sqlitedb/searchJson; its shapes are jsondecode's).
            % ROWS is [] (not an empty struct) when the session's database
            % cannot answer this way; the caller then searches as before. For
            % readers that accept either shape (ndi.vintage.wiredDeviceString;
            % Jess Haley, 2026-11-06: "Speed can't be slower than v1").
            arguments
                ndi_session_obj (1,1) ndi.session
                searchparameters {mustBeA(searchparameters,{'ndi.query','did.query'})}
                paths
            end
            rows = [];
            db = ndi_session_obj.database;
            if ~isa(db, 'ndi.database.implementations.database.did2sqlite') ...
                    || ~ismethod(db.db, 'searchJson')
                return;
            end
            q2 = ndi.database.implementations.database.did2sqlite.toDid2Query( ...
                ndi_session_obj.valuesScopeQuery(searchparameters));
            rows = db.db.searchJson(q2, paths);
            if ndi_session_obj.linkedView()
                % option (b): the dataset database's members of this session too
                other = ndi_session_obj.datasetDatabase;
                if ~ismethod(other.db, 'searchJson')
                    rows = [];
                    return;
                end
                rows = ndi.session.rowsOnce(rows, other.db.searchJson(q2, paths));
            end
        end % database_search_json()

        function rows = database_read_json_ids(ndi_session_obj, ids, paths)
            % DATABASE_READ_JSON_IDS - this session's documents by id, parts decoded but not rebuilt
            %
            % ROWS = DATABASE_READ_JSON_IDS(NDI_SESSION_OBJ, IDS, PATHS)
            %
            % For each id in IDS (each once, in order) whose document is in
            % this session, a row with fields doc_id,
            % session_id and values: the value at each dot-path in PATHS as
            % jsondecode reads it, not rebuilt (did2.database.sqlitedb/
            % jsonById). Read by key, with no query to compile. ROWS is []
            % when the session's database cannot answer this way.
            %
            % "In this session": the row's stored session id
            % (base.session_id) is this session's id (a v1 document, and a
            % v2 one on a schema that stores the session); on a schema where membership is stated
            % (ndi.v2.sessionIsStated) a v2 document has none, and the row
            % is kept when the document is a stated member of this session
            % (the session index; did-schema [session membership is stated,
            % not stored], Jess Haley, 2026-11-30).
            arguments
                ndi_session_obj (1,1) ndi.session
                ids
                paths
            end
            rows = [];
            db = ndi_session_obj.database;
            if ~isa(db, 'ndi.database.implementations.database.did2sqlite') ...
                    || ~ismethod(db.db, 'jsonById')
                return;
            end
            sid = char(ndi_session_obj.id());
            rows = ndi.session.jsonIdsIn(db, ids, paths, sid);
            if ndi_session_obj.linkedView()
                % option (b): the ids the folder has no row of this session
                % for, read from the dataset's database, members of this
                % session only; in the order of IDS
                other = ndi_session_obj.datasetDatabase;
                if ~ismethod(other.db, 'jsonById')
                    rows = [];
                    return;
                end
                ids = cellstr(ids);
                have = {};
                if ~isempty(rows)
                    have = {rows.doc_id};
                end
                rest = ids(~ismember(ids, have));
                if ~isempty(rest)
                    more = ndi.session.jsonIdsIn(other, rest, paths, sid);
                    rows = ndi.session.rowsOnce(rows, more);
                    if ~isempty(rows)
                        [~, order] = ismember(ids, {rows.doc_id});
                        order = unique(order(order > 0), 'stable');
                        rows = rows(order);
                    end
                end
            end
        end % database_read_json_ids()

        function ndi_document_obj = database_search_with_dataset(ndi_session_obj, searchparameters, options)
            % DATABASE_SEARCH_WITH_DATASET - search this session's database, dataset documents included
            %
            % NDI_DOCUMENT_OBJ = DATABASE_SEARCH_WITH_DATASET(NDI_SESSION_OBJ, SEARCHPARAMETERS)
            %
            % Like DATABASE_SEARCH, but without restricting the answer to this
            % session's own documents. A session opened from an ndi.dataset
            % lives in the dataset's database, so this also finds the
            % dataset-level documents (a strain, a person, a study). So does a
            % LINKED session opened through its dataset (ndi.dataset/open_session):
            % its own folder's database, then the dataset's. A session opened
            % from its own folder on its own holds only its own documents, so
            % the answer is the same as DATABASE_SEARCH's.
            %
            % NDI_DOCUMENT_OBJ = DATABASE_SEARCH_WITH_DATASET(..., 'IncludeRetracted', true)
            % also returns the matching documents that are retracted (a v2
            % database's search leaves them out): the read a link follows
            % (ndi.v2.getDocument), which shows a retracted target with its
            % `retracted` true and its reason in `version_reason` ([v2 writer
            % design], Jess Haley, 2026-12-18). A v1 database has no
            % retractions, and its answer is unchanged.
            %
            % See also: ndi.session/database_search, ndi.dataset/open_session
            arguments
                ndi_session_obj (1,1) ndi.session
                searchparameters {mustBeA(searchparameters,{'ndi.query','did.query'})}
                options.IncludeRetracted (1,1) logical = false
            end
            ndi_document_obj = ndi.session.searchIn(ndi_session_obj.database, ...
                searchparameters, options.IncludeRetracted);
            if ~isempty(ndi_session_obj.datasetDatabase)
                % a linked session opened through its dataset: the dataset's
                % own documents too, each once
                more = ndi.session.searchIn(ndi_session_obj.datasetDatabase, ...
                    searchparameters, options.IncludeRetracted);
                have = cellfun(@(d) d.id(), ndi_document_obj, 'UniformOutput', false);
                keep = ~ismember(cellfun(@(d) d.id(), more, 'UniformOutput', false), have);
                ndi_document_obj = [reshape(ndi_document_obj, 1, []), reshape(more(keep), 1, [])];
            end
        end % database_search_with_dataset()

        function database_clear(ndi_session_obj, areyousure)
            % DATABASE_CLEAR - deletes/removes all entries from the database associated with an session
            %
            % DATABASE_CLEAR(NDI_SESSION_OBJ, AREYOUSURE)
            %
            %   Removes all documents from the NDI_SESSION_OBJ object.
            %
            % Use with care. If AREYOUSURE is 'yes' then the
            % function will proceed. Otherwise, it will not.
            %
            ndi_session_obj.database.clear(areyousure);
        end % database_clear()

        function [b,errmsg] = validate_documents(ndi_session_obj, document)
            % VALIDATE_DOCUMENTS - validate whether documents belong to a session
            %
            % [B, ERRMSG] = VALIDATE_DOCUMENTS(NDI_SESSION_OBJ, DOCUMENT)
            %
            % Given an ndi.document DOCUMENT or a cell array of ndi.documents DOCUMENT,
            % determines whether all document session_ids match the sessions's id.
            % An 'empty' session_id (all 0s, ndi.session.empty_id() ) also matches.
            %

            b = 1;
            errmsg = '';
            if ~iscell(document)
                document = {document};
            end
            for i=1:numel(document)
                b = b & isa(document{i},'ndi.document');
                if ~b
                    errmsg = ['All entries of DOCUMENT must be ndi.document objects.'];
                    break;
                end
                session_id_here = document{i}.session_id();
                b_ = strcmp(session_id_here,ndi_session_obj.id());
                if ~b_
                    b_= strcmp(session_id_here,ndi.session.empty_id());
                end
                if ~b_ && ndi.session.statedDocuments(document(i), {session_id_here})
                    % a v2 document with no session id, where membership is
                    % stated: it belongs here when the session index says it
                    % is a member of this session, or of none
                    b_ = ndi_session_obj.statedMember(document{i});
                end
                b = b & b_;
                if ~b
                    errmsg = ['All documents associated with the session) must have a session_id equal to the session id (document ' int2str(i) ' does not match and has session_id '  ').'];
                    ndi_session_obj.id(),
                    session_id_here,
                    break;
                end
            end
        end % validate_documents()

        function ndi_binarydoc_obj = database_openbinarydoc(ndi_session_obj, ndi_document_or_id, filename, options)
            % DATABASE_OPENBINARYDOC - open the ndi.database.binarydoc channel of an ndi.document
            %
            % NDI_BINARYDOC_OBJ = DATABASE_OPENBINARYDOC(NDI_SESSION_OBJ, NDI_DOCUMENT_OR_ID, FILENAME, ...)
            %
            %  Return the open ndi.database.binarydoc object that corresponds to an ndi.document and
            %  NDI_DOCUMENT_OR_ID can be either the document id of an ndi.document or an ndi.document object itself.
            %  The document is opened for reading only. Document binary streams may not be edited once the
            %  document is added to the database.
            %
            %  Note that this NDI_BINARYDOC_OBJ must be closed with ndi.session/CLOSEBINARYDOC unless 'autoClose' is used.
            %
            %  This function takes name/value pairs that modify its behavior.
            %  Parameter (default)     | Description
            %  ------------------------------------------------------------------
            %  autoClose (false)       | Automatically close the file when the returned object goes out of scope.
            %
                arguments
                    ndi_session_obj (1,1) ndi.session
                    ndi_document_or_id
                    filename (1,:) char
                    options.autoClose (1,1) logical = false
                end

                % from the database that holds the document (HOMEDATABASE):
                % the dataset's, for a document of a LINKED session only it
                % holds, which the session's view now returns (option (b))
                ndi_binarydoc_obj = ndi_session_obj.homeDatabase(ndi_document_or_id).openbinarydoc( ...
                    ndi_document_or_id, filename);
                if options.autoClose
                    if ~isa(ndi_session_obj.autoclose_listeners, 'containers.Map')
                        ndi_session_obj.autoclose_listeners = ...
                            containers.Map('KeyType', 'char', 'ValueType', 'any');
                    end
                    listener = addlistener(ndi_binarydoc_obj, 'ObjectBeingDestroyed', @(src,event) ndi_session_obj.autoclose_listener_callback(src, event));
                    ndi_session_obj.autoclose_listeners(ndi_binarydoc_obj.fullpathfilename) = listener;
                end
        end % database_openbinarydoc

        function [tf, file_path] = database_existbinarydoc(ndi_session_obj, ndi_document_or_id, filename)
            % DATABASE_EXISTBINARYDOC - checks if an ndi.database.binarydoc exists for an ndi.document
            %
            % [TF, FILE_PATH] = DATABASE_EXISTBINARYDOC(NDI_SESSION_OBJ, NDI_DOCUMENT_OR_ID, FILENAME)
            %
            %  Return a boolean flag (TF) indicating if a binary document
            %  exists for an ndi.document and, if it exists, the full file
            %  path (FILE_PATH) to the file where the binary data is stored.

            [tf, file_path] = ndi_session_obj.homeDatabase(ndi_document_or_id).existbinarydoc( ...
                ndi_document_or_id, filename);
        end % database_existbinarydoc

        function [ndi_binarydoc_obj] = database_closebinarydoc(ndi_session_obj, ndi_binarydoc_obj)
            % DATABASE_CLOSEBINARYDOC - close an ndi.database.binarydoc
            %
            % [NDI_BINARYDOC_OBJ] = DATABASE_CLOSEBINARYDOC(NDI_SESSION_OBJ, NDI_BINARYDOC_OBJ)
            %
            % Close an NDI_BINARYDOC_OBJ. The NDI_BINARYDOC_OBJ must be closed in the
            % database, which is why it is necessary to call this function through the session object.
            %
            if ~isa(ndi_session_obj.autoclose_listeners, 'containers.Map')
                ndi_session_obj.autoclose_listeners = ...
                    containers.Map('KeyType', 'char', 'ValueType', 'any');
            end
            fid_key = ndi_binarydoc_obj.fullpathfilename;
            ndi_binarydoc_obj = ndi_session_obj.database.closebinarydoc(ndi_binarydoc_obj);
            if ndi_session_obj.autoclose_listeners.isKey(fid_key)
                delete(ndi_session_obj.autoclose_listeners(fid_key));
                ndi_session_obj.autoclose_listeners.remove(fid_key);
            end
        end % closebinarydoc

        function ndi_session_obj = syncgraph_addrule(ndi_session_obj, rule)
            % SYNCGRAPH_ADDRULE - add an ndi.time.syncrule to the syncgraph
            %
            % NDI_SESSION_OBJ = SYNCGRAPH_ADDRULE(NDI_SESSION_OBJ, RULE)
            %
            % Adds the ndi.time.syncrule RULE to the ndi.time.syncgraph of the ndi.session
            % object NDI_SESSION_OBJ.
            %
            ndi_session_obj.syncgraph = ndi_session_obj.syncgraph.addrule(rule);
            ndi_session_obj.syncgraph = update_syncgraph_in_db(ndi_session_obj);
        end % syncgraph_addrule

        function ndi_session_obj = syncgraph_rmrule(ndi_session_obj, index)
            % SYNCGRAPH_RMRULE - remove an ndi.time.syncrule from the syncgraph
            %
            % NDI_SESSION_OBJ = SYNCGRAPH_RMRULE(NDI_SESSION_OBJ, INDEX)
            %
            % Removes the INDEXth ndi.time.syncrule from the ndi.time.syncgraph of the ndi.session
            % object NDI_SESSION_OBJ.
            %
            ndi_session_obj.syncgraph = ndi_session_obj.syncgraph.removerule(index);
            ndi_session_obj.syncgraph = update_syncgraph_in_db(ndi_session_obj);
        end % syncgraph_rmrule

        function [b,errmsg] = ingest(ndi_session_obj, options)
            % INGEST - ingest the raw data and synchronization information into the database
            %
            % [B,ERRMSG] = INGEST(NDI_SESSION_OBJ, ...)
            %
            % Ingest all raw data and synchronization information into the database.
            %
            % The reading and compression of each epoch's raw data runs on a parallel
            % pool when NDI's parallel preferences allow it (Parallel.OpenPoolIfNone,
            % Parallel.UseDefaultNumberOfWorkers, Parallel.NumberOfWorkers; see
            % ndi.fun.parallelWorkers). With the default preferences a pool that is
            % already open is used, and otherwise the epochs run serially; NDI does
            % not open a pool on its own. All database writes stay serial. Progress is
            % shown with ndi.gui.component.ProgressBarWindow: one bar for the session
            % and one for each ndi.daq.system as it is ingested. In headless sessions
            % (e.g., -batch) the progress window is silent automatically.
            %
            % This function takes name/value pairs that modify its behavior:
            % |---------------------------|-----------------------------------------------|
            % | Parameter (default)       | Description                                   |
            % |---------------------------|-----------------------------------------------|
            % | ShowProgress (true)       | Show ingestion progress bars.                 |
            % | ProgressBar ([])          | An existing                                   |
            % |                           |   ndi.gui.component.ProgressBarWindow to use. |
            % |                           |   Empty opens/reuses one titled 'NDI Ingest'. |
            % | ProgressBarTag ('')       | Tag for the session-level bar. Empty makes a  |
            % |                           |   new unique id.                              |
            % |---------------------------|-----------------------------------------------|
            %
            % Example:
            %    [b,errmsg] = S.ingest();
            %    parpool(4); [b,errmsg] = S.ingest();  % epochs on the open pool
            %
            % See also: ndi.daq.system/ingest, ndi.fun.parallelWorkers
            arguments
                ndi_session_obj
                options.ShowProgress (1,1) logical = true
                options.ProgressBar = []
                options.ProgressBarTag (1,:) char = ''
            end

            daqs = ndi_session_obj.daqsystem_load('name','(.*)');
            if isempty(daqs)
                daqs = {};
            elseif ~iscell(daqs)
                daqs = {daqs};
            end

            progressBar = [];
            barTag = '';
            if options.ShowProgress
                [progressBar, barTag] = ndi.daq.system.addIngestProgressBar(options.ProgressBar, ...
                    ['Ingesting session ' char(ndi_session_obj.reference)], ...
                    'Tag', options.ProgressBarTag, 'Auto', false);
            end
            % steps: the syncgraph, each daq system, and the final syncgraph add
            numSteps = numel(daqs) + 2;

            d_syncgraph = ndi_session_obj.syncgraph.ingest();
            ndi.daq.system.updateIngestProgressBar(progressBar, barTag, 1/numSteps);
            errmsg = '';

            daq_d = cell(1,numel(daqs));
            b = 1;
            for i=1:numel(daqs)
                try
                    [b_here,daq_d{i}] = daqs{i}.ingest('ShowProgress', options.ShowProgress, ...
                        'ProgressBar', progressBar);
                catch ME
                    ndi.daq.system.removeIngestProgressBar(progressBar, barTag);
                    rethrow(ME);
                end
                b = b & b_here;
                if ~b
                    errmsg = ['Error in daq ' daqs{i}.name];
                end
                ndi.daq.system.updateIngestProgressBar(progressBar, barTag, (1+i)/numSteps);
            end
            if b==0 % things didn't go well, bail
                for i=1:numel(daq_d)
                    if ~isempty(daq_d{i})
                        ndi_session_obj.database_rm(daq_d{i});
                    end
                end
                ndi.daq.system.removeIngestProgressBar(progressBar, barTag);
            else % add the syncgraph documents and we are done
                ndi_session_obj.database_add(d_syncgraph);
                ndi.daq.system.updateIngestProgressBar(progressBar, barTag, 1);
            end
        end % ingest()

        function d = get_ingested_docs(ndi_session_obj)
            % GET_INGESTED_DOCS - get all ndi.documents related to ingested data
            %
            % D = GET_INGESTED_DOCS(NDI_SESSION_OBJ)
            %
            % Return all documents related to ingested data. Be careful; if the raw data
            % is not available on the path, then the ingested data is the only record of it.
            %
            q_i1 = ndi.query('','isa','daqreader_mfdaq_epochdata_ingested');
            q_i2 = ndi.query('','isa','daqmetadatareader_epochdata_ingested');
            q_i3 = ndi.query('','isa','epochfiles_ingested');
            q_i4 = ndi.query('','isa','syncrule_mapping');

            d = ndi_session_obj.database_search(q_i1 | q_i2 | q_i3 | q_i4);

        end % get_ingested_docs

        function b = isIngested(ndi_session_obj)
            % ISINGESTED - is an ndi.session object fully ingested?
            %
            % B = ISINGESTED(NDI_SESSION_OBJ)
            %
            % Returns 1 if the ndi.session object NDI_SESSION_OBJ is fully
            % ingested and 0 if there are still elements on disk that would
            % need to be ingested by NDI_SESSION_OBJ.ingest() in order to
            % be fully ingested.

            % as a proxy, we will see if there any file navigators that remain to be ingested
            % this performs no ingestion on its own

            daqs = ndi_session_obj.daqsystem_load('name','(.*)');
            if ~iscell(daqs)
                daqs = {daqs};
            end
            daq_d = {};
            b = 1;
            for i=1:numel(daqs)
                [docs_out] = daqs{i}.filenavigator.ingest();
                if ~isempty(docs_out)
                    b = 0;
                    return;
                end
            end
        end % isIngested

        function b = isIngestedInDataset(ndi_session_obj)
            % ISINGESTEDINDATASET - is the session ingested in a dataset?
            %
            % B = ISINGESTEDINDATASET(NDI_SESSION_OBJ)
            %
            % Returns 1 if the session is ingested in a dataset (that is visible
            % to the session's database), and 0 otherwise.
            %
            % This method searches for a 'session_in_a_dataset' document in the
            % database that matches the session's ID and has is_linked=0.
            %

            q = ndi.query('','isa','session_in_a_dataset') & ...
                ndi.query('session_in_a_dataset.session_id', 'exact_string', ndi_session_obj.id());
            docs = ndi_session_obj.database.search(q);

            b = false;
            for i=1:numel(docs)
                if docs{i}.document_properties.session_in_a_dataset.is_linked == 0
                    b = true;
                    return;
                end
            end
        end % isIngestedInDataset

        %%%%%% PATH methods

        function p = getpath(ndi_session_obj)
            % GETPATH - Return the path of the session
            %
            %   P = GETPATH(NDI_SESSION_OBJ)
            %
            % Returns the path of an ndi.session object.
            %
            % The path is some sort of reference to the storage location of
            % the session. This might be a URL, or a file directory, depending upon
            % the subclass.
            %
            % In the ndi.session class, this returns empty.
            %
            % See also: ndi.session
            p = [];
        end

        %%%%%% REFERENCE methods

        function obj = findexpobj(ndi_session_obj, obj_name, obj_classname)
            % FINDEXPOBJ - search an ndi.session for a specific object given name and classname
            %
            % OBJ = FINDEXPOBJ(NDI_EXPERIMNENT_OBJ, OBJ_NAME, OBJ_CLASSNAME)
            %
            % Examines the DAQSYSTEM list, DATABASE, and PROBELIST for an object with name OBJ_NAME
            % and classname OBJ_CLASSNAME. If no object is found, OBJ will be empty ([]).
            %
            obj = [];

            trydaqsystem = 0;
            trydatabase = 0;
            tryprobelist = 0;

            if vlt.matlab.isa_text(obj_classname,'ndi.probe')
                tryprobelist = 1;
            elseif isa(obj_classname,'ndi.daq.system')
                trydaqsystem = 1;
            else
                trydatabase = 1;
            end

            if trydaqsystem
                obj_here = ndi_session_obj.daqsystem_load('name',['^' regexptranslate('escape',obj_name) '$']);
                if ~isempty(obj_here)
                    if strcmp(class(obj_here),obj_classname)
                        % it is our match
                        obj = obj_here;
                        return;
                    end
                end
            end

            if tryprobelist
                probes = ndi_session_obj.getprobes();
                for i=1:numel(probes)
                    if strcmp(class(probes{i}),obj_classname) & strcmp(probes{i}.epochsetname,obj_name)
                        obj = probes{i};
                        return;
                    end
                end
            end

        end % findexpobj

        function probes = getprobes(ndi_session_obj, varargin)
            % GETPROBES - Return all NDI_PROBES that are found in ndi.daq.system epoch contents entries
            %
            % PROBES = GETPROBES(NDI_SESSION_OBJ, ...)
            %
            % Examines all ndi.daq.system entries in the NDI_SESSION_OBJ's device array
            % and returns all ndi.probe.* entries that can be constructed from each device's
            % ndi.epoch.epochprobemap entries.
            %
            % PROBES is a cell array of ndi.probe.* objects.
            %
            % One can pass additional arguments that specify the classnames of the probes
            % that are returned:
            %
            % PROBES = GETPROBES(NDI_SESSION_OBJ, CLASSMATCH )
            %
            % only probes that are members of the classes CLASSMATCH etc., are
            % returned.
            %
            % PROBES = GETPROBES(NDI_SESSION_OBJ, 'PROP1', VALUE1, 'PROP2', VALUE2...)
            %
            % returns only those probes for which 'PROP1' has a value of VALUE1, 'PROP2'
            % has a value of VALUE2, etc. Properties of probes are 'name', 'reference', and 'type', and 'subject_id'.
            %
            %
            % ONE CALL'S CACHE of the migrated elements' fields
            % (ndi.vintage.elementFieldsScope): the probes' fields are read
            % in a few searches for all of them (prefetchElementFields) and
            % every later question in this call -- their probe-map rows,
            % their classes, their constructors -- is answered from it
            % (Jess Haley, 2026-11-06: "Speed can't be slower than v1").
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            dT = tic;
            % the v2 probes: by their links (a device that any statement
            % names as its instrument, on an epoch or not, or a wiring
            % relation names; Decided by Jess Haley, 2026-11-10 [element
            % recognised by its links], 2026-11-30 [any instrument is a
            % link]), and by an
            % `ndi element class` assertion where one is present
            etaProbes = ndi.vintage.elementSubjectDocs(ndi_session_obj, 'probe');
            ndi.vintage.prefetchElementFields(ndi_session_obj, etaProbes);
            etaProbes = ndi.vintage.rebuildableElements(ndi_session_obj, etaProbes);
            ndi.vintage.diagT('getprobes.etaProbes', dT); dT = tic;
            probestruct = [];
            devs = ndi_session_obj.daqsystem_load('name','(.*)');
            ndi.vintage.diagT('getprobes.daqsystem_load', dT); dT = tic;
            if ~isempty(devs)
                probestruct = getprobes(vlt.data.celloritem(devs,1));
            end
            for d=2:numel(devs)
                probestruct = cat(1,probestruct,getprobes(devs{d}));
            end
            ndi.vintage.diagT('getprobes.devs_getprobes', dT); dT = tic;
            probestruct = vlt.data.equnique(probestruct);
            ndi.vintage.diagT('getprobes.equnique', dT); dT = tic;

            % BOTH VINTAGES. v1 keeps the class name in a field on the
            % element document; a v2 one is an entity whose class is
            % rebuilt from its links, type and device kind
            % (ndi.vintage.elementSubjectIds, ndi.vintage.elementFields),
            % with an inbound `ndi element class` assertion as the
            % fallback where present.
            % (on a v2 database started from the `element` class, the same
            % documents: ndi.vintage.v1ElementQuery)
            existing_probes = ndi_session_obj.database_search(ndi.vintage.v1ElementQuery( ...
                ndi_session_obj, ndi.query('element.ndi_element_class','contains_string','probe')));
            % Both sides are made columns: a session can hold both
            % vintages at once (a migration carries some v1 elements
            % unchanged), and a row stacked under a column does not
            % concatenate (MATLAB:catenate:dimensionMismatch).
            existing_probes = [existing_probes(:); etaProbes(:)];
            ndi.vintage.diagT('getprobes.v1ElementQuery', dT); dT = tic;
            existing_subjects = ndi_session_obj.database_search(ndi.query('','isa','subject'));
            % A v2 subject is an `entity` with no `subject` block, and a v2
            % probe an `entity` whose name, reference, type and subject are
            % rebuilt by ndi.vintage.elementFields; both vintages are read
            % (VH-Lab/NDI-matlab#785: every migrated B session's getprobes
            % raised 'Unrecognized field name "subject"').
            subjectlist = containers.Map('KeyType','char','ValueType','any');
            for i=1:numel(existing_subjects)
                p = ndi.v2.props(existing_subjects{i});
                subjectlist(char(ndi.document.idOf(p))) = char(ndi.v2.blockOf(p,'subject','local_identifier',''));
            end
            ndi.vintage.diagT('getprobes.subjects', dT); dT = tic;
            existing_fields = cellfun(@(d) probeFields(d, ndi_session_obj), existing_probes, ...
                'UniformOutput', false);
            ndi.vintage.diagT('getprobes.probeFields', dT); dT = tic;
            % THE PROBES ALREADY READ ANSWER THE PROBES BUILT BELOW. A probe
            % map row that is one of them (the duplicates v1 also returns:
            % 612 probes for 606 elements on Dab) finds its document here,
            % in ndi.vintage.elementDoc, with no search and no write
            % (Decided by Jess Haley, 2026-11-10 [probes from the index
            % keep v1's duplicates]).
            if ~isempty(existing_probes)
                probeTable = struct('doc', existing_probes(:)', ...
                    'vintage', cellfun(@(f) f.vintage, existing_fields(:)', 'UniformOutput', false), ...
                    'name', cellfun(@(f) f.name, existing_fields(:)', 'UniformOutput', false), ...
                    'reference', cellfun(@(f) f.reference, existing_fields(:)', 'UniformOutput', false), ...
                    'type', cellfun(@(f) f.type, existing_fields(:)', 'UniformOutput', false), ...
                    'ndi_element_class', cellfun(@(f) f.ndi_element_class, existing_fields(:)', 'UniformOutput', false));
                ndi.vintage.elementFieldsScope('put', ['pt|' char(ndi_session_obj.id())], probeTable);
            end
            ndi.vintage.diagT('getprobes.probeTable', dT); dT = tic;
            existing_probe_objects = {};
            for i=1:numel(existing_probes)
                existing_probe_objects{end+1} = ndi.database.fun.ndi_document2ndi_object(existing_probes{i},ndi_session_obj);
            end
            ndi.vintage.diagT('getprobes.doc2object', dT); dT = tic;

            match_probestruct_in_existing = [];
            for i=1:numel(probestruct)
                for j=1:numel(existing_probes)
                    f = existing_fields{j};
                    subjectLabel = '';
                    if isKey(subjectlist, f.subject_id)
                        subjectLabel = subjectlist(f.subject_id);
                    end
                    if strcmp(probestruct(i).subject_id,subjectLabel) && ...
                            strcmp(probestruct(i).name,f.name) && ...
                            isequal(probestruct(i).reference,f.reference) && ...
                            strcmp(probestruct(i).type,f.type)
                        match_probestruct_in_existing(end+1,[1 2]) = [i j];
                    end
                end
            end
            if ~isempty(match_probestruct_in_existing)
                probestruct = probestruct(setdiff(1:numel(probestruct),match_probestruct_in_existing(:,1)));
            end

            ndi.vintage.diagT('getprobes.match', dT); dT = tic;
            probes = ndi.probe.fun.probestruct2probe(probestruct, ndi_session_obj);
            probes = cat(1,probes(:),existing_probe_objects(:));
            ndi.vintage.diagT('getprobes.probestruct2probe', dT);

            if isscalar(varargin)
                include = [];
                for i=1:numel(probes)
                    includehere = isa(probes{i},varargin{1});
                    if includehere
                        include(end+1) = i;
                    end
                end
                probes = probes(include);
            elseif numel(varargin)>1
                include = [];
                for i=1:numel(probes)
                    includehere = 1;
                    fn = fieldnames(probes{i});
                    for j=1:2:numel(varargin)
                        includehere = includehere & ~isempty(intersect(fn,varargin{j}));
                        if includehere
                            value = getfield(probes{i},varargin{j});
                            if ischar(varargin{j+1})
                                includehere = strcmp(value,varargin{j+1});
                            else
                                includehere = (value==varargin{j+1});
                            end
                        end
                    end
                    if includehere
                        include(end+1) = i;
                    end
                end
                probes = probes(include);
            end
        end % getprobes

        function elements = getelements(ndi_session_obj, varargin)
            % GETELEMENTS - Return all ndi.element objects that are found in session database
            %
            % ELEMENTS = GETELEMENTS(NDI_SESSION_OBJ, ...)
            %
            % Examines all the database of NDI_SESSION_OBJ and returns all ndi.element
            % entries.
            %
            % ELEMENTS is a cell array of ndi.element.* objects.
            %
            % ELEMENTS = GETELEMENTS(NDI_SESSION_OBJ, 'PROP1', VALUE1, 'PROP2', VALUE2...)
            %
            % returns only those probes for which 'PROP1' has a value of VALUE1, 'PROP2'
            % has a value of VALUE2, etc. Properties of elements are 'element.name', 'element.type',
            % 'element.direct', and 'probe.name', 'probe.type', and 'probe.reference'.
            %
            q_E = ndi.query(ndi_session_obj.searchquery());
            q_t = ndi.query('','isa','element','');
            for i=1:2:numel(varargin)
                if strfind(varargin{i},'reference')
                    q_t = q_t & ndi.query(varargin{i},'exact_number',varargin{i+1},'');
                else
                    q_t = q_t & ndi.query(varargin{i},'exact_string',varargin{i+1},'');
                end
            end
            doc = ndi_session_obj.database_search(q_E&q_t);

            % BOTH VINTAGES. A v2 element is an entity recognised by its
            % links (Decided by Jess Haley, 2026-11-10 [element recognised
            % by its links]; an inbound `ndi element class` assertion is
            % the fallback where present), so `isa element`
            % cannot find it -- and bridging onto `isa subject` would hand
            % back every animal in the session as an element. The two-step
            % lookup is in ndi.vintage.elementSubjectDocs; see there for
            % why it cannot be one query.
            %
            % The two searches are UNIONED rather than switched between: a
            % session can hold both vintages at once (NDI still writes v1),
            % and a document found twice is impossible because the class
            % names are disjoint. A v1 element a migration CARRIED unchanged
            % (DID-matlab carry-062, B's sorted units) is found by the
            % first search and returned as the v1 element it is.
            %
            % Both sides are made columns before stacking. With v1 and
            % migrated elements both present, a column of v1 hits under a
            % row of migrated ones raised MATLAB:catenate:dimensionMismatch
            % (the B corpus end-to-end, 2026-10-27).
            % ONE CALL'S CACHE (ndi.vintage.elementFieldsScope): every
            % migrated element's fields are read in a few searches for all
            % of them, and the constructors below answer from them.
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            etaDocs = ndi.vintage.elementSubjectDocs(ndi_session_obj);
            ndi.vintage.prefetchElementFields(ndi_session_obj, etaDocs);
            etaDocs = ndi.vintage.rebuildableElements(ndi_session_obj, etaDocs);
            doc = [doc(:); etaDocs(:)];

            elements = {};
            for i=1:numel(doc)
                elements{i} = ndi.database.fun.ndi_document2ndi_object(doc{i}, ndi_session_obj);
            end
        end % getelements()

        function subjects = getsubjects(ndi_session_obj)
            % GETSUBJECTS - Return the v1-style subject documents of the session
            %
            % SUBJECTS = GETSUBJECTS(NDI_SESSION_OBJ)
            %
            % Returns a cell array of ndi.document: the subjects as a v1
            % session has them. On a v1 database that is every `subject`
            % document. On a v2 (V_eta) database it is the entities whose
            % type is organism or culture, found by one search: no part
            % (a region, a slice), no cell, no group (a cohort, an epoch
            % group) and no apparatus (Jess Haley, 2026-12-10
            % [getsubjects is organisms and cultures], did-schema
            % docs/plans/did_v2_go_forward_class_audit.md). See
            % ndi.vintage.subjectDocs.
            %
            % For v2 data, new code should prefer ndi.entity.search, which
            % returns ndi.entity objects and can filter on type, statements
            % and relations; every subject type (organisms, cultures,
            % tissues, cells and groups) is
            %   ndi.entity.search(NDI_SESSION_OBJ, {'type', ndi.v2.subjectTypes()})
            % and every entity, the apparatus included, is
            %   ndi.entity.search(NDI_SESSION_OBJ, {'type', '*'})
            %
            % See also: ndi.entity.search, ndi.v2.subjectTypes,
            % ndi.vintage.subjectDocs
            subjects = ndi.vintage.subjectDocs(ndi_session_obj);
        end % getsubjects()

        function b = eq(e1,e2)
            % EQ - are 2 NDI_SESSIONS equal?
            %
            % B = EQ(E1, E2)
            %
            % Returns 1 if and only if the sessions have the same unique reference number.
            if ~isa(e2,'ndi.session')
                b = 0;
            else
                b = strcmp(e1.id(), e2.id());
            end
        end % eq()

        function inputs = creator_args(ndi_session_obj)
            % CREATOR_ARGS - return the arguments needed to build an ndi.session object
            %
            % INPUTS = CREATOR_ARGS(NDI_SESSION_OBJ)
            %
            % Return the inputs necessary to create an ndi.session object. Each input
            % argument is returned as an entry in the cell array INPUTS.
            %
            % Example:
            % INPUTS = ndi_session_obj.creator_args();
            % ndi_session_copy = ndi.session(INPUTS{:});
            %

            inputs{1} = ndi_session_obj.reference();
        end % creator_args()

    end % methods

    methods (Hidden)
        function [hCleanup, filename] = open_database(ndi_session_obj)
            [hCleanup, filename] = ndi_session_obj.database.open();
        end

        function db = v2WriterDb(ndi_session_obj)
            % V2WRITERDB - the did2.database.sqlitedb the v2 writer writes into
            % (ndi.v2.writer.context; [v2 writer design], Jess Haley, 2026-12-18);
            % NDI:session:notVersioned for a session without a v2 database
            db = ndi_session_obj.versionedDatabase().db;
        end

        % ---- home databases ------------------------------------------------
        %
        % did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by
        % Jess Haley, 2026-12-26 [linked-session search follows home-database
        % writes]: "Writes route by home database first; then a linked
        % session's `database_search` includes the dataset database's members
        % of that session (option (b)). Option (a), the current view, stays
        % until then." VH-Lab/NDI-matlab#1477. Every document has ONE home,
        % the database that holds it, and a write goes there. A session has
        % one database, except a LINKED session opened through its dataset,
        % which also reaches the dataset's database (DATASETDATABASE). Its
        % view is option (b) (LINKEDVIEW): DATABASE_SEARCH and the readers
        % that share its scope read both databases, restricted to this
        % session. A new document is written to the session's folder
        % ([a linked session's documents are written to its folder], Jess
        % Haley, 2026-12-27), and the check for an existing participation
        % reads both ([the participation check reads both databases]).

        function tf = linkedView(ndi_session_obj)
            % LINKEDVIEW - does this session's view read the dataset's database too?
            %
            % TF = LINKEDVIEW(NDI_SESSION_OBJ) is true for a LINKED session
            % opened through its dataset (DATASETDATABASE set) when both its
            % own database and the dataset's are v2 (did2sqlite) ones: its
            % DATABASE_SEARCH, DATABASE_READ_ID, DATABASE_HAS_ID and the
            % DATABASE_SEARCH_VALUES / _JSON / _EDGES and
            % DATABASE_READ_JSON_IDS readers then include the dataset
            % database's members of this session (option (b), did-schema
            % [linked-session search follows home-database writes], Jess
            % Haley, 2026-12-26; VH-Lab/NDI-matlab#1477). False otherwise:
            % every other session reads its one database, as before.
            v2 = 'ndi.database.implementations.database.did2sqlite';
            other = ndi_session_obj.datasetDatabase;
            tf = ~isempty(other) && isa(other, v2) && isa(ndi_session_obj.database, v2);
        end % linkedView()

        function tf = participationIdStored(ndi_session_obj, id)
            % PARTICIPATIONIDSTORED - is a document with this id stored in either database?
            %
            % TF = PARTICIPATIONIDSTORED(NDI_SESSION_OBJ, ID): the session's
            % own database holds a document with id ID (whatever its
            % session), or, for a LINKED session opened through its dataset,
            % the dataset's does. The Exists check of
            % ndi.setup.V2.sessionParticipation in DATABASE_ADD ([the
            % participation check reads both databases], Jess Haley,
            % 2026-12-27).
            tf = ~isempty(ndi_session_obj.database_read_id(id, 'AnySession', true));
            if ~tf && ndi_session_obj.linkedView()
                tf = ndi_session_obj.datasetDatabase.has(char(id));
            end
        end % participationIdStored()

        function docs = storedRelationsOf(ndi_session_obj, entityId)
            % STOREDRELATIONSOF - the stored documents whose child_id edge names an entity, in either database
            %
            % DOCS = STOREDRELATIONSOF(NDI_SESSION_OBJ, ENTITYID) is a cell of
            % document-property structs: every document of the session's own
            % database, and for a LINKED session opened through its dataset
            % of the dataset's, with a child_id edge to ENTITYID, each once
            % (its folder's copy first). The Stored check of
            % ndi.setup.V2.sessionParticipation in DATABASE_ADD, which keeps
            % the `participates in` ones to this session: a participation
            % stored under another id (one the v2 writer wrote) is found too
            % ([the participation check reads both databases], Jess Haley,
            % 2026-12-27). {} where the database is not a v2 one.
            docs = {};
            v2 = 'ndi.database.implementations.database.did2sqlite';
            dbs = {ndi_session_obj.database};
            if ndi_session_obj.linkedView()
                dbs{end+1} = ndi_session_obj.datasetDatabase;
            end
            seen = {};
            for k = 1:numel(dbs)
                if ~isa(dbs{k}, v2)
                    continue;
                end
                found = dbs{k}.db.search(did2.query('', 'depends_on', 'child_id', char(entityId)));
                for m = 1:numel(found)
                    p = found{m}.toStruct();
                    i = char(did2.document.idOf(p));
                    if ~any(strcmp(seen, i))
                        seen{end+1} = i; %#ok<AGROW>
                        docs{end+1} = p; %#ok<AGROW>
                    end
                end
            end
        end % storedRelationsOf()

        function db = homeDatabase(ndi_session_obj, idOrDoc)
            % HOMEDATABASE - the database that holds a document: where a write of it goes
            %
            % DB = HOMEDATABASE(NDI_SESSION_OBJ, ID_OR_DOC). ID_OR_DOC is an
            % id or an ndi.document. DB is this session's own database,
            % except for a LINKED session opened through its dataset
            % (DATASETDATABASE set) and a document that only the dataset's
            % database holds (the relation that links the session, a
            % relation the v2 writer wrote there): then the dataset's
            % database. A document neither holds (a new one) is at home in
            % the session's own database, as before.
            db = ndi_session_obj.database;
            if ndi_session_obj.inDatasetDatabase(idOrDoc)
                db = ndi_session_obj.datasetDatabase;
            end
        end % homeDatabase()

        function tf = inDatasetDatabase(ndi_session_obj, docs)
            % INDATASETDATABASE - which documents are at home in the dataset's database
            %
            % TF = INDATASETDATABASE(NDI_SESSION_OBJ, DOCS). DOCS is an id,
            % an ndi.document, or a cell of either. TF (a logical row, one
            % per entry) is true where the dataset's database
            % (DATASETDATABASE) holds the document and this session's own
            % database does not. All false for a session with no
            % DATASETDATABASE (any session but a LINKED one opened through
            % its dataset), or when either database is not a v2 one. Each
            % entry is two reads by key (did2sqlite/has).
            if ~iscell(docs)
                docs = {docs};
            end
            tf = false(1, numel(docs));
            own = ndi_session_obj.database;
            other = ndi_session_obj.datasetDatabase;
            v2 = 'ndi.database.implementations.database.did2sqlite';
            if isempty(other) || ~isa(other, v2) || ~isa(own, v2)
                return;
            end
            for k = 1:numel(docs)
                id = ndi.session.idOfInput(docs{k});
                tf(k) = ~isempty(id) && ~own.has(id) && other.has(id);
            end
        end % inDatasetDatabase()

        function docs = datasetMembersById(ndi_session_obj, docInput, found)
            % DATASETMEMBERSBYID - the documents named by id that are this session's members in the dataset's database
            %
            % DOCS = DATASETMEMBERSBYID(NDI_SESSION_OBJ, DOC_INPUT, FOUND):
            % of the ids in DOC_INPUT (DATABASE_RM's input: an id, an
            % ndi.document, or a cell of either) that no document in FOUND
            % (what DOCINPUT2DOCS found in this session's search) has, those
            % at home in the dataset's database (INDATASETDATABASE) whose
            % session index lists them as a member of this session, read from
            % there. {} for any session but a LINKED one opened through its
            % dataset. A document of the dataset's database that is not a
            % member of this session is not returned: a session removes only
            % its own.
            docs = {};
            if ~iscell(docInput)
                docInput = {docInput};
            end
            other = ndi_session_obj.datasetDatabase;
            if isempty(other) || ~isa(other, 'ndi.database.implementations.database.did2sqlite') ...
                    || ~ismethod(other.db, 'sessionsOf')
                return;
            end
            ids = {};
            for k = 1:numel(docInput)
                if ~isa(docInput{k}, 'ndi.document')
                    ids{end+1} = ndi.session.idOfInput(docInput{k}); %#ok<AGROW>
                end
            end
            have = cellfun(@(d) char(d.id()), found, 'UniformOutput', false);
            ids = setdiff(ids(~cellfun(@isempty, ids)), have, 'stable');
            if isempty(ids)
                return;
            end
            atHome = ndi_session_obj.inDatasetDatabase(ids);
            me = char(ndi_session_obj.id());
            for k = find(atHome)
                if any(strcmp(other.sessionsOf(ids{k}), me))
                    docs{end+1} = other.read(ids{k}); %#ok<AGROW>
                end
            end
        end % datasetMembersById()
    end

    methods (Access=protected)
        function db = versionedDatabase(ndi_session_obj, idOrDoc)
            % VERSIONEDDATABASE - the session's v2 database, which keeps versions
            %
            % DB = VERSIONEDDATABASE(NDI_SESSION_OBJ) is the session's own.
            % DB = VERSIONEDDATABASE(NDI_SESSION_OBJ, ID_OR_DOC) is the home
            % database of that document (HOMEDATABASE).
            db = ndi_session_obj.database;
            if nargin > 1
                db = ndi_session_obj.homeDatabase(idOrDoc);
            end
            if ~isa(db, 'ndi.database.implementations.database.did2sqlite')
                error('NDI:session:notVersioned', ...
                    ['Document versions are kept by a v2 session''s database ' ...
                     '(did-schema [documents are versioned]); this session''s is a %s.'], class(db));
            end
        end % versionedDatabase()

        function syncgraph = update_syncgraph_in_db(ndi_session_obj)
            % UPDATE_SYNCGRAPH_IN_DB - remove and re-install ndi.time.syncgraph methods in an ndi.database
            %
            % B = UPDATE_SYNCGRAPH_IN_DB(NDI_SESSION_OBJ)
            %
            % Removes the ndi.time.syncgraph document from the database in NDI_SESSION_OBJ and
            % adds a rebuilt one. Documents for SYNCRULEs that survive the update are left in
            % place; only the SYNCRULEs that are actually gone are removed, and only the
            % SYNCRULEs that are actually new are added. Useful for updating the SYNCGRAPH
            % when SYNCRULEs are added or removed.

            [syncgraph_doc,syncrule_doc] = ndi.time.syncgraph.load_all_syncgraph_docs(ndi_session_obj, ...
                ndi_session_obj.syncgraph.id());

            newsyncgraph = ndi.time.syncgraph(ndi_session_obj);
            for i=1:numel(ndi_session_obj.syncgraph.rules)
                newsyncgraph = newsyncgraph.addrule(ndi_session_obj.syncgraph.rules{i});
            end

            syncgraph = newsyncgraph;
            ndi_session_obj.syncgraph = syncgraph;

            newdocs = ndi_session_obj.syncgraph.newdocument(); % generate new documents

            % The syncgraph is a brand new object, so its document carries a brand new id and
            % can be deleted and rewritten freely. The syncrules are not: addrule stores the
            % rule object it is handed without cloning it, and ndi.time.syncrule/newdocument
            % uses that object's id. Deleting every syncrule document and re-adding documents
            % built from the surviving rules would therefore re-use ids that DID retires the
            % moment their documents leave the last branch, and the add would be refused.
            % So compare what is stored against what the rebuilt syncgraph holds, and touch
            % only the difference.

            ruleIds = cell(1,numel(ndi_session_obj.syncgraph.rules));
            for i=1:numel(ndi_session_obj.syncgraph.rules)
                ruleIds{i} = ndi_session_obj.syncgraph.rules{i}.id();
            end

            storedRuleIds = cell(1,numel(syncrule_doc));
            for i=1:numel(syncrule_doc)
                storedRuleIds{i} = syncrule_doc{i}.id();
            end

            staleRuleDocs = {}; % stored rules that the rebuilt syncgraph no longer has
            for i=1:numel(syncrule_doc)
                if ~any(strcmp(storedRuleIds{i},ruleIds))
                    staleRuleDocs{end+1} = syncrule_doc{i}; %#ok<AGROW>
                end
            end

            % newdocument() returns the syncgraph document first and then one document per
            % rule, each carrying that rule's id. A rule whose document is already stored
            % keeps it; its id is still referenced by the rebuilt syncgraph document.
            docsToAdd = newdocs(1);
            if ~ndi_session_obj.writesV2()
                for i=2:numel(newdocs)
                    if ~any(strcmp(newdocs{i}.id(),storedRuleIds))
                        docsToAdd{end+1} = newdocs{i}; %#ok<AGROW>
                    end
                end
            else
                % A record that names a `software` entity by `software_id`
                % (the clock alignment records a v2 database got until
                % did-schema [configuration shape removed], Jess Haley,
                % 2026-12-15; ndi.time.syncgraph/newdocument now writes v1
                % documents, which name none) keeps it: the software entity
                % of a rule whose record is already stored is not added.
                skip = storedRuleIds;
                for i=2:numel(newdocs)
                    if any(strcmp(newdocs{i}.id(),storedRuleIds))
                        skip = [skip, softwareIdsOf(newdocs(i))]; %#ok<AGROW>
                    end
                end
                for i=2:numel(newdocs)
                    if ~any(strcmp(newdocs{i}.id(),skip))
                        docsToAdd{end+1} = newdocs{i}; %#ok<AGROW>
                    end
                end
            end

            % Delete before adding: removing a stale syncrule document also removes whatever
            % depends on it, which would include the syncgraph document we are about to add.

            % In a v2 database the records going away name `software`
            % entities (the policy's and each stale rule's); each goes with
            % them unless another document still names it.
            goneSoftware = {};
            if ndi_session_obj.writesV2()
                gone = staleRuleDocs;
                if ~isempty(syncgraph_doc)
                    gone = [{syncgraph_doc}, gone];
                end
                goneSoftware = unique(softwareIdsOf(gone), 'stable');
            end

            if ~isempty(syncgraph_doc)
                ndi_session_obj.database_rm(syncgraph_doc);
            end
            if ~isempty(staleRuleDocs)
                ndi_session_obj.database_rm(staleRuleDocs);
            end
            for i=1:numel(goneSoftware)
                q = ndi.v2.idQuery('exact_string',goneSoftware{i},'');
                users = ndi_session_obj.database_search( ...
                    ndi.query('','depends_on','software_id',goneSoftware{i}));
                swDoc = ndi_session_obj.database_search(q);
                if isempty(users) && ~isempty(swDoc)
                    ndi_session_obj.database_rm(swDoc);
                end
            end

            ndi_session_obj.database_add(docsToAdd);
        end % update_syncgraph_in_db()

        function autoclose_listener_callback(ndi_session_obj, src, event)
            % AUTOCLOSE_LISTENER_CALLBACK - a callback function for auto-closing binary documents
            %
            % This function is called when a binary document object is destroyed.
            % It ensures that the binary document is closed and the listener is removed.
            %
            ndi_session_obj.database_closebinarydoc(src);
        end % autoclose_listener_callback()

    end % methods (Protected)

    methods (Static) % regular static methods
        function id = idOfInput(x)
            % IDOFINPUT - the document id of an ndi.document or an id ('' for anything else)
            if isa(x, 'ndi.document')
                id = char(x.id());
            elseif ischar(x) || (isstring(x) && isscalar(x))
                id = char(x);
            else
                id = '';
            end
        end % idOfInput()

        function docs = withOnce(docs, more)
            % WITHONCE - DOCS then the documents of MORE whose id DOCS does not hold
            docs = reshape(docs, 1, []);
            if isempty(more)
                return;
            end
            have = cellfun(@(d) char(d.id()), docs, 'UniformOutput', false);
            add = cellfun(@(d) char(d.id()), more, 'UniformOutput', false);
            docs = [docs, reshape(more(~ismember(add, have)), 1, [])];
        end % withOnce()

        function rows = rowsOnce(rows, more)
            % ROWSONCE - the struct rows ROWS then those of MORE whose doc_id ROWS does not hold
            %
            % ROWS and MORE are struct arrays with a doc_id field (the rows of
            % searchValues, searchJson, searchEdges or jsonById). Edge rows
            % (several per document) are kept for each document of MORE that
            % ROWS has no row of.
            if isempty(more)
                return;
            end
            if isempty(rows)
                rows = more;
                return;
            end
            keep = ~ismember({more.doc_id}, {rows.doc_id});
            rows = [reshape(rows, 1, []), reshape(more(keep), 1, [])];
        end % rowsOnce()

        function docs = searchIn(db, searchparameters, includeRetracted)
            % SEARCHIN - DB's search, with retracted documents when INCLUDERETRACTED
            %
            % DOCS = ndi.session.searchIn(DB, Q, INCLUDERETRACTED): DB.search(Q),
            % or, when INCLUDERETRACTED is true and DB is a v2 database
            % (did2sqlite), DB.searchIncludingRetracted(Q). Another database
            % keeps no retractions and is searched as usual.
            if includeRetracted && isa(db, 'ndi.database.implementations.database.did2sqlite')
                docs = db.searchIncludingRetracted(searchparameters);
            else
                docs = db.search(searchparameters);
            end
        end % searchIn()

        function doc = readIdIn(db, id, sid, anySession)
            % READIDIN - DATABASE_READ_ID's read in one v2 database (did2sqlite)
            %
            % DOC = ndi.session.readIdIn(DB, ID, SID, ANYSESSION): the
            % document of id ID in DB when it is in session SID (its stored
            % session, or where membership is stated the session index) or
            % ANYSESSION is true; [] otherwise.
            doc = [];
            try
                d = db.db.get(id);
            catch
                return;   % no document with that id
            end
            inSession = anySession || ...
                strcmp(char(did2.schema.cache.sessionIdOf(d.toStruct())), sid);
            if ~inSession && ndi.v2.sessionIsStated() && ismethod(db.db, 'sessionsOf')
                % by stated membership, as database_search finds it (a
                % flat v2 document stores no session id; a supporting
                % document belongs to every session that uses it); only
                % where membership is stated, so a schema that stores
                % the session reads exactly as before
                inSession = any(strcmp(db.db.sessionsOf(id), sid));
            end
            if inSession
                doc = ndi.database.internal.applyReadNormalization(d);
            end
        end % readIdIn()

        function tf = hasIdIn(db, id, sid)
            % HASIDIN - DATABASE_HAS_ID's read by key in one v2 database (did2sqlite)
            [found, stored] = db.db.sessionOfId(id);
            tf = found && strcmp(char(stored), sid);
            if found && ~tf && ndi.v2.sessionIsStated() && ismethod(db.db, 'sessionsOf')
                % by stated membership, as database_read_id checks it:
                % a flat v2 document stores no session id, so the
                % stored column alone answered false for every one
                tf = any(strcmp(db.db.sessionsOf(id), sid));
            end
        end % hasIdIn()

        function rows = jsonIdsIn(db, ids, paths, sid)
            % JSONIDSIN - DATABASE_READ_JSON_IDS's read in one v2 database (did2sqlite)
            rows = db.db.jsonById(ids, paths);
            if ~isempty(rows)
                keep = strcmp({rows.session_id}, sid);
                if ~all(keep) && ndi.v2.sessionIsStated() && ismethod(db.db, 'sessionMembers')
                    keep = keep | ismember({rows.doc_id}, db.sessionMembers(sid));
                end
                rows = rows(keep);
            end
        end % jsonIdsIn()

        function ids = edgeTargets(doc)
            % EDGETARGETS - the document ids every depends_on edge of DOC names
            %
            % IDS = ndi.session.edgeTargets(DOC), DOC an ndi.document: a
            % cellstr of the non-empty `value` (or `document_id`) of each
            % depends_on entry, in either layout.
            ids = {};
            p = doc.document_properties;
            if ~isfield(p, 'depends_on') || isempty(p.depends_on)
                return;
            end
            dep = p.depends_on;
            if isstruct(dep), dep = num2cell(dep); end
            for k = 1:numel(dep)
                e = dep{k};
                v = '';
                if isfield(e, 'document_id'), v = e.document_id;
                elseif isfield(e, 'value'), v = e.value;
                end
                if (ischar(v) || isstring(v)) && ~isempty(char(v))
                    ids{end+1} = char(v); %#ok<AGROW>
                end
            end
        end % edgeTargets()

        function docs = removalClosure(docs, rootIds)
            % REMOVALCLOSURE - the dependents that still depend on something removed
            %
            % DOCS = ndi.session.removalClosure(DOCS, ROOTIDS), DOCS a cell
            % of ndi.documents (candidate dependents), ROOTIDS a cellstr of
            % the ids being removed: the documents of DOCS with a depends_on
            % edge (ndi.session.edgeTargets) to an id in ROOTIDS or to
            % another returned document, iterated to a fixed point; order
            % kept. A candidate reached only through a document that is not
            % removed (a dependent kept because it is also in another
            % session) is dropped, so it is not removed with nothing it
            % names removed.
            if isempty(docs)
                return;
            end
            removed = cellstr(rootIds);
            removed = reshape(removed, 1, []);
            take = false(1, numel(docs));
            targets = cell(1, numel(docs));
            for i = 1:numel(docs)
                targets{i} = ndi.session.edgeTargets(docs{i});
            end
            changed = true;
            while changed
                changed = false;
                for i = 1:numel(docs)
                    if ~take(i) && any(ismember(targets{i}, removed))
                        take(i) = true;
                        removed{end+1} = docs{i}.id(); %#ok<AGROW>
                        changed = true;
                    end
                end
            end
            docs = docs(take);
        end % removalClosure()

        function S = statedDocuments(documents, sessionIds)
            % STATEDDOCUMENTS - which documents carry no session id because membership is stated
            %
            % S = ndi.session.statedDocuments(DOCUMENTS, SESSIONIDS): a
            % logical array, true for each ndi.document of the cell array
            % DOCUMENTS that is a did_v2 document with no session id (its
            % entry of the cellstr SESSIONIDS is empty, or it stores none) on a schema where
            % membership is stated (ndi.v2.sessionIsStated). All false on
            % any other schema, so nothing changes there.
            % A v2 document that STORES no session id (ndi.v2.storedSessionId)
            % counts even when its session_id reads non-empty: a session or
            % dataset entity (a reference Data Set among them) reads its own
            % id there (ndi.v2.sessionIdOf), which is not a stored session.
            S = false(size(documents));
            if ~ndi.v2.sessionIsStated()
                return;
            end
            for k = 1:numel(documents)
                p = documents{k}.document_properties;
                S(k) = did2.schema.isV2Stamp(p) && ...
                    (isempty(sessionIds{k}) || isempty(ndi.v2.storedSessionId(p)));
            end
        end % statedDocuments()

        function tf = membershipQueryKnown()
            % MEMBERSHIPQUERYKNOWN - true when DID-matlab's did2.query knows
            % `member_of_session` (DID-matlab #618 and later); read once per
            % MATLAB session. A DID-matlab without it keeps database_search on
            % base.session_id.
            persistent known
            if isempty(known)
                try
                    did2.query('', 'member_of_session', 'probe');
                    known = true;
                catch
                    known = false;
                end
            end
            tf = known;
        end % membershipQueryKnown()


        function doc_list = docinput2docs(ndi_session_obj, doc_input)
            % DOCINPUT2DOCS - convert an array of ndi.documents or doc_ids to documents
            %
            % [DOC_LIST,B,ERRMSG] = DOCINPUT2DOCS(NDI_SESSION_OBJ, DOC_INPUT)
            %
            % Given an input DOC_INPUT that specifies ndi.document objects,
            % return the list of ndi.document objects.
            %
            % DOC_INPUT can be a single document id (character array), or a single
            % ndi.document, or a cell array of document ids or a cell array of ndi.documents,
            % or a mixed cell array of ndi.document objects and ids.
            %
            % If all documents are found, then B is 1 and ERRMSG is ''. If a document ID
            % does not exist in the database, then one occurrence is noted in ERRMSG and B is 0.
            %
            doc_list = {};
            b = 1;

            if ~iscell(doc_input)
                doc_input = {doc_input};
            end
            q = [];
            for i=1:numel(doc_input)
                if ~isa(doc_input{i},'ndi.document')
                    if isempty(q)
                        q = ndi.v2.idQuery('exact_string',doc_input{i});
                    else
                        q = q | ndi.v2.idQuery('exact_string',doc_input{i});
                    end
                end
            end
            docs_to_fetch = {};
            if ~isempty(q)
                docs_to_fetch = ndi_session_obj.database_search(q);
            end
            include = [];
            for i=1:numel(doc_input)
                if isa(doc_input{i},'ndi.document')
                    doc_list{i} = doc_input{i};
                else
                    doc_list{i} = [];
                    for k=1:numel(docs_to_fetch)
                        if strcmp(ndi.document.idOf(docs_to_fetch{k}.document_properties),...
                                doc_input{i})
                            doc_list{i} = docs_to_fetch{k};
                            break;
                        end
                    end
                end
                if ~isa(doc_list{i},'ndi.document')
                    b = 0;
                    errmsg = ['Unable to locate document ' doc_input{i} '.'];
                else
                    include(end+1) = i;
                end
            end
            doc_list = doc_list(include);
        end %docinput2docs()

        function [b,errmsg] = all_docs_in_session(docs, session_id)
            % ALL_DOCS_IN_SESSION - determines if a set of ndi documents are in a session
            %
            % [B,ERRMSG] = ALL_DOCS_IN_SESSION(DOCS, SESSION_ID)
            %
            % B is 1 if the base.session_id field of all ndi.document objects in the cell
            % array DOCS match session_id. If so, ERRMSG is empty. Otherwise, ERRMSG lists
            % the documents that are not in the session.
            %
            b = zeros(numel(docs),1);
            errmsg = ['The following documents are not in session_id ' session_id ': '];
            for i=1:numel(docs)
                session_id_here = docs{i}.session_id();
                b(i) = strcmp(session_id,session_id_here);
                if ~b(i)
                    errmsg = cat(2,errmsg,[session_id_here ', ']);
                end
            end
            if any(b)
                errmsg = errmsg(1:end-2); % trim last ', '
                errmsg(end+1) = '.';
                b = 1; % make it a scalar
            else
                b = 0; % make it a scalar
            end

        end % all_docs_in_session

        function b = isMatchAllRegexp(value)
            % ISMATCHALLREGEXP - does a regular expression match every string?
            %
            % B = ndi.session.isMatchAllRegexp(VALUE)
            %
            % Returns true if VALUE is one of the regular expressions commonly used
            % to mean "any value": '(.*)', '.*', optionally anchored with '^' and/or
            % '$'. Returns false for anything else, including non-text values.
            % Used by DAQSYSTEM_LOAD to drop a 'name' search that would match every
            % daqsystem.
            %
            b = false;
            if ~(ischar(value) || (isstring(value) && isscalar(value)))
                return;
            end
            v = char(value);
            if startsWith(v,'^')
                v = v(2:end);
            end
            if endsWith(v,'$')
                v = v(1:end-1);
            end
            b = any(strcmp(v, {'(.*)', '.*'}));
        end % isMatchAllRegexp

    end % methods Static

end % classdef

function f = probeFields(doc, S)
% PROBEFIELDS - name, reference, type and subject_id of a probe document
%
% A v1 `element` holds them in its block and its `subject_id` edge; a v2
% probe entity has them rebuilt by ndi.vintage.elementFields.
p = doc.document_properties;
if isfield(p, 'element') && isstruct(p.element)
    f = struct('name', char(p.element.name), 'reference', p.element.reference, ...
        'type', char(p.element.type), ...
        'subject_id', char(doc.dependency_value('subject_id', 'ErrorIfNotFound', 0)), ...
        'ndi_element_class', char(p.element.ndi_element_class), 'vintage', 'v1');
else
    e = ndi.vintage.elementFields(doc, S);
    f = struct('name', char(e.name), 'reference', e.reference, 'type', char(e.type), ...
        'subject_id', char(e.subject_id), 'ndi_element_class', char(e.ndi_element_class), ...
        'vintage', 'V_eta');
end
end % probeFields()

function ids = softwareIdsOf(docs)
% SOFTWAREIDSOF - the `software_id` each of DOCS (a cell of ndi.document) names
%
% A document that names none (every v1 document) contributes nothing.
ids = {};
for i = 1:numel(docs)
    v = docs{i}.dependency_value('software_id', 'ErrorIfNotFound', 0);
    if ~isempty(v)
        ids{end+1} = char(v); %#ok<AGROW>
    end
end
end % softwareIdsOf()
