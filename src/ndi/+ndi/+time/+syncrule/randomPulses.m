classdef randomPulses < ndi.time.syncrule
    % RANDOMPULSES - syncrule based on random pulse sequences on a shared channel
    %
    % This sync rule synchronizes two DAQ systems that recorded a shared random
    % (irregular) pulse sequence. Runs of consecutive inter-pulse intervals act
    % as fingerprints: a run seen by both DAQ systems identifies the same
    % pulses on both clocks, and a straight-line fit to the matched pulse
    % times gives the mapping (shift and scale, so clock drift is corrected).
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
    % READING IN CHUNKS: long recordings (hours, often on a network drive) are
    % not read whole. Each epoch is read in chunks of chunkDuration seconds
    % (default 600), and only as much as the match needs:
    %
    %   1. The shorter of the two epochs is the "probe". Its first chunk that
    %      has pulses is read (more chunks are added if it has fewer than 50
    %      pulses, e.g., when the pulse generator was switched on late).
    %   2. The other epoch is scanned chunk by chunk (two adjacent chunks at a
    %      time) for pulses that match the probe. A candidate match must line
    %      up at least 20 pulses and 90% of the probe pulses that fall within
    %      the scanned window, so chance matches are rejected. The scan stops
    %      at the first match. The two recordings may start or stop minutes
    %      apart, so if the probe's first chunk is not found, its last chunk
    %      with pulses and then a middle chunk are tried.
    %   3. To measure clock drift over the whole epoch, one more chunk is read
    %      near the far end of the overlap of the two epochs (the end farther
    %      from the probe chunk), together with the matching window of the
    %      other epoch, and the mapping is fit to the pulses of both ends.
    %
    % So a matching pair usually costs about two chunks of the probe epoch and
    % a few chunks of the other; a pair that does not match costs up to three
    % chunks of the probe and a scan of the other epoch.
    %
    % CACHING: the syncgraph applies a rule to every pair of epochs of the two
    % DAQ systems, in both directions. The pulse times of each chunk read, and
    % the result of each pair, are cached in memory for the rest of the MATLAB
    % session, so no chunk is read twice. Call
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
            % chunkDuration (600)          | Optional. Seconds of data read at a time (see
            %                              |   READING IN CHUNKS in the class help).
            %
            if nargin==0
                parameters = struct('daqsystem1_name','', 'daqsystem2_name','', ...
                    'daqsystem_ch1','', 'daqsystem_ch2','', ...
                    'epochclocktype','dev_local_time', ...
                    'errorOnFailure', true, 'chunkDuration', 600);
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
                if isfield(parameters, 'chunkDuration')
                    c = parameters.chunkDuration;
                    if ~isnumeric(c) || ~isscalar(c) || ~isfinite(c) || c <= 0
                        b = 0;
                        msg = 'chunkDuration must be a positive number of seconds.';
                        return;
                    end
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

                chunkDuration = 600;
                if isfield(p, 'chunkDuration') && ~isempty(p.chunkDuration)
                    chunkDuration = double(p.chunkDuration);
                end
                side1 = make_side(daqsystem_a, epochnode_1, type1, ch1, p.daqsystem_ch1, chunkDuration);
                side2 = make_side(daqsystem_b, epochnode_2, type2, ch2, p.daqsystem_ch2, chunkDuration);

                % 4. Compute Mapping (read in chunks; cached per pair)
                % t1 = shift + scale * t2
                [shift, scale] = cached_match(side1, side2);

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

function side = make_side(daqsystem, epochnode, ch_type, ch_num, ch_str, chunkDuration)
    % MAKE_SIDE - describe one epoch's sync channel for chunked reading
    files = epochnode_files(epochnode);
    side.daqsystem = daqsystem;
    side.epoch_id = char(epochnode.epoch_id);
    side.type = ch_type;
    side.ch = ch_num;
    side.chunk = chunkDuration;
    side.range = epoch_range(daqsystem, epochnode);
    if all(isfinite(side.range))
        side.nchunks = max(1, ceil((side.range(2) - side.range(1)) / chunkDuration));
    else
        side.nchunks = 1; % unknown extent: read the whole epoch at once
    end
    side.key = strjoin({char(daqsystem.name), side.epoch_id, char(ch_str), ...
        sprintf('%d', ch_num), strjoin(files, '|')}, '#');
