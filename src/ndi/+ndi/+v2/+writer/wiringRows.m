function [sheets, report] = wiringRows(wiring, varargin)
%WIRINGROWS The rows a template folder's wiring sheet writes, as writer sheets.
%
%   [SHEETS, REPORT] = ndi.v2.writer.wiringRows(WIRING, 'Name', value, ...)
%   turns the wiring sheet of a template folder ([the template folder on
%   disk]: "one `wiring.csv`", did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27;
%   ndi.v2.writer.readFolder's INFO.wiring) into the rows of three writer
%   templates, written as migration writes a probe's wiring
%   (did2.convert.resolveEpochProbemap; VH-Lab/NDI-matlab#1536):
%
%     groups      entity rows of type Group: one standing epoch group per
%                 rig setup in a session ([one epoch group per rig setup],
%                 Jess Haley, 2026-12-27: "the wirings a rig holds together
%                 share one standing epoch group per rig setup in a
%                 session; each new epoch adds one `member of` to its rig
%                 setup's group; a rewiring starts a new group"). The group
%                 is made with the setup's FIRST epoch ([a rig setup's group
%                 starts with its first epoch], Jess Haley, 2026-12-31), so
%                 a setup held in one epoch has a group of one member.
%     members     `member of` rows (RO:0002350): each epoch of a setup, a
%                 member of its setup's group, untimed
%     wirings     `connected to` rows (RO:0002170; [probe wiring is a
%                 relation], [wiring relation term], Jess Haley,
%                 2026-11-01): child the probe, parent the rig's device
%                 entity ([acquisition system is a device entity], Jess
%                 Haley, 2026-11-19), one condition per channel type
%                 (variable the channel type's term, `numeric` its channel
%                 numbers in order), timed by a time framed by the setup's
%                 group, origin relation "happens during" ([a wiring names
%                 its epoch group through its time], Jess Haley,
%                 2026-12-02; [a relation carries its own time], Jess
%                 Haley, 2026-12-27). A wiring the rig holds in two setups
%                 is one relation per setup, each timed by its own group
%                 ("a rewiring starts a new group"), as migration splits it.
%
%   Each sheet set is a struct with `main` (and, for wirings, `conditions`,
%   the list sheet), the sheets ndi.v2.writer.readInput reads. Every row is
%   keyed so a re-run finds it: the group by its session and its local
%   identifier, which is a content id of the setup (its session, rig and
%   wirings), never of its epochs, so a later import that adds an epoch to
%   the same setup finds the same group and adds one `member of`; the
%   membership by its epoch and group; the wiring by its probe, rig and
%   time (its group) (ndi.v2.writer.plan keyOf).
%
%   WIRING has the columns (Builder's choices, VH-Lab/NDI-matlab#1534 for
%   the first four):
%     probe     the probe's local identifier (a device entity of the session)
%     channels  v1's device string: '<rig>:<type><numbers>;...', e.g.
%               'intan1:ai1-4,9;di1' (ndi.daq.daqsystemstring's spelling,
%               did2.convert.resolveEpochProbemap parseDeviceString): the
%               rig's local identifier, then one group per channel type; a
%               bare '<rig>' wires the probe to the rig with no channels
%     subject   the subject the probe records: read and listed (REPORT
%               .subjects), not written here (below)
%     epoch     the epoch's local identifier, or 'all' for every epoch of
%               the session ('Epochs')
%     session   the session's local identifier (the epoch, probe, rig and
%               group are keyed by it)
%   Rows of one probe on one rig in one epoch are one wiring, their
%   channels joined in row order ([probe in several rows is one wiring],
%   Jess Haley, 2026-11-03), when they agree on the subject; rows that
%   disagree are refused.
%
%   Options:
%     'Epochs'  containers.Map: session local identifier -> cellstr of its
%               epochs' local identifiers, what an 'all' row expands to
%               (ndi.v2.writer.runSession gives the epochs the import's
%               epoch tables write and the epochs the session holds)
%     'Part'    the label refusals name (default 'wiring')
%
%   REPORT:
%     rows       the wiring sheet's rows (the denominator)
%     wirings, groups, members   the rows of each sheet set
%     setups     the rig setups seen (session, rig, group local identifier,
%                epochs)
%     subjects   struct array row, probe, subject: the subject column, not
%                written by these rows. Builder's choice: the per-epoch
%                recording observation that names the subject and the probe
%                (did2.convert.resolveEpochProbemap's observation half)
%                carries the recorded data, so it is written with its data
%                body by the epoch sync and native ingest
%                (VH-Lab/NDI-matlab#1270), not by a wiring row
%     refusals   ndi.v2.writer.refusal entries; a refused row writes
%                nothing, and with any refusal the sheets are empty
%                (all or nothing, as one write call is)
%
%   Plain code: no database, no schema. ndi.v2.writer.wiringParts gives the
%   sheets their templates.
%
%   See also ndi.v2.writer.wiringParts, ndi.v2.writer.runSession,
%   ndi.vintage.channelTypes.

p = inputParser;
p.addParameter('Epochs', containers.Map('KeyType', 'char', 'ValueType', 'any'));
p.addParameter('Part', 'wiring');
p.parse(varargin{:});
o = p.Results;
label = char(o.Part);
report = struct('rows', 0, 'wirings', 0, 'groups', 0, 'members', 0, ...
    'setups', struct('session', {}, 'rig', {}, 'group', {}, 'epochs', {}), ...
    'subjects', struct('row', {}, 'probe', {}, 'subject', {}), ...
    'refusals', ndi.v2.writer.refusal());
sheets = emptySheets();
if isempty(wiring)
    return;
end
w = wiring(1);
n = size(w.cells, 1);
report.rows = n;
if n == 0
    return;
end
need = {'probe', 'channels', 'subject', 'epoch', 'session'};
missing = need(~ismember(need, w.columns));
if ~isempty(missing)
    for k = 1:numel(missing)
        report.refusals(end+1) = ndi.v2.writer.refusal(label, 0, 'wiring', missing{k}, '', ...
            'missing column', sprintf(['The wiring sheet has no "%s" column; it has the columns ' ...
            '%s.'], missing{k}, strjoin(need, ', ')));
    end
    return;
end
col = @(name) find(strcmp(w.columns, name), 1);
[typeOf, ~] = ndi.vintage.channelTypes();
% each row, parsed: one (session, probe, rig, epoch) holding per epoch it names
held = struct('row', {}, 'session', {}, 'probe', {}, 'rig', {}, 'epoch', {}, ...
    'channels', {}, 'subject', {});
for r = 1:n
    probe = cellText(w.cells{r, col('probe')});
    chan = cellText(w.cells{r, col('channels')});
    subject = cellText(w.cells{r, col('subject')});
    epoch = cellText(w.cells{r, col('epoch')});
    session = cellText(w.cells{r, col('session')});
    bad = false;
    for c = {'probe', probe; 'channels', chan; 'epoch', epoch; 'session', session}'
        if isempty(c{2})
            report.refusals(end+1) = ndi.v2.writer.refusal(label, r, 'wiring', c{1}, '', 'missing', ...
                sprintf('Wiring row %d gives no %s.', r, c{1}));
            bad = true;
        end
    end
    if bad
        continue;
    end
    [rig, groups, why] = parseChannels(chan, typeOf);
    if ~isempty(why)
        report.refusals(end+1) = ndi.v2.writer.refusal(label, r, 'wiring', 'channels', chan, ...
            'wrong type', sprintf('Wiring row %d''s channels "%s": %s', r, chan, why));
        continue;
    end
    if strcmpi(epoch, 'all')
        epochs = {};
        if isKey(o.Epochs, session)
            epochs = reshape(o.Epochs(session), 1, []);
        end
        if isempty(epochs)
            report.refusals(end+1) = ndi.v2.writer.refusal(label, r, 'wiring', 'epoch', epoch, ...
                'unresolved', sprintf(['Wiring row %d names "all" the epochs of session "%s", and ' ...
                'the import knows none: an epoch is never guessed.'], r, session));
            continue;
        end
    else
        epochs = {epoch};
    end
    if ~isempty(subject)
        report.subjects(end+1) = struct('row', r, 'probe', probe, 'subject', subject);
    end
    for e = 1:numel(epochs)
        held(end+1) = struct('row', r, 'session', session, 'probe', probe, 'rig', rig, ...
            'epoch', char(epochs{e}), 'channels', groups, 'subject', subject); %#ok<AGROW>
    end
end
if ~isempty(report.refusals)
    return;
end
% one wiring per (session, probe, rig, epoch): several rows join in row order
wk = arrayfun(@(h) strjoin({h.session, h.probe, h.rig, h.epoch}, char(0)), held, 'UniformOutput', false);
[uk, first] = unique(wk, 'stable');
wired = struct('rows', {}, 'session', {}, 'probe', {}, 'rig', {}, 'epoch', {}, 'channels', {}, 'key', {});
for u = 1:numel(uk)
    at = find(strcmp(wk, uk{u}));
    h = held(first(u));
    subs = unique({held(at).subject});
    if numel(subs) > 1
        for a = at
            report.refusals(end+1) = ndi.v2.writer.refusal(label, held(a).row, 'wiring', 'subject', ...
                held(a).subject, 'disagree', sprintf(['Wiring rows %s wire probe "%s" to rig "%s" in ' ...
                'epoch "%s" and name different subjects (%s): rows of one probe are one wiring only ' ...
                'when they agree ([probe in several rows is one wiring]).'], ...
                strjoin(arrayfun(@num2str, unique([held(at).row]), 'UniformOutput', false), ', '), ...
                h.probe, h.rig, h.epoch, strjoin(subs, ', ')));
        end
        continue;
    end
    [chans, why] = joinChannels({held(at).channels});
    if ~isempty(why)
        report.refusals(end+1) = ndi.v2.writer.refusal(label, h.row, 'wiring', 'channels', '', ...
            'duplicate', sprintf('Probe "%s" on rig "%s" in epoch "%s": %s', h.probe, h.rig, h.epoch, why));
        continue;
    end
    wired(end+1) = struct('rows', unique([held(at).row]), 'session', h.session, 'probe', h.probe, ...
        'rig', h.rig, 'epoch', h.epoch, 'channels', chans, ...
        'key', strjoin({h.session, h.probe, h.rig, channelKey(chans)}, char(1))); %#ok<AGROW>
end
if ~isempty(report.refusals)
    return;
end
% a rig's setup in an epoch: the set of its wirings' keys (as groupWirings)
sr = arrayfun(@(x) strjoin({x.session, x.rig, x.epoch}, char(0)), wired, 'UniformOutput', false);
setupOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
[usr, ~] = unique(sr, 'stable');
for i = 1:numel(usr)
    at = strcmp(sr, usr{i});
    setupOf(usr{i}) = strjoin(sort(unique({wired(at).key})), char(2));
end
setupKey = cellfun(@(k, x) [x.session char(0) x.rig char(0) setupOf(k)], sr, num2cell(wired), ...
    'UniformOutput', false);
[setups, firstOfSetup] = unique(setupKey, 'stable');
groupOf = cell(1, numel(setups));
for s = 1:numel(setups)
    x = wired(firstOfSetup(s));
    groupOf{s} = groupLocal(x.session, x.rig, setupOf(sr{firstOfSetup(s)}));
    in = strcmp(setupKey, setups{s});
    epochs = unique({wired(in).epoch}, 'stable');
    report.setups(end+1) = struct('session', x.session, 'rig', x.rig, 'group', groupOf{s}, ...
        'epochs', {epochs});
    sheets.groups.main.cells(end+1, :) = {sprintf('g%d', s), groupOf{s}, x.session, ...
        ['Rig setup of ' x.rig]};
    for e = 1:numel(epochs)
        sheets.members.main.cells(end+1, :) = {sprintf('m%d_%d', s, e), epochs{e}, x.session, ...
            groupOf{s}, x.session};
    end
end
% one wiring relation per (wiring, setup), timed by the setup's group
rk = cellfun(@(k, g) [k char(3) g], {wired.key}, setupKey, 'UniformOutput', false);
[urk, firstRel] = unique(rk, 'stable');
for i = 1:numel(urk)
    x = wired(firstRel(i));
    g = groupOf{strcmp(setups, setupKey{firstRel(i)})};
    at = sprintf('w%d', i);
    sheets.wirings.main.cells(end+1, :) = {at, x.probe, x.session, x.rig, x.session, g, x.session, ...
        'happens during'};
    for c = 1:numel(x.channels)
        sheets.wirings.conditions.cells(end+1, :) = {at, c, x.channels(c).node, ...
            numbersJson(x.channels(c).numbers)};
    end
end
report.groups = size(sheets.groups.main.cells, 1);
report.members = size(sheets.members.main.cells, 1);
report.wirings = size(sheets.wirings.main.cells, 1);
end

% ---------------------------------------------------------------------------

function s = emptySheets()
s.groups.main = sheet('main', {'@row', 'local_identifier', 'session', 'name'});
s.members.main = sheet('main', {'@row', 'child', 'child_session', 'parent', 'parent_session'});
s.wirings.main = sheet('main', {'@row', 'child', 'child_session', 'parent', 'parent_session', ...
    'frame', 'frame_session', 'time_reference.origin_relation.name'});
s.wirings.conditions = sheet('conditions', {'@row', '@index', 'variable.node', 'numeric'});
end

function s = sheet(name, cols)
s = struct('name', name, 'columns', {cols}, 'cells', {cell(0, numel(cols))});
end

function t = cellText(v)
if isstring(v)
    v = char(v);
end
if isnumeric(v) && ~isempty(v) && ~any(isnan(v(:)))
    v = sprintf('%.15g', v);
end
if ~ischar(v)
    v = '';
end
t = strtrim(v);
end

function [rig, groups, why] = parseChannels(s, typeOf)
% '<rig>:<type><numbers>;...' -> the rig and {node, numbers} per group, in order
groups = struct('node', {}, 'numbers', {});
why = '';
colon = find(s == ':', 1);
if isempty(colon)
    rig = s;
    return;
end
rig = strtrim(s(1:colon-1));
if isempty(rig)
    why = 'it names no rig before the ":" (''<rig>:<type><numbers>;...'').';
    return;
end
spec = strtrim(s(colon+1:end));
if isempty(spec)
    return;
end
parts = strsplit(spec, ';');
for g = 1:numel(parts)
    grp = strtrim(parts{g});
    if isempty(grp)
        continue;
    end
    tok = regexp(grp, '^([A-Za-z]+)\s*(.*)$', 'tokens', 'once');
    if isempty(tok)
        why = sprintf('the group "%s" does not start with a channel type (ai, di, mk, ...).', grp);
        return;
    end
    at = find(strcmpi(typeOf(:, 1), tok{1}), 1);
    if isempty(at)
        why = sprintf(['"%s" is not a channel type (%s): a derived read mode or an unknown ' ...
            'prefix has no term ([channel types]).'], tok{1}, strjoin(typeOf(:, 1)', ', '));
        return;
    end
    [nums, ok] = numbers(tok{2});
    if ~ok || isempty(nums)
        why = sprintf('the group "%s" does not list channel numbers (e.g. ai1-4,9).', grp);
        return;
    end
    groups(end+1) = struct('node', typeOf{at, 2}, 'numbers', nums); %#ok<AGROW>
end
end

function [nums, ok] = numbers(s)
% '1-4,9' -> [1 2 3 4 9]
nums = [];
ok = true;
parts = strsplit(strtrim(s), ',');
for k = 1:numel(parts)
    t = strtrim(parts{k});
    if isempty(t)
        continue;
    end
    rng = regexp(t, '^(\d+)\s*-\s*(\d+)$', 'tokens', 'once');
    if ~isempty(rng)
        a = str2double(rng{1});
        b = str2double(rng{2});
        if b < a
            ok = false;
            return;
        end
        nums = [nums, a:b]; %#ok<AGROW>
    elseif ~isempty(regexp(t, '^\d+$', 'once'))
        nums = [nums, str2double(t)]; %#ok<AGROW>
    else
        ok = false;
        return;
    end
end
end

function [out, why] = joinChannels(list)
% the groups of several rows, in row order, one entry per channel type
% (mkWiring: "they are joined here, in order, so a variable appears once")
out = struct('node', {}, 'numbers', {});
why = '';
for k = 1:numel(list)
    g = list{k};
    for i = 1:numel(g)
        at = find(strcmp({out.node}, g(i).node), 1);
        if isempty(at)
            out(end+1) = g(i); %#ok<AGROW>
        else
            out(at).numbers = [out(at).numbers, g(i).numbers];
        end
    end
end
for i = 1:numel(out)
    if numel(unique(out(i).numbers)) < numel(out(i).numbers)
        why = sprintf('a channel of type %s is given twice.', out(i).node);
        return;
    end
end
end

function k = channelKey(chans)
k = strjoin(arrayfun(@(c) [c.node '=' numbersJson(c.numbers)], chans, 'UniformOutput', false), ';');
end

function j = numbersJson(n)
j = ['[' strjoin(arrayfun(@(x) sprintf('%d', x), n, 'UniformOutput', false), ',') ']'];
end

function g = groupLocal(session, rig, setup)
% Builder's choice: the group's local identifier is a content id of the
% setup (session, rig, its wirings' keys), as migration's group id is
% (did2.convert.contentId('rig setup epoch group', ...)): readable, and the
% same on every re-run and in every later import of the same setup
h = ndi.v2.writer.sha256hex(strjoin({session, rig, setup}, char(10)));
g = sprintf('rig setup %s %s', rig, h(1:12));
end
