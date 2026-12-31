function [sheets, report] = probeRows(probes, varargin)
%PROBEROWS The rows a new probe writes in a v2 session, as writer sheets.
%
%   [SHEETS, REPORT] = ndi.v2.writer.probeRows(PROBES, 'Name', value, ...)
%   turns the probes PROBES into the rows of two writer templates, the
%   final v2 shape of a probe, as migration writes a v1 probe element
%   (DID-matlab +migrators_j/element.m): NDI's probe maker is a row builder
%   feeding the v2 writer ([the makers are row builders], Jess Haley,
%   2026-12-31; [ingest writes v2 directly], 2026-11-17: "in a v2 session,
%   NDI's code that adds a new probe and a new epoch writes the final v2
%   shapes directly (the probe entity, ...)"; VH-Lab/NDI-matlab#1264):
%
%     devices  entity rows of type device ([acquisition system is a device
%              entity]; element.m elementEntityType: a probe type with a
%              decided device kind is a `device`), keyed by the session and
%              the local identifier '<name> | <reference>' (did2.convert.
%              elementHandle; [element local identifier is name and
%              reference]), its `name` the probe's name ([element name and
%              reference stored apart])
%     kinds    one `assertion` (value kind term) per device: variable
%              NCIT:C178920 "Equipment Type", term the device kind of the
%              probe's type (did2.convert.elementDeviceKind; [element type
%              is a device kind term]). No "element type" assertion: the
%              kind, with the recording mode on the probe's recording
%              observations, rebuilds the v1 type ([patch element type no
%              longer built]; ndi.vintage.elementTypeOf), as migration
%              writes it
%
%   No row names the probe's subject: the subject is the `entity_id` of the
%   recording observations made with the probe ([no observes relation in
%   v2]; ndi.v2.writer.epochRows writes them).
%
%   PROBES is a struct array (or a table) with the fields
%     session    the session's local identifier (the device is keyed by it)
%     name       the probe's name (text)
%     reference  its reference (a whole number, or text)
%     type       its v1 type ('n-trode', 'patch-Vm', ...)
%   Probes with the same session and local identifier are one probe; two
%   that disagree on the type are refused.
%
%   Options:
%     'Kinds'   the device-kind table, an N x 3 cell {type, node, name}
%               (default: did2.convert.elementDeviceKind's, the one table
%               migration reads)
%     'Handle'  a function giving [LOCALID, PROBLEM] for (NAME, REFERENCE)
%               (default @did2.convert.elementHandle, migration's)
%     'Part'    the label refusals name (default 'probes')
%
%   SHEETS is a struct with `devices` and `kinds`, each with `main`, the
%   sheets ndi.v2.writer.readInput reads; ndi.v2.writer.probeParts gives
%   them their templates.
%
%   REPORT (the denominator first):
%     rows       the probes given
%     devices    the device rows (one per distinct probe)
%     kinds      the kind assertion rows
%     probes     struct array session, local_identifier, name, type: the
%                probes written, in order (what other rows name them by)
%     refusals   ndi.v2.writer.refusal entries: a type with no decided
%                device kind (not a probe device: element.m carries such
%                an element, carry-063), a probe with no name and no
%                reference, two probes of one key that disagree; with any
%                refusal the sheets are empty (all or nothing, as one write
%                call is)
%
%   Plain code: no database, no schema (with 'Kinds' and 'Handle' given, no
%   DID-matlab either).
%
%   See also ndi.v2.writer.probeParts, ndi.v2.writer.epochRows,
%   did2.convert.elementDeviceKind, did2.convert.elementHandle.

p = inputParser;
p.addParameter('Kinds', []);
p.addParameter('Handle', []);
p.addParameter('Part', 'probes');
p.parse(varargin{:});
o = p.Results;
label = char(o.Part);
kinds = o.Kinds;
if isempty(kinds)
    [~, ~, kinds] = did2.convert.elementDeviceKind('');
end
handle = o.Handle;
if isempty(handle)
    handle = @(n, r) did2.convert.elementHandle(n, r);
end
report = struct('rows', 0, 'devices', 0, 'kinds', 0, ...
    'probes', struct('session', {}, 'local_identifier', {}, 'name', {}, 'type', {}), ...
    'refusals', ndi.v2.writer.refusal());
sheets = emptySheets();
if istable(probes)
    probes = table2struct(probes);
end
if isempty(probes)
    return;
end
probes = reshape(probes, 1, []);
report.rows = numel(probes);
for need = {'session', 'name', 'reference', 'type'}
    if ~isfield(probes, need{1})
        report.refusals(end+1) = ndi.v2.writer.refusal(label, 0, 'probes', need{1}, '', ...
            'missing column', sprintf('The probes have no "%s" field.', need{1}));
    end
end
if ~isempty(report.refusals)
    return;
end
seen = containers.Map('KeyType', 'char', 'ValueType', 'double');
held = struct('session', {}, 'local_identifier', {}, 'name', {}, 'type', {}, 'kind', {});
for r = 1:numel(probes)
    q = probes(r);
    session = cellText(q.session);
    name = q.name;   % as given: the handle writes the name as it is, untrimmed
    if isstring(name), name = char(name); end
    if ~ischar(name), name = ''; end
    type = cellText(q.type);
    if isempty(session)
        report.refusals(end+1) = ndi.v2.writer.refusal(label, r, 'probes', 'session', '', 'missing', ...
            sprintf('Probe %d names no session: a probe is keyed by its session.', r));
        continue;
    end
    [li, problem] = handle(name, q.reference);
    li = cellText(li);
    if isempty(li) || ~isempty(cellText(problem))
        report.refusals(end+1) = ndi.v2.writer.refusal(label, r, 'probes', 'reference', ...
            cellText(q.reference), 'wrong type', sprintf(['Probe %d ("%s") has no local identifier ' ...
            '''<name> | <reference>'': %s'], r, name, cellText(problem)));
        continue;
    end
    at = find(strcmp(kinds(:, 1), type), 1);
    if isempty(at)
        report.refusals(end+1) = ndi.v2.writer.refusal(label, r, 'probes', 'type', type, ...
            'no device kind', sprintf(['Probe %d ("%s") is of type "%s", which has no decided ' ...
            'device kind (did2.convert.elementDeviceKind): it is not a probe device, and ' ...
            'migration carries such an element whole (carry-063). Nothing is guessed.'], r, li, type));
        continue;
    end
    key = [session char(0) li];
    if isKey(seen, key)
        h = held(seen(key));
        if ~strcmp(h.type, type)
            report.refusals(end+1) = ndi.v2.writer.refusal(label, r, 'probes', 'type', type, ...
                'disagree', sprintf(['Probe "%s" of session "%s" is given twice, as type "%s" ' ...
                'and "%s": one probe has one type.'], li, session, h.type, type));
        end
        continue;
    end
    held(end+1) = struct('session', session, 'local_identifier', li, 'name', name, ...
        'type', type, 'kind', struct('node', kinds{at, 2}, 'name', kinds{at, 3})); %#ok<AGROW>
    seen(key) = numel(held);
end
if ~isempty(report.refusals)
    return;
end
for k = 1:numel(held)
    h = held(k);
    at = sprintf('p%d', k);
    sheets.devices.main.cells(end+1, :) = {at, h.local_identifier, h.name, h.session};
    sheets.kinds.main.cells(end+1, :) = {sprintf('k%d', k), h.local_identifier, h.session, ...
        h.kind.node, h.kind.name};
    report.probes(end+1) = struct('session', h.session, 'local_identifier', h.local_identifier, ...
        'name', h.name, 'type', h.type);
end
report.devices = size(sheets.devices.main.cells, 1);
report.kinds = size(sheets.kinds.main.cells, 1);
end

% ---------------------------------------------------------------------------

function s = emptySheets()
s.devices.main = sheet('main', {'@row', 'local_identifier', 'name', 'session'});
s.kinds.main = sheet('main', {'@row', 'entity', 'entity_session', 'term.node', 'term.name'});
end

function s = sheet(name, cols)
s = struct('name', name, 'columns', {cols}, 'cells', {cell(0, numel(cols))});
end

function t = cellText(v)
if isstring(v)
    v = char(v);
end
if isnumeric(v) && isscalar(v) && ~isnan(v)
    v = sprintf('%.15g', v);
end
if ~ischar(v)
    v = '';
end
t = strtrim(v);
end
