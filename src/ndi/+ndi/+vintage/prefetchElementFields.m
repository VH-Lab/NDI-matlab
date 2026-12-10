function n = prefetchElementFields(S, docs, useIndex)
%PREFETCHELEMENTFIELDS Read many migrated elements' fields in five searches.
%
%   N = ndi.vintage.prefetchElementFields(SESSION, DOCS) reads, for every
%   migrated element entity in DOCS (a cell of ndi.document; v1 documents
%   and documents that are not entities are skipped), what
%   ndi.vintage.elementFields reads for one element with five searches --
%   its type and class assertions, its `derived_from` relation, the first
%   recording observation made with it ([probe subject read from recordings
%   only], Jess Haley, 2026-11-30), and (for an element no observation names) the
%   subject the migration report carried for it and the first manipulation
%   made with it (no `observes` relation: [no observes relation in v2],
%   Jess Haley, 2026-11-26) -- with
%   ONE search per
%   kind for all of them (the edge lists go through ndi.vintage.edgeIn, one
%   SQL `IN`). Each element's fields are then built from its share of the
%   answers by ndi.vintage.elementFields itself, and kept in the call's
%   cache (ndi.vintage.elementFieldsScope) with its class assertions, so
%   ndi.vintage.elementFields, ndi.vintage.isEtaElement and
%   ndi.vintage.objectClass answer from there. N is the number of elements
%   read.
%
%   It does nothing (N = 0) unless a scope is open: outside a scope there is
%   nowhere to keep the answers. The answers are the same as the searches
%   one element at a time: each search returns its documents in the
%   database's order, and an element's share keeps that order, so "the
%   first observation" is the same document.
%
%   Jess Haley, 2026-11-06: "Speed can't be slower than v1. We need to
%   match or beat."
%
%   See also ndi.vintage.elementFields, ndi.vintage.elementFieldsScope.

n = 0;
if isempty(docs) || ~ndi.vintage.elementFieldsScope('isopen')
    return;
end
if ~iscell(docs)
    docs = num2cell(docs);
end
sid = char(S.id());

% the entity documents not already in the cache
ids = {};
keep = {};
for k = 1:numel(docs)
    d = docs{k};
    if isempty(d); continue; end
    p = d.document_properties;
    if ~isfield(p, 'document_class') || ~strcmp(char(p.document_class.class_name), 'entity')
        continue;
    end
    id = char(ndi.document.idOf(p));
    [~, hit] = ndi.vintage.elementFieldsScope('get', ['f|' sid '|' id]);
    if hit || any(strcmp(ids, id))
        continue;
    end
    ids{end+1} = id; %#ok<AGROW>
    keep{end+1} = d; %#ok<AGROW>
end
% THE DERIVED INDEX (ndi.vintage.epochIndex, namespace 'ndi.elements';
% Jess Haley, 2026-11-09: "Add elements to the derived index"): an element
% whose row is current is answered from it -- the fields elementFields
% computes and the class entry isEtaElement / objectClass read -- and the
% others are computed below and their rows stored. USEINDEX false
% computes every one.
if nargin < 3
    useIndex = true;
end
useIndex = useIndex && ~isempty(ids) && ndi.vintage.epochIndex('available', S);
if useIndex
    got = ndi.vintage.epochIndex('get', S, 'ndi.elements', sid, ids);
    hit = ismember(ids, got.keys);
    % a row written before the class was rebuilt from the links (no `lv`,
    % [element recognised by its links]) is computed again
    for k = find(hit)
        v = got(ids{k});
        hit(k) = isfield(v, 'lv') && isequal(double(v.lv), ROW_VERSION);
    end
    for k = find(hit)
        v = got(ids{k});
        ndi.vintage.elementFieldsScope('put', ['f|' sid '|' ids{k}], fieldsFromIndex(v.f));
        ndi.vintage.elementFieldsScope('put', ['c|' sid '|' ids{k}], ...
            struct('count', double(v.c.count), 'value', char(v.c.value)));
    end
    ids = ids(~hit);
    keep = keep(~hit);
