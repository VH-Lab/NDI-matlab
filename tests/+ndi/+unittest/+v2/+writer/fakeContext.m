function [ctx, store] = fakeContext(store, staged, stagedBindings)
%FAKECONTEXT An in-memory stand-in for the database and schema ndi.v2.writer.plan reads.
%
%   [CTX, STORE] = ndi.unittest.v2.writer.fakeContext() returns a CTX with
%   every handle ndi.v2.writer.plan reads, over STORE, a containers.Map
%   (a handle) from id to body; ndi.unittest.v2.writer.fakeApply writes a
%   plan's WRITES into it as a commit would. It is plain code, so the plan's
%   stages are tested without a database (and the same cases port to
%   NDI-python). The term registry is a handful of terms. Units convert
%   through did2.convert.toCanonical itself (ctx.toCanonical, with
%   'OnRefusal', 'empty', as ndi.v2.writer.context passes it), reading the
%   loaded did-schema registry ([units convert through the registry]);
%   without DID-matlab's toCanonical on the path a stand-in converts gram
%   (1), milligram (0.001) and kilogram (1000) to a mass's grams and refuses
%   everything else. The unit terms millimetre, percent, molar and gram per
%   litre are registered too, kept out of ctx.similar's list. Person (NCIT:C25190),
%   Organism Strain (NCIT:C14419), Product (schema:Product) and Study
%   (NCIT:C63536) are the dataset-level kinds (ctx.datasetKeyed, with
%   organisms and sessions; a recording epoch is keyed by its session:
%   [recording epochs are keyed by session], Jess Haley, 2026-12-27). A session's members are the entities a
%   stored placing relation (participates in, part of, or isPartOf) names as
%   child with the session as parent, and, upward, with an epoch of the
%   session as parent; a group is in its members' sessions (ctx.sessionsOf). ctx.participation is the
%   `participates in` relation template (ndi.v2.writer.kindSpec, read from
%   the loaded class files) a session-keyed entity row writes;
%   ctx.epochPlacement the isPartOf template an epoch row writes to its
%   session. STAGED (optional) is the database's
%   staged-term list ctx.stagedTerms returns (a struct array: label,
%   definition); ctx.similar ranks the registry's terms with
%   ndi.v2.writer.similarTerms, "body mass" being a synonym of Body Weight.
%   Bindings: Body Weight takes mass, observations, in gram or milligram;
%   species takes a term, assertions, from NCBITaxon; fasting has none;
%   radius (PATO:0002390) takes a length, observations, in pixel or second.
%   STAGEDBINDINGS (optional) is the database's staged-binding list.
%   ctx.ontologyLookup knows NCBITaxon's "house mouse" (NCBITaxon:10090) and
%   finds several "zebra mouse"; everything else is not found.
%   ctx.ontologyPrefixes looks up NCBITaxon, CL and EMPTY (the shape
%   ndi.v2.writer.context returns: ndi-ontology-matlab's list only). Equipment
%   Type takes assertions of a term from a fixed list (microscope).
%   "shaped test variable" (EMPTY:9999001, a test-only term) is bound with
%   two class/value-kind pairings in `shapes` (did-schema [shared variables
%   are split by measurement]): assertions of a term, and observations of
%   a mass, read from a registry row by ndi.v2.writer.bindingShapes as
%   ndi.v2.writer.context reads it.
%   The terms the further kinds' cases name (paired with, sameAs,
%   temporally aligned with, Spike sorting, the reference point and axis
%   terms, intercept and slope) are registered, kept out of ctx.similar's
%   list.
%   The origin relation "happens during" (RO:0002092) is registered for
%   the time rows, kept out of ctx.similar's list too. ctx.candidates finds
%   a stored time_reference by its frame, an undirected_relation by either
%   end, a coordinate_system by its referent, a clock_alignment by its
%   input and a method by its name (every method for ''); ctx.entitiesOf
%   the stored entities of a type, in the dataset or in one session. Units'
%   canonical units: gram, milligram and kilogram convert to om:gram,
%   second to itself, metre and micrometre to om:metre, pixel to itself;
%   frame has none.
%
%   ctx.kindDefining ([kind-defining statements]): species states an
%   organism's kind and Equipment Type a device's (ndi.v2.writer.kindDefining
%   over a literal registry in the kind_defining / kind_of spelling).
%
%   See also ndi.v2.writer.plan, ndi.unittest.v2.writer.fakeApply.

