function [steps, where] = sessionSteps(parts, varargin)
%SESSIONSTEPS Put the parts of one session's import into the decided steps, in order.
%
%   [STEPS, WHERE] = ndi.v2.writer.sessionSteps(PARTS, 'Name', value, ...)
%   assigns each part (ndi.v2.writer.part, or ndi.v2.writer.readFolder's
%   PARTS) to a step of one session's import, in the order decided in [the
%   order of an import's steps] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27;
%   VH-Lab/NDI-matlab#1508): "one session's import runs: entity and rig
%   rows; then epochs (sync or from a table); then rows naming epochs; then
%   stimulus decoding; then matching rigs that record at once (clock
%   alignments). Each step is its own commit".
%
%   STEPS is a 1x5 struct array, in that order, every step present:
%     name    'entities and rigs', 'epochs', 'rows naming epochs',
%             'stimulus decoding', 'rig matching'
%     parts   the parts of PARTS in it, in their given order
%     labels  their labels
%     rows    their main-sheet rows (the denominator)
%   WHERE is a cellstr, one per part: the step it was put in.
%
%   A part goes to (Builder's choices, from what a part's template and
%   header show; the decision names the steps, not the rule):
%     'epochs'              an entity part of the recording epoch type
%                           (epochs from a table: [epochs from a table])
%     'rig matching'        a clock_alignment part
%     'rows naming epochs'  any other part whose main sheet has an `epoch`,
%                           `epoch_id` or `frame_session` column with a
%                           value: a per-epoch fact names its epoch by
%                           session + epoch name ([epochs from a table],
%                           Jess Haley, 2026-12-27: "per-epoch facts name
%                           their epoch by session + epoch name"), and a
%                           frame named within a session is an epoch (or
%                           a group of epochs): sessions, studies and the
%                           dataset are keyed by dataset, with no
%                           `frame_session`
%     'entities and rigs'   every other part
%   'stimulus decoding' holds no parts: decoding is a step the runner calls
%   (ndi.v2.writer.runSession's 'StimulusDecoding', built by
%   ndi.v2.writer.decodeStimuli from each epoch's stimulus records); no
%   writer template decodes stimuli. A statement about an epoch whose header has none
%   of those columns (its frame given by `frame_id` alone) is not seen to
%   name one; give its step with 'Steps', or
%   it is planned in the first step, where the epoch is not there yet and
%   the row is refused ('unresolved'), never guessed.
%
%   Options:
%     'Steps'      a struct (part label -> step name, label made a valid
%                  field name by matlab.lang.makeValidName) or an Nx2 cell
%                  of {label, step}: a step named for a part wins over the
%                  rule above; 'stimulus decoding' cannot be named
%     'EpochType'  the recording epoch node (default EMPTY:0000383, as
%                  ndi.v2.writer.context's ctx.epochType)
%
%   See also ndi.v2.writer.runSession.

p = inputParser;
p.addParameter('Steps', {});
p.addParameter('EpochType', 'EMPTY:0000383');
p.parse(varargin{:});
o = p.Results;
names = {'entities and rigs', 'epochs', 'rows naming epochs', 'stimulus decoding', 'rig matching'};
given = givenSteps(o.Steps);
where = cell(1, numel(parts));
for k = 1:numel(parts)
    lab = char(parts(k).label);
    at = find(strcmp(given(:, 1), lab) | strcmp(given(:, 1), matlab.lang.makeValidName(lab)), 1);
    if ~isempty(at)
        s = given{at, 2};
        if ~any(strcmp(names, s)) || strcmp(s, 'stimulus decoding')
            error('ndi:v2:writer:badStep', ['Part "%s" is given the step "%s"; a part goes to one of: ' ...
                'entities and rigs, epochs, rows naming epochs, rig matching.'], lab, s);
        end
        where{k} = s;
    else
        where{k} = ruleStep(parts(k), char(o.EpochType));
    end
end
labels = arrayfun(@(q) char(q.label), parts, 'UniformOutput', false);
for g = 1:size(given, 1)
    if ~any(strcmp(labels, given{g, 1}) | strcmp(matlab.lang.makeValidName(labels), given{g, 1}))
        error('ndi:v2:writer:badStep', '''Steps'' names a part "%s" the import does not have.', given{g, 1});
    end
end
steps = struct('name', names, 'parts', [], 'labels', {{}}, 'rows', 0);
for s = 1:numel(names)
    in = strcmp(where, names{s});
    steps(s).parts = parts(in);
    steps(s).labels = arrayfun(@(q) char(q.label), parts(in), 'UniformOutput', false);
    steps(s).rows = sum(arrayfun(@(q) mainRows(q), parts(in)));
end
end

function g = givenSteps(s)
g = cell(0, 2);
if isempty(s)
    return;
end
if isstruct(s)
    f = fieldnames(s);
    g = [f, struct2cell(s)];
    return;
end
g = s;
if size(g, 2) ~= 2
    error('ndi:v2:writer:badStep', '''Steps'' is a struct or an Nx2 cell {label, step}.');
end
g(:, 1) = cellfun(@char, g(:, 1), 'UniformOutput', false);
g(:, 2) = cellfun(@char, g(:, 2), 'UniformOutput', false);
end

function s = ruleStep(part, epochType)
spec = part.spec;
if strcmp(spec.kind, 'clock_alignment')
    s = 'rig matching';
    return;
end
if strcmp(spec.kind, 'entity')
    at = find(strcmp({spec.fixed.path}, 'entity_type'), 1);
    if ~isempty(at) && strcmp(char(spec.fixed(at).value.node), epochType)
        s = 'epochs';
        return;
    end
end
m = mainSheet(part);
if ~isempty(m)
    for c = find(ismember(m.columns, {'epoch', 'epoch_id', 'frame_session'}))
        if any(cellfun(@hasValue, m.cells(:, c)))
            s = 'rows naming epochs';
            return;
        end
    end
end
s = 'entities and rigs';
end

function m = mainSheet(part)
% the main sheet of a part: its rows as a sheet, or as ndi.v2.writer.readInput reads them
m = [];
if isfield(part, 'rows') && ~isempty(part.rows)
    m = ndi.v2.writer.readInput(part.rows, [], part.spec);
elseif isfield(part, 'sheets') && ~isempty(part.sheets)
    m = part.sheets;
end
if ~isempty(m)
    at = find(strcmp({m.name}, 'main'), 1);
    if isempty(at)
        at = 1;
    end
    m = m(at);
end
end

function n = mainRows(part)
m = mainSheet(part);
n = 0;
if ~isempty(m)
    n = size(m.cells, 1);
end
end

function tf = hasValue(v)
if ischar(v) || isstring(v)
    tf = ~isempty(strtrim(char(v)));
else
    tf = ~isempty(v);
end
end
