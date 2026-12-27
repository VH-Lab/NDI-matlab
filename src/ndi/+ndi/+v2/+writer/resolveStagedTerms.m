function report = resolveStagedTerms(where, map, varargin)
%RESOLVESTAGEDTERMS Write again, with its node, every document that holds a staged term now registered.
%
%   REPORT = ndi.v2.writer.resolveStagedTerms(WHERE, MAP, 'Name', value, ...)
%   takes MAP, staged label to registered node, and writes a new version of
%   each current, not retracted document of WHERE's v2 database that holds
%   one of the labels as a staged term ({node: "", name: <label>}), with the
%   term replaced by the registered one ({node, name} as the term registry
%   holds it), in ONE transaction (did2.database.sqlitedb.commitBatch): all
%   of it, or nothing. Each new version's reason is "staged term <label>
%   registered as <node>" (did-schema docs/plans/did_v2_writer_spec.md
%   section 10, a builder's choice the spec records). The database's
%   staged-term list marks each listed label resolved, in the same
%   transaction, and the commit log records the write ([every write records
%   its provenance], Jess Haley, 2026-12-21).
%
%   MAP: a struct array or table with `label` and `node`, or a
%   containers.Map from label to node.
%
%   Options:
%     'By'       the author of the new versions (and the commit);
%                default: the Writer.By setting (ndi.preferences)
%     'Preview'  true: plan only, write nothing
%
%   Refused (nothing is written), each with its label, a code and a
%   sentence:
%     'not staged'       no current document holds the label as a staged
%                        term and it is not open on the staged-term list
%     'not in registry'  the node is not in the term registry the writer's
%                        schema has loaded (register it first)
%     'missing node'     the map gives the label no node
%
%   REPORT (data), denominators first:
%     labels     how many labels MAP gives
%     documents  how many documents get a new version
%     per_term   one per label: label, node, name (as registered),
%                documents (ids), listed (on the staged-term list)
%     refusals   label, code, sentence
%     committed  true only when the transaction committed
%     commit_id  the commit log row ('' when none)
%     database   commitBatch's own report, when it ran
%
%   Builder's choices: a document holding two labels of MAP gets ONE new
%   version, its reason the reasons joined with '; '; a label in use but not
%   on the staged-term list (a document no writer call staged) is resolved
%   in its documents all the same; a listed label no document holds any
%   more is marked resolved with no document written.
%
%   See also ndi.v2.resolveStagedTerms, ndi.v2.writer.suggestTerms.

