function [p, vintage] = lightsheetPyramid(pyramidDoc, session, levelRecs)
%LIGHTSHEETPYRAMID A lightsheet pyramid's fields, by their v1 names, in either vintage.
%
%   [P, VINTAGE] = ndi.vintage.lightsheetPyramid(PYRAMIDDOC)
%   [P, VINTAGE] = ndi.vintage.lightsheetPyramid(PYRAMIDDOC, SESSION)
%   [P, VINTAGE] = ndi.vintage.lightsheetPyramid(PYRAMIDDOC, SESSION, LEVELRECS)
%
%   v1 PYRAMIDDOC (lightsheetZarrPyramid, what NDI writes today): P IS the
%   document's `lightsheetZarrPyramid` block, untouched; VINTAGE 'v1'. SESSION
%   and LEVELRECS are not used.
%
%   V_eta PYRAMIDDOC (the intensity `observation` DID-matlab
%   +migrators_j/lightsheet_zarr_pyramid.m makes of it, its id kept): P has
%   the v1 block's field names, read from where the migration put each one:
%
%     dtype            value.source_data_type (the v1 spelling), else
%                      value.data_type
%     axes_order, shape_level0, voxel_size_level0, translation_level0,
%     voxel_size_units, axes_units, channel_names, n_channels
%                      the full-resolution array's dimensions and covariates. The migration moves
%                      them onto the OME-Zarr STORE's unheld opaque_body (owned
%                      by the observation; did2.convert.foldGenericFiles), so
%                      with SESSION that body is read first. A SmartSPIM
%                      store's body (a TIFF folder) has no dimensions, and without
%                      SESSION there is no body to read: then level 0's axes
%                      (LEVELRECS, ndi.vintage.lightsheetLevels), which the
%                      same pass completed from the pyramid's units and
%                      channel names.
%     label            the observation's display name, `statement.name`
%                      (did-schema [statements have a display name], Jess
%                      Haley, 2026-12-16, did-schema#597: the v1 label
%                      migrates there; same meaning as entity.name, need not
%                      be unique, not an identifier). An observation migrated
%                      before that decision has no name and kept the label
%                      in its `statement.notes`, whole (Jess 2026-10-15;
%                      [notes are not storage], 2026-12-11: nothing else is
%                      in them, and they are not parsed); it is read there.
%     pyramid_name     the store's own NGFF multiscales name: `multiscales[0].name`
%                      of the `.zattrs` file of the OME-Zarr store whose
%                      location the store body records (member body_data_0,
%                      by location). The migration copied it from there, and
%                      keeps it only in the migration report's carried fields
%                      ([notes are not storage covers every notes field],
%                      did-schema, Jess Haley, 2026-12-15: the store body's
%                      notes are not read). '' when there is no store body,
%                      no SESSION, no recorded location, or no readable
%                      `.zattrs`.
%     pyramid_type     `multiscales[0].type` of the same `.zattrs`, verbatim
%                      source text ([pyramid type kept as text], Jess Haley,
%                      2026-10-25); '' as for pyramid_name. Descriptive
%                      only: branch on the levels' reduction_function.
%     pipeline_version ''. It became a `version` text_assertion about the
%                      software entity, not read here.
%     byte_order       level 0's, if given.
%
%   See also: ndi.vintage.lightsheetLevels, ndi.vintage.lightsheetPyramidDocs,
%             ndi.fun.doc.lightsheet.levelTable.

arguments
    pyramidDoc
    session = []
    levelRecs = {}
end

props = ndi.v2.props(pyramidDoc);
if isfield(props, 'lightsheetZarrPyramid')
    p = props.lightsheetZarrPyramid;
    vintage = 'v1';
    return;
end
vintage = 'V_eta';

p = struct('label', '', 'pyramid_name', '', 'pyramid_type', '', ...
    'axes_order', '', 'axes_units', '', 'channel_names', '', 'n_channels', 0, ...
    'shape_level0', [], 'voxel_size_level0', [], 'voxel_size_units', '', ...
    'translation_level0', [], 'dtype', '', 'pipeline_version', '', 'byte_order', '');

p.label = charOr(ndi.v2.blockOf(props, 'statement', 'name', ''));
if isempty(p.label)
    % migrated before [statements have a display name]: the label is the notes
    p.label = charOr(ndi.v2.blockOf(props, 'statement', 'notes', ''));
end

p.dtype = charOr(ndi.v2.blockOf(props, 'value', 'source_data_type'));
if isempty(p.dtype)
    p.dtype = charOr(ndi.v2.blockOf(props, 'value', 'data_type'));
end

