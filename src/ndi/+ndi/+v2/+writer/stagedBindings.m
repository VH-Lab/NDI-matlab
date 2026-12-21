function out = stagedBindings(mode, st, i, spec, fields)
%STAGEDBINDINGS The v2 writer's staged bindings: prepared per call, checked per statement row.
%
%   It builds Jess Haley's decisions of 2026-12-21 (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md):
%     [a staged variable stages its binding]: "Staging a variable also
%       stages its binding, at least its value kind and unit ... the writer
%       checks rows using the variable against that staged binding until
%       both are registered";
%     [bindings can be staged]: a binding can be staged when it is NEW (a
%       registered variable that has none) or WIDENS an existing binding
%       without changing what its values mean (another statement direction,
%       another accepted source unit, a wider ontology branch for a term);
%       "A new value kind for an existing variable is refused: the writer
%       says why and offers, in T19's order, a registered variable that
%       fits, a term from an existing ontology, or staging a new, more
%       specific variable with its own binding".
%   ndi.v2.writer.plan calls it; it is plain code over CTX, as the plan is.
%
%   B = ndi.v2.writer.stagedBindings('empty') is an empty binding list.
%   ST = ndi.v2.writer.stagedBindings('prepare', ST) reads the call's
%     StagedBindings option and the database's open staged bindings
%     (CTX.stagedBindings) into ST.bindings, refusing a malformed one.
%   ST = ndi.v2.writer.stagedBindings('check', ST, I, SPEC, FIELDS) checks
%     statement row I's variable against its binding.
%   R = ndi.v2.writer.stagedBindings('report', ST) is the report's
%     `staged_bindings`; ndi.v2.writer.run sends the entries with
%     `commit` true to commitBatch's 'StagedBindings'.
%
%   A StagedBindings entry (a struct array or table row):
%     variable     the variable: its name, or a {node, name} term; a
%                  staged variable by its staged label
%     variable_node  optional: the variable's node (table form)
%     value_kind   the value kind ('mass', 'term', ...): required for a new
%                  binding and a staged variable's
%     class        the statement direction(s) it admits (a cellstr, or text
%                  separated by ',' or ';'); none: the directions of the
%                  rows that use it
%     units        the source units it admits: {node, name} terms, or unit
%                  names separated by ',' or ';' (each registered or staged)
%     ontologies   for a term value: the ontology prefixes its terms come
%                  from (a cellstr or separated text)
%
%   CTX handles read (all optional except terms): terms(T); binding(V), the
%   registered binding of variable V: `found`, `value_kind`, `class`,
%   `units`, `ontologies`; boundVariables(KIND), the registered variables
%   whose binding takes value kind KIND; stagedBindings(), the database's
%   open staged bindings; similar(LABEL).
%
%   Builder's choices: a widening is checked by prefix for an ontology (a
%   branch cannot be checked without the ontology); a binding's directions
%   are compared with the row's class chain; only the statement's own
%   variable is checked (a condition's or covariate's variable is not); a
%   staged binding adding nothing to the registered one is reported as
%   'covered' and not staged; only bindings a row of the call uses are
%   staged.
%
%   See also ndi.v2.writer.plan, did2.database.sqlitedb.stagedBindings.

switch mode
    case 'empty'
        out = emptyBindings();
    case 'prepare'
        out = prepare(st);
    case 'check'
        out = check(st, i, spec, fields);
    case 'report'
        out = report(st);
    otherwise
        error('ndi:v2:writer:badMode', 'stagedBindings: unknown mode "%s".', mode);
end
end

% ---------------------------------------------------------------------------

function b = emptyBindings()
b = struct('variable', {}, 'key', {}, 'kind', {}, 'value_kind', {}, 'class', {}, ...
    'units', {}, 'ontologies', {}, 'adds', {}, 'listed', {}, 'from_call', {}, 'rows', {});
end

function e = entry(variable, kind, vk, cls, units, ont, listed, fromCall)
e = struct('variable', variable, 'key', keyOf(variable), 'kind', kind, 'value_kind', vk, ...
    'class', {cls}, 'units', {units}, 'ontologies', {ont}, ...
    'adds', struct('class', {{}}, 'units', {{}}, 'ontologies', {{}}), ...
    'listed', listed, 'from_call', fromCall, 'rows', {{}});
end

function k = keyOf(v)
k = strtrim(char(v.node));
if isempty(k)
    k = ['label:' strtrim(char(v.name))];
end
end

% ---- prepare ---------------------------------------------------------------