p = inputParser;
p.addParameter('By', '');
p.addParameter('Preview', false);
p.parse(varargin{:});
o = p.Results;
pairs = mapPairs(map);
[ctx, db] = ndi.v2.writer.context(where);
if isempty(strtrim(char(o.By)))
    o.By = ctx.by;   % the Writer.By setting ([the writer's name is a setting])
end
if ~ismember('stagedTerms', methods(db))
    error('ndi:v2:writer:noStagedTermList', ...
        'This database keeps no staged-term list (DID-matlab without did2.database.sqlitedb.stagedTerms).');
end
list = db.stagedTerms();
use = db.stagedTermsInUse();
report = struct('labels', numel(pairs), 'documents', 0, ...
    'per_term', struct('label', {}, 'node', {}, 'name', {}, 'documents', {}, 'listed', {}), ...
    'refusals', struct('label', {}, 'code', {}, 'sentence', {}), ...
    'committed', false, 'commit_id', '', 'database', []);
edits = struct('id', {}, 'path', {}, 'term', {}, 'reason', {});
resolved = struct('label', {}, 'node', {});
for k = 1:numel(pairs)
    label = pairs(k).label;
    node = pairs(k).node;
    at = find(strcmp({list.terms.label}, label), 1);
    listed = ~isempty(at) && isempty(list.terms(at).resolved_node);
    here = strcmp({use.uses.name}, label);
    if isempty(node)
        report.refusals(end+1) = struct('label', label, 'code', 'missing node', ...
            'sentence', sprintf('"%s" is given no node.', label));
        continue;
    end
    if ~any(here) && ~listed
        report.refusals(end+1) = struct('label', label, 'code', 'not staged', ...
            'sentence', sprintf(['No current document holds "%s" as a staged term, and it is not ' ...
                                 'open on this database''s staged-term list.'], label));
        continue;
    end
    [ok, t, why] = ctx.terms(struct('node', node, 'name', ''));
    if ~ok || isempty(t.node)
        if isempty(why)
            why = sprintf('node %s is not in the term registry', node);
        end
        report.refusals(end+1) = struct('label', label, 'code', 'not in registry', ...
            'sentence', sprintf('"%s": %s. Register the term first.', label, why));
        continue;
    end
    term = struct('node', char(t.node), 'name', char(t.name));
    u = use.uses(here);
    reason = sprintf('staged term %s registered as %s', label, term.node);
    for m = 1:numel(u)
        edits(end+1) = struct('id', u(m).id, 'path', u(m).path, 'term', term, 'reason', reason); %#ok<AGROW>
    end
    report.per_term(end+1) = struct('label', label, 'node', term.node, 'name', term.name, ...
        'documents', {unique({u.id}, 'stable')}, 'listed', ~isempty(at));
    if ~isempty(at)
        resolved(end+1) = struct('label', label, 'node', term.node); %#ok<AGROW>
    end
end
ids = unique({edits.id}, 'stable');
report.documents = numel(ids);
if ~isempty(report.refusals) || logical(o.Preview)
    return;
end
ups = struct('doc', {}, 'BasedOn', {}, 'Reason', {}, 'By', {});
for k = 1:numel(ids)
    mine = edits(strcmp({edits.id}, ids{k}));
    body = ctx.get(ids{k});
    for m = 1:numel(mine)
        body = setAtJsonPath(body, mine(m).path, mine(m).term);
    end
    ups(end+1) = struct('doc', did2.document(body), 'BasedOn', ctx.currentVersion(ids{k}), ...
        'Reason', strjoin(unique({mine.reason}, 'stable'), '; '), 'By', char(o.By)); %#ok<AGROW>
end
prov = struct('by', char(o.By), 'software', 'NDI-matlab', 'software_version', ndiVersion(), ...
    'call', 'ndi.v2.resolveStagedTerms');
r = db.commitBatch({}, ups, [], 'Provenance', prov, 'ResolvedTerms', resolved);
report.database = r;
report.committed = r.committed;
report.commit_id = r.commit_id;
for k = 1:numel(r.refusals)
    report.refusals(end+1) = struct('label', r.refusals(k).id, 'code', r.refusals(k).code, ...
        'sentence', r.refusals(k).message);
end
end

% ---------------------------------------------------------------------------

function pairs = mapPairs(map)
pairs = struct('label', {}, 'node', {});
if isa(map, 'containers.Map')
    ks = keys(map);
    for k = 1:numel(ks)
        pairs(end+1) = struct('label', strtrim(char(ks{k})), 'node', strtrim(char(map(ks{k})))); %#ok<AGROW>
    end
    return;
end
if isa(map, 'table')
    map = table2struct(map);
end
if ~isstruct(map) || ~isfield(map, 'label') || ~isfield(map, 'node')
    error('ndi:v2:writer:badMap', 'MAP must be a struct array or table with label and node, or a containers.Map.');
end
for k = 1:numel(map)
    pairs(end+1) = struct('label', strtrim(char(map(k).label)), 'node', strtrim(char(map(k).node))); %#ok<AGROW>
end
end

function s = setAtJsonPath(s, path, v)
% the value at a JSON path as SQLite's json_tree writes it ('$.a[0].b')
toks = regexp(char(path), '\.([A-Za-z_]\w*)|\[(\d+)\]', 'tokens');
s = setAt(s, toks, v);
end

function s = setAt(s, toks, v)
if isempty(toks)
    s = v;
    return;
end
t = toks{1};
if ~isempty(t{1}) && isempty(regexp(t{1}, '^\d+$', 'once'))
    s.(t{1}) = setAt(s.(t{1}), toks(2:end), v);
    return;
end
n = str2double(t{end}) + 1;
if iscell(s)
    s{n} = setAt(s{n}, toks(2:end), v);
elseif isstruct(s)
    s(n) = setAt(s(n), toks(2:end), v);
else
    error('ndi:v2:writer:badPath', 'No array at a step of %s.', strjoin(cellfun(@(x) x{end}, toks, 'UniformOutput', false), '/'));
end
end

function v = ndiVersion()
v = '';
try
    v = char(ndi.version());
catch
end
end