if nargin < 1 || isempty(store)
    store = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
if nargin < 2 || isempty(staged)
    staged = struct('label', {}, 'definition', {});
end
if nargin < 3 || isempty(stagedBindings)
    stagedBindings = struct('variable', {}, 'kind', {}, 'value_kind', {}, 'class', {}, ...
        'ontologies', {}, 'units', {}, 'resolved_at', {});
end
reg = {'NCIT:C81328', 'Body Weight'; 'om:gram', 'gram'; 'om:milligram', 'milligram'; ...
    'om:kilogram', 'kilogram'; ...
    'NCBITaxon:10090', 'Mus musculus'; 'NCBITaxon:1', 'species'; 'ZECO:0000114', 'fasting'; ...
    'RO:0002350', 'member of'; 'RO:0000056', 'participates in'; 'BFO:0000050', 'part of'; ...
    'EMPTY:0000593', 'alternative for'; 'EDAM:format_3591', 'TIFF'; ...
    'om:second-Time', 'second'; 'EMPTY:0000260', 'frame'; 'NCIT:C14238', 'Mus musculus'; ...
    'NCIT:C178920', 'Equipment Type'; 'OBI:0400169', 'microscope'};
ctx = struct();
ctx.scopeId = 'aaaaaaaaaaaaaaaa_dataset000000001';
ctx.findLocal = @(local, sid) findLocal(store, local, sid);
ctx.get = @(id) getBody(store, id);
ctx.currentVersion = @(id) versionOf(store(id));
ctx.candidates = @(kind, id) candidates(store, kind, id);
ctx.entitiesOf = @(node, sid) entitiesOf(store, node, sid);
ctx.dependents = @(id) dependents(store, id);
% the pyramid terms (did-schema [the pyramid reduction terms], [the
% statistics a pyramid level names]), what an @data body writes and the
% dimension terms the tests name are registered too, but kept out of ctx.similar's list, so the similar-term
% cases are unchanged
ctx.terms = @(t) terms([reg; pyramidTerms(); shapedTerms(); dataBodyTerms(); unitTerms(); timeTerms(); ...
    furtherKindTerms(); scaleTerms()], t);
ctx.stagedTerms = @() staged;
regTerms = struct('node', reg(:, 1)', 'name', reg(:, 2)', 'synonyms', {{}});
regTerms(strcmp({regTerms.name}, 'Body Weight')).synonyms = {'body mass'};
ctx.similar = @(label) ndi.v2.writer.similarTerms(label, regTerms);
ctx.binding = @(v) binding(v);
ctx.boundVariables = @(kind) boundVariables(kind);
ctx.stagedBindings = @() stagedBindings;
ctx.ontologyLookup = @(ont, label) ontologyLookup(ont, label);
ctx.ontologyPrefixes = @() struct('lookup', {{'NCBITaxon', 'CL', 'EMPTY'}}, 'lookupMessage', '');
ctx.canonicalUnit = @(t) canonicalUnit(t);
if ~isempty(which('did2.convert.toCanonical'))
    ctx.toCanonical = @(v, u, kind) did2.convert.toCanonical(v, u, kind, 'OnRefusal', 'empty');
else
    ctx.toCanonical = @(v, u, kind) massOnly(v, u, kind);
end
ctx.build = @(spec, fields, edges, id, ts, body, varargin) build(spec, fields, edges, id, ts, body);
ctx.placing = {'RO:0000056', 'BFO:0000050'};
ctx.sessionsOf = @(id) sessionsOf(store, id);
ctx.participation = ndi.v2.writer.kindSpec('relation', 'participates in');
ctx.groupTypes = {'NCIT:C43359'};
ctx.membership = 'RO:0002350';
ctx.epochType = 'EMPTY:0000383';
ctx.epochPlacing = {'schema:isPartOf'};
ctx.epochPlacement = ndi.v2.writer.kindSpec('relation', 'isPartOf');
ctx.datasetKeyed = datasetKeyed();
ctx.fileUid = @(f) fileUid(f);
if ~isempty(which('did2.schema.conditionBindingProblems'))
    % the registry's condition_bindings rows, as did-schema main holds them
    ctx.conditionProblems = @(conds, chain, doc) ...
        did2.schema.conditionBindingProblems(conds, chain, conditionRegistry(), doc);
