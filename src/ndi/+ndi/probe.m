classdef probe < ndi.element & ndi.documentservice
    % ndi.probe - the base class for PROBES -- measurement or stimulation devices
    %
    % In NDI, a PROBE is an instance of an instrument that can be used to MEASURE
    % or to STIMULATE.
    %
    % Typically, a probe is associated with an ndi.daq.system that performs data acquisition or
    % even control of a stimulator.
    %
    % A probe is uniquely identified by 4 fields and an session:
    %    session- the session where the probe is used
    %    name      - the name of the probe
    %    reference - the reference number of the probe
    %    type      - the type of probe (see type ndi.fun.probetype2objectinit)
    %    subject   - the subject of the probe (probes with the same name, reference,
    %                and type but different subjects are different probes)
    %
    % Examples:
    %    A multichannel extracellular electrode might be named 'extra', have a reference of 1, and
    %    a type of 'n-trode'.
    %
    %    If the electrode is moved, one should change the name or the reference to indicate that
    %    the data should not be attempted to be combined across the two positions. One might change
    %    the reference number to 2.
    %
    % How to make a probe:
    %    (Talk about epochprobemap records of devices, probes are created from these elements.)
    %

    properties (GetAccess=public, SetAccess=protected)
    end

    methods
        function obj = probe(varargin)
            % ndi.probe - create a new ndi.probe object
            %
            %  OBJ = ndi.probe(SESSION, NAME, REFERENCE, TYPE, SUBJECT_ID)
            %         or
            %  OBJ = ndi.probe(SESSION, NDI_DOCUMENT_OBJ)
            %
            %  Creates an ndi.probe associated with an ndi.session object SESSION and
            %  with name NAME (a string that must start with a letter and contain no white space),
            %  reference number equal to REFERENCE (a non-negative integer), the TYPE of the
            %  probe (a string that must start with a letter and contain no white space).
            %
            %  ndi.probe is a essentially an abstract class, and a specific implementation must be called.
            %
            inputs = varargin;
            if nargin==5
                inputs{7} = varargin{5};
                inputs{5} = [];
                inputs{6} = 1;
            end
            obj = obj@ndi.element(inputs{:});
        end % ndi.probe

        function et = buildepochtable(ndi_probe_obj)
            % BUILDEPOCHTABLE - build the epoch table for an ndi.probe.*
            %
            % ET = BUILDEPOCHTABLE(NDI_PROBE_OBJ)
            %
            % ET is a structure array with the following fields:
            % Fieldname:                | Description
            % ------------------------------------------------------------------------
            % 'epoch_number'            | The number of the epoch (may change)
            % 'epoch_id'                | The epoch ID code (will never change once established)
            %                           |   This uniquely specifies the epoch.
            % 'epoch_session_id'           | The ID of the session
            % 'epochprobemap'           | The epochprobemap object from each epoch
            % 'epoch_clock'             | A cell array of ndi.time.clocktype objects that describe the type of clocks available
            % 't0_t1'                   | A cell array of ordered pairs [t0 t1] that indicates, for each ndi.time.clocktype, the start and stop
            %                           |   time of this epoch. The time units of t0_t1{i} match epoch_clock{i}.
            % 'underlying_epochs'       | A structure array of the ndi.epoch.epochset objects that comprise these epochs.
            %                           |   It contains fields 'underlying', 'epoch_number', and 'epoch_id'

            ue = vlt.data.emptystruct('underlying','epoch_id','epoch_session_id','epochprobemap','epoch_clock','t0_t1');
            et = vlt.data.emptystruct('epoch_number','epoch_id','epoch_session_id','epochprobemap','epoch_clock','t0_t1','underlying_epochs');

            % pull all the devices from the session and look for device strings that match this probe

            D = ndi_probe_obj.session.daqsystem_load('name','(.*)');
            if ~iscell(D), D = {D}; end % make sure it has cell form

            d_et = {};
            subjectids = []; % the probe's subject, read once when a row needs it

            for d=1:numel(D)
                d_et{d} = epochtable(D{d});

                for n=1:numel(d_et{d})
                    % for each epoch in this device
                    underlying_epochs = vlt.data.emptystruct('underlying','epoch_id','epoch_session_id', 'epochprobemap','epoch_clock');
                    underlying_epochs(1).underlying = D{d};
                    match_probe_and_device = [];
                    [M, subjectids] = ndi_probe_obj.epochprobemapmatch(d_et{d}(n).epochprobemap, subjectids);
                    H = find(M);
                    for h=1:numel(H)
                        daqst = ndi.daq.daqsystemstring(d_et{d}(n).epochprobemap(H(h)).devicestring);
                        if strcmpi(D{d}.name,daqst.devicename)
                            match_probe_and_device(end+1) = H(h);
                        end
                    end
                    if ~isempty(match_probe_and_device)
                        % underlying_epochs.epoch_number = n;
                        underlying_epochs.epoch_id = d_et{d}(n).epoch_id;
                        underlying_epochs.epoch_session_id = d_et{d}(n).epoch_session_id;
                        underlying_epochs.epochprobemap = d_et{d}(n).epochprobemap(match_probe_and_device);
                        underlying_epochs.epoch_clock = d_et{d}(n).epoch_clock;
                        underlying_epochs.t0_t1 = d_et{d}(n).t0_t1;
                        et_ = vlt.data.emptystruct('epoch_number','epoch_id','epoch_session_id','epochprobemap','underlying_epochs');
                        et_(1).epoch_number = 1+numel(et);
                        et_(1).epoch_id = d_et{d}(n).epoch_id; % this is an unambiguous reference
                        et_(1).epoch_session_id = d_et{d}(n).epoch_session_id; % this is an unambiguous reference
                        et_(1).epochprobemap = []; % not applicable for ndi.probe.* objects
                        et_(1).epoch_clock = d_et{d}(n).epoch_clock; % inherit the clock
                        et_(1).t0_t1 = d_et{d}(n).t0_t1; % inherit the time
                        et_(1).underlying_epochs = underlying_epochs;
                        et(end+1) = et_;
                    end
                end
            end
        end % buildepochtable

        function ec = epochclock(ndi_probe_obj, epoch_number)
            % EPOCHCLOCK - return the ndi.time.clocktype objects for an epoch
            %
            % EC = EPOCHCLOCK(NDI_PROBE_OBJ, EPOCH_NUMBER)
            %
            % Return the clock types available for this epoch.
            %
            % The ndi.probe class always returns the clock type(s) of the device it is based on
            %
            et = ndi_probe_obj.epochtableentry(epoch_number);
            ec = et.epoch_clock;
        end % epochclock

        function b = issyncgraphroot(ndi_epochset_obj)
            % ISSYNCGRAPHROOT - should this object be a root in an ndi.time.syncgraph epoch graph?
            %
            % B = ISSYNCGRAPHROOT(NDI_EPOCHSET_OBJ)
            %
            % This function tells an ndi.time.syncgraph object whether it should continue
            % adding the 'underlying' epochs to the graph, or whether it should stop at this level.
            %
            % For ndi.epoch.epochset and ndi.probe.* this returns 0 so that the underlying ndi.daq.system epochs are added.
            b = 0;
        end % issyncgraphroot

        function name = epochsetname(ndi_probe_obj)
            % EPOCHSETNAME - the name of the ndi.probe.* object, for EPOCHNODES
            %
            % NAME = EPOCHSETNAME(NDI_PROBE_OBJ)
            %
            % Returns the object name that is used when creating epoch nodes.
            %
            % For ndi.probe objects, this is the string 'probe: ' followed by
            % PROBESTRING(NDI_PROBE_OBJ).
            name = ['probe: ' elementstring(ndi_probe_obj)];
        end % epochsetname

        function probestr = probestring(ndi_probe_obj)
            % PROBESTRING - Produce a human-readable probe string
            %
            % PROBESTR = PROBESTRING(NDI_PROBE_OBJ)
            %
            % Returns the name and reference of a probe as a human-readable string.
            %
            % This is simply PROBESTR = [NDI_PROBE_OBJ.name ' _ ' in2str(NDI_PROBE_OBJ.reference)]
            %
            warning('depricated, use elementstring()');
            probestr = [ndi_probe_obj.name ' _ ' int2str(ndi_probe_obj.reference) ];
        end

        function [dev, devname, devepoch, channeltype, channellist] = getchanneldevinfo(ndi_probe_obj, epoch_number_or_id)
            % GETCHANNELDEVINFO = Get the device, channeltype, and channellist for a given epoch for ndi.probe.*
            %
            % [DEV, DEVNAME, DEVEPOCH, CHANNELTYPE, CHANNELLIST] = GETCHANNELDEVINFO(NDI_PROBE_OBJ, EPOCH_NUMBER_OR_ID)
            %
            % Given an ndi.probe.* object and an EPOCH number, this function returns the corresponding channel and device info.
            % Suppose there are C channels corresponding to a probe. Then the outputs are
            %   DEV is a 1xC cell array of ndi.daq.system objects for each channel
            %   DEVNAME is a 1xC cell array of the names of each device in DEV
            %   DEVEPOCH is a 1xC array with the epoch id of the probe's EPOCH on each device
            %   CHANNELTYPE is a cell array of the type of each channel
            %   CHANNELLIST is the channel number of each channel.
            %
            et = epochtable(ndi_probe_obj);

            if ischar(epoch_number_or_id)
                epoch_number = find(strcmpi(epoch_number_or_id, {et.epoch_id}));
                if isempty(epoch_number)
                    error(['Could not identify epoch with id ' epoch_number_or_id '.']);
                end
            else
                epoch_number = epoch_number_or_id;
            end

            if epoch_number>numel(et)
                error(['Epoch number ' epoch_number ' out of range 1..' int2str(numel(et)) '.']);
            end

            et = et(epoch_number);

            dev = {};
            devname = {};
            devepoch = {};
            channeltype = {};
            channellist = [];
            subjectids = []; % the probe's subject, read once when a row needs it

            for i = 1:numel(et)
                for j=1:numel(et(i).underlying_epochs)
                    for k=1:numel(et(i).underlying_epochs(j).epochprobemap)
                        [M, subjectids] = ndi_probe_obj.epochprobemapmatch(et(i).underlying_epochs(j).epochprobemap(k), subjectids);
                        if M
                            devstr = ndi.daq.daqsystemstring(et(i).underlying_epochs(j).epochprobemap(k).devicestring);
                            [devname_here, channeltype_here, channellist_here] = devstr.ndi_daqsystemstring2channel();
                            dev{end+1} = et(i).underlying_epochs.underlying; % underlying device
                            devname = cat(2,devname,devname_here);
                            devepoch = cat(2,devepoch,{et(i).underlying_epochs(j).epoch_id});
                            channeltype = cat(2,channeltype,channeltype_here);
                            channellist = cat(2,channellist,channellist_here);
                        end
                    end
                end
            end

        end % getchanneldevinfo(ndi_probe_obj, epoch)

        function [b, subjectids] = epochprobemapmatch(ndi_probe_obj, epochprobemap, subjectids)
            % EPOCHPROBEMAPMATCH - does an epochprobemap record match our probe?
            %
            % B = EPOCHPROBEMAPMATCH(NDI_PROBE_OBJ, EPOCHPROBEMAP)
            %
            % Returns 1 if the ndi.epoch.epochprobemap object EPOCHPROBEMAP is a match for
            % the NDI_PROBE_OBJ probe and 0 otherwise. If EPOCHPROBEMAP is an array,
            % B is a logical row vector with one entry per element.
            %
            % A row matches when its name, reference and type are the probe's and,
            % when both are known, its subjectstring names the probe's subject: the
            % subject document's ID or its local identifier, the two forms a
            % subjectstring takes (ndi.subject.does_subjectstring_match_session_document,
            % which ndi.session/getprobes uses to give each probe its subject_id).
            % A row with an empty subjectstring, or a probe with no subject_id or
            % whose subject document is not found, matches on name, reference and
            % type alone, as before. Without the subject, two subjects' probes with
            % the same name, reference and type claimed each other's epochs
            % (VH-Lab/NDI-matlab#1322; the v1 side is VH-Lab/NDI-matlab#1012).
            %
            % [B, SUBJECTIDS] = EPOCHPROBEMAPMATCH(NDI_PROBE_OBJ, EPOCHPROBEMAP, SUBJECTIDS)
            %
            % SUBJECTIDS is the probe's subject as a cell array {SUBJECT_ID, LOCAL_IDENTIFIER},
            % or [] when not yet read. It is read (from the session cache, else one
            % search) only when a row needs it, and returned, so a caller matching many
            % rows passes it back and reads it once.
            %
            if nargin<3
                subjectids = [];
            end
            b = strcmp(ndi_probe_obj.name,{epochprobemap.name}) & ...
                ([epochprobemap.reference]==ndi_probe_obj.reference) &  ...
                strcmp(lower(ndi_probe_obj.type),lower({epochprobemap.type}));  % we have a match
            if ~any(b) || isempty(ndi_probe_obj.subject_id)
                return;
            end
            probe_subject_id = char(ndi_probe_obj.subject_id);
            for i = find(b(:)')
                s = '';
                row = epochprobemap(i);
                if (isobject(row) && isprop(row,'subjectstring')) || (isstruct(row) && isfield(row,'subjectstring'))
                    s = row.subjectstring;
                end
                if isstring(s) && isscalar(s)
                    s = char(s);
                end
                if ~ischar(s) || isempty(s) || strcmp(s, probe_subject_id)
                    continue; % no subject on the row, or the probe's subject by ID
                end
                if isempty(subjectids)
                    subjectids = ndi_probe_obj.subjectmatchstrings();
                end
                if numel(subjectids)<2
                    continue; % the probe's subject document is not found: subject unknown
                end
                if ~any(strcmp(s, subjectids))
                    b(i) = false; % both subjects known, and they differ
                end
            end
        end % epochprobemapmatch()

        function s = subjectmatchstrings(ndi_probe_obj)
            % SUBJECTMATCHSTRINGS - the strings a probe-map row's subjectstring may name the probe's subject by
            %
            % S = SUBJECTMATCHSTRINGS(NDI_PROBE_OBJ)
            %
            % S is {SUBJECT_ID, LOCAL_IDENTIFIER}: the probe's subject_id and the
            % local identifier of that subject document (either vintage:
            % ndi.v2.blockOf, as ndi.session/getprobes reads it). S is {SUBJECT_ID}
            % when the document or its local identifier is not found, and {''} when
            % the probe has no subject_id. The answer is kept in the session cache,
            % so each subject is searched for once per session.
            %
            sid = char(ndi_probe_obj.subject_id);
            s = {sid};
            if isempty(sid)
                return;
            end
            cache = [];
            S = ndi_probe_obj.session;
            if isa(S,'handle') && isprop(S,'cache') && isa(S.cache,'ndi.cache')
                cache = S.cache;
            end
            key = ['probe subject | ' sid];
            ctype = 'subject-local-identifier';
            if ~isempty(cache)
                entry = cache.lookup(key, ctype);
                if ~isempty(entry)
                    s = entry(1).data;
                    return;
                end
            end
            d = S.database_search(ndi.query('base.id','exact_string',sid,''));
            if numel(d)~=1
                return;
            end
            li = ndi.v2.blockOf(ndi.v2.props(d{1}),'subject','local_identifier','');
            if isstring(li)
                li = char(li);
            end
            if ~ischar(li) || isempty(li)
                return;
            end
            s = {sid, li};
            if ~isempty(cache)
                cache.add(key, ctype, s, 1);
            end
        end % subjectmatchstrings()

        function [cache,key] = getcache(ndi_probe_obj)
            % GETCACHE - return the NDI_CACHE and key for ndi.probe
            %
            % [CACHE,KEY] = GETCACHE(NDI_PROBE_OBJ)
            %
            % As ndi.element/GETCACHE, with the probe's subject_id appended to the
            % KEY when it has one: two subjects' probes with the same name,
            % reference and type have different epoch tables
            % (ndi.probe/EPOCHPROBEMAPMATCH), so they must not share a cached one.
            %
            [cache,key] = getcache@ndi.element(ndi_probe_obj);
            if ~isempty(key) && ~isempty(ndi_probe_obj.subject_id)
                key = [key ' | ' char(ndi_probe_obj.subject_id)];
            end
        end % getcache()

        function b = eq(ndi_probe_obj1, ndi_probe_obj2)
            % EQ - are 2 ndi.probe objects equal?
            %
            % Returns 1 if the objects share an object class, session, and probe string.
            %
            b = 0;
            if isa(ndi_probe_obj2,'ndi.probe')
                b = ( ndi_probe_obj1.session==ndi_probe_obj2.session & ...
                    strcmp(ndi_probe_obj1.elementstring(), ndi_probe_obj2.elementstring()) & ...
                    strcmp(ndi_probe_obj1.type, ndi_probe_obj2.type) );
            end
        end % eq()
    end % methods

    methods (Static)
        function b = subjectstringmatch(epochprobemap, subjectStrings)
            % SUBJECTSTRINGMATCH - do epochprobemap records refer to a given subject?
            %
            % B = ndi.probe.subjectstringmatch(EPOCHPROBEMAP, SUBJECTSTRINGS)
            %
            % Returns a logical row vector with one entry per element of the
            % ndi.epoch.epochprobemap array EPOCHPROBEMAP. An entry is true if the
            % record's subjectstring exactly matches one of the strings in the cell
            % array SUBJECTSTRINGS (see ndi.probe/subjectmatchstrings), or if the
            % record's subjectstring is empty (no subject given, so not checked).
            %
            % If SUBJECTSTRINGS is empty, every entry is true (the subject is not checked).
            %
            arguments
                epochprobemap
                subjectStrings cell
            end
            n = numel(epochprobemap);
            if isempty(subjectStrings)
                b = true(1,n);
                return;
            end
            b = false(1,n);
            for i=1:n
                if isprop(epochprobemap(i),'subjectstring') || isfield(epochprobemap(i),'subjectstring')
                    s = epochprobemap(i).subjectstring;
                    if isstring(s), s = char(s); end
                    b(i) = isempty(s) || (ischar(s) && any(strcmp(s,subjectStrings)));
                else
                    b(i) = true; % record carries no subject; do not check it
                end
            end
        end % subjectstringmatch()

        function et = buildmultipleepochtables(probeCellArray)
            % BUILDMULTIPLEEPOCHTABLES - build epoch tables for multiple ndi.probe objects
            %
            % ET = BUILDMULTIPLEEPOCHTABLES(PROBECELLARRAY)
            %
            % ET is a cell array of structures, where each structure is an epoch table for the
            % corresponding ndi.probe object in the input cell array PROBECELLARRAY.
            %
            % This function is more efficient than calling BUILDEPOCHTABLE for each probe individually
            % because it minimizes redundant operations by using an index and checking the session cache.
            %
            arguments
                probeCellArray (1,:) cell {ndi.validators.mustBeCellArrayOfClass(probeCellArray, 'ndi.probe')}
            end

            numProbes = numel(probeCellArray);
            et = cell(1, numProbes);
            if numProbes == 0, return; end

            % Step 1: Check cache and prepare index for probes that need building
            needs_build_idx = [];
            probes_to_build_map = containers.Map('KeyType','char','ValueType','any');

            for p = 1:numProbes
                probe = probeCellArray{p};
                [cached_et, ~] = cached_epochtable(probe);
                if ~isempty(cached_et) || isstruct(cached_et)
                    et{p} = cached_et;
                else
                    needs_build_idx(end+1) = p;
                    mapKey = [probe.name ' | ' int2str(probe.reference) ' | ' lower(probe.type)];
                    if probes_to_build_map.isKey(mapKey)
                        probes_to_build_map(mapKey) = [probes_to_build_map(mapKey) p];
                    else
                        probes_to_build_map(mapKey) = p;
                    end
                end
            end

            if isempty(needs_build_idx), return; end % all were cached

            for i=1:numel(needs_build_idx)
                p = needs_build_idx(i);
                et{p} = struct('epoch_number',{},'epoch_id',{},'epoch_session_id',{},'epochprobemap',{},'epoch_clock',{},'t0_t1',{},'underlying_epochs',{});
            end

            % Step 2: Build epoch tables for the remaining probes efficiently
            mySession = probeCellArray{needs_build_idx(1)}.session;
            for i=2:numel(needs_build_idx)
                if ~eq(probeCellArray{needs_build_idx(i)}.session, mySession)
                    error('All probes must belong to the same session.');
                end
            end

            D = mySession.daqsystem_load('name','(.*)');
            if ~iscell(D), D = {D}; end
            subjectids = cell(1, numProbes); % each probe's subject, read once when a row needs it

            for d=1:numel(D)
                d_et = epochtable(D{d});
                for n=1:numel(d_et)
                    matches_for_epoch = containers.Map('KeyType','double','ValueType','any');
                    for h=1:numel(d_et(n).epochprobemap)
                        epm_entry = d_et(n).epochprobemap(h);
                        mapKey = [epm_entry.name ' | ' int2str(epm_entry.reference) ' | ' lower(epm_entry.type)];
                        if probes_to_build_map.isKey(mapKey)
                            probe_indices = probes_to_build_map(mapKey);
                            daqst = ndi.daq.daqsystemstring(epm_entry.devicestring);
                            if ~strcmpi(D{d}.name,daqst.devicename), continue; end
                            for k=1:numel(probe_indices)
                                p = probe_indices(k);
                                % the subject too (ndi.probe/epochprobemapmatch)
                                [M, subjectids{p}] = probeCellArray{p}.epochprobemapmatch(epm_entry, subjectids{p});
                                if ~M, continue; end
                                if ~matches_for_epoch.isKey(p), matches_for_epoch(p) = []; end
                                matches_for_epoch(p) = [matches_for_epoch(p) h];
                            end
                        end
                    end

                    matched_probes = matches_for_epoch.keys();
                    for i=1:numel(matched_probes)
                        p = matched_probes{i};
                        matching_epm_indices = matches_for_epoch(p);

                        underlying_epochs = vlt.data.emptystruct('underlying','epoch_id','epoch_session_id','epochprobemap','epoch_clock','t0_t1');
                        underlying_epochs(1).underlying = D{d};
                        underlying_epochs.epoch_id = d_et(n).epoch_id;
                        underlying_epochs.epoch_session_id = d_et(n).epoch_session_id;
                        underlying_epochs.epochprobemap = d_et(n).epochprobemap(matching_epm_indices);
                        underlying_epochs.epoch_clock = d_et(n).epoch_clock;
                        underlying_epochs.t0_t1 = d_et(n).t0_t1;

                        et_ = vlt.data.emptystruct('epoch_number','epoch_id','epoch_session_id','epochprobemap','epoch_clock','t0_t1','underlying_epochs');
                        et_(1).epoch_number = 1+numel(et{p});
                        et_(1).epoch_id = d_et(n).epoch_id;
                        et_(1).epoch_session_id = d_et(n).epoch_session_id;
                        et_(1).epochprobemap = [];
                        et_(1).epoch_clock = d_et(n).epoch_clock;
                        et_(1).t0_t1 = d_et(n).t0_t1;
                        et_(1).underlying_epochs = underlying_epochs;
                        et{p}(end+1) = et_;
                    end
                end
            end

            % Step 3: Cache the newly built epoch tables
            for i=1:numel(needs_build_idx)
                p = needs_build_idx(i);
                probe = probeCellArray{p};
                [cache, key] = getcache(probe);
                if ~isempty(cache)
                    hashvalue = vlt.data.hashmatlabvariable(et{p});
                    priority = 1; % use higher than normal priority
                    cache.add(key, 'epochtable-hash', struct('epochtable', et{p}, 'hashvalue', hashvalue), priority);
                end
            end
        end
    end
end
