function [patterns, R] = resolveTerm(patterns, ix, options)
%RESOLVETERM A search's term patterns, resolved through the term registry.
%
%   [P, R] = ndi.v2.resolveTerm(PATTERNS): PATTERNS is a pattern or a cell
%   array of them, as ndi.v2.matchTerm takes them. Each text pattern is looked
%   up in DID-schema's term registry (ndi.v2.termRegistryIndex, which is
%   did2.schema.termIndex), in this order:
%
%     node        a registered node (its prefix by key, spelling or synonym,
%                 ignoring case: did2.schema.curieKey)
%     equivalent  an id in a row's `equivalent` list (NCIm:CL1445492 is
%                 carbogen's v1 node; CHEBI:757169 is its registered one)
%     name        a registered name (case, spaces, underscores and hyphens
%                 ignored: did2.schema.termNameKey)
%     synonym     an entry in a row's `synonyms` list (as a name)
%
%   P is PATTERNS with, for each pattern that resolves, the whole row
%   appended: the registered node, each of its equivalents, the registered
%   name and each of its synonyms. So a search finds documents holding the
%   registered node AND documents still holding an old one -- carried, or
%   written before the row's node was chosen -- and a node, an equivalent, the
%   name and a synonym all search the same set. The pattern as given is kept,
%   so nothing a search found before is lost. (A name in the set matches a
%   document's name ignoring case, whatever its node, as a name pattern
%   always has: ndi.v2.matchTerm.) A pattern that does not resolve
%   (not in the registry, a wildcard, a comparison such as '>20', or no
%   registry in use) is searched as given. Non-text patterns pass through.
%   [entity search resolves a term through the registry], Jess Haley,
%   2026-11-30 (VH-Lab/NDI-matlab#1332): every search that takes a term
%   resolves it first and searches the whole set, not only when the given
%   term finds nothing.
%
%   A NAME TWO REGISTERED TERMS SHARE resolves to every one of them (did-schema
%   did_v2_go_forward_class_audit.md [one name per term, per value list],
%   Jess Haley, 2026-12-31; VH-Lab/NDI-matlab#1577): 'software' is
%   IAO:0000010 (an entity type) and credit:software (a contributor role).
%   A search has no value list to choose by, so it searches every match's
%   row (each node, its equivalents, the name and its synonyms) and reports
%   each match with its node; none is picked (ndi.v2.termsNamed).
%
%   R is a struct array, one element per text pattern, with fields:
%     field       what the pattern was for: the 'Field' option ('' default),
%                 e.g. 'type', 'variable', 'value'
%     given       the pattern as given
%     resolved    true when it resolved to a registered row
%     as          'node', 'equivalent', 'name', 'synonym', or '' (unresolved)
%     node, name  the registered row's node and name ('' when unresolved,
%                 and '' when the pattern is a name several rows share:
%                 `matches` names each)
%     equivalent  the row's equivalents (a cellstr; every match's, for a
%                 shared name)
%     synonyms    the row's synonyms (a cellstr; every match's, for a
%                 shared name)
%     matches     every registered row the pattern resolved to, a struct
%                 array with fields node and name: one element for a node,
%                 an equivalent, a synonym or a name one row holds; one per
%                 row for a shared name; empty when unresolved
%     searched    the patterns searched for it (a cellstr)
%     report      e.g. '"NCIm:CL1445492" matched as CHEBI:757169 carbogen
%                 (its equivalent); searched NCIm:CL1445492, CHEBI:757169,
%                 carbogen'
%                 or '"software" matched 2 registered terms by name:
%                 IAO:0000010 software; credit:software software; searched
%                 software, IAO:0000010, credit:software'
%                 or '"room air" is not in the term registry: searched as given'
%
%   IX (default [] = ndi.v2.termRegistryIndex()) is a did2.schema.termIndex.
%
%   See also ndi.v2.termRegistryIndex, ndi.v2.matchTerm, ndi.entity.search,
%   ndi.statement.search, ndi.v2.searchStatements.

arguments
    patterns
    ix = []
    options.Field (1,:) char = ''
end
if isempty(ix)
    ix = ndi.v2.termRegistryIndex();
end
R = struct('field', {}, 'given', {}, 'resolved', {}, 'as', {}, 'node', {}, 'name', {}, ...
    'equivalent', {}, 'synonyms', {}, 'matches', {}, 'searched', {}, 'report', {});
wasCell = iscell(patterns);
if isstring(patterns), patterns = cellstr(patterns); wasCell = ~isscalar(patterns); end
if ~iscell(patterns), patterns = {patterns}; end
out = {};
for k = 1:numel(patterns)
    p = patterns{k};
    if isstring(p) && isscalar(p), p = char(p); end
    if ~ischar(p)
        out{end+1} = p; %#ok<AGROW>
        continue;
    end
    r = resolveOne(p, ix);
    r.field = options.Field;
    R(end+1) = r; %#ok<AGROW>
    out = [out, r.searched]; %#ok<AGROW>
