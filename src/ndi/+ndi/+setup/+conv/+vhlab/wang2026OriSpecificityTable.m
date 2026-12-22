function [T, epochT] = wang2026OriSpecificityTable()
% WANG2026ORISPECIFICITYTABLE - The orientation-specificity experiments of Wang et al. (2026) and their epochs
%
% [T, EPOCHT] = ndi.setup.conv.vhlab.wang2026OriSpecificityTable()
%
% Returns the recording days of the optogenetic orientation-specificity
% experiments of
%
%   Wang, Palmigiano, Miller and Van Hooser (2026), J Neurosci (Fig. 2C-D):
%   ferret V1 expressing ChR2 in excitatory neurons, recorded while the
%   ProjectorScope 2 shone light patterns made from the orientation map
%   (masks that light the columns within OriRange degrees of Center, at
%   several intensities ('Contrast') and widths ('EllipseMask')) and the
%   screen stayed grey. The specificity of each cell's response to the
%   masks' orientation is 1 - circular variance (see
%   ndi.setup.conv.vhlab.wang2026OrientationSpecificity).
%
% Each day is one animal and one experiment directory (YYYY-MM-DD) of
% Projects/ChR2_Shen on the VH Lab volume, with the usual VH Lab layout.
%
% T has one row per experiment and the variables:
%
%   experimentDate    : the experiment directory name (YYYY-MM-DD)
%   subjectIdentifier : the ferret's local identifier
%   dateOfBirth       : the ferret's date of birth (YYYY-MM-DD)
%   biologicalSex     : "female" (all animals of the study were female)
%
% EPOCHT has one row per point of Fig. 2D (the folders of Shen Wang's
% ori_spec_analysis.m, in vhlab-ssncontext-matlab/legacy/Shen_packages) and
% the variables:
%
%   experimentDate : the experiment directory
%   shenFolder     : the folder whose results_figures/ori_spec_table_2.mat
%                    holds Shen's value (powercurvessheetlet3_process.m)
%   epoch          : the epoch with the data. A folder named tNNNNN_2 holds
%                    only results: a second analysis of tNNNNN, for another
%                    cell.
%   condition      : "control", or "NBQX+APV" (glutamate receptors blocked,
%                    so the response is the direct response to the light)
%
% Which cell Shen analyzed in each folder is not recorded beside the result;
% the importer brings in every cell of the day's experiment file.
%
% Subjects were matched to experiments from the VH Lab ferret inventory
% (Ferrets-2026-12-16), as for ndi.setup.conv.vhlab.wang2026InterneuronTable.
%
% See also: ndi.setup.conv.vhlab.wang2026OriSpecificityResponses,
%   ndi.setup.conv.vhlab.wang2026OrientationSpecificity,
%   ndi.setup.conv.vhlab.importWang2026Experiment

    data = { ...
        '2017-07-07', "ferret_317.1378@vhlab.org", "2017-02-01", "female"; ...
        '2017-07-27', "ferret_319.1382@vhlab.org", "2017-03-15", "female"; ...
        '2018-05-14', "ferret_334.1432@vhlab.org", "2017-12-20", "female"; ...
        '2018-06-11', "ferret_337.1437@vhlab.org", "2018-01-24", "female"; ...
        };
    T = cell2table(data, 'VariableNames', {'experimentDate', 'subjectIdentifier', 'dateOfBirth', 'biologicalSex'});
    T.experimentDate = string(T.experimentDate);
    T.subjectIdentifier = string(T.subjectIdentifier);
    T.dateOfBirth = string(T.dateOfBirth);
    T.biologicalSex = string(T.biologicalSex);

    % experimentDate, shenFolder, condition (in the order of ori_spec_analysis.m)
    folders = { ...
        '2017-07-07', 't00007', "control"; ...
        '2017-07-07', 't00009', "control"; ...
        '2017-07-07', 't00011', "control"; ...
        '2017-07-07', 't00013', "control"; ...
        '2017-07-07', 't00015', "control"; ...
        '2017-07-07', 't00015_2', "control"; ...
        '2017-07-07', 't00017', "control"; ...
        '2017-07-27', 't00009_2', "control"; ...
        '2017-07-27', 't00017_2', "control"; ...
        '2017-07-27', 't00007', "control"; ...
        '2017-07-27', 't00009', "control"; ...
        '2017-07-27', 't00011', "control"; ...
        '2017-07-27', 't00017', "control"; ...
        '2017-07-27', 't00019', "control"; ...
        '2018-05-14', 't00012', "control"; ...
        '2018-06-11', 't00009', "control"; ...
        '2018-05-14', 't00018', "NBQX+APV"; ...
        '2018-06-11', 't00012', "NBQX+APV"; ...
        '2018-06-11', 't00013', "NBQX+APV"; ...
        '2018-06-11', 't00015', "NBQX+APV"; ...
        };
    epochT = cell2table(folders, 'VariableNames', {'experimentDate', 'shenFolder', 'condition'});
    epochT.experimentDate = string(epochT.experimentDate);
    epochT.shenFolder = string(epochT.shenFolder);
    epochT.condition = string(epochT.condition);
    epochT.epoch = extractBefore(epochT.shenFolder + "_", 7);
    epochT = epochT(:, {'experimentDate', 'shenFolder', 'epoch', 'condition'});
end
