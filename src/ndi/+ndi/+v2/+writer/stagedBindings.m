function varargout = stagedBindings(mode, st, varargin)
%STAGEDBINDINGS The v2 writer's staged bindings: prepared per call, checked per row.
%
%   It builds Jess Haley's decisions of 2026-12-21 (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md):
%     [a staged variable stages its binding]: "Staging a variable also
%       stages its binding, at least its value kind and unit ... the writer
%       checks rows using the variable against that staged binding until
%       both are registered";
%     [every staged variable stages its binding]: the same for a condition's
%       or a covariate's variable;
%     [bindings can be staged]: a binding can be staged when it is NEW (a
%       registered variable that has none) or WIDENS an existing binding
%       without changing what its values mean (another statement direction,
%       another accepted source unit, a wider ontology branch for a term);
%       "A new value kind for an existing variable is refused: the writer
%       says why and offers, in T19's order, a registered variable that
%       fits, a term from an existing ontology, or staging a new, more
%       specific variable with its own binding";
%     [adding a value to a fixed list is a widening]: a relation's name, an
%       entity's type or a variable's listed values can take a staged value,
%       staged as a widening of that list;
%     [a refusal hints at its kind]: each binding refusal carries a hint
%       ('likely error', 'likely gap', 'can''t tell', or 'another variable')
%       and both fixes (change the row; stage this widening). Nothing is
%       staged by a refusal: the person decides.
%   ndi.v2.writer.plan calls it; it is plain code over CTX, as the plan is.
%
%   B = ndi.v2.writer.stagedBindings('empty')
%   ST = ndi.v2.writer.stagedBindings('prepare', ST)
%       reads the call's StagedBindings and the database's open staged
%       bindings (CTX.stagedBindings) into ST.bindings
%   ST = ndi.v2.writer.stagedBindings('check', ST, I, SPEC, FIELDS)
%       checks statement row I: its own variable, and every condition's
%       and covariate's variable
%   [ST, OK] = ndi.v2.writer.stagedBindings('value', ST, I, TARGET, T, LIST, SHEET, COLUMN, STAGED)
%       a term T a fixed list LIST does not hold: OK when a staged binding
%       adds it (a staged label T, STAGED true, adds itself), else refused
%       with a hint. TARGET: `field` ('relation', 'entity_type') or
%       `variable` (the variable whose listed values LIST is)
%   S = ndi.v2.writer.stagedBindings('scope', ST)
%       what the build accepts as staged (did2.schema.stagedScope)
%   R = ndi.v2.writer.stagedBindings('report', ST)
%       the report's `staged_bindings`; the entries with `commit` true go
%       to commitBatch's 'StagedBindings'
%
%   A StagedBindings entry (a struct array or table row):
%     variable     the variable: its name, or a {node, name} term; a staged
%                  variable by its staged label
%     variable_node  optional: the variable's node (table form)
%     field        instead of a variable: the fixed list's field
%                  ('relation', 'entity_type')
%     value_kind   the value kind ('mass', 'term', ...): required for a new
%                  binding and a staged variable's
%     class        the statement direction(s) it admits; none: the
%                  directions of the rows that use it
%     units        the source units it admits ({node, name} terms or unit
%                  names; each registered or staged)
%     ontologies   for a term value: the ontology prefixes its terms come from
%     values       values it adds to a fixed list (terms or names)
%   Lists are a cellstr / cell of terms, or text separated by ',' or ';'.
%
%   CTX handles read (all optional except terms): terms(T); binding(V)
%   (`found`, `value_kind`, `class`, `units`, `ontologies`, `values`, and
%   optionally `shapes`: a variable bound with several class/value-kind
%   pairings is checked against the one the row's class and value kind
%   take, ndi.v2.writer.bindingShape);
%   boundVariables(KIND); stagedBindings(); similar(LABEL);
%   canonicalUnit(T), the registry's canonical unit of the unit T ('' when
%   it has none); ontologyLookup(ONT, LABEL).
%
%   Builder's choices:
%   - A condition's or covariate's value kind is its entry's value form:
%     'term', 'count', 'text', 'logical', or 'numeric'; a binding's value
%     kind fits it when equal, and every other (quantity) kind fits
%     'numeric'. Their entries have no direction to check.
%   - A widening is checked by ontology prefix (a branch cannot be checked
%     without the ontology); directions against the row's class chain.
%   - A staged value written into a fixed list stages its widening itself
%     (no StagedBindings entry needed); a registered term outside the list
%     needs one (`values`).
%   - The hints: a UNIT is of the same quantity when the term registry gives
%     it the same `canonical_unit` as an allowed unit (likely gap); no
%     canonical unit, or another one, is a likely error. OM's quantity
%     itself is not read here (no OM lookup in the writer): the registry's
%     canonical unit stands in for it. A DIRECTION refused for an assertion
%     of a variable bound only for timed directions is a likely error (T21:
%     an assertion has no time); any other direction, can't tell. A TERM
%     outside the binding's ontologies is a likely error when a registered
%     term with the same name has an allowed prefix, or an allowed ontology
%     holds that label (CTX.ontologyLookup); otherwise can't tell. A VALUE
%     outside a fixed list is a likely error when a listed value is like it
%     (ndi.v2.writer.similarTerms), otherwise can't tell. An incomplete
%     staged binding is a likely gap.
%   - A staged binding adding nothing is 'covered' and not staged; only
%     bindings a row of the call uses are staged.
%
%   See also ndi.v2.writer.plan, ndi.v2.writer.refusal,
%   did2.database.sqlitedb.stagedBindings.

