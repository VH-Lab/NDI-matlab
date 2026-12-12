function L = linkedElements(S)
%LINKEDELEMENTS The session's elements, recognised by their links.
%
%   L = ndi.vintage.linkedElements(SESSION) finds every entity of SESSION
%   that no "ndi element class" assertion is about (while that assertion is
%   written it decides: Decided by Jess Haley, 2026-11-10 [assertion wins
%   while written]; ndi.vintage.elementAssertionIds) and that is an element
%   because data can be read through it, by its links and not by a label (Decided by Jess Haley, 2026-11-10 [element recognised by its
%   links], did-schema docs/plans/did_v2_go_forward_class_audit.md):
%
%     probe     a `device` entity that any statement names as its
%               `instrument_id` -- an interaction of any direction (a
%               recording or other observation, a manipulation, a
%               calculation), whether or not its time is on an epoch -- or
%               the child of a wiring relation (a directed_relation
%               `connected to`, RO:0002170). Decided by Jess Haley,
%               2026-11-30 [any instrument is a link]: one rule for all
%               statements, with no epoch condition (it replaces the epoch
%               condition of [instrument of an epoch interaction is a
%               link], 2026-11-26, and the separate recording-observation
%               rule); or a device that a document carried whole as v1
%               (stamped 'did_v1') names by any of its v1 edges, as a
%               carried v1 stimulus_presentation names its stimulator by
%               `stimulus_element_id` (Decided by Jess Haley, 2026-11-30
%               [a carried v1 document naming a device is a link]:
%               carrying a document as v1 loses nothing, its device's
%               element included)
%     unit      a `cell` or `Group` entity that is the child of a
%               `derived_from` relation whose parent is such a probe
%     ensemble  a unit of type `Group` that `member_of` relations point into
%               (Decided by Jess Haley, 2026-11-10 [ensemble has members]: a
%               Group with members is an ensemble, v1 ndi.element.ensemble,
%               type `ensemble`; one with none is one multi-unit, v1
%               ndi.neuron, type `spikes`)
%
%   A device that no statement names as its instrument, no wiring relation
%   names and no carried v1 document names is not a probe: a device an import wrote with no
%   statement made with it (the Haley import's instruments before their
%   recordings are written, a plate reader, ...) is still a device, not an
%   element ([unlinked device is not an element], 2026-11-11, for a device
%   named by nothing). The same rule holds for migrated and new v2 data.
%
%   L is a struct:
%     ids       cellstr, the elements: the probes in the order their links
%               were found, then the units in the order of their relations
%     kind      containers.Map, id -> 'probe' | 'unit' | 'ensemble'
%     evidence  containers.Map, id -> cellstr of the ids of the documents
%               that make it an element (for the derived index's
%               dependencies, ndi.vintage.prefetchElementFields)
%
%   The searches read edges and text values only where the database can (no
%   document decoded): the device, cell and Group entities, then, limited to
%   the ones with no class assertion by their edges (one SQL IN each), the
%   interactions' instrument edges and each relation (`connected to`,
%   `derived_from`, `member_of`), then, for the devices still unlinked
%   only, the carried v1 documents naming them (so a corpus whose devices
%   are all linked already reads no v1 document here). Inside a call's scope (ndi.vintage.elementFieldsScope) the answer
%   is kept and every later question in the call is answered from it
%   (Jess Haley, 2026-11-06: "Speed can't be slower than v1").
%
%   See also ndi.vintage.elementLinkKind, ndi.vintage.isEtaElement,
%   ndi.vintage.elementSubjectIds, ndi.vintage.elementClassOfKind.

key = '';
if ndi.vintage.elementFieldsScope('isopen')
    try
        key = ['L|' char(S.id())];
    catch
        key = '';
    end
    if ~isempty(key)
        [L, hit] = ndi.vintage.elementFieldsScope('get', key);
        if hit
            return;
        end
    end
end

L = struct('ids', {{}}, ...
    'kind', containers.Map('KeyType', 'char', 'ValueType', 'char'), ...
    'evidence', containers.Map('KeyType', 'char', 'ValueType', 'any'));

