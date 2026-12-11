function [groups, stems] = epochFileGroups(root, patterns)
%EPOCHFILEGROUPS The epochs' files on disk under a session folder, by equal stems.
%
%   [GROUPS, STEMS] = ndi.file.pattern.epochFileGroups(ROOT, PATTERNS) lists
%   the files under the session folder ROOT (ndi.file.pattern.sessionFiles)
%   and groups them into epochs with ndi.file.pattern.stemGroups. GROUPS is a
%   column cell array, one cell per epoch, each a column cellstr of absolute
%   file paths ordered by relative path name, the shape a navigator's
%   selectfilegroups_disk returns; STEMS is a column cellstr of each epoch's
%   stem.
%
%   See also ndi.file.pattern.stemGroups, ndi.file.pattern.sessionFiles.

arguments
    root {mustBeTextScalar}
    patterns
end

groups = {};
stems = {};
if ~isfolder(root)
    return;
end
epochs = ndi.file.pattern.stemGroups(ndi.file.pattern.sessionFiles(root), patterns);
groups = cell(numel(epochs), 1);
stems = cell(numel(epochs), 1);
for i = 1:numel(epochs)
    groups{i} = cellfun(@(r) fullfile(char(root), strrep(r, '/', filesep)), ...
        epochs(i).files, 'UniformOutput', false);
    stems{i} = epochs(i).stem;
end
end
