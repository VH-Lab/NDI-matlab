function name = name(S)
% NAME - A short name for an NDI session
%
% NAME = ndi.fun.session.name(S)
%
% Returns the reference of the ndi.session S. If it has none, the name of
% its folder is returned. (The folder is not used first because the
% sessions of a dataset all report the folder of the dataset.)

    arguments
        S (1,1)
    end

    name = '';
    try
        name = char(S.reference);
    catch
    end
    if isempty(name)
        [~, name] = fileparts(S.getpath());
    end
end