function st = prepare(st)
st.bindings = emptyBindings();
if isfield(st.ctx, 'stagedBindings')
    stored = st.ctx.stagedBindings();
    for k = 1:numel(stored)
        r = stored(k);
        if isfield(r, 'resolved_at') && ~isempty(r.resolved_at)
            continue;
        end
        st.bindings(end+1) = entry(r.variable, r.kind, char(r.value_kind), listOf(r.class), ...
            termList(r.units), listOf(r.ontologies), true, false);
    end
end
given = st.opts.StagedBindings;
for k = 1:numel(given)
    [st, e] = callEntry(st, given(k), k);
    if isempty(e)
        continue;
    end
    at = find(strcmp({st.bindings.key}, e.key), 1);
    if isempty(at)
        st.bindings(end+1) = e;
        continue;
    end
    old = st.bindings(at);
    if ~isempty(old.value_kind) && ~isempty(e.value_kind) && ~strcmp(old.value_kind, e.value_kind)
        st = refuse(st, 0, 'StagedBindings', 'value_kind', e.value_kind, 'staged differently', ...
            sprintf(['The binding staged for "%s" takes value kind "%s", not "%s"; a variable ' ...
                     'takes one value kind.'], shownTerm(e.variable), old.value_kind, e.value_kind));
        continue;
    end
    e.listed = old.listed;
    e.class = unique([old.class, e.class], 'stable');
    e.ontologies = unique([old.ontologies, e.ontologies], 'stable');
    for m = 1:numel(old.units)
        if ~hasTerm(e.units, old.units{m})
            e.units{end+1} = old.units{m};
        end
    end
    if isempty(e.value_kind)
        e.value_kind = old.value_kind;
    end
    if old.from_call
        e.adds = old.adds;
    end
    st.bindings(at) = e;
end
end

function [st, e] = callEntry(st, g, k)
e = [];
col = sprintf('StagedBindings(%d)', k);
% the variable
v = [];
if isfield(g, 'variable')
    v = g.variable;
end
if ischar(v) || isstring(v)
    v = struct('node', '', 'name', strtrim(char(v)));
end
if isfield(g, 'variable_node') && ~isempty(g.variable_node)
    if ~isstruct(v)
        v = struct('node', '', 'name', '');
    end
    v.node = strtrim(char(g.variable_node));
end
if ~isstruct(v) || ~isfield(v, 'node') || ~isfield(v, 'name') || ...
        (isempty(strtrim(char(v.node))) && isempty(strtrim(char(v.name))))
    error('ndi:v2:writer:badStagedBinding', 'Staged binding %d needs a variable (a name or a {node, name} term).', k);
end
v = struct('node', strtrim(char(v.node)), 'name', strtrim(char(v.name)));
[ok, filled] = st.ctx.terms(v);
stagedVar = false;
if ok
    v = struct('node', char(filled.node), 'name', char(filled.name));
elseif isempty(v.node) && any(strcmp(st.stagedLabels, v.name))
    stagedVar = true;
else
    st = refuse(st, 0, 'StagedBindings', [col '.variable'], shownTerm(v), 'not in registry', ...
        sprintf(['The variable of a staged binding is registered, or staged with StagedTerms; ' ...
                 '"%s" is neither.'], shownTerm(v)));
    return;
end
vk = '';
if isfield(g, 'value_kind') && ~isempty(g.value_kind)
    vk = strtrim(char(g.value_kind));
end
cls = textList(fieldOr(g, 'class'));
ont = textList(fieldOr(g, 'ontologies'));
[units, st, bad] = unitsOf(st, fieldOr(g, 'units'), col);
if bad
    return;
end
R = registered(st, v, stagedVar);
if stagedVar || ~R.found
    kind = 'new';
    if stagedVar
        kind = 'staged variable';
    end
    if isempty(vk)
        st = refuse(st, 0, 'StagedBindings', [col '.value_kind'], '', 'binding needs value kind', ...
            sprintf(['A %s binding for "%s" states its value kind (and, for a value with a unit, ' ...
                     'its units): [a staged variable stages its binding].'], kind, shownTerm(v)));
        return;
    end
    e = entry(v, kind, vk, cls, units, ont, false, true);
    e.adds = struct('class', {cls}, 'units', {units}, 'ontologies', {ont});
    return;
end
if ~isempty(R.value_kind) && ~isempty(vk) && ~strcmp(R.value_kind, vk)
    st = refuse(st, 0, 'StagedBindings', [col '.value_kind'], vk, 'new value kind', ...
        newKindSentence(st, v, R.value_kind, vk));
    return;
end
if isempty(vk)
    vk = R.value_kind;
end
adds = struct('class', {setdiff(cls, R.class, 'stable')}, 'units', {{}}, ...
    'ontologies', {setdiff(ont, R.ontologies, 'stable')});
