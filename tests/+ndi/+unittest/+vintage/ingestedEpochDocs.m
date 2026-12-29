function [docs, args, how] = ingestedEpochDocs(S, navId, rig, probemapClass)
%INGESTEDEPOCHDOCS The documents a migrated session holds for a navigator's ingested epochs, one per epoch.
%
%   [DOCS, ARGS, HOW] = ndi.unittest.vintage.ingestedEpochDocs(S, NAVID, RIG,
%   PROBEMAPCLASS) gives the documents ndi.vintage.ingestedEpochs reads a
%   navigator's ingested epochs from, and the arguments it reads them with:
%
%     the `ingestion_manifest`s (and v1 `epochfiles_ingested`s) the vintage
%     query finds for navigator NAVID and rig device RIG (ARGS {}, HOW
%     'ingestion_manifest'); or, where the session holds no manifest, the
%     `recording epoch` entities ndi.vintage.heldEpochs finds for RIG (ARGS
%     {'PatternId', RIG}, HOW 'recording epoch entity').
%
%   Since [ingested epochs keep their source files] (Jess Haley, 2026-12-29,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md) DID-matlab writes
%   no `ingestion_manifest` (VH-Lab/DID-matlab#741): an ingested epoch is its
%   epoch entity, whose files are its by-location bodies, and the navigator
%   reads it through ndi.vintage.heldEpochs. A test that compares reads of a
%   migrated session's ingested epochs reads the same epochs either way.
%   v1 `epochfiles_ingested` documents the vintage query finds (kept whole
%   by migration) are kept with the manifests, as the navigator reads both.
%
%   The held epochs are found by the walk ('UseIndex', false), so a test
%   comparing the derived index with a fresh read is not handed the index's
%   own answer.

docs = ndi.vintage.ingestedSearch(S, ndi.vintage.ingestedQuery(navId, S.id(), rig));
manifests = cellfun(@(d) ndi.v2.hasBlock(d.document_properties, 'ingestion_manifest'), docs);
if any(manifests) || isempty(rig)
    args = {};
    how = 'ingestion_manifest';
    return;
end
how = 'recording epoch entity';
args = {'PatternId', char(rig)};
H = ndi.vintage.heldEpochs(S, char(rig), probemapClass, 'UseIndex', false);
ids = {H(:).epoch_doc_id};
held = {};
if ~isempty(ids)
    m = ndi.vintage.docsById(S, ids);
    held = cellfun(@(i) m(i), ids, 'UniformOutput', false);
    held = held(~cellfun(@isempty, held));
end
% the v1 documents the query found (kept whole) are read with them: an
% epoch the database holds is never also a kept v1 list (the navigator
% leaves out the held epochs a list names, ExcludeEpochIds)
docs = [reshape(docs, 1, []), reshape(held, 1, [])];
end
