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
%   Its parts are put in the steps by ndi.v2.writer.sessionSteps. Each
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
%                do' (no parts, no hook); 'not run' (an earlier step was
%                refused); 'not previewed'; 'not run in a preview' (a hook);
%                'epochs already held' (a sync not called); 'not measured'
%                (the database cannot say whether the session holds
%                epochs, so no sync is run: the import stops there)
%     committed  true when no step was refused and the import was not a preview
%     partial    true when a step was refused after an earlier one committed
%     stopped_at the refused step's name ('' when none)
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
if any(~cellfun(@isempty, hooks)) && isempty(session)
    error('ndi:v2:writer:noSession', 'An EpochSync or StimulusDecoding is called for a session: give ''Session''.');
end
runArgs = {'Mode', o.Mode, 'Reason', o.Reason, 'By', o.By, 'StagedTerms', o.StagedTerms, ...
    'StagedBindings', o.StagedBindings, 'KeepDependents', o.KeepDependents, 'Reimport', o.Reimport};
report = struct('session', session, 'folder', info, ...
    'steps', struct('name', {steps.name}, 'labels', {steps.labels}, 'rows', {steps.rows}, ...
    'status', 'not run', 'commit_id', '', 'report', []), ...
    'committed', false, 'partial', false, 'stopped_at', '');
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
    if isempty(st.parts)
        report.steps(s).status = 'nothing to do';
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
end
report.committed = ~logical(o.Preview);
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
    inputs = [inputs, info.tables(at).files]; %#ok<AGROW>
end
end
