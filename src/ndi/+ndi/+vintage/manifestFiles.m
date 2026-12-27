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
%   A manifest with neither (an empty `file_paths` is left out) gives just
%   {'epochid://<EPOCHID>'}.
%
%   THE OTHER SHAPE. `ingestion_manifest` retires (Decided by Jess Haley,
%   2026-12-27 [files belong to the data they hold], did-schema#655): an
%   epoch's files become bodies of the data they hold, read by
%   ndi.vintage.heldEpochs (epoch -> time references -> observations ->
%   bodies). ndi.file.navigator/selectfilegroups reads both: an epoch a
%   manifest lists through this function, as before, and an epoch with no
%   manifest through its bodies, until VH-Lab/DID-matlab#741 stops writing
%   the manifest.
%
%   See also ndi.vintage.ingestedEpochs, ndi.file.navigator.isingested,
%   ndi.vintage.heldEpochs.

arguments
    p
    epochId {mustBeText} = ''
end

ABSENT = struct('manifestFilesAbsent', true);   % a value no manifest holds
old = ABSENT;
if ~ndi.v2.isFlatDocument(p)
    % the old name `files` is read only in a nested document: in a flat one
    % the top-level `files` is the document's own file list, the envelope
    % key the manifest's list was renamed away from (did-schema #523,
    % [manifest file list is file_paths]; did-schema #414)
    old = ndi.v2.blockOf(p, 'ingestion_manifest', 'files', ABSENT);
end
if ~isequal(old, ABSENT) && ~isempty(old)
    files = asCellstr(old);
    return;
end
% `file_paths`, or no list at all: a manifest whose v1 list held only the
% 'epochid://' entry has an empty file_paths, which the builder leaves out,
% so the leading entry is restored whenever `files` is not stated
paths = asCellstr(ndi.v2.blockOf(p, 'ingestion_manifest', 'file_paths', {}));
files = [{['epochid://' char(epochId)]}; paths(:)];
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
