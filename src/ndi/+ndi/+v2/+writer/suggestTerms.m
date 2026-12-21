function sub = suggestTerms(where)
%SUGGESTTERMS The staged terms a database holds, gathered into one submission.
%
%   SUB = ndi.v2.writer.suggestTerms(WHERE) reads the staged terms of the v2
%   database WHERE names (an ndi.dataset, an ndi.session with a v2 database,
%   or a did2.database.sqlitedb) and returns them as one submission (data;
%   its form and where it goes are Waltham-Data-Science/did-schema#605, the
%   flow's look is mockups to Jess Haley). It writes nothing.
%
%   It builds did-schema docs/plans/did_v2_writer_spec.md section 10
%   ([v2 writer design], Jess Haley, 2026-12-18: "terms not in the registry
%   may be staged (label + definition) and submitted with `suggestTerms`"):
%   "per term, the label, the definition, the optional ontology and node,
%   the fields that use it, how many current documents use it, and one
%   example row".
%
%   SUB, denominators first:
%     documents, scanned, retracted, v1_not_scanned
%                   what did2.database.sqlitedb.stagedTermsInUse read
%     listed        how many labels the database's staged-term list holds
%                   (did2.database.sqlitedb.stagedTerms), resolved ones
%                   included
%     terms         one per term submitted (below)
%   Each entry of `terms`:
%     label, definition, ontology, node   as staged ('' when not given)
%     staged_by, staged_at                who staged it, and when
%     listed        true when it is on the staged-term list; false for a
%                   term a current document holds with no node that no
%                   writer call staged (a migrated or hand-written
%                   document): it has no definition yet
%     registry      what the term registry holds under the label
%                   (stagedTermsInUse's note; 'not in use' when no current
%                   document holds it)
%     fields        the field paths that use it ('conditions.variable';
%                   array positions dropped)
%     documents     how many current, not retracted documents use it
%     example       one document that uses it: `id`, `class`, `path`
%                   (empty when none does)
%     similar       registered terms like it (ndi.v2.writer.similarTerms)
%
%   Builder's choices: a term is submitted when a current document uses it
%   or it is on the list and not resolved (a listed term no document uses
%   any more is still submitted: it was staged and not withdrawn); the
%   example is a document, not an input row (the database keeps no input
%   rows); a resolved term is left out unless a document still holds it.
%
%   See also ndi.v2.suggestTerms, ndi.v2.resolveStagedTerms,
%   did2.database.sqlitedb.stagedTerms.

[ctx, db] = ndi.v2.writer.context(where);
if ~ismember('stagedTerms', methods(db))
    error('ndi:v2:writer:noStagedTermList', ...
        'This database keeps no staged-term list (DID-matlab without did2.database.sqlitedb.stagedTerms).');
end
list = db.stagedTerms();
use = db.stagedTermsInUse();
sub = struct('documents', use.documents, 'scanned', use.scanned, 'retracted', use.retracted, ...
    'v1_not_scanned', use.v1_not_scanned, 'listed', list.listed, 'terms', []);
terms = struct('label', {}, 'definition', {}, 'ontology', {}, 'node', {}, 'staged_by', {}, ...
    'staged_at', {}, 'listed', {}, 'registry', {}, 'fields', {}, 'documents', {}, ...
    'example', {}, 'similar', {});
listedLabels = reshape({list.terms.label}, 1, []);
usedOnly = setdiff(reshape({use.terms.name}, 1, []), listedLabels, 'stable');
labels = [listedLabels, reshape(usedOnly, 1, [])];
for k = 1:numel(labels)
    label = labels{k};
    at = find(strcmp({list.terms.label}, label), 1);
    inUse = find(strcmp({use.uses.name}, label));
    if isempty(inUse) && (isempty(at) || ~isempty(list.terms(at).resolved_node))
        continue;
    end
    e = struct('label', label, 'definition', '', 'ontology', '', 'node', '', 'staged_by', '', ...
        'staged_at', '', 'listed', ~isempty(at), 'registry', 'not in use', 'fields', {{}}, ...
        'documents', 0, 'example', struct('id', {}, 'class', {}, 'path', {}), ...
        'similar', ctx.similar(label));
    if ~isempty(at)
        t = list.terms(at);
        e.definition = t.definition;
        e.ontology = t.ontology;
        e.node = t.node;
        e.staged_by = t.staged_by;
        e.staged_at = t.staged_at;
    end
    if ~isempty(inUse)
        u = use.uses(inUse);
        e.registry = u(1).registry;
        e.fields = unique(cellfun(@fieldPathOf, {u.path}, 'UniformOutput', false), 'stable');
        e.documents = numel(unique({u.id}));
        cls = '';
        b = ctx.get(u(1).id);
        if isstruct(b) && isfield(b, 'document_class')
            cls = char(b.document_class.class_name);
        end
        e.example = struct('id', u(1).id, 'class', cls, 'path', u(1).path);
    end
    terms(end+1) = e; %#ok<AGROW>
end
sub.terms = terms;
end

function p = fieldPathOf(jsonPath)
% '$.conditions[0].variable' -> 'conditions.variable'
p = regexprep(char(jsonPath), '^\$\.?', '');
p = regexprep(p, '\[\d+\]', '');
end
