function [group, steps, at] = methodPipeline(search, doc)
%METHODPIPELINE The pipeline a `method` is a step of (or that a Group is), and its steps.
%
%   [GROUP, STEPS, AT] = ndi.vintage.methodPipeline(SEARCH, DOC)
%
%   Since VH-Lab/DID-matlab#568 the migration writes a v1 settings document
%   that runs more than one step (the spike extractor with its filter, the
%   vmspike filtering settings) as a PIPELINE: an `entity` of type Group
%   (NCIT:C43359) that keeps the v1 id, and one `method` per step, each
%   `member of` (RO:0002350) the group by a directed_relation (child the
%   method, parent the group) whose `order` counts from 0. The settings
%   method is the member with no `term`; it keeps the v1 name in
%   `method.name`, and its id is minted. ([multi-step methods are
%   pipelines], [spike extractor filter is a method], Decided by Jess
%   Haley, 2026-12-01; [the pipeline carries the v1 id], [an unnamed
%   pipeline is named from its v1 class], Decided by Jess Haley,
%   2026-12-02; did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   DID-matlab +migrators_j/private/jMethodSteps.m, jMethodPipeline.m.)
%   spikewaves, spike_clusters (`method_id`) and a modification's lineage
%   (`parent_id`) name the GROUP.
%
%   DOC is an ndi.document (or properties struct): the Group, or one of its
%   member methods. SEARCH is a function handle taking an ndi.query and
%   returning documents (e.g. @(q) S.database_search(q)).
%
%   GROUP is the pipeline's Group document, or [] when DOC is neither a
%   Group with ordered `member of` methods nor a method that is `member of`
%   one (a one-step method, a v1 document, or SEARCH empty). STEPS is a
%   cell of the member method documents in `order`. AT is the index in
%   STEPS of the settings method (the member with no term), or [] when
%   there is not exactly one such member.

arguments
    search
    doc
end

group = [];
steps = {};
at = [];
if isempty(search) || isempty(doc)
    return;
end
p = ndi.v2.props(doc);
if ~isstruct(p) || ~isfield(p, 'document_class') || ~isstruct(p.document_class)
    return;
end
cls = char(p.document_class.class_name);
myId = idOf(p);
if isempty(myId)
    return;
end

if strcmp(cls, 'entity')
    if ~strcmp(ndi.vintage.elementEntityType(doc), 'group')
        return;
    end
    groupDoc = doc;
elseif strcmp(cls, 'method')
    % the group this method is `member of`
    rels = search(ndi.query('', 'isa', 'directed_relation', '') & ...
        ndi.query('', 'depends_on', 'child_id', myId));
    parents = {};
    for k = 1:numel(rels)
        rp = ndi.v2.props(rels{k});
        if isMemberOf(rp)
            parents = [parents, ndi.v2.edgeIds(rp, 'parent_id')]; %#ok<AGROW>
        end
    end
    parents = unique(parents, 'stable');
    groupDoc = [];
    for k = 1:numel(parents)
        g = byId(search, parents{k});
        if ~isempty(g) && strcmp(ndi.vintage.elementEntityType(g), 'group')
            if ~isempty(groupDoc)
                return;   % a method in two pipelines: not this shape
            end
            groupDoc = g;
        end
    end
    if isempty(groupDoc)
        return;
    end
else
    return;
end

gid = idOf(ndi.v2.props(groupDoc));
rels = search(ndi.query('', 'isa', 'directed_relation', '') & ...
    ndi.query('', 'depends_on', 'parent_id', gid));
members = {};
order = [];
for k = 1:numel(rels)
    rp = ndi.v2.props(rels{k});
    if ~isMemberOf(rp)
        continue;
    end
    child = ndi.v2.edgeIds(rp, 'child_id');
    if isempty(child)
        continue;
    end
    o = [];
    r = ndi.v2.blockStruct(rp, 'directed_relation');   % either layout
    if isfield(r, 'order') && isnumeric(r.order) && ~isempty(r.order)
        o = double(r.order(1));
    end
    if isempty(o) || o < 0
        continue;   % an unordered member is not a pipeline step
    end
    m = byId(search, child{1});
    if isempty(m)
        continue;
    end
    mp = ndi.v2.props(m);
    if ~isfield(mp, 'document_class') || ~strcmp(char(mp.document_class.class_name), 'method')
        continue;
    end
    members{end+1} = m; %#ok<AGROW>
    order(end+1) = o; %#ok<AGROW>
end
if isempty(members)
    return;
end
[order, ix] = sort(order);
if ~isequal(order, 0:numel(order) - 1)
    return;   % not ordered 0..N-1: not the pipeline shape
end
group = groupDoc;
steps = members(ix);
blank = cellfun(@(m) isempty(methodTermName(m)), steps);
if nnz(blank) == 1
    at = find(blank);
end
end

function tf = isMemberOf(p)
% `member of` by its node RO:0002350 or its name (as ndi.vintage.ensembleMembers)
tf = false;
r = ndi.v2.blockStruct(p, 'directed_relation');   % either layout
if ~isstruct(r) || ~isfield(r, 'relation') || ~isstruct(r.relation); return; end
node = ''; name = '';
if isfield(r.relation, 'node'); node = char(r.relation.node); end
if isfield(r.relation, 'name'); name = char(r.relation.name); end
tf = strcmp(node, 'RO:0002350') || any(strcmp(name, {'member_of', 'member of'}));
end

function d = byId(search, id)
d = [];
r = search(ndi.query('base.id', 'exact_string', id, ''));
if ~isempty(r)
    d = r{1};
end
end

function n = methodTermName(m)
n = '';
b = ndi.v2.blockStruct(ndi.v2.props(m), 'method');   % either layout
if isstruct(b) && ~isempty(b) && isfield(b, 'term')
    n = char(ndi.v2.termName(b(1).term));
end
end

function id = idOf(p)
% base.id (nested) or id (a flat v2 document, ndi.v2.isFlatDocument)
id = '';
if isfield(p, 'base') && isstruct(p.base) && isfield(p.base, 'id')
    id = char(p.base.id);
elseif isfield(p, 'id')
    id = char(p.id);
end
end
