function m = docsById(S, ids, options)
%DOCSBYID The session's documents with the ids IDS, read in a few searches.
%
%   M = ndi.vintage.docsById(SESSION, IDS) is a containers.Map from each id
%   in IDS (a cellstr; empty ids are ignored) to its ndi.document, or to []
%   when SESSION.database_search finds no document with that id -- the same
%   answer, id by id, as SESSION.database_search(ndi.query('base.id',
%   'exact_string', ID, '')){1}, without one search per id: the ids are read
%   200 to a search, as one `or` of `base.id` tests.
%
%   See also ndi.vintage.edgeIn, ndi.v2.anyOf.

arguments
    S
    ids
    options.LightPaths = {}     % read light documents of these paths (valueDocs)
    options.LightClass = 'entity'   % ... for documents of this class only
    options.RawBlocks = {}      % read these top-level blocks as stored, not rebuilt (database_search_json)
end

m = containers.Map('KeyType', 'char', 'ValueType', 'any');
ids = unique(reshape(cellstr(ids), 1, []), 'stable');
ids = ids(~cellfun(@isempty, ids));
if ~isempty(options.RawBlocks) && ismethod(S, 'database_read_json_ids')
    % 'RawBlocks', read by key: no query to compile (one `or` of 200 base.id
    % tests per search was 1,275 query translations in one Dab getelements,
    % NDI-matlab run 42336070408). The documents of LightClass are answered
    % here; any other id is read below, whole.
    raw = rawDocsById(S, ids, cellstr(options.RawBlocks), options.LightClass);
    if isa(raw, 'containers.Map')
        m = raw;
        ids = ids(~isKey(m, ids));
        options.RawBlocks = {};
    end
