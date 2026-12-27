function nodes = datasetKeyedTypes(schemaPath)
%DATASETKEYEDTYPES The entity types the v2 writer keys by dataset + local_identifier.
%
%   NODES = ndi.v2.writer.datasetKeyedTypes(SCHEMAPATH) returns the nodes
%   (a cellstr) of the entity types whose natural key is dataset +
%   local_identifier; every other entity type is keyed by its owning
%   session + local_identifier (did-schema docs/plans/did_v2_writer_spec.md
%   section 4.1). They are:
%     - organisms and sessions ([v2 writer design], Jess Haley,
%       2026-12-18);
%     - the dataset-level kinds ([dataset-level entities are keyed by
%       dataset], Jess Haley, 2026-12-21: "people, organizations, strains
%       and the other session-less kinds"): the entity types of the binding
%       registry's `session_less_kinds` (did2.database.sessionLessKinds,
%       read under SCHEMAPATH), Organism Strain (NCIT:C14419), and Product
%       (schema:Product: [a product is dataset-level], Jess Haley,
%       2026-12-22, "a catalogue item a strain or subject points at by
%       `distributed as`, is keyed by dataset like a strain").
%
%   Strains and products are listed here and not in `session_less_kinds`:
%   that list is who may have no session membership, and a strain or a
%   product takes the sessions of the documents that point at it, so one
%   that nothing uses is still an orphan (did-schema [relations place by
%   link and by containment] (3), Jess Haley, 2026-12-11). Being keyed by
%   dataset says only that it has no OWNING session: one strain or product
%   is one entity across the dataset. A study (NCIT:C63536) is
%   dataset-level ([the four experimental units], Jess Haley, 2026-12-22: "A
%   study is a designed investigation ... that may span sessions; it is
%   dataset-level and links to its sessions and subjects by relations"), so
%   it is keyed by dataset too; [a study is on the dataset-level list] adds
%   it to `session_less_kinds` after this build, and it is then read from
%   there as well.
%
%   A recording epoch (EMPTY:0000383) is NOT among them: it is keyed by its
%   session + local_identifier (did-schema did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley,
%   2026-12-27 [recording epochs are keyed by session]; it replaces the
%   epoch half of [v2 writer design]). Epoch names
%   repeat across sessions (`t00001` in every session of a lab), so one
%   dataset-wide key would merge different epochs. An epoch row has a
%   required `session` column and writes its isPartOf that session
%   (ndi.v2.writer.kindSpec, ndi.v2.writer.plan).
%
%   With no registry the list is the organism, session, strain, product and
%   study nodes alone.
%
%   See also did2.database.sessionLessKinds, ndi.v2.writer.kindSpec,
%   ndi.v2.writer.context.

if nargin < 1
    schemaPath = '';
end
k = did2.database.sessionLessKinds(schemaPath);
nodes = unique([{'COB:0000022', 'NCIT:C67447', 'NCIT:C14419', 'schema:Product', ...
    'NCIT:C63536'}, ...
    reshape(k.type_nodes, 1, [])], 'stable');
end
