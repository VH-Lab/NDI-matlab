function [report, before, after] = checkIngestion(S, epoch, options)
% CHECKINGESTION - Check that a two-photon session reads the same after ingestion
%
% [REPORT, BEFORE, AFTER] = CHECKINGESTION(S, EPOCH, ...)
%
% Tests that the ndi.session.dir S can be read without its raw data files
% after it is ingested (see ndi.session/ingest). The steps are:
%
%   1. Read, from epoch (recording) EPOCH (for example 't00003'): the time
%      series of one ROI element with its times converted to the stimulus
%      clock; the stimulus on times, off times and ids; and the first few
%      two-photon frames and their times.
%   2. Ingest the session if it is not ingested ('Ingest' is true).
%   3. Copy the session's database (the '.ndi' folder) to an otherwise empty
%      temporary folder, where there are no raw data files, and open it there.
%   4. Read the same items from the copy and compare them with step 1.
%   5. Delete the copy.
%
% REPORT is a table with one row for each item, with the variables 'item',
% 'same' (true if the two readings are equal), 'maxDifference' (the largest
% absolute difference), and 'message' (an error from either reading). BEFORE
% and AFTER are structures with what was read in steps 1 and 4.
%
% Ingestion copies the raw data, including all two-photon frames, into the
% session's database, so it can take a long time and several gigabytes per
% experiment. The copy made in step 3 needs that much space again while the
% function runs.
%
% If the session was ingested before this function is called, step 1 also
% reads ingested data; a warning is given because the comparison then only
% shows that the copy can be read.
%
% This function takes name/value pairs that modify its behavior:
% |-----------------------|----------------------------------------------------|
% | 'Ingest' (true)       | Ingest the session if it is not ingested. If false |
% |                       | and it is not ingested, an error is generated.     |
% | 'ROIName' ("")        | The name of the ROI element to read. Default is    |
% |                       | the first one drawn in EPOCH.                      |
% | 'FrameSeconds' (3)    | Read the frames in this many seconds from the      |
% |                       | start of the epoch. Use 0 to skip the frames.      |
% | 'TempFolder'          | Where to make the copy.                            |
% |   (tempname)          |                                                    |
% | 'KeepCopy' (false)    | Do not delete the copy (its path is printed).      |
% |-----------------------|----------------------------------------------------|
%
% Example:
%   report = ndi.setup.conv.vhlab.twophoton.checkIngestion(S, 't00003');
%
% See also: ndi.session/ingest, ndi.setup.conv.vhlab.twophoton.checkStackROISync

    arguments
        S (1,1) ndi.session.dir
        epoch (1,:) char
        options.Ingest (1,1) logical = true
        options.ROIName (1,1) string = ""
        options.FrameSeconds (1,1) double {mustBeNonnegative} = 3
        options.TempFolder (1,:) char = tempname
        options.KeepCopy (1,1) logical = false
    end

    wasIngested = S.isIngested();
    if wasIngested
        warning('ndi:setup:conv:vhlab:twophoton:checkIngestion:AlreadyIngested', ...
            'The session is already ingested, so the first reading is not from the raw files.');
    end

    disp('Reading from the session...');
    before = readItems(S, epoch, options.ROIName, options.FrameSeconds);

    if ~wasIngested
        if ~options.Ingest
            error('ndi:setup:conv:vhlab:twophoton:checkIngestion:NotIngested', ...
                'The session is not ingested and ''Ingest'' is false.');
        end
        disp('Ingesting the session (this can take a long time)...');
        [b, errmsg] = S.ingest();
        if ~b
            error('ndi:setup:conv:vhlab:twophoton:checkIngestion:IngestFailed', ...
                'Ingestion failed: %s', errmsg);
        end
    end

    [~, expName] = fileparts(S.getpath());
    copyPath = fullfile(options.TempFolder, expName);
    disp(['Copying the database to ' copyPath '...']);
    if ~isfolder(copyPath)
        mkdir(copyPath);
    end
    [ok, msg] = copyfile(fullfile(S.getpath(), '.ndi'), fullfile(copyPath, '.ndi'));
    if ~ok
        error('ndi:setup:conv:vhlab:twophoton:checkIngestion:CopyFailed', ...
            'Could not copy the database: %s', msg);
    end

    disp('Reading from the copy, which has no raw data files...');
    S2 = ndi.session.dir(copyPath);
    after = readItems(S2, epoch, string(before.roiName), options.FrameSeconds);
    clear S2;

    if options.KeepCopy
        disp(['The copy is in ' copyPath '.']);
    else
        try
            rmdir(options.TempFolder, 's');
        catch
            warning('ndi:setup:conv:vhlab:twophoton:checkIngestion:CleanupFailed', ...
                'Could not delete %s.', options.TempFolder);
        end
    end

    items = ["roiTime"; "roiData"; "stimOn"; "stimOff"; "stimId"; "frameTime"; "frames"];
    same = false(numel(items), 1);
    maxDifference = NaN(numel(items), 1);
    message = strings(numel(items), 1);
    for i = 1:numel(items)
        a = double(before.(items(i)));
        b = double(after.(items(i)));
        message(i) = strtrim(before.messages.(items(i)) + " " + after.messages.(items(i)));
        if message(i) ~= ""
            continue;
        end
        if ~isequal(size(a), size(b))
            message(i) = "sizes differ: " + mat2str(size(a)) + " and " + mat2str(size(b));
            continue;
        end
        if isempty(a)
            if items(i) == "frames" || items(i) == "frameTime"
                message(i) = "not read";
            else
                message(i) = "empty";
            end
            same(i) = true;
            continue;
        end
        maxDifference(i) = max(abs(a(:) - b(:)));
        same(i) = isequaln(a, b);
    end
    report = table(items, same, maxDifference, message, 'VariableNames', ...
        {'item', 'same', 'maxDifference', 'message'});
    disp(report);
