function T = li2008TreatmentTable(S, row)
% LI2008TREATMENTTABLE - Treatments and subject measurements for an experiment of Li et al. (2008)
%
% T = LI2008TREATMENTTABLE(S, ROW)
%
% Given an ndi.session.dir S and the row ROW of
% ndi.setup.conv.vhlab.li2008ExperimentTable that describes it, returns a
% table for ndi.setup.NDIMaker.treatmentMaker/addTreatmentsFromTable with the
% variables 'sessionPath', 'subjectIdentifier', 'treatmentType', 'treatment',
% 'stringValue', and 'numericValue'. The rows are:
%
%   1. The visual training (none for experienced animals that were not
%      trained). The numeric value (hours of training) is NaN because it was
%      not recorded for each experiment. For "motion" training there are two
%      more rows, one for each direction of motion of the grating. Their
%      numeric value is the direction in compass degrees relative to the
%      animal: the direction on the monitor minus the roll of the head (see
%      row 5 and ndi.setup.conv.vhlab.li2008ExperimentTable). It is an error
%      if the term is not in the EMPTY ontology.
%
%      From the methods of the paper: stimuli were shown for 5 s, followed by
%      a 10 s interstimulus interval; this continued for 20 minutes and was
%      followed by 10 minutes without stimulation, and the cycle was repeated
%      for 3-6 hours. The gratings were square waves at 100% contrast,
%      0.04-0.08 cycles/degree, 4 Hz. For motion training the grating drifted
%      in one of two opposite directions. For flash training the grating did
%      not drift; its contrast was modulated sinusoidally between the grating
%      and a gray screen, and its spatial phase was chosen at random for each
%      stimulus.
%   2. The date of birth (the experiment date minus the recorded age).
%   3. The date of the (non-survival) experiment.
%   4. Eye opening. If the eyes were closed and opened by the experimenters,
%      premature opening of the left and right eyes on the experiment date
%      (eyesOpen is -1). Otherwise, natural opening of the left and right eyes
%      on the date that is eyesOpen days before the experiment date.
%   5. The roll of the head during imaging. The numeric value is the roll in
%      degrees, positive for clockwise from the animal's point of view; the
%      string value names the imaged hemisphere and the convention (see
%      ndi.setup.conv.vhlab.li2008ExperimentTable). It is an error if the
%      term is not in the EMPTY ontology, because the imported tuning is
%      given relative to the animal and needs this value.
%
% ROW can also be a row of ndi.setup.conv.vhlab.vanHooser2012ExperimentTable.
% That table has three more variables, which change the rows as follows:
%
%   - 'trainingHours': the numeric value of the training row is the hours
%     of training, not NaN.
%   - 'trainingDirection' can hold a single direction (training with a
%     grating that drifted in one direction); there is then one direction
%     row, not two.
%   - 'rearing': if it is "dark", there is a row for the dark rearing, whose
%     string value is 'rearingNote'. It is an error if the term is not in
%     the EMPTY ontology.
%
% See also: ndi.setup.conv.vhlab.li2008ExperimentTable,
%   ndi.setup.conv.vhlab.vanHooser2012ExperimentTable, ndi.setup.conv.vhlab.treatmentTable

    arguments
        S (1,1) ndi.session.dir
        row (1,:) table
    end

    rows = cell(0, 4);
    variableNames = row.Properties.VariableNames;
    trainingHours = NaN;
    if ismember('trainingHours', variableNames)
        trainingHours = row.trainingHours;
    end
    if ismember('rearing', variableNames) && row.rearing == "dark"
        darkRearingTerm = 'EMPTY:Treatment: Dark rearing';
        if ~haveTerm(darkRearingTerm)
            error('ndi:setup:conv:vhlab:li2008TreatmentTable:NoDarkRearingTerm', ...
                ['The ontology term ''%s'' was not found, so the dark rearing of %s cannot be ' ...
                'recorded. It must be in the main or development branch of the EMPTY ontology ' ...
                '(Waltham-Data-Science/empty-ontology).'], darkRearingTerm, row.subjectIdentifier);
        end
        rearingNote = "";
        if ismember('rearingNote', variableNames)
            rearingNote = row.rearingNote;
        end
        rows(end+1,:) = {'treatment', darkRearingTerm, rearingNote, NaN};
    end
    if row.trainingType == "motion"
        rows(end+1,:) = {'treatment', 'EMPTY:Treatment: Grating direction-of-motion visual stimulation', ...
            "", trainingHours};
        % the directions of motion, relative to the animal: the direction on
        % the monitor minus the roll of the head
        directionTerm = 'EMPTY:Treatment: Visual stimulation direction of motion';
        monitorDirections = str2double(split(strtrim(row.trainingDirection)))';
        animalDirections = mod(monitorDirections - row.headRoll, 360);
        if haveTerm(directionTerm)
            for d = 1:numel(animalDirections)
                rows(end+1,:) = {'treatment', directionTerm, ...
                    "compass degrees relative to the animal (on the monitor: " + monitorDirections(d) + ")", ...
                    animalDirections(d)}; %#ok<AGROW>
            end
        else
            error('ndi:setup:conv:vhlab:li2008TreatmentTable:NoDirectionTerm', ...
                ['The ontology term ''%s'' was not found, so the training directions of %s cannot be ' ...
                'recorded. The term is EMPTY:0000551; it must be in the main or development branch of ' ...
                'the EMPTY ontology (Waltham-Data-Science/empty-ontology).'], directionTerm, row.subjectIdentifier);
        end
    elseif row.trainingType == "flash"
        rows(end+1,:) = {'treatment', 'EMPTY:Treatment: Flashed grating visual stimulation', "", NaN};
    end
    rows(end+1,:) = {'measurement', 'EMPTY:date of birth', row.dateOfBirth, NaN};
    rows(end+1,:) = {'treatment', 'EMPTY:Treatment: Non-survival experiment time', row.experimentDate, NaN};
    if row.eyesOpen == -1
        rows(end+1,:) = {'treatment', 'EMPTY:Treatment: Left eye premature eye opening', row.experimentDate, NaN};
        rows(end+1,:) = {'treatment', 'EMPTY:Treatment: Right eye premature eye opening', row.experimentDate, NaN};
    elseif row.eyesOpen > 0
        eyeOpeningDate = string(datetime(row.experimentDate, 'InputFormat', 'yyyy-MM-dd') - ...
            days(row.eyesOpen), 'yyyy-MM-dd');
        rows(end+1,:) = {'treatment', 'EMPTY:Treatment: Natural left eye opening', eyeOpeningDate, NaN};
        rows(end+1,:) = {'treatment', 'EMPTY:Treatment: Natural right eye opening', eyeOpeningDate, NaN};
    end

    headRollTerm = 'EMPTY:Treatment: Head roll for imaging';
    if haveTerm(headRollTerm)
        rows(end+1,:) = {'treatment', headRollTerm, ...
            "imaged hemisphere: " + row.hemisphere + "; degrees clockwise from the animal's point of view; " + ...
            "angle relative to the animal = angle on the monitor (compass) - head roll", row.headRoll};
    else
        error('ndi:setup:conv:vhlab:li2008TreatmentTable:NoHeadRollTerm', ...
            ['The ontology term ''%s'' was not found, so the head roll of %s cannot be recorded. ' ...
            'The tuning curves and fits of the import are given relative to the animal and cannot be ' ...
            'related to the monitor without it. The term is EMPTY:0000550; it must be in the main or ' ...
            'development branch of the EMPTY ontology (Waltham-Data-Science/empty-ontology).'], ...
            headRollTerm, row.subjectIdentifier);
    end

    T = cell2table(rows, 'VariableNames', {'treatmentType', 'treatment', 'stringValue', 'numericValue'});
    T.stringValue = string(T.stringValue);
    T.subjectIdentifier = repmat(row.subjectIdentifier, height(T), 1);
    T.sessionPath = repmat(string(S.getpath()), height(T), 1);
    T = T(:, {'sessionPath', 'subjectIdentifier', 'treatmentType', 'treatment', 'stringValue', 'numericValue'});
end

function tf = haveTerm(term)
    % HAVETERM - is the term in the installed ontologies?
    tf = false;
    try
        tf = ~isempty(ndi.ontology.lookup(term));
    catch
    end
end
