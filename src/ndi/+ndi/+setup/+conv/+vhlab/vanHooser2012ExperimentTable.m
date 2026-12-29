function [T, epochT] = vanHooser2012ExperimentTable(parentDir, options)
% VANHOOSER2012EXPERIMENTTABLE - The two-photon experiments of Van Hooser, Li, Christensson et al. (2012)
%
% [T, EPOCHT] = VANHOOSER2012EXPERIMENTTABLE()
% [T, EPOCHT] = VANHOOSER2012EXPERIMENTTABLE(PARENTDIR, ...)
%
% Returns the two-photon experiments of
%
%   Van Hooser SD, Li Y, Christensson M, Smith GB, White LE, Fitzpatrick D
%   (2012) Initial neighborhood biases and the quality of motion
%   stimulation jointly influence the rapid emergence of direction
%   preference in visual cortex. J Neurosci 32:7258-7266.
%
% that are not already part of the dataset of Li et al. (2008) (see
% ndi.setup.conv.vhlab.li2008ExperimentTable): 7 light-reared ferrets that
% were trained with a grating that drifted in one direction, and 12
% dark-reared ferrets, of which 7 were imaged at postnatal day 31-35 and 5
% at postnatal day 40-49. Some dark-reared animals were trained with a
% grating that drifted in one direction or in two opposite directions.
%
% The light-reared comparison group of the paper is 5 animals of Li et al.
% (2008) (2006-11-30, 2007-02-01, 2007-02-21, 2007-03-01, 2007-03-07; in
% that dataset) and 6 of the 7 light-reared animals here (all but
% 2008-03-13). The unidirectional training analysis of the paper used 6 of
% the 7 (all but 2008-02-20).
%
% What is typed here and what is read from the experiments
% ---------------------------------------------------------
% Without PARENTDIR, T holds only what is typed in this file: the rearing,
% the training (which was not saved with the experiments), the hemisphere,
% and two subject identifiers. With PARENTDIR, the directory that holds the
% experiment directories, the rest is read from the experiment file of each
% experiment with ndi.setup.conv.vhlab.twophoton.readExperimentInfo: the
% ferret number, age, days of eye opening, the analyzetpstack stack that
% the cells were saved from, and the recordings that were analyzed.
%
% T is a table with one row per experiment and the variables:
%
%   experimentDate    : the name of the experiment directory (YYYY-MM-DD)
%   subjectIdentifier : for example 'f714@fitzpatricklab.org' (read, except
%                     :    for the two experiments below)
%   ageDays           : the postnatal age on experimentDate (read)
%   dateOfBirth       : experimentDate minus ageDays (YYYY-MM-DD)
%   eyesOpen          : -1 if the eyes were closed and were opened by the
%                     :    experimenters; a positive number is the number
%                     :    of days since the eyes opened; NaN if it was not
%                     :    recorded (read, except when estimated)
%   eyesOpenEstimated : true if eyesOpen was not recorded and is an
%                     :    estimate (2008-08-07: the eyes are taken to have
%                     :    opened at postnatal day 32)
%   rearing           : "light" or "dark"
%   rearingNote       : what is known about the dark rearing
%   trainingType      : "motion" or "none"
%   trainingMode      : "unidirectional", "bidirectional" or "none"
%   trainingDirection : the direction(s) of motion of the training grating
%                     :    (e.g. "320" or "135 315"); see the warning below
%   trainingHours     : the hours of training (0 if none)
%   stackName         : the analyzetpstack stack the cells were saved from,
%                     :    without the extension .stack (read)
%   hemisphere        : the hemisphere that was imaged
%   headRoll          : the roll of the head during imaging, in degrees
%                     :    (see ndi.setup.conv.vhlab.li2008ExperimentTable)
%   readStatus        : "" if the experiment was read, "not read" if
%                     :    PARENTDIR was not given, "missing" if it has no
%                     :    directory in PARENTDIR, or the error message
%
% EPOCHT is a table with one row for each recording (test directory) of the
% study, with the variables 'experimentDate', 'epochid' and 'epochType'
% ('preDir', 'postDir' or 'dir'; names in 'Li2008ApproachMappings.json').
% For trained animals the recordings named by the 'Best orientation test'
% of the cells are 'preDir' and those named by the 'Best OT recovery test'
% are 'postDir'; for animals that were not trained, the recordings named
% by the 'Best orientation test' are 'dir'. EPOCHT is empty without
% PARENTDIR.
%
% Subject identifiers: the ferret number of 2008-09-02 was not recorded. It
% was between f725 (2008-08-07) and f729 (2008-09-15), and it is given the
% invented identifier 'f728approx'. 2009-03-03 and 2009-03-04 were both
% recorded as ferret 754; the animal of 2009-03-03 keeps the number and
% that of 2009-03-04 is given the invented identifier 'f754approx'.
%
% Training directions and hours: these are from the lists typed in the
% original analysis code (ComputeMapStrengthNEWwoBS3.m in
% vhlab-publishedstudies), where one direction is given per experiment.
% They are compass degrees on the monitor, as in li2008ExperimentTable.
% They are not always one of the directions of the tuning tests: if the
% prevailing preference of the field lay between two tested directions, a
% direction in between could be used. For bidirectional training the
% second direction here is the listed direction plus 180.
%
% Hemisphere and head roll: the left hemisphere is assumed, as in
% li2008ExperimentTable.
%
% This function takes name/value pairs that modify its behavior:
% |--------------------------|----------------------------------------------------|
% | 'Experiments' ([])       | A string array of the experiments to return (and   |
% |                          | read). Default is all.                             |
% |--------------------------|----------------------------------------------------|
%
% See also: ndi.setup.conv.vhlab.importVanHooser2012Study,
%   ndi.setup.conv.vhlab.twophoton.readExperimentInfo

    arguments
        parentDir (1,:) char = ''
        options.Experiments (1,:) string = string.empty(1,0)
    end

    young = "raised in complete darkness from postnatal day 14-17 until the day of the experiment";
    old = "dark-reared; imaged at postnatal day 40-49, later than the animals of the main dark-reared group";

    %     experiment    rearing  note   mode              direction  hours  subject override  eye-opening age if not recorded
    data = { ...
        "2008-01-25", "light", "",    "unidirectional", "320",     3.5, "", NaN; ...
        "2008-02-20", "light", "",    "unidirectional", "45",      4,   "", NaN; ...
        "2008-03-06", "light", "",    "unidirectional", "60",      3,   "", NaN; ...
        "2008-03-13", "light", "",    "unidirectional", "45",      4,   "", NaN; ...
        "2008-03-26", "light", "",    "unidirectional", "135",     3,   "", NaN; ...
        "2008-06-09", "light", "",    "unidirectional", "135",     3,   "", NaN; ...
        "2008-09-02", "light", "",    "unidirectional", "180",     6,   "f728approx", NaN; ... % number not recorded
        "2008-06-17", "dark",  young, "bidirectional",  "160 340", 1,   "", NaN; ...
        "2008-06-18", "dark",  young, "bidirectional",  "135 315", 3,   "", NaN; ...
        "2008-06-19", "dark",  young, "bidirectional",  "45 225",  3,   "", NaN; ...
        "2008-09-15", "dark",  young, "unidirectional", "22.5",    4.5, "", NaN; ...
        "2009-03-02", "dark",  young, "none",           "",        0,   "", NaN; ...
        "2009-03-03", "dark",  young, "unidirectional", "120",     5,   "", NaN; ...
        "2009-03-04", "dark",  young, "bidirectional",  "45 225",  4,   "f754approx", NaN; ... % 754 recorded twice
        "2008-06-24", "dark",  old,   "none",           "",        0,   "", NaN; ...
        "2008-06-25", "dark",  old,   "bidirectional",  "0 180",   3,   "", NaN; ...
        "2008-08-07", "dark",  old,   "none",           "",        0,   "", 32 ; ... % eye opening not recorded
        "2009-03-17", "dark",  old,   "none",           "",        0,   "", NaN; ...
        "2009-03-18", "dark",  old,   "none",           "",        0,   "", NaN; ...
        };

    T = cell2table(data, 'VariableNames', {'experimentDate', 'rearing', 'rearingNote', ...
        'trainingMode', 'trainingDirection', 'trainingHours', 'subjectOverride', 'assumedEyeOpeningAge'});
    if ~isempty(options.Experiments)
        unknown = setdiff(options.Experiments, T.experimentDate);
        if ~isempty(unknown)
            error('ndi:setup:conv:vhlab:vanHooser2012ExperimentTable:UnknownExperiment', ...
                'Not in vanHooser2012ExperimentTable: %s', strjoin(unknown, ', '));
        end
        T = T(ismember(T.experimentDate, options.Experiments), :);
    end

    n = height(T);
    T.trainingType = repmat("motion", n, 1);
    T.trainingType(T.trainingMode == "none") = "none";
    T.hemisphere = repmat("left", n, 1);
    T.headRoll = repmat(45, n, 1);
    T.subjectIdentifier = T.subjectOverride;
    T.ageDays = NaN(n, 1);
    T.eyesOpen = NaN(n, 1);
    T.eyesOpenEstimated = false(n, 1);
    T.stackName = strings(n, 1);
    T.readStatus = repmat("not read", n, 1);

    experimentDate = strings(0,1); epochid = strings(0,1); epochType = strings(0,1);

    if ~isempty(parentDir)
        for i = 1:n
            dirname = fullfile(parentDir, char(T.experimentDate(i)));
            if ~isfolder(dirname)
                T.readStatus(i) = "missing";
                continue;
            end
            try
                info = ndi.setup.conv.vhlab.twophoton.readExperimentInfo(dirname);
            catch ME
                T.readStatus(i) = string(ME.message);
                continue;
            end
            T.readStatus(i) = "";
            T.ageDays(i) = info.ageDays;
            T.eyesOpen(i) = info.eyesOpen;
            if isnan(T.eyesOpen(i)) && ~isnan(T.assumedEyeOpeningAge(i))
                T.eyesOpen(i) = T.ageDays(i) - T.assumedEyeOpeningAge(i);
                T.eyesOpenEstimated(i) = true;
            end
            T.stackName(i) = info.stackName;
            if T.subjectIdentifier(i) == "" && info.ferretNumber ~= ""
                T.subjectIdentifier(i) = "f" + info.ferretNumber;
            end
            if info.darkReared ~= (T.rearing(i) == "dark")
                T.readStatus(i) = "the experiment file's 'Dark reared' does not match the rearing in vanHooser2012ExperimentTable";
            end
            if T.trainingType(i) == "none"
                types = "dir"; lists = {info.beforeEpochs};
            else
                types = ["preDir" "postDir"]; lists = {info.beforeEpochs, info.afterEpochs};
            end
            for k = 1:numel(types)
                m = numel(lists{k});
                experimentDate = [experimentDate; repmat(T.experimentDate(i), m, 1)]; %#ok<AGROW>
                epochid = [epochid; lists{k}(:)]; %#ok<AGROW>
                epochType = [epochType; repmat(types(k), m, 1)]; %#ok<AGROW>
            end
        end
    end

    hasSubject = T.subjectIdentifier ~= "";
    T.subjectIdentifier(hasSubject) = T.subjectIdentifier(hasSubject) + "@fitzpatricklab.org";
    T.dateOfBirth = strings(n, 1);
    hasAge = ~isnan(T.ageDays);
    if any(hasAge)
        T.dateOfBirth(hasAge) = string(datetime(T.experimentDate(hasAge), 'InputFormat', 'yyyy-MM-dd') - ...
            days(T.ageDays(hasAge)), 'yyyy-MM-dd');
    end
    T = T(:, {'experimentDate', 'subjectIdentifier', 'ageDays', 'dateOfBirth', 'eyesOpen', 'eyesOpenEstimated', ...
        'rearing', 'rearingNote', 'trainingType', 'trainingMode', 'trainingDirection', 'trainingHours', ...
        'stackName', 'hemisphere', 'headRoll', 'readStatus'});

    epochT = table(experimentDate, epochid, epochType);
end
