function [T, epochT] = li2008ExperimentTable()
% LI2008EXPERIMENTTABLE - The two-photon experiments of Li, Van Hooser, Mazurek, White and Fitzpatrick (2008)
%
% [T, EPOCHT] = LI2008EXPERIMENTTABLE()
%
% Returns the two-photon experiments of
%
%   Li Y, Van Hooser SD, Mazurek M, White LE, Fitzpatrick D (2008) Experience
%   with moving visual stimuli drives the early development of cortical
%   direction selectivity. Nature 456:952-956.
%
% in which visually naive ferrets were imaged before and after several hours
% of training with a drifting grating that moved back and forth along one axis
% ("motion" training) or with a grating that was flashed and did not move
% ("flash" training). The flash training experiments were repeated in 2010
% because the original data were lost. The table also has the visually
% experienced ferrets that were imaged without training (trainingType "none").
%
% T is a table with one row per experiment and the variables:
%
%   experimentDate    : the name of the experiment directory (YYYY-MM-DD)
%   subjectIdentifier : the subject identifier (e.g., 'f592@fitzpatricklab.org')
%   ageDays           : the postnatal age of the animal on experimentDate
%   dateOfBirth       : experimentDate minus ageDays (YYYY-MM-DD)
%   eyesOpen          : the 'Eyes open' value recorded with the experiment:
%                     :   -1 means the eyes were closed and were opened by the
%                     :      experimenters on the day of the experiment;
%                     :    a positive number is the number of days since the
%                     :      eyes opened naturally
%   trainingType      : "motion", "flash", or "none" (experienced animals)
%   trainingDirection : the two directions of motion of the training grating
%                     :    in compass degrees on the monitor (e.g. "90 270");
%                     :    "" for flash. Subtract headRoll for the directions
%                     :    relative to the animal.
%   stackName         : the name of the analyzetpstack file in
%                     :    'analysis/scratch' (without the extension .stack)
%   hemisphere        : the hemisphere that was imaged ("left" or "right")
%   headRoll          : the roll of the head during imaging, in degrees,
%                     :    positive for clockwise from the animal's point of
%                     :    view (see below)
%
% Two ferret numbers were recorded twice in the original records with
% different ages (f592 on 2006-11-30 and 2007-02-21; f606 on 2007-03-01 and
% 2007-03-07). These cannot be the same animals, so the animal of the earlier
% experiment keeps the number and the animal of the later experiment has the
% number incremented by one (f593, f607).
%
% The ferret number of the animal of 2007-05-29 was not recorded. It was
% between f625 (2007-05-01) and f636 (2007-06-05), and it is given the
% invented identifier 'f635approx'.
%
% Head roll: the head of the ferret was rolled so that the imaged visual
% cortex was horizontal: 45 degrees clockwise from the animal's point of view
% for the left hemisphere, and the mirror image for the right hemisphere.
% Stimulus angles and the tuning of the cells are stored in monitor (compass)
% coordinates, as in the original analysis, which applied the roll only when
% plotting ('mod(x-45,360)' in plototdirstack). The angle relative to the
% animal is the angle on the monitor minus headRoll: a grating moving at 45
% degrees on the monitor moved "up" for a ferret imaged on the left.
% The left hemisphere was always tried first. It is recorded in the experiment
% logs of 2007-05-29 and 2007-06-05 and is assumed for the others, except
% 2010-03-04, whose stack is named 'RightHem'.
%
% The age and days of eye opening are those of the original analysis. For
% 2007-06-05 the experiment log is less certain ("53-55" days old, eyes open
% "20?" days).
%
% EPOCHT is a table with one row for each recording (test directory) that is
% part of the study, with the variables 'experimentDate', 'epochid', and
% 'epochType'. 'epochType' is a name in 'Li2008ApproachMappings.json':
%
%   preDir    : direction tuning test before training
%   postDir   : direction tuning test after training
%   prePhase  : counterphase grating (spatial phase) test before training
%   postPhase : counterphase grating (spatial phase) test after training
%   dir       : direction tuning test (no training)
%   sf        : spatial frequency tuning test (no training)
%   tf        : temporal frequency tuning test (no training)
%
% The recordings and their types are from the 'Best orientation test', 'Best
% OT recovery test', 'Best Flash OT recovery test' and 'Best phase test'
% associates of the cells in the original analysis, and from the recordings at
% the same reference location in the analyzetpstack files. For the
% experienced animals they are the direction, spatial frequency and temporal
% frequency tests of the stack; tests of orientation alone and tests with
% iontophoresis are not included.
%
% See also: ndi.setup.conv.vhlab.importLi2008Experiment

    data = { ...
        "2006-11-30", "f592", 34,  1, "motion", "90 270",  "site1", "left" ,  45; ...
        "2007-02-01", "f600", 33,  1, "motion", "135 315", "site1", "left" ,  45; ...
        "2007-02-21", "f593", 35,  2, "motion", "0 180",   "Site1", "left" ,  45; ...
        "2007-03-01", "f606", 33,  1, "motion", "90 270",  "site1", "left" ,  45; ...
        "2007-03-07", "f607", 32,  1, "motion", "45 225",  "site3", "left" ,  45; ...
        "2010-03-04", "f816", 31, -1, "flash",  "",        "RightHem", "right", -45; ...
        "2010-03-05", "f817", 32, -1, "flash",  "",        "Stack 1", "left" ,  45; ...
        "2006-08-17", "f571", 37,  7, "none",   "",        "Site1", "left" ,  45; ...
        "2006-09-11", "f576", 49, 16, "none",   "",        "Site2", "left" ,  45; ...
        "2007-05-01", "f625", 60, 30, "none",   "",        "Site 1", "left" ,  45; ...
        "2007-06-05", "f636", 57, 22, "none",   "",        "site1", "left" ,  45; ... % number from the experiment log
        "2007-05-29", "f635approx", 54, 19, "none", "",    "site1", "left" ,  45; ... % number not recorded; see help
        };

    T = cell2table(data, 'VariableNames', {'experimentDate', 'subjectIdentifier', ...
        'ageDays', 'eyesOpen', 'trainingType', 'trainingDirection', 'stackName', ...
        'hemisphere', 'headRoll'});
    T.subjectIdentifier = T.subjectIdentifier + "@fitzpatricklab.org";
    T.dateOfBirth = string(datetime(T.experimentDate, 'InputFormat', 'yyyy-MM-dd') - days(T.ageDays), 'yyyy-MM-dd');
    T = T(:, {'experimentDate', 'subjectIdentifier', 'ageDays', 'dateOfBirth', 'eyesOpen', ...
        'trainingType', 'trainingDirection', 'stackName', 'hemisphere', 'headRoll'});

    epochs = { ...
        "2006-11-30", "preDir",    ["t00003" "t00004"]; ...
        "2006-11-30", "postDir",   ["t00007" "t00008" "t00009"]; ... % t00009 repeats t00008
        "2007-02-01", "preDir",    ["t00001" "t00002" "t00003"]; ...
        "2007-02-01", "postDir",   ["t00011" "t00013" "t00014"]; ...
        "2007-02-21", "preDir",    ["t00001" "t00002" "t00003" "t00004" "t00005"]; ... % t00005 has no after test
        "2007-02-21", "postDir",   ["t00006" "t00007" "t00008" "t00009"]; ...
        "2007-03-01", "preDir",    ["t00002" "t00003" "t00004" "t00005"]; ...
        "2007-03-01", "postDir",   ["t00007" "t00008" "t00009" "t00010"]; ...
        "2007-03-07", "preDir",    ["t00001" "t00011"]; ...
        "2007-03-07", "postDir",   ["t00010" "t00021"]; ...
        "2010-03-04", "preDir",    "t00004"; ...
        "2010-03-04", "postDir",   ["t00009" "t00010"]; ... % t00010 repeats t00009 at full contrast
        "2010-03-04", "prePhase",  "t00005"; ...
        "2010-03-04", "postPhase", "t00007"; ...
        "2010-03-05", "preDir",    "t00001"; ...
        "2010-03-05", "postDir",   "t00002"; ...
        "2006-08-17", "dir",       "t0000" + string(1:9); ...
        "2006-09-11", "dir",       "t000" + string(compose("%02d", 9:17)); ... % stack Site2
        "2007-05-01", "dir",       ["t00002" "t00003" "t00004"]; ... % t00002: first 6 repeats analyzed
        "2007-05-29", "dir",       ["t00001" "t00002" "t00003"]; ...
        "2007-05-29", "sf",        ["t00005" "t00008" "t00010"]; ... % t00008, t00010 at 2 angles
        "2007-06-05", "dir",       ["t00001" "t00003" "t00005"]; ...
        "2007-06-05", "sf",        ["t00002" "t00004" "t00006"]; ... % at 2 angles
        };

    experimentDate = strings(0,1); epochid = strings(0,1); epochType = strings(0,1);
    for i = 1:size(epochs, 1)
        n = numel(epochs{i,3});
        experimentDate = [experimentDate; repmat(epochs{i,1}, n, 1)]; %#ok<AGROW>
        epochType = [epochType; repmat(epochs{i,2}, n, 1)]; %#ok<AGROW>
        epochid = [epochid; epochs{i,3}(:)]; %#ok<AGROW>
    end
    epochT = table(experimentDate, epochid, epochType);
end
