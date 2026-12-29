function R = epochIndexEquivalence(migratedNdiDir, label)
%EPOCHINDEXEQUIVALENCE The derived epoch-table index against a fresh computation, after changes of every kind.
%
%   R = ndi.unittest.migrate.epochIndexEquivalence(MIGRATEDNDIDIR, LABEL)
%   copies the migrated .ndi folder, and for every session and every
%   acquisition system in it compares, epoch by epoch,
%
%     the navigator's entries   ndi.vintage.ingestedEpochs (index) against
%                               ndi.vintage.ingestedEpochs(..., 'UseIndex', false)
%     the reader's clocks       ndi.vintage.ingestedArchives(..., 'ClocksOnly', true)
%                               against the same with 'UseIndex', false
%
%   first as the database holds the index, then after REMOVING and again
%   after RE-ADDING one document of every kind the rows are read from (Jess
%   Haley, 2026-11-09, [2 a]): a manifest, its epoch entity, an anchor onto
%   it, a statement it times, a wiring relation it times, a body a statement
%   owns, the probe (element entity), the subject entity, an assertion about
%   the probe, the system, its reader and its epoch file pattern. The index
%   is read twice each time (a second read answers from the stored rows).
%
%   THE HELD EPOCHS' PROBE MAPS (did-schema#655 build step 1): for a rig
%   stated by its device, every epoch the database holds for it
%   (ndi.vintage.heldEpochs, none left out, so the epochs a manifest lists
%   are walked too, as they will be once the manifest retires), with their
%   probe maps read from the index (namespace ndi.epochs.entity), against
%   the same with 'UseIndex', false; as stored, and after removing and
%   re-adding a statement, a wiring relation, the probe and the system (the
%   documents a probe-map row is read from). The staging counts are left
%   out of the comparison (a second read reuses the entries the first
%   made); the files are compared.
%
%   Each change is printed as it is made ("removing the system <id>"), so
%   a warning a reader raises on the changed documents is attributed to
%   its change: removing the system leaves every row of every epoch with no
%   devicestring, and ndi.vintage.ingestedEpochs warns "N of N probe-map
%   row(s) inspected were left out" for that change (both sides, as
%   designed), not for the stored data.
%
%   R.checks lists every comparison (denominator first in the printout);
%   R.mismatches the ones that differ. Jess Haley, 2026-11-09: "Build the
%   derived index".

R = struct('label', label, 'checks', {{}}, 'mismatches', {{}});
root = tempname();
mkdir(root);
clean = onCleanup(@() rmdir(root, 's'));
copyfile(char(migratedNdiDir), fullfile(root, '.ndi'));
for f = {'unique_reference.txt', 'reference.txt', '.migrate.lock'}
    p = fullfile(root, '.ndi', f{1});
    if isfile(p); delete(p); end
end
dbs = dir(fullfile(root, '.ndi', '*.sqlite'));
sids = {};
v2file = '';
for k = 1:numel(dbs)
    try
        db = did2.database.sqlitedb(fullfile(dbs(k).folder, dbs(k).name));
    catch
        continue;   % the v1 database beside it
    end
    sids = [sids, statedRigSessions(db)]; %#ok<AGROW>   % rigs stated by their devices
    v2file = fullfile(dbs(k).folder, dbs(k).name);
    db.close();
