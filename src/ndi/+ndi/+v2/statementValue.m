function [k, v, t, u] = statementValue(p)
%STATEMENTVALUE A statement's value as one comparable thing, and as text.
%
%   [K, V, T] = ndi.v2.statementValue(P): P is a statement document's
%   properties (ndi.v2.props). K is the kind of value: 'term' (V a
%   {name, node} struct), 'date' (V the ISO instant text), 'number' (V a
%   scalar in the canonical unit; a dose's one amount), 'text' (a string,
%   or the `text` kind's text), 'logical' (V true or false; T 'true' or
%   'false'), or 'none'
%   (an array, a value in a data body, a structure with no single amount,
%   or no value at all). T is V as text ('' for 'none'); U the unit of a
%   number (its canonical field, e.g. 'liters', 'celsius'). Nothing is read
%   but P: a value in a data body is 'none' without opening the body.
%
%   A value in the OLD numeric shape (logical's bare true/false, a numeric
%   cell's `source_value`, a series stored one cell per reading) is not read:
%   it is an error, 'ndi:v2:oldNumericShapeReMigrate' (ndi.value.refuseOldShape),
%   and the database is migrated again from v1 (did-schema
%   did_v2_numeric_shape_plan.md section 9 step 4, [no migrated database is
%   kept], Jess Haley, 2026-11-19).
%
%   See also ndi.v2.searchStatements, ndi.statement/summary.

arguments
    p
end

[k, v, u] = valueOf(p);
switch k
    case 'term', t = ndi.v2.termName(v);
    case {'date', 'text'}, t = v;
    case 'number', t = num2str(v, 6);
    case 'logical', t = char(string(v));
    otherwise, t = '';
end
end

function [k, v, u] = valueOf(p)
arguments
    p
end
k = 'none'; v = []; u = '';
if ndi.v2.isExternal(p)   % `external`, or `data_body` (did-schema main)
    return;
end
chain = ndi.v2.classChain(p);
c = '';
for i = 1:numel(chain)
    if any(strcmp(ndi.v2.directParents(chain{i}), 'value')), c = chain{i}; break; end
end
if isempty(c), return; end
raw = ndi.v2.valueCell(p, c, []);   % `value`, or the cell named for its kind
ndi.value.refuseOldShape(c, raw);
if iscell(raw)
    if numel(raw) ~= 1, return; end
    raw = raw{1};
end
if isstruct(raw) && numel(raw) ~= 1, return; end
if strcmp(c, 'label') && isstruct(raw) && isfield(raw, 'label') && ~isfield(raw, 'name')
    % a label cell under its new name ([three renames finished], Decided by
    % Jess Haley, 2026-12-28: label.name -> label.label) reads as the
    % {name} cell it was before
    raw = struct('name', did2.schema.slotOf(raw, 'label', 'name', ''));
end
if any(strcmp(c, {'datetime', 'date'})) && isstruct(raw) ...
        && (isfield(raw, 'datetime') || isfield(raw, 'instant'))
    % either date leaf ([the date leaf becomes datetime], Jess Haley,
    % 2026-12-03); the kind this reader returns stays 'date'
    k = 'date'; v = ndi.v2.dateText(raw); return;
end
if isstruct(raw) && all(ismember(fieldnames(raw), {'name', 'node'}))
    k = 'term'; v = raw; return;
end
if isstruct(raw) && isfield(raw, 'text')
    % the `text` value kind {text, language} (2026-10-08): compared as text
    k = 'text'; v = char(raw.text); return;
end
if ischar(raw) || isstring(raw)
    k = 'text'; v = char(raw); return;
end
if strcmp(c, 'logical') && isstruct(raw) && isfield(raw, 'logical') && ...
        (islogical(raw.logical) || isnumeric(raw.logical)) && isscalar(raw.logical)
    % logical's value is the block {logical}, as voltage's is {volts, ...}
    % (did-schema did_v2_numeric_shape_plan.md section 3, [one shape for
    % measured numbers], Jess Haley, 2026-11-17)
    k = 'logical'; v = logical(raw.logical); return;
end
if isnumeric(raw) && isscalar(raw)
    k = 'number'; v = double(raw); u = ndi.value.canonicalField(c); return;
end
if ~isstruct(raw), return; end
cf = ndi.value.canonicalField(c, raw);   % the slot the cell fills (concentration has several)
if ~isempty(cf) && isfield(raw, cf) && isnumeric(raw.(cf)) && isscalar(raw.(cf))
    k = 'number'; v = double(raw.(cf)); u = cf; return;
end
% a structured value (a dose): its one amount, if it has exactly one
amounts = []; units = {};
f = fieldnames(raw);
for i = 1:numel(f)
    s = raw.(f{i});
    sf = ndi.value.canonicalField(f{i}, raw.(f{i}));
    if isstruct(s) && isscalar(s) && ~isempty(sf) && isfield(s, sf) && isnumeric(s.(sf)) && isscalar(s.(sf))
        amounts(end+1) = double(s.(sf)); %#ok<AGROW>
        units{end+1} = sf; %#ok<AGROW>
    end
end
if isscalar(amounts)
    k = 'number'; v = amounts; u = units{1};
end
end
