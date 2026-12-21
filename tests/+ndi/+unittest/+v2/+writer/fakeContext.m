function [ctx, store] = fakeContext(store, staged)
%FAKECONTEXT An in-memory stand-in for the database and schema ndi.v2.writer.plan reads.
%
%   [CTX, STORE] = ndi.unittest.v2.writer.fakeContext() returns a CTX with
%   every handle ndi.v2.writer.plan reads, over STORE, a containers.Map
%   (a handle) from id to body; ndi.unittest.v2.writer.fakeApply writes a
%   plan's WRITES into it as a commit would. It is plain code, so the plan's
%   stages are tested without a database (and the same cases port to
%   NDI-python). The term registry is a handful of terms; unit factors are
%   gram 1 and milligram 0.001. Person (NCIT:C25190) is the one dataset-level
%   kind (ctx.sessionLess). A session's members are the entities a
%   stored placing relation (participates in, or part of) names as child
%   with the session as parent. STAGED (optional) is the database's
%   staged-term list ctx.stagedTerms returns (a struct array: label,
%   definition); ctx.similar ranks the registry's terms with
%   ndi.v2.writer.similarTerms, "body mass" being a synonym of Body Weight.
%
%   See also ndi.v2.writer.plan, ndi.unittest.v2.writer.fakeApply.

if nargin < 1 || isempty(store)
    store = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
if nargin < 2 || isempty(staged)
    staged = struct('label', {}, 'definition', {});
end
reg = {'NCIT:C81328', 'Body Weight'; 'om:gram', 'gram'; 'om:milligram', 'milligram'; ...
    'NCBITaxon:10090', 'Mus musculus'; 'NCBITaxon:1', 'species'; 'ZECO:0000114', 'fasting'; ...
    'RO:0002350', 'member of'; 'RO:0000056', 'participates in'; 'BFO:0000050', 'part of'; ...
    'EMPTY:0000593', 'alternative for'; 'EDAM:format_3591', 'TIFF'};
ctx = struct();
ctx.scopeId = 'aaaaaaaaaaaaaaaa_dataset000000001';
ctx.findLocal = @(local, sid) findLocal(store, local, sid);
ctx.get = @(id) getBody(store, id);
ctx.currentVersion = @(id) versionOf(store(id));
ctx.candidates = @(kind, id) candidates(store, kind, id);
ctx.dependents = @(id) dependents(store, id);
ctx.terms = @(t) terms(reg, t);
ctx.stagedTerms = @() staged;
regTerms = struct('node', reg(:, 1)', 'name', reg(:, 2)', 'synonyms', {{}});
regTerms(strcmp({regTerms.name}, 'Body Weight')).synonyms = {'body mass'};
ctx.similar = @(label) ndi.v2.writer.similarTerms(label, regTerms);
ctx.unitFactor = @(t) unitFactor(t);
ctx.build = @(spec, fields, edges, id, ts, body, varargin) build(spec, fields, edges, id, ts, body);
ctx.placing = {'RO:0000056', 'BFO:0000050'};
ctx.sessionLess = {'NCIT:C25190'};
ctx.fileUid = @(f) ['f' repmat('0', 1, 15) '_' repmat('0', 1, 16)];
ctx.now = '2026-12-21T10:00:00.000Z';
ctx.by = 'tester';
end

function out = findLocal(store, local, sid)
out = struct('id', {});
% dataset-keyed: organisms, sessions, epochs and the dataset-level kinds
% (here Person) ([dataset-level entities are keyed by dataset])
ds = {'COB:0000022', 'NCIT:C67447', 'EMPTY:0000383', 'NCIT:C25190'};
ks = keys(store);
for k = 1:numel(ks)
    b = store(ks{k});
    if ~strcmp(b.document_class.class_name, 'entity') || ~isfield(b, 'local_identifier') ...
            || ~strcmp(b.local_identifier, local)
        continue;
    end
    isDs = any(strcmp(b.entity_type.node, ds));
    if isempty(sid)
        keep = isDs;
    else
        keep = ~isDs && any(strcmp(sessionsOf(store, ks{k}), sid));
    end
    if keep
        out(end+1).id = ks{k}; %#ok<AGROW>
    end
end
end

