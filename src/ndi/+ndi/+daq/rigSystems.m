function [systems, deviceIds] = rigSystems(S, options)
%RIGSYSTEMS The ndi.daq.system objects of the rigs a session states by assertions.
%
%   [SYSTEMS, DEVICEIDS] = ndi.daq.rigSystems(S) finds every rig `device`
%   entity in the session S that has a `recording file format` assertion
%   (a probe is a device too; the assertion marks a rig) and builds its
%   ndi.daq.system with ndi.daq.rigSystem. SYSTEMS is a cell array (row),
%   DEVICEIDS the devices' ids.
%
%   BOTH SHAPES UNTIL THE SWITCH. A rig that the old shape already describes
%   is left to the old path (session.daqsystem_load reading `daqsystem` /
%   `acquisition_configuration`), so no rig is built twice:
%     - a device an `acquisition_configuration` names by `device_id`
%       (ndi.vintage.rigSystems), and
%     - a device whose name is in options.ExceptNames (the names of the
%       systems the old path built).
%
%   Options:
%     Name         a regular expression the rig's name must match ('' or a
%                  match-all expression: every rig)
%     ExceptNames  cellstr of rig names already built by the old path
%
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the
%   rig] (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#414). Terms: private/rigStatementTerms.m
%   (NOT approved; placeholders).
%
%   See also ndi.daq.rigSystem, ndi.daq.rigSetup, ndi.session/daqsystem_load.

arguments
    S
    options.Name = ''
    options.ExceptNames = {}
end

systems = {};
deviceIds = {};
v = ndi.daq.rigTerm('recordingFileFormat');
q = ndi.v2.isaQuery('assertion') & ...
    ( ndi.v2.classFieldQuery('statement', 'variable.node', 'exact_string', v.node, '') | ...
      ndi.v2.classFieldQuery('statement', 'variable.name', 'exact_string', v.name, '') );
A = S.database_search(q);
ids = {};
for k = 1:numel(A)
    p = ndi.v2.props(A{k});
    var = ndi.v2.blockOf(p, 'statement', 'variable', []);
    if isempty(var) || ~ndi.daq.rigTerm('recordingFileFormat', 'matches', var)
        continue;   % a name match whose node is another term's
    end
    ids = [ids, ndi.v2.edgeIds(p, 'entity_id')]; %#ok<AGROW>
end
ids = unique(ids);
if isempty(ids)
    return;
end

% the old shape's rigs stay on the old path
old = ndi.vintage.rigSystems(S, ids);
except = cellstr(options.ExceptNames);
name = char(options.Name);
matchAll = isempty(name) || ndi.session.isMatchAllRegexp(name);
for k = 1:numel(ids)
    if isKey(old, ids{k})
        continue;
    end
    d = ndi.v2.getDocument(S, ids{k});
    if isempty(d)
        continue;
    end
    p = ndi.v2.props(d);
    if ~isDevice(p)
        continue;
    end
    n = char(ndi.v2.blockOf(p, 'entity', 'name', ''));
    if any(strcmp(n, except))
        continue;
    end
    if ~matchAll && isempty(regexp(n, name, 'once'))
        continue;
    end
    systems{end+1} = ndi.daq.rigSystem(S, d); %#ok<AGROW>
    deviceIds{end+1} = ids{k}; %#ok<AGROW>
end
end

function tf = isDevice(p)
t = ndi.v2.blockOf(p, 'entity', 'type', []);
tf = ~isempty(t) && ndi.daq.rigTerm('device', 'matches', t);
end
