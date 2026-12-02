function q = termQuery(path, patterns)
%TERMQUERY An ndi.query for a term field matching any of PATTERNS.
%
%   Q = ndi.v2.termQuery(PATH, PATTERNS): PATH is a term field (e.g.
%   'subject_statement.variable'); each pattern matches PATH.name ignoring
%   case or PATH.node (its CURIE prefix by key, spelling or synonym, ignoring
%   case; ndi.v2.curieForms) ('*' a wildcard, '\*' a literal star). Q is []
%   when nothing can be sent to the database: no text patterns, or a
%   wildcard and no `wildcard` operator in did2 (ndi.v2.hasWildcardOperator).
%   The database answer is a superset to recheck with ndi.v2.matchTerm (a
%   wildcard ignores case on the node too).
%
%   PATH may be {CLASSNAME, FIELDPATH}, the class and the term field's flat
%   path apart (Jess Haley, 2026-12-02 [queries rewritten to flat paths by
%   hand]): {'statement', 'variable'}, {'method', 'term'},
%   {'interaction', 'method.term'}. On a nested schema that is exactly the
%   query on [CLASSNAME '.' FIELDPATH]; on a flat schema (ndi.v2.isFlat)
%   each part is ndi.v2.classFieldQuery(CLASSNAME, [FIELDPATH '.name'|'.node'],
%   ...), the names a block had before 2026-10-08 not asked for ([no nested
%   v2; layout switch is temporary]). A PATH given as one dotted string is
%   read as written on both layouts.

arguments
    path
    patterns
end

q = [];
patterns = cellstr(patterns);
if any(cellfun(@ndi.v2.hasWildcard, patterns)) && ~ndi.v2.hasWildcardOperator()
    return;
end
if iscell(path) && ndi.v2.isFlat()
    cls = char(path{1});
    rest = char(path{2});
    makers = {@(sub, op, v) ndi.v2.classFieldQuery(cls, [rest sub], op, v, '')};
else
    if iscell(path)
        path = [char(path{1}) '.' char(path{2})];
    end
    % a block renamed 2026-10-08 is searched under both names (ndi.v2.vetaAliases)
    parts = strsplit(char(path), '.');
    paths = cellfun(@(b) strjoin([{b}, parts(2:end)], '.'), ndi.v2.vetaAliases(parts{1}), ...
        'UniformOutput', false);
    makers = cellfun(@(pp) @(sub, op, v) ndi.query([pp sub], op, v, ''), paths, ...
        'UniformOutput', false);
end
for k = 1:numel(patterns)
    for j = 1:numel(makers)
        one = termOne(makers{j}, patterns{k});
        if isempty(q), q = one; else, q = q | one; end
    end
end
end

function one = termOne(mk, p)
% one pattern on one path: by name (ignoring case) or by node. MK(SUB, OP, V)
% is the query on the path's SUB ('.name' or '.node')
arguments
    mk function_handle
    p
end
if ndi.v2.hasWildcard(p)
    one = mk('.name', 'wildcard', p) | mk('.node', 'wildcard', p);
else
    p = strrep(p, '\*', '*');
    % a node's CURIE prefix is read by key, spelling or synonym, ignoring
    % case (did-schema V_eta_prefix_spelling_plan.md, signed 2026-10-19), so
    % the node is asked for in every form that names it (ndi.v2.curieForms);
    % the local part is rechecked exactly by ndi.v2.matchTerm
    one = mk('.name', 'exact_string_anycase', p);
    forms = ndi.v2.curieForms(p);
    for f = 1:numel(forms)
        one = one | mk('.node', 'exact_string_anycase', forms{f});
    end
end
end
