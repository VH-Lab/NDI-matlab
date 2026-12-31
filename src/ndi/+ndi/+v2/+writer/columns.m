function [main, lists] = columns(fieldDefs, edgeDefs, opts)
%COLUMNS The columns of a v2 writer template, from a class chain's field and edge declarations.
%
%   [MAIN, LISTS] = ndi.v2.writer.columns(FIELDDEFS, EDGEDEFS, OPTS) turns
%   the field declarations of a class chain (FIELDDEFS: a struct array or
%   cell array of did-schema `fields` entries, root-first, as the class files
%   declare them) and its edge declarations (EDGEDEFS: `depends_on` entries)
%   into template columns, as did-schema docs/plans/did_v2_writer_spec.md
%   section 9 says ([v2 writer design], Jess Haley, 2026-12-18: "columns are
%   field paths, cells are parsed by the field's declared type, derived
%   fields are left out, lists go on a second sheet").
%
%   It reads nothing from disk and holds no schema: the caller
%   (ndi.v2.writer.kindSpec) reads the class files through DID-matlab's
%   schema cache. It is plain code (no arguments blocks, no tables), so the
%   same rules can be ported to Python one to one.
%
%   OPTS (a struct; every field optional):
%     fixed        cellstr: field paths the template fixes (entity_type in
%                  an entity template for one type, variable in a statement
%                  template with Variable given): left out
%     valueCell    the name of the statement's own value cell (the value
%                  kind's cell, e.g. 'mass'): one cell per row, so its
%                  leaves are main columns, not a list sheet
%     valueFields  a function handle: valueFields(TYPENAME) returns the
%                  field declarations of the value class TYPENAME's cell
%                  (or {} when TYPENAME is not a value class); used for a
%                  field typed by a value class with no fields of its own
%                  (a `time`) and for a union (['time', 'datetime'])
%     session      true: add the `session` column (an entity whose type is
%                  keyed by its owning session, spec section 5.3)
%     epoch        true (with session): add the optional `epoch` column, the
%                  local_identifier of a recording epoch of that session the
%                  entity participates in
%     sessionPlacement  'participation' (default): the `session` column
%                  writes the entity's participates in relation to it;
%                  'isPartOf': it writes the entity's isPartOf it (a
%                  recording epoch, [recording epochs are keyed by
%                  session], Jess Haley, 2026-12-27)
%     keyFirst     cellstr: columns moved to the front, after the control
%                  and local_identifier/session columns, in order (the key
%                  columns of a statement or relation)
%     file         true: add the `@file`, `@location` and `@format`
%                  control columns (a statement template; [a row attaches
%                  a file with an @file column], Jess Haley, 2026-12-21;
%                  `@location`: [a file row can leave the file in place],
%                  Jess Haley, 2026-12-27)
%     bodyFields   cell of did-schema field declarations (with file):
%                  one optional control column '@<name>' each, after
%                  `@format`, typed as declared: the attached file's body's
%                  descriptive fields (ndi.v2.writer.bodyFieldNames)
%     data         true: add the `@data` control column (a statement
%                  template whose value is an array, written as a
%                  sampled_body, with pyramid levels when asked:
%                  [pyramids are a data-body option], Jess Haley,
%                  2026-12-21); its type is `any`, the cell taken as given
%     fillValue    the did-schema declaration of sampled_body's
%                  `fill_value` (with data): add the optional `@fill_value`
%                  control column after `@data`, typed as declared, the
%                  fill value of the @data array's sampled_body
%                  (ndi.v2.writer.fillLiteral)
%
%   MAIN is a struct array, one record per column of the main sheet, in
%   order: control columns, then the key columns, then the other fields in
%   the chain's root-first order, then the edge columns. LISTS is a struct
%   array, one per list sheet: `name` (the field path), `parent` ('main' or
%   the outer list's name), `columns` (records; paths relative to the list
%   entry, after `@row` and `@index`). On the sheet of a list inside a list
%   entry (a fit coefficient's `statistics`, parent
%   `model_fit.coefficients`), `@row` is the number of a row of the outer
%   sheet, counted from 1 (writer spec section 9.3), and `@index` the
%   entry's position in that outer entry's list (ndi.v2.writer.plan).
%
%   A record (every field always present, so a record is the same shape in
%   any language):
%     path          the column name: a field path ('mass.tolerance.minus'),
%                   an edge column ('entity_id', 'entity', 'entity_session')
%                   or a control column ('@row', '@reason', '@file', ...)
%     role          'control' | 'key' | 'field' | 'edge' | 'edge_local' |
%                   'edge_session' | 'session' | 'epoch'
%     type          the declared type ('char', 'integer', 'ontology_term
%                   node', ...); a union's alternatives joined by '|'
%     required      true when the class requires it (for a term half, or an
%                   edge's three columns: one of them must be given)
%     allowed       struct array {node, name}: a closed binding list ([]
%                   when none)
%     documentation the class file's text
%     edge          the edge name an edge column gives ('' otherwise)
%     targets       cellstr: the classes the edge may point at
%     multiple      the edge repeats (more targets on its list sheet)
%     pinned        the edge pins its target's version (provenance edges)
%     derived_from  for an optional canonical column: what it is derived
%                   from when blank ('' otherwise)
%     term          for a term half: the term's path ('' otherwise)
%     union         for a union leaf: the union's path ('' otherwise)
%     alternatives  for a union leaf: the alternatives declaring it
%     minimum       a declared minimum ([] when none)
%
%   Builder's choices (spec sections 5.1, 9.1, 9.2, 9.3): the derived root
%   fields `id`, `document_creation_timestamp`, `version`,
%   `version_reason`, `version_by` and `retracted` are left out; a term is
%   two leaves, `.node` and `.name`; an edge's bare and `_session` columns
%   exist only when its targets include `entity`; a repeatable edge's first
%   target is in the main sheet and more go on a list sheet named by the
%   edge; a union's leaves are `<path>.<leaf>` for every leaf of every
%   alternative, a leaf two alternatives declare being one column; a list
%   of plain values has one column, `value`, except numbers in an entry of
%   a list inside the value cell (a statistics entry's `count`, one per
%   position of a series value): one column of type '<type> array', a JSON
%   array or a single number in one cell (ndi.v2.writer.parseCell).
%
%   A value cell that holds a list of entries (its declaration has
%   mustBeScalar false: a term assertion's several terms, a text
%   statement's several texts) and whose entry is flat (no list of its own,
%   no canonical number derived from a source) also has a VALUE LIST sheet,
%   named as the cell (`term`, `text`), one row per entry, its columns the
%   cell's main columns without the cell's prefix (`node`, `name`). A row
%   gives one entry in its main columns, or several on that sheet
%   (ndi.v2.writer.plan).
%
%   A SERIES leaf of the statement's own value cell (a number field its
%   class file declares `series: true`, the canonical field and
%   `source_numeric` of a quantity: did-schema did_v2_numeric_shape_plan.md
%   [one shape for measured numbers], section 8 answer 4, "a series is ONE
%   cell whose canonical field and `source_numeric` are arrays, with one
%   `source_unit`, one `approximate` and one `tolerance`") is a main column
%   of type '<type> series': one number, a JSON array of numbers, or a
%   numeric vector in the struct form, NaN kept in place for a missing
%   reading (ndi.v2.writer.parseCell), as did-schema
%   docs/plans/did_v2_writer_spec.md section 9.2 says ("A series is one cell
%   holding a JSON array in the canonical (or source_numeric) column, with
%   one unit"); its `source_unit`, `approximate` and `tolerance` stay one
%   per value. A nested reference to a value class (a time reference's
%   `start`, a dose's `mass`) holds one number and keeps its plain type.
%   Builder's choice: no list sheet for a series (the positions are one
%   cell, as a statistics entry's `count` beside it is), so the struct form
%   and the rows other code builds keep the value cell's main columns.
%
%   A quantity value cell's `aggregate` (a term: what the value is, mean,
%   median, maximum, ...) is two main columns, `<cell>.aggregate.node` and
%   `.name`, its closed list the class file's; its `statistics` (what is
%   reported alongside the value: standard deviation, sample size, ...) is
%   the list sheet `<cell>.statistics`, one row per entry ([a value carries
%   its statistics], Jess Haley, 2026-12-27). Both come from the class
%   files: a value kind that does not declare them (`time`, `count`) has
%   neither, and a row giving them is refused as an unknown column.
%
%   See also ndi.v2.writer.kindSpec, ndi.v2.writer.parseCell.

if nargin < 3 || isempty(opts)
    opts = struct();
end
opts = defaults(opts);

main = control({'@row', '@reason'});
if opts.file
    main = [main, control({'@file', '@location', '@format'})];
    main = [main, bodyControls(opts.bodyFields)];
end
if opts.data
    main = [main, control({'@data'})];
    if isfield(opts, 'fillValue') && isstruct(opts.fillValue) && ~isempty(opts.fillValue)
        main(end+1) = record('@fill_value', 'control', char(opts.fillValue.type), false, ...
            ['The @data array''s sampled_body''s `fill_value` (with @data only): ' ...
             textOf(opts.fillValue, 'documentation')]);
    end
end
lists = emptyLists();
keyCols = emptyRecords();
if opts.session
    placesBy = 'participates in relation to it.';
    if strcmp(opts.sessionPlacement, 'isPartOf')
        placesBy = 'isPartOf relation to it (an epoch is part of its session).';
    end
    keyCols(end+1) = record('session', 'session', 'char', true, ...
        ['The owning session''s local_identifier: the scope this entity''s ' ...
         'local_identifier is unique in (a lookup, not a stored field: T21). The row ' ...
         'also writes the entity''s ' placesBy]);
    if opts.epoch
        keyCols(end+1) = record('epoch', 'epoch', 'char', false, ...
            ['Optional: the local_identifier of a recording epoch of that session the ' ...
             'entity takes part in. The participates in relation then goes to the epoch ' ...
             '(the entity is in the session too: membership passes upward).']);
    end
end
[fieldCols, lists] = walk(asCell(fieldDefs), '', 'main', opts, lists, '');
% the key column of an entity comes first ([every entity row has a local
% identifier], Jess Haley, 2026-12-20)
isKey = strcmp({fieldCols.path}, 'local_identifier');
if any(isKey)
    k = fieldCols(isKey);
    k.role = 'key';
    k.required = true;
    keyCols = [k, keyCols];
    fieldCols = fieldCols(~isKey);
end
[edgeCols, lists] = edges(asCell(edgeDefs), lists, [{fieldCols.path}, ...
    cellfun(@(l) l, {lists.name}, 'UniformOutput', false)]);
rest = [fieldCols, edgeCols];
% the other key columns follow (a statement's entity, a relation's child and
% parent): OPTS.keyFirst, in that order
for k = 1:numel(opts.keyFirst)
    at = strcmp({rest.path}, opts.keyFirst{k});
    if any(at)
        keyCols = [keyCols, rest(at)]; %#ok<AGROW>
        rest = rest(~at);
    end
end
main = [main, keyCols, rest];
end

% ---------------------------------------------------------------------------

function opts = defaults(opts)
d = struct('fixed', {{}}, 'valueCell', '', 'valueFields', [], 'session', false, 'epoch', false, ...
    'file', false, 'data', false, 'bodyFields', {{}}, ...
    'keyFirst', {{}}, 'sessionPlacement', 'participation');
names = fieldnames(d);
for k = 1:numel(names)
    if ~isfield(opts, names{k}) || isempty(opts.(names{k}))
        opts.(names{k}) = d.(names{k});
    end
end
end

function [cols, lists] = walk(defs, prefix, sheet, opts, lists, listPath)
% the leaf columns of DEFS under PREFIX; lists found go to LISTS. LISTPATH
% is the full path of the list entry DEFS belong to ('' for the main sheet):
% a list inside a list entry is the sheet <LISTPATH>.<path>
cols = emptyRecords();
for k = 1:numel(defs)
    d = defs{k};
    name = char(d.name);
    path = joinPath(prefix, name);
    if isempty(prefix) && any(strcmp(name, derivedRoot()))
        continue;
    end
    if isempty(listPath) && any(strcmp(path, opts.fixed))
        continue;
    end
    full = joinPath(listPath, path);
    typ = d.type;
    req = flag(d, 'mustBeNonEmpty');
    scalar = ~isfield(d, 'mustBeScalar') || flag(d, 'mustBeScalar');
    doc = textOf(d, 'documentation');
    sub = subFields(d, opts);
    isValueCell = isempty(prefix) && strcmp(name, opts.valueCell);
    if iscell(typ) || (isstring(typ) && numel(typ) > 1)
        cols = [cols, unionCols(path, cellstr(typ), req, doc, opts)]; %#ok<AGROW>
        continue;
    end
    typ = char(typ);
    if strcmp(typ, 'ontology_term')
        cols = [cols, termCols(path, d, req, doc)]; %#ok<AGROW>
        if ~scalar && ~isValueCell
            % a list of terms (roles): its own sheet of term halves
            cols = cols(1:end-2);
            lists = addList(lists, full, sheet, termCols('', d, true, doc));
        elseif ~scalar
            % the value cell's terms: one on the main sheet, or several on
            % its value list sheet
            lists = addValueList(lists, full, sheet, cols(end-1:end), path);
        end
        continue;
    end
    if ~isempty(sub)
        if ~scalar && ~isValueCell
            [entry, lists] = walk(sub, '', full, opts, lists, full);
            lists = addList(lists, full, sheet, entry);
            continue;
        end
        [inner, lists] = walk(sub, path, sheet, opts, lists, listPath);
        if isValueCell
            inner = markCanonical(inner, path);
            if ~scalar
                lists = addValueList(lists, full, sheet, inner, path);
            end
        end
        cols = [cols, inner]; %#ok<AGROW>
        continue;
    end
    if ~scalar && ~strcmp(typ, 'matrix') && inValueCellList(listPath, opts) ...
            && any(strcmp(typ, {'integer', 'double', 'number'}))
        % numbers of an entry of a list inside the value cell (a statistics
        % entry's `count`, [a value carries its statistics], Jess Haley,
        % 2026-12-27): one per position of a series value, so one cell
        % holding a JSON array or a single number, as `numeric` beside it
        % (a matrix) is, not a list sheet inside a list sheet
        r = record(path, 'field', [typ ' array'], req, doc);
        r.minimum = minimumOf(d);
        cols(end+1) = r; %#ok<AGROW>
        continue;
    end
    if ~scalar && ~strcmp(typ, 'matrix')
        % a list of plain values (global_identifiers)
        lists = addList(lists, full, sheet, record('value', 'field', typ, true, doc));
        continue;
    end
    if flag(d, 'series') && isempty(listPath) ...
            && ~isempty(opts.valueCell) && strcmp(prefix, opts.valueCell) ...
            && any(strcmp(typ, {'integer', 'double', 'number'}))
        % a series leaf of the statement's own value cell: one number or
        % one per position (a nested reference keeps one number)
        typ = [typ ' series'];
    end
    r = record(path, 'field', typ, req, doc);
    r.minimum = minimumOf(d);
    cols(end+1) = r; %#ok<AGROW>
end
end

function tf = inValueCellList(listPath, opts)
% LISTPATH is the full path of a list entry inside the statement's own value
% cell (mass.statistics)
tf = ~isempty(listPath) && ~isempty(opts.valueCell) ...
    && strncmp(listPath, [opts.valueCell '.'], numel(opts.valueCell) + 1);
end

function cols = termCols(path, d, req, doc)
allowed = [];
if isfield(d, 'constraints') && isstruct(d.constraints) && isfield(d.constraints, 'binding') ...
        && isstruct(d.constraints.binding) && isfield(d.constraints.binding, 'values')
    v = d.constraints.binding.values;
    if iscell(v)
        v = [v{:}];
    end
    if isstruct(v) && isfield(v, 'node')
        allowed = v;
    end
end
cols = [record(joinPath(path, 'node'), 'field', 'ontology_term node', req, doc), ...
        record(joinPath(path, 'name'), 'field', 'ontology_term name', req, doc)];
for k = 1:2
    cols(k).allowed = allowed;
    cols(k).term = path;
end
end

function cols = unionCols(path, alts, req, doc, opts)
cols = emptyRecords();
for a = 1:numel(alts)
    sub = {};
    if isa(opts.valueFields, 'function_handle')
        sub = asCell(opts.valueFields(alts{a}));
    end
    sub = cellfun(@(x) markDatetime(x, alts{a}), sub, 'UniformOutput', false);
    [leaves, ~] = walk(sub, path, 'main', opts, emptyLists(), '');
    for k = 1:numel(leaves)
        at = find(strcmp({cols.path}, leaves(k).path), 1);
        if isempty(at)
            leaves(k).union = path;
            leaves(k).alternatives = alts(a);
            leaves(k).required = req;
            leaves(k).type = [leaves(k).type];
            leaves(k).documentation = doc;
            cols(end+1) = leaves(k); %#ok<AGROW>
        else
            cols(at).alternatives{end+1} = alts{a};
        end
    end
end
end

function d = markDatetime(d, alt)
% the text leaf of a datetime cell is ISO 8601 at the precision written
if strcmp(alt, 'datetime') && strcmp(char(d.name), 'datetime')
    d.type = 'iso8601';
end
end

function cols = markCanonical(cols, cellPath)
% a value cell's canonical number may be derived from source_numeric and
% source_unit (spec section 9.1): it is an optional column after the source
cellPrefix = [cellPath '.'];
hasSource = any(strcmp({cols.path}, [cellPrefix 'source_numeric']));
if ~hasSource
    return;
end
canon = [];
for k = 1:numel(cols)
    leaf = cols(k).path(numel(cellPrefix)+1:end);
    if any(strcmp(cols(k).type, {'double', 'number', 'double series', 'number series'})) && ~any(leaf == '.') ...
            && ~any(strcmp(leaf, {'source_numeric'}))
        cols(k).derived_from = [cellPrefix 'source_numeric * ' cellPrefix 'source_unit'];
        cols(k).required = false;
        canon(end+1) = k; %#ok<AGROW>
    end
end
if isempty(canon)
    return;
end
rest = setdiff(1:numel(cols), canon, 'stable');
src = find(cellfun(@(p) strncmp(p, [cellPrefix 'source_'], numel(cellPrefix) + 7), {cols(rest).path}), 1, 'last');
if isempty(src)
    return;
end
cols = cols([rest(1:src), canon, rest(src+1:end)]);
end

function [cols, lists] = edges(defs, lists, fieldPaths)
% FIELDPATHS: the field columns and list sheets, so a bare edge column never
% takes a name a structure field's path starts with
cols = emptyRecords();
for k = 1:numel(defs)
    e = defs{k};
    name = char(e.name);
    base = regexprep(name, '_id$', '');
    targets = strtrim(strsplit(textOf(e, 'must_refer_to_document_class'), ','));
    targets = targets(~cellfun(@isempty, targets));
    req = flag(e, 'mustBeNonEmpty');
    multi = flag(e, 'multiple');
    pinned = strcmp(textOf(e, 'version_link'), 'pinned');
    doc = textOf(e, 'documentation');
    mine = record(name, 'edge', 'did_uid', req, doc);
    if any(strcmp(targets, 'entity')) && ~strcmp(base, name)
        bare = base;
        if any(strcmp(fieldPaths, base)) || any(strncmp(fieldPaths, [base '.'], numel(base) + 1))
            bare = [base '_local'];
        end
        mine(end+1) = record(bare, 'edge_local', 'char', req, doc); %#ok<AGROW>
        mine(end+1) = record([base '_session'], 'edge_session', 'char', false, doc); %#ok<AGROW>
    end
    for m = 1:numel(mine)
        mine(m).edge = name;
        mine(m).targets = targets;
        mine(m).multiple = multi;
        mine(m).pinned = pinned;
    end
    cols = [cols, mine]; %#ok<AGROW>
    if multi
        lists = addList(lists, name, 'main', mine);
    end
end
end

function sub = subFields(d, opts)
sub = {};
if isfield(d, 'fields') && ~isempty(d.fields)
    sub = asCell(d.fields);
    return;
end
t = d.type;
if (ischar(t) || (isstring(t) && isscalar(t))) && isa(opts.valueFields, 'function_handle') ...
        && ~any(strcmp(char(t), leafTypes()))
    sub = asCell(opts.valueFields(char(t)));
    sub = cellfun(@(x) markDatetime(x, char(t)), sub, 'UniformOutput', false);
end
end

function lists = addValueList(lists, name, parent, cols, cellPath)
% the value list sheet of a value cell that holds a list of entries (a term
% assertion's several terms, a text statement's several texts): the sheet
% NAME (the cell's own name), one row per entry, its columns the cell's
% main columns with the cell's prefix dropped. Only for a cell whose entry
% is flat: one with a list of its own (a quantity's `statistics`, a logical
% value's `logical`) or a canonical number derived from its source keeps its
% one entry per row
prefix = [cellPath '.'];
if any(strncmp({lists.name}, [name '.'], numel(name) + 1)) ...
        || any(~cellfun(@isempty, {cols.derived_from})) || isempty(cols)
    return;
end
for k = 1:numel(cols)
    cols(k).path = stripPrefix(cols(k).path, prefix);
    cols(k).term = stripPrefix(cols(k).term, prefix);
end
lists = addList(lists, name, parent, cols);
end

function p = stripPrefix(p, prefix)
if strncmp(p, prefix, numel(prefix))
    p = p(numel(prefix)+1:end);
elseif strcmp(p, prefix(1:end-1))
    p = '';
end
end

function lists = addList(lists, name, parent, cols)
lists(end+1) = struct('name', name, 'parent', parent, ...
    'columns', [control({'@row', '@index'}), cols]);
end

function c = control(names)
c = emptyRecords();
docs = struct('row', 'A label for the row (default: its row number); list sheets point at it.', ...
    'reason', 'The reason for this row''s new version or retraction (default: the call''s Reason).', ...
    'index', 'The entry''s position in its list, 1-based (default: sheet order within its @row).', ...
    'file', ['A file to attach: the row''s statement gets an opaque_body it owns, and its value is that ' ...
             'body, so the value columns stay blank ([a row attaches a file with an @file column]). ' ...
             'The file must exist; it is copied into the database.'], ...
    'location', ['A file to attach BY LOCATION: as @file, but the file is not copied into the ' ...
             'database; the body records its path and is read from there ([a file row can ' ...
             'leave the file in place]). For a raw recording that stays where the lab keeps ' ...
             'it. The file must exist; a relative path is taken from the current folder. ' ...
             'A row gives at most one of @file, @location and @data, except that @location ' ...
             'goes with @data given as files (ndi.v2.writer.sampledData ''Files''): a recording ' ...
             'keeps its source files by location and holds its ingested channel groups.'], ...
    'format', 'The attached file''s format: a registered term, its node or name (EDAM:format_3591 or TIFF); opaque_body requires one.', ...
    'data', ['The value as an array (ndi.v2.writer.sampledData: values, dimensions, covariates, ' ...
             'pyramid): the row''s statement gets a sampled_body it owns holding it, and one ' ...
             'redundant sampled_body per pyramid level, so the value columns stay blank ' ...
             '([an @file column writes an opaque body], [pyramids are a data-body option]). ' ...
             'Or bodies given as files, written before the call (sampledData ''Files''), ' ...
             'several in a cell array.']);
for k = 1:numel(names)
    typ = 'char';
    if strcmp(names{k}, '@data')
        typ = 'any';   % a struct (ndi.v2.writer.sampledData), taken as given
    end
    c(end+1) = record(names{k}, 'control', typ, false, docs.(names{k}(2:end))); %#ok<AGROW>
end
end

function c = bodyControls(defs)
% one optional control column per declared body field: '@<name>', parsed by
% the field's declared type, written onto the attached file's body
c = emptyRecords();
defs = asCell(defs);
for k = 1:numel(defs)
    d = defs{k};
    c(end+1) = record(['@' char(d.name)], 'control', char(d.type), false, ...
        ['The attached file''s body''s `' char(d.name) '` (with @file or @location): ' ...
         textOf(d, 'documentation')]); %#ok<AGROW>
end
end

function r = record(path, role, typ, req, doc)
r = struct('path', path, 'role', role, 'type', typ, 'required', logical(req), ...
    'allowed', [], 'documentation', doc, 'edge', '', 'targets', {{}}, ...
    'multiple', false, 'pinned', false, 'derived_from', '', 'term', '', ...
    'union', '', 'alternatives', {{}}, 'minimum', []);
end

function r = emptyRecords()
r = record('', '', '', false, '');
r = r([]);
end

function l = emptyLists()
l = struct('name', {}, 'parent', {}, 'columns', {});
end

function names = derivedRoot()
names = {'id', 'document_creation_timestamp', 'version', 'version_reason', ...
    'version_by', 'retracted'};
end

function t = leafTypes()
t = {'char', 'string', 'integer', 'double', 'number', 'number_or_text', 'boolean', ...
    'timestamp', 'matrix', 'did_uid', 'ontology_term', 'structure', 'iso8601'};
end

function m = minimumOf(d)
m = [];
if isfield(d, 'constraints') && isstruct(d.constraints) && isfield(d.constraints, 'minimum')
    m = double(d.constraints.minimum);
end
end

function tf = flag(s, name)
tf = isfield(s, name) && ~isempty(s.(name)) && logical(s.(name)(1));
end

function t = textOf(s, name)
t = '';
if isfield(s, name) && ~isempty(s.(name)) && (ischar(s.(name)) || isstring(s.(name)))
    t = char(s.(name));
end
end

function p = joinPath(prefix, name)
if isempty(prefix)
    p = name;
elseif isempty(name)
    p = prefix;
else
    p = [prefix '.' name];
end
end

function c = asCell(x)
if isempty(x)
    c = {};
elseif iscell(x)
    c = reshape(x, 1, []);
else
    c = num2cell(reshape(x, 1, []));
end
end
