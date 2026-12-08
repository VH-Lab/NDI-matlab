function report = writeFrameSyncFiles(dirname, options)
% WRITEFRAMESYNCFILES - Write the files that synchronize two-photon frames with the stimulus clock
%
% REPORT = WRITEFRAMESYNCFILES(DIRNAME, ...)
%
% For each test directory of the experiment directory DIRNAME (for example
% '/data/2006-11-30/t00003') that has a 'twophotontimes.txt' file, writes the
% file 'vhprairieview2vhvis_spike2time.txt' in its first PrairieView
% acquisition directory (for example '/data/2006-11-30/t00003-001').
%
% 'twophotontimes.txt' holds the time of each two-photon frame in the units of
% the visual stimulus clock (the Spike2 record). The PrairieView configuration
% file holds the time of each frame in the units of the microscope's clock.
% The file written here has two numbers, SHIFT and SCALE, such that
%
%    stimulus_clock_time = SHIFT + SCALE * microscope_clock_time
%
% They are found by a linear fit of the two sets of frame times. The file is
% read by the ndi.time.syncrule.filefind rule that ndi.setup.fitzpatricklab
% adds to a session (DAQ system 'vhprairieview' to DAQ system 'vhvis_spike2').
%
% REPORT is a table with one row per test directory and the variables
% 'epochid', 'status', 'numTriggers' (the number of times in
% 'twophotontimes.txt'), 'numFrames' (the number of frame times in the
% PrairieView configuration), 'shift', 'scale', and 'maxResidual' (the largest
% disagreement, in seconds, between the fit and 'twophotontimes.txt').
% 'status' is "written", "exists", or the reason the directory was skipped.
%
% This function takes name/value pairs that modify its behavior:
% |-----------------------|----------------------------------------------------|
% | 'Overwrite' (false)   | Write the file even if it already exists.          |
% |-----------------------|----------------------------------------------------|
%
% See also: ndi.setup.fitzpatricklab, ndi.time.syncrule.filefind

    arguments
        dirname (1,:) char {mustBeFolder}
        options.Overwrite (1,1) logical = false
    end

    syncFilename = 'vhprairieview2vhvis_spike2time.txt';

    d = dir(dirname);
    d = d([d.isdir]);
    names = sort({d.name});

    epochid = strings(0,1); status = strings(0,1);
    numTriggers = []; numFrames = []; shift = []; scale = []; maxResidual = [];

    for k = 1:numel(names)
        testDir = fullfile(dirname, names{k});
        triggerFile = fullfile(testDir, 'twophotontimes.txt');
        if ~isfile(fullfile(testDir, 'reference.txt')) || ~isfile(triggerFile)
            continue;
        end
        epochid(end+1,1) = string(names{k}); %#ok<AGROW>
        numTriggers(end+1,1) = NaN; numFrames(end+1,1) = NaN; %#ok<AGROW>
        shift(end+1,1) = NaN; scale(end+1,1) = NaN; maxResidual(end+1,1) = NaN; %#ok<AGROW>

        % acquisition directories are named TESTDIR-NNN
        pat = ['^' regexptranslate('escape', names{k}) '-\d+$'];
        acq = names(~cellfun(@isempty, regexp(names, pat, 'once')));
        if isempty(acq)
            status(end+1,1) = "no acquisition directory"; %#ok<AGROW>
            continue;
        end
        syncFile = fullfile(dirname, acq{1}, syncFilename);
        if isfile(syncFile) && ~options.Overwrite
            v = load(syncFile, '-ascii');
            shift(end) = v(1); scale(end) = v(2);
            status(end+1,1) = "exists"; %#ok<AGROW>
            continue;
        end

        % the same files that ndi.setup.file.navigator.vhPrairie2p gives to the reader
        files = {fullfile(testDir, 'reference.txt')};
        for a = 1:numel(acq)
            e = dir(fullfile(dirname, acq{a}));
            for i = 1:numel(e)
                [~, ~, ext] = fileparts(e(i).name);
                if e(i).isdir || e(i).name(1) == '.' || any(strcmpi(ext, {'.tif', '.tiff'})) || strcmp(e(i).name, syncFilename)
                    continue;
                end
                files{end+1,1} = fullfile(e(i).folder, e(i).name); %#ok<AGROW>
            end
        end

        try
            r = ndr.reader.prairieview();
            ec = r.epochclock(files, 1);
            if ~strcmp(ec{1}.type, 'dev_local_time')
                status(end+1,1) = "no frame times in the PrairieView configuration"; %#ok<AGROW>
                continue;
            end
            tImage = r.frametimes(files, 1);
        catch ME
            status(end+1,1) = "could not read frame times: " + string(ME.message); %#ok<AGROW>
            continue;
        end
        tImage = tImage(:);
        tStim = load(triggerFile, '-ascii');
        tStim = tStim(:);
        numTriggers(end) = numel(tStim);
        numFrames(end) = numel(tImage);
        n = min(numel(tStim), numel(tImage));
        if n < 2
            status(end+1,1) = "fewer than 2 frame times"; %#ok<AGROW>
            continue;
        end
        p = polyfit(tImage(1:n), tStim(1:n), 1);
        shift(end) = p(2);
        scale(end) = p(1);
        maxResidual(end) = max(abs(polyval(p, tImage(1:n)) - tStim(1:n)));

        fid = fopen(syncFile, 'w');
        if fid < 0
            error('ndi:setup:conv:vhlab:twophoton:writeFrameSyncFiles:WriteFailed', ...
                'Could not open %s for writing.', syncFile);
        end
        fprintf(fid, '%.10f %.10f\n', shift(end), scale(end));
        fclose(fid);
        status(end+1,1) = "written"; %#ok<AGROW>
    end

    report = table(epochid, status, numTriggers, numFrames, shift, scale, maxResidual);
end
