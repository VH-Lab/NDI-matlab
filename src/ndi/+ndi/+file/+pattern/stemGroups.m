function [epochs, unstemmed] = stemGroups(relpaths, patterns)
%STEMGROUPS Group a session's files into epochs by equal stems.
%
%   [EPOCHS, UNSTEMMED] = ndi.file.pattern.stemGroups(RELPATHS, PATTERNS)
%   is NDI's one stem grouping routine. RELPATHS is a cell array of file
%   paths relative to the session folder, written with '/' separators (see
%   ndi.file.pattern.sessionFiles); PATTERNS is a cell array of a rig's file
%   patterns, one per kind of file its epochs contain (I-Regexp, at most one
%   pair of parentheses).
%
%   Each path is matched against each pattern (ndi.file.pattern.fullMatch).
%   A path in a hidden folder, or a hidden file, is never matched
%   (ndi.file.pattern.isHidden). Files whose captured stems are equal form
%   one epoch, and within an epoch the files are ordered by path name.
%
%   EPOCHS is a struct array, one element per epoch, ordered by stem, with
%   fields
%     stem    the captured stem (char)
%     files   column cellstr: the epoch's files, sorted, each once
%     kinds   column cell: for each file, the indexes into PATTERNS of the
%             patterns it matched
%   A stem forms an epoch only when every pattern that has a stem matched at
%   least one file with that stem.
%
%   UNSTEMMED is a struct array, one element per pattern with no stem, with
%   fields `pattern` (its index into PATTERNS) and `files` (sorted cellstr of
%   the paths it matched). These files are not placed in any epoch.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md:
%   Decided by Jess Haley, 2026-12-11 [epochs are equal stems]: "Files whose
%   captured stems are equal form one epoch; within an epoch files are
%   ordered by path name." Build pending: "NDI-matlab (one stem grouping
%   routine)".
%   Decided by Jess Haley, 2026-12-11 [rig file questions settled]: no
%   "optional file" rule is added.
%
%   Proposed (not decided), recorded in the build report: (a) a stem whose
%   files do not cover every stemmed pattern is not an epoch, as v1's
%   findfilegroups requires every pattern to match (no optional file kind);
%   (b) files of a pattern with no stem are returned apart, in UNSTEMMED,
%   because no decision says which epochs they belong to.
%
%   See also ndi.file.pattern.fullMatch, ndi.file.pattern.sessionFiles.

arguments
    relpaths
    patterns
end

if ischar(patterns) || (isstring(patterns) && isscalar(patterns))
    patterns = {char(patterns)};
end
if isstring(relpaths)
    relpaths = cellstr(relpaths);
end
relpaths = relpaths(:);
keep = ~ndi.file.pattern.isHidden(relpaths);
relpaths = relpaths(keep);

nP = numel(patterns);
stemmed = false(1, nP);
hit = false(numel(relpaths), nP);
stems = cell(numel(relpaths), nP);
for k = 1:nP
    stemmed(k) = ndi.file.pattern.hasStem(patterns{k});
    [hit(:, k), stems(:, k)] = ndi.file.pattern.fullMatch(relpaths, patterns{k});
end

unstemmed = struct('pattern', {}, 'files', {});
for k = find(~stemmed)
    unstemmed(end+1).pattern = k; %#ok<AGROW>
    unstemmed(end).files = sort(relpaths(hit(:, k)));
end

epochs = struct('stem', {}, 'files', {}, 'kinds', {});
if ~any(stemmed)
    return;
end
allStems = {};
for k = find(stemmed)
    allStems = [allStems; stems(hit(:, k), k)]; %#ok<AGROW>
end
allStems = unique(allStems);
for s = 1:numel(allStems)
    st = allStems{s};
    member = false(numel(relpaths), 1);
    covered = true;
    for k = find(stemmed)
        here = hit(:, k) & strcmp(stems(:, k), st);
        if ~any(here)
            covered = false;
            break;
        end
        member = member | here;
    end
    if ~covered
        continue;
    end
    idx = find(member);
    [files, order] = sort(relpaths(idx));
    idx = idx(order);
    kinds = cell(numel(idx), 1);
    for f = 1:numel(idx)
        kinds{f} = find(stemmed & hit(idx(f), :) & strcmp(stems(idx(f), :), st));
    end
    epochs(end+1).stem = st; %#ok<AGROW>
    epochs(end).files = files;
    epochs(end).kinds = kinds;
end
end
