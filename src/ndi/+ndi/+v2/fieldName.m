function name = fieldName(name)
%FIELDNAME The name the loaded v2 schema gives a renamed field.
%
%   NAME = ndi.v2.fieldName(NAME) is the field's name on a flat schema
%   (ndi.v2.isFlat) and its name before the renames on a nested one
%   (did-schema `main`, no layout key): NAME may be either spelling. A name
%   that was not renamed is returned unchanged. NAME may be a field path
%   ('filename', 'dimensions[*].n'); its first segment is the field. For
%   WRITERS (the struct a v2 document is built from) and for field paths (ndi.v2.classFieldQuery,
%   ndi.v2.layoutPath, ndi.vintage.lightDocs); READERS go through
%   ndi.v2.blockOf, which reads a flat document under either spelling.
%
%   The renames, did-schema docs/plans/did_v2_go_forward_class_audit.md:
%     Decided by Jess Haley, 2026-12-01 [field renames for consistency]:
%       global_identifier -> global_identifiers   (entity)
%       file_pattern      -> file_patterns        (epoch_file_pattern)
%       epoch_map_pattern -> probe_map_patterns   (epoch_file_pattern)
%       epoch_map_format  -> probe_map_format     (epoch_file_pattern)
%       filename          -> file_name            (data_body)
%     Decided by Jess Haley, 2026-12-01 [timestamps, entity_type and
%     text_kind], the file part:
%       file_created      -> file_creation_timestamp      (data_body)
%       file_modified     -> file_modification_timestamp  (data_body)
%   They are made with the flat layout (Waltham-Data-Science/did-schema#414):
%   the schema's layout key, not this code, chooses the spelling.
%
%   Two renames of the same decision change the value too, so they are not
%   here: epoch_parameter_reader.file_regex -> file_patterns (a one-entry
%   list; ndi.daq.metadatareader) and acquisition_reader.reader_string ->
%   format (a file-format term; ndi.daq.readerFormatTerm,
%   ndi.daq.readerStringOf).
%
%   See also ndi.v2.isFlat, ndi.v2.blockOf, ndi.v2.setBlockField.

arguments
    name {mustBeTextScalar}
end

name = char(name);
% a field path ('filename', 'dimensions[*].n'): its first segment is the field
head = regexp(name, '^[^.\[]+', 'match', 'once');
rest = name(numel(head)+1:end);
[old, new] = renames();
if ndi.v2.isFlat()
    k = find(strcmp(head, old), 1);
    if ~isempty(k); head = new{k}; end
else
    k = find(strcmp(head, new), 1);
    if ~isempty(k); head = old{k}; end
end
name = [head rest];
end

function [old, new] = renames()
pairs = { ...
    'global_identifier', 'global_identifiers'; ...
    'file_pattern',      'file_patterns'; ...
    'epoch_map_pattern', 'probe_map_patterns'; ...
    'epoch_map_format',  'probe_map_format'; ...
    'filename',          'file_name'; ...
    'file_created',      'file_creation_timestamp'; ...
    'file_modified',     'file_modification_timestamp'};
old = pairs(:, 1)';
new = pairs(:, 2)';
end
