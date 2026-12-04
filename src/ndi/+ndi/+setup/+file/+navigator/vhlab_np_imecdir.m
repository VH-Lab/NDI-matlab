classdef vhlab_np_imecdir < ndi.file.navigator.epochdir
    % NDI.SETUP.FILE.NAVIGATOR.VHLAB_NP_IMECDIR - epochdir file navigator for
    % SpikeGLX runs whose probe files are in a *_imecN subdirectory.
    %
    % This navigator is used by the vhlab 'vhneuropixelsGLX_spike2' DAQ system
    % (the Neuropixels rig that is used with the Spike2-monitored visual
    % stimulus setup). Each SpikeGLX run is a first-level subdirectory of the
    % session, and SpikeGLX writes each probe's files into a subdirectory of
    % that run directory:
    %
    %   mysession/
    %       Epoch1_g0/
    %           Epoch1_g0_t0.nidq.bin
    %           Epoch1_g0_t0.nidq.meta
    %           epochprobemap.txt
    %           Epoch1_g0_imec0/
    %               Epoch1_g0_t0.imec0.ap.bin
    %               Epoch1_g0_t0.imec0.ap.meta
    %       Epoch2_g0/
    %           ...
    %
    % The stock ndi.file.navigator.epochdir only groups files that sit
    % together in one directory, so it cannot combine the probe files with the
    % run's NI-DAQ and epochprobemap files. This navigator forms one epoch per
    % first-level run directory from:
    %
    %   - the matching files directly in the run directory, and
    %   - the matching files directly in its *_imecN subdirectories
    %     (directory names ending in '_imec' followed by digits).
    %
    % An epoch is formed only if:
    %   1. at least one matching file comes from a *_imecN subdirectory, and
    %   2. every FileParameters pattern is matched by at least one file in the
    %      group (an AND, as in the stock epochdir navigator).
    %
    % Rule 1 keeps this navigator from claiming runs recorded with the probe
    % files at the top of the run directory (the layout read by the
    % 'vhneuropixelsGLX' DAQ system with the stock epochdir navigator), so a
    % session never reports the same probe recording through both DAQ
    % systems.
    %
    % Deeper directories are not searched, so, for example, Kilosort output
    % inside a *_imecN directory is never visited beyond its top level, and
    % files whose names begin with '.' (including macOS '._' files) are
    % skipped.
    %
    % The epoch id is the name of the run directory (e.g., 'Epoch1_g0'), the
    % same id that the stock epochdir navigator gives the run's NI-DAQ epoch,
    % so the two DAQ systems' epochs pair up by name.
    %
    % FileParameters may use the '#' same-string symbol of
    % vlt.file.findfilegroups; here it is treated as the wildcard '.*' (all
    % files of an epoch come from one run directory).
    %

    methods
        function obj = vhlab_np_imecdir(varargin)
            obj = obj@ndi.file.navigator.epochdir(varargin{:});
        end % constructor

        function id = epochid(obj, epoch_number, epochfiles)
            % EPOCHID - return the epoch identifier for an epoch
            %
            % ID = EPOCHID(OBJ, EPOCH_NUMBER, [EPOCHFILES])
            %
            % The id is the name of the first-level run directory of the
            % session that holds the epoch's files (e.g., 'Epoch1_g0'), even
            % for files that are in a *_imecN subdirectory of it.
            %
            if nargin < 3
                epochfiles = getepochfiles(obj, epoch_number);
            end
            if ndi.file.navigator.isingested(epochfiles)
                id = ndi.file.navigator.ingestedfiles_epochid(epochfiles);
                return;
            end
            id = ndi.setup.file.navigator.vhlab_np_imecdir.rundirname(obj.path(), epochfiles{1});
        end % epochid

        function [epochfiles_disk] = selectfilegroups_disk(obj)
            % SELECTFILEGROUPS_DISK - find epoch file groups on disk
            %
            % EPOCHFILES_DISK = SELECTFILEGROUPS_DISK(OBJ)
            %
            % Returns a cell array with one entry per epoch; each entry is a
            % column cell array of full path file names. The files directly in
            % the run directory are listed first, then those in its *_imecN
            % subdirectories. See the class help for the rules.
            %
            sessionPath = obj.path();
            epochfiles_disk = {};
            if ~isfolder(sessionPath)
                return;
            end

            filematch = obj.fileparameters.filematch;
            if ischar(filematch)
                filematch = {filematch};
            end
            regexes = ndi.setup.file.navigator.vhlab_np_imecdir.filematch2regex(filematch);

            runDirs = ndi.setup.file.navigator.vhlab_np_imecdir.subdirs(sessionPath);
            for k = 1:numel(runDirs)
                runPath = fullfile(sessionPath, runDirs{k});
                topFiles = ndi.setup.file.navigator.vhlab_np_imecdir.matchingfiles(runPath, regexes);

                probeFiles = {};
                probeDirs = ndi.setup.file.navigator.vhlab_np_imecdir.subdirs(runPath);
                isImec = ~cellfun(@isempty, regexp(probeDirs, '_imec\d+$', 'once'));
                probeDirs = probeDirs(isImec);
                for p = 1:numel(probeDirs)
                    probeFiles = [probeFiles; ...
                        ndi.setup.file.navigator.vhlab_np_imecdir.matchingfiles(...
                        fullfile(runPath, probeDirs{p}), regexes)]; %#ok<AGROW>
                end

                if isempty(probeFiles)
                    continue; % probe files are not in a *_imecN subdirectory
                end

                group = [topFiles; probeFiles];
                if ndi.setup.file.navigator.vhlab_np_imecdir.coversall(group, regexes)
                    epochfiles_disk{end+1,1} = group; %#ok<AGROW>
                end
            end
        end % selectfilegroups_disk
    end % methods

    methods (Static)
        function id = rundirname(sessionPath, filename)
            % RUNDIRNAME - name of the first-level session subdirectory holding FILENAME
            %
            % ID = ndi.setup.file.navigator.vhlab_np_imecdir.rundirname(SESSIONPATH, FILENAME)
            %
            % For a FILENAME inside SESSIONPATH, returns the name of the
            % subdirectory of SESSIONPATH that contains it (at any depth). If
            % FILENAME is not inside SESSIONPATH, returns the name of the
            % directory that contains FILENAME.
            %
            prefix = [char(sessionPath) filesep];
            rel = char(filename);
            if startsWith(rel, prefix)
                rel = rel(numel(prefix)+1:end);
                parts = strsplit(rel, filesep);
                if numel(parts) >= 2
                    id = parts{1};
                    return;
                end
            end
            [pathdir, ~] = fileparts(char(filename));
            [~, id] = fileparts(pathdir);
        end % rundirname
    end % methods (Static)

    methods (Static, Access = private)
        function names = subdirs(rootdir)
            % SUBDIRS - sorted names of the immediate, non-hidden subdirectories of ROOTDIR
            names = {};
            d = dir(rootdir);
            for i = 1:numel(d)
                if d(i).isdir && d(i).name(1) ~= '.'
                    names{end+1,1} = d(i).name; %#ok<AGROW>
                end
            end
            names = sort(names);
        end % subdirs

        function regexes = filematch2regex(filematch)
            % FILEMATCH2REGEX - expand the '#' same-string symbol to '.*'
            regexes = cell(size(filematch));
            for i = 1:numel(filematch)
                regexes{i} = strrep(filematch{i}, '#', '.*');
            end
        end % filematch2regex

        function files = matchingfiles(rootdir, regexes)
            % MATCHINGFILES - full paths of the non-hidden files directly in
            % ROOTDIR whose names match any of REGEXES, sorted by name
            files = {};
            d = dir(rootdir);
            names = {};
            for i = 1:numel(d)
                if ~d(i).isdir && d(i).name(1) ~= '.'
                    names{end+1,1} = d(i).name; %#ok<AGROW>
                end
            end
            names = sort(names);
            for i = 1:numel(names)
                for r = 1:numel(regexes)
                    if ~isempty(regexp(names{i}, regexes{r}, 'once'))
                        files{end+1,1} = fullfile(rootdir, names{i}); %#ok<AGROW>
                        break;
                    end
                end
            end
        end % matchingfiles

        function tf = coversall(files, regexes)
            % COVERSALL - true if every regex matches the name of at least one file
            tf = true;
            names = cell(size(files));
            for i = 1:numel(files)
                [~, nm, ext] = fileparts(files{i});
                names{i} = [nm ext];
            end
            for r = 1:numel(regexes)
                if ~any(~cellfun(@isempty, regexp(names, regexes{r}, 'once')))
                    tf = false;
                    return;
                end
            end
        end % coversall
    end % methods (Static, Access = private)
end
