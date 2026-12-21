function windows = wang2026ResponseWindows(visualOnset, visualOffset, lightDuration, stimid, options)
% WANG2026RESPONSEWINDOWS - spike-counting windows of Wang et al. (2026), as in Shen Wang's code
%
% WINDOWS = ndi.setup.conv.vhlab.wang2026ResponseWindows(VISUALONSET, VISUALOFFSET, ...
%     LIGHTDURATION, STIMID, ...)
%
% Returns an N x 2 matrix with the start and end of the window in which spikes
% are counted for each of N stimulus presentations. VISUALONSET and VISUALOFFSET
% are the onsets and offsets of the visual stimuli, LIGHTDURATION is how long the
% projector (optogenetic) light was on in the same presentation, and STIMID is the
% visual stimulus number of each presentation. All are vectors of length N; times
% are in seconds on any one clock.
%
% The windows reproduce Shen Wang's original analysis
% (vhlab-ssncontext-matlab/legacy/Shen_packages):
%
% 'light' (CrossSuppressionTable.m; the default):
%     from 0.5 s after the visual onset to the visual onset + LIGHTDURATION,
%     for the blank as for every other stimulus. The archived
%     CrossSuppressionTable.m ends the blank's window at the visual offset
%     instead, and the tables Shen saved (and the paper's table_3_1.xls) were
%     not all made that way: from 2017-05-19 on, his blank trial rates are whole
%     multiples of 1/0.52 spikes/s, i.e. counts in a window that ends with the
%     ~1 s light, not with the 2 s visual stimulus; on 2017-02-17 they fit the
%     archived code's window, which BlankEnd "visualOffset" gives. The
%     shenBlankEnd variable of ndi.setup.conv.vhlab.wang2026ExperimentTable
%     says which each day needs.
%     On 2017-06-02 Shen's tables were made with an earlier version of
%     CrossSuppressionTable.m, whose code survives as comments in the archived
%     file: no 0.5 s skip (LightOnsetSkip 0), and the stimuli shown with a
%     black projector image (visual stimulation only; table rows 66-89, i.e.
%     stimuli 65-88, of a 137-stimulus run) and the blank counted to the visual
%     offset. VisualOnlyStimuli and BlankEnd "visualOffset" give those.
%     On 2017-05-19, 2017-05-30 and 2017-06-08 Shen's saved tables count
%     from the light onset + 0.5 s to the light offset, with the projector
%     times as his time correction placed them
%     (ndi.setup.conv.vhlab.wang2026ShenLightTimes), not from the visual
%     onset: pass those onsets as LightOnset.
%
% 'afterLight' (CrossSuppressionTable_after1s.m):
%     for the stimuli in AfterLightStimuli and for the blank, from the visual
%     onset + LIGHTDURATION to the visual offset; for any other stimulus, from the
%     visual onset to the visual onset + LIGHTDURATION.
%
% Without LightOnset both assume that the light comes on with the visual stimulus. In these
% experiments the projector computer was triggered at the start of the visual
% stimulus's 0.5 s pre-time and showed its mask after its own 0.42 s pre-time, so
% the light came on about 0.08 s before the grating.
%
% This function also takes name/value pairs:
% |---------------------------|--------------------------------------------------|
% | Window ("light")          | "light" or "afterLight" (see above)              |
% | BlankStimid (max(STIMID)) | The stimulus number of the blank (in NewStim,    |
% |                           |   the last stimulus of the script)               |
% | AfterLightStimuli (1:72)  | The stimuli counted after the light with         |
% |                           |   Window "afterLight" (in Shen's code, 1-72)     |
% | LightOnsetSkip (0.5)      | Time after the visual onset that the "light"     |
% |                           |   window starts                                  |
% | BlankEnd ("light")        | Where the blank's "light" window ends: "light"   |
% |                           |   (onset + LIGHTDURATION, as in Shen's saved     |
% |                           |   tables) or "visualOffset" (as in the archived  |
% |                           |   CrossSuppressionTable.m)                       |
% | VisualOnlyStimuli ([])    | Stimuli whose "light" window ends at the visual  |
% |                           |   offset, like the blank with BlankEnd           |
% |                           |   "visualOffset" (Shen's earlier code, for the   |
% |                           |   stimuli without light)                         |
% | LightOnset ([])           | N x 1 light onsets; if given, the "light"        |
% |                           |   window runs from LightOnset + LightOnsetSkip   |
% |                           |   to LightOnset + LIGHTDURATION instead of       |
% |                           |   starting from the visual onset                 |
%
% Example:
%   w = ndi.setup.conv.vhlab.wang2026ResponseWindows([10 20], [12 22], [1 1], [1 2]);
%   % w = [10.5 11; 20.5 21] (stimulus 2 is the blank)
%
% See also: ndi.setup.conv.vhlab.wang2026Responses

    arguments
        visualOnset (:,1) double
        visualOffset (:,1) double
        lightDuration (:,1) double
        stimid (:,1) double
        options.Window (1,1) string {mustBeMember(options.Window, ["light", "afterLight"])} = "light"
        options.BlankStimid double {mustBeScalarOrEmpty} = []
        options.AfterLightStimuli (1,:) double = 1:72
        options.LightOnsetSkip (1,1) double {mustBeNonnegative} = 0.5
        options.BlankEnd (1,1) string {mustBeMember(options.BlankEnd, ["light", "visualOffset"])} = "light"
        options.VisualOnlyStimuli (1,:) double = []
        options.LightOnset (:,1) double = []
    end

    n = numel(visualOnset);
    if numel(visualOffset) ~= n || numel(lightDuration) ~= n || numel(stimid) ~= n
        error('ndi:setup:conv:vhlab:wang2026ResponseWindows:SizeMismatch', ...
            'All inputs must have one entry per stimulus presentation.');
    end

    lightOnset = visualOnset;
    if ~isempty(options.LightOnset)
        if numel(options.LightOnset) ~= n
            error('ndi:setup:conv:vhlab:wang2026ResponseWindows:SizeMismatch', ...
                'LightOnset must have one entry per stimulus presentation.');
        end
        lightOnset = options.LightOnset;
    end

    blankStimid = options.BlankStimid;
    if isempty(blankStimid)
        blankStimid = max(stimid);
    end
    isBlank = stimid == blankStimid;

    windows = nan(numel(visualOnset), 2);
    switch options.Window
        case "light"
            windows(:, 1) = lightOnset + options.LightOnsetSkip;
            windows(:, 2) = lightOnset + lightDuration;
            if options.BlankEnd == "visualOffset"
                windows(isBlank, 2) = visualOffset(isBlank);
            end
            visualOnly = ~isBlank & ismember(stimid, options.VisualOnlyStimuli);
            windows(visualOnly, 2) = visualOffset(visualOnly);
        case "afterLight"
            after = isBlank | ismember(stimid, options.AfterLightStimuli);
            windows(after, 1) = visualOnset(after) + lightDuration(after);
            windows(after, 2) = visualOffset(after);
            windows(~after, 1) = visualOnset(~after);
            windows(~after, 2) = visualOnset(~after) + lightDuration(~after);
    end
end