function s = sessionsOf(store, id)
s = {};
ks = keys(store);
for k = 1:numel(ks)
    b = store(ks{k});
    if strcmp(b.document_class.class_name, 'directed_relation') && ...
            any(strcmp(b.relation.node, {'RO:0000056', 'BFO:0000050'})) && ...
            strcmp(edge(b, 'child_id'), id)
        s{end+1} = edge(b, 'parent_id'); %#ok<AGROW>
    end
end
end

function id = edge(b, name)
id = '';
for k = 1:numel(b.depends_on)
    if strcmp(b.depends_on(k).name, name)
        id = b.depends_on(k).document_id;
        return;
    end
end
end

function b = getBody(store, id)
b = [];
if isKey(store, id)
    b = store(id);
end
end

function v = versionOf(b)
v = 1;
if isfield(b, 'version')
    v = b.version;
end
end

function c = candidates(store, kind, id)
c = {};
name = 'entity_id';
if strcmp(kind, 'relation')
    name = 'child_id';
end
ks = keys(store);
for k = 1:numel(ks)
    b = store(ks{k});
    if strcmp(edge(b, name), id) && ~isempty(id)
        c{end+1} = b; %#ok<AGROW>
    end
end
end

function d = dependents(store, id)
d = {};
ks = keys(store);
for k = 1:numel(ks)
    b = store(ks{k});
    if isfield(b, 'retracted') && b.retracted
        continue;
    end
    if ~isempty(b.depends_on) && any(strcmp({b.depends_on.document_id}, id))
        d{end+1} = ks{k}; %#ok<AGROW>
    end
end
end

function [ok, t, why] = terms(reg, t)
ok = false;
why = 'not in the term registry';
node = strtrim(t.node);
name = strtrim(t.name);
if ~isempty(node)
    at = find(strcmp(reg(:, 1), node), 1);
    if isempty(at)
        why = sprintf('node %s is not in the term registry', node);
        return;
    end
    if ~isempty(name) && ~strcmp(name, reg{at, 2})
        why = sprintf('node %s is registered as "%s", not "%s"', node, reg{at, 2}, name);
        return;
    end
else
    at = find(strcmp(reg(:, 2), name), 1);
    if isempty(at)
        why = sprintf('"%s" is not in the term registry', name);
        return;
    end
end
t = struct('node', reg{at, 1}, 'name', reg{at, 2});
ok = true;
end

function [f, ok] = unitFactor(t)
f = NaN;
ok = true;
switch t.node
    case 'om:gram'
        f = 1;
    case 'om:milligram'
        f = 0.001;
    otherwise
        ok = false;
end
end

function [doc, code, msg] = build(spec, fields, edges, id, ts, body)
code = '';
msg = '';
if ~isempty(body)
    doc = struct('document_class', struct('class_name', 'opaque_body', ...
        'superclasses', struct('class_name', {'data_body', 'data', 'document'})), ...
        'depends_on', struct('name', 'owner_id', 'document_id', body.owner), ...
        'id', id, 'document_creation_timestamp', ts, 'format', struct('node', '', 'name', body.format), ...
        'files', struct('file_list', {{'body_data_0'}}, 'file_info', struct('name', 'body_data_0', ...
        'locations', struct('uid', body.uid, 'location', body.file, 'ingest', 1, 'delete_original', 0, ...
        'location_type', 'file', 'parameters', ''))));
    return;
end
sup = spec.chain(~strcmp(spec.chain, spec.className));
doc = struct('document_class', struct('class_name', spec.className, ...
    'superclasses', struct('class_name', sup)));
deps = struct('name', {}, 'document_id', {});
for k = 1:size(edges, 1)
    deps(end+1) = struct('name', edges{k, 1}, 'document_id', edges{k, 2}); %#ok<AGROW>
end
doc.depends_on = deps;
doc.id = id;
doc.document_creation_timestamp = ts;
names = fieldnames(fields);
for k = 1:numel(names)
    doc.(names{k}) = fields.(names{k});
end
if strcmp(spec.kind, 'statement') && ~isfield(doc, 'variable')
    doc = [];
    code = 'invalid';
    msg = 'A statement requires `variable` (did2:build:missingField).';
end
end