end
% the changes are made through a connection of the test's own to the same
% file (the session's database is not reachable from outside the session)
raw = did2.database.sqlitedb(v2file);
cleanRaw = onCleanup(@() raw.close());
sids = unique(sids(~cellfun(@isempty, sids)), 'stable');
fprintf('\n  EPOCH INDEX EQUIVALENCE (%s): %d session(s) with an acquisition system\n', label, numel(sids));
for i = 1:numel(sids)
    S = ndi.session.dir('epoch index check', root, sids{i});
    if ~ndi.vintage.epochIndex('available', S)
        R.mismatches{end+1} = sprintf('session %s: no derived-row store (DID-matlab too old?)', sids{i});
        continue;
    end
    % the migrated elements' rows (Jess Haley, 2026-11-09: "Add elements to
    % the derived index"): as stored, and after removing and re-adding each
    % kind of document an element's fields are read from
    R = compareElements(R, S, 'as stored');
    et = pickElementTargets(S, raw);
    en = fieldnames(et);
    for t = 1:numel(en)
        id = et.(en{t});
        if isempty(id)
            R.checks{end+1} = sprintf('elements: no %s to change (not measured)', en{t});
            continue;
        end
        d = raw.get(id);
        raw.remove(id);
        R = compareElements(R, S, sprintf('after removing the %s %s', en{t}, id));
        raw.add({d}, 'Validate', false);
        R = compareElements(R, S, sprintf('after re-adding the %s %s', en{t}, id));
    end
    devs = S.daqsystem_load('name', '(.*)');
    if ~iscell(devs); devs = {devs}; end
    for k = 1:numel(devs)
        dev = devs{k};
        sys = struct('id', char(dev.id()), 'nav', char(dev.filenavigator.id()), ...
            'rig', char(dev.filenavigator.acquisitionSystemId()), ...
            'cls', char(dev.filenavigator.epochprobemap_class), 'reader', char(dev.daqreader.id()));
        R = compareOnce(R, S, sys, 'as stored');
        R = compareHeld(R, S, sys, 'as stored');
        targets = pickTargets(S, sys, raw);
        names = fieldnames(targets);
        for t = 1:numel(names)
            id = targets.(names{t});
            if isempty(id)
                R.checks{end+1} = sprintf('%s: no %s to change (not measured)', sys.id, names{t});
                continue;
            end
            heldToo = any(strcmp(names{t}, HELD_CHANGES));
            db = raw;
            d = db.get(id);
            fprintf('    %s: removing the %s %s\n', sys.id, names{t}, id);
            db.remove(id);
            R = compareOnce(R, S, sys, sprintf('after removing the %s %s', names{t}, id));
            if heldToo
                R = compareHeld(R, S, sys, sprintf('after removing the %s %s', names{t}, id));
            end
            fprintf('    %s: re-adding the %s %s\n', sys.id, names{t}, id);
            db.add({d}, 'Validate', false);
            R = compareOnce(R, S, sys, sprintf('after re-adding the %s %s', names{t}, id));
            if heldToo
                R = compareHeld(R, S, sys, sprintf('after re-adding the %s %s', names{t}, id));
            end
        end
    end
end
fprintf('    %d comparison(s), %d mismatch(es)\n', numel(R.checks), numel(R.mismatches));
for k = 1:numel(R.mismatches)
    fprintf('      MISMATCH %s\n', R.mismatches{k});
end
end

function R = compareOnce(R, S, sys, when)
% Each side's answer, or the error it raises: a change can leave the
% documents in a state the reader refuses (a removed system leaves a probe
% map row without a devicestring), and then the index must refuse it too.
% the manifests, or, with none (VH-Lab/DID-matlab#741, [ingested epochs keep
% their source files]), the epoch entities the rig holds
[docs, args] = ndi.unittest.vintage.ingestedEpochDocs(S, sys.nav, sys.rig, sys.cls);
[fresh, freshErr] = attempt(@() ndi.vintage.ingestedEpochs(S, docs, sys.cls, args{:}, 'UseIndex', false));
for pass = 1:2
    [viaIndex, err] = attempt(@() ndi.vintage.ingestedEpochs(S, docs, sys.cls, args{:}));
    R = record(R, isequal(fresh, viaIndex) && isequal(freshErr, err), ...
        sprintf('%s navigator %s, read %d (%d epochs%s)', sys.id, when, pass, numel(fresh), errNote(freshErr)));
end
ids = {};
if isempty(freshErr)
    ids = {fresh(strcmp({fresh.vintage}, 'V_eta')).epoch_id};
    ids = ids(~cellfun(@isempty, ids));
