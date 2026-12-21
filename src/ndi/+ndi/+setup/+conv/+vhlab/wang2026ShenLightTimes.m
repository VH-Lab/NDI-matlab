function [lightOnset, lightOffset] = wang2026ShenLightTimes(visualOnset, projectorOnset, projectorOffset)
% WANG2026SHENLIGHTTIMES - projector (light) onsets and offsets as Shen Wang's time correction placed them
%
% [LIGHTONSET, LIGHTOFFSET] = ndi.setup.conv.vhlab.wang2026ShenLightTimes(VISUALONSET, ...
%     PROJECTORONSET, PROJECTOROFFSET)
%
% Returns the light onsets and offsets of the N stimulus presentations of one
% epoch as Shen Wang's analysis computed them. VISUALONSET are the Spike2
% trigger times of the visual stimuli (the times in stimtimes.txt, which are
% NDI's visual onsets), and PROJECTORONSET and PROJECTOROFFSET are NDI's
% projector onsets and offsets on the same clock, all N x 1 in presentation
% order.
%
% Shen's sheetlet corrects the projector times (stims_alt.mat) with
% tpcorrectmti_Shen.m against the visual triggers. That function fits the
% projector clock to the triggers (polyfit of the projector onsets against
% stimtimes.txt), but keeps only the slope: it places the first projector
% onset on the first trigger and every later time at the fitted rate from
% there. The light onset of presentation i is then
%
%     VISUALONSET(1) + q * (PROJECTORONSET(i) - PROJECTORONSET(1))
%
% with q the slope of the line fit of the projector onsets against the visual
% onsets (NDI's projector times are themselves a line fit of the projector
% clock, so this is the same as Shen's fit of the raw projector times). The
% offsets are corrected the same way. Shen's saved tables of 2017-05-19,
% 2017-05-30 and 2017-06-08 count spikes from LIGHTONSET + 0.5 s to
% LIGHTOFFSET.
%
% Example:
%   [on, off] = ndi.setup.conv.vhlab.wang2026ShenLightTimes([10; 20], [9.9; 19.9], [10.9; 20.9]);
%   % on = [10; 20], off = [11; 21]
%
% See also: ndi.setup.conv.vhlab.wang2026ResponseWindows, ndi.setup.conv.vhlab.wang2026Responses

    arguments
        visualOnset (:,1) double
        projectorOnset (:,1) double
        projectorOffset (:,1) double
    end

    n = numel(visualOnset);
    if numel(projectorOnset) ~= n || numel(projectorOffset) ~= n
        error('ndi:setup:conv:vhlab:wang2026ShenLightTimes:SizeMismatch', ...
            'All inputs must have one entry per stimulus presentation.');
    end
    if n == 0
        lightOnset = zeros(0, 1);
        lightOffset = zeros(0, 1);
        return;
    end

    q = 1;
    if n > 1
        p = polyfit(projectorOnset - projectorOnset(1), visualOnset - visualOnset(1), 1);
        q = p(1);
    end
    lightOnset = visualOnset(1) + q * (projectorOnset - projectorOnset(1));
    lightOffset = visualOnset(1) + q * (projectorOffset - projectorOnset(1));
end
