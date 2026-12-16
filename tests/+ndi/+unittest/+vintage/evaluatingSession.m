function S = evaluatingSession(bodies)
%EVALUATINGSESSION A FakeSearchSession that evaluates each query against BODIES.
%
%   S = ndi.unittest.vintage.evaluatingSession(BODIES). BODIES is a cell of
%   document structs; S.database_search(Q) returns, as ndi.document, those
%   Q matches, in the order given. `isa`, `depends_on` and `or` are evaluated
%   here; every other operation by did.datastructures.fieldsearch (the
%   evaluator of ndi.unittest.vintage.TestElementClassByNode). The session
%   has no edge, value or JSON search, so every reader takes its whole-
%   document path.
%
%   See also ndi.unittest.vintage.FakeSearchSession.

% the bodies in the loaded schema's layout (ndi.unittest.fixtures.flatBody: unchanged on
% a nested schema, flat on a flat one, did-schema #414), as a database built
% on that schema holds them, so the queries the readers build match them
held = cellfun(@(p) ndi.document(ndi.unittest.fixtures.flatBody(p)), bodies, 'UniformOutput', false);
S = ndi.unittest.vintage.FakeSearchSession(@(q) answer(q, held));
end

function d = answer(q, held)
ss = q.searchstructure;
if isempty(held)
    d = {};
    return;
end
pick = cellfun(@(x) matches(x.document_properties, ss), held);
d = held(pick);
end

function tf = matches(p, ss)
tf = true;
for k = 1:numel(ss)
    e = ss(k);
    op = char(e.operation);
    neg = startsWith(op, '~');
    base = op(1 + neg:end);
    switch base
        case 'or'
            r = matches(p, e.param1) || matches(p, e.param2);
        case 'isa'
            r = isaDoc(p, char(e.param1));
        case 'depends_on'
            r = dependsOn(p, char(e.param1), e.param2);
        otherwise
            if strcmp(char(e.field), 'base.id') && ~isfield(p, 'base') && isfield(p, 'id')
                e.field = 'id';   % a flat document's id, as did2's query layer reads `base.id`
            end
            r = logical(did.datastructures.fieldsearch(p, e));
            neg = false;   % fieldsearch applies '~' itself
    end
    if neg
        r = ~r;
    end
    if ~r
        tf = false;
        return;
    end
end
end

function tf = isaDoc(p, cls)
tf = false;
if ~isfield(p, 'document_class'); return; end
dc = p.document_class;
if strcmp(char(dc.class_name), cls)
    tf = true;
    return;
end
if isfield(dc, 'superclasses')
    sc = dc.superclasses;
    if isstruct(sc); sc = num2cell(sc); end
    for k = 1:numel(sc)
        if isstruct(sc{k}) && strcmp(char(sc{k}.class_name), cls)
            tf = true;
            return;
        end
    end
end
end

function tf = dependsOn(p, name, value)
tf = false;
if ~isfield(p, 'depends_on') || isempty(p.depends_on); return; end
want = cellstr(value);
deps = p.depends_on;
if isstruct(deps); deps = num2cell(deps); end
for k = 1:numel(deps)
    dep = deps{k};
    if ~isempty(name) && ~strcmp(name, '*') && ~strcmp(char(dep.name), name)
        continue;
    end
    v = '';
    if isfield(dep, 'value') && ~isempty(dep.value); v = char(dep.value); end
    if isfield(dep, 'document_id') && ~isempty(dep.document_id); v = char(dep.document_id); end
    if any(strcmp(v, want))
        tf = true;
        return;
    end
end
end
