function R = bindingShape(R, classes, fitsKind)
%BINDINGSHAPE A registered binding narrowed to the pairing one use takes.
%
%   R = ndi.v2.writer.bindingShape(R, CLASSES, FITSKIND) takes R, a
%   registered binding as CTX.binding(V) gives it (`value_kind`, `class`,
%   and `shapes`, ndi.v2.writer.bindingShapes), and, when R.shapes holds
%   more than one class/value-kind pairing (did-schema [shared variables
%   are split by measurement], Jess Haley, 2026-12-26), sets R.value_kind
%   and R.class to the pairing that applies:
%     1. the first shape that COVERS the use (one of its classes is in
%        CLASSES, the statement's class chain; every shape covers when
%        CLASSES is empty, as for a condition's or covariate's entry) and
%        whose value kind FITSKIND accepts (a handle, KIND -> true or
%        false; [] accepts any);
%     2. else the first covering shape: the use's class is bound, with
%        another value kind (a "new value kind" refusal names that kind);
%     3. else no shape covers the use: R.class is every shape's classes,
%        and R.value_kind the first fitting shape's (the first shape's
%        when none fits), so a "direction not in binding" refusal lists
%        every bound class.
%   R with no `shapes`, or with one, is returned unchanged: a row with a
%   top-level `class` and `value_kind` reads as before.
%
%   See also ndi.v2.writer.bindingShapes, ndi.v2.writer.stagedBindings.

arguments
    R struct
    classes = {}
    fitsKind = []
end

if ~isfield(R, 'shapes') || numel(R.shapes) < 2
    return;
end
classes = textList(classes);
n = numel(R.shapes);
covers = false(1, n);
fits = false(1, n);
for k = 1:n
    covers(k) = isempty(classes) || any(ismember(textList(R.shapes(k).class), classes));
    fits(k) = isempty(fitsKind) || logical(fitsKind(char(R.shapes(k).value_kind)));
end
k = find(covers & fits, 1);
if isempty(k)
    k = find(covers, 1);
end
if ~isempty(k)
    R.value_kind = char(R.shapes(k).value_kind);
    R.class = textList(R.shapes(k).class);
    return;
end
k = find(fits, 1);
if isempty(k)
    k = 1;
end
R.value_kind = char(R.shapes(k).value_kind);
every = {};
for j = 1:n
    every = [every, textList(R.shapes(j).class)]; %#ok<AGROW>
end
R.class = unique(every, 'stable');
end

function c = textList(x)
% a 1xN cellstr from a char, a string or a cell of text
if isempty(x)
    c = {};
elseif ischar(x) || isstring(x)
    c = reshape(cellstr(x), 1, []);
elseif iscell(x)
    c = reshape(cellfun(@char, x, 'UniformOutput', false), 1, []);
else
    c = {};
end
end
