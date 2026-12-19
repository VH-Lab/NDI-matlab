function [spikeTimes, qualityLabel, status] = readVhintanClusterFile(epochDir, name, ref, clusterNumber)
% READVHINTANCLUSTERFILE - read one epoch's files of a vhintan spike cluster
%
% [SPIKETIMES, QUALITYLABEL, STATUS] = ndi.setup.conv.vhlab.readVhintanClusterFile(EPOCHDIR, ...
%     NAME, REF, CLUSTERNUMBER)
%
% Reads the files that the vhintan spike sorter (vhintan_clusternameref,
% VH-Lab/vhlab-library-matlab) saves for a cluster in an epoch directory:
%
%   intan_st_NAME_REF_NNN.txt - the spike times, in seconds on the Intan clock
%   intan_ci_NAME_REF_NNN.mat - the cluster's information (clusterinfo)
%
% where NNN is CLUSTERNUMBER with 3 digits. As in vhintan_loadcell, a cluster
% without its clusterinfo is 'Not usable', and the spikes of a 'Not usable'
% cluster are not read.
%
% SPIKETIMES is a column of sorted spike times (empty unless STATUS is
% "read"). QUALITYLABEL is the clusterinfo's qualitylabel ("" if there is no
% spike file). STATUS is "read", "no file" or "not usable".
%
% Example:
%   [t, q] = ndi.setup.conv.vhlab.readVhintanClusterFile('/data/shen/2017-06-02/t00033', "extra", 6, 1);
%
% See also: ndi.setup.conv.vhlab.importVhintanCluster

    arguments
        epochDir (1,1) string
        name (1,1) string
        ref (1,1) double {mustBeInteger, mustBeNonnegative}
        clusterNumber (1,1) double {mustBeInteger, mustBePositive}
    end

    stem = sprintf('%s_%d_%03d', name, ref, clusterNumber);
    stFile = fullfile(epochDir, "intan_st_" + stem + ".txt");
    ciFile = fullfile(epochDir, "intan_ci_" + stem + ".mat");
    spikeTimes = zeros(0, 1);
    qualityLabel = "";
    status = "no file";
    if ~isfile(stFile)
        return;
    end
    qualityLabel = "Not usable";
    if isfile(ciFile)
        ci = load(ciFile, '-mat');
        if isfield(ci, 'clusterinfo') && isfield(ci.clusterinfo, 'qualitylabel')
            qualityLabel = string(ci.clusterinfo.qualitylabel);
        end
    end
    if qualityLabel == "Not usable"
        status = "not usable";
        return;
    end
    spikeTimes = load(stFile, '-ascii');
    spikeTimes = sort(spikeTimes(:));
    status = "read";
end
