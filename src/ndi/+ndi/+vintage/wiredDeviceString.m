function [s, cache] = wiredDeviceString(S, st, sysId, elId, cache, anchors, first)
%WIREDDEVICESTRING A migrated probe-map row's v1 devicestring, read from the
%   statement's system and its probe's wiring relation.
%
%   [S_OUT, CACHE] = ndi.vintage.wiredDeviceString(SESSION, ST, SYSID, ELID, CACHE)
%   gives 'vhspike2:ai11-14;di1' for the statement ST (an ndi.document),
%   its acquisition system SYSID and its probe ELID; CACHE is a struct whose
%   `doc` is a containers.Map of documents already read by id (as
%   ndi.vintage.ingestedEpochs keeps it; pass struct('doc', containers.Map())).
%   When CACHE also has a struct `relations` (ndi.vintage.wiringIndex of the
%   directed relations timed by the session's epoch anchors, read ahead by
%   ndi.vintage.ingestedEpochs 'Batch'), the wiring relation is taken from it
%   instead of a search.
%   Decided by Jess Haley, 2026-11-01, did-schema
%   did_v2_go_forward_class_audit.md [probe wiring is a relation], [wiring
%   relation term].
%
% 'vhspike2:ai11-14;di1' from the statement's system and its probe's wiring
% relation: directed_relation `connected to` (RO:0002170), child the probe,
% parent the system's device entity (its `device_id`; [acquisition system is
% a device entity], Jess Haley 2026-11-19) or, migrated before, the system
% itself (the read-ahead files both under the system, ndi.vintage.wiringIndex
% with ndi.vintage.rigSystems), timed by the statement's anchor, one condition per
% channel type (variable the type's term, matrix its numbers). No relation:
% the system's name alone (the row named no channels).
s = '';
memoKey = '';
[sys, cache] = docById(S, sysId, cache);
if isempty(sys)
    return;
end
if isfield(cache, 'wiringGroups') && isa(cache.wiringGroups, 'containers.Map') ...
        && isKey(cache.wiringGroups, ['name|' char(sysId)])
    s = cache.wiringGroups(['name|' char(sysId)]);   % the system's name, kept per call
else
    s = char(ndi.vintage.objectName(sys));
    if isfield(cache, 'wiringGroups') && isa(cache.wiringGroups, 'containers.Map')
        cache.wiringGroups(['name|' char(sysId)]) = s;
    end
end
if nargin < 6
    % the statement's anchors (a caller that has read them passes them:
    % ndi.vintage.ingestedEpochs, from one pass over each statement's edges)
    anchors = ndi.v2.edgeIds(st.document_properties, 'time_reference_id');
end
if isempty(anchors)
    return;
end
if isfield(cache, 'relations') && isstruct(cache.relations)
    % read ahead (ndi.vintage.ingestedEpochs, 'Batch'; ndi.vintage.wiringIndex):
    % the relations of this probe and system timed by any of the anchors, in
    % database order -- what the search below finds, in the same order
    rels = {};
    key = [char(elId) char(0) char(sysId)];
    if isfield(cache.relations, 'firstWiring')
        % the first wiring relation of the pair timed by any of the anchors
        % (ndi.vintage.wiringIndex): the only relation the loop below uses,
        % since it skips every relation that is not a wiring one
        if nargin < 7
            % (a caller that looked it up for many rows at once passes it:
            % ndi.vintage.ingestedEpochs' read-ahead)
            first = Inf;
            for a = 1:numel(anchors)
                k3 = [key char(0) anchors{a}];
                if isKey(cache.relations.firstWiring, k3)
                    first = min(first, cache.relations.firstWiring(k3));
                end
            end
        end
        % the string depends only on the system and that relation: kept
        % per call by both (the same wiring answers every row naming it)
        memoKey = sprintf('ds|%s|%d', char(sysId), first);
        if isfield(cache, 'wiringGroups') && isa(cache.wiringGroups, 'containers.Map') ...
                && isKey(cache.wiringGroups, memoKey)
            s = cache.wiringGroups(memoKey);
            return;
        end
        if isfinite(first)
            rels = cache.relations.docs(first);
        end
    elseif isKey(cache.relations.byPair, key)
        at = cache.relations.byPair(key);
        at = at(cellfun(@(t) any(ismember(t, anchors)), cache.relations.anchors(at)));
        rels = cache.relations.docs(at);
    end
else
    % the parent is the rig's device entity (the system's `device_id`, Jess
    % Haley 2026-11-19 [acquisition system is a device entity], did-schema
    % docs/plans/did_v2_standing_wiring_plan.md) or, in a session migrated
    % before, the system itself: both are asked for
    parents = [{char(sysId)}, ndi.vintage.edgeTargets(sys, 'device_id')];
    q = ndi.query('', 'isa', 'directed_relation', '') & ...
        ndi.query('', 'depends_on', 'child_id', elId) & ...
        ndi.v2.anyOf(cellfun(@(p) ndi.query('', 'depends_on', 'parent_id', p), ...
            parents, 'UniformOutput', false)) & ...
        ndi.v2.anyOf(cellfun(@(a) ndi.query('', 'depends_on', 'time_reference_id', a), ...
            anchors, 'UniformOutput', false));
    rels = S.database_search(q);
end
groups = {};
for r = 1:numel(rels)
    p = rels{r}.document_properties;
    dr = ndi.v2.blockStruct(p, 'directed_relation');   % either layout
    if isempty(dr), continue; end
    if ~isfield(dr, 'relation') || ~isstruct(dr.relation) || ...
            ~strcmpi(char(dr.relation.node), 'RO:0002170')
        continue;
    end
    if ~isfield(dr, 'conditions') || isempty(dr.conditions), break; end
    % A relation's channel groups are worked out once per call and kept
    % (cache.wiringGroups, a handle map): the same wiring relation answers
    % every probe-map row that names it (Jess Haley, 2026-11-06: "Speed
    % can't be slower than v1").
    relId = did2.document.idOf(p);
    memo = isfield(cache, 'wiringGroups') && isa(cache.wiringGroups, 'containers.Map');
    if memo && isKey(cache.wiringGroups, relId)
        groups = cache.wiringGroups(relId);
        break;
    end
    cs = dr.conditions;
    if isstruct(cs), cs = num2cell(cs); end
    for g = 1:numel(cs)
        c = cs{g};
        if ~isstruct(c) || ~isfield(c, 'variable'), continue; end
        nums = [];
        old = ndi.v2.oldNumericForm(c);
        if ~isempty(old)
            % the old numeric shape is not read (did-schema
            % did_v2_numeric_shape_plan.md section 9 step 4, [no migrated
            % database is kept], Jess Haley, 2026-11-19)
            ndi.v2.refuseOldNumericShape('A wiring relation''s channel group', old);
        end
        if isfield(c, 'numeric') && ~isempty(c.numeric)
            % the channel numbers: `numeric` (did-schema
            % did_v2_numeric_shape_plan.md, [one shape for measured
            % numbers], Jess Haley, 2026-11-17)
            nums = double(c.numeric(:)');
        end
        groups{end+1} = [char(ndi.vintage.channelPrefix(c.variable)) ranges(nums)]; %#ok<AGROW>
    end
    if memo
        cache.wiringGroups(relId) = groups;
    end
    break;   % one wiring per probe, rig and epoch
end
if ~isempty(groups)
    s = [s ':' strjoin(groups, ';')];
end
if ~isempty(memoKey) && isfield(cache, 'wiringGroups') && isa(cache.wiringGroups, 'containers.Map')
    cache.wiringGroups(memoKey) = s;
end
end

function [d, cache] = docById(S, id, cache)
d = [];
if isempty(id), return; end
if isKey(cache.doc, id)
    d = cache.doc(id);
    return;
end
r = S.database_search(ndi.query('base.id', 'exact_string', id, ''));
if isempty(r) && ndi.v2.sessionIsStated() && ismethod(S, 'database_search_with_dataset')
    % where membership is stated a document this session's own documents
    % name by id (a stimulator's device, named only by its wiring; a
    % configuration found through the session's rig) may be in no session:
    % it is read by its id over the session's whole database
    r = S.database_search_with_dataset(ndi.query('base.id', 'exact_string', id, ''));
end
if ~isempty(r)
    d = r{1};
end
cache.doc(id) = d;
end

function t = ranges(n)
% [11 12 13 14 20] -> '11-14,20' (ndi.daq.daqsystemstring's own spelling)
t = '';
if isempty(n), return; end
n = n(:)';
parts = {};
i = 1;
while i <= numel(n)
    j = i;
    while j < numel(n) && n(j+1) == n(j) + 1
        j = j + 1;
    end
    if j > i
        parts{end+1} = sprintf('%d-%d', n(i), n(j)); %#ok<AGROW>
    else
        parts{end+1} = sprintf('%d', n(i)); %#ok<AGROW>
    end
    i = j + 1;
end
t = strjoin(parts, ',');
end
