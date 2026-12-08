function report = checkStackROISync(S, stackFile, options)
% CHECKSTACKROISYNC - Compare imported ROI time series with the data saved by analyzetpstack
%
% REPORT = CHECKSTACKROISYNC(S, STACKFILE, ...)
%
% Checks the ROI elements that ndi.setup.conv.vhlab.twophoton.importStackROIs
% made in the ndi.session.dir S from the analyzetpstack file STACKFILE (for
% example '/data/2006-11-30/analysis/scratch/site1.stack').
%
% For each ROI element and recording (epoch) that is checked, the time series
% is read through NDI, its times are converted to the clock of the visual
% stimulator with the session's synchronization graph, and the times and data
% are compared with those in the raw data file that analyzetpstack saved
% (where times are in the units of the stimulus clock). If the import and the
% synchronization rule are working, the differences are near 0 (the times
% differ only by rounding error).
%
% REPORT is a table with one row per ROI element and epoch, with the variables
% 'elementName', 'epochid', 'numSamples', 'maxTimeDifference' (seconds),
% 'maxDataDifference', and 'message' (the reason if the comparison could not
% be made). A summary is printed.
%
% Note that this check shows that the conversion between clocks is
% self-consistent. To see that stimulus times fall where the cells respond,
% see ndi.setup.conv.vhlab.twophoton.plotROIWithStimuli.
%
% This function requires vhlab-TwoPhoton-matlab (tpStackSavedFilenames) on the
% Matlab path.
%
% This function takes name/value pairs that modify its behavior:
% |-----------------------|----------------------------------------------------|
% | 'Epochs' ({})         | Only check these epochs. Default is all epochs of  |
% |                       | each ROI element.                                  |
% | 'MaxElements' (10)    | Check at most this many ROI elements, spread       |
% |                       | evenly over the elements. Use Inf for all.         |
% | 'Verbose' (true)      | Print a summary.                                   |
% |-----------------------|----------------------------------------------------|
%
% Example:
%   report = ndi.setup.conv.vhlab.twophoton.checkStackROISync(S, ...
%       fullfile(S.getpath(), 'analysis', 'scratch', 'site1.stack'));
%
% See also: ndi.setup.conv.vhlab.twophoton.importStackROIs,
%   ndi.setup.conv.vhlab.twophoton.plotROIWithStimuli

    arguments
        S (1,1) ndi.session.dir
        stackFile (1,:) char {mustBeFile}
        options.Epochs cell = {}
        options.MaxElements (1,1) double {mustBePositive} = 10
        options.Verbose (1,1) logical = true
    end

    if isempty(which('tpStackSavedFilenames'))
        error('ndi:setup:conv:vhlab:twophoton:checkStackROISync:MissingTwoPhoton', ...
            'tpStackSavedFilenames (vhlab-TwoPhoton-matlab) must be on the path.');
    end

    stim = S.getprobes('type', 'stimulator');
    if isempty(stim)
        error('ndi:setup:conv:vhlab:twophoton:checkStackROISync:NoStimulator', ...
            'The session has no stimulator probe.');
    end
    stim = stim{1};

    rois = S.getelements('element.type', 'roi');
    if isempty(rois)
        error('ndi:setup:conv:vhlab:twophoton:checkStackROISync:NoROIs', ...
            'The session has no elements of type ''roi''.');
    end
    if numel(rois) > options.MaxElements
        rois = rois(unique(round(linspace(1, numel(rois), options.MaxElements))));
    end

    rawCache = containers.Map('KeyType', 'char', 'ValueType', 'any');

    elementName = strings(0,1); epochid = strings(0,1); message = strings(0,1);
    numSamples = []; maxTimeDifference = []; maxDataDifference = [];

    for i = 1:numel(rois)
        et = rois{i}.epochtable();
        cellName = strrep(rois{i}.name, '_', ' '); % the analyzetpstack name
        for e = 1:numel(et)
            epoch = et(e).epoch_id;
            if ~isempty(options.Epochs) && ~any(strcmp(epoch, options.Epochs))
                continue;
            end
            elementName(end+1,1) = string(rois{i}.name); %#ok<AGROW>
            epochid(end+1,1) = string(epoch); %#ok<AGROW>
            numSamples(end+1,1) = NaN; %#ok<AGROW>
            maxTimeDifference(end+1,1) = NaN; %#ok<AGROW>
            maxDataDifference(end+1,1) = NaN; %#ok<AGROW>
            message(end+1,1) = ""; %#ok<AGROW>
            try
                if ~isKey(rawCache, epoch)
                    [~, rawFile] = tpStackSavedFilenames(stackFile, epoch, S.getpath());
                    if isempty(rawFile)
                        rawCache(epoch) = [];
                    else
                        rawCache(epoch) = load(rawFile, '-mat');
                    end
                end
                raw = rawCache(epoch);
                if isempty(raw)
                    message(end) = "no raw data file";
                    continue;
                end
                k = find(strcmp(cellName, raw.listofcellnames), 1);
                if isempty(k)
                    message(end) = "cell is not in the raw data file";
                    continue;
                end
                [d, t, timeref] = rois{i}.readtimeseries(epoch, -Inf, Inf);
                [tStim, ~, msg] = S.syncgraph.time_convert(timeref, t, stim, ...
                    ndi.time.clocktype('dev_local_time'));
                if isempty(tStim)
                    message(end) = "no time conversion: " + string(msg);
                    continue;
                end
                numSamples(end) = numel(t);
                % Frames with no time in the raw data file are either left out of
                % the element or have a time that the importer filled in.
                good = ~isnan(raw.t{k}(:));
                rawT = raw.t{k}(:);
                rawD = raw.data{k}(:);
                if numel(t) == sum(good)
                    rawT = rawT(good);
                    rawD = rawD(good);
                    good = true(size(rawT));
                elseif numel(t) ~= numel(rawT)
                    message(end) = "number of samples differs from the raw data file (" + numel(rawT) + ")";
                    continue;
                end
                tStim = tStim(:);
                d = d(:);
                maxTimeDifference(end) = max(abs(tStim(good) - rawT(good)));
                maxDataDifference(end) = max(abs(d - rawD));
            catch ME
                message(end) = "error: " + string(ME.message);
            end
        end
    end

    report = table(elementName, epochid, numSamples, maxTimeDifference, maxDataDifference, message);

    if options.Verbose
        good = message == "";
        fprintf('Checked %d ROI element(s), %d element/epoch pairs; %d could not be compared.\n', ...
            numel(rois), height(report), sum(~good));
        if any(good)
            fprintf('Largest time difference: %g s\n', max(maxTimeDifference(good)));
            fprintf('Largest data difference: %g\n', max(maxDataDifference(good)));
        end
        if any(~good)
            disp(report(~good, {'elementName', 'epochid', 'message'}));
        end
    end
end