end
% the kind-defining rows ([kind-defining statements], Jess Haley,
% 2026-12-27), read by ndi.v2.writer.kindDefining as ndi.v2.writer.context
% reads the registry: species states an organism's kind, Equipment Type a
% device's
ctx.kindDefining = ndi.v2.writer.kindDefining(kindRegistry());
ctx.now = '2026-12-21T10:00:00.000Z';
% a calculation's shared "during the epoch(s)" time, with migration's id
% (did2.convert.contentId, as did2.convert.epochDuringTime and
% resolveCalculationTimes mint it) and a plain body
ctx.epochsDuring = @(epochs, ts) epochsDuring(epochs, ts);
ctx.by = 'tester';
end

function reg = kindRegistry()
% a binding registry holding the two kind rows the fake's terms name, in the
% spelling of did-schema#710 (kind_defining, kind_of), and the entity types
% they name; Body Weight is a row that is not kind-defining
reg = struct();
reg.subject_statement_bindings = { ...
    struct('variable', struct('node', 'NCBITaxon:1', 'name', 'species'), 'class', 'assertion', ...
        'value_kind', 'term', 'kind_defining', true, 'kind_of', 'organism'), ...
    struct('variable', struct('node', 'NCIT:C178920', 'name', 'Equipment Type'), 'class', 'assertion', ...
        'value_kind', 'term', 'kind_defining', true, 'kind_of', 'device'), ...
    struct('variable', struct('node', 'NCIT:C81328', 'name', 'Body Weight'), 'class', 'observation', ...
        'value_kind', 'mass', 'kind_defining', false)};
reg.entity_type_bindings = { ...
    struct('type', 'organism', 'handle', 'organism', 'node', 'COB:0000022'), ...
    struct('type', 'device', 'handle', 'device', 'node', 'COB:0001300'), ...
    struct('type', 'Session', 'handle', 'session', 'node', 'NCIT:C67447')};
end

function [id, doc] = epochsDuring(epochs, ts)
epochs = sort(reshape(cellstr(epochs), 1, []));
if isscalar(epochs)
    id = did2.convert.contentId('epoch during', struct('base', struct('id', epochs{1})));
else
    id = did2.convert.contentId('epochs during', struct('base', struct('id', strjoin(epochs, '|'))));
end
deps = struct('name', repmat({'frame_id'}, 1, numel(epochs)), 'document_id', epochs);
doc = struct('document_class', struct('class_name', 'time_reference', ...
    'superclasses', struct('class_name', {'document'})), 'depends_on', deps, 'id', id, ...
    'document_creation_timestamp', ts, ...
    'origin_relation', struct('node', 'RO:0002092', 'name', 'happens during'));
end

function n = datasetKeyed()
% not the recording epoch (EMPTY:0000383): [recording epochs are keyed by session]
n = {'COB:0000022', 'NCIT:C67447', 'NCIT:C25190', 'NCIT:C14419', 'schema:Product', ...
    'NCIT:C63536'};
end

function out = findLocal(store, local, sid)
out = struct('id', {});
% dataset-keyed: organisms, sessions and the dataset-level kinds
% (here Person, Organism Strain and Product) ([dataset-level entities are keyed by dataset])
ds = datasetKeyed();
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

function s = sessionsOf(store, id, depth)
% the parents of ID's placing relations, and upward their parents (an entity
% that participates in an epoch is in the epoch's session)
if nargin < 3
    depth = 0;
end
s = {};
if depth > 3
    return;
end
ks = keys(store);
for k = 1:numel(ks)
    b = store(ks{k});
    if strcmp(b.document_class.class_name, 'directed_relation') && ...
            any(strcmp(b.relation.node, {'RO:0000056', 'BFO:0000050', 'schema:isPartOf'})) && ...
            strcmp(edge(b, 'child_id'), id)
        p = edge(b, 'parent_id');
        s = [s, {p}, sessionsOf(store, p, depth + 1)]; %#ok<AGROW>
    elseif strcmp(b.document_class.class_name, 'directed_relation') && ...
            strcmp(b.relation.node, 'RO:0002350') && strcmp(edge(b, 'parent_id'), id)
        % a group follows its members
        s = [s, sessionsOf(store, edge(b, 'child_id'), depth + 1)]; %#ok<AGROW>
    end
