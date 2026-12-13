function v = blockOf(p, block, field, default)
%BLOCKOF P.(BLOCK).(FIELD), or DEFAULT when either is absent.
%
%   V = ndi.v2.blockOf(P, BLOCK, FIELD, DEFAULT) reads FIELD of class BLOCK
%   from the document properties P, in either layout:
%     - a nested document (every did_v1 document, and every v2 document
%       while did-schema is nested): P.(BLOCK).(FIELD), with BLOCK read
%       under every name it has had (ndi.v2.vetaAliases) and, for an entity
%       class merged into `entity` on 2026-10-08, under `entity`;
%     - a flat v2 document on a flat schema (ndi.v2.isFlatDocument): P.(FIELD),
%       when BLOCK (or one of those names) is in P's class chain
%       (ndi.v2.classChain), so a field of another class with the same name
%       is not read, as a missing block was not read before. A field renamed
%       for the flat layout is read under its flat name, then under the
%       name asked for (ndi.v2.flatFieldName: entity.type is entity_type,
%       value.data_body is external, and the renames by name of
%       ndi.v2.fieldName), so it is read under either name.
%   Step 4 of the flat-layout plan (Waltham-Data-Science/did-schema#414;
%   Decided by Jess Haley, 2026-11-30 [flat document layout is the target],
%   2026-12-01 [no nested v2; layout switch is temporary]).
%
%   See also ndi.v2.isFlatDocument, ndi.v2.classFieldQuery.
arguments
    p
    block {mustBeText}
    field {mustBeText}
    default = []
end

v = default;
% a block renamed 2026-10-08 is read under either name (ndi.v2.vetaAliases)
names = ndi.v2.vetaAliases(block);
if ~isempty(ndi.v2.entityTypesFor(block))
    names{end+1} = 'entity';   % merged into `entity` on 2026-10-08
end
if ndi.v2.isFlatDocument(p)
    % one namespace: the field is at the top level, and belongs to BLOCK
    % when the document is of that class; a field renamed for the flat
    % layout (ndi.v2.flatFieldName: entity.type -> entity_type,
    % value.data_body -> external, and the renames by name such as
    % global_identifier -> global_identifiers) is read under its flat name
    % first, then under the name asked for
    if ~any(ismember(names, ndi.v2.classChain(p)))
        return;
    end
    % the READ form: either spelling, whatever the schema declares
    flatName = ndi.v2.flatFieldName(names{1}, field, 'Declared', false);
    if ~strcmp(flatName, field) && isfield(p, flatName)
        v = p.(flatName);
    elseif isfield(p, field)
        v = p.(field);
    end
    return;
end
% serves carried did_v1 documents (did-schema#556): a v1 document keeps its class blocks (callers ask for base, session, subject)
for k = 1:numel(names)
    if isfield(p, names{k}) && isstruct(p.(names{k})) && isfield(p.(names{k}), field)
        v = p.(names{k}).(field);
        return;
    end
end
end
