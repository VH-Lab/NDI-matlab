function spec = kindSpec(kind, varargin)
%KINDSPEC What the v2 writer knows about one kind of row, read from the class files.
%
%   SPEC = ndi.v2.writer.kindSpec('entity', TYPE)
%   SPEC = ndi.v2.writer.kindSpec('statement', DIRECTION, VALUEKIND, 'Variable', V)
%   SPEC = ndi.v2.writer.kindSpec('relation', RELATION)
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
%   list when the binding has one. RELATION is a relation term or the exact
%   name of a bound relation, or '' for a template with relation columns.
%
%   SPEC (plain data, the same in any language):
%     kind, className, valueKind, chain  what one row writes
%     main, lists          the columns (ndi.v2.writer.columns)
%     fixed                struct array path, value: fields the template fixes
%     valueCell            the statement's own value cell ('' when none)
%     identifyingEdges     the value kind's own edges ([a statement key
%                          includes its conditions and value links])
%     orderInKey           relation nodes whose `order` is part of the key
%     datasetKeyed         an entity template whose type is keyed by dataset
%
%   Builder's choices: `data_type`, `source_data_type` and `external` are
%   derived (left out); `order` is part of a relation's key for the
%   relations whose binding row says `child_may_repeat` true, and for
%   `member of` (RO:0002350), which the decision line names as the case
%   where order is a position ([order is part of a relation key only where
%   the child may repeat], Jess Haley, 2026-12-21); the binding registry has
%   no such column yet (see NOTES).
%
%   See also ndi.v2.writer.template, ndi.v2.writer.columns.

c = did2.schema.cache.shared();
p = inputParser;
p.addRequired('kind', @(x) any(strcmp(char(x), {'entity', 'statement', 'relation'})));
switch char(kind)
    case 'entity'
        p.addOptional('type', '');
    case 'statement'
        p.addRequired('direction');
        p.addOptional('valueKind', '');
        p.addParameter('Variable', '');
    case 'relation'
        p.addOptional('relation', '');
end
p.addParameter('File', true);
p.parse(kind, varargin{:});
a = p.Results;
spec = struct('kind', char(kind), 'className', '', 'valueKind', '', 'chain', {{}}, ...
    'main', [], 'lists', [], 'fixed', struct('path', {}, 'value', {}), 'valueCell', '', ...
    'identifyingEdges', {{}}, 'orderInKey', {{}}, 'datasetKeyed', false);
copts = struct('valueFields', @(t) valueFields(c, t));
switch spec.kind
    case 'entity'
        spec.className = 'entity';
        if ~isempty(a.type)
            t = boundTerm(c, 'entity', 'entity_type', a.type);
            spec.fixed(end+1) = struct('path', 'entity_type', 'value', t);
            spec.datasetKeyed = any(strcmp(t.node, {'COB:0000022', 'NCIT:C67447', 'EMPTY:0000383'}));
            copts.session = ~spec.datasetKeyed && ~any(strcmp(t.node, sessionLessNodes(c)));
        else
            copts.session = true;
        end
    case 'statement'
        spec.className = char(a.direction);
        spec.valueKind = char(a.valueKind);
        spec.valueCell = char(c.valueCellField(spec.className, spec.valueKind));
        copts.valueCell = spec.valueCell;
        copts.file = logical(a.File);
        copts.keyFirst = {'entity_id', 'entity', 'entity_session'};
        derived = {'data_type', 'source_data_type', 'external'};
        for k = 1:numel(derived)
            spec.fixed(end+1) = struct('path', derived{k}, 'value', []);
        end
        if ~isempty(a.Variable)
            spec.fixed(end+1) = struct('path', 'variable', 'value', registeredTerm(a.Variable));
        end
    case 'relation'
        spec.className = 'directed_relation';
        copts.keyFirst = {'child_id', 'child', 'child_session', 'parent_id', 'parent', 'parent_session'};
        if ~isempty(a.relation)
            spec.fixed(end+1) = struct('path', 'relation', ...
                'value', boundTerm(c, 'directed_relation', 'relation', a.relation));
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
[spec.main, spec.lists] = ndi.v2.writer.columns(fields, edges, copts);
spec.fixed = spec.fixed(~cellfun(@isempty, {spec.fixed.value}));
if strcmp(spec.kind, 'statement') && ~isempty(a.Variable)
    spec = narrowValue(spec, c, spec.fixed(strcmp({spec.fixed.path}, 'variable')).value);
end
spec.orderInKey = orderInKey(c);
end

% ---------------------------------------------------------------------------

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

function t = registeredTerm(given)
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
    k = did2.schema.termNameKey(t.name);
    if isKey(ix.byName, k)
        e = ix.byName(k);
        t = struct('node', char(e.node), 'name', char(e.name));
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

function n = sessionLessNodes(c)
k = did2.database.sessionLessKinds(c.schemaPath);
n = k.type_nodes;
end

function nodes = orderInKey(c)
nodes = {'RO:0002350'};
rows = asCell(fieldOr(c.bindingRegistry, 'relation_bindings'));
for k = 1:numel(rows)
    r = rows{k};
    if isfield(r, 'child_may_repeat') && ~isempty(r.child_may_repeat) && logical(r.child_may_repeat)
        nodes{end+1} = char(r.relation.node); %#ok<AGROW>
    end
end
nodes = unique(nodes, 'stable');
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
