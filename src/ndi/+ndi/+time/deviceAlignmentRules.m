function rules = deviceAlignmentRules(S)
%DEVICEALIGNMENTRULES The sync rules a session's device relations state, built in code.
%
%   RULES = ndi.time.deviceAlignmentRules(S) is a cell array of
%   ndi.time.syncrule objects for the session S, built from the "temporally
%   aligned with" (EMPTY:0000440) `directed_relation` documents between two
%   of its rig devices (the devices ndi.daq.rigFileFormats finds), by the
%   technique each states as its `method.term`:
%     EMPTY:0000558 "synchronization file clock alignment" ->
%         ndi.time.syncrule.filefind, daqsystem1 the child device's name,
%         daqsystem2 the parent's, number_fullpath_matches the method's
%         EMPTY:0000431 "minimum matching file paths" parameter, and
%         syncfilename the file name of the child device's epoch files in
%         the "linear clock mapping text format" (EMPTY:0000555);
%     EMPTY:0000557 "shared recording file clock alignment" ->
%         ndi.time.syncrule.filematch with that number_fullpath_matches: one
%         rule for every relation with the same setting (a v1 filematch rule
%         names no rigs; it became one relation per pair of devices).
%   A relation with another technique is skipped with a warning.
%
%   did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10/11:
%   [clock alignment setup is statements about the rigs] ("NDI chooses its
%   sync classes in code from those statements"), [rig clock alignment
%   shape] (2) ("the file name is not stored, since NDI finds the file among
%   the child rig's epoch files by its format term"), [clock alignment
%   terms], [every device pair aligned]. ndi.session.dir builds its syncgraph
%   from these rules when the session holds no syncgraph document (once rigs
%   are stated a v1 syncgraph keeps no id: [rig v1 ids by own file; syncgraph
%   rebuilt] (2)).
%
%   See also ndi.daq.rigFileFormats, ndi.time.syncrule.filefind,
%   ndi.time.syncrule.filematch.

rules = {};
rows = ndi.daq.rigFileFormats(S);
if isempty(rows)
    return;
end
devIds = unique({rows.device_id});
q = ndi.v2.isaQuery('directed_relation') & ...
    ndi.v2.fieldQuery({'directed_relation', 'relation.node'}, 'exact_string', 'EMPTY:0000440');
rels = ndi.vintage.ingestedSearch(S, q);
names = containers.Map('KeyType', 'char', 'ValueType', 'char');
matchCounts = [];
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for i = 1:numel(rels)
    p = rels{i}.document_properties;
    rid = char(ndi.document.idOf(p));
    if isKey(seen, rid)
        continue;
    end
    seen(rid) = true;
    child = ndi.v2.edgeIds(p, 'child_id');
    parent = ndi.v2.edgeIds(p, 'parent_id');
    if isempty(child) || isempty(parent) || ~any(strcmp(devIds, child{1})) ...
            || ~any(strcmp(devIds, parent{1}))
        continue;
    end
    [technique, n] = methodOfRelation(p);
    switch technique
        case 'EMPTY:0000558'
            params = struct('number_fullpath_matches', n, ...
                'syncfilename', clockFileName(rows, child{1}), ...
                'daqsystem1', deviceName(S, child{1}, names), ...
                'daqsystem2', deviceName(S, parent{1}, names));
            if isempty(params.number_fullpath_matches)
                params.number_fullpath_matches = 1;
            end
            rules{end+1} = ndi.time.syncrule.filefind(params); %#ok<AGROW>
        case 'EMPTY:0000557'
            if isempty(n); n = 2; end
            if ~any(matchCounts == n)
                matchCounts(end+1) = n; %#ok<AGROW>
                rules{end+1} = ndi.time.syncrule.filematch( ...
                    struct('number_fullpath_matches', n)); %#ok<AGROW>
            end
        otherwise
            warning('ndi:time:deviceAlignmentRules:technique', ...
                'Device relation %s names no clock alignment technique NDI builds a rule for (%s).', ...
                rid, technique);
    end
end
end

function [technique, n] = methodOfRelation(p)
% the relation's method.term node, and its EMPTY:0000431 parameter's count
technique = '';
n = [];
m = [];
for b = {'directed_relation', 'relation'}
    m = ndi.v2.blockOf(p, b{1}, 'method', []);
    if isstruct(m) && ~isempty(m); break; end
end
if (~isstruct(m) || isempty(m)) && isfield(p, 'method')
    m = p.method;
end
if ~isstruct(m) || isempty(m)
    return;
end
if isfield(m, 'term') && isstruct(m.term) && isfield(m.term, 'node')
    technique = char(m.term.node);
end
if ~isfield(m, 'parameters') || isempty(m.parameters)
    return;
end
ps = m.parameters;
if iscell(ps); ps = [ps{:}]; end
for k = 1:numel(ps)
    e = ps(k);
    if ~isfield(e, 'variable') || ~isstruct(e.variable) || ~isfield(e.variable, 'node') ...
            || ~strcmp(char(e.variable.node), 'EMPTY:0000431')
        continue;
    end
    for f = {'count', 'numeric', 'value'}
        if isfield(e, f{1}) && isnumeric(e.(f{1})) && ~isempty(e.(f{1}))
            n = double(e.(f{1})(1));
            return;
        end
    end
    v = ndi.v2.entryValue(e);
    if isnumeric(v) && ~isempty(v)
        n = double(v(1));
        return;
    end
end
end

function f = clockFileName(rows, deviceId)
% the file name of the device's epoch files in the linear clock mapping text
% format: the pattern's last path segment, its escapes removed
f = '';
for k = 1:numel(rows)
    if ~strcmp(rows(k).device_id, deviceId) || ~isstruct(rows(k).format) ...
            || ~strcmp(char(rows(k).format.node), 'EMPTY:0000555')
        continue;
    end
    pat = char(rows(k).pattern);
    slash = find(pat == '/', 1, 'last');
    if ~isempty(slash); pat = pat(slash+1:end); end
    f = regexprep(pat, '\\(.)', '$1');
    return;
end
end

function name = deviceName(S, id, names)
if isKey(names, id)
    name = names(id);
    return;
end
name = '';
d = S.database_search(ndi.query('base.id', 'exact_string', id, ''));
if ~isempty(d)
    name = char(ndi.v2.blockOf(d{1}.document_properties, 'entity', 'name', ''));
end
names(id) = name;
end
