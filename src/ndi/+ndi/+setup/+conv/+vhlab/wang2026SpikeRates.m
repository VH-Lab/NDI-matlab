function rates = wang2026SpikeRates(spikeTimes, windows)
% WANG2026SPIKERATES - firing rate in each of a set of time windows
%
% RATES = ndi.setup.conv.vhlab.wang2026SpikeRates(SPIKETIMES, WINDOWS)
%
% Returns, for each row [T0 T1] of the N x 2 matrix WINDOWS, the number of
% SPIKETIMES with T0 <= t <= T1 divided by T1 - T0 (spikes/s), as in Shen Wang's
% original analysis. RATES is an N x 1 vector; a window with T1 <= T0 gives NaN.
%
% Example:
%   ndi.setup.conv.vhlab.wang2026SpikeRates([0.1 0.2 1.5], [0 1; 1 2]) % [2; 1]
%
% See also: ndi.setup.conv.vhlab.wang2026ResponseWindows

    arguments
        spikeTimes (:,1) double
        windows (:,2) double
    end
    rates = nan(size(windows, 1), 1);
    for i = 1:size(windows, 1)
        duration = windows(i, 2) - windows(i, 1);
        if duration > 0
            rates(i) = sum(spikeTimes >= windows(i, 1) & spikeTimes <= windows(i, 2)) / duration;
        end
    end
end
