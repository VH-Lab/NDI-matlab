function m = resolvedLabelNodes(db)
%RESOLVEDLABELNODES The staged labels a database's staged-term list has resolved, and their nodes.
%
%   M = ndi.v2.writer.resolvedLabelNodes(DB) reads DB's staged-term list
%   (did2.database.sqlitedb.stagedTerms) and returns a containers.Map from
%   each resolved label to its `resolved_node`; an empty map when DB keeps
%   no list. ndi.v2.writer.bindingAdmitted reads a staged value or
%   variable with no node through it, as a fallback for a staged-binding
%   row written before DID-matlab's ResolvedTerms wrote the resolved node
%   into the list.
%
%   See also ndi.v2.writer.bindingAdmitted, ndi.v2.resolveStagedTerms.

m = containers.Map('KeyType', 'char', 'ValueType', 'char');
if ~ismember('stagedTerms', methods(db))
    return;
end
t = db.stagedTerms().terms;
for k = 1:numel(t)
    if ~isempty(t(k).resolved_node)
        m(char(t(k).label)) = char(t(k).resolved_node);
    end
end
end
