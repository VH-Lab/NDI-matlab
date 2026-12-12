function documents = linkedSessionCensus(documents, T)
%LINKEDSESSIONCENSUS The import's own census, with its linked session folders, where membership is stated.
%
%   createDataset counts the documents it writes by class (the linked
%   sessions' own documents included, as 'External') and, where membership is
%   stated, per session from the DATASET database's session index only. Each
%   linked session's folder is written after it, by createSession, which also
%   writes each subject's and rig's "participates in" (RO:0000056) relation
%   to the session (ndi.setup.V2.sessionParticipation; did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11
%   [every subject states its session], [every rig states its session]).
%   Here those relations are added to the class counts (the same call
%   createSession makes, on the same documents: the same ids), and each
%   folder's documents to the per-session counts, from that folder's session
%   index (ndi.setup.V2.statedSessionCensus, as ndi.setup.conv.haley.verifyDataset
%   counts every database of the dataset: a document of several sessions in
%   each, of none under '').
%
%   DOCUMENTS = ndi.setup.V2.linkedSessionCensus(DOCUMENTS, T): DOCUMENTS is
%   createDataset's report.documents (byClass, bySession), T the session table
%   the folders were written from by ndi.setup.V2.makeSessions (its `path`,
%   `session_id` and `documents` columns). Called by ndi.setup.V2.writeDataset
%   and by an import that writes the folders itself, where membership is
%   stated; nothing changes elsewhere.
arguments
    documents struct
    T table
end
added = {};
sids = {};
counts = [];
for k = 1:height(T)
    sid = char(cellOf(T, 'session_id', k));
    docs = cellOf(T, 'documents', k);
    if isempty(docs); docs = {}; end
    rels = ndi.setup.V2.sessionParticipation(reshape(docs, 1, []), sid);
    for r = 1:numel(rels)
        p = ndi.v2.props(rels{r});
        added{end+1} = char(p.document_class.class_name); %#ok<AGROW>
    end
    dbFile = fullfile(char(cellOf(T, 'path', k)), '.ndi', ...
        ndi.database.implementations.database.did2sqlite.DEFAULTFILENAME());
    if ~isfile(dbFile)
        continue;
    end
    db = did2.database.sqlitedb(dbFile);
    [bs, bn] = ndi.setup.V2.statedSessionCensus(db);
    db.close();
    sids = [sids, reshape(bs, 1, [])]; %#ok<AGROW>
    counts = [counts, reshape(double(bn), 1, [])]; %#ok<AGROW>
end
byClass = documents.byClass;
for k = 1:numel(added)
    at = strcmp(cellstr(string(byClass.class)), added{k});
    if any(at)
        byClass.GroupCount(at) = byClass.GroupCount(at) + 1;
    else
        byClass = [byClass; table({added{k}}, 1, ...
            'VariableNames', {'class', 'GroupCount'})]; %#ok<AGROW>
    end
end
documents.byClass = byClass;
bySession = documents.bySession;
for k = 1:numel(sids)
    at = strcmp(cellstr(string(bySession.session_id)), sids{k});
    if any(at)
        bySession.GroupCount(at) = bySession.GroupCount(at) + counts(k);
    else
        bySession = [bySession; table({sids{k}}, counts(k), ...
            'VariableNames', {'session_id', 'GroupCount'})]; %#ok<AGROW>
    end
end
documents.bySession = bySession;
end


function v = cellOf(T, var, k)
% row K of T's column VAR, unwrapped from its table cell ('' when absent)
arguments
    T table
    var (1,:) char
    k (1,1) double
end
v = '';
if ~ismember(var, T.Properties.VariableNames)
    return;
end
v = T.(var)(k);
if iscell(v)
    v = v{1};
end
end
