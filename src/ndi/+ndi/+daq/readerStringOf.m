function [readerString, found] = readerStringOf(doc)
%READERSTRINGOF The NDR reader string a reader document names, in any vintage or layout.
%
%   [READERSTRING, FOUND] = ndi.daq.readerStringOf(DOC), for DOC an
%   ndi.document of an NDR reader, is the NDR reader string the reader is
%   built with, and FOUND true; READERSTRING is '' and FOUND false when DOC
%   names none:
%     - v1 `daqreader_ndr.ndr_reader_string`, and v2
%       `acquisition_reader.reader_string`, nested or flat
%       (ndi.vintage.field, then ndi.v2.blockOf). This is what NDI writes
%       on every schema: the did-schema flat switch keeps `reader_string`
%       (the reader design is undecided);
%     - failing that, an `acquisition_reader.format` file-format term,
%       mapped back to the reader string by node first, then by name
%       (private/readerFormats.m). Decided by Jess Haley, 2026-12-01 [field
%       renames for consistency] (did-schema
%       docs/plans/did_v2_go_forward_class_audit.md): "code maps the term to
%       NDR's reader string".
%   A format term with no reader in the table is an error
%   (NDI:daq:readerStringOf:unknownFormat), not a missing field.
%
%   See also ndi.daq.readerFormatTerm, ndi.vintage.field.

arguments
    doc (1,1) ndi.document
end

readerString = '';
[v, found] = ndi.vintage.field(doc, 'ndr_reader_string');
if found
    readerString = char(v);
    return;
end
v = ndi.v2.blockOf(doc.document_properties, 'acquisition_reader', 'reader_string', []);
if ischar(v) || (isstring(v) && isscalar(v))
    readerString = char(v);
    found = true;
    return;
end
found = false;
t = ndi.v2.blockOf(doc.document_properties, 'acquisition_reader', 'format', []);
if ~isstruct(t) || ~isscalar(t)
    return;
end
node = textOf(t, 'node');
name = textOf(t, 'name');
if isempty(node) && isempty(name)
    return;
end
T = readerFormats();
hit = [];
if ~isempty(node)
    key = ndi.v2.curieKey(node);
    hit = find(arrayfun(@(r) strcmp(ndi.v2.curieKey(r.node), key), T), 1);
elseif ~isempty(name)
    hit = find(strcmpi(name, {T.name}), 1);
end
if isempty(hit)
    error('NDI:daq:readerStringOf:unknownFormat', ...
        ['document %s names the file format %s (%s), which maps to no NDR ' ...
         'reader string (ndi.daq.readerFormatTerm)'], ...
        ndi.document.idOf(doc.document_properties), node, name);
end
readerString = T(hit).reader;
found = true;
end

function v = textOf(s, f)
v = '';
if isfield(s, f) && (ischar(s.(f)) || (isstring(s.(f)) && isscalar(s.(f))))
    v = strtrim(char(s.(f)));
end
end
