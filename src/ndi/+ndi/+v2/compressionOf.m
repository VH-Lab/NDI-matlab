function [codec, settings] = compressionOf(value)
%COMPRESSIONOF A body's `compression`, in either shape: the codec and its settings.
%
%   [CODEC, SETTINGS] = ndi.v2.compressionOf(VALUE). VALUE is a body's
%   `data_body.compression` as stored (read it with ndi.v2.blockOf):
%
%     char      (did-schema before [compression block and empty levels]): the
%               codec's name ('gzip', 'lzw', 'blosc-zstd', 'blosc'); SETTINGS
%               is struct()
%     {term, parameters} block  ([compression block and empty levels] (1),
%               Decided by Jess Haley, 2026-10-26, did-schema
%               V_eta_go_forward_class_audit.md; did-schema issue #137): CODEC
%               is the codec as its source spells it ('Blosc' with an `inner
%               compressor` zstd is v1's 'blosc-zstd'), SETTINGS one key ->
%               value per parameter, in order, under the source's keys (cname,
%               clevel, shuffle, blocksize: a v1 lightsheetZarrLevel's
%               codec_params); the shuffle filter, written as the text
%               "none", "byte", "bit" or "auto", is read as numcodecs' 0, 1,
%               2, -1 ([shuffle setting written as text], Jess Haley,
%               2026-12-11)
%     a bare {node, name} term   as a block with no parameters
%     '' / []   '' and struct(): stored uncompressed
%
%   Readers call this rather than comparing the field to a string, so they
%   read both shapes while the siblings move first (did-schema CLAUDE.md
%   section 3, rule 2): NDI and DID-matlab read the block before did-schema
%   declares it.
%
%   THE READING IS DID-matlab's did2.build.compressionCodec (the inverse of
%   did2.build.compression, the writer every v2 body builder uses), which
%   also resolves a registered codec term through the term registry. When the
%   DID-matlab on the path predates it, a local reading of the same table is
%   used: a term matched by its own name only (gzip, LZW, Blosc), settings by
%   the same variable names. Keep the table below in step with DID-matlab
%   src/did/+did2/+build/private/compressionTable.m.
%
%   A setting in the OLD numeric shape (`quantity`, `matrix`) is not read:
%   it is an error, 'ndi:v2:oldNumericShapeReMigrate'
%   (ndi.v2.refuseOldNumericShape), checked here before either reading, and
%   the database is migrated again from v1 (did-schema
%   did_v2_numeric_shape_plan.md section 9 step 4, [no migrated database is
%   kept], Jess Haley, 2026-11-19).
%
%   See also ndi.v2.readBody, ndi.vintage.lightsheetLevel.

arguments
    value = []
end

refuseOldSettings(value);

if ~isempty(which('did2.build.compressionCodec'))
    [codec, settings] = did2.build.compressionCodec(value);
    settings = numericSettings(value, settings);
    return;
end
[codec, settings] = localReading(value);
end

function refuseOldSettings(value)
% a setting in the old numeric shape is refused, whichever reading follows
if ~isstruct(value) || ~isscalar(value) || ~isfield(value, 'parameters')
    return;
end
params = value.parameters;
if isstruct(params), params = num2cell(reshape(params, 1, [])); end
if ~iscell(params), return; end
for k = 1:numel(params)
    form = ndi.v2.oldNumericForm(params{k});
    if ~isempty(form)
        name = '';
        e = params{k};
        if isfield(e, 'variable') && isstruct(e.variable) && isfield(e.variable, 'name')
            name = char(e.variable.name);
        elseif isfield(e, 'variable')
            name = char(string(e.variable));
        end
        ndi.v2.refuseOldNumericShape(sprintf('Compression setting "%s"', name), form);
    end
end
end

