function report = importLegacyOriDirFits(S, dirname, stackFile, options)
% IMPORTLEGACYORIDIRFITS - Import the orientation/direction analysis of a legacy two-photon experiment
%
% REPORT = ndi.setup.conv.vhlab.twophoton.importLegacyOriDirFits(S, DIRNAME, STACKFILE, ...)
%
% The original analysis of the two-photon experiments (tpotanalysis /
% otanalysis_compute in vhlab-library-matlab) stored its results as
% associates of the cells in the experiment file of the experiment directory
% DIRNAME: for each cell, a vector analysis and a double-Gaussian fit of the
% direction tuning curve of its "best" test in each condition, and, for some
% experiments, 100 bootstrap fits. This function brings them into the
% ndi.session S as
%
%   1. One 'oridirtuning_calc' document (NDIcalc-vis-matlab) for each cell and
%      condition, filled in from the associates and depending on the
%      'stimulus_tuningcurve' document that
%      ndi.setup.conv.vhlab.twophoton.importStackResponses made for that cell
%      and recording. Quantities that the original analysis did not compute
%      are NaN.
%   2. One 'orientation_direction_tuning_bootstrap' document for each of
%      those that has bootstrap associates, with the bootstrap fits and the
%      resampled responses in attached files. This step is skipped, with a
%      warning, if the document type is not installed.
%
% The 'app' fields of the documents name the original analysis
% (LegacyAppName), not an NDI calculator.
%
% CONDITIONS: by default
%     prefix           associate that names the recording
%     'TP Ach OT'      'Best orientation test'         (before training / only)
%     'TP ME Ach OT'   'Best OT recovery test'         (after motion training)
%     'TP FE Ach OT'   'Best Flash OT recovery test'   (after flash training)
%
% CELLS: a cell of the experiment file named 'cell_tp_REF_INDEX_DATE' whose
% 'analyzetpstack name' associate is the name of STACKFILE is the cell with
% index INDEX of that stack, and so the ROI element 'cell_INDEX_ref_TESTDIR'.
%
% HEAD ROLL: the original analysis is in monitor coordinates. If HeadRoll is
% not 0, every angle is given relative to the animal (the angle on the
% monitor minus HeadRoll): the directions of the tuning curve, the preferred
% direction of the fit and of the bootstrap fits, the vector preferences, and
% the angles of the fitted curve. Indexes, widths, amplitudes and p-values do
% not depend on the roll. HeadRoll must be the value that was used for
% importStackResponses, so that the directions match those of the tuning
% curve document.
%
% MAPPING of the associates (after the prefix) to orientation_direction_tuning:
%   Response curve (rows 2-4)        -> tuning_curve.mean, stddev, stderr
%   Response struct .ind, .blankind  -> tuning_curve.raw_individual and
%                                       individual (the original analysis did
%                                       not subtract the blank per trial),
%                                       control_individual
%   visual response p                -> significance.visual_response_anova_p
%   varies p                         -> significance.across_stimuli_anova_p
%   Circular variance                -> vector.circular_variance
%   vec varies p                     -> vector.hotelling2test
%   Pref Vec, Dir Pref Vec           -> vector.orientation_preference,
%                                       vector.direction_preference
%   dir sig vec p                    -> vector.direction_hotelling2test
%   Carandini Fit Params             -> fit.double_gaussian_parameters
%   Carandini Fit                    -> fit.double_gaussian_fit_angles/values
%   Fit Orientation index            -> fit.orientation_preferred_orthogonal_ratio
%   Fit Direction index              -> fit.direction_preferred_null_ratio
%   Fit Orientation index blr        -> ..._orthogonal_ratio_rectified
%   Fit Direction index blr          -> ..._null_ratio_rectified
%   Fit Pref                         -> fit.direction_angle_preference (and
%                                       mod 180, orientation_angle_preference)
%   Tuning width                     -> fit.hwhh
%
% REPORT is a table with one row per condition and the variables 'prefix',
% 'numCells' (cells with a recording for the condition), 'numImported',
% 'numExisting', 'numNoTuningCurve', 'numIncomplete' (missing associates or
% directions that do not match the tuning curve), and 'numBootstrap'.
%
% This function takes name/value pairs:
% -------------------------------------------------------------------------
% | Parameter (default)     | Description                                 |
% |-------------------------|---------------------------------------------|
% | HeadRoll (0)            | Roll of the head in degrees, positive for   |
% |                         |   clockwise from the animal's point of view |
% | Conditions              | N x 2 cell array of prefixes and test       |
% |                         |   associates (see above)                    |
% | ImportBootstrap (true)  | Make the bootstrap documents                |
% | Overwrite (false)       | Remove and re-make the documents            |
% | LegacyAppName ('vhlab_tpotanalysis_otanalysis_compute')               |
% | LegacyAppURL ('https://github.com/VH-Lab/vhlab-library-matlab')       |
% | ResponseAppName ('vhlab_analyzetpstack_tptuningcurve') The app name   |
% |                         |   of the tuning curves of importStackResponses |
% | Verbose (true)          | Print the report                            |
% -------------------------------------------------------------------------
%
% This function requires vhlab-library-matlab (dirstruct, getexperimentfile,
% load2celllist, findassociate), vhlab-TwoPhoton-matlab (tpStackCellInfo) and
% NDIcalc-vis-matlab (the document types) on the Matlab path.
%
% See also: ndi.setup.conv.vhlab.twophoton.importStackResponses,
%   ndi.calc.vis.oridir_tuning, otanalysis_compute, tpotanalysis

    arguments
        S (1,1) ndi.session
        dirname (1,:) char {mustBeFolder}
        stackFile (1,:) char {mustBeFile}
        options.HeadRoll (1,1) double = 0
        options.Conditions (:,2) cell = {'TP Ach OT', 'Best orientation test'; ...
            'TP ME Ach OT', 'Best OT recovery test'; ...
            'TP FE Ach OT', 'Best Flash OT recovery test'}
        options.ImportBootstrap (1,1) logical = true
        options.Overwrite (1,1) logical = false
        options.LegacyAppName (1,:) char = 'vhlab_tpotanalysis_otanalysis_compute'
        options.LegacyAppURL (1,:) char = 'https://github.com/VH-Lab/vhlab-library-matlab'
        options.ResponseAppName (1,:) char = 'vhlab_analyzetpstack_tptuningcurve'
        options.Verbose (1,1) logical = true
    end

    needed = {'dirstruct', 'getexperimentfile', 'load2celllist', 'findassociate', 'tpStackCellInfo'};
    for i = 1:numel(needed)
        if isempty(which(needed{i}))
            error('ndi:setup:conv:vhlab:twophoton:importLegacyOriDirFits:MissingFunction', ...
                '%s (vhlab-library-matlab or vhlab-TwoPhoton-matlab) must be on the path.', needed{i});
        end
    end
    try
        ndi.document('oridirtuning_calc');
    catch ME
        error('ndi:setup:conv:vhlab:twophoton:importLegacyOriDirFits:NoCalcDocument', ...
            'The document type ''oridirtuning_calc'' is not available (%s). Is NDIcalc-vis-matlab installed?', ME.message);
    end
    haveBootstrapType = false;
    if options.ImportBootstrap
        try
            ndi.document('orientation_direction_tuning_bootstrap');
            haveBootstrapType = true;
        catch
            warning('ndi:setup:conv:vhlab:twophoton:importLegacyOriDirFits:NoBootstrapDocument', ...
                ['The document type ''orientation_direction_tuning_bootstrap'' is not available ' ...
                '(update NDIcalc-vis-matlab); bootstrap fits are not imported.']);
        end
    end
    h = options.HeadRoll;
    legacyApp = {'app.name', options.LegacyAppName, 'app.version', '-', 'app.url', options.LegacyAppURL, ...
        'app.os', '', 'app.os_version', '', 'app.interpreter', 'MATLAB', 'app.interpreter_version', ''};
    qLegacy = ndi.query('app.name', 'exact_string', options.LegacyAppName);

    % --- the stack cells and their ROI elements, by index ---

    [~, stackName] = fileparts(stackFile);
    stackCells = tpStackCellInfo(stackFile);
    roi = S.getelements('element.type', 'roi');
    roiNames = cellfun(@(e) e.name, roi, 'UniformOutput', false);
    elementIdOfIndex = containers.Map('KeyType', 'double', 'ValueType', 'char');
    for i = 1:numel(stackCells)
        k = find(strcmp(strrep(stackCells(i).name, ' ', '_'), roiNames), 1);
        if ~isempty(k)
            elementIdOfIndex(stackCells(i).index) = roi{k}.id();
        end
    end

    % --- the tuning curves of importStackResponses, by element and recording ---

    qResp = ndi.query('app.name', 'exact_string', options.ResponseAppName);
    srsDocs = S.database_search(ndi.query('', 'isa', 'stimulus_response_scalar') & qResp);
    tcDocs = S.database_search(ndi.query('', 'isa', 'stimulus_tuningcurve') & qResp);
    tcOfSrs = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for i = 1:numel(tcDocs)
        tcOfSrs(tcDocs{i}.dependency_value('stimulus_response_scalar_id')) = tcDocs{i};
    end
    tcOfCell = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for i = 1:numel(srsDocs)
        if isKey(tcOfSrs, srsDocs{i}.id())
            key = [srsDocs{i}.dependency_value('element_id') '|' ...
                srsDocs{i}.document_properties.stimulus_response.element_epochid];
            tcOfCell(key) = tcOfSrs(srsDocs{i}.id());
        end
    end

    % --- existing documents of this legacy app ---

    oldCalc = S.database_search(ndi.query('', 'isa', 'oridirtuning_calc') & qLegacy);
    oldBoot = {};
    if haveBootstrapType
        oldBoot = S.database_search(ndi.query('', 'isa', 'orientation_direction_tuning_bootstrap') & qLegacy);
    end
    if options.Overwrite
        if ~isempty(oldBoot), S.database_rm(oldBoot); end
        if ~isempty(oldCalc), S.database_rm(oldCalc); end
        oldCalc = {};
        oldBoot = {};
    end
    doneCalc = cellfun(@(d) d.dependency_value('stimulus_tuningcurve_id'), oldCalc, 'UniformOutput', false);
    doneBoot = cellfun(@(d) d.dependency_value('stimulus_tuningcurve_id'), oldBoot, 'UniformOutput', false);

    % --- the cells of the experiment file ---

    ds = dirstruct(dirname);
    [cells, cellnames] = load2celllist(getexperimentfile(ds), 'cell*', '-mat');

    nC = size(options.Conditions, 1);
    prefix = string(options.Conditions(:,1));
    numCells = zeros(nC, 1);
    numImported = zeros(nC, 1);
    numExisting = zeros(nC, 1);
    numNoTuningCurve = zeros(nC, 1);
    numIncomplete = zeros(nC, 1);
    numBootstrap = zeros(nC, 1);

    for i = 1:numel(cells)
        tok = regexp(cellnames{i}, '^cell_tp_\d+_(\d+)_', 'tokens', 'once');
        sn = findassociate(cells{i}, 'analyzetpstack name', '', '');
        if isempty(tok) || isempty(sn) || ~strcmp(sn.data, stackName)
            continue;
        end
        index = str2double(tok{1});
        if ~isKey(elementIdOfIndex, index)
            continue;
        end
        elementId = elementIdOfIndex(index);
        newDocs = {};
        for c = 1:nC
            pre = options.Conditions{c,1};
            test = findassociate(cells{i}, options.Conditions{c,2}, '', '');
            if isempty(test) || isempty(test.data) || ~ischar(test.data)
                continue;
            end
            numCells(c) = numCells(c) + 1;
            key = [elementId '|' test.data];
            if ~isKey(tcOfCell, key)
                numNoTuningCurve(c) = numNoTuningCurve(c) + 1;
                continue;
            end
            tcDoc = tcOfCell(key);
            tc = tcDoc.document_properties.stimulus_tuningcurve;
            makeCalc = ~any(strcmp(tcDoc.id(), doneCalc));
            makeBoot = haveBootstrapType && ~any(strcmp(tcDoc.id(), doneBoot));
            if ~makeCalc
                numExisting(c) = numExisting(c) + 1;
            end
            if ~makeCalc && ~makeBoot
                continue;
            end

            % --- gather the associates ---
            a = @(name) assocData(cells{i}, [pre ' ' name]);
            curve = a('Response curve');
            rs = a('Response struct');
            fitParams = a('Carandini Fit Params');
            fitCurve = a('Carandini Fit');
            if isempty(curve) || isempty(rs) || isempty(fitParams) || isempty(fitCurve) || ...
                    ~isfield(rs, 'ind') || size(curve, 1) < 4 || size(fitCurve, 1) < 2
                numIncomplete(c) = numIncomplete(c) + 1;
                continue;
            end

            % the directions of the tuning curve document, among the (rolled) legacy directions
            tcAngles = tc.independent_variable_value(:);
            legacyAngles = mod(curve(1,:) - h, 360);
            perm = zeros(1, numel(tcAngles));
            for k = 1:numel(tcAngles)
                m = find(abs(legacyAngles - tcAngles(k)) < 1e-6, 1);
                if ~isempty(m), perm(k) = m; end
            end
            if any(perm == 0) || numel(tcAngles) ~= numel(legacyAngles) || numel(rs.ind) ~= numel(legacyAngles)
                numIncomplete(c) = numIncomplete(c) + 1;
                continue;
            end
            individual = cellfun(@(x) x(:)', rs.ind(perm), 'UniformOutput', false);
            blankInd = [];
            if isfield(rs, 'blankind'), blankInd = rs.blankind(:)'; end

            fitParamsRolled = fitParams(:)';
            fitParamsRolled(3) = mod(fitParamsRolled(3) - h, 360);
            [fitAngles, fitOrder] = sort(mod(fitCurve(1,:) - h, 360));
            fitValues = fitCurve(2, fitOrder);
            dirPref = a('Fit Pref');
            if isempty(dirPref), dirPref = fitParams(3); end
            dirPref = mod(dirPref - h, 360);

            if makeCalc
                properties = struct('coordinates', 'compass', 'response_units', tc.response_units, ...
                    'response_type', 'mean');
                tuning_curve = struct('direction', tcAngles, ...
                    'mean', curve(2, perm)', 'stddev', curve(3, perm)', 'stderr', curve(4, perm)', ...
                    'individual', vlt.data.cellarray2mat(individual), ...
                    'raw_individual', vlt.data.cellarray2mat(individual), ...
                    'control_individual', blankInd);
                significance = struct('visual_response_anova_p', num(a('visual response p')), ...
                    'across_stimuli_anova_p', num(a('varies p')));
                vector = struct('circular_variance', num(a('Circular variance')), ...
                    'direction_circular_variance', NaN, ...
                    'hotelling2test', num(a('vec varies p')), ...
                    'orientation_preference', mod(num(a('Pref Vec')) - h, 180), ...
                    'direction_preference', mod(num(a('Dir Pref Vec')) - h, 360), ...
                    'direction_hotelling2test', num(a('dir sig vec p')), ...
                    'dot_direction_significance', NaN, ...
                    'half_low', NaN, 'half_high', NaN, 'fwhh', NaN);
                fit = struct('double_gaussian_parameters', fitParamsRolled, ...
                    'double_gaussian_fit_angles', fitAngles(:), ...
                    'double_gaussian_fit_values', fitValues(:), ...
                    'orientation_preferred_orthogonal_ratio', num(a('Fit Orientation index')), ...
                    'direction_preferred_null_ratio', num(a('Fit Direction index')), ...
                    'orientation_preferred_orthogonal_ratio_rectified', num(a('Fit Orientation index blr')), ...
                    'direction_preferred_null_ratio_rectified', num(a('Fit Direction index blr')), ...
                    'orientation_angle_preference', mod(dirPref, 180), ...
                    'direction_angle_preference', dirPref, ...
                    'hwhh', num(a('Tuning width')));
                inputParameters = struct('source', [pre ' associates of ' cellnames{i}], ...
                    'test_associate', options.Conditions{c,2}, ...
                    'head_roll', h, ...
                    'angles', 'relative to the animal: angle on the monitor minus head_roll', ...
                    'blank_subtracted_per_trial', 0);
                calcDoc = S.newdocument('oridirtuning_calc', legacyApp{:}, ...
                    'orientation_direction_tuning', ...
                    struct('properties', properties, 'tuning_curve', tuning_curve, ...
                    'significance', significance, 'vector', vector, 'fit', fit), ...
                    'oridirtuning_calc.input_parameters', inputParameters, ...
                    'oridirtuning_calc.depends_on', struct('name', 'stimulus_tuningcurve_id', 'value', tcDoc.id()));
                calcDoc = calcDoc.set_dependency_value('element_id', elementId);
                calcDoc = calcDoc.set_dependency_value('stimulus_tuningcurve_id', tcDoc.id());
                newDocs{end+1} = calcDoc; %#ok<AGROW>
                numImported(c) = numImported(c) + 1;
            end

            % --- the bootstrap ---
            if makeBoot
                bsFits = a('Bootstrap Carandini Fit Params');
                bsResp = a('Bootstrap Individual Responses');
                if ~isempty(bsFits) && size(bsFits, 2) == 5
                    bsFits(:,3) = mod(bsFits(:,3) - h, 360);
                    fitsFile = ndi.file.temp_name();
                    fid = fopen(fitsFile, 'w', 'ieee-le');
                    fwrite(fid, bsFits, 'double');
                    fclose(fid);
                    responsesDim = [];
                    respFile = '';
                    if ~isempty(bsResp) && size(bsResp, 1) == numel(perm)
                        bsResp = bsResp(perm, :, :); % directions in the order of the tuning curve
                        responsesDim = size(bsResp);
                        respFile = ndi.file.temp_name();
                        fid = fopen(respFile, 'w', 'ieee-le');
                        fwrite(fid, bsResp, 'double');
                        fclose(fid);
                    end
                    point_estimate = struct('double_gaussian_parameters', fitParamsRolled, ...
                        'direction_angle_preference', dirPref, ...
                        'orientation_angle_preference', mod(dirPref, 180), ...
                        'hwhh', num(a('Tuning width')), ...
                        'orientation_preferred_orthogonal_ratio', num(a('Fit Orientation index')), ...
                        'direction_preferred_null_ratio', num(a('Fit Direction index')), ...
                        'sse', NaN, 'r_squared', num(a('Carandini R2')));
                    bootstrap = struct('numBootstrap', size(bsFits, 1), ...
                        'numValid', sum(all(~isnan(bsFits), 2)), ...
                        'columns', {{'Rsp', 'Rp', 'Ot', 'sigma', 'Rn'}}, ...
                        'resample_method', 'legacy analysis (see vhlab-publishedstudies, direction_analysis_ylsv)', ...
                        'trials_per_condition_median', median(cellfun(@numel, individual)), ...
                        'stimulus_directions', tcAngles(:)', ...
                        'responses_dim', responsesDim, ...
                        'responses_data_type', 'double');
                    bootDoc = ndi.document('orientation_direction_tuning_bootstrap', ...
                        'orientation_direction_tuning_bootstrap', ...
                        struct('properties', struct('coordinates', 'compass', ...
                        'response_units', tc.response_units, 'response_type', 'mean'), ...
                        'significance', struct('visual_response_anova_p', num(a('visual response p')), ...
                        'across_stimuli_anova_p', num(a('varies p'))), ...
                        'point_estimate', point_estimate, 'bootstrap', bootstrap, ...
                        'indexes', struct('head_roll', h)), ...
                        'ngrid.data_size', 8, 'ngrid.data_type', 'double', ...
                        'ngrid.data_dim', size(bsFits), 'ngrid.coordinates', []) + ...
                        S.newdocument('app', legacyApp{:});
                    bootDoc = bootDoc.set_dependency_value('element_id', elementId);
                    bootDoc = bootDoc.set_dependency_value('stimulus_tuningcurve_id', tcDoc.id());
                    bootDoc = bootDoc.add_file('oridir_tuning_bootstrap_fits.ngrid', fitsFile);
                    if ~isempty(respFile)
                        bootDoc = bootDoc.add_file('oridir_tuning_bootstrap_responses.bin', respFile);
                    end
                    newDocs{end+1} = bootDoc; %#ok<AGROW>
                    numBootstrap(c) = numBootstrap(c) + 1;
                end
            end
        end
        if ~isempty(newDocs)
            S.database_add(newDocs);
        end
    end

    report = table(prefix, numCells, numImported, numExisting, numNoTuningCurve, numIncomplete, numBootstrap);
    if options.Verbose
        disp(report);
    end
end

function d = assocData(cell, name)
    % ASSOCDATA - the data of an associate, or [] if the cell does not have it
    d = [];
    x = findassociate(cell, name, '', '');
    if ~isempty(x)
        d = x(1).data;
    end
end

function v = num(x)
    % NUM - a scalar double, or NaN if the value is missing
    if isempty(x) || ~(isnumeric(x) || islogical(x))
        v = NaN;
    else
        v = double(x(1));
    end
end
