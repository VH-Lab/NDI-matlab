function results = importLi2008Study(parentDir, options)
% IMPORTLI2008STUDY - Import two-photon experiments of Li et al. (2008) into NDI
%
% RESULTS = IMPORTLI2008STUDY(PARENTDIR, ...)
%
% Calls ndi.setup.conv.vhlab.importLi2008Experiment for experiments of
% ndi.setup.conv.vhlab.li2008ExperimentTable, looking for the experiment
% directories (for example, '2006-11-30') in PARENTDIR. An error in one
% experiment does not stop the others.
%
% RESULTS is a table with one row per experiment and the variables:
%
%   experimentDate    : the name of the experiment directory
%   status            : "imported", "missing" (no directory), "skipped", or
%                     :    "error"
%   message           : the error message, if any
%   numSyncProblems   : the number of recordings whose frame synchronization
%                     :    file could not be written
%   maxSyncResidual   : the largest residual (s) of the frame time fits
%   numROIs           : the number of ROI elements in the session
%   maxTimeDifference : from ndi.setup.conv.vhlab.twophoton.checkStackROISync:
%                     :    the largest difference (s) between ROI times read
%                     :    through NDI and those saved by analyzetpstack
%   maxDataDifference : the same for the ROI data
%   numNotCompared    : the number of ROI/recording pairs checkStackROISync
%                     :    could not compare
%   ingestionSame     : from ndi.setup.conv.vhlab.twophoton.checkIngestion:
%                     :    1 if everything read the same after ingestion, 0
%                     :    if not, NaN if not checked
%   inDataset         : 1 if the session was added to (or was already in)
%                     :    'Dataset', 0 if adding it failed, NaN if no
%                     :    dataset was given
%
% This function takes name/value pairs that modify its behavior:
% |--------------------------|----------------------------------------------------|
% | 'Experiments' ([])       | A string array of the experiments to import (e.g., |
% |                          | ["2007-02-21" "2007-03-01"]). Default is all.      |
% | 'Skip' ([])              | A string array of experiments to leave alone, for  |
% |                          | example those that were already imported.          |
% | 'ImportROIs' (true)      | Passed to importLi2008Experiment.                  |
% | 'Overwrite' (false)      | Passed to importLi2008Experiment.                  |
% | 'ForceUpdate' (false)    | Passed to importLi2008Experiment.                  |
% | 'CheckSync' (true)       | Run checkStackROISync after each import.           |
% | 'CheckIngestion' (false) | Ingest each session and run checkIngestion on its  |
% |                          | first recording before training. This takes a long |
% |                          | time and several gigabytes per experiment.         |
% | 'Dataset' ([])           | An ndi.dataset. Each session is ingested (if it is |
% |                          | not) and then added to the dataset with            |
% |                          | ndi.dataset/add_ingested_session, after the import |
% |                          | and the checks. A session that is already in the   |
% |                          | dataset is left as it is. The dataset holds a copy |
% |                          | of the session as it is when it is added.          |
% | 'Study' ("Li2008")       | The study to import: "Li2008" or "VanHooser2012"   |
% |                          | (see ndi.setup.conv.vhlab.studyExperimentTable and |
% |                          | ndi.setup.conv.vhlab.importVanHooser2012Study).    |
% |--------------------------|----------------------------------------------------|
%
% Example:
%   results = ndi.setup.conv.vhlab.importLi2008Study('/data/2008NaturePaper', ...
%       'Skip', ["2006-11-30" "2007-02-01"]);
%
% See also: ndi.setup.conv.vhlab.importLi2008Experiment

    arguments
        parentDir (1,:) char {mustBeFolder}
        options.Experiments (1,:) string = string.empty(1,0)
        options.Skip (1,:) string = string.empty(1,0)
        options.ImportROIs (1,1) logical = true
        options.Overwrite (1,1) logical = false
        options.ForceUpdate (1,1) logical = false
        options.CheckSync (1,1) logical = true
        options.CheckIngestion (1,1) logical = false
        options.Dataset = []
        options.Study (1,1) string {mustBeMember(options.Study, ["Li2008" "VanHooser2012"])} = "Li2008"
    end

    if ~isempty(options.Dataset) && ~isa(options.Dataset, 'ndi.dataset')
        error('ndi:setup:conv:vhlab:importLi2008Study:NotADataset', ...
            '''Dataset'' must be an ndi.dataset object.');
    end

    [T, epochT] = ndi.setup.conv.vhlab.studyExperimentTable(options.Study, parentDir, options.Experiments);

    n = height(T);
    experimentDate = T.experimentDate;
    status = strings(n, 1);
    message = strings(n, 1);
    numSyncProblems = NaN(n, 1);
    maxSyncResidual = NaN(n, 1);
    numROIs = NaN(n, 1);
    maxTimeDifference = NaN(n, 1);
    maxDataDifference = NaN(n, 1);
    numNotCompared = NaN(n, 1);
    ingestionSame = NaN(n, 1);
    inDataset = NaN(n, 1);

    for i = 1:n
        expName = char(experimentDate(i));
        dirname = fullfile(parentDir, expName);
        if ismember(experimentDate(i), options.Skip)
            status(i) = "skipped";
            continue;
        end
        if ~isfolder(dirname)
            status(i) = "missing";
            continue;
        end
        fprintf('\n===== %s =====\n', expName);
        barsBefore = ndi.setup.conv.vhlab.openProgressBars();
        try
            [S, report] = ndi.setup.conv.vhlab.importLi2008Experiment(dirname, ...
                'ImportROIs', options.ImportROIs, 'Overwrite', options.Overwrite, ...
                'ForceUpdate', options.ForceUpdate, 'Study', options.Study);
            status(i) = "imported";

            sync = report.sync;
            good = ismember(sync.status, ["written" "exists"]);
            % a test directory with no images has nothing to synchronize
            numSyncProblems(i) = sum(~good & sync.status ~= "no acquisition directory");
            maxSyncResidual(i) = max([sync.maxResidual(good); NaN], [], 'omitnan');
            numROIs(i) = numel(S.getelements('element.type', 'roi'));

            if options.CheckSync && options.ImportROIs
                stackFile = fullfile(dirname, 'analysis', 'scratch', char(T.stackName(i) + ".stack"));
                c = ndi.setup.conv.vhlab.twophoton.checkStackROISync(S, stackFile, 'Verbose', false);
                ok = c.message == "";
                numNotCompared(i) = sum(~ok);
                maxTimeDifference(i) = max([c.maxTimeDifference(ok); NaN], [], 'omitnan');
                maxDataDifference(i) = max([c.maxDataDifference(ok); NaN], [], 'omitnan');
            end

            if options.CheckIngestion
                pre = epochT(epochT.experimentDate == experimentDate(i) & ...
                    ismember(epochT.epochType, ["preDir" "dir"]), :);
                r = ndi.setup.conv.vhlab.twophoton.checkIngestion(S, char(pre.epochid(1)));
                ingestionSame(i) = double(all(r.same) && all(r.message == ""));
            end

            if ~isempty(options.Dataset)
                inDataset(i) = 0;
                [~, idList] = options.Dataset.session_list();
                if any(strcmp(S.id(), idList))
                    inDataset(i) = 1;
                else
                    if ~S.isIngested()
                        disp('Ingesting the session (this can take a long time)...');
                        [b, errmsg] = S.ingest();
                        if ~b
                            error('Ingestion failed: %s', errmsg);
                        end
                    end
                    options.Dataset.add_ingested_session(S);
                    inDataset(i) = 1;
                end
            end
        catch ME
            if status(i) == "imported"
                message(i) = "imported, but a later step failed: " + string(ME.message);
            else
                status(i) = "error";
                message(i) = string(ME.message);
            end
            warning('ndi:setup:conv:vhlab:importLi2008Study:ExperimentFailed', ...
                'Experiment %s: %s', expName, ME.message);
        end
        clear S;
        % close the progress bars that the steps above made, and no others
        ndi.setup.conv.vhlab.closeProgressBars(barsBefore);
    end

    results = table(experimentDate, status, message, numSyncProblems, maxSyncResidual, numROIs, ...
        maxTimeDifference, maxDataDifference, numNotCompared, ingestionSame, inDataset);
    fprintf('\n');
    disp(results);
end
