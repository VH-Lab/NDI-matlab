function rows = edgeRows(S, q, names)
%EDGEROWS The named edges of the documents a search matches, as rows.
%
%   ROWS = edgeRows(S, Q, NAMES) is a struct array with fields doc_id, name
%   and document_id: for each document S.database_search(Q) returns, in its
%   order, each of its depends_on entries whose name is in NAMES. Read as
%   edges without decoding the documents where the database can
%   (ndi.session/database_search_edges), else from the documents
%   (ndi.vintage.edgeTargets), so a mock or v1 session answers the same.
%
%   NAMES '*' is every edge of each document, whatever its name (a carried
%   v1 document names a device by its own v1 edge name; ndi.vintage.
%   linkedElements). The database is asked for '*' only when it takes it
%   (DID-matlab sqlitedb.searchEdgesTakesAllNames); otherwise, and on a
%   mock or v1 session, every depends_on entry of the documents is read.

rows = struct('doc_id', {}, 'name', {}, 'document_id', {});
allNames = (ischar(names) || (isstring(names) && isscalar(names))) && strcmp(char(names), '*');
names = cellstr(names);
edges = [];
if ismethod(S, 'database_search_edges') && (~allNames || takesAllNames(S))
    if allNames
        edges = S.database_search_edges(q, '*');
    else
        edges = S.database_search_edges(q, names);
    end
end
if isstruct(edges)
    % the same rows, built at once rather than grown one by one (8,320 rows
    % for one migrated Dab getelements; NDI-matlab run 44602160692)
    if ~isempty(edges)
        rows = struct('doc_id', cellfun(@char, {edges.doc_id}, 'UniformOutput', false), ...
            'name', cellfun(@char, {edges.name}, 'UniformOutput', false), ...
            'document_id', cellfun(@char, {edges.document_id}, 'UniformOutput', false));
    end
    return;
end
docs = S.database_search(q);
if ~iscell(docs); docs = num2cell(docs); end
for d = 1:numel(docs)
    p = ndi.v2.props(docs{d});
    id = did2.document.idOf(p);
    if allNames
        names = allEdgeNames(p);
    end
    for n = 1:numel(names)
        t = ndi.vintage.edgeTargets(docs{d}, names{n});
        for j = 1:numel(t)
            rows(end+1) = struct('doc_id', id, 'name', names{n}, 'document_id', char(t{j})); %#ok<AGROW>
        end
    end
end
end

function n = allEdgeNames(p)
% the distinct names of P's depends_on entries, in order
n = {};
if ~isfield(p, 'depends_on') || isempty(p.depends_on)
    return;
end
dep = p.depends_on;
if isstruct(dep); dep = num2cell(dep); end
for k = 1:numel(dep)
    e = dep{k};
    if isstruct(e) && isfield(e, 'name') && ~isempty(e.name)
        n{end+1} = char(e.name); %#ok<AGROW>
    end
end
n = unique(n, 'stable');
end

function tf = takesAllNames(S)
% does SESSION's database answer searchEdges(Q, '*') with every edge?
tf = false;
try
    tf = ismethod(S, 'database_derived') && S.database_derived('takesAllEdges');
catch
    tf = false;
end
end
