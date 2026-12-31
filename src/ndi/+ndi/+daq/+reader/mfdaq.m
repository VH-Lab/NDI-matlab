% NDI.DAQ.READER.MFDAQ - Multifunction DAQ reader class
%
% The ndi.daq.reader.mfdaq object class.
%
% This object allows one to address multifunction data acquisition systems that
% sample a variety of data types potentially simultaneously.
%
% The channel types that are supported are the following:
% Channel type (string):      | Description
% -------------------------------------------------------------
% 'analog_in'   or 'ai'       | Analog input
% 'analog_out'  or 'ao'       | Analog output
% 'digital_in'  or 'di'       | Digital input
% 'digital_out' or 'do'       | Digital output
% 'time'        or 't'        | Time
% 'auxiliary_in','aux' or 'ax'| Auxiliary channels
% 'event', or 'e'             | Event trigger (returns times of event trigger activation)
% 'mark', or 'mk'             | Mark channel (contains int16 value at specified times)
% 'text', or 'tx'             | Text mark channel (contains character string at specified time)
%
%
% See also: ndi.daq.reader.mfdaq/ndi.daq.reader.mfdaq
%

classdef mfdaq < ndi.daq.reader
    properties (GetAccess=public,SetAccess=protected)
    end
    properties (Access=private) % potential private variables
    end

    methods
        function obj = mfdaq(varargin)
            % ndi.daq.reader.mfdaq - Create a new multifunction DAQ object
            %
            %  D = ndi.daq.reader.mfdaq()
            %
            %  Creates a new ndi.daq.reader.mfdaq object.
            %  This is an abstract class that is overridden by specific devices.
            obj = obj@ndi.daq.reader(varargin{:});
        end % ndi.daq.reader.mfdaq

        % functions that override ndi.epoch.epochset

        function ec = epochclock(ndi_daqreader_mfdaq_obj, epochfiles)
            % EPOCHCLOCK - return the ndi.time.clocktype objects for an epoch
            %
            % EC = EPOCHCLOCK(NDI_DAQREADER_MFDAQ_OBJ, EPOCHFILES)
            %
            % Return the clock types available for this epoch as a cell array
            % of ndi.time.clocktype objects (or sub-class members).
            %
            % For the generic ndi.daq.reader.mfdaq, this returns a single clock
            % type 'dev_local'time';
            %
            % See also: ndi.time.clocktype
            %
            ec = {ndi.time.clocktype('dev_local_time')};
        end % epochclock

        function t0t1 = t0_t1(ndi_epochset_obj, epochfiles)
            % T0_T1 - return the t0_t1 (beginning and end) epoch times for an epoch
            %
            % T0T1 = T0_T1(NDI_EPOCHSET_OBJ, EPOCHFILES)
            %
            % Return the beginning (t0) and end (t1) times of the epoch defined by EPOCHFILES.
            %
            % The abstract class always returns {[NaN NaN]}.
            %
            % See also: ndi.time.clocktype, EPOCHCLOCK
            %
            t0t1 = {[NaN NaN]};
        end % t0t1

        % 012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789 - 80 characters for documentation

        function channels = getchannelsepoch(ndi_daqreader_mfdaq_obj, epochfiles)
            % GETCHANNELSEPOCH - List the channels that were sampled for this epoch
            %
            %  CHANNELS = GETCHANNELSEPOCH(NDI_DAQREADER_MFDAQ_OBJ, EPOCHFILES)
            %
            %  Returns the channel list of acquired channels in these EPOCHFILES
            %
            %  The channels are of different types. In the below,
            %  'n' is replaced with the channel number.
            %  Type       | Description
            %  ------------------------------------------------------
            %  ain        | Analog input (e.g., ai1 is the first input channel)
            %  din        | Digital input (e.g., di1 is the first input channel)
            %  t          | Time - a time channel
            %  axn        | Auxiliary inputs
            %
            % CHANNELS is a structure list of all channels with fields:
            % -------------------------------------------------------
            % 'name'             | The name of the channel (e.g., 'ai1')
            % 'type'             | The type of data stored in the channel
            %                    |    (e.g., 'analog_input', 'digital_input', 'image', 'timestamp')
            % 'time_channel'     | The number of the time channel that contains the time information
            %                    |    for the channel. Can be NaN when not applicable.
            %
            channels = struct('name',[],'type',[],'time_channel',[]);
            channels = channels([]);
        end % getchannelsepoch

        % 012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789 - 80 characters for documentation

        function [channels,fullchannelinfo] = getchannelsepoch_ingested(ndi_daqreader_mfdaq_obj, epochfiles, S)
            % GETCHANNELSEPOCH_INGESTED - List the channels that were sampled for this epoch
            %
            %  CHANNELS = GETCHANNELSEPOCH_INGESTED(NDI_DAQREADER_MFDAQ_OBJ, EPOCHFILES, S)
            %
            %  Returns the channel list of acquired channels in these EPOCHFILES
            %
            %  The channels are of different types. In the below,
            %  'n' is replaced with the channel number.
            %  Type       | Description
            %  ------------------------------------------------------
            %  ain        | Analog input (e.g., ai1 is the first input channel)
            %  din        | Digital input (e.g., di1 is the first input channel)
            %  t          | Time - a time channel
            %  axn        | Auxiliary inputs
            %
            % CHANNELS is a structure list of all channels with fields:
            % -------------------------------------------------------
            % 'name'             | The name of the channel (e.g., 'ai1')
            % 'type'             | The type of data stored in the channel
            %                    |    (e.g., 'analog_input', 'digital_input', 'image', 'timestamp')
            % 'time_channel'     | The number of the time channel that contains the time information
            %                    |    for the channel. Can be NaN when not applicable.
            %
            % The channel list is the v1 document's channel_list.bin or, in a
            % v2 database, the epoch's v2 data bodies (INGESTEDCHANNELINFORMATION).
            %
            fullchannelinfo = ndi_daqreader_mfdaq_obj.ingestedchannelinformation(epochfiles,S);
            to_remove = setdiff(fieldnames(fullchannelinfo),{'name','type','time_channel'});
            channels = rmfield(fullchannelinfo,to_remove);
        end % getchannelsepoch_ingested

        function fullchannelinfo = ingestedchannelinformation(ndi_daqreader_mfdaq_obj, epochfiles, S)
            % INGESTEDCHANNELINFORMATION - the full channel list of an ingested epoch
            %
            % FULLCHANNELINFO = INGESTEDCHANNELINFORMATION(NDI_DAQREADER_MFDAQ_OBJ, EPOCHFILES, S)
            %
            % Returns the channel_information of the ndi.file.type.mfdaq_epoch_channel
            % the ingest wrote for the ingested epoch EPOCHFILES (name, type,
            % time_channel, sample_rate, offset, scale, number, group, dataclass).
            %
            % It is read from the `channel_list.bin` file of the epoch's v1
            % `daqreader_mfdaq_epochdata_ingested` document or, in a v2 database,
            % from its v2 data bodies: the `channel_list.bin` body when migration
            % kept it, otherwise the channel groups' covariates
            % (ndi.vintage.ingestedArchive; Decided by Jess Haley, 2026-11-01
            % [ingested archives are sampled bodies]).
            %
            A = ndi_daqreader_mfdaq_obj.getingestedarchive(epochfiles,S);
            if strcmp(A.vintage,'v2')
                fullchannelinfo = A.channels;
                return;
            end
            tname = ndi.database.fun.copydocfile2temp(A.doc,S,'channel_list.bin','');
            mfdaq_epoch_channel_obj = ndi.file.type.mfdaq_epoch_channel(tname);
            delete(tname);
            fullchannelinfo = mfdaq_epoch_channel_obj.channel_information;
        end % ingestedchannelinformation

        function t = evenlyspacedtime_ingested(ndi_daqreader_mfdaq_obj, epochfiles, S, fullchannelinfo, group, seg, samples_segment, nsamples)
            % EVENLYSPACEDTIME_INGESTED - one segment of an evenly spaced ingested time group
            %
            % T = EVENLYSPACEDTIME_INGESTED(NDI_DAQREADER_MFDAQ_OBJ, EPOCHFILES, S, ...
            %    FULLCHANNELINFO, GROUP, SEG, SAMPLES_SEGMENT, NSAMPLES)
            %
            % Returns segment SEG (of SAMPLES_SEGMENT samples each, NSAMPLES in
            % the epoch) of the time channels of group GROUP, one column per
            % time channel of that group in FULLCHANNELINFO, as the v1 ingest
            % stored it in `ti_group<GROUP>_seg.nbf_<SEG>`: sample s is
            % t0 + (s-1)/rate, t0 the epoch's start (T0_T1_INGESTED) and rate
            % the channel's sample rate.
            %
            % Decided by Jess Haley, 2026-11-01 [evenly spaced time is a
            % covariate]: "when an epoch's time channel is evenly spaced, NDI
            % V2's ingest stores no body for it"; migration removes such a body
            % only when every sample is t0 + (k-1)/rate to a millionth of a
            % sample (ndi.migrate.internal.ingestedArchiveBodies), so this is
            % the series it removed, to that tolerance.
            %
            rows = find(strcmp({fullchannelinfo.type},'time') & [fullchannelinfo.group]==group);
            if isempty(rows)
                error(['No time channel in group ' int2str(group) '.']);
            end
            t0t1 = ndi_daqreader_mfdaq_obj.t0_t1_ingested(epochfiles, S);
            t0 = t0t1{1}(1);
            first = (seg-1)*samples_segment + 1;
            last = min(seg*samples_segment, nsamples);
            s = (first:last)';
            t = zeros(numel(s), numel(rows));
            for r = 1:numel(rows)
                t(:,r) = t0 + (s-1)/double(fullchannelinfo(rows(r)).sample_rate);
            end
        end % evenlyspacedtime_ingested

        function data = readchannels_epochsamples(ndi_daqreader_mfdaq_obj, channeltype, channel, epochfiles, s0, s1)
            %  READCHANNELS_EPOCHSAMPLES - read the data based on specified channels
            %
            %  DATA = READCHANNELS_EPOCHSAMPLES(NDI_DAQREADER_MFDAQ_OBJ, CHANNELTYPE, CHANNEL, ...
            %    EPOCHFILES, S0, S1)
            %
            %  CHANNELTYPE is the type of channel to read. It can either be a single string or a cell
            %    array with one entry per channel.
            %
            %  CHANNEL is a vector of the channel numbers to read, beginning from 1
            %
            %  EPOCHFILES is the set of epochfiles to read from
            %
            %  S0 is the sample where reading should start, and S1 is sample where reading should end.
            %
            %  DATA will have one column per channel.
            %
            data = []; % abstract class
        end % readchannels_epochsamples()

        function data = readchannels_epochsamples_ingested(ndi_daqreader_mfdaq_obj, channeltype, channel, epochfiles, s0, s1, S)
            %  READCHANNELS_EPOCHSAMPLES_INGESTED - read the data based on specified channels
            %
            %  DATA = READCHANNELS_EPOCHSAMPLES_INGESTED(NDI_DAQREADER_MFDAQ_OBJ, CHANNELTYPE, ...
            %    CHANNEL, EPOCHFILES, S0, S1, S)
            %
            %  CHANNELTYPE is the type of channel to read
            %
            %  CHANNEL is a vector of the channel numbers to read, beginning from 1
            %
            %  EPOCHFILES is the set of epochfiles to read from
            %
            %  S0 is the sample where reading should start, and S1 is sample where reading should end.
            %
            %  DATA will have one column per channel.
            %

            %  The ingested data are read from the epoch's v1
            %  `daqreader_mfdaq_epochdata_ingested` document or, in a v2
            %  database, from its v2 data bodies (GETINGESTEDARCHIVE; Decided
            %  by Jess Haley, 2026-10-29 [V2 ingest is one sampled body per
            %  channel group]). A v2 channel group's segment length is its
            %  body's time `chunk` ([segment length is the time chunk]) and
            %  its sample count the body's time `n`. An evenly spaced time
            %  channel has no body of its own ([evenly spaced time is a
            %  covariate]): its samples are t0 + (s-1)/rate, t0 the epoch's
            %  start on its clock (T0_T1_INGESTED; [clock only on the time
            %  reference]). One that is not evenly spaced is the sampled
            %  body of the `time` value the channel groups key to ([uneven
            %  time is a keyed time value]): its samples are seconds from
            %  the epoch's start, so t0 is added.
            %

            mylog = ndi.common.getLogger();
            A = ndi_daqreader_mfdaq_obj.getingestedarchive(epochfiles,S);
            isV2 = strcmp(A.vintage,'v2');
            if ~isV2
                d = A.doc;
            end

            if ~iscell(channeltype)
                channeltype = repmat({channeltype},numel(channel),1);
            end
            channeltype = ndi.daq.reader.mfdaq.standardize_channel_types(channeltype);

            ch_unique = unique(channeltype);

            if numel(ch_unique)~=1
                error(['Only one type of channel may be read per function call at present.']);
            end

            [sr,offset,scale] = ndi_daqreader_mfdaq_obj.samplerate_ingested(epochfiles, channeltype, channel, S);

            sr_unique = unique(sr);
            if numel(sr_unique)~=1
                error(['Do not know how to handle different sampling rates across channels in one function call.']);
            end

            sr = sr_unique;

            switch(ch_unique{1})
                case {'analog_in','analog_out','auxiliary_in','auxiliary_out'}
                    use_ephys = 1;
                    use_time = 0;
                case {'digital_in','digital_out'}
                    use_ephys = 0;
                    use_time = 0;
                case {'time'}
                    use_time = 1;
                    use_ephys = 0;
                otherwise
                    error(['Unknown channel type ' ch_unique{1} '. Use readevents for events, markers, text markers, etc.']);
            end
            [mytypes,myabbrev] = ndi.daq.reader.mfdaq.channel_types();
            ind = find(strcmp(ch_unique{1},mytypes));
            prefix = myabbrev{ind};
            if strcmp(ch_unique{1},'time')
                prefix = 'ti';
            end

            % identify the groups to which the requested channels belong
            [dummy,fullchannelinfo] = ndi_daqreader_mfdaq_obj.getchannelsepoch_ingested(epochfiles,S);

            [groups,channel_indexes_in_groups,channel_indexes_in_output] = ...
                ndi.file.type.mfdaq_epoch_channel.channelgroupdecoding(fullchannelinfo,ch_unique{1},channel);

            % the epoch's extent in samples, and the segment length
            series1 = [prefix '_group' int2str(groups(1)) '_seg.nbf_#'];
            if isV2 && isKey(A.bodies, series1) && ~isempty(A.bodies(series1).n)
                absolute_beginning = 1;
                absolute_end = A.bodies(series1).n;
            else
                t0_t1 = ndi_daqreader_mfdaq_obj.t0_t1_ingested(epochfiles,S);
                abs_s = ndi_daqreader_mfdaq_obj.epochtimes2samples_ingested(channeltype, channel, epochfiles, t0_t1{1}(:), S);
                absolute_beginning = abs_s(1);
                absolute_end = abs_s(2);
            end
            if ~isV2
                switch(ch_unique{1})
                    case {'digital_in','digital_out'}
                        samples_segment = d.document_properties.daqreader_mfdaq_epochdata_ingested.parameters.sample_digital_segment;
                    otherwise
                        samples_segment = d.document_properties.daqreader_mfdaq_epochdata_ingested.parameters.sample_analog_segment;
                end
            else
                samples_segment = ndi.vintage.ingestedSegmentLength(S, A, series1, absolute_end);
            end

            % A caller who passes s0 > s1 has inverted the endpoints;
            % that is a coding error, not a request. Check before the
            % clamp so a real inversion is not silently absorbed by
            % clipping one endpoint into the other.
            if s0 > s1
                error(['sample number s0 must be less than or equal to s1.']);
            end

            % Clamp the requested window to what the epoch actually has.
            % -Inf and any finite value before the epoch mean "start at
            % the first sample"; +Inf and any finite value past the epoch
            % mean "end at the last sample". A window that lies entirely
            % outside [t0,t1] returns an empty slice -- read past the
            % edge, get nothing there. The ingested reader addresses
            % concrete _seg.nbf_N files, so it cannot pass an
            % out-of-range sample number through to disk the way the
            % local readers can; the clamp is what keeps a
            % filter-warm-up read like pyraview's (which asks for
            % t = t0 - excess on the first chunk) from asking for a
            % _seg.nbf_0 that no writer has ever produced.
            s0 = max(s0, absolute_beginning);
            s1 = min(s1, absolute_end);
            if s0 > s1
                data = zeros(0, numel(channel));
                return;
            end

            using_absolute_end = (s1 == absolute_end);

            % identify the segments in which the requested samples belong
            data = NaN(s1-s0+1,numel(channel));

            SEG_start = ceil(s0/samples_segment);
            SEG_stop = ceil(s1/samples_segment);

            count = 0;
            for seg = SEG_start : SEG_stop
                s0_ = 1;
                if seg==SEG_start
                    s0_ = mod(s0,samples_segment);
                    if s0_ == 0 % it's the last sample),
                        s0_ = samples_segment;
                    end
                end
                s1_ = samples_segment;
                if seg==SEG_stop
                    s1_ = mod(s1,samples_segment);
                    if s1_ == 0 % it's the last sample),
                        s1_ = samples_segment;
                    end
                end

                samples_here = s0_:s1_;

                for g = 1:numel(groups)
                    fname = [prefix '_group' int2str(groups(g)) '_seg.nbf_' int2str(seg)];
                    series = [prefix '_group' int2str(groups(g)) '_seg.nbf_#'];
                    if isV2 && use_time && ~isKey(A.bodies, series)
                        % an evenly spaced time channel: no body of its own
                        data_here = ndi_daqreader_mfdaq_obj.evenlyspacedtime_ingested(...
                            epochfiles, S, fullchannelinfo, groups(g), seg, samples_segment, absolute_end);
                    elseif isV2 && use_time && strcmp(A.bodies(series).kind, 'split_time')
                        % a time group of several time channels, split one
                        % time value per time channel ([time group with
                        % several time channels split], Jess Haley,
                        % 2026-11-19): the v1 segment rebuilt from their
                        % bodies, one column each, seconds from the epoch's
                        % start, read on the epoch's clock as v1 did
                        data_here = ndi.vintage.ingestedSplitTime(S, A, fname);
                        t0t1 = ndi_daqreader_mfdaq_obj.t0_t1_ingested(epochfiles, S);
                        data_here = t0t1{1}(1) + data_here;
                    else
                        if isV2
                            [tname,tname_without_extension] = ndi.vintage.ingestedArchiveFile(S,A,fname,'.nbf.tgz');
                        else
                            [tname,tname_without_extension] = ndi.database.fun.copydocfile2temp(d,S,fname,'.nbf.tgz');
                        end
                        if use_ephys
                            data_here = ndi.compress.expand_ephys(tname_without_extension);
                        elseif ~use_time
                            data_here = ndi.compress.expand_digital(tname_without_extension);
                        else
                            data_here = ndi.compress.expand_time(tname_without_extension);
                            if isV2 && strcmp(A.bodies(series).kind, 'sampled_body')
                                % an unevenly spaced time channel, the body
                                % of the time value the groups key to
                                % ([uneven time is a keyed time value]):
                                % seconds from the epoch's start ([clock
                                % only on the time reference]), read on
                                % the epoch's clock as v1 did
                                t0t1 = ndi_daqreader_mfdaq_obj.t0_t1_ingested(epochfiles, S);
                                data_here = t0t1{1}(1) + data_here;
                            end
                        end
                        delete(tname);
                    end

                    if using_absolute_end&seg==SEG_stop
                        % we should read from 1 ... s1_ and get at least s1_ samples.
                        if size(data_here,1)==s1_-1 % if we are short 1 sample at the bitter end, it's okay
                            s1_ = s1_ - 1; % drop the last sample
                            samples_here(end) = []; % drop the last sample
                            data(end,:) = []; % drop the last sample
                            mylog.msg('debug',5,['ndi.daq.reader.mfdaq.readchannels_epochsamples_ingested dropping a sample; can happen if reading from a channel that is sampled at a different rate than the rate that determines the time...']);
                        elseif size(data_here,1)<s1_-1 % if we are more than 1 sample short, complain
                            error(['I''m confused; data does not have the size I expect']);
                        end
                    end
                    data((1+count):(count+numel(samples_here)),channel_indexes_in_output{g}) = ...
                        data_here(s0_:s1_,channel_indexes_in_groups{g});
                end
                count = count + numel(samples_here);
            end
            data = ndi.compress.underlying2scaled(data,[offset scale]);

        end % readchannels_epochsamples_ingested()

        function [timestamps, data] = readevents_epochsamples(ndi_daqreader_mfdaq_obj, channeltype, channel, epochfiles, t0, t1)
            %  READEVENTS_EPOCHSAMPLES - read events, markers, and digital events of specified channels for a specified epoch
            %
            %  [TIMESTAMPS, DATA] = READEVENTS_EPOCHSAMPLES(NDR_READER_OBJ, CHANNELTYPE, CHANNEL, ...
            %     EPOCHFILES, T0, T1)
            %
            %  Returns TIMESTAMPS and DATA corresponding to event or marker channels. If the number
            %  of CHANNEL entries is 1, then TIMESTAMPS is a column vector of type double, and DATA is
            %  also a column of a type that depends on the type of event that is read.  If the number
            %  of CHANNEL entries is more than 1, then TIMESTAMPS and DATA are both columns of cell
            %  arrays, with 1 column per channel.
            %
            %  CHANNELTYPE is a cell array of strings, describing the type of each channel to read:
            %      'event'  - TIMESTAMPS mark the occurrence of each event; DATA is a logical 1 for
            %                    each timestamp
            %      'marker' - TIMESTAMPS mark the occurrence of each event; each row of DATA is the
            %                    data associated with the marker (type double)
            %      'text'   - TIMESTAMPS mark the occurrence of each event; DATA is a cell array of
            %                    character arrays, 1 per event
            %      'dep'    - Create events from a digital channel with positive transitions.
            %                    TIMESTAMPS mark the occurrence of each event and DATA entries are 1
            %      'dimp'   - Create events from a digital channel by finding impulses that exhibit
            %                    positive then negative transitions. TIMESTAMPS mark the occurrence
            %                    of each event, and DATA indicates whether the event is a positive
            %                    transition (1) or negative (-1) transition.
            %      'den'    - Create events from a digital channel with negative transitions.
            %                    TIMESTAMPS mark the occurrence of each event and DATA entries are -1.
            %      'dimn'   - Create events from a digital channel by finding impulses that exhibit
            %                    negative then positive transitions. TIMESTAMPS mark the occurrence of
            %                    each event, and DATA indicates whether the event is a negative
            %                    transition (1) or a positive transition (-1).
            %      'aep'    - Create events from an analog channel with positive (upward) threshold crossings.
            %      'aep_tX' - Same as 'aep' but with threshold X (e.g., 'aep_t2.5'). Default threshold is 0.
            %      'aen'    - Create events from an analog channel with negative (downward) threshold crossings.
            %      'aen_tX' - Same as 'aen' but with threshold X. Default threshold is 0.
            %      'aimp'   - Create events from an analog channel by finding pulses that cross above then
            %                    below the threshold. DATA indicates crossing direction (1 or -1).
            %      'aimp_tX'- Same as 'aimp' but with threshold X. Default threshold is 0.
            %      'aimn'   - Create events from an analog channel by finding pulses that cross below then
            %                    above the threshold. DATA indicates crossing direction (1 or -1).
            %      'aimn_tX'- Same as 'aimn' but with threshold X. Default threshold is 0.
            %
            %  CHANNEL is a vector with the identity(ies) of the channel(s) to be read.
            %
            %  EPOCHSFILES is a cell array of full path file names
            %
            if ~isempty(intersect(channeltype,{'dep','den','dimp','dimn'}))
                timestamps = {};
                data = {};
                for i=1:numel(channel)
                    % optimization speed opportunity
                    sd = ndi_daqreader_mfdaq_obj.epochtimes2samples({'di'}, channel(i), epochfiles, [t0 t1]);
                    s0d = sd(1);
                    s1d = sd(2);
                    data_here = ndi_daqreader_mfdaq_obj.readchannels_epochsamples(repmat({'di'},1,numel(channel(i))),channel(i),epochfiles,s0d,s1d);
                    time_here = ndi_daqreader_mfdaq_obj.readchannels_epochsamples(repmat({'time'},1,numel(channel(i))),channel(i),epochfiles,s0d,s1d);
                    if any(strcmp(channeltype{i},{'dep','dimp'})) % look for 0 to 1 transitions
                        transitions_on_samples = 1 + find( (data_here(1:end-1)==0) & (data_here(2:end) == 1));
                        if strcmp(channeltype{i},'dimp')
                            transitions_off_samples = 1+ find( (data_here(1:end-1)==1) & (data_here(2:end) == 0));
                        else
                            transitions_off_samples = [];
                        end
                    elseif any(strcmp(channeltype{i},{'den','dimn'})) % look for 1 to 0 transitions
                        transitions_on_samples = 1 + find( (data_here(1:end-1)==1) & (data_here(2:end) == 0));
                        if strcmp(channeltype{i},'dimn')
                            transitions_off_samples = 1+ find( (data_here(1:end-1)==0) & (data_here(2:end) == 1));
                        else
                            transitions_off_samples = [];
                        end
                    end
                    timestamps{i} = [ndr.data.colvec(time_here(transitions_on_samples)); ndr.data.colvec(time_here(transitions_off_samples)) ];
                    data{i} = [ones(numel(transitions_on_samples),1); -ones(numel(transitions_off_samples),1) ];
                    if ~isempty(transitions_off_samples)
                        [dummy,order] = sort(timestamps{i}(:,1));
                        timestamps{i} = timestamps{i}(order,:);
                        data{i} = data{i}(order,:); % sort by on/off
                    end
                end

                if numel(channel)==1
                    timestamps = timestamps{1};
                    data = data{1};
                end
            elseif ndi.daq.reader.mfdaq.is_analog_event_type(channeltype)
                [~, base_types, thresholds] = ndi.daq.reader.mfdaq.is_analog_event_type(channeltype);
                timestamps = {};
                data = {};
                for i=1:numel(channel)
                    sd = ndi_daqreader_mfdaq_obj.epochtimes2samples({'ai'}, channel(i), epochfiles, [t0 t1]);
                    s0d = sd(1);
                    s1d = sd(2);
                    data_here = ndi_daqreader_mfdaq_obj.readchannels_epochsamples(repmat({'ai'},1,numel(channel(i))),channel(i),epochfiles,s0d,s1d);
                    time_here = ndi_daqreader_mfdaq_obj.readchannels_epochsamples(repmat({'time'},1,numel(channel(i))),channel(i),epochfiles,s0d,s1d);
                    thresh = thresholds(i);
                    below = data_here(1:end-1) < thresh;
                    above = data_here(2:end) >= thresh;
                    if any(strcmp(base_types{i},{'aep','aimp'})) % look for below-to-above threshold crossings
                        transitions_on_samples = 1 + find(below & above);
                        if strcmp(base_types{i},'aimp')
                            transitions_off_samples = 1 + find(~below & ~above);
                        else
                            transitions_off_samples = [];
                        end
                    elseif any(strcmp(base_types{i},{'aen','aimn'})) % look for above-to-below threshold crossings
                        transitions_on_samples = 1 + find(~below & ~above);
                        if strcmp(base_types{i},'aimn')
                            transitions_off_samples = 1 + find(below & above);
                        else
                            transitions_off_samples = [];
                        end
                    end
                    if any(strcmp(base_types{i},{'aep','aimp'}))
                        on_sign = 1; off_sign = -1;
                    else
                        on_sign = -1; off_sign = 1;
                    end
                    timestamps{i} = [ndr.data.colvec(time_here(transitions_on_samples)); ndr.data.colvec(time_here(transitions_off_samples)) ];
                    data{i} = [on_sign*ones(numel(transitions_on_samples),1); off_sign*ones(numel(transitions_off_samples),1) ];
                    if ~isempty(transitions_off_samples)
                        [dummy,order] = sort(timestamps{i}(:,1));
                        timestamps{i} = timestamps{i}(order,:);
                        data{i} = data{i}(order,:); % sort by on/off
                    end
                end

                if numel(channel)==1
                    timestamps = timestamps{1};
                    data = data{1};
                end
            else
                % if the user doesn't want a derived channel, we need to read it from the file natively (using the class's reader function)
                [timestamps, data] = ndi_daqreader_mfdaq_obj.readevents_epochsamples_native(channeltype, ...
                    channel, epochfiles, t0, t1); % abstract class
            end

        end % readevents_epochsamples

        function [timestamps, data] = readevents_epochsamples_ingested(ndi_daqreader_mfdaq_obj, channeltype, channel, epochfiles, t0, t1, S)
            %  READEVENTS_EPOCHSAMPLES_INGESTED - read events, markers, and digital events of specified channels for a specified epoch
            %
            %  [TIMESTAMPS, DATA] = READEVENTS_EPOCHSAMPLES_INGESTED(NDR_READER_OBJ, CHANNELTYPE, ...
            %     CHANNEL, EPOCHFILES, T0, T1)
            %
            %  Returns TIMESTAMPS and DATA corresponding to event or marker channels. If the number
            %  of CHANNEL entries is 1, then TIMESTAMPS is a column vector of type double, and DATA is
            %  also a column of a type that depends on the type of event that is read.  If the number
            %  of CHANNEL entries is more than 1, then TIMESTAMPS and DATA are both columns of cell
            %  arrays, with 1 column per channel.
            %
            %  CHANNELTYPE is a cell array of strings, describing the type of each channel to read:
            %      'event'  - TIMESTAMPS mark the occurrence of each event; DATA is a logical 1 for
            %                    each timestamp
            %      'marker' - TIMESTAMPS mark the occurrence of each event; each row of DATA is the
            %                    data associated with the marker (type double)
            %      'text'   - TIMESTAMPS mark the occurrence of each event; DATA is a cell array of
            %                    character arrays, 1 per event
            %      'dep'    - Create events from a digital channel with positive transitions.
            %                    TIMESTAMPS mark the occurrence of each event and DATA entries are 1
            %      'dimp'   - Create events from a digital channel by finding impulses that exhibit
            %                    positive then negative transitions. TIMESTAMPS mark the occurrence
            %                    of each event, and DATA indicates whether the event is a positive
            %                    transition (1) or negative (-1) transition.
            %      'den'    - Create events from a digital channel with negative transitions.
            %                    TIMESTAMPS mark the occurrence of each event and DATA entries are -1.
            %      'dimn'   - Create events from a digital channel by finding impulses that exhibit
            %                    negative then positive transitions. TIMESTAMPS mark the occurrence of
            %                    each event, and DATA indicates whether the event is a negative
            %                    transition (1) or a positive transition (-1).
            %      'aep'    - Create events from an analog channel with positive (upward) threshold crossings.
            %      'aep_tX' - Same as 'aep' but with threshold X (e.g., 'aep_t2.5'). Default threshold is 0.
            %      'aen'    - Create events from an analog channel with negative (downward) threshold crossings.
            %      'aen_tX' - Same as 'aen' but with threshold X. Default threshold is 0.
            %      'aimp'   - Create events from an analog channel by finding pulses that cross above then
            %                    below the threshold. DATA indicates crossing direction (1 or -1).
            %      'aimp_tX'- Same as 'aimp' but with threshold X. Default threshold is 0.
            %      'aimn'   - Create events from an analog channel by finding pulses that cross below then
            %                    above the threshold. DATA indicates crossing direction (1 or -1).
            %      'aimn_tX'- Same as 'aimn' but with threshold X. Default threshold is 0.
            %
            %  CHANNEL is a vector with the identity(ies) of the channel(s) to be read.
            %
            %  EPOCHSFILES is a cell array of full path file names
            %
            if ~isempty(intersect(channeltype,{'dep','den','dimp','dimn'}))
                timestamps = {};
                data = {};
                for i=1:numel(channel)
                    % optimization speed opportunity
                    sd = ndi_daqreader_mfdaq_obj.epochtimes2samples_ingested({'di'}, channel(i), epochfiles, [t0 t1], S);
                    s0d = sd(1);
                    s1d = sd(2);
                    data_here = ndi_daqreader_mfdaq_obj.readchannels_epochsamples_ingested(repmat({'di'},1,numel(channel(i))),channel(i),epochfiles,s0d,s1d,S);
                    time_here = ndi_daqreader_mfdaq_obj.readchannels_epochsamples_ingested(repmat({'time'},1,numel(channel(i))),channel(i),epochfiles,s0d,s1d,S);
                    if any(strcmp(channeltype{i},{'dep','dimp'})) % look for 0 to 1 transitions
                        transitions_on_samples = 1 + find( (data_here(1:end-1)==0) & (data_here(2:end) == 1));
                        if strcmp(channeltype{i},'dimp')
                            transitions_off_samples = 1+ find( (data_here(1:end-1)==1) & (data_here(2:end) == 0));
                        else
                            transitions_off_samples = [];
                        end
                    elseif any(strcmp(channeltype{i},{'den','dimn'})) % look for 1 to 0 transitions
                        transitions_on_samples = 1 + find( (data_here(1:end-1)==1) & (data_here(2:end) == 0));
                        if strcmp(channeltype{i},'dimn')
                            transitions_off_samples = 1+ find( (data_here(1:end-1)==0) & (data_here(2:end) == 1));
                        else
                            transitions_off_samples = [];
                        end
                    end
                    timestamps{i} = [ndr.data.colvec(time_here(transitions_on_samples)); ndr.data.colvec(time_here(transitions_off_samples)) ];
                    data{i} = [ones(numel(transitions_on_samples),1); -ones(numel(transitions_off_samples),1) ];
                    if ~isempty(transitions_off_samples)
                        [dummy,order] = sort(timestamps{i}(:,1));
                        timestamps{i} = timestamps{i}(order,:);
                        data{i} = data{i}(order,:); % sort by on/off
                    end
                end

                if numel(channel)==1
                    timestamps = timestamps{1};
                    data = data{1};
                end
            elseif ndi.daq.reader.mfdaq.is_analog_event_type(channeltype)
                [~, base_types, thresholds] = ndi.daq.reader.mfdaq.is_analog_event_type(channeltype);
                timestamps = {};
                data = {};
                for i=1:numel(channel)
                    sd = ndi_daqreader_mfdaq_obj.epochtimes2samples_ingested({'ai'}, channel(i), epochfiles, [t0 t1], S);
                    s0d = sd(1);
                    s1d = sd(2);
                    data_here = ndi_daqreader_mfdaq_obj.readchannels_epochsamples_ingested(repmat({'ai'},1,numel(channel(i))),channel(i),epochfiles,s0d,s1d,S);
                    time_here = ndi_daqreader_mfdaq_obj.readchannels_epochsamples_ingested(repmat({'time'},1,numel(channel(i))),channel(i),epochfiles,s0d,s1d,S);
                    thresh = thresholds(i);
                    below = data_here(1:end-1) < thresh;
                    above = data_here(2:end) >= thresh;
                    if any(strcmp(base_types{i},{'aep','aimp'})) % look for below-to-above threshold crossings
                        transitions_on_samples = 1 + find(below & above);
                        if strcmp(base_types{i},'aimp')
                            transitions_off_samples = 1 + find(~below & ~above);
                        else
                            transitions_off_samples = [];
                        end
                    elseif any(strcmp(base_types{i},{'aen','aimn'})) % look for above-to-below threshold crossings
                        transitions_on_samples = 1 + find(~below & ~above);
                        if strcmp(base_types{i},'aimn')
                            transitions_off_samples = 1 + find(below & above);
                        else
                            transitions_off_samples = [];
                        end
                    end
                    if any(strcmp(base_types{i},{'aep','aimp'}))
                        on_sign = 1; off_sign = -1;
                    else
                        on_sign = -1; off_sign = 1;
                    end
                    timestamps{i} = [ndr.data.colvec(time_here(transitions_on_samples)); ndr.data.colvec(time_here(transitions_off_samples)) ];
                    data{i} = [on_sign*ones(numel(transitions_on_samples),1); off_sign*ones(numel(transitions_off_samples),1) ];
                    if ~isempty(transitions_off_samples)
                        [dummy,order] = sort(timestamps{i}(:,1));
                        timestamps{i} = timestamps{i}(order,:);
                        data{i} = data{i}(order,:); % sort by on/off
                    end
                end

                if numel(channel)==1
                    timestamps = timestamps{1};
                    data = data{1};
                end
            else
                % if the user doesn't want a derived channel, we need to read it from the file from ingested epochfiles

                A = ndi_daqreader_mfdaq_obj.getingestedarchive(epochfiles,S);
                % need to fix this so it works with mixed channeltypes
                % [groups,channel_indexes_in_groups,channel_indexes_in_output] = ...
                %    ndi.file.type.mfdaq_epoch_channel.channelgroupdecoding(fullchannelinfo,ch_unique{1},channel);

                if ~iscell(channeltype)
                    channeltype = repmat({channeltype},numel(channel),1);
                end
                channeltype = ndi.daq.reader.mfdaq.standardize_channel_types(channeltype);

                groups = 1; g = 1;
                prefix = 'evmktx';
                fname = [prefix '_group' int2str(groups(g)) '_seg.nbf_1'];
                if strcmp(A.vintage,'v2') && ~isKey(A.bodies,[prefix '_group' int2str(groups(g)) '_seg.nbf_#']) ...
                        && isfield(A,'events') && ~isempty(A.events)
                    % the events file unpacked into one observation per
                    % channel (Decided by Jess Haley, 2026-11-17 [event
                    % channels are time-valued observations], [unpacked
                    % events file is removed]): their times are seconds
                    % from the epoch's start, so the start the epoch's
                    % time reference states is added back
                    [channeltype_out,channel_out,T,D] = ndi.vintage.ingestedEventsRead(S,A);
                    t0t1 = ndi_daqreader_mfdaq_obj.t0_t1_ingested(epochfiles, S);
                    for k=1:numel(T)
                        T{k} = T{k} + t0t1{1}(1);
                    end
                else
                    try
                        if strcmp(A.vintage,'v2')
                            [tname,tname_without_extension] = ndi.vintage.ingestedArchiveFile(S,A,fname,'.nbf.tgz');
                        else
                            [tname,tname_without_extension] = ndi.database.fun.copydocfile2temp(A.doc,S,fname,'.nbf.tgz');
                        end
                    catch
                        error(['No event data found for this epoch.']);
                    end
                    [channeltype_out,channel_out,T,D] = ndi.compress.expand_eventmarktext(tname_without_extension);
                    delete(tname);
                end

                order = [];
                for i=1:numel(channel)
                    order_here = find(strcmp(channeltype{i},channeltype_out) & channel_out==channel(i));
                    if isempty(order_here)
                        error(['Channel type ' channeltype{i} ' and channel ' int2str(channel(i)) ' not found.']);
                    end
                    order(i) = order_here;
                end

                timestamps = T(order);
                data = D(order);

                for i=1:numel(timestamps)
                    % one row per event: a marker whose events carry K codes
                    % keeps all K columns (VH-Lab/NDI-matlab#1276; did-schema
                    % [multi-code markers keep every code])
                    data{i} = ndi.daq.reader.mfdaq.eventdatarows(data{i}, numel(timestamps{i}));
                    included = find(timestamps{i} >=t0 & timestamps{i} <= t1);
                    timestamps{i} = timestamps{i}(included,:);
                    data{i} = data{i}(included,:);
                end

                if numel(timestamps)==1 % only one entry,
                    timestamps = timestamps{1};
                    data = data{1};
                end
            end

        end % readevents_epochsamples_ingested

        function [timestamps, data] = readevents_epochsamples_native(ndi_daqreader_mfdaq_obj, channeltype, channel, epochfiles, t0, t1)
            %  READEVENTS_EPOCHSAMPLES_NATIVE - read events or markers of specified channels for a specified epoch
            %
            %  [TIMESTAMPS, DATA] = READEVENTS_EPOCHSAMPLES_NATIVE(MYDEV, CHANNELTYPE, CHANNEL, ...
            %     EPOCHFILES, T0, T1)
            %
            %  CHANNELTYPE is the type of channel to read
            %  ('event','marker', etc). It must be a string (not a cell array of strings).
            %
            %  CHANNEL is a vector with the identity of the channel(s) to be read.
            %
            %  EPOCH is the epoch number or epochID
            %
            %  T is a two-column vector; the first column has the time of the event. The second
            %  column indicates the marker code. In the case of 'events', this is just 1. If more
            %  than one channel is requested, DATA is returned as a cell array, one entry per channel.
            %
            %  TIMEREF is an ndi.time.timereference with the NDI_CLOCK of the device, referring to
            %  epoch N at time 0 as the reference.
            %
            timestamps = {};
            data = {}; % abstract class
        end % readevents_epochsamples_native ()

        % 012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789 - 80 characters for documentation
        function sr = samplerate(ndi_daqreader_mfdaq_obj, epochfiles, channeltype, channel)
            % SAMPLERATE - GET THE SAMPLE RATE FOR SPECIFIC CHANNEL
            %
            % SR = SAMPLERATE(NDI_DAQREADER_MFDAQ_OBJ, EPOCHFILES, CHANNELTYPE, CHANNEL)
            %
            % SR is an array of sample rates from the specified channels
            %
            % CHANNELTYPE can be either a string or a cell array of
            % strings the same length as the vector CHANNEL.
            % If CHANNELTYPE is a single string, then it is assumed that
            % that CHANNELTYPE applies to every entry of CHANNEL.
                if iscell(channel)
                    N = numel(channel);
                else
                    N = 1;
                end
                sr = NaN(N,1);
        end % samplerate()

        % 012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789 - 80 characters for documentation
        function [sr,offset,scale] = samplerate_ingested(ndi_daqreader_mfdaq_obj, epochfiles, channeltype, channel, S)
            % SAMPLERATE_INGESTED - GET THE SAMPLE RATE FOR SPECIFIC CHANNEL
            %
            % SR = SAMPLERATE_INGESTED(NDI_DAQREADER_MFDAQ_OBJ, EPOCHFILES, CHANNELTYPE, CHANNEL, S)
            %
            % SR is an array of sample rates from the specified channels
            %
            % CHANNELTYPE can be either a string or a cell array of
            % strings the same length as the vector CHANNEL.
            % If CHANNELTYPE is a single string, then it is assumed that
            % that CHANNELTYPE applies to every entry of CHANNEL.

            fullchannelinfo = ndi_daqreader_mfdaq_obj.ingestedchannelinformation(epochfiles,S);

            if ~iscell(channeltype)
                channeltype = repmat({channeltype},numel(channel),1);
            end
            channeltype = ndi.daq.reader.mfdaq.standardize_channel_types(channeltype);

            sr = [];
            offset = [];
            scale = [];
            for i=1:numel(channel)
                index_here = find( strcmp(channeltype{i},{fullchannelinfo.type}) & ...
                    ([fullchannelinfo.number]==channel(i)) );
                if isempty(index_here)
                    error(['No such channel: ' channeltype{i} ' : ' int2str(channel(i)) '.']);
                end
                sr(i) = fullchannelinfo(index_here).sample_rate;
                offset(i) = fullchannelinfo(index_here).offset;
                scale(i) = fullchannelinfo(index_here).scale;
            end
            sr = sr(:);
            offset = offset(:);
            scale = scale(:);

        end % samplerate_ingested

        function [datatype,p,datasize] = underlying_datatype(ndi_daqreader_mfdaq_obj, epochfiles, channeltype, channel)
            % UNDERLYING_DATATYPE - get the underlying data type for a channel in an epoch
            %
            % [DATATYPE,P,DATASIZE] = UNDERLYING_DATATYPE(DEV, EPOCHFILES, CHANNELTYPE, CHANNEL)
            %
            % Return the underlying datatype for the requested channel.
            %
            % DATATYPE is a type that is suitable for passing to FREAD or FWRITE
            %  (e.g., 'float64', 'uint16', etc. See help fread.)
            %
            % P is a ,atrix of polynomials that converts between the double data that is returned by
            % READCHANNEL. RETURNED_DATA = (RAW_DATA+P(i,1))*P(i,2)+(RAW_DATA+P(i,1))*P(i,3) ...
            % There is one row of P for each entry of CHANNEL.
            %
            % DATASIZE is the sample size in bits.
            %
            % CHANNELTYPE must be a string. It is assumed that
            % that CHANNELTYPE applies to every entry of CHANNEL.
            %
            switch(channeltype)
                case {'analog_in','analog_out','auxiliary_in','time'}
                    % For the abstract class, keep the data in doubles. This will always work but may not
                    % allow for optimal compression if not overridden
                    datatype = 'float64';
                    datasize = 64;
                    p = repmat([0 1],numel(channel),1);
                case {'digital_in','digital_out'}
                    datatype = 'char';
                    datasize = 8;
                    p = repmat([0 1],numel(channel),1);
                case {'eventmarktext','event','marker','text'}
                    datatype = 'float64';
                    datasize = 64;
                    p = repmat([0 1],numel(channel),1);
                otherwise
                    error(['Unknown channel type ' channeltype '.']);
            end %
        end

        % 012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789 - 80 characters for documentation

        function d = ingest_epochfiles(ndi_daqreader_mfdaq_obj, epochfiles, epoch_id, options)
            % INGEST_EPOCHFILES - create an document that describes the data read by an ndi.daq.reader
            %
            % D = INGEST_EPOCHFILES(NDI_DAQREADER_OBJ, EPOCHFILES, EPOCH_ID, ...)
            %
            % Creates an ndi.document of type 'daqreader_epochdata_ingested' that contains the data
            % for an ndi.daq.reader object. The document D is not added to any database.
            %
            % The work is done in two steps that can also be called separately (as
            % ndi.daq.fun.ingestEpochDocuments does to spread segments over a parallel
            % pool): INGEST_EPOCHFILES_PLAN builds the document and the list of segments
            % to write, INGEST_SEGMENT reads and compresses one segment, and
            % INGEST_ATTACH_SEGMENTS adds the segment files to the document in plan order.
            %
            % This function takes name/value pairs that modify its behavior:
            % |---------------------------|-----------------------------------------------|
            % | Parameter (default)       | Description                                   |
            % |---------------------------|-----------------------------------------------|
            % | ProgressFcn ([])          | Function handle called as ProgressFcn(F) with |
            % |                           |   F, the fraction of this epoch done (0..1),  |
            % |                           |   after each segment is written. Each channel |
            % |                           |   group counts in proportion to its number of |
            % |                           |   channels. Errors in it are turned into      |
            % |                           |   warnings.                                   |
            % |---------------------------|-----------------------------------------------|
            %
            % Example:
            %    D = mydaqreader.ingest_epochfiles(epochfiles,epoch_id);
            %
            % See also: ndi.daq.reader.mfdaq/ingest_epochfiles_plan,
            %    ndi.daq.reader.mfdaq/ingest_segment, ndi.daq.reader.mfdaq.ingest_attach_segments
            arguments
                ndi_daqreader_mfdaq_obj
                epochfiles
                epoch_id
                options.ProgressFcn = []
            end

            [d, plan] = ndi_daqreader_mfdaq_obj.ingest_epochfiles_plan(epochfiles, epoch_id);
            ndi.daq.reader.mfdaq.reportIngestProgress(options.ProgressFcn, 0);
            weightTotal = sum([plan.weight]);
            weightDone = 0;
            segmentFiles = cell(1,numel(plan));
            for t=1:numel(plan)
                segmentFiles{t} = ndi_daqreader_mfdaq_obj.ingest_segment(epochfiles, plan(t));
                weightDone = weightDone + plan(t).weight;
                ndi.daq.reader.mfdaq.reportIngestProgress(options.ProgressFcn, weightDone/max(weightTotal,eps));
            end
            d = ndi.daq.reader.mfdaq.ingest_attach_segments(d, plan, segmentFiles);
            ndi.daq.reader.mfdaq.reportIngestProgress(options.ProgressFcn, 1);
        end % ingest_epochfiles()

        function [d, plan] = ingest_epochfiles_plan(ndi_daqreader_mfdaq_obj, epochfiles, epoch_id)
            % INGEST_EPOCHFILES_PLAN - plan the ingestion of an epoch, segment by segment
            %
            % [D, PLAN] = INGEST_EPOCHFILES_PLAN(NDI_DAQREADER_MFDAQ_OBJ, EPOCHFILES, EPOCH_ID)
            %
            % Creates the 'daqreader_mfdaq_epochdata_ingested' document D for the epoch,
            % with its channel list already attached, and PLAN, a structure array with
            % one entry per data segment still to be written, in the order the segment
            % files are added to D. Each entry can be computed independently (and on a
            % different worker) with INGEST_SEGMENT; INGEST_ATTACH_SEGMENTS then adds the
            % resulting files to D. Fields of each PLAN entry:
            %
            %   kind              - 'ephys', 'digital', 'eventmarktext' or 'time'
            %   channeltype       - the channel type to read
            %   channels          - the channel numbers to read
            %   eventchanneltypes - (eventmarktext) the type of each channel
            %   s0, s1            - first and last sample of the segment
            %   poly              - polynomial converting scaled to underlying data
            %   datasize          - size of an underlying sample, in bits
            %   underlying_format - the underlying data type (e.g., 'uint16')
            %   docfilename       - the name of the file in D (e.g., 'ai_group1_seg.nbf_3')
            %   segment, numSegments - this segment's number within its group
            %   weight            - this segment's share of the epoch's work (sums to 1)
            %
            % D is not added to any database.
            %
            % See also: ndi.daq.reader.mfdaq/ingest_epochfiles

            sample_analog_segment = 1e6; %(1M)
            sample_digital_segment = 1e7; % 10M

            daqreader_mfdaq_epochdata_ingested.parameters.sample_analog_segment = sample_analog_segment;
            daqreader_mfdaq_epochdata_ingested.parameters.sample_digital_segment = sample_digital_segment;

            ec = ndi_daqreader_mfdaq_obj.epochclock(epochfiles);
            ec_ = {};
            for i=1:numel(ec)
                ec_{i} = ec{i}.ndi_clocktype2char();
            end
            daqreader_epochdata_ingested.epochtable.epochclock = ec_;
            daqreader_epochdata_ingested.epochtable.t0_t1 = ndi.fun.doc.t0_t1cell2array(ndi_daqreader_mfdaq_obj.t0_t1(epochfiles));

            epochid_struct.epochid = epoch_id;

            d = ndi.document('daqreader_mfdaq_epochdata_ingested', ...
                'daqreader_mfdaq_epochdata_ingested', daqreader_mfdaq_epochdata_ingested,...
                'daqreader_epochdata_ingested',daqreader_epochdata_ingested,...
                'epochid',epochid_struct);
            d = d.set_dependency_value('daqreader_id',ndi_daqreader_mfdaq_obj.id());


            % Step 1: add channel list (INGEST_CHANNELLIST)
            [~, mfdaq_epoch_channel_obj] = ndi_daqreader_mfdaq_obj.ingest_channellist(epochfiles);
            channel_file_name = ndi.file.temp_name();
            [b,errmsg] = mfdaq_epoch_channel_obj.writeToFile(channel_file_name);
            if ~b
                error(errmsg);
            end
            d = d.add_file('channel_list.bin',channel_file_name);

            ci = mfdaq_epoch_channel_obj.channel_information;  %% need to update to combine eventmarktext
            % Step 2: the segments (INGEST_SEGMENTPLAN)
            plan = ndi_daqreader_mfdaq_obj.ingest_segmentplan(epochfiles, ci, ...
                sample_analog_segment, sample_digital_segment);
        end % ingest_epochfiles_plan()

        function [ch, mfdaq_epoch_channel_obj] = ingest_channellist(ndi_daqreader_mfdaq_obj, epochfiles)
            % INGEST_CHANNELLIST - the channel list an ingest stores for an epoch
            %
            % [CH, CHANNELOBJ] = INGEST_CHANNELLIST(NDI_DAQREADER_MFDAQ_OBJ, EPOCHFILES)
            %
            % CH is the epoch's channel list (GETCHANNELSEPOCH) with each channel's
            % sample_rate, offset and scale (UNDERLYING_DATATYPE's polynomial), and
            % CHANNELOBJ the ndi.file.type.mfdaq_epoch_channel made of it (its
            % channel_information assigns each channel its group). This is step 1
            % of INGEST_EPOCHFILES_PLAN, apart so that the v2 ingest
            % (ndi.v2.writer.ingestData) reads the same list without a v1 document.
            %
            % See also: ndi.daq.reader.mfdaq/ingest_epochfiles_plan
            ch = ndi_daqreader_mfdaq_obj.getchannelsepoch(epochfiles);
            % get sampling rate for each channel
            sample_rates = repmat({NaN},numel(ch),1);
            samplerate_types = {'analog_in','analog_out','auxiliary_in','digital_in','digital_out','time'};
            for i=1:numel(samplerate_types)
                indexes_here = find(strcmp(samplerate_types{i},{ch.type}));
                numbers_here = 0 * indexes_here;
                for j=1:numel(indexes_here)
                    [dummy,numbers_here(j)] = ndi.fun.channelname2prefixnumber(ch(indexes_here(j)).name);
                end
                if ~isempty(indexes_here)
                    sr = ndi_daqreader_mfdaq_obj.samplerate(epochfiles,samplerate_types{i},numbers_here);
                    for j=1:numel(indexes_here)
                        sample_rates{indexes_here(j)} = sr(j);
                    end
                end
            end
            [ch.sample_rate] = sample_rates{:};
            thepoly1 = {}; thepoly2 = {};
            for i=1:numel(ch)
                [dummy,chan_number] = ndi.fun.channelname2prefixnumber(ch(i).name);
                [ut,thepoly,~]=ndi_daqreader_mfdaq_obj.underlying_datatype(epochfiles,ch(i).type,chan_number);
                thepoly1{i} = thepoly(1);
                thepoly2{i} = thepoly(2);
            end
            [ch.offset] = thepoly1{:};
            [ch.scale] = thepoly2{:};

            mfdaq_epoch_channel_obj = ndi.file.type.mfdaq_epoch_channel(ch);
        end % ingest_channellist()

        function plan = ingest_segmentplan(ndi_daqreader_mfdaq_obj, epochfiles, ci, sample_analog_segment, sample_digital_segment)
            % INGEST_SEGMENTPLAN - the segments an ingest writes for an epoch
            %
            % PLAN = INGEST_SEGMENTPLAN(NDI_DAQREADER_MFDAQ_OBJ, EPOCHFILES, CI, ...
            %     SAMPLE_ANALOG_SEGMENT, SAMPLE_DIGITAL_SEGMENT)
            %
            % CI is the channel_information of INGEST_CHANNELLIST's channel object.
            % PLAN is the structure array INGEST_EPOCHFILES_PLAN describes, one
            % entry per segment, in order. This is step 2 of
            % INGEST_EPOCHFILES_PLAN, apart so that the v2 ingest
            % (ndi.v2.writer.ingestData) plans the same segments.
            %
            % See also: ndi.daq.reader.mfdaq/ingest_epochfiles_plan
            % Step 2: loop over channels with rigid samples
            types = ndi.daq.reader.mfdaq.channel_types();
            % we will treat event,mark,text with the same file
            index_emt = find( strcmp('event',types) | strcmp('marker',types) | strcmp('text',types) );
            types(index_emt) = [];
            types{end+1} = 'eventmarktext';

            % progress weights: each channel group counts in proportion to its
            % number of channels, which tracks the work of reading/compressing it
            progressWeightTotal = 0;
            for i = 1:numel(types)
                if strcmp(types{i},'eventmarktext')
                    entries_here = strcmp('event',{ci.type}) | strcmp('marker',{ci.type}) | strcmp('text',{ci.type});
                else
                    entries_here = strcmp(types{i},{ci.type});
                end
                progressWeightTotal = progressWeightTotal + nnz(entries_here);
            end

            planEntry = struct('kind','','channeltype','','channels',[],'eventchanneltypes',{{}},...
                's0',[],'s1',[],'poly',[],'datasize',[],'underlying_format','',...
                'docfilename','','segment',[],'numSegments',[],'weight',[]);
            plan = repmat(planEntry,1,0);

            for i = 1:numel(types)
                if strcmp(types{i},'eventmarktext')
                    chan_entries_indexes = find(strcmp('event',{ci.type}) | strcmp('marker',{ci.type}) | strcmp('text',{ci.type}) );
                else
                    chan_entries_indexes = find(strcmp(types{i},{ci.type}));
                end

                fileprefix = 'ai';
                switch(types{i})
                    case 'analog_in'
                        fileprefix = 'ai';
                    case 'analog_out'
                        fileprefix = 'ao';
                    case 'auxiliary_in'
                        fileprefix = 'ax';
                    case 'digital_in'
                        fileprefix = 'di';
                    case 'digital_out'
                        fileprefix = 'di';
                    case 'eventmarktext'
                        fileprefix = 'evmktx';
                    case 'time'
                        fileprefix = 'ti';
                end

                % now find the groups
                groups = unique([ci(chan_entries_indexes).group]);
                for g = 1:numel(groups)
                    group_indexes = find([ci(chan_entries_indexes).group]==groups(g));
                    groupWeight = numel(group_indexes)/max(progressWeightTotal,1);
                    % Step 2b: check to make sure all channels have the same sampling rate
                    % will this work for all channel types? Probably not
                    [underlying_format,mypoly,datasize] = ndi_daqreader_mfdaq_obj.underlying_datatype(epochfiles,...
                        types{i},[ci(chan_entries_indexes(group_indexes)).number]);
                    % event/marker/text channels are timestamped events with no scalar
                    % sample rate, so do not query samplerate for them (the eventmarktext
                    % ingestion branch below never uses it). This mirrors Step 1, which
                    % leaves these channel types at NaN.
                    if strcmp(types{i},'eventmarktext')
                        sample_rates_here = nan(1,numel(group_indexes));
                    else
                        sample_rates_here = [];
                        for k=1:numel(group_indexes)
                            sample_rates_here(k) = ndi_daqreader_mfdaq_obj.samplerate(epochfiles, ...
                                ci(chan_entries_indexes(group_indexes(k))).type,...
                                ci(chan_entries_indexes(group_indexes(k))).number);
                        end
                    end

                    sample_rates_here_unique = unique(sample_rates_here);
                    indexes_nan = find(isnan(sample_rates_here_unique));
                    if numel(indexes_nan)>1
                        sample_rates_here_unique(indexes_nan(2:end)) = [];
                    end
                    if numel(unique(sample_rates_here_unique))~=1
                        error(['Sample rates are not all identical for ' types{i} ' group ' int2str(groups(g)) '.']);
                    end

                    entry = planEntry;
                    entry.channeltype = types{i};
                    entry.poly = mypoly;
                    entry.datasize = datasize;
                    entry.underlying_format = underlying_format;

                    % now, do different things depending upon the underlying data types

                    switch ci(chan_entries_indexes(group_indexes(1))).dataclass
                        case 'ephys'
                            if isnan(sample_rates_here_unique)
                                error(['Analog records have a NaN sample rate.']);
                            end

                            channels_here = [ci(chan_entries_indexes(group_indexes)).number];
                            t0t1 = ndi_daqreader_mfdaq_obj.t0_t1(epochfiles);
                            S0 = 1;
                            S1 = ndi_daqreader_mfdaq_obj.epochtimes2samples(types{i}, channels_here, epochfiles, t0t1{1}(end));
                            s_starts = [S0:sample_analog_segment:S1];
                            entry.kind = 'ephys';
                            entry.channels = channels_here;
                            segmentLength = sample_analog_segment;
                        case 'digital'
                            if isnan(sample_rates_here_unique)
                                error(['Analog records have a NaN sample rate.']);
                            end

                            channels_here = [ci(chan_entries_indexes(group_indexes)).number];
                            t0t1 = ndi_daqreader_mfdaq_obj.t0_t1(epochfiles);
                            S0 = 1;
                            S1 = ndi_daqreader_mfdaq_obj.epochtimes2samples(types{i}, channels_here, epochfiles, t0t1{1}(end));
                            s_starts = [S0:sample_digital_segment:S1];
                            entry.kind = 'digital';
                            entry.channels = channels_here;
                            segmentLength = sample_digital_segment;
                        case 'eventmarktext'
                            channels_here = [ci(chan_entries_indexes(group_indexes)).number];
                            channeltype = {};
                            for ii=1:numel(channels_here)
                                channeltype{end+1} = ci(chan_entries_indexes(group_indexes(ii))).type;
                            end
                            entry.kind = 'eventmarktext';
                            entry.channels = channels_here;
                            entry.eventchanneltypes = channeltype;
                            entry.docfilename = ['evmktx_group' int2str(groups(g)) '_seg.nbf_1'];
                            entry.segment = 1;
                            entry.numSegments = 1;
                            entry.weight = groupWeight;
                            plan(end+1) = entry; %#ok<AGROW> one entry per group; the count is not known in advance
                            continue;
                        case 'time'
                            % as before this change: the time segments use the sample
                            % range and channels of the group planned just before
                            s_starts = [S0:sample_analog_segment:S1];
                            entry.kind = 'time';
                            entry.channels = channels_here;
                            segmentLength = sample_analog_segment;
                        otherwise
                            error(['Unknown channel type ' types{i} '.']);
                    end
                    for s=1:numel(s_starts)
                        entry.s0 = s_starts(s);
                        entry.s1 = min(s_starts(s)+segmentLength-1,S1);
                        entry.docfilename = [fileprefix '_group' int2str(groups(g)) '_seg.nbf_' int2str(s)];
                        entry.segment = s;
                        entry.numSegments = numel(s_starts);
                        entry.weight = groupWeight/numel(s_starts);
                        plan(end+1) = entry; %#ok<AGROW> one entry per segment
                    end
                end
            end
        end % ingest_segmentplan()

        function [filename, nrows] = ingest_segment(ndi_daqreader_mfdaq_obj, epochfiles, planEntry)
            % INGEST_SEGMENT - read and compress one planned segment of an epoch
            %
            % FILENAME = INGEST_SEGMENT(NDI_DAQREADER_MFDAQ_OBJ, EPOCHFILES, PLANENTRY)
            % [FILENAME, NROWS] = INGEST_SEGMENT(...) also returns the number of samples
            % (rows) the segment holds; NaN for an event/marker/text segment.
            %
            % Reads the data described by PLANENTRY (one entry of the plan returned by
            % INGEST_EPOCHFILES_PLAN) and writes it, compressed, to a new temporary file.
            % Returns the full path of that .nbf.tgz file. Touches no database, so it can
            % run on a parallel worker.
            %
            % See also: ndi.daq.reader.mfdaq/ingest_epochfiles_plan
            mylog = ndi.common.getLogger;
            filename_here = ndi.file.temp_name();
            nrows = NaN;
            switch planEntry.kind
                case 'ephys'
                    mylog.msg('system',5,['Working on ephys/analog ingestion segment ' ...
                        int2str(planEntry.segment) ' of ' int2str(planEntry.numSegments) '.']);
                    data = ndi_daqreader_mfdaq_obj.readchannels_epochsamples(planEntry.channeltype, ...
                        planEntry.channels, epochfiles, planEntry.s0, planEntry.s1);
                    nrows = size(data,1);
                    data = ndi.compress.scaled2underlying(data, planEntry.poly);
                    compressClass = ndi.compress.datatypestring(planEntry.underlying_format);
                    ndi.compress.compress_ephys(data,planEntry.datasize,filename_here,...
                        'data_format',compressClass,...
                        'data_is_unsigned','u'==lower(planEntry.underlying_format(1)));
                case 'digital'
                    mylog.msg('system',5,['Working on digital ingestion segment ' ...
                        int2str(planEntry.segment) ' of ' int2str(planEntry.numSegments) '.']);
                    data = ndi_daqreader_mfdaq_obj.readchannels_epochsamples(planEntry.channeltype, ...
                        planEntry.channels, epochfiles, planEntry.s0, planEntry.s1);
                    nrows = size(data,1);
                    data = ndi.compress.scaled2underlying(data, planEntry.poly);
                    ndi.compress.compress_digital(data,filename_here);
                case 'eventmarktext'
                    mylog.msg('system',5,'Working on event/marker/text ingestion segment 1 of 1.');
                    [T,D] = ndi_daqreader_mfdaq_obj.readevents_epochsamples_native(planEntry.eventchanneltypes,...
                        planEntry.channels,epochfiles,-Inf,Inf);
                    ndi.compress.compress_eventmarktext(planEntry.eventchanneltypes,planEntry.channels,T,D,filename_here);
                case 'time'
                    mylog.msg('system',5,['Working on time ingestion segment ' ...
                        int2str(planEntry.segment) ' of ' int2str(planEntry.numSegments) '.']);
                    data = ndi_daqreader_mfdaq_obj.readchannels_epochsamples(planEntry.channeltype, ...
                        planEntry.channels, epochfiles, planEntry.s0, planEntry.s1);
                    nrows = size(data,1);
                    ndi.compress.compress_time(data,filename_here);
                otherwise
                    error(['Unknown segment kind ' planEntry.kind '.']);
            end
            filename = [filename_here '.nbf.tgz'];
        end % ingest_segment()
        function t = epochsamples2times(ndi_daqreader_mfdaq_obj, channeltype, channel, epochfiles, s)
            % EPOCHSAMPLES2TIMES - convert samples to time
            %
            % T = EPOCHSAMPLES2TIMES(NDI_DAQREADER_MFDAQ_OBJ, CHANNELTYPE, CHANNEL, EPOCHFILES, S)
            %
            % Converts sample indices S to time T for the specified channel and epochfiles.
            %
            sr = ndi_daqreader_mfdaq_obj.samplerate(epochfiles, channeltype, channel);
            if numel(unique(sr))~=1
                error(['Do not know how to handle multiple sampling rates across channels.']);
            end
            sr = unique(sr);
            t0t1 = ndi_daqreader_mfdaq_obj.t0_t1(epochfiles);
            t0 = t0t1{1}(1);
            t = t0 + (s-1)/sr;
            if any(isinf(s))
                t(isinf(s) & s<0) = t0;
            end
        end

        function t = epochsamples2times_ingested(ndi_daqreader_mfdaq_obj, channeltype, channel, epochfiles, s, S)
            % EPOCHSAMPLES2TIMES_INGESTED - convert samples to time
            %
            % T = EPOCHSAMPLES2TIMES_INGESTED(NDI_DAQREADER_MFDAQ_OBJ, CHANNELTYPE, CHANNEL, EPOCHFILES, S, SESSION)
            %
            % Converts sample indices S to time T for the specified channel and epochfiles.
            %
            sr = ndi_daqreader_mfdaq_obj.samplerate_ingested(epochfiles, channeltype, channel, S);
            if numel(unique(sr))~=1
                error(['Do not know how to handle multiple sampling rates across channels.']);
            end
            sr = unique(sr);
            t0t1 = ndi_daqreader_mfdaq_obj.t0_t1_ingested(epochfiles, S);
            t0 = t0t1{1}(1);
            t = t0 + (s-1)/sr;
            if any(isinf(s))
                t(isinf(s) & s<0) = t0;
            end
        end

        function s = epochtimes2samples(ndi_daqreader_mfdaq_obj, channeltype, channel, epochfiles, t)
            % EPOCHTIMES2SAMPLES - convert time to samples
            %
            % S = EPOCHTIMES2SAMPLES(NDI_DAQREADER_MFDAQ_OBJ, CHANNELTYPE, CHANNEL, EPOCHFILES, T)
            %
            % Converts time T to sample indices S for the specified channel and epochfiles.
            %
            % Entries of T that are -Inf are clamped to the first sample of the
            % epoch (sample 1). Entries of T that are +Inf are clamped to the
            % last sample of the epoch (computed from the epoch end time
            % returned by t0_t1). This lets callers pass [-Inf Inf] to mean
            % "read from the beginning to the end of the epoch".
            %
            sr = ndi_daqreader_mfdaq_obj.samplerate(epochfiles, channeltype, channel);
            if numel(unique(sr))~=1
                error(['Do not know how to handle multiple sampling rates across channels.']);
            end
            sr = unique(sr);
            t0t1 = ndi_daqreader_mfdaq_obj.t0_t1(epochfiles);
            t0 = t0t1{1}(1);
            s = 1 + round((t-t0)*sr);
            if any(isinf(t))
                s(isinf(t) & t<0) = 1;
                pos_inf = isinf(t) & t>0;
                if any(pos_inf)
                    s_end = 1 + round((t0t1{1}(2)-t0)*sr);
                    s(pos_inf) = s_end;
                end
            end
        end

        function s = epochtimes2samples_ingested(ndi_daqreader_mfdaq_obj, channeltype, channel, epochfiles, t, S)
            % EPOCHTIMES2SAMPLES_INGESTED - convert time to samples
            %
            % S = EPOCHTIMES2SAMPLES_INGESTED(NDI_DAQREADER_MFDAQ_OBJ, CHANNELTYPE, CHANNEL, EPOCHFILES, T, SESSION)
            %
            % Converts time T to sample indices S for the specified channel and epochfiles.
            %
            % Entries of T that are -Inf are clamped to the first sample of the
            % epoch; entries that are +Inf are clamped to the last sample of
            % the epoch (computed from the epoch end time returned by
            % t0_t1_ingested).
            %
            sr = ndi_daqreader_mfdaq_obj.samplerate_ingested(epochfiles, channeltype, channel, S);
            if numel(unique(sr))~=1
                error(['Do not know how to handle multiple sampling rates across channels.']);
            end
            sr = unique(sr);
            t0t1 = ndi_daqreader_mfdaq_obj.t0_t1_ingested(epochfiles, S);
            t0 = t0t1{1}(1);
            s = 1 + round((t-t0)*sr);
            if any(isinf(t))
                s(isinf(t) & t<0) = 1;
                pos_inf = isinf(t) & t>0;
                if any(pos_inf)
                    s_end = 1 + round((t0t1{1}(2)-t0)*sr);
                    s(pos_inf) = s_end;
                end
            end
        end

    end % methods

    methods(Static)
        function [types,abbrev] = channel_types()
            % CHANNEL_TYPES - what channel types are possible in an ndi.daq.reader.mfdaq ?
            %
            % [TYPES, ABBREV] = ndi.daq.reader.mfdaq.channel_types()
            %
            %  Returns a cell array of possible channel types in TYPES, and a corresponding
            %  short abbreviation in the cell array ABBREV.
            %
            % ----------------------------------------------------------------------------
            % | CHANNEL TYPE       | ABBREV  | Description                               |
            % |--------------------|---------|-------------------------------------------|
            % | 'analog_in'        | 'ai'    | Analog input                              |
            % | 'analog_out'       | 'ao'    | Analog output                             |
            % | 'auxiliary_in'     | 'ax'    | Auxiliary channels                        |
            % | 'digital_in'       | 'di'    | Digital input                             |
            % | 'digital_out'      | 'do'    | Digital output                            |
            % | 'event'            | 'e'     | Event trigger (returns times, codes of    |
            % |                    |         |    event trigger activation)              |
            % | 'marker'           | 'mk'    | Mark channel (contains value at specified |
            % |                    |         |    times)                                 |
            % | 'text'             | 'tx'    | Text channel (contains text at specified  |
            % |                    |         |    times)
            % | 'time'             | 't'     | Time samples                              |
            % |--------------------|---------|-------------------------------------------|
            %
            types =  {'analog_in','analog_out','auxiliary_in','digital_in','digital_out','event','marker','text','time'};
            abbrev = {'ai'      , 'ao',        'ax',          'di',        'do',         'e',    'mk',  'tx',  't'   };

        end % channelTypes

        function data = eventdatarows(data, nevents)
            % EVENTDATAROWS - an event channel's data as one row per event
            %
            % DATA = EVENTDATAROWS(DATA, NEVENTS)
            %
            % Given the DATA of one event, marker or text channel with
            % NEVENTS timestamps, returns it with one row per event:
            %
            %   - an NEVENTS x K array with K > 1 (a marker whose events carry
            %     K codes, e.g. NDR's ced_smr marker channel, N x 4 uint8) is
            %     returned unchanged, every code kept;
            %   - anything else is made a column, DATA(:), as before.
            %
            % A channel with one code per event is read exactly as before.
            % VH-Lab/NDI-matlab#1276; did-schema [multi-code markers keep
            % every code] (did_v2_standing_wiring_plan.md) and [several
            % marker numbers are a second dimension]
            % (did_v2_go_forward_class_audit.md).
            %
            if ~(ismatrix(data) && size(data,2) > 1 && size(data,1) == nevents)
                data = data(:); % make sure we are column
            end
        end % eventdatarows

        function [stdchanneltypes] = standardize_channel_types(channeltypes)
            % STANDARDIZE_CHANNEL_TYPES - return standard channel type names
            %
            % STDCHANNELTYPES = STANDARDIZE_CHANNEL_TYPES(CHANNELTYPES)
            %
            % Given a cell array of strings of CHANNELTYPES, replace any abbreviations with
            % with the standard channel type name in ndi.daq.reader.mfdaq.channel_types()
            %
            %
            stdchanneltypes = channeltypes;
            [types,abbrev] = ndi.daq.reader.mfdaq.channel_types();
            for i=1:numel(channeltypes)
                index = find(strcmp(channeltypes{i},abbrev));
                if ~isempty(index)
                    stdchanneltypes{i}=types{index};
                end
            end
        end % standardize_channel_types

        function tc = channelsepoch2timechannelinfo(channelsepoch, channeltype, channelnumber)
            % CHANNELSEPOCH2TIMECHANNELINFO - look up time channel info
            %
            % TC = CHANNELSEPOCH2TIMECHANNELINFO(CHANNELSEPOCH, CHANNELTYPE, CHANNELNUMBER)
            %
            % Given a CHANNELSEPOCH struct returned from GETCHANNELSEPOCH, find the time
            % channel number that corresponds to the channel specified by CHANNELTYPE and
            % CHANNELNUMBER.
            %
            if ~iscell(channeltype)
                channeltype = repmat({channeltype},numel(channelnumber),1);
            end
            channeltype = ndi.daq.reader.mfdaq.standardize_channel_types(channeltype);
            tc = NaN(size(channeltype));
            [types,abbrev] = ndi.daq.reader.mfdaq.channel_types;

            for i=1:numel(channelnumber)
                index = find(strcmp(channeltype{i},types));
                chname = [abbrev{index} int2str(channelnumber(i))];
                otherindex = find(strcmp(chname,{channelsepoch.name}));
                if ~isempty(otherindex)
                    tc(i) = channelsepoch(otherindex).time_channel;
                end
            end

        end % channelsepoch2timechannelinfo

        function [tf, base_types, thresholds] = is_analog_event_type(channeltype)
            % IS_ANALOG_EVENT_TYPE - check if channeltype(s) are analog event types
            %
            % [TF, BASE_TYPES, THRESHOLDS] = IS_ANALOG_EVENT_TYPE(CHANNELTYPE)
            %
            % Given a cell array of channel type strings CHANNELTYPE, returns:
            %   TF - true if any channeltype is an analog event type (aep, aen, aimp, aimn)
            %   BASE_TYPES - cell array of base types with threshold suffix stripped
            %   THRESHOLDS - array of threshold values (0 if no threshold specified)
            %
            analog_event_prefixes = {'aep','aen','aimp','aimn'};
            if ~iscell(channeltype)
                channeltype = {channeltype};
            end
            base_types = cell(size(channeltype));
            thresholds = zeros(size(channeltype));
            for i=1:numel(channeltype)
                [base_types{i}, thresholds(i)] = ndi.daq.daqsystemstring.parse_analog_event_channeltype(channeltype{i});
            end
            tf = ~isempty(intersect(base_types, analog_event_prefixes));
        end % is_analog_event_type


        function d = ingest_attach_segments(d, plan, segmentFiles)
            % INGEST_ATTACH_SEGMENTS - add planned segment files to an ingested-epoch document
            %
            % D = ndi.daq.reader.mfdaq.ingest_attach_segments(D, PLAN, SEGMENTFILES)
            %
            % Adds SEGMENTFILES{t}, the file INGEST_SEGMENT wrote for PLAN(t), to the
            % document D under PLAN(t).docfilename, in plan order.
            %
            for t=1:numel(plan)
                d = d.add_file(plan(t).docfilename, segmentFiles{t});
            end
        end % ingest_attach_segments()

        function reportIngestProgress(progressFcn, fraction)
            % REPORTINGESTPROGRESS - call an ingest_epochfiles ProgressFcn, safely
            %
            % ndi.daq.reader.mfdaq.reportIngestProgress(PROGRESSFCN, FRACTION)
            %
            % Calls PROGRESSFCN(FRACTION) if PROGRESSFCN is not empty. Progress
            % reporting must never break an ingest, so an error becomes a warning.
            %
            if isempty(progressFcn)
                return;
            end
            try
                progressFcn(min(max(fraction,0),1));
            catch ME
                warning('NDI:daq:ingest:progressFailed', ...
                    'Progress reporting failed: %s', ME.message);
            end
        end % reportIngestProgress()

    end % methods(Static)
end % classdef
