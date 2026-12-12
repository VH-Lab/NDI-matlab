function systems = readerSystems(S, readerId, inSession)
%READERSYSTEMS The acquisition systems a daq reader reads, in either shape.
%
%   SYSTEMS = ndi.vintage.readerSystems(S, READERID, INSESSION) is a cell of
%   ndi.document: the acquisition configurations of session S whose
%   `reader_id` is READERID (INSESSION scopes the search, as
%   ndi.vintage.ingestedArchive builds it), and, where no configuration names
%   the reader, the rig device a stated rig's reader stands for: once rigs are
%   stated a rig is its `device` entity, and its reader takes the id of the
%   "epoch file format" assertion about that device that the v1 reader's id
%   went to (did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-10/11 [DAQ setup is statements about the rig], [rig v1 ids by own
%   file; syncgraph rebuilt] (1); ndi.daq.statedRigs). The device is then the
%   system: a recording names it by acquisition_system_id ([clock alignment
%   edge names] (3)), and its clocks are its own.
%
%   See also ndi.vintage.ingestedArchive, ndi.vintage.ingestedArchives.
systems = ndi.vintage.sessionConfigurations(S, ndi.vintage.acquisitionConfigurationQuery() & ...
    ndi.query('', 'depends_on', 'reader_id', readerId) & inSession);
if ~isempty(systems) || isempty(readerId)
    return;
end
a = S.database_search(ndi.query('base.id', 'exact_string', readerId, ''));
if isempty(a) || ~ndi.v2.hasBlock(a{1}.document_properties, 'assertion')
    return;
end
dev = ndi.v2.edgeIds(a{1}.document_properties, 'entity_id');
if isempty(dev)
    return;
end
systems = S.database_search(ndi.query('base.id', 'exact_string', char(dev{1}), ''));
if ~iscell(systems); systems = {}; end
end
