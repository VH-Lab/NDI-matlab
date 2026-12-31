function [P, out] = observationRows(dataParentDir, sessions, S, R, times, options)
%OBSERVATIONROWS Stage 9 (Haley) as rows of the v2 writer: ambient temperature and humidity.
%
%   [P, OUT] = ndi.setup.conv.haley.observationRows(DATAPARENTDIR, SESSIONS, S, R, TIMES, ...)
%   turns stage 9 of the Haley import for the sessions SESSIONS
%   (ndi.setup.conv.haley.sessionList), their subjects S (subjectList) and
%   recordings R (recordingList) into rows of the v2 writer. It is called
%   by ndi.setup.conv.haley.writerRows ('Observations'), after stage 5
%   ('Epochs'), and its parts are added to writerRows' own. TIMES are the
%   time rows made before it (writerRows' time parts: stage 5's, 6's and
%   8's, each `label`, `part`). Nothing is written here. Part of
%   VH-Lab/NDI-matlab#1463.
%
%   The stage's rules stay in ndi.setup.conv.haley.observationDocuments
%   (the current path's stage 9 builder, which import_V2 runs): it is run
%   here for each session with placeholder ids, as import_V2 runs it, its
%   'RecordingRefs' from ndi.setup.conv.haley.sessionDocuments run the same
%   way (as epochRows runs it for stage 5), and every document it builds is
%   transcribed into a row, field by field and edge by edge, so nothing is
%   re-derived. What it builds, and the row each becomes:
%
%     observation      a `statement` observation row of value kind
%                      temperature or humidity: the plate its entity (by its
%                      local_identifier and session), the variable, the
%                      value (celsius with its source pair, or
%                      percent_relative_humidity) with its `aggregate`
%                      Arithmetic Mean, and the notes, as the builder wrote
%                      them; no method (did-schema [Haley's means are
%                      aggregates], Jess Haley, 2026-12-27; Q2 of
%                      VH-Lab/NDI-matlab#1532: "Stage 9 has no method"). Its
%                      time is '@time:<label of the time row>' until
%                      ndi.setup.conv.haley.nameTimes gives it the id
%     its time         a plate filmed once is timed by its video's own UTC
%                      time: stage 5's row of that time (framed by the
%                      epoch, frame + frame_session), found in TIMES by its
%                      frame and reading; not made again. A plate filmed
%                      more than once is timed by a window of its own, a
%                      bare date-time with no frame (the builder's
%                      ndi.setup.V2.utcReference without 'Frame'),
%                      transcribed as stage 6's and 8's frameless times are
%                      (the writer finds a frameless date-time by its
%                      reading, VH-Lab/NDI-matlab#1531): a window with the
%                      same cells as a row in TIMES names that row (one key,
%                      one time); else it is a new row
%   A document of any other shape is an error here, never dropped. A time
%   the builder names that is neither of these is an error too.
%
%   The probe. The current path's observations name the temperature probe
%   (stage 2's dataset-level device) as their instrument. Stage 2's
%   dataset-level devices are not rows yet (writerRows OUT.waiting: the
%   writer keys a device by its owning session). Builder's choice: with no
%   'InstrumentId' the rows are made without instrument_id, as the builder
%   then builds them, and, when the spec's `environment` names an
%   instrument, each row's instrument edge is listed in OUT.waiting and
%   counted in counts.waiting_observations. With 'InstrumentId' (the
%   probe's id, written another way) each row names it by id.
%
%   Options:
%     'Environment'    the spec's `environment` section (required), as
%                      import_V2 gives observationDocuments
%     'InstrumentId'   the probe's document id (default '': see above)
%     'ReadVideos'     as sessionDocuments (default true): give what stage 5
%                      gives (it decides which recordings are epochs)
%     'InstrumentIds'  as sessionDocuments (default none), as stage 5
%   Builder's choice: sessionDocuments is run here with 'Checksums' false.
%   Only its recordings' times and subjects are read, and the checksums
%   change neither; stage 5 (epochRows) reads them.
%
%   P: statements, time_references, each a struct array of parts (`label`,
%   `part`: `spec`, `rows`, `sheets`), as writerRows keeps them.
%   OUT: counts (ambient_temperature, ambient_humidity: the statement rows;
%   observation_times: the new time rows; observation_times_shared: the
%   statements whose time is a row made before (stage 5's, or one of
%   TIMES with the same cells); waiting_observations), skipped
%   (observationDocuments' skips, with their reasons), waiting (cellstr).
%
%   See also ndi.setup.conv.haley.writerRows, ndi.setup.conv.haley.observationDocuments,
%   ndi.setup.conv.haley.epochRows, ndi.setup.conv.haley.nameTimes.

arguments
    dataParentDir (1,:) char {mustBeFolder}
    sessions table
    S table
    R table
    times
    options.Environment (1,1) struct
    options.InstrumentId (1,:) char = ''
    options.ReadVideos (1,1) logical = true
    options.InstrumentIds = containers.Map()
end
if ~isfield(options, 'Environment')
    error('ndi:setup:conv:haley:noEnvironment', ...
        'Stage 9 needs ''Environment'' (the spec''s `environment` section).');
end
env = options.Environment;
probeNamed = isfield(env, 'instrument') && ~isempty(env.instrument);

out = struct('counts', struct('ambient_temperature', 0, 'ambient_humidity', 0, ...
    'observation_times', 0, 'observation_times_shared', 0, 'waiting_observations', 0), ...
    'skipped', {{}}, 'waiting', {{}});
emptyParts = struct('label', {}, 'part', {});
P = struct('statements', {emptyParts}, 'time_references', {emptyParts});

timeSpec = ndi.v2.writer.kindSpec('time_reference');
timeColumns = {timeSpec.main.path};
statementParts = containers.Map();   % direction|value kind -> label, spec, rows
timeParts = containers.Map();        % a time row's columns -> label, part
newTimeOf = containers.Map();        % a new time row's cells -> its label
order = struct('statements', {{}}, 'times', {{}});
keyedByDataset = containers.Map();   % entity type node -> keyed by the dataset
epochNode = 'EMPTY:0000383';
if isempty(times)
    times = emptyParts;
end

for s = 1:height(sessions)
    sesLocal = char(sessions.local_identifier{s});
    sesPid = did.ido.unique_id();
    row = sessions(s, :);
    row.session_id = {sesPid};
    row.session_doc_id = {sesPid};
    built = ndi.setup.conv.haley.sessionDocuments(dataParentDir, row, S, R, ...
        'InstrumentIds', options.InstrumentIds, 'Checksums', false, ...
        'ReadVideos', options.ReadVideos);
    % placeholder id -> what names it in a row
    local = containers.Map();    % entity id -> local_identifier
    scope = containers.Map();    % entity id -> its session's local_identifier ('' dataset-keyed)
    subjectIds = built.subjectIds;
    subjects = subjectIds.keys;
    for k = 1:numel(subjects)
        id = subjectIds(subjects{k});
        local(id) = subjects{k};
        scope(id) = '';
        at = find(strcmp(S.local_identifier, subjects{k}), 1);
        if ~isempty(at) && ~datasetKeyedType(ndi.v2.vocabTerm('entity_type', S.type{at}))
            scope(id) = sesLocal;
        end
    end
    epochOf = containers.Map();      % epoch id -> its local_identifier
    recordingTimes = containers.Map();   % a recording's UTC time id -> its properties
    for d = 1:numel(built.documents)
        q = ndi.v2.props(built.documents{d});
        c = char(q.document_class.class_name);
        if strcmp(c, 'entity')
            t = ndi.v2.blockOf(q, 'entity', 'entity_type', []);
            if ~isstruct(t)
                t = ndi.v2.blockOf(q, 'entity', 'type', []);
            end
            if isstruct(t) && strcmp(char(t.node), epochNode)
                epochOf(ndi.document.idOf(q)) = char(ndi.v2.blockOf(q, 'entity', 'local_identifier', ''));
            end
        end
    end
    refs = built.recordingRefs.values;
    for d = 1:numel(built.documents)
        q = ndi.v2.props(built.documents{d});
        if strcmp(char(q.document_class.class_name), 'time_reference') && ...
                any(strcmp(refs, ndi.document.idOf(q)))
            recordingTimes(ndi.document.idOf(q)) = q;
        end
    end

    ses = table({sesPid}, {sesLocal}, 'VariableNames', {'session_id', 'local_identifier'});
    ob = ndi.setup.conv.haley.observationDocuments(ses, R, subjectIds, 'Environment', env, ...
        'InstrumentId', options.InstrumentId, 'RecordingRefs', built.recordingRefs);
    out.skipped = [out.skipped, reshape(ob.skipped, 1, [])];
    props = reshape(cellfun(@ndi.v2.props, ob.documents, 'UniformOutput', false), 1, []);
    cls = cellfun(@(q) char(q.document_class.class_name), props, 'UniformOutput', false);
    ownTimes = containers.Map();     % a window's id -> its properties
    for d = find(strcmp(cls, 'time_reference'))
        ownTimes(ndi.document.idOf(props{d})) = props{d};
    end
    timeLabel = containers.Map();    % time id -> its row's label
    for d = 1:numel(props)
        if ~strcmp(cls{d}, 'time_reference')
            statementRow(props{d});
        end
    end
end

P.statements = collectStatements(statementParts, order.statements);
P.time_references = collectTimes(timeParts, order.times);

    % ---- statements -------------------------------------------------------
    function statementRow(q)
        % one stage 9 observation, transcribed field by field and edge by
        % edge, as writerRows transcribes stage 8's statements
        c = char(q.document_class.class_name);
        chain = ndi.v2.classChain(q);
        if ~any(strcmp(chain, 'statement'))
            error('ndi:setup:conv:haley:stage9Class', ...
                'observationDocuments built a %s; stage 9 transcribes statements and times.', c);
        end
        vk = valueKindOf(c, chain);
        if ~any(strcmp(vk, {'temperature', 'humidity'}))
            error('ndi:setup:conv:haley:stage9Class', ...
                'observationDocuments built a %s %s; stage 9 builds temperature and humidity.', c, vk);
        end
        partKey = [c '|' vk];
        if isKey(statementParts, partKey)
            sPart = statementParts(partKey);
        else
            sPart = struct('label', sprintf('stage 9: %s %s', c, vk), ...
                'spec', ndi.v2.writer.kindSpec('statement', c, vk), 'rows', {{}});
            order.statements{end+1} = partKey;
        end
        sSpec = sPart.spec;
        mainCols = {sSpec.main.path};
        listNames = {};
        listColumns = {};
        if ~isempty(sSpec.lists)
            listNames = {sSpec.lists.name};
            listColumns = arrayfun(@(x) {x.columns.path}, sSpec.lists, 'UniformOutput', false);
        end
        sVals = containers.Map();
        lists = containers.Map();
        entityId = oneEdge(q, 'entity_id');
        if ~isKey(local, entityId)
            error('ndi:setup:conv:haley:stage9Edge', ...
                'observationDocuments built an observation of %s, not a subject of %s.', entityId, sesLocal);
        end
        entity = local(entityId);
        variable = ndi.v2.blockOf(q, 'statement', 'variable', struct('name', ''));
        label = sprintf('stage 9: %s/%s %s', sesLocal, entity, char(variable.name));
        sVals('entity') = entity;
        if ~isempty(scope(entityId))
            sVals('entity_session') = scope(entityId);
        end
        % the edges: the entity (above), the time by its row, any other by id
        dep = {};
        if isfield(q, 'depends_on') && ~isempty(q.depends_on)
            dep = q.depends_on;
            if isstruct(dep), dep = num2cell(dep); end
        end
        edgeNames = unique(cellfun(@(x) char(x.name), dep, 'UniformOutput', false), 'stable');
        hasInstrument = false;
        for j = 1:numel(edgeNames)
            name = edgeNames{j};
            targets = ndi.v2.edgeIds(q, name);
            targets = targets(~cellfun(@isempty, targets));
            if isempty(targets) || strcmp(name, 'entity_id')
                continue;
            end
            if numel(targets) > 1
                error('ndi:setup:conv:haley:stage9Edge', '%s: %d %s edges; stage 9 gives one.', ...
                    label, numel(targets), name);
            end
            target = char(targets{1});
            if ~any(strcmp(mainCols, name))
                error('ndi:setup:conv:haley:stage9Column', ...
                    '%s: the writer''s %s template has no column %s.', label, sPart.label, name);
            end
            if strcmp(name, 'time_reference_id')
                target = ['@time:' timeOf(target, label)];
            elseif strcmp(name, 'instrument_id')
                hasInstrument = true;
            end
            sVals(name) = target;
        end
        if ~hasInstrument && probeNamed
            out.waiting{end+1} = sprintf(['%s: its instrument, the probe %s (a stage 2 ' ...
                'dataset-level device), waits: the writer keys a device by its owning session, and ' ...
                'no session owns it; the row is made without instrument_id'], label, env.instrument);
            out.counts.waiting_observations = out.counts.waiting_observations + 1;
        end
        % the fields, every one the builder wrote; root bookkeeping and the
        % fields the writer derives (data_type, source_data_type, external:
        % ndi.v2.writer.kindSpec) are not columns
        skip = {'id', 'document_creation_timestamp', 'version', 'version_reason', 'version_by', ...
            'retracted', 'document_class', 'depends_on', 'files', ...
            'data_type', 'source_data_type', 'external'};
        f = fieldnames(q);
        for j = 1:numel(f)
            if ~any(strcmp(skip, f{j}))
                flattenInto(q.(f{j}), f{j}, sVals, lists, mainCols, listNames, listColumns, ...
                    label, sPart.label);
            end
        end
        sPart.rows{end+1} = struct('label', label, 'vals', sVals, 'lists', lists);
        statementParts(partKey) = sPart;
        out.counts.(['ambient_' vk]) = out.counts.(['ambient_' vk]) + 1;
    end

    % ---- times ------------------------------------------------------------
    function rowLabel = timeOf(id, what)
        % the label of the time row for the builder's time ID: stage 5's
        % row of a recording's UTC time, or the window's row
        if isKey(timeLabel, id)
            rowLabel = timeLabel(id);
            if ~startsWith(rowLabel, 'stage 9 ')
                out.counts.observation_times_shared = out.counts.observation_times_shared + 1;
            end
            return;
        end
        if isKey(recordingTimes, id)
            rowLabel = stageFiveRow(recordingTimes(id), what);
            out.counts.observation_times_shared = out.counts.observation_times_shared + 1;
        elseif isKey(ownTimes, id)
            rowLabel = windowRow(ownTimes(id), what);
        else
            error('ndi:setup:conv:haley:stage9Time', ...
                '%s: its time is neither a recording''s UTC time nor a window the builder made.', what);
        end
        timeLabel(id) = rowLabel;
    end

    function rowLabel = stageFiveRow(q, what)
        % stage 5's row of the recording's UTC time Q: framed by the epoch
        % (frame + frame_session), with no origin, the same start
        frames = ndi.v2.edgeIds(q, 'frame_id');
        if ~isscalar(frames) || ~isKey(epochOf, frames{1})
            error('ndi:setup:conv:haley:stage9Time', ...
                '%s: its video''s UTC time is not framed by one epoch.', what);
        end
        epoch = epochOf(frames{1});
        v = ndi.v2.blockOf(q, 'time_reference', 'value', struct());
        start = '';
        if isstruct(v) && isfield(v, 'start') && isstruct(v.start) && isfield(v.start, 'datetime')
            start = char(string(v.start.datetime));
        end
        if isempty(start)
            error('ndi:setup:conv:haley:stage9Time', '%s: its video''s UTC time has no start.', what);
        end
        hits = {};
        for k = 1:numel(times)
            sh = times(k).part.rows;
            cols = sh.columns;
            colAt = @(name) find(strcmp(cols, name), 1);
            iRow = colAt('@row');
            iFrame = colAt('frame');
            iSes = colAt('frame_session');
            iStart = colAt('value.start.datetime');
            iOrigin = colAt('origin_id');
            if isempty(iRow) || isempty(iFrame) || isempty(iSes) || isempty(iStart)
                continue;
            end
            for i = 1:size(sh.cells, 1)
                if strcmp(cellText(sh.cells{i, iFrame}), epoch) && strcmp(cellText(sh.cells{i, iSes}), sesLocal) ...
                        && strcmp(cellText(sh.cells{i, iStart}), start) ...
                        && (isempty(iOrigin) || isempty(cellText(sh.cells{i, iOrigin})))
                    hits{end+1} = cellText(sh.cells{i, iRow}); %#ok<AGROW>
                end
            end
        end
        hits = unique(hits, 'stable');
        if ~isscalar(hits)
            error('ndi:setup:conv:haley:stage9Time', ['%s: its time is the UTC time of epoch %s/%s, ' ...
                'and %d stage 5 time rows have that frame and start (one is expected; stage 9 runs ' ...
                'after stage 5, writerRows ''Epochs'').'], what, sesLocal, epoch, numel(hits));
        end
        rowLabel = hits{1};
    end

    function rowLabel = windowRow(q, what)
        % a window of the plate's recordings: a bare date-time, its value
        % leaf by leaf as the builder wrote it, and its origin_relation if
        % any; a frame, origin, clock owner, repeat or clock tolerance is
        % not what observationDocuments builds, and is an error here
        for e = {'frame_id', 'origin_id', 'clock_owner_id'}
            if ~isempty(ndi.v2.edgeIds(q, e{1}))
                error('ndi:setup:conv:haley:stage9Time', ...
                    '%s: its window has a %s; observationDocuments builds a bare date-time.', what, e{1});
            end
        end
        for e = {'repeat', 'clock_tolerance'}
            if ~isEmptyLeaf(ndi.v2.blockOf(q, 'time_reference', e{1}, []))
                error('ndi:setup:conv:haley:stage9Time', ...
                    '%s: its window has a %s; observationDocuments builds a bare date-time.', what, e{1});
            end
        end
        [paths, values] = leaves(ndi.v2.blockOf(q, 'time_reference', 'value', struct()), 'value');
        if isempty(paths)
            error('ndi:setup:conv:haley:stage9Time', '%s: its window has no reading.', what);
        end
        [oPaths, oValues] = leaves(ndi.v2.blockOf(q, 'time_reference', 'origin_relation', []), ...
            'origin_relation');
        paths = [paths, oPaths];
        values = [values, oValues];
        [paths, o] = sort(paths);
        values = values(o);
        missing = setdiff(paths, timeColumns);
        if ~isempty(missing)
            error('ndi:setup:conv:haley:stage9Column', ...
                '%s: the writer''s time row has no column %s.', what, strjoin(missing, ', '));
        end
        % one key, one time: a row made before with the same cells is this time
        rowLabel = sameRow(paths, values);
        if ~isempty(rowLabel)
            out.counts.observation_times_shared = out.counts.observation_times_shared + 1;
            return;
        end
        key = jsonencode(struct('paths', {paths}, 'values', {values}));
        if isKey(newTimeOf, key)
            rowLabel = newTimeOf(key);
            return;
        end
        startAt = find(strcmp(paths, 'value.start.datetime'), 1);
        if isempty(startAt)
            error('ndi:setup:conv:haley:stage9Time', '%s: its window has no start date-time.', what);
        end
        rowLabel = sprintf('stage 9 time %d: %s/%s', newTimeOf.Count + 1, sesLocal, ...
            cellText(values{startAt}));
        setKey = strjoin(paths, ',');
        if isKey(timeParts, setKey)
            te = timeParts(setKey);
        else
            te = struct('label', sprintf('stage 9: times (%s)', setKey), ...
                'part', newPart(timeSpec, [{'@row'}, paths]));
            order.times{end+1} = setKey;
        end
        te.part = addRow(te.part, [{rowLabel}, values]);
        timeParts(setKey) = te;
        newTimeOf(key) = rowLabel;
        out.counts.observation_times = out.counts.observation_times + 1;
    end

    function rowLabel = sameRow(paths, values)
        % the label of the row of TIMES whose non-blank cells are PATHS =
        % VALUES exactly, '' when none
        rowLabel = '';
        for k = 1:numel(times)
            sh = times(k).part.rows;
            iRow = find(strcmp(sh.columns, '@row'), 1);
            if isempty(iRow) || ~all(ismember(paths, sh.columns))
                continue;
            end
            for i = 1:size(sh.cells, 1)
                given = ~cellfun(@isEmptyLeaf, sh.cells(i, :));
                given(iRow) = false;
                cols = sh.columns(given);
                cellsOf = sh.cells(i, given);
                [cols, o] = sort(cols);
                if isequal(cols, paths) && isequal(cellsOf(o), values)
                    rowLabel = cellText(sh.cells{i, iRow});
                    return;
                end
            end
        end
    end

    function tf = datasetKeyedType(t)
        node = char(t.node);
        if ~isKey(keyedByDataset, node)
            ks = ndi.v2.writer.kindSpec('entity', t);
            keyedByDataset(node) = ks.datasetKeyed;
        end
        tf = keyedByDataset(node);
    end
end

% ---------------------------------------------------------------------------

function L = collectStatements(M, keys)
% the statement parts of M, in the order KEYS were first made
L = struct('label', {}, 'part', {});
for k = 1:numel(keys)
    e = M(keys{k});
    L(end+1) = struct('label', e.label, 'part', rowsToPart(e.spec, e.rows)); %#ok<AGROW>
end
end

function L = collectTimes(M, keys)
L = struct('label', {}, 'part', {});
for k = 1:numel(keys)
    e = M(keys{k});
    L(end+1) = struct('label', e.label, 'part', e.part); %#ok<AGROW>
end
end

function t = cellText(v)
% a cell as text ('' for a blank one)
if isempty(v)
    t = '';
elseif ischar(v) || isstring(v)
    t = char(v);
else
    t = char(string(v));
end
end

function p = rowsToPart(spec, rows)
% a part from transcribed ROWS (each label, vals, lists), as writerRows
% makes stage 8's: the main sheet's columns are every column a row gives,
% in the order first given, a row that does not give one leaving it blank;
% each list sheet the same, its `@row` the row's label and `@index` the
% entry's position
cols = {'@row'};
for k = 1:numel(rows)
    cols = [cols, reshape(setdiff(keys(rows{k}.vals), cols, 'stable'), 1, [])]; %#ok<AGROW>
end
p = newPart(spec, cols);
listCols = containers.Map();
for k = 1:numel(rows)
    v = repmat({''}, 1, numel(cols));
    v{1} = rows{k}.label;
    for c = 2:numel(cols)
        if isKey(rows{k}.vals, cols{c})
            v{c} = rows{k}.vals(cols{c});
        end
    end
    p = addRow(p, v);
    for n = reshape(keys(rows{k}.lists), 1, [])
        if ~isKey(listCols, n{1})
            listCols(n{1}) = {'@row', '@index'};
        end
        L = rows{k}.lists(n{1});
        for i = 1:numel(L)
            listCols(n{1}) = [listCols(n{1}), reshape(setdiff(keys(L{i}), listCols(n{1}), 'stable'), 1, [])];
        end
    end
end
names = keys(listCols);
sheets = [];
for s = 1:numel(names)
    lc = listCols(names{s});
    sh = newSheet(names{s}, lc);
    for k = 1:numel(rows)
        if ~isKey(rows{k}.lists, names{s})
            continue;
        end
        L = rows{k}.lists(names{s});
        for i = 1:numel(L)
            v = repmat({''}, 1, numel(lc));
            v{1} = rows{k}.label;
            v{2} = i;
            for c = 3:numel(lc)
                if isKey(L{i}, lc{c})
                    v{c} = L{i}(lc{c});
                end
            end
            sh.cells(end+1, :) = v;
        end
    end
    if isempty(sheets)
        sheets = sh;
    else
        sheets(end+1) = sh; %#ok<AGROW>
    end
end
p.sheets = sheets;
end

function flattenInto(v, path, vals, lists, mainCols, listNames, listColumns, label, partLabel)
% the field V at PATH of a statement into the row's cells VALS (a Map,
% column -> cell) and list entries LISTS (a Map, list sheet -> cell of
% Maps, entry column -> cell), as writerRows flattens stage 8's: a list
% sheet's field as its entries, a structure leaf by leaf, a value as its
% cell; empty values are left out. A value the template has no column for
% is an error, not dropped.
at = find(strcmp(listNames, path), 1);
if ~isempty(at)
    if isEmptyLeaf(v)
        return;
    end
    if isstruct(v)
        entries = num2cell(reshape(v, 1, []));
    elseif iscell(v)
        entries = reshape(v, 1, []);
    elseif ischar(v) || isstring(v)
        entries = {char(v)};
    else
        entries = num2cell(reshape(v, 1, []));
    end
    L = cell(1, numel(entries));
    for i = 1:numel(entries)
        m = containers.Map();
        if isstruct(entries{i})
            entryInto(entries{i}, '', m, sprintf('%s (%s entry %d)', label, path, i));
        else
            m('value') = cellOf(entries{i}, sprintf('%s (%s entry %d)', label, path, i));
        end
        unknown = setdiff(keys(m), listColumns{at});
        if ~isempty(unknown)
            error('ndi:setup:conv:haley:stage9Column', ...
                '%s: the writer''s %s template''s %s sheet has no column %s.', ...
                label, partLabel, path, strjoin(unknown, ', '));
        end
        L{i} = m;
    end
    lists(path) = L;
    return;
end
if isstruct(v) && isscalar(v)
    f = fieldnames(v);
    for k = 1:numel(f)
        flattenInto(v.(f{k}), [path '.' f{k}], vals, lists, mainCols, listNames, listColumns, ...
            label, partLabel);
    end
    return;
end
if isEmptyLeaf(v)
    return;
end
if ~any(strcmp(mainCols, path))
    error('ndi:setup:conv:haley:stage9Column', ...
        '%s: the writer''s %s template has no column %s.', label, partLabel, path);
end
vals(path) = cellOf(v, [label ' ' path]);
end

function entryInto(v, prefix, m, what)
% one list entry's leaves into M (entry column -> cell)
f = fieldnames(v);
for k = 1:numel(f)
    path = f{k};
    if ~isempty(prefix), path = [prefix '.' f{k}]; end
    x = v.(f{k});
    if isstruct(x) && isscalar(x)
        entryInto(x, path, m, what);
    elseif ~isEmptyLeaf(x)
        m(path) = cellOf(x, [what ' ' path]);
    end
end
end

function x = cellOf(v, what)
% a value as a writer cell: text as text, a logical as 'true' / 'false', a
% number as itself
if isstring(v), v = char(v); end
if islogical(v) && isscalar(v)
    x = 'false';
    if v, x = 'true'; end
elseif ischar(v) || (isnumeric(v) && isscalar(v))
    x = v;
else
    error('ndi:setup:conv:haley:stage9Cell', '%s is not one value.', what);
end
end

function [paths, values] = leaves(v, prefix)
% the leaves of struct V as dotted PATHS under PREFIX and their cell
% VALUES (text as text, a logical as 'true' / 'false', a number as
% itself), as writerRows reads stage 6's and 8's times; empty leaves are
% left out
paths = {};
values = {};
if isstruct(v) && isscalar(v)
    f = fieldnames(v);
    for k = 1:numel(f)
        [p, x] = leaves(v.(f{k}), [prefix '.' f{k}]);
        paths = [paths, p]; %#ok<AGROW>
        values = [values, x]; %#ok<AGROW>
    end
    return;
end
if isEmptyLeaf(v)
    return;
end
paths = {prefix};
values = {cellOf(v, ['the time leaf ' prefix])};
end

function tf = isEmptyLeaf(v)
tf = isempty(v) || (isstruct(v) && isscalar(v) && isempty(fieldnames(v))) || ...
    ((ischar(v) || isstring(v)) && strlength(strtrim(string(v))) == 0);
end

function id = oneEdge(p, name)
% the one target of edge NAME of document properties P
ids = ndi.v2.edgeIds(p, name);
ids = ids(~cellfun(@isempty, ids));
if numel(ids) ~= 1
    error('ndi:setup:conv:haley:edge', 'Expected one %s edge, found %d.', name, numel(ids));
end
id = char(ids{1});
end

function vk = valueKindOf(cls, chain)
% the value kind of a statement of direction CLS whose class chain is
% CHAIN: of the classes CHAIN adds to CLS's own chain, the value class with
% the longest chain of its own (the leaf mixin), as writerRows reads it
c = did2.schema.cache.shared();
base = c.documentChain(cls, '');
vk = '';
best = 0;
for x = reshape(setdiff(reshape(chain, 1, []), base, 'stable'), 1, [])
    if ~c.hasClass(x{1})
        continue;
    end
    own = c.documentChain(x{1}, '');
    if any(strcmp(own, 'value')) && ~any(strcmp(own, 'statement')) && numel(own) > best
        vk = x{1};
        best = numel(own);
    end
end
if isempty(vk)
    error('ndi:setup:conv:haley:valueKind', 'A %s with classes %s has no value kind.', ...
        cls, strjoin(chain, ', '));
end
end

function p = newPart(spec, columns)
p = struct('spec', spec, 'rows', newSheet('main', columns), 'sheets', []);
end

function s = newSheet(name, columns)
% a sheet: the one form the writer reads (ndi.v2.writer.readInput)
s = struct('name', name, 'columns', {columns}, 'cells', {cell(0, numel(columns))});
end

function p = addRow(p, vals)
p.rows.cells(end+1, :) = vals;
end