% ---- the candidates: device, cell and Group entities with no class assertion
% While the "ndi element class" assertion is written it decides (Decided by
% Jess Haley, 2026-11-10 [assertion wins while written]), so only the
% entities without one are asked about their links; the searches below are
% limited to them by their edges (one SQL IN each), not run over every
% observation and relation of the session.
asserted = ndi.vintage.elementAssertionIds(S);
[typed, typeOf] = typedEntities(S);
free = typed(~ismember(typed, asserted));
devices = free(strcmp(values(typeOf, free), 'device'));
cellsGroups = free(ismember(values(typeOf, free), {'cell', 'group'}));

probes = {};
probeEvidence = containers.Map('KeyType', 'char', 'ValueType', 'any');
if ~isempty(devices)
    probeEvidence = probeLinks(S, devices);
    probes = devices(isKey(probeEvidence, devices));
    for k = 1:numel(probes)
        L.kind(probes{k}) = 'probe';
        L.evidence(probes{k}) = unique(probeEvidence(probes{k}), 'stable');
    end
end

% ---- units: cell / Group children of derived_from onto a probe ----------
units = {};
if ~isempty(cellsGroups)
    derived = relationRows(S, 'derived_from', ...
        ndi.vintage.edgeIn('child_id', cellsGroups) | ndi.vintage.edgeIn('child', cellsGroups), ...
        {'child_id', 'child', 'parent_id', 'parent'});
    [childOf, parentOf, relIds] = relationEnds(derived);
    keep = ~cellfun(@isempty, childOf) & ~cellfun(@isempty, parentOf) & ismember(childOf, cellsGroups);
    % is each parent a probe by its links? (an asserted probe too: the rule
    % is about the parent's links)
    parents = unique(parentOf(keep), 'stable');
    parentDevices = {};
    if ~isempty(parents)
        [~, ptype] = typedEntities(S, parents);
        parentDevices = parents(strcmp(values(ptype, parents), 'device'));
    end
    parentEvidence = containers.Map('KeyType', 'char', 'ValueType', 'any');
    if ~isempty(parentDevices)
        parentEvidence = probeLinks(S, parentDevices);
    end
    onProbe = keep & cellfun(@(p) ~isempty(p) && isKey(parentEvidence, p), parentOf);
    ev = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for r = find(onProbe)
        c = childOf{r};
        if isKey(ev, c)
            ev(c) = [ev(c), relIds(r), parentOf(r)];
        else
            ev(c) = [relIds(r), parentOf(r)];
        end
    end
    units = unique(childOf(onProbe), 'stable');
    for k = 1:numel(units)
        L.kind(units{k}) = 'unit';
        L.evidence(units{k}) = unique(ev(units{k}), 'stable');
    end
    % ---- ensembles: Group units with members ----------------------------
    groups = units(strcmp(values(typeOf, units), 'group'));
    if ~isempty(groups)
        members = relationRows(S, 'member_of', ...
            ndi.vintage.edgeIn('parent_id', groups) | ndi.vintage.edgeIn('parent', groups), ...
            {'parent_id', 'parent'});
        into = groupDocs(containers.Map('KeyType', 'char', 'ValueType', 'any'), members);
        for k = 1:numel(groups)
            if isKey(into, groups{k})
                L.kind(groups{k}) = 'ensemble';
                L.evidence(groups{k}) = unique([L.evidence(groups{k}), ...
                    into(groups{k})], 'stable');
            end
        end
    end
end
L.ids = [probes, units];

if ~isempty(key)
    ndi.vintage.elementFieldsScope('put', key, L);
end
end

% ===================== helpers =============================================

function [childOf, parentOf, relIds] = relationEnds(rows)
% each relation's first child and first parent (child_id / parent_id, else
% the earlier child / parent), in the order the relations came; one pass
relIds = unique({rows.doc_id}, 'stable');
childOf = repmat({''}, 1, numel(relIds));
parentOf = repmat({''}, 1, numel(relIds));
if isempty(relIds)
    return;
end
pos = containers.Map(relIds, num2cell(1:numel(relIds)));
rank = containers.Map({'child_id', 'child', 'parent_id', 'parent'}, {1, 2, 1, 2});
cRank = inf(1, numel(relIds));
pRank = inf(1, numel(relIds));
for k = 1:numel(rows)
    i = pos(rows(k).doc_id);
    n = rows(k).name;
    if ~isKey(rank, n) || isempty(rows(k).document_id); continue; end
    r = rank(n);
    if startsWith(n, 'child')
        if r < cRank(i); childOf{i} = rows(k).document_id; cRank(i) = r; end
    elseif r < pRank(i)
        parentOf{i} = rows(k).document_id; pRank(i) = r;
    end
