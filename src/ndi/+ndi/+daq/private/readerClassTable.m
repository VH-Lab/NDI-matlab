function [T, N, P] = readerClassTable()
%READERCLASSTABLE Which NDI class reads a file format, by the program that reads it.
%
%   T = readerClassTable() is a struct array, one row per (format, reading
%   program, role):
%     format     a format key of private/rigStatementTerms.m (the term itself
%                lives there, so swapping a placeholder term is one edit)
%     software   a software key of private/rigStatementTerms.m ('NDR', 'NDI')
%     role       'recording' (an ndi.daq.reader) or 'stimulus' (an
%                ndi.daq.metadatareader)
%     class      the NDI class to construct
%     args       cell: the constructor arguments (an NDR reader string)
%     system     the ndi.daq.system subclass a recording reader belongs in
%                ('ndi.daq.system.mfdaq' or 'ndi.daq.system.image'; '' for a
%                stimulus reader)
%
%   Seeded from NDR-matlab resource/ndr_reader_types.json (main fa61378b,
%   read 2026-12-10): each NDR reader type is a row with software NDR and
%   class ndi.daq.reader.mfdaq.ndr, or ndi.daq.reader.image.ndr for NDR's
%   frame readers (tiffstack, imagestack, prairieview, video). NDI's own
%   readers (ndi.daq.reader.mfdaq.intan, .cedspike2, .spikegadgets,
%   .blackrock) are rows with software NDI. A format that both programs read
%   (Intan RHD, CED SMR, SpikeGadgets REC) has a row for each, and the
%   reading software chooses (ndi.daq.readerClassFor).
%
%   N is a struct array {grouping, class}: the ndi.file.navigator class for
%   each `epoch file grouping` value (spec OPEN-1); a rig with no grouping
%   assertion gets ndi.file.navigator.
%   P is a struct array {format, class}: the epoch probe map class for each
%   `probe map file format` value (spec OPEN-3); a rig with none gets
%   ndi.epoch.epochprobemap_daqsystem.
%
%   The lab reader ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2 reads
%   CED Spike2 files but is not cedspike2 (13 rigs in corpus B): it is keyed
%   by its own lab-layout format, as the spec recommends (OPEN-2).
%   NOT IN THE TABLE: NDR's `neo` (a library reading many formats, not one
%   format), and the other lab readers in ndi.setup.daq.reader.mfdaq.stimulus
%   (nielsenvisintan, angelucci_visstim, rayolab_intanseries,
%   nielsenvisneuropixelsglx, VHAudreyBPod): each needs a format term first
%   (OPEN-2).
%
%   WHERE THE TABLE LIVES is spec OPEN-11 (recommended there: a did-schema
%   registry crosswalk that NDI and DID-matlab both read). Until that is
%   decided it is here, in code.
%
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the
%   rig] (did-schema docs/plans/did_v2_go_forward_class_audit.md): "NDI
%   chooses the reader class in code from the format and the reading
%   software, and stores no class name as data."
%
%   See also ndi.daq.readerClassFor, private/rigStatementTerms.m.

M = 'ndi.daq.system.mfdaq';
I = 'ndi.daq.system.image';
r = 'recording';
s = 'stimulus';
ndrM = 'ndi.daq.reader.mfdaq.ndr';
ndrI = 'ndi.daq.reader.image.ndr';

C = {
  % format           software role class                                    args                 system
    'intanRHD',        'NDR', r, ndrM,                                       {'RHD'},             M
    'intanRHD',        'NDI', r, 'ndi.daq.reader.mfdaq.intan',               {},                  M
    'cedSMR',          'NDR', r, ndrM,                                       {'smr'},             M
    'cedSMR',          'NDI', r, 'ndi.daq.reader.mfdaq.cedspike2',           {},                  M
    'spikegadgetsREC', 'NDR', r, ndrM,                                       {'SpikeGadgets'},    M
    'spikegadgetsREC', 'NDI', r, 'ndi.daq.reader.mfdaq.spikegadgets',        {},                  M
    'blackrockNSx',    'NDI', r, 'ndi.daq.reader.mfdaq.blackrock',           {},                  M
    'vhlabVisSpike2',  'NDI', r, 'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2', {},        M
    'tdtSEV',          'NDR', r, ndrM,                                       {'sev'},             M
    'axonABF',         'NDR', r, ndrM,                                       {'abf'},             M
    'whitematter',     'NDR', r, ndrM,                                       {'whitematter'},     M
    'bjg',             'NDR', r, ndrM,                                       {'bjg'},             M
    'dabrowskaMAT',    'NDR', r, ndrM,                                       {'dabrowska'},       M
    'spikeGLX',        'NDR', r, ndrM,                                       {'neuropixelsGLX'},  M
    'vld',             'NDR', r, ndrM,                                       {'vld'},             M
    'tiff',            'NDR', r, ndrI,                                       {'tiffstack'},       I
    'nansenStack',     'NDR', r, ndrI,                                       {'imagestack'},      I
    'prairieView',     'NDR', r, ndrI,                                       {'prairieview'},     I
    'mpeg4',           'NDR', r, ndrI,                                       {'video'},           I
    'avi',             'NDR', r, ndrI,                                       {'video'},           I
    'quicktimeMOV',    'NDR', r, ndrI,                                       {'video'},           I
    'tsv',             'NDI', s, 'ndi.daq.metadatareader',                   {},                  ''
    'newStimStims',    'NDI', s, 'ndi.daq.metadatareader.NewStimStims',      {},                  ''
    'nielsenStims',    'NDI', s, 'ndi.daq.metadatareader.NielsenLabStims',   {},                  ''
    'rayoStims',       'NDI', s, 'ndi.daq.metadatareader.RayoLabStims',      {},                  ''
    'vhAudreyBPod',    'NDI', s, 'ndi.daq.metadatareader.VHAudreyBPod',      {},                  ''
    'angelucciStims',  'NDI', s, 'ndi.setup.daq.metadatareader.AngelucciStims', {},               ''
    'briggsStims',     'NDI', s, 'ndi.setup.daq.metadatareader.BriggsStims', {},                  ''
    };
T = struct('format', C(:,1)', 'software', C(:,2)', 'role', C(:,3)', ...
    'class', C(:,4)', 'args', C(:,5)', 'system', C(:,6)');

N = struct('grouping', {'folderMatch', 'epochPerSubfolder', 'rhdSeries', 'rhdSeriesPerSubfolder'}, ...
    'class', {'ndi.file.navigator', 'ndi.file.navigator.epochdir', ...
              'ndi.file.navigator.rhd_series', 'ndi.file.navigator.rhd_series_epochdir'});
P = struct('format', {'ndiProbeMap', 'vhlabProbeMap'}, ...
    'class', {'ndi.epoch.epochprobemap_daqsystem', 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab'});
end
