function name = deviceName(deviceDoc)
%DEVICENAME The NDI object name of a rig's device entity: its name, or its local identifier.
%
%   NAME = ndi.vintage.deviceName(DEVICEDOC) is the name NDI gives the
%   acquisition system whose device is the entity DEVICEDOC (an
%   ndi.document): the name a probe map's devicestring starts with
%   (ndi.daq.daqsystemstring: "DEVICENAME is the name of ndi.daq.system
%   object") and that ndi.daq.statedRigs names the rig. A rig's device is
%   the system ([acquisition system is a device entity], Jess Haley,
%   2026-11-19, did-schema docs/plans/did_v2_standing_wiring_plan.md), so
%   the name is the device's own (ndi.vintage.objectName: `entity.name`,
%   else `base.name`) -- a migrated daq system's v1 name, or a rig an import
%   names for its system (`camera1`).
%
%   AN NDI NAME HAS NO WHITESPACE. ndi.epoch.epochprobemap_daqsystem
%   refuses a devicestring with whitespace (vlt.data.islikevarname), and
%   ndi.daq.daqsystemstring removes whitespace when it reads one, so a
%   system named 'Camera 1' could neither be written into a probe map nor
%   found from one. A device whose `name` is a display name (the Haley v2
%   import's dataset-level instruments: 'Camera 1', 'Axio Zoom.V16';
%   VH-Lab/NDI-matlab#1521) is named by its `local_identifier` ('camera1',
%   'axiozoom1') when that is an NDI name, as ndi.vintage.elementFields
%   names the same entity as a probe-map row's element
%   (ndi.vintage.elementNameReferenceApart reads the local identifier when
%   the name does not lead it). A name that already is an NDI name is kept.
%   When neither is, NAME is the name as stored (the caller's check reports
%   it).
%
%   See also ndi.vintage.objectName, ndi.daq.statedRigs,
%   ndi.vintage.wiredDeviceString.

name = char(ndi.vintage.objectName(deviceDoc));
if isNdiName(name)
    return;
end
lid = char(ndi.v2.blockOf(deviceDoc.document_properties, 'entity', 'local_identifier', ''));
if isNdiName(lid)
    name = lid;
end
end

function tf = isNdiName(s)
% non-empty and acceptable to ndi.epoch.epochprobemap_daqsystem's checks
tf = ~isempty(s) && vlt.data.islikevarname(s);
end