end
end

function rows = relationRows(S, handle, ends, names)
% the edges NAMES of the directed relations of term HANDLE matching ENDS (an
% edge query), as edgeRows(S, elementRelationQuery(HANDLE) & ENDS, NAMES)
% gives them, in its order. The relation term is read as two values of the
% relations ENDS finds (database_search_values), not searched: on a flat
% schema the term's path `relation.node` begins with the name of the class
% `relation`, so DID-matlab reads a term on it both as a field path and as
% a class-prefixed one ([class-prefixed reads through the switch window],
% Jess Haley, 2026-12-03) and rechecks every match by decoding it
% (did2.database.compileQuery classPrefixOf). Read as values, the path is a
% queryable field and nothing is decoded. NDI Dab run 48980032429 (profile):
% the `connected to` search decoded and rechecked 600 wiring relations, 1.0 s
% of a 3.3 s getelements; the elements read is held to v1's speed (Jess
% Haley, 2026-11-06: "Speed can't be slower than v1"). A relation matches as
% the search matched it: its node is one of the handle's nodes, or its name
% one of the handle's names (ndi.v2.vocabQuery).
q = ndi.query('', 'isa', 'directed_relation', '') & ends;
if ~ismethod(S, 'database_search_values') || ~ismethod(S, 'database_search_edges')
    rows = edgeRows(S, elementRelationQuery(handle) & ends, names);
    return;
end
vals = S.database_search_values(q, {ndi.v2.layoutPath('directed_relation', 'relation.node'), ...
    ndi.v2.layoutPath('directed_relation', 'relation.name')});
if ~isstruct(vals)
    rows = edgeRows(S, elementRelationQuery(handle) & ends, names);
    return;
end
[nodes, termNames] = handleTerms(handle);
keep = {};
for k = 1:numel(vals)
    node = vals(k).values{1};
    name = vals(k).values{2};
    if (ischar(node) && any(strcmp(node, nodes))) || (ischar(name) && any(strcmp(name, termNames)))
        keep{end+1} = char(vals(k).doc_id); %#ok<AGROW>
    end
end
rows = edgeRows(S, q, names);
if ~isempty(rows)
    rows = rows(ismember({rows.doc_id}, keep));
end
end

function [nodes, names] = handleTerms(handle)
% the nodes and names ndi.v2.vocabQuery('relation', HANDLE) searches for
V = ndi.v2.vocabNodes('relation');
h = char(handle);
if isKey(V.nameHandle, h)
    h = V.nameHandle(h);
end
names = {h};
nodes = {};
i = find(strcmp(V.handles, h), 1);
if ~isempty(i)
    nodes = cellstr(V.nodes{i});
    stored = V.storedName(h);
    if ~isempty(stored), names{end+1} = char(stored); end
    allNames = keys(V.nameHandle);
    for j = 1:numel(allNames)
        if strcmp(V.nameHandle(allNames{j}), h)
            names{end+1} = allNames{j}; %#ok<AGROW>
        end
    end
end
nodes = unique(nodes, 'stable');
names = unique(names, 'stable');
end

function m = groupDocs(m, rows)
% target id -> the ids of the documents whose edge names it, in row order;
% grouped at once and appended to M once per target, not once per row
% (8,320 rows in one migrated Dab getelements, NDI-matlab run 44602160692)
if isempty(rows)
    return;
end
targets = {rows.document_id};
docs = {rows.doc_id};
keep = ~cellfun(@isempty, targets);
targets = targets(keep);
docs = docs(keep);
if isempty(targets)
    return;
