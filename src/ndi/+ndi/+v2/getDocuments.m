function docs = getDocuments(container, ids, cache)
%GETDOCUMENTS The documents with these ids, a few searches in all.
%
%   DOCS = ndi.v2.getDocuments(CONTAINER, IDS) returns a containers.Map,
%   id -> ndi.document, for the ids found in CONTAINER (an ndi.session or
%   ndi.dataset; a session opened from its dataset also reaches the
%   dataset-level documents, as ndi.v2.getDocument); 200 ids per search. With a CACHE (a containers.Map), the
%   documents found are also stored in it under 'doc:<id>', and ids already
%   there are not searched again.
%
%   As ndi.v2.getDocument, this is the read a link follows: an id a search
%   does not find is looked for again among the retracted documents, and a
%   retracted one is returned with its `retracted` true and its reason in
%   `version_reason` ([v2 writer design], Jess Haley, 2026-12-18: "shown
%   with their reason when a link reaches one").
%
%   See also ndi.v2.getDocument, ndi.v2.retraction, ndi.v2.timesOf.

arguments
    container
    ids
    cache = []
end

docs = containers.Map('KeyType', 'char', 'ValueType', 'any');
ids = unique(cellstr(ids), 'stable');
todo = {};
for k = 1:numel(ids)
    if isa(cache, 'containers.Map') && isKey(cache, ['doc:' ids{k}])
        docs(ids{k}) = cache(['doc:' ids{k}]);
    elseif ~isempty(ids{k})
        todo{end+1} = ids{k}; %#ok<AGROW>
    end
end
for c = 1:200:numel(todo)
    part = todo(c:min(c + 199, numel(todo)));
    qs = cellfun(@(i) ndi.v2.idQuery('exact_string', i, ''), part, 'UniformOutput', false);
    while numel(qs) > 1          % a balanced OR: nested log2(N) deep
        n = floor(numel(qs) / 2);
        nx = cell(1, ceil(numel(qs) / 2));
        for i = 1:n, nx{i} = qs{2*i - 1} | qs{2*i}; end
        if mod(numel(qs), 2), nx{end} = qs{end}; end
        qs = nx;
    end
    found = container.database_search(qs{1});
    if numel(found) < numel(part) && isa(container, 'ndi.session')
        found = container.database_search_with_dataset(qs{1});
    end
    if numel(found) < numel(part)
        % some ids not found by a search: a retracted target is still shown
        more = ndi.v2.searchIncludingRetracted(container, qs{1});
        if ~isempty(more)
            found = more;
        end
    end
    for i = 1:numel(found)
        p = ndi.v2.props(found{i});
        id = did2.document.idOf(p);
        docs(id) = found{i};
        if isa(cache, 'containers.Map'), cache(['doc:' id]) = found{i}; end
    end
end
end
