function report = tgzEpochDirectories(experimentDirs, options)
% TGZEPOCHDIRECTORIES - back up an experiment directory as one .tgz per subdirectory
%
% REPORT = ndi.setup.conv.vhlab.tgzEpochDirectories(EXPERIMENTDIRS, ...)
%
% For each experiment directory in EXPERIMENTDIRS, makes a gzip-compressed
% tar archive of each of its immediate subdirectories, named after the
% subdirectory: 't00001' becomes 't00001.tgz', 't00001-001' becomes
% 't00001-001.tgz'. Each epoch can then be listed or unpacked on its own
% without unpacking the whole experiment.
%
% Inside an archive the files are stored under the subdirectory's name
% ('t00001/...'), so unpacking in a directory recreates the subdirectory
% there. Hidden files inside a subdirectory (such as NDI's '.epochid.ndi'
% files) are included. Nothing in the experiment directory is changed or
% deleted, unless OutputDir is left empty, in which case the .tgz files are
% written next to the subdirectories.
%
% Files that sit directly in the experiment directory are not archived. When
% the archives go to a different place (OutputDir) and CopyFiles is true,
% those files are copied there as they are.
%
% Each archive is checked after it is written: the number of files it lists
% is compared with the number of files in the subdirectory.
%
% Inputs:
%   EXPERIMENTDIRS - one experiment directory, or several (a string array or
%                    a cell array of character vectors).
%
% This function takes name/value pairs that modify its behavior:
% |---------------------------|-----------------------------------------------|
% | Parameter (default)       | Description                                   |
% |---------------------------|-----------------------------------------------|
% | OutputDir ("")            | Where the archives go. For each experiment a  |
% |                           |   folder with the experiment directory's name |
% |                           |   is made inside OutputDir. Empty writes each |
% |                           |   archive in its own experiment directory.    |
% | IncludeHidden (false)     | Also archive subdirectories whose names begin |
% |                           |   with a period (such as '.ndi', the NDI      |
% |                           |   database of a session).                     |
% | CopyFiles (true)          | With OutputDir, copy the files that sit       |
% |                           |   directly in the experiment directory        |
% |                           |   (hidden ones too) to the output folder.     |
% | Overwrite (false)         | Replace an archive that already exists. If    |
% |                           |   false, an existing archive is checked and   |
% |                           |   left alone.                                 |
% | DryRun (false)            | Report what would be done and write nothing.  |
% | Verbose (true)            | Print a line for each subdirectory.           |
% |---------------------------|-----------------------------------------------|
%
% Output:
%   REPORT - a table with one row per subdirectory and the variables
%     experimentDir   - the experiment directory
%     subdirectory    - the name of the subdirectory
%     archive         - the full path of its .tgz file
%     status          - "created", "exists" (already there, left alone),
%                       "would create" (DryRun) or "failed"
%     filesInFolder   - the number of files in the subdirectory
%     filesInArchive  - the number of files the archive lists (NaN if it was
%                       not written or could not be listed)
%     verified        - true if the two numbers match
%     megabytes       - the size of the archive (NaN if it was not written)
%     message         - the error message, for a "failed" row
%
% The system's 'tar' program does the work (it is part of macOS, Linux and
% Windows 10 and later).
%
% Example:
%    parentDir = '/Users/me/data/2008NaturePaper';
%    experiments = fullfile(parentDir, ["2006-08-17" "2006-09-11"]);
%    report = ndi.setup.conv.vhlab.tgzEpochDirectories(experiments, ...
%        'OutputDir', '/Volumes/backup/2008NaturePaper', 'DryRun', true)
%
% See also: TAR, UNTAR

    arguments
        experimentDirs {mustBeText}
        options.OutputDir (1,1) string = ""
        options.IncludeHidden (1,1) logical = false
        options.CopyFiles (1,1) logical = true
        options.Overwrite (1,1) logical = false
        options.DryRun (1,1) logical = false
        options.Verbose (1,1) logical = true
    end

    experimentDirs = string(experimentDirs);
    experimentDirs = experimentDirs(:);

    report = table('Size', [0 9], ...
        'VariableTypes', {'string','string','string','string','double','double','logical','double','string'}, ...
        'VariableNames', {'experimentDir','subdirectory','archive','status', ...
        'filesInFolder','filesInArchive','verified','megabytes','message'});

    % keep macOS tar from adding '._name' files for extended attributes
    oldCopyfile = getenv('COPYFILE_DISABLE');
    setenv('COPYFILE_DISABLE', '1');
    restoreEnv = onCleanup(@() setenv('COPYFILE_DISABLE', oldCopyfile));

    for e = 1:numel(experimentDirs)
        experimentDir = char(experimentDirs(e));
        if ~isfolder(experimentDir)
            error('ndi:setup:conv:vhlab:tgzEpochDirectories:noSuchDirectory', ...
                'The experiment directory %s does not exist.', experimentDir);
        end
        % the full path, without a trailing file separator
        info = dir(experimentDir);
        experimentDir = info(1).folder;
        [~, experimentName, experimentExt] = fileparts(experimentDir);
        experimentName = [experimentName experimentExt]; %#ok<AGROW> % joined once, not grown

        if strlength(options.OutputDir) == 0
            outputDir = experimentDir;
        else
            outputDir = fullfile(char(options.OutputDir), experimentName);
        end
        separateOutput = ~strcmp(outputDir, experimentDir);
        if separateOutput && ~options.DryRun && ~isfolder(outputDir)
            mkdir(outputDir);
        end

        entries = info(~ismember({info.name}, {'.', '..'}));
        subdirs = entries([entries.isdir]);
        files = entries(~[entries.isdir]);
        if ~options.IncludeHidden
            subdirs = subdirs(~startsWith({subdirs.name}, '.'));
        end

        if options.Verbose
            fprintf('%s: %d subdirectories\n', experimentDir, numel(subdirs));
        end

        for s = 1:numel(subdirs)
            name = subdirs(s).name;
            archive = fullfile(outputDir, [name '.tgz']);
            filesInFolder = countFiles(fullfile(experimentDir, name));
            filesInArchive = NaN;
            megabytes = NaN;
            message = "";

            if options.DryRun
                if isfile(archive) && ~options.Overwrite
                    status = "exists";
                else
                    status = "would create";
                end
            elseif isfile(archive) && ~options.Overwrite
                status = "exists";
            else
                [ok, message] = writeArchive(archive, experimentDir, name);
                if ok
                    status = "created";
                else
                    status = "failed";
                end
            end

            if isfile(archive) && status ~= "would create" && status ~= "failed"
                filesInArchive = countArchiveFiles(archive);
                archiveInfo = dir(archive);
                megabytes = archiveInfo(1).bytes / 1e6;
            end
            verified = ~isnan(filesInArchive) && filesInArchive == filesInFolder;

            report(end+1, :) = {string(experimentDir), string(name), string(archive), status, ...
                filesInFolder, filesInArchive, verified, megabytes, string(message)}; %#ok<AGROW>

            if options.Verbose
                fprintf('  %-28s %-12s holding %d files', [name '.tgz'], status, filesInFolder);
                if ~isnan(megabytes)
                    fprintf('  %9.1f MB', megabytes);
                end
                if status ~= "would create" && ~verified
                    fprintf('  NOT VERIFIED (archive lists %g files)', filesInArchive);
                end
                if strlength(message) > 0
                    fprintf('  %s', message);
                end
                fprintf('\n');
            end
        end

        if separateOutput && options.CopyFiles && ~options.DryRun
            for f = 1:numel(files)
                copyfile(fullfile(experimentDir, files(f).name), fullfile(outputDir, files(f).name));
            end
            if options.Verbose && ~isempty(files)
                fprintf('  copied %d files from the top of the experiment directory\n', numel(files));
            end
        end
    end

    if options.Verbose && ~options.DryRun
        bad = report.status == "failed" | ~report.verified;
        if any(bad)
            fprintf('%d of %d archives failed or could not be verified; see the report.\n', ...
                nnz(bad), height(report));
        else
            fprintf('All %d archives are verified.\n', height(report));
        end
    end
