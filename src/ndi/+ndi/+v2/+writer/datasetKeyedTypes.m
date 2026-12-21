function nodes = datasetKeyedTypes(schemaPath)
%DATASETKEYEDTYPES The entity types the v2 writer keys by dataset + local_identifier.
%
%   NODES = ndi.v2.writer.datasetKeyedTypes(SCHEMAPATH) returns the nodes
%   (a cellstr) of the entity types whose natural key is dataset +
%   local_identifier; every other entity type is keyed by its owning
%   session + local_identifier (did-schema docs/plans/did_v2_writer_spec.md
%   section 4.1). They are:
%     - organisms, sessions and recording epochs ([v2 writer design], Jess
%       Haley, 2026-12-18);
%     - the dataset-level kinds ([dataset-level entities are keyed by
%       dataset], Jess Haley, 2026-12-21: "people, organizations, strains
%       and the other session-less kinds"): the entity types of the binding
%       registry's `session_less_kinds` (did2.database.sessionLessKinds,
%       read under SCHEMAPATH), and Organism Strain (NCIT:C14419).
%
%   A strain is listed here and not in `session_less_kinds`: that list is
%   who may have no session membership, and a strain takes the sessions of
%   the documents that point at it, so one that nothing uses is still an
%   orphan (did-schema [relations place by link and by containment] (3),
%   Jess Haley, 2026-12-11). Being keyed by dataset says only that a strain
%   has no OWNING session: one strain is one entity across the dataset.
%   Study (NCIT:C63536) is not listed: whether a study is dataset-level is
%   open (Waltham-Data-Science/did-schema#610). Product (schema:Product) is
%   not listed: the decision does not name it.
%
%   With no registry the list is the organism, session, epoch and strain
%   nodes alone.
%
%   See also did2.database.sessionLessKinds, ndi.v2.writer.kindSpec,
%   ndi.v2.writer.context.

if nargin < 1
    schemaPath = '';
end
k = did2.database.sessionLessKinds(schemaPath);
nodes = unique([{'COB:0000022', 'NCIT:C67447', 'EMPTY:0000383', 'NCIT:C14419'}, ...
    reshape(k.type_nodes, 1, [])], 'stable');
end
