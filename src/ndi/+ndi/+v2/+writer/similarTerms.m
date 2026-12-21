function out = similarTerms(label, terms, maxCount)
%SIMILARTERMS Registered terms whose name or synonym is like LABEL, ranked.
%
%   OUT = ndi.v2.writer.similarTerms(LABEL, TERMS) returns the registered
%   terms a person who wrote LABEL may have meant, best first, so a term the
%   registry already holds is used rather than staged again (tenet T19: a
%   term already used in an NDI dataset first, then an existing ontology
%   term, and only then a new one). The writer shows them with a `not in
%   registry` refusal and with each staged term (did-schema
%   docs/plans/did_v2_writer_spec.md section 10). They are suggestions only:
%   nothing is rewritten to a suggestion, and a synonym is never taken as the
%   registered term (did2.schema.termRegistered does not read synonyms).
%
%   TERMS is a struct array, one per registered term: `node`, `name`, and
%   `synonyms` (a cellstr; {} or absent when none). OUT is a struct array,
%   at most MAXCOUNT (default 5) entries: `node`, `name`, `match` and `via`
%   (the name or synonym that matched).
%
%   Builder's choice (the ranking; the flow's look is mockups to Jess Haley):
%   a text matches LABEL as, best first,
%     1 'name'      the term's name, ignoring case, spaces, underscores and
%                   hyphens (did2.schema.termNameKey's comparison);
%     2 'synonym'   one of its synonyms, compared the same way;
%     3 'words'     every word of one is a word of the other (words: runs of
%                   letters and digits, any case);
%     4 'contains'  one contains the other, compared as in 1, the shorter
%                   at least 4 characters long.
%   A term's best match counts; ties go to the name closest in length to
%   LABEL, then alphabetical order. It is plain code (no Map, no table), so
%   it ports to Python as it is.
%
%   See also ndi.v2.writer.plan, ndi.v2.writer.suggestTerms.

if nargin < 3 || isempty(maxCount)
    maxCount = 5;
end
out = struct('node', {}, 'name', {}, 'match', {}, 'via', {});
label = strtrim(char(label));
if isempty(label) || isempty(terms)
    return;
end
if iscell(terms)
    terms = [terms{:}];
end
names = {'name', 'synonym', 'words', 'contains'};
lk = nameKey(label);
lw = wordsOf(label);
rank = zeros(1, numel(terms));
via = cell(1, numel(terms));
for k = 1:numel(terms)
    t = terms(k);
    texts = {char(t.name)};
    kinds = 1;
    if isfield(t, 'synonyms') && ~isempty(t.synonyms)
        syn = t.synonyms;
        if ischar(syn)
            syn = {syn};
        end
        texts = [texts, cellfun(@char, reshape(syn, 1, []), 'UniformOutput', false)]; %#ok<AGROW>
        kinds = [kinds, 2 * ones(1, numel(syn))]; %#ok<AGROW>
    end
    best = 0;
    for m = 1:numel(texts)
        r = matchRank(lk, lw, texts{m}, kinds(m));
        if r > 0 && (best == 0 || r < best)
            best = r;
            via{k} = texts{m};
        end
    end
    rank(k) = best;
end
hit = find(rank > 0);
if isempty(hit)
    return;
end
gap = arrayfun(@(k) abs(numel(char(terms(k).name)) - numel(label)), hit);
nm = arrayfun(@(k) lower(char(terms(k).name)), hit, 'UniformOutput', false);
[~, byName] = sort(nm);
alpha = zeros(1, numel(hit));
alpha(byName) = 1:numel(hit);
[~, o] = sortrows([rank(hit)', gap', alpha']);
hit = hit(o);
for k = hit(1:min(maxCount, numel(hit)))
    out(end+1) = struct('node', char(terms(k).node), 'name', char(terms(k).name), ...
        'match', names{rank(k)}, 'via', via{k}); %#ok<AGROW>
end
end

function r = matchRank(lk, lw, text, kind)
% 1 name, 2 synonym, 3 words, 4 contains; 0 no match
r = 0;
tk = nameKey(text);
if isempty(tk)
    return;
end
if strcmp(tk, lk)
    r = kind;
    return;
end
tw = wordsOf(text);
if ~isempty(tw) && ~isempty(lw) && (all(ismember(lw, tw)) || all(ismember(tw, lw)))
    r = 3;
    return;
end
shorter = min(numel(tk), numel(lk));
if shorter >= 4 && (~isempty(strfind(tk, lk)) || ~isempty(strfind(lk, tk)))
    r = 4;
end
end

function k = nameKey(s)
% did2.schema.termNameKey's comparison, written out so this file needs no DID
k = lower(regexprep(char(s), '[\s_\-]', ''));
end

function w = wordsOf(s)
w = unique(regexp(lower(char(s)), '[a-z0-9]+', 'match'));
end
