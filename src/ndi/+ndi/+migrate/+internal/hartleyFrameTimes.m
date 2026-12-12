function [migratedStructs, report] = hartleyFrameTimes(migratedStructs, plans, writtenIds)
%HARTLEYFRAMETIMES Drop a Hartley calculation's frame-time copy once the
%   stimulator's frame events rebuild it.
%
%   [MIGRATEDSTRUCTS, REPORT] = ndi.migrate.internal.hartleyFrameTimes(
%       MIGRATEDSTRUCTS, PLANS, WRITTENIDS)
%   MIGRATEDSTRUCTS is the migrated set (a cell of property structs), PLANS
%   the stimulator event plans of ndi.migrate.local (one per presentation:
%   presentation_id and channels {channel, variable, times, trials}, the
%   times v1's raw stimulator-clock readings), and WRITTENIDS the
%   presentations whose events ndi.migrate.local wrote as observations (its
%   resolveStimulatorEvents REPORT.written_ids: the presentation's
%   presentation_time.bin was read and its events are statements).
%
%   Decided by Jess Haley, 2026-12-12 [hartley frame times rebuilt once the
%   file is readable] (did-schema did_v2_go_forward_class_audit.md):
%   "[calculator gaps closed] (3) applies only when the presentation's
%   presentation_time.bin can be read. While it cannot, the frame-time copy
%   is kept, as [hartley copies kept while files absent] decided. The rebuild
%   from the stimulator's frame-event observations, and the carry of any
%   calculation whose rebuild does not match, run in NDI-matlab's second
%   pass." [calculator gaps closed] (3) (2026-12-11): "Hartley `frameTimes`
%   ... is not stored; the round trip rebuilds it from the stimulator's
%   frame-event observation ([presentation setup and events placed])".
%
%   THE REBUILD. NDIcalc-vis-matlab ndi.calc.vis.hartley writes
%   `frameTimes = presentation_time.stimevents(find(stimevents(:,2)==1), 1)`:
%   the presentation's channel-1 events (display frame updates), as v1's raw
%   times. The plan's channel-1 `times` are those events, trial by trial, as
%   v1 wrote them (resolveStimulatorEvents writes them shifted by the
%   presentation's one onset shift; the copy is v1's, so both are compared
%   unshifted). A calculation's copy is the method parameter whose
%   variable is EMPTY:0000368 "onset time" ([hartley frame times are onset
%   times]), its value the v1 vector as JSON text (jParameterList).
%
%   For each receptive_field_calculation naming a WRITTEN presentation as an
%   input that holds that parameter:
%     MATCH (same length, every time within 1e-9 s relative to the largest
%     magnitude)  -> the parameter is removed (REPORT.dropped_ids)
%     NO MATCH    -> the calculation is carried whole as v1, citing carry
%                    register row carry-212 (did-schema
%                    did_v2_carry_register.json, kind malformed, as a
%                    restated copy that differs is, [restated values
%                    checked]): REPORT.carry lists each calculation pair (the
%                    statement and its null-probability twin, which share
%                    every edge) with the documents it made (the two
%                    statements and the sampled bodies they own);
%                    ndi.migrate.local replaces them with the v1 source.
%   Implementation choices, Proposed (not decided) and accepted as such by
%   the coordinator on 2026-12-12: the tolerance (1e-9 s relative, for the
%   rounding of the JSON text the copy is stored as); the rebuild compares
%   against ALL of the presentation's channel-1 events, so a presentation
%   that also played other stimuli reads as a mismatch and is carried.
%   A presentation whose file was not read (not in WRITTENIDS) keeps every
%   copy ([hartley copies kept while files absent]): REPORT.kept_file_not_read.
%
%   REPORT, denominators first: documents_inspected, calculations_with_copy,
%   presentations_written, dropped, mismatch, kept_file_not_read,
%   kept_copy_unreadable, dropped_ids, mismatch_ids, carry (struct array
%   {calc_ids, remove_ids}, one per mismatching pair), carry_rows (filled by
%   ndi.migrate.local once it finds the v1 source), ran.
%
%   See also ndi.migrate.local, ndi.migrate.internal.stimulusPresentationToItem.
arguments
    migratedStructs
    plans
    writtenIds
end
report = struct('documents_inspected', 0, 'calculations_with_copy', 0, ...
    'presentations_written', 0, 'dropped', 0, 'mismatch', 0, ...
    'kept_file_not_read', 0, 'kept_copy_unreadable', 0, ...
    'dropped_ids', {{}}, 'mismatch_ids', {{}}, ...
    'carry', struct('calc_ids', {}, 'remove_ids', {}), ...
    'carry_rows', struct('id', {}, 'row', {}, 'dependency', {}), 'ran', true);
if ~iscell(migratedStructs)
    migratedStructs = num2cell(migratedStructs(:)');
end
report.documents_inspected = numel(migratedStructs);
writtenIds = reshape(cellstr(writtenIds), 1, []);
report.presentations_written = numel(writtenIds);
frames = containers.Map('KeyType', 'char', 'ValueType', 'any');
for p = 1:numel(plans)
    pid = char(plans(p).presentation_id);
    if ~any(strcmp(writtenIds, pid)); continue; end
    ch = plans(p).channels;
    for c = 1:numel(ch)
        if ch(c).channel == 1
            frames(pid) = double(ch(c).times(:)');
        end
    end
end
for k = 1:numel(migratedStructs)
    s = migratedStructs{k};
    if ~isstruct(s) || ~isfield(s, 'document_class') ...
            || ~strcmp(char(s.document_class.class_name), 'receptive_field_calculation')
        continue;
    end
    m = ndi.v2.blockOf(s, 'interaction', 'method', []);
    if ~isstruct(m) || ~isfield(m, 'parameters') || isempty(m.parameters)
        continue;
    end
    params = m.parameters;
    if iscell(params); params = [params{:}]; end
    at = find(arrayfun(@isOnsetTime, params), 1);
    if isempty(at); continue; end
    report.calculations_with_copy = report.calculations_with_copy + 1;
    id = char(ndi.document.idOf(s));
    inputs = ndi.vintage.edgeTargets(s, 'input_id');
    pid = '';
    for i = 1:numel(inputs)
        if isKey(frames, inputs{i}); pid = inputs{i}; break; end
    end
    if isempty(pid)
        report.kept_file_not_read = report.kept_file_not_read + 1;
        continue;
    end
    copy = copyTimes(params(at));
    if isempty(copy)
        report.kept_copy_unreadable = report.kept_copy_unreadable + 1;
        continue;
    end
    rebuilt = frames(pid);
    if numel(copy) == numel(rebuilt) && all(abs(copy - rebuilt) <= ...
            1e-9 * max(1, max(abs(rebuilt))))
        params(at) = [];
        m.parameters = params;
        migratedStructs{k} = ndi.v2.setBlockField(s, 'interaction', 'method', m);
        report.dropped = report.dropped + 1;
        report.dropped_ids{end+1} = id;
    else
        report.mismatch = report.mismatch + 1;
        report.mismatch_ids{end+1} = id;
        if ~any(cellfun(@(c) any(strcmp(c, id)), {report.carry.calc_ids}))
            report.carry(end+1) = carryGroup(migratedStructs, k);
        end
    end
end
end

function g = carryGroup(docs, k)
% the calculation at K, the receptive_field_calculations that share all its
% edges (hartley_calc's null-probability twin: pValue.depends_on =
% leaf.depends_on), and the sampled bodies any of them owns
s = docs{k};
calcIds = {};
for j = 1:numel(docs)
    d = docs{j};
    if isstruct(d) && isfield(d, 'document_class') ...
            && strcmp(char(d.document_class.class_name), 'receptive_field_calculation') ...
            && isfield(d, 'depends_on') && isequaln(d.depends_on, s.depends_on)
        calcIds{end+1} = char(ndi.document.idOf(d)); %#ok<AGROW>
    end
end
remove = calcIds;
for j = 1:numel(docs)
    d = docs{j};
    if isstruct(d) && isfield(d, 'document_class') ...
            && strcmp(char(d.document_class.class_name), 'sampled_body') ...
            && any(ismember(ndi.vintage.edgeTargets(d, 'owner_id'), calcIds))
        remove{end+1} = char(ndi.document.idOf(d)); %#ok<AGROW>
    end
end
g = struct('calc_ids', {calcIds}, 'remove_ids', {remove});
end

function tf = isOnsetTime(e)
tf = false;
if isfield(e, 'variable') && isstruct(e.variable) && isscalar(e.variable) ...
        && isfield(e.variable, 'node')
    tf = strcmp(char(e.variable.node), 'EMPTY:0000368');
end
end

function t = copyTimes(e)
% the copy's times: the JSON text jParameterList writes, or a number list
t = [];
try
    if isfield(e, 'text') && ~isempty(e.text)
        t = jsondecode(char(e.text));
    elseif isfield(e, 'numeric') && ~isempty(e.numeric)
        t = e.numeric;
    end
    t = double(t(:)');
catch
    t = [];
end
if ~isnumeric(t) || any(~isfinite(t))
    t = [];
end
end
