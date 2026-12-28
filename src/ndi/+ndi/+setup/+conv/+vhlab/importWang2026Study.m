function results = importWang2026Study(rootDir, options)
% IMPORTWANG2026STUDY - Import all experiments of Wang et al. (2026) into NDI
%
% RESULTS = IMPORTWANG2026STUDY(ROOTDIR, ...)
%
% Imports each experiment of ndi.setup.conv.vhlab.wang2026ExperimentTable
% (the cross-orientation experiments), of
% ndi.setup.conv.vhlab.wang2026InterneuronTable (the interneuron experiments),
% and of ndi.setup.conv.vhlab.wang2026OriSpecificityTable (the orientation-specificity
% experiments of Fig. 2)
% that is found in ROOTDIR (for example, '/Users/vanhoosr/data/shen', which
% holds the directories 2017-02-17, 2017-05-19, ...) with
% ndi.setup.conv.vhlab.importWang2026Experiment. Each experiment is first
% validated; an experiment that fails validation, or whose import fails, is
% recorded and the next one is tried.
%
% After each import of a cross-orientation experiment, the paper's cells are
% fit with ndi.calc.vis.vis_opto_normalization (NDIcalc-vis-matlab; their
% tuning curves of the "light" window), unless 'FitNormalization' is false.
% If a 'Dataset' is given, each imported session is then ingested and added
% to it; a dataset holds a copy of the session as it is when it is added,
% so the fits come first.
%
% RESULTS is a table with one row per experiment and the variables
% experimentDate, status ("imported", "valid", "invalid", "missing" or
% "failed"), errors and warnings (the numbers of validation problems),
% numNeurons, numFits (normalization fits of the paper's cells), inDataset
% (1 if the session is in the dataset, NaN if no dataset was given), and
% message.
%
% This function takes name/value pairs that modify its behavior:
% |--------------------------|----------------------------------------------------|
% | 'Experiments' ([])       | A string array of experiment dates to import.      |
% |                          | Default is every experiment of the part(s) chosen. |
% | 'Part' ("all")           | "crossOrientation", "interneuron",                 |
% |                          | "oriSpecificity" or "all".                         |
% | 'ValidateOnly' (false)   | Only validate the experiments.                     |
% | 'ComputeResponses' (true)| Passed to importWang2026Experiment.                |
% | 'StimulusEpochs'         | Passed to importWang2026Experiment.                |
% |   ("study")              |                                                    |
% | 'Overwrite' (false)      | Passed to importWang2026Experiment; also remakes   |
% |                          | the normalization fits.                            |
% | 'FitNormalization' (true)| Fit the paper's cross-orientation cells.           |
% | 'Dataset' ([])           | An ndi.dataset. Each imported session is ingested  |
% |                          | (if it is not) and added with                      |
% |                          | ndi.dataset/add_ingested_session. A session that   |
% |                          | is already in the dataset is left as it is.        |
% |--------------------------|----------------------------------------------------|
%
% Example:
%   results = ndi.setup.conv.vhlab.importWang2026Study('/Users/vanhoosr/data/shen', 'ValidateOnly', true)
%   results = ndi.setup.conv.vhlab.importWang2026Study('/Users/vanhoosr/data/shen')
%   D = ndi.dataset.dir('wang2026', '/Users/vanhoosr/data/wang2026dataset');
%   results = ndi.setup.conv.vhlab.importWang2026Study('/Users/vanhoosr/data/shen', 'Dataset', D)
%
% See also: ndi.setup.conv.vhlab.importWang2026Experiment, ndi.setup.conv.vhlab.wang2026ExperimentTable

    arguments
        rootDir (1,:) char {mustBeFolder}
        options.Experiments string = string.empty
        options.ValidateOnly (1,1) logical = false
        options.ComputeResponses (1,1) logical = true
        options.StimulusEpochs (1,1) string {mustBeMember(options.StimulusEpochs, ["study", "tuning", "all"])} = "study"
        options.Overwrite (1,1) logical = false
        options.Part (1,1) string {mustBeMember(options.Part, ["all", "crossOrientation", "interneuron", "oriSpecificity"])} = "all"
        options.FitNormalization (1,1) logical = true
        options.Dataset = []
    end
    if ~isempty(options.Dataset) && ~isa(options.Dataset, 'ndi.dataset')
        error('ndi:setup:conv:vhlab:importWang2026Study:BadDataset', '''Dataset'' must be an ndi.dataset object.');
    end

    T = ndi.setup.conv.vhlab.wang2026ExperimentTable();
    TI = ndi.setup.conv.vhlab.wang2026InterneuronTable();
    TO = ndi.setup.conv.vhlab.wang2026OriSpecificityTable();
    switch options.Part
        case "crossOrientation"
            experiments = T.experimentDate;
        case "interneuron"
            experiments = TI.experimentDate;
        case "oriSpecificity"
            experiments = TO.experimentDate;
        otherwise
            experiments = [TO.experimentDate; T.experimentDate; TI.experimentDate];
    end
    if ~isempty(options.Experiments)
        unknown = setdiff(options.Experiments, experiments);
        if ~isempty(unknown)
            error('ndi:setup:conv:vhlab:importWang2026Study:UnknownExperiment', ...
                'Not in the experiment tables of this part: %s', strjoin(unknown, ', '));
        end
        experiments = options.Experiments(:);
    end

    n = numel(experiments);
    experimentDate = experiments(:);
    status = strings(n, 1);
    errors = zeros(n, 1);
    warnings = zeros(n, 1);
    numNeurons = nan(n, 1);
    numFits = nan(n, 1);
    inDataset = nan(n, 1);
    message = strings(n, 1);

    for i = 1:n
        dirname = fullfile(rootDir, char(experiments(i)));
        fprintf('\n=== %s (%d of %d) ===\n', experiments(i), i, n);
        if ~isfolder(dirname)
            status(i) = "missing";
            message(i) = "Directory not found: " + string(dirname);
            continue;
        end
        try
            [~, report] = ndi.setup.conv.vhlab.importWang2026Experiment(dirname, 'ValidateOnly', true);
            errors(i) = sum(report.validation.level == "error");
            warnings(i) = sum(report.validation.level == "warning");
            if errors(i) > 0
                status(i) = "invalid";
                message(i) = report.validation.location(find(report.validation.level == "error", 1)) + ": " + ...
                    report.validation.message(find(report.validation.level == "error", 1));
                continue;
            end
            if options.ValidateOnly
                status(i) = "valid";
                continue;
            end
            [S, report] = ndi.setup.conv.vhlab.importWang2026Experiment(dirname, ...
                'ComputeResponses', options.ComputeResponses, ...
                'StimulusEpochs', options.StimulusEpochs, ...
                'Overwrite', options.Overwrite);
            status(i) = "imported";
            numNeurons(i) = report.numNeurons;
            if ~isempty(report.steps)
                bad = startsWith(report.steps.status, "error");
                if any(bad)
                    message(i) = strjoin(report.steps.step(bad) + ": " + report.steps.status(bad), "; ");
                end
            end
            if options.FitNormalization && ismember(experiments(i), T.experimentDate)
                numFits(i) = fitPaperCells(S, experiments(i), options.Overwrite);
            end
            if ~isempty(options.Dataset)
                inDataset(i) = 0;
                [~, idList] = options.Dataset.session_list();
                if ~any(strcmp(S.id(), idList))
                    if ~S.isIngested()
                        fprintf('Ingesting %s (this can take a long time)...\n', experiments(i));
                        [b, errmsg] = S.ingest();
                        if ~b
                            error('ndi:setup:conv:vhlab:importWang2026Study:IngestFailed', ...
                                'Ingestion failed: %s', errmsg);
                        end
                    end
                    options.Dataset.add_ingested_session(S);
                end
                inDataset(i) = 1;
            end
        catch ME
            status(i) = "failed";
            message(i) = string(ME.message);
        end
    end

    results = table(experimentDate, status, errors, warnings, numNeurons, numFits, inDataset, message);
    disp(results);
end

function n = fitPaperCells(S, experimentDate, overwrite)
% FITPAPERCELLS - fit the normalization model to the paper's cells of one experiment
%
% The tuning curves are those of the "light" window (Shen Wang's
% CrossSuppressionTable). Returns the number of fit documents; NaN if
% NDIcalc-vis-matlab is not on the path.
    if ~exist('ndi.calc.vis.vis_opto_normalization', 'class')
        warning('ndi:setup:conv:vhlab:importWang2026Study:NoCalculator', ...
            'NDIcalc-vis-matlab (ndi.calc.vis.vis_opto_normalization) is not on the path; no fits made.');
        n = NaN;
        return;
    end
    [~, cellT] = ndi.setup.conv.vhlab.wang2026ExperimentTable();
    cellsHere = cellT(cellT.experimentDate == experimentDate, :);
    windowDoc = S.database_search(ndi.query('', 'isa', 'stimulus_response_scalar_parameters_window') & ...
        ndi.query('stimulus_response_scalar_parameters_window.window_function', 'exact_string', ...
        'ndi.setup.conv.vhlab.wang2026Responses'));
    windowDoc = windowDoc(cellfun(@(d) isfield(d.document_properties.stimulus_response_scalar_parameters_window.window_options, 'Window') && ...
        strcmp(d.document_properties.stimulus_response_scalar_parameters_window.window_options.Window, 'light'), windowDoc));
    if isempty(windowDoc)
        n = 0;
        return;
    end
    neurons = S.getelements('element.type', 'spikes');
    q = [];
    for i = 1:height(cellsHere)
        here = find(cellfun(@(e) strcmp(e.name, char("extra_" + cellsHere.unit(i))) && ...
            e.reference == cellsHere.ref(i), neurons), 1);
        if isempty(here), continue; end
        responses = S.database_search(ndi.query('', 'isa', 'stimulus_response_scalar') & ...
            ndi.query('', 'depends_on', 'stimulus_response_scalar_parameters_id', windowDoc{1}.id()) & ...
            ndi.query('', 'depends_on', 'element_id', neurons{here}.id()));
        responses = responses(cellfun(@(d) strcmp(d.document_properties.stimulus_response.stimulator_epochid, ...
            char(cellsHere.pairedEpoch(i))), responses));
        for j = 1:numel(responses)
            tcs = S.database_search(ndi.query('', 'isa', 'stimulus_tuningcurve') & ...
                ndi.query('', 'depends_on', 'stimulus_response_scalar_id', responses{j}.id()));
            for k = 1:numel(tcs)
                qi = ndi.query('base.id', 'exact_string', tcs{k}.id());
                if isempty(q), q = qi; else, q = q | qi; end
            end
        end
    end
    if isempty(q)
        n = 0;
        return;
    end
    calc = ndi.calc.vis.vis_opto_normalization(S);
    P = calc.default_search_for_input_parameters();
    P.query.query = P.query.query & q;
    if overwrite
        action = 'Replace';
    else
        action = 'NoAction';
    end
    fitDocs = calc.run(action, P);
    n = numel(fitDocs);
end
