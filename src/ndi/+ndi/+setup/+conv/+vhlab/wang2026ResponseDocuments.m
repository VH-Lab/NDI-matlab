function report = wang2026ResponseDocuments(S, T, options)
% WANG2026RESPONSEDOCUMENTS - store Shen Wang's response windows as NDI documents
%
% REPORT = ndi.setup.conv.vhlab.wang2026ResponseDocuments(S, T, ...)
%
% Stores the firing rates of ndi.setup.conv.vhlab.wang2026Responses (the table
% T, for one window) in the ndi.session S as the documents of the NDI stimulus
% analysis, so that they can be shared with the dataset and fit by calculators:
%
%   1. One 'stimulus_response_scalar_parameters_window' document that says how
%      the responses were counted: window_function
%      'ndi.setup.conv.vhlab.wang2026Responses' and its options (WindowOptions,
%      with the Window), response_measure 'spike rate', units spikes/s. It is
%      shared by every neuron and epoch counted with the same options.
%   2. For each neuron and epoch of T, a 'stimulus_response_scalar' document
%      (response_type 'mean') with the firing rate of every presentation of
%      the visual stimulus, in presentation order, depending on that
%      parameters document, the neuron, the visual stimulator (vhvis_spike2),
%      and the epoch's 'stimulus_presentation' and 'control_stimulus_ids'
%      documents. The control response of a presentation is the rate of its
%      blank presentation.
%   3. For each of those, a 'stimulus_tuningcurve' document over the four
%      inputs of the normalization model of Wang et al. (2026):
%      'vis_pref_contrast', 'vis_orth_contrast', 'opto_pref_drive' and
%      'opto_orth_drive' (ndi.setup.conv.vhlab.wang2026NormalizationInputs),
%      with the mean, standard deviation and standard error of the rate of
%      each stimulus. Stimuli that have no such inputs (masks at the other
%      orientation range, gratings at other orientations) are left out of the
%      tuning curve but not out of the response document. This is the input
%      of ndi.calc.vis.vis_opto_normalization (NDIcalc-vis-matlab). Epochs
%      without plaids (not cross-orientation runs) get no tuning curve.
%      With TuningCurve "interneuron", the tuning curve is instead over
%      'contrast' and 'light_level' (the columns of
%      ndi.setup.conv.vhlab.wang2026InterneuronResponses), with every stimulus.
%      With TuningCurve "orientationSpecificity", it is over 'mask_orientation',
%      'mask_intensity', 'mask_range' and 'mask_width' (the columns of
%      ndi.setup.conv.vhlab.wang2026OriSpecificityResponses), with every
%      stimulus; the blank has all four at 0.
%
% The session must have the 'stimulus_presentation' and 'control_stimulus_ids'
% documents of the visual stimulator (ndi.setup.conv.vhlab.importWang2026Experiment
% makes them in its step 7).
%
% REPORT is a table with one row per neuron and epoch: neuron, epoch,
% status ("made", "exists", or why nothing was made), and the ids of the
% response and tuning curve documents.
%
% This function takes name/value pairs:
% |---------------------------|--------------------------------------------------|
% | WindowOptions (struct())  | The options that T was computed with (Window,    |
% |                           |   BlankEnd, LightOnsetSkip, VisualOnlyEnd,       |
% |                           |   LightAnchor, ...): recorded in the parameters  |
% |                           |   document, and documents made with other        |
% |                           |   options are kept apart                         |
% | Description ("")          | A description of the windows in words            |
% | OptoOriRange (30)         | Passed to wang2026NormalizationInputs            |
% | TuningCurve               | "normalization" (the four inputs of the          |
% |   ("normalization")       |   normalization model), "interneuron" (contrast  |
% |                           |   and light level) or "orientationSpecificity"   |
% |                           |   (the light mask's orientation, intensity,      |
% |                           |   range and width)                               |
% | WindowFunction            | The function that counted the responses,         |
% |   ("ndi.setup.conv.vhlab. |   recorded in the parameters document            |
% |   wang2026Responses")     |                                                  |
% | Overwrite (false)         | Remake documents that exist for a neuron, epoch  |
% |                           |   and parameters document                        |
% |---------------------------|--------------------------------------------------|
%
% Example:
%   R = ndi.setup.conv.vhlab.wang2026Responses(S, 'Window', "light");
%   ndi.setup.conv.vhlab.wang2026ResponseDocuments(S, R, 'WindowOptions', struct('Window', 'light'));
%
% See also: ndi.setup.conv.vhlab.wang2026Responses,
%   ndi.setup.conv.vhlab.wang2026NormalizationInputs,
%   ndi.setup.conv.vhlab.importWang2026Experiment

    arguments
        S (1,1) ndi.session
        T table
        options.WindowOptions (1,1) struct = struct()
        options.Description (1,1) string = ""
        options.OptoOriRange (1,1) double = 30
        options.Overwrite (1,1) logical = false
        options.TuningCurve (1,1) string {mustBeMember(options.TuningCurve, ["normalization", "interneuron", "orientationSpecificity"])} = "normalization"
        options.WindowFunction (1,1) string = "ndi.setup.conv.vhlab.wang2026Responses"
    end

    windowFunction = char(options.WindowFunction);
    if options.TuningCurve == "interneuron"
        labels = {'contrast,light_level'};
    elseif options.TuningCurve == "orientationSpecificity"
        labels = {'mask_orientation,mask_intensity,mask_range,mask_width'};
    else
        labels = {'vis_pref_contrast,vis_orth_contrast,opto_pref_drive,opto_orth_drive'};
    end

    visual = S.getprobes('type', 'stimulator', 'name', 'vhvis_spike2');
    if isempty(visual)
        error('ndi:setup:conv:vhlab:wang2026ResponseDocuments:NoStimulator', ...
            'The session has no vhvis_spike2 stimulator.');
    end
    visual = visual{1};

    paramDoc = parametersDocument(S, windowFunction, plainOptions(options.WindowOptions), ...
        char(options.Description));

    neurons = S.getelements('element.type', 'spikes');
    neuronNames = string(cellfun(@(e) e.elementstring(), neurons, 'UniformOutput', false));

    keys = unique(T(:, {'neuron', 'epoch'}), 'rows', 'stable');
    n = height(keys);
    status = strings(n, 1);
    responseId = strings(n, 1);
    tuningCurveId = strings(n, 1);

    for k = 1:n
        rows = T(T.neuron == keys.neuron(k) & T.epoch == keys.epoch(k), :);
        neuron = neurons(neuronNames == keys.neuron(k));
        if isempty(neuron)
            status(k) = "no neuron with this name";
            continue;
        end
        neuron = neuron{1};
        presDoc = S.database_search(ndi.query('', 'isa', 'stimulus_presentation') & ...
            ndi.query('', 'depends_on', 'stimulus_element_id', visual.id()) & ...
            ndi.query('epochid.epochid', 'exact_string', char(keys.epoch(k))));
        if isempty(presDoc)
            status(k) = "no stimulus_presentation document";
            continue;
        end
        presDoc = presDoc{1};
        controlDoc = S.database_search(ndi.query('', 'isa', 'control_stimulus_ids') & ...
            ndi.query('', 'depends_on', 'stimulus_presentation_id', presDoc.id()));
        if isempty(controlDoc)
            status(k) = "no control_stimulus_ids document";
            continue;
        end
        controlDoc = controlDoc{1};

        qOld = ndi.query('', 'isa', 'stimulus_response_scalar') & ...
            ndi.query('', 'depends_on', 'stimulus_response_scalar_parameters_id', paramDoc.id()) & ...
            ndi.query('', 'depends_on', 'element_id', neuron.id()) & ...
            ndi.query('', 'depends_on', 'stimulus_presentation_id', presDoc.id());
        oldDocs = S.database_search(qOld);
        if ~isempty(oldDocs)
            if ~options.Overwrite
                status(k) = "exists";
                responseId(k) = string(oldDocs{1}.id());
                continue;
            end
            for i = 1:numel(oldDocs)
                oldTC = S.database_search(ndi.query('', 'isa', 'stimulus_tuningcurve') & ...
                    ndi.query('', 'depends_on', 'stimulus_response_scalar_id', oldDocs{i}.id()));
                if ~isempty(oldTC), S.database_rm(oldTC); end
            end
            S.database_rm(oldDocs);
        end

        % the rate of every presentation, in presentation order
        order = presDoc.document_properties.stimulus_presentation.presentation_order(:);
        rates = nan(numel(order), 1);
        mismatch = false;
        for i = 1:height(rows)
            where = find(order == rows.stimid(i));
            r = rows.trialRates{i}(:);
            if numel(r) ~= numel(where)
                mismatch = true;
                break;
            end
            rates(where) = r;
        end
        if mismatch
            status(k) = "the presentations do not match the stimulus_presentation document";
            continue;
        end
        csIds = controlDoc.document_properties.control_stimulus_ids.control_stimulus_ids(:);
        controlRates = nan(size(rates));
        good = ~isnan(csIds) & csIds >= 1 & csIds <= numel(rates);
        controlRates(good) = rates(csIds(good));

        responses = struct('stimid', order(:)', 'response_real', rates(:)', ...
            'response_imaginary', zeros(1, numel(rates)), ...
            'control_response_real', controlRates(:)', ...
            'control_response_imaginary', zeros(1, numel(rates)));
        neuronEpoch = '';
        if ismember('neuronEpoch', T.Properties.VariableNames)
            neuronEpoch = char(rows.neuronEpoch(1));
        end
        rDoc = ndi.document('stimulus_response_scalar', ...
            'stimulus_response_scalar', struct('response_type', 'mean', 'responses', responses), ...
            'stimulus_response', struct('stimulator_epochid', char(keys.epoch(k)), ...
            'element_epochid', neuronEpoch)) + S.newdocument();
        rDoc = rDoc.set_dependency_value('stimulus_response_scalar_parameters_id', paramDoc.id());
        rDoc = rDoc.set_dependency_value('element_id', neuron.id());
        rDoc = rDoc.set_dependency_value('stimulator_id', visual.id());
        rDoc = rDoc.set_dependency_value('stimulus_presentation_id', presDoc.id());
        rDoc = rDoc.set_dependency_value('stimulus_control_id', controlDoc.id());
        S.database_add(rDoc);
        responseId(k) = string(rDoc.id());
        status(k) = "made";

        % the tuning curve over the four inputs of the normalization model
        if options.TuningCurve == "interneuron"
            inputs = [rows.contrast(:) rows.lightLevel(:)];
        elseif options.TuningCurve == "orientationSpecificity"
            inputs = [rows.maskOrientation(:) rows.maskIntensity(:) rows.maskRange(:) rows.maskWidth(:)];
        else
            inputs = ndi.setup.conv.vhlab.wang2026NormalizationInputs(rows, 'OptoOriRange', options.OptoOriRange);
        end
        use = find(all(~isnan(inputs), 2));
        if isempty(use)
            status(k) = "made (no tuning curve: not a cross-orientation run)";
            continue;
        end
        [~, sortOrder] = sortrows(inputs(use, :));
        use = use(sortOrder);
        nPoints = numel(use);
        individual = cell(1, nPoints);
        controlIndividual = cell(1, nPoints);
        presNumbers = cell(1, nPoints);
        tc = struct('independent_variable_label', {labels}, ...
            'independent_variable_value', inputs(use, :), ...
            'stimid', rows.stimid(use)', ...
            'response_mean', nan(1, nPoints), 'response_stddev', nan(1, nPoints), ...
            'response_stderr', nan(1, nPoints), ...
            'individual_responses_real', [], 'individual_responses_imaginary', [], ...
            'stimulus_presentation_number', [], ...
            'control_stimid', [], ...
            'control_response_mean', nan(1, nPoints), 'control_response_stddev', nan(1, nPoints), ...
            'control_response_stderr', nan(1, nPoints), ...
            'control_individual_responses_real', [], 'control_individual_responses_imaginary', [], ...
            'response_units', 'spikes/s');
        for j = 1:nPoints
            where = find(order == rows.stimid(use(j)));
            r = rates(where);
            c = controlRates(where);
            individual{j} = r(:)';
            controlIndividual{j} = c(:)';
            presNumbers{j} = where(:)';
            tc.response_mean(j) = mean(r);
            tc.response_stddev(j) = std(r);
            tc.response_stderr(j) = std(r) / sqrt(numel(r));
            tc.control_response_mean(j) = mean(c, 'omitnan');
            tc.control_response_stddev(j) = std(c, 'omitnan');
            tc.control_response_stderr(j) = std(c, 'omitnan') / sqrt(sum(~isnan(c)));
        end
        tc.individual_responses_real = vlt.data.cellarray2mat(individual);
        tc.individual_responses_imaginary = 0 * tc.individual_responses_real;
        tc.control_individual_responses_real = vlt.data.cellarray2mat(controlIndividual);
        tc.control_individual_responses_imaginary = 0 * tc.control_individual_responses_real;
        tc.stimulus_presentation_number = vlt.data.cellarray2mat(presNumbers);
        tcDoc = ndi.document('stimulus_tuningcurve', 'stimulus_tuningcurve', tc) + S.newdocument();
        tcDoc = tcDoc.set_dependency_value('stimulus_response_scalar_id', rDoc.id());
        tcDoc = tcDoc.set_dependency_value('element_id', neuron.id());
        S.database_add(tcDoc);
        tuningCurveId(k) = string(tcDoc.id());
    end

    report = table(keys.neuron, keys.epoch, status, responseId, tuningCurveId, ...
        'VariableNames', {'neuron', 'epoch', 'status', 'responseId', 'tuningCurveId'});
end

function s = plainOptions(s)
% PLAINOPTIONS - options as char and double values, as they come back from the database
    names = fieldnames(s);
    for i = 1:numel(names)
        v = s.(names{i});
        if isstring(v) || iscategorical(v)
            v = char(strjoin(string(v), ','));
        elseif islogical(v)
            v = double(v);
        end
        s.(names{i}) = v;
    end
end

function doc = parametersDocument(S, windowFunction, windowOptions, description)
% PARAMETERSDOCUMENT - the parameters document for these options, made if needed
    found = S.database_search(ndi.query('', 'isa', 'stimulus_response_scalar_parameters_window') & ...
        ndi.query('stimulus_response_scalar_parameters_window.window_function', 'exact_string', windowFunction));
    target = jsonencode(windowOptions);
    for i = 1:numel(found)
        stored = found{i}.document_properties.stimulus_response_scalar_parameters_window.window_options;
        if isempty(stored)
            stored = struct();
        end
        if strcmp(jsonencode(stored), target)
            doc = found{i};
            return;
        end
    end
    p = struct('window_function', windowFunction, 'window_options', windowOptions, ...
        'response_measure', 'spike rate', 'response_units', 'spikes/s', 'description', description);
    doc = ndi.document('stimulus_response_scalar_parameters_window', ...
        'stimulus_response_scalar_parameters_window', p) + S.newdocument();
    S.database_add(doc);
end
