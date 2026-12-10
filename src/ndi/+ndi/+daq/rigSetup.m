function setup = rigSetup(S, device)
%RIGSETUP What a rig's statements say about how its files are read.
%
%   SETUP = ndi.daq.rigSetup(S, DEVICE) reads the assertions about the rig
%   `device` entity DEVICE (an ndi.document, or its id) in the session S
%   (anything with database_search) and the software the rig is `read by`,
%   and returns a struct (pure data; ndi.daq.rigSystem builds the objects):
%
%     deviceId, name         the device's id and `name` (the rig's name; the
%                            v1 `daqsystem` id is the device's id)
%     recordingPatterns      cellstr: the recording file patterns
%     navigatorId            the id of the recording-file-pattern assertion
%                            (the v1 `filenavigator` id)
%     navigatorClass         from the `epoch file grouping` assertion
%                            (ndi.file.navigator when the rig states none)
%     probeMapPatterns       cellstr: the probe-map file patterns ({} if none)
%     probeMapClass          from the `probe map file format` assertion
%                            (ndi.epoch.epochprobemap_daqsystem when none)
%     recordingFormat        the recording file format term {node, name}
%     readerId               the id of the recording-file-format assertion
%                            (the v1 `daqreader` id)
%     software               the `read by` software entity's properties
%                            ([] if the rig names none)
%     readerClass, readerArgs, systemClass
%                            from ndi.daq.readerClassFor(recordingFormat,
%                            software)
%     stimulus               struct array, one per stimulus-parameter-file-
%                            format assertion (in id order): id (that
%                            assertion's id: the v1 `daqmetadatareader` id),
%                            format, pattern (its `file name pattern`
%                            condition), class, args
%     placeholderTerms       true while any term the read compares is a
%                            placeholder (private/rigStatementTerms.m)
%
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the
%   rig] (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#414): the rig's recording file pattern
%   (text), recording file format (a file-format term), stimulus-parameter
%   file pattern and format and probe-map pattern are assertions about its
%   device, the software that reads its files is a relation; "the v1
%   `daqsystem` id goes to the rig's device entity, and the v1
%   `filenavigator`, `daqreader` and `daqmetadatareader` ids go to the
%   assertions that replace them".
%
%   THE SHAPE READ is the mapping spec's section 2 (scratchpad
%   daq_B_spec.md, Proposed, not decided, 2026-12-10). Where the spec leaves
%   a question open this reader accepts each candidate:
%     - OPEN-4: a stimulus file's pattern is a `file name pattern`
%       `conditions` entry on its format assertion; a rig whose pattern is a
%       separate `stimulus parameter file pattern` assertion is read when it
%       states exactly one stimulus format;
%     - OPEN-1 / OPEN-3: the `epoch file grouping` and `probe map file
%       format` assertions are optional (the defaults above);
%     - OPEN-5: the `read by` relation is a directed relation with the
%       device as `child_id` and the software entity as `parent_id`
%       (dataset-level: found through ndi.v2.getDocument).
%   A pattern assertion's value is the `text` kind's list; several
%   assertions of one variable are read in id order and concatenated, and
%   the first one's id is the object's id. Several stimulus formats are kept
%   in id order (the spec keeps v1 order by datestamp, then id).
%   Terms: private/rigStatementTerms.m (NOT approved; placeholders).
%
%   Errors: NDI:daq:rigSetup:noDevice, NDI:daq:rigSetup:missing (no
%   recording file pattern or format), NDI:daq:rigSetup:several (two
%   recording formats, or two `read by` programs).
%
%   See also ndi.daq.rigSystem, ndi.daq.rigSystems, ndi.daq.readerClassFor.

arguments
    S
    device
end

if ischar(device) || (isstring(device) && isscalar(device))
    d = ndi.v2.getDocument(S, char(device));
    if isempty(d)
        error('NDI:daq:rigSetup:noDevice', 'No document %s in the session.', char(device));
    end
    device = d;
end
p = ndi.v2.props(device);
setup = struct();
setup.deviceId = ndi.document.idOf(p);
setup.name = char(ndi.v2.blockOf(p, 'entity', 'name', ''));
placeholder = false;

A = assertionsAbout(S, setup.deviceId);

% ---- recording files -------------------------------------------------------
[setup.recordingPatterns, ids] = textsOf(A, 'recordingFilePattern');
if isempty(setup.recordingPatterns)
    error('NDI:daq:rigSetup:missing', ...
        'The rig %s (%s) states no recording file pattern.', setup.name, setup.deviceId);
end
setup.navigatorId = ids{1};
setup.probeMapPatterns = textsOf(A, 'probeMapFilePattern');