switch mode
    case 'empty'
        varargout{1} = emptyBindings();
    case 'prepare'
        varargout{1} = prepare(st);
    case 'check'
        varargout{1} = check(st, varargin{:});
    case 'value'
        [varargout{1}, varargout{2}] = widenValue(st, varargin{:});
    case 'scope'
        varargout{1} = scopeOf(st);
    case 'report'
        varargout{1} = report(st);
    otherwise
        error('ndi:v2:writer:badMode', 'stagedBindings: unknown mode "%s".', mode);
end
end

% ---------------------------------------------------------------------------

function b = emptyBindings()
b = struct('variable', {}, 'field', {}, 'key', {}, 'kind', {}, 'value_kind', {}, 'class', {}, ...
    'units', {}, 'ontologies', {}, 'values', {}, 'adds', {}, 'listed', {}, 'from_call', {}, 'rows', {}, ...
    'rowIdx', {});
end

function a = noAdds()
a = struct('class', {{}}, 'units', {{}}, 'ontologies', {{}}, 'values', {{}});
end

function e = entry(variable, field, kind, vk, cls, units, ont, vals, listed, fromCall)
e = struct('variable', variable, 'field', field, 'key', keyOf(variable, field), 'kind', kind, ...
    'value_kind', vk, 'class', {cls}, 'units', {units}, 'ontologies', {ont}, 'values', {vals}, ...
    'adds', noAdds(), 'listed', listed, 'from_call', fromCall, 'rows', {{}}, 'rowIdx', zeros(1, 0));
end

function k = keyOf(v, field)
if nargin > 1 && ~isempty(field)
    k = ['field:' char(field)];
    return;
end
k = strtrim(char(v.node));
if isempty(k)
    k = ['label:' strtrim(char(v.name))];
end
end

function v = noVariable()
v = struct('node', '', 'name', '');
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
        st.bindings(end+1) = entry(r.variable, char(fieldOr(r, 'field')), r.kind, char(r.value_kind), ...
            listOf(r.class), termList(r.units), listOf(r.ontologies), termList(fieldOr(r, 'values')), ...
            true, false);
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
    e.units = mergeTerms(e.units, old.units);
    e.values = mergeTerms(e.values, old.values);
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
field = strtrim(char(fieldOr(g, 'field')));
[vals, st, bad] = termsOf(st, fieldOr(g, 'values'), [col '.values']);
if bad
    return;
end
if ~isempty(field)
    % a fixed list no variable keys: a relation's name, an entity's type
    if isempty(vals)
        st = refuse(st, 0, 'StagedBindings', [col '.values'], '', 'binding needs values', ...
            sprintf('A widening of the fixed list of `%s` names the values it adds.', field));
        return;
    end
    e = entry(noVariable(), field, 'widening', '', {}, {}, {}, vals, false, true);
    e.adds.values = vals;
    return;
end
v = fieldOr(g, 'variable');
if ischar(v) || isstring(v)
    v = struct('node', '', 'name', strtrim(char(v)));
end
if ~isempty(fieldOr(g, 'variable_node'))
    if ~isstruct(v)
        v = noVariable();
    end
    v.node = strtrim(char(g.variable_node));
end
if ~isstruct(v) || ~isfield(v, 'node') || ~isfield(v, 'name') || ...
        (isempty(strtrim(char(v.node))) && isempty(strtrim(char(v.name))))
    error('ndi:v2:writer:badStagedBinding', ...
        'Staged binding %d needs a variable (a name or a {node, name} term) or a field.', k);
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
vk = strtrim(char(fieldOr(g, 'value_kind')));
cls = textList(fieldOr(g, 'class'));
ont = textList(fieldOr(g, 'ontologies'));
[units, st, bad] = termsOf(st, fieldOr(g, 'units'), [col '.units']);
if bad
    return;