end

function r = readItems(S, epoch, roiName, frameSeconds)
% READITEMS - read the items that are compared, noting any errors
    r = struct('roiName', '', 'roiTime', [], 'roiData', [], 'stimOn', [], 'stimOff', [], ...
        'stimId', [], 'frameTime', [], 'frames', []);
    r.messages = struct('roiTime', "", 'roiData', "", 'stimOn', "", 'stimOff', "", ...
        'stimId', "", 'frameTime', "", 'frames', "");

    stim = [];
    try
        stim = S.getprobes('type', 'stimulator');
        stim = stim{1};
        [stimData, stimT] = stim.readtimeseries(epoch, -Inf, Inf);
        r.stimOn = stimT.stimon(:);
        r.stimOff = stimT.stimoff(:);
        r.stimId = stimData.stimid(:);
    catch ME
        r.messages.stimOn = "error: " + string(ME.message);
        r.messages.stimOff = r.messages.stimOn;
        r.messages.stimId = r.messages.stimOn;
    end

    try
        rois = S.getelements('element.type', 'roi');
        names = cellfun(@(x) string(x.name), rois);
        if roiName ~= ""
            index = find(names == roiName, 1);
        else
            index = find(endsWith(names, epoch), 1);
        end
        if isempty(index)
            error('No ROI element was found for epoch %s.', epoch);
        end
        roi = rois{index};
        r.roiName = roi.name;
        [d, t, timeref] = roi.readtimeseries(epoch, -Inf, Inf);
        r.roiData = d;
        [tStim, ~, msg] = S.syncgraph.time_convert(timeref, t, stim, ndi.time.clocktype('dev_local_time'));
        if isempty(tStim)
            error('No time conversion to the stimulus clock: %s', msg);
        end
        r.roiTime = tStim;
    catch ME
        if isempty(r.roiData)
            r.messages.roiData = "error: " + string(ME.message);
        end
        r.messages.roiTime = "error: " + string(ME.message);
    end

    if frameSeconds > 0
        try
            p = S.getprobes('type', 'two-photon-imaging');
            probe = [];
            for i = 1:numel(p)
                et = p{i}.epochtable();
                k = find(strcmp(epoch, {et.epoch_id}), 1);
                if ~isempty(k)
                    probe = p{i};
                    t0t1 = et(k).t0_t1;
                    if iscell(t0t1), t0t1 = t0t1{1}; end
                    break;
                end
            end
            if isempty(probe)
                error('No two-photon imaging probe has epoch %s.', epoch);
            end
            [r.frames, r.frameTime] = probe.readframes(epoch, t0t1(1), t0t1(1) + frameSeconds);
        catch ME
            r.messages.frames = "error: " + string(ME.message);
            r.messages.frameTime = r.messages.frames;
        end
    end
end
