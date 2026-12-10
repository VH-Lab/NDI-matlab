classdef system < ndi.ido & ndi.epoch.epochset.param & ndi.documentservice
    % ndi.daq.system - Create a new NDI_DEVICE class handle object
    %
    %  D = ndi.daq.system(NAME, THEFILENAVIGATOR)
    %
    %  Creates a new ndi.daq.system object with name and specific data tree object.
    %  This is an abstract class that is overridden by specific devices.

    properties (GetAccess=public, SetAccess=protected)
        name               % The name of the daq system
        filenavigator      % The ndi.file.navigator associated with this device
        daqreader          % The ndi.daq.reader associated with this device
        daqmetadatareader  % The ndi.daq.metadatareader associated with this device (cell array)
    end

    methods
        function obj = system(name,thefilenavigator,thedaqreader,thedaqmetadatareader)
            % ndi.daq.system - create a new NDI_DEVICE object
            %
            %  OBJ = ndi.daq.system(NAME, THEFILENAVIGATOR, THEDAQREADER)
            %
            %  Creates an ndi.daq.system with name NAME, NDI_FILENAVIGTOR THEFILENAVIGATOR and
            %  and ndi.daq.reader THEDAQREADER.
            %
            %  An ndi.file.navigator is an interface object to the raw data files
            %  on disk that are read by the ndi.daq.reader object.
            %
            %  ndi.daq.system is an abstract class, and a specific implementation must be called.
            %
            obj = obj@ndi.ido();
            loadfromfile = 0;
            if nargin==2 & isa(name,'ndi.session') & isa(thefilenavigator,'ndi.document')
                session = name;
                daqsystem_doc = thefilenavigator;
                % EDGE NAMES MOVE, TARGET IDS DO NOT. V_eta renames these
                % three edges (daqreader_id -> reader_id, filenavigator_id ->
                % epoch_file_pattern_id, daqmetadatareader_id_# ->
                % acquisition_metadata_reader_#, later epoch_parameter_reader_id
                % repeated) while every migrator in the
                % family preserves base.id on what it emits -- so the lookups
                % below by `base.id` are unchanged and only the names need
                % translating. ndi.vintage.edge is a no-op on a v1 document.
                daqreader_id = ndi.vintage.edge(daqsystem_doc,'daqreader_id');
                filenavigator_id = ndi.vintage.edge(daqsystem_doc,'filenavigator_id');
                docs = ndi.daq.system.byId(session, daqreader_id);
                if numel(docs)~=1
                    error(['Could not find daqreader document with id ' daqreader_id '.']);
                end
                daqreader_doc = docs{1};
                docs = ndi.daq.system.byId(session, filenavigator_id);
                if numel(docs)~=1
                    error(['Could not find file navivgator document with id ' filenavigator_id'.']);
                end
                filenavigator_doc = docs{1};

                D = ndi.vintage.edge_n(daqsystem_doc,'daqmetadatareader_id','ErrorIfNotFound',0);
                metadatadocs = {};
                thedaqmetadatareader = {};
                for i=1:numel(D)
                    metadatadocs{i} = ndi.daq.system.byId(session, D{i});
                    if numel(metadatadocs{i})~=1
                        error(['Could not find daqmetadatareader document with id ' D{i} '.']);
                    end
                    metadatadocs{i} = metadatadocs{i}{1};
                    thedaqmetadatareader{i} = ndi.database.fun.ndi_document2ndi_object(metadatadocs{i},session);
                end

                obj.daqreader = ndi.database.fun.ndi_document2ndi_object(daqreader_doc, session);
                obj.filenavigator = ndi.database.fun.ndi_document2ndi_object(filenavigator_doc,session);
                % v1 and older V_eta: base.name. did-schema #73 item 54:
                % `acquisition_system.name`. ndi.vintage.objectName reads both.
                obj.name = ndi.vintage.objectName(daqsystem_doc);
                obj.identifier = ndi.document.idOf(daqsystem_doc.document_properties);
                obj = obj.set_daqmetadatareader(thedaqmetadatareader);
            else
                if nargin==0 % undocumented 0 argument creator
                    name = '';
                    thefilenavigator = [];
                    thedaqreader = [];
                end
                if nargin>=2
                    if ischar(thefilenavigator) % it is a command
                        loadfromfile = 1;
                        error(['Loadfromfile no longer supported.']);
                        filename = name;
                        name='';
                        if ~strcmp(lower(thefilenavigator), lower('OpenFile'))
                            error(['Unknown command.']);
                        else
                            thefilenavigator=[];
                        end
                    end
                end
                if nargin>=3
                    if ~isa(thedaqreader,'ndi.daq.reader')
                        error(['thedaqreader must be of type ndi.daq.reader']);
                    end
                end

                if nargin>=4

                else
                    thedaqmetadatareader = {};
                end

                if (nargin==1) | (nargin>4)
                    error(['Function requires 2, 3, or 4 input arguments exactly.']);
                end

                obj.name = name;
                if loadfromfile
                    error(['Loadfromfile no longer supported.']);
                else
                    obj.name = name;
                    obj.filenavigator = thefilenavigator;
                    obj.daqreader = thedaqreader;
                    obj = obj.set_daqmetadatareader(thedaqmetadatareader);
                end
            end
        end % ndi.daq.system()

        function ndi_daqsystem_obj = set_daqmetadatareader(ndi_daqsystem_obj, thedaqmetadatareaders)
            % SET_DAQMETADATAREADER - set the cell array of ndi.daq.metadatareader objects
            %
            % NDI_DAQSYSTEM_OBJ = SET_DAQMETADATAREADER(NDI_DAQSYSTEM_OBJ, NEWDAQMETADATAREADERS)
            %
            % Sets the 'daqmetadatareader' property of an ndi.daq.system object.
            % NEWDAQMETADATAREADERS should be a cell array of objects that have
            % ndi.daq.metadatareader as a superclass.
            %
            if ~iscell(thedaqmetadatareaders)
                error(['THEDAQMETADATAREADERS must be a cell array.']);
            end

            for i=1:numel(thedaqmetadatareaders)
                if ~isa(thedaqmetadatareaders{i},'ndi.daq.metadatareader')
                    error(['Element ' int2str(i) ' of THEDAQMETADATAREADERS is not of type ndi.daq.metadatareader.']);
                end
            end
            % if we are here, there are no errors
            ndi_daqsystem_obj.daqmetadatareader = thedaqmetadatareaders;
        end % set_daqmetadatareader

        %% GUI functions
        function obj = ndi_daqsystem_gui_edit(ndi_daqsystem_obj)
            % NDI_DAQSYSTEM_GUI_EDIT - function for editing an ndi.daq.system object
            %
            % OBJ = NDI_DAQSYSTEM_GUI_EDIT(NDI_DAQSYSTEM_OBJ)
            %
            % This function will bring up a graphical window to prompt the user to input
            % parameters that edit the NDI_DAQSYSTEM_OBJ and return a new object.
            %
            %
            error(['Not implemented yet.']);
            % insert code here
        end

        %% functions that used to override HANDLE, now just implement equal:

        function b = eq(ndi_daqsystem_obj_a, ndi_daqsystem_obj_b)
            % EQ - are two ndi.daq.system objects equal?
            %
            % B = EQ(NDI_DAQSYSTEM_OBJ_A, NDI_DAQSYSTEM_OBJ_B)
            %
            % Returns 1 if the ndi.daq.system objects have the same name and class type.
            % The objects do not have to be the same handle or have the same space in memory.
            % Otherwise, returns 0.
            %
            b = strcmp(ndi_daqsystem_obj_a.name,ndi_daqsystem_obj_b.name) & ...
                strcmp(class(ndi_daqsystem_obj_a),class(ndi_daqsystem_obj_b));
        end % eq()

        %% functions that override ndi.epoch.epochset.param

        function ec = epochclock(ndi_daqsystem_obj, epoch_number)
            % EPOCHCLOCK - return the ndi.time.clocktype objects for an epoch
            %
            % EC = EPOCHCLOCK(NDI_DAQSYSTEM_OBJ, EPOCH_NUMBER)
            %
            % Return the clock types available for this epoch as a cell array
            % of ndi.time.clocktype objects (or sub-class members).
            %
            % For the generic ndi.daq.system, this returns a single clock
            % type 'no_time';
            %
            % See also: ndi.time.clocktype
            %
            ec = {ndi.time.clocktype('no_time')};
        end % epochclock

        function t0t1 = t0_t1(ndi_epochset_obj, epoch_number)
            % T0_T1 - return the t0_t1 (beginning and end) epoch times for an epoch
            %
            % T0T1 = T0_T1(NDI_EPOCHSET_OBJ, EPOCH_NUMBER)
            %
            % Return the beginning (t0) and end (t1) times of the epoch EPOCH_NUMBER
            % in the same units as the ndi.time.clocktype objects returned by EPOCHCLOCK.
            %
            % The abstract class always returns {[NaN NaN]}.
            %
            % See also: ndi.time.clocktype, EPOCHCLOCK
            %
            t0t1 = {[NaN NaN]};
        end % t0t1

        function eid = epochid(ndi_daqsystem_obj, epoch_number)
            % EPOCHID - return the epoch id string for an epoch
            %
            % EID = EOPCHID(NDI_DAQSYSTEM_OBJ, EPOCH_NUMBER)
            %
            % Returns the EPOCHID for epoch with number EPOCH_NUMBER.
            % In ndi.daq.system, this is determined by the associated
            % ndi.file.navigator object.
            %
            eid = ndi_daqsystem_obj.filenavigator.epochid(epoch_number);
        end % epochid

        function probes_struct=getprobes(ndi_daqsystem_obj)
            % GETPROBES = Return all of the probes associated with an ndi.daq.system object
            %
            % PROBES_STRUCT = GETPROBES(NDI_DAQSYSTEM_OBJ)
            %
            % Returns all probes associated with the ndi.daq.system object NDI_DEVICE_OBJ
            %
            % This function returns a structure with fields of all unique probes across
            % all EPOCHPROBEMAP objects returned in ndi.daq.system/GETEPOCHPROBEMAP.
            % The fields are 'name', 'reference', and 'type'.

            et = epochtable(ndi_daqsystem_obj);

            probes_struct = vlt.data.emptystruct('name','reference','type','subject_id');

            for n=1:numel(et)
                epc = et(n).epochprobemap;
                if ~isempty(epc)
                    for ec = 1:numel(epc)
                        % is it mine?
                        myprobemap = ndi.daq.daqsystemstring(epc(ec).devicestring);
                        if strcmpi(myprobemap.devicename, ndi_daqsystem_obj.name)
                            newentry.name = epc(ec).name;
                            newentry.reference= epc(ec).reference;
                            newentry.type= epc(ec).type;
                            newentry.subject_id = epc(ec).subjectstring;
                            probes_struct(end+1) = newentry;
                        end
                    end
                end
            end
            probes_struct = vlt.data.equnique(probes_struct);
        end % getprobes()

        function exp=session(ndi_daqsystem_obj)
            % SESSION - return the ndi.session object associated with the ndi.daq.system object
            %
            % EXP = SESSION(NDI_DAQSYSTEM_OBJ)
            %
            % Return the ndi.session object associated with the ndi.daq.system of the
            % ndi.daq.system object.
            %
            exp = ndi_daqsystem_obj.filenavigator.session;
        end % session()

        function ndi_daqsystem_obj=setsession(ndi_daqsystem_obj, session)
            % SETSESSION - set the SESSION for an ndi.daq.system object's filenavigator (type ndi.daq.system)
            %
            % NDI_DAQSYSTEM_OBJ = SETSESSION(NDI_DEVICE_OBJ, SESSION)
            %
            % Set the SESSION property of an ndi.daq.system object's ndi.daq.system object
            %
            ndi_daqsystem_obj.filenavigator = setsession(ndi_daqsystem_obj.filenavigator,session);
        end % setsession()

        %% functions that override ndi.epoch.epochset, ndi.epoch.epochset.param

        function deleteepoch(ndi_daqsystem_obj, number, removedata)
            % DELETEEPOCH - Delete an epoch and an epoch record from a device
            %
            %   DELETEEPOCH(NDI_DAQSYSTEM_OBJ, NUMBER ... [REMOVEDATA])
            %
            % Deletes the data and ndi.epoch.epochprobemap_daqsystem and epoch data for epoch NUMBER.
            % If REMOVEDATA is present and is 1, the data and record are physically deleted.
            % If REMOVEDATA is omitted or is 0, the data and record are renamed but not deleted from disk.
            %
            % In the abstract class, this command takes no action.
            %
            % See also: ndi.daq.system, ndi.epoch.epochprobemap_daqsystem
            error(['Not implemented yet.']);
        end % deleteepoch()

        function [cache,key] = getcache(ndi_daqsystem_obj)
            % GETCACHE - return the NDI_CACHE and key for ndi.daq.system
            %
            % [CACHE,KEY] = GETCACHE(NDI_DAQSYSTEM_OBJ)
            %
            % Returns the CACHE and KEY for the ndi.daq.system object.
            %
            % The CACHE is returned from the associated session.
            % The KEY is the string 'daqsystem_' followed by the object's id.
            %
            % See also: ndi.daq.system, NDI_BASE

            cache = [];
            key = [];
            if isa(ndi_daqsystem_obj.session,'handle')
                exp = ndi_daqsystem_obj.session();
                cache = exp.cache;
                key = ['daqsystem_' ndi_daqsystem_obj.id() ] ;
            end
        end

        function et = buildepochtable(ndi_daqsystem_obj)
            % BUILDEPOCHTABLE - Build the epochtable for an ndi.daq.system object
            %
            % ET = BUILDEPOCHTABLE(NDI_DAQSYSTEM_OBJ)
            %
            % Returns the epoch table for NDI_DAQSYSTEM_OBJ
            %
            % ONE CALL'S CACHE (ndi.vintage.elementFieldsScope): the
            % navigator's probe maps and the reader's clocks read the same
            % migrated anchors and statements once (ndi.vintage.epochReads)
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            et = ndi_daqsystem_obj.filenavigator.epochtable;
            % The ingested epochs whose clock an mfdaq or image system reads
            % from its reader (EPOCHCLOCK_INGESTED, T0_T1_INGESTED): on a v2
            % database the reader reads all of them at once (Jess Haley,
            % 2026-11-06, the migrated epoch-read speed fix), the same values
            % as one epoch at a time
            v2ids = {};
            isIngested = false(1, numel(et));
            if isa(ndi_daqsystem_obj, 'ndi.daq.system.mfdaq') || isa(ndi_daqsystem_obj, 'ndi.daq.system.image')
                for i=1:numel(et)
                    files = et(i).underlying_epochs(1).underlying;
                    isIngested(i) = ndi.file.navigator.isingested(files);
                    if isIngested(i)
                        v2ids{end+1} = ndi.file.navigator.ingestedfiles_epochid(files); %#ok<AGROW>
                    end
                end
            end
            m = ndi_daqsystem_obj.daqreader.ingested2epochs_t0t1_epochclock(ndi_daqsystem_obj.session, v2ids);
            currentProgBar = ndi.gui.component.ProgressBarWindow('Setting up daq.system','GrabMostRecent',true);
            ProgBarUuid = did.ido.unique_id();
            currentProgBar.addBar('Label','Loading epochprobemaps','Tag',ProgBarUuid,'Auto',true); % Add a bar that will autoclose
            for i=1:numel(et)
                % need slight adjustment from filenavigator epochtable
                et(i).epochprobemap = getepochprobemap(ndi_daqsystem_obj,et(i).epoch_number,et(i).epochprobemap);
                v2id = '';
                if isIngested(i)
                    v2id = ndi.file.navigator.ingestedfiles_epochid(et(i).underlying_epochs(1).underlying);
                end
                if m.epochclock.isKey(et(i).epoch_id)
                   et(i).epoch_clock = m.epochclock(et(i).epoch_id);
                elseif ~isempty(v2id) && m.v2epochclock.isKey(v2id)
                   et(i).epoch_clock = m.v2epochclock(v2id);
                else
                   et(i).epoch_clock = epochclock(ndi_daqsystem_obj, et(i).epoch_number);
                end
                if m.t0t1.isKey(et(i).epoch_id)
                    et(i).t0_t1 = m.t0t1(et(i).epoch_id);
                elseif ~isempty(v2id) && m.v2t0t1.isKey(v2id)
                    et(i).t0_t1 = m.v2t0t1(v2id);
                else
                    et(i).t0_t1 = t0_t1(ndi_daqsystem_obj, et(i).epoch_number);
                end
                % only update every tenth so we don't slow it down, and never
                % to 1 here: the bar closes itself at 1 ('Auto'), so a loop
                % ending on a multiple of 10 would close it before the final
                % update below, which then warns "Could not find barID"
                if mod(i,10)==0 && i < numel(et)
                    currentProgBar.updateBar(ProgBarUuid,i/numel(et)); % Update the bar's progress
                end
            end
            currentProgBar.updateBar(ProgBarUuid,1); % Update the bar's progress

        end % epochtable

        function ecfname = epochprobemapfilename(ndi_daqsystem_obj, epochnumber)
            % EPOCHPROBEMAPFILENAME - return the filename for the ndi.epoch.epochprobemap_daqsystem file for an epoch
            %
            % ECFNAME = EPOCHPROBEMAPFILENAME(NDI_DAQSYSTEM_OBJ, EPOCH_NUMBER_OR_ID)
            %
            % Returns the EPOCHPROBEMAPFILENAME for the ndi.daq.system epoch EPOCH_NUMBER_OR_ID.
            % If there is no epoch NUMBER, an error is generated. The file name is returned with
            % a full path.
            %
            %
            ecfname = ndi_daqsystem_obj.filenavigator.epochprobemapfilename(epochnumber);
        end % epochprobemapfilename

        function [b,msg] = verifyepochprobemap(ndi_daqsystem_obj, epochprobemap, epoch)
            % VERIFYEPOCHPROBEMAP - Verifies that an EPOCHPROBEMAP is compatible with a given device and the data on disk
            %
            %   B = VERIFYEPOCHPROBEMAP(NDI_DAQSYSTEM_OBJ, EPOCHPROBEMAP, EPOCH)
            %
            % Examines the ndi.epoch.epochprobemap_daqsystem EPOCHPROBEMAP and determines if it is valid for the given device
            % epoch EPOCH.
            %
            % For the abstract class ndi.daq.system, EPOCHPROBEMAP is always valid as long as
            % EPOCHPROBEMAP is an ndi.epoch.epochprobemap_daqsystem object.
            %
            % See also: ndi.daq.system, ndi.epoch.epochprobemap_daqsystem
            epochfiles = ndi_daqsystem_obj.filenavigator.getepochfiles(epoch);
            [b,msg] = ndi_daqsystem_obj.daqreader.verifyepochprobemap(epochprobemap,epochfiles);
        end % verifyepochprobemap

        function etfname = epochtagfilename(ndi_epochset_param_obj, epochnumber)
            % EPOCHTAGFILENAME - return the file path for the tag file for an epoch
            %
            % ETFNAME = EPOCHTAGFILENAME(NDI_FILENAVIGATOR_OBJ, EPOCHNUMBER)
            %
            % In this base class, empty is returned because it is an abstract class.
            %
            etfname = ndi.epoch.epochset.param.obj.filenavigator.epochtagfilename(epochnumber);
        end % epochtagfilename()

        function epochprobemap = getepochprobemap(ndi_daqsystem_obj, epoch, filenaveepochprobemap)
            % GETEPOCHPROBEMAP - Return the epoch record for an ndi.daq.system object
            %
            % EPOCHPROBEMAP = GETEPOCHPROBEMAP(NDI_DAQSYSTEM_OBJ, EPOCH)
            %
            % Inputs:
            %     NDI_EPOCHSET_PARAM_OBJ - the ndi.epoch.epochset.param object
            %     EPOCH - the epoch number or identifier
            %
            % Output:
            %     EPOCHPROBEMAP - The epoch record information associated with epoch N for device with name DEVICENAME
            %
            %
            % The ndi.daq.system GETEPOCHPROBEMAP checks its DAQREADER object to see if it has a method called
            % 'GETEPOCHPROBEMAP' that accepts the EPOCHPROBEMAP filename and the EPOCHFILES for that epoch.
            % If it does have a method by that name, it is called and the output returned. If it does not, then the FILENAVIGATOR
            % parameter's method is called.
            %
            % A migrated session folder's epoch is read from the database
            % only, whatever the reader (Jess Haley, 2026-11-19,
            % did-schema did_v2_standing_wiring_plan.md [wiring read from the
            % database only]): the navigator holds it (ndi.file.navigator/
            % databaseEpochs), and its epoch table already carries it.
            m = methods(ndi_daqsystem_obj.daqreader);
            if ~isempty(intersect(m,'getepochprobemap'))
                epochfiles = ndi_daqsystem_obj.filenavigator.getepochfiles(epoch);
                if ~ndi.file.navigator.isingested(epochfiles)
                    D = ndi_daqsystem_obj.filenavigator.databaseEpochs({epochfiles});
                    if D.found
                        epochprobemap = D.probemap;
                        return;
                    end
                end
                ecfname = ndi_daqsystem_obj.epochprobemapfilename(epoch);
                % it is remarkable that this is allowed in Matlab but it is beautiful
                epochprobemap = ndi_daqsystem_obj.daqreader.getepochprobemap(ecfname,epochfiles);
            else
                if nargin>2
                    epochprobemap = filenaveepochprobemap;
                else
                    epochprobemap = ndi_daqsystem_obj.filenavigator.getepochprobemap(epoch);
                end
            end

        end % getepochprobemap

        function metadata = getmetadata(ndi_daqsystem_obj, epoch, channel)
            % GETMETADATA - get metadata for an epoch
            %
            % METADATA = GETMETADATA(NDI_DAQSYSTEM_OBJ, EPOCH, CHANNEL)
            %
            % Returns the metadata (cell array of entries) for EPOCH for metadata channel
            % CHANNEL. CHANNEL indicates the number of the ndi.daq.metadatareader to use
            % to obtain the data.
            N = numel(ndi_daqsystem_obj.daqmetadatareader);
            if ~ (channel >=1 & channel <= N)
                error(['Metadata channel out of range of ' int2str(min(N,1)) '..' int2str(N) '.']);
            end
            epochfiles = ndi_daqsystem_obj.filenavigator.getepochfiles(epoch);
            if ~ndi.file.navigator.isingested(epochfiles)
                metadata = ndi_daqsystem_obj.daqmetadatareader{channel}.readmetadata(epochfiles);
            else
                metadata = ndi_daqsystem_obj.daqmetadatareader{channel}.readmetadata_ingested(epochfiles,...
                    ndi_daqsystem_obj.session());
            end
        end % getmetadata()

        function [b,d] = ingest(ndi_daqsystem_obj, options)
            % INGEST - ingest the data from an ndi.daq.system into the database
            %
            % [B,D] = INGEST(NDI_DAQSYSTEM_OBJ, ...)
            %
            % Ingest any uningested epochs from an ndi.daq.system object into the database.
            % B is 1 if the operation is successful. D is a cell array of new ndi.document objects
            % that were created and added to the database.
            %
            % The per-epoch work (reading the raw data and compressing it into
            % .nbf.tgz files) runs on a parallel pool when NDI's parallel
            % preferences allow it (see ndi.fun.parallelWorkers: by default, a pool
            % that is already open is used and none is ever opened). All database
            % writes are made serially on the client after the epochs are computed,
            % and the documents are added in the same order as a serial ingest.
            %
            % This function takes name/value pairs that modify its behavior:
            % |---------------------------|-----------------------------------------------|
            % | Parameter (default)       | Description                                   |
            % |---------------------------|-----------------------------------------------|
            % | ShowProgress (true)       | Show a progress bar using                     |
            % |                           |   ndi.gui.component.ProgressBarWindow (silent |
            % |                           |   automatically in headless sessions).        |
            % | ProgressBar ([])          | An existing ProgressBarWindow to add the bar  |
            % |                           |   to. Empty opens/reuses one titled           |
            % |                           |   'NDI Ingest'.                               |
            % |---------------------------|-----------------------------------------------|
            %
            % Example:
            %    [b,d] = mydaqsystem.ingest();
            %
            % See also: ndi.session/ingest, ndi.daq.fun.ingestEpochDocuments,
            %    ndi.fun.parallelWorkers
            arguments
                ndi_daqsystem_obj
                options.ShowProgress (1,1) logical = true
                options.ProgressBar = []
            end
            b = 0;
            et = ndi_daqsystem_obj.epochtable();
            d = {}; % our array of many documents to be added to database

            % find the epochs that still need to be ingested
            needsIngest = false(1,numel(et));
            for i=1:numel(et)
                needsIngest(i) = ~ndi.file.navigator.isingested(et(i).underlying_epochs.underlying);
            end
            etToIngest = et(needsIngest);
            epochFiles = cell(1,numel(etToIngest));
            for i=1:numel(etToIngest)
                epochFiles{i} = etToIngest(i).underlying_epochs.underlying; % epochfiles
            end
            epochIds = {etToIngest.epoch_id};

            progressBar = [];
            barTag = '';
            if options.ShowProgress && ~isempty(epochFiles)
                [progressBar, barTag] = ndi.daq.system.addIngestProgressBar(options.ProgressBar, ...
                    ['Ingesting ' char(ndi_daqsystem_obj.name) ' (' int2str(numel(epochFiles)) ' epochs)']);
            end
            % the database add is one more step after all of the epochs
            numSteps = numel(epochFiles) + 1;

            try
                if ~isempty(epochFiles)
                    % the file navigator documents are made once, serially; they
                    % need the session and its database
                    new_d = ndi_daqsystem_obj.filenavigator.ingest();
                    d = cat(1,d,new_d(:));

                    docsPerEpoch = ndi.daq.fun.ingestEpochDocuments(ndi_daqsystem_obj.daqreader, ...
                        ndi_daqsystem_obj.daqmetadatareader, epochFiles, epochIds, ...
                        'ProgressFcn', @(numDone, numTotal) ndi.daq.system.updateIngestProgressBar( ...
                            progressBar, barTag, numDone/numSteps));
                    d = cat(1,d,docsPerEpoch{:});
                end
                for i=1:numel(d)
                    d{i} = d{i}.set_session_id(ndi_daqsystem_obj.filenavigator.session.id());
                end
                ndi_daqsystem_obj.filenavigator.session.database_add(d);
                ndi_daqsystem_obj.session.cache.clear();
            catch ME
                ndi.daq.system.removeIngestProgressBar(progressBar, barTag);
                rethrow(ME);
            end
            ndi.daq.system.updateIngestProgressBar(progressBar, barTag, 1);
            b = 1;
        end % ingest()

        %% functions that override ndi.documentservice

        function ndi_document_obj_set = newdocument(ndi_daqsystem_obj)
            % NEWDOCUMENT - create a new document set for ndi.daq.system objects
            %
            % NDI_DOCUMENT_OBJ_SET = NEWDOCUMENT(NDI_DAQSYSTEM_OBJ)
            %
            % Creates a set of documents that describe an ndi.daq.system.
            %
            % Once the loaded schema retires the acquisition configuration
            % classes (ndi.daq.rigIsStated), a v2 database gets the rig's
            % setup as statements about its device entity instead
            % (NEWDOCUMENTV2; did-schema [DAQ setup is statements about the
            % rig], Jess Haley, 2026-12-10), and the components write
            % nothing of their own.

            if ~isempty(ndi_daqsystem_obj.session) && ndi_daqsystem_obj.session.writesV2() ...
                    && ndi.daq.rigIsStated()
                docs = ndi_daqsystem_obj.newdocumentV2();
                % the reading software is one entity per program and version,
                % shared by every rig it reads: a rig added after another
                % read by the same program names the stored entity
                % (the software entity and its version assertion; the rig's
                % own documents are kept, so adding a rig twice is still
                % refused as a duplicate)
                isEntity = cellfun(@(d) strcmp(d.document_properties.document_class.class_name, 'entity'), docs);
                ids = cellfun(@(d) d.id(), docs, 'UniformOutput', false);
                shared = setdiff(ids(isEntity), {ndi_daqsystem_obj.id()});
                keep = true(1, numel(docs));
                for i=1:numel(docs)
                    isShared = any(strcmp(ids{i}, shared)) || ...
                        any(ismember(ndi.v2.edgeIds(docs{i}.document_properties, 'entity_id'), shared));
                    if isShared && ~isempty(ndi.daq.system.byId(ndi_daqsystem_obj.session, ids{i}))
                        keep(i) = false;
                    end
                end
                ndi_document_obj_set = docs(keep);
                return;
            end

            ndi_document_obj_set{1} = ndi_daqsystem_obj.filenavigator.newdocument();
            ndi_document_obj_set{2} = ndi_daqsystem_obj.daqreader.newdocument(ndi_daqsystem_obj.session);
            ndi_document_obj_set{3} = ndi.document('daqsystem',...
                'daqsystem.ndi_daqsystem_class', class(ndi_daqsystem_obj),...
                'base.id', ndi_daqsystem_obj.id(),...
                'base.name', ndi_daqsystem_obj.name,...
                'base.session_id', ndi_daqsystem_obj.session.id());
            ndi_document_obj_set{3} = ndi_document_obj_set{3}.set_dependency_value( ...
                'filenavigator_id', ndi_daqsystem_obj.filenavigator.id());
            ndi_document_obj_set{3} = ndi_document_obj_set{3}.set_dependency_value( ...
                'daqreader_id', ndi_daqsystem_obj.daqreader.id());
            for i=1:numel(ndi_daqsystem_obj.daqmetadatareader)
                ndi_document_obj_set{end+1} = ndi_daqsystem_obj.daqmetadatareader{i}.newdocument( ...
                    ndi_daqsystem_obj.session);
                ndi_document_obj_set{3} = ndi_document_obj_set{3}.add_dependency_value_n('daqmetadatareader_id',...
                    ndi_daqsystem_obj.daqmetadatareader{i}.id());
            end
            % a component writing into a v2 database returns its v2 record as
            % a cell array of documents (ndi.file.navigator/newdocument,
            % ndi.daq.reader/newdocument, ndi.daq.metadatareader/newdocument);
            % the set is flat
            if ~isempty(ndi_daqsystem_obj.session) && ndi_daqsystem_obj.session.writesV2()
                % A v2 database gets the v2 record of the system itself: an
                % `acquisition_system` whose id is the system's id and whose
                % `name` is its name, with `software_id` naming a `software`
                % entity whose `name` is the system's class, and `reader_id`,
                % `epoch_file_pattern_id` and `epoch_parameter_reader_id`
                % naming its components by their ids -- the shape DID-matlab's
                % +migrators_j/daqsystem.m writes for a v1 `daqsystem`, and the
                % one this constructor, ndi.vintage.objectClass and
                % daqsystem_load already read. Decided by Jess Haley,
                % 2026-10-29 [v1 writes into a V2 session] (did-schema
                % did_v2_go_forward_class_audit.md): "the end state is that
                % every NDI writer writes V2 documents".
                ndi_document_obj_set{3} = ndi_daqsystem_obj.newdocumentV2();
            end
            flat = {};
            for i=1:numel(ndi_document_obj_set)
                if iscell(ndi_document_obj_set{i})
                    flat = [flat, reshape(ndi_document_obj_set{i}, 1, [])]; %#ok<AGROW>
                else
                    flat{end+1} = ndi_document_obj_set{i}; %#ok<AGROW>
                end
            end
            ndi_document_obj_set = flat;
        end  % newdocument()

        function docs = newdocumentV2(ndi_daqsystem_obj)
            % NEWDOCUMENTV2 - the v2 record of the system itself (see NEWDOCUMENT)
            %
            % DOCS = NEWDOCUMENTV2(NDI_DAQSYSTEM_OBJ)
            %
            % Returns {acquisition_configuration, software entity, device
            % entity} as ndi.document objects, in the system's session (no
            % device entity for a system with no name). The components' own
            % records are made by their newdocument methods.
            %
            % Once the loaded schema retires the acquisition configuration
            % classes (ndi.daq.rigIsStated), the whole rig instead
            % (RIGDOCUMENTSV2).
            %
            if ndi.daq.rigIsStated()
                docs = ndi_daqsystem_obj.rigDocumentsV2();
                return;
            end
            sid = ndi_daqsystem_obj.session.id();
            cls = class(ndi_daqsystem_obj);
            sw = ndi.setup.V2.entityDocuments('software', ...
                struct('name', cls, 'local_identifier', cls), struct(), 'SessionId', sid);
            edges = struct('software_id', ndi.document.idOf(sw{1}), ...
                'reader_id', ndi_daqsystem_obj.daqreader.id(), ...
                'epoch_file_pattern_id', ndi_daqsystem_obj.filenavigator.id());
            if ~isempty(ndi_daqsystem_obj.daqmetadatareader)
                edges.epoch_parameter_reader_id = cellfun(@(m) m.id(), ...
                    ndi_daqsystem_obj.daqmetadatareader, 'UniformOutput', false);
            end
            f = struct();
            if ~isempty(ndi_daqsystem_obj.name)
                f.name = ndi_daqsystem_obj.name;
            end
            % THE RIG'S DEVICE, named by `device_id` (did-schema
            % docs/plans/did_v2_standing_wiring_plan.md [acquisition system
            % is a device entity], [device id required and named by the
            % rig]): one device entity per rig per session, named with the
            % rig's name in `name` only ([local identifier required only
            % where looked up]), as DID-matlab's +migrators_j/daqsystem.m
            % mints it for a v1 daqsystem. Its id is the migration's: derived
            % from the system's id (which is the v1 daqsystem's id when
            % migrated) and the role 'rig device' (did2.convert.mintId), so a
            % session written here and the same session migrated from v1
            % hold the same device id. A rig with no name mints no device,
            % as in the migration.
            dev = ndi.setup.V2.rigDevice(ndi_daqsystem_obj.name, ndi_daqsystem_obj.id(), sid);
            if ~isempty(dev)
                edges.device_id = ndi.document.idOf(dev{1});
            end
            % the class the loaded schema holds: `acquisition_configuration`
            % once did-schema renames `acquisition_system` ([acquisition
            % configuration renamed], Jess Haley, 2026-11-19)
            a = did2.build.document(ndi.vintage.acquisitionConfigurationClass(), f, 'Edges', edges, ...
                'Id', ndi_daqsystem_obj.id(), 'SessionId', sid);
            docs = [{ndi.document(a)}, ...
                cellfun(@(x) ndi.document(x), [sw, dev], 'UniformOutput', false)];
        end % newdocumentV2()

        function docs = rigDocumentsV2(ndi_daqsystem_obj)
            % RIGDOCUMENTSV2 - the rig's acquisition setup, stated about its device
            %
            % DOCS = RIGDOCUMENTSV2(NDI_DAQSYSTEM_OBJ)
            %
            % Returns, as ndi.document objects in the system's session:
            %   - the rig's `device` entity, whose id is the SYSTEM's id (the
            %     v1 `daqsystem` id's successor) and whose `name` is the
            %     system's name;
            %   - the assertions about it (ndi.daq.rigStatementDocuments, as
            %     the build spec's section 2 lays them out): recording file
            %     pattern (id: the file navigator's), epoch file grouping,
            %     probe map file pattern and format, recording file format
            %     (id: the reader's), and per metadata reader a stimulus
            %     parameter file format (id: the metadata reader's) with its
            %     file pattern as a condition;
            %   - the software that reads its files (NDR-matlab for an NDR
            %     reader, NDI-matlab for NDI's own readers), with its version,
            %     and the device's 'read by' relation to it.
            % No class name is stored: the system, navigator, reader and
            % metadata reader classes are chosen in code from the format and
            % the reading software. The terms are not approved yet (one
            % table, ndi.daq.rigTerm).
            %
            % did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided
            % by Jess Haley, 2026-12-10 [DAQ setup is statements about the
            % rig]: "the v1 `daqsystem` id goes to the rig's device entity,
            % and the v1 `filenavigator`, `daqreader` and `daqmetadatareader`
            % ids go to the assertions that replace them".
            %
            sid = ndi_daqsystem_obj.session.id();
            f = struct();
            if ~isempty(ndi_daqsystem_obj.name)
                f.name = char(ndi_daqsystem_obj.name);
            end
            dev = ndi.setup.V2.entityDocuments('device', f, struct(), ...
                'SessionId', sid, 'Id', ndi_daqsystem_obj.id());

            % which class each component is, as the keys the read path
            % chooses its classes from (private/readerClassTable.m, through
            % rigWriterKeys); a class the table does not hold is refused
            % rather than dropped, since it could not be chosen again
            nav = ndi_daqsystem_obj.filenavigator;
            args = {'RecordingFilePatternId', nav.id()};
            if ~isempty(nav.fileparameters)
                args = [args, {'RecordingFilePatterns', cellstr(nav.fileparameters.filematch)}];
            end
            [g, ~, ok] = rigWriterKeys('grouping', class(nav));
            if ~ok
                error('NDI:daq:system:noRigTerm', ...
                    'The file navigator class %s has no epoch file grouping term (ndi.daq.rigTerm).', class(nav));
            end
            args = [args, {'EpochFileGrouping', g}];
            if ~isempty(nav.epochprobemap_fileparameters)
                args = [args, {'ProbeMapPatterns', cellstr(nav.epochprobemap_fileparameters.filematch)}];
            end
            if ~isempty(nav.epochprobemap_class)
                [pm, ~, ok] = rigWriterKeys('probeMap', nav.epochprobemap_class);
                if ~ok
                    error('NDI:daq:system:noRigTerm', ...
                        'The epoch probe map class %s has no probe map file format term (ndi.daq.rigTerm).', nav.epochprobemap_class);
                end
                args = [args, {'ProbeMapFormat', pm}];
            end

            rdr = ndi_daqsystem_obj.daqreader;
            rargs = {};
            if isprop(rdr, 'ndr_reader_string')
                rargs = {rdr.ndr_reader_string};
            end
            [fmt, swKey, ok] = rigWriterKeys('recording', class(rdr), rargs);
            if ~ok
                error('NDI:daq:system:noRigTerm', ...
                    'The reader %s %s has no recording file format term (ndi.daq.rigTerm).', ...
                    class(rdr), strjoin(cellfun(@char, rargs, 'UniformOutput', false), ' '));
            end
            args = [args, {'RecordingFileFormat', fmt, 'RecordingFileFormatId', rdr.id()}];

            md = ndi_daqsystem_obj.daqmetadatareader;
            stim = struct('format', {}, 'pattern', {}, 'id', {});
            for i=1:numel(md)
                [mfmt, ~, ok] = rigWriterKeys('stimulus', class(md{i}));
                if ~ok
                    error('NDI:daq:system:noRigTerm', ...
                        'The metadata reader class %s has no stimulus parameter file format term (ndi.daq.rigTerm).', class(md{i}));
                end
                stim(end+1) = struct('format', mfmt, ...
                    'pattern', char(md{i}.tab_separated_file_parameter), 'id', md{i}.id()); %#ok<AGROW>
            end
            args = [args, {'StimulusReaders', stim}];

            % the reading program: the table's software key, written with the
            % program's own name (rigStatementTerms `software`)
            T = ndi.daq.rigTerm();
            swName = T.software(strcmp({T.software.key}, swKey)).names{1};
            args = [args, {'ReadingSoftware', struct('name', swName, ...
                'version', ndi.daq.system.programVersion(swName))}];

            st = ndi.daq.rigStatementDocuments(ndi_daqsystem_obj.id(), sid, args{:});
            docs = cellfun(@(x) ndi.document(x), [dev, st], 'UniformOutput', false);
        end % rigDocumentsV2()

        function sq = searchquery(ndi_daqsystem_obj)
            % SEARCHQUERY - search for an ndi.daq.system
            %
            % SQ = SEARCHQUERY(NDI_DAQSYSTEM_OBJ)
            %
            % Returns SQ, an ndi.query object that searches the database for the ndi.daq.system object
            %
            sq = ndi.query({'base.id',ndi_daqsystem_obj.id()});  % really this is the only one necessary
            if ~ndi.v2.sessionIsStated()
                % a stated-membership v2 document has no base.session_id;
                % the session's database_search scopes it
                sq = sq & ndi.query({'base.session_id', ndi_daqsystem_obj.session.id()});
            end
            % The name in either home: the class's own `acquisition_system.name`
            % (did-schema #73 item 54; [carried v1 validates against NDI
            % templates], Jess Haley, 2026-10-27) or base.name (v1, and v2
            % documents migrated before).
            % Under either class name: `acquisition_configuration` since
            % [acquisition configuration renamed] (Jess Haley, 2026-11-19).
            sq = sq & ( ndi.v2.classFieldQuery('acquisition_configuration','name','exact_string',ndi_daqsystem_obj.name,'') | ...
                ndi.query('acquisition_system.name','exact_string',ndi_daqsystem_obj.name,'') | ...
                ndi.query('base.name','exact_string',ndi_daqsystem_obj.name,'') );

            sq = sq & ndi.query('','depends_on','filenavigator_id',ndi_daqsystem_obj.filenavigator.id()) & ...
                ndi.query('','depends_on','daqreader_id',ndi_daqsystem_obj.daqreader.id());

        end % searchquery()

    end % methods
    methods (Static, Hidden)
        function v = programVersion(programName)
            % PROGRAMVERSION - the version of a reading program, or '' when unknown
            %
            % V = ndi.daq.system.programVersion(NAME): for 'NDI-matlab',
            % ndi.version(); for 'NDR-matlab', ndr.version() when NDR has
            % one on the path; otherwise ''.
            v = '';
            try
                switch char(programName)
                    case 'NDI-matlab'
                        v = char(ndi.version());
                    case 'NDR-matlab'
                        if ~isempty(which('ndr.version'))
                            v = char(feval('ndr.version'));
                        end
                end
            catch
                v = '';
            end
        end

        function docs = byId(session, id)
            % BYID - the session's documents with base.id ID, as the search
            % ndi.query('base.id','exact_string',ID,'') returns them: read by
            % the documents table's key where the session can
            % (ndi.session/database_read_id, the same answer, with no query to
            % compile; Jess Haley, 2026-11-06: "Speed can't be slower than
            % v1"), else by that search
            if ismethod(session, 'database_read_id') && (ischar(id) || (isstring(id) && isscalar(id)))
                d = session.database_read_id(char(id));
                if isempty(d); docs = {}; else; docs = {d}; end
            else
                docs = session.database_search(ndi.query('base.id','exact_string',id,''));
            end
        end
    end


    methods (Static, Hidden)
        % Helpers for reporting ingestion progress through
        % ndi.gui.component.ProgressBarWindow. They are shared with
        % ndi.session/ingest. Progress reporting must never break an ingest,
        % so every call is guarded.

        function [progressBar, barTag] = addIngestProgressBar(progressBar, label, options)
            % ADDINGESTPROGRESSBAR - add an ingestion bar to a ProgressBarWindow
            %
            % [PROGRESSBAR, BARTAG] = ndi.daq.system.addIngestProgressBar(PROGRESSBAR, LABEL, ...)
            %
            % Adds a bar labeled LABEL to the ndi.gui.component.ProgressBarWindow
            % PROGRESSBAR. If PROGRESSBAR is empty, a window titled 'NDI Ingest' is
            % opened (or the most recent progress window is reused). Returns the
            % window and the tag of the new bar; on any failure both are empty and
            % a warning is issued.
            %
            % Optional name/value pairs: 'Tag' (default: a new unique id) and
            % 'Auto' (default true; remove the bar when it completes).
            arguments
                progressBar
                label (1,:) char
                options.Tag (1,:) char = ''
                options.Auto (1,1) logical = true
            end
            barTag = options.Tag;
            if isempty(barTag)
                barTag = did.ido.unique_id();
            end
            try
                if isempty(progressBar)
                    progressBar = ndi.gui.component.ProgressBarWindow('NDI Ingest','Overwrite',false);
                end
                % ingesting a single epoch can take longer than the window's
                % default timeout, so these bars never time out
                progressBar = progressBar.addBar('Label',label,'Tag',barTag,...
                    'Auto',options.Auto,'Timeout',minutes(Inf));
            catch ME
                warning('NDI:daq:ingest:progressFailed', ...
                    'Could not create an ingestion progress bar: %s', ME.message);
                progressBar = [];
                barTag = '';
            end
        end % addIngestProgressBar()

        function updateIngestProgressBar(progressBar, barTag, fraction)
            % UPDATEINGESTPROGRESSBAR - set an ingestion bar's progress
            %
            % ndi.daq.system.updateIngestProgressBar(PROGRESSBAR, BARTAG, FRACTION)
            %
            % Does nothing if PROGRESSBAR is empty, deleted, or no longer has the
            % bar (for example, because the user closed it).
            if isempty(progressBar) || isempty(barTag) || ~isvalid(progressBar)
                return;
            end
            try
                barNum = progressBar.getBarNum(barTag);
                if isempty(barNum) || strcmpi(progressBar.ProgressBars(barNum).State,'Closed')
                    return;
                end
                progressBar.updateBar(barTag, min(max(fraction,0),1));
            catch ME
                warning('NDI:daq:ingest:progressFailed', ...
                    'Could not update the ingestion progress bar: %s', ME.message);
            end
        end % updateIngestProgressBar()

        function removeIngestProgressBar(progressBar, barTag)
            % REMOVEINGESTPROGRESSBAR - remove an ingestion bar (used on error)
            %
            % ndi.daq.system.removeIngestProgressBar(PROGRESSBAR, BARTAG)
            %
            if isempty(progressBar) || isempty(barTag) || ~isvalid(progressBar)
                return;
            end
            try
                barNum = progressBar.getBarNum(barTag);
                if ~isempty(barNum) && ~strcmpi(progressBar.ProgressBars(barNum).State,'Closed')
                    progressBar.removeBar(barTag);
                end
            catch
                % nothing more to do; the ingest error is what matters
            end
        end % removeIngestProgressBar()
    end % methods (Static, Hidden)
end % ndi.daq.system classdef
