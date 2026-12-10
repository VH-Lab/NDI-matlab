function entries = map()
%MAP The one declaration of how a V_eta document says what a v1 document said.
%
%   ENTRIES = ndi.vintage.map() returns a struct array, one entry per NDI
%   OBJECT CONCEPT whose document class V_eta renamed. Everything else in
%   this package reads it. It is the only declaration of the v1 object
%   classes' V_eta names, but not the only place NDI names V_eta classes or
%   edges: ndi.v2.vetaAliases (the 2026-10-08 renames), ndi.v2.entityTypesFor
%   (the classes merged into `entity`) and ndi.v2.relationPasses (the relation
%   rules, from the binding registry) carry their own.
%
%   WHY A MAP AND NOT A REWRITE
%   ---------------------------
%   NDI's object layer identifies its documents by v1 class name
%   (`ndi.query('','isa','daqsystem')`), constructs them from a field named
%   after that class (`ndi_daqsystem_class`), and reads their edges by v1
%   edge name (`daqreader_id`). V_eta renamed all three. So after migration
%   every one of those lookups matched nothing and returned `{}` -- no
%   error, just an empty session.
%
%   The fix is NOT to port the object layer off v1, and that distinction is
%   the whole design. NDI still WRITES v1: `ndi.session.dir` on a fresh
%   directory creates a legacy database (see
%   ndi.database.fun.databasehierarchyinit -- only the first entry can
%   create one, and it is `didsqlite`). An object layer that spoke only
%   V_eta could not read a session NDI had just made. So the object layer
%   is defined over BOTH vintages, from one declaration, and a document
%   answers for itself which one it is.
%
%   ENTRY FIELDS
%   ------------
%     concept        the v1 class name, and the key callers use
%     v1_class       the class a v1 document declares
%     eta_class      the class a V_eta document declares: a char, or a
%                    cellstr when V_eta renamed the class more than once
%                    (CURRENT name first, then older ones still found in
%                    documents written before the rename)
%     object_field   v1: the block field holding the MATLAB class to
%                    construct (the "object-reconstruction key")
%     object_edge    V_eta: the edge to a `software` entity whose `name`
%                    holds that same MATLAB class name. The migrators fold
%                    the class string into an entity -- see
%                    DID-matlab +migrators_j/private/jSoftware.m, called
%                    with the implementation class as NAME.
%     edges          N-by-2 cell, {v1_edge, eta_edge}. Base names: a
%                    numbered family (`daqmetadatareader_id_1`, ...) is
%                    stored by its base and expanded by ndi.vintage.edge_n.
%     fields         N-by-2 cell, {v1_field, eta_field}, within the
%                    document's own block.
%
%   ONE V_eta NAME OR SEVERAL. An eta_edge or eta_field may be a cellstr of
%   candidates, current name first. V_eta kept changing after documents
%   were written: did-schema's #73 review renamed `data_file_pattern` and
%   `metadata_file_pattern` to `file_pattern` / `file_regex`,
%   `acquisition_metadata_reader` to `epoch_parameter_reader`, and (T15)
%   numbered edge families such as `clock_alignment_configuration_#` to one
%   repeated name `clock_alignment_configuration_id`. The DID-matlab
%   migrators still emit the older names, while documents built with
%   did2.build carry the current ones, so both are live. Readers take the
%   first candidate the document actually carries.
%
%   WHAT IS ABSENT, AND A CORRECTION TO WHY
%   ---------------------------------------
%   THIS SECTION USED TO SAY `element` "is NOT here, and cannot be added by
%   writing a row", on the reasoning that V_eta DECOMPOSES it. That was the
%   wrong axis and the paragraph is replaced rather than softened, because
%   as written it forbids the row that is now four entries below it.
%
%   Cardinality was never the test. `element` -> 5 documents and
%   `daqsystem` -> 2 documents are the SAME SHAPE: a root document carrying
%   the preserved v1 `base.id`, plus satellites. The element migrator
%   preserves that id exactly as the others do ("becomes a `subject` with
%   its id PRESERVED"). What actually distinguishes `element` is that its
%   root class is SHARED -- `acquisition_system` is a class NDI uses for
%   nothing else, while `subject` is also every real specimen -- which is
%   what `isa_bridges` exists to express.
%
%   `pyraview` IS still absent, and for a reason that is not cardinality
%   either: it is not an NDI object type at all. Of the 91 NDI templates
%   only 8 declare an `ndi_*_class` field and pyraview is not among them.
%   Its documents are DATA, reached through an element, so there is no
%   object to reconstruct and nothing for a row to say.
%
%   Whether `ndi.element` should keep existing at all remains a modelling
%   question for the team -- but it is a question about NDI's API, not a
%   blocker to reading the documents, and this map no longer pretends
%   otherwise.
%
%   A CORRECTION KEPT IN PLACE, because the mistake is instructive. This
%   note used to say `daqreader` "needs nothing -- V_eta keeps the class
%   name AND keeps `ndi_daqreader_class` as a field". Both halves are true
%   about the SCHEMA SET and neither is true about a MIGRATED DOCUMENT:
%   `schemas/V_eta/stable/daqreader.json` is the v1 TOMBSTONE, and what the
%   migrator emits is `acquisition_reader`
%   (+migrators_j/daqreader.m:159, "did_v1 daqreader folds to an
%   `acquisition_reader` + a `software` entity"). Reasoning from "the name
%   still exists in V_eta" instead of "what does the migrator emit" cost a
%   CI run, and it failed four levels deep -- after the acquisition_system
%   was found, its class resolved and its reader_id followed -- because
%   every earlier step was right.
%
%   `session` and `subject` are absent because V_eta renames neither class.
%
%   See also: ndi.vintage.isaQuery, ndi.vintage.objectClass,
%             ndi.vintage.edge, ndi.vintage.edge_n, ndi.vintage.field,
%             ndi.database.fun.ndi_document2ndi_object.

persistent cached
if ~isempty(cached)
    entries = cached;
    return;
end

% BUILT BY FIELD ASSIGNMENT, NOT BY struct(). `struct('fields', {cell(0,2)})`
% does NOT make a scalar struct with an empty cell in it -- struct() unwraps a
% cell argument and produces a struct ARRAY of that cell's size, so an empty
% cell yields a 0x2 EMPTY struct array and the entry silently disappears.
% Assigning field by field has no such rule.
e = struct('concept', {}, 'v1_class', {}, 'eta_class', {}, ...
    'object_field', {}, 'object_edge', {}, 'object_assertion', {}, ...
    'isa_bridges', {}, 'edges', {}, 'fields', {});
k = 0;

% ---- daqsystem -> acquisition_configuration --------------------------
% (`acquisition_system` until Jess Haley's decision of 2026-11-19
% [acquisition configuration renamed], did-schema
% docs/plans/did_v2_standing_wiring_plan.md: the class is how a device's
% recordings are read. Documents written before the rename still carry the
% old name, so both are listed, current name first.)
% Edge names from schemas/V_eta/stable/acquisition_system.json (did-schema
% 152157d; acquisition_system <- base, not entity)
%   deps = software_id, reader_id (required), epoch_file_pattern_id
%          (required; Jess Haley 2026-10-22 [required acquisition edges]),
%          epoch_parameter_reader_id (one repeated name, T15; the numbered
%          `acquisition_metadata_reader_#` family before #73), device_id
% and from +migrators_j/daqsystem.m's own "THE EDGE MAPPING" table.
% NOTE the two software edges are NOT interchangeable, and the migrator
% says which is which: `software_id` is "the rig's OWN implementation --
% what this document IS"; `reader_id` is "a DIFFERENT component's
% identity, from v1 daqreader_id". Taking `reader_id` as the object key
% would construct the reader's class instead of the system's.
k = k + 1;
e(k).concept      = 'daqsystem';
e(k).v1_class     = 'daqsystem';
e(k).eta_class    = {'acquisition_configuration', 'acquisition_system'};
e(k).object_field = 'ndi_daqsystem_class';
e(k).object_edge  = 'software_id';
e(k).object_assertion = '';
e(k).isa_bridges  = true;
e(k).edges        = {'daqreader_id',         'reader_id'; ...
                     'filenavigator_id',     'epoch_file_pattern_id'; ...
                     'daqmetadatareader_id', {'epoch_parameter_reader_id', ...
                                              'acquisition_metadata_reader'}};
e(k).fields       = cell(0,2);

% ---- filenavigator -> epoch_file_pattern -----------------------------
% Field mapping quoted from +migrators_j/filenavigator.m:34-36.
k = k + 1;
e(k).concept      = 'filenavigator';
e(k).v1_class     = 'filenavigator';
e(k).eta_class    = 'epoch_file_pattern';
e(k).object_field = 'ndi_filenavigator_class';
e(k).object_edge  = 'software_id';
e(k).object_assertion = '';
e(k).isa_bridges  = true;
e(k).edges        = cell(0,2);
% The last candidate of each row is the field's name on a flat schema
% (did-schema [field renames for consistency], Jess Haley, 2026-12-01;
% ndi.v2.fieldName).
e(k).fields       = {'fileparameters',               {'file_pattern', 'data_file_pattern', 'file_patterns'}; ...
                     'epochprobemap_fileparameters', {'epoch_map_pattern', 'probe_map_patterns'}; ...
                     'epochprobemap_class',          {'epoch_map_format', 'probe_map_format'}};

% ---- daqmetadatareader -> epoch_parameter_reader ---------------------
% (`acquisition_metadata_reader` until did-schema #73's review; documents
% written before it still carry that name, so both are listed)
k = k + 1;
e(k).concept      = 'daqmetadatareader';
e(k).v1_class     = 'daqmetadatareader';
e(k).eta_class    = {'epoch_parameter_reader', 'acquisition_metadata_reader'};
e(k).object_field = 'ndi_daqmetadatareader_class';
e(k).object_edge  = 'software_id';
e(k).object_assertion = '';
e(k).isa_bridges  = true;
e(k).edges        = cell(0,2);
% `file_patterns` is the field on a flat schema (did-schema [field renames
% for consistency], Jess Haley, 2026-12-01): a ONE-ENTRY LIST where
% `file_regex` was text, so the reader (ndi.daq.metadatareader) unwraps it.
e(k).fields       = {'tab_separated_file_parameter', {'file_regex', 'metadata_file_pattern', 'file_patterns'}};

% ---- daqreader -> acquisition_reader ---------------------------------
% `daqreader_ndr` folds into this too (the reader subtype was encoded in
% the class name and is already discriminated by the class string).
% v1 `daqreader.reader_string` keeps its name on acquisition_reader, so
% there is no field row -- only the object key moves, from the field to
% the software entity.
k = k + 1;
e(k).concept      = 'daqreader';
e(k).v1_class     = 'daqreader';
e(k).eta_class    = 'acquisition_reader';
e(k).object_field = 'ndi_daqreader_class';
e(k).object_edge  = 'software_id';
e(k).object_assertion = '';
e(k).isa_bridges  = true;
e(k).edges        = cell(0,2);
% BOTH v1 READER CLASSES LAND HERE, so both their field spellings are
% listed on this one row. `daqreader.reader_string` keeps its name;
% `daqreader_ndr.ndr_reader_string` becomes `reader_string` too
% (+migrators_j/daqreader_ndr.m: "ndr_reader_string ->
% daqreader.reader_string"). A v1 `daqreader_ndr` document matches no
% entry at all -- it is not any row's v1_class -- so ndi.vintage.field
% falls through to reading the block named after its own class, which is
% exactly the untouched v1 behaviour.
e(k).fields       = {'ndr_reader_string', 'reader_string'};

% ---- syncgraph -> clock_alignment_policy -----------------------------
k = k + 1;
e(k).concept      = 'syncgraph';
e(k).v1_class     = 'syncgraph';
e(k).eta_class    = 'clock_alignment_policy';
e(k).object_field = 'ndi_syncgraph_class';
e(k).object_edge  = 'software_id';
e(k).object_assertion = '';
e(k).isa_bridges  = true;
e(k).edges        = {'syncrule_id', {'clock_alignment_configuration_id', ...
                                    'clock_alignment_configuration'}};
e(k).fields       = cell(0,2);

% ---- syncrule -> clock_alignment_configuration -----------------------
% `parameters` is NOT a field rename: V_eta exploded the bag into typed
% fields and links the device pair as `input_id` / `output_id` (Decided by
% Jess Haley, 2026-11-10 [sync configuration edges are input and output];
% before did-schema renames them, `from_acquisition_system_id` /
% `to_acquisition_system_id`; earlier still, two `acquisition_channels`
% documents). ndi.vintage.syncruleParameters does that reassembly, reading
% both shapes; there is no one-to-one row to put here.
k = k + 1;
e(k).concept      = 'syncrule';
e(k).v1_class     = 'syncrule';
e(k).eta_class    = 'clock_alignment_configuration';
e(k).object_field = 'ndi_syncrule_class';
e(k).object_edge  = 'software_id';
e(k).object_assertion = '';
e(k).isa_bridges  = true;
e(k).edges        = {'acquisition_channels', {'acquisition_channels_id', ...
                                             'acquisition_channels'}};
e(k).fields       = cell(0,2);

% ---- element -> subject (+ satellites) -------------------------------
% THE ONE ENTRY WHOSE `isa_bridges` IS FALSE, and the reason is the whole
% difference between this row and the six above. Those six renamed a class
% to a class NDI uses for nothing else, so `isa acquisition_system` finds
% daq systems and only daq systems. `element` became `subject` -- and NOT
% every subject was an element. In PRED, migrating 2 elements plus 1
% animal yields THREE subject documents, so bridging `isa element` onto
% `isa subject` would return the animal as a probe.
%
% What separates them is an inbound `term_assertion` carrying
% `ndi.vintage.elementLabel('class')`. That is a second document, and a
% did.query evaluates against one document at a time, so this cannot be
% expressed as an `isa` query at all -- ndi.vintage.elementSubjectDocs
% does it in two steps instead. `isa_bridges = false` is what stops
% isaQuery from trying.
%
% The row still earns its place: ndi.vintage.objectClass uses
% `object_assertion` to recover the MATLAB class from that same
% assertion, so `ndi_document2ndi_object` works on a migrated element the
% way it works on everything else.
k = k + 1;
e(k).concept      = 'element';
e(k).v1_class     = 'element';
e(k).eta_class    = 'subject';
e(k).object_field = 'ndi_element_class';
e(k).object_edge  = '';
% (the old name; ndi.vintage.objectClass matches the node EMPTY:0000401
% "software class" first, ndi.vintage.elementClassQuery, [variable terms
% batch 1], Decided by Jess Haley, 2026-11-19)
e(k).object_assertion = 'ndi element class';   % ndi.vintage.elementLabel('class')
e(k).isa_bridges  = false;
e(k).edges        = cell(0,2);
e(k).fields       = cell(0,2);

% ---- element_epoch -> acquisition_epoch ------------------------------
% SINCE 2026-10-22 (Decided by Jess Haley [epoch dissolution before merge])
% a migrated element_epoch normally DISSOLVES into a per-epoch observation of
% its element (read by ndi.vintage.epochSeriesOf), and `acquisition_epoch`
% survives only for an element type with no decided row (JH's position /
% distance; did2.convert.resolveEpochProbemap counts them). This row serves
% those survivors, and a session migrated before the dissolution.
% NOT AN NDI OBJECT TYPE, and it earns a row anyway. Every other entry
% here exists so `ndi_document2ndi_object` can reconstruct something;
% this one exists because TWO READ SITES index the block by its v1 name
% and a THIRD searches for it by `isa`:
%
%     element.m  loadaddedepochs   the added-epoch table of every
%                                  DERIVED element
%     +element/timeseries.m:57     the `isa` query that finds the epoch
%                                  document whose .vhsb readtimeseries
%                                  then opens
%
% So `object_field` / `object_edge` / `object_assertion` are all empty --
% there is no MATLAB class encoded on the document, the same reason
% `pyraview` is absent (the note above). What the row provides is the
% class rename, which is all those three sites need.
%
% `isa_bridges` IS true, and the `element` row above is the reason to
% check rather than assume: bridging is unsafe only when the V_eta class
% is SHARED with something else. `acquisition_epoch` is not -- it is the
% migrator's target for `element_epoch` and for nothing else
% (+migrators_j/element_epoch.m renames the class and its block, one to
% one), so `isa element_epoch OR isa acquisition_epoch` cannot widen onto
% a document that was never an element_epoch.
%
% NO `fields` ROW, AND THE ABSENCE IS THE POINT. v1 carries two parallel
% fields, `epoch_clock` (a comma-separated char) and `t0_t1` (2-by-N,
% columns = clocks); V_eta carries ONE `clocks` array-of-records. That is
% a SHAPE change, not a rename, so it cannot be expressed as a
% {v1_field, eta_field} pair and `ndi.vintage.field` must not be asked
% for it -- exactly the `filenavigator.fileparameters` case that
% field.m's header already carves out. `ndi.vintage.addedEpoch` is the
% one function that knows all three shapes.
k = k + 1;
e(k).concept      = 'element_epoch';
e(k).v1_class     = 'element_epoch';
e(k).eta_class    = 'acquisition_epoch';
e(k).object_field = '';
e(k).object_edge  = '';
e(k).object_assertion = '';
e(k).isa_bridges  = true;
e(k).edges        = cell(0,2);   % `element_id` keeps its name on both
e(k).fields       = cell(0,2);   % see above -- a shape change, not a rename

% ---- epochfiles_ingested -> ingestion_manifest ------------------------
% did-schema #88, Decided by Jess Haley, 2026-10-22 [ingested epochs found]
% (V_eta_epoch_plan.md, "B1a"): the classic navigator's
% `isa epochfiles_ingested & depends_on filenavigator_id` query must find a
% migrated `ingestion_manifest`, which points at the SAME id by
% `epoch_file_pattern_id` (the navigator's epoch_file_pattern keeps its v1
% id). ndi.vintage.ingestedQuery builds that query from this row.
% NOT AN NDI OBJECT TYPE (no object_field): the row is the class rename,
% the edge rename, and `files`, which keeps its name. The epoch id and the
% probe map are SHAPE changes, not renames -- the id moved to the `epoch`
% entity the `epoch_id` edge names, and the probe map was decomposed into
% statements -- so they are read by ndi.vintage.ingestedEpochs, not by
% ndi.vintage.field.
k = k + 1;
e(k).concept      = 'epochfiles_ingested';
e(k).v1_class     = 'epochfiles_ingested';
e(k).eta_class    = 'ingestion_manifest';
e(k).object_field = '';
e(k).object_edge  = '';
e(k).object_assertion = '';
e(k).isa_bridges  = true;   % ingestion_manifest is the target of nothing else
e(k).edges        = {'filenavigator_id', 'epoch_file_pattern_id'};
e(k).fields       = {'files', 'files'};

cached = e;
entries = e;
end
