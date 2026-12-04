classdef randomPulses < ndi.time.syncrule
    % RANDOMPULSES - syncrule based on random pulse sequences on a shared channel
    %
    % This sync rule synchronizes two DAQ systems that recorded a shared random pulse sequence.
    % It uses ndi.time.fun.syncRandomTriggers to find the mapping between the two sequences.
    %
    % CHANNEL STRINGS: daqsystem_ch1 and daqsystem_ch2 name the channel that
    % carries the pulses on each DAQ system, as a channel type followed by a
    % channel number, with an optional threshold suffix for analog event types:
    %
    %   'dep1'       - rising edges of digital input 1
    %   'mk1'        - marker channel 1
    %   'aep2_t1.5'  - upward crossings of 1.5 (volts) on analog input 2
    %   'aen3_t-0.5' - downward crossings of -0.5 on analog input 3
    %   'aep_t1.5'   - upward crossings of 1.5 on the FIRST LOGICAL CHANNEL of
    %                  the DAQ system (no channel number; see below)
    %
    % (see ndi.daq.reader.mfdaq/readevents_epochsamples for the event types).
    %
    % FIRST LOGICAL CHANNEL: if the channel number is omitted, the channel is
    % looked up separately for each epoch in that epoch's probe map
    % (epochprobemap): the rule takes the first entry whose devicestring names
    % this DAQ system and uses the first channel of its devicestring. For
    % example, with the epochprobemap line
    %
    %   sync   1   sync   vhspike2_sync:ai2   subject@lab.org
    %
    % 'aep_t1.5' reads analog input 2 for that epoch. The physical channel can
    % then change from day to day by editing each epoch's epochprobemap file,
    % without changing the rule. An epoch whose probe map has no such entry
    % yields no mapping (or an error if errorOnFailure is true).
    %
    % CACHING: the syncgraph applies a rule to every pair of epochs of the two
    % DAQ systems, in both directions. Reading pulses from a long recording can
    % be slow, so the pulse times of each epoch are cached in memory for the
    % rest of the MATLAB session. Call
    % ndi.time.syncrule.randomPulses.clearEventCache() if the underlying files
    % change.
    %

    properties (SetAccess=protected,GetAccess=public)
    end % properties
    properties (SetAccess=protected,GetAccess=protected)
    end % properties
    methods
        function ndi_syncrule_rp_obj = randomPulses(varargin)
            % RANDOMPULSES - create a new ndi.time.syncrule.randomPulses object
            %
            % NDI_SYNCRULE_RP_OBJ = ndi.time.syncrule.randomPulses()
            %      or
            % NDI_SYNCRULE_RP_OBJ = ndi.time.syncrule.randomPulses(PARAMETERS)
            %
            % Creates a new ndi.time.syncrule.randomPulses object with the given PARAMETERS.
            % If no inputs are provided, then the default PARAMETERS (see below) is used.
            %
            % PARAMETERS should be a structure with the following entries:
            % Field (default)              | Description
            % -------------------------------------------------------------------
            % daqsystem1_name ('')         | Name of one of the daq systems
            % daqsystem2_name ('')         | Name of the other daq system
            % daqsystem_ch1 ('')           | The channel to read on daq system 1 (e.g., 'dep1')
            % daqsystem_ch2 ('')           | The channel to read on daq system 2 (e.g., 'mk1',
            %                              |   'aep2_t1.5' for analog input 2 at 1.5 V, or
            %                              |   'aep_t1.5' for the first logical channel)
            % epochclocktype ('dev_local_time') | The epoch clock type to consider
            % errorOnFailure (true)        | If the trigger synchronization fails, cause an error.
            %
            if nargin==0
                parameters = struct('daqsystem1_name','', 'daqsystem2_name','', ...
                    'daqsystem_ch1','', 'daqsystem_ch2','', ...
                    'epochclocktype','dev_local_time', ...
                    'errorOnFailure', true);
                varargin = {parameters};
            end
            ndi_syncrule_rp_obj = ndi_syncrule_rp_obj@ndi.time.syncrule(varargin{:});
        end

        function [b,msg] = isvalidparameters(ndi_syncrule_rp_obj, parameters)
            % ISVALIDPARAMETERS - determine if a parameter structure is valid for a given ndi.time.syncrule.randomPulses
            %
            % [B,MSG] = ISVALIDPARAMETERS(NDI_SYNCRULE_RP_OBJ, PARAMETERS)
            %
            % Returns 1 if PARAMETERS is a valid parameter structure. Returns 0 otherwise.
            %
            % See also: ndi.time.syncrule/SETPARAMETERS

            [b,msg] = vlt.data.hasAllFields(parameters,{'daqsystem1_name','daqsystem2_name',...
                'daqsystem_ch1','daqsystem_ch2','epochclocktype','errorOnFailure'});
            if b
                if ~ischar(parameters.daqsystem1_name) || ~ischar(parameters.daqsystem2_name) || ...
                        ~ischar(parameters.daqsystem_ch1) || ~ischar(parameters.daqsystem_ch2) || ...
                        ~ischar(parameters.epochclocktype)
                    b = 0;
                    msg = 'daqsystem names, channels, and epochclocktype must be strings.';
                    return;
                end
                % channels may be left empty in a default object, but if
                % given they must be valid channel strings
                chans = {parameters.daqsystem_ch1, parameters.daqsystem_ch2};
                for c = 1:numel(chans)
                    if ~isempty(chans{c})
                        try
                            parse_channel(chans{c});
                        catch ME
                            b = 0;
                            msg = ME.message;
                            return;
                        end
                    end
                end
                if ~islogical(parameters.errorOnFailure) && ~isnumeric(parameters.errorOnFailure)
                    b = 0;
                    msg = 'errorOnFailure must be logical or numeric (0/1).';
                    return;
                end
            end
            return;
        end % isvalidparameters

        function ees = eligibleepochsets(ndi_syncrule_rp_obj)
            % ELIGIBLEEPOCHSETS - return a cell array of eligible ndi.epoch.epochset class names
            %
            % EES = ELIGIBLEEPOCHSETS(NDI_SYNCRULE_RP_OBJ)
            %
            % Returns {'ndi.daq.system.mfdaq'}.
            ees = {'ndi.daq.system.mfdaq'};
        end % eligibleepochsets

        function ies = ineligibleepochsets(ndi_syncrule_rp_obj)
            % INELIGIBLEEPOCHSETS - return a cell array of ineligible ndi.epoch.epochset class names
            %
            % IES = INELIGIBLEEPOCHSETS(NDI_SYNCRULE_RP_OBJ)
            %
            % Returns a cell array of ndi.epoch.epochset subclasses that the rule cannot process.
            ies = cat(2,ndi_syncrule_rp_obj.ineligibleepochsets@ndi.time.syncrule(),...
                {'ndi.epoch.epochset','ndi.epoch.epochset.param','ndi.file.navigator'});
        end % ineligibleepochsets

        function [cost,mapping] = apply(ndi_syncrule_rp_obj, epochnode_a, epochnode_b, daqsystem1)
            % APPLY - apply the sync rule to obtain a cost and mapping
            %
            % [COST, MAPPING] = APPLY(NDI_SYNCRULE_RP_OBJ, EPOCHNODE_A, EPOCHNODE_B, DAQSYSTEM1)
            %
            % Given the sync rule and two epochnodes, attempts to identify whether synchronization can be made.
            % DAQSYSTEM1 is the ndi.daq.system corresponding to EPOCHNODE_A.
            %
            cost = [];
            mapping = [];

            p = ndi_syncrule_rp_obj.parameters;

            % 1. Verify epochnodes match parameters
            % Identify which is system 1 and which is system 2 based on objectname

            node_a_is_1 = strcmp(epochnode_a.objectname, p.daqsystem1_name);
            node_a_is_2 = strcmp(epochnode_a.objectname, p.daqsystem2_name);
            node_b_is_1 = strcmp(epochnode_b.objectname, p.daqsystem1_name);
            node_b_is_2 = strcmp(epochnode_b.objectname, p.daqsystem2_name);

            if ~((node_a_is_1 && node_b_is_2) || (node_a_is_2 && node_b_is_1))
                return; % Names do not match the pair we are looking for
            end

            % Check epoch clock type
            if ~strcmp(epochnode_a.epoch_clock.type, p.epochclocktype) || ...
               ~strcmp(epochnode_b.epoch_clock.type, p.epochclocktype)
                return; % Clock types do not match
            end

            % Assign roles
            if node_a_is_1
                % A is 1, B is 2
                daqsystem_a = daqsystem1;
                % We need daqsystem2. Get session from daqsystem1.
                session = daqsystem_a.session;
                daqsystem_b = session.daqsystem_load('name', ['^' regexptranslate('escape', p.daqsystem2_name) '$']);
                epochnode_1 = epochnode_a;
                epochnode_2 = epochnode_b;
            else
                % A is 2, B is 1
                daqsystem_b = daqsystem1;
                session = daqsystem_b.session;
                daqsystem_a = session.daqsystem_load('name', ['^' regexptranslate('escape', p.daqsystem1_name) '$']);
                epochnode_1 = epochnode_b;
                epochnode_2 = epochnode_a;
            end

            if isempty(daqsystem_a) || isempty(daqsystem_b)
                if p.errorOnFailure
                    error('Could not load both DAQ systems.');
                else
                    return;
                end
            end

            if iscell(daqsystem_a), daqsystem_a = daqsystem_a{1}; end
            if iscell(daqsystem_b), daqsystem_b = daqsystem_b{1}; end

            % 2. Look for existing syncrule_mapping in database
            q_existing = ndi.query('','isa','syncrule_mapping') & ...
                ndi.query('syncrule_mapping.epochnode_a.epoch_id', 'exact_string', epochnode_a.epoch_id) & ...
                ndi.query('syncrule_mapping.epochnode_b.epoch_id', 'exact_string', epochnode_b.epoch_id) & ...
                ndi.query('syncrule_mapping.epochnode_a.objectname', 'exact_string', epochnode_a.objectname) & ...
                ndi.query('syncrule_mapping.epochnode_b.objectname', 'exact_string', epochnode_b.objectname);

            existing_docs = session.database_search(q_existing);
            if ~isempty(existing_docs)
                % Found existing mapping
                doc = existing_docs{1};
                cost = doc.document_properties.syncrule_mapping.cost;
                mapping = ndi.time.timemapping(doc.document_properties.syncrule_mapping.mapping);
                return;
            end

            try
                % 3. Read Triggers

                [type1, ch1] = parse_channel(p.daqsystem_ch1);
                [type2, ch2] = parse_channel(p.daqsystem_ch2);

                % Read T1 and T2 (cached per DAQ system, epoch, and channel)
                % (a channel without a number is resolved through the epoch's probe map)
                if isnan(ch1), ch1 = first_logical_channel(daqsystem_a, epochnode_1); end
                if isnan(ch2), ch2 = first_logical_channel(daqsystem_b, epochnode_2); end
                T1 = read_pulse_times(daqsystem_a, epochnode_1, type1, ch1, p.daqsystem_ch1);
                T2 = read_pulse_times(daqsystem_b, epochnode_2, type2, ch2, p.daqsystem_ch2);

                % 4. Compute Mapping
                % t1 = shift + scale * t2
                [shift, scale] = ndi.time.fun.syncRandomTriggers(sort(T1), sort(T2));

                if isnan(shift) || isnan(scale)
                    if p.errorOnFailure
                        error('Could not find random pulse match.');
                    else
                        return;
                    end
                end

                % t1 = scale * t2 + shift
                % mapping expects [scale shift] for y = scale*x + shift. (Mapping maps x to y)
                % so mapping from 2 to 1 (T2 -> T1) is [scale shift]
                % If we want mapping from 1 to 2 (T1 -> T2), we need [1/scale, -shift/scale]

                cost = 1;

                if node_a_is_1
                    % We want A -> B, so 1 -> 2. (T1 -> T2)
                    % Since T1 = scale * T2 + shift
                    % T2 = (1/scale)*T1 - shift/scale
                    mapping = ndi.time.timemapping([1/scale -shift/scale]);
                else
                    % We want A -> B, so 2 -> 1. (T2 -> T1)
                    % T1 = scale * T2 + shift
                    mapping = ndi.time.timemapping([scale shift]);
                end

            catch ME
                if p.errorOnFailure
                    rethrow(ME);
                else
                    cost = [];
                    mapping = [];
                end
            end

        end % apply

    end % methods

    methods (Static)
        function clearEventCache()
            % CLEAREVENTCACHE - clear the in-memory cache of pulse times
            %
            % ndi.time.syncrule.randomPulses.clearEventCache()
            %
            % Clears the pulse times that randomPulses has cached for each
            % epoch. Call this if the files underlying an epoch change during
            % a MATLAB session.
            %
            pulse_cache('clear');
        end % clearEventCache

        function [ch_type, ch_num] = parseChannel(ch_str)
            % PARSECHANNEL - split a channel string into a channel type and number
            %
            % [CH_TYPE, CH_NUM] = ndi.time.syncrule.randomPulses.parseChannel(CH_STR)
            %
            % Examples:
            %   'dep1'      -> 'dep', 1
            %   'mk2'       -> 'mk', 2
            %   'aep2_t1.5' -> 'aep_t1.5', 2
            %   'aep_t1.5'  -> 'aep_t1.5', NaN  (first logical channel)
            %
            [ch_type, ch_num] = parse_channel(ch_str);
        end % parseChannel
    end % methods (Static)
end % classdef

% Helper to parse channel
function [ch_type, ch_num] = parse_channel(ch_str)
    % e.g. 'dep1' -> 'dep', 1 ; 'aep2_t1.5' -> 'aep_t1.5', 2 ;
    % 'aep_t1.5' -> 'aep_t1.5', NaN (no number: first logical channel)
    tok = regexp(char(ch_str), '^([A-Za-z]+)(\d*)(_t[-+]?(?:\d+\.?\d*|\.\d+))?$', 'tokens', 'once');
    if isempty(tok)
        error('NDI:syncrule:randomPulses:invalidChannel', ...
            ['Invalid channel string ''' char(ch_str) '''. Expected a channel type ' ...
            'optionally followed by a channel number and a threshold ' ...
            '(e.g., ''dep1'', ''mk1'', ''aep2_t1.5'', ''aep_t1.5'').']);
    end
    suffix = '';
    if numel(tok) >= 3
        suffix = tok{3};
    end
    ch_type = [tok{1} suffix];
    if isempty(tok{2})
        ch_num = NaN;
    else
        ch_num = str2double(tok{2});
    end
end

function ch = first_logical_channel(daqsystem, epochnode)
    % FIRST_LOGICAL_CHANNEL - first channel of DAQSYSTEM in an epoch's probe map
    %
    % Returns the first channel number of the first epochprobemap entry of
    % EPOCHNODE whose devicestring names DAQSYSTEM. The probe map is taken from
    % EPOCHNODE.epochprobemap if present, otherwise from DAQSYSTEM's epoch
    % table.
    epm = [];
    if isfield(epochnode, 'epochprobemap')
        epm = epochnode.epochprobemap;
    end
    if isempty(epm)
        et = daqsystem.epochtable();
        idx = find(strcmp({et.epoch_id}, epochnode.epoch_id), 1);
        if ~isempty(idx) && isfield(et, 'epochprobemap')
            epm = et(idx).epochprobemap;
        end
    end
    for i = 1:numel(epm)
        if iscell(epm)
            entry = epm{i};
        else
            entry = epm(i);
        end
        devstr = char(entry.devicestring);
        colon = find(devstr == ':', 1);
        if isempty(colon) || ~strcmp(strtrim(devstr(1:colon-1)), char(daqsystem.name))
            continue;
        end
        ds = ndi.daq.daqsystemstring(devstr);
        if ~isempty(ds.channellist)
            ch = ds.channellist(1);
            return;
        end
    end
    error('NDI:syncrule:randomPulses:noLogicalChannel', ...
        ['Epoch ' char(epochnode.epoch_id) ' of ' char(daqsystem.name) ...
        ' has no epochprobemap entry naming ' char(daqsystem.name) ...
        ', so its first logical channel is not defined.']);
end

function files = epochnode_files(epochnode)
    % EPOCHNODE_FILES - the files underlying an epoch node, as a cell array
    files = {};
    if isfield(epochnode, 'underlying_epochs') && ~isempty(epochnode.underlying_epochs) ...
            && isfield(epochnode.underlying_epochs, 'underlying')
        u = epochnode.underlying_epochs(1).underlying;
        if iscell(u)
            files = u(:)';
        elseif ischar(u)
            files = {u};
        end
    end
end

function T = read_pulse_times(daqsystem, epochnode, ch_type, ch_num, ch_str)
    % READ_PULSE_TIMES - read event times for an epoch, using the cache
    files = epochnode_files(epochnode);
    key = strjoin({char(daqsystem.name), char(epochnode.epoch_id), char(ch_str), ...
        sprintf('%d', ch_num), strjoin(files, '|')}, '#');
    [found, T] = pulse_cache('get', key);
    if found
        return;
    end
    [ts, ~] = daqsystem.readevents({ch_type}, ch_num, epochnode.epoch_id, -Inf, Inf);
    if iscell(ts), ts = ts{1}; end
    T = double(ts(:));
    pulse_cache('set', key, T);
end

function [found, value] = pulse_cache(action, key, value)
    % PULSE_CACHE - in-memory cache of pulse times, keyed by string
    persistent cache
    if isempty(cache)
        cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
    end
    found = false;
    switch action
        case 'get'
            value = [];
            if isKey(cache, key)
                found = true;
                value = cache(key);
            end
        case 'set'
            cache(key) = value;
            found = true;
        case 'clear'
            cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            value = [];
    end
end
