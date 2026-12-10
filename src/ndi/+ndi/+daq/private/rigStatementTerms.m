function T = rigStatementTerms()
%RIGSTATEMENTTERMS Every term the rig-statement read path compares, in ONE table.
%
%   T = rigStatementTerms() is a struct with fields
%     variables  struct, one field per assertion the read path reads about a
%                rig's `device` entity; each a struct {node, name, placeholder}
%     relations  struct: readBy, the relation from the rig's device to the
%                software that reads its files {node, name, placeholder}
%     entityTypes struct: device, software {node, name, placeholder}
%     software   struct array {key, names}: the reading programs the reader
%                table (private/readerClassTable.m) is keyed by, matched by an
%                entity's `name` ignoring case (a software entity is a real
%                program with a name and a version, not a term)
%     formats    struct array {key, node, name, placeholder}: the file-format
%                terms (EDAM where EDAM has one, else EMPTY): recording,
%                stimulus-parameter and probe-map file formats
%     groupings  struct array {key, node, name, placeholder}: the values of
%                the `epoch file grouping` assertion
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-10 [DAQ setup is statements about the rig]: a rig's
%   acquisition setup is stated as assertions about the rig's `device`
%   entity (recording file pattern, recording file format, stimulus-parameter
%   file pattern and format, probe-map pattern) plus a relation to the
%   software that reads its files; NDI chooses the reader class in code from
%   the format and the reading software. Aligned with the mapping spec
%   (scratchpad daq_B_spec.md, Proposed, 2026-12-10; its OPEN-n items are
%   cited where a row depends on one). "The exact field-to-statement
%   mapping and the new terms are brought to the team before they are
%   built." Tracked in Waltham-Data-Science/did-schema#414.
%
%   *** THE TERMS ARE NOT APPROVED. *** Every row with placeholder = true
%   has a node of the form 'EMPTY:PLACEHOLDER-...', which no ontology
%   holds. When the team approves the terms, replace those nodes (and names)
%   HERE, and only here: every reader and test takes its terms from this
%   table (through ndi.daq.rigTerm). Rows with placeholder = false are terms
%   the did-schema term registry holds today (COB:0001300 device,
%   IAO:0000010 software, EDAM formats) or, for AVI, that EDAM holds
%   (format_3990, checked on OLS4 2026-12-10, private/readerFormats.m).
%
%   Comparison is by node first, then by name ignoring case
%   (ndi.daq.rigTerm 'matches'), so a document written with an approved
%   node is found once the node here is swapped.
%
%   See also ndi.daq.rigTerm, ndi.daq.readerClassFor, ndi.daq.rigSetup.

P = true;    % placeholder: not approved, not minted
R = false;   % a term that exists today

T = struct();

