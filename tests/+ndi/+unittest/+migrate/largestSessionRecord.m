function [doc, sessionId] = largestSessionRecord(bodies, dstPath)
%LARGESTSESSIONRECORD The record of the session holding the most documents.
%
%   [DOC, SESSIONID] = ndi.unittest.migrate.largestSessionRecord(BODIES)
%   [DOC, SESSIONID] = ndi.unittest.migrate.largestSessionRecord(BODIES, DSTPATH)
%
%   did-schema #88 (T1): a session's record is an `entity` of type session
%   whose base.id IS the session id, and every document names it through its
%   `session_id` edge. A dataset's own session is the dataset (DID-matlab
%   resolveDatasetEntities, 81c78b1: "a dataset's own session is the
%   dataset"), so its record is the entity of type dataset on that id. Before
%   #88 the record was a `session` document and the id was base.session_id;
%   both shapes are read. DOC is [] when no record is found.
%
%   Where membership is STATED (did-schema docs/plans/
%   did_v2_go_forward_class_audit.md, Decided by Jess Haley, 2026-11-30
%   [session membership is stated, not stored]; the flat switch, did-schema
%   #414) a migrated body stores no session id, so counting by the bodies
%   finds none. Then, given DSTPATH (the migrated did2 sqlite database the
%   bodies were read from), the counts are the database's session index
%   (did2.database.sqlitedb/sessionMembers). Counts read from neither are an
%   error, never a silent pick of the first record.

if nargin < 2
    dstPath = '';
end
counts = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(bodies)
    sid = sessionOf(bodies{k});
    if isempty(sid); continue; end
    if isKey(counts, sid); counts(sid) = counts(sid) + 1; else; counts(sid) = 1; end
end
if counts.Count == 0 && ~isempty(dstPath)
    counts = indexCounts(bodies, dstPath);
end
doc = []; sessionId = ''; best = -1;
for k = 1:numel(bodies)
    b = bodies{k};
    [isRecord, sid] = recordOf(b);
    if ~isRecord; continue; end
    if counts.Count == 0
        error('ndi:test:noSessionCounts', ['no migrated document names a session ' ...
            'and no session index was read (pass the destination database)']);
    end
    n = 0;
    if isKey(counts, sid); n = counts(sid); end
    if n > best
        best = n; doc = b; sessionId = sid;
    end
end
end

function [tf, sid] = recordOf(b)
tf = false; sid = '';
if ~isstruct(b) || ~isfield(b, 'document_class'); return; end
cn = b.document_class.class_name;
t = ndi.v2.blockOf(b, 'entity', 'type', []);   % either layout
if strcmp(cn, 'entity') && isstruct(t) && isfield(t, 'name') ...
        && any(ndi.v2.vocabIs('entity_type', t, {'session', 'dataset'}))
    tf = true; sid = char(ndi.document.idOf(b));
elseif strcmp(cn, 'session') && isfield(b, 'base') && isfield(b.base, 'session_id')
    tf = true; sid = char(b.base.session_id);
end
end

function counts = indexCounts(bodies, dstPath)
% each session or dataset record's member count, from the destination's
% session index (stated membership)
counts = containers.Map('KeyType', 'char', 'ValueType', 'double');
db = did2.database.sqlitedb(dstPath);
cleanup = onCleanup(@() db.close()); %#ok<NASGU>
for k = 1:numel(bodies)
    [isRecord, sid] = recordOf(bodies{k});
    if isRecord && ~isempty(sid) && ~isKey(counts, sid)
        counts(sid) = numel(db.sessionMembers(sid));
    end
end
end

function sid = sessionOf(b)
sid = '';
if ~isstruct(b); return; end
if isfield(b, 'depends_on') && isstruct(b.depends_on)
    for k = 1:numel(b.depends_on)
        d = b.depends_on(k);
        if strcmp(d.name, 'session_id')
            if isfield(d, 'value') && ~isempty(d.value); sid = char(d.value);
            elseif isfield(d, 'document_id'); sid = char(d.document_id); end
            return;
        end
    end
end
if isfield(b, 'base') && isfield(b.base, 'session_id') && ischar(b.base.session_id)
    sid = b.base.session_id;
end
end
