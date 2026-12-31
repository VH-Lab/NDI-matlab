function report = run(where, parts, varargin)
%RUN Preview or commit one v2 write call: the hidden batch writer.
%
%   REPORT = ndi.v2.writer.run(WHERE, PARTS, 'Name', value, ...) plans the
%   rows of PARTS (ndi.v2.writer.plan) against the v2 database WHERE names
%   (ndi.v2.writer.context) and, unless 'Preview' is true, commits what the
%   plan writes in ONE did2.database.sqlitedb.commitBatch: all of it, or
%   nothing ([v2 writer design], Jess Haley, 2026-12-18: "every call can be
%   previewed (`preview`, dry run) and commits all or nothing, recording
%   provenance"). A call with any refusal commits nothing.
%
%   People reach it through ndi.entity, ndi.statement and ndi.relation
%   (create, retract, preview) and ndi.v2.batch.
%
%   PARTS: a struct array, `label`, `spec` (ndi.v2.writer.kindSpec) and
%   `rows` (a table, a struct array or a sheet struct) with, optionally,
%   `sheets` (the list sheets: ndi.v2.writer.readInput's MORE).
%
%   Options:
%     'Mode'            'update' (default), 'create', 'retract'
%     'Reason', 'By'    of every new version and retraction (a row's
%                       @reason wins over Reason); By, a name or an
%                       ORCID iD, defaults to the Writer.By setting
%                       (ndi.preferences), empty until it is filled in
%     'StagedTerms'     terms not yet in the registry: a table or struct
%                       array with label and definition (and optional
%                       ontology, node, and the confirmations
%                       no_registered_match, no_ontology_match)
%     'StagedBindings'  bindings staged with them, or widening a
%                       registered one (ndi.v2.writer.stagedBindings)
%     'KeepDependents'  a retraction leaves the documents that point at it
%                       in place ([a retraction lists its dependents])
%     'Preview'         true: plan only, write nothing
%     'InputFile'       the file the rows were read from: its name and
%                       SHA-256 go into the commit log (one path; the
%                       first of the inputs when 'Inputs' is given too)
%     'Inputs'          every file the rows were made from: a list of
%                       paths, or a struct array or table of name, sha256,
%                       path and copy (ndi.v2.writer.inputList); `copy`
%                       true asks the database to keep a copy
%     'Call'            the call recorded in the commit log
%     'Reimport'        true: the rows re-import over the dataset (a
%                       migrated one: [a re-import matches migrated
%                       identifiers], Jess Haley, 2026-12-27); an entity
%                       template whose rows match none of the dataset's
%                       migrated entities of its type is refused
%                       (ndi.v2.writer.reimportMatches). Every report has
%                       REPORT.matches: per template its rows, matched,
%                       new and refused
%
%   THE COMMIT LOG ([every write records its provenance], Jess Haley,
%   2026-12-21): the commit's provenance (By, 'NDI-matlab' and its version,
%   the input files, Call) is passed to commitBatch, which writes one log
%   row and links every version it writes to it.
%
%   THE INPUT FILES ([files belong to the data they hold], [mapping tables
%   travel with the dataset], Jess Haley, 2026-12-27; VH-Lab/NDI-matlab
%   #1499): the commit lists every input file, each with its name, SHA-256
%   and original path (REPORT.inputs, also in a preview). The first one's
%   name and SHA-256 fill the log's `input_name` and `input_sha256`, as the
%   one-file form always did. The whole list, and a copy of each input with
%   `copy` true, goes to commitBatch's Provenance.inputs (name, sha256,
%   path, copy) when the database keeps an input list and an input store
%   (DID-matlab with did2.database.sqlitedb.inputPath: VH-Lab/DID-matlab
%   #753). A database without them records one input file only: a call
%   that would write with more than one input, or with any input with
%   `copy` true, is refused ('no input store') and commits nothing. No
%   input data is written into the log's `notes`, which is prose for
%   people. ndi.v2.writer.commitInputs reads the list, or the one-file form.
%
%   STAGED TERMS (did-schema docs/plans/did_v2_writer_spec.md section 10):
%   the staged terms the plan uses (REPORT.staged_terms: label, definition,
%   ontology, node) go to commitBatch's 'StagedTerms', so the database's
%   staged-term list gains them, with who staged them and when, in the same
%   transaction; ndi.v2.suggestTerms reads the list. The staged bindings
%   the rows use (REPORT.staged_bindings with `commit` true) go to
%   commitBatch's 'StagedBindings' the same way, each with `documents`: the
%   documents the writer accepted only because of it, which the database
%   records as the binding's users, so a release waits for it ([adding a
%   value to a fixed list is a widening], Jess Haley, 2026-12-21: "a release
%   waits for it like any staged term"). A binding already on the list that
%   the rows use is sent too, with its users, and nothing new to stage.
%   With linked sessions, each database is sent the users it holds or is
%   written (a user in another folder would be refused there).
%
%   REPORT is ndi.v2.writer.plan's, with `committed` true only when the
%   transaction committed, `commit_id`, and `database` (commitBatch's own
%   report, when it ran).
%
%   A DATASET WITH LINKED SESSIONS (did-schema did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-27 [a linked session's documents are
%   written to its folder]: "whether it is added through the session, the
%   dataset or the v2 writer"; VH-Lab/NDI-matlab#1477): each document is
%   written to its home. A new version or a retraction goes to the database
%   that holds the document; a new document goes to the folder of the
%   linked session it belongs to (ndi.v2.linkedHomes), else to the
%   dataset's database. One commitBatch per database written, the linked
%   sessions' folders first and the dataset's last, each with the call's
%   provenance and staged lists. REPORT.parts lists them (`sessionId`, ''
%   for the dataset; `adds`, `updates`, `retracts`; `committed`;
%   `commit_id`; `database`); `committed` is true only when every part
%   committed, and `commit_id` is the last part's. Builder's choice: two
%   database files cannot share one transaction, so the call stops at the
%   first part refused and REPORT.partial is true when an earlier part had
%   already committed (its documents stay, and are listed in REPORT.parts).
%
%   KIND STATEMENTS ([kind-defining statements], Jess Haley, 2026-12-27:
%   "the writer and the corpus checks warn, never refuse, on an entity of
%   such a type with no kind statement"; VH-Lab/NDI-matlab#1501): when
%   REPORT.kind_statements (ndi.v2.writer.plan) counts an entity the call
%   writes of a kind-defined type (organism, device, cell, cell culture,
%   material entity) with no kind statement in the call or the database,
%   the MATLAB warning ndi:v2:writer:noKindStatement names them, preview or
%   commit. Nothing is refused for it.
%
%   See also ndi.v2.writer.plan, ndi.v2.batch, ndi.entity.create.

p = inputParser;
p.addParameter('Mode', 'update');
p.addParameter('Reason', '');
p.addParameter('By', '');
p.addParameter('StagedTerms', struct('label', {}, 'definition', {}));
p.addParameter('StagedBindings', struct('variable', {}));
p.addParameter('KeepDependents', false);
p.addParameter('Preview', false);
p.addParameter('InputFile', '');
p.addParameter('Inputs', []);
p.addParameter('Call', 'ndi.v2.batch');
p.addParameter('Reimport', false);
p.parse(varargin{:});
o = p.Results;
inputs = ndi.v2.writer.inputList(o.InputFile, o.Inputs);
[ctx, db] = ndi.v2.writer.context(where);
if isempty(strtrim(char(o.By)))
    o.By = ctx.by;   % the Writer.By setting ([the writer's name is a setting])
end
for k = 1:numel(parts)
    more = [];
    if isfield(parts, 'sheets')
        more = parts(k).sheets;
    end
    parts(k).sheets = ndi.v2.writer.readInput(parts(k).rows, more, parts(k).spec);
end
parts = rmfield(parts, 'rows');
popts = struct('Mode', o.Mode, 'Reason', char(o.Reason), 'By', char(o.By), ...
    'StagedTerms', o.StagedTerms, 'KeepDependents', logical(o.KeepDependents), ...
    'StagedBindings', o.StagedBindings);
[report, writes] = ndi.v2.writer.plan(parts, ctx, popts);
% [a session may stand alone] (Jess Haley, 2026-12-27): a local_identifier
% another session standing alone holds is warned, in a preview too
for k = 1:numel(report.held_elsewhere.rows)
    warning('ndi:v2:writer:heldElsewhere', '%s (%s row %d)', ...
        report.held_elsewhere.rows(k).sentence, report.held_elsewhere.rows(k).part, ...
        report.held_elsewhere.rows(k).row);
end
report.inputs = inputs;
% matched and new rows per template; a re-import over a migrated dataset
% whose entities match nothing is refused ([a re-import matches migrated
% identifiers], Jess Haley, 2026-12-27)
[report.matches, more] = ndi.v2.writer.reimportMatches(report, parts, o.Reimport, ctx);
report.refusals = [reshape(report.refusals, 1, []), reshape(more, 1, [])];
% an entity of a kind-defined type with no kind statement: warned, never
% refused ([kind-defining statements], Jess Haley, 2026-12-27)
warnKinds(report.kind_statements);
if logical(o.Preview) || ~isempty(report.refusals)
    return;
end
adds = cellfun(@(b) did2.document(b), writes.adds, 'UniformOutput', false);
ups = writes.updates;
for k = 1:numel(ups)
    ups(k).doc = did2.document(ups(k).doc);
end
prov = struct('by', char(o.By), 'software', 'NDI-matlab', 'software_version', ndiVersion(), ...
    'input_name', '', 'input_sha256', '', 'call', char(o.Call));
[prov, why] = inputProvenance(prov, inputs, db, writes);
if ~isempty(why)
    report.refusals(end+1) = ndi.v2.writer.refusal('', 0, '', 'Inputs', ...
        strjoin({inputs.name}, ', '), 'no input store', why);
    return;
end
batchArgs = {'Provenance', prov};
if ~isempty(report.staged_terms)
    % the staged terms go on the database's staged-term list in the same
    % transaction (did-schema docs/plans/did_v2_writer_spec.md section 10)
    if ~ismember('stagedTerms', methods(db))
        report.refusals(end+1) = ndi.v2.writer.refusal('', 0, '', 'StagedTerms', ...
            strjoin({report.staged_terms.label}, ', '), 'no staged-term list', ...
            ['This database keeps no staged-term list (DID-matlab without ' ...
             'did2.database.sqlitedb.stagedTerms), so the staged terms cannot be recorded.']);
        return;
    end
    batchArgs = [batchArgs, {'StagedTerms', rmfield(report.staged_terms, ...
        {'listed', 'fields', 'rows', 'similar', 'ontology_search'})}];
end
sb = report.staged_bindings;
if ~isempty(sb)
    % the bindings this call stages, and the listed ones its rows use (their
    % users are recorded, [adding a value to a fixed list is a widening])
    sb = sb([sb.commit] | ([sb.listed] & ~cellfun(@isempty, {sb.documents})));
end
if ~isempty(sb)
    % the staged bindings rows use go on the database's staged-binding list
    % ([a staged variable stages its binding], [bindings can be staged])
    if ~ismember('stagedBindings', methods(db))
        report.refusals(end+1) = ndi.v2.writer.refusal('', 0, '', 'StagedBindings', '', ...
            'no staged-binding list', ['This database keeps no staged-binding list (DID-matlab ' ...
            'without did2.database.sqlitedb.stagedBindings), so the staged bindings cannot be recorded.']);
        return;
    end
    batchArgs = [batchArgs, {'StagedBindings', rmfield(sb, {'adds', 'listed', 'rows', 'commit'})}];
    % (variable, field, kind, value_kind, class, units, ontologies, values)
end
if ~isfield(ctx, 'stores') || numel(ctx.stores) < 2
    r = db.commitBatch(adds, ups, writes.retracts, batchArgs{:});
    report.database = r;
    report.committed = r.committed;
    report.commit_id = r.commit_id;
    for k = 1:numel(r.refusals)
        report.refusals(end+1) = ndi.v2.writer.refusal('', 0, '', '', r.refusals(k).id, ...
            r.refusals(k).code, r.refusals(k).message);
    end
    return;
end
% a dataset with linked sessions: each document to its home database
dbParts = homeParts(ctx, adds, ups, writes.retracts);
report.parts = struct('sessionId', {}, 'adds', {}, 'updates', {}, 'retracts', {}, ...
    'committed', {}, 'commit_id', {}, 'database', {});
report.partial = false;
report.committed = false;
for q = 1:numel(dbParts)
    P = dbParts(q);
    pArgs = partArgs(batchArgs, P);
    r = P.db.commitBatch(P.adds, P.updates, P.retracts, pArgs{:});
    report.parts(end+1) = struct('sessionId', P.sessionId, 'adds', numel(P.adds), ...
        'updates', numel(P.updates), 'retracts', numel(P.retracts), ...
        'committed', logical(r.committed), 'commit_id', r.commit_id, 'database', r);
    report.database = r;
    report.commit_id = r.commit_id;
    for k = 1:numel(r.refusals)
        report.refusals(end+1) = ndi.v2.writer.refusal('', 0, '', '', r.refusals(k).id, ...
            r.refusals(k).code, r.refusals(k).message);
    end
    if ~r.committed
        report.partial = q > 1;
        return;
    end
end
report.committed = true;
end

function parts = homeParts(ctx, adds, ups, retracts)
% the call's writes grouped by home database (ctx.stores: the dataset's
% first, then each linked session's folder); the folders' parts first, the
% dataset's last, and only the parts that write something
stores = ctx.stores;
nS = numel(stores);
sessions = struct('id', {}, 'holds', {});
for k = 2:nS
    dbk = stores(k).db;
    sessions(end+1) = struct('id', char(stores(k).sessionId), 'holds', @(id) dbk.has(id)); %#ok<AGROW>
end
addHome = ones(1, numel(adds));
if ~isempty(adds)
    % the relations that place their child in the parent's sessions, and
    % the epoch's isPartOf its session (CTX.epochPlacing)
    homes = ndi.v2.linkedHomes(adds, sessions, unique([reshape(ctx.placing, 1, []), ...
        reshape(ctx.epochPlacing, 1, [])], 'stable'));
    for i = 1:numel(adds)
        if ~isempty(homes{i})
            addHome(i) = 1 + find(strcmp({sessions.id}, homes{i}), 1);
        end
    end
end
upHome = ones(1, numel(ups));
for i = 1:numel(ups)
    upHome(i) = holder(stores, char(did2.document.idOf(ups(i).doc.toStruct())));
end
if iscell(retracts)
    retracts = [retracts{:}];
end
if isempty(retracts)
    retracts = struct('id', {});
end
rtHome = ones(1, numel(retracts));
for i = 1:numel(retracts)
    rid = retracts(i).id;
    if isa(rid, 'did2.document')
        rid = did2.document.idOf(rid.toStruct());
    end
    rtHome(i) = holder(stores, char(rid));
end
parts = struct('sessionId', {}, 'db', {}, 'adds', {}, 'updates', {}, 'retracts', {});
for k = [2:nS, 1]
    a = adds(addHome == k);
    u = ups(upHome == k);
    t = retracts(rtHome == k);
    if isempty(a) && isempty(u) && isempty(t)
        continue;
    end
    if isempty(a), a = {}; end
    parts(end+1) = struct('sessionId', char(stores(k).sessionId), 'db', stores(k).db, ...
        'adds', {a}, 'updates', u, 'retracts', t); %#ok<AGROW>
end
if isempty(parts)
    % nothing to write: one empty commit on the dataset's database, as before
    parts = struct('sessionId', '', 'db', stores(1).db, 'adds', {{}}, 'updates', ups, ...
        'retracts', retracts);
end
end

function args = partArgs(args, P)
% BATCHARGS for one home database: each staged binding's users narrowed to
% the documents this part writes or its database already holds
at = find(strcmp(args(1:2:end), 'StagedBindings'), 1);
if isempty(at)
    return;
end
sb = args{2 * at};
if ~isfield(sb, 'documents')
    return;
end
ids = {};
for k = 1:numel(P.adds)
    ids{end+1} = char(did2.document.idOf(P.adds{k}.toStruct())); %#ok<AGROW>
end
for k = 1:numel(P.updates)
    ids{end+1} = char(did2.document.idOf(P.updates(k).doc.toStruct())); %#ok<AGROW>
end
for k = 1:numel(P.retracts)
    rid = P.retracts(k).id;
    if isa(rid, 'did2.document')
        rid = did2.document.idOf(rid.toStruct());
    end
    ids{end+1} = char(rid); %#ok<AGROW>
end
for k = 1:numel(sb)
    d = sb(k).documents;
    keep = cellfun(@(x) any(strcmp(ids, x)) || P.db.has(x), d);
    sb(k).documents = d(keep);
end
args{2 * at} = sb;
end

function k = holder(stores, id)
% the store that holds ID (the dataset's, 1, when none does)
k = 1;
for m = 1:numel(stores)
    if stores(m).db.has(id)
        k = m;
        return;
    end
end
end

function [prov, why] = inputProvenance(prov, inputs, db, writes)
% the input files in the commit's provenance (see THE INPUT FILES above);
% WHY is the refusal's sentence when the database cannot record them
why = '';
if isempty(inputs)
    return;
end
prov.input_name = inputs(1).name;
prov.input_sha256 = inputs(1).sha256;
if ismember('inputPath', methods(db))
    % a database that keeps the input list and a store of input copies
    prov.inputs = inputs;
    return;
end
writesSomething = ~isempty(writes.adds) || ~isempty(writes.updates) || ~isempty(writes.retracts);
if (numel(inputs) > 1 || any([inputs.copy])) && writesSomething
    kept = '';
    if any([inputs.copy])
        kept = ', some to be kept';
    end
    why = sprintf(['This database keeps no input list and no copies of input files ' ...
        '(DID-matlab without did2.database.sqlitedb.inputPath, VH-Lab/DID-matlab#753): its ' ...
        'commit log records one input file. This call gives %d input(s)%s, so its provenance ' ...
        'cannot be recorded ([files belong to the data they hold], [mapping tables travel ' ...
        'with the dataset]); nothing is committed.'], numel(inputs), kept);
end
end

function warnKinds(K)
% the MATLAB warning for REPORT.kind_statements' count (see the help)
if ~isstruct(K) || ~K.measured || K.count == 0
    return;
end
shown = min(K.count, 10);
lines = cell(1, shown);
for k = 1:shown
    e = K.entities(k);
    lines{k} = sprintf('  %s row %d (%s, %s): no %s assertion', e.part, e.row, e.label, ...
        e.entity_type, e.variable.name);
end
more = '';
if K.count > shown
    more = sprintf('\n  ... and %d more (REPORT.kind_statements.entities)', K.count - shown);
end
warning('ndi:v2:writer:noKindStatement', ['%d of %d entity row(s) written (%d of a ' ...
    'kind-defined type) have no kind statement ([kind-defining statements]); they are ' ...
    'written all the same:\n%s%s'], K.count, K.inspected, K.kind_defined, strjoin(lines, '\n'), more);
end

function v = ndiVersion()
v = '';
try
    v = char(ndi.version());
catch
end
end
