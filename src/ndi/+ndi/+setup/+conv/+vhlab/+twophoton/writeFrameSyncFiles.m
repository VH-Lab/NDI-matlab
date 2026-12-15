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
% They are found by a linear fit of the two sets of frame times.
%
% The microscope did not always send one trigger per frame; in some recordings
% there is one trigger per cycle. If vhlab-TwoPhoton-matlab is on the path, its
% function TPCORRECTTPTIMES (which analyzetpstack used) gives the time of each
% frame on the stimulus clock for all of these arrangements. Otherwise, the
% number of triggers must equal the number of frames. The file is
% read by the ndi.time.syncrule.filefind rule that ndi.setup.fitzpatricklab
% adds to a session (DAQ system 'vhprairieview' to DAQ system 'vhvis_spike2').
%
% REPORT is a table with one row per test directory and the variables
% 'epochid', 'status', 'method' ("tpcorrecttptimes" or "one trigger per
% frame"), 'numTriggers' (the number of times in 'twophotontimes.txt'),
% 'numFrames' (the number of frame times in the PrairieView configuration),
% 'shift', 'scale', and 'maxResidual' (the largest disagreement, in seconds,
% between the fit and the frame times on the stimulus clock).
% 'status' is "written", "exists", or the reason the directory was skipped.
%
% This function takes name/value pairs that modify its behavior:
% |-----------------------|----------------------------------------------------|
% | 'Overwrite' (false)   | Write the file even if it already exists.          |
% | 'UseTwoPhotonToolbox' | Use TPCORRECTTPTIMES if it is on the path.         |
% |   (true)              |                                                    |
% |-----------------------|----------------------------------------------------|
%
% See also: ndi.setup.fitzpatricklab, ndi.time.syncrule.filefind

    arguments
        dirname (1,:) char {mustBeFolder}
        options.Overwrite (1,1) logical = false
        options.UseTwoPhotonToolbox (1,1) logical = true
    end

    syncFilename = 'vhprairieview2vhvis_spike2time.txt';

    d = dir(dirname);
    d = d([d.isdir]);
    names = sort({d.name});

    epochid = strings(0,1); status = strings(0,1);
    numTriggers = []; numFrames = []; shift = []; scale = []; maxResidual = [];
    method = strings(0,1);
    useLegacy = options.UseTwoPhotonToolbox && ~isempty(which('tpcorrecttptimes')) && ...
        ~isempty(which('tpreadconfig')) && ~isempty(which('tpdirnames'));

    pending = struct('row', {}, 'syncFile', {}, 'tTrigger', {}, 'tCycle', {});

    for k = 1:numel(names)
        testDir = fullfile(dirname, names{k});
        triggerFile = fullfile(testDir, 'twophotontimes.txt');
        if ~isfile(fullfile(testDir, 'reference.txt')) || ~isfile(triggerFile)
            continue;
        end
        epochid(end+1,1) = string(names{k}); %#ok<AGROW>
        numTriggers(end+1,1) = NaN; numFrames(end+1,1) = NaN; %#ok<AGROW>
        shift(end+1,1) = NaN; scale(end+1,1) = NaN; maxResidual(end+1,1) = NaN; %#ok<AGROW>
        method(end+1,1) = ""; %#ok<AGROW>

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
        tTrigger = load(triggerFile, '-ascii');
        numTriggers(end) = numel(tTrigger);
        numFrames(end) = numel(tImage);

        % The time of each frame on the stimulus clock. If vhlab-TwoPhoton-matlab
        % is on the path, use its function, which also understands recordings
        % with one trigger per cycle (instead of one per frame) and the other
        % trigger arrangements of the PrairieView microscope. Otherwise, the
        % triggers must be one per frame.
        tStim = [];
        legacyMessage = "";
        cycleStart = []; % the frame number of the first image of each cycle
        if useLegacy
            try
                acqPaths = tpdirnames(testDir);
                params = cell(1, numel(acqPaths));
                for a = 1:numel(acqPaths)
                    params{a} = tpreadconfig(acqPaths{a});
                end
                try
                    frameCount = 0;
                    for a = 1:numel(params)
                        for j = 1:params{a}.Main.Total_cycles
                            cycleStart(end+1) = frameCount + 1; %#ok<AGROW>
                            frameCount = frameCount + params{a}.(['Cycle_' int2str(j)]).Number_of_images;
                        end
                    end
                    if frameCount ~= numel(tImage)
                        cycleStart = [];
                    end
                catch
                    cycleStart = [];
                end
                tStim = tpcorrecttptimes(params, testDir);
                tStim = tStim(:);
                if numel(tStim) ~= numel(tImage)
                    legacyMessage = "tpcorrecttptimes gave " + numel(tStim) + " frame times";
                    tStim = [];
                end
            catch ME
                legacyMessage = "tpcorrecttptimes failed: " + string(ME.message);
            end
        end
        methodHere = "tpcorrecttptimes";
        if isempty(tStim)
            if numel(tTrigger) == numel(tImage)
                tStim = tTrigger(:);
                methodHere = "one trigger per frame";
            elseif numel(tTrigger) > numel(tImage) && numel(tImage) >= 2
                % Fewer frames than triggers (for example, image files are
                % missing, or an extra trigger was recorded before the
                % acquisition). If a run of consecutive triggers lines up with
                % the frames that are there to within 10 ms, it is one trigger
                % per frame; the run that fits best is used.
                numExtra = numel(tTrigger) - numel(tImage);
                bestResidual = Inf; bestSkip = NaN;
                for skip = 0:numExtra
                    tTry = tTrigger(skip + (1:numel(tImage)));
                    pTry = polyfit(tImage(:), tTry(:), 1);
                    residualTry = max(abs(polyval(pTry, tImage(:)) - tTry(:)));
                    if residualTry < bestResidual
                        bestResidual = residualTry; bestSkip = skip;
                    end
                end
                if bestResidual < 0.010
                    tTry = tTrigger(bestSkip + (1:numel(tImage)));
                    tStim = tTry(:);
                    methodHere = "one trigger per frame (triggers " + (bestSkip+1) + " to " + ...
                        (bestSkip+numel(tImage)) + " of " + numel(tTrigger) + ")";
                end
            end
            if isempty(tStim)
                status(end+1,1) = strtrim("number of triggers differs from number of frames. " + legacyMessage); %#ok<AGROW>
                if numel(tTrigger) >= 2 && numel(tTrigger) < numel(cycleStart)
                    % one trigger per cycle with a trigger missing; try after the
                    % other recordings are done, because it needs their clock rate
                    pending(end+1) = struct('row', numel(status), 'syncFile', syncFile, ...
                        'tTrigger', tTrigger(:), 'tCycle', tImage(cycleStart)); %#ok<AGROW>
                end
                continue;
            end
        end
        method(end) = methodHere;
        n = numel(tImage);
        if n < 2
            status(end+1,1) = "fewer than 2 frame times"; %#ok<AGROW>
            continue;
        end
        tImage = tImage(:);
        tStim = tStim(:);
        good = ~isnan(tImage(1:n)) & ~isnan(tStim(1:n)); % frames with a time on both clocks
        if sum(good) < 2
            status(end+1,1) = "fewer than 2 frames have a time on both clocks"; %#ok<AGROW>
            continue;
        end
        p = polyfit(tImage(good), tStim(good), 1);
        shift(end) = p(2);
        scale(end) = p(1);
        maxResidual(end) = max(abs(polyval(p, tImage(good)) - tStim(good)));

        fid = fopen(syncFile, 'w');
        if fid < 0
            error('ndi:setup:conv:vhlab:twophoton:writeFrameSyncFiles:WriteFailed', ...
                'Could not open %s for writing.', syncFile);
        end
        fprintf(fid, '%.10f %.10f\n', shift(end), scale(end));
        fclose(fid);
        status(end+1,1) = "written"; %#ok<AGROW>
    end

    % Recordings with one trigger per cycle and fewer triggers than cycles. Find
    % which cycles the triggers belong to from the time between them, and use
    % the clock rate of the other recordings of the experiment.
    scaleHere = median(scale(~isnan(scale)));
    if isempty(scaleHere) || isnan(scaleHere)
        scaleHere = 1;
    end
    for q = 1:numel(pending)
        nT = numel(pending(q).tTrigger);
        nC = numel(pending(q).tCycle);
        best = Inf; bestOffset = NaN;
        for o = 0:(nC - nT)
            tc = pending(q).tCycle(o + (1:nT));
            err = max(abs(diff(pending(q).tTrigger(:)) - scaleHere * diff(tc(:))));
            if err < best
                best = err; bestOffset = o;
            end
        end
        if ~(best < 0.050) % the triggers must fit the cycles to within 50 ms
            continue;
        end
        tc = pending(q).tCycle(bestOffset + (1:nT));
        r = pending(q).row;
        scale(r) = scaleHere;
        shift(r) = mean(pending(q).tTrigger(:) - scaleHere * tc(:));
        maxResidual(r) = max(abs(scaleHere * tc(:) + shift(r) - pending(q).tTrigger(:)));
        method(r) = "one trigger per cycle (" + nT + " of " + nC + " triggers, for cycles " + ...
            (bestOffset + 1) + " to " + (bestOffset + nT) + "; clock rate from the other recordings)";
        fid = fopen(pending(q).syncFile, 'w');
        if fid < 0
            error('ndi:setup:conv:vhlab:twophoton:writeFrameSyncFiles:WriteFailed', ...
                'Could not open %s for writing.', pending(q).syncFile);
        end
        fprintf(fid, '%.10f %.10f\n', shift(r), scale(r));
        fclose(fid);
        status(r) = "written";
    end

    report = table(epochid, status, method, numTriggers, numFrames, shift, scale, maxResidual);
end
