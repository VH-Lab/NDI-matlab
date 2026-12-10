function docs = rigStatementDocuments(deviceId, sessionId, options)
%RIGSTATEMENTDOCUMENTS A rig's acquisition setup, as statements about its device entity.
%
%   DOCS = ndi.daq.rigStatementDocuments(DEVICEID, SESSIONID, ...) returns a
%   cell array of did2 document structs, in session SESSIONID, that state the
%   acquisition setup of the rig whose `device` entity is DEVICEID (the
%   build spec's section 2, scratchpad daq_B_spec.md, Proposed):
%
%     assertion+text  recording file pattern           id: the file navigator's
%     assertion+term  epoch file grouping              derived id
%     assertion+text  probe map file pattern           derived id
%     assertion+term  probe map file format            derived id
%     assertion+term  recording file format            id: the reader's
%     assertion+term  stimulus parameter file format   id: the metadata reader's,
%                     conditions: [{file name pattern, text}]  (one per reader)
%     entity software the program that reads the rig's files (one entity per
%                     program and version: its id is derived from them, so
%                     every rig read by it names the same entity)
%     assertion+text  its version (IAO:0000129), when known
%     directed_relation  DEVICEID 'read by' that software
%
%   Each is written only when its option is given. The device entity itself
%   is the caller's (ndi.daq.system/rigDocumentsV2 writes it with the
%   system's id; the Haley import names the camera or microscope entity).
%
%   Options (keys are those of private/rigStatementTerms.m, via ndi.daq.rigTerm):
%     'RecordingFilePatterns'   cellstr
%     'RecordingFilePatternId'  char (the v1 filenavigator id)
%     'EpochFileGrouping'       a grouping key ('folderMatch', ...)
%     'ProbeMapPatterns'        cellstr
%     'ProbeMapFormat'          a format key ('ndiProbeMap', ...)
%     'RecordingFileFormat'     a format key ('intanRHD', 'tiff', ...)
%     'RecordingFileFormatId'   char (the v1 daqreader id)
%     'StimulusReaders'         struct array {format (a format key),
%                               pattern (char, '' for none), id (the v1
%                               daqmetadatareader id)}
%     'ReadingSoftware'         struct {name, version}, or []
%     'Validate'                passed to did2.build (default true)
%   An empty id is a new one. A document with no v1 predecessor takes an id
%   derived from its sibling's (or the device's) id and its role
%   (did2.convert.mintId), so writing the same rig twice gives the same ids.
%
%   THE TERMS ARE NOT APPROVED (private/rigStatementTerms.m: placeholders).
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-10 [DAQ setup is statements about the rig]: "a rig's
%   acquisition setup is stated as facts about the rig's `device` entity
%   ... plus a relation to the software that reads its files (a real program,
%   e.g. NDR-matlab, with its version, shared across the dataset); NDI
%   chooses the reader class in code from the format and the reading
%   software, and stores no class name as data." Written only when
%   ndi.daq.rigIsStated (the schema retires the configuration classes).
%
%   See also ndi.daq.rigIsStated, ndi.daq.rigTerm, ndi.daq.system/rigDocumentsV2.

arguments
    deviceId {mustBeTextScalar, mustBeNonzeroLengthText}
    sessionId {mustBeTextScalar, mustBeNonzeroLengthText}
    options.RecordingFilePatterns = {}
    options.RecordingFilePatternId (1,:) char = ''
    options.EpochFileGrouping (1,:) char = ''
    options.ProbeMapPatterns = {}
    options.ProbeMapFormat (1,:) char = ''
    options.RecordingFileFormat (1,:) char = ''
    options.RecordingFileFormatId (1,:) char = ''
    options.StimulusReaders = struct('format', {}, 'pattern', {}, 'id', {})
    options.ReadingSoftware = []
    options.Validate (1,1) logical = true
end

deviceId = char(deviceId);
common = {'SessionId', char(sessionId), 'Validate', options.Validate};
navId = options.RecordingFilePatternId;
docs = {};

if ~isempty(options.RecordingFilePatterns)
    docs{end+1} = textAssertion('recordingFilePattern', options.RecordingFilePatterns, navId);
end
if ~isempty(options.EpochFileGrouping)
    docs{end+1} = termAssertion('epochFileGrouping', ['grouping:' options.EpochFileGrouping], ...
        derived('epoch file grouping', navId));
end
if ~isempty(options.ProbeMapPatterns)
    docs{end+1} = textAssertion('probeMapFilePattern', options.ProbeMapPatterns, ...
        derived('probe map file pattern', navId));
end
if ~isempty(options.ProbeMapFormat)
    docs{end+1} = termAssertion('probeMapFileFormat', ['format:' options.ProbeMapFormat], ...
        derived('probe map file format', navId));
end
if ~isempty(options.RecordingFileFormat)
    docs{end+1} = termAssertion('recordingFileFormat', ['format:' options.RecordingFileFormat], ...
        options.RecordingFileFormatId);
end
for k = 1:numel(options.StimulusReaders)
    m = options.StimulusReaders(k);
    cond = {};
    if ~isempty(m.pattern)
        % the reader's file pattern, on its own format assertion (spec OPEN-4)
        cond = {'Conditions', did2.build.condition( ...
            asTerm(ndi.daq.rigTerm('fileNamePattern')), 'Text', char(m.pattern))};
    end
    docs{end+1} = termAssertion('stimulusFileFormat', ['format:' m.format], char(m.id), cond{:}); %#ok<AGROW>
end
if ~isempty(options.ReadingSoftware)
    sw = options.ReadingSoftware;
    version = '';
    if isfield(sw, 'version') && ~isempty(sw.version); version = char(sw.version); end
    swId = did2.convert.mintId('reading software', strtrim([char(sw.name) ' ' version]));
    docs = [docs, ndi.setup.V2.entityDocuments('software', struct('name', char(sw.name)), ...
        struct(), common{:}, 'Id', swId)];
    if ~isempty(version)
        % its version, as ndi.setup.V2.entityDocuments states a software's
        % version (IAO:0000129, text), with an id derived from the entity's,
        % so the shared entity's version is one document too
        docs{end+1} = did2.build.statement('assertion', swId, ...
            ndi.setup.V2.registeredTerm('IAO:0000129', 'version'), ...
            did2.build.valueCell('text', {version}), common{:}, 'ValueKind', 'text', ...
            'Id', did2.convert.mintId('software version', swId));
    end
    docs{end+1} = did2.build.directedRelation(deviceId, swId, ...
        asTerm(ndi.daq.rigTerm('readBy')), common{:}, ...
        'Id', did2.convert.mintId('read by', [deviceId ' ' swId]));
end

    function d = textAssertion(variableKey, patterns, id)
        d = did2.build.statement('assertion', deviceId, asTerm(ndi.daq.rigTerm(variableKey)), ...
            did2.build.valueCell('text', cellstr(string(patterns))), common{:}, ...
            'ValueKind', 'text', 'Id', id);
    end

    function d = termAssertion(variableKey, valueKey, id, varargin)
        d = did2.build.statement('assertion', deviceId, asTerm(ndi.daq.rigTerm(variableKey)), ...
            asTerm(ndi.daq.rigTerm(valueKey)), common{:}, 'ValueKind', 'term', 'Id', id, varargin{:});
    end

    function id = derived(role, sourceId)
        % an id for a document with no v1 predecessor: from its sibling's id
        % (or the device's) and its role
        if isempty(sourceId); sourceId = deviceId; end
        id = did2.convert.mintId(role, char(sourceId));
    end
end

function t = asTerm(t)
t = did2.build.term(char(t.node), char(t.name));
end
