classdef MockPulseReader < handle
    % MOCKPULSEREADER - stand-in for an ndi.daq.reader.mfdaq in sync rule tests
    %
    % Reads event times for channel N from the epoch file whose name ends in
    % '_chN.pulses' (one time per line). Used to test the daqreader_ch1 /
    % daqreader_ch2 options of ndi.time.syncrule.randomPulses, which read a
    % sync channel with a reader other than the DAQ system's own.

    methods
        function [timestamps, data] = readevents_epochsamples(~, channeltype, channel, epochfiles, ~, ~)
            if iscell(channeltype), channeltype = channeltype{1}; end %#ok<NASGU>
            suffix = sprintf('_ch%d.pulses', channel);
            timestamps = [];
            for i = 1:numel(epochfiles)
                if endsWith(epochfiles{i}, suffix)
                    timestamps = readmatrix(epochfiles{i}, 'FileType', 'text');
                    timestamps = timestamps(:);
                end
            end
            data = ones(size(timestamps));
        end
    end
end