end
if isempty(ids)
    return;
end

% the elements by their links, session-wide, once per call (elementFields
% reads each one's kind from it)
L = ndi.vintage.linkedElements(S);
kindVar = ndi.vintage.equipmentTypeVariable();
about = ndi.vintage.edgeIn('entity_id', ids) | ndi.vintage.edgeIn('subject_id', ids);

% the class variable by node EMPTY:0000401 "software class", or by the old
% name 'ndi element class' (ndi.vintage.elementClassQuery; Decided by Jess
% Haley, 2026-11-19 [variable terms batch 1]), its value a term or, since
% [fixture terms F17-F20] F19 (Jess Haley, 2026-12-01), text
% (ndi.vintage.elementClassStatementQuery)
classQuery = ndi.vintage.elementClassStatementQuery() & about;
typeQuery = ndi.v2.statementQuery('assertion', 'term') & ...
    (ndi.v2.fieldQuery({'statement', 'variable.name'}, 'exact_string', ...
        ndi.vintage.elementLabel('type')) | ...
     ndi.v2.fieldQuery({'statement', 'variable.node'}, 'exact_string', kindVar.node) | ...
     ndi.v2.fieldQuery({'statement', 'variable.name'}, 'exact_string', kindVar.name)) & about;
% The assertions are read for four short texts and their entity edge: as
% light documents built from the database's text and edge indexes where it
% can (no document decoded), else the documents themselves, as before.
classDocs = lightAssertions(S, classQuery, true);
typeDocs = lightAssertions(S, typeQuery, false);
children = ndi.vintage.edgeIn('child_id', ids) | ndi.vintage.edgeIn('child', ids);
% the relations are read for their child and parent edges only
relEdges = {'child_id', 'child', 'parent_id', 'parent'};
derivedDocs = edgesOrDocs(S, ndi.query('', 'isa', 'directed_relation', '') & ...
    ndi.v2.vocabQuery({'directed_relation', 'relation'}, 'relation', 'derived_from') & children, ...
    relEdges);
% The observations are only asked which entity the FIRST one made with each
% element is about: read as edges where the database can (no document
% decoded; on Dab about 3,900 observations for 606 elements), else as
% documents, as before.
% RECORDING OBSERVATIONS ONLY (Decided by Jess Haley, 2026-11-30 [probe
% subject read from recordings only], did-schema
% docs/plans/did_v2_go_forward_class_audit.md;
% ndi.migrate.internal.recordingObservation): the observations of a
% recording value kind, less a sorted unit's spike times (a second edge
% search; their documents are dropped from the first one's rows). An
% observation of the spike-time variable (GO:0001508) is a unit's spike
% times only when its subject is a sorted unit (cell or Group): [spike times
% share one variable, the subject decides] (Jess Haley, 2026-11-30, same
% document). A probe's own spike-time recording (the v1 probe-map `spikes`
% row, about the animal) takes the same variable and stays a recording. The
% subjects are read in one search (ndi.migrate.internal.recordingObservation
% unitIdsInSession).
R = ndi.migrate.internal.recordingObservation;
obsQuery = R.query() & ndi.vintage.edgeIn('instrument_id', ids);
obsEdges = [];
if ismethod(S, 'database_search_edges')
    obsEdges = S.database_search_edges(obsQuery, {'instrument_id', 'entity_id'});
    if isstruct(obsEdges) && ~isempty(obsEdges)
        spikeEdges = S.database_search_edges(R.spikeVariableQuery() & ...
            ndi.vintage.edgeIn('instrument_id', ids), {'instrument_id', 'entity_id'});
        if isstruct(spikeEdges)
            if ~isempty(spikeEdges)
                % the rows are edges (doc_id, name, document_id): a document
                % is a unit's train when an `entity_id` of it is a unit
                isEnt = strcmp({spikeEdges.name}, 'entity_id');
                subjects = {spikeEdges(isEnt).document_id};
                units = R.unitIdsInSession(S, subjects);
                isUnit = cellfun(@(x) ~isempty(x) && isKey(units, char(x)), subjects);
                entDocs = {spikeEdges(isEnt).doc_id};
                unitTrainDocs = unique(entDocs(isUnit));
                if ~isempty(unitTrainDocs)
                    obsEdges = obsEdges(~ismember({obsEdges.doc_id}, unitTrainDocs));
                end
            end
        else
            obsEdges = [];   % cannot tell the spike times apart as edges
        end
    end
