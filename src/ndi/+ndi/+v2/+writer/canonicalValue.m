function [leaf, value, code, sentence] = canonicalValue(sourceNumeric, sourceUnit, valueKind, cellName, leaves, convert)
%CANONICALVALUE A value cell's canonical number from its source number and unit, or why not.
%
%   [LEAF, VALUE, CODE, SENTENCE] = ndi.v2.writer.canonicalValue(SOURCENUMERIC,
%   SOURCEUNIT, VALUEKIND, CELLNAME, LEAVES, CONVERT) converts SOURCENUMERIC,
%   in SOURCEUNIT (a term {node, name}), to the canonical column of the
%   value cell CELLNAME that the unit converts to. LEAVES (cellstr) are the
%   cell's canonical columns, by leaf name ('grams'; 'molar',
%   'grams_per_liter', ... for a concentration). VALUEKIND is the row's
%   value kind ('mass', 'time', 'fraction', 'concentration', ...).
%
%   CONVERT is the conversion, called as [V, U, CONVERSION] = CONVERT(VALUE,
%   UNIT, VALUEKIND) with did2.convert.toCanonical's outputs and its
%   'OnRefusal', 'empty' behaviour (CONVERSION.field, .factor, .reason,
%   .identifier). ndi.v2.writer.context passes did2.convert.toCanonical
%   itself: the one unit conversion of v2 (did-schema
%   did_v2_go_forward_class_audit.md, Decided by Jess Haley, 2026-12-21
%   [units convert through the registry]: "one conversion function in
%   DID-matlab reads the term registry's canonical_unit and factor; the v2
%   writer and the migrators convert through it, keeping the source value
%   and unit; a percent converts to a fraction (factor 0.01) except where
%   the value kind's canonical unit is itself percent"). Nothing here holds
%   a factor or a canonical unit.
%
%   The column is the one toCanonical names (CONVERSION.field): the field of
%   the value kind's canonical list whose unit the source unit converts to.
%   So a value kind with several canonical columns (concentration) takes
%   the number in the column its unit converts to, and a unit that converts
%   to none of the kind's canonical units is refused, never written.
%
%   On success LEAF is the column's leaf name, VALUE the canonical number
%   (SOURCENUMERIC * the registry's factor), CODE and SENTENCE ''.
%   On a refusal LEAF is '', VALUE [], and CODE is
%     'wrong unit'     the unit converts to a canonical unit that is not one
%                      of the cell's canonical columns (a time in
%                      millimetre: millimetre converts to metre); or the
%                      conversion names no column of the cell
%     'no conversion'  the unit is not in the term registry, the registry
%                      records no conversion for it, the value kind declares
%                      no canonical list, there is no registry, or VALUEKIND
%                      is '' (no value kind declares the cell: nothing shows
%                      the unit is the cell's quantity, so nothing is
%                      converted). ndi.v2.writer.plan passes a named
%                      calculator's cell kind (kindSpec's valueCellKind).
%   and SENTENCE says why (toCanonical's reason) and what to give instead.
%
%   Plain code: everything outside comes through CONVERT, so it ports to
%   Python and is tested with did2.convert.toCanonical or a stand-in.
%
%   See also ndi.v2.writer.plan, did2.convert.toCanonical.

leaf = '';
value = [];
code = '';
sentence = '';
paths = strcat([char(cellName) '.'], leaves);
give = strjoin(paths, ' or ');
if isempty(strtrim(char(valueKind)))
    % with no kind, toCanonical gives the unit's own canonical unit and no
    % column, so nothing shows the unit is this cell's quantity (the plan
    % passes a named calculator's cell kind, so this is a cell no value
    % kind declares)
    code = 'no conversion';
    sentence = sprintf(['%s.source_unit %s: no value kind declares this cell, so the unit cannot be ' ...
        'checked against this cell''s canonical unit. Give %s directly.'], ...
        char(cellName), shownUnit(sourceUnit), give);
    return;
end
[v, ~, conversion] = convert(sourceNumeric, sourceUnit, char(valueKind));
if isempty(conversion.factor) || ~isempty(conversion.reason)
    why = char(conversion.reason);
    if isempty(why)
        why = 'the conversion gave no factor';
    end
    if endsWith(char(fieldOr(conversion, 'identifier')), ':wrongKind')
        code = 'wrong unit';
        sentence = sprintf(['%s.source_unit %s does not convert to this cell''s canonical unit: %s. ' ...
            'Give the number in a unit that converts to it, or give %s directly.'], ...
            char(cellName), shownUnit(sourceUnit), why, give);
    else
        code = 'no conversion';
        sentence = sprintf('No conversion for %s.source_unit %s: %s. Give %s directly.', ...
            char(cellName), shownUnit(sourceUnit), why, give);
    end
    return;
end
field = char(conversion.field);
if isempty(field) || ~any(strcmp(field, leaves))
    code = 'wrong unit';
    if isempty(field)
        to = 'no canonical column';
    else
        to = sprintf('the column %s.%s', char(cellName), field);
    end
    sentence = sprintf(['%s.source_unit %s converts to %s, which is not a canonical column of ' ...
        'this cell. Give the number in a unit that converts to %s, or give it directly.'], ...
        char(cellName), shownUnit(sourceUnit), to, give);
    return;
end
leaf = field;
value = v;
end

function t = shownUnit(u)
t = '';
if isstruct(u) && isscalar(u)
    node = char(fieldOr(u, 'node'));
    name = char(fieldOr(u, 'name'));
    if ~isempty(node) && ~isempty(name)
        t = sprintf('%s (%s)', name, node);
    elseif ~isempty(node)
        t = node;
    else
        t = sprintf('"%s"', name);
    end
elseif ischar(u) || isstring(u)
    t = sprintf('"%s"', char(u));
end
end

function v = fieldOr(s, f)
v = '';
if isstruct(s) && isfield(s, f) && ~isempty(s.(f))
    v = s.(f);
end
end
