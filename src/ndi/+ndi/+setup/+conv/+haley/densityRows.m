function [P, out] = densityRows(dataParentDir, sessions, S, built, options)
%DENSITYROWS Stage 12 (Haley) as rows of the v2 writer: density fits and estimates.
%
%   [P, OUT] = ndi.setup.conv.haley.densityRows(DATAPARENTDIR, SESSIONS, S,
%   BUILT) turns stage 12 of the Haley import (the E. coli border amplitude
%   fits and the estimates made from them, decision #65) into rows of the v2
%   writer. It is called by ndi.setup.conv.haley.writerRows ('Density'),
%   which adds P's parts to its own. Nothing is written here. Part of
%   VH-Lab/NDI-matlab#1463.
%
%   The stage's rules stay in ndi.setup.conv.haley.densityDocuments (the
%   current path's stage 12 builder, which import_V2 runs): it is run here
%   once, as import_V2 runs it, over SESSIONS (with their session_id), the
%   subject table S (subjectList; it is densityDocuments' 'Subjects') and
%   BUILT (each session's stage outputs, as import_V2 keeps them and
%   returns them in RESULT.written: subjectIds, ecoli.borderValues,
%   encounters.byWorm, manipulations.seedIds). Every document it builds is
%   transcribed into a row, field by field and edge by edge, so nothing is
%   re-derived. What it builds, and the row each becomes:
%
%     group            per fit, the group of E. coli patches the lab fitted
%                      as one line: an `entity` row of type Group, keyed by
%                      its session + local_identifier (the writer keys a
%                      group by its session and places it through its
%                      members: [time places statements, participation
%                      places entities], "a group follows its members").
%                      Builder's choice: its `session` is the one session of
%                      its member patches. A group whose members are in
%                      more than one session waits (below)
%     member of        each patch `member of` its group: a `relation` row,
%                      both ends by local_identifier and session
%     fit              the model_fit calculation about the group: a
%                      `statement` calculation row, its value cell
%                      (model_fit: model, equation, variables, coefficients,
%                      goodness) and its lists (conditions, the fit's
%                      inputs) transcribed as the builder wrote them; its
%                      inputs (the included patches' border amplitude
%                      statements, stage 10) by the ids BUILT gives
%     estimate         the intensity calculation about each patch a worm
%                      encountered (and each acclimation-plate patch at the
%                      pick): its inputs the fit (a row of this call, named
%                      '@row:<the fit row's label>' until
%                      ndi.setup.conv.haley.nameCalculations gives it the
%                      fit's id), the worms' encounter lists (stage 11) and
%                      the patch's seeding dose (stage 8), by the ids BUILT
%                      gives
%     relative density the concentration calculation beside each estimate,
%                      its input the estimate ('@row:<label>')
%     times            each time densityDocuments makes (a fit's span of
%                      included images; the pick, to the minute): a
%                      frameless date-time `time_references` row, as stage
%                      6's are, one row per key; a statement names it as
%                      '@time:<label>' until ndi.setup.conv.haley.nameTimes
%                      gives it the id. A time densityDocuments does not
%                      make (an estimate's plate window, from stages 9 and
%                      11) is named by the id BUILT gives. One key, one
%                      time: a time with the same cells as a row of 'Times'
%                      (the time rows made before it in the same writer
%                      call: stage 6's and 8's) is not made again, and the
%                      statements name that row (counts.density_times_shared
%                      counts them), as ndi.setup.conv.haley.observationRows
%                      does for stage 9; two rows of one call with the same
%                      key would be refused as duplicates.
%     seeding dose     an estimate's input, the patch's seeding dose
%                      (stage 8): by the id BUILT gives
%                      (manipulations.seedIds); with 'SeedRows' (stage 8 in
%                      the same writer call), '@row:<the dose row's label>'
%                      until nameCalculations gives it the id.
%   Every calculation row gives its time (time_reference_id), so the
%   writer keeps it ([a calculation's time is its data's extent],
%   VH-Lab/NDI-matlab#1551: a calculation row that gives its time keeps it;
%   none of these rows reaches the `no data extent` refusal). A document of
%   any other shape is an error here, never dropped.
%
%   What the writer cannot take yet is listed in OUT.waiting, with the
%   reason, and counted in counts.waiting_density (one per document not
%   transcribed):
%     - a calculation whose value cell holds more than one number, or a
%       NaN, in a leaf that is not a series column (a model_fit's numbers):
%       such a column takes one finite number (ndi.v2.writer.parseCell).
%       A series leaf (did-schema `series: true`: intensity, concentration)
%       is written inline (VH-Lab/NDI-matlab#1561): an estimate along the
%       `encounter` dimension ([encounter axis]) is its numbers as a row,
%       NaN in place, and a lone NaN (no fit matched) the text NaN, since a
%       lone numeric NaN is a blank cell;
%     - a group whose member patches are in more than one session (the
%       writer keys a group by one session);
%     - every document that names one that waits (an estimate naming a
%       fit that waits, its memberships), and a time only those name.
%   OUT.waitingIds lists the current-path ids of those documents, and
%   OUT.waitingReasons the reason for each, in the same order.
%
%   Inputs from other stages are named by the ids BUILT gives: stages 10
%   and 11 are not writer rows yet, so a caller passes the ids under which
%   those documents are stored (as import_V2 writes them). writerImport does
%   not build stage 12 for that reason.
%
%   Options (passed to densityDocuments as they are): 'DatasetSessionId'
%   (default: a placeholder id; it only scopes the builder's documents),
%   'SoftwareId', 'InterpreterId', 'OperatingSystemId' (the run environment,
%   stage 2's documents, named by id; densityDocuments builds nothing
%   without 'OperatingSystemId'), 'FitsFile', 'Corrections'.
%   Options writerRows gives when stages 6 and 8 are in the same call:
%     'Times'      the time parts made before stage 12 (each `label`,
%                  `part`, as writerRows keeps them; default none)
%     'SeedRows'   containers.Map, a patch's local_identifier -> the label
%                  of its seeding dose's stage 8 row (writerRows
%                  OUT.seedRows; default none). Builder's choice: given, it
%                  replaces BUILT's manipulations.seedIds, since the doses
%                  of this call are the ones the rows write.
%
%   P: entities, relations, statements, time_references, each a struct
%   array of parts (`label`, `part`: `spec`, `rows`, `sheets`), as
%   writerRows keeps them. OUT: counts (density_groups, density_members,
%   density_fits, density_estimates, density_relative_density,
%   density_times: new time rows; density_times_shared: times that are a
%   row of 'Times'; waiting_density), skipped (densityDocuments' skips, with
%   their reasons), waiting, waitingIds, waitingReasons, checks
%   (densityDocuments' checks), documents (the documents densityDocuments
%   built, the current path's stage 12).
%
%   See also ndi.setup.conv.haley.writerRows, ndi.setup.conv.haley.densityDocuments,
%   ndi.setup.conv.haley.nameCalculations, ndi.setup.conv.haley.nameTimes.

arguments
    dataParentDir (1,:) char {mustBeFolder}
    sessions table
    S table
    built cell
    options.DatasetSessionId (1,:) char = ''
    options.SoftwareId (1,:) char = ''
    options.InterpreterId (1,:) char = ''
    options.OperatingSystemId (1,:) char = ''
    options.FitsFile (1,:) char = ''
    options.Corrections = struct([])
    options.Times = struct('label', {}, 'part', {})
    options.SeedRows = containers.Map()
end

out = struct('counts', struct('density_groups', 0, 'density_members', 0, 'density_fits', 0, ...
    'density_estimates', 0, 'density_relative_density', 0, 'density_times', 0, ...
    'density_times_shared', 0, 'waiting_density', 0), 'skipped', {{}}, 'waiting', {{}}, 'waitingIds', {{}}, ...
    'waitingReasons', {{}}, 'checks', struct(), 'documents', {{}});
emptyParts = struct('label', {}, 'part', {});
P = struct('entities', {emptyParts}, 'relations', {emptyParts}, 'statements', {emptyParts}, ...
    'time_references', {emptyParts});

dsid = options.DatasetSessionId;
if isempty(dsid)
    dsid = did.ido.unique_id();
end
% a seeding dose of this call (stage 8, 'SeedRows'): a placeholder id in
% BUILT's seedIds, named '@row:<its row's label>'
rowRef = containers.Map();    % placeholder id -> a row of this call made before stage 12
if options.SeedRows.Count > 0
    for k = 1:numel(built)
        if isempty(built{k}) || ~isfield(built{k}, 'subjectIds')
            continue;
        end
        seeds = containers.Map();
        names = built{k}.subjectIds.keys;
        for j = 1:numel(names)
            if isKey(options.SeedRows, names{j})
                pid = did.ido.unique_id();
                seeds(built{k}.subjectIds(names{j})) = pid;
                rowRef(pid) = options.SeedRows(names{j});
            end
        end
        built{k}.manipulations.seedIds = seeds;
    end
end
de = ndi.setup.conv.haley.densityDocuments(dataParentDir, sessions, built, ...
    'DatasetSessionId', dsid, 'SoftwareId', options.SoftwareId, ...
    'InterpreterId', options.InterpreterId, 'OperatingSystemId', options.OperatingSystemId, ...
    'FitsFile', options.FitsFile, 'Subjects', S, 'Corrections', options.Corrections);
out.skipped = reshape(de.skipped, 1, []);
out.checks = de.checks;
docs = de.datasetDocuments;
for k = 1:numel(de.sessionDocuments)
    docs = [docs, reshape(de.sessionDocuments{k}, 1, [])]; %#ok<AGROW>
end
out.documents = docs;
if isempty(docs)
    return;
end
props = cellfun(@ndi.v2.props, docs, 'UniformOutput', false);
ids = cellfun(@(q) ndi.document.idOf(q), props, 'UniformOutput', false);
cls = cellfun(@(q) char(q.document_class.class_name), props, 'UniformOutput', false);
byId = containers.Map(ids, num2cell(1:numel(ids)));

% ---- what names the subjects: local_identifier and session -------------------
local = containers.Map();      % entity id -> local_identifier
scope = containers.Map();      % entity id -> its session's local_identifier ('' dataset-keyed)
keyedByDataset = containers.Map();
for k = 1:numel(built)
    if isempty(built{k}) || ~isfield(built{k}, 'subjectIds')
        continue;
    end
    m = built{k}.subjectIds;
    names = m.keys;
    for j = 1:numel(names)
        id = m(names{j});
        local(id) = names{j};
        scope(id) = '';
        at = find(strcmp(S.local_identifier, names{j}), 1);
        if ~isempty(at) && ~datasetKeyedType(ndi.v2.vocabTerm('entity_type', S.type{at}))
            scope(id) = char(S.session{at});
        end
    end
end
if ismember('session_id', sessions.Properties.VariableNames)
    for k = 1:height(sessions)
        sid = char(sessions.session_id{k});
        if ~isempty(sid)
            local(sid) = char(sessions.local_identifier{k});
            scope(sid) = '';
        end
    end
end

% ---- each group's session: the one session of its members -------------------
waits = containers.Map();      % current-path id -> why it waits
seriesOf = containers.Map();   % class|value kind -> the writer's series column paths
groupSession = containers.Map();
for g = find(strcmp(cls, 'entity'))
    members = {};
    for d = find(strcmp(cls, 'directed_relation'))
        if any(strcmp(ndi.v2.edgeIds(props{d}, 'parent_id'), ids{g}))
            members = [members, ndi.v2.edgeIds(props{d}, 'child_id')]; %#ok<AGROW>
        end
    end
    where = {};
    for j = 1:numel(members)
        if isKey(scope, members{j})
            where{end+1} = scope(members{j}); %#ok<AGROW>
        else
            where{end+1} = '(not a subject of this run)'; %#ok<AGROW>
        end
    end
    where = unique(where);
    li = char(ndi.v2.blockOf(props{g}, 'entity', 'local_identifier', ''));
    if isscalar(where) && ~isempty(where{1}) && ~startsWith(where{1}, '(')
        groupSession(ids{g}) = where{1};
    elseif isempty(where)
        waits(ids{g}) = sprintf(['group %s has no member patch, so no session: the writer keys ' ...
            'a group by its session and places it through its members'], li);
    else
        waits(ids{g}) = sprintf(['group %s has members in %d sessions (%s): the writer keys a ' ...
            'group by one session'], li, numel(where), strjoin(where, ', '));
    end
end

% ---- a value the writer's value column cannot take --------------------------
statementAt = find(~ismember(cls, {'entity', 'directed_relation', 'time_reference'}));
vkOf = cell(1, numel(props));
for d = statementAt
    chain = ndi.v2.classChain(props{d});
    if ~any(strcmp(chain, 'statement'))
        error('ndi:setup:conv:haley:stage12Class', ...
            'densityDocuments built a %s; stage 12 transcribes entities, relations, times and statements.', ...
            cls{d});
    end
    vkOf{d} = valueKindOf(cls{d}, chain);
    % a leaf with several numbers or a NaN is written when its column is a
    % series column (VH-Lab/NDI-matlab#1561: one number or one per
    % position, NaN in place); any other such leaf waits
    [leafPaths, leafMany, leafNaN] = valueShape(props{d}, cls{d}, vkOf{d});
    odd = find(leafMany > 1 | leafNaN);
    notSeries = odd(~ismember(leafPaths(odd), seriesColumns(cls{d}, vkOf{d})));
    if any(leafMany(notSeries) > 1)
        waits(ids{d}) = sprintf(['%s holds %d numbers in %s, which is not a series column: ' ...
            'a writer row''s column there takes one number'], describe(d), ...
            max(leafMany(notSeries)), strjoin(leafPaths(notSeries), ', '));
    elseif ~isempty(notSeries)
        waits(ids{d}) = sprintf(['%s holds NaN in %s, which is not a series column: a writer ' ...
            'row''s column there takes a finite number'], describe(d), ...
            strjoin(leafPaths(notSeries), ', '));
    end
end
% a document that names one that waits waits too; a membership whose group
% waits waits with it
changed = true;
while changed
    changed = false;
    for d = 1:numel(props)
        if isKey(waits, ids{d}) || strcmp(cls{d}, 'time_reference')
            continue;
        end
        for t = reshape(allTargets(props{d}), 1, [])
            if isKey(waits, t{1})
                waits(ids{d}) = sprintf('%s names %s, which waits', describe(d), describe(byId(t{1})));
                changed = true;
                break;
            end
        end
    end
end
% a time no transcribed document names waits with them
for d = find(strcmp(cls, 'time_reference'))
    namedBy = {};
    for e = 1:numel(props)
        if any(strcmp(ndi.v2.edgeIds(props{e}, 'time_reference_id'), ids{d}))
            namedBy{end+1} = ids{e}; %#ok<AGROW>
        end
    end
    if ~isempty(namedBy) && all(cellfun(@(x) isKey(waits, x), namedBy))
        waits(ids{d}) = sprintf('%s is named only by documents that wait', describe(d));
    end
end
for d = 1:numel(props)
    if isKey(waits, ids{d})
        out.waitingIds{end+1} = ids{d};
        out.waitingReasons{end+1} = waits(ids{d});
        out.waiting{end+1} = sprintf('stage 12 (VH-Lab/NDI-matlab#1463): %s', waits(ids{d}));
    end
end
out.counts.waiting_density = numel(out.waitingIds);

% ---- the rows ---------------------------------------------------------------
timeSpec = ndi.v2.writer.kindSpec('time_reference');
entityParts = containers.Map();
relationParts = containers.Map();
statementParts = containers.Map();
timeParts = containers.Map();
timeOfKey = containers.Map();
timeLabel = containers.Map();    % time id -> its row's label
rowLabel = containers.Map();     % statement id -> its row's label
order = struct('entities', {{}}, 'relations', {{}}, 'statements', {{}}, 'times', {{}});

for d = find(strcmp(cls, 'entity'))
    if ~isKey(waits, ids{d})
        groupRow(props{d});
    end
end
for d = find(strcmp(cls, 'directed_relation'))
    if ~isKey(waits, ids{d})
        relationRow(props{d});
    end
end
for d = find(strcmp(cls, 'time_reference'))
    if ~isKey(waits, ids{d})
        timeLabel(ids{d}) = timeRow(props{d});
    end
end
% the statements in the order their inputs need: a fit before the
% estimates that name it, an estimate before its relative density
tier = zeros(1, numel(props));
for d = statementAt
    tier(d) = tierOf(d, 0);
end
[~, o] = sort(tier(statementAt));
for d = statementAt(o)
    if ~isKey(waits, ids{d})
        statementRow(d);
    end
end

P.entities = collect(entityParts, order.entities);
P.relations = collect(relationParts, order.relations);
P.statements = collect(statementParts, order.statements);
P.time_references = collect(timeParts, order.times);

    % ---- groups -----------------------------------------------------------
    function groupRow(q)
        eid = ndi.document.idOf(q);
        t = ndi.v2.blockOf(q, 'entity', 'entity_type', []);
        if ~isstruct(t)
            t = ndi.v2.blockOf(q, 'entity', 'type', []);
        end
        t = struct('node', char(t.node), 'name', char(t.name));
        li = char(ndi.v2.blockOf(q, 'entity', 'local_identifier', ''));
        if isempty(li)
            error('ndi:setup:conv:haley:stage12Entity', ...
                'densityDocuments built a %s with no local_identifier.', t.name);
        end
        if datasetKeyedType(t)
            error('ndi:setup:conv:haley:stage12Entity', ...
                ['densityDocuments built a %s (%s), a type the writer keys by the dataset; ' ...
                 'stage 12 builds groups, keyed by their session.'], t.name, li);
        end
        ses = groupSession(eid);
        if ~isKey(entityParts, t.node)
            entityParts(t.node) = struct('label', sprintf('stage 12: groups (%s)', t.name), ...
                'spec', ndi.v2.writer.kindSpec('entity', t), 'sheets', []);
            order.entities{end+1} = t.node;
        end
        e = entityParts(t.node);
        r = struct('at_row', sprintf('stage 12: %s %s/%s', t.name, ses, li), 'local_identifier', li, ...
            'name', char(ndi.v2.blockOf(q, 'entity', 'name', '')), ...
            'notes', char(ndi.v2.blockOf(q, 'entity', 'notes', '')), 'session', ses);
        r = prune(r, 'group');
        sh = sheetsOf(r, e.spec);
        checkColumns(sh, e.spec, r.at_row);
        e.sheets = appendSheets(e.sheets, sh);
        entityParts(t.node) = e;
        local(eid) = li;
        scope(eid) = ses;
        out.counts.density_groups = out.counts.density_groups + 1;
    end

    % ---- member of ------------------------------------------------------------
    function relationRow(q)
        rel = ndi.v2.blockOf(q, 'directed_relation', 'relation', struct('node', '', 'name', ''));
        rel = struct('node', char(rel.node), 'name', char(rel.name));
        if ~strcmp(rel.node, 'RO:0002350')
            error('ndi:setup:conv:haley:stage12Relation', ...
                'densityDocuments built a %s relation; stage 12 builds member of alone.', rel.name);
        end
        if ~isKey(relationParts, rel.node)
            relationParts(rel.node) = struct('label', sprintf('stage 12: %s', rel.name), ...
                'spec', ndi.v2.writer.kindSpec('relation', rel), 'sheets', []);
            order.relations{end+1} = rel.node;
        end
        e = relationParts(rel.node);
        child = oneEdge(q, 'child_id', 'a stage 12 relation');
        parent = oneEdge(q, 'parent_id', 'a stage 12 relation');
        label = sprintf('stage 12: %s %s %s', nameOf(child), rel.name, nameOf(parent));
        r = struct('at_row', label);
        r = fieldsOf(q, r, {'relation', 'order', 'distributive'});
        % the builder's blanks (did2.build.directedRelation writes `order`
        % -1, "the blank: unordered", and `distributive` false) are left
        % blank, as the writer leaves a blank optional field absent
        % (did-schema did_v2_writer_spec.md 6.1)
        ord = ndi.v2.blockOf(q, 'directed_relation', 'order', []);
        if ~isempty(ord) && isnumeric(ord) && ord ~= -1
            r.order = ord;
        end
        dist = ndi.v2.blockOf(q, 'directed_relation', 'distributive', []);
        if ~isempty(dist) && logical(dist)
            r.distributive = true;
        end
        r = entityEdge(r, e.spec, 'child_id', child, label);
        r = entityEdge(r, e.spec, 'parent_id', parent, label);
        sh = sheetsOf(r, e.spec);
        checkColumns(sh, e.spec, label);
        e.sheets = appendSheets(e.sheets, sh);
        relationParts(rel.node) = e;
        out.counts.density_members = out.counts.density_members + 1;
    end

    % ---- times ------------------------------------------------------------
    function label = timeRow(q)
        r = struct();
        for f = {'origin_relation', 'value', 'repeat', 'clock_tolerance'}
            v = prune(ndi.v2.blockOf(q, 'time_reference', f{1}, []), f{1});
            if ~isempty(v)
                r.(f{1}) = v;
            end
        end
        for f = {'frame_id', 'origin_id', 'clock_owner_id'}
            t = ndi.v2.edgeIds(q, f{1});
            if numel(t) > 1
                error('ndi:setup:conv:haley:stage12Time', 'A stage 12 time has %d %s edges.', ...
                    numel(t), f{1});
            elseif isscalar(t)
                r = entityEdge(r, timeSpec, f{1}, t{1}, 'a stage 12 time');
            end
        end
        tLists = {};
        if ~isempty(timeSpec.lists), tLists = {timeSpec.lists.name}; end
        sh = ndi.v2.writer.structToSheets(r, tLists);
        cols = sh(1).columns;
        missing = setdiff(cols, {timeSpec.main.path});
        if ~isempty(missing) || numel(sh) > 1
            error('ndi:setup:conv:haley:stage12Column', ...
                'The writer''s time row has no column %s.', strjoin([missing, {sh(2:end).name}], ', '));
        end
        [cols, o2] = sort(cols);
        cellsOf = sh(1).cells(o2);
        key = jsonencode(struct('columns', {cols}, 'cells', {cellsOf}));
        if isKey(timeOfKey, key)
            label = timeOfKey(key);   % the same key: one time
            return;
        end
        % one key, one time: a row made before stage 12 with the same cells
        % is this time
        label = earlierRow(cols, cellsOf);
        if ~isempty(label)
            timeOfKey(key) = label;
            out.counts.density_times_shared = out.counts.density_times_shared + 1;
            return;
        end
        label = sprintf('stage 12 time %d', out.counts.density_times + 1);
        setKey = strjoin(cols, ',');
        if ~isKey(timeParts, setKey)
            timeParts(setKey) = struct('label', sprintf('stage 12: times (%s)', setKey), ...
                'spec', timeSpec, 'sheets', []);
            order.times{end+1} = setKey;
        end
        e = timeParts(setKey);
        one = struct('name', 'main', 'columns', {[{'@row'}, cols]}, 'cells', {[{label}, cellsOf]});
        e.sheets = appendSheets(e.sheets, one);
        timeParts(setKey) = e;
        timeOfKey(key) = label;
        out.counts.density_times = out.counts.density_times + 1;
    end

    % ---- statements -------------------------------------------------------
    function statementRow(d)
        q = props{d};
        c = cls{d};
        vk = vkOf{d};
        variable = ndi.v2.blockOf(q, 'statement', 'variable', []);
        variable = struct('node', char(variable.node), 'name', char(variable.name));
        what = whatOf(vk);
        % one part per tier, so that each part names only rows of the parts
        % before it (ndi.setup.conv.haley.nameCalculations previews them in
        % turn)
        partKey = sprintf('%d|%s|%s|%s', tier(d), c, vk, variable.node);
        if ~isKey(statementParts, partKey)
            statementParts(partKey) = struct('label', sprintf('stage 12: %s (%s %s: %s)', what, c, ...
                vk, variable.name), 'spec', ndi.v2.writer.kindSpec('statement', c, vk), 'sheets', []);
            order.statements{end+1} = partKey;
        end
        e = statementParts(partKey);
        spec = e.spec;
        entity = oneEdge(q, 'entity_id', 'a stage 12 statement');
        label = sprintf('stage 12: %s %s %d', oneOf(what), nameOf(entity), rowLabel.Count + 1);
        r = struct('at_row', label);
        % the fields: every one the builder wrote but the root's bookkeeping
        % and the fields the writer derives (data_type, source_data_type,
        % external: ndi.v2.writer.kindSpec)
        r = fieldsOf(q, r, {'data_type', 'source_data_type', 'external', 'datum_type', 'data_body'});
        % a series column's cell: the numbers as a row, NaN in place; a
        % lone NaN as the text NaN (a lone numeric NaN is a blank cell,
        % ndi.v2.writer.parseCell)
        for sc = seriesColumns(c, vk)
            parts = strsplit(sc{1}, '.');
            if ~isfield(r, parts{1})
                continue;
            end
            try
                x = getfield(r, parts{:}); %#ok<GFLD>
            catch
                continue;
            end
            if isnumeric(x) && ~isempty(x)
                if isscalar(x) && isnan(x)
                    x = 'NaN';
                else
                    x = reshape(double(x), 1, []);
                end
                r = setfield(r, parts{:}, x); %#ok<SFLD>
            end
        end
        % the edges: entities by local_identifier, a time this stage made by
        % its row, a statement this stage made by its row, any other by its id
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
            cols = spec.main(strcmp({spec.main.edge}, names{j}));
            if isempty(cols)
                error('ndi:setup:conv:haley:stage12Column', ...
                    '%s: the writer''s template has no column %s.', label, names{j});
            end
            if numel(targets) > 1 && ~cols(1).multiple
                error('ndi:setup:conv:haley:stage12Edge', '%s: %d %s edges; the writer takes one.', ...
                    label, numel(targets), names{j});
            end
            if isscalar(targets) && isKey(local, targets{1}) && ~cols(1).multiple
                r = entityEdge(r, spec, names{j}, targets{1}, label);
                continue;
            end
            given = cell(1, numel(targets));
            for t = 1:numel(targets)
                given{t} = edgeCell(targets{t}, label, names{j});
            end
            if cols(1).multiple
                r.(names{j}) = given;
            else
                r.(names{j}) = given{1};
            end
        end
        rowLabel(ids{d}) = label;
        sh = sheetsOf(r, spec);
        checkColumns(sh, spec, label);
        e.sheets = appendSheets(e.sheets, sh);
        statementParts(partKey) = e;
        switch what
            case 'fits'
                out.counts.density_fits = out.counts.density_fits + 1;
            case 'estimates'
                out.counts.density_estimates = out.counts.density_estimates + 1;
            otherwise
                out.counts.density_relative_density = out.counts.density_relative_density + 1;
        end
    end

    function v = edgeCell(target, label, name)
        % a time this stage made: '@time:<label>'; a statement it made:
        % '@row:<label>'; an entity of this run as a single edge is named
        % by local_identifier (entityEdge); anything else by its id
        if isKey(timeLabel, target)
            v = ['@time:' timeLabel(target)];
        elseif isKey(rowLabel, target)
            v = ['@row:' rowLabel(target)];
        elseif isKey(rowRef, target)
            v = ['@row:' rowRef(target)];
        elseif isKey(byId, target)
            error('ndi:setup:conv:haley:stage12Edge', ...
                '%s: its %s names a stage 12 document that is not a row before it.', label, name);
        else
            v = target;
        end
    end

    function label = earlierRow(cols, cellsOf)
        % the label of the row of 'Times' whose given cells are COLS =
        % CELLSOF exactly ('' when none)
        label = '';
        tWant = jsonencode(cellfun(@cellKey, cellsOf, 'UniformOutput', false));
        for tk = 1:numel(options.Times)
            tSheet = options.Times(tk).part.rows;
            tAt = find(strcmp(tSheet.columns, '@row'), 1);
            if isempty(tAt) || ~all(ismember(cols, tSheet.columns))
                continue;
            end
            for ti = 1:size(tSheet.cells, 1)
                tGiven = ~cellfun(@isBlankCell, tSheet.cells(ti, :));
                tGiven(tAt) = false;
                [tHave, tOrder] = sort(tSheet.columns(tGiven));
                if ~isequal(tHave(:), cols(:))
                    continue;
                end
                tTheirs = tSheet.cells(ti, tGiven);
                if strcmp(jsonencode(cellfun(@cellKey, tTheirs(tOrder), 'UniformOutput', false)), tWant)
                    label = char(tSheet.cells{ti, tAt});
                    return;
                end
            end
        end
    end

    function r = entityEdge(r, spec, edge, target, what)
        % the entity TARGET as edge EDGE's local_identifier and session columns
        % when this run names it (a subject, a session, a group); else by its id
        if ~isKey(local, target)
            if ~any(strcmp({spec.main.path}, edge))
                error('ndi:setup:conv:haley:stage12Column', ...
                    '%s: the writer''s template has no column %s.', what, edge);
            end
            r.(edge) = target;
            return;
        end
        cols = spec.main(strcmp({spec.main.edge}, edge));
        bare = cols(strcmp({cols.role}, 'edge_local'));
        ses = cols(strcmp({cols.role}, 'edge_session'));
        if isempty(bare) || isempty(ses)
            error('ndi:setup:conv:haley:stage12Column', ...
                '%s: the writer''s template has no local_identifier column for %s.', what, edge);
        end
        r.(bare(1).path) = local(target);
        if ~isempty(scope(target))
            r.(ses(1).path) = scope(target);
        end
    end

    function n = tierOf(d, depth)
        % 0 for a statement that names no stage 12 statement, else one more
        % than the highest tier among those it names
        n = 0;
        if depth > numel(props)
            error('ndi:setup:conv:haley:stage12Edge', 'Stage 12''s statements name each other in a loop.');
        end
        inputs = ndi.v2.edgeIds(props{d}, 'input_id');
        for in = 1:numel(inputs)
            if isKey(byId, inputs{in}) && ismember(byId(inputs{in}), statementAt)
                n = max(n, 1 + tierOf(byId(inputs{in}), depth + 1));
            end
        end
    end

    function s = describe(d)
        q = props{d};
        switch cls{d}
            case 'entity'
                s = sprintf('group %s', char(ndi.v2.blockOf(q, 'entity', 'local_identifier', '')));
            case 'directed_relation'
                s = sprintf('%s member of %s', nameOf(oneEdge(q, 'child_id', 'a relation')), ...
                    nameOf(oneEdge(q, 'parent_id', 'a relation')));
            case 'time_reference'
                s = 'a time';
            otherwise
                s = sprintf('the %s about %s', oneOf(whatOf(vkOf{d})), ...
                    nameOf(oneEdge(q, 'entity_id', 'a statement')));
        end
    end

    function n = nameOf(id)
        if isKey(local, id)
            n = local(id);
        elseif isKey(byId, id) && strcmp(cls{byId(id)}, 'entity')
            n = char(ndi.v2.blockOf(props{byId(id)}, 'entity', 'local_identifier', ''));
        else
            n = id;
        end
    end

    function cols = seriesColumns(c, vk)
        % the paths of the writer's series columns for a C statement of
        % value kind VK (the value cell's leaves did-schema declares
        % `series: true`, ndi.v2.writer.columns)
        key = [c '|' vk];
        if ~isKey(seriesOf, key)
            sp = ndi.v2.writer.kindSpec('statement', c, vk);
            isSeries = arrayfun(@(m) ischar(m.type) && endsWith(m.type, ' series'), sp.main);
            seriesOf(key) = reshape({sp.main(isSeries).path}, 1, []);
        end
        cols = seriesOf(key);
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

function v = cellKey(v)
% a time cell in one form for comparison: a logical as 'true' / 'false'
% (as writerRows writes it), text as char
if isstring(v)
    v = char(v);
elseif islogical(v) && isscalar(v)
    if v, v = 'true'; else, v = 'false'; end
end
end

function tf = isBlankCell(v)
tf = isempty(v) || (isstring(v) && all(strlength(v) == 0)) || ...
    (isnumeric(v) && isscalar(v) && isnan(v));
end

function w = whatOf(vk)
% what a stage 12 statement is, by its value kind (densityDocuments: a fit is
% a model_fit, an estimate an intensity, a relative density a concentration)
switch vk
    case 'model_fit'
        w = 'fits';
    case 'intensity'
        w = 'estimates';
    case 'concentration'
        w = 'relative densities';
    otherwise
        error('ndi:setup:conv:haley:stage12Class', ...
            'densityDocuments built a %s statement; stage 12 builds fits, estimates and relative densities.', vk);
end
end

function w = oneOf(what)
% one of WHAT (whatOf's plural)
switch what
    case 'relative densities'
        w = 'relative density';
    otherwise
        w = what(1:end-1);
end
end

function sh = sheetsOf(r, spec)
% the struct-form row R as the sheets of SPEC's template, as
% ndi.v2.writer.readInput reads the struct form, but a repeatable edge
% (input_id) given as a cell is its first target in the main sheet and the
% rest on the edge's sheet (@index from 2), never a list of plain values
listNames = {};
edgeLists = struct('column', {}, 'sheet', {});
valueLists = {};
for k = 1:numel(spec.lists)
    cols = spec.lists(k).columns;
    isEdge = false;
    for c = 1:numel(cols)
        if any(strcmp(cols(c).role, {'edge', 'edge_local', 'edge_session'}))
            edgeLists(end+1) = struct('column', cols(c).path, 'sheet', spec.lists(k).name); %#ok<AGROW>
            isEdge = true;
        end
    end
    if ~isEdge
        listNames{end+1} = spec.lists(k).name; %#ok<AGROW>
    end
end
if isfield(spec, 'valueCell') && ~isempty(spec.valueCell) && any(strcmp(listNames, spec.valueCell))
    valueLists = {spec.valueCell};
end
sh = ndi.v2.writer.structToSheets(r, listNames, edgeLists, valueLists);
end

function r = fieldsOf(q, r, alsoSkip)
% every top-level field of Q but the root's bookkeeping (and ALSOSKIP),
% pruned of empty leaves, into R
skip = [{'id', 'document_creation_timestamp', 'version', 'version_reason', 'version_by', ...
    'retracted', 'document_class', 'depends_on', 'files'}, alsoSkip];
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
end

function t = allTargets(q)
% the ids every edge of Q names
t = {};
if ~isfield(q, 'depends_on') || isempty(q.depends_on)
    return;
end
dep = q.depends_on;
if isstruct(dep), dep = num2cell(dep); end
for k = 1:numel(dep)
    e = dep{k};
    id = '';
    if isfield(e, 'document_id'), id = char(e.document_id); elseif isfield(e, 'value'), id = char(e.value); end
    if ~isempty(id)
        t{end+1} = id; %#ok<AGROW>
    end
end
end

function [paths, many, hasNaN] = valueShape(q, cls, vk)
% each numeric leaf of Q's value cell: its column path (PATHS; a leaf in a
% list entry is under the list's path), how many numbers it holds (MANY)
% and whether any is NaN (HASNAN)
paths = {};
many = [];
hasNaN = false(1, 0);
c = did2.schema.cache.shared();
name = char(c.valueCellField(cls, vk));
if isempty(name) || ~isfield(q, name)
    return;
end
walk(q.(name), name);
    function walk(v, path)
        if isstruct(v)
            for i = 1:numel(v)
                f = fieldnames(v(i));
                for j = 1:numel(f)
                    walk(v(i).(f{j}), [path '.' f{j}]);
                end
            end
        elseif iscell(v)
            for i = 1:numel(v)
                walk(v{i}, path);
            end
        elseif isnumeric(v)
            paths{end+1} = path;
            many(end+1) = numel(v);
            hasNaN(end+1) = any(isnan(v(:)));
        end
    end
end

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
% the sheets SH (one document's) added to the part's sheets ACC, sheet by
% sheet: a column ACC does not have yet is added, blank on the rows before.
% A list inside a list entry (a covariate's `along`: sheet
% 'covariates.along') names its entry by the entry's row NUMBER on the
% outer sheet (ndi.v2.writer.structToSheets), counted within SH; it is
% offset here by the rows the outer sheet already had, so that every
% document's entries name their own outer rows
before = containers.Map();
for k = 1:numel(acc)
    before(acc(k).name) = size(acc(k).cells, 1);
end
names = {sh.name};
for k = 1:numel(sh)
    dot = find(sh(k).name == '.', 1, 'last');
    if isempty(dot)
        continue;
    end
    outer = sh(k).name(1:dot - 1);
    if ~any(strcmp(names, outer)) || ~isKey(before, outer) || before(outer) == 0
        continue;
    end
    c = find(strcmp(sh(k).columns, '@row'), 1);
    if isempty(c)
        continue;
    end
    for i = 1:size(sh(k).cells, 1)
        v = sh(k).cells{i, c};
        if isnumeric(v) && isscalar(v)
            sh(k).cells{i, c} = v + before(outer);
        elseif ischar(v) && ~isempty(str2double(v)) && ~isnan(str2double(v))
            sh(k).cells{i, c} = str2double(v) + before(outer);
        end
    end
end
for k = 1:numel(sh)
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
    error('ndi:setup:conv:haley:stage12Column', '%s: the writer''s template has no column %s.', ...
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
