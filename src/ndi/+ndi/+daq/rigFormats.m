function T = rigFormats()
%RIGFORMATS NDI's lookup from a rig's epoch file formats to the classes that read them.
%
%   T = ndi.daq.rigFormats() is a struct array, one row per file format a
%   rig's epochs can hold, with fields
%     name          the format term's name, as the decision line spells it
%     node          the format term's node, or '' while it is not minted
%     reader        the ndi.daq.reader class that reads the rig's data from
%                   files of this format, or ''
%     precedence    when a rig's formats name several readers, the reader of
%                   the highest precedence reads the rig (a stimulus layout
%                   that adds text files to a Spike2 file outranks the plain
%                   Spike2 reader)
%     probeMap      the epoch probe map class that reads a file of this
%                   format as the epoch's probe map, or ''
%     metadataReader  the ndi.daq.metadatareader class that reads a file of
%                   this format as the epoch's stimulus parameters, or ''
%     system        the ndi.daq.system class of a rig whose reader comes from
%                   this row, or ''
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md:
%   Decided by Jess Haley, 2026-12-11 [reader lookup in NDI code]: "the
%   format-to-reader-class lookup lives in NDI-matlab code, not in a
%   did-schema registry (T22)."
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the
%   rig]: "NDI chooses the reader class in code from the format and the
%   reading software, and stores no class name as data."
%   Decided by Jess Haley, 2026-12-11 [rig file questions settled] (3): "with
%   no file roles ... the format term is the only thing that tells NDI which
%   file holds what."
%
%   The rows are the file kinds of the v1 rigs in the B, Dab, 20211116 and
%   Soph corpora, each with the class v1 used for it (filenavigator
%   epochprobemap_class, daqreader, daqmetadatareader). Their terms are
%   decided in did_v2_go_forward_class_audit.md: [Intan RHD format term],
%   [Spike2 files are the openMINDS content type], [VH-Lab and NDI probe
%   list formats], [VH-Lab stimulus file formats], [rig clock alignment
%   shape] (1). The EMPTY terms are not minted yet; their rows match by name
%   until the node is filled in here.
%
%   Not here, and why (questions for the team, did-schema #414): the
%   Dabrowska '<stem>.mat' files and the Rayo lab '._epochprobemap.txt'
%   files have no decided format term; NDR-read rigs (v1 daqreader_ndr) need
%   the reading software ([DAQ setup is statements about the rig]: "a
%   relation to the software that reads its files"), whose relation term is
%   not decided.
%
%   See also ndi.daq.rigClasses.

row = @(name, node, reader, precedence, probeMap, metadataReader, system) struct( ...
    'name', name, 'node', node, 'reader', reader, 'precedence', precedence, ...
    'probeMap', probeMap, 'metadataReader', metadataReader, 'system', system);
vhProbeMap = 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab';
T = [ ...
    row('Intan RHD format', '', 'ndi.daq.reader.mfdaq.intan', 1, '', '', 'ndi.daq.system.mfdaq'), ...
    row('application/vnd.spike2.sonpy.son', 'openminds:contentTypes/application_vnd.spike2.sonpy.son', ...
        'ndi.daq.reader.mfdaq.cedspike2', 1, '', '', 'ndi.daq.system.mfdaq'), ...
    row('VH-Lab stimulus trigger times format', '', ...
        'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2', 2, vhProbeMap, '', 'ndi.daq.system.mfdaq'), ...
    row('VH-Lab vertical blanking times format', '', '', 0, '', '', ''), ...
    row('NewStim stimulus record MAT layout', '', '', 0, '', 'ndi.daq.metadatareader.NewStimStims', ''), ...
    row('VH-Lab reference list format', '', '', 0, '', '', ''), ...
    row('VH-Lab channel grouping format', '', '', 0, vhProbeMap, '', ''), ...
    row('NDI epoch probe map format', '', '', 0, 'ndi.epoch.epochprobemap_daqsystem', '', ''), ...
    row('linear clock mapping text format', '', '', 0, '', '', '') ...
    ];
end
