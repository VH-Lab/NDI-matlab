function [report, rows, out] = v2Import(S, probe, epochs, units, options)
%V2IMPORT Write one probe's curated Kilosort output into a v2 session through the v2 writer.
%
%   [REPORT, ROWS, OUT] = ndi.fun.probe.import.kilosort.v2Import(S, PROBE, EPOCHS, UNITS, ...)
%   is the v2 path of ndi.fun.probe.import.kilosort.probe, taken when the
%   session S writes v2 (ndi.session/writesV2). The importer reads the
%   curated output, maps the spikes into the probe's epochs and computes the
%   mean waveforms exactly as for v1; this writes the result: each epoch's
%   spike train as a .vhsb file (as ndi.element.timeseries/addMultiple
%   writes it), the rows (ndi.fun.probe.import.kilosort.v2Rows) and one
%   ndi.v2.batch call (ndi.fun.probe.import.kilosort.v2Write). No v1
%   document is written into a v2 session ([v2 makers write v2 directly],
%   [V2 branch writes V2 only]). Builds VH-Lab/NDI-matlab#1265.
%
%   EPOCHS: struct array, one per probe epoch in epochtable order:
%   epoch_id, t0_t1 (on dev_local_time).
%   UNITS: struct array: cluster_id, name, reference, label,
%   quality_number, mean_waveform, waveform_times, spike_times (a cell, one
%   column vector of dev_local_time spike times per epoch).
%
%   Options:
%     'RunFile'           the curated spike_clusters.npy (required)
%     'KilosortDirectory' the output directory as v1 recorded it
%     'KilosortVersion'   Kilosort's version (as the importer's
%                         'kilosort_version')
%     'PhyVersion'        Phy's version ('' when not known)
%     'Preview'           true: plan only, write nothing (the importer's
%                         dryRun)
%     'TempFolder'        where the .vhsb files are written (default
%                         ndi.common.PathConstants.TempFolder)
%
%   The pipeline is Kilosort, then Phy, then this importer
%   ('ndi.fun.probe.import.kilosort.probe' at ndi.version()), the three
%   programs the v1 importer named in its `app` block ("Kilosort<ver> to phy
%   to ndi.fun.probe.import.kilosort").
%
%   REPORT is ndi.v2.batch's report (with `run_id`), ROWS the rows written
%   and OUT v2Rows' counts.
%
%   See also ndi.fun.probe.import.kilosort.probe,
%   ndi.fun.probe.import.kilosort.v2Rows, ndi.fun.probe.import.kilosort.v2Read.

arguments
    S
    probe
    epochs struct
    units struct
    options.RunFile (1,:) char
    options.KilosortDirectory (1,:) char = ''
    options.KilosortVersion (1,:) char = '2.5'
    options.PhyVersion (1,:) char = ''
    options.Preview (1,1) logical = false
    options.TempFolder (1,:) char = ''
end

if ~isfield(options, 'RunFile') || ~isfile(options.RunFile)
    error('ndi:fun:probe:import:kilosort:v2Import:noRunFile', ...
        'The curated spike_clusters.npy is needed: it is the sorting run''s data body.');
end
folder = options.TempFolder;
if isempty(folder)
    folder = ndi.common.PathConstants.TempFolder;
end
probeId = char(probe.id());

imp = struct();
imp.session = sessionLocalId(S);
imp.probe_id = probeId;
imp.epochs = struct('local_identifier', {epochs.epoch_id}, 't0_t1', {epochs.t0_t1});
imp.recording_ids = recordingObservations(S, probeId);
imp.run_file = options.RunFile;
imp.kilosort_directory = options.KilosortDirectory;
imp.programs = struct('name', {'Kilosort', 'Phy', 'ndi.fun.probe.import.kilosort.probe'}, ...
    'version', {options.KilosortVersion, options.PhyVersion, char(ndi.version())});
imp.pipeline_name = 'Kilosort to Phy to the NDI Kilosort importer';
U = struct('cluster_id', {}, 'name', {}, 'reference', {}, 'label', {}, ...
    'quality_number', {}, 'mean_waveform', {}, 'waveform_times', {}, 'train_files', {});
for u = 1:numel(units)
    files = cell(1, numel(epochs));
    for e = 1:numel(epochs)
        t = vlt.data.colvec(double(units(u).spike_times{e}));
        files{e} = fullfile(folder, sprintf('kilosort_%s_%d_%d_%s.vhsb', probeId, ...
            units(u).cluster_id, e, did.ido.unique_id()));
        vlt.file.custom_file_formats.vhsb_write(files{e}, t, ones(size(t)), 'use_filelock', 0);
    end
    U(end+1) = struct('cluster_id', units(u).cluster_id, 'name', units(u).name, ... %#ok<AGROW>
        'reference', units(u).reference, 'label', char(units(u).label), ...
        'quality_number', units(u).quality_number, 'mean_waveform', {units(u).mean_waveform}, ...
        'waveform_times', {units(u).waveform_times}, 'train_files', {files});
end
imp.units = U;
cleanup = onCleanup(@() deleteFiles([U.train_files]));
[rows, out] = ndi.fun.probe.import.kilosort.v2Rows(imp);
report = ndi.fun.probe.import.kilosort.v2Write(S, rows, out, 'Preview', options.Preview, ...
    'Inputs', {options.RunFile});
end

% ---------------------------------------------------------------------

function lid = sessionLocalId(S)
% the session entity's local_identifier: the units and the epochs are keyed
% by it (ndi.v2.sessionRecord: the session entity whose id is the session's)
lid = '';
rec = ndi.v2.sessionRecord(S, char(S.id()));
if ~isempty(rec)
    lid = char(ndi.v2.blockOf(rec{1}.document_properties, 'entity', 'local_identifier', ''));
end
if isempty(strtrim(lid))
    error('ndi:fun:probe:import:kilosort:v2Import:noSessionRecord', ...
        ['Session %s has no session entity with a local_identifier, which the v2 writer keys ' ...
         'the units and the epochs by.'], char(S.id()));
end
end

function ids = recordingObservations(S, probeId)
% [sorter input] (Jess Haley, 2026-10-21): the probe's per-epoch recording
% observations, its instrument. A sorted unit's spike train has the probe
% as instrument too, and is not one: an observation about a cell or a Group
% is left out. Builder's choice: sorted by id, so a re-run gives the same
% inputs in the same order ([calculation inputs are ordered]).
ids = {};
obs = S.database_search(ndi.query('', 'isa', 'observation', '') & ...
    ndi.query('', 'depends_on', 'instrument_id', probeId));
for k = 1:numel(obs)
    p = obs{k}.document_properties;
    e = ndi.v2.edgeIds(p, 'entity_id');
    if ~isempty(e) && isSortedUnit(S, e{1})
        continue;
    end
    ids{end+1} = char(ndi.document.idOf(p)); %#ok<AGROW>
end
ids = sort(ids);
end

function tf = isSortedUnit(S, id)
tf = false;
d = S.database_search(ndi.v2.idQuery('exact_string', id, ''));
if isempty(d)
    return;
end
t = ndi.v2.blockOf(d{1}.document_properties, 'entity', 'entity_type', []);
if ~isstruct(t)
    t = ndi.v2.blockOf(d{1}.document_properties, 'entity', 'type', []);
end
tf = isstruct(t) && isfield(t, 'node') && any(strcmp(char(t.node), {'CL:0000000', 'NCIT:C43359'}));
end

function deleteFiles(files)
for k = 1:numel(files)
    if isfile(files{k})
        delete(files{k});
    end
end
end
