function [text, ok] = dateText(cell)
%DATETEXT The date text a date value cell holds, on either date leaf.
%
%   [TEXT, OK] = ndi.v2.dateText(CELL) reads one date value cell (a struct,
%   or a one-element cell or struct array of them): its `datetime` ([the
%   date leaf becomes datetime], Decided by Jess Haley, 2026-12-03), else its
%   `instant` (the `date` leaf before the rename). TEXT is char; OK is false,
%   and TEXT '', when CELL holds neither.
%
%   See also ndi.v2.dateLeaf, ndi.v2.statementValue.
text = '';
ok = false;
if iscell(cell)
    if isempty(cell), return; end
    cell = cell{1};
end
if ~isstruct(cell) || isempty(cell), return; end
cell = cell(1);
for f = {'datetime', 'instant'}
    if isfield(cell, f{1}) && ~isempty(cell.(f{1}))
        v = cell.(f{1});
        if iscell(v), v = v{1}; end
        text = char(string(v));
        ok = true;
        return;
    end
end
end
