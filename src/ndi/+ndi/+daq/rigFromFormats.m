function [sys, C] = rigFromFormats(session, name, formats, patterns, markers)
%RIGFROMFORMATS Build a rig's NDI objects in code from its epoch file formats and patterns.
%
%   [SYS, C] = ndi.daq.rigFromFormats(SESSION, NAME, FORMATS, PATTERNS)
%   builds the ndi.daq.system SYS that reads the rig NAME in SESSION from
%   what v2 states about the rig: FORMATS, a cell array of format terms (a
%   struct with `node` and `name`, or a name), and PATTERNS, a cell array of
%   the same size holding each file kind's pattern (an I-Regexp matched
%   against the file's path relative to the session folder). These are the
%   `term` and the pattern condition of the rig device's "epoch file format"
%   assertions (did-schema did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-11 [rig output file format assertions], [epoch file
%   format variable]). C is the class choice of ndi.daq.rigClasses.
%
%   The classes come from NDI's lookup in code (ndi.daq.rigFormats;
%   [reader lookup in NDI code]); the navigator is
%   ndi.file.navigator.stems over all the patterns ([epochs are equal
%   stems]); the probe map is read from the probe-map format's file kind, and
%   each metadata reader from its format's file kind. Nothing is written to
%   the database; when the rig is added to a session, ndi.daq.system's
%   newdocumentV2 writes the formats and patterns as the rig device's epoch
%   file format assertions (ndi.setup.V2.rigFileFormatAssertions). The
%   objects take new identifiers: where the v1 navigator and reader ids go
%   ([rig v1 ids go to their assertions]) waits on the team (did-schema
%   #414).
%
%   ndi.daq.rigFromFormats(..., MARKERS) passes the rig's stimulus marker
%   signal values to ndi.daq.rigClasses ([stimulus marker signal terms]).
%
%   It is an error when no format names a reader (C.reader is ''), e.g. a
%   format with no row in ndi.daq.rigFormats.
%
%   See also ndi.daq.rigClasses, ndi.daq.rigFormats, ndi.file.navigator.stems.

arguments
    session
    name {mustBeTextScalar}
    formats cell
    patterns cell
    markers cell = {}
end

if numel(formats) ~= numel(patterns)
    error('ndi:daq:rigFromFormats:sizes', '%d formats but %d patterns.', numel(formats), numel(patterns));
end
C = ndi.daq.rigClasses(formats, markers);
if isempty(C.reader)
    error('ndi:daq:rigFromFormats:noReader', ...
        'No format of rig %s names a reader in ndi.daq.rigFormats (unknown formats: %s).', ...
        char(name), mat2str(C.unknown));
end
probemapPattern = '';
if ~isempty(C.probeMapFormat)
    probemapPattern = patterns{C.probeMapFormat};
end
nav = ndi.file.navigator.stems(session, patterns, C.probeMap, probemapPattern, formats);
if ~isempty(C.ndrReader)
    reader = feval(C.reader, C.ndrReader);
else
    reader = feval(C.reader);
end
mdrs = {};
for k = 1:numel(C.metadataReaders)
    mdrs{end+1} = feval(C.metadataReaders(k).class, ...
        ndi.daq.fullPathRegexp(patterns{C.metadataReaders(k).format})); %#ok<AGROW>
end
sys = feval(C.system, char(name), nav, reader, mdrs);
end
