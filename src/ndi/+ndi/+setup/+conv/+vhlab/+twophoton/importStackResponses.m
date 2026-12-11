function report = importStackResponses(S, stackFile, options)
% IMPORTSTACKRESPONSES - Import the saved responses of an analyzetpstack stack as NDI documents
%
% REPORT = ndi.setup.conv.vhlab.twophoton.importStackResponses(S, STACKFILE, ...)
%
% analyzetpstack saved, for each recording (test directory) that was
% analyzed, a file of responses (STACK_DIRNAME, see tpStackSavedFilenames)
% with the response of each cell to each presentation of each stimulus,
% computed by tptuningcurve. This function brings those responses into the
% ndi.session S as the documents that the NDI stimulus analysis would make:
%
%   1. One 'stimulus_response_scalar' document for each cell and recording
%      (response_type 'mean'), with one value per stimulus presentation: the
%      mean dF/F during the stimulus. The control response of a presentation
%      is the response to its control ("blank") presentation, as assigned by
%      the 'control_stimulus_ids' document of the recording. Presentations
%      that were left out of the original analysis (its 'trialslist') are NaN.
%   2. One 'stimulus_tuningcurve' document for each of those, over the
%      stimulus parameter that the original analysis used ('paramname', for
%      example 'angle').
%
% The documents carry 'app' fields that name the original analysis
% (LegacyAppName) instead of an NDI app, and they depend on a
% 'stimulus_response_scalar_parameters_basic' document that is marked the
% same way.
%
% The session must already have the ROI elements of the stack
% (ndi.setup.conv.vhlab.twophoton.importStackROIs) and the
% 'stimulus_presentation' and 'control_stimulus_ids' documents of its
% recordings (ndi.setup.conv.vhlab.twophoton.makeStimulusPresentationDocs).
%
% HOW TRIALS ARE MATCHED: tptuningcurve stores, for each stimulus that is not
% the blank, its responses in the order in which that stimulus was shown
% (among the presentations that were analyzed). The j-th saved response to
% stimulus i therefore belongs to the j-th analyzed presentation with
% stimulus id i in the 'stimulus_presentation' document. If the number of
% saved responses does not match the number of presentations, the cell is
% skipped for that recording and this is noted in REPORT.
%
% HEAD ROLL: stimulus angles in 'stimulus_presentation' documents are angles
% on the monitor. If HeadRoll is not 0 and the tuning curve is over 'angle',
% the angles of the tuning curve are given relative to the animal: the angle
% on the monitor minus HeadRoll (mod 360), and the label of the independent
% variable says so. The responses themselves do not change.
%
% REPORT is a table with one row per recording and the variables 'epochid',
% 'parameter', 'numCells' (cells in the saved file), 'numImported',
% 'numExisting', 'numNoElement' (no ROI element with the cell's name),
% 'numMismatch' (trial counts did not match), and 'status'.
%
% This function takes name/value pairs:
% -------------------------------------------------------------------------
% | Parameter (default)     | Description                                 |
% |-------------------------|---------------------------------------------|
% | Epochs ({})             | Recordings to import (empty means all that  |
% |                         |   have a stimulus_presentation document)    |
% | HeadRoll (0)            | Roll of the head in degrees, positive for   |
% |                         |   clockwise from the animal's point of view |
% | Overwrite (false)       | Remove and re-make existing documents of    |
% |                         |   this legacy app for the recordings        |
% | ResponseUnits ('dF/F')  | The units of the responses                  |
% | LegacyAppName           | The name recorded in the 'app' fields       |
% |  ('vhlab_analyzetpstack_tptuningcurve')                                |
% | LegacyAppURL ('https://github.com/VH-Lab/vhlab-TwoPhoton-matlab')     |
% | Verbose (true)          | Print the report                            |
% -------------------------------------------------------------------------
%
% This function requires vhlab-TwoPhoton-matlab (tpStackSavedFilenames) on
% the Matlab path.
%
% See also: ndi.setup.conv.vhlab.twophoton.importStackROIs,
%   ndi.setup.conv.vhlab.twophoton.makeStimulusPresentationDocs,
%   ndi.app.stimulus.tuning_response, tptuningcurve

    arguments
        S (1,1) ndi.session
        stackFile (1,:) char {mustBeFile}
        options.Epochs (1,:) cell = {}
        options.HeadRoll (1,1) double = 0
        options.Overwrite (1,1) logical = false
        options.ResponseUnits (1,:) char = 'dF/F'
        options.LegacyAppName (1,:) char = 'vhlab_analyzetpstack_tptuningcurve'
        options.LegacyAppURL (1,:) char = 'https://github.com/VH-Lab/vhlab-TwoPhoton-matlab'
        options.Verbose (1,1) logical = true
    end

    if isempty(which('tpStackSavedFilenames'))
        error('ndi:setup:conv:vhlab:twophoton:importStackResponses:MissingTwoPhoton', ...
            'tpStackSavedFilenames (vhlab-TwoPhoton-matlab) must be on the path.');
    end

    stim = S.getprobes('type', 'stimulator');
    if isempty(stim)
        error('ndi:setup:conv:vhlab:twophoton:importStackResponses:NoStimulator', ...
            'The session has no stimulator probe.');
    end
    stim = stim{1};

    % the ROI elements, by name
    roi = S.getelements('element.type', 'roi');
    roiNames = cellfun(@(e) e.name, roi, 'UniformOutput', false);

    % the stimulus presentations of the stimulator
    presDocs = S.database_search(ndi.query('', 'isa', 'stimulus_presentation') & ...
        ndi.query('', 'depends_on', 'stimulus_element_id', stim.id()));
    presEpochs = cellfun(@(d) d.document_properties.epochid.epochid, presDocs, 'UniformOutput', false);
    [presEpochs, order] = sort(presEpochs);
    presDocs = presDocs(order);
    if ~isempty(options.Epochs)
        keep = ismember(presEpochs, options.Epochs);
        presEpochs = presEpochs(keep);
        presDocs = presDocs(keep);
    end

    legacyApp = {'app.name', options.LegacyAppName, 'app.version', '-', 'app.url', options.LegacyAppURL, ...
        'app.os', '', 'app.os_version', '', 'app.interpreter', 'MATLAB', 'app.interpreter_version', ''};
    qLegacy = ndi.query('app.name', 'exact_string', options.LegacyAppName);

    % the parameters document (one for the session)
    paramDoc = S.database_search(ndi.query('', 'isa', 'stimulus_response_scalar_parameters_basic') & qLegacy);
    if isempty(paramDoc)
        % the defaults of the document describe a mean (not a frequency) response
        paramDoc = ndi.document('stimulus_response_scalar_parameters_basic', ...
            'stimulus_response_scalar_parameters_basic.temporalfreqfunc', 'ndi.fun.stimulustemporalfrequency', ...
            'stimulus_response_scalar_parameters_basic.freq_response', 0, ...
            'stimulus_response_scalar_parameters_basic.prestimulus_time', [], ...
            'stimulus_response_scalar_parameters_basic.prestimulus_normalization', [], ...
            'stimulus_response_scalar_parameters_basic.isspike', 0, ...
            'stimulus_response_scalar_parameters_basic.spiketrain_dt', 0.001) + S.newdocument('app', legacyApp{:});
        S.database_add(paramDoc);
    else
        paramDoc = paramDoc{1};
    end

    n = numel(presEpochs);
    epochid = string(presEpochs(:));
    parameter = strings(n, 1);
    numCells = zeros(n, 1);
    numImported = zeros(n, 1);
    numExisting = zeros(n, 1);
    numNoElement = zeros(n, 1);
    numMismatch = zeros(n, 1);
    status = strings(n, 1);

    for e = 1:n
        presDoc = presDocs{e};
        respFile = tpStackSavedFilenames(stackFile, presEpochs{e});
        if isempty(respFile)
            status(e) = "no saved responses";
            continue;
        end
        controlDoc = S.database_search(ndi.query('', 'isa', 'control_stimulus_ids') & ...
            ndi.query('', 'depends_on', 'stimulus_presentation_id', presDoc.id()));
        if isempty(controlDoc)
            status(e) = "no control_stimulus_ids document";
            continue;
        end
        controlDoc = controlDoc{1};
        saved = load(respFile, '-mat');
        if ~isfield(saved, 'resps') || ~isfield(saved, 'listofcellnames')
            status(e) = "saved file has no responses";
            continue;
        end
        numCells(e) = numel(saved.listofcellnames);

        sp = presDoc.document_properties.stimulus_presentation;
        presOrder = sp.presentation_order(:)';
        numStims = numel(sp.stimuli);
        numPres = numel(presOrder);
        csIds = controlDoc.document_properties.control_stimulus_ids.control_stimulus_ids(:)';

        % the presentations that the original analysis used (as in tptuningcurve)
        trialsList = [];
        if isfield(saved, 'trialslist'), trialsList = saved.trialslist(:)'; end
        if isempty(trialsList)
            analyzed = 1:numPres;
        else
            totTrials = numPres / numStims;
            analyzed = [];
            for t = trialsList
                analyzed = [analyzed fix(1+(t-1)*numPres/totTrials):fix(t*numPres/totTrials)]; %#ok<AGROW>
            end
            analyzed = analyzed(analyzed >= 1 & analyzed <= numPres);
        end

        % the blank stimulus (as in tptuningcurve)
        blankId = [];
        if isfield(saved, 'blankID') && ~isempty(saved.blankID)
            blankId = saved.blankID;
        else
            for i = 1:numStims
                if isfield(sp.stimuli(i).parameters, 'isblank')
                    blankId = i;
                    break;
                end
            end
        end

        % the stimuli of the tuning curve, in the order of the saved responses
        paramName = '';
        if isfield(saved, 'paramname'), paramName = char(saved.paramname); end
        parameter(e) = string(paramName);
        curveStims = [];
        for i = 1:numStims
            if ~isequal(i, blankId) && any(presOrder(analyzed) == i)
                curveStims(end+1) = i; %#ok<AGROW>
            end
        end
        curveValues = nan(1, numel(curveStims));
        for i = 1:numel(curveStims)
            if isempty(paramName)
                curveValues(i) = i;
            elseif isfield(sp.stimuli(curveStims(i)).parameters, paramName)
                curveValues(i) = sp.stimuli(curveStims(i)).parameters.(paramName)(1);
            end
        end
        [label, curveValues] = independentVariable(paramName, curveValues, options.HeadRoll);
        [curveValues, sortOrder] = sort(curveValues);
        curveStimsSorted = curveStims(sortOrder);

        % existing documents of this legacy app for this recording
        qHere = ndi.query('', 'isa', 'stimulus_response_scalar') & qLegacy & ...
            ndi.query('', 'depends_on', 'stimulus_presentation_id', presDoc.id());
        oldDocs = S.database_search(qHere);
        if ~isempty(oldDocs) && options.Overwrite
            for i = 1:numel(oldDocs)
                oldTC = S.database_search(ndi.query('', 'isa', 'stimulus_tuningcurve') & ...
                    ndi.query('', 'depends_on', 'stimulus_response_scalar_id', oldDocs{i}.id()));
                if ~isempty(oldTC), S.database_rm(oldTC); end
            end
            S.database_rm(oldDocs);
            oldDocs = {};
        end
        doneElements = cellfun(@(d) d.dependency_value('element_id'), oldDocs, 'UniformOutput', false);

        newDocs = {};
        for c = 1:numCells(e)
            elementName = strrep(saved.listofcellnames{c}, ' ', '_');
            k = find(strcmp(elementName, roiNames), 1);
            if isempty(k)
                numNoElement(e) = numNoElement(e) + 1;
                continue;
            end
            if any(strcmp(roi{k}.id(), doneElements))
                numExisting(e) = numExisting(e) + 1;
                continue;
            end
            r = saved.resps(c);

            % --- deal the saved responses to their presentations ---
            response = nan(1, numPres);
            ok = numel(r.ind) == numel(curveStims);
            if ok
                for i = 1:numel(curveStims)
                    pres = analyzed(presOrder(analyzed) == curveStims(i));
                    if numel(pres) ~= numel(r.ind{i})
                        ok = false;
                        break;
                    end
                    response(pres) = r.ind{i}(:)';
                end
            end
            if ok && ~isempty(blankId) && isfield(r, 'blankind') && ~isempty(r.blankind)
                pres = analyzed(presOrder(analyzed) == blankId);
                if numel(pres) == numel(r.blankind)
                    response(pres) = r.blankind(:)';
                else
                    ok = false;
                end
            end
            if ~ok
                numMismatch(e) = numMismatch(e) + 1;
                continue;
            end
            controlResponse = nan(1, numPres);
            hasControl = ~isnan(csIds) & csIds >= 1 & csIds <= numPres;
            controlResponse(hasControl) = response(csIds(hasControl));

            % --- stimulus_response_scalar ---
            responses = struct('stimid', presOrder, ...
                'response_real', response, 'response_imaginary', zeros(1, numPres), ...
                'control_response_real', controlResponse, 'control_response_imaginary', zeros(1, numPres));
            srsDoc = ndi.document('stimulus_response_scalar', ...
                'stimulus_response_scalar', struct('response_type', 'mean', 'responses', responses), ...
                'stimulus_response', struct('stimulator_epochid', presEpochs{e}, 'element_epochid', presEpochs{e})) + ...
                S.newdocument('app', legacyApp{:});
            srsDoc = srsDoc.set_dependency_value('stimulus_response_scalar_parameters_id', paramDoc.id());
            srsDoc = srsDoc.set_dependency_value('element_id', roi{k}.id());
            srsDoc = srsDoc.set_dependency_value('stimulus_presentation_id', presDoc.id());
            srsDoc = srsDoc.set_dependency_value('stimulus_control_id', controlDoc.id());
            srsDoc = srsDoc.set_dependency_value('stimulator_id', stim.id());

            % --- stimulus_tuningcurve (laid out as ndi.app.stimulus.tuning_response/tuning_curve does) ---
            numPoints = numel(curveStimsSorted);
            tc = struct('independent_variable_label', {{label}}, ...
                'independent_variable_value', curveValues(:), ...
                'stimid', curveStimsSorted, ...
                'response_mean', nan(1, numPoints), 'response_stddev', nan(1, numPoints), ...
                'response_stderr', nan(1, numPoints), ...
                'individual_responses_real', {cell(1, numPoints)}, ...
                'individual_responses_imaginary', {cell(1, numPoints)}, ...
                'stimulus_presentation_number', {cell(1, numPoints)}, ...
                'control_stimid', blankId, ...
                'control_response_mean', nan(1, numPoints), 'control_response_stddev', nan(1, numPoints), ...
                'control_response_stderr', nan(1, numPoints), ...
                'control_individual_responses_real', {cell(1, numPoints)}, ...
                'control_individual_responses_imaginary', {cell(1, numPoints)}, ...
                'response_units', options.ResponseUnits);
            for i = 1:numPoints
                pres = find(presOrder == curveStimsSorted(i));
                tc.individual_responses_real{i} = response(pres);
                tc.individual_responses_imaginary{i} = zeros(1, numel(pres));
                tc.control_individual_responses_real{i} = controlResponse(pres);
                tc.control_individual_responses_imaginary{i} = zeros(1, numel(pres));
                tc.stimulus_presentation_number{i} = pres;
                tc.response_mean(i) = mean(response(pres), 'omitnan');
                tc.response_stddev(i) = std(response(pres), 'omitnan');
                tc.response_stderr(i) = vlt.data.nanstderr(response(pres));
                tc.control_response_mean(i) = mean(controlResponse(pres), 'omitnan');
                tc.control_response_stddev(i) = std(controlResponse(pres), 'omitnan');
                tc.control_response_stderr(i) = vlt.data.nanstderr(controlResponse(pres));
            end
            tc.individual_responses_real = vlt.data.cellarray2mat(tc.individual_responses_real);
            tc.individual_responses_imaginary = vlt.data.cellarray2mat(tc.individual_responses_imaginary);
            tc.control_individual_responses_real = vlt.data.cellarray2mat(tc.control_individual_responses_real);
            tc.control_individual_responses_imaginary = vlt.data.cellarray2mat(tc.control_individual_responses_imaginary);
            tc.stimulus_presentation_number = vlt.data.cellarray2mat(tc.stimulus_presentation_number);
            tcDoc = ndi.document('stimulus_tuningcurve', 'stimulus_tuningcurve', tc) + ...
                S.newdocument('app', legacyApp{:});
            tcDoc = tcDoc.set_dependency_value('stimulus_response_scalar_id', srsDoc.id());
            tcDoc = tcDoc.set_dependency_value('element_id', roi{k}.id());

            newDocs{end+1} = srsDoc; %#ok<AGROW>
            newDocs{end+1} = tcDoc; %#ok<AGROW>
            numImported(e) = numImported(e) + 1;
        end
        if ~isempty(newDocs)
            S.database_add(newDocs);
        end
        status(e) = "done";
    end

    report = table(epochid, parameter, numCells, numImported, numExisting, numNoElement, numMismatch, status);
    if options.Verbose
        disp(report);
    end
end

function [label, values] = independentVariable(paramName, values, headRoll)
    % INDEPENDENTVARIABLE - the label and values of the independent variable of a tuning curve
    switch paramName
        case 'angle'
            if headRoll ~= 0
                values = mod(values - headRoll, 360);
                label = sprintf(['Direction, relative to the animal ' ...
                    '(compass degrees; angle on the monitor minus a head roll of %g)'], headRoll);
            else
                label = 'Direction (compass degrees)';
            end
        case 'sPhaseShift'
            label = 'Spatial phase';
        case 'sFrequency'
            label = 'Spatial frequency';
        case 'tFrequency'
            label = 'Temporal frequency';
        case 'contrast'
            label = 'Contrast';
        case ''
            label = 'Stimulus number';
        otherwise
            label = paramName;
    end
end