end
% one of each text pattern, in order (non-text patterns are kept as they are)
keep = true(1, numel(out));
for k = 2:numel(out)
    if ~ischar(out{k}), continue; end
    for j = 1:k-1
        if ischar(out{j}) && strcmp(out{j}, out{k}), keep(k) = false; break; end
    end
end
patterns = out(keep);
if ~wasCell && isscalar(patterns)
    patterns = patterns{1};
end
end

function r = resolveOne(p, ix)
% one text pattern P through the index IX
arguments
    p (1,:) char
    ix
end
r = struct('field', '', 'given', p, 'resolved', false, 'as', '', 'node', '', 'name', '', ...
    'equivalent', {{}}, 'synonyms', {{}}, 'matches', struct('node', {}, 'name', {}), ...
    'searched', {{p}}, 'report', '');
t = strtrim(strrep(p, '\*', '*'));
if isempty(t)
    r.report = 'an empty pattern: searched as given';
    return;
end
if ndi.v2.hasWildcard(p)
    r.report = sprintf('"%s" is a wildcard pattern, not resolved: searched as given', p);
    return;
end
if ~isempty(regexp(t, '^(>=|<=|>|<)', 'once'))
    r.report = sprintf('"%s" is a comparison, not a term: searched as given', p);
    return;
end
if ~isstruct(ix) || ~isfield(ix, 'present') || ~ix.present
    r.report = sprintf('"%s" not resolved (no term registry in use): searched as given', p);
    return;
end
e = [];
if any(t == ':')
    key = did2.schema.curieKey(t);
    if isKey(ix.byNode, key)
        e = ix.byNode(key); r.as = 'node';
    elseif isfield(ix, 'byEquivalent') && isKey(ix.byEquivalent, key)
        e = ix.byEquivalent(key); r.as = 'equivalent';
    end
end
if isempty(e)
    key = did2.schema.termNameKey(t);
    named = ndi.v2.termsNamed(t, ix);
    if numel(named) > 1
        r = sharedName(r, p, named);
        return;
    elseif isscalar(named)
        e = named{1}; r.as = 'name';
    elseif ~isempty(key) && isfield(ix, 'bySynonym') && isKey(ix.bySynonym, key)
        e = ix.bySynonym(key); r.as = 'synonym';
    end
end
if isempty(e)
    r.report = sprintf('"%s" is not in the term registry: searched as given', p);
    return;
end
r.resolved = true;
r.node = char(e.node);
r.name = char(e.name);
r.matches = struct('node', r.node, 'name', r.name);
r.equivalent = listOf(e, 'equivalent');
r.synonyms = listOf(e, 'synonyms');
extra = [{r.node}, r.equivalent, {r.name}, r.synonyms];
extra = extra(~cellfun(@isempty, extra));
r.searched = unique([{p}, extra], 'stable');
what = strtrim(sprintf('%s %s', r.node, r.name));
how = struct('node', 'its node', 'equivalent', 'its equivalent', 'name', 'its name', ...
    'synonym', 'its synonym');
r.report = sprintf('"%s" matched as %s (%s); searched %s', p, what, how.(r.as), ...
    strjoin(r.searched, ', '));
end

function r = sharedName(r, p, named)
% P is a name several registered rows (NAMED) share: every row is searched and
% reported with its node; no one row is the match (r.node and r.name stay '')
r.resolved = true;
r.as = 'name';
extra = {};
for k = 1:numel(named)
    e = named{k};
    r.matches(end+1) = struct('node', char(e.node), 'name', char(e.name));
    eq = listOf(e, 'equivalent');
    sy = listOf(e, 'synonyms');
    r.equivalent = [r.equivalent, eq];
    r.synonyms = [r.synonyms, sy];
    extra = [extra, {char(e.node)}, eq, {char(e.name)}, sy]; %#ok<AGROW>
end
r.equivalent = unique(r.equivalent, 'stable');
r.synonyms = unique(r.synonyms, 'stable');
extra = extra(~cellfun(@isempty, extra));
r.searched = unique([{p}, extra], 'stable');
listed = strjoin(arrayfun(@(m) strtrim(sprintf('%s %s', m.node, m.name)), r.matches, ...
    'UniformOutput', false), '; ');
r.report = sprintf('"%s" matched %d registered terms by name: %s; searched %s', p, ...
    numel(r.matches), listed, strjoin(r.searched, ', '));
end

function c = listOf(e, f)
% the row's list F (`equivalent`, `synonyms`) as a 1-by-n cellstr
c = {};
if isfield(e, f) && ~isempty(e.(f))
    c = reshape(cellstr(e.(f)), 1, []);
end
end
