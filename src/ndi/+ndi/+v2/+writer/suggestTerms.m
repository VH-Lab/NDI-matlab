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
%     unused        the open listed labels no current document uses: left
%                   out of `terms` and kept on the list ([an unused staged
%                   term is not submitted], Jess Haley, 2026-12-21)
%     bindings      the open staged bindings the registry does not yet
%                   hold ([one contribution workflow for terms and
%                   bindings], [a staged variable stages its binding],
%                   [bindings can be staged]): variable, kind, value_kind,
%                   class, units, ontologies, `field` and `values` (a
%                   value added to a fixed list: [adding a value to a fixed
%                   list is a widening]), staged_by, staged_at, and
%                   `documents` for a staged variable (how many current
%                   documents use its label; NaN, not measured, for a
%                   registered variable's binding)
%     ontology_lists  what `unsupported` (below) was decided from:
%                   `lookup`, how many prefixes ndi-ontology-matlab's
%                   ontology list holds (NaN, not measured, when it could
%                   not be read, with the reason in `lookup_message`), and
%                   `spelling_names`, how many prefix names did-schema's
%                   CURIE_lookups_meta.json gives to spell a staged
%                   ontology before it is checked (0 with no schema: each
%                   ontology is then checked as written)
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
%     unsupported   true when its ontology is one NDI cannot look up: not
%                   in ndi-ontology-matlab's list under the prefix
%                   did-schema spells it as (a synonym such as `taxon` is
%                   checked as `NCBITaxon`), so the relay files "add
%                   a lookup for <ontology>" ([an unsupported ontology
%                   files a lookup issue], Jess Haley, 2026-12-21; [lookups
%                   for every prefix did-schema knows], Jess Haley,
%                   2026-12-26); false otherwise (no ontology, EMPTY, or a
%                   listed prefix); [] when not measured
%                   (ndi.v2.writer.markUnsupported)
%
%   A term is submitted only when a current document uses it ([an unused
%   staged term is not submitted]). Builder's choices: the example is a
%   document, not an input row (the database keeps no input rows); a
%   staged binding is left out once the loaded registry's binding for its
%   variable admits everything it stages.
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
    'v1_not_scanned', use.v1_not_scanned, 'listed', list.listed, 'terms', [], ...
    'unused', {{}}, 'bindings', [], 'ontology_lists', []);
terms = struct('label', {}, 'definition', {}, 'ontology', {}, 'node', {}, 'staged_by', {}, ...
    'staged_at', {}, 'listed', {}, 'registry', {}, 'fields', {}, 'documents', {}, ...
    'example', {}, 'similar', {}, 'unsupported', {});
listedLabels = reshape({list.terms.label}, 1, []);
usedOnly = setdiff(reshape({use.terms.name}, 1, []), listedLabels, 'stable');
labels = [listedLabels, reshape(usedOnly, 1, [])];
for k = 1:numel(labels)
    label = labels{k};
    at = find(strcmp({list.terms.label}, label), 1);
    inUse = find(strcmp({use.uses.name}, label));
    if isempty(inUse)
        if ~isempty(at) && isempty(list.terms(at).resolved_node)
            sub.unused{end+1} = label;
        end
        continue;
    end
    e = struct('label', label, 'definition', '', 'ontology', '', 'node', '', 'staged_by', '', ...
        'staged_at', '', 'listed', ~isempty(at), 'registry', 'not in use', 'fields', {{}}, ...
        'documents', 0, 'example', struct('id', {}, 'class', {}, 'path', {}), ...
        'similar', ctx.similar(label), 'unsupported', false);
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
prefixes = ctx.ontologyPrefixes();
sub.terms = ndi.v2.writer.markUnsupported(terms, prefixes);
nLookup = NaN;
if iscell(prefixes.lookup)
    nLookup = numel(prefixes.lookup);
end
nNames = 0;
if isfield(prefixes, 'spellingNames')
    nNames = prefixes.spellingNames;
end
sub.ontology_lists = struct('lookup', nLookup, 'lookup_message', prefixes.lookupMessage, ...
    'spelling_names', nNames);
sub.bindings = bindingsOf(ctx, db, use);
end

function out = bindingsOf(ctx, db, use)
% the open staged bindings the registry does not yet hold
out = struct('variable', {}, 'field', {}, 'kind', {}, 'value_kind', {}, 'class', {}, 'units', {}, ...
    'ontologies', {}, 'values', {}, 'staged_by', {}, 'staged_at', {}, 'documents', {});
if ~ismember('stagedBindings', methods(db))
    return;
end
b = db.stagedBindings().bindings;
for k = 1:numel(b)
    x = b(k);
    if ~isempty(x.resolved_at) || covered(ctx, x)
        continue;
    end
    n = NaN;
    field = '';
    vals = {};
    if isfield(x, 'field')
        field = x.field;
        vals = x.values;
    end
    if isempty(field) && isempty(x.variable.node)
        n = numel(unique({use.uses(strcmp({use.uses.name}, x.variable.name)).id}));
    elseif ~isempty(vals) && all(cellfun(@(t) isempty(t.node), vals))
        % a fixed-list widening of staged values: the documents holding them
        names = cellfun(@(t) t.name, vals, 'UniformOutput', false);
        n = numel(unique({use.uses(ismember({use.uses.name}, names)).id}));
    end
    out(end+1) = struct('variable', x.variable, 'field', field, 'kind', x.kind, ...
        'value_kind', x.value_kind, 'class', {x.class}, 'units', {x.units}, ...
        'ontologies', {x.ontologies}, 'values', {vals}, 'staged_by', x.staged_by, ...
        'staged_at', x.staged_at, 'documents', n); %#ok<AGROW>
end
end

function tf = covered(ctx, x)
% does the loaded registry's binding admit all the staged binding states?
tf = false;
if isempty(x.variable.node) || ~isfield(ctx, 'binding') || (isfield(x, 'field') && ~isempty(x.field))
    return;
end
R = ctx.binding(x.variable);
% a row with several class/value-kind pairings (`shapes`): the one the
% staged binding's classes and value kind take
R = ndi.v2.writer.bindingShape(R, x.class, @(k) strcmp(k, char(x.value_kind)));
if ~R.found || ~strcmp(char(R.value_kind), char(x.value_kind))
    return;
end
tf = all(ismember(x.class, cellstr(R.class))) && all(ismember(lower(x.ontologies), lower(cellstr(R.ontologies))));
for k = 1:numel(x.units)
    u = x.units{k};
    tf = tf && any(cellfun(@(r) strcmpi(char(r.node), char(u.node)), R.units));
end
if isfield(x, 'values') && isfield(R, 'values')
    for k = 1:numel(x.values)
        u = x.values{k};
        tf = tf && ~isempty(u.node) && any(cellfun(@(r) strcmpi(char(r.node), char(u.node)), R.values));
    end
end
end

function p = fieldPathOf(jsonPath)
% '$.conditions[0].variable' -> 'conditions.variable'
p = regexprep(char(jsonPath), '^\$\.?', '');
p = regexprep(p, '\[\d+\]', '');
end