end
fitsVk = [];
if ~isempty(vk)
    fitsVk = @(k) strcmp(k, vk);
end
R = registered(st, v, stagedVar, cls, fitsVk);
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
    e = entry(v, '', kind, vk, cls, units, ont, vals, false, true);
    e.adds = struct('class', {cls}, 'units', {units}, 'ontologies', {ont}, 'values', {vals});
    return;
end
if ~isempty(R.value_kind) && ~isempty(vk) && ~strcmp(R.value_kind, vk)
    [h, why, fx] = newKindHint(st, v, R.value_kind, vk);
    st = refuse(st, 0, 'StagedBindings', [col '.value_kind'], vk, 'new value kind', ...
        newKindSentence(st, v, R.value_kind, vk), h, why, fx);
    return;
end
if isempty(vk)
    vk = R.value_kind;
end
adds = noAdds();
adds.class = setdiff(cls, R.class, 'stable');
adds.ontologies = setdiff(ont, R.ontologies, 'stable');
adds.units = units(~cellfun(@(u) hasTerm(R.units, u), units));
adds.values = vals(~cellfun(@(u) hasTerm(R.values, u), vals));
kind = 'widening';
if isempty(R.value_kind) && isempty(R.class) && ~isempty(vk)
    kind = 'new';   % a variable with units registered but no statement binding
elseif isempty(adds.class) && isempty(adds.units) && isempty(adds.ontologies) && isempty(adds.values)
    kind = 'covered';
end
e = entry(v, '', kind, vk, unique([R.class, cls], 'stable'), mergeTerms(R.units, adds.units), ...
    unique([R.ontologies, ont], 'stable'), mergeTerms(R.values, adds.values), false, true);
e.adds = adds;
end

function [out, st, bad] = termsOf(st, given, col)
% a list of terms (units, values), each registered or staged
out = {};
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
        out{end+1} = struct('node', char(filled.node), 'name', char(filled.name)); %#ok<AGROW>
    elseif isempty(u.node) && any(strcmp(st.stagedLabels, u.name))
        out{end+1} = u; %#ok<AGROW>
    else
        st = refuse(st, 0, 'StagedBindings', col, shownTerm(u), 'not in registry', ...
            sprintf('A staged binding''s %s is registered, or staged with StagedTerms; "%s" is neither.', ...
                    col, shownTerm(u)));
        bad = true;
        return;
    end
end
end

function R = registered(st, v, stagedVar, classes, fitsKind)
% the registered binding of V, narrowed to the class/value-kind pairing a
% use of CLASSES with a value kind FITSKIND accepts takes, when the row
% lists several in `shapes` (ndi.v2.writer.bindingShape; did-schema
% [shared variables are split by measurement], Jess Haley, 2026-12-26)
R = struct('found', false, 'value_kind', '', 'class', {{}}, 'units', {{}}, 'ontologies', {{}}, ...
    'values', {{}}, 'shapes', struct('class', {}, 'value_kind', {}));
if stagedVar || ~isfield(st.ctx, 'binding') || isempty(strtrim(char(v.node)))
    return;
end
r = st.ctx.binding(v);
R.found = logical(r.found);
R.value_kind = char(r.value_kind);
R.class = listOf(r.class);
R.units = termList(r.units);
R.ontologies = listOf(r.ontologies);
R.values = termList(fieldOr(r, 'values'));
if isfield(r, 'shapes') && ~isempty(r.shapes)
    R.shapes = r.shapes;
    R = ndi.v2.writer.bindingShape(R, classes, fitsKind);
end
end

% ---- check ---------------------------------------------------------------

function st = check(st, i, spec, fields)
% the statement's own variable, then each condition's and covariate's
if isfield(fields, 'variable') && isstruct(fields.variable) && isscalar(fields.variable)
    use = statementUse(spec, fields);
    st = checkUse(st, i, 'main', fields.variable, use);
end
for list = {'conditions', 'covariates'}
    if ~isfield(fields, list{1}) || isempty(fields.(list{1}))
        continue;
    end
    entries = fields.(list{1});
    if isstruct(entries)
        entries = num2cell(entries);
    end
    for k = 1:numel(entries)
        en = entries{k};
        if ~isstruct(en) || ~isfield(en, 'variable') || ~isstruct(en.variable)
            continue;
        end
        st = checkUse(st, i, list{1}, en.variable, entryUse(en));
    end