for m = 1:numel(units)
    if ~hasTerm(R.units, units{m})
        adds.units{end+1} = units{m};
    end
end
kind = 'widening';
if isempty(R.value_kind) && isempty(R.class) && ~isempty(vk)
    kind = 'new';   % a variable with units registered but no statement binding
elseif isempty(adds.class) && isempty(adds.units) && isempty(adds.ontologies)
    kind = 'covered';
end
e = entry(v, kind, vk, unique([R.class, cls], 'stable'), [R.units, adds.units], ...
    unique([R.ontologies, ont], 'stable'), false, true);
e.adds = adds;
end

function [units, st, bad] = unitsOf(st, given, col)
units = {};
bad = false;
if isempty(given)
    return;
end
if ischar(given) || isstring(given)
    given = cellfun(@(x) struct('node', '', 'name', x), textList(given), 'UniformOutput', false);
elseif isstruct(given)
    given = num2cell(given);
end
for m = 1:numel(given)
    u = given{m};
    if ischar(u) || isstring(u)
        u = struct('node', '', 'name', strtrim(char(u)));
    end
    u = struct('node', strtrim(char(fieldOr(u, 'node'))), 'name', strtrim(char(fieldOr(u, 'name'))));
    [ok, filled] = st.ctx.terms(u);
    if ok
        units{end+1} = struct('node', char(filled.node), 'name', char(filled.name)); %#ok<AGROW>
    elseif isempty(u.node) && any(strcmp(st.stagedLabels, u.name))
        units{end+1} = u; %#ok<AGROW>
    else
        st = refuse(st, 0, 'StagedBindings', [col '.units'], shownTerm(u), 'not in registry', ...
            sprintf('A staged binding''s unit is registered, or staged with StagedTerms; "%s" is neither.', ...
                    shownTerm(u)));
        bad = true;
        return;
    end
end
end

function R = registered(st, v, stagedVar)
R = struct('found', false, 'value_kind', '', 'class', {{}}, 'units', {{}}, 'ontologies', {{}});
if stagedVar || ~isfield(st.ctx, 'binding')
    return;
end
r = st.ctx.binding(v);
R.found = logical(r.found);
R.value_kind = char(r.value_kind);
R.class = listOf(r.class);
R.units = termList(r.units);
R.ontologies = listOf(r.ontologies);
end

% ---- check ---------------------------------------------------------------

function st = check(st, i, spec, fields)
if ~isfield(fields, 'variable') || ~isstruct(fields.variable) || ~isscalar(fields.variable)
    return;
end
v = fields.variable;
node = strtrim(char(fieldOr(v, 'node')));
row = rowShape(spec, fields);
at = find(strcmp({st.bindings.key}, keyOf(v)), 1);
if isempty(node)
    % a staged variable: checked against its staged binding
    if isempty(at)
        st = refuse(st, i, 'main', 'variable', shownTerm(v), 'binding needed', ...
            sprintf(['"%s" is a staged variable, so its binding is staged with it (StagedBindings: ' ...
                     'variable, value_kind, units): [a staged variable stages its binding].'], ...
                    shownTerm(v)));
        return;
    end
    st = fit(st, i, at, row);
    return;
end
R = registered(st, v, false);
if R.found && ~isempty(R.value_kind) && ~strcmp(R.value_kind, row.kind)
    st = refuse(st, i, 'main', 'variable', shownTerm(v), 'new value kind', ...
        newKindSentence(st, v, R.value_kind, row.kind));
    return;
end
if ~R.found || (isempty(R.value_kind) && isempty(R.class) && isempty(R.units))
    if ~isempty(at)
        st = fit(st, i, at, row);
    end
    return;
end
used = false;
if ~isempty(R.class) && ~any(ismember(R.class, row.chain))
    if ~isempty(at) && any(ismember(st.bindings(at).class, row.chain))
        used = true;
    else
        st = refuse(st, i, 'main', 'variable', shownTerm(v), 'direction not in binding', ...
            sprintf(['"%s" is bound for %s statements, not %s; a wider binding can be staged ' ...
                     '(StagedBindings: variable, class): [bindings can be staged].'], ...
                    shownTerm(v), strjoin(R.class, ', '), row.direction));
        return;
    end
