function out = sessionDocuments(dataParentDir, session, S, R, options)
%SESSIONDOCUMENTS Stages 4-5 (Haley), written: every document for ONE session.
%
%   OUT = ndi.setup.conv.haley.sessionDocuments(DATAPARENTDIR, SESSION, S, R)
%   builds, for the one-row session table SESSION (from sessionList, with
%   `session_id` already assigned), the v2 documents of its subjects (S rows,
%   from subjectList) and recordings (R rows, from recordingList). Nothing is
%   written here (ndi.setup.V2.makeSessions writes the documents), and
%   nothing is ever written into the session folder or the raw data: NDI
%   finds each recording through its documents (ndi.file.navigator.bodies,
%   decision #51). Decision log #28-#35, #45-#51.
%
%   Documents, all with base.session_id = SESSION.session_id:
%     subject                 one per S row (local_identifier, name, description,
%                             and type when the schema has subject.type)
%     time_reference          the session's extent (first recording start
%                             to last recording end), framed by the session
%                             (THE TIME MODEL, below)
%     software                the three NDI classes an acquisition system is
%                             rebuilt from (decision #29): ndi.daq.system.image,
%                             ndi.file.navigator.bodies, ndi.daq.reader.image.ndr
%     acquisition_reader      one per reader string: 'video' (cameras),
%                             'tiffstack' (microscope)
%     epoch_file_pattern      one per system: the file names that are its
%                             recordings (the navigator filters bodies by it)
%     acquisition_system      one per system in the session (camera1, camera2,
%                             microscope; decision #28); device_id the
%                             dataset-level camera / microscope entity when
%                             'InstrumentIds' has it (decision #150), else
%                             the system's own rig device (below)
%     entity (device)         the rig device of a system whose instrument
%                             'InstrumentIds' does not have: one per system,
%                             `name` the system's name, nothing else
%                             (ndi.setup.V2.rigDevice; did-schema [device id
%                             required and named by the rig])
%   and per recording (R row):
%     epoch                   local_identifier = R.epoch, which is also NDI's
%                             epoch id (the navigator reads it from here)
%     time_reference          its start (and end when known), framed by the
%                             epoch; and the epoch's own time (THE TIME
%                             MODEL, below)
%     intensity observation   the recording: variable image intensity
%                             (NCIT:C221750); subject = the plate, instrument =
%                             the dataset-level camera / microscope subject
%                             (when 'InstrumentIds' has it), acquisition
%                             system = this session's system, pointed at
%                             straight (did-schema, Jess Haley 2026-11-01
%                             [probe wiring is a relation]; a camera has no
%                             numbered channels, so no wiring relation);
%                             time = the epoch's own time (THE TIME
%                             MODEL, below); method = the imaging method, its node
%                             decided (brightfield imaging EMPTY:0000300,
%                             fluorescence microscopy NCIT:C16856), named as
%                             the term registry names it; the navigator maps
%                             the node to the NDI probe type it rebuilds the
%                             probe from (brightfield-imaging /
%                             wide-field-imaging); a microscope image
%                             whose R.contrast is `brightfield` is brightfield
%                             imaging (decision #97); dimensions
%                             Y-coordinate (NCIT:C44478) x X-coordinate
%                             (NCIT:C44477), each with a covariate in
%                             pixels, then for a video `time` in seconds
%                             datum_type: a video's from VideoReader's
%                             VideoFormat (RGB24/Grayscale -> uint8,
%                             RGB48/Mono16 -> uint16), a TIFF's from its
%                             header (imfinfo); unreadable -> skipped
%     opaque_body             the file, NOT held (decision #34): format,
%                             filename, size, modified time, MD5, and the
%                             file member body_data_0 recorded BY LOCATION
%                             (files.file_info.locations: the absolute path,
%                             location_type 'file', ingest 0) -- the bytes
%                             stay where they are until ingestion
%
%   THE TIME MODEL (did-schema #306), which did-schema main declares; the old
%   absolute/relative_time_reference shapes are no longer written
%   (VH-Lab/DID-matlab#608). The times are `time_reference`s that name what they belong
%   to by frame_id, and no entity names a time ([times are linked from the
%   time, not the epoch]; Jess Haley, 2026-12-02 and 2026-12-03):
%     the session's UTC extent  a datetime start and end (the first start, the
%                               last end rounded outward, [a duration becomes
%                               an end rounded outward]) in America/Los_Angeles,
%                               framed by the session ([a session's extent is
%                               framed by the session]); OUT.timeReferenceId
%                               is '' (the session names no time)
%     a recording's UTC start   a datetime (and, for a video, its end), framed
%                               by the epoch (ndi.setup.V2.utcReference)
%     a video epoch's own clock seconds 0 to its duration, origin and frame the
%                               epoch, clock owner the acquisition system's
%                               device (did2.convert.epochTime; [epoch
%                               device-clock reading]); the old second
%                               dev_local_time reference onto the SESSION is not
%                               written ([session- and interaction-relative
%                               times have no v1 clock])
%     an image epoch            its time with no reading, "during the epoch"
%                               (did2.convert.epochDuringTime)
%   and the recording statement names the epoch's own time alone ([an
%   interaction has one time]); OUT.recordingRefs still names each recording's
%   UTC time.
%
%   OUT fields: documents (cell of structs), timeReferenceId, skipped
%   (cellstr: recordings not written, and why), subjectIds (containers.Map,
%   subject local_identifier -> document id, for stage 6), recordingRefs
%   (containers.Map, epoch -> the id of its UTC reference, for stages 9-10),
%   recordingStatements (containers.Map, epoch -> the id of its recording
%   statement, the input of stage 10's calculations).
%
%   Options:
%     'InstrumentIds'  containers.Map, spec key -> document id (from stage 2:
%                      camera_1, camera_2, axio_zoom_1). Missing keys leave
%                      instrument_id empty.
%     'Checksums'      default true: MD5 of every recording (reads every byte)
%     'ReadVideos'     default true: open each video (VideoReader) for its
%                      pixel format; false assumes uint8 (8-bit) without
%                      looking

arguments
    dataParentDir (1,:) char {mustBeFolder}
    session table
    S table
    R table
    options.InstrumentIds = containers.Map()
    options.Checksums (1,1) logical = true
    options.ReadVideos (1,1) logical = true
end

if height(session) ~= 1
    error('ndi:setup:conv:haley:oneSession', 'Give exactly one session row.');
end
sid = char(session.session_id{1});
if isempty(sid)
    error('ndi:setup:conv:haley:noSessionId', 'The session row has no session_id yet.');
end
sessionDocId = char(session.session_doc_id{1});
ref = char(session.local_identifier{1});
root = fullfile(dataParentDir, 'haley');
if ~startsWith(root, filesep) && isempty(regexp(root, '^[A-Za-z]:', 'once'))
    root = fullfile(pwd, root);   % a body records an ABSOLUTE location
end
tz = 'America/Los_Angeles';
S = S(strcmp(S.session, ref), :);
R = R(strcmp(R.session, ref), :);

docs = {};
out = struct('documents', {{}}, 'timeReferenceId', '', 'skipped', {{}}, ...
    'subjectIds', containers.Map(), 'recordingRefs', containers.Map(), ...
    'recordingStatements', containers.Map());

% ---- subjects ---------------------------------------------------------------
subjectIds = containers.Map();
hasType = ismember('type', S.Properties.VariableNames);
for k = 1:height(S)
    f = struct('local_identifier', S.local_identifier{k}, 'name', S.name{k});
    if ~isempty(S.description{k})
        f.notes = S.description{k};
    end
    if hasType                      % decision #55; did-schema #84
        f.type = did2.build.term('', S.type{k});
    end
    built = ndi.setup.V2.entityDocuments('subject', f, struct(), 'SessionId', sid);
    subjectIds(S.local_identifier{k}) = ndi.document.idOf(built{1});
    docs = [docs, built]; %#ok<AGROW>
end

% ---- the session's own UTC extent -----------------------------------------
if height(R) > 0
    dur = R.duration;
    dur(isnan(dur)) = 0;
    t0 = min(R.local_start);
    t1 = max(R.local_start + seconds(dur));
    z0 = t0; z1 = t1;                    % elapsed time in the zone (daylight saving)
    if isempty(z0.TimeZone), z0.TimeZone = tz; end
    if isempty(z1.TimeZone), z1.TimeZone = tz; end
    d = ndi.setup.V2.utcReference(t0, tz, sid, 'Duration', seconds(z1 - z0), ...
        'Frame', sessionDocId);
    docs{end+1} = d;
end

% ---- acquisition systems ----------------------------------------------------
systems = unique(R.system, 'stable');
% once the schema retires the acquisition configuration classes
% (ndi.daq.rigIsStated), each system is stated about its device instead
% (rigStatements, below; did-schema [DAQ setup is statements about the rig],
% Jess Haley, 2026-12-10), and nothing of the configuration shape is written
stated = ndi.daq.rigIsStated();
rigSystems = {};
if stated
    rigSystems = systems;
    systems = {};
end
if ~isempty(systems)
    sw = struct();
    sw.system = softwareDoc('ndi.daq.system.image', sid);
    sw.navigator = softwareDoc('ndi.file.navigator.bodies', sid);
    sw.reader = softwareDoc('ndi.daq.reader.image.ndr', sid);
    docs = [docs, {sw.system, sw.navigator, sw.reader}];
end
readers = containers.Map();
systemIds = containers.Map();
deviceIds = containers.Map();     % system -> the device whose clock counts its epochs
for k = 1:numel(systems)
    sys = systems{k};
    [readerString, filePattern] = systemFiles(sys);
    if ~isKey(readers, readerString)
        d = did2.build.document('acquisition_reader', readerFields(readerString, filePattern), ...
            'SessionId', sid, 'Edges', struct('software_id', ndi.document.idOf(sw.reader)));
        readers(readerString) = ndi.document.idOf(d);
        docs{end+1} = d; %#ok<AGROW>
    end
    pat = did2.build.document('epoch_file_pattern', struct( ...
        ndi.v2.fieldName('file_pattern'), {{filePattern}}, ...
        ndi.v2.fieldName('epoch_map_format'), 'ndi.epoch.epochprobemap_daqsystem'), ...
        'SessionId', sid, 'Edges', struct('software_id', ndi.document.idOf(sw.navigator)));
    % reader_id and epoch_file_pattern_id are REQUIRED (did-schema [required
    % acquisition edges], Jess Haley 2026-10-22); device_id is the camera or
    % microscope entity that produced the files, when stage 2 made it (did-schema
    % [epoch to system link] and [instrument and device]: the same entity as
    % the recording's instrument, because one device does both)
    sysEdges = struct('software_id', ndi.document.idOf(sw.system), 'reader_id', readers(readerString), ...
        'epoch_file_pattern_id', ndi.document.idOf(pat));
    asysId = did.ido.unique_id();
    rig = {};
    if isKey(options.InstrumentIds, instrumentFor(sys))
        sysEdges.device_id = options.InstrumentIds(instrumentFor(sys));
    else
        % the instrument is not known (stage 2 did not run or has no entity
        % for it): the system's own rig device, one per system per session,
        % named with the system's name in `name` only, with the id
        % DID-matlab's migration gives a rig device (ndi.setup.V2.rigDevice;
        % did-schema did_v2_standing_wiring_plan.md [device id required and
        % named by the rig], [local identifier required only where looked up])
        rig = ndi.setup.V2.rigDevice(sys, asysId, sid);
        sysEdges.device_id = ndi.document.idOf(rig{1});
    end
    % the class the loaded schema holds ([acquisition configuration renamed],
    % Jess Haley, 2026-11-19: `acquisition_configuration` once did-schema
    % renames `acquisition_system`)
    asys = did2.build.document(ndi.vintage.acquisitionConfigurationClass(), struct('name', sys), 'SessionId', sid, ...
        'Edges', sysEdges, 'Id', asysId);
    systemIds(sys) = ndi.document.idOf(asys);
    deviceIds(sys) = sysEdges.device_id;
    docs = [docs, {pat, asys}, rig]; %#ok<AGROW>
end
if stated
    [rigDocs, systemIds, deviceIds] = rigStatements(rigSystems, options.InstrumentIds, sid);
    docs = [docs, rigDocs];
end

% ---- recordings: epoch, times, statement, body, files -----------------------
for k = 1:height(R)
    r = R(k, :);
    plate = r.plate{1};
    if ~isKey(subjectIds, plate)
        out.skipped{end+1} = sprintf('%s: plate %s is not a subject of this session', ...
            r.epoch{1}, plate);
        continue;
    end
    src = fullfile(root, r.file{1});
    [~, base, ext] = fileparts(src);
    [datumType, why, hw] = datumTypeOf(src, ext, options.ReadVideos);
    if isempty(datumType)
        out.skipped{end+1} = sprintf('%s: %s', r.epoch{1}, why);
        continue;
    end

    isImage = strcmp(r.kind{1}, 'image');
    dur = r.duration;
    if isImage || isnan(dur)
        dur = [];
    end

    % the epoch names no time; its times are framed by it (the time model)
    ep = ndi.setup.V2.entityDocuments('epoch', struct('local_identifier', r.epoch{1}), ...
        struct(), 'SessionId', sid);
    ep = ep{1};
    absRef = ndi.setup.V2.utcReference(r.local_start, tz, sid, 'Duration', dur, ...
        'Frame', did2.document.idOf(ep));
    if isImage || isempty(dur)
        relEpoch = did2.convert.epochDuringTime(did2.document.idOf(ep), sid);
    else
        relEpoch = did2.convert.epochTime(did2.document.idOf(ep), 'dev_local_time', 0, dur, ...
            'Owner', deviceIds(r.system{1}), 'SessionId', sid);
        if isempty(relEpoch)
            out.skipped{end+1} = sprintf('%s: duration %g s is not a time on its clock', ...
                r.epoch{1}, dur); %#ok<AGROW>
            continue;
        end
    end
    recordingTimes = {did2.document.idOf(relEpoch)};

    instrumentKey = instrumentFor(r.system{1});
    instrumentId = '';
    if isKey(options.InstrumentIds, instrumentKey)
        instrumentId = options.InstrumentIds(instrumentKey);
    end
    ax = recordingAxes(hw, isImage, r);
    keyArgs = {};
    if ~isempty(ax), keyArgs = ax.args; end
    st = did2.build.statement('observation', subjectIds(plate), ...
        haleyTerm('image intensity'), [], 'DataBody', true, 'DatumType', datumType, ...
        keyArgs{:}, ...
        'Method', probeType(r.system{1}, contrastOf(r), r.kind{1}), ...
        'InstrumentId', instrumentId, 'AcquisitionSystemId', systemIds(r.system{1}), ...
        'TimeReferenceIds', recordingTimes, 'SessionId', sid, ...
        'Notes', noteOf(r), 'ValueKind', 'intensity');

    info = dir(src);
    % field names as the loaded schema gives them (ndi.v2.fieldName: on a
    % flat schema file_name and file_modification_timestamp)
    f = struct('format', mediaType(ext), ndi.v2.fieldName('filename'), [base ext], ...
        'size_bytes', info.bytes, ...
        ndi.v2.fieldName('file_modified'), isoUtc(datetime(info.datenum, 'ConvertFrom', 'datenum', 'TimeZone', 'local')), ...
        'notes', sprintf('The recording; the source table names it %s.', r.source_name{1}));
    if options.Checksums
        f.content_hash = ndi.fun.file.MD5(src);
        f.hash_algorithm = 'MD5';
    end
    body = did2.build.document('opaque_body', f, 'SessionId', sid, ...
        'Edges', struct('owner_id', ndi.document.idOf(st)), 'Files', {'body_data_0'});
    % recorded BY LOCATION, not ingested (as ndi.document/add_file writes it)
    body.files.file_info = struct('name', 'body_data_0', 'locations', struct( ...
        'delete_original', 0, 'uid', ndi.ido.unique_id(), 'location', src, ...
        'parameters', '', 'location_type', 'file', 'ingest', 0));
    docs = [docs, {absRef, ep, relEpoch, st, body}]; %#ok<AGROW>
    out.recordingRefs(r.epoch{1}) = ndi.document.idOf(absRef);
    out.recordingStatements(r.epoch{1}) = ndi.document.idOf(st);

end
out.documents = docs;
out.subjectIds = subjectIds;
end

% -----------------------------------------------------------------------------
function [readerString, filePattern] = systemFiles(sys)
arguments
    sys {mustBeText}
end
switch sys
    case 'camera1'
        readerString = 'video'; filePattern = '.*_1\.mp4\>';
    case 'camera2'
        readerString = 'video'; filePattern = '.*_2\.mp4\>';
    case 'microscope'
        readerString = 'tiffstack'; filePattern = '.*\.tiff\>';
    otherwise
        error('ndi:setup:conv:haley:unknownSystem', 'Unknown acquisition system "%s".', sys);
end
end

function f = readerFields(readerString, filePattern)
% An acquisition_reader's fields: `reader_string`, or on a flat schema
% `format`, the file-format term of the files the reader reads (did-schema
% [field renames for consistency], Jess Haley, 2026-12-01;
% ndi.daq.readerFormatTerm). The `video` reader reads several formats, so
% the files' extension (from FILEPATTERN) decides.
arguments
    readerString {mustBeText}
    filePattern {mustBeText}
end
if ~ndi.v2.isFlat()
    f = struct('reader_string', readerString);
    return;
end
ext = regexp(filePattern, '\.(\w+)\\>$', 'tokens', 'once');
if isempty(ext); ext = {''}; end
[t, ok] = ndi.daq.readerFormatTerm(readerString, 'FileExtension', ext{1});
if ~ok
    error('ndi:setup:conv:haley:noFormatTerm', ...
        'The reader "%s" (files %s) has no file-format term.', readerString, filePattern);
end
f = struct('format', t);
end

function [docs, systemIds, deviceIds] = rigStatements(systems, instrumentIds, sid)
% Each acquisition system as statements about its device (ndi.daq.rigStatementDocuments):
% the device is the camera or microscope entity stage 2 made (INSTRUMENTIDS),
% else the system's own rig device (ndi.setup.V2.rigDevice); about it, its
% recording file pattern, its epoch file grouping, its probe map file format
% (the class the epoch_file_pattern named, as its format term), its recording
% file format (the format the acquisition_reader held on a flat schema,
% readerFields), and a 'read by'
% relation to the program that reads its files (NDR-matlab, as
% ndi.daq.reader.image.ndr reads them), one entity shared by every system.
% No class name is written (the three class-string software entities
% retire). SYSTEMIDS maps each system to
% its device, which recordings name as their acquisition system.
% did-schema [DAQ setup is statements about the rig] (Jess Haley, 2026-12-10).
docs = {};
systemIds = containers.Map();
deviceIds = containers.Map();
seen = containers.Map();
software = struct('name', 'NDR-matlab', 'version', ndi.daq.system.programVersion('NDR-matlab'));
for k = 1:numel(systems)
    sys = systems{k};
    [readerString, filePattern] = systemFiles(sys);
    ext = regexp(filePattern, '\.(\w+)\\>$', 'tokens', 'once');
    if isempty(ext); ext = {''}; end
    % the format as the rig term table keys it (TIFF, MPEG-4)
    [t, ok] = ndi.daq.readerFormatTerm(readerString, 'FileExtension', ext{1});
    fmt = '';
    if ok
        fmt = ndi.daq.rigTerm('formatKeyOf', t);
    end
    if isempty(fmt)
        error('ndi:setup:conv:haley:noFormatTerm', ...
            'The reader "%s" (files %s) has no file-format term.', readerString, filePattern);
    end
    rig = {};
    if isKey(instrumentIds, instrumentFor(sys))
        devId = instrumentIds(instrumentFor(sys));
    else
        rig = ndi.setup.V2.rigDevice(sys, did.ido.unique_id(), sid);
        devId = ndi.document.idOf(rig{1});
    end
    % its files are found through their bodies (ndi.file.navigator.bodies,
    % filtered by the pattern): the `folderMatch` grouping's navigator reads
    % the bodies path for a v2 session
    st = ndi.daq.rigStatementDocuments(devId, sid, ...
        'RecordingFilePatterns', {filePattern}, 'EpochFileGrouping', 'folderMatch', ...
        'ProbeMapFormat', 'ndiProbeMap', 'RecordingFileFormat', fmt, ...
        'ReadingSoftware', software);
    for j = 1:numel(st)
        id = ndi.document.idOf(st{j});
        if ~isKey(seen, id)       % the shared software entity once
            seen(id) = true;
            rig{end+1} = st{j}; %#ok<AGROW>
        end
    end
    systemIds(sys) = devId;
    deviceIds(sys) = devId;
    docs = [docs, rig]; %#ok<AGROW>
end
end

function key = instrumentFor(sys)
% acquisition system -> the dataset-level instrument subject's SPEC KEY (the
% key stage 2's id map uses; not its local_identifier, decision #59)
arguments
    sys {mustBeText}
end
switch sys
    case 'microscope', key = 'axio_zoom_1';
    case 'camera1',    key = 'camera_1';
    case 'camera2',    key = 'camera_2';
    otherwise,         key = sys;
end
end

function t = probeType(sys, contrast, kind)
% The imaging method, its registered term (tenet T19, decision #102);
% ndi.file.navigator.bodies maps its node to the NDI probe type
% (brightfield-imaging / wide-field-imaging, ndi_common/probe/
% probetype2object.json, both ndi.probe.image). A microscope image is
% fluorescence microscopy unless its CONTRAST is `brightfield` (decision #97:
% the E. coli brightfield images, beside the fluorescence images in
% ecoli/raw/), which is brightfield microscopy (decision #103); a camera's
% video is brightfield imaging, except a patch contrast (`lawn`) video, filmed
% with a card between the backlight and the plate: oblique illumination
% imaging (decision #108)
arguments
    sys {mustBeText}
    contrast {mustBeText} = ''
    kind {mustBeText} = ''
end
if strcmp(kind, 'lawn')
    t = haleyTerm('oblique illumination imaging');
elseif strcmp(sys, 'microscope') && ~strcmp(contrast, 'brightfield')
    t = haleyTerm('fluorescence microscopy');
elseif strcmp(sys, 'microscope')
    t = haleyTerm('brightfield microscopy');
else
    t = haleyTerm('brightfield imaging');
end
end

function c = contrastOf(r)
% a recording row's contrast method ('' when the table has no such column:
% a recording list made before decision #97)
arguments
    r table
end
c = '';
if ismember('contrast', r.Properties.VariableNames)
    c = r.contrast;
    if iscell(c), c = c{1}; end
    c = char(c);
end
end

function ax = recordingAxes(hw, isImage, r)
% The recording's dimensions and covariates (haleyAxes; decision #70,
% doImport's imageStack_parameters; data_body plan AMENDMENT 6):
% [Y-coordinate, X-coordinate] (image vertical, horizontal), in pixels from the
% upper-left corner (pixel centres at 0.5, 1.5, ...; the scale is a
% calculation, stage 10), then for a video `time`, one per frame from the
% recording's start: the measured time of each frame when the video was
% decoded (decision #87: the videos do not have a constant frame rate), else
% regular at 1 / frame rate. Only when the pixel size is known (the file was
% opened: 'ReadVideos', or a TIFF), so every axis has its positions.
arguments
    hw
    isImage (1,1) logical
    r table
end
ax = [];
if isempty(hw), return; end
k = {{haleyTerm('Y-coordinate'), hw(1), 'Unit', haleyTerm('pixel'), 'Origin', 0.5, 'Spacing', 1}, ...
     {haleyTerm('X-coordinate'), hw(2), 'Unit', haleyTerm('pixel'), 'Origin', 0.5, 'Spacing', 1}};
if ~isImage
    ft = frameTimesOf(r, 1);
    nf = r.n_frames; fr = r.frame_rate;
    if ~isempty(ft)
        k{end+1} = {haleyTerm('time'), numel(ft), 'Unit', haleyTerm('second'), 'Value', ft(:)', ...
            'SourceUnit', ndi.setup.V2.sourceUnit('frame'), 'SourceValue', 0:numel(ft) - 1};
    else
        if ~(nf > 0 && fr > 0), return; end
        k{end+1} = {haleyTerm('time'), nf, 'Unit', haleyTerm('second'), 'Origin', 0, 'Spacing', 1 / fr, ...
            'SourceUnit', ndi.setup.V2.sourceUnit('frame'), 'SourceOrigin', 0, 'SourceSpacing', 1};
    end
end
ax = haleyAxes(k{:});
end

function [t, why, hw] = datumTypeOf(file, ext, readVideos)
% How the recording's pixel values are encoded (data_type.datum_type), and
% its [height width] in pixels when the file is opened ([] otherwise).
arguments
    file {mustBeText}
    ext {mustBeText}
    readVideos (1,1) logical
end
t = ''; why = ''; hw = [];
switch lower(ext)
    case '.mp4'
        if ~readVideos
            t = 'uint8';   % assumed ('ReadVideos', false): not opened
            return;
        end
        try
            v = VideoReader(file);
            fmt = v.VideoFormat;
            hw = [v.Height v.Width];
        catch err
            why = sprintf('VideoReader cannot open it (%s)', err.message);
            return;
        end
        switch fmt
            case {'RGB24', 'Grayscale', 'Indexed', 'RGB24 Signed'}
                t = 'uint8';
            case {'RGB48', 'Mono16', 'RGB48 Signed', 'Mono16 Signed'}
                t = 'uint16';
            otherwise
                why = sprintf('video format %s has no datum_type mapping', fmt);
        end
    case {'.tif', '.tiff'}
        try
            info = imfinfo(file);
        catch err
            why = sprintf('cannot read the TIFF header (%s)', err.message);
            return;
        end
        bits = info(1).BitsPerSample(1);
        hw = [info(1).Height info(1).Width];
        if isfield(info, 'SampleFormat') && strcmpi(info(1).SampleFormat, 'IEEE floating point')
            t = sprintf('float%d', bits);
        elseif any(bits == [8 16 32 64])
            t = sprintf('uint%d', bits);
        else
            why = sprintf('%d bits per sample has no datum_type', bits);
        end
end
end

function m = mediaType(ext)
% the file format: an EDAM format term (fileFormat writes the media type on
% a schema whose data_body.format is still a string)
arguments
    ext {mustBeText}
end
switch lower(ext)
    case '.mp4',           m = fileFormat('EDAM:format_3997', 'MPEG-4');
    case {'.tif', '.tiff'}, m = fileFormat('EDAM:format_3591', 'TIFF');
    otherwise
        error('ndi:setup:conv:haley:unknownFormat', 'No media type for "%s".', ext);
end
end

function s = isoUtc(t)
% dir() reports the file time in this computer's own time zone
arguments
    t
end
t.TimeZone = 'UTC';
s = char(t, 'yyyy-MM-dd''T''HH:mm:ss''Z''');
end

function d = softwareDoc(name, sid)
% a `software` entity (or, since 2026-10-08, an `entity` of type software)
arguments
    name {mustBeText}
    sid {mustBeText}
end
d = ndi.setup.V2.entityDocuments('software', struct('name', name), struct(), 'SessionId', sid);
d = d{1};
end

function n = noteOf(r)
% a recording row's note (recordingList: e.g. decision #83's camera swap)
arguments
    r table
end
n = '';
if ismember('note', r.Properties.VariableNames) && ~isempty(r.note{1})
    n = char(r.note{1});
end
end
