function h = bindingRowHandle(kind, row, schemaPath)
%BINDINGROWHANDLE NDI's handle for one row of the binding registry's entity-type or relation table.
%
%   H = ndi.v2.bindingRowHandle(KIND, ROW) for KIND 'entity_type' (ROW an
%   `entity_type_bindings` row: `type`, `node`, and `handle` where the
%   registry gives one) or 'relation' (ROW a `relation_bindings` row:
%   `relation` {node, name}, and `handle`). SCHEMAPATH defaults to
%   DID_SCHEMA_PATH. H is, in order:
%
%     1. NDI's handle for the row's NODE, when NDI's table knows the node
%        (ndi.v2.vocabNodes; Jess Haley 2026-10-22 [vocabulary nodes]: code
%        matches by node), whatever handle or name the row gives;
%     2. else the row's `handle` column (read as NDI reads a stored name, so
%        a retired handle reads as the one that replaced it);
%     3. else ndi.v2.vocabHandle of the row's stored name, as before.
%
%   THE HANDLE COLUMN. Decided by Jess Haley, 2026-12-27 [one consistency
%   batch] (did-schema docs/plans/did_v2_go_forward_class_audit.md; the
%   2026-12-27 v2 schema review's D1; Waltham-Data-Science/did-schema#670,
%   VH-Lab/NDI-matlab#1503): did-schema gives both tables a `handle` column,
%   the code handle of the row ('group', 'member_of'). Code changes first
%   (did-schema CLAUDE.md section 3, "a name that code compares"): a row
%   with the column and a row without it both read here. With the column, a
%   type or relation NDI's table does not hold is named by the registry's
%   handle ('colony'), not by its stored label ('Colony').
%
%   See also ndi.v2.vocabNodes, ndi.v2.vocabHandle, ndi.v2.entityTypesFor,
%   ndi.v2.relationPasses.

arguments
    kind (1,:) char {mustBeMember(kind, {'relation', 'entity_type'})}
    row
    schemaPath = getenv('DID_SCHEMA_PATH')
end

node = '';
name = '';
switch kind
    case 'relation'
        if isstruct(row) && isfield(row, 'relation') && isstruct(row.relation)
            node = textOf(row.relation, 'node');
            name = textOf(row.relation, 'name');
        end
    case 'entity_type'
        node = textOf(row, 'node');
        name = textOf(row, 'type');
end
rowHandle = strtrim(textOf(row, 'handle'));
V = ndi.v2.vocabNodes(kind, schemaPath);
node = strtrim(node);
if ~isempty(node) && isKey(V.nodeHandle, node)
    h = V.nodeHandle(node);
elseif ~isempty(rowHandle)
    if isKey(V.nameHandle, rowHandle)
        h = V.nameHandle(rowHandle);
    else
        h = rowHandle;
    end
else
    h = char(ndi.v2.vocabHandle(kind, struct('node', node, 'name', name), schemaPath));
end
end

function v = textOf(s, f)
v = '';
if isstruct(s) && isscalar(s) && isfield(s, f) && (ischar(s.(f)) || (isstring(s.(f)) && isscalar(s.(f))))
    v = char(s.(f));
end
end