% ---- the assertions about the rig's device (statement.variable) ----------
% (the spec's section 2: one device, its assertions, one relation)
T.variables = struct( ...
    'recordingFilePattern', term('EMPTY:PLACEHOLDER-recording-file-pattern', 'recording file pattern', P), ...
    'epochFileGrouping',    term('EMPTY:PLACEHOLDER-epoch-file-grouping', 'epoch file grouping', P), ...
    'probeMapFilePattern',  term('EMPTY:PLACEHOLDER-probe-map-file-pattern', 'probe map file pattern', P), ...
    'probeMapFileFormat',   term('EMPTY:PLACEHOLDER-probe-map-file-format', 'probe map file format', P), ...
    'recordingFileFormat',  term('EMPTY:PLACEHOLDER-recording-file-format', 'recording file format', P), ...
    'stimulusFileFormat',   term('EMPTY:PLACEHOLDER-stimulus-parameter-file-format', 'stimulus parameter file format', P), ...
    'stimulusFilePattern',  term('EMPTY:PLACEHOLDER-stimulus-parameter-file-pattern', 'stimulus parameter file pattern', P), ...
    'fileNamePattern',      term('EMPTY:PLACEHOLDER-file-name-pattern', 'file name pattern', P));
% stimulusFilePattern: a separate text assertion (the decision's wording);
% fileNamePattern: the `conditions` entry on the stimulus-parameter-file-format
% assertion (the spec's recommendation, OPEN-4). Both are read.

% ---- the relation device -> software that reads its files (OPEN-5) -------
T.relations = struct( ...
    'readBy', term('EMPTY:PLACEHOLDER-read-by', 'data read by', P));

% ---- entity types (registered) -------------------------------------------
T.entityTypes = struct( ...
    'device',   term('COB:0001300', 'device', R), ...
    'software', term('IAO:0000010', 'software', R));

% ---- reading programs (entity names, not terms) --------------------------
T.software = struct( ...
    'key',   {'NDR', 'NDI'}, ...
    'names', {{'NDR-matlab', 'NDR'}, {'NDI-matlab', 'NDI'}});

% ---- file formats ---------------------------------------------------------
% key, node, name, placeholder. Keys are what private/readerClassTable.m
% names; a key never changes when its term is swapped. Labels follow the
% EMPTY drafts NEW-1..13 of the format-terms proposal (2026-12-10) where one
% exists; Blackrock, the stimulus formats and the VH-Lab Spike2 stimulus
% record are not drafted (spec OPEN-2).
F = {
    'intanRHD',        'EMPTY:PLACEHOLDER-format-intan-rhd',        'Intan RHD format',                     P
    'cedSMR',          'EMPTY:PLACEHOLDER-format-ced-spike2',       'CED Spike2 data format',               P
    'spikegadgetsREC', 'EMPTY:PLACEHOLDER-format-spikegadgets-rec', 'SpikeGadgets REC format',              P
    'blackrockNSx',    'EMPTY:PLACEHOLDER-format-blackrock-nsx',    'Blackrock NSx format',                 P
    'tdtSEV',          'EMPTY:PLACEHOLDER-format-tdt-sev',          'TDT SEV format',                       P
    'axonABF',         'EMPTY:PLACEHOLDER-format-axon-abf',         'Axon Binary Format',                   P
    'whitematter',     'EMPTY:PLACEHOLDER-format-white-matter',     'White Matter headstage binary format', P
    'bjg',             'EMPTY:PLACEHOLDER-format-gluckman-bin',     'Gluckman lab binary format',           P
    'dabrowskaMAT',    'EMPTY:PLACEHOLDER-format-dabrowska-mat',    'Dabrowska lab MAT layout',             P
    'spikeGLX',        'EMPTY:PLACEHOLDER-format-spikeglx',         'SpikeGLX binary format',               P
    'vld',             'EMPTY:PLACEHOLDER-format-vhlab-vld',        'VH-Lab LabVIEW VLD format',            P
    'vhlabVisSpike2',  'EMPTY:PLACEHOLDER-format-vhlab-visstim-spike2', 'VH-Lab visual stimulus Spike2 record', P
    'tiff',            'EDAM:format_3591',                          'TIFF',                                 R
    'nansenStack',     'EMPTY:PLACEHOLDER-format-nansen-image-stack', 'NANSEN image stack',                 P
    'prairieView',     'EMPTY:PLACEHOLDER-format-prairieview-tiff-series', 'Prairie View TIFF series format', P
    'mpeg4',           'EDAM:format_3997',                          'MPEG-4',                               R
    'avi',             'EDAM:format_3990',                          'AVI',                                  R
    'quicktimeMOV',    'EMPTY:PLACEHOLDER-format-quicktime',        'QuickTime File Format',                P
    'tsv',             'EDAM:format_3475',                          'TSV',                                  R
    'newStimStims',    'EMPTY:PLACEHOLDER-format-newstim-stims',    'NewStim stims.mat format',             P
    'nielsenStims',    'EMPTY:PLACEHOLDER-format-nielsen-stims',    'Nielsen lab stimulus file format',     P
    'rayoStims',       'EMPTY:PLACEHOLDER-format-rayo-stims',       'Rayo lab stimulus file format',        P
    'vhAudreyBPod',    'EMPTY:PLACEHOLDER-format-vhlab-bpod',       'VH-Lab BPod stimulus file format',     P
    'angelucciStims',  'EMPTY:PLACEHOLDER-format-angelucci-stims',  'Angelucci lab stimulus file format',   P
    'briggsStims',     'EMPTY:PLACEHOLDER-format-briggs-stims',     'Briggs lab stimulus file format',      P
    'ndiProbeMap',     'EMPTY:PLACEHOLDER-format-ndi-epoch-probe-map', 'NDI epoch probe map text format',   P
    'vhlabProbeMap',   'EMPTY:PLACEHOLDER-format-vhlab-channel-grouping', 'VH-Lab channel grouping file format', P
    };
T.formats = struct('key', F(:,1)', 'node', F(:,2)', 'name', F(:,3)', 'placeholder', F(:,4)');

% ---- epoch file grouping values (spec OPEN-1) -----------------------------
G = {
    'folderMatch',          'EMPTY:PLACEHOLDER-grouping-folder-match',       'files matched in the session folder',  P
    'epochPerSubfolder',    'EMPTY:PLACEHOLDER-grouping-epoch-per-subfolder', 'one epoch per subfolder',             P
    'rhdSeries',            'EMPTY:PLACEHOLDER-grouping-rhd-series',          'Intan RHD file series',               P
    'rhdSeriesPerSubfolder','EMPTY:PLACEHOLDER-grouping-rhd-series-subfolder','Intan RHD file series per subfolder', P
    };
T.groupings = struct('key', G(:,1)', 'node', G(:,2)', 'name', G(:,3)', 'placeholder', G(:,4)');
end

function t = term(node, name, placeholder)
t = struct('node', node, 'name', name, 'placeholder', placeholder);
end
