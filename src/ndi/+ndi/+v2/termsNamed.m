function [rows, text] = termsNamed(name, ix)
%TERMSNAMED Every registered term whose name is NAME.
%
%   ROWS = ndi.v2.termsNamed(NAME, IX) is a cell array of the rows of the
%   term registry index IX (a did2.schema.termIndex) whose name is NAME,
%   compared as did2.schema.termNameKey compares names (case, spaces,
%   underscores and hyphens ignored). ROWS is {} when no row has the name,
%   when NAME is empty, or when IX holds no registry (`present` false).
%
%   Two registered terms may share a name when no one value list holds both
%   (did-schema did_v2_go_forward_class_audit.md [one name per term, per
%   value list], Jess Haley, 2026-12-31; VH-Lab/NDI-matlab#1577): 'software'
%   is IAO:0000010 (an entity type) and credit:software (a contributor role
%   in directed_relation.roles). A lookup by name with no value list must
%   then see every match, never one picked for it. IX.byName may hold one
%   row per name (the later row replacing the earlier one, as
%   did2.schema.termIndex builds it before VH-Lab/DID-matlab#785), or several
%   (a struct array or a cell array of rows); every row of IX.byNode with
%   the name is read as well, so no row is hidden whichever IX.byName
%   holds. A row with no node (staged) is found through IX.byName only.
%
%   The rows are in the order of IX.byNode's keys, then the rows with no
%   node. A caller that needs one row takes ROWS{1} only when numel(ROWS) is
%   1; with several it resolves inside its field's value list, or refuses
%   naming every match (TEXT), or leaves the name unresolved.
%
%   [ROWS, TEXT] = ndi.v2.termsNamed(...) also returns TEXT, the matches as
%   a sentence fragment: 'IAO:0000010 software; credit:software software'
%   ('' when there is none).
%
%   The name index is built once per IX.byNode map (a handle) and reused for
%   the next lookup through the same index.
%
%   See also ndi.v2.resolveTerm, ndi.setup.V2.registeredTerm,
%   did2.schema.termIndex, did2.schema.termNameKey.

arguments
    name
    ix
end

rows = {};
text = '';
if ~(ischar(name) || (isstring(name) && isscalar(name)))
    return;
end
key = nameKey(name);
if isempty(key) || ~isstruct(ix) || ~isscalar(ix) || ~isfield(ix, 'present') || ~ix.present
    return;
end
names = nameIndex(ix);
if isKey(names, key)
    rows = names(key);
end
if nargout > 1 && ~isempty(rows)
    text = strjoin(cellfun(@(r) strtrim(sprintf('%s %s', textOf(r, 'node'), textOf(r, 'name'))), ...
        rows, 'UniformOutput', false), '; ');
end
end

% ===================== helpers =============================================

function names = nameIndex(ix)
% name key -> cell of rows, every row of IX.byNode and IX.byName (memoised
% against the IX.byNode handle)
persistent lastMap lastNames
if ~isempty(lastMap) && isfield(ix, 'byNode') && sameHandle(lastMap, ix.byNode)
    names = lastNames;
    return;
end
names = containers.Map('KeyType', 'char', 'ValueType', 'any');
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
if isfield(ix, 'byNode') && isa(ix.byNode, 'containers.Map')
    nodeKeys = sort(keys(ix.byNode));
    for k = 1:numel(nodeKeys)
        names = addRow(names, seen, ix.byNode(nodeKeys{k}));
    end
end
if isfield(ix, 'byName') && isa(ix.byName, 'containers.Map')
    nameKeys = sort(keys(ix.byName));
    for k = 1:numel(nameKeys)
        v = ix.byName(nameKeys{k});
        if isstruct(v)
            v = num2cell(v);
        elseif ~iscell(v)
            v = {};
        end
        for j = 1:numel(v)
            names = addRow(names, seen, v{j});
        end
    end
end
if isfield(ix, 'byNode') && isa(ix.byNode, 'containers.Map')
    lastMap = ix.byNode;
    lastNames = names;
end
end

function names = addRow(names, seen, r)
% R added under its name's key, once: by its node as written (a byName row is
% the byNode row itself, node and all), by its name for a row with none
if ~isstruct(r) || ~isscalar(r)
    return;
end
nm = textOf(r, 'name');
key = nameKey(nm);
if isempty(key)
    return;
end
node = textOf(r, 'node');
if isempty(node)
    id = ['name:' key];
else
    id = ['node:' node];
end
if isKey(seen, id)
    return;
end
seen(id) = true; %#ok<NASGU> (a handle)
if isKey(names, key)
    names(key) = [names(key), {r}];
else
    names(key) = {r};
end
end

function tf = sameHandle(a, b)
tf = false;
try
    tf = isa(b, 'containers.Map') && logical(a == b);
catch
    tf = false;
end
end

function key = nameKey(name)
% did2.schema.termNameKey, written out so this file works without DID-matlab
key = lower(regexprep(char(name), '[\s_\-]', ''));
end

function v = textOf(s, f)
v = '';
if isfield(s, f) && (ischar(s.(f)) || (isstring(s.(f)) && isscalar(s.(f))))
    v = strtrim(char(s.(f)));
end
end
