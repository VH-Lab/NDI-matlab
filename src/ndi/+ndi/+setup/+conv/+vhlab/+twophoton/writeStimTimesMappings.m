function report = writeStimTimesMappings(dirname, options)
% WRITESTIMTIMESMAPPINGS - Pair the Spike2 stimulus record with the stimulus computer's record when Spike2 has extra entries
%
% REPORT = WRITESTIMTIMESMAPPINGS(DIRNAME, ...)
%
% Examines each test directory (tNNNNN) of the vhlab experiment directory
% DIRNAME. If 'stimtimes.txt' (the stimulus triggers recorded by Spike2) has
% more entries than the stimulus script in 'stims.mat' has presentations (for
% example, because Spike2 kept recording after the script ended), this
% function looks for the run of consecutive entries of 'stimtimes.txt' that
% matches the script: the stimulus numbers must be the same and the times
% between stimulus onsets must agree to within 'TimeTolerance'. If exactly one
% run matches, its entry numbers are written to
% 'stimtimes2stimtimes_mapping.txt' in the test directory, which
% ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2 uses to select the
% entries.
%
% REPORT is a table with one row for each test directory where the numbers
% differ, with the variables 'epochid', 'numStimTimes', 'numScript',
% 'status' ("written", "exists", or the reason nothing was written), and
% 'firstEntry' (the entry of 'stimtimes.txt' that pairs with the first
% presentation of the script).
%
% This function requires the vhlab tools read_stimtimes_txt and getstimscript.
%
% This function takes name/value pairs that modify its behavior:
% |-------------------------|--------------------------------------------------|
% | 'Overwrite' (false)     | Replace existing mapping files.                  |
% | 'TimeTolerance' (0.1)   | The largest allowed disagreement, in seconds,    |
% |                         | between the two records of the time between      |
% |                         | successive stimulus onsets.                      |
% |-------------------------|--------------------------------------------------|
%
% See also: ndi.setup.conv.vhlab.twophoton.writeFrameSyncFiles

    arguments
        dirname (1,:) char {mustBeFolder}
        options.Overwrite (1,1) logical = false
        options.TimeTolerance (1,1) double = 0.1
    end

    mappingFilename = 'stimtimes2stimtimes_mapping.txt';

    d = dir(dirname);
    names = sort({d([d.isdir]).name});
    names = names(~cellfun(@isempty, regexp(names, '^t\d{5}$', 'once')));

    epochid = strings(0,1); status = strings(0,1);
    numStimTimes = []; numScript = []; firstEntry = [];

    for k = 1:numel(names)
        testDir = fullfile(dirname, names{k});
        if ~isfile(fullfile(testDir, 'stimtimes.txt')) || ~isfile(fullfile(testDir, 'stims.mat'))
            continue;
        end
        try
            [stimid, stimtimes] = read_stimtimes_txt(testDir);
            [~, mti] = getstimscript(testDir);
        catch
            continue;
        end
        if numel(stimtimes) == numel(mti)
            continue;
        end
        epochid(end+1,1) = string(names{k}); %#ok<AGROW>
        numStimTimes(end+1,1) = numel(stimtimes); %#ok<AGROW>
        numScript(end+1,1) = numel(mti); %#ok<AGROW>
        firstEntry(end+1,1) = NaN; %#ok<AGROW>

        mappingFile = fullfile(testDir, mappingFilename);
        if isfile(mappingFile) && ~options.Overwrite
            status(end+1,1) = "exists"; %#ok<AGROW>
            continue;
        end
        if isfile(fullfile(testDir, 'mti2stimtimes_mapping.txt'))
            status(end+1,1) = "mti2stimtimes_mapping.txt exists"; %#ok<AGROW>
            continue;
        end
        n = numel(mti);
        if numel(stimtimes) < n || n < 2
            status(end+1,1) = "Spike2 has fewer entries than the script"; %#ok<AGROW>
            continue;
        end

        scriptId = cellfun(@(m) mod(m.stimid, 256), mti);
        scriptOn = cellfun(@(m) m.startStopTimes(2), mti);
        stimid = stimid(:)'; stimtimes = stimtimes(:)';
        matches = [];
        for o = 0:(numel(stimtimes) - n)
            index = o + (1:n);
            if all(stimid(index) == scriptId(:)') && ...
                    max(abs(diff(stimtimes(index)) - diff(scriptOn(:)'))) <= options.TimeTolerance
                matches(end+1) = o + 1; %#ok<AGROW>
            end
        end
        if isempty(matches)
            status(end+1,1) = "no run of entries matches the script"; %#ok<AGROW>
            continue;
        elseif numel(matches) > 1
            status(end+1,1) = "more than one run of entries matches the script"; %#ok<AGROW>
            continue;
        end
        fid = fopen(mappingFile, 'w');
        if fid < 0
            error('ndi:setup:conv:vhlab:twophoton:writeStimTimesMappings:WriteFailed', ...
                'Could not open %s for writing.', mappingFile);
        end
        fprintf(fid, '%d\n', matches + (0:n-1));
        fclose(fid);
        firstEntry(end) = matches;
        status(end+1,1) = "written"; %#ok<AGROW>
    end

    report = table(epochid, numStimTimes, numScript, status, firstEntry);
end
