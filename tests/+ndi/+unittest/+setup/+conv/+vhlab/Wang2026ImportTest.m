classdef Wang2026ImportTest < matlab.unittest.TestCase
% Wang2026ImportTest - Offline tests for the Wang et al. (2026) import in ndi.setup.conv.vhlab.
%
%   Covers wang2026ExperimentTable and the 'ValidateOnly' paths of
%   importWang2026Experiment and importWang2026Study, using a small
%   placeholder experiment directory (empty files with the right names). No
%   recorded data, network or ontology lookup is needed.
%
%   See also: ndi.setup.conv.vhlab.importWang2026Experiment

    properties
        TempFolder
    end

    methods (TestMethodSetup)
        function makeTempFolder(testCase)
            testCase.TempFolder = tempname;
            mkdir(testCase.TempFolder);
            testCase.addTeardown(@() rmdir(testCase.TempFolder, 's'));
        end
    end

    methods (Static)
        function d = fixtureDirectory(rootDir, experimentDate)
            % FIXTUREDIRECTORY - an experiment directory with every file the validation checks
            [~, cellT] = ndi.setup.conv.vhlab.wang2026ExperimentTable();
            cellsHere = cellT(cellT.experimentDate == experimentDate, :);
            d = fullfile(rootDir, char(experimentDate));
            mkdir(fullfile(d, 'analysis'));
            cell_extra_001_001_2017_02_17 = 1; %#ok<NASGU>
            tmpFile = fullfile(d, 'analysis', 'tmp.mat');
            save(tmpFile, 'cell_extra_001_001_2017_02_17');
            movefile(tmpFile, fullfile(d, 'analysis', 'experiment'));
            epochs = unique([cellsHere.tuningEpoch; cellsHere.pairedEpoch]);
            files = {'reference.txt', 'stimtimes.txt', 'verticalblanking.txt', 'stims.mat', ...
                'spike2data.smr', 'vhintan_channelgrouping.txt', 'vhintan_intan2spike2time.txt', ...
                'run_170217_000000.rhd', 'intan_st_extra_1_001.txt', 'stims_alt.mat'};
            for i = 1:numel(epochs)
                mkdir(fullfile(d, char(epochs(i))));
                for j = 1:numel(files)
                    fid = fopen(fullfile(d, char(epochs(i)), files{j}), 'w');
                    fclose(fid);
                end
            end
        end
    end

    methods (Test)
        function experimentTableIsConsistent(testCase)
            [T, cellT] = ndi.setup.conv.vhlab.wang2026ExperimentTable();
            testCase.verifyEqual(height(T), 5);
            testCase.verifyEqual(numel(unique(T.subjectIdentifier)), 5);
            % Shen's blank window ends at the visual offset on 2017-02-17 and
            % 2017-06-02; on 2017-06-02 his earlier code had no 0.5 s skip and
            % counted the stimuli without light to the visual offset
            testCase.verifyEqual(T.shenBlankEnd', ["visualOffset" "light" "light" "visualOffset" "light"]);
            testCase.verifyEqual(T.shenLightOnsetSkip', [0.5 0.5 0.5 0 0.5]);
            testCase.verifyEqual(T.shenVisualOnlyEnd', ["light" "light" "light" "visualOffset" "light"]);
            testCase.verifyEqual(T.shenLightAnchor', ["visual" "projector" "projector" "visual" "projector"]);
            testCase.verifyTrue(all(~cellfun(@isempty, ...
                regexp(cellstr(T.subjectIdentifier), '^ferret_\d+\.\d+@vhlab\.org$', 'once'))));
            testCase.verifyTrue(all(datetime(T.dateOfBirth) < datetime(T.experimentDate)));
            % the 23 cells of the paper, and each day's count matches
            testCase.verifyEqual(height(cellT), 23);
            testCase.verifyEqual(cellT.cellIndex, (1:23)');
            for i = 1:height(T)
                testCase.verifyEqual(sum(cellT.experimentDate == T.experimentDate(i)), T.numCells(i));
            end
            % units matched to Shen's tables: 251, except cell 2 (252)
            testCase.verifyFalse(any(isnan(cellT.unit)));
            testCase.verifyEqual(cellT.unit(cellT.cellIndex == 2), 252);
            testCase.verifyTrue(all(cellT.unit(cellT.cellIndex ~= 2) == 251));
        end

        function interneuronTableIsConsistent(testCase)
            [T, cellT] = ndi.setup.conv.vhlab.wang2026InterneuronTable();
            testCase.verifyEqual(height(T), 4);
            testCase.verifyEqual(numel(unique(T.subjectIdentifier)), 4);
            testCase.verifyEqual(T.lightSource', ["projector" "projector" "projector" "laser"]);
            testCase.verifyTrue(all(datetime(T.dateOfBirth) < datetime(T.experimentDate)));
            % the 47 cells of Shen's isn_pca_analysis_alldata.m, 26 driven by the light
            testCase.verifyEqual(height(cellT), 47);
            testCase.verifyEqual(cellT.cellIndex, (1:47)');
            testCase.verifyEqual(sum(cellT.cellClass == "putative inhibitory"), 26);
            testCase.verifyTrue(all(startsWith(cellT.shenLabel(27:47), "exc")));
            testCase.verifyFalse(any(startsWith(cellT.shenLabel(1:26), "exc")));
            for i = 1:height(T)
                here = cellT.experimentDate == T.experimentDate(i);
                testCase.verifyEqual(sum(here), T.numCells(i));
                testCase.verifyTrue(all(cellT.epoch(here) == T.mainEpoch(i)));
            end
            % each cell is one unit, named as in the experiment file
            testCase.verifyEqual(numel(unique(cellT.cellName)), 47);
            testCase.verifyEqual(cellT.cellName(1), "cell_extra_t8_002_252_2018_12_19");
            testCase.verifyEqual(cellT.cellName(26), "cell_extra_t3_002_253_2019_02_19");
            % no day is in both parts of the study
            TX = ndi.setup.conv.vhlab.wang2026ExperimentTable();
            testCase.verifyEmpty(intersect(T.experimentDate, TX.experimentDate));
        end

        function oriSpecificityTableIsConsistent(testCase)
            [T, epochT] = ndi.setup.conv.vhlab.wang2026OriSpecificityTable();
            testCase.verifyEqual(height(T), 4);
            testCase.verifyEqual(numel(unique(T.subjectIdentifier)), 4);
            testCase.verifyTrue(all(datetime(T.dateOfBirth) < datetime(T.experimentDate)));
            % the 20 points of Fig. 2D: 16 without blockers, 4 with NBQX and APV
            testCase.verifyEqual(height(epochT), 20);
            testCase.verifyEqual(sum(epochT.condition == "control"), 16);
            testCase.verifyEqual(sum(epochT.condition == "NBQX+APV"), 4);
            testCase.verifyTrue(all(ismember(epochT.experimentDate, T.experimentDate)));
            testCase.verifyEqual(numel(unique(epochT.experimentDate + "/" + epochT.shenFolder)), 20);
            testCase.verifyEqual(epochT.epoch(epochT.shenFolder == "t00015_2"), "t00015");
            testCase.verifyTrue(all(strlength(epochT.epoch) == 6));
            % no day is in another part of the study
            TX = ndi.setup.conv.vhlab.wang2026ExperimentTable();
            TI = ndi.setup.conv.vhlab.wang2026InterneuronTable();
            testCase.verifyEmpty(intersect(T.experimentDate, [TX.experimentDate; TI.experimentDate]));
        end

        function orientationSpecificityFollowsShen(testCase)
            % 4 orientations x intensities 20, 50, 100 x range 15 (and 30) x width 1, 4 trials each,
            % and a blank of 4 trials at 1 spike/s; ori 0 at the two highest intensities gives 5
            [o, c, r] = ndgrid([0 45 90 135], [20 50 100], [15 30]);
            x = [o(:) c(:) r(:) ones(numel(o), 1); 0 0 0 0];
            rates = ones(size(x, 1), 4);
            rates(x(:, 1) == 0 & x(:, 2) >= 50 & x(:, 3) == 15, :) = 5;
            tc = struct('independent_variable_value', x, 'individual_responses_real', rates');
            % plain means: only orientation 0 responds above the blank
            [si, d] = ndi.setup.conv.vhlab.wang2026OrientationSpecificity(tc, 'Averaging', "trials");
            testCase.verifyEqual(si, 1, 'AbsTol', 1e-12);
            testCase.verifyEqual(d.intensities', [50 100]);
            testCase.verifyEqual(d.range, 15);
            % Shen's averaging divides by 3 intensities x 4 blank trials: circular variance 0.2
            si = ndi.setup.conv.vhlab.wang2026OrientationSpecificity(tc);
            testCase.verifyEqual(si, 0.8, 'AbsTol', 1e-12);
        end

        function validDirectoryPasses(testCase)
            d = ndi.unittest.setup.conv.vhlab.Wang2026ImportTest.fixtureDirectory(testCase.TempFolder, "2017-02-17");
            [S, report] = ndi.setup.conv.vhlab.importWang2026Experiment(d, 'ValidateOnly', true);
            testCase.verifyEmpty(S);
            testCase.verifyEmpty(report.validation);
            testCase.verifyEqual(strtrim(fileread(fullfile(d, 'subject.txt'))), 'ferret_307.1343@vhlab.org');
        end

        function missingFilesAreErrors(testCase)
            d = ndi.unittest.setup.conv.vhlab.Wang2026ImportTest.fixtureDirectory(testCase.TempFolder, "2017-02-17");
            delete(fullfile(d, 't00006', 'stims.mat'));
            delete(fullfile(d, 't00006', '*.rhd'));
            delete(fullfile(d, 't00013', 'intan_st_*.txt'));
            delete(fullfile(d, 'analysis', 'experiment'));
            [~, report] = ndi.setup.conv.vhlab.importWang2026Experiment(d, 'ValidateOnly', true);
            v = report.validation;
            testCase.verifyTrue(any(v.level == "error" & v.location == "t00006/stims.mat"));
            testCase.verifyTrue(any(v.level == "error" & v.location == "t00006" & contains(v.message, ".rhd")));
            testCase.verifyTrue(any(v.level == "warning" & v.location == "t00013"));
            testCase.verifyTrue(any(v.level == "error" & v.location == "analysis/experiment"));
            % an import that is not ValidateOnly stops before making a session
            testCase.verifyError(@() ndi.setup.conv.vhlab.importWang2026Experiment(d), ...
                'ndi:setup:conv:vhlab:importWang2026Experiment:InvalidDirectory');
        end

        function experimentFileWithoutCellsIsAnError(testCase)
            d = ndi.unittest.setup.conv.vhlab.Wang2026ImportTest.fixtureDirectory(testCase.TempFolder, "2017-02-17");
            other = 1; %#ok<NASGU>
            tmpFile = fullfile(d, 'analysis', 'tmp.mat');
            save(tmpFile, 'other');
            movefile(tmpFile, fullfile(d, 'analysis', 'experiment'), 'f');
            [~, report] = ndi.setup.conv.vhlab.importWang2026Experiment(d, 'ValidateOnly', true);
            testCase.verifyTrue(any(report.validation.message == "Holds no cell* variables."));
        end

        function missingEpochIsAnError(testCase)
            d = ndi.unittest.setup.conv.vhlab.Wang2026ImportTest.fixtureDirectory(testCase.TempFolder, "2017-02-17");
            rmdir(fullfile(d, 't00013'), 's');
            [~, report] = ndi.setup.conv.vhlab.importWang2026Experiment(d, 'ValidateOnly', true);
            testCase.verifyTrue(any(report.validation.location == "t00013" & ...
                report.validation.message == "Epoch directory is missing."));
        end

        function mismatchedSubjectFileIsAnError(testCase)
            d = ndi.unittest.setup.conv.vhlab.Wang2026ImportTest.fixtureDirectory(testCase.TempFolder, "2017-02-17");
            % the first run writes subject.txt; a different identifier then disagrees with it
            ndi.setup.conv.vhlab.importWang2026Experiment(d, 'ValidateOnly', true);
            testCase.verifyError(@() ndi.setup.conv.vhlab.importWang2026Experiment(d, ...
                'ValidateOnly', true, 'SubjectIdentifier', "ferret_000.0000@vhlab.org"), ...
                'ndi:setup:conv:vhlab:importWang2026Experiment:SubjectFileMismatch');
        end

        function probeReferenceMismatchIsAnError(testCase)
            d = ndi.unittest.setup.conv.vhlab.Wang2026ImportTest.fixtureDirectory(testCase.TempFolder, "2017-02-17");
            % an epoch outside the study, as 2018-12-19/t00011: 'extra' in reference.txt, 'extra1' in the grouping
            e = fullfile(d, 't00099');
            mkdir(e);
            writelines(["name" + char(9) + "ref" + char(9) + "type"; "extra" + char(9) + "3" + char(9) + "singleEC"], ...
                fullfile(e, 'reference.txt'));
            writelines(["name" + char(9) + "ref" + char(9) + "channel_list"; "extra1" + char(9) + "3" + char(9) + "[1 2 3 4]"], ...
                fullfile(e, 'vhintan_channelgrouping.txt'));
            [~, report] = ndi.setup.conv.vhlab.importWang2026Experiment(d, 'ValidateOnly', true);
            hit = report.validation.location == "t00099/reference.txt";
            testCase.verifyEqual(sum(hit), 1);
            testCase.verifyEqual(report.validation.level(hit), "error");
            testCase.verifyTrue(contains(report.validation.message(hit), "extra1 ref 3 (0 entries)"));
        end

        function unknownExperimentIsAnError(testCase)
            d = fullfile(testCase.TempFolder, '2001-01-01');
            mkdir(d);
            testCase.verifyError(@() ndi.setup.conv.vhlab.importWang2026Experiment(d, 'ValidateOnly', true), ...
                'ndi:setup:conv:vhlab:importWang2026Experiment:UnknownExperiment');
            testCase.verifyError(@() ndi.setup.conv.vhlab.importWang2026Study(testCase.TempFolder, ...
                'Experiments', "2001-01-01"), ...
                'ndi:setup:conv:vhlab:importWang2026Study:UnknownExperiment');
        end

        function studyValidationReportsEachExperiment(testCase)
            ndi.unittest.setup.conv.vhlab.Wang2026ImportTest.fixtureDirectory(testCase.TempFolder, "2017-02-17");
            d = ndi.unittest.setup.conv.vhlab.Wang2026ImportTest.fixtureDirectory(testCase.TempFolder, "2017-05-19");
            delete(fullfile(d, 't00008', 'stimtimes.txt'));
            results = ndi.setup.conv.vhlab.importWang2026Study(testCase.TempFolder, ...
                'Experiments', ["2017-02-17"; "2017-05-19"; "2017-06-08"], 'ValidateOnly', true);
            testCase.verifyEqual(results.status, ["valid"; "invalid"; "missing"]);
            testCase.verifyEqual(results.errors, [0; 1; 0]);
            testCase.verifyTrue(contains(results.message(2), "t00008/stimtimes.txt"));
        end
        function shenWindowsMatchHisCode(testCase)
            % stimulus 1 (counted after the light), stimulus 80 (not), blank 90;
            % 2 s visual stimuli, 1 s light
            onset = [10; 20; 30];
            offset = onset + 2;
            light = [1; 1; 1];
            stimid = [1; 80; 90];
            w = ndi.setup.conv.vhlab.wang2026ResponseWindows(onset, offset, light, stimid);
            % Shen's saved tables: onset + 0.5 to onset + light, the blank too
            testCase.verifyEqual(w, [10.5 11; 20.5 21; 30.5 31]);
            % the archived CrossSuppressionTable.m: the blank to its visual offset
            w = ndi.setup.conv.vhlab.wang2026ResponseWindows(onset, offset, light, stimid, ...
                'BlankEnd', "visualOffset");
            testCase.verifyEqual(w, [10.5 11; 20.5 21; 30.5 32]);
            % Shen's earlier code (2017-06-02): from the onset, the stimuli
            % without light and the blank to the visual offset
            w = ndi.setup.conv.vhlab.wang2026ResponseWindows(onset, offset, light, stimid, ...
                'BlankEnd', "visualOffset", 'LightOnsetSkip', 0, 'VisualOnlyStimuli', 80);
            testCase.verifyEqual(w, [10 11; 20 22; 30 32]);
            w = ndi.setup.conv.vhlab.wang2026ResponseWindows(onset, offset, light, stimid, ...
                'Window', "afterLight");
            % CrossSuppressionTable_after1s: stimuli 1-72 and the blank after the light
            testCase.verifyEqual(w, [11 12; 20 21; 31 32]);
            w = ndi.setup.conv.vhlab.wang2026ResponseWindows(onset, offset, light, stimid, ...
                'Window', "afterLight", 'BlankStimid', 80);
            testCase.verifyEqual(w(2, :), [21 22]);
            % Shen's saved tables of 2017-05-19 on: from the light onset
            w = ndi.setup.conv.vhlab.wang2026ResponseWindows(onset, offset, light, stimid, ...
                'LightOnset', onset - 0.25);
            testCase.verifyEqual(w, [10.25 10.75; 20.25 20.75; 30.25 30.75], 'AbsTol', 1e-12);
            testCase.verifyError(@() ndi.setup.conv.vhlab.wang2026ResponseWindows(onset, offset, light, stimid, ...
                'LightOnset', [1; 2]), 'ndi:setup:conv:vhlab:wang2026ResponseWindows:SizeMismatch');
            testCase.verifyError(@() ndi.setup.conv.vhlab.wang2026ResponseWindows(onset, offset, [1; 1], stimid), ...
                'ndi:setup:conv:vhlab:wang2026ResponseWindows:SizeMismatch');
        end

        function shenLightTimesFollowHisTimeCorrection(testCase)
            % projector clock 0.1 s behind and running 1e-4 fast: the first
            % light onset lands on the first trigger, the rest follow at the
            % fitted rate, offsets too
            visualOnset = [10; 20; 30; 40];
            projectorOnset = (visualOnset - 0.1) * (1 + 1e-4);
            projectorOffset = projectorOnset + 1;
            [on, off] = ndi.setup.conv.vhlab.wang2026ShenLightTimes(visualOnset, projectorOnset, projectorOffset);
            q = 1 / (1 + 1e-4);
            testCase.verifyEqual(on, visualOnset, 'AbsTol', 1e-9);
            testCase.verifyEqual(off - on, q * ones(4, 1), 'AbsTol', 1e-9);
            testCase.verifyEqual(on(1), 10);
            [on, off] = ndi.setup.conv.vhlab.wang2026ShenLightTimes(5, 4.9, 5.9);
            testCase.verifyEqual([on off], [5 6], 'AbsTol', 1e-12);
            [on, off] = ndi.setup.conv.vhlab.wang2026ShenLightTimes(zeros(0, 1), zeros(0, 1), zeros(0, 1));
            testCase.verifyEmpty(on);
            testCase.verifyEmpty(off);
            testCase.verifyError(@() ndi.setup.conv.vhlab.wang2026ShenLightTimes([1; 2], [1; 2], 1), ...
                'ndi:setup:conv:vhlab:wang2026ShenLightTimes:SizeMismatch');
        end

        function spikeRatesCountInclusiveWindows(testCase)
            rates = ndi.setup.conv.vhlab.wang2026SpikeRates([0.1; 0.2; 0.5; 1.5], [0 0.5; 1 2; 3 3]);
            testCase.verifyEqual(rates(1:2), [6; 1]);
            testCase.verifyTrue(isnan(rates(3)));
        end
        function shenStimulusValuesFollowHisSheetlet(testCase)
            V = @ndi.setup.conv.vhlab.wang2026StimulusValues;
            asRow = @(v) [v.BaseOri v.BaseContrast v.OrthoOri v.OrthoContrast v.PreferredC v.OrthoC v.OriRange];
            mask = struct('imageFile', 'Center_90_PreferredC_0_OrthoC_10_OriRange_15_.bmp', ...
                'image_Center', 90, 'image_PreferredC', 0, 'image_OrthoC', 10, 'image_OriRange', 15);
            black = struct('imageFile', 'blank.bmp');
            % a grating with a mask
            v = V(struct('angle', 180, 'contrast', 0.5), mask, 90, false);
            testCase.verifyEqual(asRow(v), [180 0.5 NaN NaN 0 10 15]);
            % a mask with a grey screen
            v = V(struct('angle', 90, 'contrast', 0), mask, 90, false);
            testCase.verifyEqual(asRow(v), [NaN NaN NaN NaN 0 10 15]);
            % a plaid: the second grating is ps_add
            plaid = struct('angle', 90, 'contrast', 0.5, 'ps_add', struct('angle', 180, 'contrast', 0.25));
            testCase.verifyEqual(asRow(V(plaid, black, 90, false)), [90 0.5 180 0.25 0 0 0]);
            % a single grating at the base and at the orthogonal orientation
            testCase.verifyEqual(asRow(V(struct('angle', 90, 'contrast', 0.5), black, 90, false)), [90 0.5 180 0 0 0 0]);
            testCase.verifyEqual(asRow(V(struct('angle', 180, 'contrast', 0.5), black, 90, false)), [90 0 180 0.5 0 0 0]);
            % the blank
            testCase.verifyEqual(asRow(V(struct('angle', 90, 'contrast', 0), black, 90, true)), zeros(1, 7));
        end

        function normalizationInputsFollowTable31(testCase)
            % Shen's table columns: BaseOri BaseContrast OrthoOri OrthoContrast PreferredC OrthoC OriRange
            M = [0 0 0 0 0 0 0; ...                  % 1 the blank
                90 0.16 NaN NaN 0 10 15; ...         % 2 grating + orthogonal light, range 15: not used
                90 0.16 NaN NaN 0 10 30; ...         % 3 grating + orthogonal light
                90 0.16 180 0.32 0 0 0; ...          % 4 plaid
                90 0.16 180 0 0 0 0; ...             % 5 preferred grating alone
                90 0 180 0.32 0 0 0; ...             % 6 orthogonal grating alone
                NaN NaN NaN NaN 32 10 30; ...        % 7 light only
                180 0.5 NaN NaN 32 0 30; ...         % 8 orthogonal grating + preferred light
                45 0.5 NaN NaN 0 0 30];              % 9 a grating at another orientation
            n = size(M, 1);
            T = table(M(:,1) == 0 & M(:,2) == 0 & M(:,3) == 0, M(:,1), M(:,2), M(:,3), M(:,4), M(:,5), M(:,6), M(:,7), ...
                'VariableNames', {'isBlank', 'baseOri', 'baseContrast', 'orthoOri', 'orthoContrast', ...
                'preferredC', 'orthoC', 'oriRange'});
            T.isBlank(2:n) = false;
            [inputs, pref] = ndi.setup.conv.vhlab.wang2026NormalizationInputs(T);
            testCase.verifyEqual(pref, 90);
            expected = [0 0 0 0; NaN NaN NaN NaN; 0.16 0 0 10; 0.16 0.32 0 0; 0.16 0 0 0; ...
                0 0.32 0 0; 0 0 32 10; 0 0.5 32 0; NaN NaN NaN NaN];
            testCase.verifyEqual(inputs, expected, 'AbsTol', 1e-12);
            % with the other orientation range, row 2 is used and row 3 is not
            inputs = ndi.setup.conv.vhlab.wang2026NormalizationInputs(T, 'OptoOriRange', 15);
            testCase.verifyEqual(inputs(2, :), [0.16 0 0 10]);
            testCase.verifyTrue(all(isnan(inputs(3, :))));
            % no plaids: not a cross-orientation run
            [inputs, pref] = ndi.setup.conv.vhlab.wang2026NormalizationInputs(T([1 2 3 7], :));
            testCase.verifyTrue(isnan(pref));
            testCase.verifyTrue(all(isnan(inputs(:))));
        end

        function windowParametersDocumentExists(testCase)
            d = ndi.document('stimulus_response_scalar_parameters_window', ...
                'stimulus_response_scalar_parameters_window', struct('window_function', ...
                'ndi.setup.conv.vhlab.wang2026Responses', 'window_options', struct('Window', 'light'), ...
                'response_measure', 'spike rate', 'response_units', 'spikes/s', 'description', ''));
            testCase.verifyTrue(d.doc_isa('stimulus_response_scalar_parameters'));
            testCase.verifyEqual(d.document_properties.stimulus_response_scalar_parameters_window.window_options.Window, 'light');
        end

        function nestedStimulusObjectsBecomeParameters(testCase)
            % a plaid's ps_add is an object; NDI stores its parameters instead
            p = struct('angle', 90, 'ps_add', containers.Map({'angle'}, {180}), 'name', "x", ...
                'inner', struct('t', datetime(2017, 5, 19)));
            q = ndi.daq.metadatareader.NewStimStims.nestedStimulusParameters(p);
            testCase.verifyTrue(isstruct(q.ps_add));
            testCase.verifyEqual(q.name, "x");
            testCase.verifyTrue(isdatetime(q.inner.t));
        end
    end
end