[fmts, fids] = termsOf(A, 'recordingFileFormat');
if isempty(fmts)
    error('NDI:daq:rigSetup:missing', ...
        'The rig %s (%s) states no recording file format.', setup.name, setup.deviceId);
end
if numel(fmts) > 1
    error('NDI:daq:rigSetup:several', ...
        'The rig %s (%s) states %d recording file formats.', setup.name, setup.deviceId, numel(fmts));
end
setup.recordingFormat = fmts{1};
setup.readerId = fids{1};

% ---- the reading program ---------------------------------------------------
setup.software = readBy(S, setup.deviceId, setup.name);
swArg = '';
if ~isempty(setup.software)
    swArg = setup.software;
end
[setup.readerClass, setup.readerArgs, info] = ndi.daq.readerClassFor(setup.recordingFormat, swArg);
setup.systemClass = info.system;
placeholder = placeholder || info.placeholder;

% ---- navigator and probe map classes (OPEN-1, OPEN-3) ----------------------
[~, N, PM] = readerClassTable();
setup.navigatorClass = 'ndi.file.navigator';
g = termsOf(A, 'epochFileGrouping');
if numel(g) > 1
    error('NDI:daq:rigSetup:several', ...
        'The rig %s (%s) states %d epoch file groupings.', setup.name, setup.deviceId, numel(g));
end
if ~isempty(g)
    k = strcmp({N.grouping}, ndi.daq.rigTerm('groupingKeyOf', g{1}));
    if ~any(k)
        error('NDI:daq:rigSetup:unknownGrouping', ...
            'The rig %s (%s) states the epoch file grouping %s (%s), which NDI does not know.', ...
            setup.name, setup.deviceId, g{1}.node, g{1}.name);
    end
    setup.navigatorClass = N(k).class;
end
setup.probeMapClass = 'ndi.epoch.epochprobemap_daqsystem';
pm = termsOf(A, 'probeMapFileFormat');
if numel(pm) > 1
    error('NDI:daq:rigSetup:several', ...
        'The rig %s (%s) states %d probe map file formats.', setup.name, setup.deviceId, numel(pm));
end
if ~isempty(pm)
    k = strcmp({PM.format}, ndi.daq.rigTerm('formatKeyOf', pm{1}));
    if ~any(k)
        error('NDI:daq:rigSetup:unknownProbeMapFormat', ...
            'The rig %s (%s) states the probe map file format %s (%s), which NDI does not know.', ...
            setup.name, setup.deviceId, pm{1}.node, pm{1}.name);
    end
    setup.probeMapClass = PM(k).class;
end

% ---- stimulus-parameter files (OPEN-4) -------------------------------------
setup.stimulus = struct('id', {}, 'format', {}, 'pattern', {}, 'class', {}, 'args', {});
[sfmt, sfids, sconds] = termsOf(A, 'stimulusFileFormat');
loose = textsOf(A, 'stimulusFilePattern');   % the separate-assertion form
if ~isempty(loose) && numel(sfmt) ~= 1
    error('NDI:daq:rigSetup:stimulusPairing', ...
        ['The rig %s (%s) states stimulus parameter file patterns as separate ' ...
         'assertions and %d stimulus formats; which pattern has which format is ' ...
         'not stated.'], setup.name, setup.deviceId, numel(sfmt));
end
for k = 1:numel(sfmt)
    pat = conditionTexts(sconds{k}, 'fileNamePattern');
    if isempty(pat)
        pat = loose;
    end
    if isempty(pat)
        error('NDI:daq:rigSetup:missing', ...
            'The stimulus parameter file format assertion %s of rig %s states no file name pattern.', ...
            sfids{k}, setup.name);
    end
    if numel(pat) > 1
        error('NDI:daq:rigSetup:several', ...
            ['The stimulus parameter file format assertion %s of rig %s states %d ' ...
             'file name patterns; an NDI metadata reader takes one.'], sfids{k}, setup.name, numel(pat));
    end
    [c, a, i2] = ndi.daq.readerClassFor(sfmt{k}, '', 'Role', 'stimulus');
    placeholder = placeholder || i2.placeholder;
    setup.stimulus(end+1) = struct('id', sfids{k}, 'format', sfmt{k}, ...
        'pattern', pat{1}, 'class', c, 'args', {a});
end
setup.placeholderTerms = placeholder || anyPlaceholderVariable();
end

% =============================================================================

function A = assertionsAbout(S, id)
% the assertion documents whose entity_id is ID, sorted by id
A = S.database_search(ndi.v2.isaQuery('assertion') & ...
    ndi.query('', 'depends_on', 'entity_id', id));