end
s = unique(s, 'stable');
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

function ids = edges(b, name)
% every target of edge NAME (a repeatable edge such as frame_id)
ids = {};
for k = 1:numel(b.depends_on)
    if strcmp(b.depends_on(k).name, name)
        ids{end+1} = b.depends_on(k).document_id; %#ok<AGROW>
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
switch kind
    case 'relation'
        name = 'child_id';
    case 'time_reference'
        name = 'frame_id';   % a shared time, by its frame
    case 'undirected_relation'
        name = 'relatum_id';
    case 'coordinate_system'
        name = 'referent_id';
    case 'clock_alignment'
        name = 'input_id';
end
if strcmp(kind, 'value')
    % a standalone value, by its class (the value kind): the documents of
    % that class itself
    ks = keys(store);
    for k = 1:numel(ks)
        b = store(ks{k});
        if strcmp(b.document_class.class_name, id)
            c{end+1} = b; %#ok<AGROW>
        end
    end
    return;
end
if strcmp(kind, 'frameless_time')
    % a time_reference whose start or end datetime is ID (the plan keeps
    % the frameless ones)
    ks = keys(store);
    for k = 1:numel(ks)
        b = store(ks{k});
        if strcmp(b.document_class.class_name, 'time_reference') && isfield(b, 'value') ...
                && isstruct(b.value) && (readingIs(b.value, 'start', id) || readingIs(b.value, 'end', id))
            c{end+1} = b; %#ok<AGROW>
        end
    end
    return;
end
% the classes found only as themselves (an inline time names its frame by
% the same edge; a calculation names its inputs by input_id)
own = {'time_reference', 'undirected_relation', 'coordinate_system', 'clock_alignment', 'method'};
ks = keys(store);
for k = 1:numel(ks)
    b = store(ks{k});
    if any(strcmp(kind, own)) && ~strcmp(b.document_class.class_name, kind)
        continue;
    end
    if strcmp(kind, 'method')
        % a method by its name; every one for ''
        nm = '';
        if isfield(b, 'name')
            nm = strtrim(char(b.name));
        end
        if isempty(id) || strcmp(nm, id)
            c{end+1} = b; %#ok<AGROW>
        end
    elseif any(strcmp(edges(b, name), id)) && ~isempty(id)
        c{end+1} = b; %#ok<AGROW>
    end
end
end

function c = entitiesOf(store, node, sid)
% the stored entities of type NODE: every one for SID '', else those in
% session SID
c = {};
ks = keys(store);
for k = 1:numel(ks)
    b = store(ks{k});
    if ~strcmp(b.document_class.class_name, 'entity') || ~isfield(b, 'entity_type') ...
            || ~strcmp(b.entity_type.node, node)
        continue;
    end
    if isempty(sid) || any(strcmp(sessionsOf(store, ks{k}), sid))
        c{end+1} = b; %#ok<AGROW>
    end
end
end

function tf = readingIs(v, e, text)
tf = isfield(v, e) && isstruct(v.(e)) && isfield(v.(e), 'datetime') ...
    && strcmp(strtrim(char(v.(e).datetime)), text);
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

function [v, u, c] = massOnly(v, unit, kind)
% the stand-in for did2.convert.toCanonical when DID-matlab's is not on the
% path: gram, milligram and kilogram into a mass's grams; all else refused
u = [];
c = struct('field', '', 'factor', [], 'source_value', v, 'source_unit', unit, ...
    'reason', '', 'identifier', '');
f = [];
if isstruct(unit) && isfield(unit, 'node')
    switch strtrim(char(unit.node))
        case 'om:gram'
            f = 1;
        case 'om:milligram'
            f = 0.001;
        case 'om:kilogram'
            f = 1000;
    end
end
if isempty(f) || ~strcmp(kind, 'mass')
    v = [];
    c.reason = 'the stand-in converts only gram, milligram and kilogram into a mass';
    c.identifier = 'did2:convert:toCanonical:unknownUnit';
    return;