end
for c = 1:200:numel(ids)
    part = ids(c:min(c + 199, numel(ids)));
    q = ndi.v2.anyOf(cellfun(@(i) ndi.query('base.id', 'exact_string', i, ''), ...
        part, 'UniformOutput', false));
    found = [];
    if ~isempty(options.RawBlocks)
        % 'RawBlocks': documents of LightClass made of these top-level
        % blocks as jsondecode reads them from the stored document, not
        % rebuilt (ndi.session/database_search_json); for a reader that
        % reads leaf values and accepts either shape. Any other is read
        % whole.
        found = rawDocs(S, q, cellstr(options.RawBlocks), options.LightClass, part);
    elseif ~isempty(options.LightPaths)
        % 'LightPaths': light documents holding only base.id and these text
        % fields, from the database's text index (ndi.vintage.valueDocs), for
        % a reader that needs nothing else; the documents where it cannot
        found = ndi.vintage.valueDocs(S, q, cellstr(options.LightPaths), options.LightClass);
        if iscell(found)
            % only a document OF LightClass is answered light (its reader
            % reads that class's fields); any other is read whole
            isLight = cellfun(@(d) strcmp(char(d.document_properties.document_class.class_name), ...
                options.LightClass), found);
            found = found(isLight);
            got = cellfun(@(d) did2.document.idOf(d.document_properties), found, 'UniformOutput', false);
            rest = part(~ismember(part, got));
            if ~isempty(rest)
                found = [found(:); reshape(S.database_search(ndi.v2.anyOf(cellfun(@(i) ...
                    ndi.query('base.id', 'exact_string', i, ''), rest, 'UniformOutput', false))), [], 1)];
            end
        end
    end
    if ~iscell(found)
        found = S.database_search(q);
    end
    for k = 1:numel(found)
        id = did2.document.idOf(ndi.v2.props(found{k}));   % an ndi.document or a struct
        if ~isKey(m, id)
            m(id) = found{k};
        end
    end
end
for k = 1:numel(ids)
    if ~isKey(m, ids{k})
        m(ids{k}) = [];
    end
end
end

function m = rawDocsById(S, ids, blocks, className)
% the documents of class CLASSNAME among IDS, in this session, made of these
% top-level blocks as stored (ndi.session/database_read_json_ids); [] when
% the database cannot answer this way
m = [];
[paths, flat] = rawPaths(blocks);
if isempty(paths)
    return;
end
rows = S.database_read_json_ids(ids, [{'document_class'}, paths]);
if ~isstruct(rows)
    return;
end
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(rows)
    d = rawDocument(rows(k).values, paths, className, flat);
    if ~isempty(d)
        m(rows(k).doc_id) = d;
    end
end
end

function d = rawDocument(v, blocks, className, flat)
% an ndi.document of document_class V{1} and BLOCKS V{2:end}, or [] when it
% is not of CLASSNAME. FLAT: BLOCKS are the top-level fields of a flat
% document (rawPaths), and a document is made only when it is shaped flat
% (a top-level id); one that is not is read whole by the caller.
d = [];
dc = v{1};
if ~(isstruct(dc) && isfield(dc, 'class_name') && strcmp(char(dc.class_name), className))
    return;
end
p = struct('document_class', dc);
for b = 1:numel(blocks)
    if ~isempty(v{b + 1}) || strcmp(blocks{b}, 'depends_on')
        p.(blocks{b}) = v{b + 1};
    end
end
if flat
    if ~isfield(p, 'id') || ~ischar(p.id) || isempty(p.id)
        return;
    end
elseif ~isfield(p, 'base') || ~isstruct(p.base)
    d = [];
    return;
end
if ~isfield(p, 'depends_on') || isempty(p.depends_on)
    p.depends_on = struct('name', {}, 'value', {});   % none read, or none held
end
d = ndi.document(p);
end

function found = rawDocs(S, q, blocks, className, part)
found = [];
if ~ismethod(S, 'database_search_json')
    return;
end
[paths, flat] = rawPaths(blocks);
if isempty(paths)
    return;
end
rows = S.database_search_json(q, [{'document_class'}, paths]);
if ~isstruct(rows)
    return;
end
found = {};
for k = 1:numel(rows)
    d = rawDocument(rows(k).values, paths, className, flat);
    if ~isempty(d)
        found{end+1, 1} = d; %#ok<AGROW>
    end
end
got = cellfun(@(d) did2.document.idOf(d.document_properties), found, 'UniformOutput', false);
rest = part(~ismember(part, got));
if ~isempty(rest)
    found = [found; reshape(S.database_search(ndi.v2.anyOf(cellfun(@(i) ...
        ndi.query('base.id', 'exact_string', i, ''), rest, 'UniformOutput', false))), [], 1)];
end
end

function [paths, flat] = rawPaths(blocks)
% The stored paths the top-level BLOCKS are read from. On a nested schema,
% the blocks themselves. On a flat schema (ndi.v2.isFlat) a v2 document has
% no blocks: its fields are top-level (did-schema #414, Decided by Jess
% Haley, 2026-11-30 [flat document layout is the target]), so reading
% `base` and `entity` as blocks found nothing, every document fell through
% to a whole read by an `or` of 200 base.id tests, and Dab's v2 getelements
% went from inside [read speed margin] to over it (NDI-matlab run
% 48839090281: elements v2 2.1 s against v1 0.6 s, limit 1.7 s). There each
% class block is read as the top-level fields its class declares (`base`
% as the root class's, ndi.v2.rootClassName), and `depends_on` / `files`
% as themselves. {} when a class cannot be read from the loaded schema
% (the caller then reads the documents whole, as before).
flat = ndi.v2.isFlat();
paths = reshape(cellstr(blocks), 1, []);
if ~flat
    return;
end
paths = {};
try
    c = did2.schema.cache.shared();
    for b = 1:numel(blocks)
        blk = char(blocks{b});
        if any(strcmp(blk, {'depends_on', 'files'}))
            paths{end+1} = blk; %#ok<AGROW>
            continue;
        end
        if strcmp(blk, 'base')
            blk = ndi.v2.rootClassName();
        end
        paths = [paths, declaredFields(c.getClass(blk))]; %#ok<AGROW>
    end
catch
    paths = {};
    return;
end
paths = unique(paths, 'stable');
end

function names = declaredFields(classDef)
% the names of the fields CLASSDEF (a parsed schema class) declares itself
names = {};
if ~isstruct(classDef) || ~isfield(classDef, 'fields') || isempty(classDef.fields)
    return;
end
f = classDef.fields;
if isstruct(f); f = num2cell(f); end
for k = 1:numel(f)
    if isstruct(f{k}) && isfield(f{k}, 'name') && ~isempty(f{k}.name)
        names{end+1} = char(f{k}.name); %#ok<AGROW>
    end
end
end
