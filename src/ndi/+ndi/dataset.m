classdef dataset < handle % & ndi.ido but this cannot be a superclass because it is not a handle; we do it by construction

    properties (GetAccess=protected, SetAccess = protected)
        session_info            % A structure with the sessions here
        session_array           % An array with session objects contained in the dataset
    end

    properties (Access = protected)
        session            % A session to hold documents for this dataset.
        % Note: This is not a session in the context of representing an
        % experimental session, but instead an entrypoint to a session-like
        % database.

        % BinaryDocSessions - map from a live binarydoc's
        % fullpathfilename to the ndi.session that opened it. Populated
        % by database_openbinarydoc when a linked-session doc is
        % dispatched, and consulted by database_closebinarydoc so the
        % close goes to the same session's autoclose listener map and
        % database driver. Fixes #509: without this, close on the
        % dataset always went to session (the dataset's internal
        % session), leaking the lock on the linked session's DID store.
        %
        % Default is [] (not a containers.Map) so every dataset
        % instance gets its own map on first use in the helpers below.
        % A handle-typed default would have every dataset share the
        % SAME map -- Code Analyzer flags this and it is a real bug
        % when two datasets are open in the same MATLAB session.
        BinaryDocSessions = []

        % SessionNotes - a v2 dataset's session listing: its denominator and
        % every session left out and why (ndi.v2.datasetSessions). Read with
        % session_notes().
        SessionNotes = {}

        % SameAsReport - what the last session joined to this v2 dataset
        % recorded twice (V_eta tenet T18): the same_as relations written
        % and the name-only candidates listed. Read with same_as_report().
        SameAsReport = []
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

        function ndi_dataset_obj = dataset(reference)
            % ndi.dataset - Create a new ndi.dataset object
            %
            %   NDI_DATASET_OBJ=ndi.dataset(REFERENCE)
            %
            % Creates a new ndi.dataset object. The dataset has a unique
            % reference REFERENCE. This class is an abstract class and typically
            % an end user will open a specific subclass such as ndi.dataset.dir.
            %
            %   ndi.dataset/GETPATH, ndi.dataset/GETREFERENCE
        end

        function identifier = id(ndi_dataset_obj)
            % ID - return the identifier of an ndi.dataset object
            %
            % IDENTIFIER = ID(NDI_DATASET_OBJ)
            %
            % Returns the unique identifier of an ndi.dataset object.
            %
            identifier = ndi_dataset_obj.session.id();
        end % id()

        function ref = reference(ndi_dataset_obj)
            % reference - return the reference string for an ndi.dataset object
            %
            % REF_STRING = REFERENCE(NDI_DATASET_OBJ)
            %
            % Returns the reference string for an ndi.dataset object. This can be any
            % string, it is not necessarily unique among datasets. The dataset identifier
            % returned by ID is unique.
            %
            % See also: ndi.dataset/ID
            ref = ndi_dataset_obj.session.reference;
        end % unique_reference_string()

        function ndi_dataset_obj = add_linked_session(ndi_dataset_obj, ndi_session_obj, options)
            % ADD_LINKED_SESSION - link an ndi.session to an ndi.dataset
            %
            % NDI_DATASET_OBJ = ADD_LINKED_SESSION(NDI_DATASET_OBJ, NDI_SESSION_OBJ, ...)
            %
            % Add an ndi.session object to an ndi.dataset, without ingesting the session
            % into the dataset. Instead, the ndi.session is linked to the dataset, but
            % the session remains where it is.
            %
            % In a v2 dataset, this writes into the dataset's database ONE
            % direct `included_in` relation from the session's `session` entity
            % to the dataset's `dataset` document, whose method records the
            % link: "database linking" (EMPTY:0000400), with the parameter
            % Pathname (NCIT:C47922, the session's folder, relative to the
            % dataset's folder with '/' when inside it, absolute otherwise:
            % ndi.v2.linkPath); no "software class": the session opens with
            % ndi.session.dir (Jess Haley 2026-12-16 [session membership
            % stores no software class]). With 'PartOf' naming a study, the session is
            % also filed under that study by a plain `included_in`. (did-schema
            % V_eta_go_forward_class_audit.md, Jess Haley 2026-10-29 [linked
            % session link on a direct dataset relation], [linked session link
            % details], [linked session pathname]; the `linked_session`
            % document is withdrawn, V_eta_linked_session_plan.md
            % [linked_session withdrawn].) The session must be a v2 session.
            %
            % A v2 session joining a v2 dataset may bring its own record of
            % something the dataset already records (its own N2 strain, its own
            % record of the microscope). Each such pair found on evidence that
            % names the thing (the same identifier CURIE, the same serial
            % number and manufacturer, the same catalog or model number) is
            % joined by a `same_as` relation written in the dataset's database;
            % a pair sharing only a name is listed, not written. No id is
            % deleted or rewritten (V_eta tenet T18). same_as_report() says
            % what was found.
            %
            % Options:
            %   'PartOf'  v2 only: the id of the dataset's study (an entity
            %             document in the dataset) the session is included_in;
            %             default: the dataset itself
            %   'SameAs'  v2 only: default true; false writes no same_as
            %             (the report still lists what was found)
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                ndi_session_obj (1,1) ndi.session
                options.PartOf (1,:) char = ''
                options.SameAs (1,1) logical = true
            end
            if ndi_dataset_obj.v2Listing()
                ndi_dataset_obj.addSessionV2(ndi_session_obj, true, options.PartOf, options.SameAs);
                return;
            end
            if isempty(ndi_dataset_obj.session_array)
                ndi_dataset_obj.build_session_info;
            end

            % first, make sure it is not already there

            match = any(strcmp(ndi_session_obj.id(),{ndi_dataset_obj.session_info.session_id}));
            if match
                error(['ndi.session object with id ' ndi_session_obj.id() ' is already part of dataset ' ndi_dataset_obj.id() '.']);
            end

            % okay, it is new, let's add it

            session_info_here.session_id = ndi_session_obj.id();
            session_info_here.session_reference = ndi_session_obj.reference();
            session_info_here.is_linked = 1;
            session_info_here.session_creator = class(ndi_session_obj);
            session_creator_args = ndi_session_obj.creator_args();
            for i=1:6 %numel(session_creator_args),
                field_here = ['session_creator_input' int2str(i)];
                session_info_here = setfield(session_info_here,field_here,'');
                if numel(session_creator_args)>=i
                    session_info_here = setfield(session_info_here,field_here,session_creator_args{i});
                end
            end

            % maybe later
            % assume that the second creator argument is a file path that needs to be made relative
            % session_info.session_creator_input2 = vlt.file.relativeFilename(ndi_dataset_obj.getpath(),ndi_session_obj.getpath)

            new_doc = ndi.dataset.addSessionInfoToDataset(ndi_dataset_obj, session_info_here);
            session_info_here.session_doc_in_dataset_id = new_doc.id();

            ndi_dataset_obj.session_info(end+1) = session_info_here;
            ndi_dataset_obj.session_array(end+1) = struct('session_id',ndi_session_obj.id(),'session',ndi_session_obj);

            mksqlite('close'); % TODO: update ndi.session with a close database files method                

        end % add_linked_session()

        % 01234567890123456789012345678901234567890123456789012345678901234567890123456789
        function ndi_dataset_obj = add_ingested_session(ndi_dataset_obj, ndi_session_obj, options)
            % ADD_INGESTED_SESSION - ingets an ndi.session into an ndi.dataset
            %
            % NDI_DATASET_OBJ = ADD_INGESTED_SESSION(NDI_DATASET_OBJ, NDI_SESSION_OBJ, ...)
            %
            % Add an ndi.session object to an ndi.dataset, by copying the session
            % documents into the dataset.
            %
            % This function accepts name/value pairs that alter its behavior:
            % Parameter (default)      | Description
            % -----------------------------------------------------------------
            % ReferenceInPlace (true)  | Copy each of the session's files
            %                          |   directly from its location in the
            %                          |   source session into the dataset,
            %                          |   without first staging a second copy
            %                          |   in a temporary directory. This
            %                          |   removes the transient 2x disk-space
            %                          |   requirement of the copy. Files that
            %                          |   are not on the local filesystem
            %                          |   (e.g. cloud-backed sessions) fall
            %                          |   back to staging automatically. Set
            %                          |   to false to force the old staged
            %                          |   copy. See
            %                          |   ndi.dataset.copySessionToDataset.
            % PartOf ('')              | v2 only: the id of the dataset's
            %                          |   study the session is included_in
            %                          |   (default: the dataset itself)
            %
            % In a v2 dataset (V_eta_linked_session_plan.md), every document of
            % the session is copied into the dataset's database, ids unchanged,
            % with the files it ingested; files recorded by location stay where
            % they are. A direct `included_in` relation from the session to the
            % dataset's `dataset` document is added, its method "database
            % ingestion" (EMPTY:0000399) (Jess Haley 2026-10-29 [linked
            % session link details]; no "software class" parameter, Jess
            % Haley 2026-12-16 [session membership stores no software
            % class]); with
            % 'PartOf' naming a study, the session is also filed under it
            % unless its own copied documents already say so. The session must
            % be a v2 session. Its records of what
            % the dataset already records are joined by `same_as`, as
            % add_linked_session joins them ('SameAs', default true; see
            % same_as_report).
            %
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                ndi_session_obj (1,1) ndi.session
                options.ReferenceInPlace (1,1) logical = true
                options.PartOf (1,:) char = ''
                options.SameAs (1,1) logical = true
            end

            if ndi_dataset_obj.v2Listing()
                ndi_dataset_obj.addSessionV2(ndi_session_obj, false, options.PartOf, options.SameAs);
                return;
            end

            if isempty(ndi_dataset_obj.session_array)
                ndi_dataset_obj.build_session_info;
            end

            % first, make sure it is not already there

            match = any(strcmp(ndi_session_obj.id(),{ndi_dataset_obj.session_info.session_id}));
            if match
                error(['ndi.session object with id ' ndi_session_obj.id() ' is already part of dataset ' ndi_dataset_obj.id() '.']);
            end

            % second, make sure it is fully ingested
            is_ingested = ndi_session_obj.isIngested();
            if ~is_ingested
                error(['ndi.session object with id ' ndi_session_obj.id() ' and reference ' ndi_session_obj.reference ' is not yet fully ingested. It must be fully ingested before it can be added in ingested form to an ndi.dataset object.']);
            end

            % okay, let's add it
            session_info_here.session_id = ndi_session_obj.id();
            session_info_here.session_reference = ndi_session_obj.reference;
            session_info_here.session_creator = class(ndi_session_obj);
            session_info_here.is_linked = 0;
            session_creator_args = ndi_session_obj.creator_args();
            for i=1:6 %numel(session_creator_args),
                field_here = ['session_creator_input' int2str(i)];
                session_info_here = setfield(session_info_here,field_here,'');
                if numel(session_creator_args)>=i
                    session_info_here = setfield(session_info_here,field_here,session_creator_args{i});
                end
            end

            % terrible kludge
            if isa(ndi_session_obj,'ndi.session.dir')
                session_info_here = setfield(session_info_here,'session_creator_input2',''); % same relative path % ndi_dataset_obj.getpath());
            else
                error(['Not smart enough to add ingested sessions of type ' class(ndi_session_obj) ' yet.']);
            end

            ndi.dataset.copySessionToDataset(ndi_session_obj, ndi_dataset_obj, ...
                'ReferenceInPlace', options.ReferenceInPlace);

            new_doc = ndi.dataset.addSessionInfoToDataset(ndi_dataset_obj, session_info_here);
            session_info_here.session_doc_in_dataset_id = new_doc.id();

            ndi_dataset_obj.session_info(end+1) = session_info_here;
            ndi_dataset_obj.session_array(end+1) = struct('session_id',ndi_session_obj.id(),'session',[]); % make it open it again

            mksqlite('close'); % TODO: update ndi.session with a close database files method                

        end % add_ingested_session()

        function ndi_dataset_obj = deleteIngestedSession(ndi_dataset_obj, session_id, options)
            % DELETEINGESTEDSESSION - delete an ingested session from the dataset
            %
            % NDI_DATASET_OBJ = DELETEINGESTEDSESSION(NDI_DATASET_OBJ, SESSION_ID, 'areYouSure', false, 'askUserToConfirm', true)
            %
            % Removes an ingested session from the dataset.
            %
            % The function removes the session_in_a_dataset document corresponding to the session,
            % and every document that belongs to the session ONLY: on a v2 database, the
            % documents whose stated memberships are all in it (ndi.v2.sessionMembers with
            % 'Owned'; a document that also belongs to another session, such as a subject
            % seen in two sessions or a method both use, stays); elsewhere, the documents
            % whose base.session_id is the session's id. did-schema [session membership is
            % stated, not stored] (Jess Haley, 2026-11-30): "a session's delete or export
            % acts only on documents whose stated memberships are all in it"; [a timed
            % relation falls back to all its ends' sessions] (2026-12-02): "deletion still
            % needs all memberships in the session".
            %
            % WARNING: At present, this step is irreversible, because one cannot add back documents
            % to a dataset that have the same IDs as a previously-deleted dataset. This is a known
            % issue that may be solved in a future release but for now prevents deletion and
            % re-adding of the same ingested session. This issue does not impact linked sessions.
            %
            % Inputs:
            %   SESSION_ID - The ID of the session to delete.
            %   'areYouSure' - (Optional) Logical, default false. Must be true for the function to work.
            %   'askUserToConfirm' - (Optional) Logical, default true. If true, a question dialog will confirm the choice.
            %

            arguments
                ndi_dataset_obj (1,1) {mustBeA(ndi_dataset_obj,"ndi.dataset")}
                session_id (1,:) char
                options.areYouSure (1,1) logical = false
                options.askUserToConfirm (1,1) logical = true
            end

            if options.askUserToConfirm && ~options.areYouSure
                 answer = questdlg(sprintf('Are you sure you want to delete session %s? This is irreversible.', session_id), ...
                     'Confirm Deletion', 'Yes', 'No', 'No');
                 if strcmp(answer, 'Yes')
                     options.areYouSure = true;
                 end
            end

            if ~options.areYouSure
                error('ndi:dataset:deleteIngestedSession:notConfirmed', 'Deletion not confirmed.');
            end

            if isempty(ndi_dataset_obj.session_array)
                ndi_dataset_obj.build_session_info;
            end

            match_idx = find(strcmp(session_id, {ndi_dataset_obj.session_info.session_id}));
            if isempty(match_idx)
                 error('ndi:dataset:deleteIngestedSession:notFound', ['Session ' session_id ' not found in dataset.']);
            end

            if ndi_dataset_obj.session_info(match_idx).is_linked
                 error('ndi:dataset:deleteIngestedSession:isLinked', ['Session ' session_id ' is a linked session, not an ingested one.']);
            end

            session_doc_id = ndi_dataset_obj.session_info(match_idx).session_doc_in_dataset_id;

            if ndi.v2.sessionIsStated()
                % The documents that belong to this session only
                db = ndi_dataset_obj.session.database;
                [owned, how] = ndi.v2.sessionMembers(db, session_id, 'Owned', true);
                if strcmp(how, 'index') && ndi.session.membershipQueryKnown()
                    q_docs = did2.query('', 'member_of_session', session_id);
                else
                    q_docs = ndi.query('base.session_id', 'exact_string', session_id);
                end
                docs_to_delete = db.search(q_docs);
                docs_to_delete = docs_to_delete(cellfun(@(d) ismember(d.id(), owned) && ...
                    ~strcmp(d.id(), session_doc_id), docs_to_delete));
            else
                % a schema that stores the session (did-schema main): all
                % documents with base.session_id == session_id, as on V2
                q_docs = ndi.query('base.session_id', 'exact_string', session_id);
                docs_to_delete = ndi_dataset_obj.database_search(q_docs);
            end

            % Delete session doc
            ndi_dataset_obj.database_rm(session_doc_id);

            % Delete other docs
            if ~isempty(docs_to_delete)
                 ndi_dataset_obj.database_rm(docs_to_delete);
            end

            % Rebuild session info
            ndi_dataset_obj.build_session_info();

        end % deleteIngestedSession()

        function b = isIngested(ndi_dataset_obj)
            % ISINGESTED - is a dataset fully ingested?
            %
            % B = ISINGESTED(NDI_DATASET_OBJ)
            %
            % Returns true if all sessions in the dataset are ingested,
            % and false otherwise. A dataset with no sessions is
            % considered ingested.

            if isempty(ndi_dataset_obj.session_info)
                ndi_dataset_obj.build_session_info();
            end

            if isempty(ndi_dataset_obj.session_info)
                b = true;
                return;
            end

            b = true;
            for i = 1:numel(ndi_dataset_obj.session_info)
                S = ndi_dataset_obj.open_session(ndi_dataset_obj.session_info(i).session_id);
                if ~S.isIngested()
                    b = false;
                    return;
                end
            end
        end % isIngested()

        function [b, cloudDatasetId] = isInCloud(ndi_dataset_obj)
            % ISINCLOUD - is this dataset linked to a dataset on NDI Cloud?
            %
            % [B, CLOUDDATASETID] = ISINCLOUD(NDI_DATASET_OBJ)
            %
            % Returns true if the dataset is linked to a remote dataset on
            % NDI Cloud, and false otherwise. A dataset is considered to be
            % "in the cloud" if its database contains a 'dataset_remote'
            % document. That document is created and stored locally the first
            % time the dataset is uploaded (see ndi.cloud.uploadDataset).
            %
            % This is a purely local check: it inspects only the dataset's own
            % database and performs NO network communication, so it does not
            % verify that the remote dataset still exists or is up to date. It
            % also does not open the dataset's linked sessions (the
            % 'dataset_remote' document lives in the dataset's own database, as
            % its base.session_id is the dataset id), so the check is cheap
            % enough to call while listing datasets.
            %
            % B is a logical scalar. CLOUDDATASETID is the remote NDI Cloud
            % dataset id (char) when B is true, or '' when B is false. If more
            % than one 'dataset_remote' document is present - which indicates a
            % misconfiguration - the id of the first is returned rather than
            % raising an error, so this status check never throws.
            %
            % See also: ndi.dataset/isIngested, ndi.cloud.uploadDataset,
            %   ndi.cloud.internal.getCloudDatasetIdForLocalDataset
            cloudDatasetId = '';
            q = ndi.query('', 'isa', 'dataset_remote');
            docs = ndi_dataset_obj.session.database.search(q);
            b = ~isempty(docs);
            if b
                cloudDatasetId = char(string( ...
                    docs{1}.document_properties.dataset_remote.dataset_id));
            end
        end % isInCloud()

        function unlink_session(ndi_dataset_obj, ndi_session_id, options)
            % UNLINK_SESSION - unlink a session from an ndi.dataset
            %
            % UNLINK_SESSION(NDI_DATASET_OBJ, NDI_SESSION_ID, 'areYouSure', false, ...)
            %
            % Unlinks a session from the dataset. The session must be a linked session (not ingested).
            %
            % Options:
            %  areYouSure (false) - must be true to proceed, unless confirmed by user
            %  askUserToConfirm (true) - if true, will ask user for confirmation via dialog (unless areYouSure is true)
            %  AlsoDeleteSessionAfterUnlinking (false) - if true, will also delete the session files
            %  DeleteSessionAskToConfirm (true) - passed to the session delete method
            %
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                ndi_session_id (1,:) char
                options.areYouSure (1,1) logical = false
                options.askUserToConfirm (1,1) logical = true
                options.AlsoDeleteSessionAfterUnlinking (1,1) logical = false
                options.DeleteSessionAskToConfirm (1,1) logical = true
            end

            if isempty(ndi_dataset_obj.session_info)
                ndi_dataset_obj.build_session_info();
            end

            match_idx = find(strcmp(ndi_session_id, {ndi_dataset_obj.session_info.session_id}), 1);

            if isempty(match_idx)
                error(['Session with ID ' ndi_session_id ' not found in dataset ' ndi_dataset_obj.id() '.']);
            end

            % Check if it is linked
            if ndi_dataset_obj.session_info(match_idx).is_linked == 0
                 error(['The session with ID ' ndi_session_id ' is an INGESTED session, not a linked session. Cannot unlink.']);
            end

            proceed = options.areYouSure;

            if ~proceed && options.askUserToConfirm
                 answer = questdlg(['Are you sure you want to unlink session ' ndi_session_id '?'], ...
                     'Confirm Unlink', ...
                     'Yes','No','No');
                 if strcmp(answer, 'Yes')
                     proceed = true;
                 end
            end

            if ~proceed
                 error('Operation not confirmed. Set areYouSure to true or confirm via dialog.');
            end

            if ndi_dataset_obj.v2Listing()
                % v2: the session leaves the dataset -- the included_in
                % relations naming it (its "database linking" one among
                % them) go; its folder is untouched
                session_obj = [];
                if options.AlsoDeleteSessionAfterUnlinking
                    session_obj = ndi_dataset_obj.open_session(ndi_session_id);
                end
                info = ndi_dataset_obj.session_info(match_idx);
                entityId = ndi_dataset_obj.v2EntityIdOf(match_idx);
                ids = [{info.session_doc_in_dataset_id}, ndi_dataset_obj.v2MembershipIds(entityId)];
                ndi_dataset_obj.v2Remove(ids);
                ndi_dataset_obj.build_session_info();
                if ~isempty(session_obj)
                    session_obj.deleteSessionDataStructures(options.areYouSure, options.DeleteSessionAskToConfirm);
                end
                return;
            end

            % If we need to delete the session later, we need the object.
            session_obj = [];
            if options.AlsoDeleteSessionAfterUnlinking
                % Try to find if it is already open
                if numel(ndi_dataset_obj.session_array) >= match_idx && ...
                        strcmp(ndi_dataset_obj.session_array(match_idx).session_id, ndi_session_id) && ...
                        ~isempty(ndi_dataset_obj.session_array(match_idx).session)
                    session_obj = ndi_dataset_obj.session_array(match_idx).session;
                else
                    % Open it
                    session_obj = ndi_dataset_obj.open_session(ndi_session_id);
                end
            end

            % Remove the session info (unlink)
            ndi.dataset.removeSessionInfoFromDataset(ndi_dataset_obj, ndi_session_id);

            % Rebuild info to update state
            ndi_dataset_obj.build_session_info();

            % Delete session if requested
            if options.AlsoDeleteSessionAfterUnlinking
                if ~isempty(session_obj)
                     % Pass areYouSure (which is true here) and DeleteSessionAskToConfirm
                     session_obj.deleteSessionDataStructures(options.areYouSure, options.DeleteSessionAskToConfirm);
                else
                    warning(['Could not open session ' ndi_session_id ' to delete it.']);
                end
            end

        end % unlink_session()

        function convertLinkedSessionToIngested(ndi_dataset_obj, session_id, options)
            % CONVERTLINKEDSESSIONTOINGESTED - convert a linked session to an ingested session
            %
            % CONVERTLINKEDSESSIONTOINGESTED(NDI_DATASET_OBJ, SESSION_ID, ...)
            %
            % Converts a linked session in the dataset to an ingested session by
            % copying all of its documents and binary files into the dataset. The
            % session must already be fully ingested (S.isIngested() must return true)
            % before conversion.
            %
            % After conversion, the session's data is self-contained within the
            % dataset and no longer depends on the original session path.
            %
            % Note: With ReferenceInPlace true (the default), each local file is
            % copied once, directly from the source session into the dataset, so
            % the operation requires only the space of the copy itself. Set
            % ReferenceInPlace false to force the old staged copy, which
            % temporarily requires approximately 2x the disk space of the
            % session being converted.
            %
            % Options:
            %   areYouSure (false) - must be true to proceed, unless confirmed by user
            %   askUserToConfirm (true) - if true, will ask user for confirmation via dialog
            %   ReferenceInPlace (true) - copy local files directly from the source
            %       into the dataset rather than staging a second copy in a
            %       temporary directory. See ndi.dataset.copySessionToDataset.
            %
            % See also: ndi.dataset/add_linked_session, ndi.dataset/add_ingested_session,
            %   ndi.dataset/unlink_session

            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                session_id (1,:) char
                options.areYouSure (1,1) logical = false
                options.askUserToConfirm (1,1) logical = true
                options.ReferenceInPlace (1,1) logical = true
            end

            if isempty(ndi_dataset_obj.session_info)
                ndi_dataset_obj.build_session_info();
            end

            % Step 1: Find the session and verify it is linked

            match_idx = find(strcmp(session_id, {ndi_dataset_obj.session_info.session_id}), 1);

            if isempty(match_idx)
                error(['Session with ID ' session_id ' not found in dataset ' ndi_dataset_obj.id() '.']);
            end

            if ndi_dataset_obj.session_info(match_idx).is_linked == 0
                error(['Session with ID ' session_id ' is already an ingested session, not a linked session.']);
            end

            % Step 2: Open the session and verify it is fully ingested

            ndi_session_obj = ndi_dataset_obj.open_session(session_id);

            if ndi_dataset_obj.v2Listing()
                % v2: copy the session's documents in, with the files they
                % ingested, and REPLACE its link (Jess Haley 2026-10-29
                % [linked session link details] (2)): the "database linking"
                % relation is deleted and a new direct included_in relation
                % with the method "database ingestion" is written. Any other
                % included_in relation (a study's) stays.
                if ~ndi_dataset_obj.confirm(options, ['Are you sure you want to convert ' ...
                        'linked session ' session_id ' to an ingested session? This will copy ' ...
                        'all of its documents into the dataset.'], 'Confirm Conversion')
                    error('Operation not confirmed. Set areYouSure to true or confirm via dialog.');
                end
                linkId = ndi_dataset_obj.session_info(match_idx).session_doc_in_dataset_id;
                entityId = ndi_dataset_obj.v2EntityIdOf(match_idx);
                parentId = ndi_dataset_obj.v2LinkParent(entityId, linkId);
                docs = ndi.v2.sessionDocuments(ndi_session_obj.database, session_id);
                if ndi.v2.sessionIsStated()
                    % a supporting document the session shares with a
                    % session already in the dataset is there once
                    dsDb = ndi_dataset_obj.v2Db();
                    docs = docs(~cellfun(@(d) dsDb.has(ndi.document.idOf(d)), docs));
                end
                ndi.v2.copyDocuments(ndi_session_obj.database.db, ndi_dataset_obj.v2Db(), docs);
                old = unique([{linkId}, ndi_dataset_obj.v2LinkIds(entityId)]);
                ndi_dataset_obj.v2Remove(old);
                rel = ndi.v2.sessionLinkRelation(entityId, parentId, false, ...
                    '', ndi_dataset_obj.id());
                ndi_dataset_obj.v2Db().add({did2.document(rel)});
                ndi_dataset_obj.build_session_info();
                return;
            end

            if ~ndi_session_obj.isIngested()
                error(['Session with ID ' session_id ' and reference ' ...
                    ndi_session_obj.reference ' is not yet fully ingested. ' ...
                    'Call S.ingest() on the session before converting it.']);
            end

            % Step 3: Only ndi.session.dir is supported

            if ~isa(ndi_session_obj, 'ndi.session.dir')
                error(['Not smart enough to convert linked sessions of type ' class(ndi_session_obj) ' yet.']);
            end

            % Step 4: Confirm with user

            proceed = options.areYouSure;

            if ~proceed && options.askUserToConfirm
                answer = questdlg(['Are you sure you want to convert linked session ' session_id ...
                    ' to an ingested session? This will copy all data into the dataset.'], ...
                    'Confirm Conversion', ...
                    'Yes', 'No', 'No');
                if strcmp(answer, 'Yes')
                    proceed = true;
                end
            end

            if ~proceed
                error('Operation not confirmed. Set areYouSure to true or confirm via dialog.');
            end

            % Step 5: Copy all documents and binary files into the dataset.
            % Use skipDuplicateCheck because the session is already listed
            % as a linked session in session_list().

            ndi.dataset.copySessionToDataset(ndi_session_obj, ndi_dataset_obj, ...
                'skipDuplicateCheck', true, ...
                'ReferenceInPlace', options.ReferenceInPlace);

            % Step 6: Remove the old linked session_in_a_dataset document

            ndi.dataset.removeSessionInfoFromDataset(ndi_dataset_obj, session_id);

            % Step 7: Add a new session_in_a_dataset document with is_linked=0

            session_info_here.session_id = ndi_session_obj.id();
            session_info_here.session_reference = ndi_session_obj.reference;
            session_info_here.session_creator = class(ndi_session_obj);
            session_info_here.is_linked = 0;
            session_creator_args = ndi_session_obj.creator_args();
            for i=1:6
                field_here = ['session_creator_input' int2str(i)];
                session_info_here.(field_here) = '';
                if numel(session_creator_args) >= i
                    session_info_here.(field_here) = session_creator_args{i};
                end
            end
            % Clear the path so open_session uses the dataset path
            session_info_here.session_creator_input2 = '';

            new_doc = ndi.dataset.addSessionInfoToDataset(ndi_dataset_obj, session_info_here);
            session_info_here.session_doc_in_dataset_id = new_doc.id();

            % Step 8: Rebuild in-memory state

            ndi_dataset_obj.build_session_info();

            mksqlite('close'); % TODO: update ndi.session with a close database files method

        end % convertLinkedSessionToIngested()

        function convertIngestedSessionToLinked(ndi_dataset_obj, session_id, folder, options)
            % CONVERTINGESTEDSESSIONTOLINKED - move an ingested session out to its own folder
            %
            % CONVERTINGESTEDSESSIONTOLINKED(NDI_DATASET_OBJ, SESSION_ID, FOLDER, ...)
            %
            % v2 datasets only. Writes every document of the ingested session
            % SESSION_ID into a new v2 session in FOLDER, with the files they
            % ingested (files recorded by location stay where they are), and
            % deletes them from the dataset's database. Its link is REPLACED
            % (Jess Haley 2026-10-29 [linked session link details] (2)): its
            % "database ingestion" relation is deleted and a new direct
            % session -> dataset `included_in` relation is written, method
            % "database linking" with the Pathname of FOLDER (ndi.v2.linkPath;
            % no "software class", [session membership stores no software
            % class]). Its other
            % `included_in` relations (a study's) stay in the dataset's
            % database. FOLDER must not already hold an NDI database.
            %
            % Options:
            %   areYouSure (false) - must be true to proceed, unless confirmed by user
            %   askUserToConfirm (true) - if true, will ask user for confirmation via dialog
            %
            % See also: ndi.dataset/convertLinkedSessionToIngested,
            %   ndi.dataset/add_linked_session
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                session_id (1,:) char
                folder (1,:) char
                options.areYouSure (1,1) logical = false
                options.askUserToConfirm (1,1) logical = true
            end
            if ~ndi_dataset_obj.v2Listing()
                error('ndi:dataset:notV2', ...
                    'convertIngestedSessionToLinked works on a v2 dataset; this one is v1.');
            end
            if isempty(ndi_dataset_obj.session_info)
                ndi_dataset_obj.build_session_info();
            end
            match_idx = find(strcmp(session_id, {ndi_dataset_obj.session_info.session_id}), 1);
            if isempty(match_idx)
                error(['Session with ID ' session_id ' not found in dataset ' ndi_dataset_obj.id() '.']);
            end
            info = ndi_dataset_obj.session_info(match_idx);
            if info.is_linked
                error(['Session with ID ' session_id ' is already a linked session.']);
            end
            ndiDir = fullfile(folder, '.ndi');
            if isfolder(ndiDir) && ~isempty([dir(fullfile(ndiDir, '*.sqlite')); dir(fullfile(ndiDir, '*.json'))])
                error('ndi:dataset:folderTaken', '%s already holds an NDI database.', ndiDir);
            end
            if ~ndi_dataset_obj.confirm(options, ['Are you sure you want to move ingested session ' ...
                    session_id ' out of the dataset into ' folder '?'], 'Confirm Conversion')
                error('Operation not confirmed. Set areYouSure to true or confirm via dialog.');
            end

            entityId = info.session_doc_in_dataset_id;
            % Every document of the session is copied out, the supporting
            % documents it shares with other sessions included, so the
            % session's folder is self-contained; only the documents that
            % belong to this session alone leave the dataset (did-schema
            % [session membership is stated, not stored], Jess Haley,
            % 2026-11-30; [a supporting document belongs to the sessions
            % that use it], 2026-12-02). Where each document has one session
            % (a schema that stores it), the two sets are the same.
            docs = ndi.v2.sessionDocuments(ndi_dataset_obj.session.database, session_id);
            stay = ndi_dataset_obj.v2MembershipIds(entityId);
            move = docs(~ismember(cellfun(@(d) ndi.document.idOf(d), docs, 'UniformOutput', false), stay));
            if ndi.v2.sessionIsStated()
                owned = ndi.v2.sessionMembers(ndi_dataset_obj.session.database, session_id, 'Owned', true);
            end

            if ~isfolder(ndiDir), mkdir(ndiDir); end
            target = did2.database.sqlitedb(fullfile(ndiDir, ...
                ndi.database.implementations.database.did2sqlite.DEFAULTFILENAME()));
            ndi.v2.copyDocuments(ndi_dataset_obj.v2Db(), target, move);
            target.close();
            % the two files ndi.session.dir reads its id and reference from
            % (as ndi.setup.V2.createSession writes them)
            vlt.file.str2text(fullfile(ndiDir, 'unique_reference.txt'), session_id);
            vlt.file.str2text(fullfile(ndiDir, 'reference.txt'), info.session_reference);
            S = ndi.session.dir(folder);
            if ~strcmp(S.id(), session_id)
                error('ndi:dataset:moveMismatch', ...
                    'The session written to %s opened with id %s, not %s; the dataset is unchanged.', ...
                    folder, S.id(), session_id);
            end

            parentId = ndi_dataset_obj.v2LinkParent(entityId, '');
            moved = cellfun(@(d) ndi.document.idOf(d), move, 'UniformOutput', false);
            if ndi.v2.sessionIsStated()
                moved = moved(ismember(moved, owned));   % only what this session alone holds
            end
            ndi_dataset_obj.v2Remove([moved, ...
                ndi_dataset_obj.v2LinkIds(entityId)]);
            link = ndi.v2.sessionLinkRelation(entityId, parentId, true, ...
                ndi.v2.linkPath(folder, ndi_dataset_obj.getpath()), ndi_dataset_obj.id());
            ndi_dataset_obj.v2Db().add({did2.document(link)});
            ndi_dataset_obj.build_session_info();
        end % convertIngestedSessionToLinked()

        function report = makeSelfContained(ndi_dataset_obj, options)
            % MAKESELFCONTAINED - copy every file the dataset records by location into it
            %
            % REPORT = MAKESELFCONTAINED(NDI_DATASET_OBJ, ...)
            %
            % v2 datasets only (V_eta_linked_session_plan.md). A file is either
            % INGESTED (copied into the dataset's file store) or recorded BY
            % LOCATION (read where it is: raw recordings too large to copy).
            % This copies every by-location file of every document in the
            % dataset's database into the store and records it as ingested, so
            % the dataset no longer depends on those folders -- the step before
            % a dataset is shared. Linked sessions are not touched (their
            % documents are not in the dataset): convert them to ingested first.
            %
            % REPORT (printed first, the denominator first): documents inspected,
            % documents with a by-location file, files ingested, files whose
            % location holds nothing on this computer (left by location, each
            % named), locations that are not files (left), and linked sessions
            % not included.
            %
            % Options:
            %   'DryRun'  default false: true reports what would be copied and
            %             changes nothing
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                options.DryRun (1,1) logical = false
            end
            if ~ndi_dataset_obj.v2Listing()
                error('ndi:dataset:notV2', 'makeSelfContained works on a v2 dataset; this one is v1.');
            end
            if isempty(ndi_dataset_obj.session_info)
                ndi_dataset_obj.build_session_info();
            end
            db = ndi_dataset_obj.v2Db();
            ids = db.allIds();
            report = struct('documents', numel(ids), 'withByLocation', 0, 'ingested', 0, ...
                'missing', {{}}, 'notFiles', 0, ...
                'linkedSessions', sum([ndi_dataset_obj.session_info.is_linked]), ...
                'dryRun', options.DryRun);
            stage = tempname;
            for i = 1:numel(ids)
                d = db.get(ids{i}).toStruct();
                [d2, nIn, missing, notFiles, keep] = ingestByLocation(d, db.fileDir, stage);
                report.missing = [report.missing, missing];
                report.notFiles = report.notFiles + notFiles;
                if nIn == 0
                    continue;
                end
                report.withByLocation = report.withByLocation + 1;
                report.ingested = report.ingested + nIn;
                if options.DryRun
                    continue;
                end
                % a document's body cannot be changed in place: it is
                % removed and added again, its already-ingested files staged
                % first so removing it cannot lose them
                for k = 1:size(keep, 1)
                    if ~isfolder(stage), mkdir(stage); end
                    copyfile(keep{k, 1}, keep{k, 2});
                end
                db.remove(ids{i});
                db.add({did2.document(d2)}, 'Validate', false);
            end
            if isfolder(stage), rmdir(stage, 's'); end
            fprintf(['DENOMINATOR: %d document(s) inspected; %d with a by-location file; ' ...
                '%d file(s) %s; %d location(s) holding nothing here (left by location); %d ' ...
                'location(s) not a file (left); %d linked session(s) not included\n'], ...
                report.documents, report.withByLocation, report.ingested, ...
                ifelse(options.DryRun, 'would be ingested', 'ingested'), numel(report.missing), ...
                report.notFiles, report.linkedSessions);
            for k = 1:min(numel(report.missing), 20)
                fprintf('  nothing at: %s\n', report.missing{k});
            end
        end % makeSelfContained()

        function report = moveLinkedSessionDocuments(ndi_dataset_obj, options)
            % MOVELINKEDSESSIONDOCUMENTS - move each linked session's documents from the dataset's database to its folder
            %
            % REPORT = MOVELINKEDSESSIONDOCUMENTS(NDI_DATASET_OBJ, ...)
            %
            % v2 datasets only. Run deliberately; it never runs on open. A
            % linked session's documents are written to its folder
            % (did-schema did_v2_go_forward_class_audit.md, Decided by Jess
            % Haley, 2026-12-27 [a linked session's documents are written to
            % its folder]; built in VH-Lab/NDI-matlab#1486). Documents written
            % to the dataset's database before that stay there. This moves
            % each of them to its session's folder, by the home rule
            % ndi.dataset/database_add uses:
            %   * a document whose stored session id (a v1 document's
            %     base.session_id) is a linked session's goes to that session;
            %   * a stated v2 document goes where ndi.v2.linkedHomes places it
            %     (it points at the session, at something the folder holds, or
            %     at another document of the dataset's database that belongs
            %     to the session; a placing relation goes with its parent and
            %     places its child), with every document of the dataset's
            %     database read together;
            %   * everything else stays at dataset level, the relation that
            %     links a session to the dataset included.
            % VH-Lab/NDI-matlab#1487. A participation whose ends (the subject
            % and the session entity) are both in the folder is placed in no
            % session by the dataset's index, so the linked view does not show
            % it; moved, it shows once.
            %
            % NOTHING IS LOST. Each document is added to the folder first,
            % with the files it ingested (ndi.v2.copyDocuments: copied from
            % the dataset's file store; files recorded by location stay where
            % they are), one document per add; only the documents whose add
            % succeeded are then removed from the dataset's database, in one
            % batch. A refused add leaves the document where it was and is
            % reported. Builder's choices: a document with more than one
            % version, or a retracted one, is left where it is and reported
            % (a move writes one version and would drop its history); a
            % document the folder already holds under the same id is left
            % in the dataset's database and reported as in both. A re-run
            % moves nothing more.
            %
            % Options:
            %   Preview (false)          - true: report what would move, write nothing
            %   areYouSure (false)       - must be true to move, unless confirmed by user
            %   askUserToConfirm (true)  - if true, ask for confirmation via dialog
            %
            % REPORT, the denominator first:
            %   inspected    documents of the dataset's database read
            %   sessions     linked sessions with a v2 folder database
            %   moved        struct array: id, session_id
            %   left         struct array: id, reason ('dataset level',
            %                'session link', 'versioned', 'retracted',
            %                'in both', 'refused'), message, session_id (the
            %                linked session it belongs to, '' for dataset
            %                level), listed (the linked sessions the dataset's
            %                index lists it in)
            %   files        files copied into the folders' stores
            %   preview      true when nothing was written
            %
            % See also ndi.dataset/database_add, ndi.v2.linkedHomes,
            %   ndi.v2.copyDocuments.
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                options.Preview (1,1) logical = false
                options.areYouSure (1,1) logical = false
                options.askUserToConfirm (1,1) logical = true
            end
            if ~ndi_dataset_obj.isV2()
                error('ndi:dataset:notV2', ...
                    'moveLinkedSessionDocuments works on a v2 dataset; this one is v1.');
            end
            src = ndi_dataset_obj.v2Db();
            ids = reshape(cellstr(src.allIds()), 1, []);
            report = struct('inspected', numel(ids), 'sessions', 0, ...
                'moved', struct('id', {}, 'session_id', {}), ...
                'left', struct('id', {}, 'reason', {}, 'message', {}, 'session_id', {}, 'listed', {}), ...
                'files', 0, 'preview', logical(options.Preview));
            L = ndi_dataset_obj.linkedStores();
            report.sessions = numel(L);
            linkedIds = {L.id};
            docs = cell(1, numel(ids));
            for k = 1:numel(ids)
                docs{k} = src.get(ids{k}).toStruct();
            end
            % each document's home: a stored session id first, then the
            % stated-membership rule over every document read together
            homes = repmat({''}, 1, numel(ids));
            if ~isempty(L)
                placing = unique([ndi.v2.placingNodes(), {'schema:isPartOf'}], 'stable');
                homes = ndi.v2.linkedHomes(docs, rmfield(L, 'session'), placing);
            end
            isLink = false(1, numel(ids));
            for k = 1:numel(ids)
                sid = char(did2.schema.cache.sessionIdOf(docs{k}));
                if any(strcmp(sid, linkedIds)) && ~strcmp(sid, ids{k})
                    homes{k} = sid;
                end
                isLink(k) = ~isempty(ndi.v2.sessionLinkOf(docs{k}).kind);
                if isLink(k)
                    homes{k} = '';
                end
            end
            if ~options.Preview && any(~cellfun(@isempty, homes))
                if ~ndi_dataset_obj.confirm(options, ['Move the documents of the linked ' ...
                        'sessions from the dataset''s database to their folders?'], 'Confirm Move')
                    error('Operation not confirmed. Set areYouSure to true or confirm via dialog.');
                end
            end
            moved = {};
            for k = 1:numel(ids)
                id = ids{k};
                h = homes{k};
                listed = {};
                if ismethod(src, 'sessionsOf')
                    listed = reshape(intersect(cellstr(src.sessionsOf(id)), linkedIds, 'stable'), 1, []);
                end
                if isempty(h)
                    reason = 'dataset level';
                    if isLink(k)
                        reason = 'session link';
                    end
                    report.left(end+1) = struct('id', id, 'reason', reason, 'message', '', ...
                        'session_id', '', 'listed', {listed});
                    continue;
                end
                d = docs{k};
                target = L(strcmp(linkedIds, h)).session.database.db;
                why = '';
                msg = '';
                if isfield(d, 'retracted') && ~isempty(d.retracted) && logical(d.retracted)
                    why = 'retracted';
                elseif src.currentVersion(id) > 1
                    why = 'versioned';
                    msg = sprintf('version %d: a move writes one version', src.currentVersion(id));
                elseif target.has(id)
                    why = 'in both';
                end
                if isempty(why) && ~options.Preview
                    try
                        r = ndi.v2.copyDocuments(src, target, {d});
                        report.files = report.files + r.ingested;
                    catch err
                        why = 'refused';
                        msg = sprintf('%s (%s)', err.message, err.identifier);
                    end
                end
                if ~isempty(why)
                    report.left(end+1) = struct('id', id, 'reason', why, 'message', msg, ...
                        'session_id', h, 'listed', {listed});
                    continue;
                end
                report.moved(end+1) = struct('id', id, 'session_id', h);
                moved{end+1} = id; %#ok<AGROW>
            end
            if ~options.Preview && ~isempty(moved)
                % only what the folders now hold leaves the dataset's database
                ndi_dataset_obj.v2Remove(moved);
                ndi_dataset_obj.build_session_info();
            end
        end % moveLinkedSessionDocuments()

        function ndi_session_obj = open_session(ndi_dataset_obj, session_id)
            % OPEN_SESSION - open an ndi.session object from an ndi.dataset
            %
            % NDI_SESSION_OBJ = OPEN_SESSION(NDI_DATASET_OBJ, SESSION_ID)
            %
            % Open an ndi.session object with session identifier SESSION_ID that is stored
            % in the ndi.dataset NDI_DATASET_OBJ.
            %
            % See also: ndi.session, ndi.dataset/session_list()
            %
            if isempty(ndi_dataset_obj.session_array)
                ndi_dataset_obj.build_session_info();
            end

            match = find(strcmp(session_id,{ndi_dataset_obj.session_array.session_id}));
            match_ = find(strcmp(session_id,{ndi_dataset_obj.session_info.session_id}));
            if isempty(match)
                error(['session_id ' session_id ' not found in dataset ' ...
                    ndi_dataset_obj.id() ]);
            else
                if ~isempty(ndi_dataset_obj.session_array(match).session)
                    ndi_session_obj = ndi_dataset_obj.session_array(match).session;
                else
                    patharg = ndi_dataset_obj.session_info(match_).session_creator_input2;
                    if ndi_dataset_obj.session_info(match_).is_linked==0
                        patharg = ndi_dataset_obj.getpath();
                    end
                    ndi_dataset_obj.session_array(match).session = ...
                        feval(ndi_dataset_obj.session_info(match_).session_creator,...
                        ndi_dataset_obj.session_info(match_).session_creator_input1, ...
                        patharg,...
                        session_id);
                    % ndi_dataset_obj.session_info(match_).session_creator_input3, ...
                    % ndi_dataset_obj.session_info(match_).session_creator_input4, ...
                    % ndi_dataset_obj.session_info(match_).session_creator_input5, ...
                    % ndi_dataset_obj.session_info(match_).session_creator_input6);
                    ndi_session_obj = ndi_dataset_obj.session_array(match).session;
                    if ndi_dataset_obj.session_info(match_).is_linked && ndi_dataset_obj.isV2()
                        % it reaches the dataset's documents through the dataset
                        ndi_session_obj.datasetDatabase = ndi_dataset_obj.session.database;
                    end
                    if ~ndi_dataset_obj.isV2()
                        % closes EVERY mksqlite connection: harmless for the legacy
                        % backend, which reopens its file per call, but a v2
                        % database (did2.database.sqlitedb) keeps its connection
                        % open, and this would close the session just opened
                        mksqlite('close'); % TODO: update ndi.session with a close database files method
                    end
                end
            end
        end % open_session()

        function [ref_list,id_list,session_doc_ids,dataset_session_doc_id] = session_list(ndi_dataset_obj)
            % SESSION_LIST - return the session reference/identifier list for a dataset
            %
            % [REF_LIST, ID_LIST, SESSION_DOC_IDS, DATASET_SESSION_DOC_ID] = SESSION_LIST(NDI_DATASET_OBJ)
            %
            % Returns information about ndi.session objects contained in an ndi.dataset
            % object NDI_DATASET_OBJ. REF_LIST is a cell array of reference strings, and
            % ID_LIST is a cell array of unique identifier strings. The nth entry of
            % REF_LIST corresponds to the Nth entry of ID_LIST (that is, REF_LIST{n} is the
            % reference that corresponds to the ndi.session with unique identifier ID_LIST{n}.
            %
            % SESSION_DOC_IDS is a cell array of the document unique ids for the 'session_in_a_dataset'
            % documents that describe the session in the dataset.
            %
            % DATASET_SESSION_DOC_ID is the document unique id for the 'session' document that
            % describes the dataset's own session (where session_id is an edge,
            % did-schema V_eta_relation_inheritance_plan.md, the dataset entity whose
            % id IS the dataset's id: ndi.v2.sessionRecord).
            %
            if isempty(ndi_dataset_obj.session_info)
                ndi_dataset_obj.build_session_info();
            end

            ref_list = {ndi_dataset_obj.session_info.session_reference};
            id_list = {ndi_dataset_obj.session_info.session_id};
            session_doc_ids = {ndi_dataset_obj.session_info.session_doc_in_dataset_id};

            dataset_session_doc_id = '';
            doc = ndi.v2.sessionRecord(ndi_dataset_obj.session.database, ndi_dataset_obj.id());
            if isscalar(doc)
                dataset_session_doc_id = doc{1}.id();
            elseif numel(doc)>1
                error('More than 1 session document for the dataset session found.');
            end

        end % session_list()

        function notes = session_notes(ndi_dataset_obj)
            % SESSION_NOTES - how a v2 dataset's sessions were listed
            %
            % NOTES = SESSION_NOTES(NDI_DATASET_OBJ)
            %
            % For a v2 dataset, a cellstr: the denominator of the listing
            % (session documents and linking relations read, sessions
            % listed),
            % then every session left out and why -- a session document not
            % included_in the dataset, a linked folder that is missing or holds
            % another session. {} for a v1 dataset.
            %
            % See also: ndi.dataset/session_list, ndi.v2.datasetSessions
            if isempty(ndi_dataset_obj.session_info)
                ndi_dataset_obj.build_session_info();
            end
            notes = ndi_dataset_obj.SessionNotes;
        end % session_notes()

        function report = same_as_report(ndi_dataset_obj)
            % SAME_AS_REPORT - what the last session joined to a v2 dataset recorded twice
            %
            % REPORT = SAME_AS_REPORT(NDI_DATASET_OBJ)
            %
            % After add_linked_session or add_ingested_session on a v2
            % dataset, a struct (ndi.v2.sameAsMatches): DENOMINATOR (the
            % entities compared), MATCHES (pairs joined on evidence that
            % names the thing, with the `same_as` relation written for each
            % in RELATION_ID, "" when it was not written: already joined, or
            % 'SameAs' false), CANDIDATES (pairs sharing only a name, or a
            % serial number with no manufacturer on both: listed for a person
            % to confirm, never written), WRITTEN (how many relations were
            % written) and NOTES. [] before any session was joined through
            % this object.
            %
            % See also: ndi.v2.sameAsMatches, ndi.entity/sameAs
            report = ndi_dataset_obj.SameAsReport;
        end % same_as_report()

        function p = getpath(ndi_dataset_obj)
            % GETPATH - Return the path of the dataset
            %
            %   P = GETPATH(NDI_DATASET_OBJ)
            %
            % Returns the path of an ndi.dataset object.
            %
            % The path is some sort of reference to the storage location of
            % the dataset. This might be a URL, or a file directory, depending upon
            % the subclass.
            %
            % In the ndi.dataset class, this returns empty.
            %
            % See also: ndidataset.
            p = ndi_dataset_obj.session.getpath();
        end

        % database methods

        function ndi_dataset_obj = database_add(ndi_dataset_obj, document, options)
            %DATABASE_ADD - Add an ndi.document to an ndi.dataset object
            %
            % NDI_DATASET_OBJ = DATABASE_ADD(NDI_DATASET_OBJ, NDI_DOCUMENT_OBJ, ...)
            %
            % Adds the ndi.document NDI_DOCUMENT_OBJ to the ndi.dataset NDI_DATASET_OBJ.
            % NDI_DOCUMENT_OBJ can also be a cell array of ndi.document objects, which will
            % all be added in turn.
            %
            % If the base.session_id of each NDI_DOCUMENT_OBJ matches one of the sessions
            % in the DATASET, the document will be added to that session. If the base.session_id of
            % the document matches the id of the NDI_DATASET_OBJ, it will be added to the dataset
            % instead of one of the invidiual sessions.
            %
            % A stated v2 document (no session id) that belongs to a LINKED
            % session is added through that session, so it is written to the
            % session's folder (did-schema did_v2_go_forward_class_audit.md,
            % Decided by Jess Haley, 2026-12-27 [a linked session's documents
            % are written to its folder]: "only dataset-level documents and
            % the link itself are written to the dataset's database";
            % VH-Lab/NDI-matlab#1477). It belongs to that session when what
            % it points at is the session, is held by the session's folder,
            % or is a document of the same call that belongs to it; a
            % `participates in` (or other placing) relation to the session
            % places its child (ndi.v2.linkedHomes). Any other stated
            % document is added to the dataset's database, as before.
            %
            % The database can be queried by calling NDI_DATASET_OBJ/SEARCH
            %
            % This function also takes parameters as name/value pairs that modify its behavior:
            % Parameter (default)        | Description
            % --------------------------------------------------------------------------------
            % RestoreDeletedId (false)   | Allow a document whose ID was previously deleted
            %                            |   to be added again. Use only when restoring that
            %                            |   same document, e.g. from the cloud (issue #1238).
            %
            % See also: ndi.dataset/database_search(), ndi.dataset/database_rm()
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                document
                options.RestoreDeletedId (1,1) logical = false
            end
            if ~iscell(document)
                document = {document};
            end

            ndi_session_ids_here = {};
            for i=1:numel(document)
                ndi_session_ids_here{end+1} = document{i}.session_id();
            end
            % a stated v2 document (no session id) is stored in the
            % dataset's database, its index recording its sessions; one
            % that belongs to a LINKED session is written to that
            % session's folder instead ([a linked session's documents are
            % written to its folder], Jess Haley, 2026-12-27)
            ndi_session_ids_here = ndi_dataset_obj.homeSessionIds(document, ndi_session_ids_here, false);
            ndi_session_ids_here = ndi_dataset_obj.linkedHomeSessionIds(document, ndi_session_ids_here);

            usession_ids = setdiff(unique(ndi_session_ids_here),ndi.session.empty_id());

            s = {};
            % make sure all documents have a home before doing anything else
            for i=1:numel(usession_ids)
                if ~strcmp(usession_ids{i},ndi_dataset_obj.id())
                    s{i} = ndi_dataset_obj.open_session(usession_ids{i});
                else
                    s{i} = ndi_dataset_obj.session;
                end
            end

            % now add them in turn
            for i=1:numel(usession_ids)
                indexes = find( strcmp(usession_ids{i},ndi_session_ids_here) | strcmp(ndi.session.empty_id(),ndi_session_ids_here));
                s{i}.database_add(document(indexes), ...
                    'RestoreDeletedId', options.RestoreDeletedId);
                mksqlite('close'); % TODO: update ndi.session with a close database files method                
            end
        end % database_add

        function ndi_dataset_obj = database_rm(ndi_dataset_obj, doc_unique_id, options)
            % DATABASE_RM - Remove an ndi.document with a given document ID from a dataset
            %
            % NDI_DATASET_OBJ = DATABASE_RM(NDI_DATASET_OBJ, DOC_UNIQUE_ID)
            %   or
            % NDI_DATASET_OBJ = DATABASE_RM(NDI_DATASET_OBJ, DOC)
            %
            % Removes an ndi.document with document id DOC_UNIQUE_ID from the
            % NDI_DATASET_OBJ database. In the second form, if an ndi.document or cell array
            % of NDI_DOCUMENTS is passed for DOC, then the document unique ids are retrieved
            % and they are removed in turn.  If DOC/DOC_UNIQUE_ID is empty, no action is
            % taken.
            %
            % If the base.session_id of each NDI_DOCUMENT_OBJ matches one of the linked sessions
            % in the DATASET, the document will be removed from the linked session. If the linked
            % session is opened individually, the document will have been removed.
            %
            % Each document is removed from its HOME database, the one that
            % holds it (did-schema did_v2_go_forward_class_audit.md, Decided
            % by Jess Haley, 2026-12-26 [linked-session search follows
            % home-database writes]: "Writes route by home database first";
            % VH-Lab/NDI-matlab#1477). A stated v2 document (no session id)
            % that the dataset's database does not hold is removed through
            % the LINKED session whose folder's database holds it (before,
            % it was looked for in the dataset's database only, and with
            % ErrIfNotFound false left in place without a word); one the
            % dataset's database holds is removed there, through the
            % session its session index lists, whose own DATABASE_RM routes
            % it home (ndi.session/homeDatabase).
            %
            % This function also takes parameters as name/value pairs that modify its behavior:
            % Parameter (default)        | Description
            % --------------------------------------------------------------------------------
            % ErrIfNotFound (false)      | Produce an error if an ID to be deleted is not found.
            %
            % See also: ndi.dataset/database_add(), ndi.dataset/database_search()

            arguments
                ndi_dataset_obj (1,1) {mustBeA(ndi_dataset_obj,"ndi.dataset")}
                doc_unique_id {mustBeA(doc_unique_id,["cell" "ndi.document","string","char"])}
                options.ErrIfNotFound (1,1) logical = false
            end

            doc_input = ndi.session.docinput2docs(ndi_dataset_obj, doc_unique_id); % make sure we have docs
            ndi_session_ids_here = {};
            for i=1:numel(doc_input)
                ndi_session_ids_here{i} = doc_input{i}.session_id();
            end
            % a stated v2 document (no session id) is removed through a
            % session it is a member of, else through the dataset's own;
            % one only a linked session's folder holds, through that session
            % (its home database)
            ndi_session_ids_here = ndi_dataset_obj.storedHomeSessionIds(doc_input, ndi_session_ids_here);

            usession_ids = setdiff(unique(ndi_session_ids_here),ndi.session.empty_id());

            s = {};
            % make sure all documents have a home before doing anything else
            for i=1:numel(usession_ids)
                if ~strcmp(usession_ids{i},ndi_dataset_obj.id())
                    s{i} = ndi_dataset_obj.open_session(usession_ids{i});
                else
                    s{i} = ndi_dataset_obj.session;
                end
            end

            % now remove them in turn
            for i=1:numel(usession_ids)
                indexes = find( strcmp(usession_ids{i},ndi_session_ids_here) | strcmp(ndi.session.empty_id(),ndi_session_ids_here));
                s{i}.database_rm(doc_input(indexes),'ErrIfNotFound',options.ErrIfNotFound);
                mksqlite('close'); % TODO: update ndi.session with a close database files method                
            end
        end % database_rm

        function report = database_release(ndi_dataset_obj, name, options)
            % DATABASE_RELEASE - freeze every database of a v2 dataset as release NAME
            %
            % REPORT = DATABASE_RELEASE(NDI_DATASET_OBJ, NAME, 'Note', TEXT)
            % makes release NAME in every database the dataset holds its
            % documents in (V2WRITERSTORES): its own database first, then the
            % folder database of each LINKED session ([a linked session's
            % documents are written to its folder], Jess Haley, 2026-12-27).
            % Each database's release is its own did2.database.sqlitedb
            % createRelease; together they are the dataset's release.
            %
            % A release waits for staged terms and staged bindings in use
            % ([v2 writer design], 2026-12-18: "a release refuses staged
            % terms"; [adding a value to a fixed list is a widening], Jess
            % Haley, 2026-12-21: "a release waits for it like any staged
            % term"). Every database is checked BEFORE any release is made:
            % a staged term held by a current document
            % (stagedTermsInUse), or an open staged binding with a current,
            % not retracted user (stagedBindingsInUse), in ANY of them
            % refuses the whole release, with one combined list
            % (ndi:dataset:stagedTerms, ndi:dataset:stagedBindings), and a
            % NAME already used in any of them is refused
            % (ndi:dataset:releaseExists). Nothing is recorded then.
            %
            % REPORT, denominators first: `databases` (how many were
            % checked and released), and `releases`, one per database:
            % `sessionId` ('' for the dataset's own), `release`,
            % `documents`, `created_at`.
            %
            % Builder's choices: a release made in an earlier database stays
            % if a later createRelease fails after the checks (a race with
            % another writer); the error says which databases hold it.
            arguments
                ndi_dataset_obj
                name {mustBeTextScalar, mustBeNonzeroLengthText}
                options.Note {mustBeTextScalar} = ''
            end
            name = char(name);
            stores = ndi_dataset_obj.v2WriterStores();
            termParts = {};
            bindingParts = {};
            nDocs = 0;
            for k = 1:numel(stores)
                db = stores(k).db;
                where = ndi.dataset.storeLabel(stores(k).sessionId);
                rels = db.releases();
                if any(strcmp({rels.name}, name))
                    error('ndi:dataset:releaseExists', ...
                        'A release named "%s" already exists in %s.', name, where);
                end
                st = db.stagedTermsInUse();
                for m = 1:numel(st.terms)
                    termParts{end+1} = sprintf('%s: "%s" in %d document(s)', where, ...
                        st.terms(m).name, st.terms(m).documents); %#ok<AGROW>
                end
                if ismember('stagedBindingsInUse', methods(db))
                    sb = db.stagedBindingsInUse();
                    for m = 1:numel(sb.bindings)
                        x = sb.bindings(m);
                        bindingParts{end+1} = sprintf('%s: %s (%s) in %d document(s)', where, ...
                            x.key, x.kind, x.documents); %#ok<AGROW>
                        nDocs = nDocs + x.documents;
                    end
                end
            end
            if ~isempty(termParts)
                error('ndi:dataset:stagedTerms', ...
                    ['Release "%s" is refused: %d staged term use(s) across the dataset''s ' ...
                     'databases. Register each term and write the documents again. %s'], ...
                    name, numel(termParts), strjoin(termParts, '; '));
            end
            if ~isempty(bindingParts)
                error('ndi:dataset:stagedBindings', ...
                    ['Release "%s" is refused: %d open staged binding(s) are used by %d ' ...
                     'document(s) across the dataset''s databases. Register each binding and ' ...
                     'resolve it (ndi.v2.resolveStagedBindings). %s'], ...
                    name, numel(bindingParts), nDocs, strjoin(bindingParts, '; '));
            end
            rel = struct('sessionId', {}, 'release', {}, 'documents', {}, 'created_at', {});
            for k = 1:numel(stores)
                try
                    r = stores(k).db.createRelease(name, 'Note', char(options.Note));
                catch err
                    made = strjoin(cellfun(@ndi.dataset.storeLabel, {rel.sessionId}, ...
                        'UniformOutput', false), ', ');
                    if isempty(made)
                        made = 'none';
                    end
                    error('ndi:dataset:releasePartial', ...
                        'Release "%s" failed in %s (%s); it was made in: %s.', name, ...
                        ndi.dataset.storeLabel(stores(k).sessionId), err.message, made);
                end
                rel(end+1) = struct('sessionId', char(stores(k).sessionId), 'release', r.release, ...
                    'documents', r.documents, 'created_at', r.created_at); %#ok<AGROW>
            end
            report = struct('databases', numel(stores), 'releases', rel);
        end % database_release()

        function [ndi_document_obj, counts] = database_search(ndi_dataset_obj, searchparameters, options)
            % DATABASE_SEARCH - Search for an ndi.document in a database of an ndi.dataset object
            %
            % NDI_DOCUMENT_OBJ = DATABASE_SEARCH(NDI_DATASET_OBJ, SEARCHPARAMETERS)
            %
            % Given search parameters, which is an ndi.query object, the whole
            % dataset is searched: the dataset's database and the database of
            % every LINKED session. Matches are returned in a cell list
            % NDI_DOCUMENT_OBJ.
            %
            % NDI_DOCUMENT_OBJ = DATABASE_SEARCH(..., 'Study', ID, 'Session', ID, 'Epoch', ID)
            % keeps only the documents in that study, session or epoch
            % (did-schema did_v2_go_forward_class_audit.md, Decided by Jess
            % Haley, 2026-12-22 [NDI reads by dataset, with units as
            % filters]: "NDI searches the dataset, with study, session and
            % epoch as filters served by a membership cache"). Each takes an
            % id or a list of ids (a document passes when it is in any of
            % them); the filters given are combined with AND. Membership is
            % DID-matlab's cache (VH-Lab/DID-matlab#727): a session filter is
            % the session index (did2 `member_of_session`, the restriction
            % ndi.session/database_search applies); an epoch or a study
            % filter is did2.database.sqlitedb/unitMembers, across a linked
            % session's database too (ndi.v2.unitMemberIds). MEMBERSHIP
            % PASSES UPWARD ONLY ([time places statements, participation
            % places entities]): a document placed in an epoch is in the
            % epoch's session and in every study the session is part of; a
            % document of a session is in none of its epochs. The upward
            % closure is computed when read, never stored.
            %
            % On a v1 (not did2) dataset, 'Session' is base.session_id, as a
            % v1 session searches; 'Study' and 'Epoch' error with
            % NDI:dataset:noUnitIndex, since a v1 database keeps no such
            % membership. With no filter the search is exactly as before.
            %
            % [NDI_DOCUMENT_OBJ, COUNTS] = DATABASE_SEARCH(...) also returns
            % the matches counted by layout (ndi.v2.layoutCounts), as
            % ndi.session/database_search does.
            %
            % NDI_DOCUMENT_OBJ = DATABASE_SEARCH(..., 'IncludeRetracted', true)
            % also returns the matching documents that are retracted (a v2
            % database's search leaves them out): the read a link follows
            % (ndi.v2.getDocument), which shows a retracted target with its
            % `retracted` true and its reason in `version_reason` ([v2 writer
            % design], Jess Haley, 2026-12-18). It is not taken with a Study,
            % Session or Epoch filter (NDI:dataset:includeRetractedFiltered).
            %
            % See also: ndi.dataset/database_add(), ndi.dataset/database_rm(),
            % ndi.session/database_search(), ndi.v2.unitMemberIds
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                searchparameters
                options.Study = {}
                options.Session = {}
                options.Epoch = {}
                options.IncludeRetracted (1,1) logical = false
            end
            f = struct('Study', {idList(options.Study, 'Study')}, ...
                'Session', {idList(options.Session, 'Session')}, ...
                'Epoch', {idList(options.Epoch, 'Epoch')});
            if ~isempty(f.Study) || ~isempty(f.Session) || ~isempty(f.Epoch)
                if options.IncludeRetracted
                    error('NDI:dataset:includeRetractedFiltered', ...
                        ['IncludeRetracted is the read a link follows, by id; it is not ' ...
                         'taken with a Study, Session or Epoch filter.']);
                end
                ndi_document_obj = ndi_dataset_obj.filteredSearch(searchparameters, f);
                if nargout > 1
                    counts = ndi.v2.layoutCounts(ndi_document_obj);
                end
                return;
            end
            ndi_document_obj = ndi.session.searchIn(ndi_dataset_obj.session.database, ...
                searchparameters, options.IncludeRetracted);
            open_linked_sessions(ndi_dataset_obj);
            match = find([ndi_dataset_obj.session_info.is_linked]);
            for i=1:numel(match)
                % the linked session's FOLDER, restricted to the session: its
                % view (ndi.session/database_search) also holds the dataset
                % database's members of the session (option (b) of
                % [linked-session search follows home-database writes], Jess
                % Haley, 2026-12-26), which the search above found already
                Si = ndi_dataset_obj.session_array(match(i)).session;
                ndi_document_obj = cat(2,ndi_document_obj,...
                    reshape(ndi.session.searchIn(Si.database, Si.inSessionQuery(searchparameters), ...
                    options.IncludeRetracted), 1, []));
                mksqlite('close'); % TODO: update ndi.session with a close database files method
            end
            % each document once
            ndi_document_obj = ndi.dataset.onceEach(ndi_document_obj);
            if nargout > 1
                counts = ndi.v2.layoutCounts(ndi_document_obj);
            end
        end % database_search();

        function subjects = getsubjects(ndi_dataset_obj)
            % GETSUBJECTS - Return the v1-style subject documents of the dataset
            %
            % SUBJECTS = GETSUBJECTS(NDI_DATASET_OBJ)
            %
            % Returns a cell array of ndi.document: the subjects as a v1
            % dataset has them. On a v1 database that is every `subject`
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
            %   ndi.entity.search(NDI_DATASET_OBJ, {'type', ndi.v2.subjectTypes()})
            % and every entity, the apparatus included, is
            %   ndi.entity.search(NDI_DATASET_OBJ, {'type', '*'})
            %
            % See also: ndi.entity.search, ndi.v2.subjectTypes,
            % ndi.vintage.subjectDocs
            subjects = ndi.vintage.subjectDocs(ndi_dataset_obj);
        end % getsubjects()

        function ndi_binarydoc_obj = database_openbinarydoc(ndi_dataset_obj, ndi_document_or_id, filename, options)
            % DATABASE_OPENBINARYDOC - open the ndi.database.binarydoc channel of an ndi.document
            %
            % NDI_BINARYDOC_OBJ = DATABASE_OPENBINARYDOC(NDI_DATASET_OBJ, NDI_DOCUMENT_OR_ID, FILENAME, ...)
            %
            %  Return the open ndi.database.binarydoc object that corresponds to an ndi.document and
            %  NDI_DOCUMENT_OR_ID can be either the document id of an ndi.document or an ndi.document object itself.
            %  The document is opened for reading only. Document binary streams may not be edited once the
            %  document is added to the database.
            %
            %  Note that this NDI_BINARYDOC_OBJ must be closed with ndi.dataset/CLOSEBINARYDOC.
            %
            %  This function takes name/value pairs that modify its behavior.
            %  Parameter (default)     | Description
            %  ------------------------------------------------------------------
            %  autoClose (true)       | Automatically close the file when the returned object goes out of scope.
            %
                arguments
                    ndi_dataset_obj
                    ndi_document_or_id
                    filename
                    options.autoClose (1,1) logical = true
                end

                doc_input = ndi.session.docinput2docs(ndi_dataset_obj, ndi_document_or_id);
                if ~isempty(doc_input)
                    doc = doc_input{1};
                    session_id = doc.session_id();
                    % where membership is stated a v2 document stores no
                    % session id: its session is the one the dataset's
                    % session index lists (homeSessionIds, as document_session
                    % reads it; did-schema [session membership is stated, not
                    % stored], Jess Haley, 2026-11-30)
                    session_id = ndi_dataset_obj.binaryDocSessionId(doc, session_id);

                    % session matches one of the linked sessions
                    if ~strcmp(session_id, ndi_dataset_obj.id())
                        try
                            ndi_session_obj = ndi_dataset_obj.open_session(session_id);
                            ndi_binarydoc_obj = ndi_session_obj.database_openbinarydoc(doc, filename, 'autoClose', options.autoClose);
                            ndi_dataset_obj.rememberBinaryDocSession(ndi_binarydoc_obj, ndi_session_obj);
                            return;
                        catch
                            % if we can't open it or something goes wrong, fall back to current behavior
                        end
                    end
                end

                ndi_binarydoc_obj = ndi_dataset_obj.session.database_openbinarydoc(ndi_document_or_id, filename, 'autoClose', options.autoClose);

        end % database_openbinarydoc

        function [tf, file_path] = database_existbinarydoc(ndi_dataset_obj, ndi_document_or_id, filename)
            % DATABASE_EXISTBINARYDOC - checks if an ndi.database.binarydoc exists for an ndi.document
            %
            % [TF, FILE_PATH] = DATABASE_EXISTBINARYDOC(NDI_DATASET_OBJ, NDI_DOCUMENT_OR_ID, FILENAME)
            %
            %  Return a boolean flag (TF) indicating if a binary document
            %  exists for an ndi.document and, if it exists, the full file
            %  path (FILE_PATH) to the file where the binary data is stored.

            doc_input = ndi.session.docinput2docs(ndi_dataset_obj, ndi_document_or_id);
            if ~isempty(doc_input)
                doc = doc_input{1};
                session_id = doc.session_id();
                % where membership is stated, the session the dataset's
                % session index lists (homeSessionIds, as document_session
                % and database_openbinarydoc read it)
                session_id = ndi_dataset_obj.binaryDocSessionId(doc, session_id);
                if ~strcmp(session_id, ndi_dataset_obj.id())
                    % session matches one of the linked sessions
                    % (actually docinput2docs found it, so it's either in dataset or linked session)
                    try
                        s = ndi_dataset_obj.open_session(session_id);
                        [tf, file_path] = s.database_existbinarydoc(doc, filename);
                        return;
                    catch
                        % if we can't open it or something goes wrong, fall back to current behavior
                    end
                end
            end

            [tf, file_path] = ndi_dataset_obj.session.database_existbinarydoc(ndi_document_or_id, filename);
        end

        function [ndi_binarydoc_obj] = database_closebinarydoc(ndi_dataset_obj, ndi_binarydoc_obj)
            % DATABASE_CLOSEBINARYDOC - close an ndi.database.binarydoc
            %
            % [NDI_BINARYDOC_OBJ] = DATABASE_CLOSEBINARYDOC(NDI_DATASET_OBJ, NDI_BINARYDOC_OBJ)
            %
            % Close and lock an NDI_BINARYDOC_OBJ. The NDI_BINARYDOC_OBJ must be
            % unlocked in the database, which is why it is necessary to call this
            % function through the dataset object.
            %
            % When database_openbinarydoc dispatched to a linked/member session
            % (because the doc's session_id was not the dataset's own), the
            % returned handle was remembered in BinaryDocSessions so this close
            % goes to that same session's database driver and autoclose listener
            % map. Without that lookup the close would always go to the dataset's
            % internal session and the linked session's DID lock would leak (#509).
            % Falls back to the internal session when no owning session is
            % recorded, matching prior behavior.
            owningSession = ndi_dataset_obj.lookupBinaryDocSession(ndi_binarydoc_obj);
            if isempty(owningSession)
                owningSession = ndi_dataset_obj.session;
            end
            ndi_dataset_obj.forgetBinaryDocSession(ndi_binarydoc_obj);
            ndi_binarydoc_obj = owningSession.database_closebinarydoc(ndi_binarydoc_obj);
        end % database_closebinarydoc

        function ndi_session_obj = document_session(ndi_dataset_obj, ndi_document_obj)
            % DOCUMENT_SESSION return the ndi.session of an ndi.document object in an ndi.dataset
            %
            % NDI_SESSION_OBJ = DOCUMENT_SESSION(NDI_DATASET_OBJ, NDI_DOCUMENT_OBJ)
            %
            % Given an ndi.document, return an open ndi.session object that contains the
            % the document.
            %
            session_id = ndi_document_obj.session_id();
            session_id = ndi_dataset_obj.homeSessionIds({ndi_document_obj}, {session_id}, true);
            session_id = session_id{1};
            if strcmp(session_id, ndi_dataset_obj.id())
                ndi_session_obj = ndi_dataset_obj.session;
            else
                ndi_session_obj = ndi_dataset_obj.open_session(session_id);
            end
        end % document_session()

    end % methods

    methods (Static, Hidden)
        function t = storeLabel(sessionId)
            % STORELABEL - how DATABASE_RELEASE names one of a dataset's databases
            if isempty(sessionId)
                t = 'the dataset''s database';
            else
                t = sprintf('the folder of linked session %s', char(sessionId));
            end
        end % storeLabel()

        function q = anyQuery(qs)
            % ANYQUERY - the OR of a cell of queries, nested log2(N) deep
            while numel(qs) > 1
                n = floor(numel(qs) / 2);
                nx = cell(1, ceil(numel(qs) / 2));
                for i = 1:n
                    nx{i} = qs{2*i - 1} | qs{2*i};
                end
                if mod(numel(qs), 2)
                    nx{end} = qs{end};
                end
                qs = nx;
            end
            q = qs{1};
        end % anyQuery()

        function docs = onceEach(docs)
            % ONCEEACH - each document once, by id, in the order first found
            if isempty(docs)
                docs = {};
                return;
            end
            ids = cellfun(@(d) char(d.id()), docs, 'UniformOutput', false);
            [~, first] = unique(ids, 'stable');
            docs = docs(sort(first));
        end % onceEach()
    end

    methods (Static)
        function [new_docs] = repairDatasetSessionInfo(ndi_dataset_obj, doc, options)
            % REPAIRDATASETSESSIONINFO - Break out dataset_session_info into individual session_in_a_dataset documents
            %
            % [NEW_DOCS] = ndi.dataset.repairDatasetSessionInfo(NDI_DATASET_OBJ, DOC, 'DryRun', [true|false])
            %
            % Checks to see if NDI_DATASET_OBJ has a dataset_session_info document. If so, it breaks
            % the information out into new individual session_in_a_dataset documents.
            %
            % DOC should be an ndi.document of type 'dataset_session_info'.
            %
            % If 'DryRun' is false (default), it deletes the dataset_session_info document and adds
            % the new session_in_a_dataset documents.
            %
            % If 'DryRun' is true, it only returns the new documents that would be added.

            arguments
                ndi_dataset_obj (1,1) {mustBeA(ndi_dataset_obj, 'ndi.dataset')}
                doc {mustBeA(doc,{'cell','ndi.document','did.document'})}
                options.DryRun (1,1) logical = false
            end

            new_docs = {};

            if ~iscell(doc)
                doc = {doc};
            end

            if numel(doc)>1
                 error(['Found too many dataset session info documents (' int2str(numel(doc)) ') for dataset ' ndi_dataset_obj.id() '.']);
            end

            currentDatasetID = doc{1}.session_id();
            dataset_session_info_struct = doc{1}.document_properties.dataset_session_info.dataset_session_info;

            if isstruct(dataset_session_info_struct)
                 fields_to_copy = {'session_id','session_reference','is_linked','session_creator',...
                    'session_creator_input1','session_creator_input2','session_creator_input3',...
                    'session_creator_input4','session_creator_input5','session_creator_input6'};

                 for i = 1:numel(dataset_session_info_struct)
                     s = dataset_session_info_struct(i);
                     doc_struct = struct();
                     for f = 1:numel(fields_to_copy)
                        fn = fields_to_copy{f};
                        if isfield(s, fn)
                            doc_struct.(fn) = s.(fn);
                        else
                             if strcmp(fn, 'is_linked')
                                 doc_struct.(fn) = 0;
                             else
                                 doc_struct.(fn) = '';
                             end
                        end
                     end

                     new_doc = ndi.document('session_in_a_dataset', 'session_in_a_dataset', doc_struct);
                     new_doc = new_doc.set_session_id(currentDatasetID);
                     
                     new_docs{end+1} = new_doc;
                 end
            end

            if ~options.DryRun
                 if ~isempty(new_docs)
                     ndi_dataset_obj.database_add(new_docs);
                 end
                 ndi_dataset_obj.database_rm(doc{1});
            end
        end

        function new_doc = addSessionInfoToDataset(ndi_dataset_obj, session_info)
             % ADDSESSIONINFOTODATASET - Add a session_in_a_dataset document to the dataset
             %
             % NEW_DOC = ndi.dataset.addSessionInfoToDataset(NDI_DATASET_OBJ, SESSION_INFO)
             %
             % Creates a new 'session_in_a_dataset' document based on the SESSION_INFO structure
             % and adds it to the NDI_DATASET_OBJ's internal session database. The document's
             % base.session_id is set to the dataset's ID.

             new_doc = ndi.document('session_in_a_dataset', 'session_in_a_dataset', session_info);
             new_doc = new_doc.set_session_id(ndi_dataset_obj.id());
             ndi_dataset_obj.session.database_add(new_doc);
        end

        function removeSessionInfoFromDataset(ndi_dataset_obj, session_id)
             % REMOVESESSIONINFOFROMDATASET - Remove session_in_a_dataset document(s) for a given session ID
             %
             % ndi.dataset.removeSessionInfoFromDataset(NDI_DATASET_OBJ, SESSION_ID)
             %
             % Searches for 'session_in_a_dataset' documents that match the given SESSION_ID
             % (and belong to the dataset's session ID) and removes them from the database.

             q = ndi.query('session_in_a_dataset.session_id', 'exact_string', session_id) & ...
                 ndi.query('base.session_id', 'exact_string', ndi_dataset_obj.id());
             docs = ndi_dataset_obj.session.database_search(q);
             if ~isempty(docs)
                 ndi_dataset_obj.session.database_rm(docs);
             end
        end

        function [b,errmsg] = copySessionToDataset(ndi_session_obj, ndi_dataset_obj, options)
            % COPYSESSIONTODATASET - copy an ingested ndi.session to an ndi.dataset
            %
            % [B,ERRMSG] = ndi.dataset.copySessionToDataset(NDI_SESSION_OBJ, NDI_DATASET_OBJ)
            % [B,ERRMSG] = ndi.dataset.copySessionToDataset(..., 'skipDuplicateCheck', true)
            %
            % Copy the database documents of an ndi.session object to an ndi.dataset object.
            %
            % B is 1 if the operation succeeds and 0 otherwise. The copying process
            % temporarily requires 2 times the total disk space occupied by NDI_SESSION_OBJ,
            % and, long-term, requires 1 times the total disk space occupied by
            % NDI_SESSION_OBJ, which is stored in NDI_DATASET_OBJ.
            %
            % Options:
            %   skipDuplicateCheck (false) - If true, skip the check that prevents
            %       copying a session that is already in the dataset. Used internally
            %       by convertLinkedSessionToIngested when the session is already
            %       linked (and thus already appears in session_list) but its
            %       documents have not yet been copied.
            %   ReferenceInPlace (true) - If true, the session's files are copied
            %       directly from the source session into the dataset, without
            %       first staging a second copy in a temporary directory. This
            %       removes the transient 2x disk-space requirement (and the
            %       dependence on the volume that holds tempdir having room for
            %       the whole session). Files that are not on the local
            %       filesystem fall back to staging automatically. Set to false
            %       to force the old staged copy. See
            %       ndi.database.fun.extract_docs_files.
            %

            arguments
                ndi_session_obj (1,1) ndi.session
                ndi_dataset_obj (1,1) ndi.dataset
                options.skipDuplicateCheck (1,1) logical = false
                options.ReferenceInPlace (1,1) logical = true
            end

            b = 1;
            errmsg = '';

            % Step 1, check to make sure we haven't previously copied the documents

            if ~options.skipDuplicateCheck
                [~,session_ids] = ndi_dataset_obj.session_list();

                match = strcmp(ndi_session_obj.id(), session_ids);

                if any(match)
                    b = 0;
                    errmsg = ['Session with ID ' ndi_session_obj.id() ...
                        ' and reference ' ndi_session_obj.reference ...
                        ' is already a part of ndi.dataset with ID ' ...
                        ndi_dataset_obj.id() ' and reference ' ndi_dataset_obj.reference '.'];
                    return;
                end
            end

            % Step 2, make a copy of all the documents

            [docs,~] = ndi.database.fun.extract_docs_files(ndi_session_obj, '', ...
                'ReferenceInPlace', options.ReferenceInPlace);

            % what we want is to make a surrogate ndi.session.dir with path matching the dataset path
            % for this, we need to make sure the ndi.session.dir creator doesn't read its session_id or reference from the database
            % this needs to be true at ANY time, when it is opened again later

            are_empty_session_id_docs = 0;

            for i=1:numel(docs)
                if isempty(docs{i}.session_id())
                    are_empty_session_id_docs = are_empty_session_id_docs + 1;
                    docs{i} = docs{i}.set_session_id(ndi_session_obj.id());
                end
            end

            if are_empty_session_id_docs>0
                warning(['Found ' int2str(are_empty_session_id_docs) ' documents with empty session_id. Setting them to match the current session.']);
            end

            ndi_session_surrogate = ndi.session.dir(ndi_session_obj.reference, ndi_dataset_obj.getpath(), ndi_session_obj.id());

            ndi_session_surrogate.database_add(docs);
        end
    end % methods (Static)

    methods (Hidden)
        function [hCleanup, filename] = open_database(ndi_dataset_obj)
            [hCleanup, filename] = ndi_dataset_obj.session.open_database();
        end

        function db = v2WriterDb(ndi_dataset_obj)
            % V2WRITERDB - the did2.database.sqlitedb the v2 writer writes into
            % (ndi.v2.writer.context; [v2 writer design], Jess Haley, 2026-12-18)
            if ~ndi_dataset_obj.isV2()
                error('ndi:v2:writer:notV2', ...
                    'Dataset %s has no v2 database: the v2 writer writes only into a v2 database.', ...
                    ndi_dataset_obj.id());
            end
            db = ndi_dataset_obj.v2Db();
        end

        function stores = v2WriterStores(ndi_dataset_obj)
            % V2WRITERSTORES - every database the v2 writer reads and writes for this dataset
            %
            % STORES = V2WRITERSTORES(NDI_DATASET_OBJ) is a struct array,
            % `sessionId` and `db` (a did2.database.sqlitedb): first the
            % dataset's own database (sessionId ''), then the folder database
            % of each LINKED session with a v2 database (sessionId its id).
            % did-schema did_v2_go_forward_class_audit.md, Decided by Jess
            % Haley, 2026-12-27 [a linked session's documents are written to
            % its folder] ("whether it is added through the session, the
            % dataset or the v2 writer"); VH-Lab/NDI-matlab#1477. Read by
            % ndi.v2.writer.context (CTX.stores).
            stores = struct('sessionId', '', 'db', ndi_dataset_obj.v2WriterDb());
            L = ndi_dataset_obj.linkedStores();
            for k = 1:numel(L)
                stores(end+1) = struct('sessionId', L(k).id, 'db', L(k).session.database.db); %#ok<AGROW>
            end
        end % v2WriterStores()

        function L = linkedStores(ndi_dataset_obj)
            % LINKEDSTORES - this dataset's LINKED sessions whose folder holds a v2 database
            %
            % L = LINKEDSTORES(NDI_DATASET_OBJ) is a struct array, `id` (the
            % session's id), `session` (the ndi.session, opened through this
            % dataset) and `holds` (TF = F(ID): does its folder's database
            % hold a document with that id, a read by key). Empty for a
            % dataset that is not v2 or links no session. The sessions are
            % opened (OPEN_SESSION) if they are not open yet.
            L = struct('id', {}, 'session', {}, 'holds', {});
            if ~ndi_dataset_obj.isV2()
                return;
            end
            if isempty(ndi_dataset_obj.session_info)
                ndi_dataset_obj.build_session_info();
            end
            if isempty(ndi_dataset_obj.session_info)
                return;
            end
            linked = find(logical([ndi_dataset_obj.session_info.is_linked]));
            v2 = 'ndi.database.implementations.database.did2sqlite';
            for k = linked
                sid = char(ndi_dataset_obj.session_info(k).session_id);
                S = ndi_dataset_obj.open_session(sid);
                if isa(S.database, v2)
                    sdb = S.database;
                    L(end+1) = struct('id', sid, 'session', S, 'holds', @(id) sdb.has(id)); %#ok<AGROW>
                end
            end
        end % linkedStores()

        function sids = linkedHomeSessionIds(ndi_dataset_obj, docs, sids)
            % LINKEDHOMESESSIONIDS - send a linked session's new stated documents to its folder
            %
            % SIDS = LINKEDHOMESESSIONIDS(NDI_DATASET_OBJ, DOCS, SIDS): SIDS
            % (HOMESESSIONIDS(DOCS, SIDS, false): each document's session id,
            % the dataset's own for a stated v2 document) with the entry of
            % every stated v2 document that was given the dataset's own id
            % replaced by the id of the LINKED session it belongs to
            % (ndi.v2.linkedHomes: what it points at is that session, or is
            % held by that session's folder, or is a document of the same
            % call that belongs to it; a placing relation places its child).
            % did-schema did_v2_go_forward_class_audit.md, Decided by Jess
            % Haley, 2026-12-27 [a linked session's documents are written to
            % its folder]: "only dataset-level documents and the link itself
            % are written to the dataset's database"; VH-Lab/NDI-matlab#1477.
            % A document the dataset's database already holds is left to it
            % (its home). Unchanged for a dataset that links no v2 session.
            stated = ndi.session.statedDocuments(docs, sids);
            ask = stated & strcmp(sids, ndi_dataset_obj.id());
            if ~any(ask)
                return;
            end
            L = ndi_dataset_obj.linkedStores();
            if isempty(L)
                return;
            end
            % the relations that place their child in the parent's
            % sessions, and an epoch's isPartOf its session (as
            % ndi.v2.writer.context's epochPlacing)
            placing = unique([ndi.v2.placingNodes(), {'schema:isPartOf'}], 'stable');
            homes = ndi.v2.linkedHomes(docs, rmfield(L, 'session'), placing);
            db = ndi_dataset_obj.session.database;
            for k = reshape(find(ask), 1, [])
                if ~isempty(homes{k}) && ~db.has(docs{k}.id())
                    sids{k} = homes{k};
                end
            end
        end % linkedHomeSessionIds()
    end

    methods (Access=protected)

        function build_session_info(ndi_dataset_obj)
            % BUILD_SESSION_INFO - build the session info data structure for an ndi.dataset
            %
            % BUILD_SESSION_INFO(NDI_DATASET_OBJ)
            %
            % Builds the internal variables 'session_array' and 'session_info' for
            % an ndi.dataset object.

            q = ndi.query('','isa','dataset_session_info') & ...
                ndi.query('base.session_id','exact_string',ndi_dataset_obj.id());
            session_info_doc = ndi_dataset_obj.session.database_search(q); % we know we are searching the dataset session

            if ~isempty(session_info_doc)
                % we have the old style, let's repair it
                ndi.dataset.repairDatasetSessionInfo(ndi_dataset_obj,session_info_doc);
            end

            q2 = ndi.query('','isa','session_in_a_dataset') & ...
                ndi.query('base.session_id','exact_string',ndi_dataset_obj.id());
            session_info_doc = ndi_dataset_obj.session.database_search(q2);

            ndi_dataset_obj.session_info = did.datastructures.emptystruct('session_id','session_reference','is_linked','session_creator',...
                    'session_creator_input1','session_creator_input2','session_creator_input3',...
                    'session_creator_input4','session_creator_input5','session_creator_input6','session_doc_in_dataset_id');

            for i=1:numel(session_info_doc)
                info_here = session_info_doc{i}.document_properties.session_in_a_dataset;
                info_here.session_doc_in_dataset_id = session_info_doc{i}.id();
                % fix field order, etc?
                ndi_dataset_obj.session_info(end+1) = info_here;
            end

            opened = {};
            if isempty(session_info_doc) && ndi_dataset_obj.isV2()
                % A v2 dataset records no session_in_a_dataset documents
                % (V_eta_linked_session_plan.md, signed 2026-10-09): a session
                % is in it when its `session` entity is `included_in` the dataset
                % or a study of it. INGESTED: its documents are in this
                % database, opened from the dataset's folder. LINKED: its
                % "database linking" relation names its folder (Jess Haley
                % 2026-10-29 [linked session link details]), opened there
                % (ndi.v2.datasetSessions).
                [v2, notes] = ndi.v2.datasetSessions(ndi_dataset_obj.session.database, ...
                    ndi_dataset_obj.id(), ndi_dataset_obj.getpath());
                ndi_dataset_obj.SessionNotes = notes;
                left = notes(startsWith(notes, 'not listed') | ...
                    contains(notes, 'not included_in'));
                if ~isempty(left)
                    warning('ndi:dataset:sessionsLeftOut', '%s\n  %s', ...
                        'Some sessions of this dataset could not be listed:', strjoin(left, '\n  '));
                end
                for i = 1:numel(v2)
                    patharg = '';
                    docId = v2(i).entity_id;
                    % every session of a v2 dataset opens with ndi.session.dir;
                    % a "software class" a relation written before that line
                    % holds is not read (Decided by Jess Haley, 2026-12-16,
                    % did-schema did_v2_go_forward_class_audit.md [session
                    % membership stores no software class])
                    creator = 'ndi.session.dir';
                    if v2(i).is_linked
                        patharg = v2(i).path;
                        docId = v2(i).link_id;
                    end
                    info_here = struct('session_id', v2(i).session_id, ...
                        'session_reference', v2(i).reference, 'is_linked', double(v2(i).is_linked), ...
                        'session_creator', creator, ...
                        'session_creator_input1', v2(i).reference, ...
                        'session_creator_input2', patharg, 'session_creator_input3', '', ...
                        'session_creator_input4', '', 'session_creator_input5', '', ...
                        'session_creator_input6', '', 'session_doc_in_dataset_id', docId);
                    ndi_dataset_obj.session_info(end+1) = info_here;
                    opened{end+1} = v2(i).session; %#ok<AGROW>
                end
            elseif isempty(session_info_doc)
                % not a v2 database, and no session_in_a_dataset documents:
                % each other session document is an ingested session
                v2 = ndi_dataset_obj.session.database.search(ndi.v2.isaQuery('session'));
                for i=1:numel(v2)
                    p = v2{i}.document_properties;
                    [~, blk] = ndi.v2.kindOf(p);   % `entity` since 2026-10-08
                    if strcmp(ndi.v2.sessionIdOf(p), ndi_dataset_obj.id()) || ~isfield(p.(blk),'local_identifier')
                        continue;
                    end
                    info_here = struct('session_id', ndi.v2.sessionIdOf(p), ...
                        'session_reference', p.(blk).local_identifier, 'is_linked', 0, ...
                        'session_creator', 'ndi.session.dir', ...
                        'session_creator_input1', p.(blk).local_identifier, ...
                        'session_creator_input2', '', 'session_creator_input3', '', ...
                        'session_creator_input4', '', 'session_creator_input5', '', ...
                        'session_creator_input6', '', 'session_doc_in_dataset_id', v2{i}.id());
                    ndi_dataset_obj.session_info(end+1) = info_here;
                end
            end

            % now we have session_info structure, build the initial session_array

            ndi_dataset_obj.session_array = did.datastructures.emptystruct('session_id','session');
            for i=1:numel(ndi_dataset_obj.session_info)
                session_array_here.session_id = ndi_dataset_obj.session_info(i).session_id;
                session_array_here.session = []; % initially don't open it
                if i <= numel(opened) && ~isempty(opened{i})
                    session_array_here.session = opened{i}; % a linked session, opened to list it
                    opened{i}.datasetDatabase = ndi_dataset_obj.session.database;
                end
                ndi_dataset_obj.session_array(i) = session_array_here; % entries will match
            end
        end % build_session_info()

        function tf = isV2(ndi_dataset_obj)
            % ISV2 - is this dataset's database a v2 (did2) one?
            tf = isa(ndi_dataset_obj.session.database, ...
                'ndi.database.implementations.database.did2sqlite');
        end % isV2()

        function open_linked_sessions(ndi_dataset_obj)
            % OPEN_LINKED_SESSIONS - ensure that all linked sessions are open
            %
            % OPEN_LINKED_SESSIONS(NDI_DATASET_OBJ)
            %
            % Open all linked dataset sessions, if they are not already open.
            %
            if isempty(ndi_dataset_obj.session_info)
                ndi_dataset_obj.build_session_info();
            end

            for i=1:numel(ndi_dataset_obj.session_info)
                if ndi_dataset_obj.session_info(i).is_linked
                    if isempty(ndi_dataset_obj.session_array(i).session)
                        ndi_dataset_obj.open_session(ndi_dataset_obj.session_info(i).session_id);
                        mksqlite('close'); % TODO: update ndi.session with a close database files method
                    end
                end
            end
        end % open_linked_sessions

        function rememberBinaryDocSession(ndi_dataset_obj, ndi_binarydoc_obj, ndi_session_obj)
        %REMEMBERBINARYDOCSESSION Record which session opened a binarydoc.
        %   database_openbinarydoc calls this whenever it dispatches to
        %   a linked/member session, so that database_closebinarydoc can
        %   later route the close to that same session's autoclose
        %   listener map and database driver (#509). The key is the
        %   binarydoc's fullpathfilename -- the same key the session's
        %   autoclose map already uses, so lookups are cheap and stable
        %   across the binarydoc handle's lifetime.
            ndi_dataset_obj.ensureBinaryDocSessions();
            key = ndi_binarydoc_obj.fullpathfilename;
            ndi_dataset_obj.BinaryDocSessions(key) = ndi_session_obj;
        end % rememberBinaryDocSession

        function ndi_session_obj = lookupBinaryDocSession(ndi_dataset_obj, ndi_binarydoc_obj)
        %LOOKUPBINARYDOCSESSION Return the session that opened NDI_BINARYDOC_OBJ, or [].
            ndi_session_obj = [];
            if ~isa(ndi_dataset_obj.BinaryDocSessions, 'containers.Map')
                return;
            end
            key = ndi_binarydoc_obj.fullpathfilename;
            if isKey(ndi_dataset_obj.BinaryDocSessions, key)
                ndi_session_obj = ndi_dataset_obj.BinaryDocSessions(key);
            end
        end % lookupBinaryDocSession

        function forgetBinaryDocSession(ndi_dataset_obj, ndi_binarydoc_obj)
        %FORGETBINARYDOCSESSION Drop NDI_BINARYDOC_OBJ from the owning-session map.
            if ~isa(ndi_dataset_obj.BinaryDocSessions, 'containers.Map')
                return;
            end
            key = ndi_binarydoc_obj.fullpathfilename;
            if isKey(ndi_dataset_obj.BinaryDocSessions, key)
                remove(ndi_dataset_obj.BinaryDocSessions, key);
            end
        end % forgetBinaryDocSession

        function ensureBinaryDocSessions(ndi_dataset_obj)
        %ENSUREBINARYDOCSESSIONS Lazily create this instance's map.
        %   The BinaryDocSessions property defaults to [] so each
        %   ndi.dataset gets its own containers.Map here -- a handle
        %   default would have every dataset share the SAME map (Code
        %   Analyzer flags this and it is a real bug when two datasets
        %   are open concurrently).
            if ~isa(ndi_dataset_obj.BinaryDocSessions, 'containers.Map')
                ndi_dataset_obj.BinaryDocSessions = containers.Map( ...
                    'KeyType', 'char', 'ValueType', 'any');
            end
        end % ensureBinaryDocSessions

        % --- v2 datasets (V_eta_linked_session_plan.md) ---

        function tf = v2Listing(ndi_dataset_obj)
            % V2LISTING - are this dataset's sessions listed the v2 way?
            %   True for a did2 database holding no session_in_a_dataset
            %   document: membership is `included_in`, a linked session's
            %   folder the Pathname of its "database linking" relation.
            tf = false;
            if ~ndi_dataset_obj.isV2()
                return;
            end
            q = ndi.query('', 'isa', 'session_in_a_dataset', '');
            tf = isempty(ndi_dataset_obj.session.database.search(q));
        end % v2Listing()

        function db = v2Db(ndi_dataset_obj)
            % V2DB - the dataset's did2.database.sqlitedb
            db = ndi_dataset_obj.session.database.db;
        end % v2Db()

        function docs = filteredSearch(ndi_dataset_obj, searchparameters, f)
            % FILTEREDSEARCH - DATABASE_SEARCH with study, session and epoch filters
            %
            % DOCS = FILTEREDSEARCH(NDI_DATASET_OBJ, SEARCHPARAMETERS, F): F
            % holds the cellstrs Study, Session and Epoch (at least one not
            % empty). Every database the dataset reads (its own, then each
            % linked session's) is searched: once with a session filter
            % alone, once per 200 ids an epoch or study filter lets through
            % otherwise. A document found in two of them is returned once.
            % See DATABASE_SEARCH.
            open_linked_sessions(ndi_dataset_obj);
            dbs = {ndi_dataset_obj.session.database};
            sids = {''};
            match = find([ndi_dataset_obj.session_info.is_linked]);
            for i = 1:numel(match)
                dbs{end+1} = ndi_dataset_obj.session_array(match(i)).session.database; %#ok<AGROW>
                sids{end+1} = char(ndi_dataset_obj.session_array(match(i)).session_id); %#ok<AGROW>
            end
            v2 = all(cellfun(@(d) isa(d, 'ndi.database.implementations.database.did2sqlite'), dbs));
            if ~v2
                if ~isempty(f.Study) || ~isempty(f.Epoch)
                    error('NDI:dataset:noUnitIndex', ['Dataset %s is not a v2 dataset: a v1 ' ...
                        'database keeps no study or epoch membership, so Study and Epoch ' ...
                        'cannot filter it.'], ndi_dataset_obj.id());
                end
                q = searchparameters & ndi.dataset.anyQuery(cellfun(@(s) ...
                    ndi.query('base.session_id', 'exact_string', s), f.Session, 'UniformOutput', false));
                docs = {};
                for k = 1:numel(dbs)
                    docs = [docs, reshape(dbs{k}.search(q), 1, [])]; %#ok<AGROW>
                end
                docs = ndi.dataset.onceEach(docs);
                return;
            end
            % the epoch and study filters: the ids each database lets through
            restricted = false(1, numel(dbs));
            allowed = repmat({cell(1, 0)}, 1, numel(dbs));
            for kind = {'Study', 'Epoch'}
                if isempty(f.(kind{1}))
                    continue;
                end
                for k = 1:numel(dbs)
                    dbs{k}.requireUnitIndex(['ndi.dataset/database_search ' kind{1}]);
                end
                stores = struct('sessionId', sids, ...
                    'unitMembers', cellfun(@(d) @(u) d.unitMembers(u), dbs, 'UniformOutput', false), ...
                    'sessionMembers', cellfun(@(d) @(s) d.sessionMembers(s), dbs, 'UniformOutput', false));
                these = ndi.v2.unitMemberIds(stores, f.(kind{1}));
                for k = 1:numel(dbs)
                    if restricted(k)
                        allowed{k} = reshape(intersect(allowed{k}, these{k}), 1, []);
                    else
                        allowed{k} = these{k};
                    end
                end
                restricted(:) = true;
            end
            % the session filter: the session index, as ndi.session/database_search reads it
            if isempty(f.Session)
                restrict = @(q) ndi.database.implementations.database.did2sqlite.toDid2Query(q);
            else
                restrict = @(q) ndi.database.implementations.database.did2sqlite.toDid2Query(q) ...
                    & did2.query('', 'member_of_session', f.Session);
            end
            docs = {};
            for k = 1:numel(dbs)
                if ~restricted(k)
                    docs = [docs, reshape(dbs{k}.search(restrict(searchparameters)), 1, [])]; %#ok<AGROW>
                    continue;
                end
                ids = allowed{k};
                for c = 1:200:numel(ids)
                    part = ids(c:min(c + 199, numel(ids)));
                    q = searchparameters & ndi.dataset.anyQuery(cellfun(@(i) ...
                        ndi.v2.idQuery('exact_string', i, ''), part, 'UniformOutput', false));
                    docs = [docs, reshape(dbs{k}.search(restrict(q)), 1, [])]; %#ok<AGROW>
                end
            end
            docs = ndi.dataset.onceEach(docs);
        end % filteredSearch()

        function sids = homeSessionIds(ndi_dataset_obj, docs, sids, stored)
            % HOMESESSIONIDS - the session each document is added through or removed through
            %
            % SIDS = HOMESESSIONIDS(NDI_DATASET_OBJ, DOCS, SIDS, STORED):
            % SIDS (a cellstr, each DOCS{k}'s session id) with the entry of
            % every stated v2 document (ndi.session.statedDocuments: no
            % session id, on a schema where membership is stated) replaced:
            % when STORED, by the first session listed in this dataset that
            % the dataset database's session index says it belongs to; else
            % (or when it belongs to none listed) by the dataset's own id, so
            % it is added to, or removed from, the dataset's database. Did-schema
            % [session membership is stated, not stored] (Jess Haley,
            % 2026-11-30). Unchanged on any other schema.
            S = ndi.session.statedDocuments(docs, sids);
            if ~any(S)
                return;
            end
            listed = {};
            if stored
                if isempty(ndi_dataset_obj.session_info)
                    ndi_dataset_obj.build_session_info();
                end
                listed = {ndi_dataset_obj.session_info.session_id};
            end
            db = ndi_dataset_obj.session.database;
            canAsk = stored && isa(db, 'ndi.database.implementations.database.did2sqlite') ...
                && ismethod(db.db, 'sessionsOf');
            for k = reshape(find(S), 1, [])
                sids{k} = ndi_dataset_obj.id();
                if canAsk
                    in = db.db.sessionsOf(docs{k}.id());
                    in = in(ismember(in, listed));
                    if ~isempty(in)
                        sids{k} = in{1};
                    end
                end
            end
        end % homeSessionIds()

        function sids = storedHomeSessionIds(ndi_dataset_obj, docs, sids)
            % STOREDHOMESESSIONIDS - the session each stored document is written through, by its home database
            %
            % SIDS = STOREDHOMESESSIONIDS(NDI_DATASET_OBJ, DOCS, SIDS):
            % HOMESESSIONIDS(DOCS, SIDS, true), and then, for each stated v2
            % document it gave the dataset's own id that the dataset's
            % database does not hold, the listed LINKED session whose own
            % folder's database holds it (a linked session's documents are
            % in its folder, and the dataset's session index does not list
            % them). A document no database holds keeps the dataset's id.
            % Did-schema [linked-session search follows home-database
            % writes] (Jess Haley, 2026-12-26; VH-Lab/NDI-matlab#1477): one
            % home per document for writes. One read by key in the
            % dataset's database per such document, then one per linked
            % session until one holds it; none for any other document.
            stated = ndi.session.statedDocuments(docs, sids);
            sids = ndi_dataset_obj.homeSessionIds(docs, sids, true);
            if ~any(stated) || ~ndi_dataset_obj.isV2()
                return;
            end
            ask = find(stated & strcmp(sids, ndi_dataset_obj.id()));
            if isempty(ask)
                return;
            end
            db = ndi_dataset_obj.session.database;
            ask = ask(~arrayfun(@(k) db.has(docs{k}.id()), ask));
            if isempty(ask)
                return;
            end
            if isempty(ndi_dataset_obj.session_info)
                ndi_dataset_obj.build_session_info();
            end
            linked = {ndi_dataset_obj.session_info(logical([ndi_dataset_obj.session_info.is_linked])).session_id};
            for k = reshape(ask, 1, [])
                for j = 1:numel(linked)
                    S = ndi_dataset_obj.open_session(linked{j});
                    if isa(S.database, 'ndi.database.implementations.database.did2sqlite') ...
                            && S.database.has(docs{k}.id())
                        sids{k} = linked{j};
                        break;
                    end
                end
            end
        end % storedHomeSessionIds()

        function sid = binaryDocSessionId(ndi_dataset_obj, doc, sid)
            % BINARYDOCSESSIONID - the session whose folder holds a document's files
            %
            % SID = BINARYDOCSESSIONID(NDI_DATASET_OBJ, DOC, SID): SID (DOC's
            % stored session id) where it stores one. Where membership is
            % stated a v2 document stores none: then the listed session the
            % dataset's session index names (homeSessionIds), and when that
            % is none, the listed LINKED session whose own folder's database
            % holds DOC (a linked session's documents are in its folder, not
            % in the dataset's database, so the dataset's index does not
            % list them); else the dataset's own id, as before.
            stated = ndi.session.statedDocuments({doc}, {sid});
            r = ndi_dataset_obj.homeSessionIds({doc}, {sid}, true);
            sid = r{1};
            if ~stated(1) || ~strcmp(sid, ndi_dataset_obj.id())
                return;
            end
            if isempty(ndi_dataset_obj.session_info)
                ndi_dataset_obj.build_session_info();
            end
            listed = {ndi_dataset_obj.session_info.session_id};
            for k = 1:numel(listed)
                if strcmp(listed{k}, ndi_dataset_obj.id())
                    continue;
                end
                try
                    S = ndi_dataset_obj.open_session(listed{k});
                    if ~isempty(S.database_read_id(doc.id(), 'AnySession', true))
                        sid = listed{k};
                        return;
                    end
                catch
                end
            end
        end % binaryDocSessionId()

        function v2Remove(ndi_dataset_obj, ids)
            % V2REMOVE - delete documents (by id) from the dataset's database
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                ids cell
            end
            db = ndi_dataset_obj.v2Db();
            keep = false(1, numel(ids));
            for k = 1:numel(ids)
                keep(k) = ~isempty(ids{k}) && db.has(ids{k});
            end
            % one did2 batch, so its session-index upkeep runs once
            % (did-schema #414; Decided by Jess Haley, 2026-12-03 [the
            % session index has a batch remove])
            if any(keep)
                db.remove(reshape(ids(keep), 1, []));
            end
        end % v2Remove()

        function ids = v2MembershipIds(ndi_dataset_obj, entityId)
            % V2MEMBERSHIPIDS - the membership relations in the dataset's
            %   database whose child is ENTITYID (the relations that make a
            %   session a member: `included_in`), as a cellstr of document ids

            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                entityId {mustBeText}
            end
            ids = {};
            q = ndi.query('', 'isa', 'directed_relation', '') & ...
                ndi.query('', 'depends_on', 'child_id', entityId);
            rels = ndi_dataset_obj.session.database.search(q);
            member = 'included_in';
            for k = 1:numel(rels)
                p = rels{k}.document_properties;
                if ndi.v2.vocabIs('relation', ndi.v2.blockOf(p, 'directed_relation', 'relation', ''), member)
                    ids{end+1} = ndi.document.idOf(p); %#ok<AGROW>
                end
            end
        end % v2MembershipIds()

        function tf = v2HasPartOf(ndi_dataset_obj, childId, parentId)
            % V2HASPARTOF - does the dataset's database file CHILDID under
            %   PARENTID (included_in)?
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                childId {mustBeText}
                parentId {mustBeText}
            end
            tf = false;
            ids = ndi_dataset_obj.v2MembershipIds(childId);
            for k = 1:numel(ids)
                d = ndi_dataset_obj.session.database.search(ndi.v2.idQuery('exact_string', ids{k}, ''));
                if ~isempty(d) && any(strcmp(ndi.v2.edgeIds(d{1}.document_properties, 'parent_id'), parentId))
                    tf = true;
                    return;
                end
            end
        end % v2HasPartOf()

        function entityId = v2EntityIdOf(ndi_dataset_obj, idx)
            % V2ENTITYIDOF - the session entity id of session_info(IDX): the
            %   entity document itself for an ingested session; for a linked
            %   one, the child of its "database linking" relation

            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                idx
            end
            info = ndi_dataset_obj.session_info(idx);
            entityId = info.session_doc_in_dataset_id;
            if info.is_linked
                d = ndi_dataset_obj.session.database.search( ...
                    ndi.v2.idQuery('exact_string', entityId, ''));
                e = ndi.v2.edgeIds(d{1}.document_properties, 'child_id');
                entityId = e{1};
            end
        end % v2EntityIdOf()

        function id = v2DatasetDocId(ndi_dataset_obj)
            % V2DATASETDOCID - the id of the dataset's one `dataset` entity
            %   document, or '' when it holds none or more than one. A
            %   reference Data Set (a gene list's annotation or assembly,
            %   Jess Haley 2026-11-07 [gene-list history entities]) is not
            %   counted (ndi.v2.datasetDocuments).
            id = '';
            d = ndi.v2.datasetDocuments(ndi_dataset_obj.session.database);
            if isscalar(d)
                id = d{1}.id();
            end
        end % v2DatasetDocId()

        function ids = v2LinkIds(ndi_dataset_obj, entityId)
            % V2LINKIDS - the ids of the relations in the dataset's database
            %   that record how ENTITYID is in the dataset (method "database
            %   linking" or "database ingestion": ndi.v2.sessionLinkOf)
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                entityId {mustBeText}
            end
            ids = {};
            member = ndi_dataset_obj.v2MembershipIds(entityId);
            for k = 1:numel(member)
                d = ndi_dataset_obj.session.database.search( ...
                    ndi.v2.idQuery('exact_string', member{k}, ''));
                if ~isempty(d) && ~isempty(ndi.v2.sessionLinkOf(d{1}.document_properties).kind)
                    ids{end+1} = member{k}; %#ok<AGROW>
                end
            end
        end % v2LinkIds()

        function parentId = v2LinkParent(ndi_dataset_obj, entityId, linkId)
            % V2LINKPARENT - the parent of the relation that records how
            %   ENTITYID is in the dataset: the dataset's `dataset` document
            %   (Jess Haley 2026-10-29 [linked session link on a direct
            %   dataset relation]); where the dataset holds none, the parent
            %   of the link being replaced (LINKID, a relation), else of the
            %   session's first included_in relation
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                entityId {mustBeText}
                linkId {mustBeText}
            end
            parentId = ndi_dataset_obj.v2DatasetDocId();
            if ~isempty(parentId)
                return;
            end
            candidates = [{linkId}, ndi_dataset_obj.v2MembershipIds(entityId)];
            for k = 1:numel(candidates)
                if isempty(candidates{k}), continue; end
                d = ndi_dataset_obj.session.database.search( ...
                    ndi.v2.idQuery('exact_string', candidates{k}, ''));
                if isempty(d), continue; end
                p = ndi.v2.edgeIds(d{1}.document_properties, 'parent_id');
                if ~isempty(p)
                    parentId = p{1};
                    return;
                end
            end
            error('ndi:dataset:noDatasetDocument', ['The dataset holds no single dataset ' ...
                'document and session entity %s is filed under nothing in it, so there is ' ...
                'nothing to record its link on.'], entityId);
        end % v2LinkParent()

        function addSessionV2(ndi_dataset_obj, ndi_session_obj, linked, partOf, sameAs)
            % ADDSESSIONV2 - add a v2 session to a v2 dataset, linked or ingested
            %
            %   The helper add_linked_session and add_ingested_session share
            %   (Jess Haley 2026-10-29 [addSessionV2 folded back]: folded back
            %   into those two, or renamed without the suffix, once no v1
            %   branch remains). It writes the session's ONE direct
            %   session -> dataset `included_in` relation whose method records
            %   how it joined (ndi.v2.sessionLinkRelation): "database linking"
            %   with "software class" and Pathname, or "database ingestion"
            %   with "software class". With 'PartOf' naming a study, the
            %   session is also filed under that study by a plain
            %   `included_in` (unless, ingested, its own documents already
            %   say so). Where the dataset holds no `dataset` document, the
            %   method goes on the relation to the 'PartOf' study.
            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                ndi_session_obj (1,1) ndi.session
                linked (1,1) logical
                partOf {mustBeText}
                sameAs (1,1) logical = true
            end
            if ~isa(ndi_session_obj.database, 'ndi.database.implementations.database.did2sqlite')
                error('ndi:dataset:notV2Session', ['Session %s is not a v2 session; only a ' ...
                    'v2 session can be added to a v2 dataset.'], ndi_session_obj.reference);
            end
            if isempty(ndi_dataset_obj.session_info)
                ndi_dataset_obj.build_session_info();
            end
            if any(strcmp(ndi_session_obj.id(), {ndi_dataset_obj.session_info.session_id}))
                error(['ndi.session object with id ' ndi_session_obj.id() ...
                    ' is already part of dataset ' ndi_dataset_obj.id() '.']);
            end
            % the session's own `session` entity document
            own = ndi_session_obj.database_search(ndi.v2.isaQuery('session'));
            own = own(cellfun(@(d) strcmp(ndi.v2.kindOf(d.document_properties), 'session') && ...
                (strcmp(d.session_id(), ndi_session_obj.id()) || strcmp(d.id(), ndi_session_obj.id())), own));
            if ~isscalar(own)
                error('ndi:dataset:sessionDocument', ['Session %s holds %d session ' ...
                    'documents of its own; it must hold exactly one.'], ndi_session_obj.reference, ...
                    numel(own));
            end
            entityId = own{1}.id();
            % the parent it is filed under (included_in): the dataset, or a
            % study of it
            member = 'included_in';
            dsid = ndi_dataset_obj.id();
            explicit = ~isempty(partOf);
            datasetDocId = ndi_dataset_obj.v2DatasetDocId();
            if ~explicit
                if isempty(datasetDocId)
                    d = ndi.v2.datasetDocuments(ndi_dataset_obj.session.database);   % without reference Data Sets
                    error('ndi:dataset:noDatasetDocument', ['The dataset holds %d dataset ' ...
                        'document(s), so ''PartOf'' must name the study the session is %s.'], ...
                        numel(d), member);
                end
                partOf = datasetDocId;
            elseif isempty(ndi_dataset_obj.session.database.search(ndi.v2.idQuery(...
                    'exact_string', partOf, '')))
                error('ndi:dataset:noSuchParent', ['''PartOf'' names %s, which is not a ' ...
                    'document of this dataset.'], partOf);
            end

            % what the session records that the dataset already does (T18),
            % found before anything of the session is in the dataset
            report = ndi.v2.sameAsMatches(ndi_session_obj, ndi_dataset_obj);
            db = ndi_dataset_obj.v2Db();
            if ~linked
                docs = ndi.v2.sessionDocuments(ndi_session_obj.database, ndi_session_obj.id());
                here = cellfun(@(x) db.has(ndi.document.idOf(x)), docs);
                if ndi.v2.sessionIsStated() && ~db.has(entityId)
                    % stated membership: a supporting document this session
                    % shares with one already in the dataset (a subject, a
                    % method) is there once and is not copied again; the
                    % session itself must not be
                    docs = docs(~here);
                    here = false(size(docs));
                end
                if any(here)
                    error('ndi:dataset:documentsPresent', ['%d of the %d documents of session %s ' ...
                        'are already in the dataset.'], sum(here), numel(docs), ndi_session_obj.reference);
                end
                % the parents the session's own documents already file it
                % under (each fact once, T17)
                parents = {};
                for k = 1:numel(docs)
                    p = docs{k};
                    if strcmp(char(p.document_class.class_name), 'directed_relation') && ...
                            any(strcmp(ndi.v2.edgeIds(p, 'child_id'), entityId)) && ...
                            ndi.v2.vocabIs('relation', ndi.v2.blockOf(p, 'directed_relation', 'relation', ''), member)
                        parents = [parents, ndi.v2.edgeIds(p, 'parent_id')]; %#ok<AGROW>
                    end
                end
                % the 'PartOf' study's plain relation is not written again
                % when the session's own documents state it; the direct
                % "database ingestion" relation is always written: it
                % records how the session joined, which they do not
                stated = explicit && ismember(partOf, parents);
                ndi.v2.copyDocuments(ndi_session_obj.database.db, db, docs);
            else
                stated = false;
            end
            % HOW the session is in the dataset: one direct relation to the
            % dataset document, always written (Jess Haley 2026-10-29
            % [linked session link on a direct dataset relation], [linked
            % session link details], [linked session pathname])
            linkParent = datasetDocId;
            if isempty(linkParent)
                linkParent = partOf;   % no dataset document: the study named
            end
            pathname = '';
            if linked
                pathname = ndi.v2.linkPath(ndi_session_obj.getpath(), ndi_dataset_obj.getpath());
            end
            add = {ndi.v2.sessionLinkRelation(entityId, linkParent, linked, ...
                pathname, dsid)};
            if ~strcmp(partOf, linkParent) && ~stated
                % filed under a study too (the relation's node and the name
                % the schema stores for it: Jess Haley 2026-10-22 [vocabulary
                % nodes] L1)
                add{end+1} = did2.build.directedRelation(entityId, partOf, ...
                    ndi.v2.vocabTerm('relation', member), 'SessionId', dsid);
            end
            db.add(cellfun(@(x) did2.document(x), add, 'UniformOutput', false));
            ndi_dataset_obj.SameAsReport = ndi_dataset_obj.writeSameAs(report, sameAs);
            ndi_dataset_obj.build_session_info();
        end % addSessionV2()

        function report = writeSameAs(ndi_dataset_obj, report, write)
            % WRITESAMEAS - write a `same_as` relation in the dataset's database
            %   for each match of REPORT (ndi.v2.sameAsMatches) not already
            %   joined, when WRITE; REPORT gains matches.relation_id, written
            %   and notes. A schema that binds no `same_as` writes nothing and
            %   the notes say so. Name-only candidates are never written.

            arguments
                ndi_dataset_obj (1,1) ndi.dataset
                report (1,1) struct
                write (1,1) logical
            end
            report.matches.relation_id = strings(height(report.matches), 1);
            report.written = 0;
            report.notes = {};
            if height(report.candidates) > 0
                report.notes{end+1} = sprintf(['%d pair(s) share only a name (or a serial ' ...
                    'number with no manufacturer on both): listed in candidates, not ' ...
                    'written; confirming one writes its same_as'], height(report.candidates));
            end
            if height(report.matches) == 0, return; end
            if ~write
                report.notes{end+1} = 'SameAs was false: no same_as written';
                return;
            end
            [~, undirected] = ndi.v2.relationNames();
            if ~any(strcmp(undirected, 'same_as'))
                report.notes{end+1} = sprintf(['the schema in use binds no same_as relation: ' ...
                    '%d match(es) found and not written'], height(report.matches));
                return;
            end
            dsid = ndi_dataset_obj.id();
            existing = cellstr(report.matches.existing_id);
            joined = ndi.v2.sameAs(ndi_dataset_obj, unique(existing, 'stable'));
            add = {};
            for k = 1:height(report.matches)
                a = char(report.matches.incoming_id(k));
                b = char(report.matches.existing_id(k));
                if ismember(a, joined(b)), continue; end      % joined already
                d = did2.build.undirectedRelation({a, b}, ndi.v2.vocabTerm('relation', 'same_as'), ...
                    'SessionId', dsid);
                add{end+1} = d; %#ok<AGROW>
                report.matches.relation_id(k) = string(ndi.document.idOf(d));
                joined(b) = [joined(b), {a}];
            end
            if ~isempty(add)
                ndi_dataset_obj.v2Db().add(cellfun(@(x) did2.document(x), add, 'UniformOutput', false));
            end
            report.written = numel(add);
        end % writeSameAs()

    end % methods protected

    methods (Static, Access = protected)
        function tf = confirm(options, question, title)
            % CONFIRM - options.areYouSure, or the user's answer to a dialog
            arguments
                options (1,1) struct
                question {mustBeText}
                title {mustBeText}
            end
            tf = options.areYouSure;
            if ~tf && options.askUserToConfirm
                tf = strcmp(questdlg(question, title, 'Yes', 'No', 'No'), 'Yes');
            end
        end % confirm()
    end % methods (Static, Access = protected)
end % class

% -----------------------------------------------------------------------------
function [d, nIn, missing, notFiles, keep] = ingestByLocation(d, fileDir, stage)
% D with every by-location file location that holds a file here marked
% ingested; KEEP (N x 2: stored copy, staging path) the files D already
% ingested, pointed at their staging path so D can be removed and added back.

arguments
    d
    fileDir
    stage
end
nIn = 0; missing = {}; notFiles = 0; keep = cell(0, 2);
if ~isfield(d, 'files') || ~isstruct(d.files) || ~isfield(d.files, 'file_info') ...
        || isempty(d.files.file_info)
    return;
end
fi = d.files.file_info;
if iscell(fi), fi = [fi{:}]; end
for a = 1:numel(fi)
    if ~isfield(fi(a), 'locations'), continue; end
    if iscell(fi(a).locations), fi(a).locations = [fi(a).locations{:}]; end
    for c = 1:numel(fi(a).locations)
        L = fi(a).locations(c);
        if isfield(L, 'ingest') && logical(L.ingest)
            staged = fullfile(stage, char(L.uid));
            keep(end+1, :) = {fullfile(fileDir, char(L.uid)), staged}; %#ok<AGROW>
            fi(a).locations(c).location = staged;
            fi(a).locations(c).delete_original = 1;
            continue;
        end
        type = 'file';
        if isfield(L, 'location_type') && ~isempty(L.location_type), type = lower(char(L.location_type)); end
        if ~strcmp(type, 'file')
            notFiles = notFiles + 1;
            continue;
        end
        if ~isfile(char(L.location))
            missing{end+1} = sprintf('%s of document %s (%s)', char(fi(a).name), ndi.document.idOf(d), ...
                char(L.location)); %#ok<AGROW>
            continue;
        end
        if ~isfield(L, 'uid') || isempty(L.uid) || ~did.file.isSafeUid(char(L.uid))
            fi(a).locations(c).uid = char(ndi.ido.unique_id());
        end
        fi(a).locations(c).ingest = 1;
        fi(a).locations(c).delete_original = 0;
        nIn = nIn + 1;
    end
end
d.files.file_info = fi;
end

function out = ifelse(tf, a, b)
arguments
    tf
    a
    b
end
if tf, out = a; else, out = b; end
end

function ids = idList(x, name)
% an id or a list of ids, as a 1xN cellstr ({} for none)
if isempty(x)
    ids = {};
    return;
end
if ischar(x) || isstring(x)
    ids = cellstr(x);
elseif iscell(x) && all(cellfun(@(e) ischar(e) || isstring(e), x))
    ids = cellfun(@char, x, 'UniformOutput', false);
else
    error('NDI:dataset:badFilter', '%s takes an id or a list of ids.', name);
end
ids = reshape(ids(~cellfun(@isempty, ids)), 1, []);
end