end
[A0, e0] = attempt(@() ndi.vintage.ingestedArchives(S, sys.reader, ids, 'ClocksOnly', true, 'UseIndex', false));
for pass = 1:2
    [A1, e1] = attempt(@() ndi.vintage.ingestedArchives(S, sys.reader, ids, 'ClocksOnly', true));
    ok = isequal(e0, e1) && (~isempty(e0) || sameClocks(A0, A1));
    n = 0; if isempty(e0); n = A0.Count; end
    R = record(R, ok, sprintf('%s reader %s, read %d (%d epochs%s)', sys.id, when, pass, n, errNote(e0)));
end
end

function c = HELD_CHANGES()
% the changes after which the held epochs are compared too (THE HELD
% EPOCHS' PROBE MAPS, in the header): the documents a probe-map row is read from
c = {'statement', 'wiring', 'probe', 'system'};
end

function R = compareHeld(R, S, sys, when)
% the rig's held epochs, their probe maps from the index (read twice)
% against the walk and probe maps built with 'UseIndex', false
if isempty(sys.rig)
    return;   % not a stated rig: nothing is held
end
stage = tempname();
cleanStage = onCleanup(@() removeFolder(stage)); %#ok<NASGU>
[fresh, e0] = attempt(@() withoutStaging(ndi.vintage.heldEpochs(S, sys.rig, sys.cls, ...
    'UseIndex', false, 'StageRoot', stage)));
n = 0; rows = 0; withPm = 0;
if isempty(e0)
    n = numel(fresh);
    rows = sum(arrayfun(@(h) numel(h.probemap), fresh));
    withPm = nnz(arrayfun(@(h) ~isempty(h.probemap), fresh));
end
for pass = 1:2
    [viaIndex, e1] = attempt(@() withoutStaging(ndi.vintage.heldEpochs(S, sys.rig, sys.cls, ...
        'StageRoot', stage)));
    R = record(R, isequal(fresh, viaIndex) && isequal(e0, e1), ...
        sprintf('%s held epochs %s, read %d (%d epochs, %d with a probe map, %d rows%s)', ...
        sys.id, when, pass, n, withPm, rows, errNote(e0)));
end
end

function H = withoutStaging(H)
% heldEpochs' answer without its staging counts (a later read reuses what
% an earlier one made)
if isstruct(H) && isfield(H, 'staging')
    H = rmfield(H, 'staging');
end
end

function removeFolder(d)
if isfolder(d)
    rmdir(d, 's');
end
end

function [v, err] = attempt(f)
% F's answer, or '' ; or [] and the error's identifier and message
v = []; err = '';
try
    v = f();
catch ME
    err = [ME.identifier ': ' ME.message];
end
end

function t = errNote(err)
t = '';
if ~isempty(err); t = sprintf('; both sides must raise: %s', err); end
end

function R = record(R, ok, what)
R.checks{end+1} = what;
if ~ok
    R.mismatches{end+1} = what;
end
end

function tf = sameClocks(A, B)
tf = isequal(sort(A.keys), sort(B.keys));
if ~tf; return; end
k = A.keys;
for i = 1:numel(k)
    a = A(k{i}); b = B(k{i});
    if ~isequal(a.epoch_id, b.epoch_id) || ~isequal(a.epochclock, b.epochclock) ...
            || ~isequal(a.t0_t1, b.t0_t1) || ~isequal(a.clock_problem, b.clock_problem) ...
            || ~isequal(a.vintage, b.vintage) || ~isequal(a.channels, b.channels) ...
            || ~isequal(a.bodies.keys, b.bodies.keys)
        tf = false;
        return;
    end
end
end

function T = pickTargets(S, sys, db)
% one document of every kind the rows are read from, for this system
T = struct('manifest', '', 'epoch', '', 'anchor', '', 'statement', '', 'wiring', '', ...
    'body', '', 'probe', '', 'subject', '', 'assertion', '', 'system', sys.id, ...
    'reader', sys.reader, 'pattern', sys.nav);
docs = ndi.vintage.ingestedSearch(S, ndi.vintage.ingestedQuery(sys.nav, S.id(), sys.rig));
for k = 1:numel(docs)
    p = docs{k}.document_properties;
    if ~ndi.v2.hasBlock(p, 'ingestion_manifest'); continue; end   % either layout
    T.manifest = char(ndi.document.idOf(p));
    T.epoch = char(docs{k}.dependency_value('epoch_id', 'ErrorIfNotFound', 0));
    break;
