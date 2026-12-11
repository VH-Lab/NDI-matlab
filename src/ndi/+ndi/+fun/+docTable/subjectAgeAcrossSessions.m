function T = subjectAgeAcrossSessions(sessions)
% SUBJECTAGEACROSSSESSIONS - The subjects of several sessions, with their ages
%
% T = ndi.fun.docTable.subjectAgeAcrossSessions(SESSIONS)
%
% SESSIONS is an ndi.dataset or a cell array of ndi.session objects (see
% ndi.fun.dataset.sessions). T has one row for
% each subject of each session: the variables of
% ndi.fun.docTable.subjectAge plus 'sessionIndex' (the index in SESSIONS),
% 'sessionName' (the reference of the session) and 'sessionId'.

    arguments
        sessions
    end

    sessions = ndi.fun.dataset.sessions(sessions);
    parts = cell(numel(sessions), 1);
    for i = 1:numel(sessions)
        t = ndi.fun.docTable.subjectAge(sessions{i});
        name = ndi.fun.session.name(sessions{i});
        t.sessionIndex = repmat(i, height(t), 1);
        t.sessionName = repmat(string(name), height(t), 1);
        t.sessionId = repmat(string(sessions{i}.id()), height(t), 1);
        parts{i} = t;
    end
    T = vertcat(parts{:});
end
