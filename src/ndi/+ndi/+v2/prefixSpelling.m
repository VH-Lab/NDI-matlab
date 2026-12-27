function out = prefixSpelling(prefix, index)
%PREFIXSPELLING A CURIE prefix written the way its issuer cites it.
%
%   OUT = ndi.v2.prefixSpelling(PREFIX) is the registry entry's `spelling`
%   for the prefix PREFIX names (did-schema V_eta_prefix_spelling_plan.md,
%   signed 2026-10-19: "readers match a prefix by key, spelling or synonym,
%   ignoring case"), the prefix alone, without a local id:
%   'taxon' -> 'NCBITaxon', 'pmid' -> 'PMID', 'cellosaurus' -> 'RRID'
%   (an entry `written_as` another is spelled as that one), 'WBStrain' ->
%   'WormBase' (a legacy prefix). The rules are ndi.v2.curieSpelling's, on
%   the prefix only.
%
%   A prefix the registry does not know, an empty INDEX (no
%   CURIE_lookups_meta.json read), and text that is not a prefix come back
%   as written (trimmed).
%
%   INDEX defaults to ndi.v2.curiePrefixes() (the schema on DID_SCHEMA_PATH).
%
%   See also ndi.v2.curieSpelling, ndi.v2.curiePrefixes,
%   ndi.v2.writer.markUnsupported.

arguments
    prefix {mustBeText}
    index = []   % an ndi.v2.curiePrefixes, or [] for DID_SCHEMA_PATH's
end

if isempty(index)
    index = ndi.v2.curiePrefixes();
end
out = strtrim(char(prefix));
if isempty(out) || contains(out, ':')
    return;
end
[k, ~, sp, ok] = resolveCurie([out ':x'], index);
if ok && ~isempty(k) && ~isempty(sp)
    out = sp;
end
end
