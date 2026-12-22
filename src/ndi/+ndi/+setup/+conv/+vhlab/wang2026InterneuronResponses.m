function T = wang2026InterneuronResponses(S, options)
% WANG2026INTERNEURONRESPONSES - firing rates of the interneuron experiments of Wang et al. (2026), counted as in Shen Wang's code
%
% T = ndi.setup.conv.vhlab.wang2026InterneuronResponses(S, ...)
%
% Counts the spikes of each neuron of the ndi.session S in the windows of Shen
% Wang's analysis of the optogenetic interneuron experiments
% (vhlab-ssncontext-matlab/legacy/Shen_packages), for each epoch with visual
% stimulus presentations ('vhvis_spike2'). The rates are not
% background-subtracted. In these runs a full-field grating at the cell's
% preferred orientation, at several contrasts, was shown together with
% wide-field light at several levels, from one of two sources:
%
% "projector" (ProjectorScope 2; CrossSuppressionTable_inhibition.m): the
%     window runs from the light onset to the light offset, as Shen's time
%     correction placed them (ndi.setup.conv.vhlab.wang2026ShenLightTimes),
%     for every stimulus, the blank included. The light level is in the name
%     of the image the projector showed (e.g. 10 in
%     'FullfieldMasksInhibit_intensity_10_.bmp'; otherwise, as in Shen's code,
%     the number between the third and fourth underscore), and 0 for the
%     black image ('blank.bmp', Shen's 'Black'). These are ndi.setup.conv.vhlab.wang2026Responses with LightAnchor
%     "projector", LightOnsetSkip 0 and BlankEnd "light". The blank is the
%     last stimulus of the script (NewStim's blank).
%
% "laser" (CrossSuppressionTable_inhibition_laser.m): the window runs for
%     LaserWindow (1.1 s) from the visual onset, as Shen's time correction
%     (tpcorrectmti_Shen.m) placed it: the first onset on the first Spike2
%     trigger and the others at the fitted clock rate from the stimulus
%     computer's own onset times (MTI2 of the epoch's stims.mat; see
%     ndi.setup.conv.vhlab.wang2026ShenLightTimes). The light level of stimulus n
%     is column 3 of row n of iontophoresis_instruction.txt in the epoch's
%     directory (laser_stimvalues_convert.m). Shen took stimulus LaserBlankStimid
%     (6) as the blank.
%
% The session must have the 'stimulus_presentation' documents of the visual
% stimulator, and for "projector" those of 'vhprojector_spike2'
% (ndi.setup.conv.vhlab.importWang2026Experiment makes them).
%
% T is a table with one row per neuron, epoch and visual stimulus:
%   neuron           - the neuron's element string
%   epoch            - the stimulus epoch id
%   stimid           - the visual stimulus number
%   isBlank          - true for the blank (row 1 of Shen's tables)
%   contrast         - the grating's contrast (0 for the blank and the grey screen)
%   lightLevel       - the light level (column 5 of Shen's tables)
%   lightSource      - "projector" or "laser"
%   imageFile        - the projector's image file ("" for the laser)
%   nTrials          - the number of presentations
%   meanRate, semRate - mean firing rate (spikes/s) and its standard error
%   trialRates       - the firing rate of each presentation, in presentation order
%   visualParameters - all parameters of the visual stimulus
%   neuronEpoch      - the neuron's epoch id for this stimulus epoch
%
% This function also takes name/value pairs:
% |---------------------------|--------------------------------------------------|
% | Neurons ({})              | Cell array of ndi.element objects (default: all  |
% |                           |   elements of type 'spikes')                     |
% | Epochs ({})               | Stimulus epoch ids to use (default: all with     |
% |                           |   visual presentations)                          |
% | LightSource ("auto")      | "projector", "laser", or "auto": "projector" for |
% |                           |   an epoch with projector presentations, else    |
% |                           |   "laser"                                        |
% | LaserWindow (1.1)         | The length of the laser window (s)               |
% | LaserBlankStimid (6)      | The stimulus Shen took as the blank in laser runs |
% |---------------------------|--------------------------------------------------|
%
% Example:
%   S = ndi.session.dir('/data/shen/2019-01-25');
%   T = ndi.setup.conv.vhlab.wang2026InterneuronResponses(S, 'Epochs', {'t00003'});
%
% See also: ndi.setup.conv.vhlab.wang2026InterneuronTable,
%   ndi.setup.conv.vhlab.wang2026Responses, ndi.setup.conv.vhlab.importWang2026Experiment

    arguments
        S (1,1) ndi.session
        options.Neurons cell = {}
        options.Epochs = {}
        options.LightSource (1,1) string {mustBeMember(options.LightSource, ["auto", "projector", "laser"])} = "auto"
        options.LaserWindow (1,1) double {mustBePositive} = 1.1
        options.LaserBlankStimid (1,1) double {mustBeInteger, mustBePositive} = 6
    end

    visual = S.getprobes('type', 'stimulator', 'name', 'vhvis_spike2');
    if isempty(visual)
        error('ndi:setup:conv:vhlab:wang2026InterneuronResponses:NoStimulator', ...
            'The session has no vhvis_spike2 stimulator.');
    end
    visual = visual{1};
    projector = S.getprobes('type', 'stimulator', 'name', 'vhprojector_spike2');

    neurons = options.Neurons;
    if isempty(neurons)
        neurons = S.getelements('element.type', 'spikes');
    end

    visualDocs = presentationDocs(S, visual);
    projectorDocs = struct();
    if ~isempty(projector)
        projectorDocs = presentationDocs(S, projector{1});
    end
    epochs = fieldnames(visualDocs);
    if ~isempty(options.Epochs)
        epochs = intersect(epochs, matlab.lang.makeValidName(cellstr(string(options.Epochs))), 'stable');
    end

    names = {'neuron', 'epoch', 'stimid', 'isBlank', 'contrast', 'lightLevel', 'lightSource', 'imageFile', ...
        'nTrials', 'meanRate', 'semRate', 'trialRates', 'visualParameters', 'neuronEpoch'};
    parts = {};
    for e = 1:numel(epochs)
        vDoc = visualDocs.(epochs{e});
        epochId = vDoc.document_properties.epochid.epochid;
        source = options.LightSource;
        if source == "auto"
            if isfield(projectorDocs, epochs{e})
                source = "projector";
            else
                source = "laser";
            end
        end
        if source == "projector"
            parts{end+1} = projectorRows(S, neurons, epochId); %#ok<AGROW>
        else
            parts{end+1} = laserRows(S, visual, vDoc, neurons, epochId, options); %#ok<AGROW>
        end
    end
    parts = parts(~cellfun(@isempty, parts));
    if isempty(parts)
        T = cell2table(cell(0, numel(names)), 'VariableNames', names);
    else
        T = vertcat(parts{:});
        T = T(:, names);
    end
end

function T = projectorRows(S, neurons, epochId)
    % Shen's CrossSuppressionTable_inhibition: from the light onset to the light offset
    R = ndi.setup.conv.vhlab.wang2026Responses(S, 'Window', "light", 'Neurons', neurons, ...
        'Epochs', {epochId}, 'BlankEnd', "light", 'LightOnsetSkip', 0, 'VisualOnlyEnd', "light", ...
        'LightAnchor', "projector");
    T = R(:, {'neuron', 'epoch', 'stimid', 'isBlank', 'imageFile', 'nTrials', 'meanRate', 'semRate', ...
        'trialRates', 'visualParameters', 'neuronEpoch'});
    n = height(T);
    T.contrast = zeros(n, 1);
    T.lightLevel = zeros(n, 1);
    T.lightSource = repmat("projector", n, 1);
    for i = 1:n
        if ~T.isBlank(i)
            T.contrast(i) = number(T.visualParameters{i}, 'contrast');
            T.lightLevel(i) = projectorLightLevel(T.imageFile(i));
        end
    end
end

function T = laserRows(S, visual, vDoc, neurons, epochId, options)
    % Shen's CrossSuppressionTable_inhibition_laser: LaserWindow from the visual onset
    vp = vDoc.document_properties.stimulus_presentation;
    decoder = ndi.app.stimulus.decoder(S);
    vTime = decoder.load_presentation_time(vDoc);
    stimid = vp.presentation_order(:);
    shenOnset = shenVisualOnsets(fullfile(S.getpath(), epochId), [vTime.onset]');
    level = laserLightLevels(fullfile(S.getpath(), epochId), numel(vp.stimuli));
    stimuli = unique(stimid)';
    rows = {};
    for n = 1:numel(neurons)
        [onset, neuronEpoch] = toNeuronTime(S, visual, vTime, shenOnset, epochId, neurons{n});
        if isempty(neuronEpoch)
            continue; % this neuron was not recorded in this epoch
        end
        windows = [onset onset + options.LaserWindow];
        [~, spikeTimes] = neurons{n}.readtimeseries(neuronEpoch, -Inf, Inf);
        rates = ndi.setup.conv.vhlab.wang2026SpikeRates(spikeTimes, windows);
        for s = stimuli
            here = find(stimid == s);
            r = rates(here)';
            vParams = vp.stimuli(s).parameters;
            c = number(vParams, 'contrast');
            if isnan(c), c = 0; end
            rows(end+1, :) = {string(neurons{n}.elementstring()), string(epochId), s, ...
                s == options.LaserBlankStimid, c, level(s), "laser", "", numel(r), mean(r), ...
                std(r) / sqrt(numel(r)), {r}, {vParams}, string(neuronEpoch)}; %#ok<AGROW>
        end
    end
    names = {'neuron', 'epoch', 'stimid', 'isBlank', 'contrast', 'lightLevel', 'lightSource', 'imageFile', ...
        'nTrials', 'meanRate', 'semRate', 'trialRates', 'visualParameters', 'neuronEpoch'};
    if isempty(rows)
        T = cell2table(cell(0, numel(names)), 'VariableNames', names);
    else
        T = cell2table(rows, 'VariableNames', names);
    end
end

function level = projectorLightLevel(imageFile)
    % the number after 'intensity_' in the image name (e.g. 10 in
    % 'FullfieldMasksInhibit_intensity_10_.bmp'); otherwise Shen's rule, the number
    % between the 3rd and 4th underscore; 0 for the black image
    parts = regexp(char(imageFile), '[\\/]', 'split');
    name = parts{end};
    hit = regexp(name, 'intensity_(\d+(\.\d+)?)', 'tokens', 'once', 'ignorecase');
    tokens = strsplit(name, '_');
    if ~isempty(hit)
        level = str2double(hit{1});
    elseif numel(tokens) >= 5
        level = str2double(tokens{4});
    elseif startsWith(lower(name), 'blank') || strcmpi(name, 'Black')
        level = 0;
    else
        level = NaN;
    end
end

function level = laserLightLevels(epochDir, nStimuli)
    % column 3 of iontophoresis_instruction.txt, one row per stimulus (laser_stimvalues_convert.m)
    f = fullfile(epochDir, 'iontophoresis_instruction.txt');
    if ~isfile(f)
        error('ndi:setup:conv:vhlab:wang2026InterneuronResponses:NoLaserFile', ...
            'Laser epoch %s has no iontophoresis_instruction.txt.', epochDir);
    end
    M = load(f);
    if size(M, 1) < nStimuli || size(M, 2) < 3
        error('ndi:setup:conv:vhlab:wang2026InterneuronResponses:LaserFileSize', ...
            '%s has %d rows and %d columns; expected at least %d rows (one per stimulus) and 3 columns.', ...
            f, size(M, 1), size(M, 2), nStimuli);
    end
    level = M(1:nStimuli, 3);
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

function onset = shenVisualOnsets(epochDir, visualOnset)
    % the visual onsets as tpcorrectmti_Shen placed them (startStopTimes(2) of his mti2_)
    g = load(fullfile(epochDir, 'stims.mat'), 'MTI2');
    mac = cellfun(@(m) m.startStopTimes(2), g.MTI2(:));
    if numel(mac) ~= numel(visualOnset)
        error('ndi:setup:conv:vhlab:wang2026InterneuronResponses:PresentationMismatch', ...
            '%s: stims.mat has %d presentations, the stimulus_presentation document %d.', ...
            epochDir, numel(mac), numel(visualOnset));
    end
    onset = ndi.setup.conv.vhlab.wang2026ShenLightTimes(visualOnset, mac, mac);
end

function [onset, neuronEpoch] = toNeuronTime(S, stim, presentationTime, times, epochId, neuron)
    % TIMES (on the stimulator's clock) on the neuron's clock, and the neuron's epoch
    timeref = ndi.time.timereference(stim, ndi.time.clocktype(presentationTime(1).clocktype), epochId, 0);
    [onset, neuronRef] = S.syncgraph.time_convert(timeref, times(:), neuron, ...
        ndi.time.clocktype('dev_local_time'));
    if isempty(onset)
        neuronEpoch = [];
        return;
    end
    onset = onset(:);
    neuronEpoch = neuronRef.epoch;
end

function x = number(p, name)
    if isfield(p, name) && isnumeric(p.(name)) && isscalar(p.(name))
        x = double(p.(name));
    else
        x = NaN;
    end
end
