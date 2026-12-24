function terms = markUnsupported(terms, prefixes)
%MARKUNSUPPORTED Mark each staged term whose suggested ontology NDI cannot look up.
%
%   TERMS = ndi.v2.writer.markUnsupported(TERMS, PREFIXES) sets
%   TERMS(k).unsupported for every entry of TERMS (a struct array with an
%   `ontology` field, as ndi.v2.writer.suggestTerms builds it). It builds
%   did-schema docs/plans/did_v2_go_forward_class_audit.md [an unsupported
%   ontology files a lookup issue] (Jess Haley, 2026-12-21): "`suggestTerms`
%   marks a staged term whose suggested ontology is unsupported (not in
%   ndi-ontology-matlab, not a prefix did-schema knows)". NDI Cloud's
%   term-suggestion relay then files "add a lookup for <ontology>" in
%   Waltham-Data-Science/ndi-ontology-matlab (ndi-cloud-node
%   manuals/term-suggestion-relay.md).
%
%   PREFIXES (ndi.v2.writer.context's CTX.ontologyPrefixes()) has:
%     lookup   the prefixes ndi-ontology-matlab maps to an ontology it can
%              look up (ndi.ontology.getPrefixOntologyMappings), a cellstr;
%              [] when that list could not be read
%     known    every name did-schema knows a CURIE prefix by (its
%              CURIE_lookups_meta.json, through ndi.v2.curiePrefixes), a
%              cellstr
%   Nothing here asks an ontology anything: support is read from the lists.
%
%   unsupported is:
%     false  the term names no ontology; or names EMPTY (empty-ontology,
%            whose terms the relay files there); or names a prefix in
%            `lookup` or in `known` (compared ignoring case, as
%            ndi.ontology and ndi.v2.curiePrefixes compare them)
%     true   the term names an ontology in neither list
%     []     not measured: the lookup list was not read and the prefix is
%            not one did-schema knows. A submission holding one is refused
%            before it is sent (termSuggestionBody: `unsupported` must be
%            true or false).
%
%   See also ndi.v2.writer.suggestTerms, ndi.v2.writer.context.

lookup = prefixes.lookup;
lookupRead = iscell(lookup);
if lookupRead
    lookup = lower(cellfun(@char, lookup, 'UniformOutput', false));
end
known = lower(cellfun(@char, prefixes.known, 'UniformOutput', false));
for k = 1:numel(terms)
    ont = lower(strtrim(char(terms(k).ontology)));
    if isempty(ont) || strcmp(ont, 'empty') || any(strcmp(ont, known))
        terms(k).unsupported = false;
    elseif ~lookupRead
        terms(k).unsupported = [];
    else
        terms(k).unsupported = ~any(strcmp(ont, lookup));
    end
end
end
