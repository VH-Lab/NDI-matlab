function [report, writes] = plan(parts, ctx, opts)
%PLAN What a v2 write call would do, row by row: the preview, and what a commit writes.
%
%   [REPORT, WRITES] = ndi.v2.writer.plan(PARTS, CTX, OPTS) runs the stages
%   of did-schema docs/plans/did_v2_writer_spec.md section 7.1 (parse,
%   terms, edges, derive, build, key, plan) over every row of every part
%   and returns the report of section 7.2 and the documents a commit would
%   write. It writes nothing. ndi.v2.writer.run commits WRITES with one
%   database transaction when REPORT has no refusal.
%
%   It builds Jess Haley's [v2 writer design] (2026-12-18), with [documents
%   are versioned] and [alternatives are ranked relations] (2026-12-18) and
%   the writer answers of 2026-12-20/21 (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): [every entity row has a
%   local identifier], [a statement key includes its conditions and value
%   links], [a retraction lists its dependents], [a row attaches a file
%   with an @file column], [dataset-level entities are keyed by dataset],
%   [order is never part of a relation key]; and of 2026-12-22: [a product
%   is dataset-level], [retracting a statement retracts the bodies it owns],
%   [an @file column writes an opaque body] (a statement row's `@data`
%   array writes a sampled_body, with pyramid levels when its `pyramid`
%   asks: [pyramids are a data-body option], 2026-12-21, and the pyramid
%   decisions of 2026-12-22 and 2026-12-26), [time places statements,
%   participation places entities] (placement, writer spec Q1/Q5: a
%   session-keyed entity row writes `participates in` to its session or its
%   `epoch`; a group is placed through the memberships the call writes);
%   and of 2026-12-26: [retracting an entity retracts the relations that
%   place it] (its `participates in` a session or epoch and its `member of`
%   a group are retracted with it, listed first, VH-Lab/NDI-matlab#1451);
%   and of 2026-12-27: [recording epochs are keyed by session] (an epoch is
%   keyed by its session + local_identifier, and its `session` column
%   writes its isPartOf that session) and [a calculation key includes its
%   inputs and parameters] (a calculation's key adds its `input_id` targets
%   and its method's parameters; keyOf) and [calculation inputs are
%   ordered] (those targets in the order given, not sorted), and [a
%   calculation's time is its data's extent] (a calculation row that gives
%   no time takes its inputs' time, or is framed by the epochs its inputs
%   come from: calculationTime).
%
%   It is plain code: no database, schema cache, table or MATLAB object is
%   touched here. Everything outside comes through CTX, so the same stages
%   port to Python and the tests run on a fake CTX.
%
%   PARTS is a struct array, one per input table: `label` ('entities',
%   'statements', 'relations', ...), `spec` (ndi.v2.writer.kindSpec) and
%   `sheets` (ndi.v2.writer.readInput). Entity parts are keyed first, so a
%   statement or relation row may point at an entity another row of the
%   same call creates; then time_reference rows, so a statement or relation
%   row may name a time of the same call by its id; then method and
%   coordinate_system rows (a statement's method_id and
%   coordinate_system_id), then standalone value rows (a statement's or
%   relation's value_id, a covariate's key_id), then the other rows, and
%   clock_alignment rows
%   last (their times and their device alignment, a directed relation, may
%   be rows of the same call) ([the writer's further kinds], Jess Haley,
%   2026-12-27; VH-Lab/NDI-matlab#1506). Among the other rows, a row that
%   names by id a document a later row of the call writes (a p-value's
%   calculation naming the statements it compares: [a value carries its
%   statistics], VH-Lab/NDI-matlab#1500) is planned after that row,
%   whatever the part order; every other row keeps its place.
%
%   CTX is a struct of function handles and values (ndi.v2.writer.context
%   makes it from a dataset or session):
%     scopeId                 the dataset's (or a lone session's) id: the
%                             scope of dataset-keyed entities
%     findLocal(LOCAL, SID)   stored entities whose local_identifier is
%                             LOCAL: with SID '' those of a dataset-keyed
%                             type, else the members of session SID; a
%                             struct array `id`, retracted ones included
%     get(ID)                 the stored body (a struct), retracted ones
%                             included; [] when there is none
%     currentVersion(ID)      its version
%     candidates(KIND, ID)    stored bodies that may share a key: KIND
%                             'statement' (those whose entity_id is ID),
%                             'relation' (those whose child_id is ID) or
%                             'time_reference' (those framed by ID),
%                             'frameless_time' (the time_references with
%                             a start or end datetime of ID),
%                             'undirected_relation' (those with ID among
%                             their relatum_id), 'coordinate_system'
%                             (those whose referent_id is ID),
%                             'clock_alignment' (those whose input_id is
%                             ID), 'method' (the method documents named
%                             ID, every method document for ID '') or
%                             'value' (the standalone values of value kind
%                             ID: documents of that class itself),
%                             retracted ones included
%     entitiesOf(NODE, SID)   stored entities of type NODE (bodies), with
%                             SID '' in the dataset, else in session SID,
%                             retracted ones included (optional: without
%                             it an entity part's stored_not_in_input is
%                             not measured)
%     dependents(ID)          ids of current, not retracted documents with
%                             an edge to ID
%     terms(T)                [OK, TERM, WHY]: is T ({node, name}) in the
%                             term registry; TERM with both halves filled
%     stagedTerms()           the database's staged-term list: a struct
%                             array with at least `label`, `definition`
%                             (optional; none when absent)
%     similar(LABEL)          registered terms like LABEL, best first
%                             (ndi.v2.writer.similarTerms; optional)
%     ontologyLookup(ONT, LABEL)  a term in the ontology ONT with that label
%                             (optional): `state` ('found', 'not found',
%                             'several found', 'unavailable'), `node`,
%                             `name`, `message`
%     binding(V), boundVariables(KIND), stagedBindings()  registered and
%                             staged bindings (ndi.v2.writer.stagedBindings;
%                             optional)
%     toCanonical(V, U, KIND) [VALUE, UNIT, CONVERSION]: V in the unit U
%                             converted to the canonical column of value
%                             kind KIND, as did2.convert.toCanonical with
%                             'OnRefusal', 'empty' (CONVERSION.field,
%                             .factor, .offset, .reason, .identifier); the
%                             writer refuses what it refuses, and a
%                             statistic in a unit with an offset
%     build(SPEC, FIELDS, EDGES, ID, TS, BODY, STAGED)  [DOC, CODE, MSG]:
%                             the built, validated document (BODY: the @file
%                             body's options, [] for a row's own document;
%                             STAGED: what the build accepts as staged, a
%                             did2.schema.stagedScope struct: `labels`,
%                             accepted as {node: "", name: <label>}, and
%                             `bindings`, the source units staged bindings
%                             add)
%     placing                 cellstr: relation nodes whose row places the
%                             child in its parent's sessions
%     participation           the `participates in` relation spec
%                             (ndi.v2.writer.kindSpec) a session-keyed
%                             entity row writes; absent or [] writes none
%     sessionsOf(ID)          the sessions the store places ID in (optional)
%     groupTypes, membership  Group's node(s) and `member of`'s node
%     epochType, epochPlacing the recording epoch node, and the relations
%                             (isPartOf) that put an epoch in a session
%     epochPlacement          the isPartOf relation spec
%                             (ndi.v2.writer.kindSpec) an epoch row's
%                             `session` column writes ([recording epochs
%                             are keyed by session]); absent or [] writes
%                             none, and a new epoch is then placed only by
%                             an isPartOf row of the call
%     datasetKeyed            cellstr: the entity type nodes keyed by
%                             dataset + local_identifier: organisms,
%                             sessions and the dataset-level kinds (not
%                             epochs: [recording epochs are keyed by
%                             session])
%                             ([dataset-level entities are keyed by
%                             dataset]; ndi.v2.writer.datasetKeyedTypes);
%                             findLocal(LOCAL, '') finds them
%     epochsDuring(EPOCHS, TS)  [ID, BODY]: the shared time of the sorted
%                             epoch ids EPOCHS with no reading ("during the
%                             epoch(s)"), as migration mints it (one epoch:
%                             did2.convert.epochDuringTime; several:
%                             did2.convert.resolveCalculationTimes
%                             duringEpochs), for a calculation whose inputs
%                             come from those epochs ([a calculation's time
%                             is its data's extent])
%     fileUid(PATH)           the uid an attached file is stored under
%     conditionProblems(CONDS, CHAIN, DOC)  [FORM, LIST]: a data body's
%                             conditions against the registry's
%                             condition_bindings (did2.schema.
%                             conditionBindingProblems); optional, but a
%                             body with conditions (a pyramid level) is
%                             refused without it
%     kindDefining            the registry's kind-defining variables
%                             (ndi.v2.writer.kindDefining; optional:
%                             without it kind_statements is not measured)
%     standaloneHolders(LOCAL)  the current entities whose local_identifier
%                             is LOCAL in a session, other than the call's
%                             scope, that stands alone (no dataset): a
%                             struct array id, session, local_identifier
%                             (optional: without it held_elsewhere is not
%                             measured; ndi.v2.writer.context)
%     now                     the timestamp new documents get
%     by                      the default author
%
%   OPTS: Mode ('update' (default), 'create', 'retract'), Reason, By,
%   StagedTerms (struct array: label, definition, optional ontology, node,
%   no_registered_match, no_ontology_match), StagedBindings
%   (ndi.v2.writer.stagedBindings),
%   KeepDependents (false).
%
%   REPORT (data; its look is mockups to Jess Haley), denominators first:
%     rows        struct array per sheet: part, sheet, rows
%     outcomes    counts: create, new_version, unchanged, retract, refused
%                 (they sum to the main sheets' rows)
%     per_row     one per main row: part, row, label, outcome, id, class,
%                 based_on (the version compared with, 0 for none),
%                 changed (path, old, new), dependents, documents (ids)
%     refusals    one per problem: part, row, sheet, column, value, code,
%                 sentence
%     staged_terms  one per staged term the plan uses: label, definition,
%                 ontology, node (as staged), listed (already on the
%                 database's staged-term list), fields (the field paths
%                 using it), rows ('<part>:<row>' using it), similar
%                 (registered terms like it: ndi.v2.writer.similarTerms),
%                 ontology_search (state, ontology, node, name, message)
%     staged_bindings  ndi.v2.writer.stagedBindings('report'): variable,
%                 kind, value_kind, class, units, ontologies, adds,
%                 listed, rows, commit
%     documents   counts by class of what a commit would write
%     committed   false (ndi.v2.writer.run sets it)
%     pyramid_suggestions  one per @data row too big to show at screen
%                 resolution in one read and given without a pyramid, or
%                 with `pyramid` 'suggested' ([the makers suggest pyramid
%                 levels for big data], Jess Haley, 2026-12-22;
%                 ndi.v2.writer.suggestPyramid): part, row, label, size,
%                 reason, levels (pass them back as the row's `pyramid` to
%                 accept, or give your own list, or 'none'), accepted (true
%                 for 'suggested': the levels are written)
%     held_elsewhere  the entity rows whose local_identifier another session
%                 standing alone already holds ([a session may stand
%                 alone], Jess Haley, 2026-12-27; VH-Lab/NDI-matlab#1505),
%                 the denominator first: measured (false when CTX has no
%                 standaloneHolders), inspected (the entity rows the call
%                 creates or gives a new version, with a local_identifier),
%                 count, rows (part, row, label, local_identifier, id,
%                 holders: CTX.standaloneHolders' id, session,
%                 local_identifier; sentence). A warning, never a refusal:
%                 ndi.v2.writer.run raises ndi:v2:writer:heldElsewhere for
%                 each. The writer never creates a dataset; sessions that
%                 share an entity are written into one dataset, and sessions
%                 written apart are linked by sameAs (T18), which changes no
%                 id.
%     warnings    one entry per warning (did-schema
%                 docs/plans/did_v2_writer_spec.md, section 7.2): part,
%                 row, sheet, code, sentence, names. A warning refuses
%                 nothing and does not stop the commit. Its code today:
%                   'local identifier in another dataset-less session'
%                   (writer spec section 4, [a session may stand alone]):
%                   one entry per other session standing alone that holds
%                   a held_elsewhere row's local_identifier, matched
%                   exactly. NAMES: local_identifier; id (the row's
%                   entity); session and session_local_identifier (the
%                   row's scope: the session its `session` column names,
%                   else the call's, CTX.scopeId, with '' for its
%                   local_identifier); other_session and
%                   other_session_local_identifier; other_ids (the
%                   entities there that hold it, a cellstr).
%                 The entries' denominator is held_elsewhere's (measured,
%                 inspected).
%     stored_not_in_input  the stored documents of the call's scope that
%                 no row of the call matches ([rows that left the folder
%                 are listed], Jess Haley, 2026-12-27;
%                 VH-Lab/NDI-matlab#1507), the denominator first:
%                 measured (false for a retraction, which does not look),
%                 inspected (the stored documents of the scope looked at),
%                 count, by_part (part, measured, inspected, count; an
%                 entity part is not measured when CTX has no entitiesOf),
%                 documents (part, id, class, version, label, beside).
%                 A part's scope is what its rows name: an entity part's
%                 type in each row's key scope (the dataset, or the row's
%                 session), a statement part's entities, a relation part's
%                 children, a time part's frames, an undirected relation
%                 part's ends, a coordinate system part's referents, a
%                 clock alignment part's inputs and a method part's
%                 names; a stored document is listed when it is of the
%                 part's class chain and fixed values (entity type,
%                 variable, relation), not retracted, and no document of
%                 the call (a row's, or one a row writes) is it. `beside`
%                 lists the rows of the part the call creates whose key
%                 is the stored one's in everything but the time (a
%                 statement's or relation's time, a time row's reading):
%                 a corrected time is shown beside the statement it
%                 corrects. Nothing is retracted: a person retracts with
%                 a reason.
%     kind_statements  the entities the call writes of a kind-defined
%                 type with no kind statement ([kind-defining statements],
%                 Jess Haley, 2026-12-27: "the writer and the corpus checks
%                 warn, never refuse, on an entity of such a type with no
%                 kind statement"; VH-Lab/NDI-matlab#1501), the denominator
%                 first: measured (false, with `why`, when CTX has no
%                 kindDefining, the registry flags no kind row, or the call
%                 is a retraction), kinds (the kind rows read), inspected
%                 (the entity rows the call creates or versions), kind_defined
%                 (those of a type a kind row names), count (those with no
%                 kind statement), flag (the registry's spelling:
%                 'kind_defining', 'subject_defining', 'both', 'none'),
%                 entities (part, row, label: the entity's local_identifier,
%                 id, entity_type, variable: the kind variable expected). A
%                 kind statement is a current assertion about the entity
%                 whose variable is the kind row's: a row of the call, or one
%                 the store holds. It is a warning: no row is refused for
%                 it, and a commit goes ahead (ndi.v2.writer.run also raises
%                 the MATLAB warning ndi:v2:writer:noKindStatement).
%   WRITES: `adds` (bodies), `updates` (struct: doc, BasedOn, Reason, By),
%   `retracts` (struct: id, BasedOn, Reason, By).
%
%   See also ndi.v2.writer.run, ndi.v2.writer.kindSpec, ndi.v2.batch.

if nargin < 3
    opts = struct();
end
opts = fillOpts(opts);
st = state(parts, ctx, opts);
st = ndi.v2.writer.stagedBindings('prepare', st);

% 1-2. read and parse every row of every part
for p = 1:numel(parts)
    st = parsePart(st, p);
end
% 3-7, entities first (dataset-keyed, then recording epochs, keyed by their
% session, so another entity's `epoch` column finds an epoch of the same
% call, then the other session-keyed ones), then the rest
order = [rowsWhere(st, @(r) isEntity(st, r) && ~needsSession(st, r)), ...
         rowsWhere(st, @(r) isEntity(st, r) && needsSession(st, r) && isEpochRow(st, r)), ...
         rowsWhere(st, @(r) isEntity(st, r) && needsSession(st, r) && ~isEpochRow(st, r)), ...
         rowsWhere(st, @(r) isTimeRow(st, r)), ...
         rowsWhere(st, @(r) isKind(st, r, {'method'}))];
for i = order
    st = planRow(st, i);
end
% a coordinate system whose referent_id names a statement of this call (a
% video's frame, the recording a calculation is drawn in:
% ndi.setup.conv.haley.calculationRows) is planned with the statements, in
% dependency order, after the statement it names; one that names a stored
% document or none keeps its place here
csNow = [];
csLater = [];
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for i = rowsWhere(st, @(r) isKind(st, r, {'coordinate_system'}))
    if idsKnown(st, i, seen)
        csNow(end+1) = i; %#ok<AGROW>
    else
        csLater(end+1) = i; %#ok<AGROW>
    end
end
for i = [csNow, rowsWhere(st, @(r) isKind(st, r, {'value'}))]
    st = planRow(st, i);
end
% the statements and relations, in the order given, but a row naming by id
% a document no row planned so far writes and the store does not hold (a
% p-value's calculation naming the statements it compares, given in a later
% part: [a value carries its statistics], "A test result (a p-value) is ...
% its own `calculation`, inputs = the statements compared";
% VH-Lab/NDI-matlab#1500) waits until the rows it names are planned
st = planInDependencyOrder(st, [csLater, rowsWhere(st, @(r) ~isEntity(st, r) && ~isTimeRow(st, r) ...
    && ~isKind(st, r, {'method', 'coordinate_system', 'value', 'clock_alignment'}))]);
for i = rowsWhere(st, @(r) isKind(st, r, {'clock_alignment'}))
    st = planRow(st, i);
end
% the `session` (or `epoch`) column writes the participation that places a
% session-keyed entity (writer spec Q5, [time places statements,
% participation places entities]), and an epoch's isPartOf its session
% ([recording epochs are keyed by session])
st = participation(st);
% duplicates inside the call (spec 4.3)
st = duplicates(st);
% a new session-keyed entity must be placed so a re-run finds it (writer
% spec Q1): by its participation, a placing row, an interaction framed by the
% session, or, for a group, by its members
st = placed(st);
% a body listed by location is shared by every row that lists it
st = sharedBodies(st);
% 8. the plan, by the mode
for i = 1:numel(st.R)
    st = outcome(st, i);
end
st = checkDependents(st);
% stored documents of the scope that no row names ([rows that left the
% folder are listed]); listed, never retracted
st = leftStored(st);
% a local_identifier another session standing alone already holds ([a
% session may stand alone]); warned, never refused
st = heldElsewhere(st);
[report, writes] = finish(st);
report.stored_not_in_input = st.left;
report.held_elsewhere = st.heldElsewhere;
% the report's warnings (writer spec 7.2): one entry per warning, never a
% refusal
report.warnings = st.warnings;
% an entity of a kind-defined type with no kind statement: a warning, never
% a refusal ([kind-defining statements])
report.kind_statements = kindStatements(st);
end

% ======================================================================
% state

function opts = fillOpts(opts)
d = struct('Mode', 'update', 'Reason', '', 'By', '', ...
    'StagedTerms', struct('label', {}, 'definition', {}), 'KeepDependents', false, ...
    'StagedBindings', struct('variable', {}));
names = fieldnames(d);
for k = 1:numel(names)
    if ~isfield(opts, names{k}) || (isempty(opts.(names{k})) && ~islogical(d.(names{k})))
        opts.(names{k}) = d.(names{k});
    end
end
opts.Mode = lower(char(opts.Mode));
if ~any(strcmp(opts.Mode, {'update', 'create', 'retract'}))
    error('ndi:v2:writer:badMode', 'Mode must be update, create or retract; it is "%s".', opts.Mode);
end
if isa(opts.StagedTerms, 'table')
    opts.StagedTerms = table2struct(opts.StagedTerms);
end
if isa(opts.StagedBindings, 'table')
    opts.StagedBindings = table2struct(opts.StagedBindings);
end
for k = 1:numel(opts.StagedTerms)
    t = opts.StagedTerms(k);
    if ~isfield(t, 'label') || ~isfield(t, 'definition') || isempty(strtrim(char(t.label))) ...
            || isempty(strtrim(char(t.definition)))
        error('ndi:v2:writer:badStagedTerm', ...
            'Staged term %d needs a label and a definition (spec section 10).', k);
    end
    for m = 1:k-1
        u = opts.StagedTerms(m);
        if strcmp(strtrim(char(u.label)), strtrim(char(t.label))) && ...
                ~strcmp(strtrim(char(u.definition)), strtrim(char(t.definition)))
            error('ndi:v2:writer:badStagedTerm', ...
                'Staged terms %d and %d give "%s" two definitions; one label holds one meaning.', ...
                m, k, strtrim(char(t.label)));
        end
    end
end
end

function st = state(parts, ctx, opts)
st = struct();
st.parts = parts;
st.ctx = ctx;
st.opts = opts;
st.R = blankRow();
st.R = st.R([]);
st.refusals = ndi.v2.writer.refusal();
st.sheetRows = struct('part', {}, 'sheet', {}, 'rows', {});
st.entityIndex = containers.Map('KeyType', 'char', 'ValueType', 'double');
st.idIndex = containers.Map('KeyType', 'char', 'ValueType', 'double');
% the shared "during the epoch(s)" times this call writes for its
% calculations (calculationTime), by id: their bodies
st.callTimes = containers.Map('KeyType', 'char', 'ValueType', 'any');
st.staged = emptyStaged();
st.suggestions = emptySuggestions();
st.callLabels = cellfun(@(x) strtrim(char(x)), {opts.StagedTerms.label}, 'UniformOutput', false);
st.storedStaged = struct('label', {}, 'definition', {});
if isfield(ctx, 'stagedTerms')
    st.storedStaged = ctx.stagedTerms();
end
% the labels a build accepts: the call's and the database's open ones
st.stagedLabels = st.callLabels;
for k = 1:numel(st.storedStaged)
    if isempty(openListed(st, strtrim(char(st.storedStaged(k).label))))
        continue;
    end
    st.stagedLabels{end+1} = strtrim(char(st.storedStaged(k).label));
end
st.stagedLabels = unique(st.stagedLabels, 'stable');
st.stagedProblems = containers.Map('KeyType', 'char', 'ValueType', 'any');
st.bindings = ndi.v2.writer.stagedBindings('empty');
st.left = emptyLeft();
end

function s = emptyStaged()
s = struct('label', {}, 'definition', {}, 'ontology', {}, 'node', {}, 'listed', {}, ...
    'fields', {}, 'rows', {}, 'similar', {}, 'ontology_search', {});
end

function r = blankRow()
% one row of the plan, every field present
r = struct('part', 0, 'row', 0, 'label', '', 'vals', [], 'lists', [], ...
    'reason', '', 'file', '', 'files', {{}}, 'fileColumn', '', 'format', '', 'formats', {{}}, ...
    'formatTerm', [], 'formatTerms', {{}}, 'bodyFields', struct(), ...
    'data', [], 'levels', [], 'dataFiles', {{}}, ...
    'givenId', '', 'refused', false, ...
    'id', '', 'scope', '', 'local', '', 'typeNode', '', 'edges', {cell(0, 3)}, 'body', [], ...
    'keyText', '', 'stored', [], 'outcome', '', 'basedOn', 0, ...
    'changed', struct('path', {}, 'old', {}, 'new', {}), ...
    'dependents', {{}}, 'extra', {{}}, 'fields', [], 'unit', '', 'unitLocal', '', 'placedBy', '', ...
    'fillValue', '', 'scaleDerived', []);
end

function st = heldElsewhere(st)
% the entity rows the call creates or gives a new version whose
% local_identifier an entity of another session that stands alone already
% holds ([a session may stand alone], Jess Haley, 2026-12-27: "the writer
% warns when a local identifier it writes already exists in another
% dataset-less session"); the denominator first
rows = struct('part', {}, 'row', {}, 'label', {}, 'local_identifier', {}, 'id', {}, ...
    'holders', {}, 'sentence', {});
H = struct('measured', false, 'inspected', 0, 'count', 0, 'rows', rows);
st.warnings = emptyWarnings();
if ~isfield(st.ctx, 'standaloneHolders') || isempty(st.ctx.standaloneHolders)
    st.heldElsewhere = H;
    return;
end
H.measured = true;
for i = 1:numel(st.R)
    r = st.R(i);
    if r.refused || ~isEntity(st, i) || isempty(r.local) ...
            || ~any(strcmp(r.outcome, {'create', 'new version'}))
        continue;
    end
    H.inspected = H.inspected + 1;
    h = st.ctx.standaloneHolders(r.local);
    if isempty(h), continue; end
    h = h(~strcmp({h.id}, r.id));
    if isempty(h), continue; end
    names = arrayfun(@(x) sessionName(x), h, 'UniformOutput', false);
    sentence = sprintf(['The local identifier "%s" is already held in %d other session(s) ' ...
        'that belong to no dataset (%s). If it is the same thing, sessions that share it ' ...
        'belong in one dataset; sessions already written apart are linked by sameAs, ' ...
        'which changes no id.'], r.local, numel(unique({h.session})), strjoin(unique(names, 'stable'), '; '));
    H.rows(end+1) = struct('part', st.parts(r.part).label, 'row', r.row, 'label', r.label, ...
        'local_identifier', r.local, 'id', r.id, 'holders', h, 'sentence', sentence);
    st.warnings = [st.warnings, standaloneWarnings(st, i, h)];
end
H.count = numel(H.rows);
st.heldElsewhere = H;
end

function w = emptyWarnings()
% REPORT.warnings with no entry, every field present (writer spec 7.2)
w = struct('part', {}, 'row', {}, 'sheet', {}, 'code', {}, 'sentence', {}, 'names', {});
end

function w = standaloneWarnings(st, i, h)
% the report's `warnings` entries for row I, whose local_identifier the
% holders H (CTX.standaloneHolders, the row's own entity left out) hold: one
% per other session standing alone (writer spec section 4: "for each one
% found, adds an entry to the report's `warnings` (section 7.2) naming the
% identifier and both sessions"). A warning refuses nothing.
w = emptyWarnings();
r = st.R(i);
[sid, slocal] = rowSession(st, i);
here = sid;
if ~isempty(slocal)
    here = sprintf('%s (%s)', slocal, sid);
end
others = unique({h.session}, 'stable');
for k = 1:numel(others)
    at = strcmp({h.session}, others{k});
    hk = h(at);
    olocal = '';
    if isfield(hk, 'local_identifier') && ~isempty(hk(1).local_identifier)
        olocal = char(hk(1).local_identifier);
    end
    there = sessionName(hk(1));
    sentence = sprintf(['The local identifier "%s" written in %s is already held in session %s, ' ...
        'which belongs to no dataset. The row is written all the same, and the two stay two ' ...
        'entities. If they are one thing, sessions that share it belong in one dataset; ' ...
        'sessions already written apart are joined by sameAs, which changes no id.'], ...
        r.local, here, there);
    names = struct('local_identifier', r.local, 'id', r.id, ...
        'session', sid, 'session_local_identifier', slocal, ...
        'other_session', char(others{k}), 'other_session_local_identifier', olocal, ...
        'other_ids', {reshape(cellfun(@char, {hk.id}, 'UniformOutput', false), 1, [])});
    w(end+1) = struct('part', st.parts(r.part).label, 'row', r.row, 'sheet', 'main', ...
        'code', 'local identifier in another dataset-less session', ...
        'sentence', sentence, 'names', names); %#ok<AGROW>
end
end

function [sid, local] = rowSession(st, i)
% the session row I writes into, and its local_identifier: the one its
% `session` column names (a session-keyed entity), else the call's scope
% (CTX.scopeId), whose local_identifier is not looked up ('')
sid = char(st.R(i).scope);
local = '';
if needsSession(st, i) && isKey(st.R(i).vals, 'session')
    v = st.R(i).vals('session');
    if ischar(v) || (isstring(v) && isscalar(v))
        local = strtrim(char(v));
    end
end
end

function n = sessionName(h)
% a holder's session, by its local_identifier when known, else its id
n = char(h.session);
if isfield(h, 'local_identifier') && ~isempty(h.local_identifier)
    n = sprintf('%s (%s)', char(h.local_identifier), char(h.session));
end
end

function st = planInDependencyOrder(st, rows)
% plan ROWS in their order, except that a row whose edge columns name by id
% a document that is neither a row planned so far nor stored waits: each
% pass plans the waiting rows whose ids are now known, in their order, and
% the rows still waiting when a pass plans none are planned last, in their
% order (each is then refused for the id it names, as before). A row that
% names only known ids keeps its place, so a call whose rows already come in
% order plans exactly as it did.
known = containers.Map('KeyType', 'char', 'ValueType', 'logical');
waiting = [];
for i = rows
    if idsKnown(st, i, known)
        st = planRow(st, i);
    else
        waiting(end+1) = i; %#ok<AGROW>
    end
end
while ~isempty(waiting)
    still = [];
    for i = waiting
        if idsKnown(st, i, known)
            st = planRow(st, i);
        else
            still(end+1) = i; %#ok<AGROW>
        end
    end
    if numel(still) == numel(waiting)
        for i = still
            st = planRow(st, i);
        end
        return;
    end
    waiting = still;
end
end

function tf = idsKnown(st, i, known)
% every id row I's edge columns give (main sheet and the edge's list sheet)
% is a row planned so far or a stored document (KNOWN caches the stored ones)
tf = true;
spec = st.parts(st.R(i).part).spec;
cols = spec.main(strcmp({spec.main.role}, 'edge'));
for k = 1:numel(cols)
    ids = {};
    if isKey(st.R(i).vals, cols(k).path)
        ids{end+1} = st.R(i).vals(cols(k).path); %#ok<AGROW>
    end
    if cols(k).multiple && isKey(st.R(i).lists, cols(k).edge)
        L = st.R(i).lists(cols(k).edge);
        for e = 1:numel(L)
            if isKey(L(e).vals, cols(k).path)
                ids{end+1} = L(e).vals(cols(k).path); %#ok<AGROW>
            end
        end
    end
    for e = 1:numel(ids)
        id = ids{e};
        if ~ischar(id) && ~isstring(id)
            continue;
        end
        id = strtrim(char(id));
        if isempty(id) || isKey(st.idIndex, id)
            continue;
        end
        if ~isKey(known, id)
            known(id) = ~isempty(st.ctx.get(id));   % a handle: the cache is shared
        end
        if ~known(id)
            tf = false;
            return;
        end
    end
end
end

function idx = rowsWhere(st, f)
idx = [];
for i = 1:numel(st.R)
    if f(i)
        idx(end+1) = i; %#ok<AGROW>
    end
end
end

function tf = isEntity(st, i)
tf = strcmp(st.parts(st.R(i).part).spec.kind, 'entity');
end

function tf = isTimeRow(st, i)
% a time_reference row ([a relation carries its own time]): planned after
% the entities it is framed by, before the rows that name it
tf = strcmp(st.parts(st.R(i).part).spec.kind, 'time_reference');
end

function tf = isKind(st, i, kinds)
% one of the further kinds ([the writer's further kinds]), by its plan order
tf = any(strcmp(st.parts(st.R(i).part).spec.kind, kinds));
end

function tf = needsSession(st, i)
tf = isEntity(st, i) && ~isempty(st.R(i).typeNode) && ...
    ~any(strcmp(st.R(i).typeNode, datasetTypes(st.ctx)));
end

function tf = isEpochRow(st, i)
% a recording epoch row ([recording epochs are keyed by session])
tf = isEntity(st, i) && strcmp(st.R(i).typeNode, epochTypeOf(st.ctx));
end

function t = epochTypeOf(ctx)
t = 'EMPTY:0000383';
if isfield(ctx, 'epochType') && ~isempty(ctx.epochType)
    t = char(ctx.epochType);
end
end

function n = epochPlacingNodes(ctx)
n = {'schema:isPartOf'};
if isfield(ctx, 'epochPlacing') && ~isempty(ctx.epochPlacing)
    n = reshape(cellstr(ctx.epochPlacing), 1, []);
end
end

function n = datasetTypes(ctx)
% organisms and sessions are keyed by dataset + local_identifier ([v2
% writer design]; a recording epoch by its session: [recording epochs are
% keyed by session], Jess Haley, 2026-12-27), and so are the dataset-level kinds
% (people, organizations, strains, ...; [dataset-level entities are keyed
% by dataset], Jess Haley, 2026-12-21): CTX.datasetKeyed
% (ndi.v2.writer.datasetKeyedTypes); every other entity by its owning
% session (the node is how the type is compared: [vocabulary nodes])
n = reshape(ctx.datasetKeyed, 1, []);
end

function st = refuse(st, i, sheet, column, value, code, sentence)
if i > 0
    st.R(i).refused = true;
    part = st.parts(st.R(i).part).label;
    row = st.R(i).row;
else
    part = '';
    row = 0;
end
st.refusals(end+1) = ndi.v2.writer.refusal(part, row, sheet, column, shown(value), code, sentence);
end

function t = shown(v)
if ischar(v)
    t = v;
elseif isnumeric(v) || islogical(v)
    t = mat2str(double(v));
elseif isstruct(v)
    t = ndi.v2.writer.canonicalJson(v);
else
    t = '';
end
end

% ======================================================================
% 1-2. parse

function st = parsePart(st, p)
spec = st.parts(p).spec;
sheets = st.parts(p).sheets;
main = sheets(strcmp({sheets.name}, 'main'));
if isempty(main)
    error('ndi:v2:writer:noMainSheet', 'Part "%s" has no main sheet.', st.parts(p).label);
end
main = main(1);
n = size(main.cells, 1);
st.sheetRows(end+1) = struct('part', st.parts(p).label, 'sheet', 'main', 'rows', n);
known = [{spec.main.path}, {'id'}];
for c = 1:numel(main.columns)
    if ~any(strcmp(main.columns{c}, known))
        st = refuse(st, 0, 'main', main.columns{c}, '', 'unknown column', ...
            sprintf('Part "%s" has a column "%s" its template does not declare.', ...
            st.parts(p).label, main.columns{c}));
    end
end
first = numel(st.R) + 1;
for r = 1:n
    i = numel(st.R) + 1;
    st.R(i) = blankRow();   % a whole element: every field present
    st.R(i).part = p;
    st.R(i).row = r;
    st.R(i).label = sprintf('%d', r);
    st.R(i).vals = containers.Map('KeyType', 'char', 'ValueType', 'any');
    st.R(i).lists = containers.Map('KeyType', 'char', 'ValueType', 'any');
    st.R(i).refused = false;
    st.R(i).reason = '';
    st.R(i).file = '';
    st.R(i).files = {};
    st.R(i).fileColumn = '';
    st.R(i).format = '';
    st.R(i).formats = {};
    st.R(i).formatTerm = [];
    st.R(i).formatTerms = {};
    st.R(i).bodyFields = struct();
    st.R(i).data = [];
    st.R(i).levels = [];
    st.R(i).dataFiles = {};
    st.R(i).givenId = '';
    st.R(i).typeNode = '';
    st.R(i).changed = struct('path', {}, 'old', {}, 'new', {});
    st.R(i).dependents = {};
    st.R(i).extra = {};
    st.R(i).basedOn = 0;
    st.R(i).outcome = '';
    st.R(i).edges = cell(0, 3);
    st.R(i).fillValue = '';
    for c = 1:numel(main.columns)
        col = colRecord(spec.main, main.columns{c});
        if isempty(col)
            continue;
        end
        if any(strcmp(col.path, {'@location', '@format'})) && isFileList(main.cells{r, c})
            % several files by location, each with its format (fileList)
            [st, done] = fileListCell(st, i, col.path, main.cells{r, c});
            if done
                continue;
            end
        end
        [v, present, code, msg] = ndi.v2.writer.parseCell(main.cells{r, c}, col);
        if ~isempty(code)
            st = refuse(st, i, 'main', col.path, main.cells{r, c}, code, msg);
            continue;
        end
        if ~present
            continue;
        end
        switch col.path
            case '@row'
                st.R(i).label = v;
            case '@reason'
                st.R(i).reason = v;
            case {'@file', '@location'}
                % @location: the file is recorded where it is, not copied
                % ([a file row can leave the file in place], Jess Haley,
                % 2026-12-27); a row gives one of the two
                if ~isempty(st.R(i).fileColumn)
                    st = refuse(st, i, 'main', col.path, v, 'file and location', ...
                        ['This row gives both @file and @location; a row attaches its file ' ...
                         'one way: copied into the database (@file) or recorded where it is ' ...
                         '(@location).']);
                    continue;
                end
                st.R(i).file = v;
                st.R(i).fileColumn = col.path;
            case '@format'
                st.R(i).format = v;
            case '@data'
                st.R(i).data = v;
            case '@fill_value'
                % the @data body's fill value (ndi.v2.writer.kindSpec),
                % checked against the array's type in dataValue
                st.R(i).fillValue = v;
            case 'id'
                st.R(i).givenId = v;
            otherwise
                if strcmp(col.role, 'control') && col.path(1) == '@'
                    % a descriptive field of the attached file's body
                    % (@file_name, @size_bytes, ...: ndi.v2.writer.kindSpec)
                    st.R(i).bodyFields.(col.path(2:end)) = v;
                else
                    st.R(i).vals(col.path) = v;
                end
        end
    end
    st = rowType(st, i);
end
% list sheets: entries grouped under the main row their @row names; a list
% inside a list entry (a fit coefficient's statistics) after the sheet it
% is inside, whose rows its @row counts
depth = zeros(1, numel(sheets));
for s = 1:numel(sheets)
    depth(s) = listDepth(spec, sheets(s).name);
end
[~, o] = sort(depth);
owners = containers.Map('KeyType', 'char', 'ValueType', 'any');
for s = o
    if strcmp(sheets(s).name, 'main')
        continue;
    end
    [st, owners] = parseList(st, p, sheets(s), first:numel(st.R), owners);
end
end

function tf = isFileList(x)
% an @location or @format cell that lists several files: a cell array (a
% part held in memory) or JSON array text (a sheet read from a file)
tf = iscell(x) || ((ischar(x) || (isstring(x) && isscalar(x))) && startsWith(strtrim(char(x)), '['));
end

function [st, done] = fileListCell(st, i, path, x)
% THE FILES OF ONE ROW BY LOCATION (Builder's choice, VH-Lab/NDI-matlab
% #1264): an @location cell may list several files, each recorded where it
% is in an opaque_body of its own, and the @format cell their formats, one
% per file (or one text for all). An epoch's recording observations hold
% the epoch's files this way ([epoch files as data bodies], Jess Haley,
% 2026-10-21: "an opaque_body per epoch file by location ..., shared by the
% electrodes recorded in it"; [a file takes its rig file kind's format],
% 2026-12-27): a body listed by location is shared by every row of the call
% that lists the same file (sharedBodies). DONE is true when the cell was
% read here (a list, blank or refused).
done = true;
v = x;
if ~iscell(v)
    try
        v = jsondecode(strtrim(char(v)));
    catch
        st = refuse(st, i, 'main', path, char(x), 'wrong type', sprintf( ...
            '%s "%s" is not a JSON array of text.', path, char(x)));
        return;
    end
    if ischar(v)
        v = {v};
    end
end
if isempty(v)
    return;   % blank: no file
end
if ~iscell(v) || ~all(cellfun(@(e) ischar(e) || (isstring(e) && isscalar(e)), v(:)'))
    st = refuse(st, i, 'main', path, '', 'wrong type', sprintf( ...
        '%s lists files as text, one path (or format) per entry.', path));
    return;
end
v = cellfun(@(e) strtrim(char(e)), reshape(v, 1, []), 'UniformOutput', false);
if any(cellfun(@isempty, v))
    st = refuse(st, i, 'main', path, '', 'missing', sprintf('%s lists a blank entry.', path));
    return;
end
switch path
    case '@location'
        if ~isempty(st.R(i).fileColumn)
            st = refuse(st, i, 'main', path, v{1}, 'file and location', ...
                ['This row gives both @file and @location; a row attaches its file ' ...
                 'one way: copied into the database (@file) or recorded where it is ' ...
                 '(@location).']);
            return;
        end
        st.R(i).file = v{1};
        st.R(i).files = v;
        st.R(i).fileColumn = '@location';
    case '@format'
        st.R(i).format = v{1};
        st.R(i).formats = v;
end
end

function d = listDepth(spec, name)
% 0 for the main sheet; 1 for a list of the main row and for a sheet the
% template does not declare (so those keep the order given), 2 for a list
% inside a list entry, ...
d = 0;
while ~strcmp(name, 'main') && d <= numel(spec.lists)
    li = find(strcmp({spec.lists.name}, name), 1);
    if isempty(li)
        d = max(d, 1);
        return;
    end
    d = d + 1;
    name = spec.lists(li).parent;
end
end

function col = colRecord(records, path)
col = [];
if strcmp(path, 'id')
    col = struct('path', 'id', 'role', 'field', 'type', 'did_uid', 'required', false, 'minimum', []);
    return;
end
at = find(strcmp({records.path}, path), 1);
if ~isempty(at)
    col = records(at);
end
end

function st = rowType(st, i)
spec = st.parts(st.R(i).part).spec;
if ~strcmp(spec.kind, 'entity')
    return;
end
t = fixedValue(spec, 'entity_type');
if isempty(t) && isKey(st.R(i).vals, 'entity_type.node')
    t = struct('node', st.R(i).vals('entity_type.node'), 'name', '');
end
if isempty(t) && isKey(st.R(i).vals, 'entity_type.name')
    allowed = entityTypeAllowed(spec);
    name = strtrim(char(st.R(i).vals('entity_type.name')));
    hit = find(strcmp({allowed.name}, name), 1);
    if ~isempty(hit)
        t = allowed(hit);
    elseif any(strcmp(st.callLabels, name)) || ~isempty(openListed(st, name))
        % a staged entity type ([adding a value to a fixed list is a
        % widening]); Builder's choice: keyed by its owning session, as
        % every type not known to be dataset-level
        t = struct('node', ['label:' name], 'name', name);
    end
end
if ~isempty(t)
    st.R(i).typeNode = char(t.node);
end
end

function a = entityTypeAllowed(spec)
a = struct('node', {}, 'name', {});
at = find(strcmp({spec.main.path}, 'entity_type.node'), 1);
if ~isempty(at) && ~isempty(spec.main(at).allowed)
    a = spec.main(at).allowed;
end
end

function v = fixedValue(spec, path)
v = [];
for k = 1:numel(spec.fixed)
    if strcmp(spec.fixed(k).path, path)
        v = spec.fixed(k).value;
    end
end
end

function [st, owners] = parseList(st, p, sh, rowIdx, owners)
% one list sheet's entries, each under the main row its @row names. A list
% inside a list entry (a fit coefficient's statistics: [a value carries its
% statistics], "Fit coefficients take the same `statistics`";
% VH-Lab/NDI-matlab#1500) is a sheet whose @row is the number of a row of
% the sheet it is inside, counted from 1 (did-schema
% docs/plans/did_v2_writer_spec.md section 9.3: "A list inside a list entry
% (rare) gets its own sheet with `@row` pointing at the outer sheet's
% row"); its @index is its position in that entry's list. OWNERS maps a
% sheet's name to the owner of each of its rows: the main row and the
% entry's path (the @index of each list entry it is inside, then its own).
spec = st.parts(p).spec;
li = find(strcmp({spec.lists.name}, sh.name), 1);
n = size(sh.cells, 1);
st.sheetRows(end+1) = struct('part', st.parts(p).label, 'sheet', sh.name, 'rows', n);
own = struct('row', num2cell(zeros(1, n)), 'path', {[]});
owners(sh.name) = own;
if isempty(li)
    st = refuse(st, 0, sh.name, '', '', 'unknown sheet', ...
        sprintf('Part "%s" has a sheet "%s" its template does not declare.', st.parts(p).label, sh.name));
    return;
end
parent = spec.lists(li).parent;
nested = ~strcmp(parent, 'main');
if nested && ~isKey(owners, parent)
    st = refuse(st, 0, sh.name, '@row', '', 'unresolved', sprintf(['Sheet "%s" is a list inside ' ...
        'the entries of sheet "%s", which this part does not give: its @row counts that ' ...
        'sheet''s rows.'], sh.name, parent));
    return;
end
cols = spec.lists(li).columns;
rc = find(strcmp(sh.columns, '@row'), 1);
ic = find(strcmp(sh.columns, '@index'), 1);
labels = arrayfun(@(i) st.R(i).label, rowIdx, 'UniformOutput', false);
seq = containers.Map('KeyType', 'char', 'ValueType', 'double');
for q = 1:n
    if isempty(rc)
        st = refuse(st, 0, sh.name, '@row', '', 'no @row', ...
            sprintf('Sheet "%s" has no @row column: its entries belong to no row.', sh.name));
        return;
    end
    lab = sh.cells{q, rc};
    if isnumeric(lab) && isscalar(lab)
        lab = sprintf('%d', lab);
    end
    lab = strtrim(char(lab));
    outer = [];
    if nested
        % the outer sheet's row this entry is inside
        up = owners(parent);
        r = str2double(lab);
        if isempty(regexp(lab, '^\d+$', 'once')) || r < 1 || r > numel(up)
            st = refuse(st, 0, sh.name, '@row', lab, 'unresolved', sprintf(['Sheet "%s" row %d ' ...
                'names @row "%s"; in a list inside a list entry @row is the number of a row of ' ...
                'sheet "%s" (1 to %d).'], sh.name, q, lab, parent, numel(up)));
            continue;
        end
        if up(r).row == 0
            st = refuse(st, 0, sh.name, '@row', lab, 'unresolved', sprintf(['Sheet "%s" row %d ' ...
                'is inside row %d of sheet "%s", which belongs to no main row.'], sh.name, q, r, parent));
            continue;
        end
        hit = up(r).row;
        outer = up(r).path;
    else
        hit = rowIdx(strcmp(labels, lab));
    end
    if numel(hit) ~= 1
        st = refuse(st, 0, sh.name, '@row', lab, 'unresolved', sprintf( ...
            'Sheet "%s" row %d names @row "%s", which %s.', sh.name, q, lab, ...
            ternary(isempty(hit), 'no main row has', 'more than one main row has')));
        continue;
    end
    i = hit;
    if nested
        % positions count within the outer entry
        lab = sprintf('%d|%s', i, mat2str(outer));
    end
    if isKey(seq, lab)
        seq(lab) = seq(lab) + 1;
    else
        seq(lab) = 1;
    end
    index = seq(lab);
    if ~isempty(ic) && ~isempty(sh.cells{q, ic})
        [index, ~, code] = ndi.v2.writer.parseCell(sh.cells{q, ic}, ...
            struct('path', '@index', 'type', 'integer', 'minimum', 1));
        if ~isempty(code)
            st = refuse(st, i, sh.name, '@index', sh.cells{q, ic}, 'wrong type', ...
                sprintf('Sheet "%s" row %d: @index must be a whole number from 1.', sh.name, q));
            continue;
        end
    end
    entry = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for c = 1:numel(sh.columns)
        if any(strcmp(sh.columns{c}, {'@row', '@index'}))
            continue;
        end
        col = colRecord(cols, sh.columns{c});
        if isempty(col)
            st = refuse(st, i, sh.name, sh.columns{c}, '', 'unknown column', ...
                sprintf('Sheet "%s" has a column "%s" its template does not declare.', sh.name, sh.columns{c}));
            continue;
        end
        [v, present, code, msg] = ndi.v2.writer.parseCell(sh.cells{q, c}, col);
        if ~isempty(code)
            st = refuse(st, i, sh.name, col.path, sh.cells{q, c}, code, msg);
        elseif present
            entry(col.path) = v;
        end
    end
    if isKey(st.R(i).lists, sh.name)
        L = st.R(i).lists(sh.name);
    else
        L = struct('index', {}, 'vals', {}, 'outer', {});
    end
    % OUTER: the path of the list entry this one is inside ([] for a list
    % of the main row)
    L(end+1) = struct('index', index, 'vals', entry, 'outer', outer); %#ok<AGROW>
    st.R(i).lists(sh.name) = L;
    own(q).row = i;
    own(q).path = [outer, index];
end
owners(sh.name) = own;
end

% ======================================================================
% 3-7. one row: terms, edges, derive, build, key

function st = planRow(st, i)
p = st.R(i).part;
spec = st.parts(p).spec;
if strcmp(st.opts.Mode, 'retract') && ~isempty(st.R(i).givenId) && st.R(i).vals.Count == 0
    % a retraction may name its document by id alone
    st.R(i).id = st.R(i).givenId;
    st = lookupStored(st, i, st.R(i).givenId);
    st.idIndex(st.R(i).id) = i;
    return;
end
[fields, st] = assemble(st, i, spec.main, st.R(i).vals, 'main', '');
names = keys(st.R(i).lists);
for k = 1:numel(names)
    li = find(strcmp({spec.lists.name}, names{k}), 1);
    if isempty(li) || isEdgeList(spec.lists(li)) || ~strcmp(spec.lists(li).parent, 'main')
        % a list inside a list entry is placed in its entry (listValue)
        continue;
    end
    if ~isempty(spec.valueCell) && strcmp(names{k}, spec.valueCell)
        % the value's entries, given on the value list sheet
        [fields, st] = valueList(st, i, spec, li, fields);
        continue;
    end
    [x, st] = listValue(st, i, spec, li, []);
    fields = placePath(fields, strsplit(names{k}, '.'), x);
end
for k = 1:numel(spec.fixed)
    fields = placePath(fields, strsplit(spec.fixed(k).path, '.'), spec.fixed(k).value);
end
[fields, st] = deriveCanonical(st, i, spec, fields);
[fields, st] = deriveStatistics(st, i, spec, fields);
% (a row an earlier step refused goes on, so every check reports: return
% only when these columns refuse it)
nRefused = numel(st.refusals);
st = fileOnlyColumns(st, i, fields);
if numel(st.refusals) > nRefused
    return;
end
if ~isempty(st.R(i).file)
    % the row's value is in the attached file ([a row attaches a file with
    % an @file column]; by location with @location, [a file row can leave
    % the file in place]): checked, and `external` set, before the build
    [st, fields] = fileValue(st, i, spec, fields);
    if st.R(i).refused
        return;
    end
end
if ~isempty(st.R(i).data)
    % the row's value is the array it gives ([an @file column writes an
    % opaque body]: "a sampled_body comes from a value given as an array"),
    % with its pyramid levels when it asks for them ([pyramids are a
    % data-body option])
    [st, fields] = dataValue(st, i, spec, fields);
    if st.R(i).refused
        return;
    end
elseif ~isempty(st.R(i).fillValue)
    % a fill value is what a missing chunk of the @data array's
    % sampled_body holds (did-schema sampled_body.json `fill_value`): a row
    % with no array has no such body
    st = refuse(st, i, 'main', '@fill_value', st.R(i).fillValue, 'fill value without data', ...
        ['@fill_value is the fill value of the sampled_body an @data array writes, and this ' ...
         'row gives no @data: give the array as @data, or leave @fill_value blank.']);
    return;
end
st.R(i).fields = fields;
if strcmp(spec.kind, 'statement')
    % the statement's variable against its binding, registered or staged
    % ([a staged variable stages its binding], [bindings can be staged])
    st = ndi.v2.writer.stagedBindings('check', st, i, spec, fields);
end

if strcmp(spec.kind, 'entity')
    st = entityKey(st, i, spec, fields);
    return;
end
st = resolveEdges(st, i, spec);
if st.R(i).refused
    return;
end
if ~isempty(st.R(i).scaleDerived)
    st = checkScaleDerived(st, i);
    if st.R(i).refused
        return;
    end
end
if strcmp(spec.kind, 'undirected_relation')
    st = checkPair(st, i);
    if st.R(i).refused
        return;
    end
end
if strcmp(spec.kind, 'statement') && any(strcmp(spec.chain, 'calculation'))
    % [a calculation's time is its data's extent] (Jess Haley, 2026-12-27):
    % a calculation row that gives no time takes its inputs' data extent
    [st, fields] = calculationTime(st, i, fields);
    if st.R(i).refused
        return;
    end
end
placeholder = '0000000000000000_0000000000000000';
fields = asDid2BuildWrites(spec, fields);
st.R(i).fields = fields;
[body, code, msg] = st.ctx.build(spec, fields, st.R(i).edges, placeholder, st.ctx.now, [], ...
    ndi.v2.writer.stagedBindings('scope', st), heldForBuild(st, i, spec));
if ~isempty(code)
    st = refuse(st, i, 'main', '', '', 'invalid', msg);
    return;
end
st.R(i).keyText = ndi.v2.writer.canonicalJson(keyOf(body, spec));
id = '';
cands = {};
if strcmp(spec.kind, 'statement')
    cands = st.ctx.candidates('statement', edgeTarget(body, 'entity_id'));
elseif strcmp(spec.kind, 'relation')
    cands = st.ctx.candidates('relation', edgeTarget(body, 'child_id'));
elseif strcmp(spec.kind, 'time_reference')
    % Builder's choice: a shared time is found again by its frame, so a
    % time row names one ([a relation carries its own time]: keyed by
    % frame, origin, origin_relation and reading). A time whose reading is
    % a date (every end it gives is a datetime) may have no frame ([every
    % time names its frame], Jess Haley, 2026-12-27: "a time with no frame
    % is refused unless its reading is a calendar date"): it is found again
    % by its reading alone, among the stored frameless times. Any other
    % frameless time is refused.
    frames = sort(edgeTargets(body, 'frame_id'));
    if isempty(frames)
        reading = dateReading(st, i, body);
        if isempty(reading)
            st = refuse(st, i, 'main', 'frame', '', 'not framed', ...
                ['A time row needs its frame (frame or frame_id: an epoch, a session, a study ' ...
                 'or the dataset), or a re-run cannot find it.']);
            return;
        end
        cands = st.ctx.candidates('frameless_time', reading);
        cands = cands(cellfun(@(c) isempty(edgeTargets(c, 'frame_id')), cands));
    else
        cands = st.ctx.candidates('time_reference', frames{1});
    end
elseif isKind(st, i, {'undirected_relation', 'method', 'coordinate_system', 'clock_alignment', 'value'})
    cands = st.ctx.candidates(spec.kind, candidateTarget(body, spec.kind));
end
for c = 1:numel(cands)
    if strcmp(ndi.v2.writer.canonicalJson(keyOf(cands{c}, spec)), st.R(i).keyText)
        if ~isempty(id)
            st = refuse(st, i, 'main', '', '', 'ambiguous', ...
                'More than one stored document has this row''s key.');
            return;
        end
        id = char(cands{c}.id);
    end
end
found = ~isempty(id);
if ~found
    % "during the epoch": the id migration and a calculation's time give it
    id = duringEpochId(st, spec, body);
end
if isempty(id)
    id = ndi.v2.writer.mintId(spec.kind, st.R(i).keyText);
elseif found || ~isempty(st.ctx.get(id))
    st = lookupStored(st, i, id);
end
st = checkGivenId(st, i, id);
st.R(i).id = id;
body.id = id;
st.R(i).body = body;
st.idIndex(id) = i;
st = attachFileBody(st, i, spec, body);
st = attachDataBodies(st, i, spec, body);
end

function held = heldForBuild(st, i, spec)
% THE CALL'S OWN DOCUMENTS AN INTERACTION NAMES, for did2.build's software
% check ([two software links], Jess Haley, 2026-12-27: "the builder warns
% when the programs differ"; VH-Lab/DID-matlab#749, #783): the shared method
% (`method_id`) and the software that ran (`software_id`) when a row of this
% call writes them, and the software the method names. They are not in the
% database yet, so did2.build.document reads them from 'Documents'
% (ndi.v2.writer.context CTX.build), and the stored ones from its database.
% Rows are planned in dependency order, so a row an edge names is built
% already. {} for a row that is not an interaction, or names none of them.
held = {};
if ~strcmp(spec.kind, 'statement') || ~any(strcmp(spec.chain, 'interaction')) || ...
        isempty(st.R(i).edges)
    return;
end
edges = st.R(i).edges;
ids = edges(ismember(edges(:, 1), {'method_id', 'software_id'}), 2);
ids = ids(cellfun(@ischar, ids));
k = 1;
while k <= numel(ids)
    j = callRow(st, ids{k});
    if j > 0
        b = st.R(j).body;
        held{end+1} = b; %#ok<AGROW>
        if strcmp(st.parts(st.R(j).part).spec.kind, 'method')
            % the program the method's settings are for
            more = edgeTargets(b, 'software_id');
            ids = [ids(:); reshape(more(~ismember(more, ids)), [], 1)];
        end
    end
    k = k + 1;
end
end

function j = callRow(st, id)
% the planned, unrefused row of this call whose document is ID, 0 for none
j = 0;
if isempty(id) || ~isKey(st.idIndex, id)
    return;
end
r = st.idIndex(id);
if st.R(r).refused || ~isstruct(st.R(r).body) || isempty(st.R(r).body)
    return;
end
j = r;
end

% ---- a calculation's time ----------------------------------------------

function id = duringEpochId(st, spec, body)
% A TIME ROW THAT IS "DURING THE EPOCH" TAKES MIGRATION'S ID (Builder's
% choice, VH-Lab/NDI-matlab#1264): a time framed by one recording epoch,
% with no reading, no origin, no clock owner and no repeat, origin relation
% "happens during" (RO:0002092), is the epoch's one time with no reading
% (did2.convert.epochDuringTime), which migration writes under an id that
% is a pure function of the epoch and which a calculation's derived time
% names (CTX.epochsDuring, calculationTime). A new one gets that id, so an
% epoch's statements and the calculations made from them name one time.
% '' for any other time (it is minted from its key).
id = '';
if ~strcmp(spec.kind, 'time_reference')
    return;
end
frames = edgeTargets(body, 'frame_id');
if ~isscalar(frames) || ~isempty(edgeTarget(body, 'origin_id')) || ...
        ~isempty(edgeTarget(body, 'clock_owner_id')) || ~blankValue(fieldOf(body, 'value')) || ...
        ~blankValue(fieldOf(body, 'repeat')) || ~blankValue(fieldOf(body, 'clock_tolerance'))
    return;
end
rel = fieldOf(body, 'origin_relation');
if ~isstruct(rel) || ~isfield(rel, 'node') || ~strcmp(char(rel.node), 'RO:0002092')
    return;
end
if ~isEpochEntity(st, frames{1})
    return;
end
[id, ~] = st.ctx.epochsDuring(frames(1), st.ctx.now);
id = char(id);
end

function [st, fields] = calculationTime(st, i, fields)
% A calculation's time is its data's extent: Jess Haley,
% 2026-12-27 [a calculation's time is its data's extent] (did-schema
% docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1494): "a
% calculation's time is the stretch of data it was computed from, framed by
% the epoch(s) its inputs come from; the date the computation ran is in the
% write's provenance, with no new field." (The commit log already records
% when the write ran: its `committed_at`, written by DID-matlab
% did2.database.sqlitedb commitBatch for ndi.v2.writer.run.)
%
% A row that gives its time (time_reference_id, or an inline time: frame,
% origin, clock owner or a time_reference.* cell) keeps it. Otherwise the
% time is derived from the inputs (`input_id`, each a row of the call or a
% stored document), as DID-matlab did2.convert.resolveCalculationTimes
% derives a migrated calculation's:
%   - every input has the same time (one shared time_reference_id, or the
%     same inline time with the same frame, origin and clock owner): the
%     calculation takes that time, reading included (the extent of the data
%     is that time);
%   - else, when every input's time is framed by recording epochs: the
%     shared time of those epochs with no reading, "during the epoch(s)",
%     the very document migration shares (CTX.epochsDuring: the id
%     DID-matlab did2.convert.epochDuringTime mints for one epoch, and
%     resolveCalculationTimes' duringEpochs for several, a pure function of
%     the sorted epoch ids; framed by them, origin_relation "happens
%     during", no reading: rule reading_one_epoch_frame, the inputs'
%     readings are not combined), named by `time_reference_id`. It is found
%     by that id, stored or written earlier in the call; when neither, the
%     row writes it as a second document (listed with the row), once per
%     call. So a calculation the writer writes keys and reads like a
%     migrated one;
%   - else the row is refused ('no data extent'), with the input that
%     stops it: no inputs, an input with no time, or inputs whose times
%     differ and are not all framed by epochs. The row may then give its
%     time.
timeEdges = {'time_reference_id', 'frame_id', 'origin_id', 'clock_owner_id'};
edges = st.R(i).edges;
if any(ismember(edges(:, 1), timeEdges)) || ...
        (isfield(fields, 'time_reference') && ~isempty(fields.time_reference))
    return;   % given
end
inputs = edges(strcmp(edges(:, 1), 'input_id'), 2);
if isempty(inputs)
    st = refuse(st, i, 'main', 'input_id', '', 'no data extent', ...
        ['A calculation''s time is the stretch of data it was computed from ([a calculation''s ' ...
         'time is its data''s extent]): give its inputs (input_id), whose times give it, ' ...
         'or its time (time_reference_id, or frame and the inline time).']);
    return;
end
times = cell(1, numel(inputs));
epochs = {};
notEpoch = '';
for k = 1:numel(inputs)
    [t, why] = inputTime(st, inputs{k});
    if isempty(t)
        st = refuse(st, i, 'main', 'input_id', inputs{k}, 'no data extent', sprintf( ...
            ['The calculation''s time is its inputs'' data extent, and its input %s %s: ' ...
             'give the calculation''s time (time_reference_id, or frame and the inline time).'], ...
            inputs{k}, why));
        return;
    end
    times{k} = t;
    for f = 1:numel(t.frames)
        if isEpochEntity(st, t.frames{f})
            epochs{end+1} = t.frames{f}; %#ok<AGROW>
        elseif isempty(notEpoch)
            notEpoch = sprintf('input %s is framed by %s, which is not a recording epoch', ...
                inputs{k}, t.frames{f});
        end
    end
    if isempty(t.frames) && isempty(notEpoch)
        notEpoch = sprintf('input %s''s time names no frame', inputs{k});
    end
end
keysOf = cellfun(@(t) t.key, times, 'UniformOutput', false);
if numel(unique(keysOf)) == 1
    % every input has the same time: the extent of the data is that time
    t = times{1};
    if ~isempty(t.shared)
        st.R(i).edges(end+1, :) = {'time_reference_id', t.shared, []};
        return;
    end
    if ~isempty(t.inline)
        fields.time_reference = t.inline;
    end
    for f = 1:numel(t.frames)
        st.R(i).edges(end+1, :) = {'frame_id', t.frames{f}, []};
    end
    if ~isempty(t.origin)
        st.R(i).edges(end+1, :) = {'origin_id', t.origin, []};
    end
    if ~isempty(t.owner)
        st.R(i).edges(end+1, :) = {'clock_owner_id', t.owner, []};
    end
    return;
end
if ~isempty(notEpoch)
    st = refuse(st, i, 'main', 'input_id', '', 'no data extent', sprintf( ...
        ['The calculation''s inputs have different times, and it is framed by the epochs its ' ...
         'inputs come from, but %s: give the calculation''s time (time_reference_id, or frame ' ...
         'and the inline time).'], notEpoch));
    return;
end
epochs = unique(epochs);   % sorted, each once
[tid, tbody] = st.ctx.epochsDuring(epochs, st.ctx.now);
st.R(i).edges(end+1, :) = {'time_reference_id', tid, []};
if isKey(st.callTimes, tid) || isKey(st.idIndex, tid) || ~isempty(st.ctx.get(tid))
    return;   % found by its id: written earlier in the call, or stored
end
st.callTimes(tid) = tbody;
st.R(i).extra{end+1} = struct('id', tid, 'body', tbody, 'stored', [], ...
    'class', 'time_reference', 'path', '@time', 'value', tid);
end

function [t, why] = inputTime(st, id)
% the time of the input ID (a row of the call, else a stored document):
% key (to compare inputs), shared (its time_reference_id), inline, frames,
% origin, owner; [] and WHY when it has none
t = [];
why = '';
b = bodyOf(st, id);
if isempty(b)
    why = 'is not a document the call or the database holds';
    return;
end
shared = edgeTargets(b, 'time_reference_id');
if ~isempty(shared)
    tb = bodyOf(st, shared{1});
    frames = {};
    if ~isempty(tb)
        frames = sort(edgeTargets(tb, 'frame_id'));
    end
    t = struct('key', ['shared:' shared{1}], 'shared', shared{1}, 'inline', [], ...
        'frames', {frames}, 'origin', '', 'owner', '');
    return;
end
tr = fieldOf(b, 'time_reference');
frames = sort(edgeTargets(b, 'frame_id'));
if isempty(tr) && isempty(frames)
    why = 'has no time';
    return;
end
inline = [];
if ~isempty(tr)
    inline = normal(tr);
end
t = struct('key', '', 'shared', '', 'inline', {inline}, 'frames', {frames}, ...
    'origin', edgeTarget(b, 'origin_id'), 'owner', edgeTarget(b, 'clock_owner_id'));
t.key = ['inline:' ndi.v2.writer.canonicalJson(struct('frames', {frames}, 'origin', t.origin, ...
    'owner', t.owner, 'inline', ndi.v2.writer.canonicalJson(inline)))];
end

function b = bodyOf(st, id)
% the body of ID: a row of the call (as planned so far), a shared time the
% call writes for a calculation, else stored
b = [];
if isKey(st.callTimes, id)
    b = st.callTimes(id);
    return;
end
if isKey(st.idIndex, id)
    j = st.idIndex(id);
    if ~st.R(j).refused
        b = st.R(j).body;
    end
    return;
end
b = st.ctx.get(id);
end

function tf = isEpochEntity(st, id)
% ID is a recording epoch entity, of the call or stored (read by node)
epochType = epochTypeOf(st.ctx);
if isKey(st.idIndex, id)
    j = st.idIndex(id);
    tf = isEntity(st, j) && strcmp(st.R(j).typeNode, epochType);
    return;
end
b = st.ctx.get(id);
tf = isstruct(b) && isfield(b, 'entity_type') && isstruct(b.entity_type) ...
    && isfield(b.entity_type, 'node') && strcmp(char(b.entity_type.node), epochType);
end

function t = dateReading(st, i, body)
% the reading of a time whose every end the row gives is a datetime (a
% calendar date or a date-time): its first end's datetime, as built (else
% as given); '' when the row gives no end, or an end that is not a
% datetime (a `seconds` reading). Read from the row's cells, so the blank
% alternative of the built union is never taken for a reading.
t = '';
vals = st.R(i).vals;
first = '';
for e = {'start', 'end'}
    dtKey = ['value.' e{1} '.datetime'];
    given = keys(vals);
    % the leaves only a `time` (seconds) reading has
    secs = given(startsWith(given, strcat(['value.' e{1} '.'], {'seconds', 'source_numeric', 'source_unit'})));
    if ~isempty(secs)
        return;   % a seconds reading needs its frame
    end
    hasDt = isKey(vals, dtKey) && ~isempty(strtrim(char(vals(dtKey))));
    if hasDt && isempty(first)
        first = strtrim(char(vals(dtKey)));
        v = fieldOf(body, 'value');
        if isstruct(v) && isscalar(v) && isfield(v, e{1}) && isstruct(v.(e{1})) ...
                && isfield(v.(e{1}), 'datetime') && ~isempty(v.(e{1}).datetime)
            first = strtrim(char(v.(e{1}).datetime));
        end
    end
end
t = first;
end

function st = checkPair(st, i)
% an undirected relation has exactly two ends, and they are two documents
% (Builder's choice: the same end twice is refused, a thing is not paired
% with itself)
ends = st.R(i).edges(strcmp(st.R(i).edges(:, 1), 'relatum_id'), 2);
if numel(ends) ~= 2
    st = refuse(st, i, 'main', 'relatum_id', numel(ends), 'not a pair', sprintf( ...
        ['An undirected relation has two ends; this row gives %d. Give the first as relatum_id ' ...
         '(or relatum), and the second on the relatum_id list sheet.'], numel(ends)));
elseif strcmp(ends{1}, ends{2})
    st = refuse(st, i, 'main', 'relatum_id', ends{1}, 'not a pair', ...
        'The two ends of an undirected relation are the same document.');
else
    % its ends are written in one order, sorted, so the pair given the
    % other way round is the same document with the same content (an
    % unchanged re-run, not a new version)
    at = find(strcmp(st.R(i).edges(:, 1), 'relatum_id'));
    [~, o] = sort(st.R(i).edges(at, 2));
    st.R(i).edges(at, :) = st.R(i).edges(at(o), :);
end
end

function id = candidateTarget(body, kind)
% what CTX.candidates finds a stored document of a further kind by
id = '';
switch kind
    case 'undirected_relation'
        ends = sort(edgeTargets(body, 'relatum_id'));
        if ~isempty(ends)
            id = ends{1};
        end
    case 'coordinate_system'
        id = edgeTarget(body, 'referent_id');
    case 'clock_alignment'
        id = edgeTarget(body, 'input_id');
    case 'method'
        id = strtrim(char(fieldOf(body, 'name')));
    case 'value'
        % every stored value of its class (a standalone value: no statement)
        id = char(body.document_class.class_name);
end
end

function tf = isEdgeList(l)
tf = any(strcmp({l.columns.role}, 'edge'));
end

function [fields, st] = assemble(st, i, cols, vals, sheet, prefix)
% the present cells as a nested struct, terms joined and checked
fields = struct();
done = {};
ks = keys(vals);
for k = 1:numel(ks)
    path = ks{k};
    col = colRecord(cols, path);
    if isempty(col) || ~strcmp(col.role, 'field') && ~strcmp(col.role, 'key')
        continue;
    end
    if ~isempty(col.term)
        if any(strcmp(done, col.term))
            continue;
        end
        done{end+1} = col.term; %#ok<AGROW>
        t = struct('node', valOr(vals, [col.term '.node']), 'name', valOr(vals, [col.term '.name']));
        [t, st] = checkTerm(st, i, t, col, sheet);
        if isempty(t)
            continue;
        end
        fields = placePath(fields, strsplit(joinPath(prefix, col.term), '.'), t);
        continue;
    end
    fields = placePath(fields, strsplit(joinPath(prefix, path), '.'), vals(path));
end
end

function [x, st] = listValue(st, i, spec, li, outer)
% the value of list LI of row I (the entries inside the list entry at path
% OUTER, [] for a list of the main row), in @index order, as the field it
% fills: each entry with the lists inside it placed in it (a fit
% coefficient's `statistics`, whose sheet's @row is the coefficient's row)
name = spec.lists(li).name;
x = [];
if ~isKey(st.R(i).lists, name)
    return;
end
L = st.R(i).lists(name);
if ~isempty(outer)
    L = L(arrayfun(@(e) isequal(e.outer, outer), L));
end
if isempty(L)
    return;
end
[~, o] = sort([L.index]);
L = L(o);
inner = find(strcmp({spec.lists.parent}, name));
entries = {};
for e = 1:numel(L)
    [ent, st] = assemble(st, i, spec.lists(li).columns, L(e).vals, name, '');
    if isfield(ent, 'value') && numel(fieldnames(ent)) == 1
        ent = ent.value;
    end
    for c = inner
        [y, st] = listValue(st, i, spec, c, [outer, L(e).index]);
        if ~isempty(y) && isstruct(ent)
            rel = spec.lists(c).name(numel(name)+2:end);
            ent = placePath(ent, strsplit(rel, '.'), y);
        end
    end
    entries{end+1} = ent; %#ok<AGROW>
end
x = ndi.v2.writer.joinEntries(entries);
end

function [fields, st] = valueList(st, i, spec, li, fields)
% a value of several entries (a term assertion's several terms: keywords,
% experimental approaches, study factors; a text statement's several
% texts), given on the value list sheet named as the value cell
% (ndi.v2.writer.columns), one row per entry, in @index order. Each entry
% is read as the cell's main columns are, so its terms are checked against
% the registry and the variable's binding as a one-entry value's are. A row
% gives its value on the main sheet (one entry) or on this sheet, not both.
name = spec.lists(li).name;
L = st.R(i).lists(name);
if isempty(L)
    return;
end
if isfield(fields, spec.valueCell)
    st = refuse(st, i, name, '', '', 'value and list', sprintf(['This row gives its %s on the ' ...
        'main sheet and on the "%s" sheet: give one entry in the main columns, or every entry ' ...
        'on the "%s" sheet.'], spec.valueCell, name, name));
    return;
end
[~, o] = sort([L.index]);
L = L(o);
prefix = [spec.valueCell '.'];
entries = {};
for e = 1:numel(L)
    vals = containers.Map('KeyType', 'char', 'ValueType', 'any');
    ks = keys(L(e).vals);
    for k = 1:numel(ks)
        vals([prefix ks{k}]) = L(e).vals(ks{k});
    end
    if vals.Count == 0
        st = refuse(st, i, name, '@index', L(e).index, 'empty entry', sprintf( ...
            'Entry %d of the "%s" sheet gives no value.', L(e).index, name));
        continue;
    end
    [ent, st] = assemble(st, i, spec.main, vals, name, '');
    if isfield(ent, spec.valueCell)
        entries{end+1} = ent.(spec.valueCell); %#ok<AGROW>
    end
end
if ~isempty(entries)
    fields.(spec.valueCell) = ndi.v2.writer.joinEntries(entries);
end
end

function v = valOr(m, k)
v = '';
if isKey(m, k)
    v = m(k);
end
end

function [t, st] = checkTerm(st, i, t, col, sheet)
node = strtrim(char(t.node));
name = strtrim(char(t.name));
if ~isempty(col.allowed)
    a = col.allowed;
    hit = [];
    if ~isempty(node)
        hit = find(strcmp({a.node}, node), 1);
    elseif ~isempty(name)
        hit = find(strcmp({a.name}, name), 1);
    end
    if isempty(hit)
        % a value outside the fixed list: a staged value widens it, a
        % registered one passes when a staged binding adds it ([adding a
        % value to a fixed list is a widening], Jess Haley, 2026-12-21)
        staged = isempty(node) && ~isempty(name) && ...
            (any(strcmp(st.callLabels, name)) || ~isempty(openListed(st, name)));
        given = struct('node', node, 'name', name);
        if ~staged
            [okReg, filled] = st.ctx.terms(given);
            if okReg
                given = filled;
            end
        end
        [st, ok] = ndi.v2.writer.stagedBindings('value', st, i, listTarget(st, i, col), given, ...
            num2cell(a), sheet, col.term, staged);
        if ~ok
            t = [];
            return;
        end
        if ~staged
            t = struct('node', char(given.node), 'name', char(given.name));
            return;
        end
        % a staged value is a staged term too: on to the staged-term checks
        col.allowed = [];
        [t, st] = checkTerm(st, i, struct('node', '', 'name', name), col, sheet);
        return;
    end
    if ~isempty(name) && ~strcmp(name, a(hit).name)
        st = refuse(st, i, sheet, col.term, [node ' ' name], 'term disagrees', ...
            sprintf('%s: node %s is "%s", not "%s".', col.term, node, a(hit).name, name));
        t = [];
        return;
    end
    t = struct('node', char(a(hit).node), 'name', char(a(hit).name));
    return;
end
[ok, filled, why] = st.ctx.terms(struct('node', node, 'name', name));
if ok
    t = filled;
    return;
end
if isempty(node) && ~isempty(name) && contains(why, 'names several terms; give the node')
    % a name several registered terms share, outside any fixed list: no node
    % is picked for it ([one name per term, per value list], Jess Haley,
    % 2026-12-31; ndi.v2.writer.termCheck)
    st = refuse(st, i, sheet, col.term, name, 'shared name', sprintf('%s: %s.', col.term, why));
    t = [];
    return;
end
fieldPath = col.term;
if ~strcmp(sheet, 'main') && ~strcmp(sheet, col.term) && ~strncmp(col.term, [sheet '.'], numel(sheet) + 1)
    % (a value list entry's term is named by its full path already)
    fieldPath = [sheet '.' col.term];
end
hit = find(strcmp(st.callLabels, name), 1);
listedAt = openListed(st, name);
if isempty(node) && ~isempty(name) && (~isempty(hit) || ~isempty(listedAt))
    % a staged term: written as {node: "", name: <label>} (spec section 10).
    % Staged by this call, or already listed open in the database ([a listed
    % staged term passes], Jess Haley, 2026-12-21)
    if ~isempty(hit)
        given = st.opts.StagedTerms(hit);
    else
        given = st.storedStaged(listedAt);
    end
    [st, s] = stagedEntry(st, name, given);
    rowText = sprintf('%s:%d', st.parts(st.R(i).part).label, st.R(i).row);
    st.staged(s).rows{end+1} = rowText;
    if ~any(strcmp(st.staged(s).fields, fieldPath))
        st.staged(s).fields{end+1} = fieldPath;
    end
    if isKey(st.stagedProblems, name)
        pr = st.stagedProblems(name);
        st = refuse(st, i, sheet, col.term, name, pr.code, sprintf('%s: %s', col.term, pr.sentence));
        t = [];
        return;
    end
    t = struct('node', '', 'name', name);
    return;
end
hint = '';
if ~isempty(name) && isfield(st.ctx, 'similar')
    sim = st.ctx.similar(name);
    if ~isempty(sim)
        hint = [' Registered terms like it: ' strjoin(arrayfun(@(x) sprintf('"%s" (%s, %s match)', ...
            x.name, x.node, x.match), sim, 'UniformOutput', false), '; ') '.'];
    end
end
how = 'Use a registered term, or stage it (StagedTerms: label and definition).';
if ~isempty(node) && ~isempty(hit)
    how = ['A staged term is written with no node: leave .node blank (the candidate node ' ...
           'goes in StagedTerms.node).'];
end
st = refuse(st, i, sheet, col.term, strtrim([node ' ' name]), 'not in registry', ...
    sprintf('%s: %s. %s%s', col.term, why, how, hint));
t = [];
end

function target = listTarget(st, i, col)
% whose fixed list a closed column is: the template's fixed variable's
% (its value narrowed to the variable's listed values), else the field's own
spec = st.parts(st.R(i).part).spec;
target = struct('field', col.term, 'variable', struct('node', '', 'name', ''));
if ~isempty(spec.valueCell) && strncmp(col.term, spec.valueCell, numel(spec.valueCell)) ...
        && ~strcmp(col.term, [spec.valueCell '.aggregate'])
    % (a value's `aggregate` keeps its own list, not the variable's: [a
    % value carries its statistics])
    at = find(strcmp({spec.fixed.path}, 'variable'), 1);
    if ~isempty(at)
        target.field = '';
        target.variable = spec.fixed(at).value;
    end
end
end

function [st, s] = stagedEntry(st, label, given)
% the report's entry for a staged label, made on its first use, with the
% checks a new staging passes (did-schema docs/plans/did_v2_go_forward_class_audit.md,
% Jess Haley, 2026-12-21): [staging an exact match is refused]; [any field
% can take a suggested term] (the registered terms that may match are shown
% and the stager confirms none does, then a term in an existing ontology is
% looked for, and only then is a new term staged); [a listed staged term
% passes] with one definition per label. A problem found here refuses
% every row that uses the label (st.stagedProblems).
s = find(strcmp({st.staged.label}, label), 1);
if ~isempty(s)
    return;
end
opt = @(f) optText(given, f);
sim = struct('node', {}, 'name', {}, 'match', {}, 'via', {});
if isfield(st.ctx, 'similar')
    sim = st.ctx.similar(label);
end
at = openListed(st, label);
listed = ~isempty(at);
search = struct('state', 'not searched', 'ontology', '', 'node', '', 'name', '', 'message', '');
problem = [];
fromCall = any(strcmp(st.callLabels, label));
if listed && fromCall && ~strcmp(strtrim(char(st.storedStaged(at).definition)), strtrim(char(given.definition)))
    % one label, one meaning: the document holds the label alone
    problem = struct('code', 'staged differently', 'sentence', sprintf(['"%s" is already staged in ' ...
        'this database as "%s"; this call stages it as "%s". Use that definition, or stage the new ' ...
        'meaning under another label.'], label, strtrim(char(st.storedStaged(at).definition)), ...
        strtrim(char(given.definition))));
elseif ~listed
    exact = sim(ismember({sim.match}, {'name', 'synonym'}));
    if ~isempty(exact)
        problem = struct('code', 'registered match', 'sentence', sprintf(['"%s" is the %s of the ' ...
            'registered term "%s" (%s): use that term ([staging an exact match is refused]).'], ...
            label, exact(1).match, exact(1).name, exact(1).node));
    elseif ~isempty(sim) && ~confirmed(given, 'no_registered_match')
        problem = struct('code', 'confirm no match', 'sentence', sprintf(['registered terms may ' ...
            'match "%s": %s. Use one, or confirm none does (StagedTerms.no_registered_match = ' ...
            'true).'], label, strjoin(arrayfun(@(x) sprintf('"%s" (%s)', x.name, x.node), sim, ...
            'UniformOutput', false), '; ')));
    else
        search = ontologySearch(st, label, opt('ontology'), opt('node'));
        if any(strcmp(search.state, {'found', 'several found'})) && ~confirmed(given, 'no_ontology_match')
            what = sprintf('the term "%s" (%s)', search.name, search.node);
            if strcmp(search.state, 'several found')
                what = 'more than one term with that label';
            end
            problem = struct('code', 'ontology term found', 'sentence', sprintf(['%s holds %s: ' ...
                'give its node instead of staging a new term, or confirm it is not the meaning ' ...
                '(StagedTerms.no_ontology_match = true).'], search.ontology, what));
        end
    end
end
if ~isempty(problem)
    st.stagedProblems(label) = problem;
end
st.staged(end+1) = struct('label', label, 'definition', strtrim(char(given.definition)), ...
    'ontology', opt('ontology'), 'node', opt('node'), 'listed', listed, ...
    'fields', {{}}, 'rows', {{}}, 'similar', {sim}, 'ontology_search', search);
s = numel(st.staged);
end

function at = openListed(st, label)
% the database's open staged-term row for LABEL ([] when none)
at = [];
for k = 1:numel(st.storedStaged)
    r = st.storedStaged(k);
    if strcmp(strtrim(char(r.label)), label) && ...
            (~isfield(r, 'resolved_node') || isempty(r.resolved_node))
        at = k;
        return;
    end
end
end

function tf = confirmed(given, f)
tf = false;
if isfield(given, f) && ~isempty(given.(f))
    v = given.(f);
    if ischar(v) || isstring(v)
        tf = any(strcmpi(strtrim(char(v)), {'true', 'yes', '1'}));
    else
        tf = logical(v(1));
    end
end
end

function search = ontologySearch(st, label, ontology, node)
% T19's second step: a term in an existing ontology, looked up by label in
% the ontology the stager names (CTX.ontologyLookup: ndi.ontology.lookup)
search = struct('state', 'not searched', 'ontology', ontology, 'node', '', 'name', '', 'message', '');
if ~isempty(node)
    search.state = 'node given';
    return;
end
if isempty(ontology)
    search.message = 'no ontology named (StagedTerms.ontology)';
    return;
end
if ~isfield(st.ctx, 'ontologyLookup')
    search.state = 'no lookup';
    return;
end
r = st.ctx.ontologyLookup(ontology, label);
search.state = r.state;
search.node = r.node;
search.name = r.name;
search.message = r.message;
end

function v = optText(s, f)
v = '';
if isfield(s, f) && ~isempty(s.(f))
    v = strtrim(char(s.(f)));
end
end

function [fields, st] = deriveStatistics(st, i, spec, fields)
% each statistics entry's canonical number from its source number and unit,
% converted on its own unit like the value ([a value carries its
% statistics]: "its own unit, checked like a condition's"; [a confidence
% interval is two entries]: "Each limit is converted on its unit like the
% value"), by the rule of did2.convert.toCanonical's 'Statistics' through
% CTX.toCanonical: a count is not converted and has no unit; a
% source_numeric with a source_unit converts for the value kind, else to
% the unit's own canonical unit; a source_numeric with no unit is a
% unitless statistic (numeric is the number as written); an entry that
% gives only numeric (and its unit) is kept. An entry giving numeric and
% source_numeric must agree. A unit that does not convert is refused, and
% so is a unit that converts with an offset (kelvin, degree Fahrenheit:
% did2.convert.toCanonical's 'offsetStatistic' refusal, VH-Lab/DID-matlab#779),
% unless the entry gives its numeric in the canonical unit too: a spread
% takes the factor alone, a level the offset too, and an entry does not say
% which. The value itself (a mean, the cell's `aggregate`) converts with
% its offset as any value does (deriveCanonical).
%
% A list entry inside the value cell may carry its own `statistics` too: a
% fit coefficient's ([a value carries its statistics]: "Fit coefficients
% take the same `statistics`", settling the standard-error part of [fit
% coefficients carry their uncertainty]; did-schema value/model_fit.json
% `coefficients.statistics`, "`unit` its own"; VH-Lab/NDI-matlab#1500).
% Each such entry converts by the same rule on its own unit, to that
% unit's canonical unit (a coefficient has no value kind of its own).
if isempty(spec.valueCell) || ~isfield(fields, spec.valueCell)
    return;
end
cellv = fields.(spec.valueCell);
if ~isstruct(cellv) || ~isscalar(cellv)
    return;
end
kind = spec.valueKind;
if isempty(kind) && isfield(spec, 'valueCellKind')
    kind = spec.valueCellKind;
end
if isfield(cellv, 'statistics') && ~isempty(cellv.statistics) && isstruct(cellv.statistics)
    [out, st, ok] = convertStatistics(st, i, cellv.statistics, kind, ...
        [spec.valueCell '.statistics'], '');
    if ~ok
        return;
    end
    cellv.statistics = out;
end
[cellv, st, ok] = entryStatistics(st, i, cellv, spec.valueCell);
if ~ok
    return;
end
fields.(spec.valueCell) = cellv;
end

function [v, st, ok] = entryStatistics(st, i, v, path)
% the `statistics` of every list entry inside the struct V (at PATH), at
% any depth (a named calculator's fit list, then its coefficients),
% converted on their own units; V's own `statistics` is its caller's
ok = true;
names = fieldnames(v);
for f = 1:numel(names)
    name = names{f};
    if strcmp(name, 'statistics')
        continue;
    end
    x = v.(name);
    if ~isstruct(x) || isempty(x)
        continue;
    end
    sub = [path '.' name];
    for k = 1:numel(x)
        e = x(k);
        if isfield(e, 'statistics') && ~isempty(e.statistics) && isstruct(e.statistics)
            [out, st, ok] = convertStatistics(st, i, e.statistics, '', [sub '.statistics'], ...
                sprintf('%s(%d): ', sub, k));
            if ~ok
                return;
            end
            e.statistics = out;
        end
        [e, st, ok] = entryStatistics(st, i, e, sub);
        if ~ok
            return;
        end
        x(k) = e;
    end
    v.(name) = x;
end
end

function [out, st, ok] = convertStatistics(st, i, entries, kind, sheet, where)
% ENTRIES (a statistics list) with each entry's canonical number derived
% for the value kind KIND ('' for an entry's own unit); refusals name SHEET
% and, before "Statistic k", WHERE
ok = false;
out = [];
for k = 1:numel(entries)
    e = entries(k);
    if hasLeaf(e, 'source_numeric') && ~hasLeaf(e, 'count')
        src = e.source_numeric;
        if ~isnumeric(src)
            st = refuse(st, i, sheet, 'source_numeric', src, 'wrong type', ...
                sprintf('%sStatistic %d: source_numeric is not a number.', where, k));
            return;
        end
        if hasLeaf(e, 'source_unit')
            [v, u, c] = st.ctx.toCanonical(src, e.source_unit, kind);
            if isempty(c.factor) && strcmp(c.identifier, 'did2:convert:toCanonical:wrongKind')
                % registered and convertible, not to the value kind's
                % unit: the entry's unit is its own
                [v, u, c] = st.ctx.toCanonical(src, e.source_unit, '');
            end
            if isempty(c.factor)
                if hasLeaf(e, 'numeric')
                    % nothing to check against: the numeric (and unit)
                    % given are kept, as a value's canonical column is
                    out = keepEntry(out, e);
                    continue;
                end
                st = refuse(st, i, sheet, 'source_unit', termText(e.source_unit), 'no conversion', ...
                    sprintf(['%sStatistic %d: no conversion for its source_unit %s: %s. Give numeric ' ...
                    'with its unit directly.'], where, k, termText(e.source_unit), c.reason));
                return;
            end
            if ~isempty(c.factor) && isfield(c, 'offset') && ~isempty(c.offset) && c.offset ~= 0
                % a unit with an offset (kelvin, degree Fahrenheit), as
                % did2.convert.toCanonical's 'Statistics' refuses it
                % (did2:convert:toCanonical:offsetStatistic): a spread (a
                % standard deviation, a standard error) converts with the
                % factor alone, a level (a confidence limit) with the
                % offset too, and the entry does not say which. Nothing is
                % guessed: ctx.toCanonical applied the offset, so its number
                % is not used
                if hasLeaf(e, 'numeric')
                    % the numeric (and unit) given are kept, as for a unit
                    % with no conversion
                    out = keepEntry(out, e);
                    continue;
                end
                st = refuse(st, i, sheet, 'source_unit', termText(e.source_unit), 'offset statistic', ...
                    sprintf(['%sStatistic %d: its source_unit %s converts with an offset (%g), and a ' ...
                    'statistic does not say whether it is a spread (factor only: a standard deviation, ' ...
                    'a standard error) or a level (factor and offset: a confidence limit). Give numeric ' ...
                    'with its unit in the canonical unit (did2:convert:toCanonical:offsetStatistic).'], ...
                    where, k, termText(e.source_unit), c.offset));
                return;
            end
            if isstruct(c.source_unit) && ~isempty(c.source_unit)
                e.source_unit = c.source_unit;
            end
        else
            v = double(src);   % a unitless statistic
            u = [];
        end
        if hasLeaf(e, 'numeric') && (numel(e.numeric) ~= numel(v) || ...
                any(abs(double(e.numeric(:)) - v(:)) > 1e-9 * max(1, abs(v(:)))))
            st = refuse(st, i, sheet, 'numeric', e.numeric, 'disagree', sprintf( ...
                '%sStatistic %d: numeric does not agree with source_numeric in its source_unit.', where, k));
            return;
        end
        e.numeric = v;
        if ~isempty(u)
            e.unit = u;
        end
    end
    out = keepEntry(out, e);
end
ok = true;
end

function out = keepEntry(out, e)
if isempty(out)
    out = e;
else
    % appendStruct moved to joinEntries (#1540); join through it.
    out = ndi.v2.writer.joinEntries([num2cell(out), {e}]);
end
end

function tf = hasLeaf(e, name)
tf = isfield(e, name) && ~isempty(e.(name)) ...
    && ~(isstruct(e.(name)) && isscalar(e.(name)) && isempty(fieldnames(e.(name))));
end

function t = termText(u)
t = '';
if isstruct(u) && isfield(u, 'name')
    t = char(u.name);
end
end

function [fields, st] = deriveCanonical(st, i, spec, fields)
% a value cell's canonical number from source_numeric and source_unit
% (spec section 9.1), through did2.convert.toCanonical (CTX.toCanonical):
% the registry's canonical_unit and factor, into the canonical column the
% unit converts to ([units convert through the registry], Jess Haley,
% 2026-12-21); a unit that converts to another quantity is refused. A row
% that gives the canonical column too is checked against its source number
% and unit, and refused when they disagree.
if isempty(spec.valueCell) || ~isfield(fields, spec.valueCell)
    return;
end
cellv = fields.(spec.valueCell);
canon = spec.main(~cellfun(@isempty, {spec.main.derived_from}));
leaves = cell(1, numel(canon));
given = false;
for k = 1:numel(canon)
    leaves{k} = canon(k).path(numel(spec.valueCell)+2:end);
    given = given || isfield(cellv, leaves{k});
end
if ~isfield(cellv, 'source_numeric')
    return;
end
% the kind the cell's units convert against: the row's value kind, else
% (a named calculator) the value kind that declares the cell
kind = spec.valueKind;
if isempty(kind) && isfield(spec, 'valueCellKind')
    kind = spec.valueCellKind;
end
if given
    % both given: they must agree
    if ~isfield(cellv, 'source_unit') || ~isnumeric(cellv.source_numeric)
        return;
    end
    [leaf, value, code, sentence] = ndi.v2.writer.canonicalValue(cellv.source_numeric, ...
        cellv.source_unit, kind, spec.valueCell, leaves, st.ctx.toCanonical);
    if strcmp(code, 'no conversion')
        % nothing to check against: the canonical column is what was given
        return;
    end
    if isempty(code)
        [code, sentence] = ndi.v2.writer.canonicalAgreement(cellv, spec.valueCell, leaf, value);
    end
    if strcmp(code, 'wrong unit') && isPixelLength(cellv, kind)
        [ok, why, given] = scaleDerivedShape(cellv, spec.valueCell, leaves);
        if ok
            % a length counted in pixels and given in metres: checked
            % against the image scale it names once its edges are
            % resolved (checkScaleDerived)
            st.R(i).scaleDerived = struct('cell', spec.valueCell, 'leaf', given, 'value', cellv, ...
                'sentence', sentence);
            return;
        end
        sentence = [sentence ' ' why];
    end
    if ~isempty(code)
        st = refuse(st, i, 'main', [spec.valueCell '.source_unit'], cellv.source_unit, code, sentence);
    end
    return;
end
if isempty(canon)
    st = refuse(st, i, 'main', [spec.valueCell '.source_numeric'], cellv.source_numeric, 'canonical needed', ...
        sprintf('%s has no canonical column to derive from source_numeric.', spec.valueCell));
    return;
end
if ~isfield(cellv, 'source_unit') || ~isnumeric(cellv.source_numeric)
    st = refuse(st, i, 'main', [spec.valueCell '.source_unit'], '', 'canonical needed', ...
        sprintf('%s: give %s, or a numeric source_numeric with its source_unit.', spec.valueCell, ...
        strjoin({canon.path}, ' or ')));
    return;
end
[leaf, value, code, sentence] = ndi.v2.writer.canonicalValue(cellv.source_numeric, ...
    cellv.source_unit, kind, spec.valueCell, leaves, st.ctx.toCanonical);
if ~isempty(code)
    st = refuse(st, i, 'main', [spec.valueCell '.source_unit'], cellv.source_unit, code, sentence);
    return;
end
cellv.(leaf) = value;
fields.(spec.valueCell) = cellv;
end

% ---- a length derived from an image scale --------------------------
% Jess Haley, 2026-12-31: a length counted in pixels (a bacterial patch's
% radius) is written in metres (the pixel count times the image's scale),
% marked approximate, with the source in pixels. The writer accepts a
% length in metres whose source_unit is pixel (om:pixel) when the value is
% marked approximate AND names the image scale it used; every other source
% unit that does not convert stays refused.
%
% Builder's choice: the value names its scale by the statement's
% `coordinate_system_id`: the image's coordinate system (the pixel grid,
% ndi.setup.conv.haley.geometryDocuments), whose axes' `spacing` is the
% length of one pixel. The axes must share one spacing in metres, and the
% value must be source_numeric times that spacing (within a relative 1e-9,
% as ndi.v2.writer.canonicalAgreement), so the scale named is the scale
% used.

function tf = isPixelLength(cellv, kind)
% a length cell whose source_unit is the pixel count unit
tf = strcmp(char(kind), 'length') && isfield(cellv, 'source_unit') && ...
    isstruct(cellv.source_unit) && isscalar(cellv.source_unit) && ...
    isfield(cellv.source_unit, 'node') && strcmp(strtrim(char(cellv.source_unit.node)), 'om:pixel');
end

function [ok, why, leaf] = scaleDerivedShape(cellv, cellName, leaves)
% the value's own half of the rule: a number in its canonical column
% (LEAF, metres), a number of pixels, and approximate true
ok = false;
leaf = '';
why = sprintf(['A length counted in pixels is written in metres only when it is marked ' ...
    'approximate (%s.approximate true) and names the image scale it used (coordinate_system_id: ' ...
    'the image''s coordinate system, whose axes'' spacing is one pixel).'], char(cellName));
given = leaves(cellfun(@(l) isfield(cellv, l), leaves));
if numel(given) ~= 1 || ~isnumeric(cellv.(given{1})) || ~isnumeric(cellv.source_numeric)
    return;
end
if ~isfield(cellv, 'approximate') || isempty(cellv.approximate) || ...
        ~(islogical(cellv.approximate) || isnumeric(cellv.approximate)) || ...
        ~isscalar(cellv.approximate) || ~logical(cellv.approximate)
    why = sprintf('%s is not marked approximate. %s', char(cellName), why);
    return;
end
ok = true;
why = '';
leaf = given{1};
end

function st = checkScaleDerived(st, i)
sd = st.R(i).scaleDerived;
cellv = sd.value;
column = [sd.cell '.source_unit'];
rule = sprintf(['A length counted in pixels is written in metres only when it is marked ' ...
    'approximate and names the image scale it used (coordinate_system_id: the image''s ' ...
    'coordinate system, whose axes'' spacing is one pixel).']);
edges = st.R(i).edges;
at = [];
if ~isempty(edges)
    at = find(strcmp(edges(:, 1), 'coordinate_system_id'), 1);
end
if isempty(at)
    st = refuse(st, i, 'main', column, cellv.source_unit, 'wrong unit', ...
        sprintf('%s %s This row names no coordinate system.', sd.sentence, rule));
    return;
end
csId = edges{at, 2};
[spacing, why] = pixelSpacing(st, csId);
if ~isempty(why)
    st = refuse(st, i, 'main', column, cellv.source_unit, 'wrong unit', ...
        sprintf('%s %s The coordinate system %s %s', sd.sentence, rule, csId, why));
    return;
end
[code, sentence] = ndi.v2.writer.canonicalAgreement(cellv, sd.cell, sd.leaf, ...
    double(cellv.source_numeric) * spacing);
if ~isempty(code)
    st = refuse(st, i, 'main', column, cellv.source_unit, code, sprintf( ...
        '%s (the coordinate system %s gives one pixel = %s m)', sentence, csId, mat2str(spacing, 15)));
end
end

function [spacing, why] = pixelSpacing(st, csId)
% the one spacing, in metres, of the axes of the coordinate system CSID
% (a row of this call, else stored); WHY says what is wrong ('' when fine)
spacing = [];
why = '';
doc = [];
if isKey(st.idIndex, csId)
    doc = st.R(st.idIndex(csId)).body;
end
if isempty(doc)
    doc = st.ctx.get(csId);
end
if isempty(doc) || ~isstruct(doc)
    why = 'is not a document of this call or the store.';
    return;
end
if ~any(strcmp(bodyChain(doc), 'coordinate_system'))
    why = 'is not a coordinate_system.';
    return;
end
axesList = ndi.v2.blockOf(doc, 'coordinate_system', 'axes', []);
if isempty(axesList) && isfield(doc, 'axes')
    axesList = doc.axes;
end
if iscell(axesList)
    axesList = [axesList{:}];
end
if isempty(axesList) || ~isstruct(axesList) || ~isfield(axesList, 'spacing')
    why = 'gives no axes with a spacing.';
    return;
end
m = zeros(1, numel(axesList));
for k = 1:numel(axesList)
    sp = axesList(k).spacing;
    if ~isstruct(sp) || ~isscalar(sp) || ~isfield(sp, 'meters') || ~isnumeric(sp.meters) || ...
            ~isscalar(sp.meters) || ~isfinite(sp.meters) || sp.meters <= 0
        why = sprintf('gives axis %d no spacing in metres.', k);
        return;
    end
    m(k) = double(sp.meters);
end
if any(abs(m - m(1)) > 1e-9 * m(1))
    why = sprintf(['gives its axes different spacings (%s m): a length counted in pixels has no ' ...
        'one scale there.'], mat2str(m, 15));
    return;
end
spacing = m(1);
end

% ---- entities -------------------------------------------------------

function st = entityKey(st, i, spec, fields)
if ~isfield(fields, 'local_identifier') || isempty(fields.local_identifier)
    st = refuse(st, i, 'main', 'local_identifier', '', 'missing key', ...
        'Every entity row needs a local_identifier ([every entity row has a local identifier]).');
    return;
end
if isempty(st.R(i).typeNode)
    st = refuse(st, i, 'main', 'entity_type', '', 'missing key', 'The entity''s type is not given.');
    return;
end
local = strtrim(fields.local_identifier);
st.R(i).local = local;
if needsSession(st, i)
    if ~isKey(st.R(i).vals, 'session')
        st = refuse(st, i, 'main', 'session', '', 'missing key', ...
            'This entity is keyed by its owning session: give the session''s local_identifier.');
        return;
    end
    [sid, st] = resolveLocal(st, i, 'main', 'session', st.R(i).vals('session'), '', {'entity'});
    if isempty(sid)
        return;
    end
    st.R(i).scope = sid;
    if isKey(st.R(i).vals, 'epoch') && ~isempty(st.R(i).vals('epoch'))
        st = rowEpoch(st, i);
        if st.R(i).refused
            return;
        end
    end
else
    st.R(i).scope = st.ctx.scopeId;
end
key = struct('kind', 'entity', 'scope', st.R(i).scope, 'local_identifier', local);
st.R(i).keyText = ndi.v2.writer.canonicalJson(key);
ix = [st.R(i).scope '|' local];
if isKey(st.entityIndex, ix)
    j = st.entityIndex(ix);
    st = refuse(st, i, 'main', 'local_identifier', local, 'duplicate', ...
        sprintf('Rows %d and %d have the same key.', st.R(j).row, st.R(i).row));
    st = refuse(st, j, 'main', 'local_identifier', local, 'duplicate', ...
        sprintf('Rows %d and %d have the same key.', st.R(j).row, st.R(i).row));
    return;
end
sessionArg = '';
if needsSession(st, i)
    sessionArg = st.R(i).scope;
end
found = st.ctx.findLocal(local, sessionArg);
if numel(found) > 1
    st = refuse(st, i, 'main', 'local_identifier', local, 'ambiguous', ...
        sprintf('%d stored entities have local_identifier "%s" in this scope.', numel(found), local));
    return;
end
[own, st, stop] = ownDatasetRecord(st, i, local, found);
if stop
    return;
end
if ~isempty(own)
    % the dataset's own record (Haley import decision #109c): its id is the
    % dataset's, not one minted from its key
    id = own;
    st = lookupStored(st, i, id);
elseif isempty(found)
    id = ndi.v2.writer.mintId('entity', st.R(i).keyText);
else
    id = char(found(1).id);
    st = lookupStored(st, i, id);
    storedType = '';
    if isfield(st.R(i).stored.body, 'entity_type')
        storedType = char(st.R(i).stored.body.entity_type.node);
    end
    if ~strcmp(storedType, st.R(i).typeNode)
        st = refuse(st, i, 'main', 'entity_type', st.R(i).typeNode, 'type differs', ...
            sprintf('The stored entity "%s" is of type %s, not %s.', local, storedType, st.R(i).typeNode));
        return;
    end
end
st = checkGivenId(st, i, id);
st.R(i).id = id;
st.entityIndex(ix) = i;
st.idIndex(id) = i;
if strcmp(st.opts.Mode, 'retract')
    return;
end
[body, code, msg] = st.ctx.build(st.parts(st.R(i).part).spec, fields, cell(0, 3), id, st.ctx.now, [], ...
    ndi.v2.writer.stagedBindings('scope', st));
if ~isempty(code)
    st = refuse(st, i, 'main', '', '', 'invalid', msg);
    return;
end
st.R(i).body = body;
end

function [own, st, stop] = ownDatasetRecord(st, i, local, found)
% the dataset's own id when row I, a Data Set entity row written into a
% dataset (CTX.datasetId), is the dataset's own record; '' otherwise.
% ndi.setup.conv.haley import_V2_decisions.md #109 (c) (Jess Haley,
% 2026-10-20): "the dataset entity is the dataset folder's own record" and
% "that entity's `base.id` IS the session id"; ndi.setup.V2.createDataset:
% "A `dataset` entity with another id is an error". So writing the dataset
% entity row into a dataset folder never makes a second dataset record.
% Builder's choice: the row is the dataset's own record unless it is
% another Data Set (a reference dataset, a gene list's annotation: [gene-list
% history entities]), known as one when a stored Data Set entity other
% than the record holds its local_identifier, or when the record already
% holds another local_identifier. The record, when stored, must be a Data
% Set entity: the writer does not change a record's class. One row of a
% call at most is the record. STOP: the row is refused here.
own = '';
stop = false;
did = '';
if isfield(st.ctx, 'datasetId')
    did = char(st.ctx.datasetId);
end
if isempty(did) || ~strcmp(st.R(i).typeNode, datasetTypeOf(st.ctx))
    return;
end
if ~isempty(found) && ~any(strcmp({found.id}, did))
    return;   % another Data Set, found again by its local_identifier
end
b = st.ctx.get(did);
if ~isempty(b)
    isDs = isfield(b, 'document_class') && strcmp(char(b.document_class.class_name), 'entity') ...
        && isfield(b, 'entity_type') && isstruct(b.entity_type) ...
        && strcmp(char(b.entity_type.node), datasetTypeOf(st.ctx));
    if ~isDs
        cls = '';
        if isfield(b, 'document_class')
            cls = char(b.document_class.class_name);
        end
        st = refuse(st, i, 'main', 'entity_type', st.R(i).typeNode, 'record class', sprintf( ...
            ['The dataset''s own record (%s) is a %s document, not a Data Set entity: the ' ...
             'dataset entity is that record (#109c), and the writer does not change a ' ...
             'record''s class.'], did, cls));
        stop = true;
        return;
    end
    if isfield(b, 'local_identifier') && ~isempty(strtrim(char(b.local_identifier))) ...
            && ~strcmp(strtrim(char(b.local_identifier)), local)
        return;   % the record holds another local_identifier: this row is a reference Data Set
    end
end
if isKey(st.idIndex, did)
    j = st.idIndex(did);
    st = refuse(st, i, 'main', 'local_identifier', local, 'duplicate', sprintf(['Rows %d and %d ' ...
        'would both be the dataset''s own record (%s); a dataset has one. A reference Data ' ...
        'Set is written once the record holds its own local_identifier.'], st.R(j).row, st.R(i).row, did));
    stop = true;
    return;
end
own = did;
end

function t = datasetTypeOf(ctx)
% the Data Set entity type (NCIT:C47824), compared by node ([vocabulary nodes])
t = 'NCIT:C47824';
if isfield(ctx, 'datasetType') && ~isempty(ctx.datasetType)
    t = char(ctx.datasetType);
end
end

function st = rowEpoch(st, i)
% the epoch an entity row's `epoch` column names: a recording epoch of the
% row's session, given by its local_identifier (epochs are keyed by their
% session: [recording epochs are keyed by session], Jess Haley, 2026-12-27)
local = st.R(i).vals('epoch');
[eid, st] = resolveLocal(st, i, 'main', 'epoch', local, st.R(i).scope, {'entity'});
if isempty(eid)
    return;
end
epochType = epochTypeOf(st.ctx);
node = '';
if isKey(st.idIndex, eid)
    node = st.R(st.idIndex(eid)).typeNode;
else
    b = st.ctx.get(eid);
    if isstruct(b) && isfield(b, 'entity_type') && isstruct(b.entity_type)
        node = char(b.entity_type.node);
    end
end
if ~strcmp(node, epochType)
    st = refuse(st, i, 'main', 'epoch', local, 'not an epoch', sprintf( ...
        '"%s" is an entity of type %s, not a recording epoch (%s).', local, node, epochType));
    return;
end
st.R(i).unit = eid;
st.R(i).unitLocal = local;
end

function st = checkGivenId(st, i, id)
if ~isempty(st.R(i).givenId) && ~strcmp(st.R(i).givenId, id)
    st = refuse(st, i, 'main', 'id', st.R(i).givenId, 'id disagrees', ...
        sprintf('The row gives id %s, but its key finds %s.', st.R(i).givenId, id));
end
end

function st = lookupStored(st, i, id)
b = st.ctx.get(id);
if isempty(b)
    st.R(i).stored = [];
    return;
end
st.R(i).stored = struct('body', b, 'version', st.ctx.currentVersion(id), ...
    'retracted', isfield(b, 'retracted') && ~isempty(b.retracted) && logical(b.retracted));
end

% ---- edges ----------------------------------------------------------

function st = resolveEdges(st, i, spec)
edgeCols = spec.main(strcmp({spec.main.role}, 'edge'));
out = cell(0, 3);
for k = 1:numel(edgeCols)
    e = edgeCols(k);
    triples = edgeCells(st, i, spec, e);
    for t = 1:size(triples, 1)
        [id, st] = resolveOne(st, i, e, triples(t, :));
        if isempty(id)
            continue;
        end
        version = [];
        if e.pinned
            version = pinVersion(st, id);
        end
        out(end+1, :) = {e.edge, id, version}; %#ok<AGROW>
    end
    if e.required && ~any(strcmp(out(:, 1), e.edge)) && ~st.R(i).refused
        st = refuse(st, i, 'main', e.edge, '', 'missing edge', ...
            sprintf('%s is required: give %s, or the target''s local_identifier.', e.edge, e.edge));
    end
end
st.R(i).edges = out;
end

function triples = edgeCells(st, i, spec, e)
% {sheet, idValue, localValue, sessionValue} per target of edge E
cols = spec.main(strcmp({spec.main.edge}, e.edge));
names = {cols.path};
get = @(m, role) valOr(m, pick(names, {cols.role}, role));
triples = cell(0, 4);
v = st.R(i).vals;
if ~isempty(get(v, 'edge')) || ~isempty(get(v, 'edge_local'))
    triples(end+1, :) = {'main', get(v, 'edge'), get(v, 'edge_local'), get(v, 'edge_session')};
end
if e.multiple && isKey(st.R(i).lists, e.edge)
    L = st.R(i).lists(e.edge);
    [~, o] = sort([L.index]);
    L = L(o);
    for k = 1:numel(L)
        triples(end+1, :) = {e.edge, get(L(k).vals, 'edge'), get(L(k).vals, 'edge_local'), ...
            get(L(k).vals, 'edge_session')}; %#ok<AGROW>
    end
end
end

function p = pick(names, roles, role)
p = '';
at = find(strcmp(roles, role), 1);
if ~isempty(at)
    p = names{at};
end
end

function [id, st] = resolveOne(st, i, e, t)
sheet = t{1};
idv = t{2};
local = t{3};
sess = t{4};
id = '';
if ~isempty(idv)
    [ok, st] = checkTarget(st, i, sheet, e.edge, idv, e.targets);
    if ~ok
        return;
    end
    id = idv;
end
if ~isempty(local)
    sid = '';
    if ~isempty(sess)
        [sid, st] = resolveLocal(st, i, sheet, [baseOf(e.edge) '_session'], sess, '', {'entity'});
        if isempty(sid)
            id = '';
            return;
        end
    end
    [lid, st] = resolveLocal(st, i, sheet, baseOf(e.edge), local, sid, e.targets);
    if isempty(lid)
        id = '';
        return;
    end
    if ~isempty(id) && ~strcmp(id, lid)
        st = refuse(st, i, sheet, e.edge, idv, 'edge disagrees', ...
            sprintf('%s is %s but %s "%s" is %s.', e.edge, id, baseOf(e.edge), local, lid));
        id = '';
        return;
    end
    id = lid;
end
end

function b = baseOf(edge)
b = regexprep(edge, '_id$', '');
end

function [id, st] = resolveLocal(st, i, sheet, column, local, sessionId, targets)
% the one entity with LOCAL in its scope (spec 5.2), in the call or stored
id = '';
if ~any(strcmp(targets, 'entity'))
    st = refuse(st, i, sheet, column, local, 'wrong target class', ...
        sprintf('%s cannot be given by local_identifier: it does not point at an entity.', column));
    return;
end
scope = sessionId;
if isempty(scope)
    scope = st.ctx.scopeId;
end
hits = {};
ix = [scope '|' local];
if isKey(st.entityIndex, ix)
    j = st.entityIndex(ix);
    if ~st.R(j).refused
        hits{end+1} = st.R(j).id;
    end
end
found = st.ctx.findLocal(local, sessionId);
for k = 1:numel(found)
    if ~any(strcmp(hits, char(found(k).id)))
        hits{end+1} = char(found(k).id); %#ok<AGROW>
    end
end
where = 'the dataset (organisms, sessions and the dataset-level kinds)';
if ~isempty(sessionId)
    where = sprintf('session %s', sessionId);
end
if isempty(hits)
    hint = '';
    if isempty(sessionId) && ~strcmp(column, 'session') && ~endsWith(column, '_session')
        % a per-epoch fact names its epoch by session + epoch name ([epochs
        % from a table], Jess Haley, 2026-12-27): a bare epoch name is
        % looked for among the dataset-keyed entities only
        hint = sprintf([' A recording epoch, or another entity keyed by its session, is named ' ...
            'with its session too: give %s_session.'], column);
    end
    st = refuse(st, i, sheet, column, local, 'unresolved', sprintf( ...
        'No entity has local_identifier "%s" in %s.%s', local, where, hint));
    return;
end
if numel(hits) > 1
    st = refuse(st, i, sheet, column, local, 'ambiguous', sprintf( ...
        '%d entities have local_identifier "%s" in %s.', numel(hits), local, where));
    return;
end
[ok, st] = checkTarget(st, i, sheet, column, hits{1}, targets);
if ok
    id = hits{1};
end
end

function [ok, st] = checkTarget(st, i, sheet, column, id, targets)
ok = false;
if isKey(st.idIndex, id)
    j = st.idIndex(id);
    chain = st.parts(st.R(j).part).spec.chain;
    if ~any(ismember(targets, chain)) && ~any(strcmp(targets, 'document'))
        st = refuse(st, i, sheet, column, id, 'wrong target class', ...
            sprintf('%s points at a %s, which it does not allow (%s).', column, chain{end}, strjoin(targets, ', ')));
        return;
    end
    ok = true;
    return;
end
b = st.ctx.get(id);
if isempty(b)
    st = refuse(st, i, sheet, column, id, 'unresolved', sprintf('No document has id %s.', id));
    return;
end
chain = bodyChain(b);
if ~any(ismember(targets, chain)) && ~any(strcmp(targets, 'document'))
    st = refuse(st, i, sheet, column, id, 'wrong target class', ...
        sprintf('%s points at a %s, which it does not allow (%s).', column, chain{1}, strjoin(targets, ', ')));
    return;
end
if isfield(b, 'retracted') && ~isempty(b.retracted) && logical(b.retracted)
    reason = '';
    if isfield(b, 'version_reason')
        reason = char(b.version_reason);
    end
    st = refuse(st, i, sheet, column, id, 'target retracted', ...
        sprintf('%s points at %s, which is retracted: "%s".', column, id, reason));
    return;
end
ok = true;
end

function c = bodyChain(b)
c = {};
if isfield(b, 'document_class')
    dc = b.document_class;
    c = {char(dc.class_name)};
    if isfield(dc, 'superclasses') && ~isempty(dc.superclasses)
        sc = dc.superclasses;
        if iscell(sc)
            sc = [sc{:}];
        end
        c = [c, arrayfun(@(s) char(s.class_name), reshape(sc, 1, []), 'UniformOutput', false)];
    end
end
end

function v = pinVersion(st, id)
% a provenance edge pins the version it used ([documents are versioned] (iv))
if isKey(st.idIndex, id)
    j = st.idIndex(id);
    if ~isempty(st.R(j).stored)
        v = st.R(j).stored.version;   % may become +1 if that row changes; see NOTES
    else
        v = 1;
    end
    return;
end
v = st.ctx.currentVersion(id);
end

% ---- keys -----------------------------------------------------------

function fields = asDid2BuildWrites(spec, fields)
% the one field did2.build writes when it is not given: a directed
% relation's `order`, which did2.build.directedRelation writes as -1, the
% schema's blank ("-1 (the blank) means unordered", directed_relation.json),
% when no 'Order' is given. Every other optional field did2.build leaves out
% when it is not given (did2.build.document, fillBlock; fillField: "sub-fields
% that are not given are LEFT OUT"), and so does the writer. So a relation
% the writer writes with no order is stored as did2.build writes it, and a
% re-write of a did2.build relation is unchanged. A blank cell gives the
% blank, never the stored value (spec section 6.1: a row is the whole
% document).
if strcmp(spec.className, 'directed_relation') && ...
        (~isfield(fields, 'order') || isempty(fields.order))
    fields.order = -1;
end
end

function key = keyOf(body, spec)
% the natural key of a statement or relation, read from a built or stored
% body (spec section 4; [a statement key includes its conditions and value
% links]; [order is never part of a relation key]; [a calculation key
% includes its inputs and parameters]; [calculation inputs are ordered])
key = struct('classes', {sort(bodyChain(body))});
switch spec.kind
    case 'statement'
        key.entity = edgeTarget(body, 'entity_id');
        key.variable = termKey(fieldOf(body, 'variable'));
        key.method = edgeTargets(body, 'method_id');
        if isempty(key.method)
            m = fieldOf(body, 'method');
            if isstruct(m) && isfield(m, 'term')
                key.method = termKey(m.term);
            end
        end
        key.time = edgeTargets(body, 'time_reference_id');
        if isempty(key.time)
            tr = fieldOf(body, 'time_reference');
            frames = sort(edgeTargets(body, 'frame_id'));
            if ~isempty(tr) || ~isempty(frames)
                key.time = struct('frames', {frames}, 'inline', ndi.v2.writer.canonicalJson(normal(tr)));
            end
        end
        conds = fieldOf(body, 'conditions');
        cj = {};
        for k = 1:numel(conds)
            if iscell(conds)
                cj{end+1} = ndi.v2.writer.canonicalJson(normal(conds{k})); %#ok<AGROW>
            else
                cj{end+1} = ndi.v2.writer.canonicalJson(normal(conds(k))); %#ok<AGROW>
            end
        end
        key.conditions = sort(cj);
        links = struct();
        for k = 1:numel(spec.identifyingEdges)
            links.(spec.identifyingEdges{k}) = edgeTargets(body, spec.identifyingEdges{k});
        end
        key.links = links;
        % [ingest observation per probe]: an epoch's recording observations
        % are one per probe, and two probes on one subject record the same
        % variable at the same time, so the instrument tells them apart, as
        % migration keys them (DID-matlab resolveEpochProbemap: the
        % subject_id, instrument_id, class triple). Keyed only when given,
        % so the key (and the id minted from it) of a statement with no
        % instrument is what it was.
        inst = edgeTargets(body, 'instrument_id');
        if ~isempty(inst)
            key.instrument = sort(inst);
        end
        % [a value carries its statistics] (Jess Haley, 2026-12-27): the
        % value's `aggregate` (mean, median, maximum, ...) is part of the
        % key, so the mean and the median of one thing are two statements;
        % its `statistics` (a standard deviation, a sample size) are
        % content, so a changed one is a new version of the same statement.
        % Compared by node, as every term is. Keyed only when given, so a
        % single measurement's key (and the id minted from it) is what it
        % was before the field existed.
        if isfield(spec, 'valueCell') && ~isempty(spec.valueCell)
            vc = fieldOf(body, spec.valueCell);
            if isstruct(vc) && ~isempty(vc) && isfield(vc, 'aggregate')
                agg = termKey(vc(1).aggregate);
                if ~isempty(agg)
                    key.aggregate = agg;
                end
            end
            if numel(vc) > 1 && isstruct(spec.lists) && isfield(spec.lists, 'name') ...
                    && any(strcmp({spec.lists.name}, spec.valueCell))
                % a value of several entries (a value list sheet: keywords,
                % study factors) is part of the key, in the order given
                % unless the schema declares the cell unordered; a value of
                % one entry is not, so its key (and id) is what it was. Only
                % a cell with a value list sheet: a quantity keeps its key
                key.value = valueListKey(vc, spec);
            end
            % Builder's choice: a series (a quantity whose canonical field
            % and source_numeric hold one number per position, did-schema
            % did_v2_numeric_shape_plan.md: "a series is ONE cell") is a
            % value of one entry, so it is not in the key, as one number is
            % not: a corrected reading is a new version of the same
            % statement (ndi.v2.writer.columns, '<type> series')
        end
        if any(strcmp(bodyChain(body), 'calculation'))
            % [a calculation key includes its inputs and parameters] (Jess
            % Haley, 2026-12-27): two calculations of one variable about
            % one entity that differ in what they were computed from, or in
            % a setting of the method, are two documents. The inputs are
            % keyed in the order given, not sorted ([calculation inputs are
            % ordered], Jess Haley, 2026-12-27): "A minus B" and "B minus A"
            % are two calculations. The `ordered` the schema declares on
            % `input_id` is not read, so either declaration keys the same.
            % The parameters are the inline method's `parameters` entries,
            % each in canonical JSON, order-insensitive.
            key.inputs = edgeTargets(body, 'input_id');
            key.parameters = methodParameters(body);
        end
    case 'relation'
        key.child = edgeTarget(body, 'child_id');
        rel = termKey(fieldOf(body, 'relation'));
        key.relation = rel;
        key.parent = edgeTarget(body, 'parent_id');
        key.time = edgeTargets(body, 'time_reference_id');
        if isempty(key.time)
            % [a relation carries its own time] (Jess Haley, 2026-12-27):
            % an inline time is part of the key, read as a statement's
            % (its frames and the canonical inline time), with its origin:
            % the same child, relation and parent at two times are two
            % relations (neuron 7 in ensemble E in epochs 1 and 3). A
            % relation with no time keys as before ({}), so the ids of
            % timeless relations do not change.
            tr = fieldOf(body, 'time_reference');
            frames = sort(edgeTargets(body, 'frame_id'));
            if ~isempty(tr) || ~isempty(frames)
                key.time = struct('frames', {frames}, 'origin', edgeTarget(body, 'origin_id'), ...
                    'inline', ndi.v2.writer.canonicalJson(normal(tr)));
            end
        end
        % `order` is never part of the key: changing it writes a new version
        % of the same relation ([order is never part of a relation key],
        % Jess Haley, 2026-12-21)
    case 'time_reference'
        % [a relation carries its own time]: a shared moment is keyed by
        % its frame, origin, origin_relation and reading. Builder's choice:
        % its repeat, clock_tolerance and clock owner are content (a
        % changed one is a new version of the same time).
        key.frames = sort(edgeTargets(body, 'frame_id'));
        key.origin = edgeTarget(body, 'origin_id');
        key.origin_relation = termKey(fieldOf(body, 'origin_relation'));
        key.reading = ndi.v2.writer.canonicalJson(normal(fieldOf(body, 'value')));
    % [the writer's further kinds] (Jess Haley, 2026-12-27; the keys of
    % VH-Lab/NDI-matlab#1506)
    case 'undirected_relation'
        % its relation and its two ends, unordered
        key.relation = termKey(fieldOf(body, 'relation'));
        key.relata = sort(edgeTargets(body, 'relatum_id'));
    case 'method'
        % its name, term, canonical parameters (order-insensitive) and
        % parent. Builder's choice: software_id, entity_id and epoch_id are
        % content (a changed one is a new version of the same method)
        key.name = strtrim(char(fieldOf(body, 'name')));
        key.term = termKey(fieldOf(body, 'term'));
        key.parameters = entryKeys(fieldOf(body, 'parameters'));
        key.parent = edgeTarget(body, 'parent_id');
    case 'coordinate_system'
        % whose space it is and which point is zero; its axes are content
        key.referent = edgeTarget(body, 'referent_id');
        key.reference_point = termKey(fieldOf(body, 'reference_point'));
    case 'clock_alignment'
        % the two timelines and the device alignment it was computed
        % under; its polynomial is content
        key.input = edgeTarget(body, 'input_id');
        key.output = edgeTarget(body, 'output_id');
        key.device_alignment = edgeTarget(body, 'device_alignment_id');
    case 'value'
        % Builder's choice (VH-Lab/NDI-matlab#1506 leaves it open): a
        % standalone value is keyed by its value kind (in `classes`) and its
        % canonical value: the value cell as built without its source_*
        % fields (how the number was written: 24.1 gram and 24100
        % milligram are one value) and without its `statistics` (content, as
        % on a statement; its `aggregate` stays in the key: a mean and a
        % median of the same numbers are two values, [a value carries its
        % statistics], VH-Lab/NDI-matlab#1500), its dimensions and covariates, and its
        % key_id documents in order (a covariate's `key` is a position
        % among them)
        key.value = ndi.v2.writer.canonicalJson(normal(withoutStatistics(withoutSource(fieldOf(body, spec.valueCell)))));
        key.dimensions = ndi.v2.writer.canonicalJson(normal(fieldOf(body, 'dimensions')));
        key.covariates = ndi.v2.writer.canonicalJson(normal(fieldOf(body, 'covariates')));
        key.keys = edgeTargets(body, 'key_id');
end
end

function k = valueListKey(vc, spec)
% the entries of a value of several entries, each in canonical JSON as JSON
% reads it back (so a built and a stored body key alike); sorted when the
% value cell's declaration says `ordered` false (spec.valueListOrdered)
k = cell(1, numel(vc));
for e = 1:numel(vc)
    if iscell(vc)
        x = vc{e};
    else
        x = vc(e);
    end
    k{e} = ndi.v2.writer.canonicalJson(normal(withoutStatistics(withoutSource(x))));
end
if isfield(spec, 'valueListOrdered') && ~isempty(spec.valueListOrdered) && ~spec.valueListOrdered
    k = sort(k);
end
end

function v = withoutStatistics(v)
% a value cell without its `statistics`: what is reported alongside the
% value is content, not key, as on a statement ([a value carries its
% statistics]); its `aggregate` stays in the key
if isstruct(v) && isfield(v, 'statistics')
    v = rmfield(v, 'statistics');
end
end

function v = withoutSource(v)
% a value cell without the fields that record how it was written
% (source_numeric, source_unit, ...): its canonical value
if ~isstruct(v)
    return;
end
f = fieldnames(v);
v = rmfield(v, f(startsWith(f, 'source_')));
end

function p = methodParameters(body)
% the inline method's parameter entries, each as canonical JSON, sorted, so
% the order the entries are given in is not part of the key
p = {};
m = fieldOf(body, 'method');
if ~isstruct(m) || ~isscalar(m) || ~isfield(m, 'parameters') || isempty(m.parameters)
    return;
end
p = entryKeys(m.parameters);
end

function p = entryKeys(e)
% list entries, each as canonical JSON, sorted (their order is not key)
p = {};
for k = 1:numel(e)
    if iscell(e)
        p{end+1} = ndi.v2.writer.canonicalJson(normal(e{k})); %#ok<AGROW>
    else
        p{end+1} = ndi.v2.writer.canonicalJson(normal(e(k))); %#ok<AGROW>
    end
end
p = sort(p);
end

function k = termKey(t)
k = '';
if isstruct(t) && isfield(t, 'node')
    k = strtrim(char(t.node));
    if isempty(k) && isfield(t, 'name')
        k = ['name:' strtrim(char(t.name))];
    end
end
end

function v = fieldOf(body, name)
v = [];
if isfield(body, name)
    v = body.(name);
end
end

function id = edgeTarget(body, name)
ids = edgeTargets(body, name);
id = '';
if ~isempty(ids)
    id = ids{1};
end
end

function ids = edgeTargets(body, name)
ids = {};
if ~isfield(body, 'depends_on') || isempty(body.depends_on)
    return;
end
d = body.depends_on;
if iscell(d)
    d = [d{:}];
end
for k = 1:numel(d)
    if strcmp(char(d(k).name), name)
        if isfield(d(k), 'document_id')
            ids{end+1} = char(d(k).document_id); %#ok<AGROW>
        elseif isfield(d(k), 'value')
            ids{end+1} = char(d(k).value); %#ok<AGROW>
        end
    end
end
end

function st = duplicates(st)
% two rows with the same key in one call are refused, both named (spec 4.3)
seen = containers.Map('KeyType', 'char', 'ValueType', 'double');
for i = 1:numel(st.R)
    if isEntity(st, i) || isempty(st.R(i).keyText) || st.R(i).refused
        continue;
    end
    k = [st.parts(st.R(i).part).spec.kind '|' st.R(i).keyText];
    if isKey(seen, k)
        j = seen(k);
        msg = sprintf('Rows %s:%d and %s:%d have the same key.', st.parts(st.R(j).part).label, ...
            st.R(j).row, st.parts(st.R(i).part).label, st.R(i).row);
        st = refuse(st, j, 'main', '', '', 'duplicate', msg);
        st = refuse(st, i, 'main', '', '', 'duplicate', msg);
    else
        seen(k) = i;
    end
end
end

% ---- @file ([a row attaches a file with an @file column]) -------------
% Jess Haley, 2026-12-21: a row attaches a file with an `@file` control
% column naming its path; the row's statement gets a data body it owns,
% written in the same all-or-nothing commit, and a missing file refuses the
% commit. The statement's value is then in its body: `external` is true and
% the value cell is blank (did-schema value.json rules value_inline_or_body
% and one_kind_cell). The body points up at the statement by `owner_id`
% (data_body.json); its id is minted from the statement's id and the body's
% role, and its file's uid from the file's bytes (ctx.fileUid), so a re-run
% with the same file reads as unchanged and a changed file writes a new
% version of the same body.

function [st, fields] = fileValue(st, i, spec, fields)
if ~isempty(st.R(i).files)
    [st, fields] = fileListValue(st, i, spec, fields);
    return;
end
f = st.R(i).file;
fc = st.R(i).fileColumn;   % '@file' or '@location'
if numel(st.R(i).formats) > 1
    st = refuse(st, i, 'main', '@format', '', 'wrong count', sprintf( ...
        '@format lists %d formats and the row attaches one file: give one format.', ...
        numel(st.R(i).formats)));
    return;
end
if ~strcmp(spec.kind, 'statement')
    st = refuse(st, i, 'main', fc, f, 'wrong kind', ...
        'Only a statement row attaches a file (its data body).');
    return;
end
if strcmp(st.opts.Mode, 'retract')
    % a retraction names the statement only: its file need not exist, and
    % its owned bodies are found from the database ([retracting a statement
    % retracts the bodies it owns]; checkDependents)
    fields.external = true;
    return;
end
if exist(f, 'file') ~= 2
    st = refuse(st, i, 'main', fc, f, 'missing file', sprintf( ...
        ['There is no file %s. The attached file must exist when the call runs; ' ...
         'nothing is committed.'], f));
    return;
end
if strcmp(fc, '@location')
    % recorded where it is, so the body holds the full path: a relative
    % path is taken from the current folder (Builder's choice)
    st.R(i).file = absolutePath(f);
end
if isempty(strtrim(char(st.R(i).format)))
    st = refuse(st, i, 'main', '@format', '', 'missing format', ...
        ['An attached file needs @format, its container format as a registered term ' ...
         '(a CURIE such as EDAM:format_3591, or its name, TIFF): an opaque_body requires it.']);
    return;
end
fmt = strtrim(char(st.R(i).format));
t = struct('node', '', 'name', fmt);
if ~isempty(regexp(fmt, '^[A-Za-z][A-Za-z0-9_.-]*:[^\s/]+$', 'once'))
    t = struct('node', fmt, 'name', '');
end
% the format is a term like any other ([every term is checked], Jess Haley,
% 2026-12-22): registered, or staged by the call
[t, st] = checkTerm(st, i, t, struct('term', '@format', 'allowed', []), 'main');
if isempty(t)
    return;
end
st.R(i).formatTerm = t;
nRefused = numel(st.refusals);
st = fileHash(st, i);
if numel(st.refusals) > nRefused
    return;
end
if ~isempty(spec.valueCell) && isfield(fields, spec.valueCell) && ~blankValue(fields.(spec.valueCell))
    st = refuse(st, i, 'main', spec.valueCell, fields.(spec.valueCell), 'value and file', sprintf( ...
        ['This row gives its value inline (%s) and attaches a file. A value in a data ' ...
         'body writes no value cell (rules value_inline_or_body and one_kind_cell): ' ...
         'leave the %s columns blank, or drop %s.'], spec.valueCell, spec.valueCell, fc));
    return;
end
fields.external = true;
end

function [st, fields] = fileListValue(st, i, spec, fields)
% a row's files by location, listed (fileListCell): each must exist, each
% has its format (a term, checked as any term), and the row describes none
% of them by its body columns (@file_name, ...: they describe one file)
files = st.R(i).files;
if ~strcmp(spec.kind, 'statement')
    st = refuse(st, i, 'main', '@location', files{1}, 'wrong kind', ...
        'Only a statement row attaches a file (its data body).');
    return;
end
if strcmp(st.opts.Mode, 'retract')
    fields.external = true;
    return;
end
formats = st.R(i).formats;
if isempty(formats) && ~isempty(strtrim(char(st.R(i).format)))
    formats = repmat({strtrim(char(st.R(i).format))}, 1, numel(files));
end
if isempty(formats)
    st = refuse(st, i, 'main', '@format', '', 'missing format', ...
        ['Files attached by location need @format, each file''s container format as a ' ...
         'registered term (a CURIE such as EDAM:format_3591, or its name): an opaque_body ' ...
         'requires it.']);
    return;
end
if numel(formats) ~= numel(files)
    st = refuse(st, i, 'main', '@format', '', 'wrong count', sprintf( ...
        '@location lists %d files and @format %d formats: give one format per file, or one for all.', ...
        numel(files), numel(formats)));
    return;
end
given = {};
if isstruct(st.R(i).bodyFields)
    given = fieldnames(st.R(i).bodyFields);
end
if ~isempty(given)
    st = refuse(st, i, 'main', ['@' given{1}], '', 'body field with several files', sprintf( ...
        ['@%s describes one attached file, and this row lists its files by location: ' ...
         'leave the body columns blank.'], given{1}));
    return;
end
terms = cell(1, numel(files));
for k = 1:numel(files)
    if exist(files{k}, 'file') ~= 2
        st = refuse(st, i, 'main', '@location', files{k}, 'missing file', sprintf( ...
            ['There is no file %s. The attached file must exist when the call runs; ' ...
             'nothing is committed.'], files{k}));
        return;
    end
    files{k} = absolutePath(files{k});
    fmt = strtrim(formats{k});
    t = struct('node', '', 'name', fmt);
    if ~isempty(regexp(fmt, '^[A-Za-z][A-Za-z0-9_.-]*:[^\s/]+$', 'once'))
        t = struct('node', fmt, 'name', '');
    end
    [t, st] = checkTerm(st, i, t, struct('term', '@format', 'allowed', []), 'main');
    if isempty(t)
        return;
    end
    terms{k} = t;
end
if ~isempty(spec.valueCell) && isfield(fields, spec.valueCell) && ~blankValue(fields.(spec.valueCell))
    st = refuse(st, i, 'main', spec.valueCell, fields.(spec.valueCell), 'value and file', sprintf( ...
        ['This row gives its value inline (%s) and attaches files. A value in a data ' ...
         'body writes no value cell (rules value_inline_or_body and one_kind_cell): ' ...
         'leave the %s columns blank, or drop @location.'], spec.valueCell, spec.valueCell));
    return;
end
st.R(i).files = files;
st.R(i).file = files{1};
st.R(i).formatTerms = terms;
st.R(i).formatTerm = terms{1};
fields.external = true;
end

function st = fileOnlyColumns(st, i, fields)
% the columns that describe an attached file need one: the body's
% descriptive fields (@file_name, ...) and the value's `data_type`. An
% @data array's element type is the array's, and an inline value's its
% value kind's (did-schema value.json rule data_type_when_bytes)
if ~isempty(st.R(i).file)
    return;
end
given = {};
if isstruct(st.R(i).bodyFields)
    given = fieldnames(st.R(i).bodyFields);
end
if ~isempty(given)
    st = refuse(st, i, 'main', ['@' given{1}], st.R(i).bodyFields.(given{1}), 'body field without file', ...
        sprintf(['@%s describes the attached file''s body, and this row attaches no file: ' ...
         'give @file or @location, or leave it blank.'], given{1}));
    return;
end
if isfield(fields, 'data_type') && ~isempty(fields.data_type)
    st = refuse(st, i, 'main', 'data_type', fields.data_type, 'data type without file', ...
        ['data_type is the element type of a value whose bytes are in an attached file ' ...
         '(@file or @location). An @data array''s type is the array''s, and an inline ' ...
         'value''s is its value kind''s: leave it blank.']);
end
end

function st = fileHash(st, i)
% the attached file's hash, in the body's declared `content_hash` with its
% `hash_algorithm` (did-schema data_body.json: "Without it a hash cannot
% be checked"). Builder's choice: a row that gives @hash_algorithm MD5 or
% SHA-256 and no @content_hash gets the file's hash computed (MD5 as
% ndi.fun.file.MD5 computes it, the current import's 'Checksums'; SHA-256
% as ndi.v2.writer.sha256hex, the hash the file's uid is taken from); a
% given hash of one of those two is checked against the file. A hash of
% another algorithm is written as given.
h = st.R(i).bodyFields;
hasHash = isfield(h, 'content_hash') && ~isempty(h.content_hash);
hasAlg = isfield(h, 'hash_algorithm') && ~isempty(h.hash_algorithm);
if hasHash && ~hasAlg
    st = refuse(st, i, 'main', '@content_hash', h.content_hash, 'hash without algorithm', ...
        'A hash cannot be checked without its algorithm: give @hash_algorithm (MD5, SHA-1, SHA-256 or SHA-512).');
    return;
end
if ~hasAlg
    return;
end
alg = upper(strtrim(char(h.hash_algorithm)));
if any(strcmp(alg, {'MD5', 'SHA-1', 'SHA-256', 'SHA-512'}))
    % the enum's spelling (data_body.json), whatever the case given
    st.R(i).bodyFields.hash_algorithm = alg;
end
computed = '';
switch alg
    case 'MD5'
        computed = lower(char(ndi.fun.file.MD5(st.R(i).file)));
    case 'SHA-256'
        computed = lower(ndi.v2.writer.sha256hex(st.R(i).file, true));
end
if ~hasHash
    if isempty(computed)
        st = refuse(st, i, 'main', '@hash_algorithm', h.hash_algorithm, 'hash not computed', ...
            sprintf(['The writer computes an MD5 or SHA-256 hash, not %s: give the file''s ' ...
             '@content_hash, or name MD5 or SHA-256.'], char(h.hash_algorithm)));
        return;
    end
    st.R(i).bodyFields.content_hash = computed;
elseif ~isempty(computed) && ~strcmpi(strtrim(char(h.content_hash)), computed)
    st = refuse(st, i, 'main', '@content_hash', h.content_hash, 'hash mismatch', ...
        sprintf('The %s of %s is %s, not the @content_hash given.', alg, st.R(i).file, computed));
end
end

function tf = blankValue(v)
tf = isempty(v) || (isstruct(v) && all(cellfun(@(f) blankValue(v.(f)), fieldnames(v))));
end

function p = absolutePath(p)
% P as a full path: unchanged when it is one already, else under pwd
p = char(p);
if isempty(regexp(p, '^([\\/]|[A-Za-z]:[\\/])', 'once'))
    p = fullfile(pwd, p);
end
end

function st = attachFileBody(st, i, spec, body)
if isempty(st.R(i).file) || isempty(st.R(i).formatTerm) || strcmp(st.opts.Mode, 'retract')
    return;
end
plans = fileBodyPlans(st, i);
for k = 1:numel(plans)
    pl = plans(k);
    if pl.shared
        % a file listed by location is one body, whoever lists it: its id
        % is minted from its path (sharedBodies gives it every owner)
        bodyId = ndi.v2.writer.mintId(pl.class, ndi.v2.writer.canonicalJson( ...
            struct('location', pl.file)));
    else
        bodyId = ndi.v2.writer.mintId(pl.class, ndi.v2.writer.canonicalJson( ...
            struct('owner', body.id, 'role', pl.role)));
    end
    opt = struct('class', pl.class, 'file', pl.file, 'format', pl.format, ...
        'uid', st.ctx.fileUid(pl.file), 'owner', body.id, 'ingest', pl.ingest, ...
        'fields', pl.fields);
    [b, code, msg] = st.ctx.build(spec, struct(), cell(0, 3), bodyId, st.ctx.now, opt, ...
        ndi.v2.writer.stagedBindings('scope', st));
    if ~isempty(code)
        st = refuse(st, i, 'main', st.R(i).fileColumn, pl.file, 'invalid', msg);
        return;
    end
    stored = [];
    sb = st.ctx.get(bodyId);
    if ~isempty(sb)
        stored = struct('body', sb, 'version', st.ctx.currentVersion(bodyId), ...
            'retracted', isfield(sb, 'retracted') && ~isempty(sb.retracted) && logical(sb.retracted));
    end
    x = struct('id', bodyId, 'body', b, 'stored', stored, 'class', pl.class, ...
        'path', st.R(i).fileColumn, 'value', pl.file);
    if pl.shared
        x.shared = true;
        x.spec = spec;
        x.opt = opt;
    end
    st.R(i).extra{end+1} = x;
end
end

function plans = fileBodyPlans(st, i)
% The bodies a row's @file writes: one struct per body (`role`, `class`,
% `file`, `format`, `ingest`); the role is part of the body's minted id.
%
% One opaque_body, role 'body', holding the file as given: copied into the
% database (`ingest` true, @file) or recorded where it is (`ingest` false,
% @location: [a file row can leave the file in place], Jess Haley,
% 2026-12-27, as ndi.setup.V2.attachFile 'Ingest', false). The role, and so
% the body's id, is the same either way: moving a file between the two
% columns is a new version of the same body. A pyramid
% ([pyramids are a data-body option], Jess Haley, 2026-12-21) is a set of
% sampled bodies, and an @file is never sampled ([an @file column writes an
% opaque body], Jess Haley, 2026-12-22), so the pyramid option is on the
% sampled body an @data array writes (attachDataBodies, below).
% Its descriptive fields (@file_name, @size_bytes, ..., @content_hash:
% ndi.v2.writer.kindSpec) are `fields`, written on the body as given.
plans = struct('role', 'body', 'class', 'opaque_body', 'file', st.R(i).file, ...
    'format', st.R(i).formatTerm, 'ingest', ~strcmp(st.R(i).fileColumn, '@location'), ...
    'fields', st.R(i).bodyFields, 'shared', false);
% files listed by location (fileListCell): one body per file, recorded
% where it is, shared by every row of the call that lists it
if ~isempty(st.R(i).files)
    plans = plans([]);
    for k = 1:numel(st.R(i).files)
        plans(end+1) = struct('role', 'located file', 'class', 'opaque_body', ...
            'file', st.R(i).files{k}, 'format', st.R(i).formatTerms{k}, 'ingest', false, ...
            'fields', struct(), 'shared', true); %#ok<AGROW>
    end
end
end

% ---- @data and its pyramid ---------------------------------------------
% [an @file column writes an opaque body] (Jess Haley, 2026-12-22): "a
% sampled_body comes from a value given as an array". A statement row's
% `@data` control column (ndi.v2.writer.kindSpec 'Data', true) holds the
% array and how it is laid out (ndi.v2.writer.sampledData): the statement
% gets one `sampled_body` it owns, holding the array, with `external` true,
% `data_type` the array's, and its value cell blank, as an @file row.
% Each dimension's term and each covariate's variable, unit and values
% (when they are terms) is checked like a template cell's term
% ([dimension terms go through the term check], Jess Haley, 2026-12-27):
% dataTerms, below.
%
% THE PYRAMID OPTION. [pyramids are a data-body option] (Jess Haley,
% 2026-12-21: "the full-resolution `sampled_body` plus downsampled levels,
% each tied to the full one"), with [a pyramid level is a reduction of the
% full data], [pyramid levels are coarser versions of the signal they sit
% on], [anti-aliased decimation is a reduction], [the pyramid reduction
% terms] (2026-12-22), [the statistics a pyramid level names], [a decimated
% level names its filter] and [Claude builds the pyramid writer option]
% (2026-12-26). The data's `pyramid` lists levels; each is computed from
% the full array (ndi.v2.writer.pyramidLevels) and written as one more
% `sampled_body` of the same statement: `redundant` true (data_body.json:
% "That non-redundant body is its source -- no edge is needed"), its own
% dimensions giving its size, its reduction in its `conditions`. That is
% the shape the migrated lightsheet levels have (DID-matlab
% lightsheet_zarr_level.m: one sampled_body per level of the pyramid's
% observation, every level but the full one redundant, `statistic`
% (STATO:0000039) in its conditions). Each level's conditions are checked
% against the registry's condition_bindings (ctx.conditionProblems,
% did2.schema.conditionBindingProblems) before anything is written, and a
% body that breaks them refuses the row.

function [st, fields] = dataValue(st, i, spec, fields)
d = st.R(i).data;
if ~strcmp(spec.kind, 'statement')
    st = refuse(st, i, 'main', '@data', '', 'wrong kind', ...
        'Only a statement row gives its value as an array (its data body).');
    return;
end
% @data may list several bodies (a cell array): files-form bodies (bytes
% written before the call: ndi.v2.writer.sampledData 'Files') and at most
% one values-form array, the one a pyramid may go on
items = d;
if ~iscell(items)
    items = {items};
end
items = reshape(items, 1, []);
isFiles = cellfun(@(x) isstruct(x) && isscalar(x) && isfield(x, 'files') && ~isempty(x.files), items);
if sum(~isFiles) > 1
    st = refuse(st, i, 'main', '@data', '', 'bad data', ...
        '@data lists more than one array of values; a row gives one, and any number of bodies given as files.');
    return;
end
if ~isempty(st.R(i).file) && (any(~isFiles) || ~strcmp(st.R(i).fileColumn, '@location'))
    % Builder's choice: a recording keeps its source files by location and
    % holds its ingested channel groups as sampled bodies too ([ingested
    % epochs keep their source files], Jess Haley, 2026-11-01), so files-form
    % @data goes with @location; an array of values is the value itself
    st = refuse(st, i, 'main', '@data', '', 'file and data', ...
        sprintf('This row gives both %s and @data; a statement''s value is one or the other.', ...
        st.R(i).fileColumn));
    return;
end
if all(isFiles) && ~isempty(st.R(i).fillValue)
    % @fill_value is the fill value of the sampled_body a values-form @data
    % array writes; a body given as files takes none (ndi.v2.writer.
    % sampledData 'Files' has no fill value), so the cell is refused, never
    % dropped
    st = refuse(st, i, 'main', '@fill_value', st.R(i).fillValue, 'fill value with files', ...
        ['@fill_value is the fill value of the sampled_body an @data array of values writes, ' ...
         'and this row''s @data gives only bodies as files (ndi.v2.writer.sampledData ''Files''), ' ...
         'which take no fill value: leave @fill_value blank.']);
    return;
end
if strcmp(st.opts.Mode, 'retract')
    % a retraction names the statement only; its bodies are found from the
    % database ([retracting a statement retracts the bodies it owns])
    fields.external = true;
    return;
end
files = items(isFiles);
for k = 1:numel(files)
    if isfield(files{k}, 'missing') && ~isempty(files{k}.missing)
        % Missing marks positions of an array of values, where the writer
        % writes the fill value; a body given as files takes no fill value
        st = refuse(st, i, 'main', '@data', '', 'bad data', sprintf(['@data{%d} is a body ' ...
            'given as files and gives Missing; Missing goes with an array of values ' ...
            '(ndi.v2.writer.sampledData), whose fill value the writer writes.'], k));
        return;
    end
    [f, why] = readDataFiles(files{k}, sprintf('@data{%d}', k));
    if isempty(why) && ~isempty(f.key)
        [f.key, why] = readDataFiles(f.key, sprintf('@data{%d}.key', k));
        if isempty(why) && ~isempty(f.key.key)
            why = sprintf('@data{%d}''s key is itself keyed; a key holds its positions.', k);
        end
    end
    if ~isempty(why)
        st = refuse(st, i, 'main', '@data', '', 'bad data', why);
        return;
    end
    before = numel(st.refusals);
    [f, st] = dataTerms(st, i, f);
    if ~isempty(f.key)
        [f.key, st] = dataTerms(st, i, f.key);
    end
    if numel(st.refusals) > before
        return;
    end
    files{k} = f;
end
st.R(i).dataFiles = files;
if all(isFiles)
    st.R(i).data = [];
    st.R(i).levels = [];
    fields.external = true;
    if ~isempty(files) && ~isempty(files{1}.data_type_given)
        fields.data_type = files{1}.data_type_given;
    end
    return;
end
d = items{~isFiles};
if isstruct(d) && isscalar(d) && isfield(d, 'files')
    st = refuse(st, i, 'main', '@data', '', 'bad data', ['An array of values takes only ' ...
        'Covariates, Pyramid, Notes and Missing; DataType, Format, Compression, Conditions, ' ...
        'Fields, Share and Key go with a body given as Files (ndi.v2.writer.sampledData).']);
    return;
end
[d, why] = readData(d);
if ~isempty(why)
    st = refuse(st, i, 'main', '@data', '', 'bad data', why);
    return;
end
if ~isempty(st.R(i).fillValue)
    % one value of the array's type, as sampled_body.json declares
    % `fill_value`: "a literal read according to the owner's `data_type`"
    [lit, why] = ndi.v2.writer.fillLiteral(st.R(i).fillValue, d.data_type);
    if ~isempty(why)
        st = refuse(st, i, 'main', '@fill_value', st.R(i).fillValue, 'bad fill value', why);
        return;
    end
    st.R(i).fillValue = lit;
end
if ~isempty(d.missing)
    [st, d, ok] = missingPositions(st, i, d);
    if ~ok
        return;
    end
end
if ~isempty(spec.valueCell) && isfield(fields, spec.valueCell) && ~blankValue(fields.(spec.valueCell))
    st = refuse(st, i, 'main', spec.valueCell, fields.(spec.valueCell), 'value and data', sprintf( ...
        ['This row gives its value inline (%s) and as an array (@data). A value in a data ' ...
         'body writes no value cell (rules value_inline_or_body and one_kind_cell): ' ...
         'leave the %s columns blank, or drop @data.'], spec.valueCell, spec.valueCell));
    return;
end
before = numel(st.refusals);
[d, st] = dataTerms(st, i, d);
if numel(st.refusals) > before
    return;
end
[st, d] = pyramidChoice(st, i, d);
st.R(i).data = d;
st.R(i).levels = [];
if ~isempty(d.pyramid)
    [levels, problems] = ndi.v2.writer.pyramidLevels(d.values, d.pyramid, axesOf(d));
    for k = 1:numel(problems)
        col = '@data';
        if problems(k).level > 0
            col = sprintf('@data.pyramid(%d)', problems(k).level);
            if ~isempty(problems(k).field)
                col = [col '.' problems(k).field];
            end
        end
        st = refuse(st, i, 'main', col, '', problems(k).code, problems(k).sentence);
    end
    if ~isempty(problems)
        return;
    end
    if ~isempty(levels)
        [levels.dimensions] = deal({});
        [levels.covariates] = deal({});
    end
    for k = 1:numel(levels)
        [levels(k), st] = levelTerms(st, i, levels(k));
        if st.R(i).refused
            return;
        end
        [dims, covs, why] = levelAxes(d, levels(k));
        if ~isempty(why)
            st = refuse(st, i, 'main', sprintf('@data.pyramid(%d)', levels(k).index), '', ...
                'covariate not reduced', why);
            return;
        end
        levels(k).dimensions = dims;
        levels(k).covariates = covs;
    end
    st.R(i).levels = levels;
end
fields.external = true;
fields.data_type = d.data_type;
end

function [st, d] = pyramidChoice(st, i, d)
% [the makers suggest pyramid levels for big data] (Jess Haley,
% 2026-12-22): "The person accepts or overrides; nothing is added without
% them." A big body given without a pyramid writes no level; the report's
% pyramid_suggestions lists the levels the writer suggests for it, which
% the person passes back as the row's `pyramid` (or their own list, or
% 'none' to say no levels and stop the suggestion). `pyramid` 'suggested'
% takes the suggested levels, the person having seen them in a preview.
p = d.pyramid;
word = '';
if ischar(p) || (isstring(p) && isscalar(p))
    word = lower(strtrim(char(p)));
end
if strcmp(word, 'none')
    d.pyramid = [];
    return;
end
if ~(isempty(p) || strcmp(word, 'suggested'))
    return;   % the person's own list
end
[levels, reason] = ndi.v2.writer.suggestPyramid(dataSize(d), axisKinds(st, d), class(d.values));
accepted = strcmp(word, 'suggested');
if accepted
    d.pyramid = levels;   % empty when the body is not big: no levels
end
if isempty(levels)
    return;
end
st.suggestions(end+1) = struct('part', st.parts(st.R(i).part).label, 'row', st.R(i).row, ...
    'label', st.R(i).label, 'size', dataSize(d), 'reason', reason, 'levels', levels, ...
    'accepted', accepted);
end

function s = emptySuggestions()
s = struct('part', {}, 'row', {}, 'label', {}, 'size', {}, 'reason', {}, 'levels', {}, ...
    'accepted', {});
end

function sz = dataSize(d)
sz = cellfun(@(x) double(x.n), d.dimensions);
end

function kinds = axisKinds(st, d)
% per dimension: 'time' (a regular covariate in seconds), 'space' (in a
% length or pixels) or 'other', by the covariate's unit's canonical unit
kinds = repmat({'other'}, 1, numel(d.dimensions));
for k = 1:numel(d.covariates)
    c = d.covariates{k};
    if ~isstruct(c) || ~isfield(c, 'along') || numel(c.along) ~= 1 || ...
            ~isfield(c, 'origin') || ~isfield(c, 'spacing') || isempty(c.spacing) || ~isfield(c, 'unit')
        continue;
    end
    u = c.unit;
    if ischar(u)
        u = struct('node', '', 'name', u);
    end
    if ~isstruct(u) || ~isscalar(u)
        continue;
    end
    if ~isfield(u, 'node'); u.node = ''; end
    if ~isfield(u, 'name'); u.name = ''; end
    canon = char(u.node);
    if isfield(st.ctx, 'canonicalUnit') && ~isempty(st.ctx.canonicalUnit)
        cu = st.ctx.canonicalUnit(u);
        if isstruct(cu) && isfield(cu, 'node')
            cu = cu.node;
        end
        if ~isempty(cu)
            canon = char(cu);
        end
    end
    if isempty(canon) && strcmp(char(u.name), 'second')
        canon = 'om:second-Time';
    end
    switch canon
        case 'om:second-Time'
            kinds{double(c.along) + 1} = 'time';
        case {'om:metre', 'om:pixel'}
            kinds{double(c.along) + 1} = 'space';
    end
end
end

function [st, d, ok] = missingPositions(st, i, d)
% @data's Missing (ndi.v2.writer.sampledData): the positions where no value
% was obtained hold the row's fill value (did-schema T14, "Missing is not a
% value": "in an array, NaN (or the body's fill_value) at that position,
% integer slots included"). The fill value must not be a value the array
% holds anywhere else: an integer array has no NaN, so a real value equal
% to the fill value would read as missing (Jess Haley, 2026-12-31: the
% Haley nearest-patch track stays integer with fill_value 255 or 65535).
ok = false;
if isempty(st.R(i).fillValue)
    st = refuse(st, i, 'main', '@data', '', 'missing without fill value', ...
        ['@data marks missing positions (Missing), and the row gives no @fill_value: give the ' ...
         'value those positions hold, a literal of the array''s type ("255" for uint8, "NaN" ' ...
         'for float64).']);
    return;
end
f = fillNumber(st.R(i).fillValue, class(d.values));
if isnan(f)
    hit = isnan(d.values);
else
    hit = d.values == f;
end
clash = find(hit(:) & ~d.missing(:));
if ~isempty(clash)
    st = refuse(st, i, 'main', '@fill_value', st.R(i).fillValue, 'fill value collides', sprintf( ...
        ['@fill_value %s is a real value of the array at %d position(s) Missing does not mark ' ...
         '(the first at linear index %d): written, it would read as missing. Give a fill value ' ...
         'no real value takes.'], st.R(i).fillValue, numel(clash), clash(1)));
    return;
end
d.values(d.missing) = f;
ok = true;
end

function f = fillNumber(lit, cls)
% the fill literal (ndi.v2.writer.fillLiteral's spelling) as a value of
% class CLS; exact for int64 and uint64 beyond 2^53, read from the digits
x = str2double(lit);
switch cls
    case 'logical'
        f = logical(x);
    case {'int64', 'uint64'}
        if abs(x) < 2^53
            f = cast(x, cls);
        elseif strcmp(cls, 'int64')
            f = int64(sscanf(lit, '%ld'));
        else
            f = uint64(sscanf(lit, '%lu'));
        end
    otherwise
        f = cast(x, cls);
end
end

function [d, why] = readData(d)
% the @data cell, checked: values (a real numeric or logical array),
% dimensions (one per array dimension, each with its `n`), covariates,
% datum_order, pyramid
why = '';
if ~isstruct(d) || ~isscalar(d) || ~isfield(d, 'values') || ~isfield(d, 'dimensions')
    why = ['@data is a struct with `values` (the array) and `dimensions` (one per ' ...
           'array dimension, did2.build.dimension): ndi.v2.writer.sampledData makes it.'];
    return;
end
for f = {'covariates', 'pyramid', 'missing'}
    if ~isfield(d, f{1})
        d.(f{1}) = [];
    end
end
if ~isfield(d, 'notes') || isempty(d.notes)
    d.notes = '';
end
if isstring(d.notes) && isscalar(d.notes)
    d.notes = char(d.notes);
end
if ~ischar(d.notes)
    why = '@data''s notes are text (ndi.v2.writer.sampledData ''Notes'').';
    return;
end
v = d.values;
if ~(isnumeric(v) || islogical(v)) || ~isreal(v) || isempty(v)
    why = '@data''s values are a non-empty real numeric or logical array.';
    return;
end
dims = asCells(d.dimensions);
D = numel(dims);
if D == 0
    why = '@data names no dimension: a sampled body needs one per array dimension.';
    return;
end
sz = size(v);
if D == 1
    if ~iscolumn(v)
        why = 'One dimension is a column: give the values as a column vector.';
        return;
    end
    sz = sz(1);
elseif numel(sz) > D
    why = sprintf('The values have %d dimensions; @data names %d.', numel(sz), D);
    return;
end
sz(end+1:D) = 1;
n = zeros(1, D);
for k = 1:D
    if ~isstruct(dims{k}) || ~isfield(dims{k}, 'n') || isempty(dims{k}.n)
        why = sprintf('Dimension %d has no `n`.', k);
        return;
    end
    n(k) = double(dims{k}.n);
end
if ~isequal(n, sz)
    why = sprintf('The values are %s; the dimensions say %s.', mat2str(sz), mat2str(n));
    return;
end
types = {'double', 'float64'; 'single', 'float32'; 'logical', 'bool'; 'int8', 'int8'; ...
    'uint8', 'uint8'; 'int16', 'int16'; 'uint16', 'uint16'; 'int32', 'int32'; ...
    'uint32', 'uint32'; 'int64', 'int64'; 'uint64', 'uint64'};
at = find(strcmp(types(:, 1), class(v)), 1);
d.data_type = types{at, 2};
d.dimensions = dims;
d.covariates = asCells(d.covariates);
if ~isempty(d.missing) && (~islogical(d.missing) || ~isequal(size(d.missing), size(v)))
    why = sprintf(['@data''s Missing is a logical array the size of the values (%s), true where ' ...
        'no value was obtained (ndi.v2.writer.sampledData ''Missing'').'], mat2str(size(v)));
    return;
end
end

function [d, why] = readDataFiles(d, label)
% a files-form @data body (ndi.v2.writer.sampledData 'Files'), checked:
% its member files exist, its dimensions and covariates are cells, and the
% fields every files-form body carries are there
why = '';
need = {'values', 'dimensions', 'covariates', 'files', 'data_type_given', 'format', ...
    'compression', 'datum_order', 'byte_order', 'conditions', 'fields', 'notes', 'share', ...
    'key', 'key_kind'};
if ~isstruct(d) || ~isscalar(d) || ~all(isfield(d, need))
    why = sprintf('%s is a body given as files: ndi.v2.writer.sampledData(..., ''Files'', ...) makes it.', label);
    return;
end
if ~isempty(d.values)
    why = sprintf('%s gives both values and files; a body''s bytes are one or the other.', label);
    return;
end
d.files = reshape(cellstr(d.files), 1, []);
for k = 1:numel(d.files)
    if ~isfile(d.files{k})
        why = sprintf('%s''s member %d is not a file here (%s).', label, k, d.files{k});
        return;
    end
end
d.dimensions = asCells(d.dimensions);
if isempty(d.dimensions)
    why = sprintf('%s names no dimension: a sampled body needs one per array dimension.', label);
    return;
end
for k = 1:numel(d.dimensions)
    if ~isstruct(d.dimensions{k}) || ~isfield(d.dimensions{k}, 'n') || isempty(d.dimensions{k}.n)
        why = sprintf('%s''s dimension %d has no `n`.', label, k);
        return;
    end
end
d.covariates = asCells(d.covariates);
d.conditions = asCells(d.conditions);
if isempty(d.format)
    d.format = binaryFormat();
end
end

function c = asCells(x)
if isempty(x)
    c = {};
elseif iscell(x)
    c = reshape(x, 1, []);
elseif isstruct(x)
    c = reshape(num2cell(x), 1, []);
else
    c = {x};
end
end

function ax = axesOf(d)
% per dimension: the spacing in seconds of a regular covariate along it
ax = struct('spacing_s', repmat({[]}, 1, numel(d.dimensions)));
for k = 1:numel(d.covariates)
    c = d.covariates{k};
    if ~isstruct(c) || ~isfield(c, 'along') || numel(c.along) ~= 1 || ...
            ~isfield(c, 'origin') || ~isfield(c, 'spacing') || isempty(c.spacing)
        continue;
    end
    u = '';
    if isfield(c, 'unit')
        u = c.unit;
    end
    if isSecond(u)
        ax(double(c.along) + 1).spacing_s = double(c.spacing);
    end
end
end

function tf = isSecond(u)
node = '';
name = '';
if isstruct(u) && isscalar(u)
    if isfield(u, 'node'); node = char(u.node); end
    if isfield(u, 'name'); name = char(u.name); end
elseif ischar(u)
    name = u;
end
tf = strcmp(node, 'om:second-Time') || (isempty(node) && strcmp(name, 'second'));
end

function [lv, st] = levelTerms(st, i, lv)
% every term a level writes is registered or staged ([every term is
% checked], Jess Haley, 2026-12-22), as the row's own terms are
col = struct('term', sprintf('@data.pyramid(%d)', lv.index), 'allowed', []);
for k = 1:numel(lv.conditions)
    c = lv.conditions{k};
    [t, st] = checkTerm(st, i, c.variable, col, 'main');
    if isempty(t); return; end
    c.variable = t;
    if isfield(c, 'term')
        [t, st] = checkTerm(st, i, c.term, col, 'main');
        if isempty(t); return; end
        c.term = t;
    end
    if isfield(c, 'unit')
        [t, st] = checkTerm(st, i, c.unit, col, 'main');
        if isempty(t); return; end
        c.unit = t;
    end
    lv.conditions{k} = c;
end
if lv.envelope
    for t0 = {envelopeVariable(), envelopeTerms()}
        for m = 1:numel(t0{1})
            [t, st] = checkTerm(st, i, t0{1}(m), col, 'main');
            if isempty(t); return; end
        end
    end
end
end

function [d, st] = dataTerms(st, i, d)
% a dimension's term and a covariate's terms (its variable, and its values
% when it is given as terms) go through the term check like every other
% term ([every term is checked], Jess Haley, 2026-12-22; [dimension terms
% go through the term check], Jess Haley, 2026-12-27): registered, or
% staged by the call or listed open in the database, with the same
% matches, staging and hints; an unknown one refuses the row. A
% covariate's unit goes through the same check, as a template's unit cell
% does (checkTerm against the term registry, which holds the units; its
% source_unit is the source's own text, not a term). A checked term is
% written as the registry has it. A blank term is left to did2.build,
% which requires it.
for k = 1:numel(d.dimensions)
    dim = d.dimensions{k};
    if ~isfield(dim, 'term')
        continue;
    end
    [t, st, ok] = dataTerm(st, i, dim.term, sprintf('@data.dimensions(%d).term', k));
    if ~ok
        return;
    end
    if ~isempty(t)
        dim.term = t;
        d.dimensions{k} = dim;
    end
end
for k = 1:numel(d.covariates)
    c = d.covariates{k};
    if ~isstruct(c) || ~isscalar(c)
        continue;
    end
    if isfield(c, 'variable')
        [t, st, ok] = dataTerm(st, i, c.variable, sprintf('@data.covariates(%d).variable', k));
        if ~ok
            return;
        end
        if ~isempty(t)
            c.variable = t;
        end
    end
    if isfield(c, 'unit') && ~isempty(c.unit)
        [t, st, ok] = dataTerm(st, i, c.unit, sprintf('@data.covariates(%d).unit', k));
        if ~ok
            return;
        end
        if ~isempty(t)
            c.unit = t;
        end
    end
    if isfield(c, 'term') && isstruct(c.term)
        vals = c.term;
        for m = 1:numel(vals)
            [t, st, ok] = dataTerm(st, i, vals(m), sprintf('@data.covariates(%d).term(%d)', k, m));
            if ~ok
                return;
            end
            if ~isempty(t)
                vals(m).node = t.node;
                vals(m).name = t.name;
            end
        end
        c.term = vals;
    end
    d.covariates{k} = c;
end
end

function [t, st, ok] = dataTerm(st, i, x, label)
% one term of an @data cell through checkTerm: a name, or a {node, name}
% struct (did2.build.dimension and did2.build.covariate take either).
% T is [] with OK true for a blank term; OK is false when the row is refused
t = [];
ok = true;
if ischar(x) || (isstring(x) && isscalar(x))
    x = struct('node', '', 'name', char(x));
elseif ~(isstruct(x) && isscalar(x) && (isfield(x, 'node') || isfield(x, 'name')))
    st = refuse(st, i, 'main', label, '', 'bad data', sprintf( ...
        '%s is one term: a name or a {node, name} struct.', label));
    ok = false;
    return;
end
node = '';
name = '';
if isfield(x, 'node') && ~isempty(x.node); node = strtrim(char(x.node)); end
if isfield(x, 'name') && ~isempty(x.name); name = strtrim(char(x.name)); end
if isempty(node) && isempty(name)
    return;
end
[t, st] = checkTerm(st, i, struct('node', node, 'name', name), ...
    struct('term', label, 'allowed', []), 'main');
ok = ~isempty(t);
end

function t = envelopeVariable()
% the envelope's added dimension, and the covariate naming its two
% positions: statistic (STATO:0000039)
t = struct('node', 'STATO:0000039', 'name', 'statistic');
end

function t = envelopeTerms()
% position 0 is the minimum, 1 the maximum. [one term for maximum]
% (Decided by Jess Haley, 2026-12-27, did-schema
% docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1502):
% both from STATO, minimum observed value and maximum observed value (it
% revisits [the pyramid reduction terms], "the envelope keeps minimum from
% STATO and maximum from NCIT", which wrote NCIT:C25564 'Maximum')
t = struct('node', {'STATO:0000150', 'STATO:0000151'}, 'name', {'minimum observed value', 'maximum observed value'});
end

function [dims, covs, why] = levelAxes(d, lv)
% a level's dimensions (the full body's, at the level's size; no chunk:
% a level is one member) and covariates (the full body's: a regular one
% along a reduced dimension starts at the level's first sample and steps
% by the factor; any other along a reduced dimension cannot be reduced)
why = '';
D = numel(d.dimensions);
dims = d.dimensions;
for k = 1:D
    dims{k}.n = lv.size(k);
    if isfield(dims{k}, 'chunk')
        dims{k} = rmfield(dims{k}, 'chunk');
    end
end
covs = d.covariates;
for k = 1:numel(covs)
    c = covs{k};
    along = double(c.along(:)') + 1;
    reduced = along(lv.factor(along) > 1);
    if isempty(reduced)
        continue;
    end
    if numel(along) == 1 && isfield(c, 'origin') && isfield(c, 'spacing') && ~isempty(c.spacing)
        f = lv.factor(along);
        c.origin = double(c.origin) + lv.offset(along) * double(c.spacing);
        c.spacing = double(c.spacing) * f;
        for src = {'source_origin', 'source_spacing'}
            if isfield(c, src{1})
                c = rmfield(c, src{1});   % the source wrote the full body's, not the level's
            end
        end
        covs{k} = c;
        continue;
    end
    name = '';
    if isfield(c, 'variable') && isstruct(c.variable) && isfield(c.variable, 'name')
        name = char(c.variable.name);
    end
    why = sprintf(['Covariate %d ("%s") runs along array dimension %d, which level %d reduces, and ' ...
        'is not origin + spacing: what it is at a reduced position is not defined. Reduce ' ...
        'only dimensions whose covariates are regular.'], k, name, reduced(1), lv.index);
    return;
end
end

function st = attachDataBodies(st, i, spec, body)
if strcmp(st.opts.Mode, 'retract')
    return;
end
st = attachFilesBodies(st, i, spec, body);
if st.R(i).refused || isempty(st.R(i).data) || ~isstruct(st.R(i).data) || ~isfield(st.R(i).data, 'data_type')
    return;
end
d = st.R(i).data;
plans = struct('role', 'body', 'values', {d.values}, 'dimensions', {d.dimensions}, ...
    'covariates', {d.covariates}, 'conditions', {{}}, 'redundant', false, 'envelope', false, ...
    'notes', d.notes, 'label', '@data');
levels = st.R(i).levels;
for k = 1:numel(levels)
    lv = levels(k);
    plans(end+1) = struct('role', lv.role, 'values', {lv.values}, ...
        'dimensions', {lv.dimensions}, 'covariates', {lv.covariates}, ...
        'conditions', {lv.conditions}, 'redundant', true, 'envelope', lv.envelope, ...
        'notes', ['A pyramid level: a coarser version of this value''s full-resolution ' ...
                  'body, kept so a viewer can show it fast.'], ...
        'label', sprintf('@data.pyramid(%d)', lv.index)); %#ok<AGROW>
end
for k = 1:numel(plans)
    pl = plans(k);
    bodyId = ndi.v2.writer.mintId('sampled_body', ndi.v2.writer.canonicalJson( ...
        struct('owner', body.id, 'role', pl.role)));
    file = writeBytes(pl.values);
    nd = numel(pl.dimensions) + double(pl.envelope);
    byteOrder = 'little';
    if any(strcmp(d.data_type, {'bool', 'uint8', 'int8'}))
        byteOrder = '';
    end
    datumOrder = '';
    if nd > 1
        datumOrder = 'F';   % MATLAB's column-major layout, as written
    end
    % Builder's choice: the fill value is written on the full-resolution
    % body only; a pyramid level is computed from the full array, and a
    % reduction of the fill value is not the fill value
    fillValue = '';
    if ~pl.redundant
        fillValue = st.R(i).fillValue;
    end
    opt = struct('class', 'sampled_body', 'owner', body.id, 'file', file, ...
        'uid', st.ctx.fileUid(file), 'format', binaryFormat(), 'fillValue', fillValue, ...
        'dimensions', {pl.dimensions}, 'covariates', {pl.covariates}, ...
        'conditions', {pl.conditions}, 'redundant', pl.redundant, 'notes', pl.notes, ...
        'datumOrder', datumOrder, 'byteOrder', byteOrder, 'envelopeAxis', [], ...
        'envelopeVariable', envelopeVariable(), 'envelopeTerms', envelopeTerms(), ...
        'deleteOriginal', true);
    if pl.envelope
        opt.envelopeAxis = numel(pl.dimensions);   % 0-based: the added last dimension
    end
    [b, code, msg] = st.ctx.build(spec, struct(), cell(0, 3), bodyId, st.ctx.now, opt, ...
        ndi.v2.writer.stagedBindings('scope', st));
    if ~isempty(code)
        st = refuse(st, i, 'main', pl.label, '', 'invalid', msg);
        return;
    end
    [st, ok] = checkBodyConditions(st, i, b, pl.label);
    if ~ok
        return;
    end
    stored = [];
    sb = st.ctx.get(bodyId);
    if ~isempty(sb)
        stored = struct('body', sb, 'version', st.ctx.currentVersion(bodyId), ...
            'retracted', isfield(sb, 'retracted') && ~isempty(sb.retracted) && logical(sb.retracted));
    end
    st.R(i).extra{end+1} = struct('id', bodyId, 'body', b, 'stored', stored, ...
        'class', 'sampled_body', 'path', '@data', 'value', pl.role);
end
end

function st = attachFilesBodies(st, i, spec, body)
% the bodies a row's @data gives as files (ndi.v2.writer.sampledData
% 'Files'): one sampled_body each, its members the files in order, copied
% into the database by the commit and then deleted. A body with a Share is
% one body whoever gives it (sharedBodies gives it every owner), its id
% minted from the Share; a body with a Key keys to a standalone value
% written with it (its document and its body are extras of the row too).
files = st.R(i).dataFiles;
for k = 1:numel(files)
    f = files{k};
    label = sprintf('@data{%d}', k);
    keyIds = {};
    if ~isempty(f.key)
        [st, keyId, ok] = attachKeyValue(st, i, spec, f.key, f.key_kind, body, label);
        if ~ok
            return;
        end
        keyIds = {keyId};
    end
    if isempty(f.share)
        bodyId = ndi.v2.writer.mintId('sampled_body', ndi.v2.writer.canonicalJson( ...
            struct('owner', body.id, 'role', sprintf('data files %d', k))));
    else
        bodyId = ndi.v2.writer.mintId('sampled_body', ndi.v2.writer.canonicalJson( ...
            struct('share', f.share)));
    end
    [st, ok] = addFilesBody(st, i, spec, f, body.id, bodyId, keyIds, label);
    if ~ok
        return;
    end
end
end

function [st, keyId, ok] = attachKeyValue(st, i, spec, f, kind, owner, label)
% the standalone value a files-form body keys to ([uneven time is a keyed
% time value], Jess Haley, 2026-11-03): a `value` document of value kind
% KIND, data_body true, its data_type its body's, and its sampled_body.
% Its id is minted from the key's Share (one value, whoever keys to it),
% else from the owner.
ok = false;
if isempty(f.share)
    seed = struct('owner', owner.id, 'role', [label ' key']);
else
    seed = struct('share', f.share);
end
keyId = ndi.v2.writer.mintId('value', ndi.v2.writer.canonicalJson(seed));
vopt = struct('class', 'keyed_value', 'valueKind', char(kind), 'dataType', f.data_type_given);
[v, code, msg] = st.ctx.build(spec, struct(), cell(0, 3), keyId, st.ctx.now, vopt, ...
    ndi.v2.writer.stagedBindings('scope', st));
if ~isempty(code)
    st = refuse(st, i, 'main', [label '.key'], '', 'invalid', msg);
    return;
end
stored = storedOf(st, keyId);
x = struct('id', keyId, 'body', v, 'stored', stored, 'class', 'value', ...
    'path', '@data', 'value', [label ' key']);
st.R(i).extra{end+1} = x;
bodyId = ndi.v2.writer.mintId('sampled_body', ndi.v2.writer.canonicalJson( ...
    struct('owner', keyId, 'role', 'key body')));
[st, ok] = addFilesBody(st, i, spec, f, keyId, bodyId, {}, [label '.key']);
end

function [st, ok] = addFilesBody(st, i, spec, f, ownerId, bodyId, keyIds, label)
ok = false;
uids = cellfun(st.ctx.fileUid, f.files, 'UniformOutput', false);
opt = struct('class', 'sampled_body', 'owner', ownerId, 'file', '', 'files', {f.files}, ...
    'uids', {uids}, 'uid', '', 'format', f.format, 'dimensions', {f.dimensions}, ...
    'covariates', {f.covariates}, 'conditions', {f.conditions}, 'redundant', false, ...
    'notes', f.notes, 'datumOrder', f.datum_order, 'byteOrder', f.byte_order, ...
    'envelopeAxis', [], 'envelopeVariable', envelopeVariable(), ...
    'envelopeTerms', envelopeTerms(), 'deleteOriginal', true, ...
    'compression', f.compression, 'keyIds', {keyIds}, 'fields', f.fields);
[b, code, msg] = st.ctx.build(spec, struct(), cell(0, 3), bodyId, st.ctx.now, opt, ...
    ndi.v2.writer.stagedBindings('scope', st));
if ~isempty(code)
    st = refuse(st, i, 'main', label, '', 'invalid', msg);
    return;
end
[st, good] = checkBodyConditions(st, i, b, label);
if ~good
    return;
end
x = struct('id', bodyId, 'body', b, 'stored', storedOf(st, bodyId), ...
    'class', 'sampled_body', 'path', '@data', 'value', label);
if ~isempty(f.share)
    x.shared = true;
    x.spec = spec;
    x.opt = opt;
end
st.R(i).extra{end+1} = x;
ok = true;
end

function stored = storedOf(st, id)
stored = [];
sb = st.ctx.get(id);
if ~isempty(sb)
    stored = struct('body', sb, 'version', st.ctx.currentVersion(id), ...
        'retracted', isfield(sb, 'retracted') && ~isempty(sb.retracted) && logical(sb.retracted));
end
end

function [st, ok] = checkBodyConditions(st, i, b, label)
% a body's conditions against the registry's condition_bindings: the
% closed list of statistics on a redundant body ([the statistics a pyramid
% level names]) and a decimated level's filter ([a decimated level names
% its filter]); DID-matlab did2.schema.conditionBindingProblems
ok = true;
conds = [];
if isfield(b, 'conditions')
    conds = b.conditions;
end
if isempty(conds)
    return;
end
if ~isfield(st.ctx, 'conditionProblems') || isempty(st.ctx.conditionProblems)
    ok = false;
    st = refuse(st, i, 'main', label, '', 'conditions not checked', ...
        ['This DID-matlab has no did2.schema.conditionBindingProblems, so a body''s ' ...
         'conditions cannot be checked against the registry; nothing is written.']);
    return;
end
[formProblems, listProblems] = st.ctx.conditionProblems(conds, bodyChain(b), b);
problems = [reshape(cellstr(formProblems), 1, []), reshape(cellstr(listProblems), 1, [])];
problems = problems(~cellfun(@isempty, problems));
if ~isempty(problems)
    ok = false;
    st = refuse(st, i, 'main', label, '', 'condition binding', sprintf( ...
        'The body''s conditions break the registry''s condition bindings: %s.', ...
        strjoin(problems, '; ')));
end
end

function t = binaryFormat()
t = struct('node', 'EDAM:format_2333', 'name', 'Binary format');
end

function f = writeBytes(v)
% the array's bytes, little-endian, MATLAB's column-major order, in a
% temporary file the commit copies into the database (and then deletes)
f = [tempname '.bin'];
fid = fopen(f, 'w', 'ieee-le');
if fid < 0
    error('ndi:v2:writer:noTempFile', 'Cannot write the temporary file %s.', f);
end
closer = onCleanup(@() fclose(fid));
if islogical(v)
    fwrite(fid, uint8(v), 'uint8');
else
    fwrite(fid, v, class(v));
end
end

% ======================================================================
% placement: the `session` (or `epoch`) column writes participation
%
% did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
% 2026-12-22 [time places statements, participation places entities]: "An
% entity is in a unit when a placed statement names it, or a relation states
% it (`participates in` a session or an epoch, for any entity ...)", "a group
% follows its members"; [NDI reads by dataset, with units as filters]. The
% writer spec's Q5 (an entity row's `session` column writes the relation that
% places it) and Q1 (how a session-keyed entity is placed so a re-run finds
% it) are answered by them (VH-Lab/NDI-matlab#1470): a session-keyed entity
% row that is not a group writes `participates in` (RO:0000056) from the
% entity to its session, or to the epoch its `epoch` column names (an epoch
% of that session: membership passes upward, so the entity is in the session
% too), as a second document of the row, unless the call or the store
% already holds that relation. A group writes none: it is placed through the
% memberships the same call writes (placed, below).
%
% A recording epoch is keyed by its session (Decided by Jess Haley,
% 2026-12-27 [recording epochs are keyed by session]): its `session` column
% writes the epoch's isPartOf (schema:isPartOf, CTX.epochPlacement) that
% session instead, the relation NDI and DID-matlab's migration write for an
% epoch where membership is stated (ndi.setup.V2.epochSessionLink), and
% never a participation; it has no `epoch` column.

function st = participation(st)
if strcmp(st.opts.Mode, 'retract')
    return;
end
pSpec = [];
if isfield(st.ctx, 'participation')
    pSpec = st.ctx.participation;
end
eSpec = [];
if isfield(st.ctx, 'epochPlacement')
    eSpec = st.ctx.epochPlacement;
end
for i = 1:numel(st.R)
    if ~isEntity(st, i) || ~needsSession(st, i) || st.R(i).refused || isempty(st.R(i).id) ...
            || isGroup(st, i)
        continue;
    end
    if isEpochRow(st, i)
        spec = eSpec;
        nodes = epochPlacingNodes(st.ctx);
        path = '@placement';
    else
        spec = pSpec;
        nodes = {participationNode(st)};
        path = '@participation';
    end
    if isempty(spec)
        continue;   % no template: the row must be placed by a row of the call (placed)
    end
    target = st.R(i).scope;
    if ~isempty(st.R(i).unit)
        if ~epochInSession(st, st.R(i).unit, st.R(i).scope)
            st = refuse(st, i, 'main', 'epoch', st.R(i).unitLocal, 'epoch not in session', sprintf( ...
                ['The epoch "%s" is not in session %s: give an epoch of the row''s session ' ...
                 '(stored in it, or made part of it by an isPartOf row of this call), or leave ' ...
                 'epoch blank.'], st.R(i).unitLocal, st.R(i).scope));
            continue;
        end
        target = st.R(i).unit;
    end
    if ~isempty(callRelation(st, st.R(i).id, target, nodes))
        st.R(i).placedBy = 'row';
        continue;   % a relation row of the call states it
    end
    fields = struct();
    for k = 1:numel(spec.fixed)
        fields = placePath(fields, strsplit(spec.fixed(k).path, '.'), spec.fixed(k).value);
    end
    edges = {'child_id', st.R(i).id, []; 'parent_id', target, []};
    placeholder = '0000000000000000_0000000000000000';
    fields = asDid2BuildWrites(spec, fields);
    [b, code, msg] = st.ctx.build(spec, fields, edges, placeholder, st.ctx.now, [], ...
        ndi.v2.writer.stagedBindings('scope', st));
    if ~isempty(code)
        st = refuse(st, i, 'main', 'session', target, 'invalid', ...
            sprintf('The row''s %s relation cannot be built: %s', ...
            ternary(isEpochRow(st, i), 'isPartOf', 'participates in'), msg));
        continue;
    end
    keyText = ndi.v2.writer.canonicalJson(keyOf(b, spec));
    id = '';
    cands = st.ctx.candidates('relation', st.R(i).id);
    for c = 1:numel(cands)
        if strcmp(ndi.v2.writer.canonicalJson(keyOf(cands{c}, spec)), keyText)
            id = char(cands{c}.id);
            break;
        end
    end
    if isempty(id)
        id = ndi.v2.writer.mintId('relation', keyText);
    end
    b.id = id;
    stored = [];
    sb = st.ctx.get(id);
    if ~isempty(sb)
        stored = struct('body', sb, 'version', st.ctx.currentVersion(id), ...
            'retracted', isfield(sb, 'retracted') && ~isempty(sb.retracted) && logical(sb.retracted));
    end
    st.R(i).extra{end+1} = struct('id', id, 'body', b, 'stored', stored, ...
        'class', spec.className, 'path', path, 'value', target);
    st.R(i).placedBy = 'participation';
end
end

function n = participationNode(st)
n = 'RO:0000056';
if isfield(st.ctx, 'participation') && ~isempty(st.ctx.participation)
    f = st.ctx.participation.fixed(strcmp({st.ctx.participation.fixed.path}, 'relation'));
    if ~isempty(f)
        n = termKey(f(1).value);
    end
end
end

function tf = isGroup(st, i)
groups = {'NCIT:C43359'};
if isfield(st.ctx, 'groupTypes')
    groups = st.ctx.groupTypes;
end
tf = any(strcmp(st.R(i).typeNode, groups));
end

function j = callRelation(st, child, parent, nodes)
% the first relation row of the call, not refused, from CHILD to PARENT whose
% relation is one of NODES ([] when none)
if ischar(nodes)
    nodes = {nodes};
end
j = [];
for k = 1:numel(st.R)
    if isEntity(st, k) || st.R(k).refused || isempty(st.R(k).body) ...
            || ~strcmp(st.parts(st.R(k).part).spec.kind, 'relation')
        continue;
    end
    b = st.R(k).body;
    if strcmp(edgeTarget(b, 'child_id'), child) && strcmp(edgeTarget(b, 'parent_id'), parent) ...
            && any(strcmp(termKey(fieldOf(b, 'relation')), nodes))
        j = k;
        return;
    end
end
end

function tf = epochInSession(st, epochId, sessionId)
% the epoch is stored in the session, an epoch row of the call is keyed by
% (and so placed in) that session, or an isPartOf row of the call puts it there
tf = false;
if isfield(st.ctx, 'sessionsOf') && ~isempty(st.ctx.get(epochId))
    tf = any(strcmp(st.ctx.sessionsOf(epochId), sessionId));
end
if ~tf && isKey(st.idIndex, epochId)
    j = st.idIndex(epochId);
    tf = isEpochRow(st, j) && ~st.R(j).refused && strcmp(st.R(j).scope, sessionId);
end
if ~tf
    tf = ~isempty(callRelation(st, epochId, sessionId, epochPlacingNodes(st.ctx)));
end
end

function tf = placedIn(st, id, sessionId)
% is ID placed in SESSIONID by this call or the store: a session-keyed entity
% row of the call in that session, a placing relation row of the call to it,
% or a stored document the session index lists in it
tf = false;
if isKey(st.idIndex, id)
    j = st.idIndex(id);
    if isEntity(st, j) && ~st.R(j).refused && needsSession(st, j) && strcmp(st.R(j).scope, sessionId) ...
            && ~isempty(st.R(j).placedBy)
        tf = true;
        return;
    end
end
nodes = unique([reshape(st.ctx.placing, 1, []), {participationNode(st)}]);
if ~isempty(callRelation(st, id, sessionId, nodes))
    tf = true;
    return;
end
% a participates in row of the call to an epoch of the session: membership
% passes upward
for k = 1:numel(st.R)
    if isEntity(st, k) || st.R(k).refused || isempty(st.R(k).body) ...
            || ~strcmp(st.parts(st.R(k).part).spec.kind, 'relation')
        continue;
    end
    b = st.R(k).body;
    if strcmp(edgeTarget(b, 'child_id'), id) && strcmp(termKey(fieldOf(b, 'relation')), participationNode(st)) ...
            && epochInSession(st, edgeTarget(b, 'parent_id'), sessionId)
        tf = true;
        return;
    end
end
if isfield(st.ctx, 'sessionsOf') && ~isempty(st.ctx.get(id))
    tf = any(strcmp(st.ctx.sessionsOf(id), sessionId));
end
end

function ok = placedByMembers(st, i)
% a group is placed in its session when a `member of` row of the call names
% it as parent and that member is placed in the session ([time places
% statements, participation places entities]: "a group follows its members")
ok = false;
member = 'RO:0002350';
if isfield(st.ctx, 'membership')
    member = st.ctx.membership;
end
for k = 1:numel(st.R)
    if isEntity(st, k) || st.R(k).refused || isempty(st.R(k).body) ...
            || ~strcmp(st.parts(st.R(k).part).spec.kind, 'relation')
        continue;
    end
    b = st.R(k).body;
    if strcmp(termKey(fieldOf(b, 'relation')), member) && strcmp(edgeTarget(b, 'parent_id'), st.R(i).id) ...
            && placedIn(st, edgeTarget(b, 'child_id'), st.R(i).scope)
        ok = true;
        return;
    end
end
end

% ======================================================================
% Q1: an entity keyed by its session is placed, so a re-run finds it

function st = placed(st)
for i = 1:numel(st.R)
    if ~isEntity(st, i) || ~needsSession(st, i) || st.R(i).refused || ~isempty(st.R(i).stored) ...
            || strcmp(st.opts.Mode, 'retract')
        continue;
    end
    ok = ~isempty(st.R(i).placedBy);
    for j = 1:numel(st.R)
        if ok
            break;
        end
        if isEntity(st, j) || st.R(j).refused || isempty(st.R(j).body)
            continue;
        end
        b = st.R(j).body;
        spec = st.parts(st.R(j).part).spec;
        placing = reshape(st.ctx.placing, 1, []);
        if isEpochRow(st, i)
            placing = epochPlacingNodes(st.ctx);   % an epoch is part of its session
        end
        if strcmp(spec.kind, 'relation') && strcmp(edgeTarget(b, 'child_id'), st.R(i).id) ...
                && strcmp(edgeTarget(b, 'parent_id'), st.R(i).scope) ...
                && any(strcmp(termKey(fieldOf(b, 'relation')), placing))
            ok = true;
        elseif any(strcmp(spec.chain, 'interaction')) && strcmp(edgeTarget(b, 'entity_id'), st.R(i).id) ...
                && any(strcmp(edgeTargets(b, 'frame_id'), st.R(i).scope))
            ok = true;
        end
    end
    if ~ok && isGroup(st, i)
        ok = placedByMembers(st, i);
    end
    if ok
        continue;
    end
    if isGroup(st, i)
        st = refuse(st, i, 'main', 'session', st.R(i).scope, 'not placed', ...
            ['A new group keyed by its session is placed through its members: give, in the ' ...
             'same call, a member of row from a member placed in that session (by its ' ...
             'session column, a participates in row, or as stored), or a placing relation ' ...
             'to the session. A group follows its members ([time places statements, ' ...
             'participation places entities]).']);
    elseif isEpochRow(st, i)
        st = refuse(st, i, 'main', 'session', st.R(i).scope, 'not placed', ...
            ['A new recording epoch is placed in its session by its isPartOf relation to it ' ...
             '(its session column writes it, or an isPartOf row of the same call states it); ' ...
             'without one a re-run cannot find it ([recording epochs are keyed by session]).']);
    else
        st = refuse(st, i, 'main', 'session', st.R(i).scope, 'not placed', ...
            ['A new entity keyed by its session must be placed in that session by a document ' ...
             'of the same call (its participates in relation, a placing relation to the ' ...
             'session, or an interaction framed by it), or a re-run cannot find it.']);
    end
end
end

% ======================================================================
% 8. the plan

function st = sharedBodies(st)
% A FILE LISTED BY LOCATION BY SEVERAL ROWS IS ONE BODY (Builder's choice,
% VH-Lab/NDI-matlab#1264): an epoch's file is "shared by the electrodes
% recorded in it" ([epoch files as data bodies], Jess Haley, 2026-10-21),
% so the body of a file several rows of the call list (fileListCell) is
% one opaque_body whose `owner_id` repeats, one per row, in row order (T15;
% did2.build.opaqueBody takes several owners). Its id is minted from the
% file's path (attachFileBody), so every row's copy is the same document;
% each copy is rebuilt here with every owner, and the commit writes it once
% (finish). A refused row is no owner. A shared files-form @data body
% (ndi.v2.writer.sampledData 'Share') is one body the same way; the body of
% the value it keys to is owned by that value, not by the rows, so its
% owner is the one value however many rows key to it.
owners = containers.Map('KeyType', 'char', 'ValueType', 'any');
order = {};
for i = 1:numel(st.R)
    if st.R(i).refused || isempty(st.R(i).id)
        continue;
    end
    for k = 1:numel(st.R(i).extra)
        x = st.R(i).extra{k};
        if ~isfield(x, 'shared') || ~x.shared
            continue;
        end
        if ~isKey(owners, x.id)
            owners(x.id) = {};
            order{end+1} = x.id; %#ok<AGROW>
        end
        % the body's own owner: the row's document, or, for the body of
        % the standalone value a files-form @data keys to (attachKeyValue),
        % that value, which every row keying to it shares
        own = st.R(i).id;
        if isfield(x, 'opt') && isfield(x.opt, 'owner') && ischar(x.opt.owner) && ~isempty(x.opt.owner)
            own = x.opt.owner;
        end
        o = owners(x.id);
        if ~any(strcmp(o, own))
            o{end+1} = own; %#ok<AGROW>
        end
        owners(x.id) = o;
    end
end
for n = 1:numel(order)
    id = order{n};
    o = owners(id);
    if numel(o) < 2
        continue;
    end
    built = [];
    for i = 1:numel(st.R)
        if st.R(i).refused
            continue;
        end
        for k = 1:numel(st.R(i).extra)
            x = st.R(i).extra{k};
            if ~isfield(x, 'shared') || ~x.shared || ~strcmp(x.id, id)
                continue;
            end
            if isempty(built)
                opt = x.opt;
                opt.owner = o;
                [built, code, msg] = st.ctx.build(x.spec, struct(), cell(0, 3), id, st.ctx.now, opt, ...
                    ndi.v2.writer.stagedBindings('scope', st));
                if ~isempty(code)
                    st = refuse(st, i, 'main', x.path, x.value, 'invalid', msg);
                    built = [];
                    break;
                end
            end
            x.body = built;
            st.R(i).extra{k} = x;
        end
    end
end
end

function st = outcome(st, i)
r = st.R(i);
if r.refused
    st.R(i).outcome = 'refused';
    return;
end
reason = r.reason;
if isempty(reason)
    reason = char(st.opts.Reason);
end
mode = st.opts.Mode;
s = r.stored;
switch mode
    case 'create'
        if ~isempty(s)
            st = refuse(st, i, 'main', '', '', 'exists', ...
                sprintf('A document with this key is stored (%s); Mode create writes only new keys.', r.id));
            st.R(i).outcome = 'refused';
            return;
        end
        st.R(i).outcome = 'create';
        st = bodyOutcome(st, i);
    case 'update'
        if isempty(s)
            st.R(i).outcome = 'create';
        else
            st.R(i).basedOn = s.version;
            [same, changed] = compare(s.body, r.body);
            if same && ~s.retracted
                st.R(i).outcome = 'unchanged';
            else
                st.R(i).changed = changed;
                st.R(i).outcome = 'new version';
            end
        end
        st = bodyOutcome(st, i);
    case 'retract'
        if isempty(s)
            st = refuse(st, i, 'main', '', '', 'not found', 'No stored document has this row''s key.');
            st.R(i).outcome = 'refused';
            return;
        end
        if s.retracted
            st = refuse(st, i, 'main', '', '', 'already retracted', sprintf('%s is already retracted.', r.id));
            st.R(i).outcome = 'refused';
            return;
        end
        st.R(i).basedOn = s.version;
        st.R(i).outcome = 'retract';
end
if any(strcmp(st.R(i).outcome, {'new version', 'retract'})) && isempty(strtrim(reason))
    st = refuse(st, i, 'main', '@reason', '', 'no reason', ...
        'A new version or a retraction needs a reason: give Reason, or this row''s @reason.');
    st.R(i).outcome = 'refused';
    return;
end
st.R(i).reason = reason;
end

function st = bodyOutcome(st, i)
% an attached file's body: created, unchanged or a new version
for k = 1:numel(st.R(i).extra)
    x = st.R(i).extra{k};
    if isempty(x.stored)
        x.outcome = 'create';
    else
        [same, ~] = compare(x.stored.body, x.body);
        if same && ~x.stored.retracted
            x.outcome = 'unchanged';
        else
            x.outcome = 'new version';
        end
    end
    st.R(i).extra{k} = x;
    if strcmp(st.R(i).outcome, 'unchanged') && ~strcmp(x.outcome, 'unchanged')
        st.R(i).outcome = 'new version';
        st.R(i).changed(end+1) = struct('path', x.path, 'old', '', 'new', x.value);
    end
end
end

function [same, changed] = compare(stored, built)
% spec 6.1: canonical JSON of the whole document, the version and identity
% fields left out; a blank optional cell is absent in the new version
a = flat(content(stored), '');
b = flat(content(built), '');
same = isequal(sortrows(a), sortrows(b));
changed = struct('path', {}, 'old', {}, 'new', {});
if same
    return;
end
paths = union(a(:, 1), b(:, 1));
for k = 1:numel(paths)
    oa = lookup(a, paths{k});
    ob = lookup(b, paths{k});
    if ~strcmp(oa, ob)
        changed(end+1) = struct('path', paths{k}, 'old', oa, 'new', ob); %#ok<AGROW>
    end
end
end

function v = lookup(pairs, p)
v = '';
at = find(strcmp(pairs(:, 1), p), 1);
if ~isempty(at)
    v = pairs{at, 2};
end
end

function x = content(body)
x = normal(body);
for f = {'id', 'document_creation_timestamp', 'version', 'version_reason', 'version_by', 'retracted'}
    if isfield(x, f{1})
        x = rmfield(x, f{1});
    end
end
if isfield(x, 'files') && isstruct(x.files) && isfield(x.files, 'file_info')
    fi = x.files.file_info;
    for k = 1:numel(fi)
        if iscell(fi)
            e = fi{k};
        else
            e = fi(k);
        end
        if isfield(e, 'locations')
            L = e.locations;
            % where an INGESTED file was copied from is not content (the
            % bytes are, by uid); where a file recorded by location is,
            % is: it is where the database reads it ([a file row can leave
            % the file in place]), so a moved file is a new version
            drops = {'location', 'delete_original', 'parameters'};
            if isstruct(L) && isscalar(L) && isfield(L, 'ingest') && ~isempty(L.ingest) ...
                    && ~logical(L.ingest(1))
                drops = {'delete_original', 'parameters'};
            end
            for drop = drops
                if isstruct(L) && isfield(L, drop{1})
                    L = rmfield(L, drop{1});
                end
            end
            e.locations = L;
        end
        if iscell(fi)
            fi{k} = e;
        else
            fi(k) = e;
        end
    end
    x.files.file_info = fi;
end
end

function x = normal(x)
% the value as JSON reads it back, so a built and a stored body compare alike
if isempty(x)
    return;
end
x = jsondecode(jsonencode(x));
end

function pairs = flat(x, prefix)
% (path, canonical JSON) for every leaf; an array is one leaf
pairs = cell(0, 2);
if isstruct(x) && isscalar(x)
    names = fieldnames(x);
    for k = 1:numel(names)
        pairs = [pairs; flat(x.(names{k}), joinPath(prefix, names{k}))]; %#ok<AGROW>
    end
else
    pairs = {prefix, ndi.v2.writer.canonicalJson(x)};
end
end

% ---- [a retraction lists its dependents] -----------------------------

function ids = ownedBodies(st, i, deps)
% the data bodies among DEPS that row I's statement owns: a body (opaque_body or
% sampled_body) whose every `owner_id` names ID. Builder's choice: a body
% shared with another owner (owner_id repeats, T15) is not owned by one of
% them, and stays a dependent.
ids = {};
id = st.R(i).id;
if ~strcmp(st.parts(st.R(i).part).spec.kind, 'statement')
    return;
end
for k = 1:numel(deps)
    b = st.ctx.get(deps{k});
    if isempty(b) || ~isfield(b, 'document_class') || ...
            ~any(strcmp(char(b.document_class.class_name), {'opaque_body', 'sampled_body'}))
        continue;
    end
    owners = edgeTargets(b, 'owner_id');
    if ~isempty(owners) && all(strcmp(owners, id))
        ids{end+1} = deps{k}; %#ok<AGROW>
    end
end
end

function ids = placingRelations(st, i, deps)
% the relations among DEPS that place row I's entity: its `participates in`
% a session or an epoch, and its `member of` a group, each with the entity
% as child ([retracting an entity retracts the relations that place it],
% Jess Haley, 2026-12-26). Builder's choice: only these two relations, and
% only with the entity as child_id. A relation another entity holds to this
% one (a member of this group, a participant in this session or epoch), a
% `part of`, `located in` or `isPartOf` with it as child, and a statement
% about it are not its placing relations, and stay dependents. A recording
% epoch's isPartOf its session is its placing relation (the one its
% `session` column writes: [recording epochs are keyed by session]), and
% goes with it (Builder's choice).
ids = {};
if ~isEntity(st, i)
    return;
end
id = st.R(i).id;
member = 'RO:0002350';
if isfield(st.ctx, 'membership') && ~isempty(st.ctx.membership)
    member = char(st.ctx.membership);
end
nodes = {participationNode(st), member};
if isEpochRow(st, i)
    nodes = [nodes, epochPlacingNodes(st.ctx)];
end
for k = 1:numel(deps)
    b = st.ctx.get(deps{k});
    if isempty(b) || ~isfield(b, 'relation')
        continue;
    end
    if any(strcmp(termKey(fieldOf(b, 'relation')), nodes)) && strcmp(edgeTarget(b, 'child_id'), id) ...
            && ~strcmp(edgeTarget(b, 'parent_id'), id)
        ids{end+1} = deps{k}; %#ok<AGROW>
    end
end
end

function st = checkDependents(st)
% a retraction lists its dependents; those it retracts with it (a
% statement's owned bodies, an entity's placing relations) are listed first
% and need no KeepDependents; any other current document that points at it
% and is not retracted in the same call refuses the row
retracting = {};
for i = 1:numel(st.R)
    if strcmp(st.R(i).outcome, 'retract')
        retracting{end+1} = st.R(i).id; %#ok<AGROW>
    end
end
% pass 1: what each row retracts with it
withIt = {};
blockers = cell(1, numel(st.R));
for i = 1:numel(st.R)
    if ~strcmp(st.R(i).outcome, 'retract')
        continue;
    end
    d = reshape(st.ctx.dependents(st.R(i).id), 1, []);
    % the data bodies the statement owns are retracted with it, without
    % KeepDependents, and listed first ([retracting a statement retracts
    % the bodies it owns], Jess Haley, 2026-12-22); likewise the relations
    % that place the entity ([retracting an entity retracts the relations
    % that place it], Jess Haley, 2026-12-26)
    owned = [reshape(ownedBodies(st, i, d), 1, []), reshape(placingRelations(st, i, d), 1, [])];
    % Builder's choice: a placing relation retracted by its own row of the
    % call is not retracted twice
    owned = owned(~ismember(owned, [retracting, withIt]));
    extraDeps = {};
    for k = 1:numel(owned)
        b = st.ctx.get(owned{k});
        st.R(i).extra{end+1} = struct('id', owned{k}, 'body', b, ...
            'stored', struct('body', b, 'version', st.ctx.currentVersion(owned{k}), 'retracted', false), ...
            'class', char(b.document_class.class_name), 'outcome', 'retract');
        if isfield(b, 'relation')
            % Builder's choice: what points at a placing relation retracted
            % with the entity is a dependent of the retraction too
            extraDeps = [extraDeps, reshape(st.ctx.dependents(owned{k}), 1, [])]; %#ok<AGROW>
        end
    end
    withIt = [withIt, owned]; %#ok<AGROW>
    rest = setdiff([d, extraDeps], owned, 'stable');
    st.R(i).dependents = [owned, reshape(rest, 1, [])];
    blockers{i} = rest;
end
% pass 2: what stays refuses the row, unless KeepDependents
for i = 1:numel(st.R)
    if ~strcmp(st.R(i).outcome, 'retract')
        continue;
    end
    staying = setdiff(blockers{i}, [retracting, withIt], 'stable');
    if ~isempty(staying) && ~logical(st.opts.KeepDependents)
        st = refuse(st, i, 'main', '', st.R(i).id, 'has dependents', sprintf( ...
            ['%d current document(s) point at %s and are not retracted in this call: %s. ' ...
             'Retract them in the same call, or pass KeepDependents (they stay, and a link ' ...
             'from them shows this retraction''s reason).'], numel(staying), st.R(i).id, ...
            strjoin(staying, ', ')));
        st.R(i).outcome = 'refused';
    end
end
end

% ======================================================================
% stored, not in the input ([rows that left the folder are listed], Jess
% Haley, 2026-12-27: "on a re-run the writer's preview lists stored
% documents whose rows are no longer in the input, count first; a
% corrected time ... is shown side by side with the old statement; the
% writer never retracts on its own"; VH-Lab/NDI-matlab#1507)

function L = emptyLeft()
L = struct('measured', false, 'inspected', 0, 'count', 0, ...
    'by_part', struct('part', {}, 'measured', {}, 'inspected', {}, 'count', {}), ...
    'documents', struct('part', {}, 'id', {}, 'class', {}, 'version', {}, 'label', {}, 'beside', {}));
end

function st = leftStored(st)
L = emptyLeft();
if strcmp(st.opts.Mode, 'retract')
    st.left = L;   % a retraction names what it retracts; it lists nothing
    return;
end
L.measured = true;
inCall = callIds(st);
parts = [st.R.part];
for p = 1:numel(st.parts)
    spec = st.parts(p).spec;
    rows = find(parts == p);
    [cands, measured] = scopeCandidates(st, spec, rows);
    ref = [];
    for i = rows
        if ~isempty(st.R(i).body)
            ref = st.R(i).body;
            break;
        end
    end
    seen = {};
    n = 0;
    m = 0;
    for c = 1:numel(cands)
        b = cands{c};
        id = char(b.id);
        if any(strcmp(seen, id))
            continue;
        end
        seen{end+1} = id; %#ok<AGROW>
        n = n + 1;
        if any(strcmp(inCall, id)) || isRetractedBody(b) || ~sameTemplate(b, spec, ref)
            continue;
        end
        m = m + 1;
        chain = bodyChain(b);
        L.documents(end+1) = struct('part', st.parts(p).label, 'id', id, 'class', chain{1}, ...
            'version', st.ctx.currentVersion(id), 'label', labelOf(b), ...
            'beside', besideRows(st, rows, b, spec)); %#ok<AGROW>
    end
    L.by_part(end+1) = struct('part', st.parts(p).label, 'measured', measured, 'inspected', n, 'count', m);
    L.inspected = L.inspected + n;
    L.count = L.count + m;
end
st.left = L;
end

function K = kindStatements(st)
% REPORT.kind_statements (see the help): the entity rows the call creates or
% versions whose type a kind row names, and which of them has no kind
% statement in the call or in the store
K = struct('measured', false, 'why', '', 'kinds', 0, 'inspected', 0, 'kind_defined', 0, ...
    'count', 0, 'flag', 'none', ...
    'entities', struct('part', {}, 'row', {}, 'label', {}, 'id', {}, 'entity_type', {}, 'variable', {}));
if ~isfield(st.ctx, 'kindDefining') || isempty(st.ctx.kindDefining)
    K.why = 'the context gives no kind-defining rows (CTX.kindDefining)';
    return;
end
kd = st.ctx.kindDefining;
K.flag = kd.flag;
K.kinds = numel(kd.kinds);
if isempty(kd.kinds)
    K.why = sprintf(['the binding registry flags no kind_defining (or subject_defining) ' ...
        'row that names an entity type (%d rows read, %d flagged)'], kd.rows_read, kd.flagged);
    return;
end
if strcmp(st.opts.Mode, 'retract')
    K.why = 'a retraction writes no entity';
    return;
end
K.measured = true;
kindTypes = cellfun(@(x) lower(strtrim(x)), {kd.kinds.entity_type}, 'UniformOutput', false);
for i = 1:numel(st.R)
    r = st.R(i);
    spec = st.parts(r.part).spec;
    if ~strcmp(spec.kind, 'entity') || r.refused || ~any(strcmp(r.outcome, {'create', 'new version'}))
        continue;
    end
    K.inspected = K.inspected + 1;
    t = r.typeNode;
    et = fieldOf(r.body, 'entity_type');
    if isstruct(et) && isfield(et, 'node') && ~isempty(et.node)
        t = char(et.node);
    end
    at = find(strcmp(kindTypes, lower(strtrim(t))));
    if isempty(at)
        continue;
    end
    K.kind_defined = K.kind_defined + 1;
    for a = at
        v = kd.kinds(a).variable;
        if hasKindStatement(st, r.id, v)
            continue;
        end
        K.count = K.count + 1;
        % the entity is named by its local_identifier (the row's key, as
        % stored_not_in_input names a stored one); the row's @row label (by
        % default its number, already in `row`) only when it has none
        lab = r.local;
        if isempty(lab)
            lab = labelOf(r.body);
        end
        if isempty(lab)
            lab = r.label;
        end
        K.entities(end+1) = struct('part', st.parts(r.part).label, 'row', r.row, 'label', lab, ...
            'id', r.id, 'entity_type', t, 'variable', v); %#ok<AGROW>
    end
end
end

function tf = hasKindStatement(st, id, v)
% a current assertion about ID whose variable is V: a row of the call that
% is not refused or retracted, or a stored one that is not retracted
tf = false;
for i = 1:numel(st.R)
    r = st.R(i);
    if ~strcmp(st.parts(r.part).spec.kind, 'statement') || r.refused || isempty(r.body) ...
            || any(strcmp(r.outcome, {'refused', 'retract'}))
        continue;
    end
    if isKindAssertion(r.body, id, v)
        tf = true;
        return;
    end
end
if isempty(id)
    return;
end
cands = st.ctx.candidates('statement', id);
if isstruct(cands)
    cands = num2cell(cands);
end
for k = 1:numel(cands)
    b = cands{k};
    if ~isRetractedBody(b) && isKindAssertion(b, id, v)
        tf = true;
        return;
    end
end
end

function tf = isKindAssertion(b, id, v)
tf = any(strcmp(bodyChain(b), 'assertion')) && strcmp(edgeTarget(b, 'entity_id'), id) ...
    && strcmpi(termKey(fieldOf(b, 'variable')), strtrim(char(v.node)));
end

function ids = callIds(st)
% every document the call's rows name or write
ids = {};
for i = 1:numel(st.R)
    if ~isempty(st.R(i).id)
        ids{end+1} = st.R(i).id; %#ok<AGROW>
    end
    for k = 1:numel(st.R(i).extra)
        if isfield(st.R(i).extra{k}, 'id')
            ids{end+1} = char(st.R(i).extra{k}.id); %#ok<AGROW>
        end
    end
end
end

function [cands, measured] = scopeCandidates(st, spec, rows)
% the stored documents in the scope of one part's rows (Builder's choice:
% the scope is what the rows name; see the help's stored_not_in_input)
cands = {};
measured = true;
if strcmp(spec.kind, 'entity')
    if ~isfield(st.ctx, 'entitiesOf')
        measured = false;   % not measured, never "none"
        return;
    end
    asked = {};
    for i = rows
        if isempty(st.R(i).typeNode) || isempty(st.R(i).scope)
            continue;
        end
        sid = '';
        if needsSession(st, i)
            sid = st.R(i).scope;
        end
        k = [st.R(i).typeNode '|' sid];
        if any(strcmp(asked, k))
            continue;
        end
        asked{end+1} = k; %#ok<AGROW>
        cands = [cands, reshape(st.ctx.entitiesOf(st.R(i).typeNode, sid), 1, [])]; %#ok<AGROW>
    end
    return;
end
asked = {};
for i = rows
    b = st.R(i).body;
    if isempty(b)
        continue;
    end
    switch spec.kind
        case 'statement'
            targets = edgeTargets(b, 'entity_id');
        case 'relation'
            targets = edgeTargets(b, 'child_id');
        case 'time_reference'
            targets = edgeTargets(b, 'frame_id');
        case 'undirected_relation'
            targets = edgeTargets(b, 'relatum_id');
        case 'coordinate_system'
            targets = edgeTargets(b, 'referent_id');
        case 'clock_alignment'
            targets = edgeTargets(b, 'input_id');
        case 'method'
            targets = {strtrim(char(fieldOf(b, 'name')))};
        otherwise
            targets = {};
    end
    for t = 1:numel(targets)
        if any(strcmp(asked, targets{t}))
            continue;
        end
        asked{end+1} = targets{t}; %#ok<AGROW>
        cands = [cands, reshape(st.ctx.candidates(spec.kind, targets{t}), 1, [])]; %#ok<AGROW>
    end
end
end

function tf = sameTemplate(b, spec, ref)
% of the part's class chain (read from a built row) and its fixed values
tf = false;
if isempty(ref) || ~isequal(sort(bodyChain(b)), sort(bodyChain(ref)))
    return;
end
for k = 1:numel(spec.fixed)
    v = spec.fixed(k).value;
    if isstruct(v) && isfield(v, 'node')
        got = b;
        for seg = strsplit(spec.fixed(k).path, '.')
            got = fieldOf(got, seg{1});
        end
        if ~strcmp(termKey(got), termKey(v))
            return;
        end
    end
end
tf = true;
end

function tf = isRetractedBody(b)
tf = isfield(b, 'retracted') && ~isempty(b.retracted) && logical(b.retracted);
end

function t = labelOf(b)
t = '';
if isfield(b, 'local_identifier') && ~isempty(b.local_identifier)
    t = char(b.local_identifier);
elseif isfield(b, 'name') && ischar(b.name)
    t = b.name;
end
end

function out = besideRows(st, rows, b, spec)
% the rows of the part the call creates whose key is the stored one's in
% everything but the time ([rows that left the folder are listed]: "a
% corrected time ... is shown side by side with the old statement")
out = struct('row', {}, 'label', {}, 'id', {});
if ~any(strcmp(spec.kind, {'statement', 'relation', 'time_reference'}))
    return;
end
k = timelessKey(b, spec);
for i = rows
    if ~strcmp(st.R(i).outcome, 'create') || isempty(st.R(i).body)
        continue;
    end
    if strcmp(timelessKey(st.R(i).body, spec), k)
        out(end+1) = struct('row', st.R(i).row, 'label', st.R(i).label, 'id', st.R(i).id); %#ok<AGROW>
    end
end
end

function t = timelessKey(body, spec)
key = keyOf(body, spec);
for f = {'time', 'reading'}
    if isfield(key, f{1})
        key = rmfield(key, f{1});
    end
end
t = ndi.v2.writer.canonicalJson(key);
end

% ======================================================================
% the report

function [report, writes] = finish(st)
writes = struct('adds', {{}}, 'updates', struct('doc', {}, 'BasedOn', {}, 'Reason', {}, 'By', {}), ...
    'retracts', struct('id', {}, 'BasedOn', {}, 'Reason', {}, 'By', {}));
by = char(st.opts.By);
if isempty(by) && isfield(st.ctx, 'by')
    by = char(st.ctx.by);
end
counts = struct('create', 0, 'new_version', 0, 'unchanged', 0, 'retract', 0, 'refused', 0);
perRow = struct('part', {}, 'row', {}, 'label', {}, 'outcome', {}, 'id', {}, 'class', {}, ...
    'based_on', {}, 'changed', {}, 'dependents', {}, 'documents', {});
docCounts = struct('class', {}, 'count', {});
anyRefused = ~isempty(st.refusals);
for i = 1:numel(st.R)
    r = st.R(i);
    spec = st.parts(r.part).spec;
    o = r.outcome;
    if r.refused
        o = 'refused';
    end
    counts.(strrep(o, ' ', '_')) = counts.(strrep(o, ' ', '_')) + 1;
    docs = {};
    switch o
        case 'create'
            writes.adds{end+1} = r.body;
            docs{end+1} = r.id; %#ok<AGROW>
            docCounts = countDoc(docCounts, spec.className);
        case 'new version'
            if ~isempty(r.body) && ~(isfield(r, 'changed') && ~isempty(r.changed) && ...
                    all(ismember({r.changed.path}, {'@file', '@location', '@data', '@participation', '@placement', '@time'})))
                writes.updates(end+1) = struct('doc', r.body, 'BasedOn', r.basedOn, ...
                    'Reason', r.reason, 'By', by);
                docs{end+1} = r.id; %#ok<AGROW>
                docCounts = countDoc(docCounts, spec.className);
            end
        case 'retract'
            % the bodies the statement owns, or the relations that place
            % the entity, first; then the row's own document
            for k = 1:numel(r.extra)
                x = r.extra{k};
                if strcmp(x.outcome, 'retract') && any(strcmp({writes.retracts.id}, x.id))
                    continue;   % a body two rows of the call share, retracted once
                end
                if strcmp(x.outcome, 'retract')
                    writes.retracts(end+1) = struct('id', x.id, 'BasedOn', x.stored.version, ...
                        'Reason', r.reason, 'By', by);
                    docs{end+1} = x.id; %#ok<AGROW>
                    docCounts = countDoc(docCounts, x.class);
                end
            end
            writes.retracts(end+1) = struct('id', r.id, 'BasedOn', r.basedOn, 'Reason', r.reason, 'By', by);
            docs{end+1} = r.id; %#ok<AGROW>
            docCounts = countDoc(docCounts, spec.className);
    end
    if ~strcmp(o, 'refused')
        for k = 1:numel(r.extra)
            x = r.extra{k};
            if strcmp(x.outcome, 'create') && any(cellfun(@(b) strcmp(char(b.id), char(x.id)), writes.adds))
                continue;   % a shared time or body two rows of the call name, written once
            end
            if strcmp(x.outcome, 'create')
                writes.adds{end+1} = x.body;
            elseif strcmp(x.outcome, 'new version')
                if any(arrayfun(@(u) strcmp(char(u.doc.id), char(x.id)), writes.updates))
                    continue;   % a body two rows of the call share, versioned once
                end
                writes.updates(end+1) = struct('doc', x.body, 'BasedOn', x.stored.version, ...
                    'Reason', r.reason, 'By', by);
            else
                continue;
            end
            docs{end+1} = x.id; %#ok<AGROW>
            docCounts = countDoc(docCounts, x.class);
        end
    end
    perRow(end+1) = struct('part', st.parts(r.part).label, 'row', r.row, 'label', r.label, ...
        'outcome', o, 'id', r.id, 'class', spec.className, 'based_on', r.basedOn, ...
        'changed', r.changed, 'dependents', {r.dependents}, 'documents', {docs}); %#ok<AGROW>
end
report = struct('mode', st.opts.Mode, 'rows', st.sheetRows, 'outcomes', counts, ...
    'per_row', perRow, 'refusals', st.refusals, 'staged_terms', st.staged, ...
    'staged_bindings', ndi.v2.writer.stagedBindings('report', st), ...
    'documents', docCounts, 'committed', false, 'commit_id', '');
report.pyramid_suggestions = st.suggestions;
if anyRefused
    % a call with any refusal commits nothing (spec 7.2)
    writes = struct('adds', {{}}, 'updates', writes.updates([]), 'retracts', writes.retracts([]));
end
end

function c = countDoc(c, cls)
at = find(strcmp({c.class}, cls), 1);
if isempty(at)
    c(end+1) = struct('class', cls, 'count', 1);
else
    c(at).count = c(at).count + 1;
end
end

% ======================================================================
% small helpers

function s = placePath(s, parts, v)
if numel(parts) == 1
    s.(parts{1}) = v;
    return;
end
inner = struct();
if isfield(s, parts{1}) && isstruct(s.(parts{1})) && isscalar(s.(parts{1}))
    inner = s.(parts{1});
end
s.(parts{1}) = placePath(inner, parts(2:end), v);
end

function p = joinPath(prefix, name)
if isempty(prefix)
    p = name;
else
    p = [prefix '.' name];
end
end

function out = ternary(c, a, b)
if c
    out = a;
else
    out = b;
end
end
