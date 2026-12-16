function body = flatBody(body)
%FLATBODY A test's hand-built v2 fixture body, with class blocks, written flat.
%
%   TEST FIXTURES ONLY. This was ndi.v2.layoutBody, which the second pass
%   called to flatten the nested bodies it assembled in memory. The second
%   pass now writes its bodies flat (ndi.migrate.internal.etaShape;
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-15 [no nested v2 governs stored documents];
%   Waltham-Data-Science/did-schema#569), so no source file calls it; tests
%   that describe a fixture by its classes' blocks use it to write the flat
%   document a writer would.
%
%   BODY = ndi.unittest.fixtures.flatBody(BODY) returns BODY unchanged on a nested schema
%   (did-schema `main` today), for a body that is already flat, and for a
%   body whose class the v2 schema does not hold (a did_v1 document stays
%   nested on either layout). On a flat schema a body built
%   with class blocks (`base`, `entity`, `statement`, ...) is rewritten flat
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-11-30 [flat document layout is the target]; 2026-12-01 [no
%   nested v2; layout switch is temporary]; Waltham-Data-Science/did-schema#414):
%
%     - the envelope (`document_class`, `depends_on`, `files`) is kept; a
%       superclass `base` is written under the root's name where the schema
%       renamed it (ndi.v2.rootClassName: `document`);
%     - `base.id` becomes `id`, and the creation timestamp (whichever name the
%       body used: creation_timestamp, document_creation_timestamp, or the v1
%       datestamp) is written under the name the root class declares;
%     - every other block's fields move to the top level, one namespace; a
%       name two blocks hold with different values is an error
%       ('ndi:unittest:fixtures:flatBody:ambiguousField'), as did2.build refuses it;
%     - `base.session_id` becomes the root's field where the root declares
%       it, a `session_id` edge where it does not, and nothing where
%       membership is stated (ndi.v2.sessionIsStated: the root declares
%       neither; [session membership is stated, not stored], 2026-11-30);
%     - a value kind's cell, `<kind>.value`, is written under the field the
%       schema names for the kind (ndi.v2.valueCellName: `mass`, `term`, ...;
%       [a quantity cell is named for its kind], 2026-12-02);
%     - the data-body flag `value.data_body` is written as `external`
%       ([data_body flag is external], 2026-12-01), and the entity's
%       `entity.type` as `entity_type` ([timestamps, entity_type and
%       text_kind], 2026-12-01), as ndi.v2.flatFieldName names them;
%     - a field renamed by name with the flat layout is written under its
%       flat name (ndi.v2.flatFieldName: [field renames for consistency]
%       and the file part of [timestamps, entity_type and text_kind],
%       2026-12-01);
%     - the creation timestamp is document_creation_timestamp
%       ([document_creation_timestamp], 2026-12-01).
%
%   A body built with did2.build, or by ndi.migrate.internal.etaShape, is
%   already in that layout.
%
%   See also ndi.v2.isFlatDocument, ndi.v2.valueCellName,
%   ndi.v2.blockOf.
arguments
    body
end
if ~isstruct(body) || ~isscalar(body) || ~isfield(body, 'base') ...
        || ~isfield(body, 'document_class')
    return;
end
c = did2.schema.cache.shared();
className = char(body.document_class.class_name);
if ~c.hasClass(className)
    return;   % a did_v1 document keeps its blocks
end
envelope = {'document_class', 'depends_on', 'files', 'file'};
flat = struct();
flat.document_class = withRootName(body.document_class, c);
if isfield(body, 'depends_on')
    flat.depends_on = body.depends_on;
end
from = struct();

% the root block: id and the creation timestamp under the root's own name
b = body.base;
if isstruct(b) && isscalar(b)
    if isfield(b, 'id')
        flat.id = b.id;
        from.id = 'base';
    end
    stamps = {'creation_timestamp', 'document_creation_timestamp', 'datestamp'};
    given = stamps(isfield(b, stamps));
    if ~isempty(given)
        flat.(rootStampName(c)) = b.(given{1});
        from.(rootStampName(c)) = 'base';
    end
    rest = setdiff(fieldnames(b), [{'id'}, stamps], 'stable');
    for k = 1:numel(rest)
        % a root field the schema declares (session_id, while it is a field)
        if rootDeclares(c, rest{k})
            flat.(rest{k}) = b.(rest{k});
            from.(rest{k}) = 'base';
        elseif strcmp(rest{k}, 'session_id') && ~isempty(b.session_id) ...
                && ~ndi.v2.sessionIsStated()
            % the session as the root's `session_id` edge, where the schema
            % keeps it as an edge (as ndi.migrate.internal.withSessionId
            % writes it). Where membership is stated (ndi.v2.sessionIsStated;
            % did-schema [session membership is stated, not stored], Jess
            % Haley, 2026-11-30) the session is not stored: it is dropped.
            flat = withSessionEdge(flat, char(b.session_id));
        end
    end
end

names = fieldnames(body);
for i = 1:numel(names)
    blockName = names{i};
    if any(strcmp(blockName, [envelope, {'base'}]))
        continue;
    end
    blk = body.(blockName);
    if ~isstruct(blk) || ~isscalar(blk)
        error('ndi:unittest:fixtures:flatBody:notABlock', ...
            'Body of class "%s" holds "%s", which is not a class block.', ...
            className, blockName);
    end
    fns = fieldnames(blk);
    for j = 1:numel(fns)
        fn = fns{j};
        target = fn;
        if strcmp(fn, 'value') && isValueKind(c, blockName)
            target = ndi.v2.valueCellName(blockName);   % the cell named for its kind
        else
            % a field renamed for the flat layout: value.data_body ->
            % external, entity.type -> entity_type, and the renames by name
            % (global_identifier -> global_identifiers, ...; ndi.v2.flatFieldName)
            target = ndi.v2.flatFieldName(blockName, fn);
        end
        if any(strcmp(target, envelope))
            error('ndi:unittest:fixtures:flatBody:ambiguousField', ...
                ['Field "%s" of block "%s" is named like an envelope key; a ' ...
                 'flat document cannot hold it.'], fn, blockName);
        end
        if isfield(flat, target)
            if ~isequal(flat.(target), blk.(fn))
                error('ndi:unittest:fixtures:flatBody:ambiguousField', ...
                    ['Field "%s" is held by blocks %s and %s with different ' ...
                     'values; a flat document holds one.'], target, ...
                    from.(target), blockName);
            end
            continue;
        end
        flat.(target) = blk.(fn);
        from.(target) = blockName;
    end
end
if isfield(body, 'files')
    flat.files = body.files;
end
if ndi.v2.sessionIsStated()
    flat = withoutSessionEdge(flat);   % a stated membership is never stored
end
body = flat;
end

function dc = withRootName(dc, c)
% DC with a superclass entry `base` named as the schema names its root
% (ndi.v2.rootClassName: `document` after the flat switch renamed it), when
% the schema no longer holds `base`: a hand-built chain written before the
% writer asked the schema still validates against the schema-derived chain
if ~isfield(dc, 'superclasses') || isempty(dc.superclasses) || c.hasClass('base')
    return;
end
root = ndi.v2.rootClassName();
if strcmp(root, 'base')
    return;
end
sc = dc.superclasses;
if isstruct(sc) && isfield(sc, 'class_name')
    for k = 1:numel(sc)
        if strcmp(char(sc(k).class_name), 'base')
            sc(k).class_name = root;
        end
    end
elseif iscell(sc)
    for k = 1:numel(sc)
        if isstruct(sc{k}) && isfield(sc{k}, 'class_name') && strcmp(char(sc{k}.class_name), 'base')
            sc{k}.class_name = root;
        elseif (ischar(sc{k}) || isstring(sc{k})) && strcmp(char(sc{k}), 'base')
            sc{k} = root;
        end
    end
end
dc.superclasses = sc;
end

function body = withoutSessionEdge(body)
% BODY without a `session_id` depends_on entry
if ~isfield(body, 'depends_on') || isempty(body.depends_on)
    return;
end
deps = body.depends_on;
if iscell(deps), deps = [deps{:}]; end
if isstruct(deps) && isfield(deps, 'name')
    keep = ~strcmp(arrayfun(@(d) char(d.name), deps, 'UniformOutput', false), 'session_id');
    if ~all(keep)
        body.depends_on = deps(keep);
    end
end
end

function name = rootStampName(~)
% document_creation_timestamp on a flat schema, unless its root still declares
% only creation_timestamp (ndi.v2.flatFieldName)
name = ndi.v2.flatFieldName('base', 'creation_timestamp');
end

function tf = rootDeclares(c, fieldName)
tf = classDeclares(c, rootClass(c), fieldName);
end

function r = rootClass(c)
r = 'base';
if ~c.hasClass('base') && c.hasClass('document')
    r = 'document';
end
end

function tf = classDeclares(c, className, fieldName)
tf = false;
own = c.ownFields(className);
for k = 1:numel(own)
    if isstruct(own{k}) && isfield(own{k}, 'name') && strcmp(char(own{k}.name), fieldName)
        tf = true;
        return;
    end
end
end

function tf = isValueKind(c, blockName)
tf = c.hasClass(blockName) && any(strcmp(c.superclasses(blockName), 'value'));
end

function body = withSessionEdge(body, sessionId)
% BODY with a `session_id` edge to SESSIONID, unless it already has one
deps = struct('name', {}, 'value', {});
if isfield(body, 'depends_on') && ~isempty(body.depends_on)
    deps = body.depends_on;
    if iscell(deps), deps = [deps{:}]; end
end
if isstruct(deps) && isfield(deps, 'name') && ~isempty(deps) ...
        && any(strcmp(arrayfun(@(d) char(d.name), deps, 'UniformOutput', false), 'session_id'))
    return;
end
key = 'value';
if isstruct(deps) && ~isempty(fieldnames(deps)) && ~isfield(deps, 'value') ...
        && isfield(deps, 'document_id')
    key = 'document_id';
end
if isempty(deps)
    deps = struct('name', 'session_id', key, sessionId);
else
    f = fieldnames(deps);
    add = cell2struct(repmat({''}, numel(f), 1), f, 1);
    add.name = 'session_id';
    add.(key) = sessionId;
    deps = [reshape(deps, 1, []), add];
end
body.depends_on = deps;
end
