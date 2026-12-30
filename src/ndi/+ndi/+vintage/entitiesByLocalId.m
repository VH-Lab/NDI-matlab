function [found, foundLids] = entitiesByLocalId(S, lids)
%ENTITIESBYLOCALID The session's entities whose local identifier is one of LIDS.
%
%   FOUND = ndi.vintage.entitiesByLocalId(SESSION, LIDS) is a cell of light
%   entity documents (base.id and entity.local_identifier, ndi.vintage.valueDocs)
%   in database order: the session's entities whose `entity.local_identifier`
%   is in LIDS (a cellstr), the documents `isa entity & local_identifier in
%   LIDS & in the session` matches. They are taken from one read of every
%   entity's local identifier in the session, kept for the call when
%   ndi.vintage.elementFieldsScope is open, so the epoch-table readers
%   (ndi.vintage.ingestedArchives, ndi.vintage.ingestedEpochs) share it.
%   FOUND is [] when the database cannot answer from its index; the caller
%   then searches as before.
%
%   [FOUND, FOUNDLIDS] = ndi.vintage.entitiesByLocalId(SESSION, LIDS) also
%   gives each found document's local identifier (char, '' when it has
%   none), in the order of FOUND: the identifiers this function read to
%   choose them, so a caller that files FOUND by local identifier reads none
%   again. ndi.vintage.ingestedArchives filed Dab's 1,579 epoch entities by
%   reading each one's identifier once per 200 epochs asked (14,461
%   ndi.v2.blockOf calls, 1.85 s of the 21.6 s v2 probes phase under the
%   profiler, NDI-matlab run 52721624692). FOUNDLIDS is [] when FOUND is.
%
%   See also ndi.vintage.ingestedArchives, ndi.vintage.ingestedEpochs.

lids = reshape(cellstr(lids), 1, []);
key = ['entities|' char(S.id())];
[all_, hit] = ndi.vintage.elementFieldsScope('get', key);
if ~hit
    docs = ndi.vintage.valueDocs(S, ndi.query('', 'isa', 'entity', '') & ...
        ndi.v2.sessionScopeQuery(S.id()), ...
        {'entity.local_identifier'}, 'entity');
    all_ = struct('docs', {docs}, 'lids', {{}});
    if iscell(docs)
        all_.lids = cellfun(@(d) localId(d), docs, 'UniformOutput', false);
    end
    ndi.vintage.elementFieldsScope('put', key, all_);
end
found = [];
foundLids = [];
if iscell(all_.docs)
    keep = ismember(all_.lids, lids);
    found = all_.docs(keep);
    foundLids = all_.lids(keep);
end
end

function lid = localId(d)
% an entity's local identifier as char, '' when it has none. Every document
% here is an `isa entity` light document (ndi.vintage.valueDocs), so a
% top-level `local_identifier` on a flat one is the field ndi.v2.blockOf
% reads; it is read directly, without blockOf's class-chain walk for each
% of the session's entities, and blockOf reads any other shape, as before
lid = '';
p = d.document_properties;
if isfield(p, 'local_identifier') && ndi.v2.isFlatDocument(p)
    v = p.local_identifier;
else
    v = ndi.v2.blockOf(p, 'entity', 'local_identifier', []);   % either layout
end
if ischar(v) || (isstring(v) && isscalar(v)); lid = char(v); end
end
