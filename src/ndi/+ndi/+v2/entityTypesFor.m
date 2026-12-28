function types = entityTypesFor(className, schemaPath)
%ENTITYTYPESFOR The `entity.type` values a pre-2026-10-08 entity class became.
%
%   TYPES = ndi.v2.entityTypesFor(CLASSNAME). On 2026-10-08 subject, strain,
%   product, software, person, organization, funding, web_resource, dataset,
%   study, publication, session and epoch merged into one `entity` class with a
%   bound `type` (did-schema V_eta_entity_composition_plan.md sec. 4). A
%   `subject` became one of the physical kinds, each other class the type of
%   its own name. TYPES is {} for any other name.
%
%   The types are read from SCHEMAPATH/binding_registry_meta.json's
%   `entity_type_bindings` (SCHEMAPATH defaults to DID_SCHEMA_PATH), so a type
%   the schema retires (web_resource, did-schema #88) or adds is followed
%   without a change here: a `subject` is every registered type that is not
%   one of the class names above (nor protocol), and any other class maps to
%   its own name only when that name is registered. Each row is named by
%   NDI's handle for its node, else by its `handle` column (Decided by Jess
%   Haley, 2026-12-27 [one consistency batch], the 2026-12-27 v2 schema
%   review's D1; ndi.v2.bindingRowHandle), else by its stored `type`. A
%   schema whose registry has no `entity_type_bindings` uses the list NDI
%   hard-coded until then:
%   organism, culture, tissue, cell, group, device, material for a subject,
%   and the class names above plus protocol. Read once per file (path, date
%   and size); `clear ndi.v2.entityTypesFor` drops it.
%
%   See also ndi.v2.isaQuery, ndi.v2.blockOf.

arguments
    className {mustBeText}
    schemaPath = getenv('DID_SCHEMA_PATH')
end

% the classes merged into `entity`, each the type of its own name
merged = {'strain', 'product', 'software', 'person', 'organization', 'funding', ...
    'web_resource', 'dataset', 'study', 'publication', 'session', 'epoch', 'protocol'};
className = char(className);
if ~strcmp(className, 'subject') && ~any(strcmp(className, merged))
    % any other name maps to no type whatever the registry holds: answered
    % without reading it (ndi.v2.blockOf asks this for every block it reads;
    % VH-Lab/NDI-matlab#1385, from draft #1386)
    types = {};
    return;
end
registered = registeredTypes(schemaPath);
if isempty(registered)
    % no entity_type_bindings: the list NDI hard-coded before the registry gave it
    physical = {'organism', 'culture', 'tissue', 'cell', 'group', 'device', 'material'};
    known = [physical, merged];
else
    physical = setdiff(registered, merged, 'stable');
    known = registered;
end

if strcmp(className, 'subject')
    types = physical;
elseif any(strcmp(className, merged)) && any(strcmp(className, known))
    types = {className};
else
    types = {};
end
end

% -----------------------------------------------------------------------------
function types = registeredTypes(schemaPath)
%REGISTEREDTYPES The `entity_type_bindings` types of the registry, in order;
%   {} when the schema has no registry or the registry has no such list.
arguments
    schemaPath
end
persistent cache
if isempty(cache)
    cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
types = {};
if isempty(schemaPath)
    return;
end
f = ndi.v2.schemaFile(char(schemaPath), 'binding_registry_meta.json');   % by name, any layout
if ~isfile(f)
    return;
end
info = dir(f);
key = sprintf('%s|%.12g|%d', f, info.datenum, info.bytes);
if isKey(cache, key)
    types = cache(key);
    return;
end
try
    reg = jsondecode(fileread(f));
    if isfield(reg, 'entity_type_bindings')
        rows = reg.entity_type_bindings;
        if isstruct(rows), rows = num2cell(rows); end
        for k = 1:numel(rows)
            r = rows{k};
            hasType = isstruct(r) && isfield(r, 'type') && (ischar(r.type) || isstring(r.type));
            hasHandle = isstruct(r) && isfield(r, 'handle') && (ischar(r.handle) || isstring(r.handle)) ...
                && ~isempty(strtrim(char(r.handle)));
            if hasType || hasHandle
                % NDI's handle, by the row's node (Jess Haley 2026-10-22
                % [vocabulary nodes] L2): 'dataset' even once the registry
                % stores the ontology label; else by the row's `handle`
                % column where it has one ([one consistency batch] D1,
                % Jess Haley 2026-12-27), else by its stored name
                % (ndi.v2.bindingRowHandle)
                types{end+1} = ndi.v2.bindingRowHandle('entity_type', r, schemaPath); %#ok<AGROW>
            end
        end
    end
catch
    types = {};
end
cache(key) = types;
end
