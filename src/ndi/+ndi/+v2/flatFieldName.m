function name = flatFieldName(className, field)
%FLATFIELDNAME The name a class's field has in the layout the loaded v2 schema uses.
%
%   NAME = ndi.v2.flatFieldName(CLASSNAME, FIELD) is FIELD's name on the
%   loaded schema: its flat name on a flat schema (ndi.v2.isFlat; the
%   layout key in did_schema_meta.json decides), and its name before the
%   flat renames on a nested one (did-schema `main` today, no layout key).
%   FIELD may be a field path ('filename', 'dimensions[*].n', 'type.node');
%   its first segment is the field and the rest is kept. A field that was
%   not renamed keeps its name. This is the one table of the flat renames;
%   ndi.v2.fieldName(NAME) is ndi.v2.flatFieldName('', NAME).
%
%   The renames (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Waltham-Data-Science/did-schema#414), in two groups:
%
%   1. Renames of one class's field (or the root's), read through CLASSNAME
%      and checked against the schema's declaration:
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
%      CLASSNAME '' (ndi.v2.fieldName) none of these applies. On a flat
%      schema whose declaring class still declares the old name and not the
%      new one, the old name is kept (a flat schema that has not yet renamed
%      the field keeps working). On a nested schema FIELD is returned as is.
%
%   2. Renames made by name, whatever CLASSNAME is (CLASSNAME may be ''):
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
%      These go by the layout key alone, in both directions: on a flat
%      schema the old name becomes the new one; on a nested schema a new
%      name asked for becomes the old one.
%
%   One rename of [field renames for consistency] changes the value too, so
%   it is not here: epoch_parameter_reader.file_regex -> file_patterns (a
%   one-entry list; ndi.daq.metadatareader). acquisition_reader keeps
%   `reader_string` on the did-schema flat switch (the reader design is
%   undecided); ndi.daq.readerStringOf still reads a `format` term.
%
%   See also ndi.v2.fieldName, ndi.v2.isFlat, ndi.v2.layoutPath,
%   ndi.v2.classFieldQuery, ndi.v2.blockOf, ndi.v2.setBlockField,
%   ndi.v2.layoutBody.
arguments
    className {mustBeTextScalar}
    field {mustBeTextScalar}
end
field = char(field);
className = char(className);
name = field;
% a field path: its first segment is the field
head = regexp(field, '^[^.\[]+', 'match', 'once');
rest = field(numel(head)+1:end);
flat = ndi.v2.isFlat();

% 2. renames by name, by the layout key alone
[old, new] = byNameRenames();
if flat
    k = find(strcmp(head, old), 1);
    if ~isempty(k)
        name = [new{k} rest];
        return;
    end
else
    k = find(strcmp(head, new), 1);
    if ~isempty(k)
        name = [old{k} rest];
    end
    return;   % group 1 renames nothing on a nested schema
end

% 1. renames of one class's field, checked against the declaration
%           declaring class   old name               new name
renames = {'entity',          'type',                'entity_type'; ...
           'value',           'data_body',           'external'; ...
           '',                'creation_timestamp',  'document_creation_timestamp'; ...
           '',                'datestamp',           'document_creation_timestamp'};
row = find(strcmp(renames(:, 2), head));
if isempty(row) || isempty(className)
    return;
end
c = [];
try
    c = did2.schema.cache.shared();
catch
end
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
for r = reshape(row, 1, [])
    declarer = renames{r, 1};
    if isempty(declarer)
        % the root class: `base`, or `document` once it is renamed; every
        % class is below it
        declarer = rootClass(c);
    elseif ~any(strcmp(chain, declarer))
        continue;
    end
    newName = renames{r, 3};
    if declaresOnly(c, declarer, head, newName)
        return;   % this flat schema still declares the old name
    end
    name = [newName rest];
    return;
end
end

function [old, new] = byNameRenames()
pairs = { ...
    'global_identifier', 'global_identifiers'; ...
    'file_pattern',      'file_patterns'; ...
    'epoch_map_pattern', 'probe_map_patterns'; ...
    'epoch_map_format',  'probe_map_class'; ...
    'filename',          'file_name'; ...
    'file_created',      'file_creation_timestamp'; ...
    'file_modified',     'file_modification_timestamp'};
old = pairs(:, 1)';
new = pairs(:, 2)';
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

function tf = declaresOnly(c, className, oldName, newName)
% true when CLASSNAME declares OLDNAME and not NEWNAME
tf = false;
if isempty(c)
    return;
end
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
tf = any(strcmp(names, oldName)) && ~any(strcmp(names, newName));
end