end
end

function use = statementUse(spec, fields)
% what a binding governs in the statement's own value
use = struct('entry', false, 'kind', char(spec.valueKind), ...
    'chain', {reshape(cellstr(spec.chain), 1, [])}, 'direction', char(spec.className), ...
    'unit', [], 'terms', {{}}, 'unitColumn', '', 'termColumn', '');
dirs = {'assertion', 'observation', 'manipulation', 'calculation'};
d = use.chain(ismember(use.chain, dirs));
if ~isempty(d)
    use.direction = d{1};
end
use.chain = unique([use.chain, {char(spec.className)}], 'stable');
if isempty(spec.valueCell) || ~isfield(fields, spec.valueCell)
    return;
end
c = fields.(spec.valueCell);
if iscell(c) && ~isempty(c)
    c = c{1};
end
if isstruct(c) && ~isempty(c) && isfield(c, 'source_unit') && isstruct(c(1).source_unit)
    use.unit = c(1).source_unit;
    use.unitColumn = [spec.valueCell '.source_unit'];
end
if strcmp(spec.valueCell, 'term') && isstruct(c)
    use.terms = termList(c);
    use.termColumn = 'term';
end
end

function use = entryUse(en)
% what a binding governs in a condition or covariate entry: its value form
form = 'numeric';
for f = {'term', 'count', 'text', 'logical'}
    if isfield(en, f{1}) && ~isempty(en.(f{1}))
        form = f{1};
        break;
    end
end
use = struct('entry', true, 'kind', form, 'chain', {{}}, 'direction', '', 'unit', [], ...
    'terms', {{}}, 'unitColumn', 'source_unit', 'termColumn', 'term');
if isfield(en, 'source_unit') && isstruct(en.source_unit) && ~isempty(en.source_unit)
    use.unit = en.source_unit;
elseif isfield(en, 'unit') && isstruct(en.unit) && ~isempty(en.unit)
    use.unit = en.unit;
    use.unitColumn = 'unit';
end
if strcmp(form, 'term') && isstruct(en.term)
    use.terms = termList(en.term);
end
end

function tf = kindFits(bindingKind, use)
if ~use.entry
    tf = strcmp(bindingKind, use.kind);
    return;
end
switch bindingKind
    case {'term', 'count', 'text'}
        tf = strcmp(use.kind, bindingKind);
    case {'logical', 'boolean'}
        tf = strcmp(use.kind, 'logical');
    otherwise
        tf = strcmp(use.kind, 'numeric');
end
end

function st = checkUse(st, i, sheet, v, use)
node = strtrim(char(fieldOr(v, 'node')));
at = find(strcmp({st.bindings.key}, keyOf(v)), 1);
if isempty(node)
    % a staged variable: checked against its staged binding
    if isempty(at)
        st = refuse(st, i, sheet, 'variable', shownTerm(v), 'binding needed', ...
            sprintf(['"%s" is a staged variable, so its binding is staged with it (StagedBindings: ' ...
                     'variable, value_kind, units): [a staged variable stages its binding].'], ...
                    shownTerm(v)), 'likely gap', ...
            'the variable is staged and its binding is not: the staging is incomplete', ...
            fixes(sprintf('use a registered variable instead of "%s"', shownTerm(v)), ...
                  stageText(v, '', use.kind, use.unit, {})));
        return;
    end
    st = fit(st, i, sheet, at, use);
    return;
end
R = registered(st, v, false, use.chain, @(k) kindFits(k, use));
if R.found && ~isempty(R.value_kind) && ~kindFits(R.value_kind, use)
    [h, why, fx] = newKindHint(st, v, R.value_kind, use.kind);
    st = refuse(st, i, sheet, 'variable', shownTerm(v), 'new value kind', ...
        newKindSentence(st, v, R.value_kind, use.kind), h, why, fx);
    return;
end
if ~R.found || (isempty(R.value_kind) && isempty(R.class) && isempty(R.units) && isempty(R.values))
    if ~isempty(at)
        st = fit(st, i, sheet, at, use);
    end
    return;
end
used = false;
if ~use.entry && ~isempty(R.class) && ~any(ismember(R.class, use.chain))
    if ~isempty(at) && any(ismember(st.bindings(at).class, use.chain))
        used = true;
    else
        [h, why] = directionHint(R.class, use.direction);
        st = refuse(st, i, sheet, 'variable', shownTerm(v), 'direction not in binding', ...
            sprintf('"%s" is bound for %s statements, not %s.', shownTerm(v), ...
                    strjoin(R.class, ', '), use.direction), h, why, ...
            fixes(sprintf('write it as %s', strjoin(R.class, ' or ')), ...
                  stageText(v, use.direction, '', [], {})));
        return;
    end
