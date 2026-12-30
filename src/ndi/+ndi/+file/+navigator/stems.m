classdef stems < ndi.file.navigator
    %NDI.FILE.NAVIGATOR.STEMS A navigator that groups a rig's files into epochs by equal stems.
    %
    %   OBJ = ndi.file.navigator.stems(SESSION, PATTERNS, PROBEMAPCLASS,
    %   PROBEMAPPATTERN) navigates the session folder of SESSION with the
    %   rig's file patterns PATTERNS (a cell array of I-Regexp patterns, one
    %   per kind of file the rig's epochs hold, each matched against a file's
    %   path relative to the session folder). Files whose captured stems are
    %   equal form one epoch (ndi.file.pattern.stemGroups), in path order.
    %   PROBEMAPCLASS is the epoch probe map class and PROBEMAPPATTERN the
    %   pattern of the file kind read as the probe map (see
    %   ndi.daq.rigClasses); either may be ''. OBJ = ndi.file.navigator.stems(
    %   ..., FORMATS) also keeps each kind's format term (a cell array in
    %   pattern order), which ndi.daq.system/statedDocuments writes as the rig
    %   device's epoch file format assertions. OBJ = ndi.file.navigator.stems(
    %   ..., FORMATS, ROLES) also keeps each kind's stated epoch file role
    %   (EMPTY:0000600; [] where a kind states none), as ndi.daq.statedRigs
    %   read it (did-schema did_v2_go_forward_class_audit.md, Decided by Jess
    %   Haley, 2026-12-27 [rig file kinds state their role]).
    %
    %   This is the navigator NDI builds in code from a rig's epoch file
    %   format statements (did-schema did_v2_go_forward_class_audit.md,
    %   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the
    %   rig]; 2026-12-11 [file patterns are I-Regexp], [epochs are equal
    %   stems]). It replaces v1's epochdir, base and rhd_series grouping by
    %   one rule; it writes no navigator document (T22: no stored class name).
    %
    %   The epoch id of an epoch on disk: the id the database already holds
    %   for its files, else its stem with '/' written as '_' (Proposed, not
    %   decided: for a v1 epochdir rig the stem is the subfolder name, v1's
    %   id; for a v1 rhd_series rig it is the series prefix, v1's id; a v1
    %   base-navigator rig kept a random id in a hidden file named with a
    %   hash of v1's pattern text, which a translated pattern does not
    %   reproduce).
    %
    %   See also ndi.file.pattern.stemGroups, ndi.daq.rigClasses, ndi.file.navigator.

    properties (SetAccess = protected)
        probemap_pattern = ''   % the I-Regexp of the probe-map file kind
        formats = {}            % each file kind's format term, in pattern order
        roles = {}              % each file kind's stated epoch file role, in pattern order ({} when none is stated)
        device_id = ''          % the rig device whose epoch files these are (ndi.daq.rigFromFormats)
    end

    methods
        function obj = stems(session_, patterns, probemapClass, probemapPattern, formats, roles)
            if nargin < 3 || isempty(probemapClass)
                probemapClass = 'ndi.epoch.epochprobemap_daqsystem';
            end
            if nargin < 4
                probemapPattern = '';
            end
            if nargin < 5
                formats = {};
            end
            if nargin < 6
                roles = {};
            end
            obj = obj@ndi.file.navigator(session_, cellstr(patterns), probemapClass, {});
            obj.probemap_pattern = char(probemapPattern);
            obj.formats = formats;
            obj.roles = roles;
        end

        function id = acquisitionSystemId(obj)
            % ACQUISITIONSYSTEMID - the rig device these epoch files are of
            %
            % The device ndi.daq.rigFromFormats built the navigator for: a
            % migrated ingestion manifest names it by `acquisition_system_id`
            % ([clock alignment edge names] (2), Jess Haley, 2026-12-11).
            id = char(obj.device_id);
        end

        function obj = withDevice(obj, deviceId)
            % WITHDEVICE - the same navigator, for the rig device DEVICEID
            obj.device_id = char(deviceId);
        end

        function epochfiles_disk = selectfilegroups_disk(obj)
            %SELECTFILEGROUPS_DISK The epochs on disk: equal stems under the session folder.
            epochfiles_disk = ndi.file.pattern.epochFileGroups(obj.path(), obj.fileparameters.filematch);
        end

        function id = epochid(obj, epoch_number, epochfiles)
            %EPOCHID The epoch's id: ingested, else recorded, else its stem.
            if nargin < 3
                epochfiles = getepochfiles(obj, epoch_number);
            end
            if ndi.file.navigator.isingested(epochfiles)
                id = ndi.file.navigator.ingestedfiles_epochid(epochfiles);
                return;
            end
            D = obj.databaseEpochs({epochfiles});
            if D.found
                id = D.epoch_id;
                return;
            end
            id = strrep(obj.stemOf(epochfiles), '/', '_');
        end

        function key = epochSortKey(obj, epochfiles, epoch_id)
            %EPOCHSORTKEY The epoch's stem, as the folder scan orders epochs (else its id).
            %
            % When the database holds some of the rig's epochs
            % (ndi.file.navigator/databaseHeldEpochs), they are put with the
            % epochs found only on disk in stem order, the order
            % ndi.file.pattern.stemGroups gives the folder's epochs. A file
            % list the patterns give no stem goes by its epoch id.
            %
            % AN INGESTED EPOCH GOES BY ITS EPOCH ID, as v1's navigator
            % ordered every ingested epoch (ndi.file.navigator/selectfilegroups:
            % unique() of the epoch ids), whatever its files. Since
            % [ingested epochs keep their source files] (Jess Haley,
            % 2026-12-29; VH-Lab/DID-matlab#741) an ingested epoch lists its
            % original files, whose stems are not in epoch-id order: keyed by
            % stem, Dab's epochs were renumbered (651 of 1,604 daq epochs,
            % NDI-matlab run 52552261759, testTheSameObjectsBeforeAndAfterMigration).
            key = '';
            files = cellstr(epochfiles);
            if ndi.file.navigator.isingested(files)
                key = char(epoch_id);
                return;
            end
            if ~isempty(files)
                key = obj.stemOf(files);
            end
            if isempty(key)
                key = char(epoch_id);
            end
        end

        function ecfname = epochprobemapfilename(obj, number)
            %EPOCHPROBEMAPFILENAME The epoch's file of the probe-map kind ('' when none).
            ecfname = '';
            if isempty(obj.probemap_pattern)
                ecfname = defaultepochprobemapfilename(obj, number);
                return;
            end
            epochfiles = obj.getepochfiles_number(number);
            if ndi.file.navigator.isingested(epochfiles)
                return;
            end
            rel = obj.relativePaths(epochfiles);
            hit = ndi.file.pattern.fullMatch(rel, obj.probemap_pattern) & ~ndi.file.pattern.isHidden(rel);
            k = find(hit, 1);
            if ~isempty(k)
                ecfname = epochfiles{k};
            end
        end
    end

    methods (Access = protected)
        function rel = relativePaths(obj, files)
            root = obj.path();
            rel = cell(size(files));
            for i = 1:numel(files)
                f = strrep(files{i}, '\', '/');
                r = strrep(char(root), '\', '/');
                if ~isempty(r) && r(end) ~= '/'
                    r = [r '/']; %#ok<AGROW>
                end
                if startsWith(f, r)
                    rel{i} = f(numel(r)+1:end);
                else
                    rel{i} = f;
                end
            end
        end

        function s = stemOf(obj, files)
            s = '';
            rel = obj.relativePaths(files);
            pats = obj.fileparameters.filematch;
            for k = 1:numel(pats)
                if ~ndi.file.pattern.hasStem(pats{k})
                    continue;
                end
                [tf, st] = ndi.file.pattern.fullMatch(rel, pats{k});
                if any(tf)
                    s = st{find(tf, 1)};
                    return;
                end
            end
            % a file the database holds somewhere other than the session
            % folder (ndi.file.navigator/databaseHeldEpochs): its path below
            % the session folder is not known, so the pattern is tried on
            % the path's last parts, the file name first, then with one
            % folder more, and so on (Proposed, not decided)
            root = strrep(char(obj.path()), '\', '/');
            for i = 1:numel(files)
                f = strrep(char(files{i}), '\', '/');
                if ~isempty(root) && startsWith(f, [root '/'])
                    continue;   % already tried, below the session folder
                end
                parts = strsplit(f, '/');
                parts = parts(~cellfun(@isempty, parts));
                for n = 1:numel(parts)
                    tail = strjoin(parts(end-n+1:end), '/');
                    for k = 1:numel(pats)
                        if ~ndi.file.pattern.hasStem(pats{k})
                            continue;
                        end
                        [tf, st] = ndi.file.pattern.fullMatch({tail}, pats{k});
                        if tf(1)
                            s = st{1};
                            return;
                        end
                    end
                end
            end
        end
    end
end
