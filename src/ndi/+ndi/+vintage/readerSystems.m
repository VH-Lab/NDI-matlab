function [systems, soughtIds] = readerSystems(S, readerId, inSession)
%READERSYSTEMS The acquisition system a daq reader reads: its stated rig's device.
%
%   SYSTEMS = ndi.vintage.readerSystems(S, READERID, INSESSION) is a cell of
%   ndi.document: the rig device a stated rig's reader stands for. A rig is
%   its `device` entity, and its reader takes the id of the "epoch file
%   format" assertion about that device that the v1 reader's id went to
%   (did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10/11
%   [DAQ setup is statements about the rig], [rig v1 ids by own file;
%   syncgraph rebuilt] (1); ndi.daq.statedRigs). The device is then the
%   system: a recording names it by acquisition_system_id ([clock alignment
%   edge names] (3)), and its clocks are its own. No configuration names a
%   reader: the configuration shape is gone (2026-12-15 [configuration shape
%   removed]). INSESSION is not read; it is kept so the callers'
%   (ndi.vintage.ingestedArchive, ndi.vintage.ingestedArchives) signature
%   does not change.
%
%   [SYSTEMS, SOUGHTIDS] = ndi.vintage.readerSystems(...) also gives the ids
%   of the systems the answer depends on: the rig device the reader's
%   assertion names, whether or not that device is stored. A derived row
%   read through this answer records them (ndi.vintage.ingestedArchives), so
%   adding or removing the system drops the row: the device is not an edge
%   target of the reader's assertion's other documents, and without it a row
%   read before the device was removed outlived it (NDI B run 48931819773,
%   epochIndexEquivalence: 26 mismatches, all "reader after removing the
%   system").
%
%   See also ndi.vintage.ingestedArchive, ndi.vintage.ingestedArchives.
soughtIds = {};
systems = {};
if isempty(readerId)
    return;
end
a = S.database_search(ndi.v2.idQuery('exact_string', readerId, ''));
if isempty(a) || ~ndi.v2.hasBlock(a{1}.document_properties, 'assertion')
    return;
end
dev = ndi.v2.edgeIds(a{1}.document_properties, 'entity_id');
if isempty(dev)
    return;
end
soughtIds = {char(dev{1})};
systems = S.database_search(ndi.v2.idQuery('exact_string', char(dev{1}), ''));
if ~iscell(systems); systems = {}; end
end
