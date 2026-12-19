function [element, epochT] = importVhintanCluster(S, name, ref, clusterNumber, options)
% IMPORTVHINTANCLUSTER - import a vhintan spike cluster from its cluster files as an ndi.neuron
%
% [ELEMENT, EPOCHT] = ndi.setup.conv.vhlab.importVhintanCluster(S, NAME, REF, CLUSTERNUMBER, ...)
%
% Makes an ndi.neuron of the spikes of one cluster of the vhintan spike sorter
% (vhintan_clusternameref, VH-Lab/vhlab-library-matlab), read from the cluster
% files that the sorter saves in each epoch directory of the ndi.session.dir S:
%
%   intan_st_NAME_REF_NNN.txt - the spike times, in seconds on the Intan clock
%   intan_ci_NAME_REF_NNN.mat - the cluster's information (clusterinfo)
%
% where NNN is CLUSTERNUMBER with 3 digits. As in vhintan_loadcell, an epoch
% is skipped if it has no spike file or if the cluster's qualitylabel there is
% 'Not usable'. Cluster NNN is the legacy cell cell_NAME_REF_(250+NNN)_DATE.
%
% ndi.setup.conv.vhlab.importMeasuredDataCells imports the cells saved in
% 'analysis/experiment' instead. Those are copies of the clusters made when the
% cell was last saved there; if the clusters were re-drawn after that, only
% their files have the new version. To keep the two apart, the element made
% here is named NAME_vhintan_(250+NNN) by default (e.g. 'extra_vhintan_251'),
% not NAME_(250+NNN).
%
% The spike times are on the probe's own clock (dev_local_time), so they are
% added unconverted, keeping only those within the epoch's recording.
%
% ELEMENT is the ndi.neuron (empty if no epoch has the cluster). EPOCHT is a
% table with one row per epoch of the probe: epoch (the epoch id), status
% ("imported", "no file", "not usable" or "exists"), qualitylabel and
% numSpikes.
%
% If the session already has an element of that name and reference, it is
% returned and nothing is added.
%
% This function also takes name/value pairs:
% |---------------------------|--------------------------------------------------|
% | ElementName ("")          | The element's name; empty for the default above  |
% | Epochs ([])               | The epoch ids to import; empty for all epochs of |
% |                           |   the probe that have the cluster                |
%
% Example:
%   S = ndi.session.dir('/data/shen/2017-06-02');
%   e = ndi.setup.conv.vhlab.importVhintanCluster(S, "extra", 6, 1);
%   % e is the neuron 'extra_vhintan_251 | 6'
%
% See also: ndi.setup.conv.vhlab.importMeasuredDataCells, ndi.neuron

    arguments
        S (1,1) ndi.session.dir
        name (1,1) string
        ref (1,1) double {mustBeInteger, mustBeNonnegative}
        clusterNumber (1,1) double {mustBeInteger, mustBePositive}
        options.ElementName (1,1) string = ""
        options.Epochs string = string.empty
    end

    elementName = options.ElementName;
    if elementName == ""
        elementName = name + "_vhintan_" + string(250 + clusterNumber);
    end
    stem = sprintf('%s_%d_%03d', name, ref, clusterNumber);

    probe = S.getprobes('name', char(name), 'reference', ref);
    if isempty(probe)
        error('ndi:setup:conv:vhlab:importVhintanCluster:NoProbe', ...
            'The session has no probe %s | %d.', name, ref);
    end
    probe = probe{1};
    et = probe.epochtable();
    if ~isempty(options.Epochs)
        et = et(ismember(string({et.epoch_id}), options.Epochs));
    end

    n = numel(et);
    epochT = table(strings(n, 1), repmat("no file", n, 1), strings(n, 1), zeros(n, 1), ...
        'VariableNames', {'epoch', 'status', 'qualitylabel', 'numSpikes'});
    spikes = cell(n, 1);
    t0t1 = cell(n, 1);
    for j = 1:n
        epochT.epoch(j) = string(et(j).epoch_id);
        epochDir = fullfile(S.getpath(), et(j).epoch_id);
        stFile = fullfile(epochDir, ['intan_st_' stem '.txt']);
        ciFile = fullfile(epochDir, ['intan_ci_' stem '.mat']);
        if ~isfile(stFile)
            continue;
        end
        label = "Not usable"; % as vhintan_loadcell, when the cluster info is missing
        if isfile(ciFile)
            ci = load(ciFile, '-mat');
            if isfield(ci, 'clusterinfo') && isfield(ci.clusterinfo, 'qualitylabel')
                label = string(ci.clusterinfo.qualitylabel);
            end
        end
        epochT.qualitylabel(j) = label;
        if label == "Not usable"
            epochT.status(j) = "not usable";
            continue;
        end
        t = load(stFile, '-ascii');
        clock = find(cellfun(@(c) c == ndi.time.clocktype('dev_local_time'), et(j).epoch_clock), 1);
        t0t1{j} = et(j).t0_t1{clock};
        t = t(t >= t0t1{j}(1) & t <= t0t1{j}(2));
        spikes{j} = sort(t(:));
        epochT.numSpikes(j) = numel(spikes{j});
        epochT.status(j) = "imported";
    end

    existing = S.getelements('element.name', char(elementName), 'element.reference', ref);
    if ~isempty(existing)
        element = existing{1};
        epochT.status(epochT.status == "imported") = "exists";
        return;
    end
    toAdd = find(epochT.status == "imported")';
    if isempty(toAdd)
        element = [];
        warning('ndi:setup:conv:vhlab:importVhintanCluster:NoEpochs', ...
            'No epoch of probe %s | %d has a usable cluster %03d; no element made.', name, ref, clusterNumber);
        return;
    end
    element = ndi.neuron(S, char(elementName), ref, 'spikes', probe, 0, [], {});
    for j = toAdd
        element.addepoch(et(j).epoch_id, ndi.time.clocktype('dev_local_time'), ...
            t0t1{j}, spikes{j}, ones(size(spikes{j})));
    end
end