frame = [];
if ~isempty(session)
    stores = session.database_search(ndi.query('', 'isa', 'opaque_body', '') & ...
        ndi.query('', 'depends_on', 'owner_id', did2.document.idOf(props)));
    for k = 1:numel(stores)
        sp = stores{k}.document_properties;
        % [notes are not storage covers every notes field] (did-schema,
        % Jess Haley, 2026-12-15): the store's own .zattrs, not the notes
        if isempty(p.pyramid_name) && isempty(p.pyramid_type)
            [p.pyramid_name, p.pyramid_type] = multiscalesOf(storeLocation(sp));
        end
        dims = blockValue(sp, 'dimensions');
        if ~isempty(dims) && isempty(frame)
            frame = ndi.vintage.lightsheetKeys(dims, blockValue(sp, 'covariates'));
        end
    end
end

level0 = [];
for k = 1:numel(levelRecs)
    r = levelRecs{k};
    if isfield(r, 'level') && isequal(r.level, 0)
        level0 = r;
        break;
    end
end
if isempty(frame) && ~isempty(level0)
    frame = struct('axes_order', level0.axes_order, 'shape', level0.shape, ...
        'voxel_size', level0.voxel_size, 'translation', level0.translation, ...
        'voxel_size_units', level0.voxel_size_units, 'units', {{}}, 'channel_names', '');
end
if ~isempty(level0) && isfield(level0, 'byte_order')
    p.byte_order = level0.byte_order;
end
if isempty(frame)
    return;
end
p.axes_order = frame.axes_order;
p.shape_level0 = frame.shape;
p.voxel_size_level0 = frame.voxel_size;
p.translation_level0 = frame.translation;
p.voxel_size_units = frame.voxel_size_units;
if ~isempty(frame.units)
    p.axes_units = strjoin(frame.units, ',');
end
p.channel_names = frame.channel_names;
c = find(frame.axes_order == 'c', 1);
if ~isempty(c)
    p.n_channels = frame.shape(c);
end
end

function loc = storeLocation(props)
%STORELOCATION The location a store body records for its member body_data_0
%   (recorded by location, not ingested: did2.convert.foldGenericFiles), or
%   '' when it records none.
arguments
    props
end
loc = '';
if ~isfield(props, 'files') || ~isstruct(props.files) ...
        || ~isfield(props.files, 'file_info') || isempty(props.files.file_info)
    return;
end
fi = props.files.file_info;
if ~iscell(fi), fi = num2cell(fi); end
for k = 1:numel(fi)
    e = fi{k};
    if ~isstruct(e) || ~isfield(e, 'name') || ~strcmp(char(e.name), 'body_data_0') ...
            || ~isfield(e, 'locations')
        continue;
    end
    L = e.locations;
    if ~iscell(L), L = num2cell(L); end
    for j = 1:numel(L)
        if isstruct(L{j}) && isfield(L{j}, 'location') && ~isempty(L{j}.location)
            loc = char(L{j}.location);
            return;
        end
    end
end
end

function [name, type] = multiscalesOf(location)
%MULTISCALESOF `multiscales[0].name` and `.type` of the OME-Zarr store at
%   LOCATION, read from its `.zattrs` file (OME-NGFF 0.4, as
%   ndi.fun.doc.lightsheet.fromOMEZarr reads it). '' for either when the
%   file is not there, is not JSON, or does not state it.
arguments
    location {mustBeText}
end
name = '';
type = '';
if isempty(location)
    return;
end
f = fullfile(char(location), '.zattrs');
if ~isfile(f)
    return;
end
try
    attrs = jsondecode(fileread(f));
catch
    return;
end
if ~isstruct(attrs) || ~isfield(attrs, 'multiscales') || isempty(attrs.multiscales)
    return;
end
m = attrs.multiscales;
if iscell(m), m = m{1}; else, m = m(1); end
if ~isstruct(m)
    return;
end
if isfield(m, 'name'), name = charOr(m.name); end
if isfield(m, 'type'), type = charOr(m.type); end
end

function v = blockValue(props, name)
arguments
    props
    name {mustBeText}
end
v = [];
if ndi.v2.isFlatDocument(props)
    % a flat v2 document keeps every field at the top level (did-schema
    % #414, [flat document layout is the target])
    if isfield(props, name) && ~isempty(props.(name))
        v = props.(name);
    end
    return;
end
skip = {'base', 'document_class', 'depends_on', 'files'};
names = fieldnames(props);
for i = 1:numel(names)
    if any(strcmp(names{i}, skip)), continue; end
    b = props.(names{i});
    if isstruct(b) && isscalar(b) && isfield(b, name) && ~isempty(b.(name))
        v = b.(name);
        return;
    end
end
end

function s = charOr(x)
arguments
    x
end
if isempty(x)
    s = '';
elseif iscell(x)
    s = char(x{1});
else
    s = char(x);
end
end
