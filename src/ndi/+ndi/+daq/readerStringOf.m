function [readerString, found] = readerStringOf(doc)
%READERSTRINGOF The NDR reader string a reader document names.
%
%   [READERSTRING, FOUND] = ndi.daq.readerStringOf(DOC), for DOC an
%   ndi.document of an NDR reader, is the NDR reader string the reader is
%   built with (v1 `daqreader_ndr.ndr_reader_string`, read with
%   ndi.vintage.field), and FOUND true; READERSTRING is '' and FOUND false
%   when DOC names none.
%
%   A v2 database holds no reader document: a rig is its device and the
%   facts stated about it, and NDI chooses the reader from the rig's epoch
%   file formats (ndi.daq.rigFromFormats). The v2 `acquisition_reader`
%   (its `reader_string` and its `format` term) went with the configuration
%   shape (did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess
%   Haley, 2026-12-15 [configuration shape removed]), so only a v1 reader
%   document is read here.
%
%   See also ndi.vintage.field, ndi.daq.rigFromFormats.

arguments
    doc (1,1) ndi.document
end

readerString = '';
[v, found] = ndi.vintage.field(doc, 'ndr_reader_string');
if found
    readerString = char(v);
end
end
