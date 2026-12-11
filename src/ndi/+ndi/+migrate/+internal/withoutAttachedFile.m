function [files, dropped] = withoutAttachedFile(files, name)
%WITHOUTATTACHEDFILE A v1 `files` block without the attached file NAME.
%
%   [FILES, DROPPED] = ndi.migrate.internal.withoutAttachedFile(FILES, NAME)
%   removes NAME from FILES.file_list and its entry from FILES.file_info.
%   DROPPED is true when NAME was there. FILES is [] when NAME was the only
%   file. Used for presentation_time.bin once every field of it is a
%   statement ([presentation file decoded], Jess Haley, 2026-12-11;
%   ndi.migrate.internal.stimulusPresentationToItem carryFiles, and
%   ndi.migrate.local after the stimulator's event observations are written).

arguments
    files
    name (1,:) char
end

dropped = false;
if ~isstruct(files) || ~isscalar(files) || ~isfield(files, 'file_list')
    return;
end
list = cellstr(files.file_list);
keep = ~strcmp(list, name);
if all(keep)
    return;
end
dropped = true;
if ~any(keep)
    files = [];
    return;
end
files.file_list = list(keep);
if isfield(files, 'file_info') && isstruct(files.file_info)
    info = files.file_info;
    files.file_info = info(~strcmp({info.name}, name));
end
end
