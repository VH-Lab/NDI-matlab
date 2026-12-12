function rigs = statedRigs(session, options)
%STATEDRIGS The session's rigs that are stated only by their epoch file formats.
%
%   RIGS = ndi.daq.statedRigs(SESSION) builds, in code, an ndi.daq.system for
%   each rig device of SESSION that states epoch file format assertions
%   (ndi.daq.rigFileFormats), with its stimulus marker signal assertions
%   (ndi.daq.rigStimulusMarkers), and that no acquisition configuration names by
%   `device_id`: a rig NDI added from its formats. The classes come from
%   ndi.daq.rigFromFormats ([reader lookup in NDI code]). A rig whose formats
%   name no reader is skipped with a warning ('ndi:daq:statedRigs:noReader').
%
%   ndi.daq.statedRigs(SESSION, 'NameRegexp', RX) keeps the rigs whose name
%   matches the regular expression RX; 'ExcludeDeviceIds' drops the rigs of
%   those devices (the devices the configurations already loaded name).
%   'Configurations' gives the session's acquisition configuration
%   documents (a cell, as ndi.session/daqsystem_load found them with a
%   search that matches every name) instead of searching for them again:
%   the devices they name are not built here. Absent ([]), they are
%   searched for, in the session and through its rigs.
%
%   A migrated rig states its formats too, beside its configuration
%   documents, until the v1 ids find their homes (did-schema #414): it is
%   loaded from its configuration, as before, not here.
%
%   See also ndi.daq.rigFileFormats, ndi.daq.rigFromFormats, ndi.session/daqsystem_load.

arguments
    session
    options.NameRegexp {mustBeTextScalar} = ''
    options.ExcludeDeviceIds = {}
    options.Configurations = []
end

rigs = {};
rows = ndi.daq.rigFileFormats(session);
if isempty(rows)
    return;
end
markers = ndi.daq.rigStimulusMarkers(session);
named = {};
if iscell(options.Configurations)
    % the caller's own search for every configuration (daqsystem_load):
    % the same documents the two searches below find, not read twice
    cfg = reshape(options.Configurations, 1, []);
else
    cfg = session.database_search(ndi.vintage.isaQuery('daqsystem'));
    % where membership is stated a configuration states no session of its own,
    % so the session's search above does not return it; its rig does
    % (ndi.vintage.sessionRigConfigurations, as daqsystem_load reads them).
    % Without these a migrated rig was built here a second time, with an id no
    % document holds.
    more = ndi.vintage.sessionRigConfigurations(session, ndi.vintage.isaQuery('daqsystem'));
    if ~iscell(cfg)
        cfg = {};
    end
    cfg = [reshape(cfg, 1, []), reshape(more, 1, [])];
end
for i = 1:numel(cfg)
    d = ndi.v2.edgeIds(cfg{i}.document_properties, 'device_id');
    named = [named, reshape(cellstr(d), 1, [])]; %#ok<AGROW>
end
named = [named, reshape(cellstr(options.ExcludeDeviceIds), 1, [])];
devices = unique({rows.device_id}, 'stable');
for i = 1:numel(devices)
    if any(strcmp(devices{i}, named))
        continue;
    end
    devDoc = session.database_search(ndi.query('base.id', 'exact_string', devices{i}, ''));
    if isempty(devDoc)
        continue;
    end
    name = char(ndi.v2.blockOf(devDoc{1}.document_properties, 'entity', 'name', ''));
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
            myMarkers, ids); %#ok<AGROW>
    catch err
        if strcmp(err.identifier, 'ndi:daq:rigFromFormats:noReader')
            warning('ndi:daq:statedRigs:noReader', '%s', err.message);
        else
            rethrow(err);
        end
    end
end
end
