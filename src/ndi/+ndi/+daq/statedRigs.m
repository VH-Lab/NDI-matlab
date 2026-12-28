function rigs = statedRigs(session, options)
%STATEDRIGS The session's rigs that are stated only by their epoch file formats.
%
%   RIGS = ndi.daq.statedRigs(SESSION) builds, in code, an ndi.daq.system for
%   each rig device of SESSION that states epoch file format assertions
%   (ndi.daq.rigFileFormats), with its stimulus marker signal assertions
%   (ndi.daq.rigStimulusMarkers): a rig NDI added from its formats, or a
%   migrated rig. The classes come from
%   ndi.daq.rigFromFormats ([reader lookup in NDI code]), from each file
%   kind's format and its stated epoch file role, when the rig states roles
%   (did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-27 [rig file kinds state their role]; ndi.daq.rigClasses). A rig whose formats
%   name no reader is skipped with a warning ('ndi:daq:statedRigs:noReader').
%
%   ndi.daq.statedRigs(SESSION, 'NameRegexp', RX) keeps the rigs whose name
%   matches the regular expression RX; 'ExcludeDeviceIds' drops the rigs of
%   those devices. No configuration document names a rig's device: the
%   configuration shape is gone (did-schema did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-12-15 [configuration shape removed]).
%
%   See also ndi.daq.rigFileFormats, ndi.daq.rigFromFormats, ndi.session/daqsystem_load.

arguments
    session
    options.NameRegexp {mustBeTextScalar} = ''
    options.ExcludeDeviceIds = {}
end

rigs = {};
rows = ndi.daq.rigFileFormats(session);
if isempty(rows)
    return;
end
markers = ndi.daq.rigStimulusMarkers(session);
named = reshape(cellstr(options.ExcludeDeviceIds), 1, []);
devices = unique({rows.device_id}, 'stable');
for i = 1:numel(devices)
    if any(strcmp(devices{i}, named))
        continue;
    end
    devDoc = session.database_search(ndi.v2.idQuery('exact_string', devices{i}, ''));
    if isempty(devDoc)
        continue;
    end
    % the device's NDI name: its name, or its local identifier where the name
    % is a display name with whitespace (ndi.vintage.deviceName, #1521), the
    % name a probe map's devicestring gives the rig
    name = ndi.vintage.deviceName(devDoc{1});
    if ~isempty(options.NameRegexp) && isempty(regexp(name, options.NameRegexp, 'once'))
        continue;
    end
    mine = rows(strcmp({rows.device_id}, devices{i}));
    try
        myMarkers = {};
        if ~isempty(markers)
            myMarkers = {markers(strcmp({markers.device_id}, devices{i})).marker};
        end
        % the objects take the ids of the documents that state them: the
        % device's, and the assertions' the v1 navigator, reader and metadata
        % readers' ids went to ([rig v1 ids go to their assertions], [rig v1
        % ids by own file; syncgraph rebuilt], Jess Haley, 2026-12-11)
        ids = struct('system', devices{i}, 'assertions', {{mine.assertion_id}});
        rigs{end+1} = ndi.daq.rigFromFormats(session, name, {mine.format}, {mine.pattern}, ...
            myMarkers, ids, 'Roles', {mine.role}); %#ok<AGROW>
    catch err
        if strcmp(err.identifier, 'ndi:daq:rigFromFormats:noReader')
            warning('ndi:daq:statedRigs:noReader', '%s', err.message);
        else
            rethrow(err);
        end
    end
end
end
