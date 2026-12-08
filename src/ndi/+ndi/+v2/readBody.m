function [values, info] = readBody(container, bodyDoc, datumType, dimensions)
%READBODY Decode a sampled_body's bytes into a MATLAB array.
%
%   [VALUES, INFO] = ndi.v2.readBody(CONTAINER, BODYDOC, DATUMTYPE) reads the
%   file of the sampled_body BODYDOC (through CONTAINER's database, so an
%   ingested file is read from the file store and one recorded by location
%   where it is), gunzips it when `compression` is gzip (the codec name, or
%   the {term, parameters} block: ndi.v2.compressionOf), and decodes it as
%   DATUMTYPE (the OWNER statement's data_type.datum_type: the one place the
%   type lives; a body never repeats it) in the body's `byte_order`, shaped
%   by its dimensions (`n` per dimension; did-schema data_body plan AMENDMENT
%   6) in its `datum_order` (F column-major, C row-major). INFO has the file
%   path and the shape. DIMENSIONS (optional) are the dimensions to shape by,
%   normally the owner statement's data.dimensions; when empty the body's
%   own are used.
%
%   One file per body (one chunk); a chunked body is an error for now.
%
%   See also ndi.statement/value, ndi.value.

arguments
    container
    bodyDoc
    datumType
    dimensions = []
end

p = ndi.v2.props(bodyDoc);
fi = [];
if isfield(p, 'files') && isfield(p.files, 'file_info'), fi = p.files.file_info; end
if isempty(fi)
    error('ndi:v2:noBodyFile', 'Body %s records no file.', char(ndi.document.idOf(p)));
end
if numel(fi) > 1
    error('ndi:v2:chunkedBody', ['Body %s is chunked (%d files); reading chunked ' ...
        'bodies is not built yet.'], did2.document.idOf(p), numel(fi));
end
name = char(fi(1).name);
[tf, file] = container.database_existbinarydoc(did2.document.idOf(p), name);
if ~tf
    error('ndi:v2:bodyFileMissing', 'The file "%s" of body %s is not on this computer.', ...
        name, did2.document.idOf(p));
end
info = struct('file', file, 'shape', []);

raw = file;
cleanup = [];
% `compression` in either shape: the codec name, or the {term, parameters}
% block ([compression block and empty levels], Jess Haley, 2026-10-26)
if strcmpi(ndi.v2.compressionOf(ndi.v2.blockOf(p, 'data_body', 'compression', '')), 'gzip')
    tmp = [tempname '.gz'];
    copyfile(file, tmp);
    out = gunzip(tmp);
    raw = out{1};
    cleanup = onCleanup(@() deleteQuietly({tmp, raw}));
end

order = 'ieee-le';
if strcmpi(char(ndi.v2.blockOf(p, 'sampled_body', 'byte_order', '')), 'big'), order = 'ieee-be'; end
[precision, post] = precisionOf(datumType);
fid = fopen(raw, 'r', order);
if fid < 0
    error('ndi:v2:bodyOpen', 'Could not open %s.', raw);
end
values = fread(fid, Inf, precision);
fclose(fid);
values = post(values);

% shape: one size per dimension (DIMENSIONS when given: the owner statement's)
if isempty(dimensions), dimensions = ndi.v2.blockOf(p, 'data', 'dimensions', []); end
dims = ndi.v2.entries(dimensions);
sz = [];
for k = 1:numel(dims)
    if isfield(dims{k}, 'n') && ~isempty(dims{k}.n), sz(end+1) = double(dims{k}.n); end %#ok<AGROW>
end
if numel(sz) == numel(dims) && ~isempty(sz) && prod(sz) == numel(values)
    if numel(sz) == 1
        values = reshape(values, sz, 1);
    elseif strcmpi(char(ndi.v2.blockOf(p, 'sampled_body', 'datum_order', 'F')), 'C')
        values = permute(reshape(values, fliplr(sz)), numel(sz):-1:1);
    else
        values = reshape(values, sz);
    end
    info.shape = sz;
end
clear cleanup
end

function [precision, post] = precisionOf(t)
arguments
    t
end
post = @(x) x;
switch char(t)
    case 'float64', precision = 'double=>double';
    case 'float32', precision = 'single=>single';
    case 'bool',    precision = 'uint8=>uint8'; post = @(x) logical(x);
    case 'utf8',    precision = 'uint8=>char';
    case {'uint8', 'uint16', 'uint32', 'uint64', 'int8', 'int16', 'int32', 'int64'}
        precision = [char(t) '=>' char(t)];
    otherwise
        error('ndi:v2:datumType', 'Reading datum_type "%s" is not built yet.', char(t));
end
end

function deleteQuietly(files)
arguments
    files cell
end
for k = 1:numel(files)
    if isfile(files{k}), delete(files{k}); end
end
end
