function [P, out] = epochRows(dataParentDir, sessions, S, R, options)
%EPOCHROWS Stage 5 (Haley) as rows of the v2 writer: rig, recording epochs, epoch times, recordings.
%
%   [P, OUT] = ndi.setup.conv.haley.epochRows(DATAPARENTDIR, SESSIONS, S, R)
%   turns stage 5 of the Haley import for the sessions SESSIONS
%   (ndi.setup.conv.haley.sessionList), their subjects S (subjectList) and
%   recordings R (recordingList) into rows of the v2 writer. It is called
%   by ndi.setup.conv.haley.writerRows ('Epochs'), which adds P's parts to
%   its own. Nothing is written here. Part of VH-Lab/NDI-matlab#1463.
%
%   The stage's rules stay in ndi.setup.conv.haley.sessionDocuments (the
%   current path's stage 4-5 builder, which import_V2 runs): it is run here
%   for each session with placeholder ids, as import_V2 runs it, and every
%   stage 5 document it builds is transcribed into a row, field by field and
%   edge by edge, each entity named by its local_identifier, so nothing is
%   re-derived. Its subjects are stage 4's rows (writerRows) and are not
%   transcribed again. What it builds, and the row each becomes:
%
%     rig device       an `entity` row of the device's type, keyed by its
%                      session ([every rig states its session]); its
%                      `session` column writes its participates in. Builder's
%                      choice: its local_identifier is the system's name
%                      (camera1, camera2, microscope), the device's `name`:
%                      the writer requires one on every entity row ([every
%                      entity row has a local identifier]) and the builder
%                      gives none. A device 'InstrumentIds' names (stage 2's
%                      dataset-level camera or microscope) is no row; the
%                      rows name it by its id.
%     rig file format  a `statement` assertion term row about the device,
%                      variable "epoch file format", its file pattern on the
%                      `conditions` sheet (ndi.setup.V2.rigFileFormatAssertions)
%     recording epoch  an `entity` row of type recording epoch, keyed by its
%                      session + local_identifier ([recording epochs are
%                      keyed by session], [epochs from a table], Jess Haley,
%                      2026-12-27); its `session` column writes its isPartOf
%                      the session, the relation the current path writes with
%                      ndi.setup.V2.epochSessionLink, so that relation is not
%                      a row of its own
%     epoch times      each a `time_references` row, as the current path
%                      writes them: the recording's UTC start (and end),
%                      framed by the epoch "happens during"; the epoch's own
%                      clock (seconds 0 to its duration, origin the epoch,
%                      clock owner the rig device), or for an image its time
%                      with no reading, "during the epoch"; and the session's
%                      extent, framed by the session. An epoch is named by
%                      `frame` + `frame_session` (per-epoch facts name their
%                      epoch by session + epoch name, [epochs from a table]).
%                      The open question whether an epoch row also writes
%                      the epoch's own "during the epoch" time is NOT
%                      decided (VH-Lab/NDI-matlab#1463); until it is, the
%                      times are these separate rows, exactly as the current
%                      path's times read. A time's `origin_id` (the epoch)
%                      holds '@entity:<the epoch row's label>' until
%                      ndi.setup.conv.haley.nameEpochs gives it the epoch's
%                      id (an origin may be any document, so it is named by
%                      id); a row that names a time holds '@time:<label>'
%                      until ndi.setup.conv.haley.nameTimes gives it the id
%     recording        a `statement` observation row with `@location` (the
%                      file recorded where it is, never copied: [a file row
%                      can leave the file in place], Jess Haley, 2026-12-27)
%                      and `@format` (the format node of the builder's
%                      opaque_body); the writer writes the opaque_body, with
%                      the builder's body fields in the '@<field>' columns
%                      (@file_name, @size_bytes, @file_modification_timestamp,
%                      @notes, and with 'Checksums' @content_hash and
%                      @hash_algorithm, the hash as the builder wrote it:
%                      ndi.v2.writer.bodyFieldNames). The plate is its
%                      entity, the rig device its acquisition_system, the
%                      epoch's own clock time its time, the imaging method
%                      its method, the axes its dimensions and covariates,
%                      the pixel type its `data_type`
%   A document of any other shape is an error here, never dropped.
%
%   Not a row: the rig setup's epoch group ([one epoch group per rig setup]):
%   the current path writes none (sessionDocuments builds no group), and
%   when the group is minted at recording time is a separate open question.
%
%   Options:
%     'Checksums'      as sessionDocuments (default true): the current
%                      path's MD5 of each recording, written on the row as
%                      @content_hash with @hash_algorithm MD5 (the writer
%                      checks it against the file)
%     'ReadVideos'     as sessionDocuments (default true)
%     'InstrumentIds'  as sessionDocuments: containers.Map, spec key ->
%                      stage 2's instrument id (default none: each system
%                      is a rig device of its session)
%
%   P: entities, statements, time_references, each a struct array of parts
%   (`label`, `part`: `spec`, `rows`, `sheets`), as writerRows keeps them.
%   OUT: counts (rigs, rig_file_formats, epochs, recordings, epoch_times:
%   the time rows, one per key), skipped (sessionDocuments' skips, with
%   their reasons), waiting ({}: nothing of stage 5 waits).
%
%   See also ndi.setup.conv.haley.writerRows, ndi.setup.conv.haley.sessionDocuments,
%   ndi.setup.conv.haley.nameEpochs, ndi.setup.conv.haley.nameTimes.