end
v = double(v) * f;
u = struct('node', 'om:gram', 'name', 'gram');
c.field = 'grams';
c.factor = f;
end

function [doc, code, msg] = build(spec, fields, edges, id, ts, body)
code = '';
msg = '';
if ~isempty(body) && isfield(body, 'class') && strcmp(body.class, 'sampled_body')
    dims = body.dimensions;
    covs = body.covariates;
    if ~isempty(body.envelopeAxis)
        dims{end+1} = struct('term', body.envelopeVariable, 'n', 2);
        covs{end+1} = struct('variable', body.envelopeVariable, 'along', body.envelopeAxis, ...
            'term', body.envelopeTerms);
    end
    doc = struct('document_class', struct('class_name', 'sampled_body', ...
        'superclasses', struct('class_name', {'data_body', 'data', 'document'})), ...
        'depends_on', struct('name', 'owner_id', 'document_id', body.owner), ...
        'id', id, 'document_creation_timestamp', ts, 'format', body.format, ...
        'dimensions', {dims}, 'covariates', {covs}, 'conditions', {body.conditions}, ...
        'redundant', logical(body.redundant), 'notes', body.notes, ...
        'datum_order', body.datumOrder, 'byte_order', body.byteOrder, ...
        'files', struct('file_list', {{'body_data_0'}}, 'file_info', struct('name', 'body_data_0', ...
        'locations', struct('uid', body.uid, 'location', body.file, 'ingest', 1, ...
        'delete_original', double(body.deleteOriginal), 'location_type', 'file', 'parameters', ''))));
    if isfield(body, 'fillValue') && ~isempty(body.fillValue)
        doc.fill_value = body.fillValue;   % as did2.build.sampledBody 'FillValue'
    end
    return;
end
if ~isempty(body)
    % ingested unless the row gave @location (body.ingest false), as
    % ndi.setup.V2.attachFile records it
    ingest = double(~isfield(body, 'ingest') || isempty(body.ingest) || logical(body.ingest));
    doc = struct('document_class', struct('class_name', 'opaque_body', ...
        'superclasses', struct('class_name', {'data_body', 'data', 'document'})), ...
        'depends_on', struct('name', 'owner_id', 'document_id', body.owner), ...
        'id', id, 'document_creation_timestamp', ts, 'format', body.format, ...
        'files', struct('file_list', {{'body_data_0'}}, 'file_info', struct('name', 'body_data_0', ...
        'locations', struct('uid', body.uid, 'location', body.file, 'ingest', ingest, 'delete_original', 0, ...
        'location_type', 'file', 'parameters', ''))));
    % the file's descriptive fields as the row gives them (@file_name, ...)
    if isfield(body, 'fields') && isstruct(body.fields)
        names = fieldnames(body.fields);
        for k = 1:numel(names)
            doc.(names{k}) = body.fields.(names{k});
        end
    end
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

function R = binding(v)
R = struct('found', false, 'value_kind', '', 'class', {{}}, 'units', {{}}, 'ontologies', {{}});
switch strtrim(char(v.node))
    case 'NCIT:C81328'
        R = struct('found', true, 'value_kind', 'mass', 'class', {{'observation'}}, ...
            'units', {{struct('node', 'om:gram', 'name', 'gram'), ...
                       struct('node', 'om:milligram', 'name', 'milligram')}}, 'ontologies', {{}});
    case 'PATO:0002390'
        % a radius, counted in pixels or given in seconds (a unit that
        % does not convert to a length, for the refused case)
        R = struct('found', true, 'value_kind', 'length', 'class', {{'observation'}}, ...
            'units', {{struct('node', 'om:pixel', 'name', 'pixel'), ...
                       struct('node', 'om:second-Time', 'name', 'second')}}, 'ontologies', {{}});
    case 'NCBITaxon:1'
        R = struct('found', true, 'value_kind', 'term', 'class', {{'assertion'}}, ...
            'units', {{}}, 'ontologies', {{'NCBITaxon'}});
    case 'NCIT:C178920'
        R = struct('found', true, 'value_kind', 'term', 'class', {{'assertion'}}, 'units', {{}}, ...
            'ontologies', {{}}, 'values', {{struct('node', 'OBI:0400169', 'name', 'microscope')}});
    case 'EMPTY:9999001'
        % a row that lists its pairings in `shapes`, as did-schema#648's
        % neural response row does; one `class` a name, one a list
        row = jsondecode(['{"variable": {"node": "EMPTY:9999001", "name": "shaped test variable"}, ' ...
            '"shapes": [{"class": "assertion", "value_kind": "term"}, ' ...
            '{"class": ["observation"], "value_kind": "mass"}], ' ...
            '"kind_defining": false, "term_valued": false}']);
        shapes = ndi.v2.writer.bindingShapes(row);
        R = struct('found', true, 'value_kind', shapes(1).value_kind, 'class', {shapes(1).class}, ...
            'units', {{}}, 'ontologies', {{}}, 'shapes', shapes);
