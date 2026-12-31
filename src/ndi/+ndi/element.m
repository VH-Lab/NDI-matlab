classdef element < ndi.ido & ndi.epoch.epochset & ndi.documentservice & matlab.mixin.Heterogeneous
    % ndi.element - define or examine a element in the session
    %
    properties (GetAccess=public, SetAccess=protected)
        session   % associated ndi_session object
        name         %
        type         %
        reference    %
        underlying_element % does this element depend on underlying element data (epochs)?
        direct       % is it direct from the element it underlies, or is it different with its own possibly modified epochs?
        subject_id   % ID of the subject that is related to the ndi.element
        dependencies % a structure of name/value pairs of document dependencies (with exception of underlying_element and subject_id)
    end % properties

    properties (GetAccess=public, SetAccess=protected, Hidden)
        % the id of the migrated (V_eta) element entity this object was
        % built from ('' otherwise); ndi.vintage.elementDoc reads that
        % document back by id instead of rebuilding every element's fields
        % to find it (Jess Haley, 2026-11-06: "Speed can't be slower than v1")
        etaDocumentId = ''
    end

    methods
        function [ndi_element_obj,element_doc] = element(varargin)
            % NDI.ELEMENT - creator for ndi.element
            %
            % NDI_ELEMENT_OBJ = ndi.element(NDI_SESSION_OBJ, ELEMENT_NAME, ELEMENT_REFERENCE, ...
            %        ELEMENT_TYPE, UNDERLYING_EPOCHSET, DIRECT, [SUBJECT_ID], [DEPENDENCIES])
            %    or
            % NDI_ELEMENT_OBJ = ndi.element(NDI_SESSION_OBJ, ELEMENT_DOCUMENT)
            %
            % Creates an ndi.element object, either from a name and and associated ndi.probe object,
            % or builds the ndi.element in memory from an ndi.document of type 'element'.
            %
            % If the UNDERLYING_EPOCHSET has a subject_id, then that subject ID is used for the new
            % element.
            %
            set_identifier = 0;

            if nargin == 0
                return % Support 0-argument construction
            end

            needs_newdocument_call = 1;
            builtFromEtaDoc = '';

            if numel(varargin)>=6
                % first type
                ndi_element_class = 'ndi.element';
                element_session = varargin{1};
                element_name = varargin{2};
                element_reference = varargin{3};
                element_type = varargin{4};
                element_underlying_element = varargin{5};
                direct = logical(varargin{6});
                if ~isempty(element_underlying_element)
                    if ~isa(element_underlying_element,'ndi.element')
                        error('Underlying element must be an ndi.element.');
                    end
                end
                if ~isempty(element_underlying_element)
                    subject_id = element_underlying_element.subject_id;
                    if numel(varargin)==7
                        warning('Ignoring input subject_id because underlying element is given.');
                    end
                elseif numel(varargin)>=7 & ~isempty(varargin{7})
                    subject_id = varargin{7};
                    [b,subject_id] = ndi.subject.does_subjectstring_match_session_document(element_session,subject_id,1);
                    if ~b
                        error('Subject does not correspond to a valid document_id entry in the database.');
                    end
                end
                if numel(varargin)>=8
                    dependencies = varargin{8};
                else
                    dependencies = {};
                end
            elseif numel(varargin)==2
                element_session = varargin{1};
                if ~isa(element_session,'ndi.session')
                    error('When 2 input arguments are given, 1st input must be an ndi.session.');
                end
                needs_newdocument_call = 0;
                element_doc = [];
                if ~isa(varargin{2},'ndi.document')
                    % might be id
                    element_search = element_session.database_search(ndi.v2.idQuery('exact_string',varargin{2},''));
                    if numel(element_search)~=1
                        error('When 2 input arguments are given, 2nd input argument must be an ndi.document or document ID.');
                    else
                        element_doc = element_search{1};
                    end
                else
                    element_doc = varargin{2};
                end
                % BOTH VINTAGES, AND THIS IS THE 1 -> N CASE. A v1 element
                % carries everything in one `element` block. A migrated one
                % is a `subject` whose parts are spread over five
                % documents, so there is no block to index and this used to
                % fail with "This document does not have parameters
                % 'element'". ndi.vintage.elementFields puts them back
                % together; see there for where each piece went and which
                % one is inferred rather than stored.
                % (on did-schema #88 the migrated element is an `entity`;
                % ndi.vintage.isEtaElement decides both shapes)
                isEtaElement = ndi.vintage.isEtaElement(element_doc, element_session);

                if isEtaElement
                    ef = ndi.vintage.elementFields(element_doc, element_session);
                    ndi_element_class  = ef.ndi_element_class;
                    element_name       = ef.name;
                    element_reference  = ef.reference;
                    element_type       = ef.type;
                else
                    if ~isfield(element_doc.document_properties, 'element')
                        error('This document does not have parameters ''element''.');
                    end
                    % now we have the document and can start reading
                    ndi_element_class = element_doc.document_properties.element.ndi_element_class;
                    element_name = element_doc.document_properties.element.name;
                    element_reference = element_doc.document_properties.element.reference;
                    element_type = element_doc.document_properties.element.type;
                end
                if isEtaElement
                    % The underlying element is a `derived_from` relation
                    % rather than an edge on this document.
                    if isempty(ef.underlying_element_id)
                        element_underlying_element = [];
                    else
                        element_underlying_element = ndi.database.fun.ndi_document2ndi_object(...
                            ef.underlying_element_id, element_session);
                    end
                elseif isempty(element_doc.dependency_value('underlying_element_id'))
                    element_underlying_element = [];
                else
                    element_underlying_element = ndi.database.fun.ndi_document2ndi_object(...
                        dependency_value(element_doc,'underlying_element_id'), element_session);
                end
                if isEtaElement
                    % `direct` is the one field V_eta stores NOWHERE. It is
                    % recovered from which lineage relation the migrator
                    % emitted, because that is the only thing it was used
                    % to decide -- see ndi.vintage.elementFields.
                    direct = ef.direct;
                elseif ischar(element_doc.document_properties.element.direct)
                    % Parse the stored boolean flag without eval: the value
                    % comes from a document and must never be executed as code.
                    directStr = strtrim(element_doc.document_properties.element.direct);
                    switch lower(directStr)
                        case {'1','true'}
                            direct = true;
                        case {'0','false'}
                            direct = false;
                        otherwise
                            directNum = str2double(directStr);
                            if isnan(directNum)
                                error('ndi:element:invalidDirect', ...
                                    'element.direct string "%s" is not a valid boolean.', directStr);
                            end
                            direct = logical(directNum);
                    end
                else
                    direct = logical(element_doc.document_properties.element.direct);
                end
                if isEtaElement
                    % The specimen is not an edge of the entity: v1's
                    % `subject_id` is the entity of the statements made with
                    % the element, or the subject the migration carried
                    % ([no observes relation in v2]; ndi.vintage.elementFields).
                    subject_id = ef.subject_id;
                    % A migrated sorted unit is written with no subject: it
                    % follows from its probe (Decided by Jess Haley,
                    % 2026-10-27 [unit direct and subject rebuild from the
                    % probe]), as the v1 constructor above copies the
                    % underlying element's subject_id.
                    if isempty(subject_id) && ~isempty(element_underlying_element)
                        subject_id = element_underlying_element.subject_id;
                    end
                else
                    subject_id = element_doc.dependency_value('subject_id');
                end
                [dependency_names,dependencies] = element_doc.dependency();
                % `session_id` is an edge on every did-schema #88 document,
                % not a dependency of the element
                [dependency_names_here,ia] = setdiff(dependency_names,{'subject_id','underlying_element_id','session_id'});
                dependencies = dependencies(ia);
                set_identifier = 1;
                identifier_value = element_doc.id();
                if isEtaElement
                    builtFromEtaDoc = identifier_value;
                end
            elseif numel(varargin)==0
                element_session='';
                element_name = '';
                element_reference = 1;
                element_type = '';
                element_underlying_element = [];
                direct = 0;
                warning('empty call to ndi.element(); did not think this would happen...');
            else
                error(['Improper number of input arguments']);
            end

            if (set_identifier)
                ndi_element_obj.identifier = identifier_value;
            end
            ndi_element_obj.session = element_session;
            ndi_element_obj.name = element_name;
            ndi_element_obj.reference = element_reference;
            ndi_element_obj.type = element_type;
            ndi_element_obj.underlying_element = element_underlying_element;
            ndi_element_obj.direct = direct;
            ndi_element_obj.subject_id = subject_id;
            ndi_element_obj.etaDocumentId = builtFromEtaDoc;
            ndi_element_obj.dependencies = dependencies;
            if needs_newdocument_call % do we need to create the document and add it to the database?
                % or, do we already have it?
                element_doc = ndi_element_obj.newdocument();
                % A v2 element entity found for it: this object IS that
                % element, so it answers id() by that document's id with no
                % lookup, as one built from the document does (Decided by
                % Jess Haley, 2026-11-10 [probes from the index keep v1's
                % duplicates]: the probe map's duplicates of existing probes)
                if ~isempty(element_doc) && isa(element_doc, 'ndi.document') ...
                        && strcmp(char(element_doc.document_properties.document_class.class_name), 'entity')
                    ndi_element_obj.identifier = element_doc.id();
                    ndi_element_obj.etaDocumentId = element_doc.id();
                end
            end
        end % ndi.element()

        % ndi.epoch.epochset-based methods

        function b = issyncgraphroot(ndi_element_obj)
        % ISSYNCGRAPHROOT - should this object be a root in an ndi.time.syncgraph epoch graph?
        %
        % B = ISSYNCGRAPHROOT(NDI_ELEMENT_OBJ)
        %
        % This function tells an ndi.time.syncgraph object whether it should continue
        % adding the 'underlying' epochs to the graph, or whether it should stop at this level.
        %
        % For ndi.element objects, this returns 0 so that underlying ndi.probe epochs are added.
            b = isempty(ndi_element_obj.underlying_element);
        end % issyncgraphroot

        function name = epochsetname(ndi_element_obj)
        % EPOCHSETNAME - the name of the ndi.element object, for EPOCHNODES
        %
        % NAME = EPOCHSETNAME(NDI_ELEMENT_OBJ)
        %
        % Returns the object name that is used when creating epoch nodes.
        %
        % For ndi.element objects, this is ndi.element/ELEMENTSTRING.
            name = ['element: ' ndi_element_obj.elementstring()];
        end % epochsetname

        function ec = epochclock(ndi_element_obj, epoch_number)
        % EPOCHCLOCK - return the ndi.time.clocktype objects for an epoch
        %
        % EC = EPOCHCLOCK(NDI_ELEMENT_OBJ, EPOCH_NUMBER)
        %
        % Return the clock types available for this epoch.
        %
        % The ndi.element class always returns the clock type(s) of the element it is based on
        %
            et = epochtableentry(ndi_element_obj, epoch_number);
            ec = et.epoch_clock;
        end % epochclock()

        function t0t1 = t0_t1(ndi_element_obj, epoch_number)
            %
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
            % TODO: this must be a bug, it's just self-referential
            et = epochtableentry(ndi_element_obj, epoch_number);
            t0t1 = et.t0_t1;
        end % t0t1()

        function [cache,key] = getcache(ndi_element_obj)
            % GETCACHE - return the NDI_CACHE and key for ndi.element
            %
            % [CACHE,KEY] = GETCACHE(NDI_ELEMENT_OBJ)
            %
            % Returns the CACHE and KEY for the ndi.element object.
            %
            % The CACHE is returned from the associated session.
            % The KEY is the probe's ELEMENTSTRING plus the TYPE of the ELEMENT.
            %
            % See also: ndi.file.navigator

            cache = [];
            key = [];
            if isa(ndi_element_obj.session,'handle'),
                E = ndi_element_obj.session;
                cache = E.cache;
                key = [ndi_element_obj.elementstring() ' | ' ndi_element_obj.type];
            end
        end % getcache()

        function et = buildepochtable(ndi_element_obj)
            % BUILDEPOCHTABLE - build the epoch table for an ndi.element
            %
            % ET = BUILDEPOCHTABLE(NDI_ELEMENT_OBJ)
            %
            % ET is a structure array with the following fields:
            % Fieldname:                | Description
            % ------------------------------------------------------------------------
            % 'epoch_number'            | The number of the epoch (may change)
            % 'epoch_id'                | The epoch ID code (will never change once established)
            %                           |   This uniquely specifies the epoch (with the session id).
            % 'epoch_session_id'           | Session of the epoch
            % 'epochprobemap'           | The epochprobemap object from each epoch
            % 'epoch_clock'             | A cell array of ndi.time.clocktype objects that describe the type of clocks available
            % 't0_t1'                   | A cell array of ordered pairs [t0 t1] that indicates, for each ndi.time.clocktype, the start and stop
            %                           |   time of this epoch. The time units of t0_t1{i} match epoch_clock{i}.
            % 'underlying_epochs'       | A structure array of the ndi.epoch.epochset objects that comprise these epochs.
            %                           |   It contains fields 'underlying', 'epoch_number', and 'epoch_id'

                ue = vlt.data.emptystruct('underlying','epoch_id','epoch_session_id','epochprobemap','epoch_clock','t0_t1');
                et = vlt.data.emptystruct('epoch_number','epoch_id','epoch_session_id','epochprobemap','epoch_clock','t0_t1','underlying_epochs');

                % pull all the devices from the session and look for device strings that match this probe

                epoch_mapping = true;

                underlying_et = et;
                if ~isempty(ndi_element_obj.underlying_element)
                    underlying_et = ndi_element_obj.underlying_element.epochtable();
                end

                if ndi_element_obj.direct
                    ib = 1:numel(underlying_et);
                    ia = 1:numel(underlying_et);
                else
                    et_added = ndi_element_obj.loadaddedepochs();
                    if isempty(ndi_element_obj.underlying_element)
                        c = {et_added.epoch_id};
                        ia = 1:numel(et_added);
                        ib = [];
                    else
                        % if there are underlying epochs, we need to make sure we have the right mapping
                        % of epochids between the underlying and the current level
                        [c,ia,ib] = intersect({et_added.epoch_id}, {underlying_et.epoch_id});

                        if isempty(ia)
                            % it is legal for there to be no mapping
                            epoch_mapping = false;
                            ia = 1:numel(et_added);
                            ib = 1:numel(et_added);
                        end
                    end
                end

                for n=1:numel(ia)
                    et_ = vlt.data.emptystruct('epoch_number','epoch_id','epoch_session_id','epochprobemap','underlying_epochs');
                    et_(1).epoch_number = n;
                    et_(1).epoch_session_id = ndi_element_obj.session.id();
                    if ~isempty(ndi_element_obj.underlying_element)
                        if epoch_mapping
                            et_(1).epoch_id = underlying_et(ib(n)).epoch_id;
                        else
                            et_(1).epoch_id = et_added(ia(n)).epoch_id;
                        end
                    else
                        et_(1).epoch_id = et_added(ia(n)).epoch_id;
                    end
                    if ndi_element_obj.direct
                        et_(1).epoch_clock = underlying_et(ib(n)).epoch_clock;
                        et_(1).t0_t1 = underlying_et(ib(n)).t0_t1;
                        et_(1).epochprobemap = underlying_et(ib(n)).epochprobemap;
                    else
                        et_(1).epochprobemap = []; % not applicable for non-direct elements
                        et_(1).epoch_clock = et_added(ia(n)).epoch_clock;
                        et_(1).t0_t1 = et_added(ia(n)).t0_t1(:)';
                    end
                    underlying_epochs = vlt.data.emptystruct('underlying','epoch_id','epoch_session_id', 'epochprobemap','epoch_clock');
                    % `&& epoch_mapping` ADDED 2026-08-17. THE FLAG ALREADY
                    % EXISTED AND ONLY ONE OF THE TWO READERS CONSULTED IT.
                    % When intersect finds no mapping the code above sets
                    % `ib = 1:numel(et_added)` -- a range sized by THIS
                    % element's epochs and then used to index
                    % `underlying_et`, which may be shorter or empty. The
                    % epoch_id read at the top of this loop is guarded by
                    % `if epoch_mapping`; this block was not, so it indexed
                    % straight off the end.
                    %
                    % `epoch_mapping == false` means, in the comment three
                    % blocks up, "it is legal for there to be no mapping" --
                    % so there IS no underlying epoch to record, and the
                    % empty struct above is the right answer. That is
                    % already what the `isempty(underlying_element)` case
                    % produces.
                    %
                    % UNREACHABLE UNTIL NOW, which is why it is here rather
                    % than upstream: the loop only runs when `et_added` is
                    % non-empty, and on a migrated session
                    % `loadaddedepochs` returned nothing at all until the
                    % vintage port landed. `origin/main` carries the same
                    % lines. Measured on migrated 20211116, e2e run 75:
                    % epochtable() raised `Index exceeds array bounds` on
                    % all 21 derived elements, having raised nothing when it
                    % was returning empty.
                    %
                    % WHY `underlying_et` IS EMPTY HERE, so a green test is
                    % not read as more than it is: the underlying n-trode is
                    % a DIRECT probe whose epoch table comes from the daq
                    % system and file navigator, i.e. from raw acquisition
                    % files -- and the corpus zips carry none (measured
                    % 2026-08-14: 0 non-JSON entries in 20211116). The added
                    % epochs are real and in the database; the underlying
                    % ones are absent from the FIXTURE. This guard makes the
                    % first readable without claiming anything about the
                    % second.
                    if ~isempty(ndi_element_obj.underlying_element) && epoch_mapping
                        underlying_epochs(1).underlying = ndi_element_obj.underlying_element;
                        underlying_epochs.epoch_id = underlying_et(ib(n)).epoch_id;
                        underlying_epochs.epoch_session_id = underlying_et(ib(n)).epoch_session_id;
                        underlying_epochs.epochprobemap = underlying_et(ib(n)).epochprobemap;
                        underlying_epochs.epoch_clock = underlying_et(ib(n)).epoch_clock;
                        underlying_epochs.t0_t1 = underlying_et(ib(n)).t0_t1;
                    end
                    et_(1).underlying_epochs = underlying_epochs;
                    et(end+1) = et_;
                end
        end % buildepochtable()

        %% unique ndi.element methods

        function elementstr = elementstring(ndi_element_obj)
            % ELEMENTSTRING - Produce a human-readable element string
            %
            % ELEMENTSTR = ELEMENTSTRING(NDI_ELEMENT_OBJ)
            %
            % Returns the name as a human-readable string.
            %
            % For ndi.element objects, this is the string 'element: ' followed by its name
            %
            % This string is for display only. It contains a '|', which is not a legal
            % filename character on Windows, so it must not be used to build file or
            % folder names; use ndi.fun.file.elementDirectoryName (or
            % ndi.fun.file.elementDirectory) for that.
            %
            % See also: ndi.fun.file.elementDirectoryName, ndi.fun.file.elementDirectory
            %
            elementstr = [ndi_element_obj.name ' | ' int2str(ndi_element_obj.reference)];
        end %elementstring()

        function [ndi_element_obj, epochdoc] = addepoch(ndi_element_obj, epochid, epochclock, t0_t1, add_to_db, epochids)
            % ADDEPOCH - add an epoch to the ndi.element
            %
            % [NDI_ELEMENT_OBJ, EPOCHDOC] = ADDEPOCH(NDI_ELEMENT_OBJ, EPOCHID, EPOCHCLOCK, T0_T1, [ADD_TO_DB], [EPOCHIDS])
            %
            % Registers the data for an epoch with the NDI_ELEMENT_OBJ.
            %
            % Inputs:
            %   NDI_ELEMENT_OBJ: The ndi.element object to modify
            %   EPOCHID:       The name of the epoch to add; should match the name of an epoch from the probe
            %   EPOCHCLOCK:    The epoch clock; must be a single clock type that matches one of the clock types
            %                     of the probe
            %   T0_T1:         The starting time and ending time of the existence of information about the ELEMENT on
            %                     the probe, in units of the epock clock
            %   ADD_TO_DB:     0/1 Should we actually add the epoch document to the database? Default 0.
            %   EPOCHIDS:      The epoch ids of the original epochs (used in conjunction with a oneepoch document).
            
            if nargin < 5
                add_to_db = 0;
            end
            epochdoc = [];
            if ndi_element_obj.direct
                error(['Cannot add external observations to an ndi.element that is directly based on ndi.probe.*']);
            end
            E = ndi_element_obj.session;
            if ~isempty(E)
                elementdoc = E.database_search(ndi_element_obj.searchquery());
                if isempty(elementdoc)
                    error(['ndi.element is not part of the database.']);
                elseif numel(elementdoc)>1
                    error(['More than one document corresponds to this ndi.element; shouldn''t happen.']);
                else
                    elementdoc = elementdoc{1};
                end
                if isa(epochclock,'ndi.time.clocktype')
                    epochclockstr = epochclock.ndi_clocktype2char();
                else
                    epochclockstr = epochclock;
                end
                if numel(t0_t1)==2
                    t0_t1_input = vlt.data.colvec(t0_t1);
                else
                    t0_t1_input = t0_t1;
                end
                if nargin < 6
                    epochdoc = E.newdocument('element_epoch', ...
                        'element_epoch.epoch_clock', epochclockstr, ...
                        'element_epoch.t0_t1', t0_t1_input,...
                        'epochid.epochid',epochid);
                else
                    epochdoc = E.newdocument('oneepoch', ...
                        'element_epoch.epoch_clock', epochclockstr, ...
                        'element_epoch.t0_t1', t0_t1_input,...
                        'epochid.epochid',epochid,...
                        'oneepoch.epoch_ids',epochids);
                end
                epochdoc = epochdoc.set_dependency_value('element_id',elementdoc.id());
                if add_to_db
                    E.database_add(epochdoc);
                end
            end
        end % addepoch()

        function [et_added, epochdocs] = loadaddedepochs(ndi_element_obj)
            % LOADADDEDEPOCHS - load the added epochs from an ndi.element
            %
            % [ET_ADDED, EPOCHDOCS] = LOADADDEDEOPCHS(NDI_ELEMENT_OBJ)
            %
            % Load the EPOCHTABLE that consists of added/registered epochs that provide information
            % about the ndi.element.
            %
            %
            et_added = vlt.data.emptystruct('epoch_number','epoch_id','epochprobemap','epoch_clock','t0_t1','underlying_epochs');
            epochdocs = {};
            if ndi_element_obj.direct
                % nothing can be added
                return;
            end
            % loads from database
            %
            % EVERY VINTAGE, THROUGH ONE READER. This loop used to gate on
            % `isfield(...,'element_epoch')` and then read `.clocks`, which
            % is a shape NO document reachable from here actually has:
            % a MIGRATED document's block is `acquisition_epoch` and failed
            % the gate silently, while a document NDI itself wrote carries
            % `epoch_clock`/`t0_t1` and has no `.clocks` to read.
            % ndi.vintage.addedEpoch knows all three shapes and answers
            % FOUND=false for a document that is not an epoch record at all
            % -- which is most of what load_all_element_docs returns,
            % including the element document itself.
            potential_epochdocs = ndi_element_obj.load_all_element_docs();
            for i=1:numel(potential_epochdocs)
                [epoch_id, ec, t0_t1, found] = ...
                    ndi.vintage.addedEpoch(potential_epochdocs{i});
                if found
                    clear newet;
                    % NUMBERED BY POSITION IN THE ACCEPTED SET, not by the
                    % loop index. `i` counts every candidate the search
                    % returned, so with the element document among them the
                    % old code produced epoch_number 2..N+1 and skipped 1.
                    newet.epoch_number = numel(et_added) + 1;
                    newet.epoch_id = epoch_id;
                    newet.epochprobemap = '';
                    newet.epoch_clock = ec;
                    newet.t0_t1 = t0_t1;
                    newet.underlying_epochs = []; % leave this for buildepochtable
                    et_added(end+1) = newet;
                    epochdocs{end+1} = potential_epochdocs{i};
                end
            end
            % THE DISSOLVED SHAPE (Decided by Jess Haley, 2026-10-22 [epoch
            % dissolution before merge]): a migrated element_epoch is an
            % observation of the element (entity_id), anchored by a
            % relative_time_reference (clock, start t0, end t1) onto the
            % minted epoch entity, whose local_identifier is the epoch id.
            % It depends on the element through `entity_id`, not
            % `element_id`, so load_all_element_docs does not return it.
            % Epochs already found above are not added twice.
            if ~isempty(potential_epochdocs)
                series = ndi.vintage.epochSeriesOf(ndi_element_obj.session, ...
                    potential_epochdocs{1}.id());
                for i = 1:numel(series)
                    if any(strcmp({et_added.epoch_id}, series(i).epoch_id))
                        continue;
                    end
                    clear newet;
                    newet.epoch_number = numel(et_added) + 1;
                    newet.epoch_id = series(i).epoch_id;
                    newet.epochprobemap = '';
                    newet.epoch_clock = series(i).epoch_clock;
                    newet.t0_t1 = series(i).t0_t1;
                    newet.underlying_epochs = [];
                    et_added(end+1) = newet; %#ok<AGROW>
                    epochdocs{end+1} = series(i).observation; %#ok<AGROW>
                end
            end
        end % LOADEDEPOCHS(NDI_ELEMENT_OBJ)

        function element_doc = load_element_doc(ndi_element_obj)
            % LOAD_ELEMENT_DOC - load a element doc from the session database
            %
            % ELEMENT_DOC = LOAD_ELEMENT_DOC(NDI_ELEMENT_OBJ)
            %
            % Load an ndi.document that is based on the ndi.element object.
            %
            % Returns empty if there is no such document.
            %
            % EVERY VINTAGE. `searchquery` matches four fields of the v1
            % `element` block and TWO OF THEM MOVED ONTO OTHER DOCUMENTS in
            % V_eta (type and class became inbound term_assertions), so no
            % query can find a migrated element and this cannot be fixed by
            % widening `searchquery`. ndi.vintage.elementDoc tries the v1
            % query FIRST, unchanged, and falls back to the two-step
            % assertion lookup only when it finds nothing.
            element_doc = ndi.vintage.elementDoc(ndi_element_obj);
        end % load_element_doc()

        function element_ref = doc_unique_id(ndi_element_obj)
            % DOC_UNIQUE_ID - return the document unique reference for an ndi.element object
            %
            % UNIQUE_REF = DOC_UNIQUE_ID(NDI_ELEMENT_OBJ)
            %
            % Returns the document unique reference for NDI_ELEMENT_OBJ. If there is no associated
            % document for the element, then empty is returned.
            warning('depricated..use ID() instead');
            element_ref = [];
            element_doc = ndi_element_obj.load_element_doc();
            if ~isempty(element_doc)
                element_ref = element_doc.id();
            end
        end % doc_unique_ref()

        function element_id = id(ndi_element_obj)
            % ID - return the document unique identifier for an ndi.element object
            %
            % UNIQUE_REF = ID(NDI_ELEMENT_OBJ)
            %
            % Returns the document unique reference for NDI_ELEMENT_OBJ. If there is no associated
            % document for the element, then an error is returned.
            element_id = [];
            % An element built from a migrated document (etaDocumentId) is
            % answered by that document's id whenever it is still in the
            % session: load_element_doc would read it by that id
            % (ndi.vintage.elementDoc's first route) and return its id. The
            % check reads the documents table's key only, without decoding
            % the document (ndi.session/database_has_id; NDI-matlab run
            % 42334220421: 612 probe ids decoded 612 documents). When it is
            % gone, the lookup below runs as before.
            if ~isempty(ndi_element_obj.etaDocumentId) ...
                    && strcmp(char(ndi_element_obj.etaDocumentId), char(ndi_element_obj.identifier)) ...
                    && ismethod(ndi_element_obj.session, 'database_has_id') ...
                    && ndi_element_obj.session.database_has_id(ndi_element_obj.identifier)
                element_id = ndi_element_obj.identifier;
                return;
            end
            element_doc = ndi_element_obj.load_element_doc();
            if isempty(element_doc)
                error('no element document.');
            end
            element_id = element_doc.id();
        end % id()

        function element_docs = load_all_element_docs(ndi_element_obj)
            % LOAD_ALL_ELEMENT_DOCS - load all of the ndi.element objects from an session database
            %
            % ELEMENT_DOCS = LOAD_ALL_ELEMENT_DOCS(NDI_ELEMENT_OBJ)
            %
            % Loads the ndi.document that is based on the ndi.element object and any associated
            % epoch documents.
            %
            element_doc = ndi_element_obj.load_element_doc();
            if ~isempty(element_doc)
                % `element_doc.id()`, NOT `ndi_element_obj.id()`. They are
                % the same id -- `id()` is `load_element_doc().id()` -- but
                % going through the object repeats the whole lookup, which
                % on the V_eta path is an assertion query plus one fetch per
                % element-subject. Same answer, half the searches.
                sq = ndi.query('depends_on','depends_on','element_id',element_doc.id());
                E = ndi_element_obj.session;
                epochdocs = E.database_search(sq);
                element_docs = cat(1, {element_doc}, epochdocs(:));
            else
                epochdocs = {};
                element_docs = {};
            end
        end % LOAD_ALL_ELEMENT_DOCS

        function b = eq(ndi_element_obj1, ndi_element_obj2)
            % EQ - are 2 ndi.probe objects equal?
            %
            % Returns 1 if the objects share an object class, session, and probe string.
            %
            b = 0;
            if isa(ndi_element_obj2,'ndi.element')
                b = ( ndi_element_obj1.session==ndi_element_obj2.session & ...
                    strcmp(ndi_element_obj1.elementstring(), ndi_element_obj2.elementstring()) & ...
                    strcmp(ndi_element_obj1.type, ndi_element_obj2.type) );
            end
        end % eq()

        %%% ndi.documentservice methods

        function ndi_document_obj = newdocument(ndi_element_obj)
            % NEWDOCUMENT - return a new database document of type ndi.document based on a element
            %
            % NDI_DOCUMENT_OBJ = NEWDOCUMENT(NDI_ELEMENT_OBJ)
            %
            % Fill out the fields of an NDI_DOCUMENT_OBJ of type 'element'
            % with the corresponding 'name' and 'type' fields of the element NDI_ELEMENT_OBJ and the
            % 'name', 'type', and 'reference' fields of its underlying NDI_PROBE_OBJ.
            % If EPOCHID is provided, then an EPOCHID field is filled out as well
            % in accordance to 'epochid'.
            %
            % When the document is created, it is automatically added to the session.
            %
            ndi_document_obj = ndi_element_obj.load_element_doc();
            if isempty(ndi_document_obj) && isa(ndi_element_obj, 'ndi.probe') ...
                    && isempty(ndi_element_obj.underlying_element) ...
                    && ismethod(ndi_element_obj.session, 'writesV2') ...
                    && ndi_element_obj.session.writesV2()
                % a new probe of a v2 session is written in its final v2
                % shape, a device entity, never a v1 `element` ([ingest
                % writes v2 directly], Jess Haley, 2026-11-17; [the makers
                % are row builders], 2026-12-31; VH-Lab/NDI-matlab#1264).
                % [] for a type with no device kind: carried as v1 below,
                % as migration carries it
                ndi_document_obj = ndi.v2.writer.probeDocument(ndi_element_obj);
                if ~isempty(ndi_document_obj)
                    return;
                end
            end
            if isempty(ndi_document_obj)
                ndi_document_obj = ndi.document('element',...
                    'element.ndi_element_class', class(ndi_element_obj), ...
                    'element.name',ndi_element_obj.name,...
                    'element.reference', ndi_element_obj.reference, ...
                    'element.type',ndi_element_obj.type, ...
                    'element.direct',ndi_element_obj.direct);
                ndi_document_obj = ndi_document_obj + ...
                    newdocument(ndi_element_obj.session);
                underlying_id = [];
                if ~isempty(ndi_element_obj.underlying_element)
                    underlying_id = ndi_element_obj.underlying_element.id();
                    if isempty(underlying_id) % underlying element hasn't been saved yet
                        newdoc = ndi_element_obj.underlying_element.newdocument();
                        underlying_id = newdoc.id();
                    end
                end
                ndi_document_obj = ndi_document_obj.setproperties('base.id',ndi_element_obj.identifier);
                ndi_document_obj = set_dependency_value(ndi_document_obj,'underlying_element_id',underlying_id);
                ndi_document_obj = set_dependency_value(ndi_document_obj,'subject_id',ndi_element_obj.subject_id);
                for i=1:numel(ndi_element_obj.dependencies)
                    % either key: v1 `value` (or `id`), v2 `document_id`
                    ndi_document_obj = ndi_document_obj.set_dependency_value(ndi_element_obj.dependencies(i).name,...
                        ndi.document.i_readDependencyTarget(ndi_element_obj.dependencies(i)),'ErrorIfNotFound',0);
                end
                ndi_element_obj.session.database_add(ndi_document_obj);
            end
        end % newdocument()

        function sq = searchquery(ndi_element_obj, epochid)
            % SEARCHQUERY - return a search query for an ndi.document based on this element
            %
            % SQ = SEARCHQUERY(NDI_ELEMENT_OBJ, [EPOCHID])
            %
            % Returns a search query for the fields of an NDI_DOCUMENT_OBJ of type 'element'
            % with the corresponding 'name' and 'type' fields of the element NDI_ELEMENT_OBJ.
            %
            sq = ndi.query(ndi_element_obj.session.searchquery());
            sq = sq & ndi.query('element.name','exact_string',ndi_element_obj.name,'');
            sq = sq & ndi.query('element.type','exact_string',ndi_element_obj.type,'');
            sq = sq & ndi.query('element.ndi_element_class','exact_string',class(ndi_element_obj),'');
            sq = sq & ndi.query('element.reference','exact_number',ndi_element_obj.reference','');

            if nargin>1
                sq = sq & ndi.query('epochid.epochid','exact_string',epochid,'');
            end

        end % searchquery()

    end % methods

end % classdef
