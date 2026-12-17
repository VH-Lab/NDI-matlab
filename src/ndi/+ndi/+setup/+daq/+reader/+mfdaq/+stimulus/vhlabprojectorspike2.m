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
% The projector computer's clock is not recorded by Spike2. Each projector
% stimulus is paired with the visual stimulus with the same index (the counts and
% stimulus ids must agree), and the projector computer's clock is mapped to Spike2
% time with a straight line (offset and rate) fit to pairs of matching times.
%
% The visual stimulus computer triggers the projector computer at the start of each
% visual stimulus's pre-stimulus time (NewStim's 'Stim_BGpre_trigger', which
% raises the pre-time line); the projector computer starts its own stimulus, with
% its own pre-time ('BGpretime' in its script), when it sees the trigger. So when
% the visual computer's 'stims.mat' is among the epoch files, the pairs are the
% start of each projector stimulus (startStopTimes(1)) and the start of the visual
% stimulus's pre-time in Spike2 time (its trigger in 'stimtimes.txt' minus its
% pre-time). The projector's onsets then keep their real offset from the visual
% onsets: in Wang et al. (2026) the projector's pre-time was 0.42 s and the visual
% stimulus's 0.5 s, so the light came on about 0.08 s before the grating. Without
% 'stims.mat', the projector onsets are paired with the visual triggers instead
% (a warning is given), which puts the light onset on the grating onset.
%
% The fit is robust: pairs more than 0.1 s off the line are left out of it. Each
% projector time (onset, offset, setup, clear, frames) is then mapped through the
% line, so a projector stimulus that started late (the projector computer did not
% always start on its trigger; in 2017-02-17 t00013 the first stimulus started
% about 9 s late) is placed where it happened, not on the trigger. The latency from
% the trigger to the projector's response (a few ms) is in the fitted offset and is
% not measured.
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

        function [timestamps,data] = readevents_epochsamples_native(~, channeltype, channel, epochfiles, t0, t1)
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

            timestamps = cell(1,numel(channel));
            data = cell(1,numel(channel));
            isEvent = true(1,numel(channel)); % metadata (md) channels return nothing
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
                        timestamps{i} = time1(:);
                        data{i} = data1(:);
                    case 'e'
                        switch channel(i)
                            case 1
                                timestamps{i} = ev.frames(:);
                            case 2
                                timestamps{i} = zeros(0,1);
                            case 3
                                timestamps{i} = ev.setup(:);
                            otherwise
                                error('ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:UnknownChannel', ...
                                    'Unknown event channel e%d in epoch %s.', channel(i), epochName);
                        end
                        data{i} = ones(size(timestamps{i}));
                    case 'md'
                        isEvent(i) = false;
                    otherwise
                        error('ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:UnknownChannel', ...
                            'Unknown channel type %s.', channeltype{i});
                end
            end

            timestamps = timestamps(isEvent);
            data = data(isEvent);
            for i=1:numel(timestamps)
                inds_here = find(timestamps{i}>=t0 & timestamps{i}<=t1);
                timestamps{i} = timestamps{i}(inds_here);
                data{i} = data{i}(inds_here);
            end

            if isscalar(data) % if only 1 channel entry to return, make it non-cell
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
            % per stimulus presentation), stimid, frames (all frame times), clockFit
            % (the line [rate offset] from the projector clock to Spike2 time) and
            % residual (the visual time minus the fitted projector time of each pair;
            % a projector stimulus that started late has a negative residual) and
            % anchor ("trigger" if the pairs are the trigger times, "onset" if they
            % are the onsets; see the class help).
            % EPOCHFILES must include 'stimtimes.txt' and 'stims_alt.mat'; if they
            % include the visual computer's 'stims.mat', the trigger times are used.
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

            [stimid, stimtimes] = ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.readStimtimes(epochfiles{timesIndex});
            g = load(epochfiles{altIndex}, '-mat');
            mti = g.MTI2;
            mappingfile1 = fullfile(pathname, 'stimtimes2stimtimes_mapping.txt');
            if isfile(mappingfile1)
                mapping = load(mappingfile1, '-ascii');
                stimid = stimid(mapping(~isnan(mapping)));
                stimtimes = stimtimes(mapping(~isnan(mapping)));
            end
            mappingfile2 = fullfile(pathname, 'mti2stimtimes_mapping.txt');
            if isfile(mappingfile2)
                mapping = load(mappingfile2, '-ascii');
                mti = mti(mapping(~isnan(mapping)));
            end

            % the visual stimulus computer's record, for the start of each pre-time
            visIndex = find(strcmp(strcat(names, exts), 'stims.mat'), 1);
            visMti = {};
            if ~isempty(visIndex)
                try
                    v = load(epochfiles{visIndex}, '-mat');
                    visMti = v.MTI2;
                catch
                    visMti = {};
                end
                if ~isempty(visMti) && isfile(mappingfile2)
                    visMti = visMti(mapping(~isnan(mapping)));
                end
            end

            n = numel(mti);
            if n ~= numel(stimtimes)
                error('ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:CountMismatch', ...
                    ['Epoch %s: the projector record (stims_alt.mat) has %d stimulus presentations but ' ...
                    'stimtimes.txt has %d triggers.'], epochName, n, numel(stimtimes));
            end

            ev.stimid = nan(n,1);
            altOnset = nan(n,1);
            for i=1:n
                if stimid(i) ~= mod(mti{i}.stimid, 256)
                    error('ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:StimulusMismatch', ...
                        ['Epoch %s: projector stimulus number %d does not line up with the visual stimulus ' ...
                        'triggers: Spike2 says %d while the projector computer says %d.'], ...
                        epochName, i, stimid(i), mti{i}.stimid);
                end
                ev.stimid(i) = mti{i}.stimid;
                altOnset(i) = mti{i}.startStopTimes(2);
            end

            if numel(visMti) == n
                ev.anchor = "trigger";
                altTime = nan(n,1);
                spike2Time = nan(n,1);
                for i=1:n
                    altTime(i) = mti{i}.startStopTimes(1);
                    spike2Time(i) = stimtimes(i) - (visMti{i}.startStopTimes(2) - visMti{i}.startStopTimes(1));
                end
            else
                ev.anchor = "onset";
                warning('ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:NoVisualRecord', ...
                    ['Epoch %s: no usable stims.mat from the visual stimulus computer; the projector ' ...
                    'onsets are placed on the visual stimulus onsets.'], epochName);
                altTime = altOnset;
                spike2Time = stimtimes(:);
            end
            [p, ev.residual] = ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.fitClock(altTime, spike2Time);
            toSpike2 = @(t) p(1)*t + p(2);
            ev.clockFit = p;

            ev.onset = toSpike2(altOnset);
            ev.offset = nan(n,1);
            ev.setup = nan(n,1);
            ev.clear = nan(n,1);
            frames = cell(n,1);
            for i=1:n
                ev.setup(i) = toSpike2(mti{i}.startStopTimes(1));
                ev.offset(i) = toSpike2(mti{i}.startStopTimes(3));
                ev.clear(i) = toSpike2(mti{i}.startStopTimes(4));
                if isfield(mti{i}, 'frameTimes')
                    frames{i} = toSpike2(mti{i}.frameTimes(:));
                end
            end
            ev.frames = cat(1, frames{:});
        end % projectorEvents()

        function [p, residual] = fitClock(altTimes, spike2Times, tolerance)
            % FITCLOCK - robust straight-line map from the projector clock to Spike2 time
            %
            % [P, RESIDUAL] = ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.fitClock(ALTTIMES, SPIKE2TIMES, [TOLERANCE])
            %
            % Fits SPIKE2TIMES = P(1)*ALTTIMES + P(2) to paired times, leaving out of
            % the fit the pairs that are more than TOLERANCE (default 0.1 s) off the
            % line (e.g., projector stimuli that started late). RESIDUAL is
            % SPIKE2TIMES minus the fitted line, for every pair; a projector stimulus
            % that started late has a negative residual.
            arguments
                altTimes (:,1) double
                spike2Times (:,1) double
                tolerance (1,1) double {mustBePositive} = 0.1
            end
            n = numel(altTimes);
            if n == 0
                p = [1 0];
                residual = zeros(0,1);
                return;
            elseif n == 1
                p = [1 spike2Times - altTimes];
                residual = 0;
                return;
            end
            % first guess: the median rate over consecutive pairs, robust to a few late stimuli
            rate = median(diff(spike2Times) ./ diff(altTimes));
            if ~isfinite(rate) || rate <= 0
                rate = 1;
            end
            offset = median(spike2Times - rate*altTimes);
            keep = abs(spike2Times - (rate*altTimes + offset)) <= tolerance;
            for iteration = 1:3
                if sum(keep) >= 3
                    p = polyfit(altTimes(keep), spike2Times(keep), 1);
                else
                    p = [rate median(spike2Times(keep) - rate*altTimes(keep))];
                end
                r = spike2Times - (p(1)*altTimes + p(2));
                newKeep = abs(r) <= tolerance;
                if isequal(newKeep, keep) || sum(newKeep) < 2
                    break;
                end
                keep = newKeep;
            end
            p = p(:)';
            residual = spike2Times - (p(1)*altTimes + p(2));
            if sum(keep) < n/2
                warning('ndi:setup:daq:reader:mfdaq:stimulus:vhlabprojectorspike2:PoorClockFit', ...
                    ['Only %d of %d projector stimuli are within %g s of the fitted clock; the projector ' ...
                    'times may be wrong.'], sum(keep), n, tolerance);
            end
        end % fitClock()

        function [stimid, stimtimes] = readStimtimes(filename)
            % READSTIMTIMES - read the stimulus numbers and onsets from a stimtimes.txt file
            %
            % [STIMID, STIMTIMES] = ndi.setup.daq.reader.mfdaq.stimulus.vhlabprojectorspike2.readStimtimes(FILENAME)
            %
            % Each line of a stimtimes.txt file holds a stimulus number, its onset
            % in Spike2 time and the times of its frames. STIMID and STIMTIMES are
            % column vectors with one entry per line that has at least 2 numbers.
            arguments
                filename (1,:) char {mustBeFile}
            end
            lines = splitlines(fileread(filename));
            stimid = nan(numel(lines),1);
            stimtimes = nan(numel(lines),1);
            for i=1:numel(lines)
                v = sscanf(lines{i}, '%f');
                if numel(v) >= 2
                    stimid(i) = v(1);
                    stimtimes(i) = v(2);
                end
            end
            keep = ~isnan(stimid);
            stimid = stimid(keep);
            stimtimes = stimtimes(keep);
        end % readStimtimes()
    end % static methods
end