end
% no manifest names an epoch of this system: since [ingested epochs keep
% their source files] (Jess Haley, 2026-12-29, did-schema
% docs/plans/did_v2_go_forward_class_audit.md) migration writes no
% ingestion_manifest (VH-Lab/DID-matlab#741), so the epoch to change is one
% the database holds for the system's rig (ndi.vintage.heldEpochs); without
% this every target below would read `not measured` on a corpus with no
% manifest
if isempty(T.epoch) && ~isempty(sys.rig)
    H = ndi.vintage.heldEpochs(S, sys.rig, sys.cls, 'UseIndex', false);
    if ~isempty(H); T.epoch = char(H(1).epoch_doc_id); end
end
if isempty(T.epoch); return; end
a = db.searchIds(did2.query('', 'isa', 'relative_time_reference') & ...
    did2.query('', 'depends_on', 'referent_id', T.epoch));
if isempty(a); return; end
for j = 1:numel(a)
    st = db.search(did2.query('', 'depends_on', 'time_reference_id', a{j}));
    for m = 1:numel(st)
        s = st{m}.toStruct();
        c = s.document_class.class_name;
        if strcmp(c, 'directed_relation') && isempty(T.wiring)
            T.wiring = char(ndi.document.idOf(s));
        elseif ~strcmp(c, 'directed_relation') && isempty(T.statement) && ~isempty(edge(s, 'instrument_id'))
            T.statement = char(ndi.document.idOf(s));
            T.anchor = a{j};
            T.probe = edge(s, 'instrument_id');
            T.subject = edge(s, 'entity_id');
        end
    end
end
if isempty(T.anchor); T.anchor = a{1}; end
if ~isempty(T.statement)
    b = db.searchIds(did2.query('', 'depends_on', 'owner_id', T.statement));
    if ~isempty(b); T.body = b{1}; end
end
if ~isempty(T.probe)
    as = db.searchIds(did2.query('', 'isa', 'assertion') & did2.query('', 'depends_on', 'entity_id', T.probe));
    if ~isempty(as); T.assertion = as{1}; end
end
end

function v = edge(s, name)
v = '';
if ~isfield(s, 'depends_on'); return; end
d = s.depends_on;
if isstruct(d); d = num2cell(d); end
for k = 1:numel(d)
    if strcmp(d{k}.name, name)
        if isfield(d{k}, 'document_id'); v = char(d{k}.document_id); else; v = char(d{k}.value); end
        return;
    end
end
end

function R = compareElements(R, S, when)
% every migrated element's fields and class entry, from the index (read
% twice) and computed fresh (ndi.vintage.prefetchElementFields)
[fresh, e0] = attempt(@() elementEntries(S, false));
for pass = 1:2
    [viaIndex, e1] = attempt(@() elementEntries(S, true));
    n = 0; if isempty(e0); n = numel(fresh.ids); end
    R = record(R, isequal(fresh, viaIndex) && isequal(e0, e1), ...
        sprintf('elements %s, read %d (%d elements%s)', when, pass, n, errNote(e0)));
end
end

function E = elementEntries(S, useIndex)
scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
docs = ndi.vintage.elementSubjectDocs(S);
ndi.vintage.prefetchElementFields(S, docs, useIndex);
sid = char(S.id());
E = struct('ids', {{}}, 'f', {{}}, 'c', {{}});
for k = 1:numel(docs)
    id = char(ndi.document.idOf(docs{k}.document_properties));
    [f, hf] = ndi.vintage.elementFieldsScope('get', ['f|' sid '|' id]);
    [c, hc] = ndi.vintage.elementFieldsScope('get', ['c|' sid '|' id]);
    if ~hf; f = 'not read'; end
    if ~hc; c = 'not read'; end
    E.ids{end+1} = id; E.f{end+1} = f; E.c{end+1} = c;
end
end

