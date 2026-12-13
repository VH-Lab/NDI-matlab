classdef metadatareader < ndi.ido & ndi.documentservice
    % NDI.DAQ.METADATAREADER.BASE - a class for reading metadata related to data acquisition, such as stimulus parameter information
    %
    %

    properties (GetAccess=public, SetAccess=protected)
        tab_separated_file_parameter   % regular expression to search within epochfiles for a
        %   tab-separated-value file that describes stimulus
        %   parameters
    end
    properties (Access=private)
    end

    methods

        function obj = metadatareader(varargin)
            % ndi.daq.metadatareader - Create a new multifunction DAQ object
            %
            %  D = ndi.daq.metadatareader()
            %  or
            %  D = ndi.daq.metadatareader(TSVFILE_REGEXPRESSION)
            %
            %  Creates a new ndi.daq.metadatareader object. If TSVFILE_REGEXPRESSION
            %  is given, it indicates a regular expression to use to search EPOCHFILES
            %  for a tab-separated-value text file that describes stimulus parameters.
            %
            tsv_p = '';
            if nargin==1
                tsv_p = varargin{1};
                varargin = {};
            end

            if (nargin==2) & (isa(varargin{1},'ndi.session')) & (isa(varargin{2},'ndi.document'))
                obj.identifier = ndi.document.idOf(varargin{2}.document_properties);
                % BOTH VINTAGES. V_eta renames the class
                % (daqmetadatareader -> acquisition_metadata_reader) and the
                % field (tab_separated_file_parameter ->
                % metadata_file_pattern), so the isfield test above could
                % not see a migrated document and this reader silently kept
                % whatever tsv_p already held.
                [v, found] = ndi.vintage.field(varargin{2}, ...
                    'tab_separated_file_parameter');
                if found
                    % on a flat schema the field is `file_patterns`, a
                    % one-entry list (did-schema [field renames for
                    % consistency], Jess Haley, 2026-12-01)
                    if iscell(v) || (isstring(v) && ~isscalar(v))
                        v = cellstr(v);
                        if isempty(v); v = ''; else; v = v{1}; end
                    end
                    tsv_p = v;
                end
            end
            obj.tab_separated_file_parameter = tsv_p;
        end % ndi.daq.metadatareader

        function parameters = readmetadata(ndi_daqmetadatareader_obj, epochfiles)
            % READMETADATA - Read metadata parameters
            %
            % PARAMETERS = READMETADATA(NDI_DAQSYSTEM_STIMULUS_OBJ, EPOCHFILES)
            %
            % Returns the parameters (cell array of structures) associated with the
            % stimulus or stimuli that were prepared to be presented in epoch with file list EPOCHFILES.
            %
            % If the property 'tab_separated_file_parameter' is not empty, then EPOCHFILES will be searched for
            % files that match the regular expression in 'tab_separated_file_parameter'. The tab-separated-value
            % file should have the form:
            %
            % STIMID<tab>PARAMETER1<tab>PARAMETER2<tab>PARAMETER3 (etc) <newline>
            % 1<tab>VALUE1<tab>VALUE2<tab>VALUE3 (etc) <newline>
            % 2<tab>VALUE1<tab>VALUE2<tab>VALUE3 (etc) <newline>
            %  (etc)
            %
            % For example, a stimulus file for an interoral cannula might be:
            % stimid<tab>substance1<tab>substance1_concentration<newline>
            % 1<tab>Sodium chloride<tab>30e-3<newline>
            % 2<tab>Sodium chloride<tab>300e-3<newline>
            % 3<tab>Quinine<tab>30e-6<newline>
            % 4<tab>Quinine<tab>300e-6<newline>
            %
            % This function can be overridden in more specialized stimulus classes.
            %
            parameters = {};
            if ~isempty(ndi_daqmetadatareader_obj.tab_separated_file_parameter)
                tf = regexpi(epochfiles, ...
                    ndi_daqmetadatareader_obj.tab_separated_file_parameter,...
                    'forceCellOutput');
                tf = find(~cellfun(@isempty,tf));
                if numel(tf)>1
                    error(['More than one epochfile matches regular expression ' ...
                        ndi_daqmetadatareader_obj.tab_separated_file_parameter ...
                        '; epochfiles were ' epochfiles{:} '.']);
                elseif numel(tf)==0
                    error(['No epochfiles match regular expression ' ...
                        ndi_daqmetadatareader_obj.tab_separated_file_parameter ...
                        '; epochfiles were ' epochfiles{:} '.']);

                else
                    if ~isfile(epochfiles{tf})
                        error(['No such file ' file '.']);
                    end
                    parameters = ndi_daqmetadatareader_obj.readmetadatafromfile(epochfiles{tf});
                end
            end
        end % readmetadata()

        function parameters = readmetadata_ingested(ndi_daqmetadatareader_obj, epochfiles, S)
            % READMETADATA_INGESTED - Read metadata parameters from a session database
            %
            % PARAMETERS = READMETADATA_INGESTED(NDI_DAQSYSTEM_STIMULUS_OBJ, EPOCHFILES, S)
            %
            % Returns the parameters (cell array of structures) associated with the
            % stimulus or stimuli that were prepared to be presented in epoch with file list EPOCHFILES.
            % S is the ndi.session object associated with the data.
            %
            % BOTH VINTAGES: a v1 daqmetadatareader_epochdata_ingested holds the
            % file as 'data.bin'; the migrated opaque_body (the presentation's
            % data body, Jess Haley 2026-10-26 [ingested stimulus reader finds
            % the body]) holds the same bytes as its one member 'body_data_0'.
            parameters = {};
            d = ndi_daqmetadatareader_obj.get_ingested_document(epochfiles,S);
            if ~isempty(d)
                filename = 'data.bin';
                if ndi.v2.hasBlock(d.document_properties,'data_body')   % either layout
                    filename = 'body_data_0';
                end
                [tname,tname_without_ext] = ndi.database.fun.copydocfile2temp(d,S,filename,'.nbf.tgz');
                parameters = ndi.compress.expand_metadata(tname_without_ext);
                delete(tname);
            end
            % The expanded metadata can come back as a struct array (e.g., when all
            % stimuli share the same fields, JSON decoding collapses the cell array
            % into a struct array). Return a cell array of structures, matching
            % READMETADATA for non-ingested data.
            if isstruct(parameters)
                parameters = reshape(num2cell(parameters),1,[]);
            end
        end % readmetadata_ingested()

        function parameters = readmetadatafromfile(ndi_daqmetadatareader_obj, file)
            % READMETADATAFROMFILE - Read metadata parameters from file
            %
            % PARAMETERS = READMETADATAFROMFILE - read in metadata from the file that is identified
            %
            % PARAMETERS = READMETADATAFROMFILE(NDI_DAQMETADATAREADER_OBJ, FILE)
            %
            % Given a file that matches the metadata search criteria for an ndi.daq.metadatareader
            % document, this function loads in the metadata.
            parameters = {};
            stimparameters = vlt.file.loadStructArray(file);
            for i=1:numel(stimparameters)
                parameters{i} = stimparameters(i);
            end
        end  % readmetadata

        function d = ingest_epochfiles(ndi_daqmetadatareader_obj, epochfiles, epoch_id)
            % INGEST_EPOCHFILES - create an ndi.document that describes the data that is read by an ndi.daq.metadatareader
            %
            % D = INGEST_EPOCHFILES(NDI_DAQMETADATAREADER_OBJ, EPOCHFILES)
            %
            % Creates an ndi.document of type 'daqmetadatareader_epochdata_ingested' that contains the data
            % for an ndi.daq.metadatareaderobject. The document D is not added to any database.
            %
            epochid_struct.epochid = epoch_id;

            d = ndi.document('daqmetadatareader_epochdata_ingested','epochid',epochid_struct);
            d = d.set_dependency_value('daqmetadatareader_id',ndi_daqmetadatareader_obj.id());

            filenames_we_made = {};

            parameters = ndi_daqmetadatareader_obj.readmetadata(epochfiles);
            metadatafile = ndi.file.temp_name();
            [ratio] = ndi.compress.compress_metadata(parameters,metadatafile);
            d = d.add_file('data.bin',[metadatafile '.nbf.tgz']);
            filenames_we_made = {metadatafile};

        end

        function d = get_ingested_document(ndi_daqmetadatareader_obj, epochfiles, S)
            % GET_INGESTED_DOCUMENT - get an ingested document for a set of epochfiles
            %
            % D = GET_INGESTED_DOCUMENT(NDI_DAQMETADATAREADER_OBJ, EPOCHFILES, S)
            %
            % Returns empty if there is no such document or the single document if
            % there is such a document.
            %
            % BOTH VINTAGES. v1: the daqmetadatareader_epochdata_ingested that
            % depends on this reader and names the epoch. A MIGRATED session
            % has none: the file is an opaque_body of the epoch's
            % stimulus-presentation manipulation, joined by session and epoch
            % (Jess Haley, 2026-10-26, [ingested stimulus file is a body of the
            % presentation]), and is found by ndi.vintage.ingestedStimulusBody
            % ([ingested stimulus reader finds the body]). Without it every
            % stimulus-parameter read on a migrated ingested dataset came back
            % {} with no error. v1 is asked first and is unchanged.
            %
            d = [];
            epochid = [];

            try
                epochid = ndi.file.navigator.ingestedfiles_epochid(epochfiles);
            end
            q = ndi.query('','depends_on','daqmetadatareader_id',ndi_daqmetadatareader_obj.id()) & ...
                ndi.query('epochid.epochid','exact_string',epochid);
            d = S.database_search(q);
            if numel(d)==1
                d = d{1};
            elseif isempty(d) && ~isempty(epochid)
                d = ndi.vintage.ingestedStimulusBody(S, ndi_daqmetadatareader_obj.id(), epochid);
            end
        end % get_ingested_document()

        function tf = eq(ndi_daqmetadatareader_obj_a, ndi_daqmetadatareader_obj_b)
            % EQ - are 2 ndi.daq.metadatareader objects equal?
            %
            % TF = EQ(NDI_DAQMETADATAREADER_OBJ_A, NDI_DAQMETADATAREADER_OBJ_B)
            %
            % TF is 1 if the two objects are of the same class and have the same properties.
            % TF is 0 otherwise.
            tf = 0;
            if strcmp(class(ndi_daqmetadatareader_obj_a),class(ndi_daqmetadatareader_obj_b))
                tf = vlt.data.eqlen(properties(ndi_daqmetadatareader_obj_a),properties(ndi_daqmetadatareader_obj_b));
            end
        end % eq()

        % documentservices overridden methods

        function ndi_document_obj = newdocument(ndi_daqmetadatareader_obj, ndi_session_obj)
            % NEWDOCUMENT - create a new ndi.document for an ndi.daq.metadatareader object
            %
            % DOC = NEWDOCUMENT(ndi.daq.metadatareader OBJ)
            %
            % Creates an ndi.document object DOC that represents the
            %    ndi.daq.reader object.
            %
            % DOC = NEWDOCUMENT(OBJ, NDI_SESSION_OBJ)
            %
            % Writes for the database of NDI_SESSION_OBJ (a metadata reader
            % holds no session; ndi.daq.system/newdocument passes its own).
            % When that database is v2 (ndi.session/writesV2), DOC is a cell
            % array of the v2 record: an `epoch_parameter_reader` whose id is
            % the reader's id (`file_regex` the tab-separated file parameter;
            % on a flat schema `file_patterns`, a one-entry list)
            % and the `software` entity its `software_id` names, whose `name`
            % is the reader's class, in the session -- the shape DID-matlab's
            % +migrators_j/daqmetadatareader.m writes for a v1
            % `daqmetadatareader`, and the one this constructor and
            % ndi.vintage.objectClass already read. Decided by Jess Haley,
            % 2026-10-29 [v1 writes into a V2 session] (did-schema
            % did_v2_go_forward_class_audit.md): "the end state is that every
            % NDI writer writes V2 documents".
            %
            % once the schema retires `epoch_parameter_reader`
            % (ndi.v2.rigsAreStated; [DAQ setup is statements about the rig]) the
            % v1 document
            if nargin>1 && ~isempty(ndi_session_obj) && ndi_session_obj.writesV2() ...
                    && ~ndi.v2.rigsAreStated()
                sid = ndi_session_obj.id();
                cls = class(ndi_daqmetadatareader_obj);
                sw = ndi.setup.V2.entityDocuments('software', ...
                    struct('name', cls, 'local_identifier', cls), struct(), 'SessionId', sid);
                f = struct();
                if ~isempty(ndi_daqmetadatareader_obj.tab_separated_file_parameter)
                    % a one-entry list (did-schema [field renames for
                    % consistency], Jess Haley, 2026-12-01: file_regex ->
                    % file_patterns); a schema whose epoch_parameter_reader
                    % still declares file_regex, and not file_patterns, keeps
                    % the old name and its text (every v2 document is flat;
                    % the name follows the declaration, not a layout)
                    eprFields = {};
                    try
                        epr = did2.schema.cache.shared().getClass('epoch_parameter_reader');
                        fl = epr.fields;
                        if isstruct(fl)
                            fl = num2cell(fl);
                        end
                        eprFields = cellfun(@(d) char(d.name), reshape(fl, 1, []), ...
                            'UniformOutput', false);
                    catch
                    end
                    if any(strcmp(eprFields, 'file_regex')) && ~any(strcmp(eprFields, 'file_patterns'))
                        f.file_regex = char(ndi_daqmetadatareader_obj.tab_separated_file_parameter);
                    else
                        f.file_patterns = {char(ndi_daqmetadatareader_obj.tab_separated_file_parameter)};
                    end
                end
                r = did2.build.document('epoch_parameter_reader', f, ...
                    'Edges', struct('software_id', ndi.document.idOf(sw{1})), ...
                    'Id', ndi_daqmetadatareader_obj.id(), 'SessionId', sid);
                ndi_document_obj = [{ndi.document(r)}, ...
                    cellfun(@(x) ndi.document(x), sw, 'UniformOutput', false)];
                return;
            end
            ndi_document_obj = ndi.document('daqmetadatareader',...
                'daqmetadatareader.ndi_daqmetadatareader_class',class(ndi_daqmetadatareader_obj),...
                'daqmetadatareader.tab_separated_file_parameter', ndi_daqmetadatareader_obj.tab_separated_file_parameter, ...
                'base.id', ndi_daqmetadatareader_obj.id(),...
                'base.session_id',ndi.session.empty_id());
        end % newdocument()

        function sq = searchquery(ndi_daqmetadatareader_obj)
            % SEARCHQUERY - create a search for this ndi.daq.reader object
            %
            % SQ = SEARCHQUERY(NDI_DAQMETADATAREADER_OBJ)
            %
            % Creates a search query for the ndi.daq.metadatareader object.
            %
            sq = ndi.query('base.id','exact_string',ndi_daqmetadatareader_obj.id(),'');
        end % searchquery()

    end % methods

end % classdef
