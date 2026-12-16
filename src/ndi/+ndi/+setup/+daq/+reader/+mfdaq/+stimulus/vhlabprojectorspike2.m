% NDI_DAQREADER_MFDAQ_STIMULUS_VHLABPROJECTORSPIKE2 - Device object for a second (projector) vhlab stimulus computer
%
% In some vhlab experiments a second stimulus computer, running its own copy of
% NewStim with its own settings, drives an LCD projector that delivers patterned
% light to the cortex (for example, the optogenetic stimulation of ProjectorScope 2
% in Wang, Palmigiano, Miller and Van Hooser 2026). RunScriptRemote sends it an
% "alternate" stimulus script ('alt_script') with the same number of stimuli in the
% same display order as the visual stimulus script, and the projector computer waits
% for a trigger from the visual stimulus computer before each stimulus
% (NewStimTriggeredStimPresentation). It saves its record as 'stims_alt.mat'
% (saveScript, MTI2, start) in the epoch directory, next to the visual stimulus
% computer's 'stims.mat'.
%
% The projector computer's clock is not recorded by Spike2, so each projector
% stimulus is placed by pairing it with the visual stimulus with the same index:
% its onset is the visual stimulus's onset in 'stimtimes.txt' (Spike2 time), and
% its offset, setup, clear and frame times are the projector computer's own times
% relative to its onset. The latency of the trigger from the visual stimulus
% computer to the projector (a frame or so) is not measured and is not included.
%
% This device produces the following event channels in each epoch:
%
% Channel name:   | Signal description:
% ----------------|------------------------------------------
% mk1             | stimulus on/off
% mk2             | stimid
% mk3             | stimulus open/close
% e1              | frame times of the projector
% e2              | vertical refresh trigger (not recorded; empty)
% e3              | pretime trigger
%

