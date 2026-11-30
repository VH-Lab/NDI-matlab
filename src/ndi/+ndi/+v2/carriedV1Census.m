function C = carriedV1Census(container)
%CARRIEDV1CENSUS What a v2 search read, and the documents carried whole as v1 it did not.
%
%   C = ndi.v2.carriedV1Census(CONTAINER) counts, for the ndi.session or
%   ndi.dataset CONTAINER, the v2 documents a v2 search reads and the
%   documents carried whole as v1 that it does not read, by v1 class.
%   Decided by Jess Haley, 2026-11-30 [search reports the carried v1 it did
%   not search] (replacing the "carried v1 documents included" clause of
%   [entity search resolves a term through the registry]; NDI-matlab#1332):
%   the v2 searches read only v2 documents, and every search result states
%   how many carried v1 documents it did not read, by class.
%
%   A carried v1 document is one stamped 'did_v1' in
%   document_class.schema_version: the same field and value as
%   ndi.vintage.carriedV1Query (NDI-matlab #1331), written here as its own
%   query because that function is not on V2 yet. A v2 document is one whose
%   stamp is in did2.schema.v2Stamps.
%
%   It is ONE query per call, never one per pattern: for an ndi.session, one
%   database_search_values over "stamped did_v1 OR a v2 stamp", reading only
%   document_class.class_name and document_class.schema_version. A container
%   that cannot answer by values (an ndi.dataset; a non-did2 database) is
%   asked for the did_v1 documents only (one database_search); its v2 count
%   is then NaN, "not measured", and C.report says so -- never 0.
%
%   C has fields:
%     searched            the number of v2 documents (NaN: not measured)
%     not_searched        a struct array, one element per v1 class, fields
%                         class and count, largest count first; empty when
%                         there are none
%     not_searched_total  the number of carried v1 documents (0 when none)
%     how                 what was counted, in words
%     report              e.g. 'searched 2,172 v2 documents; not searched:
%                         1,605 carried v1 stimulus_bath' or 'searched 12 v2
%                         documents; not searched: 0 carried v1 documents
%                         (none in this session)'
%
%   See also ndi.entity.search, ndi.statement.search,
%   ndi.database.fun.v1DocumentCount.

arguments
    container
end

v1 = ndi.query('document_class.schema_version', 'exact_string', 'did_v1', '');
stamps = {'did_v2'};
if ~isempty(which('did2.schema.v2Stamps'))
    stamps = did2.schema.v2Stamps();
end
v2 = ndi.query('document_class.schema_version', 'exact_string', stamps{1}, '');
for k = 2:numel(stamps)
    v2 = v2 | ndi.query('document_class.schema_version', 'exact_string', stamps{k}, '');
end

C = struct('searched', NaN, 'not_searched', struct('class', {}, 'count', {}), ...
    'not_searched_total', 0, 'how', '', 'report', '');
rows = [];
if isa(container, 'ndi.session')
    rows = container.database_search_values(v1 | v2, ...
        {'document_class.class_name', 'document_class.schema_version'});
end
if isstruct(rows)
    classes = cell(1, numel(rows));
    stamp = cell(1, numel(rows));
    for i = 1:numel(rows)
        classes{i} = textOf(rows(i).values{1});
        stamp{i} = textOf(rows(i).values{2});
    end
    isV1 = strcmp(stamp, 'did_v1');
    C.searched = sum(~isV1);
    v1Classes = classes(isV1);
    C.how = ['one search of document_class.schema_version (did_v1 or a v2 stamp), ' ...
        'reading only the class and the stamp'];
else
    docs = container.database_search(v1);
    v1Classes = cell(1, numel(docs));
    for i = 1:numel(docs)
        v1Classes{i} = textOf(docs{i}.document_properties.document_class.class_name);
    end
    C.how = sprintf(['the did_v1 documents only (one search); a %s cannot count its ' ...
        'v2 documents by value, so they were not measured'], class(container));
end
C.not_searched_total = numel(v1Classes);
if ~isempty(v1Classes)
    [u, ~, j] = unique(v1Classes);
    n = accumarray(j(:), 1)';
    [n, order] = sort(n, 'descend');
    u = u(order);
    C.not_searched = struct('class', u, 'count', num2cell(n));
end

where = 'session';
if isa(container, 'ndi.dataset'), where = 'dataset'; end
if isnan(C.searched)
    first = sprintf('v2 documents searched: not measured (%s)', C.how);
else
    first = sprintf('searched %s v2 document%s', withCommas(C.searched), plural(C.searched));
end
if C.not_searched_total == 0
    rest = sprintf('not searched: 0 carried v1 documents (none in this %s)', where);
else
    parts = arrayfun(@(x) sprintf('%s carried v1 %s', withCommas(x.count), x.class), ...
        C.not_searched, 'UniformOutput', false);
    rest = ['not searched: ' strjoin(parts, ', ')];
end
C.report = [first '; ' rest];
end

function t = textOf(v)
arguments
    v
end
t = '';
if ischar(v) || (isstring(v) && isscalar(v)), t = char(v); end
end

function s = withCommas(n)
% N with thousands separators: 2172 -> '2,172'
arguments
    n (1,1) double
end
s = sprintf('%d', round(n));
k = numel(s) - 3;
while k > 0 && ~(k == 1 && s(1) == '-')
    s = [s(1:k) ',' s(k+1:end)];
    k = k - 3;
end
end

function s = plural(n)
arguments
    n (1,1) double
end
s = 's';
if n == 1, s = ''; end
end
