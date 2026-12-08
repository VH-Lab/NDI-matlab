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
%      trained). For "motion" training, the string value holds the
%      two directions of motion of the grating. The numeric value (hours of
%      training) is NaN because it was not recorded for each experiment.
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
%
% See also: ndi.setup.conv.vhlab.li2008ExperimentTable, ndi.setup.conv.vhlab.treatmentTable

    arguments
        S (1,1) ndi.session.dir
        row (1,:) table
    end

    rows = cell(0, 4);
    if row.trainingType == "motion"
        rows(end+1,:) = {'treatment', 'EMPTY:Treatment: Grating direction-of-motion visual stimulation', ...
            "directions of motion (compass degrees): " + row.trainingDirection, NaN};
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

    T = cell2table(rows, 'VariableNames', {'treatmentType', 'treatment', 'stringValue', 'numericValue'});
    T.stringValue = string(T.stringValue);
    T.subjectIdentifier = repmat(row.subjectIdentifier, height(T), 1);
    T.sessionPath = repmat(string(S.getpath()), height(T), 1);
    T = T(:, {'sessionPath', 'subjectIdentifier', 'treatmentType', 'treatment', 'stringValue', 'numericValue'});
end
