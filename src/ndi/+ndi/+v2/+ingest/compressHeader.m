function [method, dtype, why] = compressHeader(path)
%COMPRESSHEADER The encode method and stored data type of an NDI-compress segment.
%
%   [METHOD, DTYPE, WHY] = ndi.v2.ingest.compressHeader(PATH) reads the
%   header of the NDI-compress file PATH (a .nbf.tgz). WHY is '' when it
%   is read, else why not. Decided by Jess Haley, 2026-11-01 [ingested
%   compression settings], amended 2026-11-19 [compression settings without
%   bit size] and 2026-11-26 [digital Data Type is the header's] (did-schema
%   did_v2_go_forward_class_audit.md): the compression block names the
%   scheme and the stored integer format, read from the segment's header.
%   NDI's second pass (ndi.migrate.internal.ingestedArchiveBodies) and the
%   native v2 ingest (ndi.v2.ingest.compressionBlock) read it here.
%
%   The encode method and the stored (original) data type of an NDI-compress
%   segment (a .nbf.tgz holding a .nbh header and a .nbf payload), read from
%   the header's invariant section as NDI-compress's read_ndibinary reads it:
%   'NDIBINARYHEADER', then uint32 version, encode_method, payload_format,
%   payload_isunsigned, payload_bits_per_sample, payload_rows,
%   payload_columns, original_format, original_isunsigned,
%   original_bits_per_sample. original_format is 1 integer, 2 float, 3 char,
%   or the characters of 'integer' / 'float' (one uint32 each) where the
%   writer was handed the char (compress_ephys); then signedness and bits
%   follow those characters. DTYPE is spelled as read_ndibinary spells a
%   format: [u]int<bits>, float<bits>, char.
method = NaN;
dtype = '';
why = '';
d = tempname();
mkdir(d);
c = onCleanup(@() rmdir(d, 's'));
tgz = fullfile(d, 'segment.nbf.tgz');
try
    copyfile(path, tgz);
    untar(tgz, d);
catch err
    why = sprintf('it is not an NDI-compress file (%s)', err.message);
    return;
end
h = dir(fullfile(d, '*.nbh'));
if isempty(h); h = dir(fullfile(d, '**', '*.nbh')); end
if ~isscalar(h)
    why = sprintf('it holds %d NDI-compress header(s)', numel(h));
    return;
end
fid = fopen(fullfile(h(1).folder, h(1).name), 'r', 'ieee-le');
if fid < 0
    why = 'its NDI-compress header cannot be opened';
    return;
end
magic = fread(fid, 15, 'uint8=>char')';
w = fread(fid, 21, 'uint32');   % the invariant section, bytes 15 to 99
fclose(fid);
if ~strcmp(magic, 'NDIBINARYHEADER') || numel(w) < 10
    why = 'its NDI-compress header does not start NDIBINARYHEADER';
    return;
end
method = w(2);
f = w(8:end);
spelled = {'integer', 1; 'float', 2; 'char', 3};
fmt = NaN;
for q = 1:size(spelled, 1)
    word = double(spelled{q, 1});
    if numel(f) >= numel(word) + 2 && isequal(f(1:numel(word))', word)
        fmt = spelled{q, 2};
        f = f(numel(word) + 1:end);
        break;
    end
end
if isnan(fmt) && any(f(1) == [1 2 3])
    fmt = f(1);
    f = f(2:end);
end
if isnan(fmt) || numel(f) < 2
    why = sprintf('its NDI-compress header''s original format (%d) is not one NDI-compress writes', f(1));
    return;
end
isUnsigned = f(1);
bits = f(2);
switch fmt
    case 1
        if ~any(bits == [8 16 32 64]) || ~any(isUnsigned == [0 1])
            why = sprintf('its NDI-compress header names an integer of %d bits (unsigned %d)', ...
                bits, isUnsigned);
            return;
        end
        dtype = sprintf('int%d', bits);
        if isUnsigned; dtype = ['u' dtype]; end
    case 2
        if ~any(bits == [32 64])
            why = sprintf('its NDI-compress header names a float of %d bits', bits);
            return;
        end
        dtype = sprintf('float%d', bits);
    case 3
        dtype = 'char';
end
end
