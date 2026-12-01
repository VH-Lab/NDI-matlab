classdef TestTimeModelReadSpeedProto < matlab.unittest.TestCase
%TESTTIMEMODELREADSPEEDPROTO Read speed of the proposed v2 time model, on Dab (PROTOTYPE, not for merge).
%
%   The "Gate before building" of Waltham-Data-Science/did-schema#306
%   (Jess Haley, 2026-11-30: "Yes"): before the rest of the time model is
%   decided and the pass is built, time "everything in session S", "this
%   sample on the session clock" and "what was true in epoch E" on Dab, on
%   v1, on today's v2 and on the proposal.
%
%   WHAT THIS DOES
%     1. Loads v1 Dab (the Dabrowska half of Dab.zip, 14,644 documents, as
%        TestMigrateLocalEtaDab reads it) and migrates it with
%        ndi.migrate.local (the generic stage; the Dabrowska map is NOT
%        applied, so the tetanus windows it makes are not in either v2
%        shape).
%     2. Rewrites a COPY of the migrated database into the proposed time
%        shape with a prototype converter that lives in this file only
%        (convertToProposal, below). It is not production code and it
%        writes with Validate=false: the proposed class is not in did-schema.
%     3. Times three questions through NDI's own query path
%        (ndi.session/database_search with ndi.query) on each shape, cold
%        (the first search on a freshly opened ndi.session.dir) and warm
%        (the same search again on that session), several repetitions each,
%        and prints medians and spread, denominators first.
%
%   THE PROPOSED SHAPE (field names: VH-Lab/DID-matlab#565, timeReading.m)
%     - Each epoch gets ONE shared `time_reference` document: block
%       `time_reference` holding `reading.start.seconds` / `reading.end.seconds`
%       copied from the epoch's exp_global_time reference, edges `frame_id`
%       (the epoch entity) and `origin_id` (the session entity). An epoch with
%       no exp_global_time reading records `position_known` false and its
%       duration only (Decided by Jess Haley, 2026-11-30 [epoch time is its
%       start on a shared clock]).
%     - Every relative_time_reference onto an epoch (the epoch anchor and
%       the per-clock references) is removed; every edge that named one
%       names the epoch's shared time instead (so statements point at it by
%       `time_reference_id`).
%     - Every relative_time_reference onto a session entity is replaced by
%       one shared session time per session (`frame_id` the session, no
%       reading).
%     - Wiring: the `connected to` (RO:0002170) directed relations, one per
%       epoch today, become ONE relation per distinct wiring (child, parent,
%       conditions), whose time is inline: an edge `frame_id` to an
%       epoch-group entity (entity type Group, NCIT:C43359). Each group is
%       the set of epochs that wiring held on; each epoch is a member by a
%       `member of` (RO:0002350) directed relation, child the epoch, parent
%       the group (T20).
%     - The `session_id` edge is KEPT on every document: it stands in for
%       the decided rebuildable session-membership index ([session
%       membership is stated, not stored]), which is not built. So Q1 on the
%       proposal reads through the same index as today's v2.
%
%   NOT MEASURED HERE: NDI Cloud (see the workflow's header), the NDI object
%   path on the proposal (getelements, epochtable: NDI has no reader for the
%   proposed shape), and an OS-cold read (the file cache is not dropped).
%
%   Environment:
%     NDI_TIME_PROTO          must be truthy, else the class skips
%     NDI_TIME_PROTO_REPS     repetitions of Q2 and Q3 (default 5)
%     NDI_TIME_PROTO_Q1_REPS  repetitions of Q1 (default 3)
%     NDI_TIME_PROTO_WARM     warm searches per repetition (default 3)
%     NDI_TIME_PROTO_REPORT   JSON report path (optional)
%     NDI_TIME_PROTO_SUMMARY  Markdown summary path (optional)
%
%   SKIPS, NEVER FAILS, when it cannot run: no mksqlite, NDI_TEST_ETA or
%   NDI_TIME_PROTO unset, DID_SCHEMA_PATH unset, or the corpus will not
%   download.

    properties
        SessionRoot
        Bodies
        Result
        V1Root
        V2Root
        PropRoot
        Conv
        Pick
    end

    methods (TestClassSetup)

        function gateMigrateConvert(testCase)
            if isempty(which('mksqlite'))
                assumeFail(testCase, 'mksqlite not on path; skipping.');
            end
            if ~ndi.unittest.migrate.envTrue('NDI_TEST_ETA') || ...
                    ~ndi.unittest.migrate.envTrue('NDI_TIME_PROTO')
                assumeFail(testCase, 'NDI_TEST_ETA / NDI_TIME_PROTO not truthy; skipping.');
            end
            if isempty(getenv('DID_SCHEMA_PATH'))
                assumeFail(testCase, 'DID_SCHEMA_PATH unset; skipping.');
            end
            try
                corpusDir = ensureDabCorpus();
            catch ME
                assumeFail(testCase, sprintf('could not fetch the Dab corpus (%s); skipping.', ME.message));
            end

            t = tic;
            allBodies = readCorpusBodies(corpusDir);
            testCase.Bodies = keepDabrowskaBodies(allBodies);
            fprintf('  [time proto] Dab.zip: %d read, %d Dabrowska kept (%.1f s)\n', ...
                numel(allBodies), numel(testCase.Bodies), toc(t));
            clear allBodies

            testCase.SessionRoot = tempname();
            mkdir(fullfile(testCase.SessionRoot, '.ndi'));
            buildV1Sqlite(fullfile(testCase.SessionRoot, '.ndi', 'did-sqlite.sqlite'), testCase.Bodies);
            t = tic;
            testCase.Result = ndi.migrate.local(testCase.SessionRoot, ...
                'Validate', true, 'TargetVersion', 'did_v2', 'Backup', false);
            fprintf('  [time proto] ndi.migrate.local: %.1f s, %d quarantined\n', toc(t), ...
                numel(testCase.Result.quarantine));

            % v1: the corpus as NDI's v1 backend holds it (as readPhaseTimings builds it)
            t = tic;
            v1Structs = cellfun(@(b) jsondecode(char(b)), testCase.Bodies, 'UniformOutput', false);
            testCase.V1Root = tempname();
            mkdir(fullfile(testCase.V1Root, '.ndi'));
            buildV1Database(fullfile(testCase.V1Root, '.ndi', 'did-sqlite.sqlite'), v1Structs);
            fprintf('  [time proto] v1 database: %.1f s\n', toc(t));

            % today's v2: a copy of the migrated database, unchanged
            migratedDir = fileparts(testCase.Result.destination);
            testCase.V2Root = copyNdiDir(migratedDir);
            % the proposal: another copy, rewritten
            testCase.PropRoot = copyNdiDir(migratedDir);
            [~, nm, ext] = fileparts(testCase.Result.destination);
            t = tic;
            testCase.Conv = convertToProposal(fullfile(testCase.PropRoot, '.ndi', [nm ext]));
            fprintf('  [time proto] convertToProposal: %.1f s\n', toc(t));
            printConversion(testCase.Conv);

            testCase.Pick = pickEpoch(testCase.Conv, v1Structs);
            disp(testCase.Pick);
        end

    end

    methods (TestClassTeardown)
        function cleanup(testCase)
            for r = {testCase.SessionRoot, testCase.V1Root, testCase.V2Root, testCase.PropRoot}
                try
                    if ~isempty(r{1}) && isfolder(r{1}); rmdir(r{1}, 's'); end
                catch
                end
            end
        end
    end

    methods (Test)

        function testReadSpeedOfTheThreeQuestions(testCase)
            P = testCase.Pick;
            C = testCase.Conv;
            nRep = envNum('NDI_TIME_PROTO_REPS', 5);
            nRepQ1 = envNum('NDI_TIME_PROTO_Q1_REPS', 3);
            nWarm = envNum('NDI_TIME_PROTO_WARM', 3);
            shapes = {'v1', 'v2', 'proposal'};
            roots = {testCase.V1Root, testCase.V2Root, testCase.PropRoot};
            Q = {'Q1', 'Q2', 'Q3'};

            % DENOMINATORS FIRST
            den = struct();
            den.v1_documents = numel(testCase.Bodies);
            den.v2_documents = C.v2_count;
            den.proposal_documents = C.prop_count;
            den.v1_edges = countV1Edges(testCase.Bodies);
            den.v2_edges = C.v2_edges;
            den.proposal_edges = C.prop_edges;
            den.session_id = P.session_id;
            den.epoch = P.epoch_string;
            den.element = P.element_local_id;
            fprintf('\n  TIME-MODEL READ SPEED (Dab) DENOMINATORS\n');
            fprintf('    documents: v1 %d, today''s v2 %d, proposal %d\n', ...
                den.v1_documents, den.v2_documents, den.proposal_documents);
            fprintf('    edges (depends_on entries): v1 %d, today''s v2 %d, proposal %d\n', ...
                den.v1_edges, den.v2_edges, den.proposal_edges);
            fprintf('    session S %s; epoch E %s; recording element %s\n', ...
                P.session_id, P.epoch_string, P.element_local_id);
            testCase.verifyGreaterThan(den.v1_documents, 0);
            testCase.verifyGreaterThan(den.v2_documents, 0);
            testCase.verifyGreaterThan(den.proposal_documents, 0);

            times = struct();
            answers = struct();
            for s = 1:3
                for q = 1:3
                    times.(shapes{s}).(Q{q}) = struct('cold', [], 'warm', []);
                    answers.(shapes{s}).(Q{q}) = [];
                end
            end
            errs = {};
            for rep = 1:nRep
                for s = 1:3
                    for q = 1:3
                        if q == 1 && rep > nRepQ1
                            continue;
                        end
                        S = openAt(roots{s}, P.session_id);
                        try
                            t0 = tic;
                            out = runQuestion(q, shapes{s}, S, P);
                            cold = toc(t0);
                            warm = zeros(1, nWarm);
                            for w = 1:nWarm
                                t0 = tic;
                                runQuestion(q, shapes{s}, S, P);
                                warm(w) = toc(t0);
                            end
                            times.(shapes{s}).(Q{q}).cold(end+1) = cold;
                            times.(shapes{s}).(Q{q}).warm = [times.(shapes{s}).(Q{q}).warm, warm];
                            if rep == 1
                                answers.(shapes{s}).(Q{q}) = out;
                            end
                        catch ME
                            errs{end+1} = sprintf('%s %s rep %d: %s', shapes{s}, Q{q}, rep, ME.message); %#ok<AGROW>
                            fprintf('    ERROR %s\n', errs{end});
                        end
                        clear S
                    end
                end
            end

            R = struct('denominators', den, 'conversion', rmfield(C, {'docs', 'ids'}), ...
                'pick', P, 'repetitions', struct('q2_q3', nRep, 'q1', nRepQ1, 'warm_per_rep', nWarm), ...
                'errors', {errs});
            R.stats = struct();
            for s = 1:3
                for q = 1:3
                    tt = times.(shapes{s}).(Q{q});
                    R.stats.(shapes{s}).(Q{q}) = struct('cold', summarise(tt.cold), ...
                        'warm', summarise(tt.warm), 'answer', answers.(shapes{s}).(Q{q}));
                end
            end
            md = reportMarkdown(R, shapes, Q);
            fprintf('\n%s\n', md);
            writeOut('NDI_TIME_PROTO_REPORT', jsonencode(R, 'PrettyPrint', true));
            writeOut('NDI_TIME_PROTO_SUMMARY', md);

            testCase.verifyEmpty(errs, 'a question raised on some shape; its time is not comparable');
        end

    end
end

% ===================== the three questions ==================================

function out = runQuestion(q, shape, S, P)
switch q
    case 1
        out = q1(S, P);
    case 2
        out = q2(shape, S, P);
    case 3
        out = q3(shape, S, P);
end
end

function out = q1(S, P)
% everything in session S: one search on the session index
d = S.database_search(ndi.query('base.session_id', 'exact_string', P.session_id, ''));
out = struct('round_trips', 1, 'documents', numel(d));
end

function out = q2(shape, S, P)
% one sample of one recording on the session clock: the recording's statement
% and the session-clock reading of its start; sample k is at start + k*dt
% (dt is the data's, not a document's: Dab's binaries are not in the corpus)
k = 1000; dt = 1e-4;
rt = 0;
switch shape
    case 'v1'
        el = S.database_search(ndi.query('', 'isa', 'element', '') & ...
            ndi.query('element.name', 'exact_string', P.element_name, '') & ...
            ndi.query('element.reference', 'exact_number', P.element_reference, ''));
        rt = rt + 1;
        ed = S.database_search(ndi.query('', 'isa', 'daqreader_mfdaq_epochdata_ingested', '') & ...
            ndi.query('epochid.epochid', 'exact_string', P.epoch_string, ''));
        rt = rt + 1;
        start = NaN;
        if ~isempty(ed)
            et = ed{1}.document_properties.daqreader_epochdata_ingested.epochtable;
            clocks = cellstr(et.epochclock);
            c = find(strcmp(clocks, 'exp_global_time'), 1);
            tt = et.t0_t1;
            if ~isempty(c)
                if iscell(tt)
                    start = tt{c}(1);
                elseif size(tt, 2) >= c
                    start = tt(1, c);   % rows t0, t1; one column per clock
                end
            end
        end
        nDocs = numel(el) + numel(ed);
    otherwise
        el = S.database_search(ndi.query('', 'isa', 'entity', '') & ...
            ndi.query('entity.local_identifier', 'exact_string', P.element_local_id, ''));
        rt = rt + 1;
        ep = S.database_search(ndi.query('', 'isa', 'entity', '') & ...
            ndi.query('entity.local_identifier', 'exact_string', P.epoch_string, ''));
        rt = rt + 1;
        if isempty(el) || isempty(ep)
            error('timeProto:q2', 'element or epoch entity not found');
        end
        start = NaN;
        if strcmp(shape, 'v2')
            an = S.database_search(ndi.query('', 'isa', 'relative_time_reference', '') & ...
                ndi.query('', 'depends_on', 'referent_id', ep{1}.id()));
            rt = rt + 1;
            ids = cellfun(@(a) a.id(), an, 'UniformOutput', false);
            ob = S.database_search(ndi.query('', 'isa', 'observation', '') & ...
                ndi.query('', 'depends_on', 'instrument_id', el{1}.id()) & ...
                ndi.vintage.edgeIn('time_reference_id', ids));
            rt = rt + 1;
            for a = 1:numel(an)
                v = an{a}.document_properties.relative_time_reference.value;
                if isExpGlobal(fieldOr(v, 'clock', struct()))
                    start = cellNumber(v, 'start');
                end
            end
            nDocs = numel(el) + numel(ep) + numel(an) + numel(ob);
        else
            tr = S.database_search(ndi.query('', 'isa', 'time_reference', '') & ...
                ndi.query('', 'depends_on', 'frame_id', ep{1}.id()));
            rt = rt + 1;
            if isempty(tr)
                error('timeProto:q2', 'no shared time for the epoch');
            end
            ob = S.database_search(ndi.query('', 'isa', 'observation', '') & ...
                ndi.query('', 'depends_on', 'instrument_id', el{1}.id()) & ...
                ndi.query('', 'depends_on', 'time_reference_id', tr{1}.id()));
            rt = rt + 1;
            r = tr{1}.document_properties.time_reference.reading;
            start = cellNumber(r, 'start');
            nDocs = numel(el) + numel(ep) + numel(tr) + numel(ob);
        end
        if isempty(ob)
            error('timeProto:q2', 'no recording observation found for the element in the epoch');
        end
end
out = struct('round_trips', rt, 'documents', nDocs, 'start_on_session_clock', start, ...
    'sample_k', k, 'dt_assumed', dt, 'sample_offset_seconds', k * dt);
end

function out = q3(shape, S, P)
% what was true in epoch E: its statements, its wiring, the entities they
% name and the assertions about those entities
rt = 0;
switch shape
    case 'v1'
        ef = S.database_search(ndi.query('', 'isa', 'epochfiles_ingested', '') & ...
            ndi.query('epochfiles_ingested.epoch_id', 'exact_string', P.epoch_string, ''));
        rt = rt + 1;
        ed = S.database_search(ndi.query('', 'isa', 'epochid', '') & ...
            ndi.query('epochid.epochid', 'exact_string', P.epoch_string, ''));
        rt = rt + 1;
        rows = {};
        if ~isempty(ef)
            rows = probemapRows(ef{1}.document_properties.epochfiles_ingested.epochprobemap);
        end
        names = unique(cellfun(@(r) r{1}, rows, 'UniformOutput', false));
        subs = unique(cellfun(@(r) r{5}, rows, 'UniformOutput', false));
        els = {};
        if ~isempty(names)
            els = S.database_search(ndi.query('', 'isa', 'element', '') & ndi.v2.anyOf( ...
                cellfun(@(n) ndi.query('element.name', 'exact_string', n, ''), names, 'UniformOutput', false)));
            rt = rt + 1;
        end
        sj = {};
        if ~isempty(subs)
            sj = S.database_search(ndi.query('', 'isa', 'subject', '') & ndi.v2.anyOf( ...
                cellfun(@(n) ndi.query('subject.local_identifier', 'exact_string', n, ''), subs, 'UniformOutput', false)));
            rt = rt + 1;
        end
        facts = {};
        if ~isempty(sj)
            facts = S.database_search(ndi.v2.anyOf(cellfun(@(d) ...
                ndi.query('', 'depends_on', 'subject_id', d.id()), sj, 'UniformOutput', false)));
            rt = rt + 1;
        end
        out = struct('round_trips', rt, 'documents', numel(ef) + numel(ed) + numel(els) + numel(sj) + numel(facts), ...
            'statements', numel(ed), 'wiring', numel(rows), 'entities', numel(els) + numel(sj), ...
            'assertions', numel(facts));
        return;
end
ep = S.database_search(ndi.query('', 'isa', 'entity', '') & ...
    ndi.query('entity.local_identifier', 'exact_string', P.epoch_string, ''));
rt = rt + 1;
if isempty(ep)
    error('timeProto:q3', 'epoch entity not found');
end
eid = ep{1}.id();
if strcmp(shape, 'v2')
    tm = S.database_search(ndi.query('', 'isa', 'relative_time_reference', '') & ...
        ndi.query('', 'depends_on', 'referent_id', eid));
    rt = rt + 1;
    tids = cellfun(@(a) a.id(), tm, 'UniformOutput', false);
    st = S.database_search(ndi.v2.isaQuery('statement') & ndi.vintage.edgeIn('time_reference_id', tids));
    rt = rt + 1;
    wi = S.database_search(ndi.query('', 'isa', 'directed_relation', '') & ...
        ndi.vintage.edgeIn('time_reference_id', tids));
    rt = rt + 1;
    groups = {};
else
    tm = S.database_search(ndi.query('', 'isa', 'time_reference', '') & ...
        ndi.query('', 'depends_on', 'frame_id', eid));
    rt = rt + 1;
    tids = cellfun(@(a) a.id(), tm, 'UniformOutput', false);
    st = S.database_search(ndi.v2.isaQuery('statement') & ndi.vintage.edgeIn('time_reference_id', tids));
    rt = rt + 1;
    groups = S.database_search(ndi.query('', 'isa', 'directed_relation', '') & ...
        ndi.query('', 'depends_on', 'child_id', eid) & ...
        ndi.query('directed_relation.relation.node', 'exact_string', 'RO:0002350', ''));
    rt = rt + 1;
    gids = cellfun(@(g) firstEdge(g, 'parent_id'), groups, 'UniformOutput', false);
    wi = {};
    if ~isempty(gids)
        wi = S.database_search(ndi.query('', 'isa', 'directed_relation', '') & ...
            ndi.vintage.edgeIn('frame_id', gids));
        rt = rt + 1;
    end
end
named = {};
for k = 1:numel(st)
    for e = {'entity_id', 'instrument_id', 'subject_id'}
        named = [named, ndi.vintage.edgeTargets(st{k}, e{1})]; %#ok<AGROW>
    end
end
for k = 1:numel(wi)
    named = [named, ndi.vintage.edgeTargets(wi{k}, 'child_id'), ndi.vintage.edgeTargets(wi{k}, 'parent_id')]; %#ok<AGROW>
end
named = unique(named);
ents = containers.Map();
if ~isempty(named)
    ents = ndi.vintage.docsById(S, named);
    rt = rt + ceil(numel(named) / 200);
end
as = {};
if ~isempty(named)
    as = S.database_search(ndi.v2.isaQuery('assertion') & ndi.vintage.edgeIn('entity_id', named));
    rt = rt + 1;
end
nEnt = 0;
vals = ents.values;
for k = 1:numel(vals)
    if ~isempty(vals{k}); nEnt = nEnt + 1; end
end
out = struct('round_trips', rt, 'documents', 1 + numel(tm) + numel(st) + numel(groups) + numel(wi) + nEnt + numel(as), ...
    'statements', numel(st), 'wiring', numel(wi), 'entities', nEnt, 'assertions', numel(as));
end

% ===================== the prototype converter ===============================

function C = convertToProposal(dbFile)
%CONVERTTOPROPOSAL Rewrite the v2 database DBFILE, in place, into the proposed time shape.
db = did2.database.sqlitedb(dbFile);
closeDb = onCleanup(@() db.close());
ids = db.allIds();
n = numel(ids);
docs = cell(1, n);
for k = 1:n
    docs{k} = db.get(ids{k}).toStruct();
end
C = struct();
C.v2_count = n;
C.v2_edges = 0;
for k = 1:n
    C.v2_edges = C.v2_edges + numel(edgesOf(docs{k}));
end
cls = cellfun(@(s) char(s.document_class.class_name), docs, 'UniformOutput', false);
pos = containers.Map(ids, num2cell(1:n));
sessionOf = cellfun(@(s) char(did2.schema.cache.sessionIdOf(s)), docs, 'UniformOutput', false);
isEpoch = false(1, n);
for k = 1:n
    isEpoch(k) = strcmp(cls{k}, 'entity') && isEpochEntity(docs{k});
end
sessionIds = unique(sessionOf(~cellfun(@isempty, sessionOf)));
isSession = ismember(ids, sessionIds);
C.v2_class_counts = classCounts(cls);
C.v2_epoch_entities = nnz(isEpoch);
C.v2_session_entities = nnz(isSession);

% ---- times: the references onto an epoch or a session
rtr = find(strcmp(cls, 'relative_time_reference'));
replaceBy = containers.Map('KeyType', 'char', 'ValueType', 'char');
epochTime = containers.Map('KeyType', 'char', 'ValueType', 'any');   % epoch id -> info
sessionTime = containers.Map('KeyType', 'char', 'ValueType', 'any'); % session entity id -> info
C.rtr_total = numel(rtr);
C.rtr_onto_epoch_clock = 0; C.rtr_onto_epoch_anchor = 0; C.rtr_onto_epoch_kept = 0;
C.rtr_onto_session = 0; C.rtr_other_kept = 0;
C.example_rtr_epoch_clock = ''; C.example_rtr_epoch_anchor = ''; C.example_rtr_other = '';
for k = rtr
    s = docs{k};
    ref = firstTarget(s, 'referent_id');
    v = fieldOr(fieldOr(s, 'relative_time_reference', struct()), 'value', struct());
    clk = fieldOr(v, 'clock', struct());
    if isKey(pos, ref) && isEpoch(pos(ref))
        if ~isKey(epochTime, ref)
            epochTime(ref) = struct('template', k, 'clocks', {{}}, 'start', NaN, 'end', NaN, ...
                'dur', NaN, 'anchors', 0, 'id', did.ido.unique_id());
        end
        info = epochTime(ref);
        key = termKey(clk);
        st0 = cellNumber(v, 'start');
        if ~isempty(key)
            if any(strcmp(info.clocks, key))
                C.rtr_onto_epoch_kept = C.rtr_onto_epoch_kept + 1;
                continue;
            end
            info.clocks{end+1} = key;
            C.rtr_onto_epoch_clock = C.rtr_onto_epoch_clock + 1;
            if isempty(C.example_rtr_epoch_clock); C.example_rtr_epoch_clock = jsonencode(s); end
            en = cellNumber(v, 'end');
            du = cellNumber(v, 'duration');
            if isnan(en) && ~isnan(du); en = st0 + du; end
            if isExpGlobal(clk)
                info.start = st0; info.end = en;
            elseif isnan(info.dur) && ~isnan(du)
                info.dur = du;
            elseif isnan(info.dur) && ~isnan(en) && ~isnan(st0)
                info.dur = en - st0;
            end
        else
            if info.anchors > 0 && ~isnan(st0) && st0 ~= 0
                C.rtr_onto_epoch_kept = C.rtr_onto_epoch_kept + 1;
                continue;
            end
            info.anchors = info.anchors + 1;
            C.rtr_onto_epoch_anchor = C.rtr_onto_epoch_anchor + 1;
            if isempty(C.example_rtr_epoch_anchor); C.example_rtr_epoch_anchor = jsonencode(s); end
        end
        epochTime(ref) = info;
        replaceBy(ids{k}) = info.id;
    elseif isKey(pos, ref) && isSession(pos(ref))
        if ~isKey(sessionTime, ref)
            sessionTime(ref) = struct('template', k, 'id', did.ido.unique_id());
        end
        info = sessionTime(ref);
        replaceBy(ids{k}) = info.id;
        C.rtr_onto_session = C.rtr_onto_session + 1;
    else
        C.rtr_other_kept = C.rtr_other_kept + 1;
        if isempty(C.example_rtr_other); C.example_rtr_other = jsonencode(s); end
    end
end

% ---- wiring: the `connected to` relations timed by an epoch's references
timeEpoch = containers.Map('KeyType', 'char', 'ValueType', 'char');  % old rtr id -> epoch id
ek = epochTime.keys;
for k = rtr
    r = firstTarget(docs{k}, 'referent_id');
    if isKey(replaceBy, ids{k}) && isKey(epochTime, r)
        timeEpoch(ids{k}) = r;
    end
end
wiringKeys = containers.Map('KeyType', 'char', 'ValueType', 'any');
removeWiring = false(1, n);
C.wiring_relations_v2 = 0;
C.wiring_relations_kept = 0;
for k = find(strcmp(cls, 'directed_relation'))
    s = docs{k};
    if ~strcmpi(char(fieldOr(fieldOr(s.directed_relation, 'relation', struct()), 'node', '')), 'RO:0002170')
        continue;
    end
    C.wiring_relations_v2 = C.wiring_relations_v2 + 1;
    eps = {};
    for t = edgeTargetsAll(s, 'time_reference_id')
        if isKey(timeEpoch, t{1}); eps{end+1} = timeEpoch(t{1}); end %#ok<AGROW>
    end
    if isempty(eps)
        C.wiring_relations_kept = C.wiring_relations_kept + 1;
        continue;
    end
    key = [firstTarget(s, 'child_id') '|' firstTarget(s, 'parent_id') '|' ...
        jsonencode(fieldOr(s.directed_relation, 'conditions', [])) '|' sessionOf{k}];
    if isKey(wiringKeys, key)
        w = wiringKeys(key);
        w.epochs = [w.epochs, eps];
    else
        w = struct('template', k, 'epochs', {eps});
    end
    wiringKeys(key) = w;
    removeWiring(k) = true;
end

% ---- epoch groups: one per distinct set of epochs a wiring held on
groupOfSet = containers.Map('KeyType', 'char', 'ValueType', 'any');
wk = wiringKeys.keys;
for i = 1:numel(wk)
    w = wiringKeys(wk{i});
    w.epochs = unique(w.epochs);
    setKey = strjoin(w.epochs, ',');
    if ~isKey(groupOfSet, setKey)
        groupOfSet(setKey) = struct('id', did.ido.unique_id(), 'epochs', {w.epochs}, 'n', groupOfSet.Count + 1);
    end
    g = groupOfSet(setKey);
    w.group = g.id;
    wiringKeys(wk{i}) = w;
end

% ---- the new documents
newDocs = {};
epochTpl = find(isEpoch, 1);
C.epoch_times = 0; C.epoch_times_position_unknown = 0;
for i = 1:numel(ek)
    info = epochTime(ek{i});
    tpl = docs{info.template};
    sessEnt = sessionOf{pos(ek{i})};
    blk = struct('clock_tolerance', [], 'position_known', ~isnan(info.start), ...
        'duration_seconds', info.dur, 'reading', struct());
    edges = sessionEdges(tpl);
    edges(end+1) = struct('name', 'frame_id', 'document_id', ek{i}); %#ok<AGROW>
    if ~isnan(info.start)
        blk.reading = struct('start', struct('seconds', info.start), 'end', struct('seconds', info.end));
        edges(end+1) = struct('name', 'origin_id', 'document_id', sessEnt); %#ok<AGROW>
    else
        C.epoch_times_position_unknown = C.epoch_times_position_unknown + 1;
    end
    newDocs{end+1} = timeDoc(tpl, info.id, blk, edges); %#ok<AGROW>
    C.epoch_times = C.epoch_times + 1;
end
sk = sessionTime.keys;
C.session_times = numel(sk);
for i = 1:numel(sk)
    info = sessionTime(sk{i});
    tpl = docs{info.template};
    edges = sessionEdges(tpl);
    edges(end+1) = struct('name', 'frame_id', 'document_id', sk{i}); %#ok<AGROW>
    blk = struct('clock_tolerance', [], 'position_known', false, 'duration_seconds', NaN, 'reading', struct());
    newDocs{end+1} = timeDoc(tpl, info.id, blk, edges); %#ok<AGROW>
end
gk = groupOfSet.keys;
C.epoch_groups = numel(gk);
C.member_of = 0;
memberTpl = [];
for i = 1:numel(wk)
    memberTpl = wiringKeys(wk{i}).template;
    break;
end
for i = 1:numel(gk)
    g = groupOfSet(gk{i});
    e = docs{pos(g.epochs{1})};
    gd = e;
    gd.base.id = g.id;
    gd.entity.type = struct('node', 'NCIT:C43359', 'name', 'Group');
    gd.entity.name = sprintf('epoch group %d', g.n);
    gd.entity.local_identifier = sprintf('epoch group %d', g.n);
    gd.depends_on = sessionEdges(e);
    newDocs{end+1} = gd; %#ok<AGROW>
    for j = 1:numel(g.epochs)
        m = docs{memberTpl};
        m.base.id = did.ido.unique_id();
        m.directed_relation.relation = struct('node', 'RO:0002350', 'name', 'member of');
        if isfield(m.directed_relation, 'conditions')
            c = m.directed_relation.conditions;
            m.directed_relation.conditions = c([]);
        end
        ed = sessionEdges(docs{pos(g.epochs{j})});
        ed(end+1) = struct('name', 'child_id', 'document_id', g.epochs{j}); %#ok<AGROW>
        ed(end+1) = struct('name', 'parent_id', 'document_id', g.id); %#ok<AGROW>
        m.depends_on = ed;
        newDocs{end+1} = m; %#ok<AGROW>
        C.member_of = C.member_of + 1;
    end
end
C.wiring_relations_proposal = numel(wk);
for i = 1:numel(wk)
    w = wiringKeys(wk{i});
    r = docs{w.template};
    r.base.id = did.ido.unique_id();
    E = edgesOf(r);
    E = E(~startsWith({E.name}, 'time_reference_id'));
    E(end+1) = struct('name', 'frame_id', 'document_id', w.group); %#ok<AGROW>
    r.depends_on = E;
    newDocs{end+1} = r; %#ok<AGROW>
end

% ---- every other document: an edge naming a replaced reference names its replacement
removeIdx = false(1, n);
for k = 1:n
    if isKey(replaceBy, ids{k}) || removeWiring(k)
        removeIdx(k) = true;
    end
end
changed = {};
C.documents_repointed = 0;
C.repointed_by_class = struct();
for k = find(~removeIdx)
    s = docs{k};
    E = edgesOf(s);
    if isempty(E); continue; end
    hit = false;
    keep = true(1, numel(E));
    for e = 1:numel(E)
        if isKey(replaceBy, E(e).document_id)
            hit = true;
            if isEpoch(k)
                keep(e) = false;   % an epoch's own references: its time names it by frame_id
            else
                E(e).document_id = replaceBy(E(e).document_id);
            end
        end
    end
    if ~hit; continue; end
    E = E(keep);
    if ~isempty(E)
        [~, u] = unique(strcat({E.name}, '|', {E.document_id}), 'stable');
        E = E(sort(u));
    end
    s.depends_on = E;
    changed{end+1} = s; %#ok<AGROW>
    removeIdx(k) = true;
    C.documents_repointed = C.documents_repointed + 1;
    f = matlab.lang.makeValidName(cls{k});
    if ~isfield(C.repointed_by_class, f); C.repointed_by_class.(f) = 0; end
    C.repointed_by_class.(f) = C.repointed_by_class.(f) + 1;
end
C.documents_removed = nnz(removeIdx) - C.documents_repointed;
C.documents_added = numel(newDocs);

% ---- write: remove, then add the changed and new documents in one transaction
t = tic;
for k = find(removeIdx)
    db.remove(ids{k});
end
% a re-added document's files are already in the copied store: recorded, not
% ingested again (their sources are gone)
[changed, C.re_added_with_files] = noIngest(changed);
addList = cellfun(@(s) did2.document(s), [changed, newDocs], 'UniformOutput', false);
db.add(addList, 'Validate', false);
C.write_seconds = toc(t);
C.prop_count = db.count();
C.prop_edges = 0;
keptDocs = docs(~removeIdx);
all_ = [keptDocs, changed, newDocs];
for k = 1:numel(all_)
    C.prop_edges = C.prop_edges + numel(edgesOf(all_{k}));
end
C.prop_class_counts = classCounts(cellfun(@(s) char(s.document_class.class_name), all_, 'UniformOutput', false));
C.example_epoch_time = '';
C.example_member_of = '';
C.example_wiring = '';
for k = 1:numel(newDocs)
    s = newDocs{k};
    if isempty(C.example_epoch_time) && strcmp(s.document_class.class_name, 'time_reference') ...
            && isfield(s.time_reference.reading, 'start')
        C.example_epoch_time = jsonencode(s);
    elseif isempty(C.example_member_of) && isfield(s, 'directed_relation') && ...
            strcmp(s.directed_relation.relation.node, 'RO:0002350')
        C.example_member_of = jsonencode(s);
    elseif isempty(C.example_wiring) && isfield(s, 'directed_relation') && ...
            strcmp(s.directed_relation.relation.node, 'RO:0002170')
        C.example_wiring = jsonencode(s);
    end
end
% for pickEpoch: the final documents, in memory
C.docs = all_;
C.ids = cellfun(@(s) char(s.base.id), all_, 'UniformOutput', false);
end

function [list, n] = noIngest(list)
n = 0;
for k = 1:numel(list)
    s = list{k};
    if ~isfield(s, 'files') || ~isstruct(s.files) || ~isfield(s.files, 'file_info') ...
            || isempty(s.files.file_info)
        continue;
    end
    fi = s.files.file_info;
    wasCell = iscell(fi);
    if ~wasCell; fi = num2cell(fi); end
    for i = 1:numel(fi)
        if ~isfield(fi{i}, 'locations'); continue; end
        L = fi{i}.locations;
        lc = iscell(L);
        if ~lc; L = num2cell(L); end
        for j = 1:numel(L)
            if isfield(L{j}, 'ingest'); L{j}.ingest = false; end
            if isfield(L{j}, 'delete_original'); L{j}.delete_original = false; end
        end
        if ~lc; try; L = [L{:}]; catch; end; end
        fi{i}.locations = L;
    end
    if ~wasCell; try; fi = [fi{:}]; catch; end; end
    s.files.file_info = fi;
    list{k} = s;
    n = n + 1;
end
end

function s = timeDoc(tpl, id, blk, edges)
% a `time_reference` document built from the reference it replaces (its base
% and session edge), with the block and edges given
s = tpl;
if isfield(s, 'relative_time_reference'); s = rmfield(s, 'relative_time_reference'); end
s.base.id = id;
s.document_class.class_name = 'time_reference';
s.document_class.class_version = '0.0.1-proposal';
s.document_class.superclasses = struct('class_name', {'base'});
s.time_reference = blk;
s.depends_on = edges;
end

function P = pickEpoch(C, v1Structs)
% the epoch E, its session and one recording element, chosen once: the first
% epoch (by its v1 string) with an exp_global_time reading, a wiring group and
% a recording observation whose instrument is an element v1 also holds
v1el = {};
v1ep = {};
for k = 1:numel(v1Structs)
    b = v1Structs{k};
    switch b.document_class.class_name
        case 'element'
            v1el{end+1} = sprintf('%s | %d', b.element.name, b.element.reference); %#ok<AGROW>
        case 'epochfiles_ingested'
            v1ep{end+1} = b.epochfiles_ingested.epoch_id; %#ok<AGROW>
    end
end
docs = C.docs;
pos = containers.Map(C.ids, num2cell(1:numel(docs)));
cls = cellfun(@(s) char(s.document_class.class_name), docs, 'UniformOutput', false);
timeOfEpoch = containers.Map('KeyType', 'char', 'ValueType', 'char');
grouped = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(docs)
    s = docs{k};
    if strcmp(cls{k}, 'time_reference') && isfield(s.time_reference, 'position_known') ...
            && s.time_reference.position_known
        timeOfEpoch(firstTarget(s, 'frame_id')) = C.ids{k};
    elseif strcmp(cls{k}, 'directed_relation') && strcmp(s.directed_relation.relation.node, 'RO:0002350')
        grouped(firstTarget(s, 'child_id')) = true;
    end
end
obsOfTime = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = find(strcmp(cls, 'observation'))
    t = firstTarget(docs{k}, 'time_reference_id');
    in = firstTarget(docs{k}, 'instrument_id');
    if isempty(t) || isempty(in); continue; end
    if isKey(obsOfTime, t); obsOfTime(t) = [obsOfTime(t), {in}]; else; obsOfTime(t) = {in}; end
end
eps = timeOfEpoch.keys;
cand = {};
for i = 1:numel(eps)
    e = docs{pos(eps{i})};
    cand{end+1} = {char(e.entity.local_identifier), eps{i}}; %#ok<AGROW>
end
[~, o] = sort(cellfun(@(c) c{1}, cand, 'UniformOutput', false));
cand = cand(o);
P = struct('session_id', '', 'epoch_string', '', 'epoch_entity_id', '', ...
    'element_local_id', '', 'element_name', '', 'element_reference', NaN, 'candidates_checked', 0);
for i = 1:numel(cand)
    P.candidates_checked = i;
    eid = cand{i}{2};
    if ~isKey(grouped, eid) || ~any(strcmp(v1ep, cand{i}{1})); continue; end
    tid = timeOfEpoch(eid);
    if ~isKey(obsOfTime, tid); continue; end
    ins = obsOfTime(tid);
    for j = 1:numel(ins)
        if ~isKey(pos, ins{j}); continue; end
        el = docs{pos(ins{j})};
        if ~isfield(el, 'entity'); continue; end
        lid = char(el.entity.local_identifier);
        if ~any(strcmp(v1el, lid)); continue; end
        cut = strfind(lid, ' | ');
        P.session_id = char(did2.schema.cache.sessionIdOf(docs{pos(eid)}));
        P.epoch_string = cand{i}{1};
        P.epoch_entity_id = eid;
        P.element_local_id = lid;
        P.element_name = lid(1:cut(end) - 1);
        P.element_reference = str2double(lid(cut(end) + 3:end));
        return;
    end
end
error('timeProto:pick', 'no epoch has a timed reading, a wiring group and a recording element v1 also holds');
end

function printConversion(C)
fprintf('\n  PROTOTYPE CONVERSION (today''s v2 -> proposal)\n');
fprintf('    DENOMINATOR: %d v2 document(s) read, %d epoch entities, %d session entities\n', ...
    C.v2_count, C.v2_epoch_entities, C.v2_session_entities);
fprintf('    relative_time_reference: %d; onto an epoch: %d clock, %d anchor, %d kept; onto a session: %d; other kept: %d\n', ...
    C.rtr_total, C.rtr_onto_epoch_clock, C.rtr_onto_epoch_anchor, C.rtr_onto_epoch_kept, ...
    C.rtr_onto_session, C.rtr_other_kept);
fprintf('    new: %d epoch times (%d position unknown), %d session times, %d epoch groups, %d member_of, %d wiring relations\n', ...
    C.epoch_times, C.epoch_times_position_unknown, C.session_times, C.epoch_groups, C.member_of, ...
    C.wiring_relations_proposal);
fprintf('    wiring relations today: %d (%d kept, not timed by an epoch)\n', C.wiring_relations_v2, C.wiring_relations_kept);
fprintf('    documents repointed %d, removed %d, added %d; write %.1f s\n', C.documents_repointed, ...
    C.documents_removed, C.documents_added, C.write_seconds);
fprintf('    proposal: %d document(s) (database count)\n', C.prop_count);
disp(C.repointed_by_class);
for f = {'example_rtr_epoch_clock', 'example_rtr_epoch_anchor', 'example_rtr_other', ...
        'example_epoch_time', 'example_member_of', 'example_wiring'}
    x = C.(f{1});
    fprintf('    %s: %s\n', f{1}, x(1:min(end, 1500)));
end
end

% ===================== report ============================================

function S = summarise(x)
x = sort(x(~isnan(x)));
S = struct('n', numel(x), 'median', NaN, 'min', NaN, 'max', NaN, 'q1', NaN, 'q3', NaN);
if isempty(x); return; end
S.median = median(x); S.min = x(1); S.max = x(end);
S.q1 = quant(x, 0.25); S.q3 = quant(x, 0.75);
end

function v = quant(x, p)
% linear interpolation between order statistics (x sorted)
h = (numel(x) - 1) * p + 1;
lo = floor(h); hi = ceil(h);
v = x(lo) + (h - lo) * (x(hi) - x(lo));
end

function md = reportMarkdown(R, shapes, Q)
d = R.denominators;
L = {};
L{end+1} = '### Time-model read speed on Dab (prototype)';
L{end+1} = '';
L{end+1} = sprintf('Denominators: documents v1 %d, today''s v2 %d, proposal %d; edges v1 %d, v2 %d, proposal %d.', ...
    d.v1_documents, d.v2_documents, d.proposal_documents, d.v1_edges, d.v2_edges, d.proposal_edges);
L{end+1} = sprintf('Session S `%s`, epoch E `%s`, recording element `%s`.', d.session_id, d.epoch, d.element);
L{end+1} = sprintf('Repetitions: Q2/Q3 %d cold, Q1 %d cold, %d warm per repetition.', ...
    R.repetitions.q2_q3, R.repetitions.q1, R.repetitions.warm_per_rep);
L{end+1} = '';
L{end+1} = '| question | shape | RT | docs | cold median s [min-max] (n) | warm median s [IQR] (n) |';
L{end+1} = '|---|---|---|---|---|---|';
for q = 1:3
    for s = 1:3
        st = R.stats.(shapes{s}).(Q{q});
        a = st.answer;
        rt = NaN; nd = NaN;
        if isstruct(a); rt = a.round_trips; nd = a.documents; end
        L{end+1} = sprintf('| %s | %s | %g | %g | %.4f [%.4f-%.4f] (%d) | %.4f [%.4f-%.4f] (%d) |', ...
            Q{q}, shapes{s}, rt, nd, st.cold.median, st.cold.min, st.cold.max, st.cold.n, ...
            st.warm.median, st.warm.q1, st.warm.q3, st.warm.n); %#ok<AGROW>
    end
end
L{end+1} = '';
L{end+1} = 'Q2 start on the session clock (exp_global_time, as stored): ';
for s = 1:3
    a = R.stats.(shapes{s}).Q2.answer;
    if isstruct(a); L{end+1} = sprintf('- %s: %.10g', shapes{s}, a.start_on_session_clock); end %#ok<AGROW>
end
L{end+1} = 'Q3 answer (statements, wiring, entities, assertions): ';
for s = 1:3
    a = R.stats.(shapes{s}).Q3.answer;
    if isstruct(a)
        L{end+1} = sprintf('- %s: %d, %d, %d, %d', shapes{s}, a.statements, a.wiring, a.entities, a.assertions); %#ok<AGROW>
    end
end
L{end+1} = '';
L{end+1} = 'NDI Cloud: NOT MEASURED (see the workflow header).';
for k = 1:numel(R.errors)
    L{end+1} = ['ERROR: ' R.errors{k}]; %#ok<AGROW>
end
md = strjoin(L, newline);
end

function writeOut(envName, text)
out = char(getenv(envName));
if isempty(out); return; end
folder = fileparts(out);
if ~isempty(folder) && ~isfolder(folder); mkdir(folder); end
fid = fopen(out, 'w');
c = onCleanup(@() fclose(fid));
fprintf(fid, '%s', text);
end

% ===================== document helpers ===================================

function E = edgesOf(s)
% a document's edges as a struct array {name, document_id}
E = struct('name', {}, 'document_id', {});
if ~isfield(s, 'depends_on') || isempty(s.depends_on); return; end
d = s.depends_on;
if isstruct(d); d = num2cell(d); end
for k = 1:numel(d)
    e = d{k};
    if ~isstruct(e) || ~isfield(e, 'name'); continue; end
    v = '';
    if isfield(e, 'document_id'); v = e.document_id;
    elseif isfield(e, 'value'); v = e.value;
    end
    if ~(ischar(v) || isstring(v)); v = ''; end
    E(end+1) = struct('name', char(e.name), 'document_id', char(v)); %#ok<AGROW>
end
end

function E = sessionEdges(s)
E = edgesOf(s);
E = E(strcmp({E.name}, 'session_id'));
end

function t = edgeTargetsAll(s, prefix)
% the targets of every edge whose name is PREFIX or PREFIX_<n>
E = edgesOf(s);
m = strcmp({E.name}, prefix) | startsWith({E.name}, [prefix '_']);
t = {E(m).document_id};
end

function id = firstTarget(s, name)
E = edgesOf(s);
m = find(strcmp({E.name}, name), 1);
id = '';
if ~isempty(m); id = E(m).document_id; end
end

function id = firstEdge(doc, name)
t = ndi.vintage.edgeTargets(doc, name);
id = '';
if ~isempty(t); id = t{1}; end
end

function tf = isEpochEntity(s)
tf = false;
if ~isfield(s, 'entity') || ~isfield(s.entity, 'type'); return; end
ty = s.entity.type;
if ~isstruct(ty); return; end
node = char(fieldOr(ty, 'node', ''));
name = char(fieldOr(ty, 'name', ''));
tf = strcmpi(node, 'EMPTY:0000383') || any(strcmpi(name, {'epoch', 'recording epoch'}));
end

function tf = isExpGlobal(clk)
node = char(fieldOr(clk, 'node', ''));
name = lower(char(fieldOr(clk, 'name', '')));
tf = strcmpi(node, 'EMPTY:0000405') || contains(name, 'experiment global') || contains(name, 'exp_global');
end

function k = termKey(t)
k = '';
if ~isstruct(t) || isempty(t); return; end
k = [char(fieldOr(t, 'node', '')) '|' char(fieldOr(t, 'name', ''))];
if strcmp(k, '|'); k = ''; end
end

function x = cellNumber(v, name)
% the seconds of a time cell V.(NAME): {seconds} or a bare number
x = NaN;
if ~isstruct(v) || ~isfield(v, name); return; end
c = v.(name);
if isstruct(c) && isfield(c, 'seconds') && isnumeric(c.seconds) && ~isempty(c.seconds)
    x = double(c.seconds(1));
elseif isnumeric(c) && ~isempty(c)
    x = double(c(1));
end
end

function v = fieldOr(s, name, default)
v = default;
if isstruct(s) && isscalar(s) && isfield(s, name) && ~isempty(s.(name))
    v = s.(name);
end
end

function T = classCounts(cls)
[u, ~, j] = unique(cls);
T = struct();
for k = 1:numel(u)
    T.(matlab.lang.makeValidName(u{k})) = nnz(j == k);
end
end

function n = countV1Edges(bodies)
n = 0;
for k = 1:numel(bodies)
    b = jsondecode(char(bodies{k}));
    if isfield(b, 'depends_on'); n = n + numel(b.depends_on); end
end
end

function rows = probemapRows(text)
rows = {};
lines = splitlines(string(text));
for k = 2:numel(lines)
    f = split(lines(k), sprintf('\t'));
    if numel(f) >= 5
        rows{end+1} = cellstr(f(1:5)); %#ok<AGROW>
    end
end
end

function v = envNum(name, default)
v = str2double(getenv(name));
if isnan(v) || v < 1; v = default; end
end

% ===================== harness (as TestMigrateLocalEtaDab / readPhaseTimings) ==========

function root = copyNdiDir(ndiDir)
root = tempname();
mkdir(root);
copyfile(char(ndiDir), fullfile(root, '.ndi'));
for f = {'unique_reference.txt', 'reference.txt', '.migrate.lock'}
    p = fullfile(root, '.ndi', f{1});
    if isfile(p); delete(p); end
end
end

function S = openAt(root, sid)
vlt.file.str2text(fullfile(root, '.ndi', 'unique_reference.txt'), sid);
S = ndi.session.dir(root);
if ~strcmp(S.id(), sid)
    error('timeProto:wrongSession', 'opened session %s, not %s', S.id(), sid);
end
end

function buildV1Database(file, structs)
w = warning('off', 'DID:SQLiteDB:add_doc');
restoreWarn = onCleanup(@() warning(w)); %#ok<NASGU>
db = did.implementations.sqlitedb(file);
if ~ismember('a', db.all_branch_ids())
    db.add_branch('a');
end
chunk = 500;
for s = 1:chunk:numel(structs)
    idx = s:min(s + chunk - 1, numel(structs));
    docs = cellfun(@(x) did.document(x), structs(idx), 'UniformOutput', false);
    try
        db.add_docs(docs, 'a', 'Validate', false);
    catch
        for k = 1:numel(docs)
            try
                db.add_docs(docs(k), 'a', 'Validate', false, 'OnDuplicate', 'ignore');
            catch
            end
        end
    end
end
clear db
end

function corpusDir = ensureDabCorpus()
corpusURL = 'https://ndi-programming-development.s3.us-east-1.amazonaws.com/Dab.zip';
cacheRoot = fullfile(tempdir(), 'ndi-corpus-Dab');
corpusDir = fullfile(cacheRoot, 'Dab');
if isfolder(corpusDir) && ~isempty(dir(fullfile(corpusDir, '*.json')))
    return;
end
if ~isfolder(cacheRoot); mkdir(cacheRoot); end
zipPath = fullfile(cacheRoot, 'Dab.zip');
if ~isfile(zipPath)
    websave(zipPath, corpusURL);
end
unzip(zipPath, cacheRoot);
if isfolder(corpusDir) && ~isempty(dir(fullfile(corpusDir, '*.json')))
    return;
end
error('timeProto:corpus', 'Dab.zip did not extract Dab/*.json under %s', cacheRoot);
end

function bodies = readCorpusBodies(corpusDir)
files = dir(fullfile(corpusDir, '*.json'));
files = files(~startsWith({files.name}, '._'));
bodies = cell(numel(files), 1);
for k = 1:numel(files)
    bodies{k} = fileread(fullfile(files(k).folder, files(k).name));
end
end

function bodies = keepDabrowskaBodies(bodies)
% as TestMigrateLocalEtaDab: keep the dabrowska_2025 dataset session and the sessions it lists
datasetRef = 'dabrowska_2025';
decoded = cell(size(bodies));
sessionOf = cell(size(bodies));
for k = 1:numel(bodies)
    j = jsondecode(bodies{k});
    decoded{k} = j;
    sessionOf{k} = '';
    if isfield(j, 'base') && isfield(j.base, 'session_id')
        sessionOf{k} = j.base.session_id;
    end
end
keep = {};
for k = 1:numel(decoded)
    j = decoded{k};
    if isfield(j, 'document_class') && strcmp(j.document_class.class_name, 'session') ...
            && isfield(j, 'session') && isfield(j.session, 'reference') ...
            && strcmp(j.session.reference, datasetRef)
        keep{end+1} = sessionOf{k}; %#ok<AGROW>
    end
end
if isempty(keep)
    error('timeProto:noDabrowskaDataset', 'Dab.zip holds no session "%s"', datasetRef);
end
for k = 1:numel(decoded)
    j = decoded{k};
    if isfield(j, 'document_class') && strcmp(j.document_class.class_name, 'session_in_a_dataset') ...
            && any(strcmp(sessionOf{k}, keep)) && isfield(j, 'session_in_a_dataset')
        keep{end+1} = j.session_in_a_dataset.session_id; %#ok<AGROW>
    end
end
keep = unique(keep);
bodies = bodies(ismember(sessionOf, keep));
end

function buildV1Sqlite(tmpFile, bodies)
% the migration's input, as TestMigrateLocalEtaDab builds it
dbid = mksqlite(0, 'open', tmpFile);
cleanup = onCleanup(@() mksqlite(dbid, 'close')); %#ok<NASGU>
mksqlite(dbid, ['CREATE TABLE docs (doc_id TEXT NOT NULL UNIQUE, doc_idx INTEGER NOT NULL UNIQUE, ' ...
    'json_code TEXT, timestamp NUMERIC, PRIMARY KEY(doc_idx AUTOINCREMENT))']);
mksqlite(dbid, 'PRAGMA synchronous = OFF');
mksqlite(dbid, 'PRAGMA journal_mode = MEMORY');
mksqlite(dbid, 'BEGIN TRANSACTION');
for k = 1:numel(bodies)
    mksqlite(dbid, 'INSERT INTO docs (doc_id, doc_idx, json_code, timestamp) VALUES (?, ?, ?, ?)', ...
        sprintf('id_%06d', k), k, bodies{k}, 0);
end
mksqlite(dbid, 'COMMIT');
end
