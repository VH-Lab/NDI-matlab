function names = bodyFieldNames()
%BODYFIELDNAMES The descriptive fields of an attached file's body a writer row may give.
%
%   NAMES = ndi.v2.writer.bodyFieldNames() is the cellstr of did-schema
%   data_body fields a statement row with @file or @location may give, each
%   as the control column '@<name>' (ndi.v2.writer.kindSpec): the file's
%   name, size and timestamps, the body's notes, and its hash and the
%   hash's algorithm. ndi.v2.writer.kindSpec makes a column only for the
%   names the loaded class files declare. These are the fields the current
%   import writes on a recording's body (ndi.setup.V2.recordingDocuments,
%   ndi.setup.conv.haley.sessionDocuments).
%
%   See also ndi.v2.writer.kindSpec, ndi.v2.writer.plan.

names = {'file_name', 'size_bytes', 'file_creation_timestamp', ...
    'file_modification_timestamp', 'notes', 'content_hash', 'hash_algorithm'};
end