function T = pickElementTargets(S, db)
% one document of every kind an element's fields are read from: the
% element entity, its class and type assertions, a derived_from relation
% with it as child, an observation by it, its subject, and a manipulation
% made with it (no `observes` relation: [no observes relation in v2], Jess
% Haley, 2026-11-26; the manipulations are read in its place,
% ndi.vintage.subjectNamingManipulations)
T = struct('element', '', 'class_assertion', '', 'type_assertion', '', ...
    'derived_relation', '', 'observation', '', 'subject', '', 'manipulation', '');
docs = ndi.vintage.elementSubjectDocs(S);
for k = 1:numel(docs)
    id = char(ndi.document.idOf(docs{k}.document_properties));
    as = db.search(did2.query('', 'isa', 'assertion') & did2.query('', 'depends_on', 'entity_id', id));
    rel = db.search(did2.query('', 'isa', 'directed_relation') & did2.query('', 'depends_on', 'child_id', id));
    obs = db.searchIds(did2.query('', 'isa', 'observation') & did2.query('', 'depends_on', 'instrument_id', id));
    man = db.searchIds(did2.query('', 'isa', 'manipulation') & did2.query('', 'depends_on', 'instrument_id', id));
    if ~isempty(man) && isempty(T.manipulation)
        T.manipulation = man{1};
    end
    if isempty(T.element)
        T.element = id;
    end
    for a = 1:numel(as)
        s = as{a}.toStruct();
        % the class variable by node EMPTY:0000401 or by its old name
        % (ndi.vintage.isElementClassVariable, [variable terms batch 1])
        isClass = false;
        v = ndi.v2.blockOf(s, 'statement', 'variable', []);   % either layout
        if ~isempty(v)
            isClass = ndi.vintage.isElementClassVariable(v);
        end
        if isClass && isempty(T.class_assertion)
            T.class_assertion = char(ndi.document.idOf(s));
        elseif ~isClass && isempty(T.type_assertion)
            T.type_assertion = char(ndi.document.idOf(s));
        end
    end
    for r = 1:numel(rel)
        s = rel{r}.toStruct();
        n = '';
        rl = ndi.v2.blockOf(s, 'directed_relation', 'relation', []);   % either layout
        if isstruct(rl) && isfield(rl, 'name')
            n = char(rl.name);
        end
        if contains(lower(n), 'derived') && isempty(T.derived_relation)
            T.derived_relation = char(ndi.document.idOf(s));
        end
    end
    if ~isempty(obs) && isempty(T.observation)
        T.observation = obs{1};
        o = db.get(obs{1}).toStruct();
        T.subject = edge(o, 'entity_id');
    end
    if all(cellfun(@(f) ~isempty(T.(f)), fieldnames(T)))
        break;
    end
end
end

function sids = statedRigSessions(db)
%STATEDRIGSESSIONS The sessions of the rigs stated in the did2 database DB.
%   A rig is its device (did-schema [DAQ setup is statements about the
%   rig], Jess Haley, 2026-12-10)
%   and its "epoch file format" assertions (EMPTY:0000548); its sessions are
%   the assertion's stored one where the schema stores one, else the
%   device's from the session index ([every rig states its session]). The
%   same reading as ndi.vintage.epochIndexBuild's local statedRigSessions.
sids = {};
field = ndi.v2.flatFieldName('statement', 'variable.node');   % every v2 document is flat
docs = db.search(did2.query('', 'isa', 'assertion') & ...
    did2.query(field, 'exact_string', 'EMPTY:0000548'));
seen = {};
for i = 1:numel(docs)
    a = docs{i}.toStruct();
    sid = char(did2.schema.cache.sessionIdOf(a));
    if ~isempty(sid)
        sids{end+1} = sid; %#ok<AGROW>
        continue;
    end
    if ~ndi.v2.sessionIsStated() || ~ismethod(db, 'sessionsOf')
        continue;
    end
    for d = reshape(ndi.v2.edgeIds(a, 'entity_id'), 1, [])
        if any(strcmp(seen, d{1})); continue; end
        seen{end+1} = d{1}; %#ok<AGROW>
        sids = [sids, reshape(cellstr(db.sessionsOf(d{1})), 1, [])]; %#ok<AGROW>
    end
end
end
