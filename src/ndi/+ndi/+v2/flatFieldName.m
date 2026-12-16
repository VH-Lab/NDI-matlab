function name = flatFieldName(className, field, options)
%FLATFIELDNAME The name a class's field has in the layout the loaded v2 schema uses.
%
%   NAME = ndi.v2.flatFieldName(CLASSNAME, FIELD) is FIELD's name on the
%   loaded schema, where every v2 document is flat (did-schema [no nested
%   v2; layout switch is temporary], Jess Haley, 2026-12-01).
%   FIELD may be a field path ('filename', 'dimensions[*].n', 'type.node');
%   its first segment is the field and the rest is kept. A field that was
%   not renamed keeps its name. This is the one table of the flat renames;
%   ndi.v2.fieldName(NAME) is ndi.v2.flatFieldName('', NAME).
%
%   The renames (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Waltham-Data-Science/did-schema#414), in two groups:
%
%   1. Renames of one class's field (or the root's), read through CLASSNAME:
%        entity.type              -> entity_type
%            (Decided by Jess Haley, 2026-12-01 [timestamps, entity_type and text_kind])
%        value.data_body          -> external
%            (2026-12-01 [data_body flag is external]; 2026-12-03 [external is
%            declared on value, not in the kind cell])
%        base.creation_timestamp  -> document_creation_timestamp
%        (and v1's base.datestamp)
%            (2026-12-01 [document_creation_timestamp]; 2026-11-30 [flat
%            document layout is the target]: the root class `document`)
%      CLASSNAME is the class FIELD is read through: the declaring class or
%      one below it (an `entity` field read through `entity`, `value`'s
%      through a value kind, the root's through any named class). With
%      CLASSNAME '' (ndi.v2.fieldName) none of these applies.
%
%   2. Renames of a field one class declares, made through that class:
%        Decided by Jess Haley, 2026-12-01 [field renames for consistency]:
%          global_identifier -> global_identifiers   (entity)
%          file_pattern      -> file_patterns        (epoch_file_pattern)
%          epoch_map_pattern -> probe_map_patterns   (epoch_file_pattern)
%          epoch_map_format  -> probe_map_class      (epoch_file_pattern;
%                               Jess Haley, 2026-12-10: probe_map_class,
%                               not probe_map_format)
%          filename          -> file_name            (data_body)
%        Decided by Jess Haley, 2026-12-01 [timestamps, entity_type and
%        text_kind], the file part:
%          file_created      -> file_creation_timestamp      (data_body)
%          file_modified     -> file_modification_timestamp  (data_body)
%      Each is routed through its declaring class. CLASSNAME is the class
%      FIELD belongs to; with CLASSNAME '' (ndi.v2.fieldName(NAME)) it is
%      the declaring class above. The old name becomes the new one only
%      when CLASSNAME, or a class in its chain, declares the new name: a
%      field of another class that happens to share the name (a `filename`
%      of a class that is not a data_body) keeps its name.
%
%   A new name is never turned back into the old one. A schema whose class
%   still declared the old name (did-schema at 8f79be1d, which the
%   configuration-shape tests read) was the only reason to; it is gone
%   (did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15
%   [configuration shape removed]).
%
%   NAME = ndi.v2.flatFieldName(CLASSNAME, FIELD, 'Declared', false) is the
%   READ form (ndi.v2.blockOf): a group-2 rename is made whenever
%   CLASSNAME's chain holds the declaring class, without asking what the
%   schema declares, so a flat document is read under either spelling.
%
%   See also ndi.v2.fieldName, ndi.v2.layoutPath,
%   ndi.v2.classFieldQuery, ndi.v2.blockOf, ndi.v2.setBlockField,
%   ndi.migrate.internal.etaShape.
arguments
    className {mustBeTextScalar}
    field {mustBeTextScalar}
    options.Declared (1,1) logical = true
end
field = char(field);
className = char(className);
name = field;
% a field path: its first segment is the field
head = regexp(field, '^[^.\[]+', 'match', 'once');
rest = field(numel(head)+1:end);

% 2. renames of a field one class declares, routed through that class
[old, new, declarer] = byNameRenames();
c = [];
try
    c = did2.schema.cache.shared();
catch
end
k = find(strcmp(head, old), 1);
if ~isempty(k)
    if renamedHere(c, className, declarer{k}, new{k}, options.Declared)
        name = [new{k} rest];
    end
    return;
end
if any(strcmp(head, new))
    return;   % already the new name
end

% 1. renames of one class's field (or the root's), read through CLASSNAME
%           declaring class   old name               new name
renames = {'entity',          'type',                'entity_type'; ...
           'value',           'data_body',           'external'; ...
           '',                'creation_timestamp',  'document_creation_timestamp'; ...
           '',                'datestamp',           'document_creation_timestamp'};
row = find(strcmp(renames(:, 2), head));
if isempty(row) || isempty(className)
    return;
end
chain = chainOf(c, className);
for r = reshape(row, 1, [])
    declarer = renames{r, 1};
    if isempty(declarer)
        % the root class: `base`, or `document` once it is renamed; every
        % class is below it
        declarer = rootClass(c);
    elseif ~any(strcmp(chain, declarer))
        continue;
    end
    name = [renames{r, 3} rest];
    return;
end
end

function [old, new, declarer] = byNameRenames()
%   old name             new name                       declaring class
rows = { ...
    'global_identifier', 'global_identifiers',          'entity'; ...
    'file_pattern',      'file_patterns',               'epoch_file_pattern'; ...
    'epoch_map_pattern', 'probe_map_patterns',          'epoch_file_pattern'; ...
    'epoch_map_format',  'probe_map_class',             'epoch_file_pattern'; ...
    'filename',          'file_name',                   'data_body'; ...
    'file_created',      'file_creation_timestamp',     'data_body'; ...
    'file_modified',     'file_modification_timestamp', 'data_body'};
old = rows(:, 1)';
new = rows(:, 2)';
declarer = rows(:, 3)';
end

function m = memo(c)
% the per-schema memo of chainOf and ownFieldNames: one set of maps per
% did2.schema.cache.shared() instance (setSchemaPath builds a new one, so a
% change of schema path starts a new memo); no memo without a cache
persistent owner store
if isempty(c)
    m = struct('chain', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
        'own', containers.Map('KeyType', 'char', 'ValueType', 'any'));
    return;
end
if isempty(store) || isempty(owner) || ~isvalid(owner) || owner ~= c
    owner = c;
    store = struct('chain', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
        'own', containers.Map('KeyType', 'char', 'ValueType', 'any'));
end
m = store;
end

function chain = chainOf(c, className)
% CLASSNAME, its superclasses on the loaded schema, its 2026-10-08 aliases,
% and `entity` for an entity class merged into it (memoised per schema)
m = memo(c);
if isKey(m.chain, className)
    chain = m.chain(className);
    return;
end
chain = computeChain(c, className);
m.chain(className) = chain;
end

function chain = computeChain(c, className)
chain = {className};
if ~isempty(c)
    try
        if c.hasClass(className)
            chain = [chain, reshape(cellstr(c.superclasses(className)), 1, [])];
        end
    catch
    end
end
chain = [chain, ndi.v2.vetaAliases(className)];
if ~isempty(ndi.v2.entityTypesFor(className))
    chain{end+1} = 'entity';   % an entity class merged into `entity` on 2026-10-08
end
end

function tf = renamedHere(c, className, declarer, newName, declared)
% true when the group-2 rename to NEWNAME applies to a field of CLASSNAME
% ('' = the declaring class)
if isempty(className)
    className = declarer;
end
chain = chainOf(c, className);
if ~declared
    tf = any(strcmp(chain, declarer));
    return;
end
names = declaredNames(c, chain);
tf = any(strcmp(names, newName));
end

function names = declaredNames(c, chain)
% the field names the classes of CHAIN declare on the loaded schema
names = {};
if isempty(c)
    return;
end
for i = 1:numel(chain)
    names = [names, ownFieldNames(c, chain{i})]; %#ok<AGROW>
end
end

function names = ownFieldNames(c, className)
% the field names CLASSNAME itself declares (memoised per schema)
m = memo(c);
if isKey(m.own, className)
    names = m.own(className);
    return;
end
names = computeOwnFieldNames(c, className);
m.own(className) = names;
end

function names = computeOwnFieldNames(c, className)
names = {};
try
    if ~c.hasClass(className)
        return;
    end
    own = c.ownFields(className);
catch
    return;
end
names = cell(1, numel(own));
for k = 1:numel(own)
    f = own{k};
    if isstruct(f) && isfield(f, 'name')
        names{k} = char(f.name);
    else
        names{k} = '';
    end
end
end

function r = rootClass(c)
r = 'base';
try
    if ~c.hasClass('base') && c.hasClass('document')
        r = 'document';
    end
catch
end
end

