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
            testCase.verifyTrue(all(~cellfun(@isempty, ...
                regexp(cellstr(T.subjectIdentifier), '^ferret_\d+\.\d+@vhlab\.org$', 'once'))));
            testCase.verifyTrue(all(datetime(T.dateOfBirth) < datetime(T.experimentDate)));
            % the 23 cells of the paper, and each day's count matches
            testCase.verifyEqual(height(cellT), 23);
            testCase.verifyEqual(cellT.cellIndex, (1:23)');
            for i = 1:height(T)
                testCase.verifyEqual(sum(cellT.experimentDate == T.experimentDate(i)), T.numCells(i));
            end
            % confirmed units (matched to Shen's tables): 251, except cell 2 (252)
            testCase.verifyFalse(any(isnan(cellT.unit)));
            testCase.verifyEqual(cellT.unit(cellT.cellIndex == 2), 252);
            testCase.verifyTrue(all(cellT.unit(cellT.cellIndex ~= 2) == 251));
            % cells 16 and 17 come from the current cluster files, the rest from analysis/experiment
            testCase.verifyEqual(cellT.cellIndex(cellT.unitSource == "vhintan"), [16; 17]);
            testCase.verifyEqual(cellT.neuronName([1 2 16]), ["extra_251"; "extra_252"; "extra_vhintan_251"]);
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
            testCase.verifyError(@() ndi.setup.conv.vhlab.wang2026ResponseWindows(onset, offset, [1; 1], stimid), ...
                'ndi:setup:conv:vhlab:wang2026ResponseWindows:SizeMismatch');
        end

        function vhintanClusterFilesAreReadAsVhintanLoadcell(testCase)
            d = testCase.TempFolder;
            [t, q, status] = ndi.setup.conv.vhlab.readVhintanClusterFile(d, "extra", 6, 1);
            testCase.verifyEqual([status q], ["no file" ""]);
            testCase.verifyEmpty(t);
            fid = fopen(fullfile(d, 'intan_st_extra_6_001.txt'), 'w');
            fprintf(fid, '%.5f\n', [2.5 0.25 1.00005]);
            fclose(fid);
            % no cluster info: 'Not usable', as in vhintan_loadcell
            [t, q, status] = ndi.setup.conv.vhlab.readVhintanClusterFile(d, "extra", 6, 1);
            testCase.verifyEqual([status q], ["not usable" "Not usable"]);
            testCase.verifyEmpty(t);
            clusterinfo = struct('qualitylabel', 'Good'); %#ok<NASGU>
            save(fullfile(d, 'intan_ci_extra_6_001.mat'), 'clusterinfo');
            [t, q, status] = ndi.setup.conv.vhlab.readVhintanClusterFile(d, "extra", 6, 1);
            testCase.verifyEqual([status q], ["read" "Good"]);
            testCase.verifyEqual(t, [0.25; 1.00005; 2.5], 'AbsTol', 1e-9);
            % another cluster or site has no files
            [~, ~, status] = ndi.setup.conv.vhlab.readVhintanClusterFile(d, "extra", 6, 2);
            testCase.verifyEqual(status, "no file");
        end

        function vhintanClusterNeedsTheProbe(testCase)
            S = ndi.session.dir('wang2026test', testCase.TempFolder);
            testCase.verifyError(@() ndi.setup.conv.vhlab.importVhintanCluster(S, "extra", 6, 1), ...
                'ndi:setup:conv:vhlab:importVhintanCluster:NoProbe');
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