classdef vhlabprojectorspike2 < ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2

    methods
        function obj = vhlabprojectorspike2(varargin)
            % ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2 - Create a new projector stimulus DAQ reader
            %
            %  D = ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2(...)
            %
            obj = obj@ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2(varargin{:});
        end % vhlabprojectorspike2()

        function [timestamps,data] = readevents_epochsamples_native(obj, channeltype, channel, epochfiles, t0, t1)
            %  READEVENTS_EPOCHSAMPLES_NATIVE - read events or markers of specified channels for a specified epoch
            %
            %  [TIMESTAMPS, DATA] = READEVENTS_EPOCHSAMPLES_NATIVE(SELF, CHANNELTYPE, CHANNEL, EPOCHFILES, T0, T1)
            %
            %  See ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2/readevents_epochsamples_native.
            %
            if ~iscell(channeltype)
                channeltype = repmat({channeltype},numel(channel),1);
            end
            [ev, epochName] = ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.projectorEvents(epochfiles);

            timestamps = {};
            data = {};
            for i=1:numel(channel)
                switch (ndi.daq.system.mfdaq.mfdaq_prefix(channeltype{i}))
                    case 'mk'
                        switch channel(i)
                            case 1
                                time1 = [ev.onset(:)' ; ev.offset(:)'];
                                data1 = [ones(size(ev.onset(:)')) ; -1*ones(size(ev.offset(:)'))];
                            case 2
                                time1 = ev.onset(:)';
                                data1 = ev.stimid(:)';
                            case 3
                                time1 = [ev.setup(:)' ; ev.clear(:)'];
                                data1 = [ones(size(ev.setup(:)')) ; -1*ones(size(ev.clear(:)'))];
                            otherwise
                                error('ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:UnknownChannel', ...
                                    'Unknown marker channel mk%d in epoch %s.', channel(i), epochName);
                        end
                        timestamps{end+1} = time1(:); %#ok<AGROW>
                        data{end+1} = data1(:); %#ok<AGROW>
                    case 'e'
                        switch channel(i)
                            case 1
                                timestamps{end+1} = ev.frames(:); %#ok<AGROW>
                            case 2
                                timestamps{end+1} = zeros(0,1); %#ok<AGROW>
                            case 3
                                timestamps{end+1} = ev.setup(:); %#ok<AGROW>
                            otherwise
                                error('ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:UnknownChannel', ...
                                    'Unknown event channel e%d in epoch %s.', channel(i), epochName);
                        end
                        data{end+1} = ones(size(timestamps{end})); %#ok<AGROW>
                    case 'md'
                    otherwise
                        error('ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:UnknownChannel', ...
                            'Unknown channel type %s.', channeltype{i});
                end
            end

            for i=1:numel(timestamps)
                inds_here = find(timestamps{i}>=t0 & timestamps{i}<=t1);
                timestamps{i} = timestamps{i}(inds_here);
                data{i} = data{i}(inds_here);
            end

            if numel(data)==1 % if only 1 channel entry to return, make it non-cell
                timestamps = timestamps{1};
                data = data{1};
            end
        end % readevents_epochsamples_native()
    end % methods

    methods (Static)
        function [ev, epochName] = projectorEvents(epochfiles)
            % PROJECTOREVENTS - the times of the projector stimuli of an epoch, in Spike2 time
            %
            % [EV, EPOCHNAME] = ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.projectorEvents(EPOCHFILES)
            %
            % EV is a structure with the fields onset, offset, setup, clear (one entry
            % per stimulus presentation), stimid, and frames (all frame times).
            % EPOCHFILES must include 'stimtimes.txt' and 'stims_alt.mat'.
            %
            [~, names, exts] = cellfun(@fileparts, epochfiles, 'UniformOutput', false);
            altIndex = find(strcmp(strcat(names, exts), 'stims_alt.mat'), 1);
            timesIndex = find(strcmp(strcat(names, exts), 'stimtimes.txt'), 1);
            if isempty(altIndex) || isempty(timesIndex)
                error('ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:MissingFiles', ...
                    'The epoch files must include stimtimes.txt and stims_alt.mat.');
            end
            pathname = fileparts(epochfiles{timesIndex});
            [~, epochName] = fileparts(pathname);

            [stimid, stimtimes] = read_stimtimes_txt(pathname);
            g = load(epochfiles{altIndex}, '-mat');
            mti = g.MTI2;
            mappingfile1 = fullfile(pathname, 'stimtimes2stimtimes_mapping.txt');
            if isfile(mappingfile1)
                mapping = load(mappingfile1, '-ascii');
                stimid = stimid(vlt.data.dropnan(mapping));
                stimtimes = stimtimes(vlt.data.dropnan(mapping));
            end
            mappingfile2 = fullfile(pathname, 'mti2stimtimes_mapping.txt');
            if isfile(mappingfile2)
                mapping = load(mappingfile2, '-ascii');
                mti = mti(vlt.data.dropnan(mapping));
            end

            n = numel(mti);
            if n ~= numel(stimtimes)
                error('ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:CountMismatch', ...
                    ['Epoch %s: the projector record (stims_alt.mat) has %d stimulus presentations but ' ...
                    'stimtimes.txt has %d triggers.'], epochName, n, numel(stimtimes));
            end

            ev.onset = stimtimes(:);
            ev.offset = nan(n,1);
            ev.setup = nan(n,1);
            ev.clear = nan(n,1);
            ev.stimid = nan(n,1);
            frames = cell(n,1);
            for i=1:n
                if stimid(i) ~= mod(mti{i}.stimid, 256)
                    error('ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:StimulusMismatch', ...
                        ['Epoch %s: projector stimulus number %d does not line up with the visual stimulus ' ...
                        'triggers: Spike2 says %d while the projector computer says %d.'], ...
                        epochName, i, stimid(i), mti{i}.stimid);
                end
                ev.stimid(i) = mti{i}.stimid;
                % spike2time = projector computer time + timeshift
                timeshift = stimtimes(i) - mti{i}.startStopTimes(2);
                ev.offset(i) = mti{i}.startStopTimes(3) + timeshift;
                ev.setup(i) = mti{i}.startStopTimes(1) + timeshift;
                ev.clear(i) = mti{i}.startStopTimes(4) + timeshift;
                if isfield(mti{i}, 'frameTimes')
                    frames{i} = mti{i}.frameTimes(:) + timeshift;
                end
            end
            ev.frames = cat(1, frames{:});
        end % projectorEvents()
    end % static methods
end
