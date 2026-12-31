function spec = kindSpec(kind, varargin)
%KINDSPEC What the v2 writer knows about one kind of row, read from the class files.
%
%   SPEC = ndi.v2.writer.kindSpec('entity', TYPE)
%   SPEC = ndi.v2.writer.kindSpec('statement', DIRECTION, VALUEKIND, 'Variable', V)
%   SPEC = ndi.v2.writer.kindSpec('relation', RELATION)
%   SPEC = ndi.v2.writer.kindSpec('time_reference')
%   SPEC = ndi.v2.writer.kindSpec('undirected_relation', RELATION)
%   SPEC = ndi.v2.writer.kindSpec('method')
%   SPEC = ndi.v2.writer.kindSpec('coordinate_system')
%   SPEC = ndi.v2.writer.kindSpec('clock_alignment')
%   SPEC = ndi.v2.writer.kindSpec('value', VALUEKIND)
%
%   reads the class chain from the did-schema class files DID-matlab's
%   schema cache has loaded (DID_SCHEMA_PATH), so a template cannot drift
%   from the schema (did-schema docs/plans/did_v2_writer_spec.md section 9;
%   [v2 writer design], Jess Haley, 2026-12-18: "templates are generated
%   from the did-schema class files").
%
%   TYPE is an entity type, a term or its exact name in the entity_type
%   binding ('organism', 'Session', 'recording epoch', ...), or '' for a
%   template with entity_type columns. DIRECTION is 'assertion',
%   'observation', 'manipulation', 'calculation' or a named calculator;
%   VALUEKIND the value kind ('mass', 'term', 'dose', ...; '' for a
%   calculator that carries its own). 'Variable' (a term or a registered
%   name) fixes the variable and narrows its value to the binding's closed
%   list when the binding has one. A name two registered terms share is
%   refused (ndi:v2:writer:sharedTermName, naming every match): give its
%   node ([one name per term, per value list], Jess Haley, 2026-12-31). RELATION is a relation term or the exact
%   name of a bound relation, or '' for a template with relation columns.
%
%   A relation row may carry its own time inline, in the columns a
%   statement's inline time uses (time_reference.value.start.*, frame,
%   origin_id, clock_owner_id, ...), read from directed_relation's class
%   file; the time is part of the relation's key ([a relation carries its
%   own time], Jess Haley, 2026-12-27; ndi.v2.writer.plan keyOf). A
%   'time_reference' row writes a standalone time_reference document, a
%   moment many records share (an epoch's extent, the time a wiring holds
%   from), keyed by its frame, origin, origin_relation and reading (the
%   same decision).
%
%   The further kinds ([the writer's further kinds], Jess Haley,
%   2026-12-27; VH-Lab/NDI-matlab#1506), each keyed as
%   ndi.v2.writer.plan keyOf reads it:
%     'undirected_relation'  an undirected_relation (sameAs, paired with,
%                  ...): RELATION as for 'relation'. Its two ends are the
%                  repeatable edge `relatum_id`: the first in the main
%                  sheet (relatum_id, or relatum + relatum_session), the
%                  second on the `relatum_id` list sheet, as every
%                  repeatable edge is given. Keyed by its relation and the
%                  unordered pair of ends.
%     'method'     a standalone method document: keyed by its name, its
%                  term, its canonical parameters (the `parameters` list
%                  sheet, order-insensitive) and its parent_id.
%     'coordinate_system'  keyed by its referent_id and its
%                  reference_point; its axes go on the `axes` list sheet.
%     'clock_alignment'  keyed by its input_id, output_id and
%                  device_alignment_id; its polynomial is the row's value
%                  cell (polynomial.degree on the main sheet, the
%                  coefficients on the `polynomial.coefficients` sheet).
%                  Builder's choice: its `relation` is fixed to the one
%                  term its binding allows ("temporally aligned with").
%     'value'      a standalone value document of the value kind VALUEKIND
%                  ('score', 'mass', 'label', ...): a value that statements
%                  and relations name by `value_id` (a gene list, the pairs
%                  of a gene list mapping) or that covariates take their
%                  positions from (`key_id`). Its value is the row's value
%                  cell, as a statement's is; its dimensions and covariates
%                  go on their list sheets. Builder's choice (the decision
%                  leaves the key open; VH-Lab/NDI-matlab#1506): keyed by
%                  its value kind and its canonical value, the value cell
%                  as built without its source_* fields (canonical JSON:
%                  24.1 gram and 24100 milligram are one value; a re-run
%                  that writes it the other way is a new version of it),
%                  with its dimensions, its
%                  covariates and its key_id documents, in order (a
%                  covariate's `key` is a position among them). The same
%                  value given twice is one document; a changed number is a
%                  new document, not a new version (a value has no identity
%                  but its content). A value kind with a kind of its own
%                  (clock_alignment) is refused here.
%
%   'Data', true (statements; default false) adds the `@data` control
%   column: the row gives its value as an array, written as a sampled_body
%   with its pyramid levels (ndi.v2.writer.sampledData).
%   With it, a template whose schema declares sampled_body `fill_value`
%   (did-schema data_body/sampled_body.json) also has the optional
%   `@fill_value` control column, typed as declared: the one value a
%   missing chunk of the array's sampled_body holds, a literal read by the
%   statement's data_type (ndi.v2.writer.fillLiteral checks it). A row
%   gives it only with @data (ndi.v2.writer.plan).
%
%   SPEC (plain data, the same in any language):
%     kind, className, valueKind, chain  what one row writes
%     main, lists          the columns (ndi.v2.writer.columns)
%     fixed                struct array path, value: fields the template fixes
%     valueCell            the statement's own value cell ('' when none)
%     valueCellKind        the value kind that declares the value cell
%                          (did2.schema.cache.valueCellField's OWNER; ''
%                          when none): for a named calculator, whose
%                          valueKind is '', the kind its cell's units
%                          convert against (did2.convert.toCanonical)
%     identifyingEdges     the value kind's own edges ([a statement key
%                          includes its conditions and value links])
%     valueListOrdered     false when the value cell's declaration says
%                          `ordered` false: a value of several entries
%                          (its value list sheet) is then keyed as a set,
%                          else in the order given
%     datasetKeyed         an entity template whose type is keyed by dataset
%
%   An entity type is keyed by dataset + local_identifier when it is an
%   organism, a session, or a dataset-level kind
%   (ndi.v2.writer.datasetKeyedTypes: session_less_kinds, strains and
%   products;
%   [dataset-level entities are keyed by dataset], Jess Haley, 2026-12-21);
%   every other type has a `session` column, and (but a Group or a recording
%   epoch) an optional `epoch` column: the row writes `participates in` from
%   the entity to its session, or to that epoch of it (writer spec Q5; [time
%   places statements, participation places entities], Jess Haley,
%   2026-12-22). A recording epoch (EMPTY:0000383) is keyed by its session +
%   local_identifier ([recording epochs are keyed by session], Jess Haley,
%   2026-12-27): its required `session` column writes the epoch's isPartOf
%   (schema:isPartOf) that session, not a participation.
%
%   A calculation statement (its chain includes `calculation`) is keyed by
%   its inputs and its method's parameters too ([a calculation key includes
%   its inputs and parameters], Jess Haley, 2026-12-27), its inputs in the
%   order given ([calculation inputs are ordered], Jess Haley, 2026-12-27;
%   ndi.v2.writer.plan keyOf). The key does not read the `ordered` the
%   schema declares on `input_id`, so either declaration keys the same. A
%   calculation row may leave its time blank: its time is then its inputs'
%   data extent ([a calculation's time is its data's extent], Jess Haley,
%   2026-12-27; ndi.v2.writer.plan calculationTime).
%
%   Builder's choice: `data_type`, `source_data_type` and `external` are
%   derived (left out), except that a statement template with the file
%   columns has an optional `data_type` column: the element type of a
%   value whose bytes are in the attached file (a recording's pixel type,
%   uint8 or uint16). did-schema value.json declares `data_type` (its enum)
%   and its rule data_type_when_bytes needs none for an opaque body, so it
%   is never asked for; a row gives it only with @file or @location
%   (ndi.v2.writer.plan). An @data array's type is the array's, and an
%   inline value's is its value kind's: neither has the column's value.
%
%   A statement template with the file columns also has one optional
%   control column per descriptive field of the attached file's body that
%   did-schema's data_body class declares (read from the loaded class
%   files, so a field the schema does not declare has no column):
%   `@file_name`, `@size_bytes`, `@file_creation_timestamp`,
%   `@file_modification_timestamp`, `@notes`, `@content_hash` and
%   `@hash_algorithm`, each parsed by its declared type and written onto
%   the opaque_body (ndi.v2.writer.plan; Builder's choice: the names, the
%   field's own name after '@', so the body's `notes` is never the
%   statement's). The writer derives none of them from the file, except
%   the hash: a row that gives @hash_algorithm (MD5 or SHA-256) and no
%   @content_hash gets the file's hash computed.
%
%   See also ndi.v2.writer.template, ndi.v2.writer.columns.

c = did2.schema.cache.shared();
% An optional positional text argument needs a validation function:
% without one, inputParser reads text in that position as a parameter name
% ("'organism' ... does not match any parameter names").
textOrTerm = @(x) ischar(x) || isstring(x) || isstruct(x);
p = inputParser;
p.addRequired('kind', @(x) any(strcmp(char(x), {'entity', 'statement', 'relation', 'time_reference', ...
    'undirected_relation', 'method', 'coordinate_system', 'clock_alignment', 'value'})));
switch char(kind)
    case 'entity'
        p.addOptional('type', '', textOrTerm);
    case 'statement'
        p.addRequired('direction');
        p.addOptional('valueKind', '', textOrTerm);
        p.addParameter('Variable', '');
    case {'relation', 'undirected_relation'}
        p.addOptional('relation', '', textOrTerm);
    case 'value'
        p.addRequired('valueKind');
end
p.addParameter('File', true);
p.addParameter('Data', false);
p.parse(kind, varargin{:});
a = p.Results;
spec = struct('kind', char(kind), 'className', '', 'valueKind', '', 'chain', {{}}, ...
    'main', [], 'lists', [], 'fixed', struct('path', {}, 'value', {}), 'valueCell', '', 'valueCellKind', '', ...
    'identifyingEdges', {{}}, 'datasetKeyed', false);
copts = struct('valueFields', @(t) valueFields(c, t));
switch spec.kind
    case 'entity'
        spec.className = 'entity';
        if ~isempty(a.type)
            t = boundTerm(c, 'entity', 'entity_type', a.type);
            spec.fixed(end+1) = struct('path', 'entity_type', 'value', t);
            spec.datasetKeyed = any(strcmp(t.node, ndi.v2.writer.datasetKeyedTypes(c.schemaPath)));
            copts.session = ~spec.datasetKeyed;
            % a group is placed by its members, and an epoch is part of its
            % session: neither has an epoch column
            isEpoch = strcmp(t.node, 'EMPTY:0000383');
            copts.epoch = copts.session && ~strcmp(t.node, 'NCIT:C43359') && ~isEpoch;
            if isEpoch
                % [recording epochs are keyed by session]: the session
                % column writes the epoch's isPartOf its session
                copts.sessionPlacement = 'isPartOf';
            end
        else
            copts.session = true;
            copts.epoch = true;
        end
    case 'statement'
        spec.className = char(a.direction);
        spec.valueKind = char(a.valueKind);
        [cellName, ~, cellKind] = c.valueCellField(spec.className, spec.valueKind);
        spec.valueCell = char(cellName);
        spec.valueCellKind = char(cellKind);
        copts.valueCell = spec.valueCell;
        copts.file = logical(a.File);
        copts.data = logical(a.Data);
        copts.keyFirst = {'entity_id', 'entity', 'entity_session'};
        derived = {'data_type', 'source_data_type', 'external'};
        if copts.file
            % a value in an attached file: its element type is a column
            % (did-schema value.json `data_type`)
            derived = {'source_data_type', 'external'};
            copts.bodyFields = bodyFieldDefs(c);
        end
        for k = 1:numel(derived)
            spec.fixed(end+1) = struct('path', derived{k}, 'value', []);
        end
        if ~isempty(a.Variable)
            spec.fixed(end+1) = struct('path', 'variable', 'value', registeredTerm(a.Variable));
        end
        if copts.data && c.hasClass('sampled_body')
            % the @data body's fill value, as sampled_body declares it
            own = asCell(fieldOr(c.getClass('sampled_body'), 'fields'));
            for k = 1:numel(own)
                if strcmp(char(own{k}.name), 'fill_value')
                    copts.fillValue = own{k};
                end
            end
        end
    case 'relation'
        spec.className = 'directed_relation';
        copts.keyFirst = {'child_id', 'child', 'child_session', 'parent_id', 'parent', 'parent_session'};
        if ~isempty(a.relation)
            spec.fixed(end+1) = struct('path', 'relation', ...
                'value', boundTerm(c, 'directed_relation', 'relation', a.relation));
        end
    case 'time_reference'
        % a shared moment ([a relation carries its own time]: "the writer
        % gets a time_reference row for shared moments"); its frame first,
        % the key's first part
        spec.className = 'time_reference';
        copts.keyFirst = {'frame_id', 'frame', 'frame_session', 'origin_id'};
    case 'undirected_relation'
        % [the writer's further kinds]: sameAs, paired with, ...
        spec.className = 'undirected_relation';
        copts.keyFirst = {'relatum_id', 'relatum', 'relatum_session'};
        if ~isempty(a.relation)
            spec.fixed(end+1) = struct('path', 'relation', ...
                'value', boundTerm(c, 'undirected_relation', 'relation', a.relation));
        end
    case 'method'
        spec.className = 'method';
        copts.keyFirst = {'name', 'term.node', 'term.name', 'parent_id', 'parent', 'parent_session'};
    case 'coordinate_system'
        spec.className = 'coordinate_system';
        % its referent may be any document (an image, a probe, a subject):
        % it is given by referent_id
        copts.keyFirst = {'referent_id', 'reference_point.node', 'reference_point.name'};
    case 'clock_alignment'
        spec.className = 'clock_alignment';
        copts.keyFirst = {'input_id', 'output_id', 'device_alignment_id'};
        % its polynomial is one cell per row, as a statement's value is
        [cellName, ~, cellKind] = c.valueCellField(spec.className, '');
        spec.valueCell = char(cellName);
        spec.valueCellKind = char(cellKind);
        copts.valueCell = spec.valueCell;
        derived = {'data_type', 'source_data_type', 'external'};
        for k = 1:numel(derived)
            spec.fixed(end+1) = struct('path', derived{k}, 'value', []);
        end
        only = onlyTerm(c, 'clock_alignment', 'relation');
        if ~isempty(only)
            spec.fixed(end+1) = struct('path', 'relation', 'value', only);
        end
    case 'value'
        % a standalone value ([the writer's further kinds]); its class is
        % its value kind
        vk = char(a.valueKind);
        if strcmp(vk, 'clock_alignment')
            error('ndi:v2:writer:ownKind', 'A clock_alignment has its kind: kindSpec(''clock_alignment'').');
        end
        if ~c.hasClass(vk) || strcmp(vk, 'value') || ~any(strcmp(c.documentChain(vk, ''), 'value')) ...
                || any(strcmp(c.documentChain(vk, ''), 'statement'))
            error('ndi:v2:writer:notAValueKind', '"%s" is not a value kind (a class under `value`).', vk);
        end
        spec.className = vk;
        [cellName, ~, cellKind] = c.valueCellField(vk, '');
        spec.valueCell = char(cellName);
        spec.valueCellKind = char(cellKind);
        copts.valueCell = spec.valueCell;
        derived = {'data_type', 'source_data_type', 'external'};
        for k = 1:numel(derived)
            spec.fixed(end+1) = struct('path', derived{k}, 'value', []);
        end
end
spec.chain = c.documentChain(spec.className, spec.valueKind);
fields = {};
edges = {};
for k = 1:numel(spec.chain)
    s = c.getClass(spec.chain{k});
    fields = [fields, asCell(fieldOr(s, 'fields'))]; %#ok<AGROW>
    own = asCell(fieldOr(s, 'depends_on'));
    edges = [edges, own]; %#ok<AGROW>
    if ~isempty(spec.valueKind) && any(strcmp(spec.chain{k}, c.documentChain(spec.valueKind)))
        spec.identifyingEdges = [spec.identifyingEdges, cellfun(@(e) char(e.name), own, 'UniformOutput', false)];
    end
end
if strcmp(spec.kind, 'statement')
    spec.identifyingEdges = unique([spec.identifyingEdges, {'value_id'}], 'stable');
end
% a fixed field with no value is only left out (derived), not written
copts.fixed = {spec.fixed.path};
edges = mergeEdges(edges);
[spec.main, spec.lists] = ndi.v2.writer.columns(fields, edges, copts);
% a value of several entries (the value list sheet) is keyed in the order
% given, unless the value cell's declaration says `ordered` false
spec.valueListOrdered = cellOrdered(fields, spec.valueCell);
spec.fixed = spec.fixed(~cellfun(@isempty, {spec.fixed.value}));
if strcmp(spec.kind, 'statement') && ~isempty(a.Variable)
    spec = narrowValue(spec, c, spec.fixed(strcmp({spec.fixed.path}, 'variable')).value);
end
end

% ---------------------------------------------------------------------------

function out = mergeEdges(edges)
% one declaration per edge name: an edge the chain declares more than once
% (`statement`'s optional coordinate_system_id, which the `position` mixin
% declares again, required) is one edge, read together as did2.build and
% the cache's required-edge check read the chain's declarations: required
% when any declaration requires it, repeatable when any says `multiple`,
% and documented by the declaration that requires it (else the first).
% Two columns for one edge would give the build the edge twice
% (did2:build:repeatedEdge).
out = {};
names = {};
for k = 1:numel(edges)
    e = edges{k};
    at = find(strcmp(names, char(e.name)), 1);
    if isempty(at)
        out{end+1} = e; %#ok<AGROW>
        names{end+1} = char(e.name); %#ok<AGROW>
        continue;
    end
    m = out{at};
    if isTrue(e, 'mustBeNonEmpty') && ~isTrue(m, 'mustBeNonEmpty')
        m.mustBeNonEmpty = true;
        if isfield(e, 'documentation'), m.documentation = e.documentation; end
    end
    if isTrue(e, 'multiple')
        m.multiple = true;
    end
    out{at} = m;
end
end

function tf = isTrue(e, name)
tf = isfield(e, name) && ~isempty(e.(name)) && logical(e.(name)(1));
end

function tf = cellOrdered(fields, cellName)
% false only when the value cell's field declaration says `ordered` false
tf = true;
for k = 1:numel(fields)
    d = fields{k};
    if ~isempty(cellName) && strcmp(char(d.name), cellName) && isfield(d, 'ordered') ...
            && ~isempty(d.ordered) && ~logical(d.ordered(1))
        tf = false;
    end
end
end

function f = valueFields(c, t)
f = {};
if ~c.hasClass(t)
    return;
end
s = c.getClass(t);
own = asCell(fieldOr(s, 'fields'));
for k = 1:numel(own)
    if strcmp(char(own{k}.name), t) && isfield(own{k}, 'fields')
        f = own{k}.fields;
        return;
    end
end
end

function t = boundTerm(c, className, fieldName, given)
% a term of a bound field's closed list, by node or exact name
s = c.getClass(className);
own = asCell(fieldOr(s, 'fields'));
values = [];
for k = 1:numel(own)
    if strcmp(char(own{k}.name), fieldName)
        values = own{k}.constraints.binding.values;
    end
end
if iscell(values)
    values = [values{:}];
end
if isstruct(given)
    node = char(given.node);
    name = '';
else
    node = '';
    name = char(given);
end
hit = [];
if ~isempty(node)
    hit = find(strcmp({values.node}, node), 1);
end
if isempty(hit) && ~isempty(name)
    hit = find(strcmp({values.name}, name) | strcmp({values.node}, name), 1);
end
if isempty(hit)
    error('ndi:v2:writer:unknownTerm', '"%s" is not in the %s binding of %s (%s).', ...
        [node name], fieldName, className, strjoin({values.name}, ', '));
end
t = struct('node', char(values(hit).node), 'name', char(values(hit).name));
end

function t = onlyTerm(c, className, fieldName)
% the one term a bound field's closed list holds ([] when it holds other
% than one, and the field is then a column)
t = [];
s = c.getClass(className);
own = asCell(fieldOr(s, 'fields'));
for k = 1:numel(own)
    if strcmp(char(own{k}.name), fieldName) && isfield(own{k}, 'constraints') ...
            && isstruct(own{k}.constraints) && isfield(own{k}.constraints, 'binding') ...
            && isfield(own{k}.constraints.binding, 'values')
        v = own{k}.constraints.binding.values;
        if iscell(v)
            v = [v{:}];
        end
        if numel(v) == 1
            t = struct('node', char(v.node), 'name', char(v.name));
        end
    end
end
end

function t = registeredTerm(given)
% the registered form of a statement's fixed variable. A name two registered
% terms share has no one node ([one name per term, per value list], Jess
% Haley, 2026-12-31; VH-Lab/NDI-matlab#1577): it is refused, naming every
% match, and no node is picked for it
if isstruct(given)
    t = struct('node', char(given.node), 'name', char(given.name));
else
    t = struct('node', '', 'name', char(given));
end
ix = did2.schema.termIndex();
if ~ix.present
    return;
end
if isempty(t.node)
    [rows, listed] = ndi.v2.termsNamed(t.name, ix);
    if numel(rows) > 1
        error('ndi:v2:writer:sharedTermName', ...
            '"%s" names several terms; give the node: %s.', t.name, listed);
    elseif isscalar(rows)
        t = struct('node', char(rows{1}.node), 'name', char(rows{1}.name));
    end
elseif isempty(t.name)
    k = did2.schema.curieKey(t.node);
    if isKey(ix.byNode, k)
        t.name = char(ix.byNode(k).name);
    end
end
end

function spec = narrowValue(spec, c, variable)
% the variable's binding's closed list narrows the value's term columns
rows = asCell(fieldOr(c.bindingRegistry, 'subject_statement_bindings'));
for k = 1:numel(rows)
    r = rows{k};
    if isfield(r, 'variable') && isstruct(r.variable) && strcmp(char(r.variable.node), variable.node) ...
            && isfield(r, 'values') && ~isempty(r.values)
        v = r.values;
        if iscell(v)
            v = [v{:}];
        end
        for m = 1:numel(spec.main)
            if ~isempty(spec.main(m).term) && strncmp(spec.main(m).term, spec.valueCell, numel(spec.valueCell)) ...
                    && isempty(spec.main(m).allowed)
                spec.main(m).allowed = v;
            end
        end
    end
end
end

function v = fieldOr(s, name)
v = [];
if isstruct(s) && isfield(s, name)
    v = s.(name);
end
end

function c = asCell(x)
if isempty(x)
    c = {};
elseif iscell(x)
    c = reshape(x, 1, []);
else
    c = num2cell(reshape(x, 1, []));
end
end

function defs = bodyFieldDefs(c)
% the declarations of the attached file's descriptive fields, as the
% opaque_body chain declares them (did-schema data_body.json); a name the
% loaded schema does not declare is left out
names = ndi.v2.writer.bodyFieldNames();
defs = {};
if ~c.hasClass('opaque_body')
    return;
end
chain = c.documentChain('opaque_body', '');
for k = 1:numel(chain)
    own = asCell(fieldOr(c.getClass(chain{k}), 'fields'));
    for m = 1:numel(own)
        if any(strcmp(char(own{m}.name), names))
            defs{end+1} = own{m}; %#ok<AGROW>
        end
    end
end
end
