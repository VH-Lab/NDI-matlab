function [ctx, db] = context(where)
%CONTEXT What ndi.v2.writer.plan needs from the database and schema, for WHERE.
%
%   [CTX, DB] = ndi.v2.writer.context(WHERE) opens the v2 database WHERE
%   names and returns the struct of handles ndi.v2.writer.plan reads (its
%   help lists them) and the did2.database.sqlitedb. WHERE is only where to
%   write ([v2 writer design], Jess Haley, 2026-12-18): an ndi.dataset, an
%   ndi.session with a v2 database, or a did2.database.sqlitedb. It places
%   nothing: membership comes from relations and time (T21).
%
%   CTX.scopeId, the scope of dataset-keyed entities (organisms, sessions,
%   epochs), is the dataset's id, the session's id for a session alone, or
%   the database file's name for a bare database.
%
%   STAGED TERMS (did-schema docs/plans/did_v2_writer_spec.md section 10):
%   CTX.stagedTerms() reads the database's staged-term list
%   (did2.database.sqlitedb.stagedTerms; empty when the database predates
%   it); CTX.similar(LABEL) the registered terms like LABEL
%   (ndi.v2.writer.similarTerms); CTX.build's seventh argument is the
%   labels the call stages, which did2.build then accepts as {node: "",
%   name: <label>} while TermRegistry stays the check for every other term.
%
%   See also ndi.v2.writer.plan, ndi.v2.writer.run.

[db, scopeId] = openDb(where);
c = did2.schema.cache.shared();
ix = did2.schema.termIndex();
factors = unitFactors(c);
c0 = did2.database.sessionLessKinds(c.schemaPath);
% dataset-keyed: organisms, sessions, epochs, and the dataset-level kinds
% ([dataset-level entities are keyed by dataset], Jess Haley, 2026-12-21)
datasetTypes = [{'COB:0000022', 'NCIT:C67447', 'EMPTY:0000383'}, reshape(c0.type_nodes, 1, [])];
ctx = struct();
ctx.scopeId = scopeId;
ctx.findLocal = @(local, sid) findLocal(db, local, sid, datasetTypes);
ctx.get = @(id) getBody(db, id);
ctx.currentVersion = @(id) db.currentVersion(id);
ctx.candidates = @(kind, id) candidates(db, kind, id);
ctx.dependents = @(id) db.searchIds(did2.query('', 'depends_on', '*', id));
ctx.terms = @(t) termCheck(ix, t);
ctx.stagedTerms = @() storedStaged(db);
regTerms = registryTerms(c);
ctx.similar = @(label) ndi.v2.writer.similarTerms(label, regTerms);
ctx.unitFactor = @(t) unitFactor(factors, t);
ctx.build = @(spec, fields, edges, id, ts, body, varargin) build(spec, fields, edges, id, ts, body, varargin{:});
ctx.placing = placingNodes(c);
ctx.sessionLess = c0.type_nodes;
ctx.fileUid = @(f) fileUid(f);
ctx.now = char(datetime('now', 'TimeZone', 'UTC', 'Format', 'yyyy-MM-dd''T''HH:mm:ss.SSS''Z'''));
ctx.by = '';
end

% ---------------------------------------------------------------------------

function [db, scopeId] = openDb(where)
if isa(where, 'did2.database.sqlitedb')
    db = where;
    [~, scopeId] = fileparts(db.filename);
elseif isa(where, 'ndi.dataset') || isa(where, 'ndi.session')
    db = where.v2WriterDb();
    scopeId = char(where.id());
else
    error('ndi:v2:writer:badWhere', ...
        'WHERE must be an ndi.dataset, an ndi.session or a did2.database.sqlitedb; it is a %s.', class(where));
end
end

