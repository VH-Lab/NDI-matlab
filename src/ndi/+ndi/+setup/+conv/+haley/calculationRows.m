function [P, out] = calculationRows(dataParentDir, sessions, S, R, TIMES, STATEMENTS, options)
%CALCULATIONROWS Stages 10-11 (Haley) as rows of the v2 writer: coordinate systems, masks, tracks, encounters.
%
%   [P, OUT] = ndi.setup.conv.haley.calculationRows(DATAPARENTDIR, SESSIONS,
%   S, R, TIMES, STATEMENTS) turns stages 10 and 11 of the Haley import for
%   the sessions SESSIONS (ndi.setup.conv.haley.sessionList), their subjects
%   S (subjectList) and recordings R (recordingList) into rows of the v2
%   writer. It is called by ndi.setup.conv.haley.writerRows
%   ('Calculations'), after stage 5 (and stage 9, when it runs), which adds
%   P's parts to its own. TIMES and STATEMENTS are writerRows' time and
%   statement parts so far (struct arrays `label`, `part`): a time the
%   current path shares with stage 5 or 9 is named by that row, and a
%   recording or a target assertion a calculation takes as input is named
%   by its row. Nothing is written here. Part of VH-Lab/NDI-matlab#1463.
%
%   The stages' rules stay in the current path's builders, which import_V2
%   runs: ndi.setup.conv.haley.geometryDocuments (stage 10 part A: the
%   lab's coordinate system per video, the arena, reference mark and lawn
%   masks, each patch's center, radius and circularity, the nearest-patch
%   map, the lawn clip registration, and the lawn detection `method`
%   documents), trackDocuments (part B: each worm's tracks per video),
%   ecoliDocuments (part C: the E. coli normalized images, masks, profiles
%   and per-patch values) and encounterDocuments (stage 11: each worm's
%   encounters and the values keyed by them). They are run here for each
%   session with placeholder ids, as import_V2 runs them (sessionDocuments,
%   assertionDocuments for the target ids, and with 'Environment'
%   observationDocuments for the plate windows the encounters use), and
%   every document they build is transcribed into a row, field by field and
%   edge by edge, so nothing is re-derived. What each becomes:
%
%     method             a `method` row (ndi.v2.writer.kindSpec('method')):
%                        name, term, parameters
%     coordinate_system  a `coordinate_system` row: reference_point, the
%                        axes on the `axes` sheet, the referent (the
%                        recording statement it is the frame of) by id
%     calculation        a `statement` row of its direction and value kind,
%                        its variable fixed by the part; every field the
%                        builder wrote but the derived ones (data_type,
%                        source_data_type, external)
%       with a sampled_body  the row's `@data` (ndi.v2.writer.sampledData):
%                        the body's array, read back from the builder's
%                        ingested file, with the body's dimensions and
%                        notes; its fill value is the row's `@fill_value`
%                        (the nearest-patch track and map's 255 or 65535
%                        where the source did not track the worm, Jess
%                        Haley, 2026-12-31; NaN on a float body); the
%                        statement's own dimensions and covariates are the
%                        row's columns, as the builder writes them
%       with an opaque_body  the row's `@location` and `@format` (the
%                        E. coli normalized TIFF, recorded where it is, as
%                        stage 5's recordings are)
%     time_reference     the time a statement names: a time stage 5 or 9
%                        made a row of (the same cells) is named by that
%                        row; any other is a `time_references` row of its
%                        own (an encounter window), one per key
%
%   Every edge names its target as the writer reads it: an entity (a
%   plate, patch, worm, the software, interpreter and operating system) by
%   its local_identifier (and session), a time by '@time:<row label>'
%   (ndi.setup.conv.haley.nameTimes gives it the id), and a document (a
%   recording, a target assertion, a method, a coordinate system, another
%   calculation) by '@doc:<row label>' until ndi.setup.conv.haley.
%   nameDocuments gives it the id the writer mints from its key.
%   The software, interpreter and operating system are stage 2's rows,
%   named by their spec keys ('SoftwareKeys'); the probe of 'Environment'
%   by its spec key.
%
%   A calculation's time ([a calculation's time is its data's extent],
%   Jess Haley, 2026-12-27; VH-Lab/NDI-matlab#1551): each builder gives
%   every calculation its recording's time (or, for an encounter, the
%   plate's window), so every row names a time. A row that names none is
%   counted (OUT.counts.untimed) and listed (OUT.untimed): the writer then
%   takes its inputs' data extent, or refuses it with `no data extent`.
%
%   What waits (listed in OUT.waiting, counted in OUT.counts.waiting, never
%   dropped silently): a document the writer cannot take yet, and every
%   document that names one, each with its reason:
%     - a series of numbers in a column that is not a series column. A
%       value cell's field did-schema declares `series: true` (a quantity's
%       canonical field and source_numeric: the encounter-onset list, the
%       per-encounter speeds, distances, accelerations and fractions) is a
%       '<type> series' column (VH-Lab/NDI-matlab#1561) and takes the
%       series as built, NaN in place; any other number column takes one
%       number;
%     - a column the writer's template does not have.
%   A document of any other class is an error here, never dropped.
%
%   Options:
%     'Checksums'          sessionDocuments' (default false: the stage 5
%                          hashes are not needed to name a recording)
%     'ReadVideos'         as sessionDocuments (default true)
%     'Strains'            the spec's strains (assertionDocuments)
%     'Environment'        the spec's `environment` ([] none: the
%                          encounters get no plate windows, as import_V2
%                          without its observations stage)
%     'EcoliProfilesFile'  as ecoliDocuments' 'ProfilesFile'
%     'PatchLayout'        the spec's `ecoli_patch_layout`
%     'Encounters'         default true: stage 11 too
%     'SoftwareKeys'       the spec keys of the software, interpreter and
%                          operating system (default {'haley_analysis',
%                          'matlab', 'macos'}, the keys import_V2 reads)
%
%   P: statements, time_references, methods, coordinate_systems, each a
%   struct array of parts (`label`, `part`: `spec`, `rows`, `sheets`), as
%   writerRows keeps them.
%   OUT: counts (methods, coordinate_systems, calculations, geometry,
%   tracks, ecoli, encounters (calculation rows per builder), data (rows
%   with @data), files (rows with @location), calculation_times (new time
%   rows), calculation_times_shared (times named by a stage 5 or 9 row),
%   untimed, waiting, documents (the documents the builders built, the
%   denominator)), skipped (the builders' skips), waiting ('<row label>:
%   <why>'), untimed ('<row label>: ...'),
%   labels (struct array: label, stage, class, id: each row's label and
%   the placeholder id of the document it transcribes).
%
%   See also ndi.setup.conv.haley.writerRows, ndi.setup.conv.haley.epochRows,
%   ndi.setup.conv.haley.nameDocuments, ndi.setup.conv.haley.geometryDocuments.

arguments
    dataParentDir (1,:) char {mustBeFolder}
    sessions table
    S table
    R table
    TIMES struct
    STATEMENTS struct
    options.Checksums (1,1) logical = false
    options.ReadVideos (1,1) logical = true
    options.Strains = struct([])
    options.Environment = []
    options.EcoliProfilesFile (1,:) char = ''
    options.PatchLayout = struct([])
    options.Encounters (1,1) logical = true
    options.SoftwareKeys (1,3) cell = {'haley_analysis', 'matlab', 'macos'}
end

out = struct('counts', struct('methods', 0, 'coordinate_systems', 0, 'calculations', 0, ...
    'geometry', 0, 'tracks', 0, 'ecoli', 0, 'encounters', 0, 'data', 0, 'files', 0, ...
    'calculation_times', 0, 'calculation_times_shared', 0, 'untimed', 0, 'waiting', 0, ...
    'documents', 0), 'skipped', {{}}, 'waiting', {{}}, 'untimed', {{}}, ...
    'labels', struct('label', {}, 'stage', {}, 'class', {}, 'id', {}));
emptyParts = struct('label', {}, 'part', {});
P = struct('statements', {emptyParts}, 'time_references', {emptyParts}, 'methods', {emptyParts}, ...
    'coordinate_systems', {emptyParts});

timeSpec = ndi.v2.writer.kindSpec('time_reference');
timeLists = {};
if ~isempty(timeSpec.lists), timeLists = {timeSpec.lists.name}; end
parts = containers.Map();        % part key -> struct kind, label, spec, sheets
order = {};                      % part keys, in the order first made
specs = containers.Map();        % part key -> kindSpec
local = containers.Map();        % entity id -> local_identifier
scope = containers.Map();        % entity id -> its session ('' dataset-keyed)
epochLabel = containers.Map();   % stage 5 epoch / rig id -> its row's label
docLabel = containers.Map();     % document id -> its row's label ('@doc:')
timeDoc = containers.Map();      % time id -> the time document
timeLabel = containers.Map();    % time id -> its row's label ('@time:')
timeOfKey = containers.Map();    % a new time row's canonical cells -> its label
keyedByDataset = containers.Map();
existingTimes = timeIndex(TIMES);
recordingRow = locationIndex(STATEMENTS);
targetName = containers.Map({'PATO:0001334', 'NCIT:C45786'}, {'diameter', 'spacing'});
lawnMethodIds = containers.Map();   % shared by every session, as import_V2 shares it
methodSession = did.ido.unique_id();
nLabel = 0;

% the software, interpreter and operating system: stage 2's rows, by spec key
run = struct('SoftwareId', did.ido.unique_id(), 'InterpreterId', did.ido.unique_id(), ...
    'OperatingSystemId', did.ido.unique_id());
runNames = fieldnames(run);
for jr = 1:3
    local(run.(runNames{jr})) = options.SoftwareKeys{jr};
    scope(run.(runNames{jr})) = '';
end
probe = '';
if isstruct(options.Environment) && isfield(options.Environment, 'instrument')
    probe = did.ido.unique_id();
    local(probe) = char(options.Environment.instrument);
    scope(probe) = '';
end

for s = 1:height(sessions)
    sesLocal = char(sessions.local_identifier{s});
    sesPid = did.ido.unique_id();
    row = sessions(s, :);
    row.session_id = {sesPid};
    row.session_doc_id = {sesPid};
    built = ndi.setup.conv.haley.sessionDocuments(dataParentDir, row, S, R, ...
        'Checksums', options.Checksums, 'ReadVideos', options.ReadVideos);
    local(sesPid) = sesLocal;
    scope(sesPid) = '';
    registerStageFive(built);

    % the target assertions the lawn masks take as input: stage 7's rows
    as = ndi.setup.conv.haley.assertionDocuments(row, S, built.subjectIds, 'Strains', options.Strains);
    registerTargets(as);

    % the plate windows the encounters are timed by (stage 9's times)
    windows = containers.Map();
    windowStarts = containers.Map();
    if isstruct(options.Environment)
        ob = ndi.setup.conv.haley.observationDocuments(row, R, built.subjectIds, ...
            'Environment', options.Environment, 'InstrumentId', probe, ...
            'RecordingRefs', built.recordingRefs);
        registerTimes(ob.documents);
        windows = ob.windows;
        windowStarts = ob.windowStarts;
    end

    runArgs = {'SoftwareId', run.SoftwareId, 'InterpreterId', run.InterpreterId, ...
        'OperatingSystemId', run.OperatingSystemId};
    ge = ndi.setup.conv.haley.geometryDocuments(dataParentDir, row, R, built.subjectIds, ...
        'TargetIds', as.targetIds, 'RecordingStatements', built.recordingStatements, ...
        'RecordingRefs', built.recordingRefs, runArgs{:}, ...
        'LawnMethodIds', lawnMethodIds, 'MethodSessionId', methodSession);
    tr = ndi.setup.conv.haley.trackDocuments(dataParentDir, row, R, built.subjectIds, ...
        'Geometry', ge.byEpoch, 'RecordingStatements', built.recordingStatements, ...
        'RecordingRefs', built.recordingRefs, runArgs{:});
    ec = ndi.setup.conv.haley.ecoliDocuments(dataParentDir, row, R, built.subjectIds, ...
        'RecordingStatements', built.recordingStatements, 'RecordingRefs', built.recordingRefs, ...
        runArgs{:}, 'ProfilesFile', options.EcoliProfilesFile, 'PatchLayout', options.PatchLayout);
    groups = {ge.methodDocuments, 10, 'geometry'; ge.documents, 10, 'geometry'; ...
        tr.documents, 10, 'tracks'; ec.documents, 10, 'ecoli'};
    out.skipped = [out.skipped, reshape(ge.skipped, 1, []), reshape(tr.skipped, 1, []), ...
        reshape(ec.skipped, 1, [])];
    if options.Encounters
        en = ndi.setup.conv.haley.encounterDocuments(dataParentDir, row, R, built.subjectIds, ...
            'Tracks', tr.byWorm, 'PlateWindows', windows, 'PlateWindowStarts', windowStarts, ...
            'RecordingRefs', built.recordingRefs, runArgs{:});
        groups(end+1, :) = {en.documents, 11, 'encounters'};
        out.skipped = [out.skipped, reshape(en.skipped, 1, [])];
    end
    transcribe(groups);
end

% (the parent's own names, kp and ep, are not ones a nested function uses:
% a name both use is one variable)
for kp = 1:numel(order)
    ep = parts(order{kp});
    main = ep.sheets(strcmp({ep.sheets.name}, 'main'));
    lists = ep.sheets(~strcmp({ep.sheets.name}, 'main'));
    if isempty(lists), lists = []; end
    item = struct('label', ep.label, 'part', struct('spec', ep.spec, 'rows', main, 'sheets', {lists}));
    P.(ep.kind)(end+1) = item;
end
out.counts.waiting = numel(out.waiting);
out.counts.untimed = numel(out.untimed);

    % ---- what the current path's stage 4-9 documents are named by --------
    function registerStageFive(built)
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
        isSubject = ismember(cellfun(@(d) ndi.document.idOf(d), built.documents, 'UniformOutput', false), ...
            subjectIds.values);
        props = cellfun(@ndi.v2.props, built.documents(~isSubject), 'UniformOutput', false);
        locationOf = containers.Map();
        for k = 1:numel(props)
            q = props{k};
            switch char(q.document_class.class_name)
                case 'entity'
                    % as epochRows names them: local_identifier, else name
                    t = ndi.v2.blockOf(q, 'entity', 'entity_type', []);
                    if ~isstruct(t), t = ndi.v2.blockOf(q, 'entity', 'type', []); end
                    li = char(ndi.v2.blockOf(q, 'entity', 'local_identifier', ''));
                    if isempty(li), li = char(ndi.v2.blockOf(q, 'entity', 'name', '')); end
                    eid = ndi.document.idOf(q);
                    local(eid) = li;
                    scope(eid) = sesLocal;
                    epochLabel(eid) = sprintf('stage 5: %s %s/%s', char(t.name), sesLocal, li);
                case 'time_reference'
                    timeDoc(ndi.document.idOf(q)) = q;
                case 'opaque_body'
                    owner = ndi.v2.edgeIds(q, 'owner_id');
                    if ~isempty(owner)
                        locationOf(char(owner{1})) = char(q.files.file_info(1).locations(1).location);
                    end
            end
        end
        % each recording statement by its stage 5 row: the row of its file
        recs = built.recordingStatements.values;
        for k = 1:numel(recs)
            rid = char(recs{k});
            if isKey(locationOf, rid) && isKey(recordingRow, locationOf(rid))
                docLabel(rid) = recordingRow(locationOf(rid));
            end
        end
    end

    function registerTargets(as)
        % a target diameter or spacing by stage 7's row ('<local>: target <name>')
        byId = containers.Map();
        for k = 1:numel(as.documents)
            q = ndi.v2.props(as.documents{k});
            byId(ndi.document.idOf(q)) = q;
        end
        plates = as.targetIds.keys;
        for k = 1:numel(plates)
            ids = cellstr(as.targetIds(plates{k}));
            for j = 1:numel(ids)
                if ~isKey(byId, ids{j})
                    continue;
                end
                q = byId(ids{j});
                v = ndi.v2.blockOf(q, 'statement', 'variable', struct('node', ''));
                e = ndi.v2.edgeIds(q, 'entity_id');
                if isKey(targetName, char(v.node)) && ~isempty(e) && isKey(local, char(e{1}))
                    docLabel(ids{j}) = [local(char(e{1})) ': target ' targetName(char(v.node))];
                end
            end
        end
    end

    function registerTimes(docs)
        for k = 1:numel(docs)
            q = ndi.v2.props(docs{k});
            if strcmp(char(q.document_class.class_name), 'time_reference')
                timeDoc(ndi.document.idOf(q)) = q;
            end
        end
    end

    % ---- the stage 10-11 documents ---------------------------------------
    function transcribe(groups)
        % label every document first (a row names a later one), then build
        % every row, then hold back what waits and what names it
        docs = {};
        stage = [];
        what = {};
        for g = 1:size(groups, 1)
            d = reshape(groups{g, 1}, 1, []);
            docs = [docs, cellfun(@ndi.v2.props, d, 'UniformOutput', false)]; %#ok<AGROW>
            stage = [stage, repmat(groups{g, 2}, 1, numel(d))]; %#ok<AGROW>
            what = [what, repmat(groups(g, 3), 1, numel(d))]; %#ok<AGROW>
        end
        out.counts.documents = out.counts.documents + numel(docs);
        cls = cellfun(@(q) char(q.document_class.class_name), docs, 'UniformOutput', false);
        sampledOf = containers.Map();
        fileOf = containers.Map();
        isRow = false(1, numel(docs));
        for d = 1:numel(docs)
            q = docs{d};
            id = ndi.document.idOf(q);
            switch cls{d}
                case 'sampled_body'
                    sampledOf(oneEdge(q, 'owner_id', 'a sampled_body')) = q;
                case 'opaque_body'
                    fileOf(oneEdge(q, 'owner_id', 'an opaque_body')) = q;
                case 'time_reference'
                    timeDoc(id) = q;
                case {'method', 'coordinate_system'}
                    isRow(d) = true;
                otherwise
                    if ~any(strcmp(ndi.v2.classChain(q), 'statement'))
                        error('ndi:setup:conv:haley:stage10Class', ...
                            ['The stage %d builders built a %s; stages 10-11 transcribe statements, ' ...
                             'methods, coordinate systems, times and bodies.'], stage(d), cls{d});
                    end
                    isRow(d) = true;
            end
            if isRow(d)
                docLabel(id) = labelOf(q, cls{d}, stage(d));
                out.labels(end+1) = struct('label', docLabel(id), 'stage', stage(d), ...
                    'class', cls{d}, 'id', id);
            end
        end
        rowsIdx = find(isRow);
        cands = cell(1, numel(rowsIdx));
        candOf = containers.Map();
        for j = 1:numel(rowsIdx)
            d = rowsIdx(j);
            q = docs{d};
            id = ndi.document.idOf(q);
            sampled = [];
            file = [];
            if isKey(sampledOf, id), sampled = sampledOf(id); end
            if isKey(fileOf, id), file = fileOf(id); end
            cands{j} = buildRow(q, cls{d}, docLabel(id), sampled, file);
            cands{j}.what = what{d};
            candOf(id) = j;
        end
        % what waits, and every row that names it, transitively
        changed = true;
        while changed
            changed = false;
            for j = 1:numel(cands)
                if ~isempty(cands{j}.waits)
                    continue;
                end
                for t = 1:numel(cands{j}.targets)
                    x = cands{j}.targets{t};
                    if isKey(candOf, x) && ~isempty(cands{candOf(x)}.waits)
                        cands{j}.waits = sprintf('it names %s, which waits', cands{candOf(x)}.label);
                        changed = true;
                        break;
                    end
                end
            end
        end
        for j = 1:numel(cands)
            c = cands{j};
            if ~isempty(c.waits)
                out.waiting{end+1} = sprintf('%s: %s', c.label, c.waits);
                continue;
            end
            addRowTo(c);
        end
    end

    function label = labelOf(q, c, st)
        nLabel = nLabel + 1;
        switch c
            case 'method'
                % one method document per lawn method name (geometryDocuments'
                % 'LawnMethodIds', shared by every session)
                label = sprintf('stage %d: method %s', st, char(ndi.v2.blockOf(q, 'method', 'name', '')));
            case 'coordinate_system'
                label = sprintf('stage %d: %s coordinate system %d', st, sesLocal, nLabel);
            otherwise
                about = '';
                e = ndi.v2.edgeIds(q, 'entity_id');
                if ~isempty(e) && isKey(local, char(e{1})), about = local(char(e{1})); end
                v = ndi.v2.blockOf(q, 'statement', 'variable', struct('name', ''));
                label = sprintf('stage %d: %s/%s %s %d', st, sesLocal, about, char(v.name), nLabel);
        end
    end

    function c = buildRow(q, cls, label, sampled, file)
        % one document as a candidate row: its part, its sheets, the ids it
        % names, and why it waits ('' when it does not)
        c = struct('label', label, 'stage', 0, 'kind', '', 'key', '', 'partLabel', '', 'spec', [], ...
            'sheets', [], 'targets', {{}}, 'waits', '', 'calculation', false, 'timed', false, ...
            'data', false, 'file', false, 'what', '');
        c.stage = str2double(regexp(label, '^stage (\d+)', 'tokens', 'once'));
        chain = ndi.v2.classChain(q);
        switch cls
            case 'method'
                c.kind = 'methods';
                c.key = 'method';
                c.partLabel = 'stage 10: lawn detection methods';
                spec = cachedSpec(c.key, @() ndi.v2.writer.kindSpec('method'));
            case 'coordinate_system'
                c.kind = 'coordinate_systems';
                c.key = 'coordinate_system';
                c.partLabel = 'stages 10-11: coordinate systems';
                spec = cachedSpec(c.key, @() ndi.v2.writer.kindSpec('coordinate_system'));
            otherwise
                c.kind = 'statements';
                vk = valueKindOf(cls, chain);
                variable = ndi.v2.blockOf(q, 'statement', 'variable', []);
                variable = struct('node', char(variable.node), 'name', char(variable.name));
                hasData = ~isempty(sampled);
                c.key = strjoin({cls, vk, variable.node, sprintf('%d', hasData)}, '|');
                c.partLabel = sprintf('stages 10-11: %s %s: %s', cls, vk, variable.name);
                if hasData, c.partLabel = [c.partLabel ' (@data)']; end
                spec = cachedSpec(c.key, @() ndi.v2.writer.kindSpec('statement', cls, vk, ...
                    'Variable', variable, 'Data', hasData));
                c.calculation = any(strcmp(chain, 'calculation'));
        end
        c.spec = spec;
        r = struct('at_row', label);
        skip = {'id', 'document_creation_timestamp', 'version', 'version_reason', 'version_by', ...
            'retracted', 'document_class', 'depends_on', 'files', 'variable', ...
            'data_type', 'source_data_type', 'external', 'datum_type', 'data_body'};
        f = fieldnames(q);
        for j = 1:numel(f)
            if any(strcmp(skip, f{j}))
                continue;
            end
            v = prune(q.(f{j}), f{j});
            if ~isempty(v)
                r.(f{j}) = v;
            end
        end
        % the edges
        extra = struct('name', {}, 'columns', {}, 'cells', {});
        dep = {};
        if isfield(q, 'depends_on') && ~isempty(q.depends_on)
            dep = q.depends_on;
            if isstruct(dep), dep = num2cell(dep); end
        end
        names = unique(cellfun(@(x) char(x.name), dep, 'UniformOutput', false), 'stable');
        for j = 1:numel(names)
            edge = names{j};
            targets = ndi.v2.edgeIds(q, edge);
            targets = cellfun(@char, targets(~cellfun(@isempty, targets)), 'UniformOutput', false);
            if isempty(targets)
                continue;
            end
            c.targets = [c.targets, reshape(targets, 1, [])];
            if strcmp(edge, 'time_reference_id')
                if numel(targets) > 1
                    c.waits = sprintf('it names %d times; the writer takes one', numel(targets));
                    continue;
                end
                n = timeName(targets{1});
                if isempty(n)
                    c.waits = 'its time is not one the import built';
                    continue;
                end
                r.time_reference_id = n;
                c.timed = true;
                continue;
            end
            [r, extra, why] = edgeInto(r, extra, spec, edge, targets, label);
            if ~isempty(why) && isempty(c.waits)
                c.waits = why;
            end
        end
        % the value's array, or its file
        if ~isempty(sampled)
            % the body as built: its array, dimensions and notes (the
            % reason a position holds the fill value: T14, "the reason is
            % in notes"), and its fill value as the row's @fill_value
            fill = '';
            if isfield(sampled, 'fill_value'), fill = strtrim(char(string(sampled.fill_value))); end
            notes = '';
            if isfield(sampled, 'notes'), notes = char(string(sampled.notes)); end
            [values, dims] = bodyArray(sampled, q);
            r.at_data = ndi.v2.writer.sampledData(values, dims, 'Notes', notes);
            if ~isempty(fill)
                r.at_fill_value = fill;
            end
            c.data = true;
        end
        if ~isempty(file)
            fmt = ndi.v2.blockOf(file, 'opaque_body', 'format', []);
            if isstruct(fmt), fmt = char(fmt.node); end
            r.at_location = char(file.files.file_info(1).locations(1).location);
            r.at_format = char(fmt);
            c.file = true;
        end
        sh = ndi.v2.writer.readInput(r, [], spec);
        for k = 1:numel(extra)
            if strcmp(extra(k).name, '@main')
                sh(1) = setMainCell(sh(1), extra(k).columns{1}, extra(k).cells{1});
            else
                sh = appendSheets(sh, extra(k));
            end
        end
        c.sheets = sh;
        if isempty(c.waits)
            c.waits = columnProblems(sh, spec);
        end
    end

    function [r, extra, why] = edgeInto(r, extra, spec, edge, targets, label)
        % the targets of EDGE as the writer names them: entities by their
        % local_identifier (and session) columns, documents and times by
        % their rows' labels; a repeatable edge's first target in the main
        % sheet, the rest on the edge's sheet
        why = '';
        isLocal = cellfun(@(t) isKey(local, t), targets);
        cols = spec.main(strcmp({spec.main.edge}, edge));
        bare = [];
        ses = [];
        if ~isempty(cols)
            bare = cols(strcmp({cols.role}, 'edge_local'));
            ses = cols(strcmp({cols.role}, 'edge_session'));
        end
        if all(isLocal) && (isempty(bare) || isempty(ses))
            % an edge to any document (an item's items, `item_id`): an entity
            % is named by its row, as every other document is, its row label
            % the subject's local_identifier (writerRows) or stage 5's
            % epoch/rig label; nameDocuments gives it the entity's id
            isLocal(:) = false;
        end
        if all(isLocal)
            r.(bare(1).path) = local(targets{1});
            if ~isempty(scope(targets{1}))
                r.(ses(1).path) = scope(targets{1});
            end
            if numel(targets) > 1
                % built here: structToSheets would split each local and
                % session pair over two rows
                sheet = struct('name', edge, 'columns', {{'@row', '@index', bare(1).path, ses(1).path}}, ...
                    'cells', {cell(0, 4)});
                for k = 2:numel(targets)
                    sheet.cells(end+1, :) = {label, k, local(targets{k}), scope(targets{k})};
                end
                extra(end+1) = sheet;
            end
            return;
        end
        if any(isLocal)
            why = sprintf('its %s names entities and documents together', edge);
            return;
        end
        refs = cell(1, numel(targets));
        for k = 1:numel(targets)
            t = targets{k};
            if isKey(epochLabel, t)
                refs{k} = ['@doc:' epochLabel(t)];
            elseif isKey(local, t)
                refs{k} = ['@doc:' local(t)];
            elseif isKey(docLabel, t)
                refs{k} = ['@doc:' docLabel(t)];
            elseif isKey(timeDoc, t)
                refs{k} = timeName(t);
            else
                why = sprintf('its %s names a document stages 10-11 do not transcribe', edge);
                return;
            end
        end
        if ~any(strcmp({spec.main.path}, edge))
            why = sprintf('the writer''s template has no column %s', edge);
            return;
        end
        at = [];
        if ~isempty(spec.lists), at = find(strcmp({spec.lists.name}, edge), 1); end
        if isempty(at)
            % an edge with one target
            if numel(refs) > 1
                why = sprintf('its %s names %d documents; the writer''s %s takes one', ...
                    edge, numel(refs), edge);
                return;
            end
            r.(edge) = refs{1};
            return;
        end
        % a repeatable edge: its main column has the list's name, so in
        % the struct form readInput would read any value there (one id
        % too) as the list's plain values (a `value` column on the edge's
        % sheet, one per character of an id). The first target is put in
        % the main sheet's column after readInput ('@main'), the rest on
        % the edge's sheet, built here
        extra(end+1) = struct('name', '@main', 'columns', {{edge}}, 'cells', {{refs{1}}});
        if numel(refs) > 1
            lc = spec.lists(at).columns;
            lc = lc(strcmp({lc.role}, 'edge'));
            if isempty(lc)
                why = sprintf('the writer''s template has no id column on sheet %s', edge);
                return;
            end
            sheet = struct('name', edge, 'columns', {{'@row', '@index', lc(1).path}}, ...
                'cells', {cell(0, 3)});
            for k = 2:numel(refs)
                sheet.cells(end+1, :) = {label, k, refs{k}};
            end
            extra(end+1) = sheet;
        end
    end

    % ---- times ------------------------------------------------------------
    function name = timeName(id)
        % '@time:<label>' of the time row for time ID: the stage 5 or 9 row
        % with the same cells, else a row of its own; '' when ID is no time
        % the import built
        name = '';
        if isKey(timeLabel, id)
            name = ['@time:' timeLabel(id)];
            return;
        end
        if ~isKey(timeDoc, id)
            return;
        end
        q = timeDoc(id);
        r = struct();
        for f = {'origin_relation', 'value', 'repeat', 'clock_tolerance'}
            v = prune(ndi.v2.blockOf(q, 'time_reference', f{1}, []), '');
            if ~isempty(v)
                r.(f{1}) = v;
            end
        end
        frames = ndi.v2.edgeIds(q, 'frame_id');
        if numel(frames) > 1
            return;
        end
        more = struct('name', {}, 'columns', {}, 'cells', {});
        if isscalar(frames)
            [r, more, why] = edgeInto(r, more, timeSpec, 'frame_id', {char(frames{1})}, '');
            if ~isempty(why), return; end
        end
        origin = ndi.v2.edgeIds(q, 'origin_id');
        if isscalar(origin)
            o = char(origin{1});
            if isKey(epochLabel, o)
                r.origin_id = ['@entity:' epochLabel(o)];
            elseif isKey(timeDoc, o)
                r.origin_id = timeName(o);
                if isempty(r.origin_id), return; end
            elseif isKey(docLabel, o)
                r.origin_id = ['@doc:' docLabel(o)];
            else
                return;
            end
        elseif numel(origin) > 1
            return;
        end
        owners = ndi.v2.edgeIds(q, 'clock_owner_id');
        if isscalar(owners)
            [r, more, why] = edgeInto(r, more, timeSpec, ...
                'clock_owner_id', {char(owners{1})}, '');
            if ~isempty(why), return; end
        end
        sh = ndi.v2.writer.structToSheets(r, timeLists);
        for k = 1:numel(more)
            if ~strcmp(more(k).name, '@main'), return; end   % a time row is one sheet
            sh(1) = setMainCell(sh(1), more(k).columns{1}, more(k).cells{1});
        end
        if numel(sh) > 1 || ~isempty(setdiff(sh(1).columns, {timeSpec.main.path}))
            return;
        end
        [cols, o] = sort(sh(1).columns);
        cellsOf = sh(1).cells(o);
        key = jsonencode(struct('columns', {cols}, 'cells', {cellsOf}));
        if isKey(existingTimes, key)
            label = existingTimes(key);
            out.counts.calculation_times_shared = out.counts.calculation_times_shared + 1;
        elseif isKey(timeOfKey, key)
            label = timeOfKey(key);
        else
            label = sprintf('stages 10-11 time %d: %s', timeOfKey.Count + 1, sesLocal);
            setKey = ['time|' strjoin(cols, ',')];
            if ~isKey(parts, setKey)
                parts(setKey) = struct('kind', 'time_references', ...
                    'label', sprintf('stages 10-11: times (%s)', strjoin(cols, ',')), ...
                    'spec', timeSpec, 'sheets', []);
                order{end+1} = setKey;
            end
            e = parts(setKey);
            e.sheets = appendSheets(e.sheets, struct('name', 'main', 'columns', {[{'@row'}, cols]}, ...
                'cells', {[{label}, cellsOf]}));
            parts(setKey) = e;
            timeOfKey(key) = label;
            out.counts.calculation_times = out.counts.calculation_times + 1;
        end
        timeLabel(id) = label;
        name = ['@time:' label];
    end

    % ---- parts --------------------------------------------------------------
    function addRowTo(c)
        if ~isKey(parts, c.key)
            parts(c.key) = struct('kind', c.kind, 'label', c.partLabel, 'spec', c.spec, 'sheets', []);
            order{end+1} = c.key;
        end
        e = parts(c.key);
        e.sheets = appendSheets(e.sheets, c.sheets);
        parts(c.key) = e;
        switch c.kind
            case 'methods'
                out.counts.methods = out.counts.methods + 1;
            case 'coordinate_systems'
                out.counts.coordinate_systems = out.counts.coordinate_systems + 1;
            otherwise
                if c.calculation
                    out.counts.calculations = out.counts.calculations + 1;
                    out.counts.(c.what) = out.counts.(c.what) + 1;
                    if ~c.timed
                        out.untimed{end+1} = sprintf(['%s: no time; the writer takes ' ...
                            'its inputs'' data extent'], c.label);
                    end
                end
                out.counts.data = out.counts.data + c.data;
                out.counts.files = out.counts.files + c.file;
        end
    end

    function spec = cachedSpec(key, make)
        if ~isKey(specs, key)
            specs(key) = make();
        end
        spec = specs(key);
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

function m = setMainCell(m, col, v)
% the one main row's cell COL set to V (the column added when absent)
at = find(strcmp(m.columns, col), 1);
if isempty(at)
    m.columns{end+1} = col;
    m.cells(:, end+1) = {''};
    at = numel(m.columns);
end
m.cells{1, at} = v;
end

function M = timeIndex(TIMES)
% the time rows so far, each by its canonical cells (sorted columns, the
% blank ones left out) -> its label
M = containers.Map();
for k = 1:numel(TIMES)
    sh = TIMES(k).part.rows;
    at = find(strcmp(sh.columns, '@row'), 1);
    if isempty(at)
        continue;
    end
    for i = 1:size(sh.cells, 1)
        keep = true(1, numel(sh.columns));
        keep(at) = false;
        for j = 1:numel(sh.columns)
            keep(j) = keep(j) && ~isBlank(sh.cells{i, j});
        end
        [cols, o] = sort(sh.columns(keep));
        vals = sh.cells(i, keep);
        key = jsonencode(struct('columns', {cols}, 'cells', {vals(o)}));
        if ~isKey(M, key)
            M(key) = char(sh.cells{i, at});
        end
    end
end
end

function M = locationIndex(STATEMENTS)
% the statement rows with a file recorded where it is (stage 5's
% recordings): location -> the row's label
M = containers.Map();
for k = 1:numel(STATEMENTS)
    sh = STATEMENTS(k).part.rows;
    at = find(strcmp(sh.columns, '@location'), 1);
    lab = find(strcmp(sh.columns, '@row'), 1);
    if isempty(at) || isempty(lab)
        continue;
    end
    for i = 1:size(sh.cells, 1)
        if ischar(sh.cells{i, at}) && ~isempty(sh.cells{i, at})
            M(sh.cells{i, at}) = char(sh.cells{i, lab});
        end
    end
end
end

function [values, dims] = bodyArray(b, owner)
% the array the builder ingested for body B (ndi.setup.conv.haley private
% ingestedBody: gzip of the raw column-major little-endian values, of the
% owner's data_type), and the body's dimensions
dims = b.dimensions;
if isstruct(dims), dims = num2cell(reshape(dims, 1, [])); end
n = cellfun(@(d) double(d.n), dims);
dt = '';
if isfield(owner, 'data_type'), dt = char(string(owner.data_type)); end
switch dt
    case 'bool',    precision = 'uint8';
    case 'float64', precision = 'double';
    case 'float32', precision = 'single';
    case {'uint8', 'uint16', 'uint32', 'int8', 'int16', 'int32'}, precision = dt;
    otherwise
        error('ndi:setup:conv:haley:stage10Body', 'A sampled_body of data_type "%s".', dt);
end
gz = char(b.files.file_info(1).locations(1).location);
d = tempname;
mkdir(d);
cleanup = onCleanup(@() rmdir(d, 's'));
raw = gunzip(gz, d);
fid = fopen(raw{1}, 'r', 'ieee-le');
values = fread(fid, Inf, [precision '=>' precision]);
fclose(fid);
if strcmp(dt, 'bool')
    values = logical(values);
end
if numel(n) > 1
    values = reshape(values, n);
end
delete(cleanup);
end

function why = columnProblems(sh, spec)
% '' when every column of the sheets SH is one the writer's template has
% and every cell of a number column holds one number; else the first
% problem
why = '';
for k = 1:numel(sh)
    if strcmp(sh(k).name, 'main')
        recs = spec.main;
    else
        at = [];
        if ~isempty(spec.lists)
            at = find(strcmp({spec.lists.name}, sh(k).name), 1);
        end
        if isempty(at)
            why = sprintf('the writer''s template has no sheet %s', sh(k).name);
            return;
        end
        recs = spec.lists(at).columns;
    end
    for c = 1:numel(sh(k).columns)
        col = sh(k).columns{c};
        if any(strcmp(col, {'@row', '@index'}))
            continue;
        end
        hit = find(strcmp({recs.path}, col), 1);
        if isempty(hit)
            why = sprintf('the writer''s template has no column %s (sheet %s)', col, sh(k).name);
            return;
        end
        typ = char(recs(hit).type);
        if any(strcmp(typ, {'double', 'integer', 'number', 'number_or_text', 'boolean'}))
            for i = 1:size(sh(k).cells, 1)
                x = sh(k).cells{i, c};
                if (isnumeric(x) || islogical(x)) && numel(x) > 1
                    why = sprintf(['its value is a series of %d numbers given inline (%s): the ' ...
                        'writer''s number columns take one number'], numel(x), col);
                    return;
                end
            end
        end
    end
end
end

function tf = isBlank(x)
tf = isempty(x) || (ischar(x) && isempty(strtrim(x))) || (isstring(x) && all(strtrim(x) == ""));
end

function acc = appendSheets(acc, sh)
% the sheets SH (one document's) added to the part's sheets ACC, sheet by
% sheet: a column ACC does not have yet is added, blank on the rows before.
% A sheet of a list inside a list entry numbers its `@row` by the outer
% sheet's rows (ndi.v2.writer.structToSheets): those numbers are moved by
% the outer sheet's rows already in ACC
before = containers.Map();
for k = 1:numel(acc)
    before(acc(k).name) = size(acc(k).cells, 1);
end
for k = 1:numel(sh)
    s = sh(k);
    parent = outerSheet(s.name, {sh.name});
    if ~isempty(parent) && isKey(before, parent)
        at = find(strcmp(s.columns, '@row'), 1);
        for i = 1:size(s.cells, 1)
            if ~isempty(at) && isnumeric(s.cells{i, at})
                s.cells{i, at} = s.cells{i, at} + before(parent);
            end
        end
    end
    if isempty(acc)
        at = [];
    else
        at = find(strcmp({acc.name}, s.name), 1);
    end
    if isempty(at)
        new = struct('name', s.name, 'columns', {{}}, 'cells', {cell(0, 0)});
        if isempty(acc)
            acc = new;
        else
            acc(end+1) = new; %#ok<AGROW>
        end
        at = numel(acc);
    end
    a = acc(at);
    for c = 1:numel(s.columns)
        if ~any(strcmp(a.columns, s.columns{c}))
            a.columns{end+1} = s.columns{c};
            a.cells = [a.cells, repmat({''}, size(a.cells, 1), 1)];
        end
    end
    n = size(s.cells, 1);
    block = repmat({''}, n, numel(a.columns));
    for c = 1:numel(s.columns)
        block(:, strcmp(a.columns, s.columns{c})) = s.cells(:, c);
    end
    a.cells = [a.cells; block];
    acc(at) = a;
end
end

function p = outerSheet(name, names)
% the sheet among NAMES whose list holds list NAME ('a.b' is inside 'a');
% '' for a sheet of the main row
p = '';
for k = 1:numel(names)
    x = names{k};
    if ~strcmp(x, 'main') && ~strcmp(x, name) && startsWith(name, [x '.']) && numel(x) > numel(p)
        p = x;
    end
end
end

function v = prune(v, path)
% V with its empty leaves left out ([] when nothing is left), as epochRows
% prunes: a list becomes a cell of its pruned entries; a term is kept whole
if isstring(v)
    v = char(v);
end
if isstruct(v) && isscalar(v)
    f = fieldnames(v);
    keep = struct();
    for k = 1:numel(f)
        x = prune(v.(f{k}), [path '.' f{k}]);
        if ~isempty(x)
            keep.(f{k}) = x;
        end
    end
    if isempty(fieldnames(keep))
        v = [];
    else
        v = keep;
    end
    return;
end
if isstruct(v) || iscell(v)
    if isstruct(v), v = num2cell(reshape(v, 1, [])); else, v = reshape(v, 1, []); end
    entries = {};
    for k = 1:numel(v)
        x = prune(v{k}, sprintf('%s(%d)', path, k));
        if ~isempty(x)
            entries{end+1} = x; %#ok<AGROW>
        end
    end
    v = entries;
    if isempty(v), v = []; end
    return;
end
if ischar(v) && isempty(strtrim(v))
    v = [];
end
end

function id = oneEdge(p, name, what)
ids = ndi.v2.edgeIds(p, name);
ids = ids(~cellfun(@isempty, ids));
if numel(ids) ~= 1
    error('ndi:setup:conv:haley:edge', 'Expected one %s edge on %s, found %d.', name, what, numel(ids));
end
id = char(ids{1});
end

function vk = valueKindOf(cls, chain)
% the value kind of a statement of direction CLS whose class chain is
% CHAIN, as epochRows reads it: the value class with the longest chain of
% its own among those CHAIN adds to CLS's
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
