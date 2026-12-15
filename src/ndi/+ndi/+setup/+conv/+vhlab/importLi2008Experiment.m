function [S, report] = importLi2008Experiment(dirname, options)
% IMPORTLI2008EXPERIMENT - Import one two-photon experiment of Li et al. (2008) into NDI
%
% [S, REPORT] = IMPORTLI2008EXPERIMENT(DIRNAME, ...)
%
% Imports the experiment directory DIRNAME (for example,
% '/data/2008NaturePaper/2006-11-30') into an NDI session. The experiment
% must be listed in ndi.setup.conv.vhlab.li2008ExperimentTable or, with
% 'Study' set to "VanHooser2012", in
% ndi.setup.conv.vhlab.vanHooser2012ExperimentTable, which reads the
% subject, the stack and the recordings from the experiment's own files.
% The steps are:
%
%   1. Write 'subject.txt' in DIRNAME if it is not already there.
%   2. Write the files that synchronize the two-photon frames with the
%      stimulus clock (ndi.setup.conv.vhlab.twophoton.writeFrameSyncFiles).
%   3. Open (or create) the session with ndi.setup.fitzpatricklab, using the
%      directory name as the session reference.
%   4. Make the subject document.
%   5. Mark each recording of the study with its purpose and, for trained
%      animals, as a test before or after training ('stimulus_approach'
%      documents; see 'Li2008ApproachMappings.json').
%   6. Add the treatments of the subject: the motion or flash training (if
%      any), the date of birth, the experiment date, and eye opening
%      (ndi.setup.conv.vhlab.li2008TreatmentTable).
%   7. Import the cells of the analyzetpstack file as ROI elements with their
%      raw fluorescence and their outline in each recording
%      (ndi.setup.conv.vhlab.twophoton.importStackROIs). For animals that
%      were not trained, only the recordings of the study are imported.
%      Frames of a cell that have no time in the saved data are left out of
%      that cell's trace, as in the original analysis. If some frames have
%      no time in any cell, the part of the recording that does is marked as
%      its valid interval (ndi.app.markgarbage).
%   8. Record that the imaging probe was in primary visual cortex (a
%      'probe_location' document; see ndi.fun.doc.probe.probeLocations4probes).
%   9. Make the 'stimulus_presentation' and 'control_stimulus_ids' documents
%      of each recording
%      (ndi.setup.conv.vhlab.twophoton.makeStimulusPresentationDocs).
%  10. Import the responses that the original analysis saved for each cell
%      and recording as 'stimulus_response_scalar' and 'stimulus_tuningcurve'
%      documents (ndi.setup.conv.vhlab.twophoton.importStackResponses).
%      Direction tuning curves are given relative to the animal (the angle
%      on the monitor minus the head roll of li2008ExperimentTable).
%  11. Import the vector analysis, double-Gaussian fit and bootstrap fits of
%      the original analysis of each cell as 'oridirtuning_calc' and
%      'orientation_direction_tuning_bootstrap' documents, with angles
%      relative to the animal
%      (ndi.setup.conv.vhlab.twophoton.importLegacyOriDirFits; needs
%      NDIcalc-vis-matlab). If this fails, a warning is given and the rest
%      of the import stands.
%
% S is the ndi.session.dir object. REPORT is a structure with the fields
% 'sync' (the table from writeFrameSyncFiles), 'stimMapping' (the table from
% writeStimTimesMappings), 'roi' (the table from importStackROIs) and
% 'stimulusPresentations' (the table from makeStimulusPresentationDocs) and
% 'responses' (the table from importStackResponses) and 'fits' (the table
% from importLegacyOriDirFits).
%
% This function takes name/value pairs that modify its behavior:
% |--------------------------|----------------------------------------------------|
% | 'BiologicalSex' ("")     | The sex of the animal ("female" or "male"). It was |
% |                          | not recorded with the experiment; if it is "", the |
% |                          | subject has no sex.                                |
% | 'ImportROIs' (true)      | Perform step 7.                                    |
% | 'MakeStimulusPresentations' (true) | Perform step 9.                          |
% | 'ImportResponses' (true) | Perform step 10 (needs steps 7 and 9).              |
% | 'ImportFits' (true)      | Perform step 11 (needs step 10).                   |
% | 'BrainArea'              | The ontology term of the imaged area, for step 8.  |
% |   ('UBERON:0002436')     | The default is primary visual cortex.              |
% | 'ImageSize' ([512 512])  | The size of the frames, for the ROI documents.     |
% | 'Overwrite' (false)      | Replace existing 'stimulus_approach' documents,    |
% |                          | sync files, and the documents of step 9.           |
% | 'ForceUpdate' (false)    | Remove and re-create the DAQ systems of the        |
% |                          | session (needed if their definitions changed).     |
% | 'Study' ("Li2008")       | The study the experiment is part of: "Li2008" or   |
% |                          | "VanHooser2012" (see                               |
% |                          | ndi.setup.conv.vhlab.studyExperimentTable).        |
% |--------------------------|----------------------------------------------------|
%
% Example:
%   S = ndi.setup.conv.vhlab.importLi2008Experiment('/data/2008NaturePaper/2006-11-30');
%
% See also: ndi.setup.conv.vhlab.importLi2008Study, ndi.setup.conv.vhlab.li2008ExperimentTable

    arguments
        dirname (1,:) char {mustBeFolder}
        options.BiologicalSex (1,1) string = ""
        options.ImportROIs (1,1) logical = true
        options.MakeStimulusPresentations (1,1) logical = true
        options.ImportResponses (1,1) logical = true
        options.ImportFits (1,1) logical = true
        options.BrainArea (1,:) char = 'UBERON:0002436' % primary visual cortex
        options.ImageSize double = [512 512]
        options.Overwrite (1,1) logical = false
        options.ForceUpdate (1,1) logical = false
        options.Study (1,1) string {mustBeMember(options.Study, ["Li2008" "VanHooser2012"])} = "Li2008"
    end

    if any(dirname(end) == '/\')
        dirname = dirname(1:end-1);
    end
    [parentDir, expName] = fileparts(dirname);
    try
        [T, epochT] = ndi.setup.conv.vhlab.studyExperimentTable(options.Study, parentDir, string(expName));
    catch ME
        if endsWith(ME.identifier, 'UnknownExperiment')
            error('ndi:setup:conv:vhlab:importLi2008Experiment:UnknownExperiment', ...
                'Experiment ''%s'' is not in the experiment table of the study %s.', expName, options.Study);
        end
        rethrow(ME);
    end
    row = T(T.experimentDate == expName, :);
    if isempty(row)
        error('ndi:setup:conv:vhlab:importLi2008Experiment:UnknownExperiment', ...
            'Experiment ''%s'' is not in the experiment table of the study %s.', expName, options.Study);
    end
    epochT = epochT(epochT.experimentDate == expName, :);
    % A table that is read from the experiment says if the reading failed.
    if ismember('readStatus', row.Properties.VariableNames) && row.readStatus ~= ""
        error('ndi:setup:conv:vhlab:importLi2008Experiment:ExperimentNotRead', ...
            'Experiment ''%s'' could not be read: %s', expName, row.readStatus);
    end
    if row.subjectIdentifier == "" || row.stackName == "" || isempty(epochT)
        error('ndi:setup:conv:vhlab:importLi2008Experiment:IncompleteExperiment', ...
            ['Experiment ''%s'' has no subject identifier, no stack, or no recordings in the ' ...
            'experiment table of the study %s.'], expName, options.Study);
    end

    stackFile = fullfile(dirname, 'analysis', 'scratch', char(row.stackName + ".stack"));
    for i = 1:height(epochT)
        if ~isfile(fullfile(dirname, char(epochT.epochid(i)), 'stimtimes.txt'))
            error('ndi:setup:conv:vhlab:importLi2008Experiment:MissingEpoch', ...
                'Test directory %s of %s has no stimtimes.txt.', epochT.epochid(i), dirname);
        end
    end
    if options.ImportROIs && ~isfile(stackFile)
        error('ndi:setup:conv:vhlab:importLi2008Experiment:MissingStack', ...
            'Stack file %s not found.', stackFile);
    end

    % --- Step 1: subject file ---

    subjectFile = fullfile(dirname, 'subject.txt');
    if isfile(subjectFile)
        existing = strtrim(fileread(subjectFile));
        if ~strcmp(existing, row.subjectIdentifier)
            error('ndi:setup:conv:vhlab:importLi2008Experiment:SubjectFileMismatch', ...
                '%s holds ''%s'' but ''%s'' was expected.', subjectFile, existing, row.subjectIdentifier);
        end
    else
        fid = fopen(subjectFile, 'w');
        if fid < 0
            error('ndi:setup:conv:vhlab:importLi2008Experiment:WriteFailed', ...
                'Could not open %s for writing.', subjectFile);
        end
        fprintf(fid, '%s\n', row.subjectIdentifier);
        fclose(fid);
    end

    % --- Step 2: frame synchronization files ---

    report.sync = ndi.setup.conv.vhlab.twophoton.writeFrameSyncFiles(dirname, 'Overwrite', options.Overwrite);
    report.roi = table();
    disp(report.sync);

    % recordings where Spike2 has more stimulus entries than the stimulus script
    report.stimMapping = ndi.setup.conv.vhlab.twophoton.writeStimTimesMappings(dirname, 'Overwrite', options.Overwrite);
    if ~isempty(report.stimMapping)
        disp(report.stimMapping);
    end

    % --- Step 3: session ---

    S = [];
    if isfolder(fullfile(dirname, '.ndi')) && ~options.ForceUpdate
        % The session exists; open it without setting up its DAQ systems and
        % synchronization rules again.
        S = ndi.session.dir(expName, dirname);
        if isempty(S.daqsystem_load('name', '(.*)'))
            S = [];
        end
    end
    if isempty(S)
        S = ndi.setup.fitzpatricklab(expName, dirname, 'forceUpdate', options.ForceUpdate);
    end
    S.getprobes(); % make sure the probes exist

    % --- Step 4: subject ---

    subjectTable = table(string(S.getpath()), string(S.id()), row.subjectIdentifier, ...
        options.BiologicalSex, "Mustela putorius furo", ...
        'VariableNames', {'sessionPath', 'sessionID', 'subjectIdentifier', 'BiologicalSex', 'species'});
    % The subject maker makes the species document again each time it runs, so
    % make the subject only if the session does not have it.
    existingSubjectDocs = S.database_search(ndi.query('', 'isa', 'subject') & ...
        ndi.query('subject.local_identifier', 'exact_string', char(row.subjectIdentifier)));
    if isempty(existingSubjectDocs)
        subM = ndi.setup.NDIMaker.subjectMaker();
        subjectInfo = subM.getSubjectInfoFromTable(subjectTable, ...
            ndi.setup.conv.vhlab.SubjectInformationCreator());
        subDocStruct = subM.makeSubjectDocuments(subjectInfo);
        subM.addSubjectsToSessions({S}, subDocStruct.documents);
    end

    % --- Step 5: before/after training approaches ---

    mappingFile = fullfile(ndi.toolboxdir, '+ndi', '+setup', '+conv', '+vhlab', 'Li2008ApproachMappings.json');
    mappings = jsondecode(fileread(mappingFile));
    mappings = mappings.approachMappings;
    epochid = {}; approachMapping = {};
    for i = 1:height(epochT)
        for j = 1:numel(mappings)
            if strcmp(mappings(j).name, epochT.epochType(i))
                epochid{end+1,1} = char(epochT.epochid(i)); %#ok<AGROW>
                approachMapping{end+1,1} = mappings(j).value; %#ok<AGROW>
            end
        end
    end
    % The stimulus document maker looks for existing documents by the mapping
    % string, but the documents hold the ontology label, so it does not find
    % them. Look for them here so that a second run does not make them again.
    keep = true(numel(epochid), 1);
    for i = 1:numel(epochid)
        [~, ontologyLabel] = ndi.ontology.lookup(approachMapping{i});
        oldDocs = S.database_search(ndi.query('epochid.epochid', 'exact_string', epochid{i}) & ...
            ndi.query('openminds.fields.name', 'exact_string', char(ontologyLabel)));
        if ~isempty(oldDocs)
            if options.Overwrite
                S.database_rm(oldDocs);
            else
                keep(i) = false;
            end
        end
    end
    approachT = table(epochid(keep), approachMapping(keep), 'VariableNames', {'epochid', 'approachMapping'});
    if ~isempty(approachT)
        stimMaker = ndi.setup.NDIMaker.stimulusDocMaker(S, 'vhlab');
        stimMaker.table2approachDocs(approachT, 'approachMapping', 'FilenameVariable', 'epochid');
    end

    % --- Step 6: treatments ---

    treatmentT = ndi.setup.conv.vhlab.li2008TreatmentTable(S, row);
    report.treatments = treatmentT;
    % The treatment maker does not look for documents that are already there,
    % so a second run would record every treatment twice.
    oldTreatmentDocs = S.database_search(ndi.query('', 'isa', 'treatment') | ...
        ndi.query('', 'isa', 'measurement'));
    if ~isempty(oldTreatmentDocs) && options.Overwrite
        S.database_rm(oldTreatmentDocs);
        oldTreatmentDocs = {};
    end
    if isempty(oldTreatmentDocs)
        treatM = ndi.setup.NDIMaker.treatmentMaker();
        [~, treatmentReport] = treatM.addTreatmentsFromTable(S, treatmentT, 'doAdd', true);
        if ~all(treatmentReport.success)
            failed = find(~treatmentReport.success);
            error('ndi:setup:conv:vhlab:importLi2008Experiment:TreatmentsNotAdded', ...
                'Treatment ''%s'' could not be added: %s', ...
                char(treatmentT.treatment(failed(1))), treatmentReport.errors{failed(1)});
        end
    end

    % --- Step 7: cells ---

    if options.ImportROIs
        roiEpochs = {};
        if row.trainingType == "none"
            roiEpochs = cellstr(epochT.epochid)';
        end
        [~, report.roi] = ndi.setup.conv.vhlab.twophoton.importStackROIs(S, stackFile, ...
            'ImageSize', options.ImageSize, 'Epochs', roiEpochs, ...
            'FillMissingFrameTimes', false, 'MarkValidIntervals', true);
    end

    % depth, offset and initial drift of each recording of the stack
    report.registration = ndi.setup.conv.vhlab.twophoton.importStackRegistration(S, stackFile, ...
        'Overwrite', options.Overwrite);

    % --- Step 8: brain area ---
    % All of the imaging in this study was in primary visual cortex.

    imagingProbes = S.getprobes('type', 'two-photon-imaging');
    needsLocation = false(1, numel(imagingProbes));
    for i = 1:numel(imagingProbes)
        needsLocation(i) = isempty(S.database_search(ndi.query('', 'isa', 'probe_location') & ...
            ndi.query('', 'depends_on', 'probe_id', imagingProbes{i}.id())));
    end
    imagingProbes = imagingProbes(needsLocation);
    if ~isempty(imagingProbes)
        ndi.fun.doc.probe.probeLocations4probes(S, imagingProbes, ...
            repmat({options.BrainArea}, 1, numel(imagingProbes)));
    end

    % --- Step 9: stimulus presentations and control stimuli ---

    report.stimulusPresentations = table();
    if options.MakeStimulusPresentations
        report.stimulusPresentations = ndi.setup.conv.vhlab.twophoton.makeStimulusPresentationDocs(S, ...
            'Overwrite', options.Overwrite);
    end

    % --- Step 10: the responses and tuning curves of the original analysis ---

    report.responses = table();
    if options.ImportResponses && options.ImportROIs && options.MakeStimulusPresentations
        report.responses = ndi.setup.conv.vhlab.twophoton.importStackResponses(S, stackFile, ...
            'HeadRoll', row.headRoll, 'Overwrite', options.Overwrite);
    end

    % --- Step 11: the orientation/direction fits and bootstraps of the original analysis ---

    report.fits = table();
    if options.ImportFits && ~isempty(report.responses)
        try
            report.fits = ndi.setup.conv.vhlab.twophoton.importLegacyOriDirFits(S, dirname, stackFile, ...
                'HeadRoll', row.headRoll, 'Overwrite', options.Overwrite);
        catch ME
            warning('ndi:setup:conv:vhlab:importLi2008Experiment:FitsNotImported', ...
                'The orientation/direction fits were not imported: %s', ME.message);
        end
    end
end
