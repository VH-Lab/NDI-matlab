function result = local(path, options)
%LOCAL Migrate a local NDI dataset/session to V_eta on disk.
%
%   RESULT = ndi.migrate.local(PATH) migrates the on-disk did_v1
%   database under PATH/.ndi to the V_eta wire format (the only
%   TargetVersion) by reading every document
%   body via the did2 v1 readers, running did2.convert.v1_to_v2 per
%   body plus the V_eta second pass, and writing the surviving docs
%   into PATH/.ndi/<TargetVersion>.sqlite via did2.database.sqlitedb.
%
%   The function acquires an exclusive lock at PATH/.ndi/.migrate.lock
%   for the duration of the run, so concurrent migrations of the same
%   dataset fail fast instead of corrupting each other.
%
%   STATUS of the SECOND 2026-08-10 edit (V_eta second-pass step (4b),
%   did2.convert.resolveDatasetEntities): WRITTEN WITHOUT MATLAB AND NOT
%   EXECUTED -- there is no MATLAB in the container this was written in, so
%   nothing below has been run, here or anywhere. What it fixes is a
%   GATE/PRODUCTION DIVERGENCE, not a bug in the pass: all three DID-side
%   call sites (did2.unittest.helpers.runCorpusDiscovery:79,
%   testCorpusPRED:93, testFixtureCorpus:279) have always run this pass, and
%   this file never did, so every green corpus run has been green on a
%   `dataset` dedup + membership prune that the real migration path did not
%   perform. Wired in its OWN try/catch like every sibling, so a failure
%   leaves the dataset entity layer in pass-1 form (duplicate `dataset`
%   entities sharing one base.id, and `migrated_session_membership` edges
%   whose member session is in another database) and the rest of the
%   migration proceeds -- which is exactly today's state.
%
%   STATUS of the SECOND 2026-08-11 edit (V_eta second-pass step (7d),
%   did2.convert.foldGenericFiles): WRITTEN IN A CONTAINER WITH NEITHER MATLAB
%   NOR OCTAVE -- `command -v matlab octave octave-cli` returns nothing -- so
%   it has NOT been executed here, and this file is not covered by the DID
%   corpus gate either. did2.unittest.testBatchPassWiring prints, REPORT-ONLY,
%   whether this call site names every batch post-pass; that print is the only
%   thing anywhere that compares this wiring against the DID one.
%
%   THIS FILE IS NOT READ-ONLY, and an earlier session recorded that it was.
%   Corrected in DID-matlab `b9bce5b`; the gap was not someone else's.
%
%   STATUS of the 2026-08-11 edit (V_eta second-pass steps (7b) and (7c),
%   did2.convert.resolveResponseParameters and
%   did2.convert.resolveLawnPlateSubjects): WRITTEN IN A CONTAINER WITH NO
%   MATLAB AND NO OCTAVE, so NOT ONE LINE OF IT HAS BEEN EXECUTED, here or
%   anywhere. Same shape as the two edits above and found the same way, but by
%   an instrument this time rather than by accident: did2.unittest.
%   testBatchPassWiring now ASSERTS the cross-repo matrix against a checked-in
%   divergence table, and these two were the rows with no reason to be in it.
%   Both are wired in their OWN try/catch like every sibling, so a failure
%   leaves the affected documents in pass-1 form.
%
%   THE MEASUREMENT THAT PROMPTED IT, so the next reader does not have to
%   re-take it. BEFORE this edit: this file called 13 passes (10
%   ndi.migrate.internal.* + 3 did2.convert batch passes), each DID-side call
%   site called 6, and they OVERLAPPED IN 3 -- epochMint,
%   resolveSessionAnchors, resolveDatasetEntities. Ten divergent rows is
%   enough noise to hide an eleventh, which is precisely how
%   resolveDatasetEntities came to sit unwired. AFTER it: 15 here, 6 there,
%   overlapping in 5. ONE DID-side pass remains unrun here on purpose --
%   did2.convert.resolveDeferredBaths, which
%   ndi.migrate.internal.stimulusBathToBath supersedes in that file's own
%   words ("the LIVE-session counterpart of the coarse
%   did2.convert.resolveDeferredBaths.makeBathVeta", :157).
%
%   Options (name-value):
%     DryRun           (1,1 logical, default false) - report what
%                      would change without writing the V_eta
%                      database, the quarantine sidecar, or the
%                      backup directory. The result struct still
%                      carries the migrated documents in-memory and
%                      a populated references report so the caller
%                      can preview the outcome.
%     Backup           (1,1 logical, default true)  - copy the
%                      entire .ndi directory to PATH/.v1-backup
%                      before touching any files. No-op if the
%                      backup directory already exists.
%     ContinueOnError  (1,1 logical, default true)  - quarantine
%                      per-document failures and keep going. When
%                      false, the function raises after the pass
%                      if any document failed.
%     Verbose          (1,1 logical, default false) - print the
%                      end-of-run summary to stdout.
%     Validate         (1,1 logical, default true)  - validate each
%                      migrated document against its V_eta schema
%                      during conversion and again on insert into
%                      the V_eta database. Tests with no schema
%                      cache available may pass false; production
%                      callers should leave this true.
%     SchemaCache      ([] or a did2.schema.cache handle, default
%                      []) - override the shared schema cache. Used
%                      by tests; production callers should rely on
%                      ndi.schemas.init having set the active cache.
%     TargetVersion    (1,:) char, default 'did_v2') - migration
%                      target wire format, and 'did_v2' is the only value
%                      accepted; any other is an argument error,
%                      including the set's earlier name 'V_eta'
%                      (Decided by Jess Haley, 2026-11-02 [V_eta not kept
%                      as an alias]). The option is kept so a caller can
%                      name the target it means. 'did_v2' (Brainstorm J)
%                      routes split-eligible classes through the
%                      +migrators_j migrators (1 -> N) and runs a second
%                      pass using the open body set: it resolves
%                      session-context-dependent deferrals (e.g.
%                      stimulus_bath -> dose_manipulation) and promotes
%                      attributed anatomical loci to Path-S part-subjects
%                      (a part-`subject` + `term_assertion` + `part_of`
%                      relation, retargeting the co-anchored manipulation).
%                      Writes <TargetVersion>.sqlite. The 'V_epsilon' and
%                      'V_zeta' targets were removed with did-schema #88,
%                      which deleted schemas/V_alpha .. V_zeta (OPEN_WORK
%                      #128); asking for either is an argument error.
%
%   RESULT is a struct with fields:
%       path         - the input PATH (char).
%       source       - struct describing the v1 source that was
%                      read: `kind` ('sqlite', 'dumbjsondb', or
%                      'none' when the function consumed the
%                      existing V_eta.sqlite instead) and `path`
%                      (char).
%       destination  - absolute path of the V_eta.sqlite file
%                      this run wrote (or would write, when DryRun
%                      is true).
%       alreadyMigrated - logical; true when V_eta.sqlite
%                      already existed and the run did a fast
%                      idempotent pass (read it, re-validate).
%       dryRun       - logical mirror of the DryRun option.
%       backup       - struct with `enabled` (the option value),
%                      `path` (target directory), and `created`
%                      (logical, true iff this run wrote it).
%       summary      - the `summary` field returned by
%                      did2.convert.v1_to_v2 (`total`,
%                      `migrated_count`, `quarantine_count`,
%                      `by_class`).
%       quarantine   - struct array of per-doc failures (see
%                      did2.convert.v1_to_v2).
%       quarantineFile - absolute path to the on-disk quarantine
%                      sidecar, '' when nothing was written.
%       references   - report from did2.validate.references over
%                      the migrated documents. With a SessionContext, an
%                      edge to one of its sessions is counted as
%                      context_resolved, not as an orphan.
%       sessionContext - documents: how many SessionContext documents were
%                      given (0 included); session_ids: the ids of those
%                      sessions that are not in this dataset (from
%                      did2.convert.v1_to_v2's result.session_context).
%       secondPass   - (V_eta) one report per second-pass step, including
%                      softwareDedupAfterPassOne / softwareDedup (the two
%                      software merges) and dimensionTerms (the census of
%                      dimensions written whose term has no node).
%       probeTypes   - the linked devices whose v1 type has no row in
%                      probetype2object.json, which getelements leaves
%                      out with a warning, counted after the write over
%                      the sessions the epoch-table index opens
%                      (ndi.vintage.probeTypeCensus; Jess Haley,
%                      2026-11-30, [devices with no probetype row are
%                      counted]): sessions_examined, elements_examined,
%                      devices_examined first, then devices_no_probetype
%                      and `types` (type, count). NaN counts: not
%                      measured (nothing was written).
%
%   SessionContext (cell, default {}): v1 `session` documents (JSON text or
%   structs) of sessions NOT in this dataset, for a run over part of a corpus
%   cut by whole sessions (the Soph end-to-end shards, VH-Lab/NDI-matlab#1442;
%   DID-matlab tools/shard_corpus.py, SESSION CONTEXT). They go to pass 1's
%   did2.convert.v1_to_v2 as its 'SessionContext': their references are
%   indexed, so a session_in_a_dataset naming one is migrated as in a run that
%   holds it; nothing is migrated or counted from them. The ids of those
%   sessions are then handed to did2.convert.resolveDatasetEntities and
%   did2.validate.references as 'ContextIds', so an edge to one is kept and
%   counted as resolved in another shard, never as an orphan. Empty (the
%   default, every real dataset): nothing is passed, exactly as before.
%
%   SoftwareDedupAfterPassOne (V_eta; default true): merge the duplicate
%   software / operating-system / interpreter entities right after pass 1
%   as well as at the end (Decided by Jess Haley, 2026-10-22 [software dedup
%   after pass one], did-schema V_eta_go_forward_class_audit.md), so every
%   later step carries the deduplicated set. False runs the end-of-run merge
%   alone; it exists so a test can show the final document set is the same
%   either way (TestSoftwareDedupAfterPassOne).
%
%   Idempotency:
%       Re-running on a dataset that already has a V_eta.sqlite
%       under .ndi is a fast no-op modulo validation: the function
%       loads every document from the existing V_eta.sqlite,
%       re-runs did2.convert.v1_to_v2 (which short-circuits bodies
%       already at V_eta), and re-validates references. Nothing is
%       written when DryRun is true OR the file is
%       byte-equivalent to what would have been produced. To force
%       a full re-migration, delete PATH/.ndi/V_eta.sqlite first.
%
%   Errors:
%       NDI:migrate:badPath         - PATH is not a directory.
%       NDI:migrate:noNdiDir        - PATH/.ndi is missing; not
%                                     an NDI session/dataset root.
%       NDI:migrate:noV1Source      - .ndi exists but contains no
%                                     recognised v1 store and no
%                                     V_eta.sqlite.
%       NDI:migrate:locked          - another migration is in
%                                     flight (or left a stale lock).
%       NDI:migrate:hadQuarantine   - ContinueOnError=false and at
%                                     least one document failed.
%
%   See also: did2.convert.v1_to_v2, did2.convert.fromV1Database,
%             did2.validate.references, did2.database.sqlitedb.

    arguments
        path (1,:) char
        options.DryRun (1,1) logical = false
        options.Backup (1,1) logical = true
        options.ContinueOnError (1,1) logical = true
        options.Verbose (1,1) logical = false
        options.Validate (1,1) logical = true
        options.SchemaCache = []
        options.TargetVersion (1,:) char {mustBeMember(options.TargetVersion, {'did_v2'})} = 'did_v2'
        options.SoftwareDedupAfterPassOne (1,1) logical = true
        options.SessionContext cell = {}
    end

    % [schema set renamed did_v2] (Jess Haley, 2026-10-25), [V2 database file
    % renamed] (Jess Haley, 2026-11-01) and [V_eta not kept as an alias]
    % (Jess Haley, 2026-11-02): the set is 'did_v2', the only name accepted
    % above; the earlier name 'V_eta' is an argument error, so nothing here
    % turns one name into the other.

    if ~isfolder(path)
        error('NDI:migrate:badPath', ...
            'Path "%s" is not a directory.', path);
    end

    ndiDir = fullfile(path, '.ndi');
    if ~isfolder(ndiDir)
        error('NDI:migrate:noNdiDir', ...
            ['"%s" has no .ndi directory; not an NDI ' ...
             'session/dataset root.'], path);
    end

    % STEP MARKS (instrumentation only; nothing below depends on them). After
    % each top-level step one "[migrate step]" line gives the step's wall
    % time, the time since this function started, the process RSS (Linux
    % only: VmRSS / VmHWM from /proc/self/status) and the current document
    % count. The Soph runner was lost inside this function with nothing
    % printed for the span (NDI-matlab Soph runs 39667921479 .. 39731147165);
    % these lines say which step it reached and how much memory it held.
    tStart = tic;
    tStep = tStart;

    lockFile = fullfile(ndiDir, '.migrate.lock');
    lockHandle = acquireLock(lockFile);
    lockCleanup = onCleanup(@() releaseLock(lockHandle));

    % A document whose v1 source states no creation time carries the time the
    % migration ran ([no invented values], Jess Haley, 2026-10-25): one time
    % for the whole pipeline, pinned here so every DID pass and NDI's second
    % pass write the same one, and released when this returns.
    if isempty(did2.convert.migrationTime('get'))
        did2.convert.migrationTime('pin');
        unpinMigrationTime = onCleanup(@() did2.convert.migrationTime('unpin'));
    end

    % did_v2.sqlite, or an existing V_eta.sqlite written before
    % [V2 database file renamed] (NDI still opens it, and a re-run continues it)
    dstPath = ndi.database.implementations.database.did2sqlite.FILEIN(ndiDir);
    quarantineFile = fullfile(ndiDir, 'migrate_quarantine.json');
    backupDir = fullfile(path, '.v1-backup');

    alreadyMigrated = isfile(dstPath);
    backupCreated = false;
    % THE RUN'S MIGRATION REPORT (Decided by Jess Haley, 2026-11-01, did-schema
    % did_v2_go_forward_class_audit.md [migration record], [gap accepted when
    % the report lists it], [migration record writer]): one report for the
    % whole run, which every did2.convert call below adds to; a document may
    % lack a required field only when it lists the gap. A database already
    % migrated is re-checked against the report its migration record holds.
    did2.convert.migrationReport('begin');
    % the stimulus pass builds each distinct method parameter list once
    % (ndi.migrate.internal.recipeParameterList); this run reuses no list an
    % earlier run built, and leaves none behind
    ndi.migrate.internal.recipeParameterList('-clear');
    recipeMemoGuard = onCleanup(@() ndi.migrate.internal.recipeParameterList('-clear')); %#ok<NASGU>
    % Where membership is stated (ndi.v2.sessionIsStated) a v2 body carries no
    % session id; the second pass still groups by session, so this run keeps
    % each body's session from its v1 source (ndi.migrate.internal.bodySessions,
    % read by ndi.migrate.internal.sessionOf). Nothing is recorded otherwise.
    % DID-matlab's own ledger of those sessions (did2.convert.sessionLedger,
    % read by sessionOf after this run's map) starts empty for this run, so
    % an earlier run in the same process is never read; only the outermost
    % run clears it, and only where membership is stated (elsewhere it
    % stays empty).
    if ~ndi.migrate.internal.bodySessions('active') && ndi.v2.sessionIsStated() ...
            && ~isempty(which('did2.convert.sessionLedger'))
        did2.convert.sessionLedger('clear');
    end
    ndi.migrate.internal.bodySessions('begin');
    bodySessionsGuard = onCleanup(@() ndi.migrate.internal.bodySessions('end')); %#ok<NASGU>
    % while this call runs, NDI's readers may read the carried fields from
    % the run's report before the record is written; after it returns, only
    % from the stored record (ndi.vintage.carriedSubjects 'running')
    carriedRunGuard = ndi.vintage.carriedSubjects('running'); %#ok<NASGU>
    if alreadyMigrated
        [bodies, srcInfo] = readBodiesFromTarget(dstPath);
    else
        [srcKind, srcPath] = detectV1Source(ndiDir);
        srcInfo = struct('kind', srcKind, 'path', srcPath);
        if strcmp(srcKind, 'sqlite')
            bodies = did2.convert.readers.sqliteV1(srcPath);
        elseif strcmp(srcKind, 'dumbjsondb')
            bodies = did2.convert.readers.dumbJsonV1(srcPath);
        else
            error('NDI:migrate:noV1Source', ...
                ['No recognised v1 database (did-sqlite.sqlite or ' ...
                 'Object_id_*_v*.json) and no %s found ' ...
                 'under "%s".'], ndi.database.implementations.database.did2sqlite.DEFAULTFILENAME(), ndiDir);
        end
        if options.Backup && ~options.DryRun && ~isfolder(backupDir)
            copyBackup(ndiDir, backupDir);
            backupCreated = true;
        end
    end
    tStep = migrateStepMark(sprintf('read v1 bodies (%d)', numel(bodies)), ...
        tStart, tStep, []);

    % The converter args. The target is always named, never left to
    % did2.convert.v1_to_v2's default.
    v2args = {'Validate', options.Validate, ...
        'SchemaCache', options.SchemaCache, ...
        'Verbose', false, ...
        'TargetVersion', options.TargetVersion};
    % A migrator that must read a file a v1 document attaches (first:
    % gene_list_mapping's mapping.tsv, Jess Haley 2026-11-01 [key covariate
    % index], [mapping rows counted, indices 0-based]) reads it from this
    % session's file store, where v1 ingested it (did2.convert.v1Files). Pass
    % 1, and did2.convert.epochMint's re-run of the spikewaves pass 1
    % deferred (it is handed the same reader below).
    passOneArgs = [v2args, {'V1FileReader', ndi.migrate.internal.v1FileReader(ndiDir)}];
    % A run over part of a corpus (SessionContext above): the other parts'
    % v1 sessions, for their references only. Passed only when given, so a
    % whole-dataset run calls v1_to_v2 exactly as before.
    if ~isempty(options.SessionContext)
        passOneArgs = [passOneArgs, {'SessionContext', options.SessionContext}];
    end
    % Migrated recordings link their epoch files as data bodies (Jess Haley,
    % 2026-10-21, did-schema V_eta_recording_observation_plan.md): one
    % observation per element per epoch, its epoch files as opaque_bodies by
    % location. did2.convert.resolveEpochProbemap builds them from the cached
    % `epochfiles_ingested` documents; a session never ingested has none, so
    % the file navigators supply the same facts as TRANSIENT bodies (converted
    % with the rest so epochMint mints their epochs, removed after the
    % probemap pass). See ndi.migrate.internal.navigatorEpochFiles.
    navigatorEpochReport = [];
    convertInput = bodies;
    if strcmp(options.TargetVersion, 'did_v2') && ~alreadyMigrated
        try
            [navBodies, navigatorEpochReport] = ...
                ndi.migrate.internal.navigatorEpochFiles(path, bodies);
            convertInput = [bodies(:)', navBodies];
        catch ME
            warning('NDI:migrate:navigatorEpochFilesFailed', ...
                ['Reading the file navigators failed (%s); epochs with no ' ...
                 'epochfiles cache get no recording observation.'], ME.message);
        end
    end
    tStep = migrateStepMark(sprintf('navigatorEpochFiles (%d input bodies)', ...
        numel(convertInput)), tStart, tStep, []);
    convertResult = did2.convert.v1_to_v2(convertInput, passOneArgs{:});
    tStep = migrateStepMark('pass 1 v1_to_v2', tStart, tStep, convertResult);
    % THE SESSION CONTEXT's session ids (sessions another shard holds; empty
    % for a whole dataset), read here before any later step rebuilds
    % convertResult, for resolveDatasetEntities and the reference sweep.
    contextSessionIds = {};
    if ~isempty(options.SessionContext) && isfield(convertResult, 'session_context') ...
            && isstruct(convertResult.session_context) ...
            && isfield(convertResult.session_context, 'session_ids')
        contextSessionIds = reshape(cellstr(string(convertResult.session_context.session_ids)), 1, []);
    end
    if ~isempty(options.SessionContext)
        fprintf(['[migrate step]   session context: %d v1 session document(s) of ' ...
            'other shards given; %d of their session id(s) are not in this batch\n'], ...
            numel(options.SessionContext), numel(contextSessionIds));
    end
    % Pass 1's record of the v1 documents no migrator changed, kept here
    % before any later step can touch convertResult (see the final v1 stamp
    % below, [passthrough stays v1: how]).
    passOneRecord = [];
    if isfield(convertResult, 'passthrough')
        passOneRecord = convertResult.passthrough;
    end
    % and what each source became (its pass-1 output ids), for the final
    % sweep of [dependents of a carried document carry] below
    passOneSourceOutputs = struct('input_index', {}, 'id', {}, 'output_ids', {});
    if isfield(convertResult, 'source_outputs') && isstruct(convertResult.source_outputs)
        passOneSourceOutputs = convertResult.source_outputs;
    end
    % each pass-1 output's session: its v1 source's base.session_id (stated only)
    ndi.migrate.internal.bodySessions('recordSources', convertInput, passOneSourceOutputs);
    printMigrationNoteCounts(convertResult);

    % --- the second pass is a batch pass of this migration --------------------
    % Every step below works on pass 1's batch, and many fold a sub-batch
    % through did2.convert.v1_to_v2 (the stimulus presentations, the deferred
    % baths, the ensembles, ...). A v1_to_v2 call made outside a batch pass
    % RESETS DID-matlab's process-wide index of the batch's v1 rigs
    % (did2.convert.rigFileKinds: daqsystems, navigators, readers, sync rules)
    % to its own sub-batch; inside one (did2.convert.sessionLedger 'pass') it
    % adds the sub-batch instead ("the rig of a re-migrated document (a
    % syncrule_mapping epochMint folds ...) is named by documents of the
    % whole batch", v1_to_v2). Without this, B's stimulus pass (its 1,242
    % presentations decomposed once they had a clock, [stimulator clock from
    % the ingested epoch table]) emptied the index before epochMint, so no
    % syncrule_mapping found the "temporally aligned with" relation of its
    % two rigs and all 2,484 stayed v1, each naming a syncgraph
    % resolveClockAlignment removes (2,484 orphans; VH-Lab/NDI-matlab V_eta
    % B run 50446893155). The guard lives until this function returns.
    secondPassLedger = []; %#ok<NASGU>
    if ~isempty(which('did2.convert.sessionLedger'))
        secondPassLedger = did2.convert.sessionLedger('pass'); %#ok<NASGU>
    end

    % --- software dedup, right after pass 1 ----------------------------------
    % Decided by Jess Haley, 2026-10-22 [software dedup after pass one]
    % (did-schema V_eta_go_forward_class_audit.md): pass 1 mints one software /
    % operating-system / interpreter entity per consuming document (Soph: 665k
    % documents before the end-of-run merge, 224k after; 14.4 GB RSS plus 5 GB
    % swap on a 16 GB runner), so every second-pass step used to carry and
    % copy the duplicates. They are merged HERE, and the end-of-run merge (6)
    % still runs, for the software entities later steps mint (the clock
    % alignment rule class, bodies the deferral pass re-folds). The merge is
    % idempotent on a merged set; TestSoftwareDedupAfterPassOne shows the final
    % document set is the same with and without this step.
    softwareDedupEarlyReport = [];
    if strcmp(options.TargetVersion, 'did_v2') && options.SoftwareDedupAfterPassOne
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   The duplicate software entities pass 1 minted are merged; the edges
        %   that named a merged one are retargeted.
        %   BATCH-PASS-READS: entity(software minted by pass 1)
        %   BATCH-PASS-ADDS: NONE -- it merges; nothing is minted
        %   BATCH-PASS-CHANGES: entity(software minted by pass 1)
        %   BATCH-PASS-REMOVES: NONE -- a merged duplicate's edges are
        %       retargeted (CHANGES); the end-of-run merge takes the software
        %       later steps mint
        try
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, softwareDedupEarlyReport] = ...
                resolveSoftwareDedup(convertResult);
        catch ME
            warning('NDI:migrate:softwareDedupFailed', ...
                ['Software dedup after pass 1 failed (%s); the end-of-run ' ...
                 'merge still runs.'], ME.message);
        end
        tStep = migrateStepMark('resolveSoftwareDedup(after pass 1)', ...
            tStart, tStep, convertResult);
    end

    % --- second pass: context-dependent (session-aware) deferrals ----------
    % Some V_eta classes cannot be migrated from a single document alone
    % (e.g. stimulus_bath -> dose_manipulation needs the stimulator element's subject and
    % epoch). The per-document converter defers those with reason
    % did2:convert:needsSessionContext; resolve them here, where the whole
    % body set (the session/element graph) is in hand, then fold the
    % assembled bodies back through v1_to_v2 (which short-circuits them as
    % already-target) so they are padded/validated on the same footing.
    %
    % Sub-passes that are INSTRUMENTS as well as builders return a report and
    % it is carried onto RESULT.secondPass, denominator included, whether or
    % not they changed anything -- a count with no denominator is not evidence.
    % Empty means "did not run" (a non-V_eta target, or the sub-pass threw).
    ensembleReport = [];
    % [pipeline defects are not carries] (Jess Haley, 2026-10-26, did-schema
    % V_eta_go_forward_class_audit.md): a second-pass step that throws is a
    % DEFECT, reported in RESULT.secondPassErrors apart from the carries
    stepErrors = struct('step', {}, 'message', {});
    bathAnchors = [];   % resolveDeferred -> resolveEpochAnchorFold (did-schema #88)
    deferredReport = [];   % resolveDeferred's carries ([Dab bath units are Dabrowska's])
    % resolveStimulusPresentations -> resolveEpochAnchorFold ([presentation
    % anchored to its epoch], Jess Haley, 2026-10-27)
    presentationAnchors = [];
    % resolveStimulusPresentations -> resolveStimulatorEvents ([presentation
    % setup and events placed], Jess Haley, 2026-12-11)
    stimulusEventPlans = emptyStimulusEventPlans();
    stimulatorEventsReport = [];
    strainReport = [];
    subjectStrainReport = [];
    openmindsCitationsReport = [];
    datasetEntitiesReport = [];
    epochMintReport = [];
    epochAnchorReport = [];
    recordingAttributionReport = [];
    epochProbemapReport = [];
    observesRetirementReport = [];   % [no observes relation in v2]: the element subjects
    responseParametersReport = [];
    genericFileFoldReport = [];
    validIntervalReport = [];
    clockAlignmentReport = [];
    calculationTimeReport = [];   % [] = not measured (the pass did not report)
    softwareDedupReport = [];
    dimensionTermReport = [];   % [] = not measured
    ontologyRowReport = [];
    ontologyLabelReport = [];
    hartleyFrameReport = [];
    stimulusSequenceReport = [];
    regionPartReport = [];
    regionSitesReport = [];
    regionLocatedReport = [];
    epochSeriesBodiesReport = [];
    ingestedArchiveReport = [];
    if strcmp(options.TargetVersion, 'did_v2')
        % V_eta's second pass has the kinds of work enumerated below, all
        % needing the whole migrated body set (the corpus-wide session/element
        % graph).
        %
        % (This line used to say "eight kinds of work" while the list beneath
        % it had thirteen entries -- a hand-kept count sitting beside the thing
        % it counts, drifting one further every time an entry was added, and
        % always in the direction of less work than is really here. The count
        % is DELETED rather than corrected: the list is its own denominator.
        % did2.unittest.testBatchPassWiring is the instrument that now compares
        % this file's CALLS against the DID-side call sites.)
        %   (1) DEFERRALS: some J migrators still defer a document that needs
        %       session context -- stimulus_bath (-> dose_manipulation, D8
        %       retired the bath family). Resolve them the same way the older
        %       targets do (assembleDeferred), just at TargetVersion V_eta.
        %   (1b) ONTOLOGY TABLE ROWS ARE COUNTED, NOT RESOLVED: Decided by
        %       Jess Haley, 2026-10-30 [table rows carried as v1] (did-schema
        %       V_eta_go_forward_class_audit.md): the generic migration
        %       carries every v1 `ontologyTableRow` whole as v1; it resolves
        %       no subject and fans out no statements, because a row does not
        %       state which entity each column is about. Pass 1 carries every
        %       row (carry-026). This step only counts the rows and how many
        %       the migrated set still holds as a table row. See
        %       ndi.migrate.internal.ontologyRowsCarried.
        %   (1c) ONTOLOGY LABEL SUBJECTS: an `ontologyLabel` names the document
        %       it labels (`document_id`), never a subject, so pass 1 passes it
        %       through (~7,007 documents in JH). Here the referent is followed
        %       one hop -- imageStack -> image_observation -> subject_id -- and
        %       the label becomes a `term_observation` about that subject with
        %       `derived_from_1` still naming the labelled statement, id
        %       PRESERVED. The E. coli half of the JH corpus has no subject to
        %       inherit (doImport.m:789,811,827 set `document_id` only); those
        %       are COUNTED and left passing through, pending a team call.
        %       See ndi.migrate.internal.ontologyLabelSubjects.
        %   (1b) REGION PARTS: did2.convert.resolveRegionParts, the same
        %       function the DID-side call sites run, after the deferrals (a
        %       bath writes its site's part or side) and before (2). DID-matlab's
        %       pass 1 writes a body site's region part in its final shape with
        %       ids computed from (subject, region, side); this merges the
        %       copies several source documents write to the earliest source's
        %       ([duplicate parts merged in DID], [region part ids computed],
        %       Jess Haley, 2026-11-17 / 2026-11-19, did-schema
        %       did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab #488); a
        %       side another document gives is attached to no part ([side said
        %       about its region], 2026-11-25), so it stays the site
        %       observation (2) reads.
        %   (2) PATH-S: an attributed anatomical locus is promoted to a
        %       part-subject. Run AFTER the deferrals so a manipulation the
        %       deferral emits can be a Path-S retarget candidate. A part it
        %       mints takes the ids did2.convert.regionPartIds computes for
        %       (parent, region, side), the ids pass 1 gives the same part.
        %   (3) ENSEMBLE MEMBERSHIP: each `ensemble` map document becomes
        %       `member_of` edges (neuron-subject -> ensemble group-subject,
        %       EPOCH-SCOPED, carrying column order in `order`) plus
        %       `derived_from` provenance for the combined-binary cache.
        %       Adds only; drops nothing (the verify-before-delete gate has not
        %       run). See ndi.migrate.internal.ensembleMembership.
        %
        %       ORDER: MOVED to after (7)/epochMint, FOR A REAL REASON, and it
        %       is the same reason (7e) states. The signed model requires the
        %       edges to be epoch-scoped -- the recorded neuron set changes
        %       epoch to epoch, so an unscoped roster flattens a per-epoch
        %       fact -- and the `epoch` documents those edges point at exist
        %       only after epochMint. Run before it, this pass could emit
        %       nothing but unscoped edges, which is what it did.
        %
        %       AN EPOCH THAT DOES NOT RESOLVE still gets its edge, UNSCOPED,
        %       counted in its own field. Membership is preserved; only the
        %       per-epoch fact is missing, and it is never missing silently.
        %   (4) STRAIN ASSEMBLY: the unattached `openminds` Strain documents
        %       become `strain` entities (ids preserved), consuming their
        %       Species / GeneticStrainType fragments. See
        %       ndi.migrate.internal.strainAssembly.
        %   (4a) OPENMINDS CITATION GRAPH (TEAM DECISION 2026-08-11, "Do B"):
        %       the OTHER thing that lands in the bare `openminds` class. Where
        %       (4) assembles the Haley strain family, this assembles the
        %       dataset CITATION graph the metadata app writes -- Dataset ->
        %       DatasetVersion -> Person / Affiliation / Organization / ORCID /
        %       ContactInformation / Funding / Contribution / DOI /
        %       WebResource / License -- into the same six entity classes
        %       `metadata_editor` emits, ids preserved wherever the model
        %       allows. Lives DID-side (did2.convert.resolveOpenmindsCitations)
        %       beside its siblings, so the corpus discovery harness runs the
        %       same code this does.
        %
        %       IT IS ADDITIVE, NOT A REPLACEMENT. The graph holds only a DOI
        %       for a related publication -- no title, no PMID, no PMCID;
        %       ndi.database.metadata_app.fun.resolveRelatedPublication
        %       recovers those over the NETWORK -- while the editor blob
        %       carries all four. Neither store dominates and 0 of 6 corpora
        %       carry both, so the `metadata_editor` route stays exactly as it
        %       is and this pass fabricates nothing to close the gap.
        %
        %       ORDER: after (4) and BEFORE (4b), which is the order all three
        %       DID call sites use. Before (4b) is load-bearing: that pass
        %       keeps the RICHEST `dataset` entity per id, and the entity
        %       minted here is keyed on the same dataset id as the
        %       `dataset_remote` stubs, so it must exist when the ranking runs.
        %       It commutes with (4): a citation component is disjoint from a
        %       strain component (this pass touches only components holding a
        %       DatasetVersion, and withholds any that plans a subject-side
        %       openMINDS type), and consumption is all-or-none per connected
        %       component so neither pass can strand the other's edges.
        %   (4b) DATASET ENTITY LAYER: dedup the `dataset` entities and prune
        %       the unresolvable `session -part_of-> dataset` edges. FOUR
        %       dataset-level v1 sources (metadata_editor / dataset_remote /
        %       session_in_a_dataset / dataset_session_info) each mint a
        %       `dataset` entity keyed on the SAME dataset id, so a dataset with
        %       several of them ends up with several entities sharing ONE
        %       base.id; and the membership edge is emitted best-effort, so a
        %       LINKED member session (documents in a separate database, not
        %       this batch) leaves the edge's child dangling. Keep the richest
        %       entity per id, drop the dangling edges. Lives DID-side
        %       (did2.convert.resolveDatasetEntities) beside epochMint, so the
        %       corpus discovery harness runs the same code this does.
        %
        %       WHY IT IS ONLY BEING WIRED NOW, stated plainly: it was NEVER
        %       wired here. All three DID-side call sites have run it since it
        %       was written; this file has not, so the corpus gate and this
        %       production path were structurally different pipelines and every
        %       green run was green on work production skipped. The absence was
        %       flagged by did2.unittest.testBatchPassWiring, which prints the
        %       four-pass x four-site matrix, and its own header refused to call
        %       the absence a finding ("THAT IS AN ABSENCE, NOT A FINDING").
        %       So it was CHECKED, not assumed: the whole +migrate tree (16 .m
        %       files) never names the `dataset` or `session` class, in any
        %       spelling; `migrated_session_membership` -- the base.name
        %       sentinel the prune keys on (jEntityRelation.m:3, written by
        %       jMembershipBodies.m:15-16) -- has ZERO occurrences in NDI-matlab
        %       in ANY file type, on this branch and on origin/main; and the
        %       only NDI-side code that touches session_in_a_dataset /
        %       dataset_session_info (ndi.dataset.repairDatasetSessionInfo,
        %       ndi.dataset.dir, +cloud/+sync) operates on LIVE did_v1
        %       documents in a live session object and does something else
        %       entirely -- it breaks a nested aggregate into per-session
        %       documents. It does not, and cannot, dedup a V_eta `dataset`
        %       entity: that class does not exist in did_v1. So there is no
        %       equivalent under another name, and this is NOT the deliberate
        %       omission that did2.convert.resolveDeferredBaths is (that one is
        %       superseded by a precise replacement which says so in its own
        %       words -- ndi.migrate.internal.stimulusBathToBath, the comment
        %       beginning "This is the LIVE-session counterpart of the coarse
        %       did2.convert.resolveDeferredBaths.makeBathVeta").
        %
        %       ORDER: after (4), before (5). NO DEPENDENCY FORCES IT, and that
        %       is said rather than dressed up. It must land between the
        %       deferrals and (5) to keep the relative order the three DID call
        %       sites use, and within that gap the position is a judgement:
        %       the prune decides an edge's fate from an index of the ids
        %       PRESENT, so it should see the most complete document set it can,
        %       and every sub-pass here that ADDS documents runs before this
        %       point. Nothing today makes that load-bearing -- no sub-pass in
        %       this block mints or removes a `session` or a `dataset` document
        %       (the classes they mint are bath, dose, dose_manipulation,
        %       pharmacological_manipulation, time_reference,
        %       epoch_bounded_reference, subject_manipulation, visual_grating,
        %       timed_sequence_manipulation (this read
        %       `visual_grating_manipulation` until 2026-08-17, when the
        %       presentation pass was repointed at the decomposition; the
        %       claim the paragraph makes is unaffected either way),
        %       sampled_body, data_body, term,
        %       term_observation, subject_observation, strain,
        %       directed_relation, entity, epoch, relative_reference), and
        %       (5) indexes `session` documents by an exact class-name match
        %       (epochMint.m:282) so a duplicate
        %       `dataset` entity cannot pollute that index whichever way round
        %       they run. Dropping a duplicate cannot dangle an inbound edge
        %       either, because the duplicates SHARE the surviving id.
        %       See ndi.migrate.internal -- deliberately NOT there: the pass is
        %       DID-side so the gate and production run the same code.
        %   (4c) SUBJECT-ATTACHED STRAIN ASSEMBLY (#78): the OTHER half of the
        %       strain family, and the half with the volume in it. Where (4)
        %       assembles the handful of UNATTACHED `openminds` Strain
        %       documents, this one handles `openminds_subject` -- the Strain
        %       objects the four SubjectInformationCreators build per table
        %       row. Pass 1 migrates each 1->1 into a `term_assertion` and
        %       drops the `openminds_#` links
        %       (openminds_subject.m:52 `body.depends_on =
        %       jCarrySubject(preBody, {'subject_id'})`, an ASSIGNMENT), so
        %       after pass 1 the pedigree, the genetic strain type and the
        %       species child are unreachable from the migrated set. This pass
        %       mints one DEDUPLICATED `strain` entity per distinct strain,
        %       puts `strain_id` back on the assertion, wires
        %       `background_strain_#`, moves the `genetic strain type`
        %       assertion onto the strain and drops the duplicate `species`
        %       assertion the Strain's own Species child produces -- the four
        %       "Migration consequences" of the signed model
        %       (V_eta_openminds_family_record.md Part 6, TEAM-SIGN-OFF jess
        %       2026-08-05).
        %       See ndi.migrate.internal.subjectStrainAssembly.
        %
        %       IDS ARE NOT PRESERVED HERE and that is FORCED, not chosen --
        %       the assertion already carries the source id (pass 1 keeps
        %       `base` verbatim), and dedup collapses hundreds of documents to
        %       one entity so at most one id could survive anyway. Safe here
        %       and NOT safe for (4): the only place a strain document's id is
        %       captured into ordinary data is `bacteriaStrain`
        %       (haley/doImport.m:164,734), and the `strainDoc` there is the
        %       return of the BARE call at :87/:706 -- (4)'s documents, not
        %       these. Checked before it was written, not assumed.
        %
        %       ORDER: after (4b), before (5). NO DEPENDENCY FORCES IT and that
        %       is said rather than dressed up. It commutes with (4), (4a) and
        %       (4b): (4) reads only the bare `openminds` class and this one
        %       only ever touches a v1 body whose MIGRATED counterpart is a
        %       `term_assertion`, so neither can see the other's documents;
        %       (4a) touches the citation graph, (4b) the `dataset` layer, and
        %       neither reads or writes a `term_assertion` or a `strain`. It
        %       is placed after (4b) rather than beside (4) so the relative
        %       order of the two DID-side passes -- which is pinned to the
        %       three DID call sites -- is not disturbed by an NDI-only
        %       insertion.
        %
        %       IT NEEDS THE did_v1 BODIES, which is what makes it NDI-side
        %       (the same contract fact as imagedEntitySubjects: every DID-side
        %       pass is f(result,
        %       options) and `result` never carries the bodies).
        %   (5) EPOCH MINT (#60): one `epoch` entity per distinct
        %       (base.session_id, epoch-id string). The KEY IS THE PAIR --
        %       an `epochid.epochid` string is reused across sessions (142 of
        %       corpus B's 149 distinct ids), so keying on the string alone
        %       would fuse epochs from different sessions. Lives DID-side
        %       (did2.convert.epochMint) beside resolveDatasetEntities, so the
        %       corpus discovery harness runs the same code this does.
        %   (5b) EPOCH ANCHOR FOLD: the documents a bath (step (1)) or a
        %       stimulus presentation anchored to the session's one shared time
        %       are re-pointed, ids PRESERVED, at the time of the `epoch`
        %       document step (5) just created for the SAME (session, epoch-id
        %       string) PAIR, on v1's epoch clock ([a bath on an epoch names
        %       the epoch's time on its clock], Jess Haley, 2026-12-02). The
        %       fold of the retired `epoch_bounded_reference` and
        %       `relative_time_reference` it once did is gone
        %       (Waltham-Data-Science/did-schema#569).
        %
        %       ORDER: immediately after (5), and here the dependency IS real
        %       rather than a judgement -- it consumes
        %       `convertResult.epoch_mint.epoch_index`, which does not exist
        %       until (5) has run. It reads that index rather than re-deriving
        %       the mapping: the key is the PAIR (an `epochid.epochid` string is
        %       reused across sessions), and a second implementation of a key
        %       whose failure mode is a silent merge is not worth having.
        %       Lives NDI-side because the anchors it reads are handed over by
        %       NDI-side assemblers; the DID gate has nothing to re-point.
        %       See ndi.migrate.internal.epochAnchorFold.
        %   (7b) RESPONSE PARAMETER FOLD (#61, second half): inline the five
        %       stimulus-response run knobs from
        %       `stimulus_response_scalar_parameters_basic` onto the leaf and
        %       REMOVE the edge, because subject_interaction.json says a
        %       statement carries the inline `method_parameters` field OR the
        %       edge, NEVER BOTH (team, 2026-08-09). Deletes nothing: the
        %       parameters documents stay put and the pass instead MEASURES
        %       what the verify-before-delete gate needs
        %       (`parameters_documents_unreferenced_after`). Lives DID-side
        %       (did2.convert.resolveResponseParameters) beside epochMint
        %       and resolveDatasetEntities, so the corpus
        %       discovery harness runs the same code this does.
        %   (7c) LAWN / PLATE SUBJECTS and (7c2) IMAGED-ENTITY SUBJECTS are
        %       GONE from the generic stage: Decided by Jess Haley, 2026-10-26
        %       [Haley logic leaves the generic migration], [dataset-specific
        %       logic leaves the generic migration] and [dataset audit batch 1
        %       and 2] (5) (did-schema V_eta_go_forward_class_audit.md). The
        %       Haley dataset's v2 shape comes from its v2 re-import; what the
        %       generic stage cannot place is carried as v1.
        %  (7d) GENERIC FILE FOLD (team decision, 2026-08-11): a did_v1
        %       `generic_file` becomes a `term_observation` (base.id
        %       PRESERVED) whose `variable` is the SIBLING ontologyLabel's
        %       `ontologyNode`, plus an `opaque_body` carrying the filename,
        %       the format CURIE, the MD5 in `content_hash` and the attached
        %       bytes' manifest. Pass 1 cannot do it and the reason is not
        %       incidental: the `variable` lives in a DIFFERENT DOCUMENT, and
        %       `subject_statement.variable` is mustBeNonEmpty, so a
        %       single-document migrator could only emit a document that
        %       quarantines. Lives DID-side (did2.convert.foldGenericFiles)
        %       beside its four siblings, so the corpus discovery harness runs
        %       the same code this does.
        %
        %       WHY IT IS SAFE TO RUN IN PRODUCTION WHERE NO CORPUS EXERCISES
        %       IT: all six gate corpora hold ZERO `generic_file` documents
        %       (run 31327383671), so this path is UNTESTED ON REAL DATA and
        %       the fixture corpus is the only thing that runs it. The pass is
        %       built to refuse rather than guess -- no label, two labels, an
        %       empty node, no document_id, or a referent absent from the
        %       batch each leave the document exactly as pass 1 produced it --
        %       and the catch below downgrades any throw to that same state.
        %
        %       ORDER: after (7c) and before (6), the same relative order the
        %       three DID call sites use. It commutes with everything above:
        %       it reads only `generic_file` and `ontologyLabel` documents,
        %       which no other sub-pass in this block writes, and it removes
        %       nothing any of them points at (the statement keeps the source
        %       id). (6) still runs LAST; this pass mints no `software`.
        %  (7e) VALID INTERVAL DECOMPOSE (team decision, 2026-08-11): a
        %       did_v1 `valid_interval` document holds an ARRAY of intervals,
        %       each with a start, an end and two independent time anchors.
        %       Each interval becomes ONE `validity_observation` -- a BOOLEAN
        %       statement about the element-subject named by `element_id`
        %       (elements are promoted to subjects with ids PRESERVED) --
        %       plus the `relative_reference` it is anchored to (start = t0,
        %       duration = t1 - t0). Pass 1 cannot do it: the anchor names an
        %       epoch by STRING, `relative_reference.relative_to` is REQUIRED
        %       and points at the epoch DOCUMENT, and those ids exist only
        %       after (7). Lives DID-side
        %       (did2.convert.resolveValidIntervals) beside its five siblings.
        %
        %       ORDER: after (7) FOR A REAL REASON, not for symmetry. It reads
        %       the `epoch` documents epochMint appends; run before them it
        %       refuses every interval and changes nothing.
        %
        %       IT ADDS AND NEVER REMOVES, so it cannot lose anything it
        %       misreads: the `valid_interval` document stays, validating
        %       against its own tombstone. `sources_fully_decomposed` measures
        %       the deletion gate rather than pre-empting it.
        %
        %       WHY IT IS SAFE WHERE NO CORPUS EXERCISES IT: all six gate
        %       corpora hold ZERO `valid_interval` documents (run
        %       31327383671), so this path is UNTESTED ON REAL DATA. AND THAT
        %       ZERO IS ALSO THE POINT OF THE DESIGN -- `ndi.app.markgarbage`
        %       is OPT-IN, so no document means the whole epoch is good data,
        %       and a dataset without markgarbage must migrate to ZERO
        %       validity statements rather than to "every epoch unknown".
        %       Nothing is minted for an element with no source document.
        %  (7f) THE OPEN SUB-QUESTION (7e) DELIBERATELY DOES NOT ANSWER:
        %       `loadvalidinterval` inherits a derived element's validity from
        %       its `underlying_element` (markgarbage.m:146-155), a QUERY-TIME
        %       rule. Whether V_eta re-derives that through `derived_from` or
        %       MATERIALISES copies is a TEAM call. (7e) forecloses neither --
        %       it writes the statement against the element the source named,
        %       leaves `derived_from_#` empty, and REPORTS
        %       `inheritance_candidates` so the decision has a size attached.
        %  (7g) CALCULATION TIMES ([a calculation's time is its data's
        %       extent], Decided by Jess Haley, 2026-12-27; VH-Lab/DID-matlab#741,
        %       built in DID-matlab #767): pass 1 times every calculation
        %       "during the session" (jCalculation, jSessionAnchor), because a
        %       single-document migrator cannot see its inputs. Each one is
        %       re-pointed at the time of the data it was computed from: its
        %       inputs' own time when they share one, else "during the epoch"
        %       for one epoch, else one time framed by all their epochs. One
        %       whose inputs' extent is not found keeps the session's time and
        %       is listed in the migration report. Lives DID-side
        %       (did2.convert.resolveCalculationTimes); ORDER: after
        %       resolveClockAlignment, as in DID-matlab's corpus harness, so
        %       every pass that adds or changes a calculation or a time has
        %       run.
        %   (6) SOFTWARE DEDUP (#25), run TWICE: right after pass 1 (Decided
        %       by Jess Haley, 2026-10-22 [software dedup after pass one]; see
        %       above) and again here, LAST. Pass 1 mints one `software` entity per
        %       consuming document, because a single-document migrator cannot
        %       know another document already minted the same program. Merge
        %       them on (session_id, name, version) and retarget every inbound
        %       edge BY TARGET ID -- one of the seven edges that must_refer to
        %       `software` is called `reader_id`, not `software_id`. Runs LAST
        %       so it also sees any software minted by a body the deferral pass
        %       re-folded through v1_to_v2.
        %       See ndi.migrate.internal.softwareDedup.
        % Each step is independent; a failure leaves the affected documents in
        % their pass-1 form.
        %
        % ONE body resolver for the two steps that read it (resolveDeferred and
        % resolveStimulusPresentations). It indexes every decoded v1 body, so
        % building it twice held two whole-corpus indexes at once on Soph. It
        % is a pure function of `bodies` (which nothing here reassigns) and its
        % lookups only read, so the second step gets the same answers from
        % the first one's resolver; it builds its own only if this one failed.
        % Cleared after its last reader, so the index is not carried through
        % the rest of the second pass.
        resolver = [];
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   Reads the deferred stimulus_bath entries of the quarantine (and the
        %   v1 bodies, through the resolver).
        %   BATCH-PASS-READS: stimulus_bath
        %   BATCH-PASS-ADDS: manipulation(bath), formulation, chemical,
        %       time_reference(bath anchor), ndi.bath_anchors,
        %       stimulus_bath(carried as v1)
        %   BATCH-PASS-CHANGES: NONE -- the assembled baths are appended; their
        %       deferrals leave the quarantine, not the batch
        %   BATCH-PASS-REMOVES: NONE -- it folds no document that is in the
        %       batch
        try
            resolver = ndi.migrate.internal.bodyResolver(bodies);
            [convertResult, bathAnchors, deferredReport] = ...
                resolveDeferred(convertResult, resolver, options);
        catch ME
            stepErrors(end+1) = struct('step', 'deferredResolveFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:deferredResolveFailed', ...
                ['Second-pass resolution of session-context deferrals ' ...
                 'failed (%s); leaving them quarantined.'], ME.message);
        end
        tStep = migrateStepMark('resolveDeferred', tStart, tStep, convertResult);
        % (1b) the region parts: one copy per computed id; a side another
        % document gives is left where it is ([side said about its region])
        % (did2.convert.resolveRegionParts declares what it reads and writes;
        % DID-matlab tools/batch_pass_order.py reads it there)
        try
            [convertResult, regionPartReport] = ...
                did2.convert.resolveRegionParts( ...
                convertResult, ...
                'Validate',      options.Validate, ...
                'SchemaCache',   options.SchemaCache, ...
                'TargetVersion', options.TargetVersion);
        catch ME
            stepErrors(end+1) = struct('step', 'regionPartsFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:regionPartsFailed', ...
                ['Second-pass region part merge failed (%s); leaving the ' ...
                 'region parts as pass 1 wrote them.'], ME.message);
        end
        tStep = migrateStepMark('resolveRegionParts', tStart, tStep, convertResult);
        % [table rows carried as v1] (Jess Haley, 2026-10-30): every row is
        % carried by pass 1; this step counts them and changes nothing.
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   BATCH-PASS-READS: NONE -- it counts the ontology table rows the
        %       migrated set carries (a report), and decides nothing from them
        %   BATCH-PASS-ADDS: NONE -- a count
        %   BATCH-PASS-CHANGES: NONE -- a count
        %   BATCH-PASS-REMOVES: NONE -- a count
        try
            ontologyRowReport = countOntologyRows(convertResult, bodies);
        catch ME
            stepErrors(end+1) = struct('step', 'ontologyRowCountFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:ontologyRowCountFailed', ...
                ['Second-pass ontology_table_row count failed (%s); the ' ...
                 'rows are not counted (nothing was changed).'], ME.message);
        end
        tStep = migrateStepMark('countOntologyRows', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   Since Jess Haley's decision of 2026-11-26 (audit batch 2 (a):
        %   [labels are a field on what they label], [one-reading quick
        %   answers] Q3) no label is converted: each is carried as v1 and the
        %   step only names its carry register row (carry-096 / 097 / 100).
        %   A v1 generic_file declares only a document_id edge (NDI
        %   origin/main generic_file.json), so a generic_file's label is
        %   never taken here and did2.convert.foldGenericFiles still reads it.
        %   BATCH-PASS-READS: ontology_label(of a statement about a subject),
        %       ontologyLabel(of a statement about a subject)
        %   BATCH-PASS-ADDS: NONE -- every label is carried as v1 (audit
        %       batch 2 (a), 2026-11-26); no observation is written
        %   BATCH-PASS-CHANGES: NONE -- every label is left as pass 1 wrote
        %       it, for the final v1 stamp, with its carry register row
        %   A label on an image that took it as its variable is consumed
        %   (Jess Haley, 2026-12-11 and 2026-12-12: an image's label is its
        %   variable; labelled masks migrate, maps wait for the dataset
        %   map); every other label is left for a later reader.
        %   BATCH-PASS-REMOVES: ontologyLabel(of an image)
        try
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, ontologyLabelReport] = ...
                resolveOntologyLabelSubjects(convertResult, options);
            if isstruct(ontologyLabelReport) && isfield(ontologyLabelReport, 'labels_passthrough')
                olr = ontologyLabelReport;
                fprintf(['[migrate step]   ontology labels: %d of %d document(s) read are ' ...
                    'labels; carried with a row: %d (target with a subject and a time %d, ' ...
                    'target with no subject %d, no time reference %d, no edge %d, target ' ...
                    'absent %d, no node %d, outside the template %d); converted %d; ' ...
                    'consumed by their image %d\n'], ...
                    olr.labels_passthrough, olr.documents_inspected, numel(olr.carry_rows), ...
                    olr.carried_target_has_subject_and_time, olr.blocked_target_has_no_subject, ...
                    olr.unresolved_target_no_time_reference, olr.unresolved_no_document_edge, ...
                    olr.unresolved_target_not_in_batch, olr.unresolved_no_ontology_node, ...
                    olr.unresolved_unplaced_fields, olr.labels_replaced, ...
                    olr.image_labels_consumed);
            end
        catch ME
            stepErrors(end+1) = struct('step', 'ontologyLabelSubjectsFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:ontologyLabelSubjectsFailed', ...
                ['Second-pass ontology_label subject resolution failed ' ...
                 '(%s); leaving the labels as passthrough.'], ME.message);
        end
        tStep = migrateStepMark('resolveOntologyLabelSubjects', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   The control records are read from the v1 bodies, not the batch.
        %   BATCH-PASS-READS: stimulus_presentation,
        %       daqmetadatareader_epochdata_ingested(stimulus presentation
        %       data), entity(subject)
        %   BATCH-PASS-ADDS: method(stimulus), manipulation(stimulus
        %       presentation), entity(group), directed_relation(member_of),
        %       calculation(control pairing), opaque_body(stimulus presentation
        %       data), time_reference(presentation anchor),
        %       ndi.presentation_anchors
        %   BATCH-PASS-CHANGES: daqmetadatareader_epochdata_ingested(stimulus
        %       presentation data)
        %   BATCH-PASS-REMOVES: stimulus_presentation
        try
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, stimulusSequenceReport, presentationAnchors, stimulusEventPlans] = ...
                resolveStimulusPresentations(convertResult, bodies, options, resolver, ndiDir);
            % the presentations' clocks (Jess Haley, 2026-11-26, "Build it
            % that way"; 2026-12-18 [stimulator clock from the ingested
            % epoch table]): from a clock record, from the ingested epoch
            % table, from presentation_time.bin, or none (carried, carry-109)
            fprintf(['[migrate step]   stimulus presentations: of %d read, clock from ' ...
                'a clock record %d, from the ingested epoch table %d, from ' ...
                'presentation_time.bin %d, none (carried as ' ...
                'v1, carry-109) %d\n'], stimulusSequenceReport.presentations_read, ...
                stimulusSequenceReport.epoch_clock_from_record, ...
                stimulusSequenceReport.epoch_clock_from_epochtable, ...
                stimulusSequenceReport.epoch_clock_from_file, ...
                stimulusSequenceReport.epoch_clock_none);
            % the presentations that name the rig that recorded their
            % stimulus log (acquisition_system_id; VH-Lab/DID-matlab#741)
            fprintf(['[migrate step]   stimulus presentations: of %d read, folded naming ' ...
                'their rig %d, folded naming none %d\n'], ...
                stimulusSequenceReport.presentations_read, ...
                stimulusSequenceReport.presentations_naming_rig, ...
                stimulusSequenceReport.presentations_rig_not_named);
            % [other control rules stay v1] (Jess Haley, 2026-12-15): the
            % control records whose rule is not the decided one, carried whole
            % as v1 and deferred under [corpora first], by id
            fprintf(['[migrate step]   control records deferred (a rule other than ' ...
                'the decided one; carried as v1, [corpora first]): %d of %d read%s\n'], ...
                stimulusSequenceReport.control_deferred, ...
                stimulusSequenceReport.control_records_read, ...
                deferredIdsText(stimulusSequenceReport.control_deferred_ids));
            % the carried fields ([stimulus parameters by a closed mapping],
            % carry-201; the control rule, carry-202), denominators first
            fprintf(['[migrate step]   stimulus carried fields: of %d presentation(s) ' ...
                'read, %d decomposed; %d field(s) carried on %d document(s) (by row: ' ...
                '%s; distinct fields: %s)\n'], stimulusSequenceReport.presentations_read, ...
                stimulusSequenceReport.presentations_decomposed, ...
                stimulusSequenceReport.carried_fields, ...
                stimulusSequenceReport.documents_with_carried_fields, ...
                ndi.migrate.internal.classCountsText( ...
                    stimulusSequenceReport.carried_fields_by_row, 'row'), ...
                strjoin(stimulusSequenceReport.carried_field_names, ', '));
            % the inline presentation_time fields written nowhere (their home
            % is not decided), denominators first, then each document
            fprintf(['[migrate step]   stimulus inline presentation_time fields not placed: ' ...
                'of %d presentation(s) read, %d decomposed; %d field(s) on %d document(s) ' ...
                '(distinct fields: %s)\n'], stimulusSequenceReport.presentations_read, ...
                stimulusSequenceReport.presentations_decomposed, ...
                stimulusSequenceReport.inline_timing_not_placed, ...
                stimulusSequenceReport.documents_with_inline_timing_not_placed, ...
                strjoin(stimulusSequenceReport.inline_timing_not_placed_names, ', '));
            byDoc = stimulusSequenceReport.inline_timing_not_placed_by_document;
            for k = 1:numel(byDoc)
                fprintf('[migrate step]     %s: %s\n', byDoc(k).id, strjoin(arrayfun( ...
                    @(j) sprintf('%s (%d trial(s))', byDoc(k).fields{j}, byDoc(k).trials(j)), ...
                    1:numel(byDoc(k).fields), 'UniformOutput', false), ', '));
            end
        catch ME
            stepErrors(end+1) = struct('step', 'presentationResolveFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:presentationResolveFailed', ...
                ['Second-pass stimulus_presentation decomposition failed ' ...
                 '(%s); leaving presentations as passthrough.'], ME.message);
        end
        clear resolver;   % its last reader is above
        tStep = migrateStepMark('resolveStimulusPresentations', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   BATCH-PASS-READS: observation(anatomical site),
        %       manipulation(co-anchored with an anatomical site),
        %       entity(subject)
        %   BATCH-PASS-ADDS: entity(tissue at an anatomical site),
        %       assertion(tissue kind), directed_relation(part_of)
        %   BATCH-PASS-CHANGES: manipulation(co-anchored with an anatomical
        %       site)
        %   BATCH-PASS-REMOVES: observation(anatomical site)
        try
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, regionSitesReport] = ...
                resolvePathS(convertResult, options, 'sites');
        catch ME
            stepErrors(end+1) = struct('step', 'pathSFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:pathSFailed', ...
                ['Second-pass Path-S promotion failed (%s); leaving ' ...
                 'anatomical loci located-by-default.'], ME.message);
        end
        tStep = migrateStepMark('resolvePathS(sites)', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   BATCH-PASS-READS: openminds(unattached Strain)
        %   BATCH-PASS-ADDS: entity(strain), assertion(strain),
        %       directed_relation(strain background)
        %   BATCH-PASS-CHANGES: openminds(unattached Strain)
        %   BATCH-PASS-REMOVES: NONE -- the Strain documents and fragments it
        %       assembles are replaced (CHANGES); other openminds documents are
        %       left for later readers
        try
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, strainReport] = ...
                resolveStrainAssembly(convertResult, options);
        catch ME
            stepErrors(end+1) = struct('step', 'strainAssemblyFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:strainAssemblyFailed', ...
                ['Second-pass strain assembly failed (%s); leaving the ' ...
                 'openminds Strain documents as passthrough.'], ME.message);
        end
        tStep = migrateStepMark('resolveStrainAssembly', tStart, tStep, convertResult);
        try
            [convertResult, openmindsCitationsReport] = ...
                did2.convert.resolveOpenmindsCitations( ...
                convertResult, ...
                'Validate',      options.Validate, ...
                'SchemaCache',   options.SchemaCache, ...
                'TargetVersion', options.TargetVersion);
        catch ME
            stepErrors(end+1) = struct('step', 'openmindsCitationsFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:openmindsCitationsFailed', ...
                ['Second-pass openMINDS citation assembly failed (%s); ' ...
                 'leaving the `openminds` documents as passthroughs, which ' ...
                 'is the state they are in without this pass.'], ME.message);
        end
        tStep = migrateStepMark('resolveOpenmindsCitations', tStart, tStep, convertResult);
        try
            [convertResult, datasetEntitiesReport] = ...
                resolveDatasetEntitiesPass(convertResult, options, contextSessionIds);
        catch ME
            stepErrors(end+1) = struct('step', 'datasetEntitiesFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:datasetEntitiesFailed', ...
                ['Second-pass dataset entity resolution failed (%s); leaving ' ...
                 'the duplicate `dataset` entities and the unresolvable ' ...
                 '`migrated_session_membership` edges in place.'], ME.message);
        end
        tStep = migrateStepMark('resolveDatasetEntities', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   BATCH-PASS-READS: openminds(subject-attached Strain),
        %       assertion(species), assertion(genetic strain type)
        %   BATCH-PASS-ADDS: entity(strain), directed_relation(instance_of),
        %       directed_relation(strain background)
        %   BATCH-PASS-CHANGES: openminds(subject-attached Strain),
        %       assertion(species), assertion(genetic strain type)
        %   BATCH-PASS-REMOVES: NONE -- the assertions it moves or drops are
        %       CHANGES
        try
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, subjectStrainReport] = ...
                resolveSubjectStrainAssembly(convertResult, bodies, options);
        catch ME
            stepErrors(end+1) = struct('step', 'subjectStrainAssemblyFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:subjectStrainAssemblyFailed', ...
                ['Second-pass subject-attached strain assembly failed (%s); ' ...
                 'leaving every openMINDS strain assertion exactly as pass 1 ' ...
                 'emitted it -- no `strain` entity, no `strain_id`, no ' ...
                 'pedigree, and both the genetic-strain-type and the ' ...
                 'duplicate species assertions still on the subject. That is ' ...
                 'the state production is in without this pass, so a failure ' ...
                 'here loses the go-forward representation and no fact.'], ...
                ME.message);
        end
        tStep = migrateStepMark('resolveSubjectStrainAssembly', tStart, tStep, convertResult);
        try
            % the spikewaves pass 1 deferred are re-run here, and they read
            % their two files (Jess Haley, 2026-11-10 [spike waveforms built
            % now], D3/D4), so the pass gets this session's v1 file reader
            [convertResult, epochMintReport] = did2.convert.epochMint( ...
                convertResult, ...
                'Validate',      options.Validate, ...
                'SchemaCache',   options.SchemaCache, ...
                'TargetVersion', options.TargetVersion, ...
                'V1FileReader',  ndi.migrate.internal.v1FileReader(ndiDir));
        catch ME
            stepErrors(end+1) = struct('step', 'epochMintFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:epochMintFailed', ...
                ['Second-pass epoch mint failed (%s); leaving the epoch ' ...
                 'association as the did_v1 `epochid` string.'], ME.message);
        end
        tStep = migrateStepMark('epochMint', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   BATCH-PASS-READS: ensemble, entity(neuron), element_epoch,
        %       acquisition_epoch, result.epoch_mint
        %   BATCH-PASS-ADDS: directed_relation(member_of),
        %       directed_relation(ensemble cache)
        %   BATCH-PASS-CHANGES: NONE -- the ensemble keeps its id; its
        %       membership is minted
        %   BATCH-PASS-REMOVES: ensemble
        try
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, ensembleReport] = resolveEnsembleMembership( ...
                convertResult, epochMintReport, options);
        catch ME
            stepErrors(end+1) = struct('step', 'ensembleMembershipFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:ensembleMembershipFailed', ...
                ['Second-pass ensemble membership failed (%s); leaving the ' ...
                 'ensemble map documents as passthrough.'], ME.message);
        end
        tStep = migrateStepMark('resolveEnsembleMembership', tStart, tStep, convertResult);
        printRelationEpochCensus(ensembleReport);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   On the time model (did-schema #449, #306) the anchors a bath or a
        %   presentation was given are the session's one shared time, which is
        %   never moved: the documents that name it are re-pointed at their
        %   epoch's time on v1's clock (their `time_reference_id` edge, and
        %   their onset/offset covariates made offsets from that time's start),
        %   and a bath or presentation whose epoch holds no one such time is
        %   carried whole as v1 in place of those documents (carry-157,
        %   carry-196; ndi.migrate.internal.epochAnchorFold). CHANGES lists
        %   both outcomes, as did2.convert.epochMint's declaration does for
        %   the bath. The folds of the old shape (`epoch_bounded_reference`
        %   placeholders, `relative_time_reference` bath anchors) read classes
        %   the time model retired, and are removed (did-schema#569).
        %   THE PRESENTATIONS ONLY: the baths are folded by the step after
        %   did2.convert.resolveEpochProbemap (resolveBathEpochAnchorFold).
        %   BATCH-PASS-READS: entity(epoch), result.epoch_mint,
        %       ndi.presentation_anchors,
        %       time_reference(epoch time on a clock),
        %       time_reference(presentation anchor)
        %   BATCH-PASS-ADDS: NONE -- it re-points or carries; the v1 documents
        %       it carries replace the documents made from them (CHANGES)
        %   BATCH-PASS-CHANGES: manipulation(stimulus presentation)
        %   BATCH-PASS-REMOVES: NONE -- a carried presentation's documents
        %       give way to its v1 document (CHANGES)
        try
            % [presentation anchored to its epoch] (Jess Haley, 2026-10-27):
            % each presentation manipulation's session anchor, re-pointed at
            % the minted epoch
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, epochAnchorReport] = ...
                resolveEpochAnchorFold(convertResult, epochMintReport, options, ...
                    anchorRows(presentationAnchors));
            stimulusSequenceReport = tallyPresentationAnchors( ...
                stimulusSequenceReport, presentationAnchors, epochAnchorReport);
            printOnsetOffsets(epochAnchorReport);
            if isstruct(stimulusSequenceReport) ...
                    && isstruct(stimulusSequenceReport.epoch_anchor) ...
                    && stimulusSequenceReport.epoch_anchor.anchors_left_on_session > 0
                % [epoch-less presentations carry] (Jess Haley, 2026-10-27):
                % every presentation decomposed was predicted foldable, so one
                % the fold refused is a defect of the prediction, not a carry
                stepErrors(end+1) = struct('step', 'presentationEpochAnchorMissed', ...
                    'message', sprintf(['%d presentation manipulation(s) were ' ...
                    'predicted to anchor to their epoch and stayed on the ' ...
                    'session'], stimulusSequenceReport.epoch_anchor.anchors_left_on_session)); %#ok<AGROW>
            end
        catch ME
            stepErrors(end+1) = struct('step', 'epochAnchorFoldFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:epochAnchorFoldFailed', ...
                ['Second-pass epoch anchor fold failed (%s); leaving the ' ...
                 'bath and presentation documents on the session''s time.'], ...
                 ME.message);
        end
        tStep = migrateStepMark('resolveEpochAnchorFold', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   BATCH-PASS-READS: manipulation(stimulus presentation),
        %       ndi.stimulus_event_plans
        %   BATCH-PASS-ADDS: observation(stimulator events),
        %       sampled_body(stimulator events)
        %   BATCH-PASS-CHANGES: manipulation(stimulus presentation)
        %   BATCH-PASS-REMOVES: NONE -- the presentation keeps its id; only its
        %       presentation_time.bin is dropped once its events are statements
        % [presentation setup and events placed] (b) and [presentation file
        % decoded] (Jess Haley, 2026-12-11): each presentation's v1 stimevents,
        % planned by resolveStimulusPresentations, become the stimulator's
        % event observations, one per event channel, on the manipulation's
        % time now that the epoch fold has given it (and shifted its onsets)
        try
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, stimulatorEventsReport] = resolveStimulatorEvents( ...
                convertResult, stimulusEventPlans, ndiDir, options);
            fprintf(['[migrate step]   stimulator events: %d presentation(s) with events ' ...
                'planned; written %d (%d observation(s), %d event(s)), presentation ' ...
                'not in the batch %d, its onsets not shifted by one amount %d, ' ...
                'not valid (reverted) %d\n'], stimulatorEventsReport.plans, ...
                stimulatorEventsReport.presentations_written, ...
                stimulatorEventsReport.observations_written, ...
                stimulatorEventsReport.events_written, ...
                stimulatorEventsReport.presentation_not_in_batch, ...
                stimulatorEventsReport.shift_not_one_amount, ...
                stimulatorEventsReport.reverted);
        catch ME
            stepErrors(end+1) = struct('step', 'stimulatorEventsFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:stimulatorEventsFailed', ...
                ['Second-pass stimulator events failed (%s); leaving ' ...
                 'presentation_time.bin attached to its presentations.'], ME.message);
        end
        tStep = migrateStepMark('resolveStimulatorEvents', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c).
        %   A calculation whose rebuild does not match is carried whole as v1
        %   and leaves the batch, but its class is a CHANGE here, not a
        %   removal, in DID-matlab tools/batch_pass_order.py's own terms: "a
        %   pass that folds the documents of a class it can handle and leaves
        %   the rest for a later pass CHANGES that class". The calculations it
        %   keeps are read later, by did2.convert.resolveCalculationTimes.
        %   BATCH-PASS-READS: calculation(hartley receptive field),
        %       ndi.stimulus_event_plans
        %   BATCH-PASS-ADDS: NONE -- it builds no document
        %   BATCH-PASS-CHANGES: calculation(hartley receptive field)
        %   BATCH-PASS-REMOVES: sampled_body(hartley receptive field)
        % [hartley frame times rebuilt once the file is readable] (Jess Haley,
        % 2026-12-12, did-schema did_v2_go_forward_class_audit.md): a Hartley
        % calculation's frame-time copy is dropped where the presentation's
        % file was read and its channel-1 frame events rebuild it; a
        % calculation whose copy does not match is carried whole as v1
        % (carry-212); a presentation whose file was not read keeps every
        % copy ([hartley copies kept while files absent])
        try
            written = {};
            if exist('stimulatorEventsReport', 'var') && isstruct(stimulatorEventsReport) ...
                    && isfield(stimulatorEventsReport, 'written_ids')
                written = stimulatorEventsReport.written_ids;
            end
            structs = cellfun(@(d) d.toStruct(), convertResult.migrated, 'UniformOutput', false);
            [structs, hartleyFrameReport] = ndi.migrate.internal.hartleyFrameTimes( ...
                structs, stimulusEventPlans, written);
            for k = 1:numel(convertResult.migrated)
                if any(strcmp(char(ndi.document.idOf(structs{k})), hartleyFrameReport.dropped_ids))
                    convertResult.migrated{k} = did2.document(structs{k});
                end
            end
            [convertResult, hartleyFrameReport] = carryHartleyMismatches( ...
                convertResult, hartleyFrameReport, bodies);
            fprintf(['[migrate step]   hartley frame times: %d calculation(s) hold a copy; ' ...
                'dropped (rebuilt from the frame events) %d, kept: file not read %d, ' ...
                'rebuild does not match %d (carried as v1, carry-212: %d), copy unreadable %d\n'], ...
                hartleyFrameReport.calculations_with_copy, hartleyFrameReport.dropped, ...
                hartleyFrameReport.kept_file_not_read, hartleyFrameReport.mismatch, ...
                numel(hartleyFrameReport.carry_rows), hartleyFrameReport.kept_copy_unreadable);
            if ~isempty(hartleyFrameReport.mismatch_ids)
                fprintf('[migrate step]     rebuild does not match: %s\n', ...
                    strjoin(hartleyFrameReport.mismatch_ids, ', '));
            end
        catch ME
            stepErrors(end+1) = struct('step', 'hartleyFrameTimesFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:hartleyFrameTimesFailed', ...
                ['Second-pass hartley frame times failed (%s); every frame-time ' ...
                 'copy is kept.'], ME.message);
        end
        tStep = migrateStepMark('hartleyFrameTimes', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   It reads ndi.v1_element_subjects (each direct v1 element's
        %   `subject_id`, read from the migration input: [no observes
        %   relation in v2], Jess Haley, 2026-11-26) and hands
        %   resolveObservesRetirement ndi.attributed_via_element_subject: the
        %   ids of the observations it re-attributes through a probe's v1
        %   subject (its report's attributed_via_element_subject_ids).
        %
        %   BATCH-PASS-READS: observation(pyraview), entity(element),
        %       ndi.v1_element_subjects
        %   BATCH-PASS-ADDS: ndi.attributed_via_element_subject
        %   BATCH-PASS-CHANGES: observation(pyraview)
        %   BATCH-PASS-REMOVES: NONE -- it re-attributes
        % [no observes relation in v2] (Decided by Jess Haley, 2026-11-26,
        % did-schema did_v2_standing_wiring_plan.md): NDI's second pass reads
        % each element's v1 `subject_id` directly, from the migration input
        % (a pure function of `bodies`, read once here)
        try
            [v1ElementSubjects, v1ElementSubjectsReport] = ...
                ndi.migrate.internal.v1ElementSubjects(bodies);
        catch ME
            stepErrors(end+1) = struct('step', 'v1ElementSubjectsFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:v1ElementSubjectsFailed', ...
                ['Reading the v1 element subjects failed (%s): no element subject ' ...
                 'is read from v1, so none is carried.'], ME.message);
            [v1ElementSubjects, v1ElementSubjectsReport] = ...
                ndi.migrate.internal.v1ElementSubjects({});
        end
        fprintf(['V1 ELEMENT SUBJECTS ([no observes relation in v2])\n' ...
            '  DENOMINATOR: %d v1 document(s); %d element(s)\n' ...
            '  direct with a subject %d; not direct %d, no subject %d, an underlying ' ...
            'element %d, one id with two subjects %d\n'], ...
            v1ElementSubjectsReport.bodies_read, v1ElementSubjectsReport.elements, ...
            v1ElementSubjectsReport.direct_with_subject, v1ElementSubjectsReport.not_direct, ...
            v1ElementSubjectsReport.no_subject, v1ElementSubjectsReport.with_underlying, ...
            v1ElementSubjectsReport.conflicting);
        try
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, recordingAttributionReport] = ...
                resolveRecordingAttribution(convertResult, options, v1ElementSubjects);
        catch ME
            stepErrors(end+1) = struct('step', 'recordingAttributionFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:recordingAttributionFailed', ...
                ['Second-pass raw-recording attribution failed (%s); leaving ' ...
                 'probe-attributed observations as pass-1 emitted them.'], ...
                ME.message);
        end
        tStep = migrateStepMark('resolveRecordingAttribution', tStart, tStep, convertResult);
        try
            % THE SAME FUNCTION the three DID-side call sites run, in the same
            % order (after epochMint) so the two
            % pipelines stay one. #66 increment 1: decompose each ingested
            % epoch's `epochprobemap` into epoch-scoped `<modality>_observation`
            % documents (one per probe row, anchored to the minted `epoch`),
            % retiring #30's coarse session-scoped observation for a probe when
            % exactly one names it. ORDER: after epochMint (the anchor is an
            % `epoch` DOCUMENT minted there).
            % IT ADDS AND NEVER REMOVES SOURCES: `epochfiles_ingested` keeps its
            % probemap (increment 3 renames it), so a failure here leaves the
            % dataset exactly as this pass found it.
            % The v1 element subjects it compares a stimulator row's subject
            % with ([no observes relation in v2]: no `observes` relation
            % states the element's subject) are pass 1's, handed on in
            % convertResult.element_subjects by did2.convert.v1_to_v2.
            [convertResult, epochProbemapReport] = ...
                did2.convert.resolveEpochProbemap( ...
                convertResult, ...
                'Validate',      options.Validate, ...
                'SchemaCache',   options.SchemaCache, ...
                'TargetVersion', options.TargetVersion, ...
                ... % the baths resolveBathEpochAnchorFold re-points next:
                ... % their epoch times on their clocks are kept even where
                ... % no recording observation names them (an epoch whose
                ... % probe map holds only the stimulator)
                'KeepEpochTimesFor', anchorRows(bathAnchors));
        catch ME
            stepErrors(end+1) = struct('step', 'epochProbemapFoldFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:epochProbemapFoldFailed', ...
                ['Second-pass epochprobemap decompose failed (%s); leaving ' ...
                 'every `epochfiles_ingested` document with its serialized ' ...
                 'probemap and #30''s session-scoped observations in place, ' ...
                 'which is the state without this pass.'], ME.message);
        end
        % [kept epoch-file documents cite carry rows] (Jess Haley, 2026-12-02,
        % did-schema docs/plans/did_v2_go_forward_class_audit.md;
        % VH-Lab/NDI-matlab#1352): which keep path held for each
        % epochfiles_ingested and ingested archive the pass kept whole
        keepLines = ndi.migrate.internal.epochProbemapKeepLines(epochProbemapReport);
        for kl = 1:numel(keepLines)
            fprintf('[migrate step]   resolveEpochProbemap %s\n', keepLines{kl});
        end
        tStep = migrateStepMark('resolveEpochProbemap', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   THE BATHS' EPOCH ANCHOR FOLD ([a bath on an epoch names the epoch's
        %   time on its clock], R4, Jess Haley, 2026-12-02): each bath's
        %   documents are re-pointed at their epoch's time on v1's clock, or
        %   the bath is carried whole as v1 (carry-157) when the epoch holds no
        %   one such time. AFTER did2.convert.resolveEpochProbemap, because a
        %   bath whose clock is its ingested epoch table's ([bath clock from
        %   the ingested epoch table], Jess Haley, 2026-12-18) names the
        %   epoch's time on that clock, and that time is minted there, from the
        %   ingested archive. Folded with the presentations before it, all 353
        %   such Dab baths were carried ("has no one time on its clock
        %   dev_local_time"; Dab run 50704024442). Its report is added into
        %   the presentations' (mergeAnchorFoldReports), so
        %   secondPass.epochAnchorFold counts both.
        %   BATCH-PASS-READS: entity(epoch), result.epoch_mint,
        %       ndi.bath_anchors, time_reference(epoch time on a clock),
        %       time_reference(bath anchor)
        %   BATCH-PASS-ADDS: NONE -- it re-points or carries; the v1 documents
        %       it carries replace the documents made from them (CHANGES)
        %   BATCH-PASS-CHANGES: manipulation(bath), observation(bath),
        %       formulation, chemical
        %   BATCH-PASS-REMOVES: NONE -- a carried bath's documents give way to
        %       its v1 document (CHANGES)
        try
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, bathAnchorReport] = ...
                resolveEpochAnchorFold(convertResult, epochMintReport, options, ...
                    anchorRows(bathAnchors));
            epochAnchorReport = mergeAnchorFoldReports(epochAnchorReport, bathAnchorReport);
        catch ME
            stepErrors(end+1) = struct('step', 'bathEpochAnchorFoldFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:bathEpochAnchorFoldFailed', ...
                ['Second-pass bath epoch anchor fold failed (%s); leaving the ' ...
                 'bath documents on the session''s time.'], ME.message);
        end
        tStep = migrateStepMark('resolveBathEpochAnchorFold', tStart, tStep, convertResult);
        % [no observes relation in v2] (Decided by Jess Haley, 2026-11-26,
        % did-schema did_v2_standing_wiring_plan.md; it supersedes the
        % `observes` parts of [observes retires in the second pass] and [DID
        % first pass keeps observes]): v2 has no `observes` relation. NDI's
        % second pass reads each element's v1 `subject_id` directly
        % (ndi.v1_element_subjects); the animal is the `entity_id` of the
        % observations and manipulations made with the element, or, where
        % none names it, is carried as the element's subject in the run's
        % migration report's carried fields ([stimulator subject carried as
        % needing information], [one-field carry in the migration report],
        % [recording probe subject carried the same way], Jess Haley,
        % 2026-11-19; carry register row carry-172). Any `observes` relation
        % pass 1 still wrote (a DID-matlab from before that decision) is
        % removed. ORDER: after the statements are converted (the stimulus
        % presentations, the baths, resolveRecordingAttribution's
        % re-attributions and resolveEpochProbemap's recording observations),
        % and before the migration record is collected.
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   The statements are read to decide, the element entities to check
        %   the carried field has a v2 document.
        %   BATCH-PASS-READS: directed_relation(observes no observation states again),
        %       manipulation(stimulus presentation), manipulation(bath),
        %       manipulation(stimulator per epoch),
        %       observation(recording per epoch), observation(pyraview kept),
        %       entity(element), ndi.v1_element_subjects,
        %       ndi.attributed_via_element_subject
        %   BATCH-PASS-ADDS: NONE -- it only removes (the carried subjects go
        %       to the run's migration report, not the batch)
        %   BATCH-PASS-CHANGES: NONE -- it only removes
        %   BATCH-PASS-REMOVES: directed_relation(observes no observation states again)
        try
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, observesRetirementReport] = ...
                resolveObservesRetirement(convertResult, options, recordingAttributionReport, ...
                v1ElementSubjects);
        catch ME
            stepErrors(end+1) = struct('step', 'observesRetirementFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:observesRetirementFailed', ...
                ['Second-pass element subjects failed (%s): no subject carried, and ' ...
                 'every `observes` relation left as pass 1 and resolveEpochProbemap ' ...
                 'left it.'], ...
                ME.message);
        end
        tStep = migrateStepMark('resolveObservesRetirement', tStart, tStep, convertResult);
        % UNCONDITIONALLY, whether or not the pass above ran: the transient
        % navigator epochs are not v1 documents (nor ingestion manifests) and
        % must never be written.
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   Every reader of the transient epochfiles_ingested bodies
        %   (did2.convert.epochMint, did2.convert.resolveEpochProbemap) must
        %   run before this step.
        %   BATCH-PASS-READS: ndi.navigator_epochs
        %   BATCH-PASS-ADDS: NONE -- it only removes
        %   BATCH-PASS-CHANGES: NONE -- it only removes
        %   BATCH-PASS-REMOVES: epochfiles_ingested(transient navigator epoch),
        %       ingestion_manifest(transient navigator epoch)
        if isstruct(navigatorEpochReport) && ~isempty(navigatorEpochReport.transient_ids)
            keepIdx = true(1, numel(convertResult.migrated));
            for k = 1:numel(convertResult.migrated)
                keepIdx(k) = ~any(strcmp(char(did2.document.idOf(convertResult.migrated{k})), ...
                    navigatorEpochReport.transient_ids));
            end
            navigatorEpochReport.transient_removed = sum(~keepIdx);
            convertResult.migrated = convertResult.migrated(keepIdx);
            convertResult.summary = recountSummary(convertResult);
        end
        tStep = migrateStepMark('removeTransientNavigatorEpochs', tStart, tStep, convertResult);
        % the files that ARE on this computer get their size and MD5, as a
        % native v2 recording body does; an absent one stays as recorded
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   Its subject is the epoch files did2.convert.resolveEpochProbemap
        %   records by location (V_eta_recording_observation_plan.md); the code
        %   fills any single-member opaque_body recorded by location whose path
        %   is a file (isfile), so a located single file a LATER pass adds is
        %   not described.
        %   BATCH-PASS-READS: opaque_body(epoch file by location)
        %   BATCH-PASS-ADDS: NONE -- it describes
        %   BATCH-PASS-CHANGES: opaque_body(epoch file by location)
        %   BATCH-PASS-REMOVES: NONE -- it describes
        try
            [convertResult, lffReport] = fillLocatedFileFacts(convertResult, options);
            if isstruct(navigatorEpochReport)
                navigatorEpochReport.located_file_facts = lffReport;
            end
        catch ME
            stepErrors(end+1) = struct('step', 'locatedFileFactsFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:locatedFileFactsFailed', ...
                'Filling size/MD5 of located files failed (%s).', ME.message);
        end
        tStep = migrateStepMark('fillLocatedFileFacts', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   BATCH-PASS-READS: opaque_body(spike train)
        %   BATCH-PASS-ADDS: sampled_body(spike train)
        %   BATCH-PASS-CHANGES: NONE -- each described body replaces its
        %       opaque_body
        %   BATCH-PASS-REMOVES: opaque_body(spike train)
        try
            % F1 (Decided by Jess Haley, 2026-10-22 [epoch dissolution before
            % merge]; TEAM-SIGN-OFF [epoch] 2026-08-17 Q3): the second pass
            % describes each spike train's .vhsb (the opaque_body
            % did2.convert.resolveEpochProbemap carried as attached) as a
            % sampled_body with complete extents, when the bytes are on this
            % computer. AFTER resolveEpochProbemap (it makes those bodies).
            % A document-only corpus has no bytes: nothing changes, counted.
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, epochSeriesBodiesReport] = ...
                describeEpochSeriesBodies(convertResult, ndiDir, options);
        catch ME
            stepErrors(end+1) = struct('step', 'epochSeriesBodiesFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:epochSeriesBodiesFailed', ...
                ['Describing the spike-train bodies failed (%s); they stay ' ...
                 'opaque_body documents carried as attached, which is the ' ...
                 'state without this step.'], ME.message);
        end
        tStep = migrateStepMark('describeEpochSeriesBodies', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   BATCH-PASS-READS: opaque_body(ingested archive),
        %       observation(recording per epoch), directed_relation(wiring)
        %   BATCH-PASS-ADDS: sampled_body(ingested archive),
        %       observation(unpacked event channel), time(unpacked event times),
        %       sampled_body(unpacked event channel)
        %   BATCH-PASS-CHANGES: NONE -- each described body replaces its
        %       opaque_body
        %   BATCH-PASS-REMOVES: opaque_body(ingested archive)
        try
            % Decided by Jess Haley, 2026-11-01 [ingested archives are sampled
            % bodies] with [evenly spaced time is a covariate] and [clock only
            % on the time reference] (did-schema
            % did_v2_go_forward_class_audit.md): each v1 ingested mfdaq
            % channel group, carried by pass 1 as an opaque_body of its
            % segment files, becomes one sampled_body whose channel list is
            % covariates, when the bytes are on this computer. AFTER
            % resolveEpochProbemap (it makes those bodies). A document-only
            % corpus has no bytes: nothing changes, counted.
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, ingestedArchiveReport] = ...
                describeIngestedArchiveBodies(convertResult, ndiDir, bodies, options);
            fprintf(['[migrate step]   ingested archives: %d document(s) inspected; ' ...
                '%d archive(s) seen, %d converted (%d of %d channel-group bodies ' ...
                'now sampled bodies; %d evenly spaced time bodies and %d ' ...
                'channel_list.bin removed, %d channel_list.bin kept); time not ' ...
                'evenly spaced %d (%d now a keyed time value, %d of them rewritten from ' ...
                'the epoch''s start); left: bytes not here %d, v1 archive not found %d, ' ...
                'channel list missing %d / unreadable %d, unconvertible %d, ' ...
                'reverted %d; event bodies left as they are %d; scale with the ' ...
                'reader''s unit %d, without (no unit defined by the reader) %d, of %d ' ...
                'channel-group bodies built; %d scale gap(s) listed in the report\n'], ...
                ingestedArchiveReport.documents_inspected, ...
                ingestedArchiveReport.archives_seen, ...
                ingestedArchiveReport.archives_converted, ...
                ingestedArchiveReport.group_bodies_described, ...
                ingestedArchiveReport.group_bodies_seen, ...
                ingestedArchiveReport.time_bodies_removed, ...
                ingestedArchiveReport.channel_list_removed, ...
                ingestedArchiveReport.channel_list_kept, ...
                ingestedArchiveReport.time_not_evenly_spaced, ...
                ingestedArchiveReport.uneven_time_converted, ...
                ingestedArchiveReport.uneven_time_rebased, ...
                ingestedArchiveReport.bytes_not_here, ...
                ingestedArchiveReport.v1_archive_not_found, ...
                ingestedArchiveReport.channel_list_missing, ...
                ingestedArchiveReport.channel_list_unreadable, ...
                ingestedArchiveReport.unconvertible, ...
                ingestedArchiveReport.reverted, ...
                ingestedArchiveReport.event_bodies_left, ...
                ingestedArchiveReport.scale_with_unit, ...
                ingestedArchiveReport.scale_without_unit, ...
                ingestedArchiveReport.scale_with_unit + ingestedArchiveReport.scale_without_unit, ...
                ingestedArchiveReport.scale_gaps_listed);
            % the 2026-11-17 decisions (Jess Haley): each count with what it
            % is out of
            r = ingestedArchiveReport;
            fprintf(['[migrate step]   ingested archives (2026-11-17): time-channel covariate ' ...
                'on %d of %d channel-group bodies built; digital scale unitless %d; members %d ' ...
                'seen (%d renamed, %d already body_data_<k>, %d not renamed); channel_list.bin ' ...
                'rebuilt exactly and removed %d of %d converted archive(s) (first kept: %s); ' ...
                'events files: %d seen, %d unpacked (%d of %d channel(s); %d body removed), ' ...
                '%d left (text channel %d, marker with several numbers %d, unwired %d, empty ' ...
                'channel %d, not exact %d, other %d; first: %s)\n'], ...
                r.time_channel_covariates, r.scale_with_unit + r.scale_without_unit + ...
                r.scale_unitless_digital, r.scale_unitless_digital, r.members_seen, ...
                r.members_renamed, r.members_schema_named, r.members_not_renamed, ...
                r.channel_list_rebuilt_exactly, r.archives_converted, ...
                r.first_channel_list_kept_reason, r.event_archives_seen, ...
                r.event_archives_unpacked, r.event_channels_unpacked, r.event_channels_seen, ...
                r.event_bodies_removed, r.event_archives_kept, r.event_kept_text_channel, ...
                r.event_kept_marker_columns, r.event_kept_unwired, r.event_kept_empty_channel, ...
                r.event_kept_not_exact, r.event_kept_other, r.first_event_kept_reason);
            % [channel name is an identifier] (Jess Haley, 2026-11-17)
            fprintf(['[migrate step]   ingested archives (channel names): %d channel(s) ' ...
                'of converted groups seen, %d with a v1 name that is not <prefix><number>; ' ...
                'name covariate (NCIT:C25364) on %d group(s), %d name(s) written\n'], ...
                r.channel_names_seen, r.channel_names_nonstandard, ...
                r.channel_name_covariates, r.channel_names_written);
            % the 2026-11-19 decisions (Jess Haley): [uneven time groups and
            % mismatches], [time channel row is notation], [text channel
            % entries are a JSON array]; each count with what it is out of
            fprintf(['[migrate step]   ingested archives (2026-11-19): of %d archive(s) ' ...
                'seen, %d with time not evenly spaced: %d converted (%d keyed time value(s)), ' ...
                'kept as v1 for a time channel whose sample count differs from its data %d, ' ...
                'for a channel group no time channel pairs with %d (first: %s); time rows: %d ' ...
                'in the v1 lists of %d converted archive(s), %d rebuilt exactly, %d list(s) ' ...
                'kept for a time row; text channels: %d seen, %d unpacked\n'], ...
                r.archives_seen, r.time_not_evenly_spaced, r.uneven_time_converted, ...
                r.uneven_time_values, r.uneven_time_mismatch_kept, ...
                r.uneven_time_unpaired_kept, r.first_uneven_time_kept_reason, ...
                r.time_rows_seen, r.archives_converted, r.time_rows_rebuilt, ...
                r.channel_list_kept_time_row, r.text_channels_seen, r.text_channels_unpacked);
            % [time group with several time channels split] (Jess Haley,
            % 2026-11-19), out of the archives with uneven time
            fprintf(['[migrate step]   ingested archives (split time groups): of %d archive(s) ' ...
                'with time not evenly spaced, %d converted; in them %d time group(s) of several ' ...
                'time channels split into %d time value(s); kept as v1 for a channel group ' ...
                'naming time channels of two time values %d; unconvertible (all reasons) %d ' ...
                '(first: %s)\n'], r.time_not_evenly_spaced, r.uneven_time_converted, ...
                r.uneven_time_groups_split, r.uneven_time_channels_split, ...
                r.uneven_time_split_ambiguous_kept, r.unconvertible, r.first_unconvertible_reason);
            % [time channels out of order are malformed] (Jess Haley,
            % 2026-11-25): each such archive named, with the order found
            if isfield(r, 'time_channels_out_of_order_kept')
                fprintf(['[migrate step]   ingested archives (MALFORMED): of %d archive(s) ' ...
                    'seen, %d kept as v1 whose channel list does not give its time channels ' ...
                    'in increasing number\n'], r.archives_seen, r.time_channels_out_of_order_kept);
                % [segments disagreeing on format are malformed] (Jess Haley, 2026-11-26)
                if isfield(r, 'compression_segments_disagree_kept')
                    fprintf(['[migrate step]   ingested archives (MALFORMED): of %d archive(s) ' ...
                        'seen, %d kept as v1 whose NDI-compress segments disagree on encode ' ...
                        'method or format\n'], r.archives_seen, r.compression_segments_disagree_kept);
                end
                for w = 1:numel(r.malformed)
                    fprintf('[migrate step]     MALFORMED archive %s: %s\n', ...
                        r.malformed{w}.archive_id, r.malformed{w}.reason);
                end
            end
            % [stimulus log owned by its presentation] (Jess Haley, 2026-11-19)
            if isfield(r, 'archives_no_channel_group')
                fprintf(['[migrate step]   ingested archives (stimulus logs): %d archive(s) ' ...
                    'with no channel or time group left as pass 1 wrote them, %d of them ' ...
                    'stimulus logs moved to a presentation or fallback manipulation\n'], ...
                    r.archives_no_channel_group, r.stimulus_logs_left);
            end
            % [ingested compression settings], [compression settings without
            % bit size], [event channel observes its wired device] (Jess
            % Haley): each count with what it is out of
            if isfield(r, 'compression_bodies_seen')
                fprintf(['[migrate step]   ingested archives (compression, events): of %d ' ...
                    'sampled body(ies) made, %d given the NDI-compress block, %d kept ' ...
                    'pass 1''s (first: %s); of %d event channel(s) unpacked, %d with the ' ...
                    'rig''s device as entity (no wiring), %d (wired to several devices); ' ...
                    'events files left for a channel wired to several devices with no rig ' ...
                    'device %d, unwired with no rig device %d\n'], ...
                    r.compression_bodies_seen, r.compression_written, r.compression_kept, ...
                    r.first_compression_kept_reason, r.event_channels_unpacked, ...
                    r.event_channels_rig_device, r.event_channels_rig_device_several, ...
                    r.event_kept_several_devices, r.event_kept_unwired);
            end
        catch ME
            stepErrors(end+1) = struct('step', 'ingestedArchiveBodiesFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:ingestedArchiveBodiesFailed', ...
                ['Converting the ingested archives failed (%s); they stay ' ...
                 'opaque_body documents carried as attached, which is the ' ...
                 'state without this step.'], ME.message);
        end
        tStep = migrateStepMark('describeIngestedArchiveBodies', tStart, tStep, convertResult);
        % NO SLICE / TETANUS STEP HERE. Decided by Jess Haley, 2026-10-25
        % [sliceTetanus to Dab map] and 2026-10-26 [dataset-specific logic
        % leaves the generic migration] / [dataset map edits V2] (did-schema
        % did_v2_go_forward_class_audit.md): the Dabrowska slices and tetanus
        % runs are made by the Dabrowska dataset map, after this function has
        % written the V2 database (ndi.setup.conv.dabrowska.applyMap). The
        % generic stage leaves the bath and recording statements on the animal
        % and carries the before/after approach documents (openminds_stimulus)
        % whole as v1 (DID-matlab pass 1, carry-165).
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   BATCH-PASS-READS: observation(located), manipulation(located),
        %       entity(element), entity(tissue), entity(subject)
        %   BATCH-PASS-ADDS: entity(tissue of a located statement),
        %       assertion(tissue kind), directed_relation(part_of)
        %   BATCH-PASS-CHANGES: observation(located), manipulation(located)
        %   BATCH-PASS-REMOVES: NONE -- statements move onto a part (CHANGES)
        try
            % A statement about an anatomical region targets that region's part
            % entity (Jess Haley, 2026-10-21; see
            % ndi.migrate.internal.pathSPromotion). AFTER the epochprobemap
            % fold (it makes the recording observations whose probe is
            % located). Finds the parts the 'sites' pass made, so
            % an injection into a region and a recording from it share one.
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, regionLocatedReport] = ...
                resolvePathS(convertResult, options, 'located');
        catch ME
            stepErrors(end+1) = struct('step', 'regionLocatedFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:regionLocatedFailed', ...
                ['Second-pass region-part retarget of located-instrument ' ...
                 'statements failed (%s); leaving them on the subject, which ' ...
                 'is the state without this pass.'], ME.message);
        end
        tStep = migrateStepMark('resolvePathS(located)', tStart, tStep, convertResult);
        try
            [convertResult, responseParametersReport] = ...
                did2.convert.resolveResponseParameters( ...
                convertResult, ...
                'Validate',      options.Validate, ...
                'SchemaCache',   options.SchemaCache, ...
                'TargetVersion', options.TargetVersion);
        catch ME
            stepErrors(end+1) = struct('step', 'responseParametersFoldFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:responseParametersFoldFailed', ...
                ['Second-pass stimulus-response parameter fold failed (%s); ' ...
                 'leaving the run knobs in their own ' ...
                 '`stimulus_response_scalar_parameters_basic` documents with ' ...
                 'the leaf still carrying the edge.'], ME.message);
        end
        tStep = migrateStepMark('resolveResponseParameters', tStart, tStep, convertResult);
        try
            [convertResult, genericFileFoldReport] = ...
                did2.convert.foldGenericFiles( ...
                convertResult, ...
                'Validate',      options.Validate, ...
                'SchemaCache',   options.SchemaCache, ...
                'TargetVersion', options.TargetVersion);
        catch ME
            stepErrors(end+1) = struct('step', 'genericFileFoldFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:genericFileFoldFailed', ...
                ['Second-pass generic_file fold failed (%s); leaving every ' ...
                 '`generic_file` document as a passthrough, which is the ' ...
                 'state it is in without this pass.'], ME.message);
        end
        tStep = migrateStepMark('foldGenericFiles', tStart, tStep, convertResult);
        try
            % TEAM DECISION 2026-08-11: `valid_interval` becomes a
            % boolean-valued `subject_statement`. One `validity_observation`
            % per interval (the element-subject as `subject_id`, the v1 array
            % position as `sequence`) plus the `relative_reference` it is
            % anchored to. THE SAME FUNCTION the three DID-side call sites run,
            % in the same order, which is what keeps the two pipelines one.
            %
            % ORDER: after did2.convert.epochMint, and that dependence is REAL
            % rather than conventional -- the anchor is an `epoch` DOCUMENT and
            % those are minted there. Run earlier it would refuse every interval
            % with `refused_no_epoch_document` and change nothing.
            %
            % IT ADDS AND NEVER REMOVES. The `valid_interval` document stays,
            % validating against its own tombstone, so a failure here leaves the
            % dataset exactly as this pass found it -- which is the state
            % production is in today.
            [convertResult, validIntervalReport] = ...
                did2.convert.resolveValidIntervals( ...
                convertResult, ...
                'Validate',      options.Validate, ...
                'SchemaCache',   options.SchemaCache, ...
                'TargetVersion', options.TargetVersion);
        catch ME
            stepErrors(end+1) = struct('step', 'validIntervalDecomposeFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:validIntervalDecomposeFailed', ...
                ['Second-pass valid_interval decompose failed (%s); leaving ' ...
                 'every `valid_interval` document as a passthrough, which is ' ...
                 'the state it is in without this pass. NOTE what this does ' ...
                 'NOT mean: absence of a validity statement still means the ' ...
                 'data is VALID (ndi.app.markgarbage is opt-in), so a failure ' ...
                 'here loses the go-forward representation, not the meaning.'], ...
                ME.message);
        end
        tStep = migrateStepMark('resolveValidIntervals', tStart, tStep, convertResult);
        try
            % #57 syncgraph half: un-gate syncgraph -> clock_alignment_policy by
            % supplying the session-document id a single-document migrator cannot
            % resolve. BEFORE resolveSoftwareDedup, ON PURPOSE: this pass emits a
            % `software` entity for the syncgraph's rule class, and running it
            % after the dedup would leave that entity un-deduplicated. base.id is
            % preserved on the policy, so a failure here leaves every syncgraph a
            % pass-1 passthrough -- the state production is in today.
            [convertResult, clockAlignmentReport] = ...
                did2.convert.resolveClockAlignment( ...
                convertResult, ...
                'Validate',      options.Validate, ...
                'SchemaCache',   options.SchemaCache, ...
                'TargetVersion', options.TargetVersion);
        catch ME
            stepErrors(end+1) = struct('step', 'clockAlignmentFoldFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:clockAlignmentFoldFailed', ...
                ['Second-pass clock-alignment fold failed (%s); leaving every ' ...
                 '`syncgraph` document as a passthrough, which is the state it ' ...
                 'is in without this pass.'], ME.message);
        end
        tStep = migrateStepMark('resolveClockAlignment', tStart, tStep, convertResult);
        try
            % [a calculation's time is its data's extent] (Decided by Jess
            % Haley, 2026-12-27, did-schema
            % docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#741,
            % built in DID-matlab #767): each calculation pass 1 timed "during
            % the session" is framed by the epoch(s) its inputs' data come
            % from; one whose inputs' extent is not found keeps the session's
            % time and is listed in the migration report (inputs_not_found).
            % THE SAME FUNCTION, AT THE SAME PLACE, as DID-matlab's corpus
            % harness (runCorpusDiscovery): after resolveClockAlignment and
            % every pass that adds or changes a calculation or a time
            % (epochMint, resolveEpochProbemap, resolveResponseParameters),
            % and before carryUnnamedEntities (below, after the v1 stamp).
            % IT RE-POINTS AND NEVER REMOVES: only a calculation's
            % time_reference_id changes, and the session's time stays, so a
            % failure here leaves every calculation on the session's time,
            % which is the state without this pass.
            [convertResult, calculationTimeReport] = ...
                did2.convert.resolveCalculationTimes( ...
                convertResult, ...
                'Validate',      options.Validate, ...
                'SchemaCache',   options.SchemaCache, ...
                'TargetVersion', options.TargetVersion);
        catch ME
            stepErrors(end+1) = struct('step', 'calculationTimeFoldFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:calculationTimeFoldFailed', ...
                ['Second-pass calculation-time fold failed (%s); leaving every ' ...
                 'calculation on the session''s time, which is the state it is ' ...
                 'in without this pass.'], ME.message);
        end
        fprintf('[migrate step]   resolveCalculationTimes %s\n', ...
            calculationTimeLine(calculationTimeReport));
        tStep = migrateStepMark('resolveCalculationTimes', tStart, tStep, convertResult);
        %   WHAT THIS STEP READS AND WRITES: [migration reliability practices] (c),
        %   Jess Haley, 2026-10-26; DID-matlab tools/batch_pass_order.py derives the
        %   second pass's order from these and checks it.
        %   The end-of-run merge: every software entity, whichever step minted
        %   it.
        %   BATCH-PASS-READS: entity(software)
        %   BATCH-PASS-ADDS: NONE -- it merges
        %   BATCH-PASS-CHANGES: entity(software)
        %   BATCH-PASS-REMOVES: NONE -- a merged duplicate's edges are
        %       retargeted (CHANGES)
        try
            noteSessions(convertResult);   % stated: each body's session for this pass (bodySessions)
            [convertResult, softwareDedupReport] = ...
                resolveSoftwareDedup(convertResult);
        catch ME
            stepErrors(end+1) = struct('step', 'softwareDedupFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:softwareDedupFailed', ...
                ['Second-pass software dedup failed (%s); leaving one ' ...
                 '`software` entity per consuming document.'], ME.message);
        end
        tStep = migrateStepMark('resolveSoftwareDedup', tStart, tStep, convertResult);

        % THE DIMENSION-TERM CENSUS (Decided by Jess Haley, 2026-10-22
        % [covariate details], 5.4 "B"): a dimension's term is bound
        % `preferred`, so every migration counts the dimensions it wrote whose
        % term has no node, against the dimensions written. An instrument only.
        try
            dimensionTermReport = ndi.migrate.internal.dimensionTermCensus( ...
                convertResult.migrated);
            fprintf(['[migrate step]   dimensions written: %d (on %d of %d ' ...
                'documents); term with no node: %d\n'], ...
                dimensionTermReport.dimensions_written, ...
                dimensionTermReport.documents_with_dimensions, ...
                dimensionTermReport.documents_inspected, ...
                dimensionTermReport.dimensions_without_node);
        catch ME
            warning('NDI:migrate:dimensionTermCensusFailed', ...
                'The dimension-term census failed (%s); not measured.', ME.message);
        end
    end

    % --- the final v1 stamp: a document no step changed stays v1 -------------
    % Decided by Jess Haley, 2026-10-24 [passthrough stays v1] and
    % [passthrough stays v1: how], and 2026-10-25 [document stamps]
    % (did-schema V_eta_go_forward_class_audit.md): a v1 document the
    % migration carries through unchanged stays a v1 document, judged after
    % the WHOLE pipeline -- here, after pass 1, the DID batch passes and the
    % second pass, all of which received it as they did before. Each document
    % still identical to the body pass 1 emitted for it is replaced by its v1
    % SOURCE body stamped 'did_v1'; did2.database.sqlitedb stores it without
    % V_eta validation and counts it. Before settleIngestedFiles, which then
    % points its files at the bytes v1 ingested, as for every document.
    carriedAsV1Report = struct('not_measured', ...
        'did2.convert.v1_to_v2 returned no passthrough record');
    carriedAsV1 = NaN;
    if isstruct(passOneRecord) && iscell(convertResult.migrated)
        % [carry register] (Jess Haley, 2026-10-26): the documents NDI's
        % second pass declined, each with the carry register row its reason
        % cites, so the stamp counts second-pass carries by row
        secondPassRows = secondPassCarryRows({stimulusSequenceReport, ...
            strainReport, ontologyLabelReport, ensembleReport, deferredReport, ...
            epochAnchorReport, hartleyFrameReport});
        reportCarries(secondPassRows, 'NDI''s second pass declined to convert it');
        [convertResult.migrated, carriedAsV1Report] = ...
            ndi.migrate.internal.carryUnchangedAsV1(convertResult.migrated, ...
            passOneRecord, bodies, secondPassRows);
        carriedAsV1 = carriedAsV1Report.carried_as_v1;
        fprintf(['[migrate step]   carried as v1 (did_v1): %d of %d documents ' ...
            '(%d passed through pass 1; %d changed later, %d absent at the end)\n'], ...
            carriedAsV1Report.carried_as_v1, carriedAsV1Report.documents_inspected, ...
            carriedAsV1Report.passed_through_pass_one, ...
            carriedAsV1Report.changed_after_pass_one, carriedAsV1Report.absent_at_end);
        fprintf(['[migrate step]   carried as v1 by a second-pass reason: %d of %d ' ...
            'carried (%d by a class row; %d with no row: pass-1 carries and ' ...
            'passthrough classes)\n'], carriedAsV1Report.carried_with_second_pass_row, ...
            carriedAsV1Report.carried_as_v1, ...
            carriedAsV1Report.carried_with_class_row, ...
            carriedAsV1Report.carried_without_second_pass_row);
        if ~isempty(carriedAsV1Report.carried_by_row)
            parts = arrayfun(@(e) sprintf('%s %d', e.row, e.count), ...
                carriedAsV1Report.carried_by_row, 'UniformOutput', false);
            fprintf('[migrate step]     second-pass carries, by carry register row: %s\n', ...
                strjoin(parts, ', '));
        end
        tabs = {'carried', carriedAsV1Report.carried_by_class; ...
                'changed later', carriedAsV1Report.changed_by_class; ...
                'absent at the end', carriedAsV1Report.absent_by_class};
        % every class, uncapped: an 8-class cap hid Dab's ninth carried class
        % ([kept epoch-file documents cite carry rows], Jess Haley,
        % 2026-12-02, did-schema docs/plans/did_v2_go_forward_class_audit.md;
        % VH-Lab/NDI-matlab#1352)
        for t = 1:size(tabs, 1)
            tbl = tabs{t, 2};
            if isempty(tbl), continue; end
            fprintf('[migrate step]     %s, by class (%d class(es)): %s\n', ...
                tabs{t, 1}, numel(tbl), ...
                ndi.migrate.internal.classCountsText(tbl, 'class_name'));
        end
    end
    tStep = migrateStepMark('carryUnchangedAsV1', tStart, tStep, convertResult);

    % --- entities no interaction names: carried for mapping -----------------
    % Decided by Jess Haley, 2026-12-01 [an entity no interaction names is
    % carried for mapping] (did-schema docs/plans/did_v2_go_forward_class_audit.md,
    % under [session membership is stated, not stored]), and Jess Haley's
    % 2026-12-10 [unnamed-entity carry runs after the second pass] (as
    % relayed to this build; its line is not yet in the audit): generic migration
    % carries whole as v1, carry kind `needs_mapping`, any entity that no
    % interaction in its session names, together with the assertions about
    % it, so v1's session membership is kept. It runs here, after the second
    % pass (which mints interactions, e.g. stimulus presentations, that name
    % entities) and before the final sweep below, which carries any document
    % still naming a carried one. Where membership is stated only: on a
    % schema that stores the session id every document keeps its session and
    % nothing is carried (ndi.migrate.internal.bodySessions('stated')).
    % DID-matlab performs the carry; each v2 body's session comes from this
    % run's map (a stated body names none).
    % CHANGED 2026-12-22 by Decided by Jess Haley, 2026-12-22 [unnamed
    % entities are placed by participation] (which replaces [an unnamed probe
    % stays carried as v1] for migration; built in DID-matlab #727,
    % carryUnnamedEntities 'Unplaced' 'participate', its default): such an
    % entity now stays v2, with its assertions, and gets a `participates in`
    % relation to its v1 session; only one whose v1 document names no session
    % is still carried whole as v1 ([a carry kept for missing placement is
    % reported]).
    unnamedEntitiesReport = struct('not_measured', ...
        'membership is not stated (the schema stores the session id)');
    if isstruct(passOneRecord) && iscell(convertResult.migrated) ...
            && ndi.migrate.internal.bodySessions('stated')
        if isempty(which('did2.convert.carryUnnamedEntities'))
            unnamedEntitiesReport = struct('not_measured', ...
                'DID-matlab has no did2.convert.carryUnnamedEntities');
            warning('NDI:migrate:noUnnamedEntityCarry', ['NOT MEASURED: membership ' ...
                'is stated but DID-matlab has no did2.convert.carryUnnamedEntities; ' ...
                'entities no interaction names are not carried.']);
        else
            noteSessions(convertResult);
            % DID-matlab records each carry in the run's migration report
            % (kind needs_mapping, under 'CarryRow'); a body's session is
            % read by this run's sessionOf (its map, then DID's ledger)
            [convertResult, unnamedEntitiesReport] = ...
                did2.convert.carryUnnamedEntities(convertResult, convertInput, ...
                'CarryRow', unnamedEntityCarryRow(), ...
                'SessionOf', @ndi.migrate.internal.sessionOf, ...
                'SourceOutputs', passOneSourceOutputs);
            r = unnamedEntitiesReport;
            fprintf(['[migrate step]   entities no interaction in their session names ' ...
                '(needs_mapping): %d document(s) seen, %d entit(ies), %d interaction(s); ' ...
                '%d unnamed; carried as v1: %d entit(ies), %d assertion(s) (%d v1 ' ...
                'source(s), %d v2 document(s) removed); refused: %d pointed at, %d no v1 ' ...
                'source, %d source shared\n'], ...
                r.documents_seen, r.entities_seen, r.interactions_seen, ...
                r.entities_unnamed, r.entities_carried, r.assertions_carried, ...
                r.v1_sources_carried, r.v2_documents_removed, r.refused_pointed_at, ...
                r.refused_no_v1_source, r.refused_source_shared);
            % [unnamed entities are placed by participation] (Jess Haley,
            % 2026-12-22; DID-matlab #727): the unnamed entities placed by
            % a `participates in` relation instead of being carried
            if isfield(r, 'entities_placed') && isfield(r, 'participation_written')
                fprintf(['[migrate step]   unnamed entities placed by participates in ' ...
                    '(not carried): %d of %d unnamed; %d relation(s) written\n'], ...
                    r.entities_placed, r.entities_unnamed, r.participation_written);
            end
        end
    end
    tStep = migrateStepMark('carryUnnamedEntities', tStart, tStep, convertResult);

    % --- the final sweep: dependents of a final carry carry too --------------
    % Decided by Jess Haley, 2026-10-26 [dependents of a carried document
    % carry] and 2026-10-27 [handed-on documents do not carry dependents]
    % (did-schema V_eta_go_forward_class_audit.md): a document whose edge
    % names a document carried as v1 is carried too, down the chain
    % (carry-064); only a document that stays v1 at the end of both passes
    % counts, so this runs after the final v1 stamp, on the final carries.
    carriedDependentsReport = struct('not_measured', ...
        'did2.convert.v1_to_v2 returned no passthrough record');
    if isstruct(passOneRecord) && iscell(convertResult.migrated)
        [convertResult.migrated, carriedDependentsReport] = ...
            ndi.migrate.internal.carryFinalDependents(convertResult.migrated, ...
            bodies, passOneSourceOutputs);
        reportCarries(carriedDependentsReport.carry_rows, ...
            'a document it depends on is carried as v1');
        fprintf(['[migrate step]   final carry sweep: %d document(s) inspected ' ...
            '(%d not v1, %d edge(s)); %d final carries at the start; carried ' ...
            '(carry-064): %d; pass-1 outputs dropped: %d, kept (still named): %d; ' ...
            'naming a carry with no source (left): %d; session_id edges to a ' ...
            'carry (not followed): %d; %d round(s)\n'], ...
            carriedDependentsReport.documents_inspected, ...
            carriedDependentsReport.v2_documents_inspected, ...
            carriedDependentsReport.edges_examined, ...
            carriedDependentsReport.carried_at_start, ...
            carriedDependentsReport.carried_by_sweep, ...
            carriedDependentsReport.outputs_dropped, ...
            carriedDependentsReport.outputs_kept_referenced, ...
            carriedDependentsReport.left_no_source, ...
            carriedDependentsReport.session_edges_to_v1, ...
            carriedDependentsReport.rounds);
    end
    tStep = migrateStepMark('carryFinalDependents', tStart, tStep, convertResult);

    % --- ingested files: point them at the bytes v1 already ingested --------
    % A v1 document still records each file as it was when first added
    % (`ingest` 1 from a path that is usually gone); the legacy backend copied
    % the bytes to <.ndi>/files/<uid> at the time. did2.database.sqlitedb
    % ingests on add and refuses the whole batch when a source is missing
    % (did2:database:ingestSourceMissing), so without this the migration
    % writes nothing for any session whose documents carry files.
    ingestedFilesReport = struct();
    if ~alreadyMigrated && iscell(convertResult.migrated) && ~isempty(convertResult.migrated)
        [convertResult.migrated, ingestedFilesReport] = ...
            ndi.migrate.internal.settleIngestedFiles(convertResult.migrated, ndiDir);
    end
    tStep = migrateStepMark('settleIngestedFiles', tStart, tStep, convertResult);

    % --- the ingested archives' segment lengths, after the second pass -----
    % Decided by Jess Haley, 2026-11-12 [archive segment lengths measured after
    % the second pass] (did-schema did_v2_go_forward_class_audit.md): "Lossless
    % for these two fields is measured after NDI's second pass". DID-matlab's
    % whole-batch round trip defers each v1 archive's sample_analog_segment and
    % sample_digital_segment to here; this rebuilds them from the final v2
    % bodies' time chunks and compares with the v1 values. Report only: it
    % changes nothing. An archive whose bodies were not converted (a
    % document-only corpus has no bytes) is NOT MEASURED, counted by reason.
    segmentLengthReport = [];   % [] = not measured (the step did not run)
    if ~alreadyMigrated && iscell(convertResult.migrated)
        try
            segmentLengthReport = ndi.migrate.internal.archiveSegmentLengths( ...
                convertResult.migrated, bodies, ndiDir);
            r = segmentLengthReport;
            fprintf(['[migrate step]   ingested archive segment lengths (after the second ' ...
                'pass): %d v1 archive(s) inspected, %d v2 body(ies) read; %s: %d archive(s) ' ...
                'measured, %d not measured (bytes absent %d, not converted %d, no v2 ' ...
                'body %d); sample_analog_segment %d compared of %d stated (%d equal, %d ' ...
                'differ, %d no v2 home); sample_digital_segment %d compared of %d stated ' ...
                '(%d equal, %d differ, %d no v2 home, %d the no-digital default)\n'], ...
                r.archives_inspected, r.bodies_inspected, r.state, r.archives_measured, ...
                r.archives_not_measured, r.not_measured_bytes_absent, ...
                r.not_measured_not_converted, r.not_measured_no_v2_body, ...
                r.analog.compared, r.analog.v1_stated, r.analog.equal, r.analog.differ, ...
                r.analog.no_v2_home, r.digital.compared, r.digital.v1_stated, ...
                r.digital.equal, r.digital.differ, r.digital.no_v2_home, ...
                r.digital.no_digital_default);
            for i = 1:numel(r.differences)
                fprintf('[migrate step]     segment length differs: %s %s: %s\n', ...
                    r.differences(i).archive_id, r.differences(i).field, r.differences(i).why);
            end
        catch ME
            stepErrors(end+1) = struct('step', 'archiveSegmentLengthsFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:archiveSegmentLengthsFailed', ...
                'Comparing the ingested archives'' segment lengths failed (%s); not measured.', ...
                ME.message);
        end
    end

    % --- the openMINDS Strains' fields, after the second pass ---------------
    % Decided by Jess Haley, 2026-11-19 [strain fields checked after the
    % second pass] (did-schema did_v2_go_forward_class_audit.md): DID-matlab's
    % Strain round-trip inverse defers a Strain's `openminds_<n>` child edges
    % and its geneticStrainType, species, backgroundStrain and description to
    % the second pass, "and NDI's end-to-end round trip checks them after the
    % second pass". This compares each v1 Strain with the strain entity the
    % second pass rebuilt. Report only: it changes nothing.
    strainFieldsReport = [];   % [] = not measured (the step did not run)
    if ~alreadyMigrated && iscell(convertResult.migrated)
        try
            strainFieldsReport = ndi.migrate.internal.strainFieldsAfterSecondPass( ...
                convertResult.migrated, bodies);
            r = strainFieldsReport;
            fprintf(['[migrate step]   openMINDS strain fields (after the second pass): ' ...
                '%d v1 Strain(s) inspected, %d document(s) read, %d strain entit(ies); %s: ' ...
                'mapped %d by id, %d by instance_of, %d by name; carried whole as v1 %d ' ...
                '(of %d carried documents; [Dab Cre subjects carried until the import]); ' ...
                'not mapped %d (no entity ' ...
                '%d, ambiguous %d); differences: name %d, description %d, species %d, ' ...
                'genetic strain type %d, background strain %d, child edges to no field %d\n'], ...
                r.v1_strains_inspected, r.documents_inspected, r.strain_entities_seen, ...
                r.state, r.mapped_by_id, r.mapped_by_instance_of, r.mapped_by_name, ...
                r.carried_as_v1, r.carried_documents_seen, ...
                r.not_mapped_no_entity + r.not_mapped_ambiguous, r.not_mapped_no_entity, ...
                r.not_mapped_ambiguous, r.name.differ, r.description.differ, ...
                r.species.differ, r.genetic_strain_type.differ, ...
                r.background_strain.differ, r.child_edges.to_no_field);
            for i = 1:numel(r.differences)
                fprintf('[migrate step]     strain field differs: %s %s: %s (v1 "%s", v2 "%s")\n', ...
                    r.differences(i).v1_id, r.differences(i).field, r.differences(i).why, ...
                    r.differences(i).v1, r.differences(i).v2);
            end
        catch ME
            stepErrors(end+1) = struct('step', 'strainFieldsAfterSecondPassFailed', 'message', ME.message); %#ok<AGROW>
            warning('NDI:migrate:strainFieldsAfterSecondPassFailed', ...
                'Comparing the openMINDS Strains'' fields failed (%s); not measured.', ...
                ME.message);
        end
    end

    % --- the migration record: one per run, written by NDI ----------------
    % [migration record writer] (Jess Haley, 2026-11-01): "by NDI-matlab for an
    % NDI migration, from the reports of all its DID-matlab calls". One
    % `migration` document and its report (a JSON file attached as an
    % opaque_body; did2.convert.migrationRecord), pointing at the dataset, else
    % the session ([migration record points at the dataset]). A dry run and a
    % re-check of a database already migrated write none; the report is still
    % returned.
    migrationReport = struct();
    % [one migration document per dataset] (Jess Haley, 2026-11-03): a run of
    % two or more datasets (or sessions, with no dataset) writes one record per
    % dataset, each with its own report; migration_id / report_id are the
    % first pair's, migration_ids / report_ids every pair's
    migrationRecordIds = struct('migration_id', '', 'report_id', '', ...
        'migration_ids', {{}}, 'report_ids', {{}}, 'tool_ids', {{}});
    if ~alreadyMigrated && iscell(convertResult.migrated)
        counts = struct('source_documents', numel(bodies), ...
            'quarantined', numel(convertResult.quarantine));
        if isstruct(stimulusSequenceReport) && isfield(stimulusSequenceReport, ...
                'inline_timing_not_placed')
            % the inline presentation_time fields written nowhere (their home
            % is not decided; recordInlineTimingNotPlaced): the counts go in
            % the run's report, the per-document list in
            % result.stimulusSequence
            counts.stimulus_inline_timing_fields_not_placed = ...
                stimulusSequenceReport.inline_timing_not_placed;
            counts.stimulus_documents_with_inline_timing_not_placed = ...
                stimulusSequenceReport.documents_with_inline_timing_not_placed;
        end
        if options.DryRun
            migrationReport = did2.convert.migrationReport('collect', convertResult.migrated);
            f = fieldnames(counts);
            for k = 1:numel(f)
                migrationReport.counts.(f{k}) = counts.(f{k});
            end
        else
            % where membership is stated, the record reads each document's
            % session from DID-matlab's ledger; the second pass's own bodies
            % have theirs only in this run's map, so it is handed over first
            % (ndi.migrate.internal.ledgerBodySessions; [one migration
            % document per dataset] splits a run of several sessions by it)
            noteSessions(convertResult);
            ledgerReport = ndi.migrate.internal.ledgerBodySessions(convertResult.migrated);
            if ledgerReport.ran
                fprintf(['[migrate step]   sessions for the migration record: %d document(s); ' ...
                    'noted from this run''s map %d, already in DID''s ledger %d, ' ...
                    'no session in either %d\n'], ledgerReport.documents, ...
                    ledgerReport.noted, ledgerReport.already_noted, ledgerReport.no_session);
            end
            [records, migrationReport, recordTools] = did2.convert.migrationRecord( ...
                convertResult.migrated, 'Counts', counts, ...
                'Validate', options.Validate, 'SchemaCache', options.SchemaCache);
            if ~isempty(records)
                migrationRecordIds.migration_ids = cellfun(@(d) char(did2.document.idOf(d)), ...
                    records(1:2:end), 'UniformOutput', false);
                migrationRecordIds.report_ids = cellfun(@(d) char(did2.document.idOf(d)), ...
                    records(2:2:end), 'UniformOutput', false);
                migrationRecordIds.migration_id = migrationRecordIds.migration_ids{1};
                migrationRecordIds.report_id = migrationRecordIds.report_ids{1};
                % recordTools: the software entity the record names by
                % software_id where the schema declares it ([migration record
                % restored], did-schema, Jess Haley, 2026-12-11); {} otherwise
                migrationRecordIds.tool_ids = cellfun(@(d) char(did2.document.idOf(d)), ...
                    recordTools, 'UniformOutput', false);
                convertResult.migrated = [reshape(convertResult.migrated, 1, []), records, ...
                    reshape(recordTools, 1, [])];
            end
        end
        for r = 1:numel(migrationReport)
            rr = migrationReport(r);
            where = '';
            if isfield(rr, 'anchor')
                where = sprintf(' (record %d of %d, for %s)', r, numel(migrationReport), rr.anchor);
            end
            fprintf(['[migrate step]   migration report%s: %d document(s); %d gap(s) on %d ' ...
                'document(s); %d carried as v1 (%d citing a carry register row)\n'], ...
                where, rr.counts.documents, rr.counts.gaps, ...
                rr.counts.documents_with_gaps, ...
                rr.counts.carried_as_v1, ...
                rr.counts.carried_citing_a_row);
            % [kept epoch-file documents cite carry rows] (Jess Haley,
            % 2026-12-02; VH-Lab/NDI-matlab#1352): the carries citing no
            % row, by class, every class
            uncited = ndi.migrate.internal.uncitedCarriesByClass(rr);
            fprintf(['[migrate step]     carried citing no carry register row, by ' ...
                'class (%d document(s), %d class(es)): %s\n'], ...
                rr.counts.carried_as_v1 - rr.counts.carried_citing_a_row, ...
                numel(uncited), ndi.migrate.internal.classCountsText(uncited, 'class'));
            % [corpora first] and [table rows need a dataset map] (did-schema,
            % Jess Haley, 2026-12-11): the documents not migrated, by why
            % (needs a dataset map, waits for its v2 home, malformed, ...),
            % of the report's documents; listed by id in the report's
            % `not_migrated` (DID-matlab did2.convert.migrationReport)
            if isfield(rr.counts, 'not_migrated')
                fprintf(['[migrate step]     not migrated: %d of %d document(s), ' ...
                    'by why: %s\n'], rr.counts.not_migrated, rr.counts.documents, ...
                    ndi.migrate.internal.classCountsText(rr.counts.not_migrated_by_why, 'why'));
            end
        end
    end
    tStep = migrateStepMark('migration record', tStart, tStep, convertResult);

    wroteDst = false;
    wroteQuarantineFile = '';
    if ~options.DryRun && ~alreadyMigrated
        if isfile(dstPath)
            delete(dstPath);
        end
        db = did2.database.sqlitedb(dstPath, ...
            'SchemaCache', options.SchemaCache);
        dbCleanup = onCleanup(@() db.close());
        if ~isempty(convertResult.migrated)
            % A repeated id would surface as mksqlite's bare "UNIQUE constraint
            % failed: documents.id" (B and Dab, runs 39684114775 and
            % 39668356521), which names neither the id nor the pass that
            % minted it. Say both before writing anything.
            assertUniqueIds(convertResult.migrated);
            db.add(convertResult.migrated, 'Validate', options.Validate);
        end
        clear dbCleanup;
        wroteDst = true;

        if ~isempty(convertResult.quarantine)
            writeQuarantineFile(quarantineFile, convertResult.quarantine);
            wroteQuarantineFile = quarantineFile;
        elseif isfile(quarantineFile)
            delete(quarantineFile);
        end
    end
    tStep = migrateStepMark('write destination', tStart, tStep, convertResult);

    if isempty(contextSessionIds)
        refReport = did2.validate.references(convertResult.migrated);
    else
        % an edge to a session another shard holds: context_resolved, not an orphan
        refReport = did2.validate.references(convertResult.migrated, ...
            'ContextIds', contextSessionIds);
    end
    tStep = migrateStepMark('validate references', tStart, tStep, convertResult);

    % THE LAST STEP: the derived epoch-table index, computed from the
    % documents just written, so it ships in the database (Jess Haley,
    % 2026-11-09: "Build the derived index", [3 yes];
    % ndi.vintage.epochIndexBuild). A read with no current row computes it.
    epochIndexReport = struct('sessions', 0, 'systems', 0, 'epochs', 0, 'held_epochs', 0, ...
        'held_ingested_epochs', 0, 'elements', 0, 'rows', NaN, 'built', false);
    if wroteDst
        epochIndexReport = ndi.vintage.epochIndexBuild(path);
        heldText = 'not measured';
        if isfield(epochIndexReport, 'held_epochs')
            heldText = sprintf('%d (%d ingested)', epochIndexReport.held_epochs, ...
                epochIndexReport.held_ingested_epochs);
        end
        fprintf(['[migrate step]   epoch-table index: %d session(s), %d acquisition system(s), ' ...
            '%d epoch(s) by manifest or kept v1 list, %s held by the database, %d element(s), %g row(s)\n'], ...
            epochIndexReport.sessions, epochIndexReport.systems, ...
            epochIndexReport.epochs, heldText, epochIndexReport.elements, epochIndexReport.rows);
    end
    % [devices with no probetype row are counted] (Jess Haley, 2026-11-30,
    % did-schema docs/plans/did_v2_go_forward_class_audit.md): a linked
    % device whose v1 type has no row in probetype2object.json is left out
    % of getelements with a warning at read time; the migration report says
    % how many and which types, devices examined first. Counted where the
    % index reads the elements (ndi.vintage.epochIndexBuild); not measured
    % (NaN) when nothing was written.
    probeTypeReport = struct('sessions_examined', NaN, 'elements_examined', NaN, ...
        'devices_examined', NaN, 'left_out', NaN, 'devices_no_probetype', NaN, ...
        'types', struct('type', {}, 'count', {}));
    if isfield(epochIndexReport, 'probeTypes')
        probeTypeReport = epochIndexReport.probeTypes;
    end
    if isnan(probeTypeReport.devices_examined)
        fprintf(['[migrate step]   devices with no probetype2object.json row: not ' ...
            'measured (nothing was written)\n']);
    else
        fprintf(['[migrate step]   devices with no probetype2object.json row: of %d ' ...
            'session(s), %d element(s), %d device(s) examined: %d (types: %s)\n'], ...
            probeTypeReport.sessions_examined, probeTypeReport.elements_examined, ...
            probeTypeReport.devices_examined, probeTypeReport.devices_no_probetype, ...
            ndi.vintage.probeTypeCensus('text', probeTypeReport.types));
    end
    migrateStepMark('epoch-table index', tStart, tStep, convertResult);

    result = struct();
    result.path = path;
    result.source = srcInfo;
    result.destination = dstPath;
    result.epochIndex = epochIndexReport;
    result.probeTypes = probeTypeReport;
    result.alreadyMigrated = alreadyMigrated;
    result.dryRun = options.DryRun;
    result.wroteDestination = wroteDst;
    result.backup = struct( ...
        'enabled', options.Backup, ...
        'path',    backupDir, ...
        'created', backupCreated);
    result.summary = convertResult.summary;
    % of the documents written, how many are v1 documents ('did_v1'), carried
    % unchanged by the final v1 stamp (NaN: not measured)
    result.summary.carried_as_v1 = carriedAsV1;
    result.carriedAsV1 = carriedAsV1Report;
    % the final sweep's carries (carry-064), apart from carried_as_v1 above
    result.carriedDependents = carriedDependentsReport;
    % entities no interaction names, carried for mapping (stated membership)
    result.unnamedEntities = unnamedEntitiesReport;
    % [pipeline defects are not carries] (Jess Haley, 2026-10-26): the
    % documents left as v1 because of the pipeline, not the data, reported
    % as ERRORS apart from the carries: a second-pass step that threw, and
    % a re-fold whose output quarantined (the document is then reverted).
    result.secondPassErrors = secondPassErrorReport(stepErrors, ...
        ontologyLabelReport, ensembleReport);
    if result.secondPassErrors.total > 0
        fprintf(['[migrate step]   SECOND-PASS ERRORS (defects, not carries): %d ' ...
            '(%d step(s) threw; re-folds quarantined: %d label(s), ' ...
            '%d ensemble map(s))\n'], result.secondPassErrors.total, ...
            result.secondPassErrors.steps_failed, ...
            result.secondPassErrors.refold_quarantined.ontology_label, ...
            result.secondPassErrors.refold_quarantined.ensemble);
        for e = 1:numel(stepErrors)
            fprintf('[migrate step]     %s: %s\n', stepErrors(e).step, stepErrors(e).message);
        end
    else
        fprintf(['[migrate step]   second-pass errors (defects, not carries): 0 ' ...
            '(no step threw; no re-fold quarantined)\n']);
    end
    result.quarantine = convertResult.quarantine;
    result.quarantineFile = wroteQuarantineFile;
    % the run's migration report (gaps, carried_as_v1, counts) and the ids of
    % its `migration` document and the report's body ('' when none was written)
    result.migrationReport = migrationReport;
    result.migrationRecord = migrationRecordIds;
    result.references = refReport;
    result.sessionContext = struct('documents', numel(options.SessionContext), ...
        'session_ids', {contextSessionIds});
    result.ingestedFiles = ingestedFilesReport;
    result.secondPass = struct( ...
        'ensembleMembership',  ensembleReport, ...
        'deferred',            deferredReport, ...
        'strainAssembly',      strainReport, ...
        'subjectStrainAssembly', subjectStrainReport, ...
        'ontologyRowsCarried', ontologyRowReport, ...
        'ontologyLabelSubjects', ontologyLabelReport, ...
        'stimulusSequence',    stimulusSequenceReport, ...
        'stimulatorEvents',    stimulatorEventsReport, ...
        'openmindsCitations',  openmindsCitationsReport, ...
        'datasetEntities',     datasetEntitiesReport, ...
        'epochMint',           epochMintReport, ...
        'epochAnchorFold',     epochAnchorReport, ...
        'recordingAttribution', recordingAttributionReport, ...
        'epochProbemapFold',   epochProbemapReport, ...
        'observesRetirement',  observesRetirementReport, ...
        'navigatorEpochFiles', navigatorEpochReport, ...
        'responseParametersFold', responseParametersReport, ...
        'genericFileFold',     genericFileFoldReport, ...
        'validIntervalDecompose', validIntervalReport, ...
        'clockAlignmentFold',  clockAlignmentReport, ...
        'calculationTimeFold', calculationTimeReport, ...
        'softwareDedupAfterPassOne', softwareDedupEarlyReport, ...
        'softwareDedup',       softwareDedupReport, ...
        'dimensionTerms',      dimensionTermReport, ...
        'regionParts',         regionPartReport, ...
        'regionPartsSites',    regionSitesReport, ...
        'regionPartsLocated',  regionLocatedReport, ...
        'epochSeriesBodies',   epochSeriesBodiesReport, ...
        'ingestedArchiveBodies', ingestedArchiveReport);
    % [archive segment lengths measured after the second pass] (Jess Haley,
    % 2026-11-12); [] when the comparison did not run
    result.secondPass.archiveSegmentLengths = segmentLengthReport;
    % [strain fields checked after the second pass] (Jess Haley, 2026-11-19);
    % [] when the comparison did not run
    result.secondPass.strainFields = strainFieldsReport;

    if options.Verbose
        printSummary(result);
    end

    if ~options.ContinueOnError && ~isempty(convertResult.quarantine)
        error('NDI:migrate:hadQuarantine', ...
            ['Migration of "%s" quarantined %d document(s); ' ...
             'ContinueOnError was false.'], ...
             path, numel(convertResult.quarantine));
    end
end

function txt = calculationTimeLine(rep)
%CALCULATIONTIMELINE The report of did2.convert.resolveCalculationTimes, as
%   one log line.
%
%   TXT = calculationTimeLine(REP), a local function of ndi.migrate.local:
%   a formatter of its log, not a pass, so it is not an
%   ndi.migrate.internal function (DID-matlab testBatchPassWiring counts
%   every ndi.migrate.internal call of this file as an NDI-side pass).
%
%   REP is the report resolveCalculationTimes returns (its
%   `calculation_time_fold`). TXT gives the denominators first
%   (documents_inspected, calculations_seen, already_framed,
%   on_session_time), then how many of the calculations on the session's
%   time were re-framed by their inputs' extent (by the inputs' own time,
%   during one epoch, during several epochs), then how many were not found
%   and why, each reason with its own counter, then the times added.
%   ([a calculation's time is its data's extent], Decided by Jess Haley,
%   2026-12-27, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#741: "Where the inputs' extent cannot be found, the
%   migration report lists the calculation"; the count is printed so a corpus
%   run measures it.)
%
%   A counter the report does not hold prints as `not measured`, never as 0.
%   An empty or non-struct REP gives one line saying the pass reported
%   nothing.

    if isempty(rep) || ~isstruct(rep)
        txt = 'calculation times: not measured (resolveCalculationTimes reported nothing)';
        return;
    end
    g = @(name) calculationTimeCount(rep, name);
    txt = sprintf(['calculation times: %s document(s) inspected, %s calculation(s) ' ...
        'seen, %s already framed, %s on the session''s time; re-framed by their ' ...
        'inputs'' extent %s (inputs'' own time %s, during one epoch %s, during ' ...
        'several epochs %s; readings not combined %s); not found %s (no input %s, ' ...
        'input absent %s, input during the session %s, input framed by no epoch %s, ' ...
        'input with no time %s, input unresolved %s, cycle %s); times added %s, ' ...
        're-validation quarantined %s'], ...
        g('documents_inspected'), g('calculations_seen'), g('already_framed'), ...
        g('on_session_time'), g('reframed'), g('reframed_input_time'), ...
        g('reframed_epoch_during'), g('reframed_several_epochs'), ...
        g('epoch_readings_not_combined'), g('not_found'), g('not_found_no_input'), ...
        g('not_found_input_absent'), g('not_found_input_session'), ...
        g('not_found_input_other_frame'), g('not_found_input_no_time'), ...
        g('not_found_input_unresolved'), g('not_found_cycle'), g('times_added'), ...
        g('rebuild_quarantined'));
end

function t = calculationTimeCount(rep, name)
    t = 'not measured';
    if isfield(rep, name) && isnumeric(rep.(name)) && isscalar(rep.(name)) ...
            && ~isnan(rep.(name))
        t = sprintf('%d', rep.(name));
    end
end

% ---- instrumentation: one line per top-level step --------------------------

function row = unnamedEntityCarryRow()
%UNNAMEDENTITYCARRYROW The carry register row of [an entity no interaction
%   names is carried for mapping] (carry kind needs_mapping): carry-206 in
%   did-schema's carry register (DID-matlab's did2.convert.carryUnnamedEntities
%   default).
%   carry-register: carry-206
    row = 'carry-206';
end

function noteSessions(convertResult)
%NOTESESSIONS Before a second-pass step: the session of every body not yet
%   recorded, where membership is stated (ndi.migrate.internal.bodySessions:
%   a DID batch pass's re-migrated sources, then the session a body names or
%   its stated links give). Does nothing on a schema that stores the session.
    if ~ndi.migrate.internal.bodySessions('stated') || ~isstruct(convertResult)
        return;
    end
    % PROGRESS (instrumentation only, VH-Lab/NDI-matlab#1442): one line per
    % call, with the time, so a run cut off inside this sweep says so. Soph
    % run 50704028789 printed nothing for 2 h after pass 1, in the span that
    % holds this call and the software merge.
    tNote = tic;
    nMigrated = 0;
    if isfield(convertResult, 'migrated'); nMigrated = numel(convertResult.migrated); end
    migrateProgress('noteSessions: start (%d body(ies))', nMigrated);
    if isfield(convertResult, 'batch_pass_outputs')
        ndi.migrate.internal.bodySessions('recordBatchPass', convertResult.batch_pass_outputs);
    end
    nSwept = 0;
    if isfield(convertResult, 'migrated')
        nSwept = ndi.migrate.internal.bodySessions('sweep', convertResult.migrated);
    end
    migrateProgress('noteSessions: done in %.1f s (%d body(ies), %d session(s) newly recorded)', ...
        toc(tNote), nMigrated, nSwept);
end

function migrateProgress(fmt, varargin)
%MIGRATEPROGRESS One "[migrate step]   <UTC time> ..." line inside a step
%   (instrumentation only; changes nothing). The step marks give each step's
%   total; these say where inside a long step a cut-off run was.
    fprintf('[migrate step]   %s %s\n', utcNow(), sprintf(fmt, varargin{:}));
end

function t = utcNow()
%UTCNOW The wall-clock time in UTC, ISO 8601, for the progress lines.
    t = char(datetime('now', 'TimeZone', 'UTC', 'Format', 'yyyy-MM-dd''T''HH:mm:ss''Z'''));
end

function tNext = migrateStepMark(label, tStart, tStep, convertResult)
%MIGRATESTEPMARK Print one "[migrate step]" line and start the next step clock.
%   The line carries the step's own wall time, the time since
%   ndi.migrate.local started, the process memory and, when CONVERTRESULT is a
%   converter result, its migrated and quarantined counts. Memory is read from
%   /proc/self/status (VmRSS = resident now, VmHWM = peak resident); where that
%   file does not exist (not Linux) the memory field is left out, so a missing
%   figure is visibly absent rather than printed as 0. Changes nothing.
    mem = '';
    try
        if isfile('/proc/self/status')
            txt = fileread('/proc/self/status');
            rss = regexp(txt, 'VmRSS:\s*(\d+)\s*kB', 'tokens', 'once');
            hwm = regexp(txt, 'VmHWM:\s*(\d+)\s*kB', 'tokens', 'once');
            if ~isempty(rss)
                mem = sprintf('  VmRSS %.0f MB', str2double(rss{1}) / 1024);
            end
            if ~isempty(hwm)
                mem = sprintf('%s  VmHWM %.0f MB', mem, str2double(hwm{1}) / 1024);
            end
        end
    catch
        mem = '';
    end
    docs = '';
    if isstruct(convertResult) && isfield(convertResult, 'migrated')
        nQ = 0;
        if isfield(convertResult, 'quarantine'); nQ = numel(convertResult.quarantine); end
        docs = sprintf('  documents %d  quarantined %d', ...
            numel(convertResult.migrated), nQ);
    end
    fprintf('[migrate step] %s %-40s step %9.1f s  elapsed %9.1f s%s%s\n', ...
        utcNow(), label, toc(tStep), toc(tStart), mem, docs);
    tNext = tic;
end

function printMigrationNoteCounts(convertResult)
%PRINTMIGRATIONNOTECOUNTS Pass 1's migration-note counts, one line per kind.
%   did2.convert.reportNote's notes ride on summary.migration_notes; their
%   number is part of what pass 1 holds in memory, so it is printed beside the
%   step marks. A summary with no such field prints that it has none.
    if ~isfield(convertResult, 'summary') || ~isstruct(convertResult.summary) ...
            || ~isfield(convertResult.summary, 'migration_notes')
        fprintf('[migrate step]   pass-1 migration notes: no migration_notes field\n');
        return;
    end
    notes = convertResult.summary.migration_notes;
    if ~isstruct(notes) || isempty(fieldnames(notes))
        fprintf('[migrate step]   pass-1 migration notes: 0 kinds\n');
        return;
    end
    kinds = fieldnames(notes);
    for k = 1:numel(kinds)
        n = notes.(kinds{k});
        kept = NaN;
        if isfield(n, 'ids'); kept = numel(n.ids); end
        fprintf('[migrate step]   pass-1 migration notes: %-28s %d note(s), %d id(s) held\n', ...
            kinds{k}, n.count, kept);
    end
end

% ---- second pass: session-context-dependent deferrals ---------------------

function [convertResult, bathAnchors, report] = resolveDeferred(convertResult, resolver, options)
%RESOLVEDEFERRED Assemble the deferrals that need the session/element graph.
%   The per-document converter quarantines context-dependent classes with
%   reason did2:convert:needsSessionContext rather than emitting a partial
%   (a manipulation must be emitted complete). Here -- with every body in
%   hand via RESOLVER -- we re-assemble each such document, then fold the
%   assembled bodies back through v1_to_v2 at the same TargetVersion. Because
%   the assembled bodies are tagged schema_version == TargetVersion, v1_to_v2
%   short-circuits them (isAlreadyTarget) to validate; it
%   does not re-migrate. Successfully assembled+validated docs move from
%   quarantine into migrated; anything that cannot be assembled or fails
%   validation stays quarantined with a reason.
%
%   BATHANCHORS (did-schema #88) is the struct array of the bath time anchors
%   minted "during the session", each with the stimulator's epoch string and
%   clock, for resolveEpochAnchorFold to re-point at the epoch entity once
%   did2.convert.epochMint has minted it. [] when none.
%
%   A BATH WITH A ROW IN A UNIT THE GENERIC STAGE DOES NOT READ IS CARRIED.
%   Decided by Jess Haley, 2026-11-03 [Dab bath units are Dabrowska's]
%   (did-schema did_v2_go_forward_class_audit.md): rows stated in "osm" (an
%   amount; per litre or per kg is not stated) and "saturation" (not a unit)
%   are not read; the bath is carried whole as v1 (its v1 body, stamped
%   'did_v1', leaves the quarantine into the migrated set), citing carry-155
%   ([canonical absent only as needs info]); the Dabrowska dataset map states
%   their meaning. The rule [bath ph and osmolarity are formulation fields] is
%   unchanged for a row NAMED osm / osmolarity in a unit the stage reads
%   (stimulusBathToBath). Since Jess Haley, 2026-11-12 [bath concentration
%   prefixes convert to molar] an ingredient row in a unit that is not molar
%   with a known SI prefix (mg/ml, a word) is a spelling that cannot be parsed
%   and carries the bath the same way (bathUnreadUnitRows, as DID-matlab
%   resolveDeferredBaths does, PR #456).
%
%   A BATH WHOSE EPOCH HAS NO CLOCK RECORD IS CARRIED. Decided by Jess Haley,
%   2026-10-26 [one-reading quick answers] Q2 (did-schema
%   did_v2_go_forward_class_audit.md): "a bath epoch with no clock record, is
%   carried as v1 instead of defaulting to `dev_local_time` ([no invented
%   values])"; built here on her decision of 2026-11-26 (audit batch 2 (b)),
%   as DID-matlab's resolveDeferredBaths builds it (#325). A bath with an
%   epoch string whose stimulator has no clock record for that epoch
%   (ndi.migrate.internal.bodyResolver epochClockOfElement, SOURCE 'none')
%   is carried whole as v1, citing carry-157 (needs_mapping), after the
%   unit check above (a bath both checks carry is counted once, under
%   carry-155, as DID-matlab orders them).
%
%   A BATH WITH A CHEMICAL NO TABLE MAPS AND THE REGISTRY DOES NOT HOLD IS
%   CARRIED. Decided by Jess Haley, 2026-11-30 [NDI's bath converter carries
%   an unmapped chemical] (did-schema did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#486): a bath with a chemical in neither of
%   did2.convert.bathTermCorrections' tables (not a ChEBI-mapped NCIm node,
%   not a registered NCIm-only node) and not already a registered term
%   (did2.schema.termRegistered) is carried whole as v1, citing carry-180, as
%   DID-matlab's resolveDeferredBaths carries it, with a note naming the
%   chemical(s) (ndi.migrate.internal.bathUnmappedChemicals). It is checked
%   after the unit and clock checks (a bath they carry is counted under their
%   row). With no term registry in the schema nothing can be checked: the
%   bath is counted baths_chemicals_not_measured and not carried.
%
%   REPORT, denominators first: deferred_seen (the deferrals this step
%   read), baths_carried_unread_unit, baths_carried_no_clock,
%   baths_clock_from_epochtable (the baths whose clock the ingested epoch
%   table gives: Decided by Jess Haley, 2026-12-18 [bath clock from the
%   ingested epoch table], did-schema did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#701: a clock record, then the ingested epoch table of
%   the daq system whose probe map names the stimulator, then the
%   fallbacks, as for stimulus presentations; bodyResolver
%   epochClockOfElement(..., 'IngestedEpochTable', true), as DID-matlab's
%   resolveDeferredBaths reads it),
%   baths_carried_unmapped_chemical, baths_chemicals_not_measured, and
%   carry_rows {id, row, dependency} (secondPassCarryRows reads them).
    bathAnchors = [];
    report = struct('deferred_seen', 0, 'baths_carried_unread_unit', 0, ...
        'baths_carried_no_clock', 0, 'baths_clock_from_epochtable', 0, ...
        'baths_carried_unmapped_chemical', 0, ...
        'baths_chemicals_not_measured', 0, ...
        'carry_rows', struct('id', {}, 'row', {}, 'dependency', {}));
    q = convertResult.quarantine;
    if isempty(q)
        return;
    end
    keep = true(1, numel(q));
    assembled = {};
    for k = 1:numel(q)
        if ~isDeferredForContext(q(k))
            continue;
        end
        report.deferred_seen = report.deferred_seen + 1;
        try
            v1Body = jsondecode(q(k).original_body);
            if strcmp(q(k).class_name, 'stimulus_bath')
                unread = ndi.migrate.internal.bathUnreadUnitRows(v1Body);
                if ~isempty(unread)
                    % [Dab bath units are Dabrowska's]: carried whole as v1
                    % carry-register: carry-155
                    if isfield(v1Body, 'document_class') && isstruct(v1Body.document_class)
                        v1Body.document_class.schema_version = 'did_v1';
                    end
                    convertResult.migrated{end+1} = did2.document(v1Body);
                    report.baths_carried_unread_unit = report.baths_carried_unread_unit + 1;
                    report.carry_rows(end+1) = struct('id', char(ndi.document.idOf(v1Body)), ...
                        'row', 'carry-155', 'dependency', '');
                    keep(k) = false;   % carried -> drop the original deferral
                    continue;
                end
                % [one-reading quick answers] Q2: no clock record, carried
                % carry-register: carry-157
                [noClock, clockSource] = ndi.migrate.internal.bathHasNoClockRecord(v1Body, resolver);
                if strcmp(clockSource, 'ingested_epochtable')
                    report.baths_clock_from_epochtable = report.baths_clock_from_epochtable + 1;
                end
                if noClock
                    if isfield(v1Body, 'document_class') && isstruct(v1Body.document_class)
                        v1Body.document_class.schema_version = 'did_v1';
                    end
                    convertResult.migrated{end+1} = did2.document(v1Body);
                    report.baths_carried_no_clock = report.baths_carried_no_clock + 1;
                    report.carry_rows(end+1) = struct('id', char(ndi.document.idOf(v1Body)), ...
                        'row', 'carry-157', 'dependency', '');
                    keep(k) = false;   % carried -> drop the original deferral
                    continue;
                end
                % [NDI's bath converter carries an unmapped chemical]: a
                % chemical in neither table and not registered, carried
                % carry-register: carry-180
                [unmapped, measured] = ndi.migrate.internal.bathUnmappedChemicals(v1Body);
                if ~measured
                    report.baths_chemicals_not_measured = ...
                        report.baths_chemicals_not_measured + 1;
                end
                if ~isempty(unmapped)
                    if isfield(v1Body, 'document_class') && isstruct(v1Body.document_class)
                        v1Body.document_class.schema_version = 'did_v1';
                    end
                    convertResult.migrated{end+1} = did2.document(v1Body);
                    report.baths_carried_unmapped_chemical = ...
                        report.baths_carried_unmapped_chemical + 1;
                    report.carry_rows(end+1) = struct('id', char(ndi.document.idOf(v1Body)), ...
                        'row', 'carry-180', 'dependency', '');
                    % (concatenated, not sprintf'd: the chemical names are data)
                    did2.convert.migrationReport('carried', char(ndi.document.idOf(v1Body)), ...
                        'stimulus_bath', 'carry-180', ['[carry-180] needs_mapping: ' ...
                        'mixture chemical(s) in neither of did2.convert.bathTermCorrections'' ' ...
                        'tables and not in the term registry: ' strjoin(unmapped, '; ') ...
                        ' ([NDI''s bath converter carries an unmapped chemical])']);
                    keep(k) = false;   % carried -> drop the original deferral
                    continue;
                end
            end
            % the documents assembled for this deferral take ids derived from
            % it ([migration reliability practices] (b), Jess Haley,
            % 2026-10-26; ndi.migrate.internal.withMintSource)
            [bodies, anchorInfo] = ndi.migrate.internal.withMintSource( ...
                'resolveDeferred', v1Body, @() assembleDeferred(q(k).class_name, ...
                v1Body, resolver, options.TargetVersion));
            assembled = [assembled, bodies]; %#ok<AGROW>
            if ~isempty(anchorInfo)
                if isempty(bathAnchors)
                    bathAnchors = anchorInfo;
                else
                    bathAnchors(end+1) = anchorInfo; %#ok<AGROW>
                end
            end
            keep(k) = false;   % resolved -> drop the original deferral
        catch
            % leave it quarantined with its original (deferral) reason
        end
    end
    fprintf(['[migrate step]   deferred baths carried as v1, a row in osm / ' ...
        'saturation or a concentration unit not read as molar (carry-155): ' ...
        '%d of %d deferral(s) read\n'], ...
        report.baths_carried_unread_unit, report.deferred_seen);
    fprintf(['[migrate step]   deferred baths carried as v1, no clock record for ' ...
        'the stimulator''s epoch (carry-157): %d of %d deferral(s) read\n'], ...
        report.baths_carried_no_clock, report.deferred_seen);
    fprintf(['[migrate step]   deferred baths whose clock is the ingested epoch ' ...
        'table''s (no clock record for the stimulator''s epoch): %d of %d ' ...
        'deferral(s) read\n'], report.baths_clock_from_epochtable, report.deferred_seen);
    fprintf(['[migrate step]   deferred baths carried as v1, a chemical no table ' ...
        'maps and the term registry does not hold (carry-180): %d of %d ' ...
        'deferral(s) read; chemicals not measured (no term registry): %d\n'], ...
        report.baths_carried_unmapped_chemical, report.deferred_seen, ...
        report.baths_chemicals_not_measured);
    if isempty(assembled)
        convertResult.quarantine = q(keep);
        convertResult.summary = recountSummary(convertResult);
        return;
    end
    sub = did2.convert.v1_to_v2(assembled, ...
        'Validate', options.Validate, ...
        'SchemaCache', options.SchemaCache, ...
        'TargetVersion', options.TargetVersion, ...
        'Verbose', false);
    convertResult.migrated = [convertResult.migrated, sub.migrated];
    convertResult.quarantine = [q(keep), sub.quarantine];
    convertResult.summary = recountSummary(convertResult);
end

function tf = isDeferredForContext(qEntry)
% A quarantine entry is a session-context deferral we can re-assemble here.
% Match on class_name FIRST -- the authoritative signal, since assembleDeferred
% dispatches on it -- so detection stays correct even when a migrator rephrases
% its deferral message. (The migrators_j stimulus_bath deferral, for instance,
% says "require the session/element graph" and carries neither the
% needsSessionContext identifier nor the "NDI layer" phrase in its message.)
% This mirrors did2.convert.resolveDeferredBaths.isDeferredBath, the coarse
% corpus counterpart. The reason-string match is kept as a defensive fallback.
    tf = false;
    if isfield(qEntry, 'class_name') ...
            && any(strcmp(qEntry.class_name, deferredAssemblerClasses()))
        tf = true;
        return;
    end
    if ~isfield(qEntry, 'reason') || ~ischar(qEntry.reason)
        return;
    end
    tf = contains(qEntry.reason, 'needsSessionContext') ...
        || contains(qEntry.reason, 'NDI layer');
end

function classes = deferredAssemblerClasses()
% The v1 classes assembleDeferred knows how to re-assemble with the
% session/element graph. Keep in sync with assembleDeferred's switch.
    classes = {'stimulus_bath'};
end

function [bodies, anchorInfo] = assembleDeferred(className, v1Body, resolver, targetVersion)
% Dispatch a deferred v1 body to its session-aware assembler. Returns a cell
% array of target-version bodies (so a 1 -> N assembly fits). Add new
% context-dependent classes here as their assemblers land.
    switch className
        case 'stimulus_bath'
            [bathBody, timeRefBody, extraBodies, anchorInfo] = ...
                ndi.migrate.internal.stimulusBathToBath(v1Body, resolver, ...
                    targetVersion);
            % timeRefBody is [] when V_eta declines to anchor (no epoch string,
            % or a 'no_time' clock -- NO TIMES => NO REFERENCE). Passing an
            % empty body on would quarantine it, which is exactly the hollow
            % document the refusal exists to avoid, so it is dropped here and
            % the manipulation simply carries no time_reference_1 (an OPTIONAL
            % dependency).
            if isempty(timeRefBody)
                bodies = {bathBody};
            else
                bodies = {timeRefBody, bathBody};
            end
            % did-schema #88: the bath's formulation and its chemicals
            bodies = [bodies, extraBodies];
        otherwise
            error('NDI:migrate:noAssembler', ...
                'No session-aware assembler for deferred class "%s".', ...
                className);
    end
end

function summary = recountSummary(convertResult)
% Recompute the summary after the second pass folds assembled documents in.
% `total` keeps its original meaning (count of source bodies read); only the
% migrated/quarantine counts and the by_class table shift.
    summary = convertResult.summary;
    summary.migrated_count = numel(convertResult.migrated);
    summary.quarantine_count = numel(convertResult.quarantine);
    byClass = struct();
    for k = 1:numel(convertResult.migrated)
        name = convertResult.migrated{k}.className();
        fieldName = matlab.lang.makeValidName(name);
        if isfield(byClass, fieldName)
            byClass.(fieldName) = byClass.(fieldName) + 1;
        else
            byClass.(fieldName) = 1;
        end
    end
    summary.by_class = byClass;
end

function [convertResult, report] = resolvePathS(convertResult, options, mode)
%RESOLVEPATHS V_eta second pass: a statement about an anatomical region of a
%   subject targets that region's part entity (one per subject and region,
%   type tissue, `part_of` the subject; Jess Haley, 2026-10-21, replacing D3's
%   located-by-default). MODE 'sites': a pass-1 site observation co-anchored
%   with a manipulation becomes the part (+ its kind assertion + `part_of`)
%   and the manipulation moves onto it. MODE 'located': a statement whose
%   instrument carries a location (probe_location), or a label naming an
%   UBERON region, moves onto the part. See ndi.migrate.internal.pathSPromotion.
%
%   The minted parts are folded through v1_to_v2 FIRST; if any of them
%   quarantines, NOTHING moves (the batch is left exactly as it was found and
%   the count is reported), so no statement can be left pointing at a part
%   that was not written.
    report = [];
    docs = convertResult.migrated;
    if isempty(docs)
        return;
    end
    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    [kept, minted, changed, report] = ...
        ndi.migrate.internal.pathSPromotion(structs, 'Mode', mode);
    report.minted_folded = 0;
    report.minted_quarantined = 0;
    report.reverted = false;
    if ~changed
        printRegionParts(report);
        return;
    end
    % fold the minted part entity / kind assertion / part_of bodies through
    % v1_to_v2: they are tagged schema_version 'did_v2', so the converter
    % short-circuits them (isAlreadyTarget) to validate
    % rather than re-migrating -- the same footing the deferred-resolution pass
    % uses.
    sub = struct('migrated', {{}}, 'quarantine', struct([]));
    if ~isempty(minted)
        sub = did2.convert.v1_to_v2(minted, ...
            'Validate', options.Validate, ...
            'SchemaCache', options.SchemaCache, ...
            'TargetVersion', options.TargetVersion, ...
            'Verbose', false);
        report.minted_folded = numel(sub.migrated);
        report.minted_quarantined = numel(sub.quarantine);
    end
    if report.minted_quarantined > 0
        report.reverted = true;
        printRegionParts(report);
        warning('NDI:migrate:regionPartQuarantined', ...
            ['%d minted region-part document(s) did not validate; no statement ' ...
             'was moved onto a part (%s pass).'], report.minted_quarantined, mode);
        return;
    end
    % rewrap the surviving (possibly retargeted) bodies
    keptDocs = cell(1, numel(kept));
    for k = 1:numel(kept)
        keptDocs{k} = did2.document(kept{k});
    end
    convertResult.migrated = [keptDocs, sub.migrated];
    convertResult.summary = recountSummary(convertResult);
    printRegionParts(report);
end

function printRegionParts(r)
%PRINTREGIONPARTS The region-part pass's own census, denominator first.
    if isempty(r); return; end
    fprintf(['REGION PARTS (%s)\n' ...
        '  DENOMINATOR: %d migrated document(s); %d part(s) already in the batch\n' ...
        '  site observations %d: promoted %d, not co-anchored %d, unanchored %d; ' ...
        'laterality folded %d; groups with several areas %d, several sides %d\n' ...
        '  located instruments (probes inspected) %d: one area %d, area + laterality %d, ' ...
        'laterality only %d, several areas %d, several sides %d, no region %d\n' ...
        '  statements with a located instrument %d; laterality folded %d; ' ...
        'onto a region part of a slice %d\n' ...
        '  labels %d (anatomical %d, retargeted %d)\n' ...
        '  site conditions %d: retargeted %d, not UBERON %d\n' ...
        '  retargeted: observations %d, manipulations %d; parts minted %d ' ...
        '(on slices %d, with a laterality assertion %d; folded %d, quarantined %d, reverted %d)\n' ...
        '  anatomy terms inspected %d: UBERON %d, non-UBERON %d (kept as written)\n' ...
        '  left: instrument has several areas %d, several sides %d, no region %d; ' ...
        'side without region %d; about a region part %d, a tissue part of nothing %d, ' ...
        'a device %d, an element %d, another entity type %d; subject not in batch %d, ' ...
        'not an entity %d, no subject %d\n'], ...
        r.mode, r.documents_read, r.parts_found_existing, ...
        r.site_observations_seen, r.site_observations_promoted, ...
        r.site_observations_not_co_anchored, r.site_observations_unanchored, ...
        r.sites_laterality_folded, r.sites_several_areas, r.sites_several_sides, ...
        r.located_instruments, r.instruments_one_area, ...
        r.instruments_area_with_laterality, r.instruments_laterality_only, ...
        r.instruments_several_areas, r.instruments_several_sides, ...
        r.instruments_no_region, r.statements_with_located_instrument, ...
        r.laterality_folded, r.statements_retargeted_onto_slice_parts, ...
        r.label_observations_seen, r.label_observations_anatomical, ...
        r.label_observations_retargeted, ...
        r.site_conditions_seen, r.site_conditions_retargeted, ...
        r.site_conditions_not_uberon, r.observations_retargeted, ...
        r.manipulations_retargeted, r.parts_minted, r.parts_minted_on_slices, ...
        r.laterality_assertions_minted, r.minted_folded, ...
        r.minted_quarantined, double(r.reverted), ...
        r.anatomy_terms_inspected, r.anatomy_terms_uberon, r.anatomy_terms_non_uberon, ...
        r.left_instrument_has_several_areas, r.left_instrument_has_several_sides, ...
        r.left_instrument_has_no_region, r.left_side_without_region, ...
        r.left_about_a_region_part, r.left_about_a_tissue_part_of_nothing, ...
        r.left_about_a_device, r.left_about_an_element, ...
        r.left_about_another_entity_type, r.left_subject_not_in_batch, ...
        r.left_subject_not_an_entity, r.left_no_subject);
    for k = 1:numel(r.anatomy_non_uberon)
        t = r.anatomy_non_uberon(k);
        fprintf('    non-UBERON anatomy term %d x  node "%s"  name "%s"\n', ...
            t.count, t.node, t.name);
    end
end

function [convertResult, report] = resolveEnsembleMembership(convertResult, ...
    epochMintReport, options)
%RESOLVEENSEMBLEMEMBERSHIP V_eta second pass: turn each `ensemble` map document
%   into `member_of` edges (each neuron-subject -> the ensemble group-subject,
%   carrying its column order) plus `derived_from` provenance recording that the
%   combined marked-point-process binary is a REBUILDABLE CACHE of those same
%   neurons. The neuron ids are `depends_on` edges on the map document
%   (`neuron_id_1..n`, written in column order by
%   +ndi/+element/ensemble.m:274-276), so no file bytes are read -- but the
%   neuron ids must RESOLVE to migrated subjects, which only the whole body set
%   can answer, hence a second pass.
%
%   THIS PASS ONLY ADDS. The map document, the `acquisition_epoch` and its
%   binary are all left in place: dropping them is gated on a corpus
%   verify-before-delete that has not run. The pass MEASURES that gate and
%   reports its denominator first; NOTHING here deletes anything and no option
%   enables deletion.
%
%   THE GATE IS `REPORT.verify_before_delete_clear`, AND IT IS NOT
%   `neuron_edges_stranded`. This docstring named that field until it was
%   corrected: it asks whether the neuron SUBJECT is in the migrated set, and
%   migrators_j.element turns an element into a bare `subject` carrying NO
%   data, so every subject can be present, that counter can read 0, and the
%   per-neuron trains can be absent entirely. The train fields --
%   REPORT.neuron_trains_present_this_epoch / _other_epoch_only /
%   _missing_entirely, REPORT.neurons_missing_train_ids -- ask the data
%   question, mirroring NDI's own readtimeseries lookup
%   (+ndi/+element/timeseries.m:56-70).
%
%   ORDER: AFTER did2.convert.epochMint, FOR A REAL REASON -- the same reason
%   sub-pass (7e) states. The signed model requires the `member_of` edges to be
%   EPOCH-SCOPED, because the recorded neuron set changes epoch to epoch; an
%   unscoped roster silently flattens a per-epoch fact. The epoch DOCUMENT ids
%   those edges point at exist only after epochMint runs, so this pass placed
%   before it can only emit unscoped edges. It used to run before it.
%
%   The resolver below is built from epochMint's OWN index rows, keyed on the
%   PAIR (base.session_id, epoch string) exactly as epochAnchorFold keys them
%   -- never on the string alone, because epochMint measured `epochid.epochid`
%   REUSED ACROSS SESSIONS in 142 of corpus B's 149 distinct ids, and grouping
%   on the string would fuse epochs from different animals.
%
%   WHEN AN EPOCH DOES NOT RESOLVE the edge is still emitted, UNSCOPED, and
%   counted in its own named field -- membership is preserved (dropping it
%   would lose the roster outright) while the per-epoch fact is not. The three
%   reasons are counted separately (REPORT.maps_unscoped_no_resolver /
%   _no_epoch_string / _epoch_unresolved) because they have different remedies.
%
%   See ndi.migrate.internal.ensembleMembership for what is deliberately not
%   built yet: the `sampled_body` cache document carrying the T6 `is_cache`
%   marker. THIS SENTENCE SAID "neither of which exists in the built schema
%   set". HALF STALE, corrected 2026-08-17 -- `sampled_body` exists and is
%   emitted by four production migrators through
%   `+migrators_j/private/jSampledBody.m`; `is_cache` is declared by 0 of the
%   247 json files under DID-schema `schemas/V_eta/`, and THAT is the blocker.
%   Without the marker the cache is indistinguishable from the primary
%   per-neuron data, which is the one thing the signed model guarantees. See
%   item 3 of the assembler's header for the evidence and for the owning
%   `statement` the body would also need.
    report = [];
    docs = convertResult.migrated;
    if isempty(docs)
        return;
    end
    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    % Index epochMint's own rows by the PAIR. Built here rather than inside the
    % assembler so the assembler stays pure struct logic with no knowledge of
    % epochMint's report shape -- the same split epochAnchorFold uses.
    epochIndex = struct('session_id', {}, 'local_identifier', {}, ...
                        'epoch_document_id', {});
    if isstruct(epochMintReport) && isfield(epochMintReport, 'epoch_index')
        epochIndex = epochMintReport.epoch_index;
    end
    epochByPair = containers.Map('KeyType', 'char', 'ValueType', 'char');
    for k = 1:numel(epochIndex)
        sid = charOrEmpty(epochIndex(k), 'session_id');
        lid = charOrEmpty(epochIndex(k), 'local_identifier');
        did_ = charOrEmpty(epochIndex(k), 'epoch_document_id');
        if isempty(sid) || isempty(lid) || isempty(did_)
            continue;   % half a key names no epoch
        end
        key = [sid '|' lid];
        if ~isKey(epochByPair, key)
            epochByPair(key) = did_;
        end
    end
    % '' for anything that does not resolve -- the assembler then emits the
    % edge UNSCOPED and counts it, and never emits an empty `epoch_id`.
    resolver = @(epochStr, sessionId) lookupEpochDoc(epochByPair, epochStr, sessionId);

    [kept, minted, report] = ndi.migrate.internal.ensembleMembership( ...
        structs, 'EpochDocumentIdFor', resolver);
    report.epoch_index_rows       = numel(epochIndex);
    report.epoch_index_pairs_usable = double(epochByPair.Count);
    if ~report.changed
        return;
    end
    keptDocs = cell(1, numel(kept));
    for k = 1:numel(kept)
        keptDocs{k} = did2.document(kept{k});
    end
    convertResult.migrated = keptDocs;
    % The minted relations are tagged schema_version 'did_v2', so v1_to_v2
    % short-circuits them (isAlreadyTarget) to validate --
    % the same footing the deferred-resolution and Path-S passes use.
    sub = did2.convert.v1_to_v2(minted, ...
        'Validate', options.Validate, ...
        'SchemaCache', options.SchemaCache, ...
        'TargetVersion', options.TargetVersion, ...
        'Verbose', false);
    if ~isempty(sub.quarantine) && ~isempty(report.dissolved_map_ids)
        % D2: a map dissolves INTO its edges. An edge that did not validate
        % means the map's content is not all said elsewhere, so no map
        % dissolves in this batch; counted, and the quarantine stays loud.
        convertResult.migrated = docs;
        report.ensemble_maps_kept_edges_quarantined = report.ensemble_maps_dissolved;
        report.ensemble_maps_dissolved = 0;
        report.dissolved_map_ids = {};
        report.combined_bytes_dropped = 0;
        report.dropped_carrier_ids = {};
    end
    convertResult.migrated = [convertResult.migrated, sub.migrated];
    convertResult.quarantine = [convertResult.quarantine, sub.quarantine];
    convertResult.summary = recountSummary(convertResult);
end

function printRelationEpochCensus(r)
%PRINTRELATIONEPOCHCENSUS One "[migrate step]" census line beside the
%   resolveEnsembleMembership step line, from the counts the ensemble pass
%   stores in result.secondPass.ensembleMembership (census_*), each with its
%   denominator: `epoch_scoped_edges` of `member_of_minted`, the `member_of`
%   relations framed by an epoch of those inspected, and the
%   directed_relation documents still carrying `epoch_id` of those
%   inspected. The counts are over the batch the pass handed on (kept plus
%   minted), before its minted edges are validated. Report only.
    names = {'census_directed_relations_inspected', ...
        'census_directed_relations_with_epoch_id', 'census_member_of_inspected', ...
        'census_member_of_framed', 'census_member_of_framed_by_epoch', ...
        'census_epoch_documents_seen', 'epoch_scoped_edges', 'member_of_minted'};
    if ~isstruct(r) || ~isscalar(r) || ~all(isfield(r, names))
        fprintf(['[migrate step]   resolveEnsembleMembership census: NOT MEASURED ' ...
            '(the pass returned no report)\n']);
        return;
    end
    fprintf(['[migrate step]   resolveEnsembleMembership census: ' ...
        'epoch_scoped_edges %d of %d member_of minted; ' ...
        'member_of framed by an epoch %d of %d member_of inspected ' ...
        '(framed at all %d; epoch documents in batch %d); ' ...
        'directed_relation with epoch_id %d of %d directed_relation inspected\n'], ...
        r.epoch_scoped_edges, r.member_of_minted, ...
        r.census_member_of_framed_by_epoch, r.census_member_of_inspected, ...
        r.census_member_of_framed, r.census_epoch_documents_seen, ...
        r.census_directed_relations_with_epoch_id, r.census_directed_relations_inspected);
end

function e = secondPassErrorReport(stepErrors, labelReport, ensembleReport)
%SECONDPASSERRORREPORT The second pass's DEFECTS, apart from its carries
%   ([pipeline defects are not carries], Jess Haley, 2026-10-26): the steps
%   that threw (STEPERRORS, {step, message}) and the re-folds whose output
%   quarantined, so the source document was reverted (labels, ensemble maps;
%   table rows are no longer re-folded, [table rows carried as v1]). A count
%   is NaN when its step did not report (not measured); TOTAL sums the
%   measured counts.
e = struct();
e.steps_failed = numel(stepErrors);
e.steps = stepErrors;
e.refold_quarantined = struct( ...
    'ontology_label',     fieldOr(labelReport, 'refold_quarantined'), ...
    'ensemble',           fieldOr(ensembleReport, 'ensemble_maps_kept_edges_quarantined', 0));
q = struct2cell(e.refold_quarantined);
q = [q{:}];
e.total = e.steps_failed + sum(q(~isnan(q)));
end

function v = fieldOr(r, name, absentValue)
% R.(NAME) when R is a report holding it; else ABSENTVALUE when R reported
% (the field is set only when the event happened), or NaN when R is [].
if nargin < 3
    absentValue = NaN;
end
v = NaN;
if isstruct(r) && isscalar(r)
    v = absentValue;
    if isfield(r, name) && isnumeric(r.(name)) && isscalar(r.(name))
        v = double(r.(name));
    end
end
end

function [convertResult, report] = carryHartleyMismatches(convertResult, report, bodies)
%CARRYHARTLEYMISMATCHES The Hartley calculations whose frame-time copy their
%   presentation's frame events do not rebuild, carried whole as v1.
%   Decided by Jess Haley, 2026-12-12 [hartley frame times rebuilt once the
%   file is readable] (did-schema did_v2_go_forward_class_audit.md): "a
%   calculation whose rebuild does not match is carried as v1"; carry
%   register row carry-212. Each REPORT.carry group (the statement pair and
%   the bodies they own, ndi.migrate.internal.hartleyFrameTimes) gives way to
%   the v1 hartley_calc whose id one of the pair keeps, stamped did_v1, with
%   a REPORT.carry_rows record. A group with no v1 source in BODIES is left
%   converted and counted (REPORT.carry_no_v1_source; Proposed (not
%   decided): nothing to carry it as).
%   carry-register: carry-212
    report.carry_no_v1_source = 0;
    if isempty(report.carry)
        return;
    end
    v1 = decodeBodies(bodies);
    v1ById = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for k = 1:numel(v1)
        b = v1{k};
        if isstruct(b) && isfield(b, 'base') && isfield(b.base, 'id')
            v1ById(char(b.base.id)) = b;
        end
    end
    drop = {};
    add = {};
    for g = 1:numel(report.carry)
        ids = report.carry(g).calc_ids;
        src = ids(cellfun(@(i) isKey(v1ById, i), ids));
        if isempty(src)
            report.carry_no_v1_source = report.carry_no_v1_source + 1;
            continue;
        end
        b = v1ById(src{1});
        if isfield(b, 'document_class') && isstruct(b.document_class)
            b.document_class.schema_version = 'did_v1';
        end
        drop = [drop, report.carry(g).remove_ids]; %#ok<AGROW>
        add{end+1} = did2.document(b); %#ok<AGROW>
        report.carry_rows(end+1) = struct('id', src{1}, 'row', 'carry-212', 'dependency', '');
        did2.convert.migrationReport('carried', src{1}, 'hartley_calc', 'carry-212', ...
            ['its frameTimes copy is not rebuilt by its presentation''s frame events ' ...
             '([hartley frame times rebuilt once the file is readable])']);
    end
    if isempty(add)
        return;
    end
    kept = {};
    for k = 1:numel(convertResult.migrated)
        d = convertResult.migrated{k};
        if any(strcmp(char(did2.document.idOf(d.toStruct())), drop))
            continue;
        end
        kept{end+1} = d; %#ok<AGROW>
    end
    convertResult.migrated = [kept, add];
    convertResult.summary = recountSummary(convertResult);
end

function rows = secondPassCarryRows(reports)
%SECONDPASSCARRYROWS The {id, row} records of every document a second-pass
%   step left as v1 (each step's REPORT.carry_rows), concatenated. A step that
%   did not run (its report is []) contributes none. [carry register], Jess
%   Haley, 2026-10-26 (did-schema V_eta_go_forward_class_audit.md).
%   A record may name a `dependency` (the document whose carry would make
%   this one a dependent, [dependents of a carried document carry]); it is ''
%   when the step names none.
rows = struct('id', {}, 'row', {}, 'dependency', {});
for k = 1:numel(reports)
    r = reports{k};
    if isstruct(r) && isscalar(r) && isfield(r, 'carry_rows') && isstruct(r.carry_rows) ...
            && isfield(r.carry_rows, 'id') && isfield(r.carry_rows, 'row')
        add = reshape(r.carry_rows, 1, []);
        if isempty(add)
            continue;
        end
        if isfield(add, 'dependency')
            dep = {add.dependency};
        else
            dep = repmat({''}, 1, numel(add));
        end
        rows = [rows, reshape(struct('id', {add.id}, 'row', {add.row}, ...
            'dependency', dep), 1, [])]; %#ok<AGROW>
    end
end
end

function report = countOntologyRows(convertResult, bodies)
%COUNTONTOLOGYROWS V_eta second pass: count the v1 `ontologyTableRow`
%   documents and how many of them the migrated set still carries as a table
%   row. It changes nothing.
%
%   Decided by Jess Haley, 2026-10-30 [table rows carried as v1] (did-schema
%   V_eta_go_forward_class_audit.md): the generic migration carries every v1
%   `ontologyTableRow` whole as v1; it resolves no subject and fans out no
%   statements. This replaces the step that resolved a row's subject and
%   re-folded the row through did2.convert.v1_to_v2. The count is kept so the
%   rows still have a denominator in the log
%   (ndi.migrate.internal.ontologyRowsCarried).
    docs = convertResult.migrated;
    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    report = ndi.migrate.internal.ontologyRowsCarried(decodeBodies(bodies), structs);
end

function [convertResult, report] = resolveRecordingAttribution(convertResult, options, v1ElementSubjects)
%RESOLVERECORDINGATTRIBUTION V_eta second pass: a raw recording is an
%   observation OF THE SPECIMEN, taken WITH the probe (T7) -- for every emitter,
%   not just the one that could see the specimen in its own document.
%
%   ndi.migrate.internal.recordingAttribution does the RESOLUTION (pure struct
%   logic, no converter, no schema, no database) and returns a plan carrying a
%   ready V_eta body per re-attributable observation. This function does the
%   REPLACEMENT, ONE AT A TIME and REVERTIBLY, through did2.convert.v1_to_v2 --
%   the same footing epochAnchorFold, resolveOntologyLabelSubjects and Path-S
%   use, and for the same reason: a re-fold that QUARANTINES must not replace a
%   document that validated. Trading a clean document for a gating quarantine is
%   the `epochfiles_ingested` regression (2,484 documents) all over again.
%
%   THE base.id IS PRESERVED, so every `derived_from` / `time_reference_#` edge
%   pointing at the observation keeps resolving across the replacement. Only the
%   subject and instrument edges move.
%
%   WHY IT RUNS AFTER epochAnchorFold: no data dependency, but the anchor fold
%   REPLACES documents too, and running after it means this pass reads the
%   settled set rather than bodies that are about to be superseded. Cheap
%   ordering, one fewer interaction to reason about.
%
%   V1ELEMENTSUBJECTS (ndi.migrate.internal.v1ElementSubjects of the migration
%   input) is the donor where no recording observation is: the element's v1
%   `subject_id` ([no observes relation in v2], Jess Haley, 2026-11-26).
%
%   STATUS: WRITTEN 2026-08-13 IN A CONTAINER WITH NO MATLAB. NOT EXECUTED HERE.
    report = [];
    if ~strcmp(options.TargetVersion, 'did_v2')
        return;     % `instrument_id` on an observation is a V_eta shape.
    end
    docs = convertResult.migrated;
    if isempty(docs)
        return;
    end

    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    [plan, report] = ndi.migrate.internal.recordingAttribution(structs, ...
        'ElementSubjects', v1ElementSubjects);

    % Initialised unconditionally, before the early return: a pass that plans
    % nothing must report the same fields as one that replaces everything.
    report.observations_reattributed = 0;
    report.reattribution_quarantined = 0;
    report.folded                    = false;
    % the observations re-attributed through the probe's v1 subject
    % (resolveObservesRetirement does not count them as the probe's
    % recording observations: [recording probe subject carried the same way])
    report.attributed_via_element_subject_ids = {};
    fprintf(['RECORDING ATTRIBUTION\n' ...
        '  DENOMINATOR: %d migrated document(s); %d observation(s): %d donor(s), %d candidate(s); ' ...
        '%d v1 element subject(s)\n' ...
        '  attributed %d (via a recording-observation donor %d, via the element''s v1 subject %d)\n' ...
        '  refused: no donor %d, no subject %d, self reference %d, ambiguous probe %d\n'], ...
        report.documents_inspected, report.observations, report.donors, ...
        report.candidates, report.element_subjects, report.attributed, ...
        report.attributed - report.attributed_via_element_subject, ...
        report.attributed_via_element_subject, ...
        report.refused_no_donor, report.refused_no_subject, ...
        report.refused_self_reference, report.refused_ambiguous_probe);
    % only a recording is re-attributed (Jess Haley, 2026-11-26): the
    % instrument-less observations of another value kind, denominator first
    kindNames = fieldnames(report.skipped_not_a_recording_by_kind);
    kindText = '';
    for q = 1:numel(kindNames)
        kindText = sprintf('%s%s %d', kindText, kindNames{q}, ...
            report.skipped_not_a_recording_by_kind.(kindNames{q}));
        if q < numel(kindNames); kindText = [kindText ', ']; end %#ok<AGROW>
    end
    if isempty(kindText); kindText = 'none'; end
    fprintf(['  no instrument %d: of a recording value kind (%s) %d, ' ...
        'skipped, not a recording %d (by value kind: %s)\n'], ...
        report.without_instrument, strjoin(report.recording_value_kinds, ', '), ...
        report.candidates, report.skipped_not_a_recording, kindText);
    % only a recording donates a subject ([attribution donors are
    % recordings], Jess Haley, 2026-11-30): the observations with an
    % instrument that are not recordings, not read
    fprintf('  with an instrument, not a recording (no donor) %d (by value kind: %s)\n', ...
        report.donors_not_a_recording, byKindText(report.donors_not_a_recording_by_kind));
    % [spike times share one variable, the subject decides] (Jess Haley,
    % 2026-11-30): the observations of the spike-time variable, by subject
    fprintf(['  spike-time variable (value kind time, GO:0001508): %d observation(s): ' ...
        'a sorted unit''s train %d, a recording (another subject) %d\n'], ...
        report.spike_variable_observations, report.spike_variable_unit_subject, ...
        report.spike_variable_other_subject);
    if isempty(plan)
        return;
    end

    replacedIds = {};
    newDocs = {};
    for k = 1:numel(plan)
        try
            sub = did2.convert.v1_to_v2({plan(k).body}, ...
                'Validate',      options.Validate, ...
                'SchemaCache',   options.SchemaCache, ...
                'TargetVersion', options.TargetVersion, ...
                'Verbose',       false);
        catch
            report.reattribution_quarantined = ...
                report.reattribution_quarantined + 1;
            continue;   % REVERT: keep the pass-1 document
        end
        if ~isempty(sub.quarantine) || isempty(sub.migrated)
            report.reattribution_quarantined = ...
                report.reattribution_quarantined + 1;
            continue;   % REVERT
        end
        replacedIds{end+1} = plan(k).source_id; %#ok<AGROW>
        if plan(k).via_element_subject
            report.attributed_via_element_subject_ids{end+1} = plan(k).source_id;
        end
        newDocs = [newDocs, sub.migrated]; %#ok<AGROW>
        report.observations_reattributed = ...
            report.observations_reattributed + 1;
    end

    if isempty(replacedIds)
        return;
    end

    kept = {};
    for k = 1:numel(convertResult.migrated)
        d = convertResult.migrated{k};
        if any(strcmp(did2.document.idOf(d), replacedIds))
            continue;   % superseded by the re-attributed document, same id
        end
        kept{end+1} = d; %#ok<AGROW>
    end
    convertResult.migrated = [kept, newDocs];
    convertResult.summary = recountSummary(convertResult);
    report.folded = true;
    report.changed = true;
end

function [convertResult, report] = resolveObservesRetirement(convertResult, options, attributionReport, v1ElementSubjects)
%RESOLVEOBSERVESRETIREMENT V_eta second pass: carry the v1 subject of each
%   element no statement gives it back for, and remove the `observes`
%   relations pass 1 still wrote.
%
%   Decided by Jess Haley, 2026-11-26 [no observes relation in v2]
%   (did-schema did_v2_standing_wiring_plan.md): v2 has no `observes`
%   relation; NDI's second pass reads the v1 `subject_id` directly
%   (V1ELEMENTSUBJECTS, ndi.migrate.internal.v1ElementSubjects); the animal
%   is the `entity_id` of the observations and manipulations made with the
%   element, or, where none names it, is carried as the element's subject
%   ([stimulator subject carried as needing information], [one-field carry
%   in the migration report], [recording probe subject carried the same
%   way], 2026-11-19; carry register row carry-172).
%   ndi.migrate.internal.observesRetirement decides (pure struct logic); this
%   records each carried subject (did2.convert.carryElementSubject), removes
%   the relations it names and prints every count, the denominators first.
%   NDI's reader reads the subject back from an observation made with the
%   element, else the carried field (ndi.vintage.carriedSubjects), else the
%   manipulations made with it (ndi.vintage.elementFields).
%
%   ATTRIBUTIONREPORT is resolveRecordingAttribution's report: an
%   observation it re-attributed through a probe's v1 subject (a pyraview
%   of a session never ingested, [preview attribution without epoch files])
%   is not the probe's recording observation, so the probe's subject is
%   carried ([recording probe subject carried the same way]); the
%   re-attributed observation still names the subject.
    report = [];
    attributed = {};
    if nargin >= 3 && isstruct(attributionReport) ...
            && isfield(attributionReport, 'attributed_via_element_subject_ids')
        attributed = attributionReport.attributed_via_element_subject_ids;
    end
    if nargin < 4 || ~isa(v1ElementSubjects, 'containers.Map')
        v1ElementSubjects = containers.Map('KeyType', 'char', 'ValueType', 'char');
    end
    if ~strcmp(options.TargetVersion, 'did_v2')
        return;     % a presentation manipulation is a V_eta shape
    end
    docs = convertResult.migrated;
    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    % a DID-matlab without the carried-field API carries nothing (counted
    % kept_no_carry_api, and those elements keep any pass-1 `observes`)
    canCarry = ~isempty(which('did2.convert.carryElementSubject'));
    [retireIds, report, carries] = ndi.migrate.internal.observesRetirement(structs, ...
        'ElementSubjects', v1ElementSubjects, 'CanCarry', canCarry, ...
        'AttributedViaSubject', attributed);
    clear structs;
    report.removed = 0;
    report.carried_recorded = 0;
    report.carried_element_ids = {carries.element_id};
    for k = 1:numel(carries)
        did2.convert.carryElementSubject(carries(k).element_id, ...
            carries(k).subject_id, carries(k).reason);
        report.carried_recorded = report.carried_recorded + 1;
    end
    fprintf(['ELEMENT SUBJECTS ([no observes relation in v2], [one-field carry in the ' ...
        'migration report])\n' ...
        '  DENOMINATOR: %d migrated document(s); %d v1 element(s) with a subject: ' ...
        '%d converted, %d carried as v1; %d stimulus presentation manipulation(s) naming ' ...
        '%d instrument(s); %d bath manipulation(s) naming %d instrument(s); %d other ' ...
        'manipulation(s); %d observation(s) with an instrument (%d of them attributed ' ...
        'through the v1 subject)\n' ...
        '  named by a statement: an observation %d, presentations %d, baths %d, other ' ...
        'manipulations %d\n' ...
        '  carried %d (several entities named %d, other entities named %d, no statement ' ...
        '%d; recorded %d); no carried-field API %d\n' ...
        '  pass-1 `observes` relations %d: removed %d, kept %d (no v1 subject %d)\n'], ...
        report.documents_inspected, report.elements_with_v1_subject, ...
        report.elements_converted, report.elements_not_converted, ...
        report.presentation_manipulations, report.presentation_instruments, ...
        report.bath_manipulations, report.bath_instruments, report.other_manipulations, ...
        report.observations_with_instrument, report.observations_attributed_via_subject, ...
        report.named_by_observation, report.named_by_presentation, report.named_by_bath, ...
        report.named_by_other_manipulation, ...
        report.carried, report.carried_several_entities, report.carried_other_entity, ...
        report.carried_no_statement, report.carried_recorded, report.kept_no_carry_api, ...
        report.observes_seen, report.observes_removed, report.observes_kept, ...
        report.observes_without_v1_subject);
    if isempty(retireIds)
        return;
    end
    keep = true(1, numel(docs));
    for k = 1:numel(docs)
        keep(k) = ~any(strcmp(char(did2.document.idOf(docs{k})), retireIds));
    end
    report.removed = sum(~keep);
    convertResult.migrated = docs(keep);
    convertResult.summary = recountSummary(convertResult);
end

function [convertResult, report] = resolveOntologyLabelSubjects(convertResult, options)
%RESOLVEONTOLOGYLABELSUBJECTS V_eta second pass: name the carry register row
%   of each passed-through `ontologyLabel` (REPORT.carry_rows).
%
%   SINCE 2026-11-26 THE PLAN IS ALWAYS EMPTY. Jess Haley's decision of that
%   day (audit batch 2 (a), applying [labels are a field on what they label]
%   and [one-reading quick answers] Q3, did-schema
%   did_v2_go_forward_class_audit.md) carries every label as v1, the ones
%   whose target has a subject and a time included, under carry-096
%   (needs_mapping). The fold below is kept, and runs on nothing; until that
%   decision it wrote such a label as a term observation of the subject,
%   as follows.
%
%   ndi.migrate.internal.ontologyLabelSubjects does the RESOLUTION (pure struct
%   logic, no converter, no schema) and returns a plan carrying a ready V_eta
%   body per resolvable label. This function does the FOLD, one label at a time,
%   through did2.convert.v1_to_v2 at TargetVersion V_eta -- where the body is
%   tagged schema_version 'did_v2' and is therefore short-circuited
%   (isAlreadyTarget) to validate, the same footing Path-S
%   and ensembleMembership use for minted bodies.
%
%   THE LABEL'S id IS PRESERVED, so the replacement supersedes the passthrough
%   rather than joining it: two documents with one id is not a state this
%   database has a meaning for. The passthrough is removed only for labels whose
%   replacement actually came back out of the re-fold.
%
%   ONE AT A TIME, AND REVERTIBLE, ON PURPOSE: a re-fold that
%   QUARANTINES must not replace a passthrough that validated. Trading a
%   non-gating passthrough for a gating quarantine is the `epochfiles_ingested`
%   regression (2,484 documents) and the reverted distance_metadata endpoint
%   relation (a quarantine turned into 4,156 orphans).
%
%   WHAT IT WILL NOT DO: attribute the E. coli half. Three of the seven
%   `ndi.document('imageStack'...)` sites in +setup/+conv/+haley/doImport.m
%   (:789 :811 :827) set `document_id` only -- those images are of bacterial
%   patches on plates and the session has no subject -- so their labels resolve
%   to a referent with nothing to inherit. They are COUNTED
%   (`blocked_target_has_no_subject`, split by referent class) and left passing
%   through. Whether such a document ever gets a subject is a team modelling
%   call, not a migration operation.
    report = [];
    docs = convertResult.migrated;
    if isempty(docs)
        return;
    end
    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    [plan, report] = ndi.migrate.internal.ontologyLabelSubjects(structs);

    % Fold outcomes belong to the same instrument, so they are initialised
    % unconditionally -- a field that appears only on the success path is a
    % counter that cannot report a zero.
    report.labels_planned      = numel(plan);
    report.labels_replaced     = 0;
    report.refold_quarantined  = 0;
    report.changed             = false;
    % [an image's label is its variable] (Jess Haley, 2026-12-11) and
    % [labelled masks migrate; maps wait for the dataset map] (2026-12-12): a
    % label whose image took it as its variable is consumed
    % (ontologyLabelSubjects REPORT.consumed_ids)
    if ~isempty(report.consumed_ids)
        kept = {};
        for k = 1:numel(convertResult.migrated)
            d = convertResult.migrated{k};
            if ndi.migrate.internal.isOntologyLabelClass(d.className()) ...
                    && any(strcmp(char(did2.document.idOf(d.toStruct())), report.consumed_ids))
                continue;
            end
            kept{end+1} = d; %#ok<AGROW>
        end
        convertResult.migrated = kept;
        convertResult.summary = recountSummary(convertResult);
        report.changed = true;
    end
    if isempty(plan)
        return;
    end

    replacedIds = {};
    newDocs = {};
    for k = 1:numel(plan)
        try
            % the observation and its `derived_from` relation (did-schema
            % #88) fold together: either both land or the label stays
            sub = did2.convert.v1_to_v2([{plan(k).body}, plan(k).related], ...
                'Validate',      options.Validate, ...
                'SchemaCache',   options.SchemaCache, ...
                'TargetVersion', options.TargetVersion, ...
                'Verbose',       false);
        catch
            report.refold_quarantined = report.refold_quarantined + 1;
            continue;   % REVERT: keep the passthrough
        end
        if ~isempty(sub.quarantine) || isempty(sub.migrated)
            report.refold_quarantined = report.refold_quarantined + 1;
            continue;   % REVERT
        end
        replacedIds{end+1} = plan(k).source_id; %#ok<AGROW>
        newDocs = [newDocs, sub.migrated]; %#ok<AGROW>
        report.labels_replaced = report.labels_replaced + 1;
    end

    if isempty(replacedIds)
        return;
    end

    kept = {};
    for k = 1:numel(convertResult.migrated)
        d = convertResult.migrated{k};
        if ndi.migrate.internal.isOntologyLabelClass(d.className()) ...
                && any(strcmp(did2.document.idOf(d), replacedIds))
            continue;   % superseded by the term_observation carrying its id
        end
        kept{end+1} = d; %#ok<AGROW>
    end
    convertResult.migrated = [kept, newDocs];
    convertResult.summary = recountSummary(convertResult);
    report.changed = true;
end

function [convertResult, report] = resolveStrainAssembly(convertResult, options)
%RESOLVESTRAINASSEMBLY V_eta second pass: assemble the unattached `openminds`
%   Strain documents into strain entities (did-schema #88: `entity`, type
%   `strain`) with their ids PRESERVED, turning the Species /
%   GeneticStrainType fragment documents they reference into assertions about
%   the strain and `backgroundStrain` into `derived_from` relations. A second
%   pass because those values live in OTHER documents, reachable only through
%   the `ndi://` / `openminds_#` links a single-document migrator cannot follow.
%
%   Id preservation is load-bearing rather than tidy: `ontologyTableRow`'s
%   `bacteriaStrain` column holds the strain document's id as a plain string
%   (haley/doImport.m:164,734), so nothing would flag a re-mint. No
%   `instance_of` is minted here: what is an instance of these strains is
%   minted by the pass that reads those rows.
    report = [];
    docs = convertResult.migrated;
    if isempty(docs)
        return;
    end
    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    [kept, minted, report] = ndi.migrate.internal.strainAssembly(structs);
    if ~report.changed
        return;
    end
    keptDocs = cell(1, numel(kept));
    for k = 1:numel(kept)
        keptDocs{k} = did2.document(kept{k});
    end
    convertResult.migrated = keptDocs;
    sub = did2.convert.v1_to_v2(minted, ...
        'Validate', options.Validate, ...
        'SchemaCache', options.SchemaCache, ...
        'TargetVersion', options.TargetVersion, ...
        'Verbose', false);
    convertResult.migrated = [convertResult.migrated, sub.migrated];
    convertResult.quarantine = [convertResult.quarantine, sub.quarantine];
    convertResult.summary = recountSummary(convertResult);
end

function [convertResult, report] = resolveSubjectStrainAssembly(convertResult, bodies, options)
%RESOLVESUBJECTSTRAINASSEMBLY V_eta second pass (#78): the openminds_subject
%   half of the strain family -- one deduplicated strain entity per distinct
%   strain (did-schema #88), the subject an `instance_of` it in place of its
%   strain assertion, the pedigree as `derived_from` relations, the `genetic
%   strain type` assertion moved onto the strain, and the duplicate `species`
%   assertion dropped.
%
%   IT TAKES `bodies`, and that argument is why the pass is NDI-side rather
%   than a preference. Pass 1 keeps only `subject_id` on the emitted
%   `term_assertion` (did2.convert.migrators_j.openminds_subject:52), so the
%   `openminds_#` links, the `backgroundStrain` strings and the fragment
%   documents' contents are ALL unreachable from convertResult.migrated. Every
%   DID-side pass is f(result, options) and `result` carries migrated /
%   quarantine / summary and never the did_v1 bodies -- the same contract fact
%   imagedEntitySubjects is NDI-side for.
%
%   ndi.migrate.internal.subjectStrainAssembly does the whole decision (pure
%   struct logic, no converter, no schema). This wrapper does the two things
%   that need the converter: rewrap the survivors (whose edges changed) and
%   fold the minted `strain` bodies through did2.convert.v1_to_v2 at
%   TargetVersion V_eta, where they are tagged schema_version 'did_v2' and are
%   therefore short-circuited (isAlreadyTarget) to
%   validate, the same footing Path-S, ensembleMembership and (4) use.
%
%   REPORT is [] when the pass did not run (no documents, or no bodies to read
%   -- the already-migrated fast path hands back migrated bodies, in which case
%   the report's own `v1_openminds_subject_bodies` is 0 and says so). Otherwise
%   it carries its denominators first. REPORT.changed gates the rebuild.
%
%   A MINTED STRAIN THAT QUARANTINES DOES NOT UNDO THE RELATIONS, and that is
%   deliberate rather than overlooked: the strain ids are minted here, so a
%   quarantined strain leaves `instance_of` / `derived_from` relations naming a
%   document that is not in the migrated set -- an ORPHAN, which the gate at
%   the end of ndi.migrate.local
%   counts and which is exactly the loud failure wanted. The alternative,
%   silently dropping the edges, would leave a green run with the work
%   undone. did2.convert.v1_to_v2's quarantine list is carried onto
%   convertResult so the reason travels with it.
    report = [];
    docs = convertResult.migrated;
    if isempty(docs) || isempty(bodies)
        return;
    end
    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    [kept, minted, report] = ...
        ndi.migrate.internal.subjectStrainAssembly(bodies, structs);
    if ~report.changed
        return;
    end
    keptDocs = cell(1, numel(kept));
    for k = 1:numel(kept)
        keptDocs{k} = did2.document(kept{k});
    end
    convertResult.migrated = keptDocs;
    if ~isempty(minted)
        sub = did2.convert.v1_to_v2(minted, ...
            'Validate',      options.Validate, ...
            'SchemaCache',   options.SchemaCache, ...
            'TargetVersion', options.TargetVersion, ...
            'Verbose',       false);
        convertResult.migrated = [convertResult.migrated, sub.migrated];
        convertResult.quarantine = [convertResult.quarantine, sub.quarantine];
    end
    convertResult.summary = recountSummary(convertResult);
end

function [convertResult, report] = resolveDatasetEntitiesPass(convertResult, options, contextSessionIds)
%RESOLVEDATASETENTITIESPASS V_eta second pass: finalize the dataset entity
%   layer -- ONE canonical `dataset` per dataset id, and no
%   `migrated_session_membership` edge pointing at a session that is not here.
%
%   STATUS: WIRED 2026-08-10, NEVER EXECUTED (no MATLAB in the container this
%   was written in). Read the divergence it closes in this file's header.
%
%   THE PASS ITSELF IS DID-SIDE and unchanged --
%   did2.convert.resolveDatasetEntities, the same function the three DID call
%   sites call. That is the point: a second implementation here would be the
%   divergence again, one layer down. This wrapper exists only to (a) put the
%   call in its own try/catch like every sibling and (b) MEASURE it, because
%   the DID pass returns no report and a pass with no report is the defect
%   this whole exercise is about -- work that looks done because nothing
%   measures it.
%
%   REPORT is [] when the pass did not run (no documents), and otherwise
%   carries its denominator FIRST (documents_inspected) followed by the
%   before/after census of the only two things the pass can change. Both sides
%   are counted here rather than inside the pass, so a zero drop is
%   distinguishable from a pass that read nothing: `dataset_entities_before`
%   equal to `distinct_dataset_ids` means there was nothing to dedup, while
%   both being 0 means this dataset has no dataset-level source documents at
%   all. Those are different facts and a single "dropped: 0" cannot tell them
%   apart.
%
%   NOTHING IS MINTED, so unlike the minting sub-passes there is no v1_to_v2
%   re-fold: the pass only removes documents, and the survivors were validated
%   on the way in. did2.convert.resolveDatasetEntities recounts
%   `result.summary` itself.
    report = [];
    docs = convertResult.migrated;
    if isempty(docs)
        return;
    end
    before = datasetLayerCensus(docs);
    % sessions another shard holds (ndi.migrate.local 'SessionContext'):
    % named only when there are some, so a whole-dataset run calls the pass
    % exactly as before
    contextArgs = {};
    if nargin > 2 && ~isempty(contextSessionIds)
        contextArgs = {'ContextIds', contextSessionIds};
    end
    convertResult = did2.convert.resolveDatasetEntities(convertResult, ...
        'Validate',      options.Validate, ...
        'SchemaCache',   options.SchemaCache, ...
        'TargetVersion', options.TargetVersion, contextArgs{:});
    after = datasetLayerCensus(convertResult.migrated);

    report = struct();
    report.documents_inspected        = before.documents;   % denominator first
    report.documents_kept             = after.documents;
    report.dataset_entities_before    = before.dataset_entities;
    report.distinct_dataset_ids       = before.distinct_dataset_ids;
    report.dataset_entities_after     = after.dataset_entities;
    report.reference_datasets_before  = before.reference_datasets;
    report.reference_datasets_after   = after.reference_datasets;
    report.membership_edges_before    = before.membership_edges;
    report.membership_edges_after     = after.membership_edges;
    report.duplicate_datasets_dropped = ...
        before.dataset_entities - after.dataset_entities;
    report.membership_edges_dropped   = ...
        before.membership_edges - after.membership_edges;
    report.changed = report.documents_kept ~= report.documents_inspected;
end

function c = datasetLayerCensus(docs)
%DATASETLAYERCENSUS The two things did2.convert.resolveDatasetEntities can
%   change, counted over a document set: `dataset` entities (with how many
%   DISTINCT ids they carry, which is what a clean layer would leave one each
%   of) and `migrated_session_membership` relations.
%
%   `migrated_session_membership` is a base.name SENTINEL, not a class --
%   the edge's class is `directed_relation` and the name is what
%   did2.convert.migrators_j.private.jEntityRelation stamps on it
%   (jEntityRelation.m:3,22) so this pass can find it. Matching on the class
%   alone would count every entity-layer edge in the batch.
%
%   A REFERENCE dataset is not counted as a `dataset` entity but on its own
%   (`reference_datasets`): a Data Set entity something in DOCS was derived
%   from, that no document names as its session and nothing is included in,
%   such as a gene list's genome annotation or assembly (Decided by Jess
%   Haley, 2026-11-07, did-schema did_v2_go_forward_class_audit.md
%   [gene-list history entities]). The rule is ndi.v2.referenceDatasets, the
%   one DID-matlab's did2.convert.migrationRecord applies (#420).
    c = struct('documents', numel(docs), 'dataset_entities', 0, ...
        'distinct_dataset_ids', 0, 'membership_edges', 0, 'reference_datasets', 0);
    reference = ndi.v2.referenceDatasets(docs);
    % did-schema #88: a dataset is an `entity` of type `dataset`, and a
    % session's membership is an `included_in` relation; the pre-#88 class
    % name and base.name sentinel are read too -- the same two tests
    % did2.convert.resolveDatasetEntities applies (isDatasetEntity,
    % isMembership), so the census counts what the pass acts on.
    seenIds = {};
    for k = 1:numel(docs)
        cls = docs{k}.className();
        isDataset = strcmp(cls, 'dataset');
        if ~isDataset && strcmp(cls, 'entity')
            t = [];
            try
                t = ndi.v2.blockOf(ndi.v2.props(docs{k}), 'entity', 'type', []);   % either layout
            catch
            end
            isDataset = ~isempty(t) && ndi.v2.vocabIs('entity_type', t, 'dataset');   % by node (L2)
        end
        isMembership = false;
        if strcmp(cls, 'directed_relation')
            isMembership = strcmp(safeDocGet(docs{k}, 'base.name'), ...
                'migrated_session_membership');
            if ~isMembership
                r = [];
                try
                    r = ndi.v2.blockOf(ndi.v2.props(docs{k}), 'directed_relation', 'relation', []);   % either layout
                catch
                end
                isMembership = ~isempty(r) && ndi.v2.vocabIs('relation', r, 'included_in');   % by node (L1)
            end
        end
        if isDataset && any(strcmp(char(did2.document.idOf(docs{k})), reference))
            c.reference_datasets = c.reference_datasets + 1;
        elseif isDataset
            c.dataset_entities = c.dataset_entities + 1;
            id = char(did2.document.idOf(docs{k}));
            if ~isempty(id) && ~any(strcmp(id, seenIds))
                seenIds{end+1} = id; %#ok<AGROW>
            end
        elseif isMembership
            c.membership_edges = c.membership_edges + 1;
        end
    end
    c.distinct_dataset_ids = numel(seenIds);
end

function v = safeDocGet(doc, path)
%SAFEDOCGET doc.get(PATH) as char, '' when the field is absent.
    v = '';
    try
        v = char(doc.get(path));
    catch
    end
end

function [convertResult, report] = resolveEpochAnchorFold(convertResult, ...
    epochMintReport, options, bathAnchors)
%RESOLVEEPOCHANCHORFOLD V_eta second pass: re-point the documents a bath or a
%   stimulus presentation anchored to the session's one shared time at the
%   time of the `epoch` documents did2.convert.epochMint just minted.
%
%   ndi.migrate.internal.epochAnchorFold does the RESOLUTION (pure struct logic,
%   no converter, no schema, no database) and returns a plan carrying a ready
%   V_eta body per re-pointed document. This function does the FOLD, ONE AT A TIME
%   and REVERTIBLY, through did2.convert.v1_to_v2 -- the same footing
%   resolveOntologyLabelSubjects, Path-S and ensembleMembership use, and for the
%   same reason: a re-fold that QUARANTINES must not replace a document that
%   validated. Trading a non-gating passthrough for a gating quarantine is the
%   `epochfiles_ingested` regression (2,484 documents) all over again.
%
%   THE id IS PRESERVED, so every edge naming a re-pointed document keeps
%   resolving to it. The replacement supersedes the document rather than
%   joining it.
    report = [];
    if ~strcmp(options.TargetVersion, 'did_v2')
        return;     % the time model exists only in did_v2
    end
    docs = convertResult.migrated;
    if isempty(docs)
        return;
    end

    % The index is epochMint's, not a re-derivation. If epochMint did not run,
    % or ran and minted nothing, the fold refuses everything and says so with a
    % denominator rather than silently doing nothing.
    epochIndex = struct('session_id', {}, 'local_identifier', {}, ...
                        'epoch_document_id', {});
    if isstruct(epochMintReport) && isfield(epochMintReport, 'epoch_index')
        epochIndex = epochMintReport.epoch_index;
    end

    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    if nargin < 4 || isempty(bathAnchors)
        bathAnchors = struct('anchor_id', {}, 'session_id', {}, ...
            'epoch_string', {}, 'epoch_clock', {});
    end
    [plan, report] = ndi.migrate.internal.epochAnchorFold(structs, epochIndex, ...
        bathAnchors);

    % Fold outcomes belong to the same instrument, so they are initialised
    % unconditionally -- a field that appears only on the success path is a
    % counter that cannot report a zero.
    report.anchors_refolded   = 0;
    report.refold_quarantined = 0;
    report.folded             = false;
    report.refolded_ids       = {};
    report.carry_rows         = struct('id', {}, 'row', {}, 'dependency', {});
    % THE TIME MODEL'S CARRIES (epochAnchorFold REPORT.carry): each bath
    % ([a bath on an epoch names the epoch's time on its clock], R4,
    % carry-157) and each stimulus presentation ([a presentation with no
    % epoch time on its clock is carried], Jess Haley, 2026-12-03, carry-196)
    % whose epoch holds no one time on its clock is carried whole as v1, in
    % place of the documents made from it, as DID-matlab's epochMint carries a
    % deferred bath (bathOnEpochTimes); never left on the session's time
    [convertResult, report] = carryOnNoEpochTime(convertResult, report);
    if isempty(plan)
        return;
    end

    replacedIds = {};
    newDocs = {};
    for k = 1:numel(plan)
        try
            sub = did2.convert.v1_to_v2({plan(k).body}, ...
                'Validate',      options.Validate, ...
                'SchemaCache',   options.SchemaCache, ...
                'TargetVersion', options.TargetVersion, ...
                'Verbose',       false);
        catch
            report.refold_quarantined = report.refold_quarantined + 1;
            continue;   % REVERT: keep the document as it was
        end
        if ~isempty(sub.quarantine) || isempty(sub.migrated)
            report.refold_quarantined = report.refold_quarantined + 1;
            continue;   % REVERT
        end
        replacedIds{end+1} = plan(k).source_id; %#ok<AGROW>
        newDocs = [newDocs, sub.migrated]; %#ok<AGROW>
        report.anchors_refolded = report.anchors_refolded + 1;
    end
    report.refolded_ids = replacedIds;
    % [many onsets are data] (epochAnchorFold REPORT.onsets): a document whose
    % re-fold quarantined keeps its pass-1 body, so its onsets were not
    % shifted after all
    if isfield(report, 'onsets') && isstruct(report.onsets) ...
            && ~isempty(report.onsets.shifted_ids)
        reverted = setdiff(report.onsets.shifted_ids, replacedIds);
        report.onsets.shifted = report.onsets.shifted - numel(reverted);
        report.onsets.unshifted_refold_reverted = ...
            report.onsets.unshifted_refold_reverted + numel(reverted);
        report.onsets.shifted_ids = intersect(report.onsets.shifted_ids, ...
            replacedIds, 'stable');
    end

    if isempty(replacedIds)
        return;
    end

    kept = {};
    for k = 1:numel(convertResult.migrated)
        d = convertResult.migrated{k};
        if any(strcmp(did2.document.idOf(d), replacedIds))
            % superseded by the document re-pointed at its epoch's time, id
            % preserved (epochAnchorFold; the time model, did-schema #449)
            continue;
        end
        kept{end+1} = d; %#ok<AGROW>
    end
    convertResult.migrated = [kept, newDocs];
    convertResult.summary = recountSummary(convertResult);
    report.folded = true;
end

function [convertResult, report] = carryOnNoEpochTime(convertResult, report)
%CARRYONNOEPOCHTIME The baths and presentations epochAnchorFold could not place
%   on their epoch's time, carried whole as v1 (REPORT.carry ->
%   REPORT.carry_rows, read by secondPassCarryRows). A document that names a
%   carried presentation (its control calculations) is carried by the final
%   sweep ([dependents of a carried document carry], carry-064).
%   carry-register: carry-157, carry-196
    if ~isfield(report, 'carry') || isempty(report.carry)
        return;
    end
    drop = {};
    for k = 1:numel(report.carry)
        drop = [drop, report.carry(k).document_ids]; %#ok<AGROW>
    end
    kept = {};
    for k = 1:numel(convertResult.migrated)
        d = convertResult.migrated{k};
        try
            id = char(did2.document.idOf(d));
        catch
            id = '';
        end
        if ~isempty(id) && any(strcmp(drop, id))
            continue;   % the bath's assembled documents give way to its v1 document
        end
        kept{end+1} = d; %#ok<AGROW>
    end
    for k = 1:numel(report.carry)
        c = report.carry(k);
        % the two rows the fold cites: a bath, carry-157; a presentation, carry-196
        assert(any(strcmp(c.row, {'carry-157', 'carry-196'})), ...
            'NDI:migrate:local:unknownCarryRow', 'epochAnchorFold cited %s', c.row);
        v1 = c.v1_body;
        if isfield(v1, 'document_class') && isstruct(v1.document_class)
            v1.document_class.schema_version = 'did_v1';
        end
        kept{end+1} = did2.document(v1); %#ok<AGROW>
        report.carry_rows(end+1) = struct('id', c.bath_id, 'row', c.row, 'dependency', '');
        did2.convert.migrationReport('carried', c.bath_id, c.v1_class, c.row, c.note);
    end
    convertResult.migrated = kept;
    convertResult.summary = recountSummary(convertResult);
end

function out = mergeAnchorFoldReports(a, b)
%MERGEANCHORFOLDREPORTS The epoch anchor fold's report of the presentations
%   (A) and of the baths (B, the step after resolveEpochProbemap) as one: a
%   count is the sum of the two (documents_inspected and the epoch index's
%   counts, which each call reads in full, the larger), a flag is either's,
%   a list is both in order; the onsets block is A's (see below).
%   A report that is not a struct (the step did not run) is the other.
    if ~isstruct(a) || isempty(a)
        out = b;
        return;
    end
    if ~isstruct(b) || isempty(b)
        out = a;
        return;
    end
    out = a;
    whole = {'documents_inspected', 'documents_unreadable', 'epoch_index_rows', ...
        'epoch_index_pairs_usable'};
    f = fieldnames(b);
    for k = 1:numel(f)
        name = f{k};
        v = b.(name);
        if ~isfield(out, name)
            out.(name) = v;
            continue;
        end
        w = out.(name);
        if any(strcmp(name, whole)) && isnumeric(v) && isnumeric(w)
            out.(name) = max(w, v);
        elseif islogical(v) && isscalar(v) && islogical(w) && isscalar(w)
            out.(name) = w || v;
        elseif isnumeric(v) && isscalar(v) && isnumeric(w) && isscalar(w)
            out.(name) = w + v;
        elseif strcmp(name, 'onsets')
            % A's: the presentations carry the onset covariates, and each
            % call counts every document holding them, so the bath call
            % would count the presentations' a second time (as not
            % re-pointed); a bath holds none
            out.(name) = w;
        elseif (isstruct(v) || iscell(v)) && strcmp(class(v), class(w))
            out.(name) = [reshape(w, 1, []), reshape(v, 1, [])];
        end
    end
end

function printOnsetOffsets(report)
%PRINTONSETOFFSETS The [many onsets are data] report line (Jess Haley,
%   2026-11-30, did-schema did_v2_go_forward_class_audit.md; tracked in
%   Waltham-Data-Science/did-schema#306): onset and offset covariates made
%   offsets in seconds from the start of the time their document names
%   (ndi.migrate.internal.epochAnchorFold REPORT.onsets), denominator first.
    if ~isstruct(report) || ~isfield(report, 'onsets') || ~isstruct(report.onsets)
        fprintf(['[migrate step]   onset/offset covariates as offsets from their ' ...
            'time''s start: not measured (the epoch anchor fold reported nothing)\n']);
        return;
    end
    o = report.onsets;
    fprintf(['[migrate step]   onset/offset covariates as offsets from their time''s ' ...
        'start: of %d document(s) inspected, %d carry them; shifted %d, start ' ...
        'already 0 %d; left unshifted: no start %d, date clock %d, value not a ' ...
        'number %d, refused (left on the session''s time) %d, carried as v1 %d, ' ...
        'not re-pointed %d, re-fold quarantined %d\n'], ...
        report.documents_inspected, o.documents_with_onset_covariates, o.shifted, ...
        o.start_zero, o.unshifted_no_start, o.unshifted_date_clock, ...
        o.unshifted_unreadable, o.unshifted_refused, o.unshifted_carried, ...
        o.unshifted_not_repointed, o.unshifted_refold_reverted);
end

function rows = anchorRows(a)
%ANCHORROWS An anchor list as the struct array epochAnchorFold reads ([] -> 0x0).
    % `document_ids`: the documents that name the anchor, which the time
    % model re-points instead of moving its shared session time
    % (epochAnchorFold; {} when not given)
    % `v1_body`: a bath's v1 document, which the time model carries as v1
    % when its epoch holds no time on its clock (epochAnchorFold, carry-157)
    % `clock_owner_id`: whose clock a presentation's or a bath's row states
    % (its stimulator's acquisition system; '' when not known)
    rows = struct('anchor_id', {}, 'session_id', {}, 'epoch_string', {}, ...
        'epoch_clock', {}, 'document_ids', {}, 'v1_body', {}, 'clock_owner_id', {});
    for k = 1:numel(a)
        ids = {};
        if isfield(a, 'document_ids') && ~isempty(a(k).document_ids)
            ids = reshape(cellstr(a(k).document_ids), 1, []);
        end
        v1 = [];
        if isfield(a, 'v1_body'); v1 = a(k).v1_body; end
        owner = '';
        if isfield(a, 'clock_owner_id') && ~isempty(a(k).clock_owner_id)
            owner = char(a(k).clock_owner_id);
        end
        rows(end+1) = struct('anchor_id', char(a(k).anchor_id), ...
            'session_id', char(a(k).session_id), ...
            'epoch_string', char(a(k).epoch_string), ...
            'epoch_clock', char(a(k).epoch_clock), 'document_ids', {ids}, ...
            'v1_body', v1, 'clock_owner_id', owner); %#ok<AGROW>
    end
end

function report = tallyPresentationAnchors(report, presentationAnchors, foldReport)
% (the caller reports anchors_left_on_session > 0 as a defect: [epoch-less
% presentations carry] predicted each of them foldable)
%TALLYPRESENTATIONANCHORS After resolveEpochAnchorFold: how many presentation
%   anchors were re-pointed at their epoch, and how many stayed on their
%   session ([presentation anchored to its epoch], Jess Haley, 2026-10-27).
    if ~isstruct(report) || ~isfield(report, 'epoch_anchor') ...
            || ~isstruct(report.epoch_anchor)
        return;
    end
    refolded = {};
    if isstruct(foldReport) && isfield(foldReport, 'refolded_ids')
        refolded = foldReport.refolded_ids;
    end
    n = 0;
    % carried as v1 (the time model, carry-196): neither re-pointed nor left
    carried = {};
    if isstruct(foldReport) && isfield(foldReport, 'carry') && ~isempty(foldReport.carry)
        carried = [foldReport.carry.document_ids];
    end
    c = 0;
    for k = 1:numel(presentationAnchors)
        ids = {};
        if isfield(presentationAnchors, 'document_ids'); ids = presentationAnchors(k).document_ids; end
        if ~isempty(ids) && all(ismember(cellstr(ids), carried))
            c = c + 1;
            continue;
        end
        n = n + (any(strcmp(presentationAnchors(k).anchor_id, refolded)) ...
            || any(ismember(cellstr(ids), refolded)));
    end
    report.epoch_anchor.anchors_refolded = n;
    report.epoch_anchor.anchors_carried = c;
    report.epoch_anchor.anchors_left_on_session = numel(presentationAnchors) - n - c;
end

function [convertResult, report] = resolveSoftwareDedup(convertResult)
%RESOLVESOFTWAREDEDUP V_eta second pass: merge the duplicate `software` entities
%   pass 1 could not avoid minting, and retarget the edges of the ones removed.
%
%   The signed model says the entity is "deduplicated by name+version"
%   (DID-schema V_eta_tenet_audit.md:10). A single-document migrator cannot do
%   that half -- it sees one source document and cannot know another already
%   minted the same program -- so every consuming document mints its own and
%   this pass merges them with the whole body set in hand, the same shape as
%   ndi.migrate.internal.pathSPromotion's find-or-create + edge retarget.
%
%   NOTHING IS MINTED here, so unlike the other sub-passes there is no
%   v1_to_v2 re-fold -- and therefore no OPTIONS argument, which is why this
%   signature is one shorter than its siblings'. Every surviving body was
%   already in convertResult and already validated; the bodies whose edges were
%   retargeted are simply rewrapped, exactly as resolvePathS rewraps its own
%   retargeted survivors.
%
%   REPORT is [] when the pass did not run (no documents), and otherwise
%   carries its denominators first -- documents_inspected and edges_examined --
%   so a zero merge count is distinguishable from a pass that read nothing.
%   See ndi.migrate.internal.softwareDedup for the merge key, the pinning rule
%   that protects id-preserved entities, and the cross-session merge it
%   MEASURES but deliberately does not perform.
    report = [];
    docs = convertResult.migrated;
    if isempty(docs)
        return;
    end
    % PROGRESS (instrumentation only, VH-Lab/NDI-matlab#1442): each phase's
    % start and time, so a run cut off in here says which phase it was in.
    tPhase = tic;
    migrateProgress('softwareDedup: toStruct of %d document(s): start', numel(docs));
    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    migrateProgress('softwareDedup: toStruct done in %.1f s; merge: start', toc(tPhase));
    tPhase = tic;
    [kept, report] = ndi.migrate.internal.softwareDedup(structs);
    migrateProgress('softwareDedup: merge done in %.1f s (%d kept of %d)', ...
        toc(tPhase), numel(kept), numel(structs));
    if ~report.changed
        return;
    end
    tPhase = tic;
    keptDocs = cell(1, numel(kept));
    for k = 1:numel(kept)
        keptDocs{k} = did2.document(kept{k});
    end
    convertResult.migrated = keptDocs;
    convertResult.summary = recountSummary(convertResult);
    migrateProgress('softwareDedup: rewrap of %d document(s) done in %.1f s', ...
        numel(keptDocs), toc(tPhase));
end

function [convertResult, report, presentationAnchors, eventPlans] = resolveStimulusPresentations(convertResult, bodies, options, resolver, ndiDir)
%RESOLVESTIMULUSPRESENTATIONS V_eta second pass: DECOMPOSE each legacy
%   stimulus_presentation into the did-schema #88 stimulus shape -- one
%   standalone `method` document per distinct stimulus (a recipe:
%   {term, parameters}) plus ONE `manipulation` (value kind `item`) whose `item` value is the
%   playlist into them (V_eta_method_plan.md, TEAM-SIGN-OFF [method]
%   2026-10-21; `item` replaces `timed_sequence`, V_eta_study_plan.md).
%
%   The pass-1 converter passes stimulus_presentation through (the animal is
%   only knowable from the whole body set); here it is decomposed. The
%   manipulation PRESERVES the presentation's id, so every inbound reference
%   resolves to it. A presentation the guard refuses is left as v1 with its
%   reason; one with no resolvable animal becomes a standalone item.
%
%   SEVERAL ANIMALS (Jess Haley, 2026-10-21, stimulus plan decision 2): a
%   presentation whose response or epoch route resolves to several animals
%   becomes ONE manipulation of its session's COHORT with `distributive`
%   true. The cohort is minted here once per session -- a `group` entity
%   whose members (`member_of`) are the animals recorded in that session plus
%   any the presentations resolved to -- and reused by every presentation in
%   the session (ndi.migrate.internal.sessionCohort). Stimulator links that
%   lead to different animals are refused (decision 4).
%
%   NO SUBJECT (Jess Haley, 2026-10-21, "a"): a presentation with no
%   response, no element in its session-epoch and no animal behind its
%   stimulator becomes a standalone `item` (id preserved, no manipulation,
%   no subject claim) instead of staying v1. Counted as `standalone_items`.
%
%   TIME. Each manipulation is anchored "during the session" by
%   did2.convert.mintSessionDuring (the lightsheet decision, Jess 2026-10-14,
%   option A).
%
%   TRIAL TIMES (Decided by Jess Haley, 2026-10-22 [presentation times from
%   the file]). Each presentation's onsets and offsets are read from its v1
%   presentation_time.bin when the bytes are on this computer
%   (ndi.migrate.internal.v1AttachedFile: <NDIDIR>/files/<uid>, else the
%   recorded location), else from the deprecated inline block, else none; the
%   file stays attached to the v2 document. REPORT.timing counts each source
%   against the presentations folded.
%
%   CONTROL (Jess Haley, 2026-10-22, [control as covariate]): each v1
%   control_stimulus_ids is handed to its presentation's fold and becomes the
%   `control condition` covariate of the item value. [control pairing is a
%   calculation] (Jess Haley, 2026-10-26) amends it: the record itself becomes
%   a `calculation` (the per-trial pairing, id preserved, so inbound input_id
%   edges keep resolving) when the fold can place all of it, and otherwise
%   stays as it is and is carried as v1 (stimulusPresentationToItem, CONTROL
%   PAIRING). The report counts each, against control_records_read.
%   [second pass reads control stimuli from v1] (Jess Haley, 2026-10-27): the
%   records are read from the ORIGINAL v1 bodies
%   (ndi.migrate.internal.controlRecordsByPresentation; REPORT.control_v1),
%   not from pass 1's output, so DID-matlab can move the class to its raw-v1
%   path.
%
%   EPOCH ANCHOR. Decided by Jess Haley, 2026-10-27 [presentation anchored
%   to its epoch] (option a, no new field): the manipulation's time reference
%   is anchored to the entity of the epoch the presentation was in. The epoch
%   entities are minted after this pass (did2.convert.epochMint), so each
%   manipulation keeps its "during the session" anchor here and
%   PRESENTATIONANCHORS names it with the presentation's (session, epoch
%   string, clock) (ndi.migrate.internal.presentationEpochAnchors);
%   resolveEpochAnchorFold re-points it at the epoch, as it does a bath's.
%   REPORT.epoch_anchor counts them; one the fold refuses stays on its
%   session and is counted as anchors_left_on_session.
%
%   EPOCH-LESS PRESENTATIONS CARRY. Decided by Jess Haley, 2026-10-27
%   [epoch-less presentations carry]: a presentation whose manipulation the
%   epoch anchor fold would refuse -- no epoch is minted for its (session,
%   epoch string), or its stimulator's clock for the epoch is no_time,
%   inherited or unknown -- is carried whole as v1 with its register row,
%   not written anchored to the session. This pass runs before epochMint, so
%   it decides from ndi.migrate.internal.expectedEpochPairs (epochMint's own
%   rules over the batch less the presentations); ndi.migrate.local checks
%   the fold afterwards and reports a presentation it still refused as a
%   defect (secondPassErrors). REPORT.epoch_carried counts the carries by
%   reason. A presentation that names no epoch at all keeps its session
%   anchor (counted in REPORT.epoch_anchor.no_epoch_string).
%
%   `visual_grating`, `visual_grating_manipulation`, `timed_sequence` and
%   `timed_sequence_manipulation` are gone from #88; nothing here emits them.
    report = newStimulusSequenceReport();
    % [presentation setup and events placed] (b): the stimevents of each
    % manipulation, for resolveStimulatorEvents after the epoch fold
    eventPlans = emptyStimulusEventPlans();
    presentationAnchors = struct('anchor_id', {}, 'session_id', {}, ...
        'epoch_string', {}, 'epoch_clock', {});
    manipEpochs = struct('session_id', {}, 'epoch_string', {}, 'epoch_clock', {}, ...
        'v1_body', {}, 'clock_owner_id', {});
    % [epoch-less presentations carry]: the pairs epochMint will mint, from
    % the batch without the presentations this pass consumes
    batchStructs = {};
    for k = 1:numel(convertResult.migrated)
        d = convertResult.migrated{k};
        % the presentations, and the ingested stimulus files that become
        % their bodies, are consumed before epochMint reads the batch
        if any(strcmp(d.className(), {'stimulus_presentation', ...
                'daqmetadatareader_epochdata_ingested'}))
            continue;
        end
        batchStructs{end+1} = d.toStruct(); %#ok<AGROW>
    end
    [expectedPairs, report.epoch_prediction] = ...
        ndi.migrate.internal.expectedEpochPairs(batchStructs);
    clear batchStructs;
    if nargin < 5
        ndiDir = '';
    end
    if nargin < 4 || isempty(resolver)
        % the caller's resolver (built from the same BODIES) when it has one
        resolver = ndi.migrate.internal.bodyResolver(bodies);
    end
    bodies = decodeBodies(bodies);
    report.bodies_read = numel(bodies);

    % THE HARTLEY HALF, BUILT ONCE FOR THE WHOLE SESSION (the basis is a
    % property of the session, shared by every presentation that plays it).
    [hartleyMethods, hartleyByPresentation, report.hartley] = ...
        ndi.migrate.internal.hartleyBasisGratings(bodies);

    % The session cohorts, minted lazily: one id per session, its members
    % accumulated over every distributive presentation in it.
    cohortIds = containers.Map('KeyType', 'char', 'ValueType', 'char');
    cohortMembers = containers.Map('KeyType', 'char', 'ValueType', 'any');
    % each cohort's contributors: the timestamps and ids of the distributive
    % presentations that made it, so its creation timestamp is chosen from
    % them by content once all are read (ndi.migrate.internal.earliestByContent)
    cohortStamp = containers.Map('KeyType', 'char', 'ValueType', 'any');
    cohortIdFor = @(sid) cohortIdOf(cohortIds, sid);

    usedShared = containers.Map('KeyType', 'char', 'ValueType', 'logical');
    % THE CONTROL RECORDS, by presentation. Decided by Jess Haley, 2026-10-22
    % [control as covariate] (did-schema V_eta_stimulus_response_model_plan.md):
    % a v1 control_stimulus_ids becomes the `control condition` covariate of
    % its presentation's item value and NO v2 document of its own; responses
    % then point at the presentation only (its id is stripped from their
    % input_id below). See ndi.migrate.internal.stimulusPresentationToItem.
    %
    % READ FROM v1. Decided by Jess Haley, 2026-10-27 [second pass reads
    % control stimuli from v1]: the records are the ORIGINAL v1 documents
    % (BODIES), not pass 1's output, so DID-matlab can move the class to its
    % raw-v1 path. Pass 1's output is consulted only for which ids it handed
    % on (a record it quarantined is not folded) and, below, to drop the
    % handed-on copy of each record converted (same id).
    handedOnIds = cell(1, numel(convertResult.migrated));
    % THE RIGS the batch states: a v1 daqsystem's id is its rig's `device`
    % entity's ([rig v1 ids go to their assertions], Jess Haley,
    % 2026-12-11), so a presentation names its rig only when the batch holds
    % an entity of that id (a rig carried as v1 is not one)
    entityIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
    for k = 1:numel(convertResult.migrated)
        handedOnIds{k} = char(did2.document.idOf(convertResult.migrated{k}));
        if ~isempty(handedOnIds{k}) && strcmp(convertResult.migrated{k}.className(), 'entity')
            entityIds(handedOnIds{k}) = true;
        end
    end
    [controlsByPresentation, report.control_v1] = ...
        ndi.migrate.internal.controlRecordsByPresentation(bodies, handedOnIds);
    report.control_records_read = report.control_v1.control_records_read;
    controlFolded = {};
    controlConverted = {};
    calcs = {};
    presentationKeys = struct('session_id', {}, 'epoch_id', {}, 'id', {});
    % the documents and field names recordStimulusCarries has listed, for a
    % membership test that does not scan the growing lists (B: 53,488
    % documents, 57,787 fields)
    carriedSeen = struct('documents', containers.Map('KeyType', 'char', 'ValueType', 'logical'), ...
        'fields', containers.Map('KeyType', 'char', 'ValueType', 'logical'));
    minted = {};
    manips = {};
    consumed = {};
    for k = 1:numel(bodies)
        b = bodies{k};
        if ~isPresentationBody(b)
            continue;
        end
        report.presentations_read = report.presentations_read + 1;
        presId = bodyBaseId(b);
        sequence = [];
        if ~isempty(presId) && isKey(hartleyByPresentation, presId)
            sequence = hartleyByPresentation(presId);
        end
        controls = {};
        if ~isempty(presId) && isKey(controlsByPresentation, presId)
            controls = controlsByPresentation(presId);
        end
        ptFile = '';
        ptStatus = '';
        if ~isempty(ndiDir)
            [ptFile, ptStatus] = ndi.migrate.internal.v1AttachedFile(b, ...
                'presentation_time.bin', ndiDir);
        end
        % THE RIG that recorded the presentation's stimulus log: the v1
        % daq system of the presentation's epoch whose probe map names the
        % stimulator (resolver.acquisitionSystemOfElement, the system that
        % owns the stimulator's clock on the epoch), when the batch states
        % it as a device; the manipulation names it by
        % `acquisition_system_id` (VH-Lab/DID-matlab#741: "NDI's second pass
        % (`stimulusPresentationToItem`) builds them, so the edge is set
        % there"; did-schema manipulation.json). '' when not known.
        rigId = presentationRig(resolver, b, entityIds);
        % the methods, software and control calculations minted for this
        % presentation take ids derived from it ([migration reliability
        % practices] (b), Jess Haley, 2026-10-26;
        % ndi.migrate.internal.withMintSource)
        [manip, methods, rep, software, controlCalcs] = ...
            ndi.migrate.internal.withMintSource('resolveStimulusPresentations', b, ...
            @() ndi.migrate.internal.stimulusPresentationToItem( ...
            b, resolver, sequence, 'CohortIdFor', cohortIdFor, ...
            'ControlRecords', controls, 'PresentationTimeFile', ptFile, ...
            'PresentationTimeFileStatus', ptStatus, 'AcquisitionSystemId', rigId));
        epochClock = '';
        if ~isempty(manip) && ~rep.standalone && ~isempty(rep.epoch_id)
            % [epoch-less presentations carry] (Jess Haley, 2026-10-27): the
            % clock is the stimulator's for that epoch, read as the bath
            % assembler reads it; a manipulation the epoch anchor fold would
            % refuse is not written, and the presentation is carried as v1
            [epochClock, clockSource] = resolver.epochClockOfElement( ...
                ndi.migrate.internal.etaShape.edge(b, 'stimulus_element_id'), ...
                char(rep.epoch_id), 'IngestedEpochTable', true);
            % THE CLOCK, IN THIS ORDER. Decided by Jess Haley, 2026-11-26
            % ("Build it that way", on VH-Lab/NDI-matlab#1309): the
            % stimulator's element_epoch / epochclocktimes as before, else
            % the `clocktype` v1 writes in the presentation's own
            % presentation_time.bin (+ndi/+app/+stimulus/decoder.m writes
            % struct('clocktype', timeref.clocktype.ndi_clocktype2char(),
            % ...)); the presentation stays on that clock, so reaching a
            % recording's clock still goes through the sync rules, as in v1.
            % With neither, nothing is assumed (no 'dev_local_time'
            % default): the presentation is carried as v1 (carry-109,
            % reason no_clock_record). A file naming several clock types
            % gives no one clock and is carried the same way.
            % Amended by Jess Haley's decision of 2026-12-18 [stimulator
            % clock from the ingested epoch table] (VH-Lab/NDI-matlab#1452):
            % between the clock record and the file, the
            % epochtable.epochclock of the ingested epoch table of the daq
            % system whose probe map names the stimulator (bodyResolver,
            % SOURCE 'ingested_epochtable').
            if strcmp(clockSource, 'ingested_epochtable')
                report.epoch_clock_from_epochtable = report.epoch_clock_from_epochtable + 1;
            elseif strcmp(clockSource, 'none')
                fileClocks = {};
                if isfield(rep, 'timing_clocktype') && ~isempty(rep.timing_clocktype)
                    fileClocks = unique(strtrim(strsplit(char(rep.timing_clocktype), ',')));
                end
                if isscalar(fileClocks) && ~isempty(fileClocks{1})
                    epochClock = fileClocks{1};
                    report.epoch_clock_from_file = report.epoch_clock_from_file + 1;
                else
                    epochClock = '';
                    report.epoch_clock_none = report.epoch_clock_none + 1;
                end
            else
                report.epoch_clock_from_record = report.epoch_clock_from_record + 1;
            end
            why = epochCarryReason(expectedPairs, char(ndi.migrate.internal.sessionOf(b)), ...
                char(rep.epoch_id), char(epochClock));
            if ~isempty(why)
                report.epoch_carried.(why) = report.epoch_carried.(why) + 1;
                report.epoch_carried.total = report.epoch_carried.total + 1;
                manip = [];
                % carry-register: carry-109
                rep.reason = ['[carry-109] its epoch cannot anchor the ' ...
                    'manipulation (' strrep(why, '_', ' ') '): epoch ''' ...
                    char(rep.epoch_id) ''', clock ''' char(epochClock) ''''];
            end
        end
        report = tallyStimulusKinds(report, rep, ~isempty(manip));
        if ~isempty(manip)
            report.timing = tallyTiming(report.timing, rep);
            % the presentations folded that name their rig, and those
            % that do not (no rig known, or a standalone item); a fold the
            % epoch anchor later carries as v1 is still counted here
            if isfield(rep, 'acquisition_system_id') && ~isempty(rep.acquisition_system_id)
                report.presentations_naming_rig = report.presentations_naming_rig + 1;
            else
                report.presentations_rig_not_named = report.presentations_rig_not_named + 1;
            end
        end
        if ~isempty(manip) && ~isempty(controls)
            [report, controlFolded] = tallyControl(report, rep, controls, controlFolded);
        end
        if ~isempty(manip)
            % [flashed bar], [shape movie note], [Hartley without enumeration]
            report.flashed_bar_methods = report.flashed_bar_methods + rep.flashed_bars;
            report.uniform_field_methods_kept = ...
                report.uniform_field_methods_kept + rep.uniform_fields_kept;
            report.shape_movie_notes = report.shape_movie_notes + ...
                (rep.shape_movie_note && ~rep.standalone);
            report.hartley_without_enumeration = ...
                report.hartley_without_enumeration + rep.hartley_without_enumeration;
            % [image and movie stimuli as one method], [rcgrating follows
            % Hartley without enumeration] (Jess Haley, 2026-11-30)
            report.image_file_notes = report.image_file_notes + ...
                (rep.image_file_note && ~rep.standalone);
            report.rcgrating_without_enumeration = ...
                report.rcgrating_without_enumeration + ...
                (rep.rcgrating_without_enumeration && ~rep.standalone);
            report.notes_not_written_standalone = ...
                report.notes_not_written_standalone + rep.notes_not_written_standalone;
            % [presentation app is software] and [control pairing is a
            % calculation] (Jess Haley, 2026-10-26): software entities
            % (merged by resolveSoftwareDedup, which runs after this pass),
            % and one calculation per control record placed whole
            minted = [minted, software]; %#ok<AGROW>
            calcs = [calcs, controlCalcs]; %#ok<AGROW>
            controlConverted = [controlConverted, rep.control_converted_ids]; %#ok<AGROW>
            report.software_minted = report.software_minted + rep.software_minted;
            report.software_referenced = report.software_referenced + rep.software_referenced;
            report.software_unreferenced = report.software_unreferenced + ...
                rep.software_unreferenced;
            report.run_environment_written = report.run_environment_written + ...
                rep.run_environment_written;
            report.run_environment_unplaced = report.run_environment_unplaced + ...
                ~isempty(rep.run_environment_unplaced);
            report.control_records_converted = report.control_records_converted + ...
                rep.control_calculations;
            for c = 1:numel(rep.control_carried)
                % [carry register] (Jess Haley, 2026-10-26): every control
                % record carried, with the row its reason cites (uncapped)
                report.carry_rows(end+1) = struct( ...
                    'id', char(rep.control_carried{c}.id), ...
                    'row', ndi.migrate.internal.carryRowOf(rep.control_carried{c}.reason));
                % carry-register: carry-152
                if strcmp(report.carry_rows(end).row, 'carry-152')
                    % [other control rules stay v1] (Jess Haley, 2026-12-15):
                    % a control rule other than the decided one, deferred
                    % ([corpora first]); listed by id (uncapped), and its
                    % reason is put in the run's migration report beside the
                    % pass-1 carry note
                    report.control_deferred = report.control_deferred + 1;
                    report.control_deferred_ids{end+1} = report.carry_rows(end).id;
                    did2.convert.migrationReport('carried', report.carry_rows(end).id, ...
                        'control_stimulus_ids', 'carry-152', rep.control_carried{c}.reason);
                end
                if numel(report.control_carried) < 20
                    report.control_carried{end+1} = rep.control_carried{c};
                end
            end
        end
        if isfield(rep, 'several_animals') && rep.several_animals > 1
            report.several_animal_presentations = ...
                report.several_animal_presentations + 1;
        end
        if isempty(manip)
            report.presentations_refused = report.presentations_refused + 1;
            % carry-register: carry-080 (counts the unplaced refusals)
            if isfield(rep, 'unplaced_fields') && ~isempty(rep.unplaced_fields) ...
                    && strcmp(ndi.migrate.internal.carryRowOf(rep.reason), 'carry-080')
                % [generic stage is lossless] (Jess Haley, 2026-10-25): left
                % as it is, carried as v1 by the last step
                report.presentations_refused_unplaced = ...
                    report.presentations_refused_unplaced + 1;
            end
            report.refusals{end+1} = struct('id', presId, 'reason', rep.reason);
            % [carry register]: the refused presentation is carried as v1 by
            % the last step; its reason cites its row
            report.carry_rows(end+1) = struct('id', char(presId), ...
                'row', ndi.migrate.internal.carryRowOf(rep.reason));
            if rep.several_animals > 1
                report.several_animal_refused = report.several_animal_refused + 1;
            end
            continue;
        end
        % [stimulus parameters by a closed mapping] (Jess Haley, 2026-12-04;
        % carry-201) and the control rule fields (carry-202): each v1 key the
        % fold wrote no parameter for is listed in the run's migration
        % report as a carried field ([one-field carry in the migration
        % report]) of the document it belongs to, now that the presentation
        % folds
        report = recordStimulusCarries(report, rep, carriedSeen);
        % [unreadable presentation file stays attached] (Jess Haley,
        % 2026-12-11): a presentation_time.bin that cannot be read here is
        % kept attached and the presentation is listed by id
        report.timing = ndi.migrate.internal.presentationFileNotAvailable(report.timing, rep, manip, presId);
        % the inline presentation_time fields the fold writes nowhere (their
        % home is not decided): counted and listed per document, never
        % dropped silently (stimulusPresentationToItem, INLINE TIMING FIELDS
        % NOT PLACED)
        report = recordInlineTimingNotPlaced(report, rep, presId);
        if rep.standalone
            % No subject resolves (Jess Haley, 2026-10-21, "a"): a standalone
            % `item`, no manipulation, so no time-reference marker either.
            report.standalone_items = report.standalone_items + 1;
            report.standalone_ids{end+1} = presId;
            minted{end+1} = manip; %#ok<AGROW>
            for g = 1:numel(methods)
                minted{end+1} = methods{g}; %#ok<AGROW>
            end
            if ~isempty(sequence) && isstruct(sequence) && isfield(sequence, 'item_ids')
                for r = 1:numel(sequence.item_ids)
                    usedShared(char(sequence.item_ids{r})) = true;
                end
            end
            report.methods_minted = report.methods_minted + numel(methods);
            consumed{end+1} = presId; %#ok<AGROW>
            continue;
        end
        switch rep.animal_source
            case 'epoch'
                report.decomposed_via_epoch = report.decomposed_via_epoch + 1;
            case 'stimulator'
                report.decomposed_via_stimulator = ...
                    report.decomposed_via_stimulator + 1;
            otherwise
                report.decomposed_via_response = report.decomposed_via_response + 1;
        end
        if rep.distributive
            sid = ndi.migrate.internal.sessionOf(b);
            members = {};
            if isKey(cohortMembers, sid)
                members = cohortMembers(sid);
                contributors = cohortStamp(sid);
            else
                members = resolver.subjectsRecordedInSession(sid);
                contributors = struct('stamps', {{}}, 'ids', {{}});
            end
            % every distributive presentation of the session contributes; the
            % cohort's timestamp is chosen among them below, not taken from
            % the first one read (NDI-matlab #1235)
            contributors.stamps{end+1} = char(b.base.datestamp);
            contributors.ids{end+1} = char(presId);
            cohortStamp(sid) = contributors;
            for a = 1:numel(rep.animals)
                if ~any(strcmp(members, rep.animals{a}))
                    members{end+1} = rep.animals{a}; %#ok<AGROW>
                end
            end
            cohortMembers(sid) = members;
            report.distributive_manipulations = report.distributive_manipulations + 1;
        end
        manips{end+1} = manip; %#ok<AGROW>
        if isfield(rep, 'stimulus_events') && ~isempty(rep.stimulus_events)
            eventPlans(end+1) = struct('presentation_id', char(presId), ...
                'session_id', char(ndi.migrate.internal.sessionOf(b)), ...
                'datestamp', char(b.base.datestamp), ...
                'raw_onsets', onsetValues(manip), ...
                'channels', rep.stimulus_events); %#ok<AGROW>
        end
        presentationKeys(end+1) = struct('session_id', char(ndi.migrate.internal.sessionOf(b)), ...
            'epoch_id', char(rep.epoch_id), 'id', presId); %#ok<AGROW>
        % [presentation anchored to its epoch]: epochClock is the
        % stimulator's for that epoch, read above
        % v1_body: the v1 presentation, which the time model carries as v1
        % when its epoch holds no time on its clock (carry-196, epochAnchorFold)
        % clock_owner_id: the acquisition system whose probe map names the
        % stimulator for that epoch, so that an epoch several systems read
        % names the stimulator's system's time ([device clocks on one
        % epoch]; epochAnchorFold); '' when not exactly one
        clockOwner = '';
        if ~isempty(epochClock) && isfield(resolver, 'acquisitionSystemOfElement')
            clockOwner = resolver.acquisitionSystemOfElement( ...
                ndi.migrate.internal.etaShape.edge(b, 'stimulus_element_id'), ...
                char(rep.epoch_id));
        end
        manipEpochs(end+1) = struct('session_id', char(ndi.migrate.internal.sessionOf(b)), ...
            'epoch_string', char(rep.epoch_id), 'epoch_clock', char(epochClock), ...
            'v1_body', b, 'clock_owner_id', char(clockOwner)); %#ok<AGROW>
        for g = 1:numel(methods)
            minted{end+1} = methods{g}; %#ok<AGROW>
        end
        if ~isempty(sequence) && isstruct(sequence) && isfield(sequence, 'item_ids')
            for r = 1:numel(sequence.item_ids)
                usedShared(char(sequence.item_ids{r})) = true;
            end
        end
        report.presentations_decomposed = report.presentations_decomposed + 1;
        report.methods_minted = report.methods_minted + numel(methods);
        report.items_declared = report.items_declared + ...
            max(numel(methods), rep.shared_refs);
        consumed{end+1} = presId; %#ok<AGROW>
    end
    % a control record whose presentation was not folded (refused, or not in
    % this set) stays as it is, counted
    % carry-register: carry-064 ([dependents of a carried document carry],
    %   Jess Haley, 2026-10-26: it points at a presentation carried as v1)
    presWithControls = controlsByPresentation.keys();
    for p = 1:numel(presWithControls)
        if any(strcmp(presWithControls{p}, consumed))
            continue;
        end
        held = controlsByPresentation(presWithControls{p});
        for h = 1:numel(held)
            report.carry_rows(end+1) = struct( ...
                'id', char(bodyBaseId(held{h})), ...
                'row', 'carry-064');
        end
    end
    report.control_presentation_not_folded = ...
        report.control_records_read - report.control_records_folded ...
        - report.control_unmappable - report.control_no_position_map ...
        - report.control_conflicting;

    if isempty(consumed)
        report.methods_minted = 0;
        % no presentation was decomposed, so no ingested stimulus file has
        % an owner: report each one left, with its row ([carry register])
        ingested = {};
        for k = 1:numel(convertResult.migrated)
            if strcmp(convertResult.migrated{k}.className(), ...
                    'daqmetadatareader_epochdata_ingested')
                ingested{end+1} = convertResult.migrated{k}.toStruct(); %#ok<AGROW>
            end
        end
        [~, ~, report.ingested_stimulus] = ...
            ndi.migrate.internal.ingestedStimulusBodies(ingested, presentationKeys, bodies);
        report.carry_rows = [report.carry_rows, report.ingested_stimulus.left_rows];
        return;
    end
    for g = 1:numel(hartleyMethods)
        if isKey(usedShared, ndi.document.idOf(hartleyMethods{g}))
            minted{end+1} = hartleyMethods{g}; %#ok<AGROW>
            report.shared_methods_minted = report.shared_methods_minted + 1;
        end
    end
    % the session cohorts, once each. A cohort's creation timestamp (on the
    % cohort and its member_of edges) is the EARLIEST datestamp among the
    % distributive presentations that made it, equal instants broken by the
    % presentation's id: chosen by content, so it does not depend on which
    % presentation the database returned first (NDI-matlab #1235: database
    % order is not data; ndi.migrate.internal.earliestByContent has the rule).
    sids = cohortIds.keys();
    for c = 1:numel(sids)
        members = cohortMembers(sids{c});
        contributors = cohortStamp(sids{c});
        pick = ndi.migrate.internal.earliestByContent( ...
            contributors.stamps, contributors.ids);
        docs = ndi.migrate.internal.sessionCohort(cohortIds(sids{c}), sids{c}, ...
            members, contributors.stamps{pick});
        minted = [minted, docs]; %#ok<AGROW>
        report.cohorts_minted = report.cohorts_minted + 1;
        report.cohort_members = report.cohort_members + numel(members);
    end

    % [ingested stimulus file is a body of the presentation] (Jess Haley,
    % 2026-10-26): a v1 daqmetadatareader_epochdata_ingested becomes an
    % opaque_body of its epoch's presentation manipulation (session + epoch
    % id); with no single match it stays v1.
    ingested = {};
    for k = 1:numel(convertResult.migrated)
        if strcmp(convertResult.migrated{k}.className(), ...
                'daqmetadatareader_epochdata_ingested')
            ingested{end+1} = convertResult.migrated{k}.toStruct(); %#ok<AGROW>
        end
    end
    [ingestedBodies, ingestedConsumed, report.ingested_stimulus] = ...
        ndi.migrate.internal.ingestedStimulusBodies(ingested, presentationKeys, bodies);
    report.carry_rows = [report.carry_rows, report.ingested_stimulus.left_rows];
    minted = [minted, ingestedBodies];

    % drop the passthrough stimulus_presentation docs that were assembled away,
    % and collect the session documents the time references anchor to
    kept = {};
    sessionStructs = {};
    sessionClasses = {};
    for k = 1:numel(convertResult.migrated)
        d = convertResult.migrated{k};
        cls = d.className();
        if strcmp(cls, 'daqmetadatareader_epochdata_ingested') ...
                && any(strcmp(did2.document.idOf(d), ingestedConsumed))
            continue;   % now its presentation's opaque_body (same id)
        end
        if strcmp(cls, 'stimulus_presentation') ...
                && any(strcmp(did2.document.idOf(d), consumed))
            continue;
        end
        if any(strcmp(did2.document.idOf(d), controlConverted))
            % replaced by its calculation (same id). By id, whatever class
            % pass 1 handed it on as ([second pass reads control stimuli
            % from v1]: the record itself is read from v1).
            continue;
        end
        if any(strcmp(cls, {'session', 'entity'}))
            sessionStructs{end+1} = d.toStruct(); %#ok<AGROW>
            sessionClasses{end+1} = cls; %#ok<AGROW>
        end
        kept{end+1} = d; %#ok<AGROW>
    end
    convertResult.migrated = kept;

    % "during the session" for every manipulation (the marker each carries)
    nS = numel(sessionStructs);
    marked = [manips, calcs];
    batch = [sessionStructs, marked];
    classes = [sessionClasses, repmat({'manipulation'}, 1, numel(manips)), ...
        repmat({'calculation'}, 1, numel(calcs))];
    [batch, refs, anchorReport] = did2.convert.mintSessionDuring(batch, classes, ...
        nS + (1:numel(marked)), struct('SchemaCache', options.SchemaCache));
    report.time_references = anchorReport;
    % [presentation anchored to its epoch]: name each manipulation's session
    % anchor with its epoch, for resolveEpochAnchorFold
    [presentationAnchors, report.epoch_anchor] = ...
        ndi.migrate.internal.presentationEpochAnchors( ...
        batch(nS + (1:numel(manips))), manipEpochs);
    minted = [batch(nS+1:end), refs, minted];

    % fold the minted documents through v1_to_v2: they are tagged
    % schema_version == TargetVersion, so the converter short-circuits them
    % (isAlreadyTarget) to validate.
    sub = did2.convert.v1_to_v2(minted, ...
        'Validate', options.Validate, ...
        'SchemaCache', options.SchemaCache, ...
        'TargetVersion', options.TargetVersion, ...
        'Verbose', false);
    convertResult.migrated = [convertResult.migrated, sub.migrated];
    convertResult.quarantine = [convertResult.quarantine, sub.quarantine];
    report.quarantined = numel(sub.quarantine);
    convertResult.summary = recountSummary(convertResult);
end

function [convertResult, report] = resolveStimulatorEvents(convertResult, plans, ndiDir, options)
%RESOLVESTIMULATOREVENTS The stimulator's event observations of each
%   presentation whose v1 `stimevents` resolveStimulusPresentations planned.
%
%   Decided by Jess Haley, 2026-12-11 [presentation setup and events placed]
%   (b) (did-schema did_v2_go_forward_class_audit.md; Waltham-Data-Science/did-schema#535):
%   "`stimevents` become observations about the stimulator (the
%   presentation's `instrument_id` device entity), one per event channel,
%   holding the event times in a data body with the trial each event was
%   collected for as a covariate (kept because overlapping trial windows
%   would put one event in two trials)"; and [presentation file decoded]:
%   "the v1 binary is no longer carried on `manipulation` or `item`". The
%   variables are [terms owed by today's decisions] (4) "display frame time"
%   (channel 1) and (5) "display refresh time" (channel 2), registered as
%   EMPTY:0000581 and EMPTY:0000582 and written by node; the T19
%   TermRegistry check is left as the caller set it while they are built
%   and validated ([term check stays on in NDI's second pass], Jess Haley,
%   2026-12-16, did-schema did_v2_go_forward_class_audit.md;
%   VH-Lab/NDI-matlab#1399), so a term the registry refuses errors and the
%   presentation is left as it was and counted in `reverted`.
%
%   For each plan (stimulusPresentationToItem REPORT.stimulus_events) whose
%   manipulation is in the batch:
%     observation  entity_id the manipulation's instrument_id (the
%                  stimulator), value kind `time`, data_body true, float64,
%                  time_reference_id the manipulation's (the epoch's time
%                  the fold gave it, or its session time), notes naming the
%                  channel and the presentation
%     sampled_body one dimension of the events (om:Time 'time', as an
%                  unpacked event channel's), member body_data_0 the event
%                  times, little-endian float64, EDAM:format_2333; a
%                  covariate along it, 'presentation of stimulus'
%                  (OBI:0000807), `count`: the 0-based position along the
%                  presentation's dimension of the trial each event was
%                  collected for
%   The times are v1's raw readings of the stimulator's clock, as the
%   onsets were: each is shifted by the amount the fold shifted the
%   presentation's onsets ([many onsets are data]), so both are offsets from
%   the start of the same time. Then the manipulation's
%   presentation_time.bin is dropped, and the documents are validated
%   together (did2.convert.v1_to_v2); a presentation whose set does not
%   validate is left as it was (the file stays attached) and counted.
%   Proposed (not decided): the event dimension term, the trial
%   covariate's variable and form, the shared time and the shift.
%
%   REPORT, denominators first: plans, presentations_written,
%   observations_written, events_written, presentation_not_in_batch,
%   shift_not_one_amount, reverted, written_ids.
report = struct('plans', numel(plans), 'presentations_written', 0, ...
    'observations_written', 0, 'events_written', 0, ...
    'presentation_not_in_batch', 0, 'shift_not_one_amount', 0, ...
    'reverted', 0, 'reverted_reasons', {{}}, 'written_ids', {{}});
if isempty(plans)
    return;
end
if isempty(ndiDir)
    % no store to write the bodies into: nothing is written, counted
    report.reverted = numel(plans);
    report.reverted_reasons{end+1} = 'no NDI directory to write the event bodies into';
    return;
end
storeDir = fullfile(ndiDir, 'files');
docs = convertResult.migrated;
idx = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(docs)
    idx(char(did2.document.idOf(docs{k}))) = k;
end
timeTerm = struct('node', 'om:Time', 'name', 'time');
binary = struct('node', 'EDAM:format_2333', 'name', 'Binary format');
trialTerm = struct('node', 'OBI:0000807', 'name', 'presentation of stimulus');
added = {};
for p = 1:numel(plans)
    plan = plans(p);
    if ~isKey(idx, plan.presentation_id) ...
            || ~strcmp(docs{idx(plan.presentation_id)}.className(), 'manipulation')
        % carried as v1 after the fold (carry-196), or not written: the v1
        % presentation keeps its file
        report.presentation_not_in_batch = report.presentation_not_in_batch + 1;
        continue;
    end
    m = docs{idx(plan.presentation_id)}.toStruct();
    folded = onsetValues(m);
    raw = double(plan.raw_onsets(:)');
    if isempty(folded) || numel(folded) ~= numel(raw)
        report.shift_not_one_amount = report.shift_not_one_amount + 1;
        continue;
    end
    shift = raw(1) - folded(1);
    if any(abs((raw - folded) - shift) > 1e-9 * max(1, max(abs(raw))))
        report.shift_not_one_amount = report.shift_not_one_amount + 1;
        continue;
    end
    timeRefs = ndi.vintage.edgeTargets(m, 'time_reference_id');
    stimulator = ndi.vintage.edgeTargets(m, 'instrument_id');
    if isempty(timeRefs) || isempty(stimulator)
        report.shift_not_one_amount = report.shift_not_one_amount + 1;
        continue;
    end
    sid = char(plan.session_id);
    tsArg = {};
    if ~isempty(plan.datestamp)
        tsArg = {'CreationTimestamp', char(plan.datestamp)};
    end
    made = {};
    written = {};
    nEvents = 0;
    try
        for c = 1:numel(plan.channels)
            ch = plan.channels(c);
            key = sprintf('%s|%d', plan.presentation_id, ch.channel);
            obsId = did2.convert.mintId('stimulator event channel', key);
            n = numel(ch.times);
            note = sprintf(['The stimulator''s %s events (v1 stimevents channel %d) ' ...
                'during the stimulus presentation %s: %d event(s), times in seconds ' ...
                'on the presentation''s time, each with the trial it was collected for.'], ...
                ch.variable, ch.channel, plan.presentation_id, n);
            % [terms owed by today's decisions] (4), (5): "display frame
            % time" / "display refresh time", with the node the registry in
            % use holds (EMPTY:0000581 / 0000582 on the switch branch); a
            % name-only variable fails the curie node_form and the
            % observation is reverted
            obs = did2.build.statement('observation', stimulator{1}, ...
                struct('node', ndi.migrate.internal.registryNode(ch.variable), ...
                    'name', ch.variable), [], 'ValueKind', 'time', ...
                'DataBody', true, 'DatumType', 'float64', ...
                'TimeReferenceIds', timeRefs(1), 'Notes', note, 'Id', obsId, ...
                'SessionId', sid, 'Validate', false, tsArg{:});
            [fi, w] = writeEventTimes(double(ch.times(:)') - shift, storeDir, key);
            written{end+1} = w; %#ok<AGROW>
            body = did2.build.sampledBody(obsId, did2.build.dimension(timeTerm, n), ...
                'Covariates', did2.build.covariate(trialTerm, 0, ...
                    'Count', double(ch.trials(:)')), ...
                'ByteOrder', 'little', 'Format', binary, ...
                'Id', did2.convert.mintId('stimulator event channel body', key), ...
                'SessionId', sid, 'Validate', false, tsArg{:});
            body.files = struct('file_list', {{'body_data_0'}}, 'file_info', fi);
            made = [made, {obs, body}]; %#ok<AGROW>
            nEvents = nEvents + n;
        end
        ndi.migrate.internal.bodySessions('record', made, sid);
        if isfield(m, 'files')
            files = ndi.migrate.internal.withoutAttachedFile(m.files, 'presentation_time.bin');
            if isempty(files)
                m = rmfield(m, 'files');
            else
                m.files = files;
            end
        end
        sub = did2.convert.v1_to_v2([{m}, made], ...
            'Validate', options.Validate, ...
            'SchemaCache', options.SchemaCache, ...
            'TargetVersion', options.TargetVersion, ...
            'Verbose', false);
    catch ME
        deleteWritten(written);
        report.reverted = report.reverted + 1;
        report.reverted_reasons{end+1} = [plan.presentation_id ': ' ME.message];
        continue;
    end
    if ~isempty(sub.quarantine) || numel(sub.migrated) ~= 1 + numel(made) ...
            || ~any(cellfun(@(d) strcmp(char(did2.document.idOf(d)), plan.presentation_id), sub.migrated))
        deleteWritten(written);
        report.reverted = report.reverted + 1;
        report.reverted_reasons{end+1} = sprintf('%s: %d document(s) quarantined', ...
            plan.presentation_id, numel(sub.quarantine));
        continue;
    end
    subIds = cellfun(@(d) char(did2.document.idOf(d)), sub.migrated, 'UniformOutput', false);
    isManip = strcmp(subIds, plan.presentation_id);
    docs{idx(plan.presentation_id)} = sub.migrated{find(isManip, 1)};
    added = [added, sub.migrated(~isManip)]; %#ok<AGROW>
    report.presentations_written = report.presentations_written + 1;
    report.observations_written = report.observations_written + numel(plan.channels);
    report.events_written = report.events_written + nEvents;
    report.written_ids{end+1} = plan.presentation_id;
end
convertResult.migrated = [docs, added];
convertResult.summary = recountSummary(convertResult);
end

function v = onsetValues(m)
% the manipulation's `onset time` covariate values (EMPTY:0000368), [] when none
v = [];
covs = ndi.v2.blockOf(m, 'data', 'covariates', []);   % either layout
if isempty(covs); return; end
if ~iscell(covs); covs = num2cell(covs); end
for k = 1:numel(covs)
    c = covs{k};
    if ~isstruct(c) || ~isfield(c, 'variable'); continue; end
    var = c.variable;
    if iscell(var); var = var{1}; end
    if isstruct(var) && isfield(var, 'node') && strcmp(char(var.node), 'EMPTY:0000368')
        if isfield(c, 'numeric') && ~isempty(c.numeric)
            v = double(c.numeric(:)');
        elseif isfield(c, 'quantity') && isstruct(c.quantity) && isfield(c.quantity, 'value')
            v = double(c.quantity.value(:)');
        end
        return;
    end
end
end

function [fi, dest] = writeEventTimes(t, storeDir, key)
% the event times as one uncompressed little-endian float64 member, into
% the store under a uid derived from KEY (as an unpacked event channel's,
% [unpacked event bodies are uncompressed])
if ~isfolder(storeDir)
    mkdir(storeDir);
end
uid = char(did2.convert.mintId('stimulator event file', key));
dest = fullfile(storeDir, uid);
fid = fopen(dest, 'w', 'ieee-le');
if fid < 0
    error('NDI:migrate:resolveStimulatorEvents:write', 'Cannot write %s.', dest);
end
fwrite(fid, t, 'float64');
fclose(fid);
fi = struct('name', 'body_data_0', 'locations', struct('delete_original', 0, 'uid', uid, ...
    'location', dest, 'parameters', '', 'location_type', 'file', 'ingest', 1));
end

function p = emptyStimulusEventPlans()
p = struct('presentation_id', {}, 'session_id', {}, 'datestamp', {}, ...
    'raw_onsets', {}, 'channels', {});
end

function t = newTimingCensus()
%NEWTIMINGCENSUS Where each folded presentation's trial times came from
%   ([presentation times from the file]); `presentations_folded` is the
%   denominator, and from_file + inline + frame_times + none equals it.
    t = struct( ...
        'presentations_folded',      0, ...
        'from_file',                 0, ...
        'inline',                    0, ...
        'frame_times',               0, ...
        'none',                      0, ...
        'file_declared',             0, ...
        'file_located',              0, ...
        'file_not_on_this_computer', 0, ...
        'file_unusable',             0, ...
        'file_unusable_reasons',     {{}}, ...
        'files_attached',            0, ...
        'setup_shutdown_written',    0, ...
        'setup_shutdown_none_recorded', 0, ...
        'setup_shutdown_not_placed', 0, ...
        'events_planned',            0, ...
        'events_not_placed',         0, ...
        'file_decoded',              0, ...
        'file_dropped',              0, ...
        'file_not_available',        0, ...
        'file_not_available_ids',    {{}});
end

function t = tallyTiming(t, rep)
    t.presentations_folded = t.presentations_folded + 1;
    switch rep.timing_source
        case 'presentation_time.bin'
            t.from_file = t.from_file + 1;
        case 'inline (deprecated writer form)'
            t.inline = t.inline + 1;
        case 'frameTimes (hartley_calc)'
            t.frame_times = t.frame_times + 1;
        otherwise
            t.none = t.none + 1;
    end
    st = rep.timing_file;
    if ~strcmp(st, 'not declared')
        t.file_declared = t.file_declared + 1;
    end
    if any(strcmp(st, {'read', 'not used: the dimension is frames'})) ...
            || strncmp(st, 'unreadable', 10) || ~isempty(regexp(st, 'entr\(ies\)', 'once')) ...
            || strcmp(st, 'an onset is not a finite number')
        t.file_located = t.file_located + 1;
    end
    if any(strcmp(st, {'not on this computer', 'declared, not located'}))
        t.file_not_on_this_computer = t.file_not_on_this_computer + 1;
    end
    if strncmp(st, 'unreadable', 10) || ~isempty(regexp(st, 'entr\(ies\)', 'once')) ...
            || strcmp(st, 'an onset is not a finite number')
        t.file_unusable = t.file_unusable + 1;
        if numel(t.file_unusable_reasons) < 5
            t.file_unusable_reasons{end+1} = st;
        end
    end
    t.files_attached = t.files_attached + (rep.files_attached > 0);
    % [presentation setup and events placed], [presentation file decoded]
    % (Jess Haley, 2026-12-11): the setup and shutdown covariates, the
    % stimulator's events, and the file once every field of it is a statement
    if isfield(rep, 'setup_shutdown')
        switch rep.setup_shutdown
            case 'written'
                t.setup_shutdown_written = t.setup_shutdown_written + 1;
            case 'equal to the onsets and offsets: none recorded'
                t.setup_shutdown_none_recorded = t.setup_shutdown_none_recorded + 1;
            otherwise
                t.setup_shutdown_not_placed = t.setup_shutdown_not_placed + ...
                    strncmp(rep.setup_shutdown, 'not placed', 10);
        end
        t.events_planned = t.events_planned + ~isempty(rep.stimulus_events);
        t.events_not_placed = t.events_not_placed + ...
            strncmp(rep.stimulus_events_status, 'not placed', 10);
        t.file_decoded = t.file_decoded + rep.timing_file_decoded;
        t.file_dropped = t.file_dropped + rep.timing_file_dropped;
    end
end

function [report, folded] = tallyControl(report, rep, controls, folded)
%TALLYCONTROL Count one folded presentation's control records ([control as
%   covariate]): folded into its covariate, or left as v1 with the reason.
    if rep.control_records_folded > 0
        report.control_records_folded = report.control_records_folded + ...
            rep.control_records_folded;
        report.presentations_with_control_covariate = ...
            report.presentations_with_control_covariate + 1;
        if rep.control_true == 0
            report.control_covariates_all_false = ...
                report.control_covariates_all_false + 1;
        end
        for c = 1:numel(controls)
            folded{end+1} = char(ndi.document.idOf(controls{c})); %#ok<AGROW>
        end
        return;
    end
    switch rep.control_unfolded_reason
        case 'no position map'
            report.control_no_position_map = report.control_no_position_map + numel(controls);
        case 'conflicting'
            report.control_conflicting = report.control_conflicting + numel(controls);
        otherwise
            report.control_unmappable = report.control_unmappable + numel(controls);
    end
end

function id = cohortIdOf(cohortIds, sessionId)
%COHORTIDOF The session's cohort id, minted the first time it is asked for.
%   containers.Map is a handle, so the caller's map holds every id issued.
    sessionId = char(sessionId);
    if ~isKey(cohortIds, sessionId)
        % derived from the session ([migration reliability practices] (b),
        % Jess Haley, 2026-10-26), so the cohort has the same id whichever
        % presentation asks for it first
        cohortIds(sessionId) = did2.convert.mintId('session cohort', sessionId); %#ok<NASGU>
    end
    id = cohortIds(sessionId);
end

function [convertResult, rep] = describeEpochSeriesBodies(convertResult, ndiDir, options)
%DESCRIBEEPOCHSERIESBODIES ndi.migrate.internal.epochSeriesBodies over the
%   migrated set. Each group it changed (a body, its owners, and any body it
%   added) is re-validated TOGETHER through did2.convert.v1_to_v2; a group that
%   does not come back clean is REVERTED (left as it was, the added body
%   dropped) and counted.
    docs = convertResult.migrated;
    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    [structs, rep, added] = ndi.migrate.internal.epochSeriesBodies(structs, ndiDir);
    rep.reverted = 0;
    if isempty(rep.changed_groups)
        return;
    end
    idxById = containers.Map('KeyType', 'char', 'ValueType', 'double');
    for k = 1:numel(structs)
        idxById(char(ndi.document.idOf(structs{k}))) = k;
    end
    addedById = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for k = 1:numel(added)
        addedById(char(ndi.document.idOf(added{k}))) = added{k};
    end
    appendDocs = {};
    for g = 1:numel(rep.changed_groups)
        ids = rep.changed_groups{g};
        grp = cell(1, numel(ids));
        for j = 1:numel(ids)
            if isKey(idxById, ids{j}); grp{j} = structs{idxById(ids{j})};
            else; grp{j} = addedById(ids{j}); end
        end
        try
            sub = did2.convert.v1_to_v2(grp, ...
                'Validate', options.Validate, 'SchemaCache', options.SchemaCache, ...
                'TargetVersion', options.TargetVersion, 'Verbose', false);
            if isempty(sub.quarantine) && numel(sub.migrated) == numel(ids)
                for j = 1:numel(sub.migrated)
                    sid = char(did2.document.idOf(sub.migrated{j}));
                    if isKey(idxById, sid)
                        docs{idxById(sid)} = sub.migrated{j};
                    else
                        appendDocs{end+1} = sub.migrated{j}; %#ok<AGROW>
                    end
                end
            else
                rep.reverted = rep.reverted + 1;
            end
        catch
            rep.reverted = rep.reverted + 1;
        end
    end
    convertResult.migrated = [docs, appendDocs];
    convertResult.summary = recountSummary(convertResult);
end

function [convertResult, rep] = describeIngestedArchiveBodies(convertResult, ndiDir, v1Bodies, options)
%DESCRIBEINGESTEDARCHIVEBODIES ndi.migrate.internal.ingestedArchiveBodies over
%   the migrated set. Each archive it converted (its replaced bodies) is
%   re-validated TOGETHER through did2.convert.v1_to_v2; the bodies it
%   removed (an evenly spaced time group, a channel_list.bin every row of
%   which is now covariates) are dropped only when that group comes back
%   clean, and the documents it made (the `time` value of an unevenly spaced
%   time channel, [uneven time is a keyed time value]) are added only then.
%   A group that does not is REVERTED (left as pass 1 wrote it) and counted,
%   and the files written for it (an uneven time channel rewritten from the
%   epoch's start, [uneven time rewritten from the epoch start]) are deleted.
    docs = convertResult.migrated;
    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    [structs, rep, removed] = ndi.migrate.internal.ingestedArchiveBodies( ...
        structs, ndiDir, v1Bodies);
    rep.reverted = 0;
    rep.scale_gaps_listed = 0;
    if isempty(rep.changed_groups)
        return;
    end
    idxById = containers.Map('KeyType', 'char', 'ValueType', 'double');
    for k = 1:numel(structs)
        idxById(char(ndi.document.idOf(structs{k}))) = k;
    end
    drop = false(1, numel(docs));
    nDocs = numel(docs);
    added = {};
    for g = 1:numel(rep.changed_groups)
        ids = rep.changed_groups{g};
        gone = ids(ismember(ids, removed));
        kept = ids(~ismember(ids, removed));
        grp = cell(1, numel(kept));
        for j = 1:numel(kept)
            grp{j} = structs{idxById(kept{j})};
        end
        try
            sub = did2.convert.v1_to_v2(grp, ...
                'Validate', options.Validate, 'SchemaCache', options.SchemaCache, ...
                'TargetVersion', options.TargetVersion, 'Verbose', false);
            if isempty(sub.quarantine) && numel(sub.migrated) == numel(kept)
                for j = 1:numel(sub.migrated)
                    k = idxById(char(did2.document.idOf(sub.migrated{j})));
                    if k > nDocs
                        added{end+1} = sub.migrated{j}; %#ok<AGROW>
                    else
                        docs{k} = sub.migrated{j};
                    end
                end
                for j = 1:numel(gone)
                    drop(idxById(gone{j})) = true;
                end
                % [scale carries the reader's unit] (Jess Haley, 2026-11-17):
                % a scale whose reader defines no unit is a gap in the run's
                % report; listed only for a group that is kept
                gaps = rep.scale_gaps{g};
                for j = 1:numel(gaps)
                    did2.convert.migrationReport('gap', gaps(j).document_id, ...
                        gaps(j).class, gaps(j).field, gaps(j).reason);
                    rep.scale_gaps_listed = rep.scale_gaps_listed + 1;
                end
            else
                rep.reverted = rep.reverted + 1;
                deleteWritten(rep.written_files{g});
            end
        catch
            rep.reverted = rep.reverted + 1;
            deleteWritten(rep.written_files{g});
        end
    end
    convertResult.migrated = [reshape(docs(~drop), 1, []), added];
    convertResult.summary = recountSummary(convertResult);
end

function deleteWritten(paths)
% the store files ndi.migrate.internal.ingestedArchiveBodies wrote for a
% group that is reverted: nothing refers to them
for k = 1:numel(paths)
    if isfile(paths{k}); delete(paths{k}); end
end
end

function [convertResult, rep] = fillLocatedFileFacts(convertResult, options)
%FILLLOCATEDFILEFACTS ndi.migrate.internal.locatedFileFacts over the migrated
%   set; each changed body is re-validated through did2.convert.v1_to_v2 and
%   REVERTED (left as it was) if it does not come back clean.
    docs = convertResult.migrated;
    structs = cell(1, numel(docs));
    for k = 1:numel(docs)
        structs{k} = docs{k}.toStruct();
    end
    [structs, rep] = ndi.migrate.internal.locatedFileFacts(structs);
    rep.reverted = 0;
    for k = 1:numel(docs)
        if ~any(strcmp(char(ndi.document.idOf(structs{k})), rep.changed_ids)); continue; end
        try
            sub = did2.convert.v1_to_v2({structs{k}}, ...
                'Validate', options.Validate, 'SchemaCache', options.SchemaCache, ...
                'TargetVersion', options.TargetVersion, 'Verbose', false);
            if isempty(sub.quarantine) && isscalar(sub.migrated)
                docs{k} = sub.migrated{1};
            else
                rep.reverted = rep.reverted + 1;
            end
        catch
            rep.reverted = rep.reverted + 1;
        end
    end
    convertResult.migrated = docs;
end

function out = decodeBodies(bodies)
% Normalise a body set to a cell of scalar structs: jsondecode any raw JSON
% char body (the first-run reader output); pass decoded structs through
% unchanged. Unparseable entries are dropped (not useful for assembly).
    out = {};
    for k = 1:numel(bodies)
        b = bodies{k};
        if ischar(b) || (isstring(b) && isscalar(b))
            try
                b = jsondecode(char(b));
            catch
                continue;
            end
        end
        if isstruct(b) && isscalar(b)
            out{end+1} = b; %#ok<AGROW>
        end
    end
end

function rigId = presentationRig(resolver, b, entityIds)
%PRESENTATIONRIG The rig device that recorded a v1 stimulus_presentation's stimulus log.
%   The v1 presentation's epoch (`epochid.epochid`) -> the one v1 daq system
%   whose ingested epoch probe map for that epoch, in the stimulator's
%   session, names the stimulator (`stimulus_element_id`;
%   resolver.acquisitionSystemOfElement) -> its id, which is its rig
%   device's ([rig v1 ids go to their assertions]). '' when the presentation
%   names no epoch or no stimulator, when no system or several name the
%   stimulator, or when the batch does not state that rig as an entity
%   (ENTITYIDS, the ids of the batch's entities): a presentation never names
%   a document that is not a device. Proposed (not decided): the epoch's
%   daq system is the one whose probe map names the stimulator, as the
%   stimulator's clock is read ([stimulator clock from the ingested epoch
%   table], Jess Haley, 2026-12-18).
rigId = '';
if ~isfield(resolver, 'acquisitionSystemOfElement')
    return;
end
epochId = '';
if isfield(b, 'epochid') && isstruct(b.epochid) && isfield(b.epochid, 'epochid')
    epochId = char(b.epochid.epochid);
end
stimulatorId = char(ndi.migrate.internal.etaShape.edge(b, 'stimulus_element_id'));
if isempty(epochId) || isempty(stimulatorId)
    return;
end
id = char(resolver.acquisitionSystemOfElement(stimulatorId, epochId));
if ~isempty(id) && isKey(entityIds, id)
    rigId = id;
end
end

function tf = isPresentationBody(b)
    tf = isstruct(b) && isfield(b, 'document_class') ...
        && isfield(b.document_class, 'class_name') ...
        && strcmp(b.document_class.class_name, 'stimulus_presentation');
end

function r = newStimulusSequenceReport()
%NEWSTIMULUSSEQUENCEREPORT Denominators first and unconditionally, so a pass
%   that did nothing and a pass that saw nothing print differently.
    r = struct( ...
        'bodies_read',                0, ...
        'presentations_read',         0, ...
        'presentations_decomposed',   0, ...
        'presentations_refused',      0, ...
        'presentations_refused_unplaced', 0, ...
        'methods_minted',             0, ...
        'shared_methods_minted',      0, ...
        'items_declared',             0, ...
        'decomposed_via_response',    0, ...
        'decomposed_via_epoch',       0, ...
        'decomposed_via_stimulator',  0, ...
        'several_animal_presentations', 0, ...
        'several_animal_refused',     0, ...
        'distributive_manipulations', 0, ...
        'standalone_items',           0, ...
        'standalone_ids',             {{}}, ...
        'cohorts_minted',             0, ...
        'cohort_members',             0, ...
        'quarantined',                0, ...
        'time_references',            [], ...
        'stimulus_kinds',             [], ...
        'presentations_by_kind',      struct('kinds', {}, 'decomposed', {}, 'refused', {}), ...
        'refusals',                   {{}}, ...
        'flashed_bar_methods',        0, ...
        'uniform_field_methods_kept', 0, ...
        'shape_movie_notes',          0, ...
        'hartley_without_enumeration', 0, ...
        'image_file_notes',           0, ...
        'rcgrating_without_enumeration', 0, ...
        'notes_not_written_standalone', 0, ...
        'epoch_anchor',               [], ...
        'epoch_prediction',           [], ...
        'epoch_carried',              struct('total', 0, ...
            'no_epoch_minted', 0, 'clock_no_time', 0, ...
            'clock_inherited', 0, 'clock_unknown', 0, 'no_clock_record', 0), ...
        'presentations_naming_rig',   0, ...
        'presentations_rig_not_named', 0, ...
        'epoch_clock_from_record',    0, ...
        'epoch_clock_from_epochtable', 0, ...
        'epoch_clock_from_file',      0, ...
        'epoch_clock_none',           0, ...
        'control_v1',                 [], ...
        'control_records_read',       0, ...
        'control_records_folded',     0, ...
        'control_presentation_not_folded', 0, ...
        'control_no_position_map',    0, ...
        'control_unmappable',         0, ...
        'control_conflicting',        0, ...
        'presentations_with_control_covariate', 0, ...
        'control_covariates_all_false', 0, ...
        'control_records_converted',  0, ...
        'control_carried',            {{}}, ...
        'control_deferred',           0, ...
        'control_deferred_ids',       {{}}, ...
        'carry_rows',                 struct('id', {}, 'row', {}), ...
        'software_minted',            0, ...
        'software_referenced',        0, ...
        'software_unreferenced',      0, ...
        'run_environment_written',    0, ...
        'run_environment_unplaced',   0, ...
        'timing',                     newTimingCensus(), ...
        'hartley',                    [], ...
        'ingested_stimulus',          [], ...
        'carried_fields',             0, ...
        'documents_with_carried_fields', 0, ...
        'carried_fields_by_row',      struct('row', {}, 'count', {}), ...
        'carried_field_names',        {{}}, ...
        'carried_document_ids',       {{}}, ...
        'inline_timing_not_placed',   0, ...
        'documents_with_inline_timing_not_placed', 0, ...
        'inline_timing_not_placed_names', {{}}, ...
        'inline_timing_not_placed_by_document', struct('id', {}, 'fields', {}, 'trials', {}));
end

function report = recordInlineTimingNotPlaced(report, rep, presId)
%RECORDINLINETIMINGNOTPLACED A folded presentation's inline
%   `presentation_time` fields that no v2 document holds
%   (stimulusPresentationToItem's REPORT.inline_timing_not_placed: stimopen,
%   stimclose, stimevents, clocktype, and onset / offset when the inline
%   block was not the timing source). Where they belong is not decided; they
%   are counted (every field of every document, and the documents) and
%   listed by document id, so the loss is never silent.
    if ~isfield(rep, 'inline_timing_not_placed') || isempty(rep.inline_timing_not_placed)
        return;
    end
    nt = rep.inline_timing_not_placed;
    fields = reshape({nt.field}, 1, []);
    report.inline_timing_not_placed = report.inline_timing_not_placed + numel(fields);
    report.documents_with_inline_timing_not_placed = ...
        report.documents_with_inline_timing_not_placed + 1;
    report.inline_timing_not_placed_by_document(end+1) = struct('id', char(presId), ...
        'fields', {fields}, 'trials', [nt.trials]);
    for k = 1:numel(fields)
        if ~any(strcmp(report.inline_timing_not_placed_names, fields{k}))
            report.inline_timing_not_placed_names{end+1} = fields{k};
        end
    end
end

function report = recordStimulusCarries(report, rep, seen)
%RECORDSTIMULUSCARRIES List a folded presentation's carried fields
%   (stimulusPresentationToItem's REPORT.carried_fields: the stimulus keys
%   of [stimulus parameters by a closed mapping], carry-201, and the control
%   rule fields, carry-202) in the run's migration report
%   (did2.convert.migrationReport 'carriedField', [one-field carry in the
%   migration report]), and count them: every field, the documents that
%   hold one, by carry register row, and the distinct fields.
    if ~isfield(rep, 'carried_fields') || isempty(rep.carried_fields)
        return;
    end
    cf = rep.carried_fields;
    for k = 1:numel(cf)
        did2.convert.migrationReport('carriedField', cf(k).document_id, cf(k).class, ...
            cf(k).field, cf(k).value, cf(k).carry, cf(k).reason);
        report.carried_fields = report.carried_fields + 1;
        hit = find(strcmp({report.carried_fields_by_row.row}, cf(k).carry), 1);
        if isempty(hit)
            report.carried_fields_by_row(end+1) = struct('row', cf(k).carry, 'count', 1);
        else
            report.carried_fields_by_row(hit).count = ...
                report.carried_fields_by_row(hit).count + 1;
        end
        % SEEN (Maps, handles) answers what any(strcmp(...)) over the two
        % lists answered; the lists keep their first-seen order
        if ~isKey(seen.fields, char(cf(k).field))
            seen.fields(char(cf(k).field)) = true;
            report.carried_field_names{end+1} = cf(k).field;
        end
        if ~isKey(seen.documents, char(cf(k).document_id))
            seen.documents(char(cf(k).document_id)) = true;
            report.carried_document_ids{end+1} = cf(k).document_id;
            report.documents_with_carried_fields = ...
                report.documents_with_carried_fields + 1;
        end
    end
end

function why = epochCarryReason(expectedPairs, sessionId, epochString, clock)
%EPOCHCARRYREASON Why the epoch anchor fold would refuse this presentation's
%   manipulation ([epoch-less presentations carry]), '' when it would not.
%   The clock rules are ndi.migrate.internal.epochAnchorFold's clockTerm.
    why = '';
    switch clock
        case ''
            % no element_epoch, epochclocktimes, ingested epoch table or
            % presentation_time.bin clock (Jess Haley, 2026-11-26, "Build it
            % that way"; 2026-12-18 [stimulator clock from the ingested
            % epoch table]). An epoch
            % that is not minted at all is named first: it is the reason
            % that holds whatever the clock.
            if isempty(sessionId) || ~isKey(expectedPairs, ...
                    did2.convert.epochIndex.pairKey(sessionId, epochString))
                why = 'no_epoch_minted';
            else
                why = 'no_clock_record';
            end
            return;
        case {'utc', 'dev_local_time', 'dev_global_time', ...
                'exp_global_time', 'approx_utc', 'approx_dev_global_time', ...
                'approx_exp_global_time'}
        case 'no_time'
            why = 'clock_no_time';
            return;
        case 'inherited'
            why = 'clock_inherited';
            return;
        otherwise
            why = 'clock_unknown';
            return;
    end
    if isempty(sessionId) || ~isKey(expectedPairs, ...
            did2.convert.epochIndex.pairKey(sessionId, epochString))
        why = 'no_epoch_minted';
    end
end

function report = tallyStimulusKinds(report, rep, decomposed)
%TALLYSTIMULUSKINDS Add one presentation's per-kind stimulus counts to the
%   pass report: `stimulus_kinds` sums them over all presentations read, and
%   `presentations_by_kind` counts presentations by the SET of kinds they hold
%   (e.g. 'blank+grating', 'blank+stochasticgridstim'), split decomposed /
%   refused. A presentation whose report carries no `stimulus_kinds` is
%   counted under '(not classified)'.
    kindsKey = '(not classified)';
    if isfield(rep, 'stimulus_kinds') && isstruct(rep.stimulus_kinds)
        k = rep.stimulus_kinds;
        if isempty(report.stimulus_kinds)
            report.stimulus_kinds = k;
        else
            fns = fieldnames(k);
            for f = 1:numel(fns)
                report.stimulus_kinds.(fns{f}) = ...
                    report.stimulus_kinds.(fns{f}) + k.(fns{f});
            end
        end
        fns = fieldnames(k);
        held = fns(cellfun(@(n) k.(n) > 0, fns));
        if isempty(held)
            kindsKey = '(no stimuli)';
        else
            kindsKey = strjoin(sort(held(:)'), '+');
        end
    end
    rows = report.presentations_by_kind;
    hit = 0;
    for r = 1:numel(rows)
        if strcmp(rows(r).kinds, kindsKey); hit = r; break; end
    end
    if hit == 0
        rows(end+1) = struct('kinds', kindsKey, 'decomposed', 0, 'refused', 0);
        hit = numel(rows);
    end
    if decomposed
        rows(hit).decomposed = rows(hit).decomposed + 1;
    else
        rows(hit).refused = rows(hit).refused + 1;
    end
    report.presentations_by_kind = rows;
end

function id = bodyBaseId(b)
    id = '';
    if ~isempty(ndi.document.idOf(b))
        id = ndi.document.idOf(b);
    end
end

% ---- v1 source detection ---------------------------------------------------

function [kind, srcPath] = detectV1Source(ndiDir)
    kind = 'none';
    srcPath = '';

    didSqlite = fullfile(ndiDir, 'did-sqlite.sqlite');
    if isfile(didSqlite)
        kind = 'sqlite';
        srcPath = didSqlite;
        return;
    end

    sqliteListing = dir(fullfile(ndiDir, '*.sqlite'));
    sqliteListing = sqliteListing(~[sqliteListing.isdir]);
    % a migration OUTPUT is never a v1 source (did_v2.sqlite, or the earlier
    % V_eta.sqlite: [V2 database file renamed])
    sqliteListing = sqliteListing(~ismember(lower({sqliteListing.name}), ...
        {'did_v2.sqlite', 'v_eta.sqlite'}));
    if ~isempty(sqliteListing)
        kind = 'sqlite';
        srcPath = fullfile(ndiDir, sqliteListing(1).name);
        return;
    end

    dumbListing = dir(fullfile(ndiDir, 'Object_id_*_v*.json'));
    if ~isempty(dumbListing)
        kind = 'dumbjsondb';
        srcPath = ndiDir;
        return;
    end
    nested = {'.dumbjsondb', 'dumbjsondb'};
    for k = 1:numel(nested)
        cand = fullfile(ndiDir, nested{k});
        if isfolder(cand) && ~isempty(dir(fullfile(cand, 'Object_id_*_v*.json')))
            kind = 'dumbjsondb';
            srcPath = ndiDir;
            return;
        end
    end
end

% ---- read the target database's bodies (idempotent re-run path) ------------

function [bodies, srcInfo] = readBodiesFromTarget(dstPath)
    srcInfo = struct('kind', 'none', 'path', dstPath);
    db = did2.database.sqlitedb(dstPath);
    dbCleanup = onCleanup(@() db.close());
    ids = db.allIds();
    bodies = cell(numel(ids), 1);
    for k = 1:numel(ids)
        doc = db.get(ids{k});
        bodies{k} = doc.toStruct();
    end
    % the report of the run that wrote it, so its gaps are accepted again
    % ([gap accepted when the report lists it]: "the report stays in the
    % dataset, so a later re-check reads it too")
    loadStoredMigrationReport(db, bodies);
end

function loadStoredMigrationReport(db, bodies)
%LOADSTOREDMIGRATIONREPORT Load the report attached to the database's
%   `migration` document into did2.convert.migrationReport. A database with
%   no migration record (migrated before 2026-11-01) loads nothing, and a
%   document whose required field it never stated then fails its re-check.
    migrationIds = {};
    for k = 1:numel(bodies)
        b = bodies{k};
        if isfield(b, 'document_class') && strcmp(char(b.document_class.class_name), 'migration')
            migrationIds{end+1} = char(ndi.document.idOf(b)); %#ok<AGROW>
        end
    end
    if isempty(migrationIds)
        return;
    end
    for k = 1:numel(bodies)
        b = bodies{k};
        if ~isfield(b, 'document_class') || ~strcmp(char(b.document_class.class_name), 'opaque_body') ...
                || ~isfield(b, 'depends_on') || ~isstruct(b.depends_on)
            continue;
        end
        owners = {b.depends_on(strcmp({b.depends_on.name}, 'owner_id')).document_id};
        if ~any(ismember(owners, migrationIds))
            continue;
        end
        % every record's report: one per dataset ([one migration document
        % per dataset], Jess Haley, 2026-11-03)
        report = jsondecode(fileread(db.filePath(ndi.document.idOf(b), 'body_data_0')));
        did2.convert.migrationReport('load', report);
    end
end

function reportCarries(rows, reason)
%REPORTCARRIES Each {id, row, dependency} carry of NDI's second pass, in the
%   run's migration report ([migration report is an attached file], Jess
%   Haley, 2026-11-01: `carried_as_v1` (document_id, class, carry, reason)).
    if ~isstruct(rows)
        return;
    end
    for k = 1:numel(rows)
        why = reason;
        if isfield(rows, 'dependency') && ~isempty(rows(k).dependency)
            why = sprintf('%s (it depends on %s)', reason, char(rows(k).dependency));
        end
        did2.convert.migrationReport('carried', char(rows(k).id), '', ...
            char(rows(k).row), why);
    end
end

% ---- backup ----------------------------------------------------------------

function copyBackup(ndiDir, backupDir)
    mkdir(backupDir);
    [ok, msg, msgid] = copyfile(fullfile(ndiDir, '*'), backupDir, 'f');
    if ~ok
        error('NDI:migrate:backupFailed', ...
            'Failed to copy "%s" to "%s": %s (%s)', ...
            ndiDir, backupDir, msg, msgid);
    end
end

% ---- lock helpers (atomic create via java.io.File) -------------------------

function handle = acquireLock(lockFile)
    f = java.io.File(lockFile);
    try
        created = f.createNewFile();
    catch err
        error('NDI:migrate:locked', ...
            'Failed to create lock "%s": %s', lockFile, err.message);
    end
    if ~created
        error('NDI:migrate:locked', ...
            ['Migration lock "%s" already exists. Another migration ' ...
             'may be running; delete the file if you are sure it is ' ...
             'stale.'], lockFile);
    end
    handle = char(lockFile);
end

function releaseLock(lockFile)
    try
        if isfile(lockFile)
            delete(lockFile);
        end
    catch
        % Best-effort release; never raise from cleanup.
    end
end

% ---- quarantine sidecar ----------------------------------------------------

function writeQuarantineFile(quarantineFile, quarantineStructArray)
    text = jsonencode(quarantineStructArray);
    fid = fopen(quarantineFile, 'w');
    if fid < 0
        error('NDI:migrate:quarantineWriteFailed', ...
            'Failed to open quarantine file "%s" for writing.', ...
            quarantineFile);
    end
    closer = onCleanup(@() fclose(fid));
    fwrite(fid, text, 'char');
end

% ---- summary printer -------------------------------------------------------

function printSummary(result)
    fprintf('ndi.migrate.local summary for "%s":\n', result.path);
    if result.alreadyMigrated
        [~, dstName, dstExt] = fileparts(result.destination);
        fprintf('  already-migrated fast pass (%s present).\n', [dstName dstExt]);
    else
        fprintf('  source:           %s (%s)\n', ...
            result.source.kind, result.source.path);
    end
    fprintf('  destination:      %s\n', result.destination);
    fprintf('  dry-run:          %d\n', result.dryRun);
    fprintf('  wrote destination:%d\n', result.wroteDestination);
    fprintf('  backup created:   %d (path: %s)\n', ...
        result.backup.created, result.backup.path);
    fprintf('  total docs:       %d\n', result.summary.total);
    fprintf('  migrated:         %d\n', result.summary.migrated_count);
    fprintf('  quarantined:      %d\n', result.summary.quarantine_count);
    if isfield(result.summary, 'carried_as_v1')
        fprintf('  carried as v1:    %d (stamped did_v1)\n', result.summary.carried_as_v1);
    end
    fprintf('  orphan refs:      %d (of %d edges)\n', ...
        result.references.orphan_count, result.references.edges_examined);
    % The ensemble verify-before-delete gate. It is a DATA-LOSS gate
    % (V_eta_ensemble_plan.md deferred task 4) and until this line it was
    % computed on every run and rendered by nothing -- stored at
    % result.secondPass.ensembleMembership and read by no printer, no
    % workflow and no digest in any of the three repositories.
    %
    % (This sentence used to continue "The other 14 second-pass reports are in
    % the same position". THE NUMBER IS DELETED RATHER THAN CORRECTED: it is a
    % hand-kept count sitting beside the thing it counts, it drifts one
    % further every time a sub-pass is added, and it drifts in the reassuring
    % direction -- fewer unrendered reports than there really are. The
    % `result.secondPass` struct built above is its own denominator, and the
    % standing fact is unchanged: MOST second-pass reports are still stored
    % and rendered by nothing. Two are rendered because they are sub-passes
    % that can LOSE A DOCUMENT: this one, the ensemble verify-before-delete
    % gate; and printSubjectStrainSummary below, which removes the moved
    % genetic-strain-type and duplicate species assertions.
    % printOntologyRowSummary below that renders the table-row count: since
    % [table rows carried as v1] (Jess Haley, 2026-10-30) that step drops
    % nothing, and it is printed so the carried rows have a denominator.)
    ensembleReport = [];
    if isfield(result, 'secondPass') && isstruct(result.secondPass) ...
            && isfield(result.secondPass, 'ensembleMembership')
        ensembleReport = result.secondPass.ensembleMembership;
    end
    gateLines = ndi.migrate.internal.ensembleGateReport(ensembleReport);
    for k = 1:numel(gateLines)
        fprintf('%s\n', gateLines{k});
    end
    printSubjectStrainSummary(result);
    printOntologyRowSummary(result);
end

function printSubjectStrainSummary(result)
%PRINTSUBJECTSTRAINSUMMARY Render the #78 subject-strain report.
%
%   RENDERED, not merely stored, because this pass REMOVES DOCUMENTS -- the
%   genetic-strain-type assertion and the duplicate species assertion. A pass
%   that deletes and is measured by nothing is the defect this whole exercise
%   is about (did2.convert.resolveSessionAnchors ran over 127,719 documents
%   called from nothing for a day, and nothing was missing from any log
%   because a pass that produces no output produces no missing output). The
%   note above this function says the other 13 reports are still in that
%   position; this one is claimed here for the same reason the ensemble gate
%   is -- it is the only other sub-pass that can lose a document.
    r = [];
    if isfield(result, 'secondPass') && isstruct(result.secondPass) ...
            && isfield(result.secondPass, 'subjectStrainAssembly')
        r = result.secondPass.subjectStrainAssembly;
    end
    fprintf('  subject-strain assembly (#78):\n');
    if isempty(r) || ~isstruct(r)
        % NOT "nothing to do". Three different things produce this and none of
        % them is a clean run: a non-V_eta target, an empty document set, or
        % the pass threw and its warning is above.
        fprintf(['    DID NOT RUN -- non-V_eta target, no documents, or the ' ...
                 'pass threw (see the warning above). This is NOT "nothing ' ...
                 'to assemble".\n']);
        return;
    end
    fprintf(['    DENOMINATOR: %d did_v1 body(ies) read, %d migrated ' ...
             'document(s) indexed (%d term_assertion, %d reference edge).\n'], ...
        r.v1_bodies_inspected, r.documents_inspected, ...
        r.term_assertions_indexed, r.reference_edges_indexed);
    fprintf(['    openMINDS: %d body(ies), %d openminds_subject, %d of them ' ...
             'Strain (%d Strain under another openminds class, untouched).\n'], ...
        r.v1_openminds_bodies, r.v1_openminds_subject_bodies, ...
        r.strain_docs_seen, r.strain_under_other_openminds_class);
    if r.strain_docs_seen == 0
        % The two zeroes that must never print the same. A batch with no
        % openminds_subject bodies at all and a batch full of them that
        % happens to carry no Strain are different facts.
        fprintf(['    NO STRAIN DOCUMENT IN REACH -- nothing to assemble. ' ...
                 'Read the openMINDS line above before reading this as ' ...
                 'clean: 0 of 0 and 0 of many are different results.\n']);
        return;
    end
    fprintf(['    strains: %d candidate(s) -> %d distinct (%d document(s) ' ...
             'collapsed), %d incomplete, %d not in the migrated set, ' ...
             '%d not a term_assertion.\n'], ...
        r.strains_candidate, r.distinct_strains, r.strain_docs_collapsed, ...
        r.strains_incomplete, r.strain_docs_not_in_migrated_set, ...
        r.strain_docs_not_a_term_assertion);
    fprintf(['    pedigree: %d reference(s) -> %d derived_from relation(s), ' ...
             '%d unresolved, %d cycle(s), ' ...
             '%d not corroborated by an openminds_# edge.\n'], ...
        r.background_refs_seen, r.background_edges, r.background_unresolved, ...
        r.pedigree_cycles, r.background_refs_not_in_openminds_edges);
    fprintf(['    instance_of: %d subject(s) made an instance of their strain ' ...
             '(their strain assertion replaced), %d strain assertion(s) with ' ...
             'no subject; %d assertion(s) minted about the strains.\n'], ...
        r.instance_of_minted, r.strain_assertions_without_subject, ...
        r.strain_assertions_minted);
    fprintf(['    moved onto the strain: %d of %d genetic-strain-type ' ...
             'assertion(s) removed; KEPT -- %d value not on the strain, ' ...
             '%d shared with an unassembled strain, %d wrong/absent subject, ' ...
             '%d of an ancestor strain, %d pinned by an inbound edge, ' ...
             '%d not a term assertion.\n'], ...
        r.gst_assertions_removed, r.gst_fragments_seen, ...
        r.gst_kept_value_not_on_strain, r.gst_kept_shared_with_unassembled, ...
        r.gst_kept_wrong_subject, r.gst_kept_not_the_subjects_strain, ...
        r.gst_kept_pinned, r.gst_kept_not_a_term_assertion);
    fprintf(['    species: %d fragment(s), %d duplicate group(s) in scope, ' ...
             '%d assertion(s) removed, %d pinned and kept.\n'], ...
        r.species_fragments_seen, r.species_duplicate_groups, ...
        r.species_assertions_removed, r.species_kept_pinned);
    fprintf(['    ancestor strain assertions on their subject %d: removed %d ' ...
             '(reachable through derived_from; Jess Haley 2026-10-21), kept ' ...
             'unreachable %d, kept pinned %d\n'], ...
        r.background_strain_assertions_on_subject, ...
        r.background_strain_assertions_removed, ...
        r.background_kept_unreachable, r.background_kept_pinned);
    fprintf(['    scope %s%s: %d entit(ies) a session-scoped key would leave ' ...
             'beyond a dataset-scoped one, across %d cross-session group(s); ' ...
             'merged this run %d (Jess Haley 2026-10-21: shared entities at ' ...
             'the dataset level)\n'], r.scope, ...
        ifDataset(r.dataset_id), r.cross_session_collapsible, ...
        r.cross_session_groups, r.cross_session_merged);
    fprintf(['    MEASURED, NOT ACTED ON: %d duplicate species group(s) this family ' ...
             'did not cause.\n'], r.duplicate_species_groups_out_of_scope);
end

function s = ifDataset(id)
s = '';
if ~isempty(id)
    s = [' ' id];
end
end

function printOntologyRowSummary(result)
%PRINTONTOLOGYROWSUMMARY Render the ontology table-row count.
%
%   [table rows carried as v1] (Jess Haley, 2026-10-30): every v1
%   `ontologyTableRow` is carried whole as v1 by pass 1; the second pass
%   resolves no subject and re-folds nothing. This prints the denominator and
%   how many rows the migrated set still holds as a table row.
    r = [];
    if isfield(result, 'secondPass') && isstruct(result.secondPass) ...
            && isfield(result.secondPass, 'ontologyRowsCarried')
        r = result.secondPass.ontologyRowsCarried;
    end
    fprintf('  ontology table rows ([table rows carried as v1]):\n');
    if isempty(r) || ~isstruct(r)
        % NOT "no rows": the count did not run (no V_eta second pass, or it
        % threw and its warning is above).
        fprintf(['    NOT MEASURED -- the count did not run (see any warning ' ...
                 'above). This is NOT "no rows".\n']);
        return;
    end
    fprintf(['    DENOMINATOR: %d did_v1 body(ies) read, %d migrated ' ...
             'document(s) read.\n'], ...
        reportNum(r, 'v1_bodies_inspected'), ...
        reportNum(r, 'documents_inspected'));
    fprintf(['    rows: %d did_v1 ontologyTableRow body(ies); %d still a ' ...
             'table row (carried); %d not found as a table row.\n'], ...
        reportNum(r, 'v1_ontology_rows'), ...
        reportNum(r, 'rows_carried'), ...
        reportNum(r, 'rows_not_carried'));
    if reportNum(r, 'rows_not_carried') > 0
        fprintf(['    *** %d row(s) are not carried as a table row; ' ...
                 '[table rows carried as v1] expects every row carried.\n'], ...
            reportNum(r, 'rows_not_carried'));
    end
end

function v = reportNum(r, name)
%REPORTNUM The named counter as a number, or -1 when the field is absent.
%
%   -1 rather than 0 ON PURPOSE. A report struct that predates a counter
%   would otherwise print a clean zero for a thing that was never measured,
%   which is the exact substitution this whole summary exists to prevent. A
%   -1 in the log is unmistakably "this build did not have that counter".
v = -1;
if isstruct(r) && isfield(r, name) && ~isempty(r.(name)) ...
        && (isnumeric(r.(name)) || islogical(r.(name)))
    v = double(r.(name));
end
end

function v = charOrEmpty(s, name)
%CHAROREMPTY The named field of S as char, or '' when absent or empty.
v = '';
if isstruct(s) && isscalar(s) && isfield(s, name) && ~isempty(s.(name))
    v = char(s.(name));
end
end

function docId = lookupEpochDoc(epochByPair, epochStr, sessionId)
%LOOKUPEPOCHDOC The `epoch` document id for (SESSIONID, EPOCHSTR), or ''.
%   THE KEY IS THE PAIR, NEVER THE STRING. epochMint measured
%   `epochid.epochid` reused across sessions in 142 of corpus B's 149 distinct
%   ids, so a string-only lookup would hand back an epoch from another
%   session's recording. Half a key is not a key: a missing session id
%   resolves to nothing rather than to a guess.
docId = '';
epochStr  = char(epochStr);
sessionId = char(sessionId);
if isempty(epochStr) || isempty(sessionId)
    return;
end
key = [sessionId '|' epochStr];
if isKey(epochByPair, key)
    docId = epochByPair(key);
end
end

function assertUniqueIds(docs)
%ASSERTUNIQUEIDS Error, naming them, when two migrated documents share an id.
    ids = cellfun(@(d) char(did2.document.idOf(d)), docs, 'UniformOutput', false);
    [u, ~, j] = unique(ids);
    counts = accumarray(j(:), 1);
    dup = u(counts > 1);
    if isempty(dup)
        return;
    end
    lines = {};
    for q = 1:min(numel(dup), 10)
        hit = find(strcmp(ids, dup{q}));
        cls = cellfun(@(k) char(docs{k}.className()), num2cell(hit), ...
            'UniformOutput', false);
        lines{end+1} = sprintf('  %s x%d: %s', dup{q}, numel(hit), ...
            strjoin(cls, ', ')); %#ok<AGROW>
    end
    error('NDI:migrate:duplicateIds', ...
        ['%d id(s) are carried by more than one migrated document (of %d); ' ...
         'nothing was written. First %d (id xN: classes):\n%s'], ...
        numel(dup), numel(docs), numel(lines), strjoin(lines, newline));
end

function text = byKindText(byKind)
%BYKINDTEXT 'kind n, kind n' for a by-value-kind count struct, 'none' when empty.
names = fieldnames(byKind);
parts = cell(1, numel(names));
for q = 1:numel(names)
    parts{q} = sprintf('%s %d', names{q}, byKind.(names{q}));
end
text = strjoin(parts, ', ');
if isempty(text)
    text = 'none';
end
end

function t = deferredIdsText(ids)
%DEFERREDIDSTEXT ': id, id, ...' for a non-empty list of ids, else ''.
    t = '';
    if ~isempty(ids)
        t = [': ' strjoin(cellfun(@char, ids, 'UniformOutput', false), ', ')];
    end
end
