function [T, epochT] = studyExperimentTable(study, parentDir, experiments)
% STUDYEXPERIMENTTABLE - The experiment table of one of the Fitzpatrick-lab two-photon studies
%
% [T, EPOCHT] = STUDYEXPERIMENTTABLE(STUDY, PARENTDIR, EXPERIMENTS)
%
% Returns the experiment table T and the recording table EPOCHT of the
% study STUDY:
%
%   "Li2008"        : ndi.setup.conv.vhlab.li2008ExperimentTable
%   "VanHooser2012" : ndi.setup.conv.vhlab.vanHooser2012ExperimentTable,
%                   :    which reads part of the table from the experiment
%                   :    directories in PARENTDIR
%
% EXPERIMENTS is a string array of the experiments wanted (the names of
% their directories); if it is empty, all experiments are returned. It is
% an error if one is not in the study.
%
% See also: ndi.setup.conv.vhlab.importLi2008Study

    arguments
        study (1,1) string {mustBeMember(study, ["Li2008" "VanHooser2012"])}
        parentDir (1,:) char = ''
        experiments (1,:) string = string.empty(1,0)
    end

    switch study
        case "Li2008"
            [T, epochT] = ndi.setup.conv.vhlab.li2008ExperimentTable();
            if ~isempty(experiments)
                unknown = setdiff(experiments, T.experimentDate);
                if ~isempty(unknown)
                    error('ndi:setup:conv:vhlab:studyExperimentTable:UnknownExperiment', ...
                        'Not in li2008ExperimentTable: %s', strjoin(unknown, ', '));
                end
                T = T(ismember(T.experimentDate, experiments), :);
                epochT = epochT(ismember(epochT.experimentDate, experiments), :);
            end
        case "VanHooser2012"
            [T, epochT] = ndi.setup.conv.vhlab.vanHooser2012ExperimentTable(parentDir, ...
                'Experiments', experiments);
    end
end
