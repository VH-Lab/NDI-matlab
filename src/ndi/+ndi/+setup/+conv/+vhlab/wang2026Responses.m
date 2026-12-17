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
%   angle, contrast  - the visual grating's angle and contrast (NaN if absent)
%   preferredC, orthoC, oriRange - the projector mask's parameters, from its
%                      image name (NaN for a black or blank image)
%   imageFile        - the projector mask's image file
%   nTrials          - the number of presentations
%   meanRate, semRate - mean firing rate (spikes/s) and its standard error
%   trialRates       - the firing rate of each presentation, in presentation order
%   visualParameters - all parameters of the visual stimulus
%
% This function also takes name/value pairs:
% |---------------------------|--------------------------------------------------|
% | Window ("light")          | "light" or "afterLight"; see                     |
% |                           |   ndi.setup.conv.vhlab.wang2026ResponseWindows   |
% | Neurons ({})              | Cell array of ndi.element objects (default: all  |
% |                           |   elements of type 'spikes')                     |
% | Epochs ({})               | Stimulus epoch ids to use (default: all with      |
% |                           |   projector presentations)                       |
% | AfterLightStimuli (1:72)  | Passed to wang2026ResponseWindows                |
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
        options.AfterLightStimuli (1,:) double = 1:72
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
        stimuli = unique(stimid)';

        for n = 1:numel(neurons)
            [onset, offset, neuronEpoch] = toNeuronTime(S, visual, vTime, epochId, neurons{n});
            if isempty(neuronEpoch)
                continue; % this neuron was not recorded in this epoch
            end
            windows = ndi.setup.conv.vhlab.wang2026ResponseWindows(onset, offset, lightDuration, stimid, ...
                'Window', options.Window, 'BlankStimid', numel(vp.stimuli), ...
                'AfterLightStimuli', options.AfterLightStimuli);
            [~, spikeTimes] = neurons{n}.readtimeseries(neuronEpoch, -Inf, Inf);
            rates = ndi.setup.conv.vhlab.wang2026SpikeRates(spikeTimes, windows);
            for s = stimuli
                here = find(stimid == s);
                r = rates(here)';
                vParams = vp.stimuli(s).parameters;
                pParams = pp.stimuli(projectorStimid(here(1))).parameters;
                rows(end+1, :) = {string(neurons{n}.elementstring()), string(epochId), s, ...
                    s == numel(vp.stimuli), field(vParams, 'angle'), field(vParams, 'contrast'), ...
                    field(pParams, 'image_PreferredC'), field(pParams, 'image_OrthoC'), ...
                    field(pParams, 'image_OriRange'), imageName(pParams), numel(r), mean(r), ...
                    std(r) / sqrt(numel(r)), {r}, {vParams}}; %#ok<AGROW>
            end
        end
    end

    names = {'neuron', 'epoch', 'stimid', 'isBlank', 'angle', 'contrast', 'preferredC', ...
        'orthoC', 'oriRange', 'imageFile', 'nTrials', 'meanRate', 'semRate', 'trialRates', ...
        'visualParameters'};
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

function [onset, offset, neuronEpoch] = toNeuronTime(S, stim, presentationTime, epochId, neuron)
    % visual onsets and offsets on the neuron's clock, and the neuron's epoch
    timeref = ndi.time.timereference(stim, ndi.time.clocktype(presentationTime(1).clocktype), epochId, 0);
    t = [[presentationTime.onset]'; [presentationTime.offset]'];
    [tOut, neuronRef] = S.syncgraph.time_convert(timeref, t, neuron, ndi.time.clocktype('dev_local_time'));
    if isempty(tOut)
        onset = []; offset = []; neuronEpoch = [];
        return;
    end
    n = numel(presentationTime);
    onset = tOut(1:n);
    offset = tOut(n+1:end);
    neuronEpoch = neuronRef.epoch;
end

function v = field(p, name)
    if isfield(p, name) && isnumeric(p.(name)) && isscalar(p.(name))
        v = double(p.(name));
    else
        v = NaN;
    end
end

function s = imageName(p)
    if isfield(p, 'imageFile')
        s = string(p.imageFile);
    else
        s = "";
    end
end
