classdef bodies < ndi.file.navigator
    % ndi.file.navigator.bodies - find an acquisition system's epochs through its documents
    %
    % A navigator for a v2 session whose recordings are described by
    % documents rather than by files laid out in the session folder. It
    % scans no folder and writes no file: everything it reports is read
    % from the session's database.
    %
    % For the acquisition system that names this navigator (its
    % `epoch_file_pattern_id`), each epoch is one recording statement:
    %
    %   acquisition_system  <- statement             (acquisition_system_id)
    %                       <- data_body             (owner_id)
    %
    % (did-schema, Jess Haley 2026-11-01 [probe wiring is a relation]: a
    % recording points straight at its system.) A session written before
    % that reaches the statement through an `acquisition_channels`
    % document (acquisition_system_id, then the statement's
    % acquisition_channels_id); both shapes are read, each statement once.
    %
    %   epoch files   each body's files, at the location the body records
    %                 (files.file_info.locations, not ingested), resolved by
    %                 the database (ndi.session/database_existbinarydoc) --
    %                 the raw data stays where it is
    %   epoch id      the `local_identifier` of the `epoch` document the
    %                 statement's relative time reference points at
    %   probe map     one entry: name = the acquisition system's name,
    %                 reference 1, type = the statement's `method` name,
    %                 device = <system>:image1, subject = the statement's
    %                 subject (a document id)
    %
    % A statement none of whose files is found on this computer is left
    % out (and reported once, with a warning), so a missing raw file reads
    % as a missing epoch rather than an error deep inside a reader.
    %
    % The file pattern in the epoch_file_pattern document (fileparameters)
    % filters the bodies by file name: a body none of whose file names
    % matches the first pattern is not this system's.
    %
    % See also: ndi.file.navigator, ndi.database.fun.externalFileLocation,
    %   ndi.setup.conv.haley.sessionDocuments

    properties (Access = protected)
        found   % containers.Map: 'recordings' -> struct array (a cache)
    end

    properties (SetAccess = protected)
        device_id = ''   % the rig device whose recordings these are (ndi.daq.rigFromFormats)
    end

    methods
        function obj = bodies(varargin)
            arguments (Repeating)
                varargin
            end
            obj = obj@ndi.file.navigator(varargin{:});
            obj.found = containers.Map();
        end

        function id = acquisitionSystemId(obj)
            % ACQUISITIONSYSTEMID - the rig device whose recordings these are
            id = char(obj.device_id);
        end

        function obj = withDevice(obj, deviceId)
            % WITHDEVICE - the same navigator, for the rig device DEVICEID
            %
            % Once rigs are stated (ndi.v2.rigsAreStated; did-schema
            % did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10 [DAQ
            % setup is statements about the rig]) no `acquisition_configuration`
            % names this navigator: the recording statements name the rig's
            % device by `acquisition_system_id` (readRecordings).
            obj.device_id = char(deviceId);
        end

        function id = epochid(obj, epoch_number, epochfiles)
            % The epoch document's local_identifier; no hidden file is
            % written next to the (raw) epoch files.
            arguments
                obj (1,1) ndi.file.navigator.bodies
                epoch_number %#ok<INUSA> used by EPOCHFILES' default
                epochfiles = obj.getepochfiles_number(epoch_number)
            end
            if ndi.file.navigator.isingested(epochfiles)
                id = ndi.file.navigator.ingestedfiles_epochid(epochfiles);
                return;
            end
            R = obj.recordings();
            for k = 1:numel(R)
                if isequal(R(k).files, epochfiles)
                    id = R(k).epoch_id;
                    return;
                end
            end
            error('NDI:navigator:bodies:unknownEpoch', ...
                'No recording statement of this acquisition system has the files %s.', ...
                strjoin(cellstr(epochfiles), ', '));
        end

        function [epochfiles_disk] = selectfilegroups_disk(obj)
            R = obj.recordings();
            epochfiles_disk = {R.files};
        end

        function [epochfiles, epochprobemaps] = selectfilegroups(obj)
            R = obj.recordings();
            epochfiles = {R.files};
            epochprobemaps = {R.probemap};
        end

        function epochprobemap = getepochprobemap(obj, N, epochfiles)
            arguments
                obj (1,1) ndi.file.navigator.bodies
                N
                epochfiles = obj.getepochfiles_number(N)
            end
            R = obj.recordings();
            for k = 1:numel(R)
                if isequal(R(k).files, epochfiles)
                    epochprobemap = R(k).probemap;
                    return;
                end
            end
            error('NDI:navigator:bodies:unknownEpoch', 'No recording for epoch %d.', N);
        end

        function D = databaseEpochs(obj, epochfiles)
            % This navigator reads every epoch from its documents already
            % (RECORDINGS), so the session-folder lookup of
            % ndi.file.navigator/databaseEpochs finds nothing for it.
            n = numel(epochfiles);
            D = struct('found', num2cell(false(1, n)), 'epoch_id', {''}, ...
                'probemap', {[]}, 'epoch_doc_id', {''});
        end

        function R = recordings(obj)
            % The system's recordings, read from the database once per object.
            if isKey(obj.found, 'recordings')
                R = obj.found('recordings');
                return;
            end
            R = obj.readRecordings();
            obj.found('recordings') = R;
        end
    end

    methods (Access = protected)
        function R = readRecordings(obj)
            R = struct('files', {}, 'epoch_id', {}, 'probemap', {});
            S = obj.session;
            if isempty(S)
                return;
            end
            inSession = ndi.v2.sessionScopeQuery(S.id());   % none where membership is stated
            pattern = '';
            if ~isempty(obj.fileparameters) && ~isempty(obj.fileparameters.filematch)
                pattern = obj.fileparameters.filematch{1};
            end
            missing = {};
            systems = ndi.vintage.sessionConfigurations(S, ndi.vintage.acquisitionConfigurationQuery() & ...
                ndi.query('', 'depends_on', 'epoch_file_pattern_id', obj.id()) & inSession);
            stated = isempty(systems) && ~isempty(obj.device_id);
            if stated
                % a stated rig: its device is the system the statements name
                systems = S.database_search(ndi.query('base.id', 'exact_string', obj.device_id, ''));
                if ~isempty(pattern)
                    pattern = ['^(?:' pattern ')$'];   % a rig file pattern is matched whole
                end
            end
            for a = 1:numel(systems)
                % the class's own name field, under either class name
                % ([acquisition configuration renamed]; ndi.vintage.objectName)
                sysName = ndi.vintage.objectName(systems{a});
                if stated
                    sysName = char(ndi.v2.blockOf(systems{a}.document_properties, 'entity', 'name', ''));
                end
                found = ndi.vintage.systemStatements(S, systems{a}.id(), inSession);
                for c = 1:numel(found)
                    statements = found{c};
                    for t = 1:numel(statements)
                        st = statements{t};
                        [files, names] = obj.statementFiles(st, pattern);
                        if isempty(names)
                            continue;   % not this system's (by file name)
                        end
                        if isempty(files)
                            missing{end+1} = strjoin(names, ', '); %#ok<AGROW>
                            continue;
                        end
                        R(end+1) = struct('files', {files}, ...
                            'epoch_id', obj.statementEpoch(st), ...
                            'probemap', obj.statementProbemap(st, sysName)); %#ok<AGROW>
                    end
                end
            end
            if ~isempty(missing)
                warning('NDI:navigator:bodies:missingFiles', ...
                    ['%d recording(s) of this acquisition system have no file on ' ...
                     'this computer at the location their document records, and are ' ...
                     'left out: %s'], numel(missing), strjoin(missing, '; '));
            end
            [~, order] = sort({R.epoch_id});
            R = R(order);
        end


        function [files, names] = statementFiles(obj, st, pattern)
            % FILES: local paths of the statement's bodies' files; NAMES:
            % the bodies' recorded file names that match PATTERN.
            arguments
                obj (1,1) ndi.file.navigator.bodies
                st (1,1) ndi.document
                pattern {mustBeText}
            end
            files = {};
            names = {};
            S = obj.session;
            bodies = S.database_search(ndi.query('', 'isa', 'data_body', '') & ...
                ndi.query('', 'depends_on', 'owner_id', st.id()) & ...
                ndi.v2.sessionScopeQuery(S.id()));
            for b = 1:numel(bodies)
                p = bodies{b}.document_properties;
                name = char(ndi.v2.blockOf(p, 'data_body', 'filename', ''));   % either layout
                if ~isempty(pattern) && isempty(regexp(name, pattern, 'once'))
                    continue;
                end
                names{end+1} = name; %#ok<AGROW>
                list = {};
                if isfield(p, 'files') && isfield(p.files, 'file_list')
                    list = cellstr(p.files.file_list);
                end
                for f = 1:numel(list)
                    [tf, where] = S.database_existbinarydoc(bodies{b}, list{f});
                    if tf
                        files{end+1} = where; %#ok<AGROW>
                    end
                end
            end
        end

        function id = statementEpoch(obj, st)
            % The epoch a statement's relative time reference points at:
            % its shared time's, or its inline time's own frame ([an
            % interaction's time is shared or inline, and names its frame],
            % Jess Haley, 2026-12-10; ndi.v2.timeClock reads either).
            arguments
                obj (1,1) ndi.file.navigator.bodies
                st (1,1) ndi.document
            end
            S = obj.session;
            refs = ndi.vintage.edge_n(st, 'time_reference_id');
            times = cell(1, 0);
            for r = 1:numel(refs)
                d = S.database_search(ndi.query('base.id', 'exact_string', refs{r}, ''));
                if numel(d) == 1
                    times{end+1} = d{1}; %#ok<AGROW>
                end
            end
            if isempty(refs)
                times = {st};   % an inline time: the statement names its frame
            end
            for r = 1:numel(times)
                % today's relative_time_reference (referent_id) or the time
                % model's time_reference (frame_id; did-schema #449)
                tr = ndi.v2.timeClock(times{r});
                if isempty(tr.shape) || isempty(tr.onto)
                    continue;
                end
                referent = tr.onto{1};
                e = S.database_search(ndi.query('base.id', 'exact_string', referent, '') & ...
                    ndi.v2.isaQuery('epoch'));
                if numel(e) == 1
                    id = ndi.v2.blockOf(e{1}.document_properties, 'epoch', 'local_identifier');
                    return;
                end
            end
            error('NDI:navigator:bodies:noEpoch', ...
                'Recording statement %s has no relative time reference to an epoch document.', st.id());
        end

        function pm = statementProbemap(obj, st, sysName)
            arguments
                obj (1,1) ndi.file.navigator.bodies %#ok<INUSA> the method reads only its inputs
                st (1,1) ndi.document
                sysName {mustBeText}
            end
            p = st.document_properties;
            type = '';
            % did-schema #88: the term is `interaction.method.term`
            m = ndi.v2.blockOf(p, 'interaction', 'method', []);
            if isstruct(m) && ~isempty(m) && isfield(m, 'term')
                m = m(1).term;
            else
                m = [];
            end
            if isstruct(m) && isfield(m, 'node') && ~isempty(m.node)
                % the method's term names the imaging method by its ontology
                % label (tenet T19), so the NDI probe type comes from its node
                type = probeTypeOfNode(char(m.node));
            end
            if isempty(type) && isstruct(m) && isfield(m, 'name')
                % a method with no known node names the probe type itself
                % (documents written before 2026-10-20, other imports)
                type = char(m.name);
            end
            if isempty(type)
                error('NDI:navigator:bodies:noMethod', ...
                    ['Recording statement %s has no `method`, which names the probe ' ...
                     'type (e.g. brightfield-imaging).'], st.id());
            end
            subject = ndi.v2.edgeIds(p, 'entity_id');
            if isempty(subject), subject = ''; else, subject = subject{1}; end
            pm = ndi.epoch.epochprobemap_daqsystem(sysName, 1, type, [sysName ':image1'], subject);
        end
    end
end

function type = probeTypeOfNode(node)
% the NDI probe type (ndi_common/probe/probetype2object.json) of an imaging
% method's node, '' when the node is not an imaging method this reader knows
arguments
    node (1,:) char
end
known = struct('key', {'empty:0000300', 'empty:0000348', 'ncit:C19827', 'ncit:C16856'}, ...
    'type', {'brightfield-imaging', 'brightfield-imaging', 'brightfield-imaging', 'wide-field-imaging'});
    % brightfield imaging; oblique illumination imaging (a camera image, as
    % brightfield's); brightfield microscopy; fluorescence microscopy
type = '';
k = ndi.v2.curieKey(node);
hit = strcmp({known.key}, k);
if any(hit)
    type = known(find(hit, 1)).type;
end
end
