function T = rigFormats()
%RIGFORMATS NDI's lookup from a rig's epoch file formats to the classes that read them.
%
%   T = ndi.daq.rigFormats() is a struct array, one row per file format a
%   rig's epochs can hold, with fields
%     name          the format term's name, as the decision line spells it
%     node          the format term's node; a format is matched by node only
%     reader        the ndi.daq.reader class that reads the rig's data from
%                   files of this format, or ''
%     addsTo        for a reader that reads another kind's recorded signals
%                   together with files of this format, the reader of that
%                   recorded-signals format it extends (a stimulus layout
%                   that adds text files to a Spike2 file), else ''
%     precedence    for a rig that states no file roles: when its formats
%                   name several readers, the reader of the highest
%                   precedence reads the rig (the stimulus layout outranks the
%                   plain Spike2 reader)
%     probeMap      the epoch probe map class that reads a file of this
%                   format as the epoch's probe map, or ''
%     metadataReader  the ndi.daq.metadatareader class that reads a file of
%                   this format as the epoch's stimulus parameters, or ''
%     system        the ndi.daq.system class of a rig whose reader comes from
%                   this row, or ''
%     ndrReader     for an NDR-read format, the NDR reader string the reader
%                   is built with, else ''
%     navigator     the ndi.file.navigator class that finds the rig's
%                   epochs, '' for ndi.file.navigator.stems
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md:
%   Decided by Jess Haley, 2026-12-11 [reader lookup in NDI code]: "the
%   format-to-reader-class lookup lives in NDI-matlab code, not in a
%   did-schema registry (T22)."
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the
%   rig]: "NDI chooses the reader class in code from the format and the
%   reading software, and stores no class name as data."
%   Decided by Jess Haley, 2026-12-27 [rig file kinds state their role]: each
%   epoch file format assertion of a rig gets a second condition, an "epoch
%   file role" (EMPTY:0000600); "NDI chooses the reader and probe-map
%   classes from the roles; ... NDI's `rigFormats` precedence go[es]". It
%   revisits [rig file questions settled] (3) ("with no file roles ... the
%   format term is the only thing that tells NDI which file holds what").
%   ndi.daq.rigClasses reads the roles when a rig states them; the
%   precedence column is read only for a rig that states none (a rig written
%   before the roles, e.g. a migrated corpus until VH-Lab/DID-matlab#741
%   re-runs), and goes when every rig states its roles.
%   Decided by Jess Haley, 2026-12-28 [a file's role is what it holds]: a
%   kind's role names what its file holds, and a rig's probe map may be read
%   from several probe-map kinds by one probe-map reader; reference.txt is a
%   probe-map kind, so the reference list row names the VH-Lab probe map
%   class (ndi.setup.epoch.epochprobemap_daqsystem_vhlab reads reference.txt;
%   VH-Lab/DID-matlab PR #757, "What NDI must change" (1)).
%   Decided by Jess Haley, 2026-12-27 [formats are matched by node]: "NDI's
%   format-to-reader lookup ... matches a format by node only".
%
%   The rows are the file kinds of the v1 rigs in the B, Dab, 20211116 and
%   Soph corpora, each with the class v1 used for it (filenavigator
%   epochprobemap_class, daqreader, daqmetadatareader). Their terms are
%   decided in did_v2_go_forward_class_audit.md: [Intan RHD format term],
%   [Spike2 files are the openMINDS content type], [VH-Lab and NDI probe
%   list formats], [VH-Lab stimulus file formats], [rig clock alignment
%   shape] (1), [image formats are the EDAM rows; Dab MAT layout] (2). The
%   EMPTY nodes are those of empty-ontology PR #63, merged into
%   empty-ontology `V2` on 2026-12-11; "NewStim stimulus record MAT layout"
%   is EMPTY:0000585 there, the node DID-matlab's did2.convert.rigFileFormat
%   writes for it. Every row has a node.
%
%   The PRED corpus's rigs hold Intan RHD files and an NDI epoch probe map
%   file; a rig has no relation to the software that reads its files, and
%   NDI chooses the reading program in code from the format (Decided by Jess
%   Haley, 2026-12-11 [PRED rigs settled] (1), (2)), so PRED's rigs are read
%   by NDI's Intan reader; its stimulus rig's reader is chosen from its
%   stimulus marker signal by ndi.daq.rigClasses ([stimulus marker signal
%   terms]). The Dabrowska layout is read only through NDR's 'dabrowska'
%   reader, so its row names it.
%
%   See also ndi.daq.rigClasses.

row = @(name, node, reader, precedence, probeMap, metadataReader, system, ndrReader) struct( ...
    'name', name, 'node', node, 'reader', reader, 'addsTo', '', 'precedence', precedence, ...
    'probeMap', probeMap, 'metadataReader', metadataReader, 'system', system, ...
    'ndrReader', ndrReader);
vhProbeMap = 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab';
mfdaq = 'ndi.daq.system.mfdaq';
T = [ ...
    row('Intan RHD format', 'EMPTY:0000549', 'ndi.daq.reader.mfdaq.intan', 1, '', '', mfdaq, ''), ...
    row('application/vnd.spike2.sonpy.son', 'openminds:contentTypes/application_vnd.spike2.sonpy.son', ...
        'ndi.daq.reader.mfdaq.cedspike2', 1, '', '', mfdaq, ''), ...
    row('VH-Lab stimulus trigger times format', 'EMPTY:0000553', ...
        'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2', 2, vhProbeMap, '', mfdaq, ''), ...
    row('VH-Lab vertical blanking times format', 'EMPTY:0000554', '', 0, '', '', '', ''), ...
    row('NewStim stimulus record MAT layout', 'EMPTY:0000585', '', 0, '', 'ndi.daq.metadatareader.NewStimStims', '', ''), ...
    row('VH-Lab reference list format', 'EMPTY:0000550', '', 0, vhProbeMap, '', '', ''), ...
    row('VH-Lab channel grouping format', 'EMPTY:0000551', '', 0, vhProbeMap, '', '', ''), ...
    row('NDI epoch probe map format', 'EMPTY:0000552', '', 0, 'ndi.epoch.epochprobemap_daqsystem', '', '', ''), ...
    row('linear clock mapping text format', 'EMPTY:0000555', '', 0, '', '', '', ''), ...
    row('Dabrowska lab MAT layout', 'EMPTY:0000556', 'ndi.daq.reader.mfdaq.ndr', 1, '', '', mfdaq, 'dabrowska') ...
    ];
% the stimulus layout's reader reads the rig's Spike2 recorded signals with
% its trigger times files: ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2
% is a subclass of ndi.daq.reader.mfdaq.cedspike2. Proposed (not decided):
% [rig file kinds state their role] does not say how a reader that reads
% two kinds is chosen from the roles; this column says it without a
% precedence.
T(strcmp({T.name}, 'VH-Lab stimulus trigger times format')).addsTo = 'ndi.daq.reader.mfdaq.cedspike2';
% the navigator NDI reads a rig's epochs with: '' is ndi.file.navigator.stems
% (the rig's epoch files laid out in the session folder, [epochs are equal
% stems]); ndi.file.navigator.bodies reads them from the data bodies of the
% recording statements that name the rig's device (the Haley import's
% cameras and microscope). Proposed (not decided): [epochs are equal stems]
% left NDI's bodies navigator "not yet checked".
[T.navigator] = deal('');
bodies = 'ndi.file.navigator.bodies';
image = 'ndi.daq.system.image';
imageNdr = 'ndi.daq.reader.image.ndr';
% [image formats are the EDAM rows; Dab MAT layout] (1) (Jess Haley,
% 2026-12-11): MPEG-4 is EDAM:format_3997, TIFF EDAM:format_3591; NDR reads
% the Haley cameras' MPEG-4 files with 'video' and the microscope's TIFF
% stacks with 'tiffstack' (ndi.setup.conv.haley.sessionDocuments)
mp4 = row('MPEG-4', 'EDAM:format_3997', imageNdr, 1, '', '', image, 'video');
mp4.navigator = bodies;
tif = row('TIFF', 'EDAM:format_3591', imageNdr, 1, '', '', image, 'tiffstack');
tif.navigator = bodies;
T = [T, mp4, tif];
end
