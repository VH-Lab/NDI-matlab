function K = kindDefining(reg)
%KINDDEFINING The binding registry's kind-defining variables, each with the entity type whose kind it states.
%
%   K = ndi.v2.writer.kindDefining(REG) reads REG, the binding registry
%   (did-schema schemas/registry/binding_registry_meta.json, decoded), and
%   returns what the v2 writer's kind check reads (ndi.v2.writer.plan,
%   REPORT.kind_statements).
%
%   THE DECISION. Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [kind-defining statements]:
%   "the `subject_defining` flag becomes `kind_defining`; each flagged row
%   names the entity type whose kind it states (organism: Species; device:
%   Equipment Type; cell: cell type; cell culture: culture type; material
%   entity: material type); the writer and the corpus checks warn, never
%   refuse, on an entity of such a type with no kind statement;
%   Developmental Stage is unflagged". VH-Lab/NDI-matlab#1501.
%
%   BOTH SPELLINGS. A subject_statement_bindings row is kind-defining when
%   its `kind_defining` is true, or, on a row with no `kind_defining` (a
%   registry from before the rename, Waltham-Data-Science/did-schema#710),
%   when its `subject_defining` is true. The entity type is the row's
%   `kind_of` (an entity_type_bindings handle); a row with no `kind_of`
%   takes the type the decision names for its variable, by node:
%     NCIT:C45293  Species         organism
%     NCIT:C178920 Equipment Type  device
%     EFO:0000324  cell type       cell
%     EMPTY:0000357 culture type   culture
%     EMPTY:0000354 material type  material
%   A flagged row with no `kind_of` whose variable is none of these (the
%   old registry's Developmental Stage, which the decision unflags) is not
%   read: it is listed in K.skipped, never counted as a kind.
%   The handle is matched against entity_type_bindings' `handle` column for
%   the type's node; a handle no row has is listed in K.unresolved.
%
%   K (plain data), denominators first:
%     rows_read   how many subject_statement_bindings rows were read
%     flagged     how many of them are flagged (either spelling)
%     flag        'kind_defining', 'subject_defining', 'both' (rows of each)
%                 or 'none'
%     kinds       struct array, one per kind read: variable ({node, name}),
%                 handle, entity_type (the type's node), flag (the spelling
%                 the row used), kind_of_given (false when the type came
%                 from the table above)
%     skipped     names of flagged rows not read (no `kind_of`, no default)
%     unresolved  'variable -> handle' of rows whose handle no
%                 entity_type_bindings row has
%
%   See also ndi.v2.writer.plan, ndi.v2.writer.context.

K = struct('rows_read', 0, 'flagged', 0, 'flag', 'none', ...
    'kinds', struct('variable', {}, 'handle', {}, 'entity_type', {}, 'flag', {}, 'kind_of_given', {}), ...
    'skipped', {{}}, 'unresolved', {{}});
rows = listRows(reg, 'subject_statement_bindings');
types = listRows(reg, 'entity_type_bindings');
K.rows_read = numel(rows);
spellings = {};
for k = 1:numel(rows)
    r = rows{k};
    if ~isstruct(r) || ~isfield(r, 'variable') || ~isstruct(r.variable)
        continue;
    end
    if isfield(r, 'kind_defining') && ~isempty(r.kind_defining)
        flag = 'kind_defining';
        on = isTrue(r.kind_defining);
    elseif isfield(r, 'subject_defining') && ~isempty(r.subject_defining)
        flag = 'subject_defining';
        on = isTrue(r.subject_defining);
    else
        on = false;
    end
    if ~on
        continue;
    end
    K.flagged = K.flagged + 1;
    spellings{end+1} = flag; %#ok<AGROW>
    v = struct('node', strtrim(textOf(r.variable, 'node')), 'name', strtrim(textOf(r.variable, 'name')));
    handle = strtrim(textOf(r, 'kind_of'));
    given = ~isempty(handle);
    if ~given
        handle = defaultHandle(v.node);
    end
    if isempty(handle)
        K.skipped{end+1} = v.name;
        continue;
    end
    node = typeNode(types, handle);
    if isempty(node)
        K.unresolved{end+1} = [v.name ' -> ' handle];
        continue;
    end
    K.kinds(end+1) = struct('variable', v, 'handle', handle, 'entity_type', node, ...
        'flag', flag, 'kind_of_given', given);
end
spellings = unique(spellings);
if numel(spellings) == 1
    K.flag = spellings{1};
elseif numel(spellings) > 1
    K.flag = 'both';
end
end

function h = defaultHandle(node)
% the entity type the decision names for a kind variable, by its node, for a
% row that gives no `kind_of` (a registry before did-schema#710)
table = {'NCIT:C45293', 'organism'; 'NCIT:C178920', 'device'; 'EFO:0000324', 'cell'; ...
    'EMPTY:0000357', 'culture'; 'EMPTY:0000354', 'material'};
h = '';
at = find(strcmpi(table(:, 1), node), 1);
if ~isempty(at)
    h = table{at, 2};
end
end

function n = typeNode(types, handle)
n = '';
for k = 1:numel(types)
    t = types{k};
    if isstruct(t) && strcmp(strtrim(textOf(t, 'handle')), handle)
        n = strtrim(textOf(t, 'node'));
        return;
    end
end
end

function rows = listRows(reg, list)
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

function t = textOf(s, f)
t = '';
if isstruct(s) && isfield(s, f) && (ischar(s.(f)) || (isstring(s.(f)) && isscalar(s.(f))))
    t = char(s.(f));
end
end

function tf = isTrue(x)
tf = (islogical(x) || isnumeric(x)) && isscalar(x) && logical(x);
end
