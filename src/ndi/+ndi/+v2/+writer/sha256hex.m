function h = sha256hex(text, isFile)
%SHA256HEX The SHA-256 of a text (UTF-8) or of a file's bytes, as lowercase hex.
%
%   H = ndi.v2.writer.sha256hex(TEXT) hashes TEXT's UTF-8 bytes.
%   H = ndi.v2.writer.sha256hex(PATH, true) hashes the bytes of the file PATH
%   (the input file of a write, for the commit log of [every write records
%   its provenance], Jess Haley, 2026-12-21; an @file's or @location's
%   bytes), read in pieces under MATLAB.
%
%   It uses Java's MessageDigest (MATLAB), else Octave's hash().
%   ndi:v2:writer:noHash when neither is there: an id or a log entry is
%   never made up.

if nargin < 2
    isFile = false;
end
if isFile
    fid = fopen(text, 'r');
    if fid < 0
        error('ndi:v2:writer:noFile', 'There is no file %s to hash.', text);
    end
    if ~exist('OCTAVE_VERSION', 'builtin') && usejava('jvm')
        % in pieces, so a large file (an @location recording) is never
        % held in memory whole
        md = java.security.MessageDigest.getInstance('SHA-256');
        closer = onCleanup(@() fclose(fid));
        while true
            chunk = fread(fid, 2^26, '*uint8');
            if isempty(chunk)
                break;
            end
            md.update(typecast(reshape(chunk, 1, []), 'int8'));
        end
        d = typecast(md.digest(), 'uint8');
        h = lower(reshape(dec2hex(d, 2).', 1, []));
        return;
    end
    bytes = fread(fid, Inf, '*uint8');
    fclose(fid);
else
    bytes = unicode2native(char(text), 'UTF-8');
end
bytes = reshape(uint8(bytes), 1, []);
if exist('OCTAVE_VERSION', 'builtin')
    h = lower(hash('sha256', char(bytes)));
    return;
end
if usejava('jvm')
    md = java.security.MessageDigest.getInstance('SHA-256');
    if ~isempty(bytes)
        % an empty array reaches Java as no array at all
        % (MATLAB:Java:NonScalarArg, "A Non-scalar value was passed for a
        % scalar argument"); the digest of no bytes is the digest of ''
        md.update(typecast(bytes, 'int8'));
    end
    d = typecast(md.digest(), 'uint8');
    h = lower(reshape(dec2hex(d, 2).', 1, []));
    return;
end
error('ndi:v2:writer:noHash', 'No SHA-256 is available (no Java and no hash()).');
end
