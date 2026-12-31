function [t, matches] = registeredTerm(node, name)
%REGISTEREDTERM A term as DID-schema's term registry writes it.
%
%   T = ndi.setup.V2.registeredTerm(NODE, NAME) returns did2.build.term with
%   the registry's node and name for the term NODE names (matched by its CURIE
%   key) or, with NODE empty, for the term registered under NAME (ignoring
%   case). Tenet T19 (DID-schema V_eta_term_registry_plan.md): a term already
%   used in an NDI dataset is reused exactly, and did2.build refuses one the
%   registry does not hold, so a writer that has only a field name
%   ('accessibility', 'species') takes the registry's spelling here.
%
%   When the registry does not hold the term, T is the term as given:
%   did2.build then refuses it, naming it.
%
%   A NAME TWO REGISTERED TERMS SHARE is not filled (did-schema
%   did_v2_go_forward_class_audit.md [one name per term, per value list],
%   Jess Haley, 2026-12-31; VH-Lab/NDI-matlab#1577): with NODE empty and NAME
%   held by several rows ('software': IAO:0000010, an entity type, and
%   credit:software, a contributor role), T is the name alone, as given.
%   No node is picked for it: a field with a value list (entity.type)
%   matches the name inside its own list when did2.build checks it, and any
%   other field refuses a name with no node.
%
%   [T, MATCHES] = ndi.setup.V2.registeredTerm(...) also returns MATCHES, a
%   struct array (node, name) of every registered row the lookup found: one
%   for a node or a name one row holds, several for a shared name, none when
%   the registry does not hold it.
%
%   See also did2.schema.termIndex, ndi.v2.termsNamed,
%            ndi.setup.V2.entityDocuments.

arguments
    node {mustBeText}
    name {mustBeText} = ''
end

node = strtrim(char(node));
name = strtrim(char(name));
t = did2.build.term(node, name);
matches = struct('node', {}, 'name', {});
ix = did2.schema.termIndex();
if ~ix.present
    return;
end
if ~isempty(node)
    key = did2.schema.curieKey(node);
    if isKey(ix.byNode, key)
        e = ix.byNode(key);
        t = did2.build.term(e.node, e.name);
        matches = struct('node', char(e.node), 'name', char(e.name));
    end
    return;
end
rows = ndi.v2.termsNamed(name, ix);
for k = 1:numel(rows)
    matches(end+1) = struct('node', char(rows{k}.node), 'name', char(rows{k}.name)); %#ok<AGROW>
end
if isscalar(rows)
    t = did2.build.term(rows{1}.node, rows{1}.name);
end
end
