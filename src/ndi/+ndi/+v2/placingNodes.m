function nodes = placingNodes(c)
%PLACINGNODES The relation nodes whose child is placed in its parent's sessions.
%
%   NODES = ndi.v2.placingNodes() reads the loaded schema
%   (did2.schema.cache.shared()); NODES = ndi.v2.placingNodes(C) reads the
%   cache C. NODES (a cellstr row) is `participates in` (RO:0000056), which
%   places a subject or rig in a session or epoch ([time places statements,
%   participation places entities], Jess Haley, 2026-12-22), and every
%   relation_bindings row whose `places_child_in_parent_sessions` is true.
%   An epoch's isPartOf its session (schema:isPartOf) is not among them:
%   the writer names it apart (ndi.v2.writer.context CTX.epochPlacing).
%
%   ndi.v2.writer.context (CTX.placing) and ndi.v2.linkedHomes read it.
%
%   See also ndi.v2.linkedHomes, ndi.v2.writer.context.

if nargin < 1 || isempty(c)
    c = did2.schema.cache.shared();
end
nodes = {'RO:0000056'};
reg = c.bindingRegistry;
if ~isstruct(reg) || ~isfield(reg, 'relation_bindings')
    return;
end
rows = reg.relation_bindings;
if ~iscell(rows)
    rows = num2cell(rows);
end
for k = 1:numel(rows)
    r = rows{k};
    if isfield(r, 'places_child_in_parent_sessions') && ~isempty(r.places_child_in_parent_sessions) ...
            && logical(r.places_child_in_parent_sessions)
        nodes{end+1} = char(r.relation.node); %#ok<AGROW>
    end
end
nodes = unique(nodes, 'stable');
end
