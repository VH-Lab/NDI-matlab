function report = fileSessions(where, dataset, sessions, options)
%FILESESSIONS File sessions that were written apart into one dataset, joining what they share by sameAs.
%
%   REPORT = ndi.v2.fileSessions(WHERE, DATASET, SESSIONS, 'Name', value, ...)
%   files each session of SESSIONS under the dataset entity DATASET, with the
%   v2 writer (ndi.v2.batch), in one transaction: all of it or nothing. No id
%   is changed and no document is merged.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-27 [a session may stand alone]: "`sameAs` (T18, [same_as]) only
%   repairs sessions written apart that turn out to share an entity, and
%   filing never changes an id"; VH-Lab/NDI-matlab#1505 (its third box).
%   V_eta tenet T18 (did_v2_duplicate_entities_plan.md, TEAM-SIGN-OFF
%   [same_as], 2026-10-19) says when two records are one thing and how that
%   is stored.
%
%   WHERE is what the v2 writer writes into (ndi.v2.writer.context): an
%   ndi.dataset, an ndi.session with a v2 database, or a
%   did2.database.sqlitedb. Every database the call reads (CTX.stores: a
%   dataset's own and its linked sessions' folders) is read.
%   DATASET is the id or the local_identifier of a dataset entity (Data Set,
%   or the `dataset` class) those databases hold. The writer never creates a
%   dataset ([a session may stand alone]): one that is not there is an error.
%   SESSIONS is a list of ids or local_identifiers of session entities those
%   databases hold.
%
%   WHAT IS WRITTEN, all through ndi.v2.batch:
%     * for each session that stands alone (no dataset entity is reached
%       from it by `included_in`, schema:isPartOf), one `isPartOf` relation
%       from the session to DATASET. A session already filed in DATASET
%       gets none, and is still compared. A session filed in another dataset
%       is an error: a session is in at most one dataset (T21, as
%       [a session may stand alone] reads it).
%     * a `sameAs` (owl:sameAs) undirected relation for each pair found on
%       evidence that names the thing itself (ndi.v2.sameAsMatches: the same
%       identifier CURIE, the same serial number and manufacturer, the same
%       catalog or model number), when 'SameAs' is true (the default), and
%       for each candidate pair the call confirms ('Confirm'). T18: a pair
%       that shares only a name (two entities called "plate_1", a
%       local_identifier when the entity has no name) "may be two stocks.
%       They are listed for a person to confirm, and the confirmation writes
%       the `sameAs`." A pair already joined, directly or through other
%       records of the same group (ndi.v2.sameAs), is not written again.
%       Each `sameAs` is written to the dataset's own database, never to a
%       linked session's folder (T18; ndi.v2.linkedHomes).
%
%   WHAT IS COMPARED: the entities of each session of SESSIONS (those the
%   session index lists in it: CTX.sessionsOf) against the entities of the
%   sessions already filed in DATASET, of the sessions before it in
%   SESSIONS, and the entities in no session (the dataset-level records:
%   a strain, a product, a person). An entity two sessions share is one
%   document, not two records, and is not compared with itself. Sessions,
%   epochs and datasets are not compared (ndi.v2.sameAsMatches).
%
%   Options:
%     'Confirm'  the candidate pairs a person confirms are one thing: an
%                N x 2 cell of entity ids, or a table or struct array with
%                incoming_id and existing_id (rows of REPORT.candidates). A
%                pair, in either order, that is not a candidate or a match
%                this call finds is an error
%                (ndi:v2:fileSessions:notACandidate)
%     'SameAs'   default true; false writes no sameAs for the matches (the
%                report still lists them; confirmed pairs are written)
%     'Preview'  true: plan the write (the writer's preview) and write nothing
%     'Reason', 'By'   as ndi.v2.batch
%
%   REPORT (the denominator first):
%     denominator  a line: the sessions named, the entity documents read,
%                  the databases read and the sessions already in DATASET
%     dataset      DATASET's id
%     sessions     table: session_id, local_identifier, state ("filed now"
%                  or "already in the dataset")
%     matches      table (ndi.v2.sameAsMatches): incoming_id, existing_id,
%                  type, evidence, and `write`: a sameAs is sent for it
%     candidates   table: incoming_id, existing_id, type, name, why, and
%                  `confirmed`
%     joined       how many pairs to write were joined already
%     written      how many sameAs relations were sent to the writer
%     write        the writer's report (ndi.v2.batch); [] when there was
%                  nothing to write
%     committed    true when the writer committed (false in a preview)
%     notes        cellstr
%
%   Example:
%     r = ndi.v2.fileSessions(db, 'lab_dataset', {'day_1', 'day_2'});
%     r.candidates                    % the same plate_1 in both? a person says
%     r = ndi.v2.fileSessions(db, 'lab_dataset', {'day_1', 'day_2'}, ...
%         'Confirm', r.candidates(1, :));
%
%   See also ndi.v2.sameAsMatches, ndi.v2.sameAs, ndi.v2.batch,
%   ndi.dataset/add_linked_session.

arguments
    where
    dataset {mustBeText}
    sessions {mustBeText}
    options.Confirm = []
    options.SameAs (1,1) logical = true
    options.Preview (1,1) logical = false
    options.Reason = ''
    options.By = ''
end

ctx = ndi.v2.writer.context(where);
dbs = {ctx.stores.db};

% DATASET and SESSIONS, each one entity document of the databases read
datasetId = resolveOne(dbs, char(dataset), @(p, id) ctx.isDatasetEntity(id), 'dataset');
sessions = reshape(cellstr(sessions), 1, []);
sessionIds = cell(1, numel(sessions));
for k = 1:numel(sessions)
    sessionIds{k} = resolveOne(dbs, sessions{k}, @(p, id) isSession(p), 'session');
end
[~, first] = unique(sessionIds, 'stable');
sessionIds = sessionIds(sort(first));

% every entity document the databases hold, with the sessions it is in
E = allEntities(dbs, ctx);

% the sessions already filed in DATASET; each named session's state
filedBefore = {};
for k = 1:numel(E.ids)
    if isSession(E.props{k}) && ~any(strcmp(sessionIds, E.ids{k})) ...
            && strcmp(ctx.datasetOf(E.ids{k}), datasetId)
        filedBefore{end+1} = E.ids{k}; %#ok<AGROW>
    end
end
state = strings(numel(sessionIds), 1);
locals = strings(numel(sessionIds), 1);
toFile = {};
for k = 1:numel(sessionIds)
    sid = sessionIds{k};
    locals(k) = string(localOf(E, sid));
    under = ctx.datasetOf(sid);
    if isempty(under)
        state(k) = "filed now";
        toFile{end+1} = sid; %#ok<AGROW>
    elseif strcmp(under, datasetId)
        state(k) = "already in the dataset";
    else
        error('ndi:v2:fileSessions:otherDataset', ['Session %s is filed in dataset %s; ' ...
            'a session is in at most one dataset, so it is not filed in %s.'], sid, under, datasetId);
    end
end
report = struct();
report.denominator = sprintf(['DENOMINATOR: %d session(s) named; %d entity document(s) ' ...
    'read in %d database(s); %d other session(s) already in dataset %s'], ...
    numel(sessionIds), numel(E.ids), numel(dbs), numel(filedBefore), datasetId);
report.dataset = datasetId;
report.sessions = table(string(sessionIds(:)), locals, state, ...
    'VariableNames', {'session_id', 'local_identifier', 'state'});
report.notes = {};

% what each session records that the dataset, or a session before it,
% already records (T18)
everything = struct('database_search', @(q) searchStores(dbs, q, []));
none = struct('database_search', @(q) {});
r = ndi.v2.sameAsMatches(none, none);   % the report's empty tables
matches = r.matches;
candidates = r.candidates;
for k = 1:numel(sessionIds)
    sid = sessionIds{k};
    others = [filedBefore, sessionIds(1:k-1)];
    mine = E.ids(cellfun(@(s) any(strcmp(s, sid)), E.sessions));
    theirs = E.ids(cellfun(@(s) isempty(s) || any(ismember(s, others)), E.sessions));
    r = ndi.v2.sameAsMatches(struct('database_search', @(q) searchStores(dbs, q, mine)), ...
        struct('database_search', @(q) searchStores(dbs, q, theirs)));
    matches = [matches; r.matches]; %#ok<AGROW>
    candidates = [candidates; r.candidates]; %#ok<AGROW>
end
matches = onePerPair(matches);
candidates = onePerPair(candidates);
candidates = candidates(~ismember(pairKeys(candidates), pairKeys(matches)), :);

% the pairs a person confirms: each must be a pair this call found
confirmed = confirmedPairs(options.Confirm);
found = [pairKeys(matches); pairKeys(candidates)];
for k = 1:size(confirmed, 1)
    if ~ismember(pairKey(confirmed{k, 1}, confirmed{k, 2}), found)
        error('ndi:v2:fileSessions:notACandidate', ['%s and %s are not a candidate or a ' ...
            'match of this call: only a pair it lists is confirmed (T18).'], ...
            confirmed{k, 1}, confirmed{k, 2});
    end
end
confirmedKeys = cellfun(@(a, b) pairKey(a, b), confirmed(:, 1), confirmed(:, 2), ...
    'UniformOutput', false);
candidates.confirmed = ismember(pairKeys(candidates), confirmedKeys);
matches.write = repmat(options.SameAs, height(matches), 1) | ...
    ismember(pairKeys(matches), confirmedKeys);
if ~options.SameAs && height(matches) > 0
    report.notes{end+1} = 'SameAs was false: no sameAs written for the matches not confirmed';
end
if height(candidates) > sum(candidates.confirmed)
    report.notes{end+1} = sprintf(['%d pair(s) share only a name (or a serial number with ' ...
        'no manufacturer on both): listed in candidates, not written; confirming one ' ...
        '(''Confirm'') writes its sameAs'], height(candidates) - sum(candidates.confirmed));
end

% the pairs to write, less those already one group (ndi.v2.sameAs)
pairs = [cellstr(matches.incoming_id(matches.write)), cellstr(matches.existing_id(matches.write)); ...
    cellstr(candidates.incoming_id(candidates.confirmed)), cellstr(candidates.existing_id(candidates.confirmed))];
pairs = reshape(pairs, [], 2);
report.joined = 0;
if ~isempty(pairs)
    joined = ndi.v2.sameAs(everything, unique(pairs(:), 'stable'));
    keep = false(size(pairs, 1), 1);
    for k = 1:size(pairs, 1)
        a = pairs{k, 1}; b = pairs{k, 2};
        if ismember(b, joined(a))
            report.joined = report.joined + 1;
            continue;
        end
        keep(k) = true;
        group = unique([{a, b}, joined(a), joined(b)], 'stable');
        for m = 1:numel(group)
            if isKey(joined, group{m})
                joined(group{m}) = group([1:m-1, m+1:end]);
            end
        end
    end
    pairs = pairs(keep, :);
end
report.matches = matches;
report.candidates = candidates;
report.written = size(pairs, 1);

% one write: the isPartOf relations, then the sameAs relations
rows = struct();
if ~isempty(toFile)
    rows.relations = struct('rows', struct('child_id', toFile, 'parent_id', datasetId), ...
        'spec', ndi.v2.writer.kindSpec('relation', struct('node', 'schema:isPartOf', 'name', 'isPartOf')));
end
if ~isempty(pairs)
    n = size(pairs, 1);
    tags = arrayfun(@(i) sprintf('s%d', i), (1:n)', 'UniformOutput', false);
    main = struct('name', 'main', 'columns', {{'@row', 'relatum_id'}}, ...
        'cells', {[tags, pairs(:, 1)]});
    second = struct('name', 'relatum_id', 'columns', {{'@row', '@index', 'relatum_id'}}, ...
        'cells', {[tags, num2cell(ones(n, 1)), pairs(:, 2)]});
    rows.undirected_relations = struct('rows', [main, second], ...
        'spec', ndi.v2.writer.kindSpec('undirected_relation', 'sameAs'));
end
report.write = [];
report.committed = false;
if isempty(fieldnames(rows))
    report.notes{end+1} = 'nothing to write: every session is filed and no sameAs is new';
    return;
end
report.write = ndi.v2.batch(where, rows, 'Preview', options.Preview, ...
    'Reason', options.Reason, 'By', options.By, 'Call', 'ndi.v2.fileSessions');
report.committed = isfield(report.write, 'committed') && logical(report.write.committed);
end

% -----------------------------------------------------------------------------
function id = resolveOne(dbs, x, ok, what)
% the one entity document of DBS whose id, or else whose local_identifier,
% is X and for which OK(props, id) holds
arguments
    dbs cell
    x (1,:) char
    ok function_handle
    what (1,:) char
end
for k = 1:numel(dbs)
    if dbs{k}.has(x)
        p = dbs{k}.get(x).toStruct();
        if ok(p, x)
            id = x;
            return;
        end
        error('ndi:v2:fileSessions:notA', '%s is not a %s entity.', x, what);
    end
end
q = and(did2.query('', 'isa', 'entity'), did2.query('local_identifier', 'exact_string', x));
found = {};
for k = 1:numel(dbs)
    docs = dbs{k}.search(q);
    for m = 1:numel(docs)
        p = docs{m}.toStruct();
        i = char(did2.document.idOf(p));
        if ~any(strcmp(found, i)) && ok(p, i)
            found{end+1} = i; %#ok<AGROW>
        end
    end
end
if isscalar(found)
    id = found{1};
    return;
end
if isempty(found) && strcmp(what, 'dataset')
    error('ndi:v2:fileSessions:noDataset', ['No dataset entity has id or local_identifier ' ...
        '%s. The writer never creates a dataset: write its Data Set entity first.'], x);
end
error('ndi:v2:fileSessions:notOne', '%d %s entities have id or local_identifier %s; name one by its id.', ...
    numel(found), what, x);
end

function tf = isSession(p)
% a session entity
tf = strcmp(ndi.v2.kindOf(p), 'session');
end

function E = allEntities(dbs, ctx)
% every entity document of DBS once: ids, props, sessions (the sessions the
% index lists it in, less itself)
E = struct('ids', {{}}, 'props', {{}}, 'sessions', {{}});
q = did2.query('', 'isa', 'entity');
for k = 1:numel(dbs)
    docs = dbs{k}.search(q);
    for m = 1:numel(docs)
        p = docs{m}.toStruct();
        id = char(did2.document.idOf(p));
        if any(strcmp(E.ids, id)), continue; end
        s = ctx.sessionsOf(id);
        if isempty(s)
            s = {};
        else
            s = cellstr(s);
        end
        s = reshape(s(~cellfun(@isempty, s) & ~strcmp(s, id)), 1, []);
        E.ids{end+1} = id;
        E.props{end+1} = p;
        E.sessions{end+1} = s;
    end
end
end

function l = localOf(E, id)
l = '';
at = find(strcmp(E.ids, id), 1);
if ~isempty(at) && isfield(E.props{at}, 'local_identifier')
    l = char(E.props{at}.local_identifier);
end
end

function docs = searchStores(dbs, q, allowed)
% the documents of DBS matching the ndi.query Q, each once; with ALLOWED (a
% cellstr), an entity document is kept only when its id is in it
q2 = ndi.database.implementations.database.did2sqlite.toDid2Query(q);
docs = {};
seen = {};
for k = 1:numel(dbs)
    found = dbs{k}.search(q2);
    for m = 1:numel(found)
        p = found{m}.toStruct();
        id = char(did2.document.idOf(p));
        if any(strcmp(seen, id)), continue; end
        if iscell(allowed) && ~any(strcmp(allowed, id)) && any(strcmp(ndi.v2.classChain(p), 'entity'))
            continue;
        end
        seen{end+1} = id; %#ok<AGROW>
        docs{end+1} = found{m}; %#ok<AGROW>
    end
end
end

function k = pairKey(a, b)
% one key for the unordered pair a, b
ab = sort({char(a), char(b)});
k = [ab{1} '|' ab{2}];
end

function keys = pairKeys(T)
keys = cell(height(T), 1);
for k = 1:height(T)
    keys{k} = pairKey(T.incoming_id(k), T.existing_id(k));
end
end

function T = onePerPair(T)
% the first row of each unordered pair
[~, first] = unique(pairKeys(T), 'stable');
T = T(sort(first), :);
end

function P = confirmedPairs(c)
% the confirmed pairs as an N x 2 cellstr
if isempty(c)
    P = cell(0, 2);
elseif istable(c) || isstruct(c)
    if istable(c)
        a = c.incoming_id; b = c.existing_id;
    else
        a = {c.incoming_id}; b = {c.existing_id};
    end
    P = [cellstr(a(:)), cellstr(b(:))];
elseif iscell(c) && size(c, 2) == 2
    P = cellfun(@char, c, 'UniformOutput', false);
else
    error('ndi:v2:fileSessions:badConfirm', ['''Confirm'' takes an N x 2 cell of entity ids, ' ...
        'or a table or struct array with incoming_id and existing_id.']);
end
end
