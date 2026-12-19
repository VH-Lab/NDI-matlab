classdef MockNodeDAQ < ndi.daq.system.mfdaq
    %MOCKNODEDAQ A DAQ system with one epoch node whose files are given.
    %
    %   D = ndi.unittest.time.MockNodeDAQ(NAME, FILES) is an ndi.daq.system
    %   whose epochnodes are one node: epoch 'e1', clock dev_local_time,
    %   t0_t1 [0 100], underlying files FILES. Its epochgraph is that one
    %   node with no within-device edge. Used by
    %   ndi.unittest.time.TestSyncgraphRecordsMatchingRule.
    properties
        Files = {}
    end
    methods
        function obj = MockNodeDAQ(name, files, deviceId)
            % MockNodeDAQ(NAME, FILES, DEVICEID): with DEVICEID, the system's
            % navigator names that rig device (acquisitionSystemId), as a
            % migrated rig's does (ndi.unittest.time.MockDeviceNavigator)
            obj = obj@ndi.daq.system.mfdaq();   % the 0-argument constructor
            if nargin > 0
                obj.name = name;
                obj.Files = files;
            end
            if nargin > 2
                obj.filenavigator = ndi.unittest.time.MockDeviceNavigator(deviceId);
            end
        end
        function [nodes, underlyingnodes] = epochnodes(obj)
            nodes = struct('epoch_id', 'e1', 'epoch_session_id', 'sess1', ...
                'epochprobemap', [], 'epoch_clock', ndi.time.clocktype('dev_local_time'), ...
                't0_t1', [0 100], ...
                'underlying_epochs', struct('underlying', {obj.Files}, 'epoch_id', 'e1', ...
                    'epochprobemap', []), ...
                'objectname', obj.name, 'objectclass', class(obj));
            underlyingnodes = [];
        end
        function [cost, mapping] = epochgraph(obj) %#ok<MANU>
            cost = Inf;
            mapping = cell(1, 1);
        end
    end
end
