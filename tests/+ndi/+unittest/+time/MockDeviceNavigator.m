classdef MockDeviceNavigator < handle
    %MOCKDEVICENAVIGATOR A navigator stand-in that names its rig device.
    %
    %   N = ndi.unittest.time.MockDeviceNavigator(DEVICEID): N.acquisitionSystemId()
    %   is DEVICEID, as ndi.file.navigator.stems/acquisitionSystemId is for a
    %   rig stated by its device. Used by ndi.unittest.time.MockNodeDAQ.
    properties
        DeviceId = ''
    end
    methods
        function obj = MockDeviceNavigator(deviceId)
            obj.DeviceId = deviceId;
        end
        function id = acquisitionSystemId(obj)
            id = obj.DeviceId;
        end
    end
end