end
observationDocs = {};
if ~isstruct(obsEdges)
    observationDocs = S.database_search(obsQuery);
    if isempty(observationDocs)
        observationDocs = {};
    else
        props = cellfun(@(d) ndi.v2.props(d), observationDocs, 'UniformOutput', false);
        spikeVariable = cellfun(@(p) R.hasSpikeTimesVariable(p), props);
        units = containers.Map('KeyType', 'char', 'ValueType', 'logical');
        if any(spikeVariable)
            units = R.unitIdsInSession(S, cellfun(@(p) ...
                char(ndi.migrate.internal.etaShape.aboutId(p)), props(spikeVariable), ...
                'UniformOutput', false));
        end
        observationDocs = observationDocs(cellfun(@(p) R.is(p, units), props));
    end
end

byClass = groupBy(classDocs, {'entity_id', 'subject_id'}, ids);
byType = groupBy(typeDocs, {'entity_id', 'subject_id'}, ids);
byDerived = groupBy(derivedDocs, {'child_id', 'child'}, ids);
if isstruct(obsEdges)
    firstObs = firstObservationOf(obsEdges, ids);
else
    byObservation = groupBy(observationDocs, {'instrument_id'}, ids);
end

% An element no observation names is read from the manipulations made with
% it (stimulus presentations, baths, per-epoch Stimulator manipulations,
% ndi.vintage.subjectNamingManipulations; [no observes relation in v2],
% Jess Haley, 2026-11-26): asked, in one search, only for the elements no
% observation names, and used by elementFields only when neither an
% observation nor a carried subject gives the specimen. A manipulation
% points at the element, so adding or removing one drops the element's
% derived row.
if isstruct(obsEdges)
    noObservation = ids(cellfun(@(i) ~firstObs(i).found, ids));
else
    noObservation = ids(cellfun(@(i) isempty(byObservation(i)), ids));
end
presEdges = [];
presentationDocs = {};
if ~isempty(noObservation)
    presQuery = ndi.vintage.subjectNamingManipulations() & ...
        ndi.vintage.edgeIn('instrument_id', noObservation);
    if ismethod(S, 'database_search_edges')
        presEdges = S.database_search_edges(presQuery, {'instrument_id', 'entity_id'});
    end
    if ~isstruct(presEdges)
        presentationDocs = S.database_search(presQuery);
    end
end
if isstruct(presEdges)
    firstPres = firstObservationOf(presEdges, ids);
else
    byPresentation = groupBy(presentationDocs, {'instrument_id'}, ids);
end

% The subject NDI's second pass carried in the migration report for an
% element whose statements do not give its v1 subject back ([one-field
% carry in the migration report], Jess Haley, 2026-11-19; [no observes
% relation in v2], 2026-11-26; did-schema did_v2_standing_wiring_plan.md):
% read once for the session (ndi.vintage.carriedSubjects), used by
% elementFields only when no observation gives the specimen.
carried = containers.Map('KeyType', 'char', 'ValueType', 'char');
carriedFrom = {};
if ~isempty(noObservation)
    [~, ~, carried, carriedFrom] = ndi.vintage.carriedSubjects(S);
end

