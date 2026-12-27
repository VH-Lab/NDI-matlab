function [tf, why] = bindingAdmitted(ctx, x, labelNodes)
%BINDINGADMITTED Does the loaded binding registry admit everything a staged binding stages?
%
%   [TF, WHY] = ndi.v2.writer.bindingAdmitted(CTX, X, LABELNODES) takes X,
%   one staged binding as did2.database.sqlitedb.stagedBindings lists it
%   (`variable`, `field`, `value_kind`, `class`, `units`, `ontologies`,
%   `values`), and answers whether the binding registry the writer's schema
%   has loaded (CTX, ndi.v2.writer.context) now holds all of it. WHY is one
%   sentence: what is not admitted yet, or '' when TF is true.
%
%   It is how a staged binding is known to be accepted ([only Jess Haley
%   accepts terms into the registry], [bindings can be staged], [adding a
%   value to a fixed list is a widening], Jess Haley, 2026-12-21): only an
%   accepted binding reaches the registry, so the registry admitting it is
%   the record of its acceptance. ndi.v2.writer.resolveStagedBindings marks
%   what it admits resolved; ndi.v2.writer.suggestTerms leaves it out of a
%   submission.
%
%   - A variable's binding (CTX.binding): the registered row's value kind
%     (the class/value-kind pairing the staged classes take,
%     ndi.v2.writer.bindingShape) is the staged one, and it holds every
%     staged direction, ontology, source unit and listed value.
%   - A fixed list no variable keys (`field` 'relation' or 'entity_type';
%     CTX.fixedList): the registry's list holds every staged value.
%   - A staged value or variable with no node: DID-matlab's ResolvedTerms
%     writes the resolved node into the staged-binding list (values and
%     units; a staged variable's binding is re-keyed by its node), so a
%     node is normally there. Only for a row written before that, the
%     label is looked up in LABELNODES (a containers.Map, staged label to
%     the node the staged-term list resolved it to; optional) as a
%     fallback; a label not resolved yet is not admitted.
%
%   Builder's choices: values and units are compared by node (CURIE,
%   case-insensitive); a field with no registry list known to CTX is not
%   admitted (not measured), with WHY saying so.
%
%   See also ndi.v2.writer.resolveStagedBindings, ndi.v2.writer.suggestTerms.

if nargin < 3 || isempty(labelNodes)
    labelNodes = containers.Map('KeyType', 'char', 'ValueType', 'char');
end
tf = false;
field = '';
if isfield(x, 'field') && ~isempty(x.field)
    field = char(x.field);
end
vals = {};
if isfield(x, 'values') && ~isempty(x.values)
    vals = x.values;
end
if ~isempty(field)
    if ~isfield(ctx, 'fixedList')
        why = sprintf('the writer''s context reads no registry list for `%s` (not measured)', field);
        return;
    end
    L = ctx.fixedList(field);
    if ~L.found
        why = sprintf('no registry list is known for `%s` (not measured)', field);
        return;
    end
    [tf, why] = valuesIn(vals, L.values, labelNodes, sprintf('the registry''s `%s` list', field));
    return;
end
v = x.variable;
node = strtrim(char(v.node));
if isempty(node) && isKey(labelNodes, strtrim(char(v.name)))
    node = labelNodes(strtrim(char(v.name)));
end
if isempty(node)
    why = sprintf('the variable "%s" is still a staged term (resolve it first)', char(v.name));
    return;
end
if ~isfield(ctx, 'binding')
    why = 'the writer''s context reads no binding registry (not measured)';
    return;
end
R = ctx.binding(struct('node', node, 'name', char(v.name)));
cls = cellstr(x.class);
if isempty(x.class)
    cls = {};
end
R = ndi.v2.writer.bindingShape(R, cls, @(k) strcmp(k, char(x.value_kind)));
if ~R.found
    why = sprintf('the registry has no binding for "%s" (%s)', char(v.name), node);
    return;
end
if ~isempty(x.value_kind) && ~strcmp(char(R.value_kind), char(x.value_kind))
    why = sprintf('the registry binds "%s" to value kind "%s", not "%s"', char(v.name), ...
        char(R.value_kind), char(x.value_kind));
    return;
end
missing = setdiff(cls, cellstr(R.class), 'stable');
if ~isempty(missing)
    why = sprintf('the registry''s binding for "%s" does not admit %s', char(v.name), strjoin(missing, ', '));
    return;
end
ont = cellstr(x.ontologies);
if isempty(x.ontologies)
    ont = {};
end
missing = ont(~ismember(lower(ont), lower(cellstr(R.ontologies))));
if ~isempty(missing)
    why = sprintf('the registry''s binding for "%s" does not take terms from %s', char(v.name), ...
        strjoin(missing, ', '));
    return;
end
regUnits = {};
if isfield(R, 'units')
    regUnits = R.units;
end
[ok, why] = valuesIn(x.units, regUnits, labelNodes, sprintf('the source units of "%s"', char(v.name)));
if ~ok
    return;
end
regVals = {};
if isfield(R, 'values')
    regVals = R.values;
end
[tf, why] = valuesIn(vals, regVals, labelNodes, sprintf('the listed values of "%s"', char(v.name)));
end

function [tf, why] = valuesIn(given, list, labelNodes, what)
% every term of GIVEN is in LIST, by node (a nodeless one by the node its
% label resolved to)
tf = true;
why = '';
if isstruct(list)
    list = num2cell(list);
end
nodes = cellfun(@(r) lower(strtrim(char(r.node))), list, 'UniformOutput', false);
for k = 1:numel(given)
    u = given{k};
    n = strtrim(char(u.node));
    if isempty(n) && isKey(labelNodes, strtrim(char(u.name)))
        n = labelNodes(strtrim(char(u.name)));
    end
    if isempty(n)
        tf = false;
        why = sprintf('"%s" is still a staged term (resolve it first)', char(u.name));
        return;
    end
    if ~any(strcmp(nodes, lower(n)))
        tf = false;
        why = sprintf('%s do not hold "%s" (%s)', what, char(u.name), n);
        return;
    end
end
end
