function result = writerImport(dataParentDir, options)
%WRITERIMPORT The Haley import's sessions, subjects, their relations, assertions and manipulations, through the v2 writer.
%
%   RESULT = ndi.setup.conv.haley.writerImport(DATAPARENTDIR) lists the
%   sessions, subjects and (with 'Relations') recordings from the raw data
%   in DATAPARENTDIR/haley (the import's stages 3, 4 and 5,
%   ndi.setup.conv.haley.import_V2 with nothing written), turns them, their
%   stage 6 relations, their stage 7 assertions and (with 'Manipulations')
%   their stage 8 manipulations into writer rows
%   (ndi.setup.conv.haley.writerRows) and PREVIEWS them with the v2 writer:
%   the refusals are written to 'ReportFile', sorted by their hint, for
%   Jess Haley to review before the import runs (Jess Haley, 2026-12-21,
%   [the writer checks every row against its binding], on
%   VH-Lab/NDI-matlab#1463). Nothing is written to any database by default.
%
%   With 'Preview', false the same rows are committed in ONE transaction
%   (ndi.v2.batch) into 'Where', unless the preview refused any row (then
%   nothing is written). Every id comes from the row's natural key, so a
%   second run over the same source writes nothing new, and a corrected
%   source row writes a new version of the same document (with 'Reason').
%
%   Part of VH-Lab/NDI-matlab#1463: import_V2's own write path (session
%   folders, the dataset) is unchanged, and the other stages are not on the
%   writer yet (writerRows lists them).
%
%   Options:
%     'Where'        the v2 database to preview against or write into (an
%                    ndi.dataset, an ndi.session or a did2.database.sqlitedb).
%                    Default: a new, empty database in a temporary folder,
%                    removed afterwards (the preview of a first import);
%                    'Preview', false needs one
%     'Preview'      default true
%     'ReportFile'   where the refusal report goes (default:
%                    <OutputRoot>/writer_preview.md)
%     'OutputRoot'   as import_V2 (default <DATAPARENTDIR>/haley_V2)
%     'Sessions'     local_identifiers of the sessions (default: all)
%     'Spec'         as import_V2
%     'StrainIds'    containers.Map, strain key -> strain document id, as
%                    ndi.setup.conv.haley.writerRows
%     'IncludeSessions'  as writerRows (default true)
%     'Relations'        default true: list the recordings too (stage 5's
%                        table, nothing written) and add stage 6's relations
%                        and their shared times (writerRows 'Recordings';
%                        ndi.setup.conv.haley.nameTimes gives each relation
%                        its time's id)
%     'Manipulations'    default true: with 'Relations', add stage 8 (writerRows
%                        'Manipulations'), with the options import_V2 gives
%                        ndi.setup.conv.haley.manipulationDocuments: the spec's
%                        `preparation` and `seeding`, the dose names
%                        (ndi.setup.conv.haley.doseNames), the hand-written
%                        tolerance of its `transfer_protocol`, and 'StrainIds'
%                        as its 'Ids' (import_V2 gives it one map for both).
%                        Stage 2 is not on the writer yet, so no seeding
%                        suspensions are listed: a dose whose formulation has
%                        no id is skipped, with its reason, as the builder
%                        skips it
%     'ReadVideos'       as import_V2 (default true): the lawn clips' length,
%                        the end of a patch's or cohort's stay
%     'Calculations'     default false: with 'Relations' and 'Epochs', add
%                        stages 10-11 (writerRows 'Calculations'): the
%                        coordinate systems, masks, nearest-patch maps,
%                        registrations, tracks, E. coli images and
%                        profiles, and the encounters, as their builders
%                        build them (ndi.setup.conv.haley.calculationRows),
%                        with the spec's `environment` (the plate windows
%                        the encounters are timed by) and
%                        `ecoli_patch_layout`;
%                        ndi.setup.conv.haley.nameDocuments gives each row
%                        the ids of the documents it names. Off by default
%                        because part of it waits (RESULT.waiting): the
%                        nearest-patch maps, whose "no patch" marker (255,
%                        65535) is a fill value the writer's @data does not
%                        write yet, and every row that names one of those
%     'Metadata'         default true: add stage 2 (the dataset-level
%                        documents, from the spec) and stage 3's studies and
%                        the sessions' included_in them (writerRows
%                        'Metadata'); the spec's strains are then rows, and
%                        the subjects' instance of names them
%     'Epochs'           default true: with 'Relations', add stage 5 (writerRows
%                        'Epochs'): the rig, the recording epochs, their times
%                        and the recordings, each file recorded where it is
%                        (@location); ndi.setup.conv.haley.nameEpochs gives
%                        each epoch-clock time its epoch's id. Stage 2's
%                        dataset-level instruments are not rows yet (they
%                        wait: writerRows OUT.waiting), so each system is a
%                        rig device of its session (no 'InstrumentIds')
%     'Checksums'        as import_V2 (default true): stage 5 reads each
%                        recording's MD5, as the current path does
%     'Observations'     default false: with 'Relations' and 'Epochs', add
%                        stage 9 (writerRows 'Observations', the spec's
%                        `environment`): each filmed plate's ambient
%                        temperature and humidity, their `aggregate`
%                        Arithmetic Mean. Off by default because part of it
%                        waits: the probe that read them is a stage 2
%                        dataset-level device, not a row yet, so the rows
%                        are made without their instrument and each is
%                        listed in RESULT.waiting
%     'Reason', 'By'     of any new version (ndi.v2.batch)
%     'StagedTerms'      as ndi.v2.batch
%
%   RESULT: sessions, subjects, recordings (the tables listed), rows,
%   counts, skipped and waiting (writerRows), preview (ndi.v2.writer.refusalReport's output),
%   report (the writer's report: the preview's, or the commit's), file.
%
%   See also ndi.setup.conv.haley.writerRows, ndi.v2.previewReport,
%   ndi.v2.batch.

arguments
    dataParentDir (1,:) char {mustBeFolder}
    options.Where = []
    options.Preview (1,1) logical = true
    options.ReportFile (1,:) char = ''
    options.OutputRoot (1,:) char = ''
    options.Sessions (1,:) string = string.empty(1, 0)
    options.Spec (1,:) char = fullfile(fileparts(mfilename('fullpath')), 'import_V2_spec.json')
    options.StrainIds = containers.Map()
    options.IncludeSessions (1,1) logical = true
    options.Relations (1,1) logical = true
    options.Manipulations (1,1) logical = true
    options.ReadVideos (1,1) logical = true
    options.Calculations (1,1) logical = false
    options.Metadata (1,1) logical = true
    options.Epochs (1,1) logical = true
    options.Checksums (1,1) logical = true
    options.Observations (1,1) logical = false
    options.Reason (1,:) char = ''
    options.By (1,:) char = ''
    options.StagedTerms = struct('label', {}, 'definition', {})
end

outRoot = options.OutputRoot;
if isempty(outRoot)
    outRoot = fullfile(dataParentDir, 'haley_V2');
end
file = options.ReportFile;
if isempty(file)
    file = fullfile(outRoot, 'writer_preview.md');
end
folder = fileparts(file);
if ~isempty(folder) && ~isfolder(folder)
    mkdir(folder);
end

stages = ["sessions", "subjects"];
if options.Relations
    stages(end+1) = "acquisition";
end
listed = ndi.setup.conv.haley.import_V2(dataParentDir, 'Stages', stages, ...
    'Sessions', options.Sessions, 'OutputRoot', outRoot, 'Spec', options.Spec, 'Write', false, ...
    'ReadVideos', options.ReadVideos);
spec = jsondecode(fileread(options.Spec));
strains = struct([]);
if isfield(spec, 'strains'), strains = spec.strains; end
more = {};
recordings = table();
if options.Relations
    recordings = listed.recordings;
    protocol = struct();
    if isfield(spec, 'transfer_protocol'), protocol = spec.transfer_protocol; end
    more = {'Recordings', recordings, 'Protocol', protocol};
    if options.Manipulations && isfield(spec, 'preparation')
        m = struct('Preparation', spec.preparation, 'Ids', options.StrainIds, ...
            'Names', ndi.setup.conv.haley.doseNames(spec));
        if isfield(spec, 'seeding'), m.Seeding = spec.seeding; end
        if isfield(protocol, 'hand_written_tolerance_seconds')
            m.HandTolerance = reshape(double(protocol.hand_written_tolerance_seconds), 1, 2);
        end
        more = [more, {'Manipulations', m}];
    end
    if options.Epochs
        more = [more, {'Epochs', struct('DataParentDir', dataParentDir, ...
            'Checksums', options.Checksums, 'ReadVideos', options.ReadVideos)}];
        if options.Observations && isfield(spec, 'environment')
            more = [more, {'Observations', struct('Environment', spec.environment)}]; %#ok<AGROW>
        end
    end
end
if options.Metadata
    more = [more, {'Metadata', spec}];
end
if options.Calculations && options.Relations && options.Epochs
    calc = struct('DataParentDir', dataParentDir, 'Strains', {strains});   % {}: the strains are a cell (jsondecode of entries with different fields)
    if isfield(spec, 'environment'), calc.Environment = spec.environment; end
    if isfield(spec, 'ecoli_patch_layout'), calc.PatchLayout = spec.ecoli_patch_layout; end
    more = [more, {'Calculations', calc}];
end
[rows, built] = ndi.setup.conv.haley.writerRows(listed.sessions, listed.subjects, ...
    'Strains', strains, 'StrainIds', options.StrainIds, 'IncludeSessions', options.IncludeSessions, ...
    more{:});
fprintf('waiting (not rows yet): %d\n', numel(built.waiting));

where = options.Where;
if isempty(where)
    if ~options.Preview
        error('ndi:setup:conv:haley:noWhere', ...
            'Writing needs ''Where'': the dataset, session or database to write into.');
    end
    d = tempname;
    mkdir(d);
    where = did2.database.sqlitedb(fullfile(d, 'haley_preview.sqlite'));
    cleanup = onCleanup(@() closeAndRemove(where, d)); %#ok<NASGU> (removed on return)
end
args = {'Reason', options.Reason, 'By', options.By, 'StagedTerms', options.StagedTerms};
rows = ndi.setup.conv.haley.nameEpochs(where, rows);
rows = ndi.setup.conv.haley.nameTimes(where, rows);
rows = ndi.setup.conv.haley.nameDocuments(where, rows);
[preview, report] = ndi.v2.previewReport(where, rows, file, args{:}, ...
    'Title', 'Haley import (sessions, subjects, rig and recordings, relations, assertions, manipulations): v2 writer preview', ...
    'Legend', legendOf(built));
fprintf('writer preview: %d refusal(s); report: %s\n', preview.refusals, file);
if ~options.Preview && preview.refusals == 0
    report = ndi.v2.batch(where, rows, args{:});
    fprintf('written: %d new, %d new version(s), %d unchanged; committed %d\n', ...
        report.outcomes.create, report.outcomes.new_version, report.outcomes.unchanged, report.committed);
end
result = struct('sessions', listed.sessions, 'subjects', listed.subjects, ...
    'recordings', recordings, 'rows', rows, 'counts', built.counts, 'skipped', {built.skipped}, ...
    'waiting', {built.waiting}, 'preview', preview, 'report', report, 'file', file);
end

function closeAndRemove(db, d)
try
    db.close();
catch
end
if isfolder(d)
    rmdir(d, 's');
end
end

function L = legendOf(built)
% writerRows' part legend, with stages 10-11's method and coordinate
% system parts when it made them
L = built.parts;
if isfield(built, 'calculation_parts')
    L = [L; built.calculation_parts];
end
end
