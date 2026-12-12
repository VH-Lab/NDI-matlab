function relpaths = sessionFiles(root, options)
%SESSIONFILES The files under a session folder, as '/'-separated relative paths.
%
%   RELPATHS = ndi.file.pattern.sessionFiles(ROOT) lists every regular file
%   under the folder ROOT, at any depth, as a sorted column cell array of
%   paths relative to ROOT written with '/' separators. Hidden folders are
%   not entered and hidden files are not listed (ndi.file.pattern.isHidden),
%   as v1's findfilegroups does not enter them.
%
%   ndi.file.pattern.sessionFiles(ROOT, 'MaxDepth', D) enters at most D
%   levels of subfolders (default Inf; 0 lists ROOT's own files only).
%
%   See also ndi.file.pattern.stemGroups, ndi.file.pattern.epochFileGroups.

arguments
    root {mustBeTextScalar}
    options.MaxDepth (1,1) double = Inf
end

relpaths = walk(char(root), '', options.MaxDepth);
relpaths = sort(relpaths(:));
end

function out = walk(root, prefix, depthLeft)
out = {};
d = dir(fullfile(root, strrep(prefix, '/', filesep)));
for i = 1:numel(d)
    name = d(i).name;
    if isempty(name) || name(1) == '.'
        continue;   % '.', '..', hidden files and hidden folders
    end
    if isempty(prefix)
        rel = name;
    else
        rel = [prefix '/' name];
    end
    if d(i).isdir
        if depthLeft >= 1
            out = [out; walk(root, rel, depthLeft - 1)]; %#ok<AGROW>
        end
    else
        out{end+1, 1} = rel; %#ok<AGROW>
    end
end
end