end
if ~isfield(R, 'values')
    R.values = {};
end
end

function c = canonicalUnit(t)
% the registry's canonical unit: the stand-in for a unit's quantity
switch strtrim(char(t.node))
    case {'om:gram', 'om:milligram', 'om:kilogram'}
        c = 'om:gram';
    case 'om:second-Time'
        c = 'om:second-Time';
    case {'om:metre', 'om:micrometre'}
        c = 'om:metre';
    case 'om:pixel'
        c = 'om:pixel';
    otherwise
        c = '';   % frame: no canonical unit
end
end

function out = boundVariables(kind)
out = struct('node', {}, 'name', {}, 'synonyms', {});
if strcmp(kind, 'mass')
    out = struct('node', 'NCIT:C81328', 'name', 'Body Weight', 'synonyms', {{}});
elseif strcmp(kind, 'term')
    out = struct('node', 'NCBITaxon:1', 'name', 'species', 'synonyms', {{}});
end
end

function r = ontologyLookup(ont, label)
r = struct('state', 'not found', 'node', '', 'name', '', 'message', '');
if strcmp(ont, 'NCBITaxon') && strcmp(label, 'house mouse')
    r = struct('state', 'found', 'node', 'NCBITaxon:10090', 'name', 'Mus musculus', 'message', '');
elseif strcmp(ont, 'NCBITaxon') && strcmp(label, 'zebra mouse')
    r.state = 'several found';
end
end

function uid = fileUid(f)
% a uid from the file's bytes (as ndi.v2.writer.context's sha256), so
% the same bytes give the same uid and changed bytes another
fid = fopen(f, 'r');
if fid < 0
    uid = ['f' repmat('0', 1, 15) '_' repmat('0', 1, 16)];
    return;
end
b = double(fread(fid, Inf, 'uint8'));
fclose(fid);
w = mod((1:numel(b))', 65521) + 1;
h1 = mod(sum(b .* w), 2^40);
h2 = mod(sum(b .* w .^ 2), 2^40) + numel(b);
uid = [sprintf('%016x', h1) '_' sprintf('%016x', mod(h2, 2^52))];
end

function r = shapedTerms()
% the test-only variable bound with `shapes` (kept out of ctx.similar's list)
r = {'EMPTY:9999001', 'shaped test variable'};
end

function r = timeTerms()
% the origin relation a time row names ([a relation carries its own time]),
% kept out of ctx.similar's list so the similar-term cases are unchanged
r = {'RO:0002092', 'happens during'};
end

function r = furtherKindTerms()
% the terms the further kinds' cases name ([the writer's further kinds];
% did-schema main schemas/registry/did_v2_term_registry.json), kept out of
% ctx.similar's list so the similar-term cases are unchanged
r = {'EMPTY:0000380', 'paired with'; 'owl:sameAs', 'sameAs'; ...
    'EMPTY:0000440', 'temporally aligned with'; 'wikidata:Q2003571', 'Spike sorting'; ...
    'NCIT:C179711', 'Cannot Be Determined'; 'EMPTY:0000310', 'image upper-left corner'; ...
    'STATO:0000006', 'x-axis'; 'STATO:0000008', 'y-axis'; 'EMPTY:0000311', 'image right'; ...
    'EMPTY:0000312', 'image down'; 'STATO:0000657', 'intercept'; 'STATO:0000656', 'slope'};
end