end
if ~isempty(row.unit) && ~isempty(R.units) && ~hasTerm(R.units, row.unit)
    if ~isempty(at) && hasTerm(st.bindings(at).units, row.unit)
        used = true;
    else
        st = refuse(st, i, 'main', [spec.valueCell '.source_unit'], shownTerm(row.unit), ...
            'unit not in binding', sprintf(['"%s" is not a source unit "%s" admits (%s); another ' ...
            'unit can be staged (StagedBindings: variable, units): [bindings can be staged].'], ...
            shownTerm(row.unit), shownTerm(v), strjoin(cellfun(@shownTerm, R.units, ...
            'UniformOutput', false), ', ')));
        return;
    end
end
outside = row.prefixes(~ismember(lower(row.prefixes), lower(R.ontologies)));
if ~isempty(R.ontologies) && ~isempty(outside)
    if ~isempty(at) && all(ismember(lower(outside), lower(st.bindings(at).ontologies)))
        used = true;
    else
        st = refuse(st, i, 'main', 'term', strjoin(outside, ', '), 'outside ontology', ...
            sprintf(['"%s" takes terms from %s; %s is outside it. A wider ontology can be staged ' ...
                     '(StagedBindings: variable, ontologies): [bindings can be staged].'], ...
                    shownTerm(v), strjoin(R.ontologies, ', '), strjoin(outside, ', ')));
        return;
    end
end
if used
    st.bindings(at).rows{end+1} = rowText(st, i);
end
end