arguments
    dataParentDir (1,:) char {mustBeFolder}
    sessions table
    S table
    R table
    options.Checksums (1,1) logical = true
    options.ReadVideos (1,1) logical = true
    options.InstrumentIds = containers.Map()
end

out = struct('counts', struct('rigs', 0, 'rig_file_formats', 0, 'epochs', 0, 'recordings', 0, ...
    'epoch_times', 0), 'skipped', {{}}, 'waiting', {{}});
emptyParts = struct('label', {}, 'part', {});
P = struct('entities', {emptyParts}, 'statements', {emptyParts}, 'time_references', {emptyParts});

timeSpec = ndi.v2.writer.kindSpec('time_reference');
entityParts = containers.Map();      % entity type node -> struct label, spec, sheets
statementParts = containers.Map();   % class|value kind|variable node -> struct label, spec, sheets
timeParts = containers.Map();        % a time row's columns -> struct label, spec, sheets
timeOfKey = containers.Map();        % a time row's canonical cells -> its label
keyedByDataset = containers.Map();   % entity type node -> true when keyed by the dataset
order = struct('entities', {{}}, 'statements', {{}}, 'times', {{}});

for s = 1:height(sessions)
    sesLocal = char(sessions.local_identifier{s});
    sesPid = did.ido.unique_id();
    row = sessions(s, :);
    row.session_id = {sesPid};
    row.session_doc_id = {sesPid};
    built = ndi.setup.conv.haley.sessionDocuments(dataParentDir, row, S, R, ...
        'InstrumentIds', options.InstrumentIds, 'Checksums', options.Checksums, ...
        'ReadVideos', options.ReadVideos);
    out.skipped = [out.skipped, reshape(built.skipped, 1, [])];

    % placeholder id -> what names it in a row
    local = containers.Map();        % entity id -> local_identifier
    scope = containers.Map();        % entity id -> its session's local_identifier ('' dataset-keyed)
    rowLabel = containers.Map();     % entity id -> its row's label (an epoch, for '@entity:')
    local(sesPid) = sesLocal;
    scope(sesPid) = '';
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
    props = reshape(props, 1, []);
    cls = cellfun(@(q) char(q.document_class.class_name), props, 'UniformOutput', false);

    % the entities first (rig devices, epochs): the other rows name them
    for d = find(strcmp(cls, 'entity'))
        entityRow(props{d});
    end
    % each body's file, by the statement that owns it
    bodyOf = containers.Map();
    for d = find(strcmp(cls, 'opaque_body'))
        q = props{d};
        owner = oneEdge(q, 'owner_id', 'an opaque_body');
        bodyOf(owner) = q;
    end
    % the times, then the statements; each epoch's isPartOf its session is
    % what the epoch row's `session` column writes
    timeLabel = containers.Map();    % time id -> its row's label
    for d = find(strcmp(cls, 'time_reference'))
        timeLabel(ndi.document.idOf(props{d})) = timeRow(props{d});
    end
    for d = 1:numel(props)
        switch cls{d}
            case {'entity', 'opaque_body', 'time_reference'}
                continue;
            case 'directed_relation'
                checkEpochLink(props{d});
            otherwise
                statementRow(props{d});
        end
    end
