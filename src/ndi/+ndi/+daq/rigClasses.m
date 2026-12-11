function C = rigClasses(formats)
%RIGCLASSES The classes NDI reads a rig with, chosen in code from its epoch file formats.
%
%   C = ndi.daq.rigClasses(FORMATS) takes FORMATS, a cell array of format
%   terms (each a struct with `node` and `name`, or a name), one per kind of
%   file the rig's epochs hold, in the order of the rig's file patterns, and
%   returns a struct with fields
%     system          the ndi.daq.system class ('' when no format names one)
%     reader          the ndi.daq.reader class ('' when none)
%     ndrReader       the NDR reader string, for an NDR reader ('' else)
%     readerFormat    the index into FORMATS of the format that chose it
%     probeMap        the epoch probe map class ('' when none)
%     probeMapFormat  the index of the file kind read as the probe map
%     metadataReaders struct array {class, format}: one per file kind read
%                     for stimulus parameters
%     unknown         indexes of formats ndi.daq.rigFormats has no row for
%
%   A format matches a row by node when both have one, else by name. When
%   several formats name a reader, the highest precedence wins, and two at
%   the same precedence are an error; the probe map is read from the file
%   kind of the chosen reader's format when that row names a probe map, else
%   from the one other kind whose row does (two are an error).
%
%   did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-11 [reader lookup in NDI code]. The precedence and probe-map
%   rules are Proposed (not decided); they reproduce the v1 classes of every
%   rig in the B, Dab, 20211116 and Soph corpora.
%
%   See also ndi.daq.rigFormats.

arguments
    formats cell
end

T = ndi.daq.rigFormats();
C = struct('system', '', 'reader', '', 'ndrReader', '', 'readerFormat', [], 'probeMap', '', ...
    'probeMapFormat', [], 'metadataReaders', struct('class', {}, 'format', {}), 'unknown', []);
rowOf = zeros(1, numel(formats));
for k = 1:numel(formats)
    [node, name] = termParts(formats{k});
    for t = 1:numel(T)
        if (~isempty(node) && ~isempty(T(t).node) && strcmp(node, T(t).node)) || ...
                ((isempty(node) || isempty(T(t).node)) && strcmp(name, T(t).name))
            rowOf(k) = t;
            break;
        end
    end
    if rowOf(k) == 0
        C.unknown(end+1) = k;
    end
end

best = 0;
for k = find(rowOf)
    r = T(rowOf(k));
    if isempty(r.reader)
        continue;
    end
    if r.precedence > best
        best = r.precedence;
        C.reader = r.reader;
        C.ndrReader = r.ndrReader;
        C.system = r.system;
        C.readerFormat = k;
    elseif r.precedence == best && ~strcmp(r.reader, C.reader)
        error('ndi:daq:rigClasses:ambiguousReader', ...
            'Formats %d and %d name the readers %s and %s at the same precedence.', ...
            C.readerFormat, k, C.reader, r.reader);
    end
end

if ~isempty(C.readerFormat) && ~isempty(T(rowOf(C.readerFormat)).probeMap)
    C.probeMap = T(rowOf(C.readerFormat)).probeMap;
    C.probeMapFormat = C.readerFormat;
else
    for k = find(rowOf)
        if isempty(T(rowOf(k)).probeMap) || (~isempty(C.readerFormat) && k == C.readerFormat)
            continue;
        end
        if ~isempty(C.probeMapFormat)
            error('ndi:daq:rigClasses:ambiguousProbeMap', ...
                'Formats %d and %d are both probe-map formats.', C.probeMapFormat, k);
        end
        C.probeMap = T(rowOf(k)).probeMap;
        C.probeMapFormat = k;
    end
end

for k = find(rowOf)
    if ~isempty(T(rowOf(k)).metadataReader)
        C.metadataReaders(end+1) = struct('class', T(rowOf(k)).metadataReader, 'format', k);
    end
end
end

function [node, name] = termParts(t)
node = '';
if isstruct(t)
    if isfield(t, 'node'); node = char(t.node); end
    name = '';
    if isfield(t, 'name'); name = char(t.name); end
else
    name = char(t);
end
end
