classdef did2sqlite < ndi.database
    % did2sqlite - an ndi.database backed by a did2 SQLite document store.
    %
    %   THE PROBLEM THIS EXISTS FOR
    %   ---------------------------
    %   `ndi.migrate.local` writes its output with `did2.database.sqlitedb`.
    %   `ndi.session.dir` opens a database with
    %   `ndi.database.implementations.database.didsqlite`, which wraps the
    %   LEGACY `did.implementations.sqlitedb`. Those are two different
    %   on-disk formats, not two names for one thing, so opening a migrated
    %   session through NDI failed before it read a single document:
    %
    %       Error ID: 'DID:SQLITEDB:OPEN'
    %         Error opening .../did-sqlite.sqlite as a DID SQLite database:
    %         "branches" table not found in database
    %         did.implementations.sqlitedb/open_db (line 832)
    %         <- ndi.database.implementations.database.didsqlite (line 25)
    %         <- ndi.database.fun.opendatabase (line 44)
    %         <- ndi.session.dir (line 101)
    %
    %   The legacy backend is BRANCH-VERSIONED (tables `branches`,
    %   `docs`, ...); the did2 backend is a flat document store (tables
    %   `documents`, `superclasses`, `depends_on`, `queryable_array_elem`,
    %   `meta`) and contains no notion of a branch anywhere. So the fix is
    %   not a missing table in the migrator's output -- it is this class:
    %   an ndi.database that speaks did2.
    %
    %   WHAT IS AND IS NOT IMPLEMENTED
    %   ------------------------------
    %   Document add / read / remove / search / alldocids are implemented by
    %   delegating to did2.database.sqlitedb.
    %
    %   BINARY (file) documents: a file the document INGESTED is read from
    %   the database's file store, <.ndi>/files/<uid> (did2.database.sqlitedb
    %   hasFile, DID-matlab #215: the same layout as the legacy backend, so
    %   file_directory is unchanged). A file the document records BY
    %   LOCATION without ingesting it (files.file_info.locations, ingest 0;
    %   ndi.database.fun.externalFileLocation) is read where it is. Anything
    %   else errors rather than returning something: an empty answer would
    %   make a dataset with attached files read as a dataset with none, the
    %   hollow-document failure this project has paid for repeatedly. With a
    %   DID-matlab whose did2 database has no file store yet, only the
    %   by-location path exists.
    %
    %   V1 DOCUMENTS WRITTEN INTO THIS DATABASE (Decided by Jess Haley,
    %   2026-10-29 [v1 writes into a V2 session]): a v1-template document
    %   NDI writes here (no document_class.schema_version) is checked
    %   against NDI's own v1 template and stamped 'did_v1', as a carried
    %   document is; v2 documents are validated as v2. See do_add and
    %   ndi.database.internal.stampV1Write. The end state is that every NDI
    %   writer writes v2 documents.
    %
    %   See also: ndi.database, did2.database.sqlitedb,
    %             ndi.database.implementations.database.didsqlite,
    %             ndi.database.fun.databasehierarchyinit.

    properties
        db        % did2.database.sqlitedb
    end

    properties (SetAccess = protected, GetAccess = public)
        database_filename (1,:) char = ''   % the file this object opened
    end

    methods

        function obj = did2sqlite(varargin)
            % did2sqlite - make a new ndi.database.implementations.database.did2sqlite
            %
            % OBJ = ndi.database.implementations.database.did2sqlite(...
            %     PATH, SESSION_UNIQUE_REFERENCE, COMMAND, FILENAME)
            %
            % COMMAND is 'load' or 'new'. FILENAME, when given, is the full
            % path of the did2 sqlite file; when omitted the default name
            % (see DEFAULTFILENAME, and FILEIN for the earlier
            % name) inside PATH is used.
            %
            % UNLIKE `didsqlite`, THE FILENAME IS NOT HARD-CODED. didsqlite
            % ignores the FILENAME it is handed and always opens
            % `did-sqlite.sqlite`, which is why a migrated database could
            % not be opened even once this class existed: nothing was able
            % to tell NDI which file to open. `ndi.database.fun.opendatabase`
            % passes the file it matched, and this constructor uses it.
            obj = obj@ndi.database(varargin{:});

            fname = '';
            if numel(varargin) > 3
                fname = char(varargin{4});
            end
            if isempty(fname)
                fname = ndi.database.implementations.database.did2sqlite.FILEIN(obj.path);
            end
            obj.database_filename = fname;

            obj.db = did2.database.sqlitedb(fname);

            if ~isfolder(obj.file_directory())
                mkdir(obj.file_directory());
            end
        end % did2sqlite()

    end

    methods % public

        function docids = alldocids(obj)
            % ALLDOCIDS - return all document ids in the database
            %
            % DOCIDS = ALLDOCIDS(OBJ)
            %
            % Returns a cell array of strings. Empty if there are no
            % documents.
            docids = obj.db.allIds();
        end % alldocids()

        function tf = has(obj, idOrDoc)
            % HAS - is a document with this id stored in this database?
            %
            % TF = HAS(OBJ, ID_OR_DOC). ID_OR_DOC is an id or an
            % ndi.document. Read by the documents table's key
            % (did2.database.sqlitedb/has), whatever the document's session:
            % what ndi.session/homeDatabase asks to find the one database
            % that holds a document (did-schema
            % did_v2_go_forward_class_audit.md, Decided by Jess Haley,
            % 2026-12-26 [linked-session search follows home-database
            % writes]; VH-Lab/NDI-matlab#1477).
            id = obj.idOf(idOrDoc);
            tf = ~isempty(id) && obj.db.has(id);
        end % has()

        % ---- the session index ------------------------------------------
        %
        % did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by
        % Jess Haley: 2026-11-30 [session membership is stated, not stored];
        % 2026-12-01 [session membership is its own table], [a relation's
        % sessions]; 2026-12-02 [the session index is updated
        % incrementally]; 2026-12-03 [the session index has a batch remove],
        % [the session index rebuilds past 1% of an add], [a batch remove
        % rebuilds past 1% or 200 documents]. Waltham-Data-Science/did-schema#414.
        %
        % The index is the table `session_membership (session_id,
        % document_id, via)` that DID-matlab's did2.database.sqlitedb keeps
        % on add and remove (incrementally, or by one rebuild past the
        % decided thresholds) and rebuilds from the stated links. NDI does
        % not keep a second copy: these methods read it, or ask DID to
        % rebuild or check it, through the open did2 database. Each errors
        % with NDI:did2sqlite:noSessionIndex on a DID-matlab without it.

        function sids = sessionsOf(obj, idOrDoc)
            % SESSIONSOF - the sessions a document is a member of (sorted cellstr)
            %
            % SIDS = SESSIONSOF(OBJ, ID_OR_DOC). ID_OR_DOC is an id or an
            % ndi.document. {} when it is a member of none.
            obj.requireSessionIndex('sessionsOf');
            if isa(idOrDoc, 'ndi.document')
                idOrDoc = idOrDoc.id();
            end
            sids = obj.db.sessionsOf(char(idOrDoc));
        end % sessionsOf()

        function ids = sessionMembers(obj, sessionId)
            % SESSIONMEMBERS - the ids of the documents that are members of a session (sorted cellstr)
            obj.requireSessionIndex('sessionMembers');
            ids = obj.db.sessionMembers(char(sessionId));
        end % sessionMembers()

        function ids = unitsOf(obj, idOrDoc)
            % UNITSOF - every study, session and epoch a document is in (sorted cellstr)
            %
            % IDS = UNITSOF(OBJ, ID_OR_DOC): its sessions, its direct
            % epochs and studies and, upward, every study a session or an
            % epoch among them is part of, computed by DID-matlab's
            % did2.database.sqlitedb/unitsOf, never stored (did-schema
            % did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-22 [time
            % places statements, participation places entities]; the cache
            % is VH-Lab/DID-matlab#727). Errors with
            % NDI:did2sqlite:noUnitIndex on a DID-matlab without it.
            obj.requireUnitIndex('unitsOf');
            ids = obj.db.unitsOf(obj.idOf(idOrDoc));
        end % unitsOf()

        function ids = unitMembers(obj, unitId)
            % UNITMEMBERS - the ids of the documents in a study, a session or an epoch (sorted cellstr)
            %
            % IDS = UNITMEMBERS(OBJ, UNIT_ID): the filter a dataset-wide read
            % applies for that unit ([NDI reads by dataset, with units as
            % filters], Jess Haley, 2026-12-22), from DID-matlab's
            % did2.database.sqlitedb/unitMembers: for a session its members
            % (sessionMembers), for an epoch the documents placed in it (not
            % every document of its session), for a study its direct members
            % and every member of a session or an epoch that is part of it.
            obj.requireUnitIndex('unitMembers');
            ids = obj.db.unitMembers(char(unitId));
        end % unitMembers()

        function tf = hasUnitIndex(obj)
            % HASUNITINDEX - does the open did2 database keep the epoch and study cache?
            tf = ismethod(obj.db, 'unitMembers') && ismethod(obj.db, 'unitsOf');
        end % hasUnitIndex()

        function requireUnitIndex(obj, what)
            % REQUIREUNITINDEX - error unless the open did2 database keeps the epoch and study cache
            % (DID-matlab's sqlitedb with unitMembers and unitsOf,
            % VH-Lab/DID-matlab#727); WHAT names what was asked for. Public:
            % ndi.dataset/filteredSearch checks every database it reads
            if ~obj.hasUnitIndex()
                error('NDI:did2sqlite:noUnitIndex', ...
                    ['%s needs the epoch and study membership cache of did2.database.sqlitedb ' ...
                     '(DID-matlab V2, VH-Lab/DID-matlab#727); this DID-matlab has none.'], what);
            end
        end % requireUnitIndex

        function rows = sessionMembership(obj)
            % SESSIONMEMBERSHIP - every (session_id, document_id, via) row of the session index
            obj.requireSessionIndex('sessionMembership');
            rows = obj.db.sessionMembership();
        end % sessionMembership()

        function mode = sessionMembershipMode(obj)
            % SESSIONMEMBERSHIPMODE - what the index is built from: 'session_id' or 'stated'
            obj.requireSessionIndex('sessionMembershipMode');
            mode = obj.db.sessionMembershipMode();
        end % sessionMembershipMode()

        function report = rebuildSessionMembership(obj)
            % REBUILDSESSIONMEMBERSHIP - rebuild the session index from the documents (repair)
            %
            % REPORT is did2.database.sqlitedb/rebuildSessionMembership's
            % report, the denominator (documents) first.
            obj.requireSessionIndex('rebuildSessionMembership');
            report = obj.db.rebuildSessionMembership();
        end % rebuildSessionMembership()

        function report = verifySessionMembership(obj, varargin)
            % VERIFYSESSIONMEMBERSHIP - REPORT ONLY: the stored index against a full rebuild
            %
            % REPORT = VERIFYSESSIONMEMBERSHIP(OBJ, 'Quiet', TF) writes
            % nothing; see did2.database.sqlitedb/verifySessionMembership.
            obj.requireSessionIndex('verifySessionMembership');
            report = obj.db.verifySessionMembership(varargin{:});
        end % verifySessionMembership()

        % ---- versions -----------------------------------------------------
        %
        % did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
        % 2026-12-18 [documents are versioned]; Waltham-Data-Science/did-schema#420.
        % A document's id is its stable identity and every write is an
        % immutable version, kept by DID-matlab's did2.database.sqlitedb.
        % These forward to it (see its VERSIONS help); a document comes back
        % as an ndi.document, read as do_read reads one. Each errors with
        % NDI:did2sqlite:noVersions on a DID-matlab without versions.

        function v = currentVersion(obj, idOrDoc)
            % CURRENTVERSION - the version number of a stored document
            obj.requireVersions('currentVersion');
            v = obj.db.currentVersion(obj.idOf(idOrDoc));
        end % currentVersion()

        function doc = update(obj, ndi_document_obj, varargin)
            % UPDATE - write a new version of a stored document
            %
            % DOC = UPDATE(OBJ, NDI_DOCUMENT_OBJ, 'BasedOn', N, 'Reason', TEXT, ...)
            % stores the document as version N+1 of its id; refused unless N
            % is the current version. 'By', 'Validate' as
            % did2.database.sqlitedb/update. DOC is the stored version.
            obj.requireVersions('update');
            docs = ndi.database.implementations.database.did2sqlite.toDid2Documents(ndi_document_obj);
            doc = ndi.database.internal.applyReadNormalization(obj.db.update(docs{1}, varargin{:}));
        end % update()

        function doc = retract(obj, idOrDoc, varargin)
            % RETRACT - withdraw a document with a reason (a new version, not a delete)
            %
            % DOC = RETRACT(OBJ, ID, 'BasedOn', N, 'Reason', TEXT, ...)
            obj.requireVersions('retract');
            doc = ndi.database.internal.applyReadNormalization( ...
                obj.db.retract(obj.idOf(idOrDoc), varargin{:}));
        end % retract()

        function docs = searchIncludingRetracted(obj, searchparams)
            % SEARCHINCLUDINGRETRACTED - SEARCH, retracted documents included
            %
            % DOCS = SEARCHINCLUDINGRETRACTED(OBJ, SEARCHPARAMS) is what
            % SEARCH returns, plus the matching documents that are
            % retracted, each with its `retracted` true and its reason in
            % `version_reason`. A plain search leaves them out ([v2 writer
            % design], Jess Haley, 2026-12-18: "retracted documents are
            % hidden from searches by default, shown with their reason when
            % a link reaches one"); this is the read a link follows
            % (ndi.v2.getDocument, ndi.v2.getDocuments). On a DID-matlab
            % whose database keeps no versions nothing is retracted, and
            % the answer is SEARCH's.
            if ~ismethod(obj.db, 'update')
                docs = obj.search(searchparams);
                return;
            end
            docs = obj.normalizedSearch(searchparams, {'IncludeRetracted', true});
        end % searchIncludingRetracted()

        function rows = history(obj, idOrDoc)
            % HISTORY - every kept version of a document (struct array, oldest first)
            obj.requireVersions('history');
            rows = obj.db.history(obj.idOf(idOrDoc));
        end % history()

        function doc = readVersion(obj, idOrDoc, version)
            % READVERSION - a document as it was at VERSION (an ndi.document)
            obj.requireVersions('readVersion');
            doc = ndi.database.internal.applyReadNormalization( ...
                obj.db.getAt(obj.idOf(idOrDoc), version));
        end % readVersion()

        function report = createRelease(obj, name, varargin)
            % CREATERELEASE - freeze the current (id, version) list under NAME ('Note', TEXT)
            obj.requireVersions('createRelease');
            report = obj.db.createRelease(name, varargin{:});
        end % createRelease()

        function rows = releases(obj)
            % RELEASES - every release: name, created_at, note, documents
            obj.requireVersions('releases');
            rows = obj.db.releases();
        end % releases()

        function doc = readAsOf(obj, release, idOrDoc)
            % READASOF - a document as the release RELEASE lists it (an ndi.document)
            obj.requireVersions('readAsOf');
            doc = ndi.database.internal.applyReadNormalization( ...
                obj.db.getAsOf(release, obj.idOf(idOrDoc)));
        end % readAsOf()

        function report = changesSince(obj, release)
            % CHANGESSINCE - REPORT ONLY: what changed since the release RELEASE
            obj.requireVersions('changesSince');
            report = obj.db.changesSince(release);
        end % changesSince()

    end

    methods (Static)

        function name = DEFAULTFILENAME()
            % DEFAULTFILENAME - the did2 database file name inside a session's .ndi directory
            %
            % 'did_v2.sqlite' ([V2 database file renamed], Decided by Jess
            % Haley, 2026-11-01, did-schema did_v2_go_forward_class_audit.md):
            % the name every writer uses (`ndi.migrate.local`,
            % `ndi.setup.V2.createSession`, `ndi.setup.V2.createDataset`).
            % A database written before that decision is named
            % LEGACYFILENAME ('V_eta.sqlite') and is still opened: see
            % FILEIN and ndi.database.fun.databasehierarchyinit.
            %
            % It is a fixed name rather than a search because the search
            % cannot be widened to any `*.sqlite`: `opendatabase` globs
            % `['*' extension]` and ERRORS on more than one match, and every
            % session already contains `did-sqlite.sqlite`.
            %
            % Stated ONCE, here, so "what file does NDI look for" is
            % greppable rather than spread across a hierarchy entry and a
            % constructor default.
            name = 'did_v2.sqlite';
        end % DEFAULTFILENAME()

        function name = LEGACYFILENAME()
            % LEGACYFILENAME - the did2 database file name used before 2026-11-01
            %
            % 'V_eta.sqlite', the schema set's earlier name. NDI still OPENS
            % a database of this name ([V2 database file renamed]); nothing
            % writes a new one.
            name = 'V_eta.sqlite';
        end % LEGACYFILENAME()

        function f = FILEIN(ndiDir)
            % FILEIN - the did2 database file to open in an .ndi directory
            %
            % F = FILEIN(NDIDIR) is NDIDIR/did_v2.sqlite when that file
            % exists, else NDIDIR/V_eta.sqlite when THAT exists (a database
            % written before [V2 database file renamed]), else
            % NDIDIR/did_v2.sqlite (the name a new database gets).
            f = fullfile(ndiDir, ...
                ndi.database.implementations.database.did2sqlite.DEFAULTFILENAME());
            if ~isfile(f)
                old = fullfile(ndiDir, ...
                    ndi.database.implementations.database.did2sqlite.LEGACYFILENAME());
                if isfile(old)
                    f = old;
                end
            end
        end % FILEIN()

        function q2 = toDid2Query(q)
            % TODID2QUERY - convert an ndi.query / did.query to a did2.query
            %
            % Q2 = TODID2QUERY(Q)
            %
            % BOTH query classes carry a `searchstructure` struct array with
            % the SAME four fields -- field, operation, param1, param2 --
            % so the conversion is structural rather than a re-implementation
            % of the query language. Two implementations of "what does this
            % query mean" that disagree is worse than one that is missing.
            %
            % EACH TERM IS REBUILT THROUGH `did2.query.searchstruct` RATHER
            % THAN COPIED ACROSS, and the reason is validation, not
            % tidiness. `did2.query`'s struct-array constructor branch runs
            % only `validateSearchstructFields`, which checks that the four
            % FIELD NAMES are present and says nothing about the operator;
            % `mustBeKnownOp` is applied by `searchstruct`'s own arguments
            % block and is private, so it cannot be called from here.
            % Handing the terms back through `searchstruct` therefore reuses
            % did2's operator list instead of this file keeping a second
            % copy of it -- an operator did2 does not implement is refused
            % at conversion, naming itself, instead of surviving into a
            % search that quietly matches nothing.
            if isa(q, 'did2.query')
                q2 = q;
                return;
            end
            if ~isa(q, 'did.query')
                error('NDI:did2sqlite:badQuery', ...
                    ['ndi.database.implementations.database.did2sqlite ' ...
                     'needs an ndi.query, did.query or did2.query (got "%s").'], ...
                    class(q));
            end

            ss = [];
            D = 'ndi.database.implementations.database.did2sqlite';
            for i = 1:numel(q)
                sHere = q(i).searchstructure;
                for j = 1:numel(sHere)
                    try
                        p1 = sHere(j).param1;
                        p2 = sHere(j).param2;
                        op = char(sHere(j).operation);
                        if strcmp(op, 'or')
                            % each branch is a searchstructure array: convert it
                            % the same way (a nested query may sit inside)
                            p1 = feval([D '.toDid2Query'], did.query(p1)).searchstructure;
                            p2 = feval([D '.toDid2Query'], did.query(p2)).searchstructure;
                        elseif any(strcmp(op, {'depends_on', '~depends_on'})) && isa(p2, 'did.query')
                            % the edge's target is itself a query (did2 resolves it)
                            p2 = feval([D '.toDid2Query'], p2);
                        end
                        term = did2.query.searchstruct(sHere(j).field, ...
                            sHere(j).operation, p1, p2);
                    catch ME
                        error('NDI:did2sqlite:unsupportedOperation', ...
                            ['This database is backed by did2, which will ' ...
                             'not accept the query term operation="%s" on ' ...
                             'field "%s" (%s). The query is refused rather ' ...
                             'than run with that term dropped.'], ...
                            char(sHere(j).operation), char(sHere(j).field), ...
                            ME.message);
                    end
                    ss = [ss; term]; %#ok<AGROW>
                end
            end
            if isempty(ss)
                q2 = did2.query.all();
                return;
            end
            q2 = did2.query(ss);
        end % toDid2Query()

    end

    methods (Access=protected)

        function requireVersions(obj, what)
            % the open did2 database keeps versions (DID-matlab's sqlitedb
            % with update), or an error naming what was asked for
            if ~ismethod(obj.db, 'update')
                error('NDI:did2sqlite:noVersions', ...
                    ['%s needs the versions of did2.database.sqlitedb (DID-matlab V2, ' ...
                     'did-schema #420); this DID-matlab has none.'], what);
            end
        end % requireVersions

        function id = idOf(~, idOrDoc)
            % an id, from an id or an ndi.document
            if isa(idOrDoc, 'ndi.document')
                id = char(idOrDoc.id());
            else
                id = char(idOrDoc);
            end
        end % idOf

        function requireSessionIndex(obj, what)
            % the open did2 database keeps the session index
            % (DID-matlab's sqlitedb with sessionMembers), or an error
            % naming what was asked for
            if ~ismethod(obj.db, 'sessionMembers')
                error('NDI:did2sqlite:noSessionIndex', ...
                    ['%s needs the session index of did2.database.sqlitedb ' ...
                     '(DID-matlab V2, did-schema #414); this DID-matlab has none.'], what);
            end
        end % requireSessionIndex

        function [hCleanup, filename] = do_open_database(obj)
            % DO_OPEN_DATABASE - report the open connection
            %
            % `did2.database.sqlitedb` opens in its constructor and stays
            % open for the object's lifetime; it has no open() that hands
            % back a cleanup handle the way the legacy backend does. So
            % there is nothing for the caller to release, and hCleanup is
            % empty ON PURPOSE rather than by omission.
            hCleanup = [];
            filename = obj.database_filename;
        end

        function obj = do_add(obj, ndi_document_obj, add_parameters) %#ok<INUSD>
            docs = ndi.database.implementations.database.did2sqlite.toDid2Documents( ...
                ndi_document_obj);
            % A v1-template document (unstamped: one of NDI's v1 writers
            % built it) is checked against NDI's v1 template for its class
            % and stamped 'did_v1', so did2 stores it as a v1 document
            % instead of validating it against the V_eta class of the same
            % name. A stamped document (v2, or already did_v1) is unchanged
            % and validated as before. Every document is checked before any
            % is added. Decided by Jess Haley, 2026-10-29 [v1 writes into a
            % V2 session] (did-schema V_eta_go_forward_class_audit.md); see
            % ndi.database.internal.stampV1Write.
            for i = 1:numel(docs)
                docs{i} = ndi.database.internal.stampV1Write(docs{i});
            end
            obj.db.add(docs);
        end % do_add

        function [ndi_document_obj] = do_read(obj, ndi_document_id)
            raw = obj.db.get(ndi_document_id);
            % Route the stored body through the same read normaliser every
            % other backend uses, so callers above the ndi.database
            % abstraction only ever see ndi.document objects. It accepts a
            % did2.document, and a V_eta body is read as V_eta (its class
            % blocks padded, nothing converted).
            if iscell(raw)
                ndi_document_obj = cell(size(raw));
                for i = 1:numel(raw)
                    ndi_document_obj{i} = ...
                        ndi.database.internal.applyReadNormalization(raw{i});
                end
            else
                ndi_document_obj = ...
                    ndi.database.internal.applyReadNormalization(raw);
            end
        end % do_read

        function obj = do_remove(obj, ndi_document_id, options)
            % OnMissing, as ndi.database/remove passes it on every call (the
            % same option didsqlite takes): 'ignore' (NDI's default) removes
            % nothing for an id that is not stored, 'warn' warns, 'error'
            % raises NDI:did2sqlite:missingDocument.
            arguments
                obj
                ndi_document_id
                options.OnMissing {mustBeMember(options.OnMissing,{'ignore','warn','error'})} = 'ignore'
            end
            if ~obj.db.has(ndi_document_id)
                switch options.OnMissing
                    case 'error'
                        error('NDI:did2sqlite:missingDocument', ...
                            'No document with id %s is stored in %s.', ...
                            char(ndi_document_id), obj.database_filename);
                    case 'warn'
                        warning('NDI:did2sqlite:missingDocument', ...
                            'No document with id %s is stored in %s.', ...
                            char(ndi_document_id), obj.database_filename);
                end
                return;
            end
            obj.db.remove(ndi_document_id);
        end % do_remove

        function do_remove_batch(obj, ndi_document_ids, options)
            % DO_REMOVE_BATCH - remove a list of ids as ONE did2 batch
            %
            % The ids not stored are handled by OnMissing first, exactly as
            % DO_REMOVE handles one ('ignore' skips it, 'warn' warns,
            % 'error' raises NDI:did2sqlite:missingDocument before anything
            % is removed). The stored ids are then removed with a single
            % did2.database.sqlitedb/remove call: one transaction, all or
            % none, and one session-index upkeep at the end of the batch,
            % which rebuilds the index once when the batch removes more than
            % min(1% of the database, 200) documents and updates it
            % incrementally otherwise (did-schema #414; Decided by Jess
            % Haley, 2026-12-03 [the session index has a batch remove], [a
            % batch remove rebuilds past 1% or 200 documents]; built in
            % DID-matlab's sqlitedb). Before this, ndi.database/remove
            % removed a list one id at a time, so every document paid the
            % per-document upkeep and the decided batch rule never applied.
            arguments
                obj
                ndi_document_ids cell
                options.OnMissing {mustBeMember(options.OnMissing,{'ignore','warn','error'})} = 'ignore'
            end
            ids = cellfun(@char, reshape(ndi_document_ids, 1, []), 'UniformOutput', false);
            ids = unique(ids(~cellfun(@isempty, ids)), 'stable');
            present = true(1, numel(ids));
            for k = 1:numel(ids)
                present(k) = obj.db.has(ids{k});
            end
            missing = ids(~present);
            if ~isempty(missing)
                switch options.OnMissing
                    case 'error'
                        error('NDI:did2sqlite:missingDocument', ...
                            'No document with id %s is stored in %s.', ...
                            missing{1}, obj.database_filename);
                    case 'warn'
                        for k = 1:numel(missing)
                            warning('NDI:did2sqlite:missingDocument', ...
                                'No document with id %s is stored in %s.', ...
                                missing{k}, obj.database_filename);
                        end
                end
            end
            if any(present)
                obj.db.remove(ids(present));
            end
        end % do_remove_batch

        function [ndi_document_objs] = do_search(obj, searchoptions, searchparams) %#ok<INUSL>
            % retracted documents are left out (did2.database.sqlitedb/search);
            % SEARCHINCLUDINGRETRACTED is the read that keeps them
            ndi_document_objs = obj.normalizedSearch(searchparams, {});
        end % do_search()

        function ndi_document_objs = normalizedSearch(obj, searchparams, did2Options)
            % the did2 search with DID2OPTIONS (name/value pairs for
            % did2.database.sqlitedb/search), each match normalised
            q2 = ndi.database.implementations.database.did2sqlite.toDid2Query( ...
                searchparams);
            % The search already decodes every matching document; each is
            % normalised from there rather than fetched and decoded a second
            % time by id (do_read), which cost a query and a decode per
            % document (8 s of 51 s profiled over the 10,536 Haley v2
            % subjects).
            docs = obj.db.search(q2, did2Options{:});
            ndi_document_objs = {};
            for i = 1:numel(docs)
                ndi_document_objs{i} = ...
                    ndi.database.internal.applyReadNormalization(docs{i}); %#ok<AGROW>
            end
        end % normalizedSearch()

        function [ndi_binarydoc_obj] = do_openbinarydoc(obj, ndi_document_id, filename)
            % An ingested file (the database's file store) or one the
            % document records BY LOCATION is opened read-only where it is.
            % Anything else errors: an empty answer would make a dataset
            % with attached files read as a dataset with none.
            arguments
                obj (1,1) ndi.database.implementations.database.did2sqlite
                ndi_document_id {mustBeText}
                filename {mustBeText}
            end
            [tf, file_path] = obj.check_exist_binarydoc(ndi_document_id, filename);
            if tf
                ndi_binarydoc_obj = did.file.readonly_fileobj('fullpathfilename', file_path);
                ndi_binarydoc_obj.fopen();
                return;
            end
            error('NDI:did2sqlite:noBinaryStore', ...
                ['Document %s has no file "%s" on this computer: it is neither ' ...
                 'in this database''s file store nor at a location the document ' ...
                 'records (files.file_info.locations). This errors rather than ' ...
                 'returning empty: a dataset with attached files must not read ' ...
                 'as a dataset with none.'], ndi_document_id, filename);
        end % do_openbinarydoc()

        function [tf, file_path] = check_exist_binarydoc(obj, ndi_document_id, filename)
            % Asked speculatively by callers deciding whether to read, so
            % "no" is a real answer: true for a file in the database's file
            % store (ingested), or one the document records at a location
            % that exists here (ndi.database.fun.externalFileLocation).
            arguments
                obj (1,1) ndi.database.implementations.database.did2sqlite
                ndi_document_id {mustBeText}
                filename {mustBeText}
            end
            tf = false;
            file_path = '';
            if ismethod(obj.db, 'hasFile')      % DID-matlab #215
                try
                    [tf, file_path] = obj.db.hasFile(ndi_document_id, filename);
                catch
                    tf = false;
                end
                if tf
                    return;
                end
                file_path = '';
            end
            try
                raw = obj.db.get(ndi_document_id);
            catch
                return;
            end
            if isa(raw, 'did2.document')
                props = raw.documentProperties;
            else
                props = raw;
            end
            [tf, file_path] = ndi.database.fun.externalFileLocation(props, filename);
        end % check_exist_binarydoc()

        function [ndi_binarydoc_matfid_obj] = do_closebinarydoc(obj, ndi_binarydoc_matfid_obj) %#ok<INUSL>
            if ~isempty(ndi_binarydoc_matfid_obj)
                ndi_binarydoc_matfid_obj.fclose();
            end
        end % do_closebinarydoc()

        function [file_dir] = file_directory(obj)
            % FILE_DIRECTORY - where ingested files live
            %
            % Same layout as the legacy backend so a session migrated in
            % place keeps its existing `files/` directory rather than
            % growing a second one. did2.database.sqlitedb ingests into
            % <folder of the database file>/files, which is this folder.
            file_dir = fullfile(obj.path, 'files');
        end % file_directory

    end

    methods (Static, Access = private)

        function docs = toDid2Documents(ndi_document_obj)
            % TODID2DOCUMENTS - ndi.document (or a cell array of them) -> did2.document
            if ~iscell(ndi_document_obj)
                ndi_document_obj = {ndi_document_obj};
            end
            docs = cell(size(ndi_document_obj));
            for i = 1:numel(ndi_document_obj)
                d = ndi_document_obj{i};
                if isa(d, 'did2.document')
                    docs{i} = d;
                elseif isa(d, 'ndi.document') || isa(d, 'did.document')
                    docs{i} = did2.document(d.document_properties);
                elseif isstruct(d)
                    docs{i} = did2.document(d);
                else
                    error('NDI:did2sqlite:badDocument', ...
                        ['Cannot add an object of class "%s" to a did2 ' ...
                         'database.'], class(d));
                end
            end
        end % toDid2Documents()

    end

end
