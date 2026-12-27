function [code, sentence] = canonicalAgreement(cellv, cellName, leaf, value, relTol)
%CANONICALAGREEMENT Whether a value cell's given canonical number agrees with its source number.
%
%   [CODE, SENTENCE] = ndi.v2.writer.canonicalAgreement(CELLV, CELLNAME, LEAF,
%   VALUE) checks a row that gives both a canonical column and
%   source_numeric / source_unit. LEAF and VALUE are the column and number
%   the source converts to (ndi.v2.writer.canonicalValue, through
%   did2.convert.toCanonical: [units convert through the registry], Jess
%   Haley, 2026-12-21). CELLV is the cell as the row gives it.
%
%   CODE is '' when CELLV.(LEAF) equals VALUE within a relative tolerance
%   (RELTOL, default 1e-9, so a floating-point rounding of the factor is
%   not a disagreement; two NaNs agree), else 'disagree':
%     - the row does not give LEAF (it gives another canonical column than
%       the one its source unit converts to), or
%     - CELLV.(LEAF) is not numeric, is another size, or differs from VALUE.
%   SENTENCE says what was given and what the source converts to.
%
%   Plain code, the same in any language.
%
%   See also ndi.v2.writer.canonicalValue, ndi.v2.writer.plan.

if nargin < 5 || isempty(relTol)
    relTol = 1e-9;
end
code = '';
sentence = '';
src = sprintf('%s.source_numeric %s in %s', char(cellName), numText(cellv.source_numeric), ...
    unitText(cellv.source_unit));
if ~isfield(cellv, leaf)
    code = 'disagree';
    sentence = sprintf(['%s converts to %s.%s = %s, but the row gives another canonical column. ' ...
        'Give %s.%s, or leave the canonical column out to derive it.'], ...
        src, char(cellName), leaf, numText(value), char(cellName), leaf);
    return;
end
g = cellv.(leaf);
if ~isnumeric(g) || ~isequal(size(g), size(value)) || ~agrees(double(g), double(value), relTol)
    code = 'disagree';
    sentence = sprintf(['%s.%s is %s, but %s converts to %s. Correct one of them, or leave ' ...
        '%s.%s out to derive it.'], char(cellName), leaf, numText(g), src, numText(value), ...
        char(cellName), leaf);
end
end

function tf = agrees(a, b, relTol)
both = isnan(a) & isnan(b);
scale = max(abs(a), abs(b));
tf = all(both(:) | abs(a(:) - b(:)) <= relTol * scale(:));
end

function t = numText(v)
if isnumeric(v) || islogical(v)
    t = mat2str(double(v), 15);
else
    t = '(not a number)';
end
end

function t = unitText(u)
t = '(no unit)';
if isstruct(u) && isscalar(u)
    if isfield(u, 'name') && ~isempty(u.name)
        t = char(u.name);
    elseif isfield(u, 'node') && ~isempty(u.node)
        t = char(u.node);
    end
end
end
