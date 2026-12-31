function [rows, report] = epochSyncRows(source, varargin)
%EPOCHSYNCROWS A v2 session's new epochs, as found on disk, as the rows of one write call.
%
%   [ROWS, REPORT] = ndi.v2.writer.epochSyncRows(SOURCE, 'Name', value, ...)
%   is the plain-code half of epoch sync (ndi.v2.writer.epochSync), the v2
%   epoch writer of [ingest writes v2 directly] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-11-17: "in
%   a v2 session, NDI's code that adds a new probe and a new epoch writes the
%   final v2 shapes directly (the probe entity, the epoch and its recording
%   observation) ... no v1 document is written into a v2 session"). It turns
%   what a session's rigs hold on disk into the rows of NDI's makers ([the
%   makers are row builders], Jess Haley, 2026-12-31; VH-Lab/NDI-matlab
%   #1264, #1270):
%
%     probes  ndi.v2.writer.probeRows: each probe the epochs' probe maps
%             name, a device entity with its device kind
%     epochs  ndi.v2.writer.epochRows: each new epoch, its times, one
%             recording observation per probe holding the epoch's placed
%             files, one manipulation per stimulator
%     wiring  ndi.v2.writer.wiringRows: each probe's `connected to` its rig,
%             timed by its rig setup's standing epoch group, the group made
%             with the setup's first epoch and each epoch a `member of` it
%             ([one epoch group per rig setup], Jess Haley, 2026-12-27;
%             [a rig setup's group starts with its first epoch], Jess Haley,
%             2026-12-31; VH-Lab/NDI-matlab#1497)
%
%   ROWS is the ndi.v2.batch input, its '@entity:' and '@time:' cells not
%   yet named (ndi.v2.writer.nameEntities, then ndi.v2.writer.nameTimes).
%
%   PLACING A FILE ([a file takes its rig file kind's format], Jess Haley,
%   2026-12-27: "every file body of an epoch ... takes the format term of
%   the rig file kind ... whose pattern matched it ... in epoch sync a file
%   that matches no kind is in no epoch and gets no body, and a file that
%   matches two kinds is reported and not written"). Each file is matched
%   against its rig's file kinds (the rig's "epoch file format" assertions,
%   ndi.daq.rigFileFormats) by its path relative to the session folder, '/'
%   separated ([file patterns are I-Regexp], [epochs are equal stems];
%   ndi.file.pattern.fullMatch), or, for an ndi.file.navigator.epochdir rig,
%   its last two path parts, as migration places it (DID-matlab
%   resolveEpochProbemap epochFileFormat). A hidden file matches no kind. A
%   file matching exactly one kind is placed, with that kind's format; any
%   other is listed in REPORT.unplaced and written nowhere ([epoch sync
%   commits without a preview], Jess Haley, 2026-12-27: "as long as it
%   reports everything it could not place ... and writes none of those").
%   An epoch with no placed file is not written (listed): its recording
%   observations would hold nothing.
%
%   SOURCE is a struct:
%     session  the session's local identifier
%     root     the session's folder
%     rigs     struct array: id (the rig's device entity id), name (the
%              name the probe maps' device strings use), navigator_class,
%              kinds (struct array pattern, format: the rig's file kinds),
%              epochs (struct array epoch (its id), files (cellstr, full
%              paths), clocks (struct array clock, t0, t1: v1's numbers;
%              datenums for the date clocks), probemap (struct array name,
%              reference, type, devicestring, subjectstring), and
%              optionally ingest (ndi.v2.ingest.epochData's D: the epoch's
%              data, written by ndi.v2.writer.epochRows))
%
%   Options:
%     'Held'    cellstr of epoch local identifiers the database already
%               holds: skipped ([epochs from a table], Jess Haley,
%               2026-12-27: "Epochs already in the database (ingested or
%               migrated) are never re-synced")
%     'Iso'     @(DATENUM, ZONE) [TEXT, OK] (default did2.convert.isoOfDatenum)
%     'Match'   @(REL, PATTERN) TF (default ndi.file.pattern.fullMatch)
%     'Hidden'  @(REL) TF (default ndi.file.pattern.isHidden)
%     'Kinds', 'Handle'                               ndi.v2.writer.probeRows's
%     'Modality', 'Variable', 'Mode', 'StimulatorTerm' ndi.v2.writer.epochRows's
%
%   REPORT (the denominators first):
%     rigs, epochs, files   what was inspected: the rigs, every epoch they
%                           hold, every file of those epochs
%     held        the epochs skipped because the database holds them
%     placed      the files placed under one kind
%     unplaced    struct array rig, epoch, file, reason: a file no kind
%                 matches, or several
%     unwritten   struct array epoch, what, item, reason: what no row
%                 writes (an epoch with no placed file, a probe whose type
%                 has no device kind, a probe wired to a rig the session
%                 does not have, a date clock whose datenum is not exact,
%                 and epochRows's own)
%     probes, epoch_rows, wiring   the makers' reports
%     refusals    the makers' refusals; with any, ROWS is struct()
%
%   See also ndi.v2.writer.epochSync, ndi.v2.writer.probeRows,
%   ndi.v2.writer.epochRows, ndi.v2.writer.wiringRows.

p = inputParser;
p.addParameter('Held', {});
p.addParameter('Iso', []);
p.addParameter('Match', []);
p.addParameter('Hidden', []);
p.addParameter('Kinds', []);
p.addParameter('Handle', []);
p.addParameter('Modality', []);
p.addParameter('Variable', []);
p.addParameter('Mode', []);
p.addParameter('StimulatorTerm', []);
p.parse(varargin{:});
o = p.Results;
iso = o.Iso;
if isempty(iso), iso = @(t, zone) did2.convert.isoOfDatenum(t, zone); end
match = o.Match;
if isempty(match), match = @(rel, pat) ndi.file.pattern.fullMatch(rel, pat); end
hidden = o.Hidden;
if isempty(hidden), hidden = @(rel) ndi.file.pattern.isHidden(rel); end
kinds = o.Kinds;
if isempty(kinds)
    [~, ~, kinds] = did2.convert.elementDeviceKind('');
end
probeArgs = {'Kinds', kinds};
if ~isempty(o.Handle), probeArgs = [probeArgs, {'Handle', o.Handle}]; end
handle = o.Handle;
if isempty(handle), handle = @(n, r) did2.convert.elementHandle(n, r); end
epochArgs = {};
for opt = {'Modality', 'Variable', 'Mode', 'StimulatorTerm'}
    if ~isempty(o.(opt{1})), epochArgs = [epochArgs, {opt{1}, o.(opt{1})}]; end %#ok<AGROW>
end
held = cellstr(o.Held);

report = struct('rigs', 0, 'epochs', 0, 'files', 0, 'held', 0, 'placed', 0, ...
    'unplaced', struct('rig', {}, 'epoch', {}, 'file', {}, 'reason', {}), ...
    'unwritten', struct('epoch', {}, 'what', {}, 'item', {}, 'reason', {}), ...
    'probes', [], 'epoch_rows', [], 'wiring', [], 'refusals', ndi.v2.writer.refusal());
rows = struct();
session = char(source.session);
root = strrep(char(source.root), '\', '/');
rigs = reshape(source.rigs, 1, []);
report.rigs = numel(rigs);
rigIdOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
for g = 1:numel(rigs)
    rigIdOf(char(rigs(g).name)) = char(rigs(g).id);
end
probes = struct('session', {}, 'name', {}, 'reference', {}, 'type', {});
probeKeys = {};
epochs = struct('session', {}, 'epoch', {}, 'rig_id', {}, 'times', {}, 'files', {}, 'probes', {}, ...
    'ingest', {});
wiring = cell(0, 5);
for g = 1:numel(rigs)
    rig = rigs(g);
    rigKinds = rig.kinds;
    for e = 1:numel(rig.epochs)
        x = rig.epochs(e);
        epoch = char(x.epoch);
        files = cellstr(x.files);
        report.epochs = report.epochs + 1;
        report.files = report.files + numel(files);
        if any(strcmp(held, epoch))
            report.held = report.held + 1;
            continue;
        end
        % place each file under its rig's one matching kind
        placed = struct('path', {}, 'format', {});
        for f = 1:numel(files)
            [fmt, why] = placeFile(files{f}, root, char(rig.navigator_class), rigKinds, match, hidden);
            if isempty(why)
                placed(end+1) = struct('path', files{f}, 'format', fmt); %#ok<AGROW>
            else
                report.unplaced(end+1) = struct('rig', char(rig.name), 'epoch', epoch, ...
                    'file', files{f}, 'reason', why);
            end
        end
        report.placed = report.placed + numel(placed);
        if isempty(placed)
            report.unwritten(end+1) = struct('epoch', epoch, 'what', 'epoch', 'item', epoch, ...
                'reason', 'none of its files is placed under one of its rig''s file kinds');
            continue;
        end
        % its clocks, in epochRows's form
        times = struct('clock', {}, 't0', {}, 't1', {});
        for c = 1:numel(x.clocks)
            [t, why] = clockOf(x.clocks(c), iso);
            if isempty(why)
                times(end+1) = t; %#ok<AGROW>
            else
                report.unwritten(end+1) = struct('epoch', epoch, 'what', 'clock', ...
                    'item', char(x.clocks(c).clock), 'reason', why);
            end
        end
        % its probes: each a probe device of the session, wired to this rig
        eprobes = struct('probe', {}, 'type', {}, 'subject', {}, 'devicestring', {});
        for k = 1:numel(x.probemap)
            m = x.probemap(k);
            type = strtrim(char(m.type));
            [li, problem] = handle(char(m.name), m.reference);
            li = char(li);
            if isempty(li) || ~isempty(problem)
                report.unwritten(end+1) = struct('epoch', epoch, 'what', 'probe', ...
                    'item', char(m.name), 'reason', sprintf('it has no local identifier: %s', char(problem)));
                continue;
            end
            if ~any(strcmp(kinds(:, 1), type))
                report.unwritten(end+1) = struct('epoch', epoch, 'what', 'probe', 'item', li, ...
                    'reason', sprintf(['its type "%s" has no decided device kind ' ...
                    '(did2.convert.elementDeviceKind): not a probe device, as migration carries ' ...
                    'such an element (carry-063)'], type));
                continue;
            end
            rigName = rigOfDeviceString(char(m.devicestring));
            if ~isKey(rigIdOf, rigName)
                report.unwritten(end+1) = struct('epoch', epoch, 'what', 'probe', 'item', li, ...
                    'reason', sprintf(['its device string "%s" names the rig "%s", which the ' ...
                    'session does not have'], char(m.devicestring), rigName));
                continue;
            end
            key = [li char(0) type];
            if ~any(strcmp(probeKeys, key))
                probeKeys{end+1} = key; %#ok<AGROW>
                probes(end+1) = struct('session', session, 'name', char(m.name), ...
                    'reference', m.reference, 'type', type); %#ok<AGROW>
            end
            eprobes(end+1) = struct('probe', li, 'type', type, 'subject', strtrim(char(m.subjectstring)), ...
                'devicestring', strtrim(char(m.devicestring))); %#ok<AGROW>
            wiring(end+1, :) = {li, strtrim(char(m.devicestring)), strtrim(char(m.subjectstring)), ...
                epoch, session}; %#ok<AGROW>
        end
        data = [];
        if isfield(x, 'ingest')
            data = x.ingest;   % the native v2 ingest's data (ndi.v2.writer.epochSync 'Ingest')
        end
        epochs(end+1) = struct('session', session, 'epoch', epoch, 'rig_id', char(rig.id), ...
            'times', times, 'files', placed, 'probes', eprobes, 'ingest', data); %#ok<AGROW>
    end
end
if isempty(epochs)
    return;
end
% the makers
[probeRows, report.probes] = ndi.v2.writer.probeParts(probes, probeArgs{:});
[epochRows, report.epoch_rows] = ndi.v2.writer.epochParts(epochs, epochArgs{:});
wsheet = struct('name', 'main', 'columns', {{'probe', 'channels', 'subject', 'epoch', 'session'}}, ...
    'cells', {wiring});
[ws, report.wiring] = ndi.v2.writer.wiringRows(wsheet);
report.refusals = [report.probes.refusals, report.epoch_rows.refusals, report.wiring.refusals];
report.unwritten = [report.unwritten, report.epoch_rows.unwritten];
if ~isempty(report.refusals)
    return;
end
rows = joinRows(probeRows, epochRows);
rows = joinRows(rows, wiringBatch(ws, rigIdOf));
end

% ---------------------------------------------------------------------------

function [fmt, why] = placeFile(path, root, navClass, kinds, match, hidden)
% the format of the one kind PATH matches, else WHY it is not placed
fmt = '';
why = '';
if isempty(kinds)
    why = 'its rig states no epoch file kinds';
    return;
end
norm = strrep(char(path), '\', '/');
if strcmp(navClass, 'ndi.file.navigator.epochdir')
    parts = strsplit(norm, '/');
    rel = strjoin(parts(max(1, end-1):end), '/');
elseif ~isempty(root) && startsWith(norm, [root '/'])
    rel = norm(numel(root)+2:end);
else
    parts = strsplit(norm, '/');
    rel = parts{end};
end
hits = [];
if ~hidden(rel)
    for k = 1:numel(kinds)
        if match(rel, char(kinds(k).pattern))
            hits(end+1) = k; %#ok<AGROW>
        end
    end
end
if isempty(hits)
    why = sprintf('no file kind of its rig matches "%s"', rel);
elseif ~isscalar(hits)
    why = sprintf('%d file kinds of its rig match "%s" (%s)', numel(hits), rel, ...
        strjoin(arrayfun(@(h) char(kinds(h).pattern), hits, 'UniformOutput', false), ', '));
else
    f = kinds(hits).format;
    fmt = char(f.node);
    if isempty(fmt)
        fmt = char(f.name);
    end
end
end

function [t, why] = clockOf(c, iso)
% a clock in epochRows's form: date clocks as ISO 8601 text
t = struct('clock', char(c.clock), 't0', c.t0, 't1', c.t1);
why = '';
clk = regexprep(char(c.clock), '^approx_', '');
if any(strcmp(clk, {'utc', 'exp_global_time'})) && isnumeric(c.t0) && isnumeric(c.t1)
    zone = '';
    if strcmp(clk, 'utc'), zone = 'Z'; end
    [a, okA] = iso(c.t0, zone);
    [b, okB] = iso(c.t1, zone);
    if ~okA || ~okB
        why = 'datenum_not_exact: its datenum does not read back exactly from its text';
        return;
    end
    t.t0 = char(a);
    t.t1 = char(b);
end
end

function rig = rigOfDeviceString(s)
% the rig of a v1 device string '<rig>:<channels>'
s = strtrim(s);
at = find(s == ':', 1);
if isempty(at)
    rig = s;
else
    rig = strtrim(s(1:at-1));
end
end

function rows = wiringBatch(ws, rigIdOf)
% wiringRows's sheets as ndi.v2.batch items. A rig's device entity has a
% name and no local identifier (ndi.daq.system/statedDocuments), so each
% wiring names its rig by id (Builder's choice)
rows = struct();
if ~isempty(ws.groups.main.cells)
    rows.entities = {item(ndi.v2.writer.kindSpec('entity', 'Group'), ws.groups.main, [])};
end
rel = {};
if ~isempty(ws.members.main.cells)
    rel{end+1} = item(ndi.v2.writer.kindSpec('relation', 'member of'), ws.members.main, []);
end
if ~isempty(ws.wirings.main.cells)
    m = ws.wirings.main;
    pc = strcmp(m.columns, 'parent');
    ps = strcmp(m.columns, 'parent_session');
    ids = cellfun(@(r) rigIdOf(r), m.cells(:, pc), 'UniformOutput', false);
    m.cells(:, pc) = ids;
    m.columns{pc} = 'parent_id';
    m.columns = m.columns(~ps);
    m.cells = m.cells(:, ~ps);
    sheets = [];
    if ~isempty(ws.wirings.conditions.cells)
        sheets = ws.wirings.conditions;
    end
    rel{end+1} = item(ndi.v2.writer.kindSpec('relation', 'connected to'), m, sheets);
end
if ~isempty(rel)
    rows.relations = rel;
end
end

function rows = joinRows(a, b)
rows = a;
for f = reshape(fieldnames(b), 1, [])
    if isfield(rows, f{1})
        rows.(f{1}) = [rows.(f{1}), b.(f{1})];
    else
        rows.(f{1}) = b.(f{1});
    end
end
end

function it = item(spec, main, sheets)
it = struct('spec', spec, 'rows', main, 'sheets', sheets);
end
