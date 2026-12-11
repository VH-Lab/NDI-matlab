function rows = rigStimulusMarkers(session, deviceIds)
%RIGSTIMULUSMARKERS Read a session's rig stimulus marker signal assertions.
%
%   ROWS = ndi.daq.rigStimulusMarkers(SESSION) reads, from the v2 database
%   of SESSION, every assertion whose `variable` is "stimulus marker signal"
%   (EMPTY:0000586, or that name) and returns a struct array, in the order
%   of the assertions' ids, with fields
%     device_id     the rig device the assertion is about (`entity_id`)
%     assertion_id  the assertion's id
%     marker        its `term`, a {node, name} struct (e.g. "active-low
%                   pulse", EMPTY:0000587)
%   ndi.daq.rigStimulusMarkers(SESSION, DEVICEIDS) keeps the rows of the
%   devices DEVICEIDS (a cellstr).
%
%   A stimulus rig states how its stimulus presentations are marked this way
%   (did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-11 [stimulus marker signal terms], [PRED rigs settled] (3)); NDI
%   chooses the rig's reader from it and the rig's file formats
%   (ndi.daq.rigClasses).
%
%   See also ndi.daq.rigFileFormats, ndi.daq.statedRigs.

arguments
    session
    deviceIds = {}
end

rows = struct('device_id', {}, 'assertion_id', {}, 'marker', {});
q = ndi.v2.statementQuery('assertion', 'term') & ...
    (ndi.v2.fieldQuery({'statement', 'variable.node'}, 'exact_string', 'EMPTY:0000586') | ...
     ndi.v2.fieldQuery({'statement', 'variable.name'}, 'exact_string', 'stimulus marker signal'));
docs = session.database_search(q);
for i = 1:numel(docs)
    p = docs{i}.document_properties;
    dev = ndi.v2.edgeIds(p, 'entity_id');
    if isempty(dev)
        continue;
    end
    dev = char(dev{1});
    if ~isempty(deviceIds) && ~any(strcmp(dev, cellstr(deviceIds)))
        continue;
    end
    [kind, value] = ndi.v2.statementValue(p);
    if ~strcmp(kind, 'term')
        continue;
    end
    % a stored term may hold its name only (see ndi.daq.rigFileFormats)
    node = '';
    if isfield(value, 'node')
        node = char(value.node);
    end
    name = '';
    if isfield(value, 'name')
        name = char(value.name);
    end
    rows(end+1) = struct('device_id', dev, 'assertion_id', char(ndi.document.idOf(p)), ...
        'marker', struct('node', node, 'name', name)); %#ok<AGROW>
end
if ~isempty(rows)
    [~, order] = sort({rows.assertion_id});
    rows = rows(order);
end
end
