function results = importWang2026Study(rootDir, options)
% IMPORTWANG2026STUDY - Import all experiments of Wang et al. (2026) into NDI
%
% RESULTS = IMPORTWANG2026STUDY(ROOTDIR, ...)
%
% Imports each experiment of ndi.setup.conv.vhlab.wang2026ExperimentTable
% (the cross-orientation experiments) and of
% ndi.setup.conv.vhlab.wang2026InterneuronTable (the interneuron experiments)
% that is found in ROOTDIR (for example, '/Users/vanhoosr/data/shen', which
% holds the directories 2017-02-17, 2017-05-19, ...) with
% ndi.setup.conv.vhlab.importWang2026Experiment. Each experiment is first
% validated; an experiment that fails validation, or whose import fails, is
% recorded and the next one is tried.
%
% RESULTS is a table with one row per experiment and the variables
% experimentDate, status ("imported", "valid", "invalid", "missing" or
% "failed"), errors and warnings (the numbers of validation problems),
% numNeurons, and message.
%
% This function takes name/value pairs that modify its behavior:
% |--------------------------|----------------------------------------------------|
% | 'Experiments' ([])       | A string array of experiment dates to import.      |
% |                          | Default is every experiment of the part(s) chosen. |
% | 'Part' ("all")           | "crossOrientation", "interneuron" or "all".        |
% | 'ValidateOnly' (false)   | Only validate the experiments.                     |
% | 'ComputeResponses' (true)| Passed to importWang2026Experiment.                |
% | 'StimulusEpochs'         | Passed to importWang2026Experiment.                |
% |   ("study")              |                                                    |
% | 'Overwrite' (false)      | Passed to importWang2026Experiment.                |
% |--------------------------|----------------------------------------------------|
%
% Example:
%   results = ndi.setup.conv.vhlab.importWang2026Study('/Users/vanhoosr/data/shen', 'ValidateOnly', true)
%   results = ndi.setup.conv.vhlab.importWang2026Study('/Users/vanhoosr/data/shen')
%
% See also: ndi.setup.conv.vhlab.importWang2026Experiment, ndi.setup.conv.vhlab.wang2026ExperimentTable

    arguments
        rootDir (1,:) char {mustBeFolder}
        options.Experiments string = string.empty
        options.ValidateOnly (1,1) logical = false
        options.ComputeResponses (1,1) logical = true
        options.StimulusEpochs (1,1) string {mustBeMember(options.StimulusEpochs, ["study", "tuning", "all"])} = "study"
        options.Overwrite (1,1) logical = false
        options.Part (1,1) string {mustBeMember(options.Part, ["all", "crossOrientation", "interneuron"])} = "all"
    end

    T = ndi.setup.conv.vhlab.wang2026ExperimentTable();
    TI = ndi.setup.conv.vhlab.wang2026InterneuronTable();
    switch options.Part
        case "crossOrientation"
            experiments = T.experimentDate;
        case "interneuron"
            experiments = TI.experimentDate;
        otherwise
            experiments = [T.experimentDate; TI.experimentDate];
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
            [~, report] = ndi.setup.conv.vhlab.importWang2026Experiment(dirname, ...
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
        catch ME
            status(i) = "failed";
            message(i) = string(ME.message);
        end
    end

    results = table(experimentDate, status, errors, warnings, numNeurons, message);
    disp(results);
end
