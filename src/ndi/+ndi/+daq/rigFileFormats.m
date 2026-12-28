function rows = rigFileFormats(session, deviceIds)
%RIGFILEFORMATS Read a session's rig epoch file format assertions.
%
%   ROWS = ndi.daq.rigFileFormats(SESSION) reads, from the v2 database of
%   SESSION, every assertion whose `variable` is "epoch file format"
%   (EMPTY:0000548, or that name) and returns a struct array, in the order
%   of the assertions' ids, with fields
%     device_id     the rig device the assertion is about (`entity_id`)
%     assertion_id  the assertion's id
%     format        its `term`, a {node, name} struct
%     pattern       the text of its pattern condition: the file kind's pattern
%     role          the term of its "epoch file role" condition (EMPTY:0000600),
%                   a {node, name} struct, or [] when it states none
%   ndi.daq.rigFileFormats(SESSION, DEVICEIDS) keeps the rows of the devices
%   DEVICEIDS (a cellstr).
%
%   A rig states its files this way (did-schema did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-11 [rig output file format assertions],
%   [epoch file format variable], [terms owed by today's decisions] (1)):
%   "one `conditions` entry holding the file name pattern", variable
%   "Regular expression" (EDAM:data_1352). Decided by Jess Haley,
%   2026-12-27 [rig file kinds state their role]: the assertion gets "a
%   second condition, an 'epoch file role' variable" (EMPTY:0000600, matched
%   by node), whose term is the kind's role; it is preferred, not required
%   (did-schema #678), so a row may have no role. An assertion with no
%   condition text, or more than one, or with a condition that is neither
%   the pattern nor the role, or two roles, is not a row (it is not this
%   shape).
%
%   See also ndi.setup.V2.rigFileFormatAssertions, ndi.daq.statedRigs.

arguments
    session
    deviceIds = {}
end

rows = struct('device_id', {}, 'assertion_id', {}, 'format', {}, 'pattern', {}, 'role', {});
q = ndi.v2.statementQuery('assertion', 'term') & ...
    (ndi.v2.fieldQuery({'statement', 'variable.node'}, 'exact_string', 'EMPTY:0000548') | ...
     ndi.v2.fieldQuery({'statement', 'variable.name'}, 'exact_string', 'epoch file format'));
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
    conds = ndi.v2.blockOf(p, 'statement', 'conditions', []);
    [pattern, role, ok] = patternAndRole(conds);
    if ~ok
        continue;
    end
    % a stored term may hold its name only (a name-only term is written
    % with no `node` field; ndi.v2.statementValue reads it as a term)
    node = '';
    if isfield(value, 'node')
        node = char(value.node);
    end
    name = '';
    if isfield(value, 'name')
        name = char(value.name);
    end
    rows(end+1) = struct('device_id', dev, 'assertion_id', char(ndi.document.idOf(p)), ...
        'format', struct('node', node, 'name', name), ...
        'pattern', pattern, 'role', role); %#ok<AGROW>
end
if ~isempty(rows)
    [~, order] = sort({rows.assertion_id});
    rows = rows(order);
end
end

function [pattern, role, ok] = patternAndRole(conds)
% the one pattern condition (its text) and at most one role condition (its term)
pattern = '';
role = [];
ok = false;
if isstruct(conds)
    conds = num2cell(conds);
end
if ~iscell(conds) || isempty(conds)
    return;
end
nPattern = 0;
nRole = 0;
for c = 1:numel(conds)
    e = conds{c};
    if ~isstruct(e) || ~isscalar(e)
        return;
    end
    if isfield(e, 'text') && ~isempty(e.text)
        nPattern = nPattern + 1;
        pattern = char(e.text);
    elseif isRoleVariable(e) && isfield(e, 'term') && isstruct(e.term) && isscalar(e.term)
        nRole = nRole + 1;
        role = struct('node', fieldText(e.term, 'node'), 'name', fieldText(e.term, 'name'));
    else
        return;
    end
end
ok = nPattern == 1 && nRole <= 1;
end

function tf = isRoleVariable(e)
tf = isfield(e, 'variable') && isstruct(e.variable) && isfield(e.variable, 'node') ...
    && strcmp(char(e.variable.node), 'EMPTY:0000600');
end

function t = fieldText(s, f)
t = '';
if isfield(s, f) && ~isempty(s.(f))
    t = char(s.(f));
end
end
