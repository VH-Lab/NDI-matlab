function report = runSession(where, source, varargin)
%RUNSESSION Run one session's import: its steps in the decided order, one commit each.
%
%   REPORT = ndi.v2.writer.runSession(WHERE, SOURCE, 'Name', value, ...)
%   imports one session into the v2 database WHERE names (as
%   ndi.v2.writer.run takes it), in the order of [the order of an import's
%   steps] (did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess
%   Haley, 2026-12-27; VH-Lab/NDI-matlab#1508): "one session's import runs:
%   entity and rig rows; then epochs (sync or from a table); then rows
%   naming epochs; then stimulus decoding; then matching rigs that record
%   at once (clock alignments). Each step is its own commit; a row naming
%   an epoch that does not exist yet is refused."
%
%   SOURCE is a template folder (ndi.v2.writer.readFolder: [the template
%   folder on disk]) or the parts of a write call (ndi.v2.writer.part).
%   Its parts are put in the steps by ndi.v2.writer.sessionSteps.
%
%   WIRING ROWS (VH-Lab/NDI-matlab#1536): the folder's wiring.csv (or the
%   'Wiring' sheet) is made into its rig setup groups, their `member of`
%   rows and the `connected to` wirings (ndi.v2.writer.wiringParts; [one
%   epoch group per rig setup], [a rig setup's group starts with its first
%   epoch], Jess Haley, 2026-12-27 and 2026-12-31), planned in the step
%   'rows naming epochs', after the epochs are committed: a wiring names
%   its epochs, and a group is placed by them. A wiring row's 'all' is
%   every epoch of its session the epoch tables name or the database holds
%   when the step runs. A wiring row that is refused stops the import at
%   that step, as any refused row does (REPORT.wiring). Each
%   step with parts is one ndi.v2.writer.run, so one commit, all or
%   nothing; the steps run in order and the first step that is refused
%   stops the import: the steps before it stay committed, the steps after
%   it are not run (REPORT.partial). Because a step plans against what the
%   steps before it committed, a row naming an epoch neither stored nor
%   written by the epochs step is refused ('unresolved' from the planner),
%   never guessed.
%
%   Options:
%     'Session'           the session's document id: given to the epoch
%                         sync and stimulus decoding hooks, and the session
%                         whose stored epochs are checked before a sync
%     'EpochSync'         epochs by sync ([epochs from a table]: a mode
%                         besides epochs from a table): a function handle
%                         R = F(WHERE, SESSION) that writes the session's
%                         epochs and returns a struct with `committed`
%                         (logical) and `refusals`; it commits without a
%                         preview, reporting what it could not place
%                         ([epoch sync commits without a preview]). Not
%                         called when the session already holds epochs
%                         ("epochs already in the database (ingested or
%                         migrated) are never re-synced"), or in a preview.
%                         One session's epochs come from a sync or from a
%                         table, not both (ndi:v2:writer:twoEpochModes)
%     'StimulusDecoding'  the stimulus decoding step: a function handle of
%                         the same form, called after the rows naming
%                         epochs; not called in a preview. The decided
%                         step is ndi.v2.writer.decodeStimuli:
%                         @(w, s) ndi.v2.writer.decodeStimuli(w, s, 'Reader', F)
%                         (VH-Lab/NDI-matlab#1537)
%     'Steps'             a part's step, where the rule does not see it
%                         (ndi.v2.writer.sessionSteps)
%     'RigMatching'       rig matching (VH-Lab/NDI-matlab#1538): a function
%                         handle P = F(WHERE, SESSION) that PROPOSES the
%                         session's clock_alignment rows and returns a
%                         struct with `parts` (and `report`), as
%                         ndi.v2.writer.rigMatching does. Its parts are
%                         PREVIEWED, never committed ([matched clock
%                         alignments are previewed], Jess Haley,
%                         2026-12-31: rig matching "proposes rows for
%                         preview and never commits on its own"): after the
%                         step's own clock_alignment parts (the rows a
%                         person gives, committed as before), they are
%                         planned with 'Preview' true, and REPORT
%                         .rig_matching holds the proposal and its preview.
%                         A person commits them by giving the rows on a
%                         later run. Not called in a preview, or when an
%                         earlier step was refused
%     'Wiring'            the wiring sheet, for parts given in memory (a
%                         sheet or table with the columns probe, channels,
%                         subject, epoch, session; ndi.v2.writer.wiringRows).
%                         From a folder, its wiring.csv; giving both is an
%                         error (ndi:v2:writer:twoWirings)
%     'Preview'           true: plan the first step that has parts and
%                         write nothing; the steps after it are 'not
%                         previewed', since they plan against what it
%                         commits
%     'Inputs'            for parts given in memory: the input files of
%                         every step's commit (ndi.v2.writer.run). From a
%                         folder, each step's commit lists the files of its
%                         own tables (readFolder's INFO.tables.files)
%     'Mode', 'Reason', 'By', 'StagedTerms', 'StagedBindings',
%     'KeepDependents', 'Reimport'
%                         passed to every step's ndi.v2.writer.run
%
%   REPORT:
%     session    'Session'
%     folder     readFolder's INFO, when SOURCE is a folder ([] otherwise)
%     steps      1x5, in order: name, labels (its parts), rows (their
%                rows, the denominator), status, commit_id, report (run's
%                report, or the hook's)
%                status: 'committed'; 'refused'; 'previewed'; 'nothing to
%                do' (no parts, no hook); 'proposed' (rig matching: no
%                rows given, its proposal previewed, nothing written); 'not run' (an earlier step was
%                refused); 'not previewed'; 'not run in a preview' (a hook);
%                'epochs already held' (a sync not called); 'not measured'
%                (the database cannot say whether the session holds
%                epochs, so no sync is run: the import stops there)
%     committed  true when no step was refused and the import was not a preview
%     partial    true when a step was refused after an earlier one committed
%     stopped_at the refused step's name ('' when none)
%     rig_matching  [] when no 'RigMatching' was called; else a struct:
%                proposal (what the handle returned), preview (run's
%                report of planning its parts, Preview true; [] when it
%                proposed nothing), committed (false, always)
%     wiring     ndi.v2.writer.wiringRows's REPORT for the wiring rows ([]
%                when the import has none, or the step was not reached):
%                its rows (the denominator), the groups, members and
%                wirings it wrote, the rig setups, the subject column
%                (listed, not written: wiringRows), and its refusals
%
%   Example:
%     r = ndi.v2.writer.runSession(dataset, '/data/import_2026_12/session_1', ...
%             'Session', sessionId, 'By', '0000-0002-1825-0097');
%     {r.steps.name; r.steps.status}
%
%   See also ndi.v2.writer.sessionSteps, ndi.v2.writer.readFolder, ndi.v2.writer.run,
%   ndi.v2.writer.decodeStimuli.

p = inputParser;
p.addParameter('Session', '');
p.addParameter('EpochSync', []);
p.addParameter('StimulusDecoding', []);
p.addParameter('Steps', {});
p.addParameter('Wiring', []);
p.addParameter('RigMatching', []);
p.addParameter('Preview', false);
p.addParameter('Inputs', []);
p.addParameter('Mode', 'update');
p.addParameter('Reason', '');
p.addParameter('By', '');
p.addParameter('StagedTerms', struct('label', {}, 'definition', {}));
p.addParameter('StagedBindings', struct('variable', {}));
p.addParameter('KeepDependents', false);
p.addParameter('Reimport', false);
p.parse(varargin{:});
o = p.Results;
session = char(o.Session);
info = [];
if ischar(source) || (isstring(source) && isscalar(source))
    [parts, info] = ndi.v2.writer.readFolder(char(source));
else
    parts = source;
end
wiring = [];
if ~isempty(o.Wiring)
    if ~isempty(info) && ~isempty(info.wiring) && ~isempty(info.wiring.cells)
        error('ndi:v2:writer:twoWirings', ['The folder has a wiring.csv with rows and a ''Wiring'' ' ...
            'sheet is given too: give one.']);
    end
    wiring = ndi.v2.writer.readInput(o.Wiring);
    wiring = wiring(1);
elseif ~isempty(info) && ~isempty(info.wiring) && ~isempty(info.wiring.cells)
    wiring = info.wiring;
end
ctx = ndi.v2.writer.context(where);
epochType = 'EMPTY:0000383';
if isfield(ctx, 'epochType') && ~isempty(ctx.epochType)
    epochType = char(ctx.epochType);
end
steps = ndi.v2.writer.sessionSteps(parts, 'Steps', o.Steps, 'EpochType', epochType);
if ~isempty(o.EpochSync) && ~isempty(steps(2).parts)
    error('ndi:v2:writer:twoEpochModes', ['One session''s epochs come from a sync or from a table ' ...
        '([epochs from a table]), and this import has both: an EpochSync and the epoch table(s) %s.'], ...
        strjoin(steps(2).labels, ', '));
end
hooks = {[], o.EpochSync, [], o.StimulusDecoding, []};
if (any(~cellfun(@isempty, hooks)) || ~isempty(o.RigMatching)) && isempty(session)
    error('ndi:v2:writer:noSession', ['An EpochSync, StimulusDecoding or RigMatching is called for a ' ...
        'session: give ''Session''.']);
end
runArgs = {'Mode', o.Mode, 'Reason', o.Reason, 'By', o.By, 'StagedTerms', o.StagedTerms, ...
    'StagedBindings', o.StagedBindings, 'KeepDependents', o.KeepDependents, 'Reimport', o.Reimport};
report = struct('session', session, 'folder', info, ...
    'steps', struct('name', {steps.name}, 'labels', {steps.labels}, 'rows', {steps.rows}, ...
    'status', 'not run', 'commit_id', '', 'report', []), ...
    'committed', false, 'partial', false, 'stopped_at', '', 'wiring', [], 'rig_matching', []);
anyCommitted = false;
previewed = false;
for s = 1:numel(steps)
    st = steps(s);
    if previewed
        report.steps(s).status = 'not previewed';
        continue;
    end
    if ~isempty(hooks{s})
        if logical(o.Preview)
            report.steps(s).status = 'not run in a preview';
            continue;
        end
        if s == 2
            held = holdsEpochs(ctx, epochType, session);
            if isempty(held)
                % not measured: a sync is never run on a guess
                report = stop(report, s, anyCommitted);
                report.steps(s).status = 'not measured';
                return;
            elseif held
                report.steps(s).status = 'epochs already held';
                continue;
            end
        end
        r = hooks{s}(where, session);
        report.steps(s).report = r;
        if isfield(r, 'commit_id')
            report.steps(s).commit_id = r.commit_id;
        end
        if isfield(r, 'committed') && logical(r.committed)
            report.steps(s).status = 'committed';
            anyCommitted = true;
            continue;
        end
        if isfield(r, 'refusals') && isempty(r.refusals) && isfield(r, 'committed')
            report.steps(s).status = 'nothing to do';   % ran, wrote nothing, refused nothing
            continue;
        end
        report = stop(report, s, anyCommitted);
        return;
    end
    if s == 3 && ~isempty(wiring)
        % the wiring rows, made now: their 'all' reads the epochs the
        % epochs step committed
        [wp, wr] = ndi.v2.writer.wiringParts(wiring, 'Epochs', sessionEpochs(ctx, epochType, wiring, steps(2)));
        report.wiring = wr;
        report.steps(s).rows = report.steps(s).rows + wr.rows;
        if ~isempty(wr.refusals)
            report.steps(s).report = struct('refusals', wr.refusals);
            report = stop(report, s, anyCommitted);
            return;
        end
        st.parts = [reshape(st.parts, 1, []), wp];
        st.labels = [reshape(st.labels, 1, []), {wp.label}];
        report.steps(s).labels = st.labels;
    end
    if isempty(st.parts)
        report.steps(s).status = 'nothing to do';
        if s == 5
            report = proposeRigMatching(report, where, session, o, runArgs);
        end
        continue;
    end
    args = [runArgs, {'Preview', logical(o.Preview), 'Call', ['ndi.v2.writer.runSession: ' st.name]}];
    inputs = stepInputs(info, st.labels, o.Inputs);
    if ~isempty(inputs)
        args = [args, {'Inputs', inputs}]; %#ok<AGROW>
    end
    r = ndi.v2.writer.run(where, st.parts, args{:});
    report.steps(s).report = r;
    if ~isempty(r.refusals)
        report = stop(report, s, anyCommitted);
        return;
    end
    if logical(o.Preview)
        report.steps(s).status = 'previewed';
        previewed = true;
        continue;
    end
    report.steps(s).status = 'committed';
    report.steps(s).commit_id = r.commit_id;
    anyCommitted = true;
    if s == 5
        report = proposeRigMatching(report, where, session, o, runArgs);
    end
end
report.committed = ~logical(o.Preview);
end

function report = proposeRigMatching(report, where, session, o, runArgs)
% rig matching's proposal, previewed and never committed ([matched clock
% alignments are previewed])
if isempty(o.RigMatching) || logical(o.Preview)
    return;
end
proposal = o.RigMatching(where, session);
rm = struct('proposal', proposal, 'preview', [], 'committed', false);
if isstruct(proposal) && isfield(proposal, 'parts') && ~isempty(proposal.parts)
    rm.preview = ndi.v2.writer.run(where, proposal.parts, runArgs{:}, 'Preview', true, ...
        'Call', 'ndi.v2.writer.runSession: rig matching (proposed)');
end
report.rig_matching = rm;
if strcmp(report.steps(5).status, 'nothing to do')
    report.steps(5).status = 'proposed';
end
end

function report = stop(report, s, anyCommitted)
report.steps(s).status = 'refused';
report.stopped_at = report.steps(s).name;
report.partial = anyCommitted;
for t = s + 1:numel(report.steps)
    report.steps(t).status = 'not run';
end
end

function tf = holdsEpochs(ctx, epochType, session)
% whether the session holds stored epochs: [] (not measured) when the
% database cannot be asked
if ~isfield(ctx, 'entitiesOf')
    tf = [];
    return;
end
tf = ~isempty(ctx.entitiesOf(epochType, session));
end

function inputs = stepInputs(info, labels, given)
if isempty(info)
    inputs = given;
    return;
end
inputs = {};
for k = 1:numel(labels)
    at = find(strcmp({info.tables.part}, labels{k}), 1);
    if isempty(at)
        if startsWith(labels{k}, 'wiring/')
            % the wiring rows' parts are made from wiring.csv
            w = info.inputs(endsWith(lower(info.inputs), [filesep 'wiring.csv']) | ...
                endsWith(lower(info.inputs), '/wiring.csv'));
            inputs = [inputs, setdiff(w, inputs, 'stable')]; %#ok<AGROW>
        end
        continue;
    end
    inputs = [inputs, info.tables(at).files]; %#ok<AGROW>
end
end

function m = sessionEpochs(ctx, epochType, wiring, epochStep)
% session local identifier -> the local identifiers of its epochs: the
% epoch tables' rows and, where the database can say, its stored epochs
% (what a wiring row's 'all' expands to)
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
c = find(strcmp(wiring.columns, 'session'), 1);
if isempty(c)
    return;
end
sessions = unique(cellfun(@(v) strtrim(char(v)), wiring.cells(:, c), 'UniformOutput', false));
sessions = sessions(~cellfun(@isempty, sessions));
for k = 1:numel(sessions)
    m(sessions{k}) = {};
end
for p = 1:numel(epochStep.parts)
    sh = ndi.v2.writer.readInput(epochStep.parts(p).rows, [], epochStep.parts(p).spec);
    sh = sh(1);
    li = find(strcmp(sh.columns, 'local_identifier'), 1);
    se = find(strcmp(sh.columns, 'session'), 1);
    if isempty(li) || isempty(se)
        continue;
    end
    for r = 1:size(sh.cells, 1)
        sk = strtrim(char(sh.cells{r, se}));
        if isKey(m, sk)
            m(sk) = [m(sk), {strtrim(char(sh.cells{r, li}))}];
        end
    end
end
if ~isfield(ctx, 'findLocal') || ~isfield(ctx, 'entitiesOf')
    return;
end
for k = 1:numel(sessions)
    found = ctx.findLocal(sessions{k}, '');
    for f = 1:numel(found)
        stored = ctx.entitiesOf(epochType, found(f).id);
        for e = 1:numel(stored)
            if isfield(stored{e}, 'local_identifier') && ~isempty(stored{e}.local_identifier)
                m(sessions{k}) = [m(sessions{k}), {char(stored{e}.local_identifier)}];
            end
        end
    end
    m(sessions{k}) = unique(m(sessions{k}), 'stable');
end
end
