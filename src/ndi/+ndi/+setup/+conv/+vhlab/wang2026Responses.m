function T = wang2026Responses(S, options)
% WANG2026RESPONSES - firing rates of Wang et al. (2026), counted as in Shen Wang's code
%
% T = ndi.setup.conv.vhlab.wang2026Responses(S, ...)
%
% Counts the spikes of each neuron of the ndi.session S in the windows of Shen
% Wang's original analysis (see ndi.setup.conv.vhlab.wang2026ResponseWindows) for
% every epoch that has both visual ('vhvis_spike2') and projector
% ('vhprojector_spike2') stimulus presentations. These are the numbers of the
% tNNNNNtable.mat (Window "light") or tNNNNNtable_after1s.mat (Window
% "afterLight") files in the raw data. They are not background-subtracted.
%
% S must already have the 'stimulus_presentation' documents of both stimulators
% (ndi.setup.conv.vhlab.importWang2026Experiment makes them).
%
% T is a table with one row per neuron, epoch and visual stimulus:
%   neuron           - the neuron's element string
%   epoch            - the stimulus epoch id
%   stimid           - the visual stimulus number
%   isBlank          - true for the blank (spontaneous activity; row 1 of Shen's tables)
%   baseOri, baseContrast, orthoOri, orthoContrast, preferredC, orthoC, oriRange
%                    - columns 1-7 of Shen's tables: the visual gratings (a plaid's
%                      second grating is its 'ps_add') and the projector mask's
%                      parameters; see ndi.setup.conv.vhlab.wang2026StimulusValues
%   imageFile        - the projector mask's image file
%   nTrials          - the number of presentations
%   meanRate, semRate - mean firing rate (spikes/s) and its standard error
%   trialRates       - the firing rate of each presentation, in presentation order
%   visualParameters - all parameters of the visual stimulus
%   neuronEpoch      - the neuron's epoch id for this stimulus epoch
%
% The base direction of a run (Shen's p.angle, the BaseOri of the visual-only
% stimuli) is the visual angle of the first stimulus whose mask has
% PreferredC 0: in Shen's sheetlet that block shows the grating at p.angle. The
% mask names' 'Center' value is not used for this: it is an orientation in the
% mask's own coordinates (mod(compass2cartesian(angle)+90, 180)), so a run at
% 270 degrees has masks named Center_90.
%
% This function also takes name/value pairs:
% |---------------------------|--------------------------------------------------|
% | Window ("light")          | "light" or "afterLight"; see                     |
% |                           |   ndi.setup.conv.vhlab.wang2026ResponseWindows   |
% | Neurons ({})              | Cell array of ndi.element objects (default: all  |
% |                           |   elements of type 'spikes')                     |
% | Epochs ({})               | Stimulus epoch ids to use (default: all with      |
% |                           |   projector presentations)                       |
% | BlankEnd ("light")        | Passed to wang2026ResponseWindows: where the     |
% |                           |   blank's "light" window ends ("light" or        |
% |                           |   "visualOffset"; see the shenBlankEnd variable  |
% |                           |   of wang2026ExperimentTable)                    |
% | LightOnsetSkip (0.5)      | Passed to wang2026ResponseWindows: the time      |
% |                           |   after the visual onset that the "light" window |
% |                           |   starts (see shenLightOnsetSkip of              |
% |                           |   wang2026ExperimentTable)                       |
% | VisualOnlyEnd ("light")   | "visualOffset" ends the "light" window of the    |
% |                           |   stimuli without light (projector image without |
% |                           |   a mask, Shen's 'Black') at the visual offset,  |
% |                           |   as Shen's earlier code did (see                |
% |                           |   shenVisualOnlyEnd of wang2026ExperimentTable)  |
% | LightAnchor ("visual")    | "projector" starts the "light" window at the     |
% |                           |   light onset as Shen's time correction placed   |
% |                           |   it and ends it at the light offset (see        |
% |                           |   ndi.setup.conv.vhlab.wang2026ShenLightTimes    |
% |                           |   and shenLightAnchor of                         |
% |                           |   wang2026ExperimentTable); "visual" counts from |
% |                           |   the visual onset, as the archived              |
% |                           |   CrossSuppressionTable.m does                   |
% | AfterLightStimuli ([])    | Passed to wang2026ResponseWindows. Empty means   |
% |                           |   every stimulus that shows a visual grating     |
% |                           |   (contrast > 0), i.e. all but the light-only    |
% |                           |   stimuli. Shen's CrossSuppressionTable_after1s  |
% |                           |   hard-codes 1:72, which is that set for the     |
% |                           |   145-stimulus runs only (it is 1:56 for the     |
% |                           |   105-stimulus runs).                            |
%
% Example:
%   S = ndi.session.dir('/data/shen/2017-05-19');
%   T = ndi.setup.conv.vhlab.wang2026Responses(S, 'Window', "afterLight");
%
% See also: ndi.setup.conv.vhlab.wang2026ResponseWindows,
%   ndi.setup.conv.vhlab.importWang2026Experiment

    arguments
        S (1,1) ndi.session
        options.Window (1,1) string {mustBeMember(options.Window, ["light", "afterLight"])} = "light"
        options.Neurons cell = {}
        options.Epochs = {}
        options.AfterLightStimuli double = []
        options.BlankEnd (1,1) string {mustBeMember(options.BlankEnd, ["light", "visualOffset"])} = "light"
        options.LightOnsetSkip (1,1) double {mustBeNonnegative} = 0.5
        options.VisualOnlyEnd (1,1) string {mustBeMember(options.VisualOnlyEnd, ["light", "visualOffset"])} = "light"
        options.LightAnchor (1,1) string {mustBeMember(options.LightAnchor, ["visual", "projector"])} = "visual"
    end

    visual = S.getprobes('type', 'stimulator', 'name', 'vhvis_spike2');
    projector = S.getprobes('type', 'stimulator', 'name', 'vhprojector_spike2');
    if isempty(visual) || isempty(projector)
        error('ndi:setup:conv:vhlab:wang2026Responses:NoStimulators', ...
            'The session needs both the vhvis_spike2 and the vhprojector_spike2 stimulators.');
    end
    visual = visual{1};
    projector = projector{1};

    neurons = options.Neurons;
    if isempty(neurons)
        neurons = S.getelements('element.type', 'spikes');
    end

    decoder = ndi.app.stimulus.decoder(S);
    visualDocs = presentationDocs(S, visual);
    projectorDocs = presentationDocs(S, projector);
    epochs = intersect(fieldnames(visualDocs), fieldnames(projectorDocs), 'stable');
    if ~isempty(options.Epochs)
        wanted = matlab.lang.makeValidName(cellstr(string(options.Epochs)));
        epochs = intersect(epochs, wanted, 'stable');
    end

    rows = {};
    for e = 1:numel(epochs)
        vDoc = visualDocs.(epochs{e});
        pDoc = projectorDocs.(epochs{e});
        epochId = vDoc.document_properties.epochid.epochid;
        vp = vDoc.document_properties.stimulus_presentation;
        pp = pDoc.document_properties.stimulus_presentation;
        vTime = decoder.load_presentation_time(vDoc);
        pTime = decoder.load_presentation_time(pDoc);
        stimid = vp.presentation_order(:);
        projectorStimid = pp.presentation_order(:);
        if numel(projectorStimid) ~= numel(stimid)
            error('ndi:setup:conv:vhlab:wang2026Responses:CountMismatch', ...
                'Epoch %s has %d visual but %d projector presentations.', ...
                epochId, numel(stimid), numel(projectorStimid));
        end
        lightDuration = [pTime.offset]' - [pTime.onset]';
        shenLightOnset = [];
        if options.LightAnchor == "projector"
            if ~strcmp(char(pTime(1).clocktype), char(vTime(1).clocktype))
                error('ndi:setup:conv:vhlab:wang2026Responses:ClockMismatch', ...
                    'Epoch %s: the visual and projector presentation times are on different clocks.', epochId);
            end
            [shenLightOnset, shenLightOffset] = ndi.setup.conv.vhlab.wang2026ShenLightTimes( ...
                [vTime.onset]', [pTime.onset]', [pTime.offset]');
            lightDuration = shenLightOffset - shenLightOnset;
        end
        stimuli = unique(stimid)';
        baseAngle = baseDirection(vp, pp, stimid, projectorStimid);
        afterLight = options.AfterLightStimuli;
        if isempty(afterLight)
            afterLight = find(arrayfun(@(x) showsGrating(x.parameters), vp.stimuli(:)'));
            afterLight = setdiff(afterLight, numel(vp.stimuli));
        end

        visualOnly = [];
        if options.VisualOnlyEnd == "visualOffset"
            visualOnly = stimuli(arrayfun(@(s) s ~= numel(vp.stimuli) && ...
                ~isfield(pp.stimuli(projectorStimid(find(stimid == s, 1))).parameters, 'image_PreferredC'), stimuli));
        end
        for n = 1:numel(neurons)
            [onset, offset, neuronEpoch, lightOnset] = toNeuronTime(S, visual, vTime, epochId, neurons{n}, ...
                shenLightOnset);
            if isempty(neuronEpoch)
                continue; % this neuron was not recorded in this epoch
            end
            windows = ndi.setup.conv.vhlab.wang2026ResponseWindows(onset, offset, lightDuration, stimid, ...
                'Window', options.Window, 'BlankStimid', numel(vp.stimuli), ...
                'AfterLightStimuli', afterLight, 'BlankEnd', options.BlankEnd, ...
                'LightOnsetSkip', options.LightOnsetSkip, 'VisualOnlyStimuli', visualOnly, ...
                'LightOnset', lightOnset);
            [~, spikeTimes] = neurons{n}.readtimeseries(neuronEpoch, -Inf, Inf);
            rates = ndi.setup.conv.vhlab.wang2026SpikeRates(spikeTimes, windows);
            for s = stimuli
                here = find(stimid == s);
                r = rates(here)';
                vParams = vp.stimuli(s).parameters;
                pParams = pp.stimuli(projectorStimid(here(1))).parameters;
                isBlank = s == numel(vp.stimuli);
                sv = ndi.setup.conv.vhlab.wang2026StimulusValues(vParams, pParams, baseAngle, isBlank);
                rows(end+1, :) = {string(neurons{n}.elementstring()), string(epochId), s, isBlank, ...
                    sv.BaseOri, sv.BaseContrast, sv.OrthoOri, sv.OrthoContrast, ...
                    sv.PreferredC, sv.OrthoC, sv.OriRange, imageName(pParams), numel(r), mean(r), ...
                    std(r) / sqrt(numel(r)), {r}, {vParams}, string(neuronEpoch)}; %#ok<AGROW>
            end
        end
    end

    names = {'neuron', 'epoch', 'stimid', 'isBlank', 'baseOri', 'baseContrast', 'orthoOri', ...
        'orthoContrast', 'preferredC', 'orthoC', 'oriRange', 'imageFile', 'nTrials', 'meanRate', 'semRate', 'trialRates', ...
        'visualParameters', 'neuronEpoch'};
    if isempty(rows)
        T = cell2table(cell(0, numel(names)), 'VariableNames', names);
    else
        T = cell2table(rows, 'VariableNames', names);
    end
end

function docs = presentationDocs(S, stim)
    % the stimulus_presentation documents of a stimulator, in a structure by epoch id
    q = ndi.query('', 'isa', 'stimulus_presentation') & ...
        ndi.query('', 'depends_on', 'stimulus_element_id', stim.id());
    found = S.database_search(q);
    docs = struct();
    for i = 1:numel(found)
        docs.(matlab.lang.makeValidName(found{i}.document_properties.epochid.epochid)) = found{i};
    end
end

function [onset, offset, neuronEpoch, extra] = toNeuronTime(S, stim, presentationTime, epochId, neuron, extraTimes)
    % visual onsets and offsets on the neuron's clock, the neuron's epoch, and
    % EXTRATIMES (on the stimulator's clock) converted the same way
    timeref = ndi.time.timereference(stim, ndi.time.clocktype(presentationTime(1).clocktype), epochId, 0);
    t = [[presentationTime.onset]'; [presentationTime.offset]'; extraTimes(:)];
    [tOut, neuronRef] = S.syncgraph.time_convert(timeref, t, neuron, ndi.time.clocktype('dev_local_time'));
    if isempty(tOut)
        onset = []; offset = []; neuronEpoch = []; extra = [];
        return;
    end
    n = numel(presentationTime);
    onset = tOut(1:n);
    offset = tOut(n+1:2*n);
    extra = reshape(tOut(2*n+1:end), [], 1);
    neuronEpoch = neuronRef.epoch;
end

function a = baseDirection(vp, pp, stimid, projectorStimid)
    % Shen's p.angle: the visual angle of the first stimulus whose mask has PreferredC 0
    a = NaN;
    for s = unique(stimid, 'stable')'
        q = pp.stimuli(projectorStimid(find(stimid == s, 1))).parameters;
        if isfield(q, 'image_PreferredC') && q.image_PreferredC == 0 && isfield(vp.stimuli(s).parameters, 'angle')
            a = vp.stimuli(s).parameters.angle;
            return;
        end
    end
end

function tf = showsGrating(p)
    % true if a visual stimulus shows a grating (contrast > 0, or a plaid's second grating)
    tf = isfield(p, 'contrast') && p.contrast > 0;
    if ~tf && isfield(p, 'ps_add') && isstruct(p.ps_add) && isfield(p.ps_add, 'contrast')
        tf = p.ps_add.contrast > 0;
    end
end

function s = imageName(p)
    if isfield(p, 'imageFile')
        s = string(p.imageFile);
    else
        s = "";
    end
end
