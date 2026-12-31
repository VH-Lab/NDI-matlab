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
%   CTX.scopeId, the scope of dataset-keyed entities (organisms, sessions
%   and the dataset-level kinds; a recording epoch is keyed by its session:
%   [recording epochs are keyed by session], Jess Haley, 2026-12-27), is
%   the dataset's id, the session's id for a session alone, or the database
%   file's name for a bare database. CTX.datasetId is the dataset's own id
%   when WHERE is an ndi.dataset ('' otherwise): a Data Set entity row
%   written there is the dataset's own record and takes that id
%   (ndi.setup.conv.haley import_V2_decisions.md #109c: "the dataset entity
%   is the dataset folder's own record"; ndi.v2.writer.plan).
%
%   STAGED TERMS (did-schema docs/plans/did_v2_writer_spec.md section 10):
%   CTX.stagedTerms() reads the database's staged-term list
%   (did2.database.sqlitedb.stagedTerms; empty when the database predates
%   it); CTX.similar(LABEL) the registered terms like LABEL
%   (ndi.v2.writer.similarTerms); CTX.build's seventh argument is what
%   the call stages (did2.schema.stagedScope's `labels` and `bindings`),
%   which did2.build then accepts as {node: "", name: <label>} while
%   TermRegistry stays the check for every other term.
%   STAGED BINDINGS ([a staged variable stages its binding], [bindings can
%   be staged], Jess Haley, 2026-12-21): CTX.binding(V) is variable V's
%   registered binding (binding_registry_meta.json subject_statement_bindings
%   and unit_bindings; a row's class/value-kind pairings, top-level or in
%   `shapes`, are its `shapes`: ndi.v2.writer.bindingShapes),
%   CTX.boundVariables(KIND) the variables bound to value kind KIND (in any
%   shape), CTX.stagedBindings() the database's staged-binding list,
%   CTX.fixedList(FIELD) the registry's values of a fixed list ('relation':
%   relation_bindings; 'entity_type': entity_type_bindings; `found` false
%   for another field), for ndi.v2.writer.bindingAdmitted.
%   KIND STATEMENTS ([kind-defining statements], Jess Haley, 2026-12-27;
%   VH-Lab/NDI-matlab#1501): CTX.kindDefining is the registry's
%   kind-defining variables, each with the entity type whose kind it states
%   (ndi.v2.writer.kindDefining: `kind_defining` and `kind_of`, or the
%   `subject_defining` spelling of a registry before the rename), for the
%   report's kind_statements (ndi.v2.writer.plan): a warning, never a
%   refusal.
%   CTX.ontologyLookup(ONT, LABEL) is ndi.ontology.lookup('<ONT>:<LABEL>')
%   (ndi-ontology-matlab), the one external-ontology lookup NDI has: an
%   exact label match in one named ontology, not a search across them.
%   ONT is first written as did-schema spells it, CTX.ontologySpelling(ONT)
%   (ndi.v2.prefixSpelling with the schema's CURIE_lookups_meta.json, read
%   through ndi.v2.curiePrefixes: 'taxon' is looked up as 'NCBITaxon',
%   'cellosaurus' as 'RRID'; an unknown prefix, or no list read, as
%   written); the result's `query` is the string asked.
%   CTX.ontologyPrefixes() is what ndi.v2.writer.markUnsupported reads
%   ([an unsupported ontology files a lookup issue], Jess Haley,
%   2026-12-21; [lookups for every prefix did-schema knows], Jess Haley,
%   2026-12-26): `lookup`, the prefixes ndi-ontology-matlab maps to an
%   ontology it can look up (ndi.ontology.getPrefixOntologyMappings; [] and
%   `lookupMessage` when it cannot be read), `spelling`, the same
%   CTX.ontologySpelling, so a term is checked under the spelling it is
%   looked up under, and `spellingNames`, how many prefix names did-schema's
%   list gives (0 when none was read). No ontology is asked.
%
%   PLACEMENT (did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-22 [time places statements, participation places entities]):
%   CTX.participation is the `participates in` template a session-keyed
%   entity row writes; CTX.sessionsOf(ID) the sessions the database's index
%   lists ID in; CTX.groupTypes the entity types placed by their members
%   (Group); CTX.membership the `member of` node; CTX.epochType the recording
%   epoch node and CTX.epochPlacing the relations that put an epoch in a
%   session (isPartOf); CTX.epochPlacement the isPartOf (schema:isPartOf)
%   template an epoch row's `session` column writes ([recording epochs are
%   keyed by session], Jess Haley, 2026-12-27).
%
%   SOFTWARE: CTX.buildDatabase is the database CTX.build passes to
%   did2.build.document as 'Database', so did2.build warns
%   (did2:build:softwareDiffers, never a refusal) when an interaction's
%   software and its shared method's name different programs ([two software
%   links], Jess Haley, 2026-12-27; VH-Lab/DID-matlab#783): DB, the
%   dataset's own database, when the DID-matlab on the path declares the
%   option, else [] and no option is passed. A method or software written
%   in the same call is not stored yet: CTX.build's eighth argument, HELD,
%   holds the call's own documents an interaction names (its shared method,
%   the software that ran, and the method's software; ndi.v2.writer.plan
%   heldForBuild), passed as 'Documents' when did2.build.document declares
%   it, so a whole import written in one call is compared too.
%
%   DATA BODIES: CTX.build builds an @file's opaque_body and an @data
%   array's sampled_body, and each pyramid level's (ndi.v2.writer.plan);
%   CTX.conditionProblems checks a body's conditions against the
%   registry's condition_bindings (did2.schema.conditionBindingProblems,
%   DID-matlab #736), and is absent when DID-matlab predates it.
%
%   LINKED SESSIONS (did-schema did_v2_go_forward_class_audit.md, Decided
%   by Jess Haley, 2026-12-27 [a linked session's documents are written to
%   its folder]; VH-Lab/NDI-matlab#1477): CTX.stores is the struct array of
%   the databases a call reads and writes, `sessionId` ('' for the
%   dataset's own database, first) and `db` (a did2.database.sqlitedb).
%   For an ndi.dataset it is the dataset's database and the folder database
%   of every LINKED session (ndi.dataset/v2WriterStores); otherwise the one
%   database. With more than one, CTX.findLocal, CTX.get,
%   CTX.currentVersion, CTX.candidates, CTX.entitiesOf, CTX.dependents and
%   CTX.sessionsOf
%   read all of them (a document is read from the database that holds it;
%   a list is each document once), so a re-run finds what an earlier call
%   wrote to a folder; ndi.v2.writer.run writes each document to its home
%   (ndi.v2.linkedHomes). DB (the second output) is the dataset's own
%   database; the staged-term and staged-binding lists are read from it.
%
%   A SESSION MAY STAND ALONE (did-schema did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-12-27 [a session may stand alone]; VH-Lab/NDI-matlab#1505):
%   the writer never creates a dataset, and a session written with none is
%   its own scope (CTX.scopeId). CTX.standaloneHolders(LOCAL) lists the
%   current entities, in the databases the call reads (CTX.stores), whose
%   local_identifier is LOCAL and that are members (CTX.sessionsOf) of a
%   session other than CTX.scopeId that stands alone: no dataset entity
%   (Data Set, or the `dataset` class) is reached from the session by
%   `included_in` (schema:isPartOf), up 8 levels, in those databases. A
%   struct array: `id`, `session` (the session's id) and `local_identifier`
%   of the session. ndi.v2.writer.plan warns when a row writes such a
%   local_identifier. A session whose dataset is held in a database the call
%   does not read (a session opened alone, whose dataset keeps its
%   `included_in`) counts as standing alone here. CTX.datasetOf(SID) is the
%   dataset entity session SID is filed in, read the same way ('' when it
%   stands alone), and CTX.isDatasetEntity(ID) whether ID is a dataset
%   entity; ndi.v2.fileSessions reads both.
%
%   PROVENANCE: CTX.by is who writes when a call names no one (its 'By'):
%   the Writer.By setting (ndi.preferences.get('Writer.By')), a name or an
%   ORCID iD, empty until it is filled in (did-schema
%   did_v2_go_forward_class_audit.md, Decided by Jess Haley, 2026-12-27
%   [the writer's name is a setting]). The NDI Cloud login is not read.
%
%   See also ndi.v2.writer.plan, ndi.v2.writer.run.

[db, scopeId, stores] = openDb(where);
c = did2.schema.cache.shared();
ix = did2.schema.termIndex();
% dataset-keyed: organisms, sessions and the dataset-level kinds
% ([dataset-level entities are keyed by dataset], Jess Haley, 2026-12-21);
% not epochs ([recording epochs are keyed by session], 2026-12-27)
datasetTypes = ndi.v2.writer.datasetKeyedTypes(c.schemaPath);
ctx = struct();
ctx.scopeId = scopeId;
% the dataset's own id, when WHERE is a dataset: its Data Set entity row
% is the dataset's own record (Haley import decision #109c)
ctx.datasetId = '';
if isa(where, 'ndi.dataset')
    ctx.datasetId = scopeId;
end
ctx.stores = stores;
if isscalar(stores)
    ctx.findLocal = @(local, sid) findLocal(db, local, sid, datasetTypes);
    ctx.get = @(id) getBody(db, id);
    ctx.currentVersion = @(id) db.currentVersion(id);
    ctx.candidates = @(kind, id) candidates(db, kind, id);
    ctx.entitiesOf = @(node, sid) entitiesOf(db, node, sid);
    ctx.dependents = @(id) db.searchIds(did2.query('', 'depends_on', '*', id));
else
    % a dataset with linked sessions: every database it holds is read
    dbs = {stores.db};
    ctx.findLocal = @(local, sid) findLocalAll(dbs, local, sid, datasetTypes);
    ctx.get = @(id) getBody(holderOf(dbs, id), id);
    ctx.currentVersion = @(id) holderOf(dbs, id).currentVersion(id);
    ctx.candidates = @(kind, id) candidatesAll(dbs, kind, id);
    ctx.entitiesOf = @(node, sid) entitiesOfAll(dbs, node, sid);
    ctx.dependents = @(id) dependentsAll(dbs, id);
end
% a migrated dataset holds a `migration` record ([a re-import matches
% migrated identifiers]: ndi.v2.writer.reimportMatches)
ctx.holdsMigration = @() ~isempty(db.searchIds(did2.query('', 'isa', 'migration')));
ctx.terms = @(t) ndi.v2.writer.termCheck(ix, t);
ctx.binding = @(v) registeredBinding(c.bindingRegistry, v);
ctx.boundVariables = @(kind) boundVariables(c.bindingRegistry, kind);
ctx.stagedBindings = @() storedBindings(db);
ctx.fixedList = @(field) fixedList(c.bindingRegistry, field);
% the kind-defining variables and the entity type each states the kind of
% ([kind-defining statements], Jess Haley, 2026-12-27): `kind_defining` and
% `kind_of`, or the old `subject_defining` (ndi.v2.writer.kindDefining)
ctx.kindDefining = ndi.v2.writer.kindDefining(c.bindingRegistry);
curieIndex = ndi.v2.curiePrefixes(c.schemaPath);
spell = @(ont) ndi.v2.prefixSpelling(ont, curieIndex);
ctx.ontologySpelling = spell;
ctx.ontologyLookup = @(ont, label) ontologyLookup(spell(ont), label);
ctx.ontologyPrefixes = @() ontologyPrefixes(spell, double(curieIndex.names.Count));
canon = canonicalUnits(c);
ctx.canonicalUnit = @(t) canonicalUnit(canon, t);
ctx.stagedTerms = @() storedStaged(db);
regTerms = registryTerms(c);
ctx.similar = @(label) ndi.v2.writer.similarTerms(label, regTerms);
% the one unit conversion of v2 ([units convert through the registry], Jess
% Haley, 2026-12-21): the registry's canonical_unit and factor, into the
% value kind's canonical column; a refusal is returned, not thrown
ctx.toCanonical = @(v, u, kind) did2.convert.toCanonical(v, u, kind, 'OnRefusal', 'empty');
% where did2.build looks up the method and software of an interaction it
% builds ([two software links], Jess Haley, 2026-12-27: "the builder warns
% when the programs differ"; VH-Lab/DID-matlab#783): the dataset's own
% database, when the DID-matlab on the path declares did2.build.document's
% 'Database' option; [] otherwise, and nothing is passed
ctx.buildDatabase = [];
if buildTakes('Database')
    ctx.buildDatabase = db;
end
% the call's own documents an interaction names (CTX.build's eighth
% argument, ndi.v2.writer.plan heldForBuild), passed as 'Documents' when
% did2.build.document declares it: a method or software the same call
% writes is not in the database yet
ctx.buildTakesDocuments = buildTakes('Documents');
lookIn = struct('db', {ctx.buildDatabase}, 'documents', ctx.buildTakesDocuments);
ctx.build = @(spec, fields, edges, id, ts, body, varargin) build(lookIn, spec, fields, edges, id, ts, body, varargin{:});
% the shared "during the epoch(s)" time of a calculation whose inputs come
% from those epochs ([a calculation's time is its data's extent], Jess
% Haley, 2026-12-27; ndi.v2.writer.plan calculationTime): the document
% migration shares, with its id
ctx.epochsDuring = @(epochs, ts) epochsDuring(epochs, ts);
ctx.placing = ndi.v2.placingNodes(c);
% placement by participation ([time places statements, participation places
% entities], Jess Haley, 2026-12-22; writer spec Q1/Q5): a session-keyed
% entity row writes `participates in` to its session or epoch; a group is
% placed through its members; an epoch is in a session by isPartOf, which
% its row's `session` column writes ([recording epochs are keyed by session])
if isscalar(stores)
    ctx.sessionsOf = @(id) db.sessionsOf(id);
else
    ctx.sessionsOf = @(id) sessionsOfAll({stores.db}, id);
end
% (each session's answer is kept for the call: a containers.Map is a handle)
aloneCache = containers.Map('KeyType', 'char', 'ValueType', 'logical');
ctx.standaloneHolders = @(local) standaloneHolders({stores.db}, local, scopeId, aloneCache);
% the dataset a session is filed in ('' when it stands alone), and whether
% a document is a dataset entity (ndi.v2.fileSessions)
ctx.datasetOf = @(sid) datasetOf({stores.db}, sid);
ctx.isDatasetEntity = @(id) isDatasetEntity({stores.db}, id);
ctx.participation = participationSpec();
ctx.groupTypes = {'NCIT:C43359'};
ctx.membership = 'RO:0002350';
ctx.epochType = 'EMPTY:0000383';
ctx.epochPlacing = {'schema:isPartOf'};
ctx.epochPlacement = epochPlacementSpec();
ctx.datasetKeyed = datasetTypes;
ctx.fileUid = @(f) fileUid(f);
% a data body's conditions against the registry's condition_bindings: the
% statistics a redundant body (a pyramid level) may name and a decimated
% level's filter ([the statistics a pyramid level names], [a decimated
% level names its filter], Jess Haley, 2026-12-26); absent with a DID-matlab
% that predates the check, and then the writer writes no conditions
if ~isempty(which('did2.schema.conditionBindingProblems'))
    ctx.conditionProblems = @(conds, chain, doc) conditionProblems(conds, chain, doc);
end
ctx.now = char(datetime('now', 'TimeZone', 'UTC', 'Format', 'yyyy-MM-dd''T''HH:mm:ss.SSS''Z'''));
ctx.by = writerBy();
end

% ---------------------------------------------------------------------------

function [db, scopeId, stores] = openDb(where)
if isa(where, 'did2.database.sqlitedb')
    db = where;
    [~, scopeId] = fileparts(db.filename);
    stores = struct('sessionId', '', 'db', db);
elseif isa(where, 'ndi.dataset')
    stores = where.v2WriterStores();
    db = stores(1).db;
    scopeId = char(where.id());
elseif isa(where, 'ndi.session')
    db = where.v2WriterDb();
    scopeId = char(where.id());
    stores = struct('sessionId', '', 'db', db);
else
    error('ndi:v2:writer:badWhere', ...
        'WHERE must be an ndi.dataset, an ndi.session or a did2.database.sqlitedb; it is a %s.', class(where));
end
end

% ---- several databases (a dataset with linked sessions) --------------------

function db = holderOf(dbs, id)
% the database that holds ID; the first (the dataset's) when none does
db = dbs{1};
for k = 1:numel(dbs)
    if dbs{k}.has(id)
        db = dbs{k};
        return;
    end
end
end

function out = findLocalAll(dbs, local, sid, datasetTypes)
out = struct('id', {});
for k = 1:numel(dbs)
    f = findLocal(dbs{k}, local, sid, datasetTypes);
    for m = 1:numel(f)
        if ~any(strcmp({out.id}, f(m).id))
            out(end+1).id = f(m).id; %#ok<AGROW>
        end
    end
end
end

function c = candidatesAll(dbs, kind, id)
c = {};
seen = {};
for k = 1:numel(dbs)
    more = candidates(dbs{k}, kind, id);
    for m = 1:numel(more)
        i = char(did2.document.idOf(more{m}));
        if ~any(strcmp(seen, i))
            seen{end+1} = i; %#ok<AGROW>
            c{end+1} = more{m}; %#ok<AGROW>
        end
    end
end
end

function c = entitiesOfAll(dbs, node, sid)
c = {};
seen = {};
for k = 1:numel(dbs)
    more = entitiesOf(dbs{k}, node, sid);
    for m = 1:numel(more)
        i = char(did2.document.idOf(more{m}));
        if ~any(strcmp(seen, i))
            seen{end+1} = i; %#ok<AGROW>
            c{end+1} = more{m}; %#ok<AGROW>
        end
    end
end
end

function ids = dependentsAll(dbs, id)
ids = {};
for k = 1:numel(dbs)
    more = dbs{k}.searchIds(did2.query('', 'depends_on', '*', id));
    ids = [reshape(ids, 1, []), reshape(cellstr(more), 1, [])]; %#ok<AGROW>
end
ids = unique(ids, 'stable');
end

function sids = sessionsOfAll(dbs, id)
sids = {};
for k = 1:numel(dbs)
    if dbs{k}.has(id)
        sids = [reshape(sids, 1, []), reshape(cellstr(dbs{k}.sessionsOf(id)), 1, [])]; %#ok<AGROW>
    end
end
sids = unique(sids, 'stable');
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

function out = standaloneHolders(dbs, local, scopeId, alone)
% the current entities of DBS whose local_identifier is LOCAL and that are
% members of a session other than SCOPEID that stands alone ([a session may
% stand alone]; see the help). ALONE keeps each session's answer.
out = struct('id', {}, 'session', {}, 'local_identifier', {});
local = char(local);
if isempty(local), return; end
q = and(did2.query('', 'isa', 'entity'), did2.query('local_identifier', 'exact_string', local));
for k = 1:numel(dbs)
    docs = dbs{k}.search(q);
    for m = 1:numel(docs)
        id = char(did2.document.idOf(docs{m}.toStruct()));
        if any(strcmp({out.id}, id)), continue; end
        sids = cellstr(dbs{k}.sessionsOf(id));
        for j = 1:numel(sids)
            sid = char(sids{j});
            if isempty(sid) || strcmp(sid, scopeId) || strcmp(sid, id), continue; end
            if ~isKey(alone, sid)
                % a dataset itself is not a session standing alone
                alone(sid) = ~isDatasetEntity(dbs, sid) && standsAlone(dbs, sid);
            end
            if alone(sid)
                out(end+1) = struct('id', id, 'session', sid, ...
                    'local_identifier', sessionLocal(dbs, sid)); %#ok<AGROW>
                break;
            end
        end
    end
end
end

function tf = standsAlone(dbs, sid)
% true when no dataset entity is reached from the session SID by
% `included_in` (schema:isPartOf), up 8 levels, in DBS
tf = isempty(datasetOf(dbs, sid));
end

function id = datasetOf(dbs, sid)
% the first dataset entity reached from the session SID by `included_in`
% (schema:isPartOf), up 8 levels, in DBS; '' when none is
id = '';
frontier = {sid};
seen = {sid};
for depth = 1:8
    if isempty(frontier), return; end
    next = {};
    for f = 1:numel(frontier)
        q = and(did2.query('', 'isa', 'directed_relation'), ...
            did2.query('', 'depends_on', 'child_id', frontier{f}));
        for k = 1:numel(dbs)
            rels = dbs{k}.search(q);
            for m = 1:numel(rels)
                p = rels{m}.toStruct();
                if ~ndi.v2.vocabIs('relation', ndi.v2.blockOf(p, 'directed_relation', 'relation', ''), ...
                        'included_in')   % by node (L1)
                    continue;
                end
                for parent = reshape(ndi.v2.edgeIds(p, 'parent_id'), 1, [])
                    if any(strcmp(seen, parent{1})), continue; end
                    seen{end+1} = parent{1}; %#ok<AGROW>
                    if isDatasetEntity(dbs, parent{1})
                        id = parent{1};
                        return;
                    end
                    next{end+1} = parent{1}; %#ok<AGROW>
                end
            end
        end
    end
    frontier = next;
end
end

function tf = isDatasetEntity(dbs, id)
% a Data Set entity, or a document of the `dataset` class
tf = false;
for k = 1:numel(dbs)
    if ~dbs{k}.has(id), continue; end
    p = dbs{k}.get(id).toStruct();
    if any(strcmp(ndi.v2.classChain(p), 'dataset'))
        tf = true;
        return;
    end
    t = ndi.v2.blockOf(p, 'entity', 'type', []);
    if (isstruct(t) && ~isempty(t)) || ischar(t)
        tf = ndi.v2.vocabIs('entity_type', t, 'dataset');
    end
    return;
end
end

function l = sessionLocal(dbs, sid)
% the session's local_identifier ('' when it is not held)
l = '';
for k = 1:numel(dbs)
    if dbs{k}.has(sid)
        p = dbs{k}.get(sid).toStruct();
        if isfield(p, 'local_identifier'), l = char(p.local_identifier); end
        return;
    end
end
end

function c = entitiesOf(db, node, sid)
% the stored entities of type NODE (retracted ones included): with SID ''
% every one in the database, else those the index lists in session SID
% ([rows that left the folder are listed]: the scope of an entity part)
q = and(did2.query('', 'isa', 'entity'), did2.query('entity_type.node', 'exact_string', node));
docs = db.search(q, 'IncludeRetracted', true);
c = {};
for k = 1:numel(docs)
    s = docs{k}.toStruct();
    if isempty(sid) || any(strcmp(db.sessionsOf(did2.document.idOf(s)), sid))
        c{end+1} = s; %#ok<AGROW>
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
if isempty(id) && ~strcmp(kind, 'method')
    return;
end
switch kind
    case 'statement'
        edge = 'entity_id';
    case 'relation'
        edge = 'child_id';
    case 'time_reference'
        % a shared time, by its frame ([a relation carries its own time])
        edge = 'frame_id';
    % the further kinds ([the writer's further kinds], Jess Haley,
    % 2026-12-27; VH-Lab/NDI-matlab#1506)
    case 'undirected_relation'
        edge = 'relatum_id';
    case 'coordinate_system'
        edge = 'referent_id';
    case 'clock_alignment'
        edge = 'input_id';
end
if strcmp(kind, 'value')
    % a standalone value: the documents whose class is the value kind ID
    % itself (a statement of that kind has its direction's class)
    docs = db.search(and(did2.query('', 'isa', id), ...
        did2.query('document_class.class_name', 'exact_string', id)), 'IncludeRetracted', true);
    c = cellfun(@(d) d.toStruct(), docs, 'UniformOutput', false);
    return;
end
if strcmp(kind, 'frameless_time')
    % a time_reference whose start or end datetime is ID (a date needs no
    % frame: [every time names its frame]); the caller keeps the frameless ones
    s = db.search(and(did2.query('', 'isa', 'time_reference'), ...
        did2.query('value.start.datetime', 'exact_string', id)), 'IncludeRetracted', true);
    e = db.search(and(did2.query('', 'isa', 'time_reference'), ...
        did2.query('value.end.datetime', 'exact_string', id)), 'IncludeRetracted', true);
    c = cellfun(@(d) d.toStruct(), [reshape(s, 1, []), reshape(e, 1, [])], 'UniformOutput', false);
    if ~isempty(c)
        [~, keep] = unique(cellfun(@(b) char(b.id), c, 'UniformOutput', false), 'stable');
        c = c(keep);
    end
    return;
end
if strcmp(kind, 'method')
    % a method document by its name (ID); every one when it has none
    if isempty(id)
        q = did2.query('', 'isa', 'method');
    else
        q = and(did2.query('', 'isa', 'method'), did2.query('name', 'exact_string', id));
    end
else
    q = did2.query('', 'depends_on', edge, id);
end
if any(strcmp(kind, {'time_reference', 'undirected_relation', 'coordinate_system', 'clock_alignment'}))
    % only that class: interactions and relations with an inline time name
    % their frame by the same edge, and a calculation names its inputs by
    % input_id
    q = and(did2.query('', 'isa', kind), q);
end
docs = db.search(q, 'IncludeRetracted', true);
c = cellfun(@(d) d.toStruct(), docs, 'UniformOutput', false);
end

function [doc, code, msg] = build(lookIn, spec, fields, edges, id, ts, body, scope, held)
% LOOKIN: where did2.build.document reads an interaction's method and
% software: LOOKIN.db, the database ('Database'), or [] to pass none
% (ctx.buildDatabase), and LOOKIN.documents, whether it takes 'Documents'
% (a bare database or [] is taken as LOOKIN.db, with no 'Documents').
% HELD: documents of the call that did2.build.document reads before the
% database ('Documents'; ndi.v2.writer.plan heldForBuild), {} for none.
% SCOPE: what the call stages, as did2.schema.stagedScope takes it (`labels`,
% `bindings`; a cellstr is taken as the labels). did2.build's TermRegistry
% check stays on for every other term: while it builds, unregistered terms
% are collected instead of thrown, and any that is not a staged label
% ({node: "", name: <label>}) refuses the row as the armed check would
% have. The scope is set while it builds, so a staged term passes a
% node_form "curie" binding and a staged source unit passes UnitBindings.
if ~isstruct(lookIn) || ~isfield(lookIn, 'documents')
    lookIn = struct('db', {lookIn}, 'documents', false);
end
if nargin < 9 || ~lookIn.documents
    held = {};
end
lookIn.held = held;
if nargin < 8 || isempty(scope)
    scope = struct('labels', {{}}, 'bindings', struct('variable', {}, 'units', {}));
elseif iscell(scope)
    scope = struct('labels', {scope}, 'bindings', struct('variable', {}, 'units', {}));
end
if ~isempty(scope.labels) || ~isempty(scope.bindings)
    % a row's own document, or an @file body whose format the call stages
    [doc, code, msg] = buildStaged(lookIn, spec, fields, edges, id, ts, scope, body);
    return;
end
[doc, code, msg] = buildPlain(lookIn, spec, fields, edges, id, ts, body);
end

function [doc, code, msg] = buildStaged(lookIn, spec, fields, edges, id, ts, scope, body)
staged = scope.labels;
hasScope = ~isempty(which('did2.schema.stagedScope'));
if hasScope
    prevScope = did2.schema.stagedScope('-set', scope);
    restoreScope = onCleanup(@() did2.schema.stagedScope('-set', prevScope)); %#ok<NASGU>
end
armed = did2.schema.cache.strictMode('TermRegistry');
before = did2.build.unregisteredTerms();
prevCollect = did2.build.unregisteredTerms('-collect', true);
did2.schema.cache.strictMode('TermRegistry', false);
restore = onCleanup(@() restoreTermModes(armed, prevCollect, isempty(before)));
[doc, code, msg] = buildPlain(lookIn, spec, fields, edges, id, ts, body);
after = did2.build.unregisteredTerms();
clear restore
if isempty(code) && isstruct(doc)
    % did2.build leaves an empty leaf out, so it writes {node: "", name:
    % <label>} as {name: <label>}; a staged term is written with its empty
    % node (did-schema docs/plans/did_v2_writer_spec.md section 10), the
    % shape did2.database.sqlitedb.stagedTermsInUse reads and a release
    % refuses
    doc = withStagedNodes(doc, staged);
end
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

function x = withStagedNodes(x, labels)
% every term written by a staged label alone ({name: <label>}, or a term
% list whose node is absent) gets its empty node back, node first
if iscell(x)
    for k = 1:numel(x)
        x{k} = withStagedNodes(x{k}, labels);
    end
    return;
end
if ~isstruct(x) || isempty(x)
    return;
end
f = fieldnames(x);
if isequal(sort(f), {'name'}) || isequal(sort(f), sort({'name'; 'node'}))
    names = arrayfun(@(e) strtrim(char(e.name)), x, 'UniformOutput', false);
    hasNode = isfield(x, 'node');
    stagedHere = false(size(x));
    for k = 1:numel(x)
        noNode = ~hasNode || isempty(x(k).node);
        stagedHere(k) = ischar(x(k).name) && noNode && any(strcmp(labels, names{k}));
    end
    if any(stagedHere)
        y = x;
        if ~hasNode
            [y.node] = deal('');
        end
        for k = find(stagedHere(:)')
            y(k).node = '';
        end
        x = orderfields(y, {'node', 'name'});
    end
    return;
end
for k = 1:numel(x)
    for m = 1:numel(f)
        v = x(k).(f{m});
        if isstruct(v) || iscell(v)
            x(k).(f{m}) = withStagedNodes(v, labels);
        end
    end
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

function [doc, code, msg] = buildPlain(lookIn, spec, fields, edges, id, ts, body)
doc = [];
code = '';
msg = '';
try
    if ~isempty(body)
        % an @file body (ndi.v2.writer.plan fileBodyPlans): BODY.class is
        % 'opaque_body' today; the file is INGESTED by the commit
        % (did2.database.sqlitedb.commitBatch copies it into the database's
        % file store) under the uid derived from its bytes, or, from an
        % @location column (BODY.ingest false; [a file row can leave the
        % file in place], Jess Haley, 2026-12-27), recorded where it is
        if ~isfield(body, 'class') || strcmp(body.class, 'opaque_body')
            ingest = ~isfield(body, 'ingest') || isempty(body.ingest) || logical(body.ingest);
            % the file's descriptive fields as the row gives them
            % (@file_name, @size_bytes, ..., @content_hash: BODY.fields)
            extra = struct();
            if isfield(body, 'fields') && isstruct(body.fields) && isscalar(body.fields)
                extra = body.fields;
            end
            doc = did2.build.opaqueBody(body.owner, body.format, 'Id', id, 'CreationTimestamp', ts, ...
                'Fields', extra);
            doc = ndi.setup.V2.attachFile(doc, 'body_data_0', body.file, 'Ingest', ingest);
        elseif strcmp(body.class, 'sampled_body') && isfield(body, 'files') && ~isempty(body.files)
            % a body given as files (ndi.v2.writer.plan attachFilesBodies;
            % ndi.v2.writer.sampledData 'Files'): its members are the files
            % in order, body_data_0, body_data_1, ..., each copied in by the
            % commit and then deleted, each under the uid of its bytes
            doc = sampledBody(body, id, ts);
            for m = 1:numel(body.files)
                doc = ndi.setup.V2.attachFile(doc, sprintf('body_data_%d', m - 1), body.files{m}, ...
                    'DeleteOriginal', logical(body.deleteOriginal));
                doc.files.file_info(m).locations(1).uid = body.uids{m};
            end
            return;
        elseif strcmp(body.class, 'sampled_body')
            % an @data array's body, or one of its pyramid levels
            % (ndi.v2.writer.plan attachDataBodies): the bytes are a
            % temporary file the commit copies in and then deletes
            doc = sampledBody(body, id, ts);
            doc = ndi.setup.V2.attachFile(doc, 'body_data_0', body.file, ...
                'DeleteOriginal', logical(body.deleteOriginal));
        elseif strcmp(body.class, 'keyed_value')
            % the standalone value a files-form body keys to (ndi.v2.writer.plan
            % attachKeyValue; [uneven time is a keyed time value]): a value
            % document of value kind BODY.valueKind, data_body true, and its
            % data_type when given; it has no file of its own
            f = struct(ndi.v2.flatFieldName('value', 'data_body'), true);
            if ~isempty(body.dataType)
                f.data_type = char(body.dataType);
            end
            doc = did2.build.document(char(body.valueKind), f, 'Id', id, 'CreationTimestamp', ts);
            return;
        else
            error('ndi:v2:writer:bodyClass', 'A body of class "%s" is not built.', body.class);
        end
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
    if ~isempty(lookIn.db)
        % did2.build warns (did2:build:softwareDiffers), never refuses, when
        % an interaction's software and its shared method's name different
        % programs; it looks only at interactions, and compares nothing
        % when the method or a software is neither held nor stored
        args = [args, {'Database', lookIn.db}];
    end
    if ~isempty(lookIn.held)
        % the call's own method and software, read before the database
        args = [args, {'Documents', lookIn.held}];
    end
    doc = did2.build.document(spec.className, fields, args{:});
catch err
    doc = [];
    code = 'invalid';
    msg = sprintf('%s (%s)', err.message, err.identifier);
end
end

function tf = buildTakes(option)
% whether the did2.build.document on the path declares OPTION ('Database',
% VH-Lab/DID-matlab#783; 'Documents', #749), read from its arguments block:
% an older DID-matlab refuses an option it does not declare, so none is
% passed there
tf = false;
f = which('did2.build.document');
if isempty(f) || ~isfile(f)
    return;
end
try
    tf = ~isempty(regexp(fileread(f), ['^\s*options\.' option '\s*='], 'once', 'lineanchors'));
catch
    tf = false;
end
end

function doc = sampledBody(body, id, ts)
% did2.build.sampledBody from the plan's plain body options: the
% dimensions and covariates as given (did2.build forms), the envelope's
% added dimension and its covariate, the conditions entry by entry
dims = did2.build.list(body.dimensions{:});
covs = body.covariates;
if ~isempty(body.envelopeAxis)
    dims = did2.build.list(dims, did2.build.dimension(body.envelopeVariable, 2));
    covs = [covs, {did2.build.covariate(body.envelopeVariable, body.envelopeAxis, ...
        'Term', body.envelopeTerms)}];
end
args = {'Id', id, 'CreationTimestamp', ts, 'Format', body.format, 'Notes', body.notes};
nMembers = 1;
if isfield(body, 'files') && ~isempty(body.files)
    nMembers = numel(body.files);
end
if nMembers > 1
    % a chunked body's members, in order ([segment length is the time chunk])
    args = [args, {'Files', arrayfun(@(m) sprintf('body_data_%d', m), 0:nMembers - 1, ...
        'UniformOutput', false)}];
end
if isfield(body, 'compression') && ~isempty(body.compression)
    args = [args, {'Compression', body.compression}];
end
if isfield(body, 'keyIds') && ~isempty(body.keyIds)
    args = [args, {'KeyIds', body.keyIds}];
end
fields = struct();
if isfield(body, 'fields') && isstruct(body.fields) && isscalar(body.fields)
    fields = body.fields;
end
if ~isempty(covs)
    args = [args, {'Covariates', did2.build.list(covs{:})}];
end
if ~isempty(body.datumOrder)
    args = [args, {'DatumOrder', body.datumOrder}];
end
if ~isempty(body.byteOrder)
    args = [args, {'ByteOrder', body.byteOrder}];
end
if isfield(body, 'fillValue') && ~isempty(body.fillValue)
    % the row's @fill_value, checked by ndi.v2.writer.fillLiteral
    args = [args, {'FillValue', body.fillValue}];
end
if ~isempty(body.conditions)
    conds = cell(1, numel(body.conditions));
    for k = 1:numel(body.conditions)
        c = body.conditions{k};
        if isfield(c, 'term')
            conds{k} = did2.build.condition(c.variable, 'Term', c.term);
        elseif isfield(c, 'count')
            conds{k} = did2.build.condition(c.variable, 'Count', c.count);
        else
            conds{k} = did2.build.condition(c.variable, 'Value', c.numeric, 'Unit', c.unit);
        end
    end
    args = [args, {'Conditions', did2.build.list(conds{:})}];
end
if body.redundant
    fields.redundant = true;
end
if ~isempty(fieldnames(fields))
    args = [args, {'Fields', fields}];
end
doc = did2.build.sampledBody(body.owner, dims, args{:});
end

function [formProblems, listProblems] = conditionProblems(conds, chain, doc)
% a body's conditions against the registry's condition_bindings
% (did-schema binding_registry_meta.json; DID-matlab #736)
[formProblems, listProblems] = did2.schema.conditionBindingProblems(conds, chain, [], doc);
end

function out = storedStaged(db)
out = struct('label', {}, 'definition', {});
if ismember('stagedTerms', methods(db))
    out = db.stagedTerms().terms;
end
end

function m = canonicalUnits(c)
% unit node and 'name:<name>' -> the registry's canonical_unit node: the
% stand-in for a unit's quantity in [a refusal hints at its kind]
m = containers.Map('KeyType', 'char', 'ValueType', 'char');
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
    if isfield(t, 'canonical_unit') && isstruct(t.canonical_unit) && ~isempty(t.canonical_unit) ...
            && isfield(t.canonical_unit, 'node') && ~isempty(t.canonical_unit.node)
        m(char(t.node)) = char(t.canonical_unit.node);
        m(['name:' char(t.name)]) = char(t.canonical_unit.node);
    end
end
end

function c = canonicalUnit(m, t)
c = '';
if isstruct(t) && isfield(t, 'node') && ~isempty(t.node) && isKey(m, char(t.node))
    c = m(char(t.node));
elseif isstruct(t) && isfield(t, 'name') && isKey(m, ['name:' char(t.name)])
    c = m(['name:' char(t.name)]);
end
end

function out = storedBindings(db)
out = struct('variable', {}, 'kind', {}, 'value_kind', {}, 'class', {}, 'ontologies', {}, ...
    'units', {}, 'resolved_at', {}, 'field', {}, 'values', {});
if ismember('stagedBindings', methods(db))
    b = db.stagedBindings().bindings;
    for k = 1:numel(b)
        f = '';
        v = {};
        if isfield(b, 'field')
            f = b(k).field;
            v = b(k).values;
        end
        out(end+1) = struct('variable', b(k).variable, 'kind', b(k).kind, ...
            'value_kind', b(k).value_kind, 'class', {b(k).class}, 'ontologies', {b(k).ontologies}, ...
            'units', {b(k).units}, 'resolved_at', b(k).resolved_at, 'field', f, 'values', {v}); %#ok<AGROW>
    end
end
end

function out = fixedList(reg, field)
% the registered values of the fixed list FIELD ('relation': the
% binding registry's relation_bindings `relation` terms; 'entity_type':
% its entity_type_bindings, node and type): {node, name} terms, for
% ndi.v2.writer.resolveStagedBindings ([adding a value to a fixed list is a
% widening], Jess Haley, 2026-12-21). FOUND false for any other field (not
% measured: no registry list is known for it).
% Each value also carries `handle`: the row's `handle` column (Decided by
% Jess Haley, 2026-12-27 [one consistency batch], the 2026-12-27 v2 schema
% review's D1), '' where the row has none. Values are still compared by
% node (ndi.v2.writer.bindingAdmitted); the handle names the row.
out = struct('found', false, 'values', {{}});
switch char(field)
    case 'relation'
        rows = bindingRows(reg, 'relation_bindings');
        out.found = true;
        for k = 1:numel(rows)
            r = rows{k};
            if isfield(r, 'relation') && isstruct(r.relation)
                out.values{end+1} = struct('node', char(r.relation.node), 'name', char(r.relation.name), ...
                    'handle', rowHandle(r));
            end
        end
    case 'entity_type'
        rows = bindingRows(reg, 'entity_type_bindings');
        out.found = true;
        for k = 1:numel(rows)
            r = rows{k};
            if isfield(r, 'node')
                nm = '';
                if isfield(r, 'type')
                    nm = char(r.type);
                end
                out.values{end+1} = struct('node', char(r.node), 'name', nm, 'handle', rowHandle(r));
            end
        end
end
end

function h = rowHandle(r)
% a binding row's `handle` column ('' where it has none: D1)
h = '';
if isstruct(r) && isfield(r, 'handle') && (ischar(r.handle) || (isstring(r.handle) && isscalar(r.handle)))
    h = strtrim(char(r.handle));
end
end

function rows = bindingRows(reg, list)
rows = {};
if ~isstruct(reg) || ~isfield(reg, list) || isempty(reg.(list))
    return;
end
rows = reg.(list);
if isstruct(rows)
    rows = num2cell(rows);
end
rows = reshape(rows, 1, []);
end

function tf = sameVariable(a, v)
tf = false;
if ~isstruct(a)
    return;
end
an = strtrim(char(a.node));
vn = strtrim(char(v.node));
if ~isempty(an) && ~isempty(vn)
    tf = strcmp(did2.schema.curieKey(an), did2.schema.curieKey(vn));
elseif isempty(vn)
    tf = strcmpi(strtrim(char(a.name)), strtrim(char(v.name)));
end
end

function R = registeredBinding(reg, v)
% the registered binding of variable V: its subject_statement_bindings row
% (value kind, directions, ontologies) and its unit_bindings row (source
% units), as plain data for ndi.v2.writer.stagedBindings. `shapes` is the
% row's class/value-kind pairings (ndi.v2.writer.bindingShapes): one for a
% row with a top-level `class` and `value_kind`, several for a row that
% lists them in `shapes` (did-schema [shared variables are split by
% measurement], Jess Haley, 2026-12-26). `value_kind` and `class` are the
% first shape's; ndi.v2.writer.bindingShape narrows them to the pairing a
% use takes.
R = struct('found', false, 'value_kind', '', 'class', {{}}, 'units', {{}}, 'ontologies', {{}}, ...
    'values', {{}}, 'shapes', struct('class', {}, 'value_kind', {}));
for r = bindingRows(reg, 'subject_statement_bindings')
    row = r{1};
    if ~isstruct(row) || ~isfield(row, 'variable') || ~sameVariable(row.variable, v)
        continue;
    end
    R.found = true;
    R.shapes = ndi.v2.writer.bindingShapes(row);
    if ~isempty(R.shapes)
        R.value_kind = R.shapes(1).value_kind;
        R.class = R.shapes(1).class;
    end
    if isfield(row, 'ontology') && ~isempty(row.ontology)
        R.ontologies{end+1} = char(row.ontology);
    end
    if isfield(row, 'values') && ~isempty(row.values)
        vals = row.values;
        if isstruct(vals)
            vals = num2cell(vals);
        end
        for k = 1:numel(vals)
            R.values{end+1} = struct('node', char(vals{k}.node), 'name', char(vals{k}.name));
        end
    end
    if isfield(row, 'additional_roots') && ~isempty(row.additional_roots)
        extra = row.additional_roots;
        if isstruct(extra)
            extra = num2cell(extra);
        end
        for k = 1:numel(extra)
            R.ontologies{end+1} = char(extra{k}.ontology);
        end
    end
    break;
end
for r = bindingRows(reg, 'unit_bindings')
    row = r{1};
    if ~isfield(row, 'variable') || ~sameVariable(row.variable, v)
        continue;
    end
    R.found = true;
    u = row.source_units;
    if isstruct(u)
        u = num2cell(u);
    end
    for k = 1:numel(u)
        R.units{end+1} = struct('node', char(u{k}.node), 'name', char(u{k}.name));
    end
    break;
end
end

function out = boundVariables(reg, kind)
% the registered variables whose binding takes value kind KIND (in any of
% its shapes, ndi.v2.writer.bindingShapes)
out = struct('node', {}, 'name', {}, 'synonyms', {});
for r = bindingRows(reg, 'subject_statement_bindings')
    row = r{1};
    if ~isstruct(row) || ~isfield(row, 'variable')
        continue;
    end
    shapes = ndi.v2.writer.bindingShapes(row);
    if any(strcmp({shapes.value_kind}, kind))
        out(end+1) = struct('node', char(row.variable.node), 'name', char(row.variable.name), ...
            'synonyms', {{}}); %#ok<AGROW>
    end
end
end

function r = ontologyLookup(ont, label)
% T19's second step: the term ONT holds with LABEL, by ndi.ontology.lookup
% (ndi-ontology-matlab; an exact, case-insensitive label match through
% the ontology's own lookup, OLS for most)
% ONT is already written as did-schema spells it (CTX.ontologySpelling)
r = struct('state', 'unavailable', 'node', '', 'name', '', 'message', '', ...
    'query', [char(ont) ':' char(label)]);
if isempty(which('ndi.ontology.lookup')) && isempty(which('ndi.ontology'))
    r.message = 'ndi.ontology.lookup (ndi-ontology-matlab) is not on the path';
    return;
end
try
    [id, name] = ndi.ontology.lookup(r.query);
    r.state = 'found';
    r.node = char(id);
    r.name = char(name);
catch err
    r.message = err.message;
    if endsWith(err.identifier, ':NotFound')
        r.state = 'not found';
    elseif endsWith(err.identifier, ':NotUnique')
        r.state = 'several found';
    end
end
end

function p = ontologyPrefixes(spelling, spellingNames)
% what ndi.v2.writer.markUnsupported reads: ndi-ontology-matlab's
% prefix-to-ontology mappings, the prefixes ndi.ontology.lookup dispatches
% on (ndi-ontology-matlab is asked, not a copy of did-schema's prefixes:
% [lookups for every prefix did-schema knows]), and the spelling a staged
% ontology is looked up under (did-schema's synonyms, only to spell it)
p = struct('lookup', [], 'lookupMessage', '', 'spelling', spelling, ...
    'spellingNames', spellingNames);
try
    m = ndi.ontology.getPrefixOntologyMappings();
    p.lookup = reshape(arrayfun(@(x) char(x.prefix), m, 'UniformOutput', false), 1, []);
catch err
    p.lookupMessage = ['ndi-ontology-matlab''s ontology list was not read: ' err.message];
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

function spec = participationSpec()
% the `participates in` (RO:0000056) relation template; [] on a schema
% whose directed_relation binds no such relation (the writer then writes no
% participation, and an unplaced row is refused as before)
spec = [];
try
    spec = ndi.v2.writer.kindSpec('relation', struct('node', 'RO:0000056', 'name', 'participates in'));
catch
end
end

function spec = epochPlacementSpec()
% the isPartOf (schema:isPartOf) relation template an epoch row writes to
% its session; [] on a schema whose directed_relation binds no such
% relation (a new epoch is then placed only by an isPartOf row of the call)
spec = [];
try
    spec = ndi.v2.writer.kindSpec('relation', struct('node', 'schema:isPartOf', 'name', 'isPartOf'));
catch
end
end

function by = writerBy()
% the person who writes: the Writer.By setting (ndi.preferences), a name
% or an ORCID iD, empty until they fill it in ([the writer's name is a
% setting], Jess Haley, 2026-12-27). A call's By wins over it. The NDI
% Cloud login (an email) is never used for it.
by = '';
try
    by = strtrim(char(ndi.preferences.get('Writer.By')));
catch
    % an NDI without the setting: no one is recorded unless the call names them
end
end

function uid = fileUid(f)
% an attached file's uid is derived from its bytes, so a re-run with the
% same file stores the same uid and reads as unchanged
h = ndi.v2.writer.sha256hex(f, true);
uid = [h(1:16) '_' h(17:32)];
end

function [id, doc] = epochsDuring(epochs, ts)
% the time of EPOCHS (epoch ids) with no reading, "during the epoch(s)",
% shared by id with migration: for one epoch did2.convert.epochDuringTime's
% document; for several, the one did2.convert.resolveCalculationTimes'
% duringEpochs builds (its id a pure function of the sorted epoch ids,
% framed by them, origin_relation "within"). TS is the creation timestamp
% of a time the call writes.
epochs = sort(reshape(cellstr(epochs), 1, []));
if isscalar(epochs)
    doc = did2.convert.epochDuringTime(epochs{1}, '');
    id = char(did2.document.idOf(doc));
    if isstruct(doc) && isfield(doc, 'document_creation_timestamp') && ~isempty(ts)
        doc.document_creation_timestamp = char(ts);
    end
    return;
end
id = did2.convert.contentId('epochs during', struct('base', struct('id', strjoin(epochs, '|'))));
doc = did2.build.timeReference('Frame', epochs, 'Id', id, 'CreationTimestamp', char(ts), ...
    'Validate', false, 'OriginRelation', did2.convert.originRelation('within'));
end
