function name = flatFieldName(className, field)
%FLATFIELDNAME The name a class's field has in a flat v2 document.
%
%   NAME = ndi.v2.flatFieldName(CLASSNAME, FIELD) is FIELD on a nested schema
%   (did-schema `main` today: no `"layout"` key, ndi.v2.isFlat false). On a
%   flat schema it is the field's flat name, for the fields renamed when the
%   layout became flat (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Waltham-Data-Science/did-schema#414):
%
%     entity.type                  -> entity_type
%         (Decided by Jess Haley, 2026-12-01 [timestamps, entity_type and text_kind])
%     value.data_body              -> external
%         (2026-12-01 [data_body flag is external]; 2026-12-03 [external is
%         declared on value, not in the kind cell])
%     base.creation_timestamp      -> document_creation_timestamp
%     (and v1's base.datestamp)
%         (2026-12-01 [document_creation_timestamp]; 2026-11-30 [flat
%         document layout is the target]: the root class `document`)
%
%   CLASSNAME is the class FIELD is read through: the declaring class or one
%   below it (an `entity` field read through `entity`, `value`'s through a
%   value kind, the root's through any class). A field of any other class,
%   and every other field, keeps its name.
%
%   The layout key decides (did2.schema.cache/isFlat). One exception keeps a
%   flat schema that has not yet renamed a field working: when the declaring
%   class declares the old name and not the new one, the old name is kept.
%
%   See also ndi.v2.isFlat, ndi.v2.layoutPath, ndi.v2.classFieldQuery,
%   ndi.v2.blockOf, ndi.v2.layoutBody.
arguments
    className {mustBeTextScalar}
    field {mustBeTextScalar}
end
field = char(field);
name = field;
%           declaring class   old name               new name
renames = {'entity',          'type',                'entity_type'; ...
           'value',           'data_body',           'external'; ...
           '',                'creation_timestamp',  'document_creation_timestamp'; ...
           '',                'datestamp',           'document_creation_timestamp'};
row = find(strcmp(renames(:, 2), field));
if isempty(row) || ~ndi.v2.isFlat()
    return;
end
className = char(className);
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
    if declaresOnly(c, declarer, field, newName)
        return;   % this flat schema still declares the old name
    end
    name = newName;
    return;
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