end

P.entities = collect(entityParts, order.entities);
P.statements = collect(statementParts, order.statements);
P.time_references = collect(timeParts, order.times);

    % ---- entities ---------------------------------------------------------
    function entityRow(q)
        eid = ndi.document.idOf(q);
        t = ndi.v2.blockOf(q, 'entity', 'entity_type', []);
        if ~isstruct(t)
            t = ndi.v2.blockOf(q, 'entity', 'type', []);
        end
        t = struct('node', char(t.node), 'name', char(t.name));
        name = char(ndi.v2.blockOf(q, 'entity', 'name', ''));
        li = char(ndi.v2.blockOf(q, 'entity', 'local_identifier', ''));
        isEpoch = strcmp(t.node, 'EMPTY:0000383');
        if isempty(li)
            % Builder's choice (see the help): a rig device's local_identifier
            % is its name, the system's
            li = name;
        end
        if isempty(li)
            error('ndi:setup:conv:haley:stage5Entity', ...
                'sessionDocuments built a %s with no local_identifier and no name.', t.name);
        end
        if datasetKeyedType(t)
            error('ndi:setup:conv:haley:stage5Entity', ...
                ['sessionDocuments built a %s (%s), a type the writer keys by the dataset; ' ...
                 'stage 5 builds rigs and epochs, keyed by their session.'], t.name, li);
        end
        if ~isKey(entityParts, t.node)
            what = 'rigs';
            if isEpoch, what = 'recording epochs'; end
            entityParts(t.node) = struct('label', sprintf('stage 5: %s (%s)', what, t.name), ...
                'spec', ndi.v2.writer.kindSpec('entity', t), 'sheets', []);
            order.entities{end+1} = t.node;
        end
        e = entityParts(t.node);
        label = sprintf('stage 5: %s %s/%s', t.name, sesLocal, li);
        r = struct('at_row', label, 'local_identifier', li, 'name', name, ...
            'notes', char(ndi.v2.blockOf(q, 'entity', 'notes', '')), 'session', sesLocal);
        e.sheets = appendSheets(e.sheets, ndi.v2.writer.structToSheets(r, {}));
        entityParts(t.node) = e;
        local(eid) = li;
        scope(eid) = sesLocal;
        rowLabel(eid) = label;
        if isEpoch
            out.counts.epochs = out.counts.epochs + 1;
        else
            out.counts.rigs = out.counts.rigs + 1;
        end
    end

    function checkEpochLink(q)
        % an epoch's isPartOf its session (ndi.setup.V2.epochSessionLink):
        % the epoch row's `session` column writes it
        rel = ndi.v2.blockOf(q, 'directed_relation', 'relation', struct('node', ''));
        child = oneEdge(q, 'child_id', 'a relation');
        parent = oneEdge(q, 'parent_id', 'a relation');
        if ~strcmp(char(rel.node), 'schema:isPartOf') || ~strcmp(parent, sesPid) || ...
                ~isKey(rowLabel, child)
            error('ndi:setup:conv:haley:stage5Relation', ...
                ['sessionDocuments built a %s relation that is not an epoch''s isPartOf its ' ...
                 'session; stage 5 transcribes no other relation.'], char(rel.node));
        end
    end

    % ---- times ------------------------------------------------------------
    function label = timeRow(q)
        r = struct();
        for f = {'origin_relation', 'value', 'repeat', 'clock_tolerance'}
            v = prune(ndi.v2.blockOf(q, 'time_reference', f{1}, []), '');
            if ~isempty(v)
                r.(f{1}) = v;
            end
        end
        frames = ndi.v2.edgeIds(q, 'frame_id');
        if numel(frames) > 1
            error('ndi:setup:conv:haley:stage5Time', 'A stage 5 time has %d frames; it gives one.', ...
                numel(frames));
        end
        if isscalar(frames)
            r = entityEdge(r, timeSpec, 'frame_id', frames{1}, 'a time''s frame');
        end
        origin = ndi.v2.edgeIds(q, 'origin_id');
        if isscalar(origin)
            if ~isKey(rowLabel, origin{1})
                error('ndi:setup:conv:haley:stage5Time', ...
                    'A stage 5 time''s origin is not an epoch or rig of this session.');
            end
            r.origin_id = ['@entity:' rowLabel(origin{1})];
        elseif numel(origin) > 1
            error('ndi:setup:conv:haley:stage5Time', 'A stage 5 time has %d origins.', numel(origin));
        end
        owners = ndi.v2.edgeIds(q, 'clock_owner_id');
        if isscalar(owners)
            r = entityEdge(r, timeSpec, 'clock_owner_id', owners{1}, 'a time''s clock owner');
        end
        tLists = {};
        if ~isempty(timeSpec.lists), tLists = {timeSpec.lists.name}; end
        sh = ndi.v2.writer.structToSheets(r, tLists);
        cols = sh(1).columns;
        missing = setdiff(cols, {timeSpec.main.path});
        if ~isempty(missing) || numel(sh) > 1
            error('ndi:setup:conv:haley:stage5Column', ...
                'The writer''s time row has no column %s.', strjoin([missing, {sh(2:end).name}], ', '));
        end
        [cols, o] = sort(cols);
        cellsOf = sh(1).cells(o);
        key = jsonencode(struct('columns', {cols}, 'cells', {cellsOf}));
        if isKey(timeOfKey, key)
            label = timeOfKey(key);   % the same key: one time
            return;
        end
        what = 'the session''s extent';
        if isscalar(frames) && isKey(rowLabel, frames{1})
            what = local(frames{1});
        end
        label = sprintf('stage 5 time %d: %s/%s', timeOfKey.Count + 1, sesLocal, what);
        setKey = strjoin(cols, ',');
        if ~isKey(timeParts, setKey)
            timeParts(setKey) = struct('label', sprintf('stage 5: times (%s)', setKey), ...
                'spec', timeSpec, 'sheets', []);
            order.times{end+1} = setKey;
        end
        e = timeParts(setKey);
        one = struct('name', 'main', 'columns', {[{'@row'}, cols]}, 'cells', {[{label}, cellsOf]});
        e.sheets = appendSheets(e.sheets, one);
        timeParts(setKey) = e;
        timeOfKey(key) = label;
        out.counts.epoch_times = out.counts.epoch_times + 1;
    end

    % ---- statements -------------------------------------------------------
    function statementRow(q)
        c = char(q.document_class.class_name);
        chain = ndi.v2.classChain(q);
        if ~any(strcmp(chain, 'statement'))
            error('ndi:setup:conv:haley:stage5Class', ...
                'sessionDocuments built a %s; stage 5 transcribes entities, times, statements and bodies.', c);
        end
        vk = valueKindOf(c, chain);
        variable = ndi.v2.blockOf(q, 'statement', 'variable', []);
        variable = struct('node', char(variable.node), 'name', char(variable.name));
        partKey = [c '|' vk '|' variable.node];
        if ~isKey(statementParts, partKey)
            what = 'recordings';
            if strcmp(variable.node, 'EMPTY:0000548'), what = 'rig file formats'; end
            statementParts(partKey) = struct('label', sprintf('stage 5: %s (%s %s: %s)', what, c, vk, ...
                variable.name), 'spec', ndi.v2.writer.kindSpec('statement', c, vk, 'Variable', variable), ...
                'sheets', []);
            order.statements{end+1} = partKey;
        end
        e = statementParts(partKey);
        spec = e.spec;
        qid = ndi.document.idOf(q);
        entity = oneEdge(q, 'entity_id', 'a statement');
        about = entity;
        if isKey(local, entity), about = local(entity); end
        label = sprintf('stage 5: %s/%s %s %d', sesLocal, about, variable.name, ...
            sheetRows(e.sheets) + 1);
        r = struct('at_row', label);
        % the fields: every one the builder wrote but the root's bookkeeping,
        % the variable (the part fixes it) and the fields the writer derives
        % (source_data_type, external: ndi.v2.writer.kindSpec). A
        % recording's data_type (its pixel type) is the file template's
        % `data_type` column, transcribed as the builder wrote it
        skip = {'id', 'document_creation_timestamp', 'version', 'version_reason', 'version_by', ...
            'retracted', 'document_class', 'depends_on', 'files', 'variable', ...
            'source_data_type', 'external', 'data_body'};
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
        % the edges: entities by local_identifier, the time by its row, any
        % other by its id (stage 2's instrument)
        dep = {};
        if isfield(q, 'depends_on') && ~isempty(q.depends_on)
            dep = q.depends_on;
            if isstruct(dep), dep = num2cell(dep); end
        end
        names = unique(cellfun(@(x) char(x.name), dep, 'UniformOutput', false), 'stable');
        for j = 1:numel(names)
            targets = ndi.v2.edgeIds(q, names{j});
            targets = targets(~cellfun(@isempty, targets));
            if isempty(targets)
                continue;
            end
            if numel(targets) > 1
                error('ndi:setup:conv:haley:stage5Edge', '%s: %d %s edges; stage 5 gives one.', ...
                    label, numel(targets), names{j});
            end
            t = char(targets{1});
            if strcmp(names{j}, 'time_reference_id')
                if ~isKey(timeLabel, t)
                    error('ndi:setup:conv:haley:stage5Edge', '%s: its time is not one stage 5 built.', label);
                end
                r.time_reference_id = ['@time:' timeLabel(t)];
            else
                r = entityEdge(r, spec, names{j}, t, label);
            end
        end
        % the recording's file, recorded where it is: the writer writes its
        % opaque_body ([a file row can leave the file in place])
        if isKey(bodyOf, qid)
            b = bodyOf(qid);
            fmt = ndi.v2.blockOf(b, 'opaque_body', 'format', []);
            if isstruct(fmt), fmt = char(fmt.node); end
            loc = b.files.file_info(1).locations(1).location;
            r.at_location = char(loc);
            r.at_format = char(fmt);
            % the body's descriptive fields (file name, size, timestamps,
            % notes, the hash as written with its algorithm), each as the
            % template's '@<field>' column (ndi.v2.writer.bodyFieldNames);
            % a field with no column is an error (checkColumns), never dropped
            bodySkip = {'id', 'document_creation_timestamp', 'version', 'version_reason', ...
                'version_by', 'retracted', 'document_class', 'depends_on', 'files', 'format'};
            bf = fieldnames(b);
            for j = 1:numel(bf)
                if any(strcmp(bodySkip, bf{j}))
                    continue;
                end
                v = prune(b.(bf{j}), bf{j});
                if ~isempty(v)
                    r.(['at_' bf{j}]) = v;
                end
            end
            out.counts.recordings = out.counts.recordings + 1;
        elseif strcmp(variable.node, 'EMPTY:0000548')
            out.counts.rig_file_formats = out.counts.rig_file_formats + 1;
        else
            error('ndi:setup:conv:haley:stage5Body', '%s: a recording with no body.', label);
        end
        listNames = {};
        if ~isempty(spec.lists), listNames = {spec.lists.name}; end
        sh = ndi.v2.writer.structToSheets(r, listNames);
        checkColumns(sh, spec, label);
        e.sheets = appendSheets(e.sheets, sh);
        statementParts(partKey) = e;
    end

    function r = entityEdge(r, spec, edge, target, what)
        % the entity TARGET as edge EDGE's local_identifier and session columns
        % when it is one of this session's (a rig, an epoch, a subject, the
        % session); else by its id (stage 2's instrument, 'InstrumentIds')
        if ~isKey(local, target)
            if ~any(strcmp({spec.main.path}, edge))
                error('ndi:setup:conv:haley:stage5Column', ...
                    '%s: the writer''s template has no column %s.', what, edge);
            end
            r.(edge) = target;
            return;
        end
        cols = spec.main(strcmp({spec.main.edge}, edge));
        bare = cols(strcmp({cols.role}, 'edge_local'));
        ses = cols(strcmp({cols.role}, 'edge_session'));
        if isempty(bare) || isempty(ses)
            error('ndi:setup:conv:haley:stage5Column', ...
                '%s: the writer''s template has no local_identifier column for %s.', what, edge);
        end
        r.(bare(1).path) = local(target);
        if ~isempty(scope(target))
            r.(ses(1).path) = scope(target);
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

function L = collect(M, keys)
% the parts of M in the order KEYS were first made, as writerRows keeps them
L = struct('label', {}, 'part', {});
for k = 1:numel(keys)
    e = M(keys{k});
    main = e.sheets(strcmp({e.sheets.name}, 'main'));
    lists = e.sheets(~strcmp({e.sheets.name}, 'main'));
    if isempty(lists), lists = []; end
    part = struct('spec', e.spec, 'rows', main, 'sheets', {lists});
    L(end+1) = struct('label', e.label, 'part', part); %#ok<AGROW>
end
end

function acc = appendSheets(acc, sh)
% the sheets SH (one document's: ndi.v2.writer.structToSheets) added to the
% part's sheets ACC, sheet by sheet: a column ACC does not have yet is added,
% blank on the rows before. A sheet of a list inside a list entry (a
% covariate's `along`, sheet covariates.along) numbers its `@row` by the
% outer sheet's rows of this document (ndi.v2.writer.structToSheets): those
% numbers are moved by the outer sheet's rows already in ACC, so each
% recording's entries stay on its own covariates (unmoved, every
% recording's `along` was given to the first recording's covariates)
before = containers.Map();
for k = 1:numel(acc)
    before(acc(k).name) = size(acc(k).cells, 1);
end
for k = 1:numel(sh)
    outer = outerSheet(sh(k).name, {sh.name});
    if ~isempty(outer) && isKey(before, outer)
        rc = find(strcmp(sh(k).columns, '@row'), 1);
        for i = 1:size(sh(k).cells, 1) * ~isempty(rc)
            if isnumeric(sh(k).cells{i, rc})
                sh(k).cells{i, rc} = sh(k).cells{i, rc} + before(outer);
            end
        end
    end
    if isempty(acc)
        at = [];
    else
        at = find(strcmp({acc.name}, sh(k).name), 1);
    end
    if isempty(at)
        new = struct('name', sh(k).name, 'columns', {{}}, 'cells', {cell(0, 0)});
        if isempty(acc)
            acc = new;
        else
            acc(end+1) = new; %#ok<AGROW>
        end
        at = numel(acc);
    end
    a = acc(at);
    for c = 1:numel(sh(k).columns)
        if ~any(strcmp(a.columns, sh(k).columns{c}))
            a.columns{end+1} = sh(k).columns{c};
            % a column of blanks as tall as the sheet (on a 0 x 0 cell,
            % `cells(:, end+1) = {''}` would make it 1 x 1)
            a.cells = [a.cells, repmat({''}, size(a.cells, 1), 1)];
        end
    end
    n = size(sh(k).cells, 1);
    block = repmat({''}, n, numel(a.columns));
    for c = 1:numel(sh(k).columns)
        block(:, strcmp(a.columns, sh(k).columns{c})) = sh(k).cells(:, c);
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

function n = sheetRows(sheets)
n = 0;
if ~isempty(sheets)
    at = find(strcmp({sheets.name}, 'main'), 1);
    if ~isempty(at)
        n = size(sheets(at).cells, 1);
    end
end
end

function checkColumns(sh, spec, label)
% every column of the sheets SH is one the writer's template has: an
% unknown one is an error, never dropped
mainCols = {spec.main.path};
missing = setdiff(sh(1).columns, mainCols);
for k = 2:numel(sh)
    at = [];
    if ~isempty(spec.lists)
        at = find(strcmp({spec.lists.name}, sh(k).name), 1);
    end
    if isempty(at)
        missing{end+1} = sprintf('sheet %s', sh(k).name); %#ok<AGROW>
        continue;
    end
    have = [{'@row', '@index'}, {spec.lists(at).columns.path}];
    extra = setdiff(sh(k).columns, have);
    missing = [missing, cellfun(@(x) [sh(k).name ': ' x], extra, 'UniformOutput', false)]; %#ok<AGROW>
end
if ~isempty(missing)
    error('ndi:setup:conv:haley:stage5Column', '%s: the writer''s template has no column %s.', ...
        label, strjoin(missing, ', '));
end
end

function v = prune(v, path)
% V with its empty leaves left out: [] when nothing is left. A list (a
% struct array, or a cell) becomes a cell of its pruned entries; a term
% {node, name} is kept whole. PATH names V in an error.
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
