function [T, cellT] = wang2026ExperimentTable()
% WANG2026EXPERIMENTTABLE - The experiments of Wang et al. (2026) and the cells of the study
%
% [T, CELLT] = WANG2026EXPERIMENTTABLE()
%
% Returns the recording days of
%
%   Wang, Palmigiano, Miller and Van Hooser (2026), J Neurosci: the ferret V1
%   study of visual and optogenetic (ChR2) drive and cross-orientation
%   context (data of Shen Wang, Projects/ChR2_Shen on the VH Lab volume).
%
% Each day is one animal and one experiment directory (YYYY-MM-DD) with the
% usual VH Lab layout: t0000N epoch directories (Spike2 visual stimulus and
% Intan recording, spike-sorted with vhintan) and 'analysis/experiment'.
%
% T has one row per experiment and the variables:
%
%   experimentDate    : the experiment directory name (YYYY-MM-DD)
%   subjectIdentifier : the ferret's local identifier
%   dateOfBirth       : the ferret's date of birth (YYYY-MM-DD)
%   biologicalSex     : "female" (all animals of the study were female)
%   numCells          : the number of cells of the paper from this day
%   shenBlankEnd      : where Shen's saved tables end the blank's "light"
%                       window ("visualOffset" or "light"; the BlankEnd option
%                       of ndi.setup.conv.vhlab.wang2026ResponseWindows)
%   shenLightOnsetSkip: the time after the visual onset that Shen's "light"
%                       window starts (0.5 s, or 0 on 2017-06-02)
%   shenVisualOnlyEnd : where the "light" window of the stimuli without light
%                       ends ("light", or "visualOffset" on 2017-06-02; the
%                       VisualOnlyEnd option of wang2026Responses)
%   shenLightAnchor   : where Shen's "light" window starts: "visual" (the
%                       visual onset, as in the archived
%                       CrossSuppressionTable.m) or "projector" (the light
%                       onset as his time correction placed it; the
%                       LightAnchor option of wang2026Responses)
%
% CELLT has one row per cell of the paper's 23-cell data set (table_3_1 of
% VH-Lab/vhlab-ssncontext-matlab) and the variables:
%
%   cellIndex   : the cell's index in the paper's tables (1-23)
%   experimentDate : the experiment directory
%   pairedEpoch : the epoch with the paired visual/optogenetic stimuli
%   tuningEpoch : the 16-direction tuning epoch at the same site
%   ref         : the electrode site (the reference number of 'extra')
%   unit        : the sorted unit (the INDEX of cell_extra_REF_INDEX_DATE, the
%                 ndi.neuron 'extra_INDEX' at reference REF)
%
% The cell-to-run map was worked out from the per-cell files in
% Analysis/delta_vs_pref/ExportData and the stims.mat of each run (see
% wangetal2026.explore.cellRunMap in vhlab-ssncontext-matlab). A unit is confirmed when the firing
% rates of ndi.setup.conv.vhlab.wang2026Responses (Window "light") reproduce
% Shen Wang's tNNNNNtable.mat of the paired epoch, and every other unit at the
% site does not. Each run folder keeps only the table of the last cell
% analyzed there. Unit 251 matched cells 3-14 within 2-6 spikes/s and cells
% 18-23 within 1.5-10 spikes/s (r >= 0.998); every other unit at those sites
% was off by 60 spikes/s or more. Cells 1 and 2 (2017-02-17) share run t00013
% and ref 1; their responses in table_3_1.xls (vhlab-ssncontext-matlab) are
% exactly ExportData 2017-02-17_t00013 and 2017-02-17_t00013_2, which units
% 251 and 252 reproduce within 0.8 spikes/s (r 0.9999) and the other unit
% misses by 61. Shen kept cell 2's table in a copy of the run folder,
% 2017-02-17/t00013_2 (not an NDI epoch); it too equals table_3_1.xls. For
% every cell, table_3_1.xls equals the tNNNNNtable.mat of its paired epoch,
% so the paper used the "light" window. (Shen's export lists the base-only and light-only stimuli
% twice, once as contrast 0 and once as NaN, so it has 73 rows for 64 stimuli
% and the blank.) Cells 15-17 (2017-06-02): unit 251, the only unit at each
% site, reproduces Shen's tables within 0.2 spikes/s (mean 0.00-0.015, all
% 137 stimuli, the SEMs too) once that day's windows are used (see below);
% with the windows of the other days it is off by up to 33 spikes/s. The
% vhintan cluster files of these sites (intan_st_extra_6_001,
% intan_st_extra_7_001) hold the same spikes, plus spikes outside the
% stimulus interval of each epoch, which the saved cell leaves out.
%
% Subjects were matched to experiments from the VH Lab ferret inventory
% (Ferrets-2026-12-16): in each case exactly one ferret owned by Shen Wang
% (SW) was removed from the colony on the experiment date, and each of these
% animals is marked 'virus injection'. The animals were 113-149 days old.
% The inventory does not record sex; the animals are taken to be female.
%
% shenBlankEnd: Shen's blank (spontaneous) rates are spike counts divided by
% the window length, so the window he used can be read from them. On
% 2017-02-17 (5 s visual stimuli, 1.02 s light) they are whole counts in the
% window from 0.5 s to the visual offset, as in the archived
% CrossSuppressionTable.m; from 2017-05-19 on (2 s visual stimuli, 1.02 s
% light) they are whole multiples of 1/0.52 spikes/s, i.e. the window ends
% with the light, like every other stimulus. With these settings the blank
% rates of the confirmed cells match his within one spike.
%
% 2017-06-02: Shen's tables of this day (10 columns, without the trial rates)
% were made with an earlier version of CrossSuppressionTable.m, whose code
% survives as comments in the archived file: the window starts at the visual
% onset (no 0.5 s skip), and the stimuli shown with a black projector image
% (stimuli 65-88) and the blank are counted to the visual offset, the others
% to the end of the light. With these windows unit 251 of cells 15-17
% reproduces his tables for all 137 stimuli within 0.2 spikes/s.
%
% shenLightAnchor: on 2017-05-19, 2017-05-30 and 2017-06-08 every trial rate
% in Shen's tables (columns 10-14) is a whole spike count in the window from
% the light onset + 0.5 s to the light offset, with the projector times of
% stims_alt.mat as tpcorrectmti_Shen.m corrects them (the first light onset
% on the first Spike2 trigger, later times at the fitted clock rate; see
% ndi.setup.conv.vhlab.wang2026ShenLightTimes). This reproduces all 3,265
% trials of cells 3, 10, 18, 20 and 21 exactly; counting from the visual
% onset instead matches 29-83% of them. The light comes on 15 ms before to
% 15 ms after the visual onset on average in his times (sd about 10 ms).
%
% See also: ndi.setup.conv.vhlab.importWang2026Experiment, ndi.setup.conv.vhlab.importWang2026Study

    data = { ...
        '2017-02-17', "ferret_307.1343@vhlab.org", "2016-10-27", "female", 2, "visualOffset", 0.5, "light", "visual"; ...
        '2017-05-19', "ferret_313.1366@vhlab.org", "2016-12-21", "female", 6, "light", 0.5, "light", "projector"; ...
        '2017-05-30', "ferret_315.1373@vhlab.org", "2017-01-05", "female", 6, "light", 0.5, "light", "projector"; ...
        '2017-06-02', "ferret_315.1374@vhlab.org", "2017-01-04", "female", 3, "visualOffset", 0, "visualOffset", "visual"; ...
        '2017-06-08', "ferret_316.1375@vhlab.org", "2017-01-18", "female", 6, "light", 0.5, "light", "projector"; ...
        };
    T = cell2table(data, 'VariableNames', ...
        {'experimentDate', 'subjectIdentifier', 'dateOfBirth', 'biologicalSex', 'numCells', 'shenBlankEnd', ...
        'shenLightOnsetSkip', 'shenVisualOnlyEnd', 'shenLightAnchor'});
    T.experimentDate = string(T.experimentDate);
    T.subjectIdentifier = string(T.subjectIdentifier);
    T.dateOfBirth = string(T.dateOfBirth);
    T.biologicalSex = string(T.biologicalSex);
    T.shenBlankEnd = string(T.shenBlankEnd);
    T.shenVisualOnlyEnd = string(T.shenVisualOnlyEnd);
    T.shenLightAnchor = string(T.shenLightAnchor);

    cells = { ...
         1, '2017-02-17', 't00013', 't00006',  1, 251; ...
         2, '2017-02-17', 't00013', 't00006',  1, 252; ...
         3, '2017-05-19', 't00013', 't00008',  2, 251; ...
         4, '2017-05-19', 't00018', 't00014',  3, 251; ...
         5, '2017-05-19', 't00023', 't00019',  4, 251; ...
         6, '2017-05-19', 't00030', 't00025',  5, 251; ...
         7, '2017-05-19', 't00035', 't00031',  6, 251; ...
         8, '2017-05-19', 't00039', 't00036',  7, 251; ...
         9, '2017-05-30', 't00014', 't00011',  1, 251; ...
        10, '2017-05-30', 't00026', 't00021',  4, 251; ...
        11, '2017-05-30', 't00030', 't00027',  5, 251; ...
        12, '2017-05-30', 't00038', 't00034',  8, 251; ...
        13, '2017-05-30', 't00054', 't00050', 12, 251; ...
        14, '2017-05-30', 't00059', 't00055', 13, 251; ...
        15, '2017-06-02', 't00017', 't00013',  3, 251; ...
        16, '2017-06-02', 't00033', 't00029',  6, 251; ...
        17, '2017-06-02', 't00038', 't00034',  7, 251; ...
        18, '2017-06-08', 't00014', 't00007',  2, 251; ...
        19, '2017-06-08', 't00020', 't00015',  3, 251; ...
        20, '2017-06-08', 't00029', 't00024',  4, 251; ...
        21, '2017-06-08', 't00033', 't00030',  5, 251; ...
        22, '2017-06-08', 't00044', 't00038',  6, 251; ...
        23, '2017-06-08', 't00050', 't00045',  7, 251; ...
        };
    cellT = cell2table(cells, 'VariableNames', ...
        {'cellIndex', 'experimentDate', 'pairedEpoch', 'tuningEpoch', 'ref', 'unit'});
    cellT.experimentDate = string(cellT.experimentDate);
    cellT.pairedEpoch = string(cellT.pairedEpoch);
    cellT.tuningEpoch = string(cellT.tuningEpoch);
end
