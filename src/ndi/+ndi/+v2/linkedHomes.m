function [homes, report] = linkedHomes(docs, sessions, placing)
%LINKEDHOMES The linked session whose folder each new document is written to.
%
%   HOMES = ndi.v2.linkedHomes(DOCS, SESSIONS, PLACING)
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-27 [a linked session's documents are written to its
%   folder]: "a document that belongs to a linked session (its entities,
%   their participations, its statements) is written to that session's
%   folder database, whether it is added through the session, the dataset or
%   the v2 writer; only dataset-level documents and the link itself are
%   written to the dataset's database" (the Haley import's decision #71:
%   each session's documents are "written ONCE, to its folder").
%   VH-Lab/NDI-matlab#1477.
%
%   DOCS is a cell of ndi.document, did2.document or document-property
%   structs about to be written to a dataset (one call's documents, so that
%   they can name each other). SESSIONS is a struct array, one per LINKED
%   session of the dataset, with fields `id` (the session's id, which is its
%   Session entity's id) and `holds` (a function handle TF = F(ID): does the
%   session's folder database hold a document with that id). PLACING is the
%   cellstr of relation nodes that place their child in the parent's
%   sessions (ndi.v2.placingNodes, with an epoch's isPartOf its session).
%
%   HOMES is a cellstr, one entry per document: the id of the linked session
%   it belongs to, or '' when it belongs to none or to more than one (it is
%   then written to the dataset's database). A document belongs to the
%   linked sessions that what it points at belongs to, read as membership is
%   read (membership passes along the edges the index walks):
%     * a target that IS a linked session's id belongs to that session;
%     * a target a linked session's folder holds belongs to that session;
%     * a target among DOCS belongs to what that document belongs to;
%     * a placing relation (PLACING) belongs to the sessions of its parent
%       (parent_id) only, and places its child (child_id) among DOCS in them:
%       a new worm and its `participates in` the session, or an epoch and
%       its isPartOf the session, go to the folder together.
%   A target held by none of them (a strain, a study, the dataset entity:
%   dataset-level documents) adds nothing. Iterated to a fixed point; the
%   sets only grow, so it ends.
%
%   A `sameAs` (same_as) undirected relation is always written to the
%   dataset's database, whatever its ends belong to: V_eta tenet T18
%   (did-schema did_v2_duplicate_entities_plan.md, TEAM-SIGN-OFF [same_as],
%   2026-10-19): "the relation lives in the dataset's database, beside the
%   `isPartOf` relations that make a session a member; a linked session's
%   folder is not written to" (ndi.v2.fileSessions writes them).
%
%   Builder's choices: a document that is not a placing relation and
%   points at two linked sessions is written to the dataset's database,
%   since it belongs to no one folder (a placing relation goes with its
%   parent); a document that points
%   only at dataset-level documents stays in the dataset's database even
%   when the dataset's session index would list it in a linked session (it
%   names nothing a folder holds). An entity with no edges and no placing
%   relation among DOCS is dataset-level.
%
%   REPORT (the denominator first): documents (numel(DOCS)), sessions
%   (numel(SESSIONS)), to_folders (how many have a linked session),
%   ambiguous (how many point at more than one), reads (holds calls).
%
%   See also ndi.dataset/database_add, ndi.v2.writer.run, ndi.v2.placingNodes.

arguments
    docs
    sessions struct
    placing = {}
end
if ~iscell(docs)
    docs = {docs};
end
n = numel(docs);
homes = repmat({''}, 1, n);
report = struct('documents', n, 'sessions', numel(sessions), 'to_folders', 0, ...
    'ambiguous', 0, 'reads', 0);
if n == 0 || isempty(sessions)
    return;
end
sessionIds = cellfun(@char, {sessions.id}, 'UniformOutput', false);
ids = cell(1, n);
targets = cell(1, n);
isPlacing = false(1, n);
isSameAs = false(1, n);
parents = cell(1, n);
children = cell(1, n);
for k = 1:n
    p = ndi.v2.props(docs{k});
    ids{k} = char(did2.document.idOf(p));
    targets{k} = allTargets(p);
    isSameAs(k) = sameAsRelation(p);
    r = relationBlock(p);
    if ~isempty(r) && isfield(r, 'relation') && isstruct(r.relation) && isfield(r.relation, 'node') ...
            && any(strcmp(strtrim(char(r.relation.node)), placing))
        isPlacing(k) = true;
        parents{k} = ndi.vintage.edgeTargets(p, 'parent_id');
        children{k} = ndi.vintage.edgeTargets(p, 'child_id');
    end
end
memo = containers.Map('KeyType', 'char', 'ValueType', 'any');
sets = repmat({cell(1, 0)}, 1, n);
for k = 1:n
    % a linked session's own entity is in its folder
    if any(strcmp(ids{k}, sessionIds))
        sets{k} = {ids{k}};
    end
end
changed = true;
while changed
    changed = false;
    for k = 1:n
        if isPlacing(k)
            from = parents{k};
        else
            from = targets{k};
        end
        s = sets{k};
        for t = 1:numel(from)
            s = union(s, sessionsOf(from{t}), 'stable');
        end
        if numel(s) > numel(sets{k})
            sets{k} = s;
            changed = true;
        end
        if isPlacing(k) && ~isempty(sets{k})
            for c = 1:numel(children{k})
                j = find(strcmp(ids, children{k}{c}));
                for jj = j
                    u = union(sets{jj}, sets{k}, 'stable');
                    if numel(u) > numel(sets{jj})
                        sets{jj} = u;
                        changed = true;
                    end
                end
            end
        end
    end
end
for k = 1:n
    s = sets{k};
    if isSameAs(k)
        continue;   % T18: stored in the dataset's database
    end
    if isscalar(s)
        homes{k} = s{1};
        report.to_folders = report.to_folders + 1;
    elseif numel(s) > 1
        report.ambiguous = report.ambiguous + 1;
    end
end

    function out = sessionsOf(tid)
        % the linked sessions target TID belongs to, as known now (its
        % variables are named so that none is shared with the parent's)
        if any(strcmp(tid, sessionIds))
            out = {tid};
            return;
        end
        inBatch = find(strcmp(ids, tid));
        out = cell(1, 0);
        for qb = inBatch
            out = union(out, sets{qb}, 'stable');
        end
        if ~isempty(out)
            return;
        end
        if isKey(memo, tid)
            out = memo(tid);
            return;
        end
        for qm = 1:numel(sessions)
            report.reads = report.reads + 1;
            if sessions(qm).holds(tid)
                out{end+1} = sessionIds{qm}; %#ok<AGROW>
            end
        end
        memo(tid) = out;
    end
end

function ids = allTargets(p)
% the id every depends_on entry names (document_id, value or id)
ids = {};
if ~isfield(p, 'depends_on') || isempty(p.depends_on)
    return;
end
dep = p.depends_on;
if isstruct(dep), dep = num2cell(dep); end
for k = 1:numel(dep)
    e = dep{k};
    if ~isstruct(e)
        continue;
    end
    v = '';
    if isfield(e, 'document_id'), v = e.document_id;
    elseif isfield(e, 'value'), v = e.value;
    elseif isfield(e, 'id'), v = e.id;
    end
    if (ischar(v) || (isstring(v) && isscalar(v))) && ~isempty(char(v))
        ids{end+1} = char(v); %#ok<AGROW>
    end
end
ids = unique(ids, 'stable');
end

function r = relationBlock(p)
% the directed_relation block of a relation document ([] for anything else)
r = [];
if ~isfield(p, 'document_class') || ~isstruct(p.document_class) ...
        || ~strcmp(char(p.document_class.class_name), 'directed_relation')
    return;
end
try
    r = did2.document.blockOf(p, 'directed_relation');
catch
    r = [];
end
if ~isstruct(r)
    r = [];
end
end

function tf = sameAsRelation(p)
% an undirected relation whose relation is `sameAs` (same_as), by node
% (Jess Haley 2026-10-22 [vocabulary nodes] L1)
tf = false;
if ~isfield(p, 'document_class') || ~isstruct(p.document_class) ...
        || ~strcmp(char(p.document_class.class_name), 'undirected_relation')
    return;
end
tf = ndi.v2.vocabIs('relation', ndi.v2.blockOf(p, 'undirected_relation', 'relation', ''), 'same_as');
end
