function im = meanImage(probe, epoch, options)
% MEANIMAGE - A reference image of a two-photon imaging field, read from NDI
%
% IM = ndi.fun.data.meanImage(PROBE, EPOCH, ...)
%
% Reads the first frames of the recording EPOCH (for example 't00004') of the
% NDI imaging probe PROBE (an ndi.probe.image) and returns their mean as a
% matrix of doubles with one row per image row.
%
% This function takes name/value pairs that modify its behavior:
% |-----------------------|----------------------------------------------------|
% | 'NumFrames' (50)      | The number of frames to average, from the start of |
% |                       | the recording.                                     |
% | 'Channel' (1)         | The channel to read.                               |
% |-----------------------|----------------------------------------------------|
%
% See also: vis.oridir.cellmap.plotField

    arguments
        probe (1,1)
        epoch (1,:) char
        options.NumFrames (1,1) double {mustBePositive, mustBeInteger} = 50
        options.Channel (1,1) double {mustBePositive, mustBeInteger} = 1
    end

    n = min(options.NumFrames, probe.numframes(epoch));
    t = probe.samples2times(epoch, [1 n]);
    slack = 1e-6; % so that rounding does not drop the first or last frame
    frames = probe.readframes(epoch, t(1) - slack, t(2) + slack, 'SelectC', options.Channel);
    % frames are [Y X C Z T]
    frames = double(frames);
    im = mean(frames(:,:,1,1,:), 5);
end