end
if ~isempty(use.unit) && ~isempty(R.units) && ~hasTerm(R.units, use.unit)
    if ~isempty(at) && hasTerm(st.bindings(at).units, use.unit)
        used = true;
    else
        [h, why] = unitHint(st, use.unit, R.units);
        st = refuse(st, i, sheet, use.unitColumn, shownTerm(use.unit), 'unit not in binding', ...
            sprintf('"%s" is not a source unit "%s" admits (%s).', shownTerm(use.unit), shownTerm(v), ...
                    termNames(R.units)), h, why, ...
            fixes(sprintf('give the value in %s', termNames(R.units)), ...
                  stageText(v, '', '', use.unit, {})));
        return;
    end
end
outside = prefixesOutside(use.terms, R.ontologies);
if ~isempty(R.ontologies) && ~isempty(outside)
    if ~isempty(at) && isempty(prefixesOutside(use.terms, st.bindings(at).ontologies, R.ontologies))
        used = true;
    else
        [h, why] = ontologyHint(st, use.terms, R.ontologies);
        st = refuse(st, i, sheet, use.termColumn, strjoin(outside, ', '), 'outside ontology', ...
            sprintf('"%s" takes terms from %s; %s is outside it.', shownTerm(v), ...
                    strjoin(R.ontologies, ', '), strjoin(outside, ', ')), h, why, ...
            fixes(sprintf('use a term from %s', strjoin(R.ontologies, ', ')), ...
                  sprintf('StagedBindings: variable "%s", ontologies "%s"', shownTerm(v), strjoin(outside, ', '))));
        return;
    end
end
if ~isempty(R.values)
    % a variable's listed values
    for k = 1:numel(use.terms)
        t = use.terms{k};
        if hasTerm(R.values, t)
            continue;
        end
        staged = isempty(strtrim(char(t.node))) && any(strcmp(st.stagedLabels, strtrim(char(t.name))));
        [st, ok] = widenValue(st, i, struct('field', '', 'variable', v), t, R.values, sheet, ...
            use.termColumn, staged);
        if ~ok
            return;
        end
    end
end
if used
    st = useRow(st, at, i);
end
end