end

function r = epoch_range(daqsystem, epochnode)
    % EPOCH_RANGE - [t0 t1] of an epoch in its epoch clock, or [-Inf Inf] if unknown
    r = [-Inf Inf];
    t = [];
    if isfield(epochnode, 't0_t1') && ~isempty(epochnode.t0_t1)
        t = epochnode.t0_t1;
    else
        try
            et = daqsystem.epochtable();
            idx = find(strcmp({et.epoch_id}, epochnode.epoch_id), 1);
            if ~isempty(idx) && isfield(et, 't0_t1')
                t = et(idx).t0_t1;
            end
        catch
            t = [];
        end
    end
    if iscell(t)
        if isempty(t), return; end
        t = t{1};
    end
    if isnumeric(t) && numel(t) == 2 && all(isfinite(t)) && t(2) > t(1)
        r = double(t(:)');
    end
end

function T = read_chunk(side, k)
    % READ_CHUNK - pulse times in chunk K of an epoch (cached)
    %
    % Chunk K covers [t0+(K-1)*C, t0+K*C) of the epoch (the last chunk runs to
    % the end of the epoch). A little extra is read before the chunk so that
    % an edge right at its start is detected.
    key = sprintf('%s#chunk%g#%d', side.key, side.chunk, k);
    [found, T] = pulse_cache('get', key);
    if found
        return;
    end
    if side.nchunks == 1 && ~all(isfinite(side.range))
        a = -Inf; b = Inf; r0 = -Inf; r1 = Inf;
    else
        pad = 0.05;
        a = side.range(1) + (k-1) * side.chunk;
        b = min(side.range(2), side.range(1) + k * side.chunk);
        r0 = max(side.range(1), a - pad);
        r1 = b;
        if k == side.nchunks
            b = Inf; % keep everything up to the end of the epoch
        end
    end
    [ts, ~] = side.daqsystem.readevents({side.type}, side.ch, side.epoch_id, r0, r1);
    if iscell(ts), ts = ts{1}; end
    ts = double(ts(:));
    T = sort(ts(ts >= a & ts < b));
    pulse_cache('set', key, T);
end

function T = read_window(side, x, y)
    % READ_WINDOW - pulse times of an epoch within [X, Y] (reads the chunks needed)
    if side.nchunks == 1
        k = 1;
    else
        k0 = floor((x - side.range(1)) / side.chunk) + 1;
        k1 = floor((y - side.range(1)) / side.chunk) + 1;
        k = max(1, k0):min(side.nchunks, k1);
    end
    T = zeros(0,1);
    for i = 1:numel(k)
        T = [T; read_chunk(side, k(i))]; %#ok<AGROW>
    end
    T = T(T >= x & T <= y);
end

function [shift, scale] = cached_match(side1, side2)
    % CACHED_MATCH - mapping t1 = shift + scale * t2 for a pair of epochs (cached)
    key = ['match#' side1.key '##' side2.key '#' sprintf('%g', side1.chunk)];
    [found, v] = pulse_cache('get', key);
    if found
        shift = v(1); scale = v(2);
        return;
    end
    [shift, scale] = chunked_match(side1, side2);
    pulse_cache('set', key, [shift scale]);
end

function [shift, scale] = chunked_match(side1, side2)
    % CHUNKED_MATCH - find t1 = shift + scale * t2, reading as little as possible
    shift = NaN; scale = NaN;
    opts = match_options();

    % the shorter epoch is the probe (P); the other is the target (T)
    d1 = diff(side1.range); d2 = diff(side2.range);
    if ~(d2 > d1) % side 2 is shorter or equal (or extents unknown)
        P = side2; Tg = side1; probeIsSide2 = true;
    else
        P = side1; Tg = side2; probeIsSide2 = false;
    end

    % 1-2. take a set of probe pulses and scan the target for them. The
    % first chunk with pulses is tried first; if the recordings started far
    % apart it may not overlap the target, so the last and then a middle
    % chunk are tried too.
    starts = [1 +1; P.nchunks -1; ceil(P.nchunks/2) +1];
    used = false(1, P.nchunks);
    ok = false;
    for si = 1:size(starts, 1)
        [Pset, kA, kB] = probe_set(P, starts(si,1), starts(si,2), opts);
        if numel(Pset) < opts.fSize + 2 || all(used(kA:kB))
            continue;
        end
        used(kA:kB) = true;
        [ok, a, b, pIn, tIn] = scan_target(Tg, Pset, opts);
        if ok
            break;
        end
    end
    if ~ok
        return;
    end

    % 3. refine with pulses near the far end of the overlap
    if P.nchunks > 1 && all(isfinite(P.range))
        loP = P.range(1); hiP = P.range(2);
        if all(isfinite(Tg.range))
            loP = max(loP, (Tg.range(1) - b) / a);
            hiP = min(hiP, (Tg.range(2) - b) / a);
        end
        dLo = Pset(1) - loP;
        dHi = hiP - Pset(end);
        kLo = max(1, floor((loP - P.range(1)) / P.chunk) + 1);
        kHi = min(P.nchunks, floor((hiP - P.range(1)) / P.chunk) + 1);
        if dHi >= dLo
            farChunks = kHi:-1:(kB+1);   % from the end of the overlap inward
        else
            farChunks = kLo:(kA-1);      % from the start of the overlap inward
        end
        if max(dLo, dHi) < P.chunk
            farChunks = [];              % the probe already spans the overlap
        end
        for kf = farChunks
            Pfar = read_chunk(P, kf);
            Pfar = Pfar(Pfar >= loP & Pfar <= hiP);
            if numel(Pfar) < opts.fSize + 2
                continue;
            end
            dist = max(abs(Pfar(end) - Pset(1)), abs(Pset(end) - Pfar(1)));
            margin = 1 + 2e-4 * dist;
            Tfar = read_window(Tg, a*Pfar(1) + b - margin, a*Pfar(end) + b + margin);
            if numel(Tfar) < opts.fSize + 2
                continue;
            end
            [okFar, ~, ~, pInFar, tInFar] = match_trains(Tfar, Pfar, opts);
            if ~okFar
                continue;
            end
            pAll = [pIn; pInFar];
            tAll = [tIn; tInFar];
            c = polyfit(pAll, tAll, 1);
            if all(abs(polyval(c, pAll) - tAll) < opts.matchTolerance)
                a = c(1); b = c(2);
            end
            break;
        end
    end

    % t_T = a * t_P + b  ->  t1 = shift + scale * t2
    if probeIsSide2
        scale = a; shift = b;
    else
        scale = 1 / a; shift = -b / a;
    end
end

function [Pset, kA, kB] = probe_set(P, k0, direction, opts)
    % PROBE_SET - probe pulses starting at chunk K0
    %
    % Moves from chunk K0 in DIRECTION (+1 or -1) to the first chunk with
    % pulses, then adds chunks in the same direction until there are at least
    % opts.minProbePulses pulses. KA:KB are the chunks used.
    Pset = zeros(0,1);
    kA = k0; kB = k0;
    k = k0;
    started = false;
    while k >= 1 && k <= P.nchunks
        c = read_chunk(P, k);
        if ~started && isempty(c)
            k = k + direction;   % skip chunks without pulses
            continue;
        end
        if ~started
            started = true;
            kA = k; kB = k;
        end
        Pset = [Pset; c]; %#ok<AGROW>
        kA = min(kA, k); kB = max(kB, k);
        if numel(Pset) >= opts.minProbePulses
            break;
        end
        k = k + direction;
    end
    Pset = sort(Pset);
end

function [ok, a, b, pIn, tIn] = scan_target(Tg, Pset, opts)
    % SCAN_TARGET - look for PSET in the target, two adjacent chunks at a time
    ok = false; a = NaN; b = NaN; pIn = []; tIn = [];
    prevChunk = zeros(0,1);
    for j = 1:Tg.nchunks
        thisChunk = read_chunk(Tg, j);
        Twin = [prevChunk; thisChunk];
        prevChunk = thisChunk;
        if numel(Twin) < opts.fSize + 2
            continue;
        end
        [ok, a, b, pIn, tIn] = match_trains(Twin, Pset, opts);
        if ok
            return;
        end
    end
end

function opts = match_options()
    opts.fSize = 4;               % intervals per fingerprint
    opts.hashTolerance = 0.002;   % s, interval quantization for fingerprints
    opts.matchTolerance = 0.005;  % s, max residual of a matched pulse
    opts.minProbePulses = 50;
    opts.minMatches = 20;
    opts.minFraction = 0.9;
    opts.maxSeeds = 50;
    opts.maxScaleError = 0.01;    % clocks must agree to within 1%
end

function [ok, a, b, pIn, tIn] = match_trains(T, P, opts)
    % MATCH_TRAINS - find T = a*P + b from matching interval fingerprints
    %
    % Returns ok = true only for a match that lines up at least
    % opts.minMatches pulses and opts.minFraction of the P pulses that fall
    % within the span of T. pIn/tIn are the matched pulse pairs.
    ok = false; a = NaN; b = NaN; pIn = []; tIn = [];
    T = unique(T(:)); P = unique(P(:));
    if numel(T) < opts.fSize + 2 || numel(P) < opts.fSize + 2
        return;
    end
    kT = fingerprint_keys(T, opts);
    kP = fingerprint_keys(P, opts);
    [tf, loc] = ismember(kP, kT);
    seedsP = find(tf);
    seedsT = loc(tf);
    if numel(seedsP) > opts.maxSeeds
        pick = unique(round(linspace(1, numel(seedsP), opts.maxSeeds)));
        seedsP = seedsP(pick);
        seedsT = seedsT(pick);
    end
    for s = 1:numel(seedsP)
        [ok, a, b, pIn, tIn] = grow_fit(T, P, seedsT(s), seedsP(s), opts);
        if ok
            return;
        end
    end
end

function keys = fingerprint_keys(t, opts)
    % FINGERPRINT_KEYS - one numeric key per run of opts.fSize quantized intervals
    B = 4096; % 4 intervals of 12 bits each fit exactly in a double
    q = min(round(diff(t) / opts.hashTolerance), B - 1);
    n = numel(q) - opts.fSize + 1;
    keys = zeros(max(n,0), 1);
    for i = 1:opts.fSize
        keys = keys + q(i:i+n-1) * B^(i-1);
    end
end

function [ok, a, b, pIn, tIn] = grow_fit(T, P, iT, iP, opts)
    % GROW_FIT - grow a fingerprint seed into a fit over all of P, then verify
    ok = false; pIn = []; tIn = [];
    f = opts.fSize;
    c = polyfit(P(iP:iP+f), T(iT:iT+f), 1);
    a = c(1); b = c(2);
    if abs(a - 1) > opts.maxScaleError
        return;
    end
    pSeed = P(iP);
    span = max(P(end) - pSeed, pSeed - P(1));
    W = 5;
    while true
        sel = abs(P - pSeed) <= W;
        Ps = P(sel);
        [res, j] = nearest_residual(T, a*Ps + b);
        in = abs(res) < opts.matchTolerance;
        if nnz(in) < f + 1
            return;
        end
        c = polyfit(Ps(in), T(j(in)), 1);
        a = c(1); b = c(2);
        if abs(a - 1) > opts.maxScaleError
            return;
        end
        if W >= span
            break;
        end
        W = 2 * W;
    end
    % verify over the part of P that falls within the span of T
    pred = a*P + b;
    within = pred >= T(1) - opts.matchTolerance & pred <= T(end) + opts.matchTolerance;
    Pw = P(within);
    [res, j] = nearest_residual(T, a*Pw + b);
    in = abs(res) < opts.matchTolerance;
    nIn = nnz(in);
    if nIn >= opts.minMatches && nIn >= opts.minFraction * numel(Pw)
        ok = true;
        pIn = Pw(in);
        tIn = T(j(in));
    end
end

function [res, j] = nearest_residual(T, x)
    % NEAREST_RESIDUAL - residual from each X to the nearest pulse in sorted T
    j = interp1(T, (1:numel(T))', x, 'nearest', 'extrap');
    j = min(max(round(j), 1), numel(T));
    res = x - T(j);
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