% [v1 reads walk part_of to the organism] (Decided by Jess Haley,
% 2026-11-30): every subject elementFields may read for these elements is
% walked up `part_of` to its organism here, for all of them (read from the
% session's v1-read cache, ndi.vintage.readCache, by ndi.vintage.organismOf).
candidates = cell(1, numel(ids));
for k = 1:numel(ids)
    c = {};
    if isstruct(obsEdges)
        x = firstObs(ids{k});
        c{end+1} = x.entity; %#ok<AGROW>
    else
        c{end+1} = firstEntityOf(byObservation(ids{k})); %#ok<AGROW>
    end
    if isstruct(presEdges)
        x = firstPres(ids{k});
        c{end+1} = x.entity; %#ok<AGROW>
    else
        c{end+1} = firstEntityOf(byPresentation(ids{k})); %#ok<AGROW>
    end
    if isKey(carried, ids{k})
        c{end+1} = carried(ids{k}); %#ok<AGROW>
    end
    candidates{k} = c(~cellfun(@isempty, c));
end
[~, chainOf] = ndi.vintage.organismOf(S, [{}, candidates{:}]);

rowValues = cell(1, numel(ids));
rowDeps = cell(1, numel(ids));
for k = 1:numel(ids)
    pieces = struct('classDocs', {byClass(ids{k})}, 'typeDocs', {byType(ids{k})}, ...
        'derivedDocs', {byDerived(ids{k})});
    if isstruct(obsEdges)
        pieces.observationSpecimen = firstObs(ids{k});   % struct(found, entity)
    else
        pieces.observationDocs = byObservation(ids{k});
    end
    if isstruct(presEdges)
        pieces.presentationSpecimen = firstPres(ids{k});   % struct(found, entity)
    else
        pieces.presentationDocs = byPresentation(ids{k});
    end
    if isKey(carried, ids{k})
        pieces.carriedSpecimen = struct('found', true, 'entity', carried(ids{k}));
    else
        pieces.carriedSpecimen = struct('found', false, 'entity', '');
    end
    f = ndi.vintage.elementFields(keep{k}, S, pieces);   % builds and caches the fields
    cls = byClass(ids{k});
    v = '';
    if ~isempty(cls)
        v = ndi.vintage.elementClassValue(cls{1});   % a term's name or a text
    end
    ndi.vintage.elementFieldsScope('put', ['c|' sid '|' ids{k}], ...
        struct('count', numel(cls), 'value', v));
    if useIndex
        rowValues{k} = struct('f', fieldsToIndex(f), 'c', struct('count', numel(cls), 'value', char(v)), ...
            'lv', ROW_VERSION); %#ok<AGROW>
        % read from: the element entity, and every document of the four
        % reads about it (each points at it, so adding or removing one
        % drops the row, [2 a]), and the documents that make it an element
        % by its links (its recording observations, wiring, derived_from
        % and member_of relations, and a unit's probe:
        % ndi.vintage.linkedElements), so a link added or removed drops it
        read = [byClass(ids{k}), byType(ids{k}), byDerived(ids{k})];
        linkDeps = {};
        if isKey(L.evidence, ids{k})
            linkDeps = reshape(L.evidence(ids{k}), 1, []);
        end
        % an element read from a carried field also depends on the
        % migration record and report body it was read from
        carriedDeps = {};
        if isKey(carried, ids{k})
            carriedDeps = reshape(carriedFrom, 1, []);
        end
        % and the entities and `part_of` relations its subject was walked
        % through ([v1 reads walk part_of to the organism])
        walkDeps = {};
        for c = candidates{k}
            if isKey(chainOf, c{1})
                walkDeps = [walkDeps, reshape(chainOf(c{1}), 1, [])]; %#ok<AGROW>
            end
        end
        rowDeps{k} = unique([{ids{k}}, cellfun(@(d) char(d.id()), read, 'UniformOutput', false), ...
            linkDeps, carriedDeps, walkDeps], 'stable'); %#ok<AGROW>
    end
end
if useIndex && ~isempty(ids)
    ndi.vintage.epochIndex('put', S, 'ndi.elements', sid, ids, rowValues, rowDeps);
end
n = numel(ids);
end

function v = ROW_VERSION()
% the version of an `ndi.elements` row: 2 since the class and a Group's type
% are rebuilt from the links ([element recognised by its links]); 3 since the
% subject is also read from the migration report's carried fields and from
% bath manipulations ([one-field carry in the migration report], [bath
% manipulation retires observes]); 4 since no `observes` relation is read and
% every manipulation made with the element is ([no observes relation in v2]);
% 5 since only recording observations give the subject ([probe subject read
% from recordings only]) and the subject is walked up `part_of` to its
% organism ([v1 reads walk part_of to the organism], Jess Haley, 2026-11-30);
% 6 since a device is an element when any statement names it as its
% instrument, on an epoch or not ([any instrument is a link], Jess Haley,
% 2026-11-30), so the link documents a row depends on include the
% manipulations and calculations made with it; 7 since a document carried
% whole as v1 that names a device is a link too ([a carried v1 document
% naming a device is a link], Jess Haley, 2026-11-30), so a stored row of a
% device named only by one is rebuilt; 8 since a class assertion's value may
% be text and an ensemble's type is read from its members when it has no
% `element type` assertion ([fixture terms F17-F20] F19 and F20, Jess Haley,
% 2026-12-01), so a row stored without either is computed again
v = 8;
end

function v = fieldsToIndex(f)
% elementFields' struct, with its reference kept exactly ([], a number to 17
% significant digits, or text)
r = f.reference;
if isempty(r)
    ref = struct('kind', 'empty', 'v', '');
