function name = fieldName(name, className)
%FIELDNAME The name the loaded v2 schema gives a field renamed by name.
%
%   NAME = ndi.v2.fieldName(NAME) is ndi.v2.flatFieldName('', NAME): the
%   field's name on a flat schema (ndi.v2.isFlat) and its name before the
%   renames on a nested one (did-schema `main`, no layout key); NAME may be
%   either spelling, and may be a field path ('filename', 'dimensions[*].n';
%   its first segment is the field). A name that was not renamed is
%   returned unchanged. The rename is routed through the class that
%   declares the field (global_identifier: entity; file_pattern,
%   epoch_map_pattern, epoch_map_format: epoch_file_pattern; filename,
%   file_created, file_modified: data_body), and made on a flat schema only
%   when that class declares the new name and not the old one.
%   NAME = ndi.v2.fieldName(NAME, CLASSNAME) routes it through CLASSNAME,
%   the class the field is written on (ndi.v2.flatFieldName(CLASSNAME,
%   NAME)): a field of a class that does not declare the renamed name keeps
%   its name. It covers the renames made by name whatever the
%   class ([field renames for consistency] and the file part of
%   [timestamps, entity_type and text_kind], Jess Haley, 2026-12-01;
%   epoch_map_format -> probe_map_class, Jess Haley, 2026-12-10). A rename
%   of one class's field (entity.type, value.data_body, the root's creation
%   timestamp) needs its class: call ndi.v2.flatFieldName(CLASSNAME, NAME).
%   The rename table is kept once, in ndi.v2.flatFieldName.
%
%   For WRITERS (the struct a v2 document is built from) and for field paths
%   (ndi.v2.classFieldQuery, ndi.v2.layoutPath, ndi.vintage.lightDocs);
%   READERS go through ndi.v2.blockOf, which reads a flat document under
%   either spelling.
%
%   See also ndi.v2.flatFieldName, ndi.v2.isFlat, ndi.v2.blockOf,
%   ndi.v2.setBlockField.

arguments
    name {mustBeTextScalar}
    className {mustBeTextScalar} = ''
end

name = ndi.v2.flatFieldName(className, name);
end