end
[u, ~, j] = unique(targets, 'stable');
[js, order] = sort(j(:)');   % stable: each target's rows stay in row order
counts = accumarray(js(:), 1)';
groups = mat2cell(docs(order), 1, counts);
for k = 1:numel(u)
    if isKey(m, u{k})
        m(u{k}) = [m(u{k}), groups{k}];
    else
        m(u{k}) = groups{k};
    end
end
end

function m = probeLinks(S, devices)
% device id -> the ids of the statements that name it as their instrument
% and of its wiring relations, for the DEVICES that have any; for a device
% with neither, the carried v1 documents that name it. Any
% interaction (observation, manipulation, calculation; `instrument_id` is
% declared on `interaction`), on an epoch or not: Decided by Jess Haley,
% 2026-11-30 [any instrument is a link]
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
obs = edgeRows(S, ndi.v2.isaQuery('interaction') & ndi.vintage.edgeIn('instrument_id', devices), ...
    {'instrument_id'});
wiring = relationRows(S, 'connected_to', ...
    ndi.vintage.edgeIn('child_id', devices) | ndi.vintage.edgeIn('child', devices), ...
    {'child_id', 'child'});
m = groupDocs(m, obs);
m = groupDocs(m, wiring);
% a document carried whole as v1 that names the device, by any v1 edge
% (Decided by Jess Haley, 2026-11-30 [a carried v1 document naming a device
% is a link]; for 20211116, the carried stimulus_presentations name
% `vhvis_spike2` by `stimulus_element_id`, and the carried
% stimulus_response_scalars by `stimulator_id`). Asked only about the
% devices no statement and no wiring names: the others are elements
% already, and a corpus with many carried v1 documents (B: 1,242 carried
% presentations) reads none of them here.
unlinked = devices(~isKey(m, devices));
if ~isempty(unlinked)
    carried = edgeRows(S, ndi.vintage.carriedV1Query() & ...
        ndi.vintage.edgeIn('*', unlinked), '*');
    carried = carried(~strcmp({carried.name}, 'session_id'));
    m = groupDocs(m, carried);
end
k = m.keys;
gone = k(~ismember(k, devices));
if ~isempty(gone)
    remove(m, gone);
end
end

function [ids, typeOf] = typedEntities(S, among)
% the session's device, cell and Group entities (or, with AMONG, those of
% the ids AMONG that are), and a map id -> NDI's type handle; '' for any
% other id asked about
typeOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
ids = {};
if nargin >= 2
    for k = 1:numel(among); typeOf(among{k}) = ''; end
    if isempty(among); return; end
    byId = ndi.vintage.docsById(S, among, 'RawBlocks', {'base', 'entity'}, 'LightClass', 'entity');
    for k = 1:numel(among)
        d = byId(among{k});
        if ~isempty(d)
            t = ndi.vintage.elementEntityType(d);
            typeOf(among{k}) = t;
            if any(strcmp(t, {'device', 'cell', 'group'})); ids{end+1} = among{k}; end %#ok<AGROW>
        end
    end
    return;
end
q = ndi.query('', 'isa', 'entity', '') & ...
    ndi.v2.vocabQuery({'entity', 'type'}, 'entity_type', {'device', 'cell', 'group'});
rows = [];
if ismethod(S, 'database_search_values')
    rows = S.database_search_values(q, {ndi.v2.layoutPath('entity', 'type.node'), ...
        ndi.v2.layoutPath('entity', 'type.name')});
end
if isstruct(rows)
    % each distinct (node, name) is turned into its handle once: a session's
    % entities hold a few types (602 rows, NDI-matlab run 44602160692)
    handleOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
    for k = 1:numel(rows)
        node = char(rows(k).values{1});
        name = char(rows(k).values{2});
        hk = [node newline name];
        if isKey(handleOf, hk)
            t = handleOf(hk);
        else
            t = char(ndi.v2.vocabHandle('entity_type', struct('node', node, 'name', name)));
            handleOf(hk) = t;
        end
        if any(strcmp(t, {'device', 'cell', 'group'})) && ~isKey(typeOf, rows(k).doc_id)
            ids{end+1} = char(rows(k).doc_id); %#ok<AGROW>
            typeOf(rows(k).doc_id) = t;
        end
    end
    return;
end
docs = S.database_search(q);
for k = 1:numel(docs)
    t = ndi.vintage.elementEntityType(docs{k});
    id = did2.document.idOf(ndi.v2.props(docs{k}));
    if any(strcmp(t, {'device', 'cell', 'group'})) && ~isKey(typeOf, id)
        ids{end+1} = id; %#ok<AGROW>
        typeOf(id) = t;
    end
end
end
