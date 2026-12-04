function lines = experimentTOC(rootDir, options)
% EXPERIMENTTOC - print a table of contents of the files in an experiment directory
%
%   ndi.util.experimentTOC(ROOTDIR)
%   ndi.util.experimentTOC(ROOTDIR, 'outFile', 'toc.txt', 'maxFilesPerDir', 25)
%   LINES = ndi.util.experimentTOC(...)
%
%   Walks ROOTDIR recursively and lists each file with its size, indenting
%   the contents of each subdirectory. Hidden entries (names beginning with
%   '.', such as the '.ndi' database directory) are skipped. A directory
%   with more than MAXFILESPERDIR files lists the first MAXFILESPERDIR and
%   summarizes the remainder (count and total size).
%
%   If no output is requested, the table of contents is printed to the
%   command window. If OUTFILE is given, it is also written to that file.
%
%   Inputs:
%     ROOTDIR - the experiment directory to describe
%
%   Name-value options:
%     outFile        - text file to write the table of contents to
%                      (default: '', do not write a file)
%     maxFilesPerDir - maximum number of files listed per directory
%                      (default: 25)
%
%   Output:
%     LINES - cell array of character vectors, one per line
%
%   Example:
%     ndi.util.experimentTOC('/data/myExperiment', 'outFile', 'experiment_toc.txt');
%
    arguments
        rootDir (1,:) char {mustBeFolder}
        options.outFile (1,:) char = ''
        options.maxFilesPerDir (1,1) double {mustBePositive, mustBeInteger} = 25
    end

    lines = {[rootDir filesep]};
    lines = walkDir(rootDir, '    ', options.maxFilesPerDir, lines);
    txt = strjoin(lines, newline);

    if ~isempty(options.outFile)
        fid = fopen(options.outFile, 'w');
        assert(fid > 0, 'ndi:util:experimentTOC:cannotOpenFile', ...
            'Could not open %s for writing.', options.outFile);
        fprintf(fid, '%s\n', txt);
        fclose(fid);
    end

    if nargout == 0
        fprintf('%s\n', txt);
        clear lines;
    end
end

function lines = walkDir(dirName, indent, maxFiles, lines)
% WALKDIR - append the files and subdirectories of DIRNAME to LINES
    entries = dir(dirName);
    if isempty(entries)
        return;
    end
    entries = entries(~startsWith({entries.name}, '.'));
    if isempty(entries)
        return;
    end

    isDir = [entries.isdir];
    files = entries(~isDir);
    subDirs = entries(isDir);

    for i = 1:min(numel(files), maxFiles)
        lines{end+1} = sprintf('%s%s  (%s)', indent, files(i).name, ...
            humanSize(files(i).bytes)); %#ok<AGROW>
    end
    if numel(files) > maxFiles
        rest = files(maxFiles+1:end);
        lines{end+1} = sprintf('%s... %d more files (%s total)', indent, ...
            numel(rest), humanSize(sum([rest.bytes]))); %#ok<AGROW>
    end

    for i = 1:numel(subDirs)
        lines{end+1} = sprintf('%s%s/', indent, subDirs(i).name); %#ok<AGROW>
        lines = walkDir(fullfile(dirName, subDirs(i).name), [indent '    '], ...
            maxFiles, lines);
    end
end

function s = humanSize(bytes)
% HUMANSIZE - format a byte count as a human-readable string
    units = {'B', 'KB', 'MB', 'GB', 'TB'};
    b = double(bytes);
    k = 1;
    while b >= 1024 && k < numel(units)
        b = b / 1024;
        k = k + 1;
    end
    if k == 1
        s = sprintf('%d %s', b, units{k});
    else
        s = sprintf('%.1f %s', b, units{k});
    end
end
