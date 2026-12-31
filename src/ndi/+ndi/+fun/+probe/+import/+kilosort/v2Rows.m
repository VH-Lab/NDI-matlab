function [rows, out] = v2Rows(imp)
%V2ROWS A Kilosort import as rows of the v2 writer: the pipeline, the sorting run, the units.
%
%   [ROWS, OUT] = ndi.fun.probe.import.kilosort.v2Rows(IMP) turns one
%   probe's curated Kilosort/Phy output, already read by
%   ndi.fun.probe.import.kilosort.probe, into the rows of one ndi.v2.batch
%   call. Nothing is read from disk or written here: it is a row builder
%   ([the makers are row builders], Jess Haley, 2026-12-31: the v2 makers
%   build rows that the v2 writer, ndi.v2.writer, writes), written like the
%   Haley import's row builders (ndi.setup.conv.haley.epochRows,
%   writerRows). Builds VH-Lab/NDI-matlab#1265.
%
%   THE PIPELINE (did-schema did_v2_go_forward_class_audit.md:
%   [pipeline is a software entity], Jess Haley, 2026-11-06; [pipeline order
%   counts from 0] and [pipeline steps use member of], 2026-11-12; [Kilosort
%   importer waits for the makers], 2026-11-18). Each program (Kilosort,
%   Phy, the NDI importer) is a `software` entity with its name, and its
%   version as a `version number` (IAO:0000129) text assertion, as
%   DID-matlab's migration writes a v1 `app` block's program (jSoftware).
%   The pipeline is one more `software` entity, and each program is
%   `member of` (RO:0002350) it with `order` 0, 1, 2 in the order the
%   programs ran (Kilosort 0, Phy 1, the NDI importer 2), the shape
%   did2.build.pipelineMembership builds. Every statement below has ONE
%   `software_id`, the pipeline ("Statements keep their single
%   `software_id` and point at the pipeline").
%     Builder's choice: a program's local_identifier is '<name>@<version>'
%     (its name alone with no version), as jSoftware mints it; the
%     pipeline's is its programs' local_identifiers joined by ' > ', so a
%     pipeline with another version of a program is another pipeline. All
%     four are dataset-level entities (software is a session-less kind), so
%     a pipeline is written once and shared by every probe and session it
%     sorted.
%
%   THE SORTING RUN, as DID-matlab's migration writes a v1
%   `kilosort_clusters` (migrators_j.kilosort_clusters, jSorterOutput): a
%   `calculation` with value kind `label`, variable OBI:0000648 "clustered
%   data set", method wikidata:Q2003571 "Spike sorting", about the probe
%   (its entity_id), its value in a data body. Its inputs are the probe's
%   per-epoch recording observations when there are any ([sorter input],
%   Jess Haley, 2026-10-21), so the writer gives it their "during the
%   epochs" time ([a calculation's time is its data's extent]); with none,
%   the row gives that time itself: framed by the probe's epochs, "happens
%   during" (RO:0002092), no reading.
%     Builder's choice: the body is the curated `spike_clusters.npy`,
%     recorded where it is (@location, never copied), with its MD5
%     (@hash_algorithm MD5: the writer computes it), which is the checksum
%     the v1 importer kept in curated_output_MD5_checksum; its format is
%     EDAM:format_2333 "Binary format". The migration records the whole
%     output directory (EMPTY:0000315 "directory of files"); the writer
%     attaches files, not folders, so the one file whose checksum tells a
%     changed curation is the one recorded. The body's notes name the
%     output directory.
%
%   THE UNITS, as DID-matlab's migration writes a v1 sorted-unit `element`
%   (type spikes, migrators_j.element) and its `neuron_extracellular`
%   (migrators_j.neuron_extracellular):
%     entity        a `cell` for a unit curated 'good' (or 'single'), else a
%                   `Group` ('mua', 'multi', or any other label: [an
%                   unlabelled unit is a group]); local_identifier
%                   '<name> | <reference>' (ndi.vintage.elementLocalIdentifier,
%                   [element local identifier is name and reference]), name
%                   the neuron's name, keyed by the session. A cell's
%                   `session` column writes its `participates in` the
%                   session; a Group writes none of its own (writer spec
%                   section 5.3), so it gets a `participates in` row.
%     derived from  the unit `wasDerivedFrom` (prov:wasDerivedFrom) the probe
%     calculations about the unit, each with input_id the sorting run:
%                   cluster index (label, AFO:AFR_0003339 "cluster
%                   identifier", the index as an integer string), quality
%                   label (label, EMPTY:0000446 "unit isolation quality",
%                   the curation label as given), quality number (score,
%                   EMPTY:0000446) and, when there is one, the mean
%                   waveform (voltage, EMPTY:0000447 "spike waveform",
%                   method NCIT:C53319 "Arithmetic Mean").
%                   Builder's choice: the waveform is an `@data` array
%                   (ndi.v2.writer.sampledData: a sampled_body), samples x
%                   channels, dimensions om:Time "time" and NCIT:C44170
%                   "Channel", the sample times an origin + spacing
%                   covariate in seconds when regular, else their values.
%                   The migration writes it inline; a writer row's value
%                   cell holds one series, not a two-dimensional array.
%                   Its unit is not stated, as the migration leaves it
%                   (the v1 document states none).
%     spike trains  one `observation` per probe epoch, value kind `time`,
%                   variable GO:0001508 "action potential" ([spike train
%                   variable]), about the unit, instrument the probe, its
%                   time inline: framed by the epoch (frame + frame_session),
%                   "happens during", start and end the epoch's
%                   dev_local_time t0 and t1, which ndi.v2.timeClock reads
%                   as dev_local_time. Its body is the epoch's .vhsb file
%                   (@file, copied into the database), @file_name
%                   'epoch_binary_data.vhsb', format EDAM:format_2333, the
%                   shape ndi.element.timeseries/readtimeseries reads
%                   (ndi.vintage.epochSeriesOf). An epoch with no spikes
%                   still has its train, as v1's importer adds one.
%
%   The sorting run's id is not known until the writer gives it, so each
%   unit calculation's `input_id` holds '@run:<label of the run row>' until
%   ndi.fun.probe.import.kilosort.v2Write previews the rows and puts the id
%   in, as ndi.setup.conv.haley.nameTimes does for times.
%
%   IMP, a struct:
%     session          the session entity's local_identifier
%     probe_id         the probe entity's id
%     epochs           struct array, one per probe epoch in epochtable order:
%                      local_identifier (the epoch id), t0_t1 ([t0 t1] on
%                      dev_local_time)
%     recording_ids    cellstr: the probe's per-epoch recording observations
%                      ({} when there are none)
%     run_file         the curated spike_clusters.npy
%     kilosort_directory  the output directory, as v1 recorded it
%     programs         struct array name, version: the programs in the
%                      order they ran (at least one)
%     pipeline_name    the pipeline entity's name
%     units            struct array: cluster_id, name, reference, label,
%                      quality_number, mean_waveform (samples x channels,
%                      [] for none), waveform_times (seconds, one per
%                      sample), train_files (cellstr, one .vhsb per epoch)
%
%   ROWS: entities, relations, statements, each a cell array of
%   ndi.v2.batch items (`rows`, a sheet; `spec`; `sheets` when there are
%   list sheets). OUT: counts (programs, pipelines, units, cells, groups,
%   unit_calculations, spike_trains, runs) and run_label, the sorting run
%   row's label.
%
%   See also ndi.fun.probe.import.kilosort.probe,
%   ndi.fun.probe.import.kilosort.v2Write, did2.build.pipelineMembership.

arguments
    imp (1,1) struct
end
mustHave(imp, {'session', 'probe_id', 'epochs', 'recording_ids', 'run_file', ...
    'kilosort_directory', 'programs', 'pipeline_name', 'units'});
if isempty(imp.programs)
    error('ndi:fun:probe:import:kilosort:v2Rows:noPrograms', ...
        'A pipeline lists the programs that ran, at least one.');
end
if isempty(imp.epochs)
    error('ndi:fun:probe:import:kilosort:v2Rows:noEpochs', ...
        'The probe has no epochs: a sorting run is framed by the epochs it sorted.');
end
ses = char(imp.session);
if isempty(strtrim(ses))
    error('ndi:fun:probe:import:kilosort:v2Rows:noSession', ...
        'The session entity has no local_identifier: the units are keyed by it.');
end

out = struct('counts', struct('programs', 0, 'pipelines', 0, 'runs', 0, 'units', 0, ...
    'cells', 0, 'groups', 0, 'unit_calculations', 0, 'spike_trains', 0), 'run_label', '');
rows = struct('entities', {{}}, 'relations', {{}}, 'statements', {{}});

% ---- the pipeline -------------------------------------------------------
sw = newPart(ndi.v2.writer.kindSpec('entity', 'software'), {'@row', 'local_identifier', 'name'});
ver = newPart(statementSpec('assertion', 'text', term('IAO:0000129', 'version number')), ...
    {'@row', 'entity', 'text.text'});
mem = newPart(relationSpec('member_of'), {'@row', 'child', 'parent', 'order'});
programIds = cell(1, numel(imp.programs));
for k = 1:numel(imp.programs)
    name = char(imp.programs(k).name);
    v = char(imp.programs(k).version);
    programIds{k} = name;
    if ~isempty(v)
        programIds{k} = [name '@' v];
    end
    sw = addRow(sw, {sprintf('program %d', k - 1), programIds{k}, name});
    if ~isempty(v)
        ver = addRow(ver, {sprintf('version of %s', programIds{k}), programIds{k}, v});
    end
end
if numel(unique(programIds)) ~= numel(programIds)
    error('ndi:fun:probe:import:kilosort:v2Rows:repeatedProgram', ...
        'A program appears more than once in the pipeline (%s).', strjoin(programIds, ', '));
end
pipelineId = strjoin(programIds, ' > ');
sw = addRow(sw, {'pipeline', pipelineId, char(imp.pipeline_name)});
for k = 1:numel(programIds)
    % [pipeline order counts from 0]: Kilosort 0, Phy 1, the NDI importer 2
    mem = addRow(mem, {sprintf('step %d', k - 1), programIds{k}, pipelineId, k - 1});
end
out.counts.programs = numel(programIds);
out.counts.pipelines = 1;
rows.entities{end+1} = finish(sw);
rows.relations{end+1} = finish(mem);
if ~isempty(ver.rows.cells)
    rows.statements{end+1} = finish(ver);
end

% ---- the sorting run ----------------------------------------------------
runLabel = sprintf('sorting run of %s', char(imp.probe_id));
out.run_label = runLabel;
runCols = {'@row', 'entity_id', 'software', 'method.term.node', 'method.term.name', ...
    '@location', '@format', '@hash_algorithm', '@notes'};
recs = reshape(cellstr(imp.recording_ids), 1, []);
recs = recs(~cellfun(@isempty, recs));
if ~isempty(recs)
    runCols{end+1} = 'input_id';
else
    runCols = [runCols, {'frame', 'frame_session', 'time_reference.origin_relation.node', ...
        'time_reference.origin_relation.name'}];
end
run = newPart(statementSpec('calculation', 'label', term('OBI:0000648', 'clustered data set')), runCols);
vals = {runLabel, char(imp.probe_id), pipelineId, 'wikidata:Q2003571', 'Spike sorting', ...
    char(imp.run_file), 'EDAM:format_2333', 'MD5', ...
    sprintf('kilosort sorter output directory %s: its curated spike_clusters.npy', ...
    char(imp.kilosort_directory))};
if ~isempty(recs)
    % [sorter input]: the probe's per-epoch recording observations, in the
    % order given ([calculation inputs are ordered])
    vals{end+1} = recs{1};
    run = addRow(run, vals);
    more = newSheet('input_id', {'@row', '@index', 'input_id'});
    for k = 2:numel(recs)
        more = addSheetRow(more, {runLabel, k, recs{k}});
    end
else
    % no recordings to take the time from: "during" the probe's epochs
    vals = [vals, {char(imp.epochs(1).local_identifier), ses, 'RO:0002092', 'happens during'}];
    run = addRow(run, vals);
    more = newSheet('frame_id', {'@row', '@index', 'frame', 'frame_session'});
    for k = 2:numel(imp.epochs)
        more = addSheetRow(more, {runLabel, k, char(imp.epochs(k).local_identifier), ses});
    end
end
if ~isempty(more.cells)
    run.sheets = more;
end
rows.statements{end+1} = finish(run);
out.counts.runs = 1;

% ---- the units ----------------------------------------------------------
cellPart = newPart(ndi.v2.writer.kindSpec('entity', 'cell'), {'@row', 'local_identifier', 'name', 'session'});
groupPart = newPart(ndi.v2.writer.kindSpec('entity', 'Group'), {'@row', 'local_identifier', 'name', 'session'});
pin = newPart(relationSpec('participates_in'), ...
    {'@row', 'child', 'child_session', 'parent'});
derived = newPart(relationSpec('derived_from'), ...
    {'@row', 'child', 'child_session', 'parent_id'});
calcCols = {'@row', 'entity', 'entity_session', 'software', 'input_id'};
idx = newPart(statementSpec('calculation', 'label', term('AFO:AFR_0003339', 'cluster identifier')), ...
    [calcCols, {'label.label'}]);
qlab = newPart(statementSpec('calculation', 'label', term('EMPTY:0000446', 'unit isolation quality')), ...
    [calcCols, {'label.label'}]);
qnum = newPart(statementSpec('calculation', 'score', term('EMPTY:0000446', 'unit isolation quality')), ...
    [calcCols, {'score.score'}]);
wave = newPart(ndi.v2.writer.kindSpec('statement', 'calculation', 'voltage', ...
    'Variable', term('EMPTY:0000447', 'spike waveform'), 'Data', true), ...
    [calcCols, {'method.term.node', 'method.term.name', '@data'}]);
train = newPart(statementSpec('observation', 'time', term('GO:0001508', 'action potential')), ...
    {'@row', 'entity', 'entity_session', 'instrument_id', 'software', 'frame', 'frame_session', ...
    'time_reference.origin_relation.node', 'time_reference.origin_relation.name', ...
    'time_reference.value.start.seconds', 'time_reference.value.end.seconds', ...
    '@file', '@file_name', '@format'});
runRef = ['@run:' runLabel];
for u = 1:numel(imp.units)
    U = imp.units(u);
    [lid, ok] = ndi.vintage.elementLocalIdentifier(char(U.name), U.reference);
    if ~ok
        error('ndi:fun:probe:import:kilosort:v2Rows:badName', ...
            'The unit name %s with reference %s does not read back as one name and reference.', ...
            char(U.name), num2str(U.reference));
    end
    tag = sprintf('cluster %d', U.cluster_id);
    if isCellLabel(U.label)
        cellPart = addRow(cellPart, {tag, lid, char(U.name), ses});
        out.counts.cells = out.counts.cells + 1;
    else
        groupPart = addRow(groupPart, {tag, lid, char(U.name), ses});
        % a group writes no participation of its own (writer spec 5.3)
        pin = addRow(pin, {[tag ' participates in its session'], lid, ses, ses});
        out.counts.groups = out.counts.groups + 1;
    end
    derived = addRow(derived, {[tag ' derived from the probe'], lid, ses, char(imp.probe_id)});
    common = {lid, ses, pipelineId, runRef};
    idx = addRow(idx, [{[tag ': cluster identifier']}, common, {sprintf('%d', round(double(U.cluster_id)))}]);
    qlab = addRow(qlab, [{[tag ': quality label']}, common, {char(U.label)}]);
    qnum = addRow(qnum, [{[tag ': quality number']}, common, {double(U.quality_number)}]);
    out.counts.unit_calculations = out.counts.unit_calculations + 3;
    if ~isempty(U.mean_waveform)
        wave = addRow(wave, [{[tag ': mean waveform']}, common, ...
            {'NCIT:C53319', 'Arithmetic Mean', waveformData(U.mean_waveform, U.waveform_times)}]);
        out.counts.unit_calculations = out.counts.unit_calculations + 1;
    end
    files = cellstr(U.train_files);
    if numel(files) ~= numel(imp.epochs)
        error('ndi:fun:probe:import:kilosort:v2Rows:trainCount', ...
            'Unit %s has %d spike-train files for %d epochs.', lid, numel(files), numel(imp.epochs));
    end
    for e = 1:numel(imp.epochs)
        t = double(imp.epochs(e).t0_t1);
        train = addRow(train, {sprintf('%s: spikes in %s', tag, char(imp.epochs(e).local_identifier)), ...
            lid, ses, char(imp.probe_id), pipelineId, char(imp.epochs(e).local_identifier), ses, ...
            'RO:0002092', 'happens during', t(1), t(2), files{e}, 'epoch_binary_data.vhsb', ...
            'EDAM:format_2333'});
        out.counts.spike_trains = out.counts.spike_trains + 1;
    end
end
out.counts.units = numel(imp.units);
for p = {cellPart, groupPart}
    if ~isempty(p{1}.rows.cells)
        rows.entities{end+1} = finish(p{1});
    end
end
for p = {pin, derived}
    if ~isempty(p{1}.rows.cells)
        rows.relations{end+1} = finish(p{1});
    end
end
for p = {idx, qlab, qnum, wave, train}
    if ~isempty(p{1}.rows.cells)
        rows.statements{end+1} = finish(p{1});
    end
end
end

% ---------------------------------------------------------------------

function tf = isCellLabel(label)
% [sorted units are cells or groups] (migrators_j.element elementEntityType):
% a well-isolated single unit is a cell; mua, multi or any other label a Group
tf = any(strcmpi(strtrim(char(label)), {'good', 'single'}));
end

function d = waveformData(w, t)
% the mean waveform as an @data array: samples x channels, the sample times
% a covariate along the time dimension (seconds)
w = double(w);
t = double(t(:));
if ~ismatrix(w) || numel(t) ~= size(w, 1)
    error('ndi:fun:probe:import:kilosort:v2Rows:waveformShape', ...
        'The mean waveform is %s with %d sample times; it is samples x channels, one time per sample.', ...
        mat2str(size(w)), numel(t));
end
timeTerm = term('om:Time', 'time');
second = term('om:second-Time', 'second');
dims = did2.build.list(did2.build.dimension(timeTerm, size(w, 1)), ...
    did2.build.dimension(term('NCIT:C44170', 'Channel'), size(w, 2)));
if isscalar(t)
    cov = did2.build.covariate(timeTerm, 0, 'Value', t, 'Unit', second);
else
    step = t(2) - t(1);
    k = (0:numel(t) - 1)';
    if all(abs(t - (t(1) + step * k)) <= 8 * eps(max(abs(t))))
        cov = did2.build.covariate(timeTerm, 0, 'Origin', t(1), 'Spacing', step, 'Unit', second);
    else
        cov = did2.build.covariate(timeTerm, 0, 'Value', t, 'Unit', second);
    end
end
d = ndi.v2.writer.sampledData(w, dims, 'Covariates', did2.build.list(cov));
end

function spec = statementSpec(direction, kind, variable)
spec = ndi.v2.writer.kindSpec('statement', direction, kind, 'Variable', variable);
end

function spec = relationSpec(handle)
% a relation template, the relation named by its handle (ndi.v2.vocabTerm)
spec = ndi.v2.writer.kindSpec('relation', ndi.v2.vocabTerm('relation', handle));
end

function t = term(node, name)
t = struct('node', node, 'name', name);
end

function mustHave(s, names)
missing = names(~isfield(s, names));
if ~isempty(missing)
    error('ndi:fun:probe:import:kilosort:v2Rows:badInput', ...
        'IMP is missing %s.', strjoin(missing, ', '));
end
end

function p = newPart(spec, columns)
p = struct('spec', spec, 'rows', newSheet('main', columns), 'sheets', []);
end

function s = newSheet(name, columns)
% a sheet: the one form the writer reads (ndi.v2.writer.readInput)
s = struct('name', name, 'columns', {columns}, 'cells', {cell(0, numel(columns))});
end

function p = addRow(p, vals)
p.rows = addSheetRow(p.rows, vals);
end

function s = addSheetRow(s, vals)
s.cells(end+1, :) = vals;
end

function item = finish(p)
item = struct('rows', p.rows, 'spec', p.spec);
if ~isempty(p.sheets)
    item.sheets = p.sheets;
end
end
