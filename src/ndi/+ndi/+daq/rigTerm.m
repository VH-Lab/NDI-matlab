function out = rigTerm(key, varargin)
%RIGTERM A term of the rig-statement read path, from its one table.
%
%   T = ndi.daq.rigTerm(KEY) is the {node, name} term KEY names in
%   private/rigStatementTerms.m: a variable ('recordingFilePattern',
%   'recordingFileFormat', 'stimulusFilePattern', 'stimulusFileFormat',
%   'probeMapFilePattern', 'epochFileGrouping', 'probeMapFileFormat',
%   'fileNamePattern'), the relation 'readBy', an entity type ('device',
%   'software'), a file format ('format:intanRHD', 'format:tiff', ...) or an
%   epoch file grouping value ('grouping:epochPerSubfolder', ...).
%
%   ALL = ndi.daq.rigTerm() is the whole table (rigStatementTerms).
%
%   TF = ndi.daq.rigTerm(KEY, 'matches', TERM) is true when TERM (a {node,
%   name} struct, or a name) is the term KEY names: the node first (by CURIE
%   key, ndi.v2.curieKey), then the name ignoring case when TERM has no node.
%
%   KEY = ndi.daq.rigTerm('formatKeyOf', TERM) is the format key of the
%   file-format term TERM ('' when the table holds none);
%   ndi.daq.rigTerm('groupingKeyOf', TERM) likewise for a grouping value.
%
%   The terms are NOT approved: the placeholder rows say so
%   (placeholder = true). See private/rigStatementTerms.m.
%
%   See also ndi.daq.readerClassFor, ndi.daq.rigSetup.

T = rigStatementTerms();
if nargin == 0
    out = T;
    return;
end
key = char(key);
if any(strcmp(key, {'formatKeyOf', 'groupingKeyOf'}))
    rows = T.formats;
    if strcmp(key, 'groupingKeyOf'), rows = T.groupings; end
    out = '';
    for k = 1:numel(rows)
        if same(rows(k), varargin{1})
            out = rows(k).key;
            return;
        end
    end
    return;
end
t = lookup(T, key);
if numel(varargin) >= 2 && strcmpi(varargin{1}, 'matches')
    out = same(t, varargin{2});
    return;
end
out = struct('node', t.node, 'name', t.name);
end

function t = lookup(T, key)
for g = {'format', 'grouping'}
    if startsWith(key, [g{1} ':'])
        rows = T.([g{1} 's']);
        k = find(strcmp({rows.key}, key(numel(g{1})+2:end)), 1);
        if isempty(k)
            error('NDI:daq:rigTerm:unknownKey', 'No %s %s in the rig term table.', g{1}, key);
        end
        t = rows(k);
        return;
    end
end
for g = {'variables', 'relations', 'entityTypes'}
    if isfield(T.(g{1}), key)
        t = T.(g{1}).(key);
        return;
    end
end
error('NDI:daq:rigTerm:unknownKey', 'No term %s in the rig term table.', key);
end

function tf = same(t, x)
% node first; the name (ignoring case) only when X carries no node
tf = false;
node = ''; name = '';
if iscell(x) && ~isempty(x), x = x{1}; end
if isstruct(x) && ~isempty(x)
    x = x(1);
    if isfield(x, 'node') && ~isempty(x.node), node = char(x.node); end
    if isfield(x, 'name') && ~isempty(x.name), name = char(x.name); end
elseif ischar(x) || (isstring(x) && isscalar(x))
    name = char(x);
end
if ~isempty(node)
    tf = strcmp(ndi.v2.curieKey(node), ndi.v2.curieKey(t.node));
elseif ~isempty(name)
    tf = strcmpi(strtrim(name), t.name);
end
end
