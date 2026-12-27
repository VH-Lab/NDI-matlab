function [rels, report] = sessionParticipation(docs, sessionId, options)
%SESSIONPARTICIPATION The "participates in" relations a session's subjects and rigs need, where membership is stated.
%
%   [RELS, REPORT] = ndi.setup.V2.sessionParticipation(DOCS, SESSIONID) is
%   {} on a schema that stores the session (did-schema `main`: each
%   document's own session_id edge says it). Where membership is stated
%   (ndi.v2.sessionIsStated: the flat root declares no session_id), it is
%   one `directed_relation` ENTITY -"participates in" (RO:0000056)-> the
%   session entity, whose id IS SESSIONID, for each of
%     * a SUBJECT among DOCS: an entity whose type is organism or culture
%       (did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by
%       Jess Haley, 2026-12-11 [every subject states its session]: "every
%       subject entity (an organism or a culture, as [getsubjects is
%       organisms and cultures] reads "subject") has one relation document
%       per session it belongs to ... NDI writes it whenever a subject is
%       added to a session");
%     * a RIG among DOCS: the device an "epoch file format" assertion among
%       DOCS is about ([every rig states its session], Jess Haley,
%       2026-12-11: "NDI writes it when a rig is added to a session"; [DAQ
%       setup is statements about the rig], 2026-12-10). No configuration
%       names a rig: that shape is gone (2026-12-15 [configuration shape
%       removed]). Probes and elements are not covered.
%   DOCS is a cell of ndi.document, did2.document or structs being written
%   into the session SESSIONID. The session index (DID-matlab
%   did2.database.deriveSessionMembership, VIA participates_in) reads the
%   relation, so the session's searches (member_of_session), and with them
%   getsubjects, find the subject or rig even when no interaction names it.
%
%   SIBLINGS FIRST: written only where DID-matlab's migration writes it too
%   (did2.convert.writesParticipation: membership is stated AND the loaded
%   schema's binding registry has the "participates in" row), so nothing
%   is written before did-schema registers the relation. A DID-matlab
%   without that function writes none.
%
%   NONE IS WRITTEN TWICE. Each relation's id is derived from the entity and
%   the session (did2.convert.mintId(['participates in|' SESSIONID],
%   ENTITYID)), as DID-matlab's migration derives it
%   (+migrators_j/private/jParticipatesIn), so a relation already among
%   DOCS (a migrated one included) is recognised by its id, as is one already
%   in the database (OPTIONS.Exists). A relation of this kind among DOCS
%   with another id, for the same entity and session, also counts.
%
%   A relation of this kind already STORED with another id, for the same
%   entity and session, counts too (OPTIONS.Stored): the v2 writer derives
%   a participation's id its own way. A LINKED session opened through its
%   dataset passes checks that read both its folder's database and the
%   dataset's (did-schema did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-27 [the participation check reads both databases]:
%   "before a participation is written, the check for an existing one reads
%   both the session's folder database and the dataset's database, so the
%   linked view never shows one subject twice"; VH-Lab/NDI-matlab#1477).
%
%   Options:
%     Exists   function handle TF = F(ID): is a document of that id already
%              in the database (default: none is)
%     Stored   function handle DOCS = F(ENTITYID): the stored documents
%              (ndi.document, did2.document or property structs) whose
%              child_id edge names ENTITYID; a `participates in` among them
%              whose parent_id is SESSIONID counts as stated (default: none)
%
%   REPORT (the denominator first): documents (numel(DOCS)), subjects, rigs,
%   already_stated (found among DOCS or in the database), written.
%
%   See also ndi.setup.V2.epochSessionLink, ndi.session/database_add,
%   ndi.setup.V2.createSession.

arguments
    docs
    sessionId (1,:) char
    options.Exists = []
    options.Stored = []
end
if ~iscell(docs)
    docs = {docs};
end
rels = {};
report = struct('documents', numel(docs), 'subjects', 0, 'rigs', 0, ...
    'already_stated', 0, 'written', 0);
if isempty(sessionId) || isempty(docs) || ~writes()
    return;
end
ids = cell(1, numel(docs));
want = {};
stated = {};   % 'child|parent' of the participates_in relations among DOCS
for k = 1:numel(docs)
    p = ndi.v2.props(docs{k});
    ids{k} = char(did2.document.idOf(p));
    if ~isfield(p, 'document_class') || ~isstruct(p.document_class)
        continue;
    end
    cls = char(p.document_class.class_name);
    if strcmp(cls, 'directed_relation')
        stated = [stated, participationPairs(p)]; %#ok<AGROW>
        continue;
    end
    if strcmp(cls, 'entity')
        h = ndi.v2.vocabHandle('entity_type', did2.document.entityTypeOf(p));
        if any(strcmp(h, {'organism', 'culture'}))
            want{end+1} = ids{k}; %#ok<AGROW>
            report.subjects = report.subjects + 1;
        end
    elseif strcmp(cls, 'assertion') && contains(jsonencode(p), 'EMPTY:0000548')
        % a rig is the device its "epoch file format" assertions are about
        % ([DAQ setup is statements about the rig], Jess Haley, 2026-12-10)
        dev = ndi.vintage.edgeTargets(p, 'entity_id');
        dev = dev(~ismember(dev, want));
        want = [want, dev]; %#ok<AGROW>
        report.rigs = report.rigs + numel(dev);
    end
end
want = unique(want, 'stable');
for k = 1:numel(want)
    entityId = want{k};
    relId = did2.convert.mintId(['participates in|' sessionId], entityId);
    if any(strcmp(stated, [entityId '|' sessionId])) || any(strcmp(ids, relId)) ...
            || (~isempty(options.Exists) && options.Exists(relId)) ...
            || storedParticipation(options.Stored, entityId, sessionId)
        report.already_stated = report.already_stated + 1;
        continue;
    end
    rels{end+1} = did2.build.directedRelation(entityId, sessionId, ...
        did2.build.term('RO:0000056', 'participates in'), ...
        'Id', relId, 'SessionId', sessionId); %#ok<AGROW>
end
report.written = numel(rels);
end

% -----------------------------------------------------------------------------
function pairs = participationPairs(p)
%PARTICIPATIONPAIRS 'child|parent' of a `participates in` relation P ({} for any other)
pairs = {};
if ~isfield(p, 'document_class') || ~isstruct(p.document_class) ...
        || ~strcmp(char(p.document_class.class_name), 'directed_relation')
    return;
end
r = did2.document.blockOf(p, 'directed_relation');
if isstruct(r) && isfield(r, 'relation') ...
        && strcmp(ndi.v2.vocabHandle('relation', r.relation), 'participates_in')
    c = ndi.vintage.edgeTargets(p, 'child_id');
    q = ndi.vintage.edgeTargets(p, 'parent_id');
    for i = 1:numel(c)
        for j = 1:numel(q)
            pairs{end+1} = [c{i} '|' q{j}]; %#ok<AGROW>
        end
    end
end
end

function tf = storedParticipation(stored, entityId, sessionId)
%STOREDPARTICIPATION Is a `participates in` ENTITYID -> SESSIONID stored, whatever its id?
tf = false;
if isempty(stored)
    return;
end
docs = stored(entityId);
if ~iscell(docs)
    docs = num2cell(docs);
end
for k = 1:numel(docs)
    if any(strcmp(participationPairs(ndi.v2.props(docs{k})), [entityId '|' sessionId]))
        tf = true;
        return;
    end
end
end

% -----------------------------------------------------------------------------
function tf = writes()
%WRITES Does the loaded schema state membership and bind the relation?
tf = false;
if ~ndi.v2.sessionIsStated()
    return;
end
try
    tf = did2.convert.writesParticipation();
catch
    tf = false;   % a DID-matlab without it
end
end