function out = findLocal(db, local, sid, datasetTypes)
q = and(did2.query('', 'isa', 'entity'), did2.query('local_identifier', 'exact_string', local));
docs = db.search(q, 'IncludeRetracted', true);
out = struct('id', {});
for k = 1:numel(docs)
    s = docs{k}.toStruct();
    id = did2.document.idOf(s);
    node = '';
    if isfield(s, 'entity_type') && isstruct(s.entity_type)
        node = char(s.entity_type.node);
    end
    if isempty(sid)
        keep = any(strcmp(node, datasetTypes));
    else
        keep = ~any(strcmp(node, datasetTypes)) && any(strcmp(db.sessionsOf(id), sid));
    end
    if keep
        out(end+1).id = id; %#ok<AGROW>
    end
end
end

function b = getBody(db, id)
b = [];
if db.has(id)
    b = db.get(id).toStruct();
end
end

function c = candidates(db, kind, id)
c = {};
if isempty(id)
    return;
end
switch kind
    case 'statement'
        edge = 'entity_id';
    case 'relation'
        edge = 'child_id';
end
docs = db.search(did2.query('', 'depends_on', edge, id), 'IncludeRetracted', true);
c = cellfun(@(d) d.toStruct(), docs, 'UniformOutput', false);
end

function [ok, t, why] = termCheck(ix, t)
ok = false;
why = '';
if ~ix.present
    % a schema with no registry registers nothing; the builder's TermRegistry
    % strict mode is the check then
    ok = true;
    return;
end
node = strtrim(char(t.node));
name = strtrim(char(t.name));
if isempty(node) && ~isempty(name)
    k = did2.schema.termNameKey(name);
    if isKey(ix.byName, k)
        e = ix.byName(k);
        t = struct('node', char(e.node), 'name', char(e.name));
    end
elseif ~isempty(node) && isempty(name)
    k = did2.schema.curieKey(node);
    if isKey(ix.byNode, k)
        t = struct('node', node, 'name', char(ix.byNode(k).name));
    end
end
[ok, why] = did2.schema.termRegistered(t, ix);
end

function m = unitFactors(c)
m = containers.Map('KeyType', 'char', 'ValueType', 'double');
reg = c.termRegistry;
if ~isstruct(reg) || ~isfield(reg, 'terms')
    return;
end
terms = reg.terms;
if iscell(terms)
    terms = terms(cellfun(@isstruct, terms));
else
    terms = num2cell(terms);
end
for k = 1:numel(terms)
    t = terms{k};
    if isfield(t, 'factor') && isnumeric(t.factor) && isscalar(t.factor) && ~isempty(t.node)
        m(char(t.node)) = double(t.factor);
        m(['name:' char(t.name)]) = double(t.factor);
    end
end
end

function [f, ok] = unitFactor(m, t)
f = NaN;
ok = false;
if isstruct(t) && isfield(t, 'node') && isKey(m, char(t.node))
    f = m(char(t.node));
    ok = true;
elseif isstruct(t) && isfield(t, 'name') && isKey(m, ['name:' char(t.name)])
    f = m(['name:' char(t.name)]);
    ok = true;
end
end

function [doc, code, msg] = build(spec, fields, edges, id, ts, body, staged)
% STAGED: the labels the call stages. did2.build's TermRegistry check stays
% on for every other term: while it builds, unregistered terms are collected
% instead of thrown, and any that is not a staged label ({node: "", name:
% <label>}) refuses the row as the armed check would have
if nargin < 7
    staged = {};
end
if ~isempty(staged) && isempty(body)
    [doc, code, msg] = buildStaged(spec, fields, edges, id, ts, staged);
    return;
end
[doc, code, msg] = buildPlain(spec, fields, edges, id, ts, body);
end

function [doc, code, msg] = buildStaged(spec, fields, edges, id, ts, staged)
armed = did2.schema.cache.strictMode('TermRegistry');
before = did2.build.unregisteredTerms();
prevCollect = did2.build.unregisteredTerms('-collect', true);
did2.schema.cache.strictMode('TermRegistry', false);
restore = onCleanup(@() restoreTermModes(armed, prevCollect, isempty(before)));
[doc, code, msg] = buildPlain(spec, fields, edges, id, ts, []);
after = did2.build.unregisteredTerms();
clear restore
if ~isempty(code) || ~armed
    return;
