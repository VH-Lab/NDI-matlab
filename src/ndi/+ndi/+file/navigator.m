classdef navigator < ndi.ido & ndi.epoch.epochset.param & ndi.documentservice & ndi.database.ingestion_help
    % ndi.file.navigator - object class for accessing files on disk

    properties (GetAccess=public, SetAccess=protected)
        session                    % The ndi.session to be examined (handle)
        fileparameters                % The parameters for finding files (see ndi.file.navigator/SETFILEPARAMETERS)
        epochprobemap_fileparameters  % The parameters for finding the epochprobemap files (see ndi.file.navigator/SETEPOCHPROBEMAPFILEPARAMETERS)
    end

    properties (Access = private)
        % Note: This value will be a containers.Map. This support changes
        % being saved to object even though object is a value-type object
        cached_epochfilenames
        % containers.Map: a session folder's epoch files (joined) -> what the
        % migrated database holds for that epoch (see DATABASEEPOCHS)
        cached_database_epochs
        % containers.Map: the epochs the database holds for this rig, with
        % their files read from the database (see DATABASEHELDEPOCHS), by
        % the epoch ids left out
        cached_held_epochs
    end

    methods
        function obj = navigator(session_, fileparameters_, epochprobemap_class_, epochprobemap_fileparameters_)
            % ndi.file.navigator - Create a new ndi.file.navigator object that is associated with an session and daqsystem
            %
            %   OBJ = ndi.file.navigator(SESSION, [ FILEPARAMETERS, EPOCHPROBEMAP_CLASS, EPOCHPROBEMAP_FILEPARAMETERS])
            %                 or
            %   OBJ = ndi.file.navigator(SESSION, NDI_FILENAVIGATOR_DOC_OBJ)
            %
            % Creates a new ndi.file.navigator object that negotiates the data tree of daqsystem's data that is
            % stored at the file path PATH.
            %
            % Inputs:
            %      SESSION: an ndi.session
            % Optional inputs:
            %      FILEPARAMETERS: the files that are recorded in each epoch of DEVICE in this
            %          data tree style (see ndi.file.navigator/SETFILEPARAMETERS for description)
            %      EPOCHPROBEMAP_CLASS: the class of epoch_record to be used; 'ndi.epoch.epochprobemap_daqsystem' is used by default
            %      EPOCHPROBEMAP_FILEPARAMETERS: the file parameters to search for the epoch record file among the files
            %          present in each epoch (see ndi.file.navigator/SETEPOCHPROBEMAPFILEPARAMETERS). By default, the file location
            %          specified in ndi.file.navigator/EPOCHPROBEMAPFILENAME is used
            %
            % Output: OBJ - an ndi.file.navigator object
            %
            % See also: ndi.session
            %
            if nargin==2 & isa(session_,'ndi.session') & isa(fileparameters_,'ndi.document')
                filenavdoc = fileparameters_;
                % extract parameters from the document -- BOTH VINTAGES.
                % V_eta renames the class (filenavigator ->
                % epoch_file_pattern) AND all three fields
                % (+migrators_j/filenavigator.m:34-36):
                %     fileparameters               -> data_file_pattern
                %     epochprobemap_fileparameters -> epoch_map_pattern
                %     epochprobemap_class          -> epoch_map_format
                % ndi.vintage.field resolves both halves from one map.
                %
                % THE eval IS VINTAGE-SPECIFIC AND THAT IS THE SUBTLE PART.
                % v1 stores these two as a MATLAB EXPRESSION and the reader
                % eval's it; V_eta declares them as string LISTS -- already
                % the value the eval produced. Eval'ing a V_eta list would
                % try to execute the pattern text itself. So the vintage
                % decides, and it is asked explicitly rather than guessed
                % from whether the value happens to look like code.
                [~, vintage] = ndi.vintage.entryFor(filenavdoc);
                isEta = strcmp(vintage, 'V_eta');

                fileparameters_ = ndi.file.navigator.patternFromDocument( ...
                    filenavdoc, 'fileparameters', isEta);
                epochprobemap_fileparameters_ = ndi.file.navigator.patternFromDocument( ...
                    filenavdoc, 'epochprobemap_fileparameters', isEta);
                epochprobemap_class_ = ndi.vintage.field(filenavdoc, 'epochprobemap_class');
                obj.identifier = ndi.document.idOf(filenavdoc.document_properties);
            else
                if nargin<4
                    epochprobemap_fileparameters_ = [];
                end
                if nargin<3
                    epochprobemap_class_ = 'ndi.epoch.epochprobemap_daqsystem';
                end
                if nargin<2
                    fileparameters_ = [];
                end
                if nargin<1
                    session_ = [];
                end
            end

            % now we have our parameters defined, build the object

            if ~isempty(session_)
                if ~isa(session_,'ndi.session')
                    error(['experiment must be an ndi.session object']);
                else
                    obj.session= session_;
                end
            else
                obj.session=[];
            end

            if ~isempty(fileparameters_)
                obj = obj.setfileparameters(fileparameters_);
            else
                obj.fileparameters = {};
            end

            if ~isempty(epochprobemap_class_)
                obj.epochprobemap_class = epochprobemap_class_;
            else
                obj.epochprobemap_class = 'ndi.epoch.epochprobemap_daqsystem';
            end

            if ~isempty(epochprobemap_fileparameters_)
                obj = obj.setepochprobemapfileparameters(epochprobemap_fileparameters_);
            else
                obj.epochprobemap_fileparameters = {};
            end

            if isempty(obj.cached_epochfilenames)
                obj.cached_epochfilenames = containers.Map(...
                    'KeyType', 'double', 'ValueType', 'any');
            end
            if isempty(obj.cached_database_epochs)
                obj.cached_database_epochs = containers.Map(...
                    'KeyType', 'char', 'ValueType', 'any');
            end
            if isempty(obj.cached_held_epochs)
                obj.cached_held_epochs = containers.Map(...
                    'KeyType', 'char', 'ValueType', 'any');
            end
        end % filenavigator()

        %% functions that used to override HANDLE

        function b = eq(ndi_filenavigator_obj_a, ndi_filenavigator_obj_b)
            % EQ - determines whether two ndi.file.navigator objects are equivalent
            %
            % B = EQ(NDI_FILENAVIGATOR_OBJ_A, NDI_FILENAVIGATOR_OBJ_B)
            %
            % Returns 1 if the ndi.file.navigator objects are equivalent, and 0 otherwise.
            % This equivalency does not depend on NDI_FILENAVIGATOR_OBJ_A and NDI_FILENAVIGATOR_OBJ_B are
            % the same HANDLE objects. They can be equivalent and occupy different places in memory.
            parameternames = {'session','fileparameters','epochprobemap_class','epochprobemap_fileparameters'};
            b = 1;
            for i=1:numel(parameternames)
                b = b & eqlen(getfield(ndi_filenavigator_obj_a,parameternames{i}),getfield(ndi_filenavigator_obj_b,parameternames{i}));
                if ~b
                    break; % can stop checking
                end
            end
        end % eq()

        %% functions that override NDI_BASE

        %% functions that override the methods of ndi.epoch.epochset.param

        function [cache,key] = getcache(ndi_filenavigator_obj)
            % GETCACHE - return the NDI_CACHE and key for ndi.file.navigator
            %
            % [CACHE,KEY] = GETCACHE(NDI_FILENAVIGATOR_OBJ)
            %
            % Returns the CACHE and KEY for the ndi.file.navigator object.
            %
            % The CACHE is returned from the associated session.
            % The KEY is the string 'filenavigator_' followed by the object's id.
            %
            % See also: ndi.file.navigator

            cache = [];
            key = [];
            if isa(ndi_filenavigator_obj.session,'handle')
                cache = ndi_filenavigator_obj.session.cache;
                key = ['filenavigator_' ndi_filenavigator_obj.id()];
            end
        end

        function [et] = buildepochtable(ndi_filenavigator_obj)
            % BUILDEPOCHTABLE - Return an epoch table for ndi.file.navigator
            %
            % ET = BUILDEPOCHTABLE(NDI_EPOCHSET_OBJ)
            %
            % ET is a structure array with the following fields:
            % Fieldname:                | Description
            % ------------------------------------------------------------------------
            % 'epoch_number'            | The number of the epoch (may change)
            % 'epoch_id'                | The epoch ID code (will never change once established)
            %                           |   This uniquely specifies the epoch within the session.
            % 'epoch_session_id'        | The ID of the session that contains this epoch.
            % 'epochprobemap'           | The epochprobemap object from each epoch
            % 'epoch_clock'             | A cell array of ndi.time.clocktype objects that describe the type of clocks available
            % 't0_t1'                   | A cell array of ordered pairs [t0 t1] that indicates, for each ndi.time.clocktype, the start and stop
            %                           |   time of this epoch. The time units of t0_t1{i} match epoch_clock{i}.
            % 'underlying_epochs'       | A structure array of the ndi.epoch.epochset objects that comprise these epochs.
            %                           |   It contains fields 'underlying', 'epoch_number', 'epoch_id', and 'epochprobemap'
            %                           |   'underlying' contains the file list for each epoch; 'epoch_id' and 'epoch_number'
            %                           |   match those of NDI_FILENAVIGATOR_OBJ

            dT = tic;
            [all_epochs,epochprobemaps] = ndi_filenavigator_obj.selectfilegroups();
            ndi.vintage.diagT('nav.bet.selectfilegroups', dT); dT = tic;
            % a migrated session folder's epochs, read from the database in
            % one pass (DATABASEEPOCHS); EPOCHID and GETEPOCHPROBEMAP below
            % answer from it
            ndi_filenavigator_obj.databaseEpochs(all_epochs);
            ndi.vintage.diagT('nav.bet.databaseEpochs', dT); dT = tic;

            ue = emptystruct('underlying','epoch_id','epoch_session_id','epochprobemap','epoch_clock');
            et = emptystruct('epoch_number','epoch_id','epoch_session_id','epochprobemap',...
                'epoch_clock','t0_t1','underlying_epochs');

            for i=1:numel(all_epochs)
                et_here = emptystruct('epoch_number','epoch_id','epoch_session_id',...
                    'epochprobemap','underlying_epochs');
                et_here(1).underlying_epochs = ue;
                et_here(1).underlying_epochs(1).underlying = all_epochs{i};
                et_here(1).underlying_epochs(1).epoch_id = epochid(ndi_filenavigator_obj, i, all_epochs{i});
                et_here(1).underlying_epochs(1).epoch_session_id = ndi_filenavigator_obj.session.id();
                et_here(1).underlying_epochs(1).epoch_clock = {ndi.time.clocktype('no_time')}; % filenavigator does not keep time
                et_here(1).underlying_epochs(1).t0_t1 = {[NaN NaN]}; % filenavigator does not keep time
                et_here(1).epoch_number = i;
                if ~isempty(epochprobemaps{i})
                    et_here(1).epochprobemap = epochprobemaps{i};
                else
                    et_here(1).epochprobemap = getepochprobemap(ndi_filenavigator_obj,i, all_epochs{i});
                end
                et_here(1).epoch_clock = epochclock(ndi_filenavigator_obj,i);
                et_here(1).t0_t1 = t0_t1(ndi_filenavigator_obj,i);
                et_here(1).epoch_id = epochid(ndi_filenavigator_obj, i, all_epochs{i});
                et_here(1).epoch_session_id = ndi_filenavigator_obj.session.id();
                et(end+1) = et_here;
            end
            ndi.vintage.diagT('nav.bet.loop', dT);
        end % epochtable()

        function epochprobemap = getepochprobemap(ndi_file_navigator_obj, N, epochfiles)
            % GETEPOCHPROBEMAP - Return the epoch record for a given ndi.file.navigator epoch number
            %
            %  EPOCHPROBEMAP = GETEPOCHPROBEMAP(NDI_EPOCHSET_PARAM_OBJ, N, EPOCHFILES)
            %
            % Inputs:
            %     NDI_EPOCHSET_PARAM_OBJ - the ndi.epoch.epochset.param object
            %     N - the epoch number or identifier
            %     EPOCHFILES - the files for this epoch
            %
            % Output:
            %     EPOCHPROBEMAP - The epoch record information associated with epoch N for device with name DEVICENAME
            %
            if nargin<3
                epochfiles = ndi_file_navigator_obj.getepochfiles(N);
            end

            if ndi.file.navigator.isingested(epochfiles)
                % an ingested epoch the database holds with no
                % ingestion_manifest (its files are its bodies,
                % DATABASEHELDEPOCHS): its probe map was read with it
                H = ndi_file_navigator_obj.lastHeldEpochs();
                at = find(strcmp({H.epoch_id}, ...
                    ndi.file.navigator.ingestedfiles_epochid(epochfiles)), 1);
                if ~isempty(at) && H(at).ingested
                    epochprobemap = H(at).probemap;
                    return;
                end
                d = ndi_file_navigator_obj.getepochingesteddoc(epochfiles);
                % Same untrusted-class-name check as the non-ingested branch
                % below, which reaches ndi.epoch.epochset.param/getepochprobemap.
                probemapClass = ndi_file_navigator_obj.epochprobemap_class;
                ndi.validators.mustBeClassnameOfType(probemapClass, 'ndi.epoch.epochprobemap');
                % either vintage: a migrated ingestion_manifest's probe map
                % is rebuilt from its statements (ndi.vintage.ingestedEpochs)
                e = ndi.vintage.ingestedEpochs(ndi_file_navigator_obj.session, {d}, probemapClass);
                epochprobemap = e(1).probemap;
            else
                % a migrated session folder's epoch: the probe map is read
                % from the database only (DATABASEEPOCHS)
                D = ndi_file_navigator_obj.databaseEpochs({epochfiles});
                if D.found
                    epochprobemap = D.probemap;
                    return;
                end
                epochprobemap = getepochprobemap@ndi.epoch.epochset.param(ndi_file_navigator_obj, N);
            end
        end % getepochprobemap

        function D = databaseEpochs(ndi_filenavigator_obj, epochfiles)
            % DATABASEEPOCHS - what a migrated session's database holds for epochs found in its folder
            %
            % D = DATABASEEPOCHS(NDI_FILENAVIGATOR_OBJ, EPOCHFILES)
            %
            % EPOCHFILES is a cell array of the file lists of epochs this
            % navigator found in the session folder. D is a struct array, one
            % per list, with fields FOUND, EPOCH_ID, PROBEMAP and EPOCH_DOC_ID
            % (ndi.vintage.folderEpochs). An ingested epoch is never found here
            % (it is read from its ingestion document). The answers are kept
            % for the life of this object, so each epoch is looked up once.
            %
            % Jess Haley, 2026-11-19, did-schema
            % docs/plans/did_v2_standing_wiring_plan.md: [wiring read from
            % the database only] after migration NDI reads a session's wiring
            % only from its `connected to` relations, not from the
            % `*.epochprobemap.ndi` files (an edit to a file after migration is
            % not seen); [no new hidden epoch-id files] an epoch's id is read
            % from its `recording epoch` entity's `local_identifier` and no new
            % `.epochid.ndi` file is written. So for an epoch the database
            % holds (FOUND), EPOCHID and GETEPOCHPROBEMAP answer from it. An
            % epoch the migration never saw (not FOUND; on a v1 database,
            % every epoch) is read from the folder as before: its id and
            % entity are written by the v2 epoch writer ([ingest writes v2
            % directly]), which is not built yet.
            %
            % See also ndi.vintage.folderEpochs.
            n = numel(epochfiles);
            D = struct('found', num2cell(false(1, n)), 'epoch_id', {''}, 'probemap', {[]}, ...
                'epoch_doc_id', {''});
            if n == 0 || ~isa(ndi_filenavigator_obj.session, 'ndi.session') || ...
                    ~ndi.daq.reader.isv2database(ndi_filenavigator_obj.session)
                return;
            end
            cache = ndi_filenavigator_obj.cached_database_epochs;
            if ~isa(cache, 'containers.Map')
                cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            end
            keys = cell(1, n);
            ask = false(1, n);
            for i = 1:n
                files = cellstr(epochfiles{i});
                keys{i} = strjoin(files(:)', char(10));
                ask(i) = ~ndi.file.navigator.isingested(files) && ~isKey(cache, keys{i});
            end
            if any(ask)
                probemapClass = ndi_filenavigator_obj.epochprobemap_class;
                ndi.validators.mustBeClassnameOfType(probemapClass, 'ndi.epoch.epochprobemap');
                % the id a manifest's rows are owned by: a stated rig's
                % device (its manifests name it by `acquisition_system_id`,
                % which ndi.vintage.ingestedEpochs compares to PatternId),
                % else this navigator's own id
                ownerId = ndi_filenavigator_obj.acquisitionSystemId();
                if isempty(ownerId)
                    ownerId = ndi_filenavigator_obj.id();
                end
                got = ndi.vintage.folderEpochs(ndi_filenavigator_obj.session, ...
                    ownerId, epochfiles(ask), probemapClass);
                idx = find(ask);
                for k = 1:numel(idx)
                    cache(keys{idx(k)}) = got(k);
                end
            end
            for i = 1:n
                if isKey(cache, keys{i})
                    D(i) = cache(keys{i});
                end
            end
        end % databaseEpochs

        function d = getepochingesteddoc(ndi_filenavigator_obj, epochfiles)
            % GETEPOCHINGESTEDDOC - get an ingested epoch document if it exists
            %
            % D = GETEPOCHINGESTEDDOC(NDI_FILENAVIGATOR_OBJ, EPOCHFILES)
            %
            % Returns the document if it exists, empty if it doesn't.
            %
            d = [];
            if ndi.file.navigator.isingested(epochfiles)
                epochid = ndi.file.navigator.ingestedfiles_epochid(epochfiles);
                % both vintages (ndi.vintage.ingestedQuery; Jess Haley
                % 2026-10-22 [ingested epochs found]). A v1 document is asked
                % for its epoch_id in the query; a migrated manifest keeps the
                % id on its epoch entity, so it is matched after the search.
                manifests = ndi.query('','isa','ingestion_manifest');
                if ndi.daq.reader.isv2database(ndi_filenavigator_obj.session)
                    % only the manifests whose epoch entity is this one
                    % (did2 resolves the edge's target query): every
                    % manifest of the navigator, rebuilt to read its id,
                    % made each call cost a whole epoch table (the
                    % migrated epoch-read speed fix, Jess Haley 2026-11-06).
                    % The ids are still matched below, so the answer is the
                    % one the whole list gave.
                    manifests = manifests & ndi.query('','depends_on','epoch_id', ...
                        ndi.v2.classFieldQuery('entity','local_identifier','exact_string',epochid,''));
                end
                epoch_query = ndi.vintage.ingestedQuery(ndi_filenavigator_obj.id(), ...
                    ndi_filenavigator_obj.session.id(), ndi_filenavigator_obj.acquisitionSystemId()) & ...
                    (ndi.query('epochfiles_ingested.epoch_id','exact_string',epochid) | ...
                     manifests);
                d = ndi.vintage.ingestedSearch(ndi_filenavigator_obj.session, epoch_query);
                if ~isempty(d)
                    e = ndi.vintage.ingestedEpochs(ndi_filenavigator_obj.session, d, ...
                        ndi_filenavigator_obj.epochprobemap_class);
                    d = d(strcmp({e.epoch_id}, epochid));
                end
                if numel(d)==1
                    d = d{1};
                else
                    error(['Expected 1 file navigator ingested document, but found ' int2str(numel(d)) '.']);
                end
            end
        end

        function id = epochid(ndi_filenavigator_obj, epoch_number, epochfiles)
            % EPOCHID - Get the epoch identifier for a particular epoch
            %
            % ID = EPOCHID (NDI_FILENAVIGATOR_OBJ, EPOCH_NUMBER)
            %
            % Returns the epoch identifier string for the epoch EPOCH_NUMBER.
            % If it doesn't exist, it is created.
            %
            %
            id = '';
            if nargin<3
                epochfiles = getepochfiles(ndi_filenavigator_obj,epoch_number);
            end

            if ndi.file.navigator.isingested(epochfiles)
                id = ndi.file.navigator.ingestedfiles_epochid(epochfiles);
            else
                % a migrated session folder's epoch: its id is its recording
                % epoch entity's local_identifier, and no hidden file is
                % written ([no new hidden epoch-id files]; DATABASEEPOCHS)
                D = ndi_filenavigator_obj.databaseEpochs({epochfiles});
                if D.found
                    id = D.epoch_id;
                    return;
                end
                eidfname = epochidfilename(ndi_filenavigator_obj, epoch_number, epochfiles);
                if isfile(eidfname)
                    id = text2cellstr(eidfname);
                    id = id{1};
                else
                    id = ['epoch_' ndi.ido.unique_id()];
                    str2text(eidfname,id);
                end
            end
        end %epochid()
        
        function eidfname = epochidfilename(ndi_filenavigator_obj, number, epochfiles)
            % EPOCHIDFILENAME - return the file path for the ndi.epoch.epochprobemap_daqsystem file for an epoch
            %
            % ECFNAME = EPOCHIDFILENAME(NDI_FILENAVIGATOR_OBJ, NUMBER)
            %
            % Returns the EPOCHIDFILENAME for the ndi.daq.system NDI_DEVICE_OBJ for epoch NUMBER.
            % If there are no files in epoch NUMBER, an error is generated.
            %
            % In the base class, ndi.epoch.epochprobemap_daqsystem data is stored as a hidden file in the same directory
            % as the first epoch file. If the first file in the epoch file list is 'PATH/MYFILENAME.ext', then
            % the ndi.epoch.epochprobemap_daqsystem data is stored as 'PATH/.MYFILENAME.ext.epochid.ndi.'.
            %
            fmstr = filematch_hashstring(ndi_filenavigator_obj);
            if nargin<3 % undocumented 3rd argument
                epochfiles = ndi_filenavigator_obj.getepochfiles_number(number);
            end
            if isempty(epochfiles)
                error(['No files in epoch number ' ndi_filenavigator_obj.epoch2str(number) '.']);
            else
                if ndi.file.navigator.isingested(epochfiles)
                    eidfname = '';
                else
                    [parentdir,filename]=fileparts(epochfiles{1});
                    eidfname = [parentdir filesep '.' filename '.' fmstr '.epochid.ndi'];
                end
            end
        end % epochidfilename()

        function ecfname = epochprobemapfilename(ndi_filenavigator_obj, number)
            % EPOCHPROBEMAPFILENAME - return the file name for the ndi.epoch.epochprobemap_daqsystem file for an epoch
            %
            % ECFNAME = EPOCHPROBEMAPFILENAME(NDI_FILENAVIGATOR_OBJ, NUMBER)
            %
            % Returns the EPOCHPROBEMAPFILENAME for the ndi.file.navigator NDI_FILENAVIGATOR_OBJ for epoch NUMBER.
            % If there are no files in epoch NUMBER, an error is generated. The file name is returned with
            % a full path. NUMBER cannot be an epoch_id.
            %
            % The file name is determined by examining if the user has specified any
            % EPOCHPROBEMAP_FILEPARAMETERS; if not, then the DEFAULTEPOCHPROBEMAPFILENAME is used.
            %
            % See also: ndi.file.navigator/SETEPOCHPROBEMAPFILEPARAMETERS, ndi.file.navigator/DEFAULTEPOCHPROBEMAPFILENAME
            %
            % default
            ecfname = defaultepochprobemapfilename(ndi_filenavigator_obj, number);
            
            % see if we need to use a different name based on EPOCHPROBEMAP_FILEPARAMETERS

            if ~isempty(ndi_filenavigator_obj.epochprobemap_fileparameters)
                epochfiles = ndi_filenavigator_obj.getepochfiles_number(number);
                if ndi.file.navigator.isingested(epochfiles)
                    ecfname = '';
                    return;
                end
                fn = {};
                isshadow = false(1,numel(epochfiles));
                for i=1:length(epochfiles)
                    [pa,name,ext] = fileparts(epochfiles{i});
                    fn{i} = [name ext];
                    % some file systems (e.g., macOS) create AppleDouble shadow
                    % files that begin with '._'; never treat these as epochprobemap files
                    isshadow(i) = startsWith(fn{i},'._');
                end
                for i=1:numel(ndi_filenavigator_obj.epochprobemap_fileparameters.filematch)
                    tf = strcmp_substitution(ndi_filenavigator_obj.epochprobemap_fileparameters.filematch{i}, fn);
                    indexes = find(tf);
                    indexes = indexes(~isshadow(indexes)); % drop any matched shadow files
                    if numel(indexes)>0
                        ecfname = epochfiles{indexes(1)};
                        break;
                    end
                end
            end
        end % epochprobemapfilename

        function ecfname = defaultepochprobemapfilename(ndi_filenavigator_obj, number)
            % DEFAULTEPOCHPROBEMAPFILENAME - return the default file name for the ndi.epoch.epochprobemap_daqsystem file for an epoch
            %
            % ECFNAME = DEFAULTEPOCHPROBEMAPFILENAME(NDI_FILENAVIGATOR_OBJ, NUMBER)
            %
            % Returns the default EPOCHPROBEMAPFILENAME for the ndi.daq.system NDI_DEVICE_OBJ for epoch NUMBER.
            % If there are no files in epoch NUMBER, an error is generated. NUMBER cannot be an epoch id.
            %
            % In the base class, ndi.epoch.epochprobemap_daqsystem data is stored as a hidden file in the same directory
            % as the first epoch file. If the first file in the epoch file list is 'PATH/MYFILENAME.ext', then
            % the default ndi.epoch.epochprobemap_daqsystem data is stored as 'PATH/.MYFILENAME.ext.epochprobemap.ndi.'.
            % This may be overridden if there is an EPOCHPROBEMAP_FILEPARAMETERS set.
            %
            % See also: ndi.file.navigator/SETEPOCHPROBEMAPFILEPARAMETERS
            %
            %
            fmstr = filematch_hashstring(ndi_filenavigator_obj);
            epochfiles = ndi_filenavigator_obj.getepochfiles_number(number);
            if isempty(epochfiles)
                error(['No files in epoch number ' ndi_filenavigator_obj.epoch2str(number) '.']);
            elseif ndi.file.navigator.isingested(epochfiles)
                ecfname = '';
            else
                [parentdir,filename]=fileparts(epochfiles{1});
                ecfname = [parentdir filesep '.' filename '.' fmstr '.epochprobemap.ndi'];
            end
        end % defaultepochprobemapfilename

        %% functions that set and return internal parameters of ndi.file.navigator

        function ndi_filenavigator_obj = setfileparameters(ndi_filenavigator_obj, thefileparameters)
            % SETFILEPARAMETERS - Set the fileparameters field of a ndi.file.navigator object
            %
            %  NDI_FILENAVIGATOR_OBJ = SETFILEPARAMETERS(NDI_FILENAVIGATOR_OBJ, THEFILEPARAMETERS)
            %
            %  THEFILEPARAMETERS is a string or cell list of strings that specifies the files
            %  that comprise an epoch.
            %
            %         Example: filematch = '.*\.ext\>'
            %         Example: filematch = {'myfile1.ext1', 'myfile2.ext2'}
            %         Example: filematch = {'#.ext1',  'myfile#.ext2'} (# is the same, unknown string)
            %
            %
            %  Alternatively, THEFILEPARAMETERS can be delivered as a structure with the following fields:
            %  Fieldname:              | Description
            %  ----------------------------------------------------------------------
            %  filematch               | A string or cell list of strings that need to be matched
            %                          | Regular expressions are allowed
            %                          |   Example: filematch = '.*\.ext\>'
            %                          |   Example: filematch = {'myfile1.ext1', 'myfile2.ext2'}
            %                          |   Example: filematch = {'#.ext1',  'myfile#.ext2'} (# is the same, unknown string)
            %
            %
            if isa(thefileparameters,'char')
                thefileparameters = {thefileparameters};
            end
            if isa(thefileparameters,'cell')
                thefileparameters = struct('filematch',{thefileparameters});
            end
            ndi_filenavigator_obj.fileparameters = thefileparameters;
        end %setfileparameters()

        function ndi_filenavigator_obj = setepochprobemapfileparameters(ndi_filenavigator_obj, theepochprobemapfileparameters)
            % SETEPOCHPROBEMAPFILEPARAMETERS - Set the epoch record fileparameters field of a ndi.file.navigator object
            %
            %  NDI_FILENAVIGATOR_OBJ = SETEPOCHPROBEMAPFILEPARAMETERS(NDI_FILENAVIGATOR_OBJ, THEEPOCHPROBEMAPFILEPARAMETERS)
            %
            %  THEEPOCHPROBEMAPFILEPARAMETERS is a string or cell list of strings that specifies the epoch record
            %  file. By default, if no parameters are specified, the epoch record file is located at:
            %   [EXP]/.ndi/device_name/epoch_NNNNNNNNN.ndierf, where [EXP] is the session's path.
            %
            %  However, one can pass search parameters that will search among all the file names returned by
            %  ndi.file.navigator/GETEPOCHS. The search parameter should be a regular expression or a set of regular
            %  expressions such as:
            %
            %         Example: theepochprobemapfileparameters = '.*\.ext\>'
            %         Example: theepochprobemapfileparameters = {'myfile1.ext1', 'myfile2.ext2'}
            %         Example: theepochprobemapfileparameters = {'#.ext1',  'myfile#.ext2'} (# is the same, unknown string)
            %
            if isa(theepochprobemapfileparameters,'char')
                theepochprobemapfileparameters = {theepochprobemapfileparameters};
            end
            if isa(theepochprobemapfileparameters,'cell')
                theepochprobemapfileparameters = struct('filematch',{theepochprobemapfileparameters});
            end
            ndi_filenavigator_obj.epochprobemap_fileparameters = theepochprobemapfileparameters;
        end % setepochprobemapfileparameters()

        function thepath = path(ndi_filenavigator_obj)
            % PATH - Return the file path for the ndi.file.navigator object
            %
            % THEPATH = PATH(NDI_FILENAVIGATOR_OBJ)
            %
            % Returns the path of the ndi.session associated with the ndi.file.navigator object
            % NDI_FILENAVIGATOR_OBJ.
            %
            if ~isa(ndi_filenavigator_obj.session,'ndi.session')
                error(['No valid ndi.session associated with this filenavigator object.']);
            else
                thepath = ndi_filenavigator_obj.session.getpath;
            end
        end % path

        function [epochfiles_disk] = selectfilegroups_disk(ndi_filenavigator_obj)
            % SELECTFILEGROUPS_DISK - select groups of files that will comprise epochs on disk
            %
            % EPOCHFILES = SELECTFILEGROUPS_DISK(NDI_FILENAVIGATOR_OBJ)
            %
            % Return the files on disk that comprise epochs.
            %

            % Memoize function which is called repeatedly with same input args
            persistent memoizedFindFileGroups
            if isempty(memoizedFindFileGroups)
                memoizedFindFileGroups = memoize(@findfilegroups);
                memoizedFindFileGroups.CacheSize = 10;
            end

            exp_path = ndi_filenavigator_obj.path();
            epochfiles_disk = memoizedFindFileGroups(exp_path, ndi_filenavigator_obj.fileparameters.filematch);
            % drop hidden files and macOS AppleDouble ('._') shadow files
            epochfiles_disk = ndi.util.removehiddenfilegroups(epochfiles_disk);
        end

        function [epochfiles, epochprobemaps] = selectfilegroups(ndi_filenavigator_obj)
            % SELECTFILEGROUPS - Return groups of files that will comprise epochs
            %
            % EPOCHFILES = SELECTFILEGROUPS(NDI_FILENAVIGATOR_OBJ)
            %
            % Return the files that comprise epochs.
            %
            % EPOCHFILES{n} will be a cell list of the files in epoch n.
            %
            % For ndi.file.navigator, this simply uses the file matching parameters.
            %
            % See also: ndi.file.navigator/SETFILEPARAMETERS
            %
            % Step 1: find epochs on disk

            dS = tic;
            epochfiles_disk = ndi_filenavigator_obj.selectfilegroups_disk();
            ndi.vintage.diagT('nav.sfg.disk', dS); dS = tic;

            % Step 2: see if we have any ingested epochs
            d_ingested = [];
            has_ingested_epoch = ndi_filenavigator_obj.get_cached_value('has_ingested_epoch', 'logical');

            check_ingested = isempty(has_ingested_epoch) || has_ingested_epoch;
            if check_ingested
                % both vintages: v1 epochfiles_ingested by filenavigator_id, a
                % migrated ingestion_manifest by epoch_file_pattern_id (the
                % navigator's own id) -- Jess Haley 2026-10-22 [ingested
                % epochs found], ndi.vintage.ingestedQuery
                epoch_query = ndi.vintage.ingestedQuery(ndi_filenavigator_obj.id(), ...
                    ndi_filenavigator_obj.session.id(), ndi_filenavigator_obj.acquisitionSystemId());
                d_ingested = ndi.vintage.ingestedSearch(ndi_filenavigator_obj.session, epoch_query);

                ndi_filenavigator_obj.add_cached_value('has_ingested_epoch', 'logical', ~isempty(d_ingested));
            end

            % The class name is constant across the loop, so check it once here.
            % feval alone cannot execute an arbitrary expression, but without this
            % it would still instantiate whatever class an untrusted document named.
            probemapClass = ndi_filenavigator_obj.epochprobemap_class;
            ingested = struct('epoch_id', {}, 'files', {}, 'probemap', {}, 'vintage', {});
            if ~isempty(d_ingested)
                ndi.validators.mustBeClassnameOfType(probemapClass, 'ndi.epoch.epochprobemap');
                % id, files and probe map of each, in either vintage
                ingested = ndi.vintage.ingestedEpochs(ndi_filenavigator_obj.session, d_ingested, probemapClass);
            end
            epoch_id_ingested = {ingested.epoch_id};
            ndi.vintage.diagT('nav.sfg.ingested', dS); dS = tic;

            % Step 3: the epochs the database holds, their files read from
            % the database (DATABASEHELDEPOCHS; [an epoch's files are read
            % from the database], Jess Haley, 2026-12-27). An epoch an
            % ingestion_manifest lists is read from the manifest, as before.
            % KEEP STEP 2 FIRST when the manifest branch goes (did-schema#655):
            % an epoch kept whole as a v1 epochfiles_ingested (Dab's 25,
            % whose probe-map rows have no v2 home) is held by the walk too,
            % which builds it no probe map; it is left out of the walk here
            % and read from the kept document (TestDatabaseHeldEpochs/
            % testAKeptV1IngestedEpochReadsItsProbeMapFromTheKeptDocument).
            held = ndi_filenavigator_obj.databaseHeldEpochs(epoch_id_ingested);
            ndi.vintage.diagT('nav.sfg.held', dS); dS = tic;
            if ~isempty(held)
                [epochfiles, epochprobemaps] = ndi_filenavigator_obj.withHeldEpochs( ...
                    held, ingested, epochfiles_disk);
                ndi.vintage.diagT('nav.sfg.withHeld', dS);
                return;
            end

            if isempty(d_ingested) % nothing ingested,
                epochfiles = epochfiles_disk;
                epochprobemaps = cell(numel(epochfiles),1);
                return;
            end

            % Step 4: reconcile epochs on disk and those that are ingested

            epoch_id_disk = {};
            % a migrated session folder's epochs, read from the database in
            % one pass, so EPOCHID answers each from it (DATABASEEPOCHS)
            ndi_filenavigator_obj.databaseEpochs(epochfiles_disk);
            for i=1:numel(epochfiles_disk)
                epoch_id_disk{i} = ndi_filenavigator_obj.epochid(i,epochfiles_disk{i});
            end

            [c,ia] = unique(cat(1,epoch_id_ingested(:),epoch_id_disk(:)));

            epochfiles = {};
            epochprobemaps = {};
            for i=1:numel(c)
                if ia(i)<=numel(epoch_id_ingested)
                    epochfiles{i} = ingested(ia(i)).files;
                    epochprobemaps{i} = ingested(ia(i)).probemap;
                else
                    epochfiles{i} = epochfiles_disk{ia(i)-numel(epoch_id_ingested)};
                    epochprobemaps{i} = [];
                end
            end

        end % selectfilegroups

        function H = databaseHeldEpochs(ndi_filenavigator_obj, excludeEpochIds)
            % DATABASEHELDEPOCHS - the epochs the database holds for this rig, files read from the database
            %
            % H = DATABASEHELDEPOCHS(NDI_FILENAVIGATOR_OBJ, EXCLUDEEPOCHIDS)
            %
            % Decided by Jess Haley, 2026-12-27, did-schema
            % docs/plans/did_v2_go_forward_class_audit.md [an epoch's files
            % are read from the database] (VH-Lab/NDI-matlab#1498): for an
            % epoch the database holds, NDI builds its file list from the
            % database (epoch -> its time references -> the observations
            % timed by them -> their bodies, sorted by file name); the folder
            % scan with the rig's patterns stays only for epochs the
            % database does not hold. The reader class is still chosen from
            % the rig's epoch file format assertions (ndi.daq.statedRigs,
            % unchanged).
            %
            % H is ndi.vintage.heldEpochs for this navigator's rig device
            % (ACQUISITIONSYSTEMID), leaving out the epochs EXCLUDEEPOCHIDS
            % (those an ingestion_manifest lists, read from it as before).
            % A navigator that names no rig device (a v1 navigator, or one
            % built from a v1 `filenavigator` document) holds none: its
            % epochs are read as before. Each answer is kept for the life of
            % this object, and each held epoch is also kept as
            % DATABASEEPOCHS' answer for its file list, so EPOCHID and
            % GETEPOCHPROBEMAP answer from the database without asking for
            % its files again.
            %
            % See also ndi.vintage.heldEpochs, ndi.file.navigator/selectfilegroups.
            if nargin < 2
                excludeEpochIds = {};
            end
            H = struct('epoch_id', {}, 'epoch_doc_id', {}, 'files', {}, 'ingested', {}, ...
                'probemap', {}, 'staging', {});
            deviceId = ndi_filenavigator_obj.acquisitionSystemId();
            S = ndi_filenavigator_obj.session;
            if isempty(deviceId) || ~isa(S, 'ndi.session') || ~ndi.daq.reader.isv2database(S)
                ndi_filenavigator_obj.rememberHeld('last:', H);
                return;
            end
            excludeEpochIds = sort(reshape(cellstr(excludeEpochIds), 1, []));
            key = ['exclude:' strjoin(excludeEpochIds, char(10))];
            cache = ndi_filenavigator_obj.cached_held_epochs;
            if isa(cache, 'containers.Map') && isKey(cache, key)
                H = cache(key);
                ndi_filenavigator_obj.rememberHeld('last:', H);
                return;
            end
            probemapClass = ndi_filenavigator_obj.epochprobemap_class;
            ndi.validators.mustBeClassnameOfType(probemapClass, 'ndi.epoch.epochprobemap');
            H = ndi.vintage.heldEpochs(S, deviceId, probemapClass, 'ExcludeEpochIds', excludeEpochIds);
            ndi_filenavigator_obj.rememberHeld(key, H);
            ndi_filenavigator_obj.rememberHeld('last:', H);
            % DATABASEEPOCHS answers a held epoch's file list from it
            dbCache = ndi_filenavigator_obj.cached_database_epochs;
            if isa(dbCache, 'containers.Map')
                for k = 1:numel(H)
                    if H(k).ingested
                        continue;   % an ingested list is never asked there
                    end
                    files = cellstr(H(k).files);
                    dbCache(strjoin(files(:)', char(10))) = struct('found', true, ...
                        'epoch_id', H(k).epoch_id, 'probemap', {H(k).probemap}, ...
                        'epoch_doc_id', H(k).epoch_doc_id);
                end
            end
        end % databaseHeldEpochs

        function key = epochSortKey(ndi_filenavigator_obj, epochfiles, epoch_id) %#ok<INUSL>
            % EPOCHSORTKEY - where an epoch goes in the epoch table, when the database holds epochs
            %
            % KEY = EPOCHSORTKEY(NDI_FILENAVIGATOR_OBJ, EPOCHFILES, EPOCH_ID)
            %
            % When the database holds some of this navigator's epochs
            % (DATABASEHELDEPOCHS), the epochs it holds, those an
            % ingestion_manifest lists and those found only on disk are put
            % in one list ordered by KEY (a stable sort). Here KEY is the
            % epoch id, the order the ingested and disk epochs were already
            % put in (SELECTFILEGROUPS). ndi.file.navigator.stems orders by
            % stem, as its folder scan does.
            key = char(epoch_id);
        end % epochSortKey

        function [fullpathfilenames, epochid] = getepochfiles(ndi_filenavigator_obj, epoch_number_or_id)
            % GETEPOCHFILES - Return the file paths for one recording epoch
            %
            %  [FULLPATHFILENAMES, EPOCHID] = GETEPOCHFILES(NDI_FILENAVIGATOR_OBJ, EPOCH_NUMBER_OR_ID)
            %
            %  Return the file names or file paths associated with one recording epoch of
            %  of an NDI_FILENAVIGATOR_OBJ.
            %
            %  EPOCH_NUMBER_OR_ID  can either be a number of an epoch to return, or an epoch identifier (epoch id).
            %
            %  Requesting multiple epochs simultaneously:
            %  EPOCH_NUMBER_OR_ID can also be an array of numbers, in which case a cell array of cell arrays is
            %  returned in FULLPATHFILENAMES, one entry per number in EPOCH_NUMBER_OR_ID.  Further, EPOCH_NUMBER_OR_ID
            %  can be a cell array of strings of multiple epoch identifiers; in this case, a cell array of cell
            %  arrays is returned in FULLPATHFILENAMES.
            %
            %  Uses the FILEPARAMETERS (see ndi.file.navigator/SETFILEPARAMETERS) to identify recording
            %  epochs under the SESSION path.
            %
            %  See also: EPOCHID
            %
            [et] = ndi_filenavigator_obj.epochtable();

            multiple_outputs = 0;
            useids = 0;
            if (isnumeric(epoch_number_or_id) & length(epoch_number_or_id)>1) | iscell(epoch_number_or_id)
                multiple_outputs = 1;
            end
            if ischar(epoch_number_or_id)
                epoch_number_or_id = {epoch_number_or_id};
            end  % make sure we have consistent format
            if iscell(epoch_number_or_id)
                useids = 1;
            end

            % now resolve each entry in turn
            if ~useids
                out_of_bounds = find(epoch_number_or_id>numel(et));
                if ~isempty(out_of_bounds)
                    error(['No epoch number ' ndi_filenavigator_obj.epoch2str(epoch_number_or_id(out_of_bounds)) ' found.']);
                end
                matches = epoch_number_or_id;
            else % need to check IDs until we find all the epochs of interest
                et = ndi_filenavigator_obj.epochtable();
                matches = [];
                for i=1:numel(epoch_number_or_id)
                    id_match = find(strcmpi(epoch_number_or_id{i},{et.epoch_id}));
                    if isempty(id_match)
                        error(['No such epochid ' epoch_number_or_id{i} '.']);
                    end
                    matches(i) = id_match;
                end
            end

            fullpathfilenames = {};
            for i=1:numel(matches)
                fullpathfilenames{i} = et(matches(i)).underlying_epochs.underlying;
            end
            epochid = {et(matches).epoch_id};

            if ~multiple_outputs
                fullpathfilenames = fullpathfilenames{1};
                epochid = epochid{1};
            end

        end % getepochfiles()

        function [fullpathfilenames] = getepochfiles_number(ndi_filenavigator_obj, epoch_number)
            % GETEPOCHFILES_NUMBER - Return the file paths for one recording epoch
            %
            %  [FULLPATHFILENAMES] = GETEPOCHFILES_NUMBER(NDI_FILENAVIGATOR_OBJ, EPOCH_NUMBER)
            %
            %  Return the file names or file paths associated with one recording epoch.
            %
            %  EPOCH_NUMBER must be a number or array of epoch numbers. EPOCH_NUMBER cannot be
            %  an EPOCH_ID. If EPOCH_NUMBER is an array, then a cell array of cell arrays is returned in
            %  FULLPATHFILENAMES.
            %
            %  Uses the FILEPARAMETERS (see ndi.file.navigator/SETFILEPARAMETERS) to identify recording
            %  epochs under the SESSION path.
            %
            %  See also: GETEPOCHFILES
            %
            % developer note: possibility of caching this with some timeout
            % developer note: this function exists so you can get the epoch files without calling epochtable, which also
            %   needs to get the epoch files; infinite recursion happens
            
            if isKey(ndi_filenavigator_obj.cached_epochfilenames, epoch_number)
                fullpathfilenames = ndi_filenavigator_obj.cached_epochfilenames(epoch_number);
                return
            end

            all_epochs = ndi_filenavigator_obj.selectfilegroups();
            out_of_bounds = find(epoch_number>numel(all_epochs));
            if ~isempty(out_of_bounds)
                error(['No epoch number ' ndi_filenavigator_obj.epoch2str(epoch_number(out_of_bounds)) ' found.']);
            end

            fullpathfilenames = all_epochs(epoch_number);
            if isscalar(epoch_number)
                fullpathfilenames = fullpathfilenames{1};
            end
            ndi_filenavigator_obj.cached_epochfilenames(epoch_number) = fullpathfilenames;
        end % getepochfiles_number()

        function fmstr = filematch_hashstring(ndi_filenavigator_obj)
            % FILEMATCH_HASHSTRING - a computation to produce a (likely to be) unique string based on filematch
            %
            % FMSTR = FILEMATCH_HASHSTRING(NDI_FILENAVIGATOR_OBJ)
            %
            % Returns a string that is based on a hash function that is computed on
            % the concatenated text of the 'filematch' field of the 'fileparameters' property.
            %
            % Note: the function used is 'MD5' (see DataHash)

            algo = 'crc';
            algo = 'MD5';

            if isempty(ndi_filenavigator_obj.fileparameters)
                fmhash = [];
            else
                if ischar(ndi_filenavigator_obj.fileparameters.filematch)
                    fmhash = DataHash(uint8(ndi_filenavigator_obj.fileparameters.filematch),'bin',algo,'hex');
                    % fmhash = pm_hash(algo,ndi_filenavigator_obj.fileparameters.filematch); % out of date
                elseif iscell(ndi_filenavigator_obj.fileparameters.filematch) % is cell
                    catstr = cell2str(ndi_filenavigator_obj.fileparameters.filematch);
                    % catstr = cat(2,ndi_filenavigator_obj.fileparameters.filematch);
                    % fmhash = pm_hash(algo,catstr); % out of date
                    fmhash = DataHash(uint8(catstr),'bin',algo,'hex');
                else
                    error(['unexpected datatype for fileparameters.filematch.']);
                end
            end

            fmstr = fmhash;
        end

        function ndi_filenavigator_obj=setsession(ndi_filenavigator_obj, session)
            % SETSESSION - set the SESSION for an ndi.file.navigator object
            %
            % NDI_FILENAVIGATOR_OBJ = SETSESSION(NDI_FILENAVIGATOR_OBJ, SESSION)
            %
            % Set the SESSION property of an ndi.file.navigator object
            %
            ndi_filenavigator_obj.session = session;
        end % setsession()

        %% functions that override ndi.database.ingestion_helper

        function [docs_out] = ingest(ndi_filenavigator_obj)
            % INGEST - create new documents that produce the ingestion of an ingestion_help_obj
            %
            % [DOCS_OUT] = INGEST(NDI_FILENAVIGATOR_OBJ)
            %
            % Creates documents to specify the epochs of an ndi.file.navigator object.
            %
            docs_out = {};
            et = ndi_filenavigator_obj.epochtable();
            for i=1:numel(et)
                files = et(i).underlying_epochs.underlying;
                if ~ndi.file.navigator.isingested(files)
                    if isempty(ndi_filenavigator_obj.getepochingesteddoc(files)) % make sure we don't have one already
                        epochfiles_ingested_struct = struct;
                        epochfiles_ingested_struct.epoch_id = et(i).epoch_id;
                        files = cat(1,{['epochid://' et(i).epoch_id]},files(:));
                        epochfiles_ingested_struct.files = files;
                        epochfiles_ingested_struct.epochprobemap = et(i).epochprobemap.serialize();
                        docs_out{end+1} = ndi.document('epochfiles_ingested',...
                            'epochfiles_ingested',epochfiles_ingested_struct) + ...
                            ndi_filenavigator_obj.session.newdocument();
                        docs_out{end} = docs_out{end}.set_dependency_value('filenavigator_id',ndi_filenavigator_obj.id());
                    end
                end
            end
            ndi_filenavigator_obj.add_cached_value('has_ingested_epoch', 'logical', ~isempty(docs_out));
        end

        function [d_ingested] = find_ingested_documents(ndi_filenavigator_obj)
            % FIND_INGESTED_DOCUMENTS - find ndi.documents that reflect ingested epochs
            %
            % D_INGESTED = FIND_INGESTED_DOCUMENTS(NDI_FILENAVIGATOR_OBJ)
            %
            % Returns ndi.document objects that correspond to ingested epochs of
            % this NDI_FILENAVIGATOR_OBJ.
            %
            % both vintages (ndi.vintage.ingestedQuery)
            epoch_query = ndi.vintage.ingestedQuery(ndi_filenavigator_obj.id(), ...
                ndi_filenavigator_obj.session.id(), ndi_filenavigator_obj.acquisitionSystemId());
            d_ingested = ndi.vintage.ingestedSearch(ndi_filenavigator_obj.session, epoch_query);
        end

        function id = acquisitionSystemId(ndi_filenavigator_obj)
            % ACQUISITIONSYSTEMID - the rig device whose epoch files this navigator finds
            %
            % ID = ACQUISITIONSYSTEMID(NDI_FILENAVIGATOR_OBJ)
            %
            % '' for a navigator NDI built from a v1 `filenavigator` or a
            % migrated `epoch_file_pattern`: its ingestion manifests name it
            % by its own id. A navigator built in code for a rig stated by
            % its device (ndi.file.navigator.stems, made by
            % ndi.daq.rigFromFormats) returns that device's id: its
            % migrated ingestion manifests name the device by
            % `acquisition_system_id` (did-schema
            % did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11
            % [clock alignment edge names] (2)).
            id = '';
        end

        %% functions that override ndi.documentservice
        function ndi_document_obj = newdocument(ndi_filenavigator_obj)
            % NEWDOCUMENT - create an ndi.document that is based on an ndi.file.navigator object
            %
            % NDI_DOCUMENT_OBJ = NEWDOCUMENT(NDI_FILENAVIGATOR_OBJ)
            %
            % Creates an ndi.document of type 'filenavigator'
            %
            % The navigator writes no v2 record of its own (did-schema
            % did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10 [DAQ
            % setup is statements about the rig]; 2026-12-15 [configuration
            % shape removed]): a rig built from its formats is stated by its
            % device (ndi.daq.system/newdocument), and any other navigator
            % writes its v1 document.
            filenavigator_structure.ndi_filenavigator_class = class(ndi_filenavigator_obj);
            if ~isempty(ndi_filenavigator_obj.fileparameters)
                filenavigator_structure.fileparameters = cell2str(ndi_filenavigator_obj.fileparameters.filematch); % convert to a string
            else
                filenavigator_structure.fileparameters = '';
            end
            filenavigator_structure.epochprobemap_class = ndi_filenavigator_obj.epochprobemap_class;
            if ~isempty(ndi_filenavigator_obj.epochprobemap_fileparameters)
                % convert to string
                filenavigator_structure.epochprobemap_fileparameters = ...
                    cell2str(ndi_filenavigator_obj.epochprobemap_fileparameters.filematch);
            else
                filenavigator_structure.epochprobemap_fileparameters = '';
            end

            ndi_document_obj = ndi.document('filenavigator',...
                'filenavigator',filenavigator_structure,...
                'base.id', ndi_filenavigator_obj.id(),...
                'base.session_id', ndi_filenavigator_obj.session.id());
        end % newdocument()

        function sq = searchquery(ndi_filenavigator_obj)
            % SEARCHQUERY - create a search query that will search for this object
            %
            % SQ = SEARCHQUERY(NDI_FILENAVIGATOR_OBJ)
            %
            % Returns a database search query for this ndi.file.navigator object.
            %
            sq = ndi.v2.idQuery('exact_string',ndi_filenavigator_obj.id(),'') & ...
                ndi.v2.sessionScopeQuery(ndi_filenavigator_obj.session.id());
        end %
    end % methods

    methods (Access = private)
        function [epochfiles, epochprobemaps] = withHeldEpochs(obj, held, ingested, epochfiles_disk)
            % WITHHELDEPOCHS - SELECTFILEGROUPS when the database holds epochs
            %
            % HELD (DATABASEHELDEPOCHS) are read from the database, INGESTED
            % (ndi.vintage.ingestedEpochs, the ingestion_manifest shape and
            % v1 epochfiles_ingested) from their documents, and a group
            % EPOCHFILES_DISK found in the folder only when the database
            % holds no epoch of that id: [an epoch's files are read from the
            % database] keeps the folder scan for the epochs the database
            % does not hold. Each id once (ingested first, then held, then
            % disk), ordered by EPOCHSORTKEY.
            heldIds = {held.epoch_id};
            ingestedIds = {ingested.epoch_id};
            entries = struct('files', {}, 'probemap', {}, 'epoch_id', {});
            for k = 1:numel(ingested)
                entries(end+1) = struct('files', {ingested(k).files}, ...
                    'probemap', {ingested(k).probemap}, 'epoch_id', ingested(k).epoch_id); %#ok<AGROW>
            end
            for k = 1:numel(held)
                if any(strcmp(ingestedIds, held(k).epoch_id))
                    continue;
                end
                entries(end+1) = struct('files', {held(k).files}, ...
                    'probemap', {held(k).probemap}, 'epoch_id', held(k).epoch_id); %#ok<AGROW>
            end
            % the folder's groups: the database's answer for each (a
            % migrated folder epoch is found by its files' bodies,
            % ndi.vintage.folderEpochs), then its id
            obj.databaseEpochs(epochfiles_disk);
            taken = [ingestedIds, heldIds];
            for i = 1:numel(epochfiles_disk)
                id = obj.epochid(i, epochfiles_disk{i});
                if any(strcmp(taken, id))
                    continue;   % the database holds it: read from there
                end
                taken{end+1} = id; %#ok<AGROW>
                entries(end+1) = struct('files', {epochfiles_disk{i}}, ...
                    'probemap', {[]}, 'epoch_id', id); %#ok<AGROW>
            end
            keys = cell(1, numel(entries));
            for k = 1:numel(entries)
                keys{k} = char(obj.epochSortKey(entries(k).files, entries(k).epoch_id));
            end
            [~, order] = sort(keys);   % stable
            entries = entries(order);
            epochfiles = reshape({entries.files}, [], 1);
            epochprobemaps = reshape({entries.probemap}, [], 1);
        end % withHeldEpochs

        function H = lastHeldEpochs(obj)
            % LASTHELDEPOCHS - what DATABASEHELDEPOCHS last answered (read once if never asked)
            cache = obj.cached_held_epochs;
            if ~isa(cache, 'containers.Map') || ~isKey(cache, 'last:')
                obj.selectfilegroups();
                cache = obj.cached_held_epochs;
            end
            if isa(cache, 'containers.Map') && isKey(cache, 'last:')
                H = cache('last:');
            else
                H = obj.databaseHeldEpochs({});
            end
        end % lastHeldEpochs

        function rememberHeld(obj, key, H)
            cache = obj.cached_held_epochs;
            if isa(cache, 'containers.Map')
                cache(key) = H; %#ok<NASGU> a handle: kept on the object
            end
        end % rememberHeld

        function value = get_cached_value(obj, name, type)
            value = [];
            [cache, objectkey] = obj.getcache();
            valuekey = strcat(objectkey, '_', name);

            if (~isempty(cache) & ~isempty(valuekey))
                table_entry = cache.lookup(valuekey, type);
                if ~isempty(table_entry)
                    value = table_entry(1).data;
                end
            end
        end

        function add_cached_value(obj, name, type, value)
            [cache, objectkey] = obj.getcache();
            valuekey = strcat(objectkey, '_', name);

            if ~isempty(cache)
                priority = 1; % use higher than normal priority
                cache.add(valuekey,type,value,priority);
            end
        end
    end
    
    methods (Static) % static methods
        function b = isingested(epochfiles)
            % ISINGESTED - is a set of epochfiles ingested?
            %
            % B = ISINGESTED(EPOCHFILES)
            %
            % Returns 1 if the cell array of filenames reflects ingested filenames.
            % Returns 0 otherwise.
            %
            % Checks to see if the first file begins with 'epochid://'.
            %
            b = 0;
            if numel(epochfiles)>=1
                b = startsWith(epochfiles{1},'epochid://');
            end
        end % isingested()

        function epoch_id = ingestedfiles_epochid(epochfiles)
            % INGESTEDFILES_EPOCHID - what is the epoch id for ingested epochfiles?
            %
            % EPOCHID = INGESTEDFILES_EPOCHID(EPOCHFILES)
            %
            % Returns the EPOCHID for the ingested EPOCHFILES
            %
            assert(ndi.file.navigator.isingested(epochfiles),...
                'This function is only applicable to ingested EPOCHFILES.');
            epoch_id = epochfiles{1}( (1+numel('epochid://')):end);
        end % ingestedfiles_epochid

        function p = patternFromDocument(filenavdoc, v1_field_name, isEta)
            % PATTERNFROMDOCUMENT - read a file-match pattern from either vintage
            %
            % P = PATTERNFROMDOCUMENT(FILENAVDOC, V1_FIELD_NAME, ISETA)
            %
            % Returns the file-match parameter stored in V1_FIELD_NAME
            % ('fileparameters' or 'epochprobemap_fileparameters'), as the
            % cell/struct form the rest of this class expects. [] when the
            % document does not carry it.
            %
            % THE TWO VINTAGES STORE THE SAME FACT IN DIFFERENT KINDS, which
            % is why ISETA is passed in rather than sniffed:
            %
            %   v1     a MATLAB EXPRESSION, as text. The historical reader
            %          eval'd it (that is what this branch preserves).
            %   V_eta  the LIST ITSELF -- did-schema declares
            %          data_file_pattern / epoch_map_pattern as `string`
            %          with mustBeScalar false, so the value is already what
            %          the eval used to produce.
            %
            % Eval'ing the V_eta form would execute the pattern text as
            % code. Sniffing "does this look like an expression" is exactly
            % the guess that gets that wrong on a pattern such as
            % '.*\.rhd\>', so the caller states the vintage instead.
            p = [];
            [raw, found] = ndi.vintage.field(filenavdoc, v1_field_name);
            if ~found || isempty(raw)
                return;
            end
            if isEta
                % Already a list. A single pattern may arrive as a bare
                % char; the rest of this class expects a cell array.
                if ischar(raw)
                    p = {raw};
                elseif isstring(raw)
                    p = cellstr(raw);
                else
                    p = raw;
                end
                return;
            end
            p = eval(raw);
        end % patternFromDocument
    end % methods (Static)

end % classdef