function settings = numericSettings(value, settings)
% A setting in the numeric shape (flat `numeric`, did-schema
% did_v2_numeric_shape_plan.md [one shape for measured numbers], Jess Haley,
% 2026-11-17) that did2.build.compressionCodec left empty is read here: at
% DID-matlab V2 7b5e6540 (and #473 2be178af) its valueOf reads
% `quantity.value` but not `numeric`.
if ~isstruct(value) || ~isscalar(value) || ~isfield(value, 'parameters') || ~isstruct(settings)
    return;
end
params = value.parameters;
if isstruct(params), params = num2cell(reshape(params, 1, [])); end
if ~iscell(params), return; end
for k = 1:numel(params)
    e = params{k};
    if ~isstruct(e) || ~isfield(e, 'variable') || ~isfield(e, 'numeric') || isempty(e.numeric)
        continue;
    end
    key = settingKey(e.variable);
    if ~isfield(settings, key) || isempty(settings.(key))
        settings.(key) = entryValue(e);
    end
end
end

function key = settingKey(label)
% the key a setting is stored under. {key, variable name}: DID-matlab
% +build/private/compressionTable.m, settings. The names are the approved
% labels ([compression term definitions approved], Jess Haley, 2026-11-01:
% EMPTY:0000430, 0000427, 0000429, 0000428); the last two rows are the names
% written before, read only
keyTable = {'cname', 'inner compressor'; 'clevel', 'compression level'; ...
    'shuffle', 'shuffle filter'; 'blocksize', 'compression block size'; ...
    'shuffle', 'shuffle'; 'blocksize', 'block size'};
if isstruct(label), label = label.name; end
label = strtrim(char(label));
key = label;
hit = find(strcmp(squash(keyTable(:, 2)), squashOne(label)), 1);
if ~isempty(hit), key = keyTable{hit, 1}; end
key = matlab.lang.makeValidName(key);
end

% ===================== the local reading (DID-matlab without it) ===========

function [codec, settings] = localReading(value)
codec = '';
settings = struct();
if isempty(value)
    return;
end
if isstring(value) && isscalar(value), value = char(value); end
if ischar(value)
    codec = strtrim(value);
    return;
end
if iscell(value) && isscalar(value), value = value{1}; end
if ~isstruct(value) || ~isscalar(value)
    error('ndi:v2:compressionOf:badValue', ...
        'A body''s compression is a codec name (char) or a {term, parameters} block.');
end
params = [];
if isfield(value, 'term')
    term = value.term;
    if isfield(value, 'parameters'), params = value.parameters; end
else
    term = value;   % a bare term
end
name = '';
if isstruct(term) && isfield(term, 'name') && ~isempty(term.name), name = strtrim(char(term.name)); end
node = '';
if isstruct(term) && isfield(term, 'node') && ~isempty(term.node), node = strtrim(char(term.node)); end

% settings by their keys (settingKey: DID-matlab
% +build/private/compressionTable.m, settings)
if isstruct(params), params = num2cell(reshape(params, 1, [])); end
if ~iscell(params), params = {}; end
for k = 1:numel(params)
    e = params{k};
    if ~isstruct(e) || ~isfield(e, 'variable'), continue; end
    key = settingKey(e.variable);
    v = entryValue(e);
    if strcmp(key, 'shuffle') && ischar(v)
        v = shuffleInteger(v);
    end
    settings.(key) = v;
end

% {spelling, term name, inner compressor}: the same file, codecs
codecTable = {'gzip', 'gzip', ''; 'lzw', 'LZW', ''; 'blosc-zstd', 'Blosc', 'zstd'};
% a registered codec term read by its node ([compression terms registered],
% [compression term definitions approved], Jess Haley, 2026-11-01): its name
% is the registry's ('GZIP format'), so the node says which row it is
nodeTable = {'EDAM:format_3989', 'gzip'; 'wikidata:Q2681', 'LZW'; 'EMPTY:0000426', 'Blosc'};
hitNode = find(strcmpi(nodeTable(:, 1), node), 1);
if ~isempty(node) && ~isempty(hitNode)
    name = nodeTable{hitNode, 2};
end
rows = find(strcmp(squash(codecTable(:, 2)), squashOne(name)) | ...
    strcmp(squash(codecTable(:, 1)), squashOne(name)));
if isempty(rows)
    codec = name;
    if isempty(codec), codec = node; end
    return;
end
if all(cellfun(@isempty, codecTable(rows, 3)))
    codec = codecTable{rows(1), 1};
    return;
end
cname = '';
if isfield(settings, 'cname'), cname = lower(strtrim(char(settings.cname))); end
hit = find(strcmpi(codecTable(rows, 3), cname), 1);
if ~isempty(cname) && ~isempty(hit)
    codec = codecTable{rows(hit), 1};
elseif ~isempty(cname)
    codec = [lower(codecTable{rows(1), 2}) '-' cname];
else
    codec = name;
end
end

function v = entryValue(e)
v = [];
if isfield(e, 'text') && ~isempty(e.text)
    v = char(e.text);
elseif isfield(e, 'logical') && ~isempty(e.logical)
    v = logical(e.logical);
elseif isfield(e, 'count') && ~isempty(e.count)
    v = double(e.count);
elseif isfield(e, 'numeric') && ~isempty(e.numeric) && (isnumeric(e.numeric) || islogical(e.numeric))
    % the numeric shape (did-schema did_v2_numeric_shape_plan.md [one
    % shape for measured numbers], Jess Haley, 2026-11-17): flat `numeric`
    v = double(e.numeric);
elseif isfield(e, 'term') && isstruct(e.term) && isfield(e.term, 'name')
    v = char(e.term.name);
    % an inner compressor written as a term: the table's spelling
    % (DID-matlab compressionTable.m, compressors: zstd -> Zstandard,
    % wikidata:Q26737171)
    tnode = '';
    if isfield(e.term, 'node') && ~isempty(e.term.node), tnode = char(e.term.node); end
    if strcmpi(squashOne(v), 'zstandard') || strcmpi(tnode, 'wikidata:Q26737171')
        v = 'zstd';
    end
elseif isfield(e, 'text')
    v = '';
end
end

function v = shuffleInteger(v)
% [shuffle setting written as text] (Decided by Jess Haley, 2026-12-11,
% did-schema did_v2_go_forward_class_audit.md): the shuffle filter is written
% as "none", "byte", "bit" or "auto", read back as numcodecs' 0, 1, 2, -1
% (DID-matlab compressionTable.m, shuffle); an integer written before is read
% as it is
shuffleTable = {'none', 0; 'byte', 1; 'bit', 2; 'auto', -1};
hit = find(strcmpi(shuffleTable(:, 1), strtrim(v)), 1);
if ~isempty(hit), v = shuffleTable{hit, 2}; end
end

function c = squash(c)
% names compared ignoring case, spaces, underscores and hyphens, as
% did2.schema.termNameKey does
c = cellfun(@(s) lower(regexprep(char(s), '[\s_\-]', '')), c, 'UniformOutput', false);
end

function s = squashOne(s)
s = lower(regexprep(char(s), '[\s_\-]', ''));
end
