function [sessionIds, counts, total] = statedSessionCensus(db)
%STATEDSESSIONCENSUS Documents per session, by stated membership, in one v2 database.
%
%   [SESSIONIDS, COUNTS, TOTAL] = ndi.setup.V2.statedSessionCensus(DB)
%   reads DB (a did2.database.sqlitedb) and returns, for each session id in
%   its session index, the number of distinct documents that are members of
%   it; the documents that are members of no session are counted under ''.
%   SESSIONIDS is a cellstr (row), COUNTS a double row, TOTAL the number of
%   documents read (the denominator).
%
%   Where membership is stated (ndi.v2.sessionIsStated; did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [session membership is stated, not stored]) a v2 document
%   stores no session id, so a census by documents.session_id or by the
%   `session_id` edge would put every v2 document under ''. A document
%   stated to belong to several sessions (a supporting document several
%   sessions use, a relation that falls back to all its ends' sessions) is
%   counted once in each, so the counts can add up to more than TOTAL.
%
%   Used by ndi.setup.V2.createDataset (its documents.bySession census) and
%   ndi.setup.conv.haley.verifyDataset (its census check), so the two count
%   the same way.
%
%   See also ndi.v2.sessionMembers, ndi.v2.sessionIsStated.

arguments
    db (1,1) did2.database.sqlitedb
end

rows = db.sessionMembership();
docIds = db.allIds();
docIds = reshape(cellstr(docIds), 1, []);
total = numel(docIds);
sids = {};
dids = {};
if ~isempty(rows)
    % one row per (session, document, via): count each (session, document) once
    sep = char(31);
    pairs = unique(cellfun(@(a, b) [a sep b], {rows.session_id}, {rows.document_id}, ...
        'UniformOutput', false));
    at = cellfun(@(p) find(p == sep, 1), pairs);
    sids = arrayfun(@(k) pairs{k}(1:at(k) - 1), 1:numel(pairs), 'UniformOutput', false);
    dids = arrayfun(@(k) pairs{k}(at(k) + 1:end), 1:numel(pairs), 'UniformOutput', false);
end
nNone = numel(setdiff(docIds, dids));
[sessionIds, ~, j] = unique(sids);
sessionIds = reshape(sessionIds, 1, []);
counts = reshape(accumarray(j(:), 1, [numel(sessionIds), 1]), 1, []);
if nNone > 0
    sessionIds = [{''}, sessionIds];
    counts = [nNone, counts];
end
end
