function terms = markUnsupported(terms, prefixes)
%MARKUNSUPPORTED Mark each staged term whose suggested ontology NDI cannot look up.
%
%   TERMS = ndi.v2.writer.markUnsupported(TERMS, PREFIXES) sets
%   TERMS(k).unsupported for every entry of TERMS (a struct array with an
%   `ontology` field, as ndi.v2.writer.suggestTerms builds it). It builds
%   did-schema docs/plans/did_v2_go_forward_class_audit.md [an unsupported
%   ontology files a lookup issue] (Jess Haley, 2026-12-21) and
%   [lookups for every prefix did-schema knows] (Jess Haley, 2026-12-26:
%   "once the lookups land, `markUnsupported` drops did-schema's `known`
%   list"; tracked in Waltham-Data-Science/ndi-ontology-matlab#23, whose
%   lookups landed in ndi-ontology-matlab#24). A term is unsupported when
%   NDI cannot look its ontology up: ndi-ontology-matlab is the one place
%   that says which prefixes have a lookup. NDI Cloud's term-suggestion
%   relay then files "add a lookup for <ontology>" in
%   Waltham-Data-Science/ndi-ontology-matlab (ndi-cloud-node
%   manuals/term-suggestion-relay.md).
%
%   PREFIXES (ndi.v2.writer.context's CTX.ontologyPrefixes()) has:
%     lookup   the prefixes ndi-ontology-matlab maps to an ontology it can
%              look up (ndi.ontology.getPrefixOntologyMappings, the
%              prefixes ndi.ontology.lookup dispatches on), a cellstr; []
%              when that list could not be read
%     spelling (optional) a function handle, ONT -> the prefix did-schema
%              writes ONT as (ndi.v2.prefixSpelling with the schema's
%              CURIE_lookups_meta.json: a synonym such as 'taxon' or
%              'cellosaurus' becomes 'NCBITaxon' or 'RRID'; an unknown
%              prefix, or no list read, stays as written). Each term's
%              ontology is checked under that spelling, the one
%              CTX.ontologyLookup looks it up under. Without the field the
%              ontology is checked as written.
%   Nothing here asks an ontology anything: support is read from the list.
%   A prefix did-schema knows but ndi-ontology-matlab does not map under
%   any name (its `placeholder`, which names nothing to look up) is
%   unsupported.
%
%   unsupported is:
%     false  the term names no ontology; or names EMPTY (empty-ontology,
%            whose terms the relay files there); or names a prefix whose
%            spelling is in `lookup` (compared ignoring case, as
%            ndi.ontology.lookup compares it)
%     true   the term names an ontology whose spelling is not in `lookup`
%     []     not measured: the lookup list was not read. A submission
%            holding one is refused before it is sent (termSuggestionBody:
%            `unsupported` must be true or false).
%
%   See also ndi.v2.writer.suggestTerms, ndi.v2.writer.context.

lookup = prefixes.lookup;
lookupRead = iscell(lookup);
if lookupRead
    lookup = lower(cellfun(@char, lookup, 'UniformOutput', false));
end
spell = @(o) o;
if isfield(prefixes, 'spelling') && isa(prefixes.spelling, 'function_handle')
    spell = prefixes.spelling;
end
for k = 1:numel(terms)
    ont = strtrim(char(terms(k).ontology));
    if ~isempty(ont)
        ont = char(spell(ont));
    end
    ont = lower(strtrim(ont));
    if isempty(ont) || strcmp(ont, 'empty')
        terms(k).unsupported = false;
    elseif ~lookupRead
        terms(k).unsupported = [];
    else
        terms(k).unsupported = ~any(strcmp(ont, lookup));
    end
end
end
