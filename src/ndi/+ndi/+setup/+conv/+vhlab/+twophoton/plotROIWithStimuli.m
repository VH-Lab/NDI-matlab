function [fig, roi] = plotROIWithStimuli(S, epoch, options)
% PLOTROIWITHSTIMULI - Plot the time series of ROI elements with the stimulus periods
%
% [FIG, ROI] = PLOTROIWITHSTIMULI(S, EPOCH, ...)
%
% Plots the time series of one or more ROI elements of the ndi.session.dir S
% in the epoch (recording) EPOCH (for example 't00003'), with time converted
% to the clock of the visual stimulator, and shades the periods when a
% stimulus was on. Each shaded period is labeled with its stimulus id.
%
% This is a check of the synchronization between the two-photon frames and
% the stimulus: if it is right, the signal of a responsive cell rises during
% some stimuli and not before them.
%
% By default, the ROI elements that were drawn in EPOCH (those whose names
% end with EPOCH) are used, and the first 'NumROIs' of these are plotted, one
% axes each. FIG is the figure and ROI is a cell array of the elements that
% were plotted.
%
% This function takes name/value pairs that modify its behavior:
% |-----------------------|----------------------------------------------------|
% | 'ROIName' ("")        | Plot only the ROI element(s) with this name (a     |
% |                       | string or string array, e.g.                       |
% |                       | "cell_12_ref_t00003").                             |
% | 'NumROIs' (4)         | The number of ROI elements to plot when 'ROIName'  |
% |                       | is not given.                                      |
% | 'LabelStimuli' (true) | Write the stimulus id above each stimulus period.  |
% |-----------------------|----------------------------------------------------|
%
% Example:
%   ndi.setup.conv.vhlab.twophoton.plotROIWithStimuli(S, 't00003');
%
% See also: ndi.setup.conv.vhlab.twophoton.checkStackROISync

    arguments
        S (1,1) ndi.session.dir
        epoch (1,:) char
        options.ROIName (1,:) string = ""
        options.NumROIs (1,1) double {mustBePositive, mustBeInteger} = 4
        options.LabelStimuli (1,1) logical = true
    end

    stim = S.getprobes('type', 'stimulator');
    if isempty(stim)
        error('ndi:setup:conv:vhlab:twophoton:plotROIWithStimuli:NoStimulator', ...
            'The session has no stimulator probe.');
    end
    stim = stim{1};

    rois = S.getelements('element.type', 'roi');
    names = cellfun(@(r) string(r.name), rois);
    if any(options.ROIName ~= "")
        keep = ismember(names, options.ROIName);
    else
        keep = endsWith(names, epoch);
        if ~any(keep) % no cell was drawn in this epoch; use any that has the epoch
            keep = true(size(names));
        end
    end
    rois = rois(keep);

    % keep the elements that have this epoch
    roi = {};
    for i = 1:numel(rois)
        et = rois{i}.epochtable();
        if any(strcmp(epoch, {et.epoch_id}))
            roi{end+1} = rois{i}; %#ok<AGROW>
        end
        if all(options.ROIName == "") && numel(roi) >= options.NumROIs
            break;
        end
    end
    if isempty(roi)
        error('ndi:setup:conv:vhlab:twophoton:plotROIWithStimuli:NoROIs', ...
            'No ROI element with epoch %s was found.', epoch);
    end

    [stimData, stimT] = stim.readtimeseries(epoch, -Inf, Inf);
    stimon = stimT.stimon(:);
    stimoff = stimT.stimoff(:);
    stimid = stimData.stimid(:);

    fig = figure;
    ax = gobjects(numel(roi), 1);
    for i = 1:numel(roi)
        [d, t, timeref] = roi{i}.readtimeseries(epoch, -Inf, Inf);
        [tStim, ~, msg] = S.syncgraph.time_convert(timeref, t, stim, ndi.time.clocktype('dev_local_time'));
        if isempty(tStim)
            error('ndi:setup:conv:vhlab:twophoton:plotROIWithStimuli:NoTimeConversion', ...
                'Could not convert the times of %s to the stimulus clock: %s', roi{i}.name, msg);
        end
        ax(i) = subplot(numel(roi), 1, i);
        plot(tStim, d, 'k');
        hold on;
        yl = ylim;
        for s = 1:numel(stimon)
            patch([stimon(s) stimoff(s) stimoff(s) stimon(s)], yl([1 1 2 2]), ...
                'b', 'FaceAlpha', 0.15, 'EdgeColor', 'none');
            if options.LabelStimuli && s <= numel(stimid)
                text(stimon(s), yl(2), int2str(stimid(s)), 'VerticalAlignment', 'top', 'FontSize', 7);
            end
        end
        ylim(yl);
        box off;
        ylabel('Raw fluorescence');
        title([roi{i}.name ' in ' epoch], 'Interpreter', 'none');
    end
    xlabel('Time on stimulus clock (s)');
    linkaxes(ax, 'x');
end