end
for k = 1:numel(after)
    a = after(k);
    was = before(strcmp({before.name}, a.name) & strcmp({before.node}, a.node) & ...
        strcmp({before.field}, a.field));
    if ~isempty(was) && was(1).count >= a.count
        continue;   % recorded before this build
    end
    if isempty(strtrim(char(a.node))) && any(strcmp(staged, strtrim(char(a.name))))
        continue;   % a staged label
    end
    doc = [];
    code = 'invalid';
    msg = sprintf(['"%s": %s. Register it in DID-schema''s term registry first, or stage it ' ...
        '(did2:build:unregisteredTerm).'], a.field, a.reason);
    return;
end
end

function restoreTermModes(armed, prevCollect, wasEmpty)
did2.schema.cache.strictMode('TermRegistry', armed);
did2.build.unregisteredTerms('-collect', prevCollect);
if wasEmpty && ~prevCollect
    % nothing was collected before: leave nothing behind
    did2.build.unregisteredTerms('-reset');
end
end

function [doc, code, msg] = buildPlain(spec, fields, edges, id, ts, body)
doc = [];
code = '';
msg = '';
try
    if ~isempty(body)
        fmt = body.format;
        doc = did2.build.opaqueBody(body.owner, fmt, 'Id', id, 'CreationTimestamp', ts);
        doc = ndi.setup.V2.attachFile(doc, 'body_data_0', body.file);
        doc.files.file_info(1).locations(1).uid = body.uid;
        return;
    end
    args = {'Id', id, 'CreationTimestamp', ts};
    if ~isempty(spec.valueKind)
        args = [args, {'ValueKind', spec.valueKind}];
    end
    if ~isempty(edges)
        if all(cellfun(@isempty, edges(:, 3)))
            args = [args, {'Edges', edges(:, 1:2)}];
        else
            args = [args, {'Edges', edges}];
        end
    end
    doc = did2.build.document(spec.className, fields, args{:});
catch err
    doc = [];
    code = 'invalid';
    msg = sprintf('%s (%s)', err.message, err.identifier);
end
end

function out = storedStaged(db)
out = struct('label', {}, 'definition', {});
if ismember('stagedTerms', methods(db))
    out = db.stagedTerms().terms;
end
end

function out = registryTerms(c)
% the registered terms as plain records (node, name, synonyms), for
% ndi.v2.writer.similarTerms
out = struct('node', {}, 'name', {}, 'synonyms', {});
reg = c.termRegistry;
if ~isstruct(reg) || ~isfield(reg, 'terms')
    return;
end
terms = reg.terms;
if iscell(terms)
    terms = terms(cellfun(@isstruct, terms));
else
    terms = num2cell(terms);
end
for k = 1:numel(terms)
    t = terms{k};
    syn = {};
    if isfield(t, 'synonyms') && ~isempty(t.synonyms)
        syn = cellstr(t.synonyms);
    end
    out(end+1) = struct('node', char(t.node), 'name', char(t.name), 'synonyms', {reshape(syn, 1, [])}); %#ok<AGROW>
end
end

function nodes = placingNodes(c)
% participates in places a subject or rig; a row whose
% places_child_in_parent_sessions says yes places its child
nodes = {'RO:0000056'};
reg = c.bindingRegistry;
if ~isstruct(reg) || ~isfield(reg, 'relation_bindings')
    return;
end
rows = reg.relation_bindings;
if ~iscell(rows)
    rows = num2cell(rows);
end
for k = 1:numel(rows)
    r = rows{k};
    if isfield(r, 'places_child_in_parent_sessions') && ~isempty(r.places_child_in_parent_sessions) ...
            && logical(r.places_child_in_parent_sessions)
        nodes{end+1} = char(r.relation.node); %#ok<AGROW>
    end
end
nodes = unique(nodes, 'stable');
end

function uid = fileUid(f)
% an attached file's uid is derived from its bytes, so a re-run with the
% same file stores the same uid and reads as unchanged
h = ndi.v2.writer.sha256hex(f, true);
uid = [h(1:16) '_' h(17:32)];
end
