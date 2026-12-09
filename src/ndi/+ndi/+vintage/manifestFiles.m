function files = manifestFiles(p, epochId)
%MANIFESTFILES The file list of a migrated ingestion_manifest, as v1 kept it.
%
%   FILES = ndi.vintage.manifestFiles(P, EPOCHID) reads the file list of the
%   ingestion_manifest whose document properties are P, in either layout
%   (ndi.v2.blockOf), under either field name:
%     - `file_paths` (Decided by Jess Haley, 2026-12-01 [manifest file list is
%       file_paths], did-schema did_v2_go_forward_class_audit.md,
%       Waltham-Data-Science/did-schema#414): the files' original paths at
%       ingestion, WITHOUT v1's leading 'epochid://<epoch_id>' entry, which
%       repeats `epoch_id`. "NDI's reader restores it in memory": FILES is
%       {'epochid://<EPOCHID>'; <file_paths>}, so ndi.file.navigator.isingested
%       and ingestedfiles_epochid read it as they read a v1 list;
%     - `files` (before the rename): returned as stored.
%   A manifest with neither gives {}.
%
%   See also ndi.vintage.ingestedEpochs, ndi.file.navigator.isingested.

arguments
    p
    epochId {mustBeText} = ''
end

ABSENT = struct('manifestFilesAbsent', true);   % a value no manifest holds
paths = ndi.v2.blockOf(p, 'ingestion_manifest', 'file_paths', ABSENT);
if ~isequal(paths, ABSENT)
    paths = asCellstr(paths);
    files = [{['epochid://' char(epochId)]}; paths(:)];
    return;
end
files = asCellstr(ndi.v2.blockOf(p, 'ingestion_manifest', 'files', {}));
end

function c = asCellstr(v)
if isempty(v)
    c = {};
elseif ischar(v) || (isstring(v) && isscalar(v))
    c = {char(v)};
elseif isstring(v)
    c = cellstr(v(:));
elseif iscell(v)
    c = cellfun(@char, v(:), 'UniformOutput', false);
else
    c = {};
end
c = c(:);
end