function st = fit(st, i, at, row)
% a row against a staged binding (a staged variable's, or a new one)
b = st.bindings(at);
v = b.variable;
if ~isempty(b.value_kind) && ~strcmp(b.value_kind, row.kind)
    st = refuse(st, i, 'main', 'variable', shownTerm(v), 'binding differs', ...
        sprintf('The binding staged for "%s" takes value kind "%s"; this row is "%s".', ...
                shownTerm(v), b.value_kind, row.kind));
    return;
end
if isempty(b.class)
    if b.from_call
        st.bindings(at).class = {row.direction};
        st.bindings(at).adds.class = {row.direction};
    end
elseif ~any(ismember(b.class, row.chain))
    if b.from_call
        st.bindings(at).class{end+1} = row.direction;
        st.bindings(at).adds.class{end+1} = row.direction;
    else
        st = refuse(st, i, 'main', 'variable', shownTerm(v), 'direction not in binding', ...
            sprintf('The binding staged for "%s" admits %s statements, not %s.', ...
                    shownTerm(v), strjoin(b.class, ', '), row.direction));
        return;
    end
end
if ~isempty(row.unit)
    if isempty(b.units)
        st = refuse(st, i, 'main', 'variable', shownTerm(v), 'binding needs unit', ...
            sprintf(['The binding staged for "%s" states no unit; a staged binding gives at least ' ...
                     'its value kind and unit (StagedBindings.units).'], shownTerm(v)));
        return;
    end
    if ~hasTerm(b.units, row.unit)
        st = refuse(st, i, 'main', 'source_unit', shownTerm(row.unit), 'unit not in binding', ...
            sprintf('The binding staged for "%s" admits %s, not "%s".', shownTerm(v), ...
                    strjoin(cellfun(@shownTerm, b.units, 'UniformOutput', false), ', '), shownTerm(row.unit)));
        return;
    end
end
outside = row.prefixes(~ismember(lower(row.prefixes), lower(b.ontologies)));
if ~isempty(b.ontologies) && ~isempty(outside)
    st = refuse(st, i, 'main', 'term', strjoin(outside, ', '), 'outside ontology', ...
        sprintf('The binding staged for "%s" takes terms from %s, not %s.', shownTerm(v), ...
                strjoin(b.ontologies, ', '), strjoin(outside, ', ')));
    return;
end
st.bindings(at).rows{end+1} = rowText(st, i);
end

function r = rowShape(spec, fields)
% what a binding governs in one statement row
r = struct('kind', char(spec.valueKind), 'chain', {reshape(cellstr(spec.chain), 1, [])}, ...
    'direction', char(spec.className), 'unit', [], 'prefixes', {{}});
dirs = {'assertion', 'observation', 'manipulation', 'calculation'};
d = r.chain(ismember(r.chain, dirs));
if ~isempty(d)
    r.direction = d{1};
end
r.chain = unique([r.chain, {char(spec.className)}], 'stable');
if ~isempty(spec.valueCell) && isfield(fields, spec.valueCell)
    c = fields.(spec.valueCell);
    if iscell(c) && ~isempty(c)
        c = c{1};
    end
    if isstruct(c) && ~isempty(c) && isfield(c, 'source_unit') && isstruct(c(1).source_unit)
        r.unit = c(1).source_unit;
    end
    if strcmp(spec.valueCell, 'term') && isstruct(c)
        for k = 1:numel(c)
            if isfield(c(k), 'node') && ~isempty(c(k).node)
                p = strtok(char(c(k).node), ':');
                r.prefixes{end+1} = p;
            end
        end
        r.prefixes = unique(r.prefixes, 'stable');
    end
end
end

function s = newKindSentence(st, v, has, wanted)
% why a new value kind is refused, and what to do instead (T19's order)
fits = '';
if isfield(st.ctx, 'boundVariables')
    cands = st.ctx.boundVariables(wanted);
    if ~isempty(cands) && isfield(st.ctx, 'similar')
        sim = ndi.v2.writer.similarTerms(v.name, cands, 3);
        if ~isempty(sim)
            fits = [' Registered variables taking "' wanted '": ' strjoin(arrayfun(@(x) ...
                sprintf('"%s" (%s)', x.name, x.node), sim, 'UniformOutput', false), '; ') '.'];
        end
    end
end
s = sprintf(['"%s" is bound to value kind "%s"; a "%s" value would change what its values mean, ' ...
             'which a write does not stage (a registry change through the contribution workflow). ' ...
             'Use a registered variable that takes "%s",%s or a term from an existing ontology, or ' ...
             'stage a new, more specific variable with its own binding (StagedTerms and ' ...
             'StagedBindings): [bindings can be staged].'], shownTerm(v), has, wanted, wanted, ...
            ternary(isempty(fits), '', fits));
end

% ---- report ----------------------------------------------------------------

function out = report(st)
out = struct('variable', {}, 'kind', {}, 'value_kind', {}, 'class', {}, 'units', {}, ...
    'ontologies', {}, 'adds', {}, 'listed', {}, 'rows', {}, 'commit', {});
for k = 1:numel(st.bindings)
    b = st.bindings(k);
    if ~b.from_call && isempty(b.rows)
        continue;
    end
    out(end+1) = struct('variable', b.variable, 'kind', b.kind, 'value_kind', b.value_kind, ...
        'class', {b.class}, 'units', {b.units}, 'ontologies', {b.ontologies}, 'adds', b.adds, ...
        'listed', b.listed, 'rows', {b.rows}, ...
        'commit', b.from_call && ~strcmp(b.kind, 'covered') && ~isempty(b.rows)); %#ok<AGROW>
end
end

% ---- small helpers -------------------------------------------------------

function st = refuse(st, i, sheet, column, value, code, sentence)
% as ndi.v2.writer.plan's own refusals
part = '';
row = 0;
if i > 0
    st.R(i).refused = true;
    part = st.parts(st.R(i).part).label;
    row = st.R(i).row;
end
if ~ischar(value)
    value = ndi.v2.writer.canonicalJson(value);
end
st.refusals(end+1) = struct('part', part, 'row', row, 'sheet', sheet, 'column', column, ...
    'value', value, 'code', code, 'sentence', sentence);
end

function t = rowText(st, i)
t = sprintf('%s:%d', st.parts(st.R(i).part).label, st.R(i).row);
end

function v = fieldOr(s, f)
v = '';
if isstruct(s) && isfield(s, f) && ~isempty(s.(f))
    v = s.(f);
end
end

function c = textList(x)
% a cellstr, or text separated by ',' or ';', as a 1xN cellstr
c = {};
if isempty(x)
    return;
end
if ischar(x) || isstring(x)
    c = strtrim(strsplit(char(x), {',', ';'}));
else
    c = cellfun(@(y) strtrim(char(y)), cellstr(x), 'UniformOutput', false);
end
c = reshape(c(~cellfun(@isempty, c)), 1, []);
end

function c = listOf(x)
c = textList(x);
end

function c = termList(x)
c = {};
if isempty(x)
    return;
end
if isstruct(x)
    x = num2cell(x);
end
for k = 1:numel(x)
    c{end+1} = struct('node', char(x{k}.node), 'name', char(x{k}.name)); %#ok<AGROW>
end
end

function tf = hasTerm(list, t)
tf = false;
n = strtrim(char(fieldOr(t, 'node')));
m = strtrim(char(fieldOr(t, 'name')));
for k = 1:numel(list)
    u = list{k};
    un = strtrim(char(u.node));
    if ~isempty(n) && ~isempty(un)
        tf = strcmpi(un, n);
    else
        tf = strcmpi(strtrim(char(u.name)), m);
    end
    if tf
        return;
    end
end
end

function t = shownTerm(x)
if isstruct(x)
    if isfield(x, 'name') && ~isempty(x.name)
        t = char(x.name);
    else
        t = char(fieldOr(x, 'node'));
    end
else
    t = char(x);
end
end

function out = ternary(c, a, b)
if c
    out = a;
else
    out = b;
end
end