elseif isnumeric(r) && isscalar(r)
    ref = struct('kind', 'num', 'v', sprintf('%.17g', double(r)));
else
    ref = struct('kind', 'text', 'v', char(r));
end
v = struct('name', char(f.name), 'reference', ref, 'type', char(f.type), ...
    'direct', logical(f.direct), 'ndi_element_class', char(f.ndi_element_class), ...
    'underlying_element_id', char(f.underlying_element_id), 'subject_id', char(f.subject_id));
end

function f = fieldsFromIndex(v)
% the struct elementFields builds, from a row
switch char(v.reference.kind)
    case 'empty'
        r = [];
    case 'num'
        r = str2double(char(v.reference.v));
    otherwise
        r = char(v.reference.v);
end
f = struct('name', char(v.name), 'reference', r, 'type', char(v.type), 'direct', logical(v.direct), ...
    'ndi_element_class', char(v.ndi_element_class), ...
    'underlying_element_id', char(v.underlying_element_id), 'subject_id', char(v.subject_id));
end

function e = firstEntityOf(docs)
% the first document's `entity_id`, '' when none (as elementFields' specimenOf)
e = '';
if isempty(docs)
    return;
end
t = ndi.v2.edgeIds(ndi.v2.props(docs{1}), 'entity_id');
if ~isempty(t)
    e = char(t{1});
end
end

function m = groupBy(found, edgeNames, ids)
% each id's documents among FOUND (in FOUND's order) whose edge, by any of
% EDGENAMES, names it; a document naming an id by two edges counts once
m = containers.Map(ids, repmat({{}}, 1, numel(ids)));
for i = 1:numel(found)
    targets = {};
    for e = 1:numel(edgeNames)
        targets = [targets, ndi.vintage.edgeTargets(found{i}, edgeNames{e})]; %#ok<AGROW>
    end
    targets = unique(targets, 'stable');
    for t = 1:numel(targets)
        if isKey(m, targets{t})
            m(targets{t}) = [m(targets{t}), found(i)];
        end
    end
end
end

function m = firstObservationOf(edges, ids)
% for each id: whether an observation names it as its instrument, and the
% first `entity_id` of the FIRST such observation (in the database's order,
% as the search returns them), as ndi.vintage.elementFields reads it.
% Vectorised: the edges come ordered by document, then by entry.
m = containers.Map(ids, repmat({struct('found', false, 'entity', '')}, 1, numel(ids)));
if isempty(edges)
    return;
end
names = {edges.name};
docIds = {edges.doc_id};
targets = {edges.document_id};
[~, ~, docIdx] = unique(docIds, 'stable');
docIdx = reshape(docIdx, 1, []);
% each document's first entity_id
firstEnt = repmat({''}, 1, max(docIdx));
isE = find(strcmp(names, 'entity_id'));
[uDoc, ia] = unique(docIdx(isE));   % ia: each document's first entity row
firstEnt(uDoc) = targets(isE(ia));
% each instrument's first document (rows are in document order)
isI = find(strcmp(names, 'instrument_id'));
[uTarget, ib] = unique(targets(isI), 'stable');
for k = 1:numel(uTarget)
    if isKey(m, uTarget{k})
        m(uTarget{k}) = struct('found', true, 'entity', firstEnt{docIdx(isI(ib(k)))});
    end
