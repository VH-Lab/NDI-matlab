function sessions = sessions(D)
% SESSIONS - Open every session of an NDI dataset
%
% SESSIONS = ndi.fun.dataset.sessions(D)
%
% Returns a cell array with the ndi.session of each session of the
% ndi.dataset D, in the order of D.session_list(). If D is already a cell
% array of ndi.session objects, it is returned as it is.

    arguments
        D
    end

    if iscell(D)
        sessions = D;
        return;
    end
    if ~isa(D, 'ndi.dataset')
        error('ndi:fun:dataset:sessions:NotADataset', ...
            'Expected an ndi.dataset or a cell array of ndi.session objects.');
    end
    [~, idList] = D.session_list();
    sessions = cell(1, numel(idList));
    for i = 1:numel(idList)
        sessions{i} = D.open_session(idList{i});
    end
end