if isempty(A)
    A = {};
    return;
end
ids = cellfun(@(d) ndi.document.idOf(ndi.v2.props(d)), A, 'UniformOutput', false);
[~, o] = sort(ids);
A = A(o);
end

function tf = isVariable(d, key)
v = ndi.v2.blockOf(ndi.v2.props(d), 'statement', 'variable', []);
tf = ~isempty(v) && ndi.daq.rigTerm(key, 'matches', v);
end

function [texts, ids] = textsOf(A, key)
% every text the KEY assertions hold, in order; IDS{k} is the id of the
% assertion that holds TEXTS{k}
texts = {}; ids = {};
for k = 1:numel(A)
    if ~isVariable(A{k}, key), continue; end
    p = ndi.v2.props(A{k});
    t = asTexts(ndi.v2.valueCell(p, 'text', []));
    if isempty(t)
        t = asTexts(ndi.v2.blockOf(p, 'value', 'value', []));
    end
    id = ndi.document.idOf(p);
    texts = [texts, t]; %#ok<AGROW>
    ids = [ids, repmat({id}, 1, numel(t))]; %#ok<AGROW>
end
end

function t = asTexts(v)
% a text value in any of its shapes, as a row cellstr
t = {};
if isempty(v), return; end
if ischar(v)
    t = {v};
elseif isstring(v)
    t = cellstr(v(:)');
elseif iscell(v)
    for k = 1:numel(v)
        t = [t, asTexts(v{k})]; %#ok<AGROW>
    end
elseif isstruct(v) && isfield(v, 'text')
    for k = 1:numel(v)
        t = [t, asTexts(v(k).text)]; %#ok<AGROW>
    end
end
t = reshape(t, 1, []);
end

function [terms, ids, conds] = termsOf(A, key)
% the term values of the KEY assertions, their ids, and their `conditions`
terms = {}; ids = {}; conds = {};
for k = 1:numel(A)
    if ~isVariable(A{k}, key), continue; end
    p = ndi.v2.props(A{k});
    v = ndi.v2.valueCell(p, 'term', []);
    if iscell(v) && ~isempty(v), v = v{1}; end
    if isstruct(v) && ~isempty(v) && (isfield(v, 'node') || isfield(v, 'name'))
        terms{end+1} = struct('node', fieldText(v(1), 'node'), 'name', fieldText(v(1), 'name')); %#ok<AGROW>
        ids{end+1} = ndi.document.idOf(p); %#ok<AGROW>
        conds{end+1} = ndi.v2.blockOf(p, 'statement', 'conditions', []); %#ok<AGROW>
    end
end
end

function t = conditionTexts(C, key)
% the texts of the conditions entry whose variable is the term KEY
t = {};
if isempty(C), return; end
if isstruct(C), C = num2cell(C); end
for k = 1:numel(C)
    e = C{k};
    if ~isstruct(e) || ~isfield(e, 'variable') || ~ndi.daq.rigTerm(key, 'matches', e.variable)
        continue;
    end
    if isfield(e, 'text')
        t = [t, asTexts(e.text)]; %#ok<AGROW>
    end
end
end

function s = fieldText(v, f)
s = '';
if isfield(v, f) && ~isempty(v.(f)), s = char(v.(f)); end
end

function sw = readBy(S, deviceId, name)
% the software entity the rig's `read by` relation names; [] for none
sw = [];
R = S.database_search(ndi.v2.isaQuery('directed_relation') & ...
    ndi.query('', 'depends_on', 'child_id', deviceId));
targets = {};
for k = 1:numel(R)
    p = ndi.v2.props(R{k});
    rel = ndi.v2.blockOf(p, 'directed_relation', 'relation', []);
    if isempty(rel) || ~ndi.daq.rigTerm('readBy', 'matches', rel), continue; end
    targets = [targets, ndi.v2.edgeIds(p, 'parent_id')]; %#ok<AGROW>
end
targets = unique(targets);
if isempty(targets)
    return;
end
if numel(targets) > 1
    error('NDI:daq:rigSetup:several', ...
        'The rig %s (%s) is read by %d programs.', name, deviceId, numel(targets));
end
d = ndi.v2.getDocument(S, targets{1});
if ~isempty(d)
    sw = ndi.v2.props(d);
end
end

function tf = anyPlaceholderVariable()
T = ndi.daq.rigTerm();
f = fieldnames(T.variables);
tf = any(cellfun(@(k) T.variables.(k).placeholder, f)) || T.relations.readBy.placeholder;
end