end
end

function docs = lightAssertions(S, q, withText)
% the term (and text) assertions Q matches, in the database's order: light
% ndi.documents holding statement.variable.{node,name}, term.value.{node,name},
% text.value.text where there is one, and their entity_id / subject_id edges
% (all elementFields, isEtaElement and objectClass read of them), or the
% full documents where the database cannot answer from its indexes
% term.value and text.value are declared arrays: their [*] paths give the
% FIRST element's text, which is the term.value(1) elementTypeOf and
% classValueOf read, and the text.value(1) a class assertion holds since
% [fixture terms F17-F20] F19 (ndi.vintage.elementClassValue)
% (WITHTEXT: the class assertions only, so the type assertions' read asks
% for no path it did not ask for before)
paths = {'statement.variable.node', 'statement.variable.name', ...
    'term.value[*].node', 'term.value[*].name'};
if withText
    paths{end+1} = 'text.value[*].text';
end
if ndi.v2.isFlat()
    % the same values at their flat paths (did-schema #414): no class block,
    % and each kind's cell under the name the schema gives it
    % ([a quantity cell is named for its kind])
    paths = flatPaths(paths);
end
vals = [];
edges = [];
if ismethod(S, 'database_search_values') && ismethod(S, 'database_search_edges')
    vals = S.database_search_values(q, paths);
    if isstruct(vals) && isempty(vals)
        edges = struct('doc_id', {}, 'name', {}, 'document_id', {});   % none to read
    elseif isstruct(vals)
        edges = S.database_search_edges(q, {'entity_id', 'subject_id'});
    end
end
if ~isstruct(vals) || ~isstruct(edges)
    docs = S.database_search(q);
    return;
end
byDoc = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(edges)
    d = edges(k).doc_id;
    e = struct('name', edges(k).name, 'value', edges(k).document_id);
    if isKey(byDoc, d)
        byDoc(d) = [byDoc(d), e];
    else
        byDoc(d) = e;
    end
end
docs = cell(1, numel(vals));
for k = 1:numel(vals)
    v = vals(k).values;
    dep = struct('name', {}, 'value', {});
    if isKey(byDoc, vals(k).doc_id)
        dep = byDoc(vals(k).doc_id);
    end
    p = struct('base', struct('id', vals(k).doc_id), ...
        'document_class', struct('class_name', 'assertion'), ...
        'statement', struct('variable', struct('node', v{1}, 'name', v{2})), ...
        'term', struct('value', struct('node', v{3}, 'name', v{4})), ...
        'depends_on', dep);
    if withText && ~isempty(v{5})
        p.text = struct('value', struct('text', v{5}));
    end
    docs{k} = ndi.document(p);
end
end

function docs = edgesOrDocs(S, q, names)
% light documents of the named edges (ndi.vintage.edgeDocs), else the documents
docs = ndi.vintage.edgeDocs(S, q, names, 'directed_relation');
if ~iscell(docs)
    docs = S.database_search(q);
end
end

function out = flatPaths(paths)
% PATHS ('<block>.<field>...', '<kind>.value[*]...') at their flat paths
out = paths;
for k = 1:numel(paths)
    parts = strsplit(paths{k}, '.');
    if numel(parts) >= 3 && startsWith(parts{2}, 'value')
        % a kind's cell: '<kind>.value[*].x' -> '<cell>[*].x'
        cellName = ndi.v2.valueCellName(parts{1});
        out{k} = strjoin([{[cellName parts{2}(numel('value') + 1:end)]}, parts(3:end)], '.');
    else
        out{k} = strjoin(parts(2:end), '.');   % '<block>.x' -> 'x'
    end
end
end