end % tgzEpochDirectories()

function n = countFiles(folder)
% COUNTFILES - the number of files (not folders) in FOLDER and below, hidden ones too
    n = 0;
    entries = dir(folder);
    entries = entries(~ismember({entries.name}, {'.', '..'}));
    for i = 1:numel(entries)
        if entries(i).isdir
            n = n + countFiles(fullfile(entries(i).folder, entries(i).name));
        else
            n = n + 1;
        end
    end
end % countFiles()

function [ok, message] = writeArchive(archive, parentDir, name)
% WRITEARCHIVE - tar and gzip the folder NAME of PARENTDIR into ARCHIVE
%
% The archive is written under a temporary name and renamed when tar has
% finished, so an interrupted run does not leave a partial file under the
% final name.
    partial = [archive '.partial'];
    if isfile(partial)
        delete(partial);
    end
    command = sprintf('tar -czf %s -C %s %s', quote(partial), quote(parentDir), quote(name));
    [status, output] = system(command);
    ok = (status == 0) && isfile(partial);
    if ok
        [ok, message] = movefile(partial, archive, 'f');
    else
        message = strtrim(output);
        if isempty(message)
            message = sprintf('tar ended with status %d.', status);
        end
        if isfile(partial)
            delete(partial);
        end
    end
end % writeArchive()

function n = countArchiveFiles(archive)
% COUNTARCHIVEFILES - the number of files (not folders) a .tgz archive lists; NaN on error
    [status, output] = system(sprintf('tar -tzf %s', quote(archive)));
    if status ~= 0
        n = NaN;
        return;
    end
    names = splitlines(string(strtrim(output)));
    names = names(strlength(names) > 0);
    n = nnz(~endsWith(names, "/"));
end % countArchiveFiles()

function q = quote(text)
% QUOTE - TEXT in double quotes, for a system command
    text = char(text);
    if contains(text, '"')
        error('ndi:setup:conv:vhlab:tgzEpochDirectories:badName', ...
            'Names with a double quote in them are not supported: %s', text);
    end
    q = ['"' text '"'];
end % quote()
