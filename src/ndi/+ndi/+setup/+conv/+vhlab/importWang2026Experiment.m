function [S, report] = importWang2026Experiment(dirname, options)
% IMPORTWANG2026EXPERIMENT - Import one experiment of Wang et al. (2026) into NDI
%
% [S, REPORT] = IMPORTWANG2026EXPERIMENT(DIRNAME, ...)
%
% Imports the experiment directory DIRNAME (for example,
% '/Users/vanhoosr/data/shen/2017-05-19') of the ferret V1 ChR2 study of
% Wang, Palmigiano, Miller and Van Hooser (2026) into an NDI session. The
% experiment must be listed in ndi.setup.conv.vhlab.wang2026ExperimentTable
% (the cross-orientation experiments), ndi.setup.conv.vhlab.wang2026InterneuronTable
% (the interneuron experiments; see below) or
% ndi.setup.conv.vhlab.wang2026OriSpecificityTable (the orientation-specificity
% experiments of Fig. 2; see below). The steps are:
%
%   1. Write 'subject.txt' in DIRNAME if it is not already there.
%   2. Check the directory: 'analysis/experiment' must exist, and each epoch
%      of the study (the tuning and paired epochs of wang2026ExperimentTable)
%      must have the files of the vhintan and vhvis_spike2 DAQ systems; a
%      paired epoch without 'stims_alt.mat' (the projector's record) is a
%      warning.
%      Problems are listed in REPORT.validation; errors stop the import.
%   3. Open (or create) the session with ndi.setup.vhlab, using the directory
%      name as the session reference.
%   4. Make the subject document (female ferret) if the session has none, and
%      record its date of birth and the date of the terminal (non-survival)
%      experiment (the directory name) as 'measurement' and 'treatment'
%      documents, and the injection of the ChR2 virus
%      (AAV9.CamKIIa.hChR2(E123T/T159C).mCherry.WPRE.hGH) as a 'treatment'
%      (EMPTY:0000592, 'treatment: virus injection'; if the installed EMPTY
%      ontology does not have it yet, a warning is given and it is left out).
%      The injection date and sites were not recorded with the data.
%   5. Record that the electrodes were in primary visual cortex
%      ('probe_location' documents).
%   6. Import the spike-sorted cells of 'analysis/experiment' as neuron
%      elements (ndi.setup.conv.vhlab.importMeasuredDataCells). Skipped if
%      the session already has neurons.
%   7. Make the 'stimulus_presentation' and 'control_stimulus_ids' documents
%      of the stimulus epochs (ndi.setup.conv.vhlab.twophoton.makeStimulusPresentationDocs;
%      the blank stimulus, isblank == 1, is the control) for the visual
%      stimulator (vhvis_spike2), and the 'stimulus_presentation' documents of
%      the projector (vhprojector_spike2) in the paired epochs. Each projector
%      stimulus shows a mask image; its file name gives image_Center,
%      image_PreferredC, image_OrthoC and image_OriRange (see
%      ndi.daq.metadatareader.NewStimStims.imageNameParameters).
%   8. Compute the responses of each neuron to each stimulus
%      ('stimulus_response_scalar' documents; ndi.app.stimulus.tuning_response).
%   9. Make the direction tuning curves of the epochs whose stimuli vary only
%      in angle ('stimulus_tuningcurve' documents; ndi.app.oridirtuning).
%  10. Only if 'OriDirFits' is true: fit them with ndi.calc.vis.oridir_tuning
%      (needs NDIcalc-vis-matlab): the double-Gaussian fit, tuning width, and
%      orientation and direction indexes ('oridir_tuning' documents). The
%      paper does not use these fits, so by default they are not made.
%  11. Count the firing rates of the paired epochs in the windows of Shen
%      Wang's original analysis, which the paper's numbers come from
%      (ndi.setup.conv.vhlab.wang2026Responses; returned in REPORT.shenResponses).
%      Step 8 counts over the whole visual stimulus instead. If
%      'ShenDocuments' is true they are also stored in the session
%      (ndi.setup.conv.vhlab.wang2026ResponseDocuments): a
%      'stimulus_response_scalar' document for each neuron and epoch, and a
%      'stimulus_tuningcurve' over the inputs of the paper's normalization
%      model, the input of ndi.calc.vis.vis_opto_normalization; their
%      'stimulus_response_scalar_parameters_window' document records the
%      window and its options. REPORT.shenDocuments has their tables.
%
% Steps 7-11 are each tried in turn; a failure is given as a warning and
% recorded in REPORT.steps, and the steps before it stand.
%
% The interneuron experiments (wang2026InterneuronTable; ChR2 in inhibitory
% neurons) differ:
%   - Step 4 records the virus AAV9-mDlx-ChR2-mCherry-Fishell-3.
%   - Step 6 imports only the paper's 47 cells (the cellName column of
%     wang2026InterneuronTable).
%   - Steps 7-8 use each day's main epoch (the light x contrast run); the
%     projector stimuli are imported on the projector days only. Steps 9-10
%     are skipped.
%   - Step 11 counts the rates in Shen Wang's windows with
%     ndi.setup.conv.vhlab.wang2026InterneuronResponses (REPORT.shenResponses.interneuron)
%     and, if 'ShenDocuments' is true, stores them with a 'stimulus_tuningcurve'
%     over 'contrast' and 'light_level' (REPORT.shenDocuments.interneuron).
%     'ShenWindows' does not apply.
%   - Step 11 also records each cell's class, 'putative inhibitory' or
%     'putative excitatory', as an 'ontologyTableRow' document of the neuron
%     (EMPTY:0000071, investigator-defined cell type).
%
% The orientation-specificity experiments (wang2026OriSpecificityTable; light
% masks from the orientation map, with a grey screen) differ:
%   - Step 6 imports every cell of the day's experiment file.
%   - Steps 7-8 use the epochs of Fig. 2C-D. Every stimulus has contrast 0,
%     so the control stimulus is set to the last one (NewStim's blank).
%     Steps 9-10 are skipped.
%   - Step 11 counts the rates in Shen Wang's windows with
%     ndi.setup.conv.vhlab.wang2026OriSpecificityResponses
%     (REPORT.shenResponses.oriSpecificity) and, if 'ShenDocuments' is true,
%     stores them with a 'stimulus_tuningcurve' over 'mask_orientation',
%     'mask_intensity', 'mask_range' and 'mask_width'
%     (REPORT.shenDocuments.oriSpecificity). Shen's specificity index is
%     ndi.setup.conv.vhlab.wang2026OrientationSpecificity of that tuning curve.
%
% The optogenetic stimulus of the paired epochs was shown by a second NewStim
% computer driving the projector; its record is stims_alt.mat, read by the
% vhprojector_spike2 DAQ system. The visual stimulus computer triggered each
% projector stimulus at the start of its pre-stimulus time; the reader puts the
% projector's clock on Spike2 time by matching those trigger times.
%
% S is the ndi.session.dir object (empty if 'ValidateOnly' is true). REPORT is
% a structure with the fields 'validation' (a table of problems: level,
% location, message), 'stimulusPresentations' (the table from
% makeStimulusPresentationDocs for the visual stimulator), 'projectorPresentations'
% (the same for the projector), 'numNeurons', 'shenResponses' (a structure with
% the tables of ndi.setup.conv.vhlab.wang2026Responses for each window asked for
% by 'ShenWindows'), 'shenDocuments' (the tables of
% ndi.setup.conv.vhlab.wang2026ResponseDocuments for each window), and 'steps'
% (a table of the status of each step).
%
% This function takes name/value pairs that modify its behavior:
% |--------------------------|----------------------------------------------------|
% | 'SubjectIdentifier' ("") | The subject identifier to write to 'subject.txt'.  |
% |                          | Default is the one in wang2026ExperimentTable or,  |
% |                          | if that is "", the placeholder                     |
% |                          | 'ferret_wang2026_YYYYMMDD@vhlab.org' (a warning is |
% |                          | given).                                            |
% | 'StimulusEpochs'         | Which epochs get steps 7-10: "study" (the tuning   |
% |   ("study")              | and paired epochs of the paper's cells), "tuning"  |
% |                          | (the tuning epochs only), or "all".                |
% | 'ComputeResponses' (true)| Perform steps 7-11.                                |
% | 'ShenWindows'            | The windows of step 11: any of "light" (Shen's     |
% |   (["light" "afterLight"])| CrossSuppressionTable) and "afterLight"          |
% |                          | (CrossSuppressionTable_after1s); [] skips step 11. |
% | 'ShenDocuments' (true)   | Store the responses of step 11 as documents.       |
% | 'OriDirFits' (false)     | Make the oridir_tuning fits of step 10.            |
% | 'ValidateOnly' (false)   | Stop after step 2; do not create a session.        |
% | 'Overwrite' (false)      | Remake the treatments of step 4 and the documents  |
% |                          | of steps 7-10.                                     |
% |--------------------------|----------------------------------------------------|
%
% Example:
%   [~, report] = ndi.setup.conv.vhlab.importWang2026Experiment('/Users/vanhoosr/data/shen/2017-05-19', 'ValidateOnly', true);
%   S = ndi.setup.conv.vhlab.importWang2026Experiment('/Users/vanhoosr/data/shen/2017-05-19');
%
% See also: ndi.setup.conv.vhlab.importWang2026Study, ndi.setup.conv.vhlab.wang2026ExperimentTable

    arguments
        dirname (1,:) char {mustBeFolder}
        options.SubjectIdentifier (1,1) string = ""
        options.StimulusEpochs (1,1) string {mustBeMember(options.StimulusEpochs, ["study", "tuning", "all"])} = "study"
        options.ComputeResponses (1,1) logical = true
        options.ValidateOnly (1,1) logical = false
        options.Overwrite (1,1) logical = false
        options.ShenWindows (1,:) string {mustBeMember(options.ShenWindows, ["light", "afterLight"])} = ["light", "afterLight"]
        options.ShenDocuments (1,1) logical = true
        options.OriDirFits (1,1) logical = false
    end

    S = [];
    report = struct('validation', [], 'stimulusPresentations', [], 'projectorPresentations', [], ...
        'numNeurons', NaN, 'shenResponses', struct(), 'shenDocuments', struct(), 'steps', []);
    stepName = strings(0, 1);
    stepStatus = strings(0, 1);

    [~, expName] = fileparts(dirname);
    [T, cellT] = ndi.setup.conv.vhlab.wang2026ExperimentTable();
    row = T(T.experimentDate == expName, :);
    isInterneuron = false;
    isOriSpecificity = false;
    if isempty(row)
        [TI, cellTI] = ndi.setup.conv.vhlab.wang2026InterneuronTable();
        row = TI(TI.experimentDate == expName, :);
        isInterneuron = ~isempty(row);
    end
    if isempty(row)
        [TO, epochTO] = ndi.setup.conv.vhlab.wang2026OriSpecificityTable();
        row = TO(TO.experimentDate == expName, :);
        isOriSpecificity = ~isempty(row);
    end
    if isempty(row)
        error('ndi:setup:conv:vhlab:importWang2026Experiment:UnknownExperiment', ...
            ['Experiment ''%s'' is not in wang2026ExperimentTable, wang2026InterneuronTable ' ...
            'or wang2026OriSpecificityTable.'], expName);
    end
    if isOriSpecificity
        % the epochs of Fig. 2C-D: light masks only (grey screen); every cell of the day
        cellsHere = table();
        studyEpochs = cellstr(unique(epochTO.epoch(epochTO.experimentDate == expName), 'stable'));
        tuningEpochs = studyEpochs;
        pairedEpochs = studyEpochs;
        virusName = "AAV9.CamKIIa.hChR2(E123T/T159C).mCherry.WPRE.hGH";
    elseif isInterneuron
        % the 47 cells of the interneuron experiments, each with one main epoch
        cellsHere = cellTI(cellTI.experimentDate == expName, :);
        studyEpochs = cellstr(unique(cellsHere.epoch, 'stable'));
        tuningEpochs = studyEpochs; % no separate tuning epochs: the main epoch stands for both
        pairedEpochs = {};
        if row.lightSource == "projector"
            pairedEpochs = studyEpochs;
        end
        virusName = "AAV9-mDlx-ChR2-mCherry-Fishell-3";
    else
        cellsHere = cellT(cellT.experimentDate == expName, :);
        tuningEpochs = cellstr(unique(cellsHere.tuningEpoch, 'stable'));
        studyEpochs = cellstr(unique([cellsHere.tuningEpoch; cellsHere.pairedEpoch], 'stable'));
        pairedEpochs = cellstr(unique(cellsHere.pairedEpoch, 'stable'));
        virusName = "AAV9.CamKIIa.hChR2(E123T/T159C).mCherry.WPRE.hGH";
    end

    % --- Step 1: subject file ---

    subjectIdentifier = options.SubjectIdentifier;
    if subjectIdentifier == ""
        subjectIdentifier = row.subjectIdentifier;
    end
    subjectFile = fullfile(dirname, 'subject.txt');
    if subjectIdentifier == "" && isfile(subjectFile)
        subjectIdentifier = string(strtrim(fileread(subjectFile)));
    end
    if subjectIdentifier == ""
        subjectIdentifier = "ferret_wang2026_" + erase(string(expName), "-") + "@vhlab.org";
        warning('ndi:setup:conv:vhlab:importWang2026Experiment:PlaceholderSubject', ...
            'No subject identifier is known for %s; using the placeholder %s.', expName, subjectIdentifier);
    end
    writeIfMissing(subjectFile, char(subjectIdentifier));

    % --- Step 2: validation ---

    report.validation = validateWang2026Directory(dirname, studyEpochs, pairedEpochs);
    if ~isempty(report.validation)
        disp(report.validation);
    end
    if options.ValidateOnly
        return;
    end
    if any(report.validation.level == "error")
        error('ndi:setup:conv:vhlab:importWang2026Experiment:InvalidDirectory', ...
            'Directory %s failed validation with %d error(s); see the report above.', ...
            dirname, sum(report.validation.level == "error"));
    end

    % --- Step 3: session ---

    S = ndi.setup.vhlab(expName, dirname);
    S.getprobes(); % make sure the probes exist
    [stepName, stepStatus] = addStep(stepName, stepStatus, "session", "done");

    % --- Step 4: subject ---

    existingSubjectDocs = S.database_search(ndi.query('', 'isa', 'subject') & ...
        ndi.query('subject.local_identifier', 'exact_string', char(subjectIdentifier)));
    if isempty(existingSubjectDocs)
        subjectTable = table(string(S.getpath()), string(S.id()), subjectIdentifier, ...
            row.biologicalSex, "Mustela putorius furo", ...
            'VariableNames', {'sessionPath', 'sessionID', 'subjectIdentifier', 'BiologicalSex', 'species'});
        subM = ndi.setup.NDIMaker.subjectMaker();
        subjectInfo = subM.getSubjectInfoFromTable(subjectTable, ...
            ndi.setup.conv.vhlab.SubjectInformationCreator());
        subDocStruct = subM.makeSubjectDocuments(subjectInfo);
        subM.addSubjectsToSessions({S}, subDocStruct.documents);
        [stepName, stepStatus] = addStep(stepName, stepStatus, "subject", "made");
    else
        [stepName, stepStatus] = addStep(stepName, stepStatus, "subject", "exists");
    end

    % --- Step 4b: date of birth and the date of the terminal experiment ---
    % The terminal (non-survival) electrophysiology experiment was on the day
    % the animal was removed from the colony, which is the directory name.

    oldTreatmentDocs = S.database_search(ndi.query('', 'isa', 'treatment') | ...
        ndi.query('', 'isa', 'measurement'));
    if ~isempty(oldTreatmentDocs) && options.Overwrite
        S.database_rm(oldTreatmentDocs);
        oldTreatmentDocs = {};
    end
    if isempty(oldTreatmentDocs)
        treatmentType = ["measurement"; "treatment"];
        treatment = ["EMPTY:date of birth"; "EMPTY:Treatment: Non-survival experiment time"];
        stringValue = [row.dateOfBirth; string(expName)];
        numericValue = [NaN; NaN];
        treatmentT = table(repmat(string(S.getpath()), 2, 1), repmat(subjectIdentifier, 2, 1), ...
            treatmentType, treatment, stringValue, numericValue, ...
            'VariableNames', {'sessionPath', 'subjectIdentifier', 'treatmentType', 'treatment', 'stringValue', 'numericValue'});
        if row.dateOfBirth == ""
            treatmentT = treatmentT(2, :);
        end
        virusTerm = 'EMPTY:Treatment: Virus injection';
        if haveTerm(virusTerm)
            treatmentT(end+1, :) = {string(S.getpath()), subjectIdentifier, "treatment", ...
                string(virusTerm), virusName, NaN};
        else
            warning('ndi:setup:conv:vhlab:importWang2026Experiment:NoVirusTerm', ...
                ['The ontology term ''%s'' (EMPTY:0000592) was not found, so the virus injection ' ...
                'is not recorded. It must be in the main or development branch of the EMPTY ' ...
                'ontology (Waltham-Data-Science/empty-ontology); then run again with ''Overwrite'', true.'], virusTerm);
        end
        treatM = ndi.setup.NDIMaker.treatmentMaker();
        treatM.addTreatmentsFromTable(S, treatmentT, 'doAdd', true);
        [stepName, stepStatus] = addStep(stepName, stepStatus, "treatments", sprintf("%d made", height(treatmentT)));
    else
        [stepName, stepStatus] = addStep(stepName, stepStatus, "treatments", "exist");
    end

    % --- Step 5: probe locations (all recordings were in V1) ---

    probes = S.getprobes('type', 'n-trode');
    needsLocation = false(1, numel(probes));
    for i = 1:numel(probes)
        needsLocation(i) = isempty(S.database_search(ndi.query('', 'isa', 'probe_location') & ...
            ndi.query('', 'depends_on', 'probe_id', probes{i}.id())));
    end
    probes = probes(needsLocation);
    if ~isempty(probes)
        % UBERON:0002436 is primary visual cortex
        ndi.fun.doc.probe.probeLocations4probes(S, probes(:)', ...
            repmat({'UBERON:0002436'}, 1, numel(probes)), 'doAdd', true);
    end
    [stepName, stepStatus] = addStep(stepName, stepStatus, "probe locations", ...
        sprintf("%d made", numel(probes)));

    % --- Step 6: neurons ---

    neurons = S.getelements('element.type', 'spikes');
    if isempty(neurons)
        if isInterneuron
            ndi.setup.conv.vhlab.importMeasuredDataCells(S, 'CellNames', cellsHere.cellName);
        else
            ndi.setup.conv.vhlab.importMeasuredDataCells(S);
        end
        neurons = S.getelements('element.type', 'spikes');
        [stepName, stepStatus] = addStep(stepName, stepStatus, "neurons", ...
            sprintf("%d imported", numel(neurons)));
    else
        [stepName, stepStatus] = addStep(stepName, stepStatus, "neurons", ...
            sprintf("%d exist", numel(neurons)));
    end
    report.numNeurons = numel(neurons);

    % --- Steps 7-10: stimuli, responses, tuning curves, fits ---

    if options.ComputeResponses
        switch options.StimulusEpochs
            case "study"
                epochs = studyEpochs;
            case "tuning"
                epochs = tuningEpochs;
            otherwise
                epochs = {};
        end
        try
            report.stimulusPresentations = ndi.setup.conv.vhlab.twophoton.makeStimulusPresentationDocs(S, ...
                'Epochs', epochs(:)', 'Overwrite', options.Overwrite, 'StimulatorName', 'vhvis_spike2');
            [stepName, stepStatus] = addStep(stepName, stepStatus, "stimulus presentations", "done");
            if isInterneuron && row.lightSource == "laser"
                n = laserControlDocuments(S, epochs, 6);
                [stepName, stepStatus] = addStep(stepName, stepStatus, "laser control stimulus", ...
                    sprintf("%d made (stimulus 6)", n));
            elseif isOriSpecificity
                % every stimulus shows a grey screen (contrast 0), so each may be
                % marked 'isblank'; the blank is the last stimulus
                n = laserControlDocuments(S, epochs, Inf);
                [stepName, stepStatus] = addStep(stepName, stepStatus, "control stimulus", ...
                    sprintf("%d made (the last stimulus)", n));
            end
        catch ME
            [stepName, stepStatus] = addStep(stepName, stepStatus, "stimulus presentations", failed(ME));
            report.steps = table(stepName, stepStatus, 'VariableNames', {'step', 'status'});
            return;
        end

        % the projector (optogenetic) stimuli of the paired epochs
        if isempty(S.getprobes('type', 'stimulator', 'name', 'vhprojector_spike2'))
            [stepName, stepStatus] = addStep(stepName, stepStatus, "projector presentations", ...
                "none: no epoch has a stims_alt.mat");
        else
            if options.StimulusEpochs == "tuning"
                projectorEpochs = {};
                for k = 1:numel(studyEpochs)
                    if ~ismember(studyEpochs{k}, tuningEpochs)
                        projectorEpochs{end+1} = studyEpochs{k}; %#ok<AGROW>
                    end
                end
            else
                projectorEpochs = epochs;
            end
            if isInterneuron || isOriSpecificity
                % only the main epoch of a projector day; none on the laser day
                projectorEpochs = intersect(projectorEpochs, pairedEpochs, 'stable');
            end
            if isempty(projectorEpochs)
                % an empty list would mean every epoch to makeStimulusPresentationDocs
                [stepName, stepStatus] = addStep(stepName, stepStatus, "projector presentations", ...
                    "none: no paired epoch with projector stimuli");
            else
                try
                    report.projectorPresentations = ndi.setup.conv.vhlab.twophoton.makeStimulusPresentationDocs(S, ...
                        'Epochs', projectorEpochs(:)', 'Overwrite', options.Overwrite, ...
                        'StimulatorName', 'vhprojector_spike2');
                    [stepName, stepStatus] = addStep(stepName, stepStatus, "projector presentations", "done");
                catch ME
                    [stepName, stepStatus] = addStep(stepName, stepStatus, "projector presentations", failed(ME));
                end
            end
        end

        stim = S.getprobes('type', 'stimulator', 'name', 'vhvis_spike2');
        stim = stim{1};
        tuningApp = ndi.app.stimulus.tuning_response(S);
        nResponses = 0;
        responseErrors = strings(0, 1);
        for i = 1:numel(neurons)
            try
                rdocs = tuningApp.stimulus_responses(stim, neurons{i}, double(options.Overwrite), 0);
                nResponses = nResponses + numel(rdocs);
            catch ME
                responseErrors(end+1) = string(neurons{i}.elementstring()) + ": " + string(ME.message); %#ok<AGROW>
            end
        end
        [stepName, stepStatus] = addStep(stepName, stepStatus, "responses", ...
            sprintf("%d sets for %d neurons; %d errors", nResponses, numel(neurons), numel(responseErrors)));
        for k = 1:numel(responseErrors)
            warning('ndi:setup:conv:vhlab:importWang2026Experiment:ResponseFailed', '%s', responseErrors(k));
        end

        if options.Overwrite
            docExistsAction = 'Replace';
        else
            docExistsAction = 'NoAction';
        end
        if isInterneuron || isOriSpecificity
            [stepName, stepStatus] = addStep(stepName, stepStatus, "tuning curves", ...
                "skipped: no direction tuning epochs in this part of the study");
        else
            oriApp = ndi.app.oridirtuning(S);
            nCurves = 0;
            for i = 1:numel(neurons)
                try
                    tc = oriApp.calculate_all_tuning_curves(neurons{i}, docExistsAction);
                    nCurves = nCurves + numel(tc);
                catch ME
                    warning('ndi:setup:conv:vhlab:importWang2026Experiment:TuningCurveFailed', ...
                        '%s: %s', neurons{i}.elementstring(), ME.message);
                end
            end
            [stepName, stepStatus] = addStep(stepName, stepStatus, "tuning curves", sprintf("%d", nCurves));

            if ~options.OriDirFits
                [stepName, stepStatus] = addStep(stepName, stepStatus, "oridir fits", ...
                    "skipped: 'OriDirFits' is false");
            elseif exist('ndi.calc.vis.oridir_tuning', 'class')
                try
                    fitDocs = ndi.calc.vis.oridir_tuning(S).run(docExistsAction);
                    [stepName, stepStatus] = addStep(stepName, stepStatus, "oridir fits", sprintf("%d", numel(fitDocs)));
                catch ME
                    [stepName, stepStatus] = addStep(stepName, stepStatus, "oridir fits", failed(ME));
                end
            else
                [stepName, stepStatus] = addStep(stepName, stepStatus, "oridir fits", ...
                    "skipped: NDIcalc-vis-matlab (ndi.calc.vis.oridir_tuning) is not on the path");
            end
        end

        % --- Step 11: firing rates in Shen Wang's windows ---
        if isInterneuron
            [stepName, stepStatus, report] = interneuronResponses(S, row, cellsHere, neurons, studyEpochs, ...
                options, stepName, stepStatus, report);
        elseif isOriSpecificity
            [stepName, stepStatus, report] = oriSpecificityResponses(S, neurons, studyEpochs, ...
                options, stepName, stepStatus, report);
        else
            for w = options.ShenWindows
                if isempty(S.getprobes('type', 'stimulator', 'name', 'vhprojector_spike2'))
                    [stepName, stepStatus] = addStep(stepName, stepStatus, "Shen " + w, "skipped: no projector stimuli");
                    continue;
                end
                try
                    R = ndi.setup.conv.vhlab.wang2026Responses(S, 'Window', w, 'Neurons', neurons, ...
                        'BlankEnd', row.shenBlankEnd, 'LightOnsetSkip', row.shenLightOnsetSkip, ...
                        'VisualOnlyEnd', row.shenVisualOnlyEnd, 'LightAnchor', row.shenLightAnchor);
                    report.shenResponses.(w) = R;
                    [stepName, stepStatus] = addStep(stepName, stepStatus, "Shen " + w, ...
                        sprintf("%d rows for %d neurons", height(R), numel(unique(R.neuron))));
                    if options.ShenDocuments
                        windowOptions = struct('Window', char(w), 'BlankEnd', char(row.shenBlankEnd), ...
                            'LightOnsetSkip', row.shenLightOnsetSkip, 'VisualOnlyEnd', char(row.shenVisualOnlyEnd), ...
                            'LightAnchor', char(row.shenLightAnchor));
                        D = ndi.setup.conv.vhlab.wang2026ResponseDocuments(S, R, 'WindowOptions', windowOptions, ...
                            'Description', windowDescription(w), 'Overwrite', options.Overwrite);
                        report.shenDocuments.(w) = D;
                        [stepName, stepStatus] = addStep(stepName, stepStatus, "Shen " + w + " documents", ...
                            sprintf("%d made, %d existed, %d tuning curves, %d not made", ...
                            sum(startsWith(D.status, "made")), sum(D.status == "exists"), ...
                            sum(D.tuningCurveId ~= ""), sum(~startsWith(D.status, "made") & D.status ~= "exists")));
                    end
                catch ME
                    [stepName, stepStatus] = addStep(stepName, stepStatus, "Shen " + w, failed(ME));
                end
            end
        end
    end

    report.steps = table(stepName, stepStatus, 'VariableNames', {'step', 'status'});
    disp(report.steps);
end

function [stepName, stepStatus, report] = interneuronResponses(S, row, cellsHere, neurons, epochs, ...
        options, stepName, stepStatus, report)
% INTERNEURONRESPONSES - step 11 of an interneuron day: Shen's responses, their documents, and the cell classes
    try
        R = ndi.setup.conv.vhlab.wang2026InterneuronResponses(S, 'Neurons', neurons, 'Epochs', epochs, ...
            'LightSource', row.lightSource);
        report.shenResponses.interneuron = R;
        [stepName, stepStatus] = addStep(stepName, stepStatus, "Shen interneuron", ...
            sprintf("%d rows for %d neurons", height(R), numel(unique(R.neuron))));
        if options.ShenDocuments
            if row.lightSource == "laser"
                windowOptions = struct('LightSource', 'laser', 'LaserWindow', 1.1, 'LaserBlankStimid', 6);
                description = ['Spike rate in the window of Shen Wang''s CrossSuppressionTable_inhibition_laser ' ...
                    '(the paper''s interneuron figures): 1.1 s from the visual onset. light_level is column 3 ' ...
                    'of iontophoresis_instruction.txt for each stimulus; see ' ...
                    'ndi.setup.conv.vhlab.wang2026InterneuronResponses.'];
            else
                windowOptions = struct('LightSource', 'projector');
                description = ['Spike rate in the window of Shen Wang''s CrossSuppressionTable_inhibition ' ...
                    '(the paper''s interneuron figures): from the light onset to the light offset of the ' ...
                    'projector. light_level is the level in the name of the projector''s image (0 for ' ...
                    'the black image); see ndi.setup.conv.vhlab.wang2026InterneuronResponses.'];
            end
            D = ndi.setup.conv.vhlab.wang2026ResponseDocuments(S, R, 'WindowOptions', windowOptions, ...
                'Description', description, 'Overwrite', options.Overwrite, 'TuningCurve', "interneuron", ...
                'WindowFunction', "ndi.setup.conv.vhlab.wang2026InterneuronResponses");
            report.shenDocuments.interneuron = D;
            [stepName, stepStatus] = addStep(stepName, stepStatus, "Shen interneuron documents", ...
                sprintf("%d made, %d existed, %d tuning curves, %d not made", ...
                sum(startsWith(D.status, "made")), sum(D.status == "exists"), ...
                sum(D.tuningCurveId ~= ""), sum(~startsWith(D.status, "made") & D.status ~= "exists")));
        end
    catch ME
        [stepName, stepStatus] = addStep(stepName, stepStatus, "Shen interneuron", failed(ME));
    end
    try
        [nMade, nExist, missing] = cellClassDocuments(S, cellsHere, neurons, options.Overwrite);
        [stepName, stepStatus] = addStep(stepName, stepStatus, "cell classes", ...
            sprintf("%d made, %d existed, %d cells without a neuron", nMade, nExist, numel(missing)));
        for k = 1:numel(missing)
            warning('ndi:setup:conv:vhlab:importWang2026Experiment:NoNeuron', ...
                'Cell %s has no neuron in the session.', missing(k));
        end
    catch ME
        [stepName, stepStatus] = addStep(stepName, stepStatus, "cell classes", failed(ME));
    end
end

function [stepName, stepStatus, report] = oriSpecificityResponses(S, neurons, epochs, ...
        options, stepName, stepStatus, report)
% ORISPECIFICITYRESPONSES - step 11 of an orientation-specificity day: Shen's responses and their documents
    try
        R = ndi.setup.conv.vhlab.wang2026OriSpecificityResponses(S, 'Neurons', neurons, 'Epochs', epochs);
        report.shenResponses.oriSpecificity = R;
        [stepName, stepStatus] = addStep(stepName, stepStatus, "Shen orientation specificity", ...
            sprintf("%d rows for %d neurons", height(R), numel(unique(R.neuron))));
        if options.ShenDocuments
            windowOptions = struct('LightSource', 'projector');
            description = ['Spike rate in the window of Shen Wang''s powercurvessheetlet3_process ' ...
                '(the paper''s Fig. 2C-D): from the light onset to the light offset of the projector, ' ...
                'with a grey screen. The mask''s orientation, intensity, orientation range and width ' ...
                'are in the name of its image; see ndi.setup.conv.vhlab.wang2026OriSpecificityResponses.'];
            D = ndi.setup.conv.vhlab.wang2026ResponseDocuments(S, R, 'WindowOptions', windowOptions, ...
                'Description', description, 'Overwrite', options.Overwrite, ...
                'TuningCurve', "orientationSpecificity", ...
                'WindowFunction', "ndi.setup.conv.vhlab.wang2026OriSpecificityResponses");
            report.shenDocuments.oriSpecificity = D;
            [stepName, stepStatus] = addStep(stepName, stepStatus, "Shen orientation specificity documents", ...
                sprintf("%d made, %d existed, %d tuning curves, %d not made", ...
                sum(startsWith(D.status, "made")), sum(D.status == "exists"), ...
                sum(D.tuningCurveId ~= ""), sum(~startsWith(D.status, "made") & D.status ~= "exists")));
        end
    catch ME
        [stepName, stepStatus] = addStep(stepName, stepStatus, "Shen orientation specificity", failed(ME));
    end
end

function nMade = laserControlDocuments(S, epochs, controlStimid)
% LASERCONTROLDOCUMENTS - control_stimulus_ids documents for the laser runs
%
% In the laser runs, the stimulus at contrast 0 is marked 'isblank' at every
% laser level, so ndi.app.stimulus.tuning_response/control_stimulus finds 9
% control stimuli and makes no document. Shen Wang took stimulus 6 (contrast 0,
% laser level 0) as the blank. This makes the document with that stimulus as
% the control, paired as the 'pseudorandom' method pairs them: the control
% presentation of the same repetition of the stimulus set.
    nMade = 0;
    visual = S.getprobes('type', 'stimulator', 'name', 'vhvis_spike2');
    visual = visual{1};
    for e = 1:numel(epochs)
        presDoc = S.database_search(ndi.query('', 'isa', 'stimulus_presentation') & ...
            ndi.query('', 'depends_on', 'stimulus_element_id', visual.id()) & ...
            ndi.query('epochid.epochid', 'exact_string', epochs{e}));
        if isempty(presDoc)
            continue;
        end
        presDoc = presDoc{1};
        old = S.database_search(ndi.query('', 'isa', 'control_stimulus_ids') & ...
            ndi.query('', 'depends_on', 'stimulus_presentation_id', presDoc.id()));
        if ~isempty(old)
            continue;
        end
        sp = presDoc.document_properties.stimulus_presentation;
        stimids = sp.presentation_order(:)';
        controlHere = controlStimid;
        if isinf(controlHere)
            controlHere = numel(sp.stimuli); % the last stimulus (NewStim's blank)
        end
        controls = find(stimids == controlHere);
        if isempty(controls)
            continue;
        end
        reps = vlt.neuro.stimulus.stimids2reps(stimids, numel(sp.stimuli));
        if max(reps) > numel(controls)
            controls(end+1:max(reps)) = controls(end); % an incomplete last repetition uses the last control
        end
        csIds = controls(reps);
        method = struct('method', 'pseudorandom', 'controlid', 'stimid', 'controlid_value', controlHere);
        doc = ndi.document('control_stimulus_ids', 'control_stimulus_ids', ...
            struct('control_stimulus_ids', csIds(:), 'control_stimulus_id_method', method)) + S.newdocument();
        doc = doc.set_dependency_value('stimulus_presentation_id', presDoc.id());
        S.database_add(doc);
        nMade = nMade + 1;
    end
end

function [nMade, nExist, missing] = cellClassDocuments(S, cellsHere, neurons, overwrite)
% CELLCLASSDOCUMENTS - the paper's class of each cell ('putative inhibitory' or
% 'putative excitatory') as an 'ontologyTableRow' document that depends on the
% neuron, with the term EMPTY:0000071 (investigator-defined cell type)
    nMade = 0;
    nExist = 0;
    missing = strings(0, 1);
    neuronNames = string(cellfun(@(e) e.name, neurons, 'UniformOutput', false));
    neuronRefs = cellfun(@(e) e.reference, neurons);
    for i = 1:height(cellsHere)
        here = find(neuronNames == cellsHere.probeName(i) + "_" + cellsHere.unit(i) & ...
            neuronRefs == cellsHere.ref(i), 1);
        if isempty(here)
            missing(end+1) = cellsHere.cellName(i); %#ok<AGROW>
            continue;
        end
        neuron = neurons{here};
        old = S.database_search(ndi.query('', 'isa', 'ontologyTableRow') & ...
            ndi.query('', 'depends_on', 'document_id', neuron.id()) & ...
            ndi.query('ontologyTableRow.ontologyNodes', 'exact_string', 'EMPTY:0000071'));
        if ~isempty(old)
            if ~overwrite
                nExist = nExist + 1;
                continue;
            end
            S.database_rm(old);
        end
        row = struct('names', 'investigator-defined cell type', ...
            'variableNames', 'investigatorDefinedCellType', 'ontologyNodes', 'EMPTY:0000071', ...
            'data', struct('investigatorDefinedCellType', char(cellsHere.cellClass(i))));
        doc = ndi.document('ontologyTableRow', 'ontologyTableRow', row) + S.newdocument();
        doc = doc.set_dependency_value('document_id', neuron.id());
        S.database_add(doc);
        nMade = nMade + 1;
    end
end

function d = windowDescription(w)
% WINDOWDESCRIPTION - the window of step 11 in words
    if w == "light"
        d = ['Spike rate in the window of Shen Wang''s CrossSuppressionTable (the tNNNNNtable.mat ' ...
            'files and the paper''s Figures 3-4): from the light onset (or LightOnsetSkip after the ' ...
            'visual onset) to the end of the light; see ndi.setup.conv.vhlab.wang2026ResponseWindows.'];
    else
        d = ['Spike rate in the window of Shen Wang''s CrossSuppressionTable_after1s (the ' ...
            'tNNNNNtable_after1s.mat files): after the light; see ndi.setup.conv.vhlab.wang2026ResponseWindows.'];
    end
end

function tf = haveTerm(term)
% HAVETERM - is the term in the installed ontologies?
    tf = false;
    try
        tf = ~isempty(ndi.ontology.lookup(term));
    catch
    end
end

function [names, statuses] = addStep(names, statuses, name, status)
% ADDSTEP - append a step and its status to the step list
    names(end+1, 1) = string(name);
    statuses(end+1, 1) = string(status);
end

function s = failed(ME)
% FAILED - the status of a step that threw ME, with a warning
    % the full report says where it failed; the step's status keeps only the message
    warning('ndi:setup:conv:vhlab:importWang2026Experiment:StepFailed', '%s', ...
        getReport(ME, 'extended', 'hyperlinks', 'off'));
    s = "error: " + string(ME.message);
end

function report = validateWang2026Directory(dirname, studyEpochs, pairedEpochs)
% VALIDATEWANG2026DIRECTORY - check the files that the import needs
%
% REPORT is a table with the variables level ("error" or "warning"),
% location, and message.
    report = table('Size', [0 3], 'VariableTypes', {'string', 'string', 'string'}, ...
        'VariableNames', {'level', 'location', 'message'});

    experimentFile = fullfile(dirname, 'analysis', 'experiment');
    if ~isfile(experimentFile)
        report(end+1, :) = {"error", "analysis/experiment", "File is missing."};
    else
        % the file has no extension, so whos('-file') would look for experiment.mat
        try
            s = load(experimentFile, '-mat');
            if ~any(startsWith(fieldnames(s), 'cell'))
                report(end+1, :) = {"error", "analysis/experiment", "Holds no cell* variables."};
            end
        catch ME
            report(end+1, :) = {"error", "analysis/experiment", "Could not be read: " + string(ME.message)};
        end
    end

    required = {'reference.txt', 'stimtimes.txt', 'verticalblanking.txt', 'stims.mat', ...
        'spike2data.smr', 'vhintan_channelgrouping.txt', 'vhintan_intan2spike2time.txt'};
    for i = 1:numel(studyEpochs)
        epochDir = fullfile(dirname, studyEpochs{i});
        if ~isfolder(epochDir)
            report(end+1, :) = {"error", string(studyEpochs{i}), "Epoch directory is missing."}; %#ok<AGROW>
            continue;
        end
        for j = 1:numel(required)
            if ~isfile(fullfile(epochDir, required{j}))
                report(end+1, :) = {"error", string(studyEpochs{i}) + "/" + required{j}, "File is missing."}; %#ok<AGROW>
            end
        end
        if isempty(dir(fullfile(epochDir, '*.rhd')))
            report(end+1, :) = {"error", string(studyEpochs{i}), "No Intan .rhd file."}; %#ok<AGROW>
        end
        if ismember(studyEpochs{i}, pairedEpochs) && ~isfile(fullfile(epochDir, 'stims_alt.mat'))
            report(end+1, :) = {"warning", string(studyEpochs{i}) + "/stims_alt.mat", ...
                "File is missing; the projector stimuli of this paired epoch will not be imported."}; %#ok<AGROW>
        end
        if isempty(dir(fullfile(epochDir, 'intan_st_*.txt')))
            report(end+1, :) = {"warning", string(studyEpochs{i}), ...
                "No intan_st_* spike files; the cells of this epoch come only from analysis/experiment."}; %#ok<AGROW>
        end
    end
    report = checkProbeReferences(dirname, report);
end

function report = checkProbeReferences(dirname, report)
% CHECKPROBEREFERENCES - every channel group of every epoch must be in that epoch's reference.txt
%
% ndi.setup.vhlab reads every epoch of the directory, not only those of the
% study, and stops if a name/ref of vhintan_channelgrouping.txt is not listed
% exactly once in reference.txt.
    epochDirs = dir(fullfile(dirname, 't*'));
    epochDirs = epochDirs([epochDirs.isdir]);
    for i = 1:numel(epochDirs)
        epochDir = fullfile(dirname, epochDirs(i).name);
        groupFile = fullfile(epochDir, 'vhintan_channelgrouping.txt');
        refFile = fullfile(epochDir, 'reference.txt');
        if ~isfile(groupFile) || ~isfile(refFile) || dir(groupFile).bytes == 0 || dir(refFile).bytes == 0
            continue; % missing files are reported for the study epochs above
        end
        try
            groups = vlt.file.loadStructArray(groupFile);
            refs = vlt.file.loadStructArray(refFile);
        catch ME
            report(end+1, :) = {"error", string(epochDirs(i).name), "Could not read the probe files: " + string(ME.message)}; %#ok<AGROW>
            continue;
        end
        bad = strings(0, 1);
        for j = 1:numel(groups)
            n = sum(strcmp(groups(j).name, {refs.name}) & groups(j).ref == [refs.ref]);
            if n ~= 1
                bad(end+1) = sprintf('%s ref %d (%d entries)', groups(j).name, groups(j).ref, n); %#ok<AGROW>
            end
        end
        if ~isempty(bad)
            report(end+1, :) = {"error", string(epochDirs(i).name) + "/reference.txt", ...
                "Channel groups of vhintan_channelgrouping.txt not listed exactly once: " + strjoin(bad, ", ")}; %#ok<AGROW>
        end
    end
end

function writeIfMissing(filename, value)
% WRITEIFMISSING - Write VALUE to FILENAME unless it exists; check it if it does.
    if isfile(filename)
        existing = strtrim(fileread(filename));
        if ~strcmp(existing, value)
            error('ndi:setup:conv:vhlab:importWang2026Experiment:SubjectFileMismatch', ...
                '%s holds ''%s'' but ''%s'' was expected.', filename, existing, value);
        end
    else
        fid = fopen(filename, 'w');
        if fid < 0
            error('ndi:setup:conv:vhlab:importWang2026Experiment:WriteFailed', ...
                'Could not open %s for writing.', filename);
        end
        fprintf(fid, '%s\n', value);
        fclose(fid);
    end
end