function r = scaleTerms()
% a length counted in pixels (TestWriterScaleDerivedLength: the Haley patch
% radius, did-schema main schemas/registry/did_v2_term_registry.json), kept
% out of ctx.similar's list
r = {'PATO:0002390', 'radius'; 'om:pixel', 'pixel'};
end

function r = unitTerms()
% units the unit-conversion cases name (did-schema main
% schemas/registry/did_v2_term_registry.json), kept out of ctx.similar's list
r = {'om:millimetre', 'millimetre'; 'om:percent', 'percent'; 'om:molar', 'molar'; ...
    'om:gramPerLitre', 'gram per litre'};
end

function r = dataBodyTerms()
% terms an @data cell's dimensions and covariates name in the tests
% (did-schema main schemas/registry/did_v2_term_registry.json), checked
% like every other term ([dimension terms go through the term check])
r = {'EMPTY:0000309', 'video frame'; 'NCIT:C32221', 'Body Part'; 'NCIT:C44465', 'Coordinate'; ...
    'STATO:0000006', 'x-axis'; 'STATO:0000008', 'y-axis'; 'om:micrometre', 'micrometre'};
end

function r = pyramidTerms()
r = {'STATO:0000039', 'statistic'; 'NCIT:C53319', 'Arithmetic Mean'; 'NCIT:C25564', 'Maximum'; ...
    'STATO:0000151', 'maximum observed value'; 'STATO:0000150', 'minimum observed value'; 'NCIT:C25697', 'Sum'; 'NCIT:C53320', 'Mode'; ...
    'wikidata:Q4202129', 'nearest-neighbor interpolation'; 'NCIT:C28007', 'Median'; ...
    'EMPTY:0000595', 'anti-aliased decimation'; 'EMPTY:0000596', 'filter type'; ...
    'EMPTY:0000394', 'filter order'; 'NCIT:C94895', 'Filter Cutoff Frequency'; ...
    'om:hertz', 'hertz'; 'wikidata:Q1018162', 'Butterworth filter'; ...
    'wikidata:Q117785', 'Finite Impulse Response filter'; 'om:Time', 'time'; ...
    'EDAM:format_2333', 'Binary format'; 'NCIT:C53322', 'Standard Deviation'};
end

function reg = conditionRegistry()
% did-schema main schemas/registry/binding_registry_meta.json
% condition_bindings ([the statistics a pyramid level names], [a decimated
% level names its filter], Jess Haley, 2026-12-26), as jsondecode reads it
t = @(n, m) struct('node', n, 'name', m);
statistic = t('STATO:0000039', 'statistic');
decimation = t('EMPTY:0000595', 'anti-aliased decimation');
needs = struct('variable', statistic, 'values', decimation);
stats = [t('NCIT:C53319', 'Arithmetic Mean'), t('NCIT:C25564', 'Maximum'), ...
    t('STATO:0000151', 'maximum observed value'), ...
    t('STATO:0000150', 'minimum observed value'), t('NCIT:C25697', 'Sum'), ...
    t('NCIT:C53320', 'Mode'), t('wikidata:Q4202129', 'nearest-neighbor interpolation'), ...
    decimation, t('NCIT:C28007', 'Median')];
types = [t('wikidata:Q1018162', 'Butterworth filter'), t('EMPTY:0000387', 'Chebyshev type I filter'), ...
    t('EMPTY:0000388', 'Chebyshev type II filter'), t('wikidata:Q1051541', 'elliptic filter'), ...
    t('wikidata:Q830123', 'Bessel filter'), t('wikidata:Q117785', 'Finite Impulse Response filter')];
rows = { ...
    struct('variable', statistic, 'class', 'data_body', 'value_form', 'term', 'values', stats, ...
        'values_when', struct('field', 'redundant', 'equals', true)), ...
    struct('variable', t('EMPTY:0000596', 'filter type'), 'class', 'data_body', 'value_form', 'term', ...
        'values', types, 'requires_condition', needs, 'required', true), ...
    struct('variable', t('EMPTY:0000394', 'filter order'), 'class', 'data_body', 'value_form', 'count', ...
        'requires_condition', needs, 'required', true), ...
    struct('variable', t('NCIT:C94895', 'Filter Cutoff Frequency'), 'class', 'data_body', ...
        'value_form', 'numeric', 'requires_condition', needs, 'required', true)};
reg = struct('condition_bindings', {rows});
end
