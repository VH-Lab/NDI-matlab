function report = ledgerBodySessions(docs)
%LEDGERBODYSESSIONS Hand this run's body sessions to DID-matlab's ledger.
%
%   REPORT = ndi.migrate.internal.ledgerBodySessions(DOCS) notes, in
%   did2.convert.sessionLedger, the session this ndi.migrate.local run
%   recorded (ndi.migrate.internal.bodySessions) for each document of DOCS
%   (a cell of did2.document or body structs) that DID-matlab's ledger holds
%   no session for. A session the ledger already holds is never replaced.
%
%   WHY. Where membership is stated (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [session membership is stated, not stored]) a v2 body carries
%   no session id. did2.convert.migrationRecord splits a run of two or more
%   sessions and no dataset into one record per session ([one migration
%   document per dataset], Jess Haley, 2026-11-03), and reads each document's
%   session from DID-matlab's ledger. NDI's second pass builds its own bodies
%   (ndi.migrate.internal.etaShape, through withSessionId) and records their
%   sessions only in this run's map, so a document the second pass minted
%   belonged to no session there and the record stopped with
%   did2:convert:migrationAnchor. Seen on every Soph read-speed shard without
%   the dataset (NDI-matlab run 50474569918, shards 1-5): the first such
%   document was each shard's region part (a `tissue` entity
%   ndi.migrate.internal.pathSPromotion mints through regionPartBodies).
%   Before the flat switch the body stored its session_id and the record
%   read it there.
%
%   Nothing is written into a document: the ledger is the migration's own
%   transient note (did2.convert.sessionLedger). Outside a run, where
%   membership is not stated, or with no DID-matlab ledger on the path,
%   nothing is noted.
%
%   REPORT (the denominator first):
%     documents        numel(DOCS)
%     noted            documents whose session was handed to the ledger
%     already_noted    documents the ledger already held a session for
%     no_session       documents this run's map holds no session for either
%     ran              false when nothing could be noted (see above)
%
%   See also: ndi.migrate.internal.bodySessions, did2.convert.sessionLedger,
%   did2.convert.migrationRecord.

report = struct('documents', numel(docs), 'noted', 0, 'already_noted', 0, ...
    'no_session', 0, 'ran', false);
if isempty(docs) || ~ndi.migrate.internal.bodySessions('active') ...
        || ~ndi.migrate.internal.bodySessions('stated') ...
        || isempty(which('did2.convert.sessionLedger'))
    return;
end
report.ran = true;
map = ndi.migrate.internal.bodySessions('snapshot');
if ~iscell(docs)
    docs = num2cell(docs);
end
for k = 1:numel(docs)
    id = '';
    try
        id = char(did2.document.idOf(docs{k}));
    catch
    end
    if isempty(id)
        report.no_session = report.no_session + 1;
        continue;
    end
    if ~isempty(did2.convert.sessionLedger('lookup', id))
        report.already_noted = report.already_noted + 1;
        continue;
    end
    if isKey(map, id) && ~isempty(map(id))
        did2.convert.sessionLedger('record', id, map(id));
        report.noted = report.noted + 1;
    else
        report.no_session = report.no_session + 1;
    end
end
end