function st = fit(st, i, sheet, at, use)
% a row against a staged binding (a staged variable's, or a new one)
b = st.bindings(at);
v = b.variable;
if ~isempty(b.value_kind) && ~kindFits(b.value_kind, use)
    st = refuse(st, i, sheet, 'variable', shownTerm(v), 'binding differs', ...
        sprintf('The binding staged for "%s" takes value kind "%s"; this row''s value is "%s".', ...
                shownTerm(v), b.value_kind, use.kind), 'can''t tell', ...
        'the row and the staged binding disagree, and either may be the one meant', ...
        fixes(sprintf('give a "%s" value', b.value_kind), ...
              sprintf('stage the binding with value_kind "%s" (or a new variable for this value)', use.kind)));
    return;
end
if ~use.entry
    if isempty(b.class)
        if b.from_call
            st.bindings(at).class = {use.direction};
            st.bindings(at).adds.class = {use.direction};
        end
    elseif ~any(ismember(b.class, use.chain))
        if b.from_call
            st.bindings(at).class{end+1} = use.direction;
            st.bindings(at).adds.class{end+1} = use.direction;
        else
            [h, why] = directionHint(b.class, use.direction);
            st = refuse(st, i, sheet, 'variable', shownTerm(v), 'direction not in binding', ...
                sprintf('The binding staged for "%s" admits %s statements, not %s.', ...
                        shownTerm(v), strjoin(b.class, ', '), use.direction), h, why, ...
                fixes(sprintf('write it as %s', strjoin(b.class, ' or ')), ...
                      stageText(v, use.direction, '', [], {})));
            return;
        end
    end
end
if ~isempty(use.unit)
    if isempty(b.units)
        st = refuse(st, i, sheet, 'variable', shownTerm(v), 'binding needs unit', ...
            sprintf(['The binding staged for "%s" states no unit; a staged binding gives at least ' ...
                     'its value kind and unit (StagedBindings.units).'], shownTerm(v)), 'likely gap', ...
            'the staged binding is incomplete', fixes('give no unit', stageText(v, '', '', use.unit, {})));
        return;
    end
    if ~hasTerm(b.units, use.unit)
        [h, why] = unitHint(st, use.unit, b.units);
        st = refuse(st, i, sheet, use.unitColumn, shownTerm(use.unit), 'unit not in binding', ...
            sprintf('The binding staged for "%s" admits %s, not "%s".', shownTerm(v), ...
                    termNames(b.units), shownTerm(use.unit)), h, why, ...
            fixes(sprintf('give the value in %s', termNames(b.units)), stageText(v, '', '', use.unit, {})));
        return;
    end
end
outside = prefixesOutside(use.terms, b.ontologies);
if ~isempty(b.ontologies) && ~isempty(outside)
    [h, why] = ontologyHint(st, use.terms, b.ontologies);
    st = refuse(st, i, sheet, use.termColumn, strjoin(outside, ', '), 'outside ontology', ...
        sprintf('The binding staged for "%s" takes terms from %s, not %s.', shownTerm(v), ...
                strjoin(b.ontologies, ', '), strjoin(outside, ', ')), h, why, ...
        fixes(sprintf('use a term from %s', strjoin(b.ontologies, ', ')), ...
              sprintf('StagedBindings: variable "%s", ontologies "%s"', shownTerm(v), strjoin(outside, ', '))));
    return;
end
st = useRow(st, at, i);
end

% ---- fixed lists -----------------------------------------------------------

function [st, ok] = widenValue(st, i, target, t, list, sheet, column, staged)
% a term T the fixed list LIST does not hold ([adding a value to a fixed
% list is a widening])
ok = false;
v = noVariable();
if isfield(target, 'variable') && isstruct(target.variable)
    v = target.variable;
end
key = keyOf(v, target.field);
at = find(strcmp({st.bindings.key}, key), 1);
if ~isempty(at) && hasTerm(st.bindings(at).values, t)
    ok = true;
    st = useRow(st, at, i);
    return;
end
if staged
    % a staged value stages its own widening
    if isempty(at)
        e = entry(v, target.field, 'widening', '', {}, {}, {}, {t}, false, true);
        e.adds.values = {t};
        st.bindings(end+1) = e;
        at = numel(st.bindings);
    else
        st.bindings(at).values{end+1} = t;
        st.bindings(at).adds.values{end+1} = t;
        if ~st.bindings(at).from_call
            st.bindings(at).from_call = true;
            st.bindings(at).kind = 'widening';
        end
    end
    st = useRow(st, at, i);
    ok = true;
    return;
end
what = target.field;
if isempty(what)
    what = sprintf('"%s"', shownTerm(v));
end
[h, why] = valueHint(t, list);
st = refuse(st, i, sheet, column, shownTerm(t), 'not in closed list', ...
    sprintf('%s must be one of its listed values (%s).', what, termNames(list)), h, why, ...
    fixes(sprintf('use one of %s', termNames(list)), ...
          sprintf('StagedBindings: %s, values "%s" ([adding a value to a fixed list is a widening])', ...
                  ternary(isempty(target.field), sprintf('variable "%s"', shownTerm(v)), ...
                          sprintf('field "%s"', target.field)), shownTerm(t))));
end

% ---- hints -----------------------------------------------------------------

function f = fixes(rowFix, stageFix)
f = struct('row', ['change the row: ' rowFix], 'stage', ['stage this widening: ' stageFix]);
end

function s = stageText(v, direction, kind, unit, ont)
parts = {sprintf('variable "%s"', shownTerm(v))};
if ~isempty(kind)
    parts{end+1} = sprintf('value_kind "%s"', kind);
end
if ~isempty(direction)
    parts{end+1} = sprintf('class "%s"', direction);
end
if ~isempty(unit)
    parts{end+1} = sprintf('units "%s"', shownTerm(unit));
end
if ~isempty(ont)
    parts{end+1} = sprintf('ontologies "%s"', strjoin(ont, ', '));
end
s = ['StagedBindings: ' strjoin(parts, ', ')];
end

function [h, why] = unitHint(st, unit, allowed)
% same quantity: a likely gap; unknown or another quantity: a likely
% error. The registry's canonical_unit stands in for OM's quantity.
c = canonicalOf(st, unit);
cs = unique(cellfun(@(u) canonicalOf(st, u), allowed, 'UniformOutput', false));
cs = cs(~cellfun(@isempty, cs));
if isempty(c)
    h = 'likely error';
    why = sprintf(['the term registry gives "%s" no canonical unit, so its quantity is unknown ' ...
                   '(the canonical unit stands in for OM''s quantity)'], shownTerm(unit));
elseif any(strcmpi(cs, c))
    h = 'likely gap';
    why = sprintf(['"%s" converts to %s, as the allowed units do: the same quantity ' ...
                   '(the term registry''s canonical_unit)'], shownTerm(unit), c);
else
    h = 'likely error';
    if isempty(cs)
        why = sprintf(['"%s" converts to %s; the allowed units have no canonical unit to compare ' ...
                       'with, so it is not shown to be the same quantity'], shownTerm(unit), c);
    else
        why = sprintf('"%s" converts to %s, the allowed units to %s: another quantity', ...
            shownTerm(unit), c, strjoin(cs, ', '));
    end
end
end

function c = canonicalOf(st, u)
c = '';
if isfield(st.ctx, 'canonicalUnit') && isstruct(u)
    c = char(st.ctx.canonicalUnit(u));
end
end

function [h, why] = directionHint(allowed, direction)
timed = {'observation', 'manipulation', 'calculation'};
if strcmp(direction, 'assertion') && ~any(strcmp(allowed, 'assertion')) && all(ismember(allowed, timed))
    h = 'likely error';
    why = sprintf(['T21: the variable is bound only for %s, which have a time, and an assertion has ' ...
                   'none'], strjoin(allowed, ', '));
else
    h = 'can''t tell';
    why = 'no rule settles which direction this value takes';
end
end

function [h, why] = ontologyHint(st, terms, allowed)
h = 'can''t tell';
why = 'no term with the same label was found in an allowed ontology';
for k = 1:numel(terms)
    name = strtrim(char(terms{k}.name));
    if isempty(name)
        continue;
    end
    if isfield(st.ctx, 'similar')
        sim = st.ctx.similar(name);
        for m = 1:numel(sim)
            if strcmp(sim(m).match, 'name') && any(strcmpi(strtok(sim(m).node, ':'), allowed))
                h = 'likely error';
                why = sprintf('the registered term "%s" (%s) has the same label and an allowed prefix', ...
                    sim(m).name, sim(m).node);
                return;
            end
        end
    end
    if isfield(st.ctx, 'ontologyLookup')
        for m = 1:numel(allowed)
            r = st.ctx.ontologyLookup(allowed{m}, name);
            if strcmp(r.state, 'found')
                h = 'likely error';
                why = sprintf('%s holds "%s" (%s)', allowed{m}, r.name, r.node);
                return;
            end
        end
    end
end
end

function [h, why] = valueHint(t, list)
h = 'can''t tell';
why = 'no listed value is like it';
cands = cellfun(@(x) struct('node', char(x.node), 'name', char(x.name), 'synonyms', {{}}), ...
    list, 'UniformOutput', false);
if isempty(cands)
    return;
end
sim = ndi.v2.writer.similarTerms(char(t.name), [cands{:}], 1);
if ~isempty(sim)
    h = 'likely error';
    why = sprintf('the listed value "%s" (%s) is like it (%s match)', sim.name, sim.node, sim.match);
end
end

function [h, why, fx] = newKindHint(st, v, has, wanted)
h = 'another variable';
why = sprintf('"%s" is bound to value kind "%s"', shownTerm(v), has);
fits = fittingVariables(st, v, wanted);
rowFix = sprintf('use a registered variable that takes "%s"', wanted);
if ~isempty(fits)
    rowFix = [rowFix ' (' fits ')'];
end
fx = struct('row', ['change the row: ' rowFix ', or a term from an existing ontology'], ...
    'stage', ['stage a new, more specific variable with its own binding (StagedTerms and ' ...
              'StagedBindings); a binding''s value kind is not widened']);
end

function fits = fittingVariables(st, v, wanted)
fits = '';
if isfield(st.ctx, 'boundVariables')
    cands = st.ctx.boundVariables(wanted);
    if ~isempty(cands)
        sim = ndi.v2.writer.similarTerms(v.name, cands, 3);
        if ~isempty(sim)
            fits = strjoin(arrayfun(@(x) sprintf('"%s" (%s)', x.name, x.node), sim, ...
                'UniformOutput', false), '; ');
        end
    end
end
end

function s = newKindSentence(st, v, has, wanted)
% why a new value kind is refused, and what to do instead (T19's order)
fits = fittingVariables(st, v, wanted);
if ~isempty(fits)
    fits = [' Registered variables taking "' wanted '": ' fits '.'];
end
s = sprintf(['"%s" is bound to value kind "%s"; a "%s" value would change what its values mean, ' ...
             'which a write does not stage (a registry change through the contribution workflow). ' ...
             'Use a registered variable that takes "%s",%s or a term from an existing ontology, or ' ...
             'stage a new, more specific variable with its own binding (StagedTerms and ' ...
             'StagedBindings): [bindings can be staged].'], shownTerm(v), has, wanted, wanted, fits);
end

% ---- scope and report -----------------------------------------------------

function s = scopeOf(st)
% what a build accepts as staged (did2.schema.stagedScope): the labels the
% call stages or the database lists open, the source units staged bindings
% add, and the values they add to fixed lists
b = struct('variable', {}, 'units', {});
vals = {};
for k = 1:numel(st.bindings)
    b(end+1) = struct('variable', st.bindings(k).variable, 'units', {st.bindings(k).units}); %#ok<AGROW>
    vals = [vals, st.bindings(k).values]; %#ok<AGROW>
end
s = struct('labels', {st.stagedLabels}, 'bindings', b, 'values', {vals});
end

function out = report(st)
out = struct('variable', {}, 'field', {}, 'kind', {}, 'value_kind', {}, 'class', {}, 'units', {}, ...
    'ontologies', {}, 'values', {}, 'adds', {}, 'listed', {}, 'rows', {}, 'documents', {}, 'commit', {});
for k = 1:numel(st.bindings)
    b = st.bindings(k);
    if ~b.from_call && isempty(b.rows)
        continue;
    end
    out(end+1) = struct('variable', b.variable, 'field', b.field, 'kind', b.kind, ...
        'value_kind', b.value_kind, 'class', {b.class}, 'units', {b.units}, ...
        'ontologies', {b.ontologies}, 'values', {b.values}, 'adds', b.adds, 'listed', b.listed, ...
        'rows', {unique(b.rows, 'stable')}, 'documents', {usersOf(st, b)}, ...
        'commit', b.from_call && ~strcmp(b.kind, 'covered') && ~isempty(b.rows)); %#ok<AGROW>
end
end

function ids = usersOf(st, b)
% the documents of the rows the binding let through (rows refused for
% another reason, or with no id, are left out): the binding's users, which
% commitBatch records ([adding a value to a fixed list is a widening],
% Jess Haley, 2026-12-21: a release waits for a staged binding in use)
ids = {};
for m = unique(b.rowIdx, 'stable')
    if m < 1 || m > numel(st.R) || st.R(m).refused || isempty(st.R(m).id)
        continue;
    end
    ids{end+1} = char(st.R(m).id); %#ok<AGROW>
end
ids = unique(ids, 'stable');
end

% ---- small helpers -------------------------------------------------------

function st = refuse(st, i, sheet, column, value, code, sentence, hint, reason, fx)
% as ndi.v2.writer.plan's own refusals, with a binding refusal's hint and
% both fixes ([a refusal hints at its kind]); the hint is also said in the
% sentence, for a report read as text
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
for k = 1:numel(st.refusals)
    x = st.refusals(k);
    if strcmp(x.part, part) && x.row == row && strcmp(x.code, code) && strcmp(x.value, value)
        return;   % the same refusal, reached twice (a list and its binding)
    end
end
if nargin < 8
    st.refusals(end+1) = ndi.v2.writer.refusal(part, row, sheet, column, value, code, sentence);
    return;
end
sentence = sprintf('%s Hint: %s (%s). Either %s; or %s.', sentence, hint, reason, fx.row, fx.stage);
st.refusals(end+1) = ndi.v2.writer.refusal(part, row, sheet, column, value, code, sentence, ...
    hint, reason, fx);
end

function st = useRow(st, at, i)
% row I is let through by staged binding AT: its text for the report, and
% its index, for the document id the report names as the binding's user
st.bindings(at).rows{end+1} = rowText(st, i);
st.bindings(at).rowIdx(end+1) = i;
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
    c{end+1} = struct('node', char(fieldOr(x{k}, 'node')), 'name', char(fieldOr(x{k}, 'name'))); %#ok<AGROW>
end
end

function out = mergeTerms(a, b)
out = a;
for k = 1:numel(b)
    if ~hasTerm(out, b{k})
        out{end+1} = b{k}; %#ok<AGROW>
    end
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

function out = prefixesOutside(terms, varargin)
% the CURIE prefixes of TERMS that none of the lists of allowed ontologies hold
allowed = lower([varargin{:}]);
out = {};
for k = 1:numel(terms)
    n = strtrim(char(terms{k}.node));
    if isempty(n)
        continue;
    end
    p = strtok(n, ':');
    if ~any(strcmp(allowed, lower(p)))
        out{end+1} = p; %#ok<AGROW>
    end
end
out = unique(out, 'stable');
end

function t = termNames(list)
t = strjoin(cellfun(@shownTerm, list, 'UniformOutput', false), ', ');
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
