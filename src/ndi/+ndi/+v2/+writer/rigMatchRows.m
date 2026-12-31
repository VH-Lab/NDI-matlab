function [sheets, report] = rigMatchRows(rigEpochs, relations, varargin)
%RIGMATCHROWS Which rigs recorded at the same time: the clock_alignment rows it proposes.
%
%   [SHEETS, REPORT] = ndi.v2.writer.rigMatchRows(RIGEPOCHS, RELATIONS, 'Name', value, ...)
%   is the last step of one session's import, "matching rigs that record at
%   once (clock alignments)" ([the order of an import's steps], did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27;
%   VH-Lab/NDI-matlab#1538). It finds, for each pair of rigs a "temporally
%   aligned with" relation (EMPTY:0000440) states ([clock alignment setup is
%   statements about the rigs], [rig clock alignment shape], [clock
%   alignment terms], Jess Haley, 2026-12-10/11), the epochs of the two rigs
%   that recorded at the same time, and PROPOSES the `clock_alignment` rows
%   of those that a measured alignment gives. It writes nothing: the rows
%   are previewed, and a person commits them ([matched clock alignments
%   are previewed], Jess Haley, 2026-12-31: rig matching "proposes rows for
%   preview and never commits on its own"; ndi.v2.writer.runSession).
%
%   The techniques, as v1's rules apply them (ndi.time.deviceAlignmentRules
%   builds the same rules from the same relations):
%     EMPTY:0000558 "synchronization file clock alignment"
%         (ndi.time.syncrule.filefind): a child-rig epoch and a parent-rig
%         epoch that share at least the relation's "minimum matching file
%         paths" (EMPTY:0000431; default 1) of their files recorded at the
%         same time; the child epoch's synchronization file (the file kind
%         in the "linear clock mapping text format", EMPTY:0000555) holds a
%         shift and a scale mapping the child's time onto the parent's. One
%         row per matched pair: input_id the child epoch's time on the
%         child's clock, output_id the parent epoch's time on the parent's,
%         device_alignment_id the relation, polynomial degree 1, its
%         coefficients the shift (intercept, power 0) and the scale (slope,
%         power 1), as migration writes it (DID-matlab
%         jClockAlignmentBodies; read back by ndi.time.clockAlignments).
%     EMPTY:0000557 "shared recording file clock alignment"
%         (ndi.time.syncrule.filematch; default 2 shared files): the pair is
%         matched and REPORTED, and no row is proposed: the relation
%         states the alignment, with no shift and no scale, and it has no
%         clock_alignment ("A shared recording file alignment has no
%         clock_alignment (the device relation states it)",
%         ndi.time.clockAlignments, [a clock fact has one home]).
%     any other technique: the relation is reported and skipped.
%
%   RIGEPOCHS is a struct array, one per (rig, epoch):
%     device    the rig's device entity id
%     epoch     the epoch's local identifier
%     time_id   the id of the epoch's time on the rig's clock (a
%               time_reference framed by the epoch, clock_owner_id the
%               rig), '' when the database holds none
%     files     cellstr: the epoch's files, as full paths
%   RELATIONS is a struct array, one per "temporally aligned with" relation:
%     id, child, parent  the relation's id and its child and parent devices
%     technique          its method.term node
%     min_matches        its EMPTY:0000431 count ([] for the default)
%     sync_pattern       for 558: the regular expression of the child
%                        rig's file kind in EMPTY:0000555 ('' when the rig
%                        states none), matched against a file's name
%
%   Options:
%     'ReadMapping'  function handle [SHIFT SCALE] = F(FILE) reading a
%                    synchronization file (default: its first two numbers,
%                    as ndi.time.syncrule.filefind loads it)
%     'Part'         the label refusals name (default 'rig matching')
%
%   SHEETS: `main` (@row, input_id, output_id, device_alignment_id,
%   polynomial.degree) and `coefficients` (the polynomial.coefficients list
%   sheet: @row, @index, variable.name, numeric, power), ready for
%   ndi.v2.writer.kindSpec('clock_alignment').
%
%   REPORT (the denominators first):
%     relations      the relations given; by technique: sync_file,
%                    shared_file, skipped (struct array id, technique)
%     pairs          epoch pairs examined (child epoch x parent epoch, per
%                    relation); matched, the pairs that recorded at once
%     proposed       rows proposed
%     matched_by_relation  struct array relation, child_epoch,
%                    parent_epoch: shared-file pairs, aligned by the
%                    relation itself (no row)
%     not_proposed   struct array relation, child_epoch, parent_epoch,
%                    reason: a matched sync-file pair with no row, and why
%                    ('no epoch time', 'no synchronization file', 'several
%                    synchronization files', 'unreadable synchronization
%                    file', 'no sync file kind stated'); a time or a
%                    mapping is never made up
%     several_parents  child epochs (relation|epoch) matched to more than
%                    one parent epoch: each pair is proposed, for the person
%                    to choose in the preview
%
%   Plain code: no database. ndi.v2.writer.rigMatching reads RIGEPOCHS and
%   RELATIONS from a session.
%
%   See also ndi.v2.writer.rigMatching, ndi.v2.writer.runSession,
%   ndi.time.deviceAlignmentRules, ndi.time.clockAlignments.

p = inputParser;
p.addParameter('ReadMapping', @readLinearMapping);
p.addParameter('Part', 'rig matching');
p.parse(varargin{:});
o = p.Results;
sheets.main = sheet('main', {'@row', 'input_id', 'output_id', 'device_alignment_id', 'polynomial.degree'});
sheets.coefficients = sheet('polynomial.coefficients', {'@row', '@index', 'variable.name', 'numeric', 'power'});
none = struct('relation', {}, 'child_epoch', {}, 'parent_epoch', {});
report = struct('relations', numel(relations), 'sync_file', 0, 'shared_file', 0, ...
    'skipped', struct('id', {}, 'technique', {}), 'pairs', 0, 'matched', 0, 'proposed', 0, ...
    'matched_by_relation', none, ...
    'not_proposed', struct('relation', {}, 'child_epoch', {}, 'parent_epoch', {}, 'reason', {}), ...
    'several_parents', {{}});
for k = 1:numel(relations)
    rel = relations(k);
    switch char(rel.technique)
        case 'EMPTY:0000558'
            report.sync_file = report.sync_file + 1;
            n = 1;
        case 'EMPTY:0000557'
            report.shared_file = report.shared_file + 1;
            n = 2;
        otherwise
            report.skipped(end+1) = struct('id', char(rel.id), 'technique', char(rel.technique));
            continue;
    end
    if isfield(rel, 'min_matches') && ~isempty(rel.min_matches)
        n = double(rel.min_matches);
    end
    kids = rigEpochs(strcmp({rigEpochs.device}, rel.child));
    pars = rigEpochs(strcmp({rigEpochs.device}, rel.parent));
    for c = 1:numel(kids)
        hits = 0;
        for q = 1:numel(pars)
            report.pairs = report.pairs + 1;
            if numel(intersect(kids(c).files, pars(q).files)) < n
                continue;
            end
            report.matched = report.matched + 1;
            hits = hits + 1;
            pair = struct('relation', char(rel.id), 'child_epoch', kids(c).epoch, 'parent_epoch', pars(q).epoch);
            if strcmp(rel.technique, 'EMPTY:0000557')
                report.matched_by_relation(end+1) = pair;
                continue;
            end
            [m, why] = mappingOf(kids(c), rel, o.ReadMapping);
            if isempty(why) && (isempty(kids(c).time_id) || isempty(pars(q).time_id))
                why = 'no epoch time';
            end
            if ~isempty(why)
                pair.reason = why;
                report.not_proposed(end+1) = pair;
                continue;
            end
            at = sprintf('a%d', size(sheets.main.cells, 1) + 1);
            sheets.main.cells(end+1, :) = {at, kids(c).time_id, pars(q).time_id, char(rel.id), 1};
            sheets.coefficients.cells(end+1, :) = {at, 1, 'intercept', m(1), 0};
            sheets.coefficients.cells(end+1, :) = {at, 2, 'slope', m(2), 1};
        end
        if hits > 1
            report.several_parents{end+1} = [char(rel.id) '|' kids(c).epoch];
        end
    end
end
report.proposed = size(sheets.main.cells, 1);
end

% ---------------------------------------------------------------------------

function [m, why] = mappingOf(epoch, rel, readMapping)
% [shift scale] from the child epoch's synchronization file
m = [];
why = '';
pat = '';
if isfield(rel, 'sync_pattern')
    pat = char(rel.sync_pattern);
end
if isempty(pat)
    why = 'no sync file kind stated';
    return;
end
names = cell(1, numel(epoch.files));
for f = 1:numel(epoch.files)
    [~, a, b] = fileparts(epoch.files{f});
    names{f} = [a b];
end
hit = [];
try
    hit = find(~cellfun(@isempty, regexp(names, ['^(' pat ')$'], 'once')));
catch
end
if isempty(hit)
    % the pattern's last path segment, its escapes removed, as a file name
    % (ndi.time.deviceAlignmentRules clockFileName)
    slash = find(pat == '/', 1, 'last');
    if ~isempty(slash)
        pat = pat(slash+1:end);
    end
    hit = find(strcmp(names, regexprep(pat, '\\(.)', '$1')));
end
if isempty(hit)
    why = 'no synchronization file';
    return;
end
if numel(hit) > 1
    why = 'several synchronization files';
    return;
end
try
    m = double(readMapping(epoch.files{hit}));
catch
    m = [];
end
if numel(m) < 2 || any(~isfinite(m(1:2)))
    m = [];
    why = 'unreadable synchronization file';
    return;
end
m = reshape(m(1:2), 1, 2);
end

function m = readLinearMapping(file)
% "two numbers separated by white space, a shift and then a scale"
% ([rig clock alignment shape] (1)); ndi.time.syncrule.filefind loads it
% with load -ascii
txt = fileread(file);
m = sscanf(txt, '%f');
m = reshape(m, 1, []);
end

function s = sheet(name, cols)
s = struct('name', name, 'columns', {cols}, 'cells', {cell(0, numel(cols))});
end
