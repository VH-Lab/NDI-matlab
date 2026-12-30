function [rows, out] = writerRows(sessions, S, options)
%WRITERROWS Stages 2, 3, 4, 6 and 7 (Haley) as rows of the v2 writer.
%
%   [ROWS, OUT] = ndi.setup.conv.haley.writerRows(SESSIONS, S) turns the
%   session table SESSIONS (ndi.setup.conv.haley.sessionList) and the
%   subject table S (ndi.setup.conv.haley.subjectList) into the rows of one
%   ndi.v2.batch call: the sessions, the subjects, the "participates in"
%   relation that places each subject in its session, with 'Recordings' the
%   stage 6 relations among the subjects, and the stage 7 assertions about
%   the subjects. ROWS is the ndi.v2.batch input (fields
%   `entities`, `relations`, `statements`, `time_references`: cell arrays
%   of parts, each
%   `rows` (a sheet), `spec` and, for statements with conditions, `sheets`).
%   Nothing is written here. Before ROWS go to ndi.v2.batch, pass them
%   through ndi.setup.conv.haley.nameTimes (it fills in the ids of the
%   relations' times).
%
%   This is the first slice of VH-Lab/NDI-matlab#1463 (the Haley import on
%   the v2 writer, with stable ids). The writer gives every document an id
%   from its natural key (did-schema docs/plans/did_v2_writer_spec.md
%   section 4; [documents are versioned] (vii), "importers mint stable
%   ids"), so the same rows written again find the same ids: a re-run writes
%   nothing, and a corrected row is a new version of the same document.
%   The keys the rows give:
%     session      local_identifier (dataset-keyed)
%     worm         local_identifier (an organism: dataset-keyed)
%     plate, patch, cohort
%                  session + local_identifier ([every entity row has a local
%                  identifier]; the `session` column, spec section 5.3)
%     statement    entity + variable (+ conditions) ([a statement key
%                  includes its conditions and value links])
%     relation     child + relation + parent
%   The local_identifiers are the import's own (decision log #37: unique in
%   the dataset), so nothing new is minted for them.
%
%   What each row says is what the import's own builders say, transcribed:
%     entities     sessionDocuments (local_identifier, name, notes from
%                  `description`, type from subjectList `type`); a session
%                  as createSession records it (name, notes)
%     relations    "participates in" from each organism or culture subject
%                  to its session (ndi.setup.V2.sessionParticipation;
%                  [every subject states its session]); "instance of" its
%                  strain where 'StrainIds' names the strain's document;
%                  with 'Recordings', stage 6 as relationDocuments builds
%                  it (run with placeholder ids, its relations transcribed:
%                  a worm "member of" its cohort, a patch "located in" its
%                  plate, a cohort "located in" each plate it was on,
%                  distributive). A relation with a time names its time by
%                  `time_reference_id`, and that time is a `time_references`
%                  row: a shared bare date-time with no frame, transcribed
%                  from the builder's document as it is (no frame is added;
%                  the writer takes a frameless date-time row and finds it
%                  by its reading, VH-Lab/NDI-matlab#1531). Two of the
%                  builder's times with the same reading are one row (the
%                  writer keys a frameless time by its reading). The
%                  relation's `time_reference_id` cell holds '@time:<label
%                  of the time row>' until ndi.setup.conv.haley.nameTimes
%                  replaces it with the id the writer gives that row
%     statements   assertionDocuments: a plate's material type; a cohort's
%                  or a seeded patch's species (when no strain document is
%                  known) and sex (from the strain entry), distributive on a
%                  cohort; a seeded patch's culture type; an assay plate
%                  excluded from analysis or never filmed (logical false,
%                  with its note); an assay-plate patch's target diameter
%                  and an assay plate's target spacing (length, in mm, with
%                  the condition value basis = target; the writer converts
%                  to metres through the registry, [units convert through
%                  the registry])
%
%     stage 2      with 'Metadata', the dataset-level documents as
%                  ndi.setup.V2.datasetMetadata builds them from the spec
%                  ('Studies' "exclude", as import_V2's metadata stage runs
%                  it), with a placeholder id, transcribed: each
%                  dataset-level entity (the dataset, people,
%                  organizations, funding, publications, software, products,
%                  strains and their stock products) an entity row keyed by
%                  dataset + local_identifier ([dataset-level entities are
%                  keyed by dataset]); each relation among them (has author,
%                  with its order and CRediT roles; affiliated with, funded
%                  by, sold by, distributed as, ...) a relation row; each
%                  assertion about them with one value entry a statement
%                  row. A strain written here is what the stage 7 "instance
%                  of" names (by its local_identifier), so the subjects get
%                  real strain ids. Builder's choice: an entity
%                  datasetMetadata builds with no local_identifier takes
%                  its spec key, and the dataset entity
%                  'DatasetLocalIdentifier' (the writer requires one on
%                  every row, [every entity row has a local identifier])
%     stage 3      with 'Metadata', the studies ('Studies' "only"), each
%                  included_in the dataset or its parent study, and each
%                  session included_in its study (SESSIONS' `study_key`,
%                  as the session's record states it)
%   What stage 2 and 3 build that the writer cannot take yet is listed in
%   OUT.waiting, with the reason, and counted in counts.waiting_metadata
%   (one per document not transcribed): a dataset-level instrument (a
%   device: the writer keys a device by its owning session), its relations
%   and assertions; the chemicals and formulations (the writer keys a
%   standalone value by its value kind and canonical value alone, not by
%   its product_id or ingredient_id) and their relations; an assertion
%   whose value has several entries (a writer row's value cell holds one:
%   the dataset's keywords and experimental approaches, most studies'
%   factors); and the seeding suspensions (not built here).
%
%   Not yet (VH-Lab/NDI-matlab#1463): the acquisition, manipulations,
%   observations, calculations, encounters and density (stages 5, 8-13).
%
%   Options:
%     'Strains'          the spec's `strains` entries (as assertionDocuments)
%     'StrainIds'        containers.Map, strain key -> the strain document's
%                        id (stage 2), for a strain this call does not write
%                        (with 'Metadata' the spec's strains are rows, and
%                        named by local_identifier); a strain with neither
%                        gets the species stated on the subject instead,
%                        as assertionDocuments
%     'IncludeSessions'  default true: write the session entities too.
%                        false when the sessions are already in the database
%                        (written another way): the subjects' relations then
%                        name them by local_identifier
%     'Recordings'       the recording table (ndi.setup.conv.haley.recordingList)
%                        of SESSIONS: builds stage 6 (default [], none). S then
%                        needs subjectList's stage 6 columns (cohort, plate,
%                        folder, acclimation, deprivation, worms_placed)
%     'Protocol'         the spec's `transfer_protocol` (relationDocuments)
%     'Metadata'         the spec (jsondecode of import_V2_spec.json): builds
%                        stage 2 and stage 3's studies (default [], none)
%     'DatasetLocalIdentifier'  the dataset entity's local_identifier
%                        (default 'dataset'; builder's choice)
%
%   OUT: counts (rows per kind), skipped (cellstr: a row not made, and why),
%   waiting (cellstr: a row not made yet because a writer feature or a
%   decision it needs is missing, and which),
%   parts (an N x 2 cell: each part's label in a writer report, as
%   ndi.v2.batch names it, and what it holds; the legend of the refusal
%   report).
%
%   See also ndi.v2.batch, ndi.v2.previewReport,
%   ndi.setup.conv.haley.writerImport, ndi.setup.conv.haley.assertionDocuments.

arguments
    sessions table
    S table
    options.Strains = struct([])
    options.StrainIds = containers.Map()
    options.IncludeSessions (1,1) logical = true
    options.Recordings = []
    options.Protocol = struct()
    options.Metadata = []
    options.DatasetLocalIdentifier (1,:) char = ''
end

out = struct('counts', struct('sessions', 0, 'subjects', 0, 'participates_in', 0, ...
    'instance_of', 0, 'term', 0, 'logical', 0, 'length', 0, 'member_of', 0, 'contained_in', 0, ...
    'timed', 0, 'time_references', 0), 'skipped', {{}}, 'waiting', {{}}, 'parts', {cell(0, 2)});
% stages 2 and 3 ('Metadata'): the dataset-level documents, the studies and
% the sessions' included_in their study
out.counts.metadata_entities = 0;
out.counts.metadata_relations = 0;
out.counts.metadata_statements = 0;
out.counts.studies = 0;
out.counts.study_included_in = 0;
out.counts.session_included_in = 0;
out.counts.waiting_metadata = 0;
known = sessions.local_identifier;
inSession = ismember(S.session, known);
for k = find(~inSession)'
    out.skipped{end+1} = sprintf('%s: its session %s is not among SESSIONS', ...
        S.local_identifier{k}, S.session{k});
end
S = S(inSession, :);

strains = containers.Map();
strainLocal = containers.Map();   % strain key -> local_identifier of its row (stage 2)
list = options.Strains;
if isstruct(list), list = num2cell(list); end
for k = 1:numel(list)
    strains(list{k}.key) = list{k};
end

E = parts();      % entity parts
R = parts();      % relation parts
T = parts();      % statement parts
TR = parts();     % time_reference parts (stage 6's shared times)

% ---- sessions ---------------------------------------------------------------
if options.IncludeSessions
    p = newPart(ndi.v2.writer.kindSpec('entity', 'Session'), ...
        {'@row', 'local_identifier', 'name', 'notes'});
    for k = 1:height(sessions)
        p = addRow(p, {sessions.local_identifier{k}, sessions.local_identifier{k}, ...
            textOf(sessions, 'name', k), textOf(sessions, 'description', k)});
    end
    E = addPart(E, 'Session', p);
    out.counts.sessions = height(sessions);
end

% ---- subjects, one part per entity type -------------------------------------
datasetKeyed = containers.Map();   % local_identifier -> keyed by dataset
stage6Parts = containers.Map();    % relation node (+ '|time') -> struct label, part (stage 6)
timeParts = containers.Map();      % a time row's columns -> struct label, part
timeRowOf = containers.Map();      % a time's reading (canonical) -> its row label
types = unique(S.type, 'stable');
for t = 1:numel(types)
    spec = ndi.v2.writer.kindSpec('entity', ndi.v2.vocabTerm('entity_type', types{t}));
    cols = {'@row', 'local_identifier', 'name', 'notes'};
    if ~spec.datasetKeyed
        cols{end+1} = 'session'; %#ok<AGROW>
    end
    p = newPart(spec, cols);
    for k = find(strcmp(S.type, types{t}))'
        vals = {S.local_identifier{k}, S.local_identifier{k}, textOf(S, 'name', k), ...
            textOf(S, 'description', k)};
        if ~spec.datasetKeyed
            vals{end+1} = S.session{k}; %#ok<AGROW>
        end
        p = addRow(p, vals);
        datasetKeyed(S.local_identifier{k}) = spec.datasetKeyed;
    end
    E = addPart(E, types{t}, p);
    out.counts.subjects = out.counts.subjects + numel(p.rows.cells(:, 1));
end
sessionOf = containers.Map();
for k = 1:height(S)
    sessionOf(S.local_identifier{k}) = S.session{k};
end

% ---- each subject's session ([every subject states its session]) ------------
places = {'organism', 'culture'};
p = newPart(ndi.v2.writer.kindSpec('relation', ndi.v2.vocabTerm('relation', 'participates_in')), ...
    {'@row', 'child', 'child_session', 'parent'});
for k = find(ismember(S.type, places))'
    id = S.local_identifier{k};
    p = addRow(p, {[id ' participates in ' S.session{k}], id, scopeOf(id), S.session{k}});
end
R = addPart(R, 'participates in', p);
out.counts.participates_in = size(p.rows.cells, 1);

% ---- stage 6: how the subjects are related (relationDocuments, transcribed) --
% relationDocuments holds the stage's rules (which relations, which times);
% it is run here with placeholder ids and its relations are transcribed into
% rows, each end named by its local_identifier, so the rows say what the
% builder says and nothing is re-derived. A relation with a time names a
% time row, its time transcribed as the builder wrote it: a bare date-time
% with no frame (ndi.setup.V2.utcReference without 'Frame'), which the
% writer takes and finds by its reading (VH-Lab/NDI-matlab#1531).
timeSpec = [];
timeColumns = {};
if istable(options.Recordings)
    timeSpec = ndi.v2.writer.kindSpec('time_reference');
    timeColumns = {timeSpec.main.path};
    transcribeRelations();
end

% ---- stage 2 and stage 3's studies (datasetMetadata, transcribed) -----------
% datasetMetadata holds the stage's rules (which entities, statements and
% relations the spec gives); it is run here with a placeholder session id,
% as import_V2 runs it ('Studies' "exclude" for stage 2, "only" for stage
% 3's studies), and its documents are transcribed into rows, each entity
% named by its local_identifier, so nothing is re-derived. A document the
% writer cannot take yet is listed in OUT.waiting, with the reason.
if isstruct(options.Metadata) && isscalar(options.Metadata)
    transcribeMetadata();
end

% ---- stage 7: assertions (assertionDocuments, transcribed) ------------------
dayReason = containers.Map();
for k = 1:height(sessions)
    r = '';
    if ismember('include', sessions.Properties.VariableNames) && ~sessions.include(k) ...
            && ismember('notes', sessions.Properties.VariableNames)
        r = char(sessions.notes{k});
    end
    dayReason(sessions.local_identifier{k}) = r;
end
hasFilmed = ismember('filmed', S.Properties.VariableNames);
hasBacteria = ismember('bacteria', S.Properties.VariableNames);
hasDiameter = ismember('lawn_diameter_mm', S.Properties.VariableNames);
hasSpacing = ismember('lawn_spacing_mm', S.Properties.VariableNames);
hasExclude = ismember('exclude', S.Properties.VariableNames);
plateKind = struct('assay_plate', 'assay plate', 'acclimation_plate', 'acclimation plate', ...
    'food_deprivation_plate', 'food deprivation plate', 'plate', 'petri dish');
termRows = containers.Map();      % variable node -> {variable, part}
strainPart = newPart(ndi.v2.writer.kindSpec('relation', ndi.v2.vocabTerm('relation', 'instance_of')), ...
    {'@row', 'child', 'child_session', 'parent_id', 'parent', 'parent_session', 'distributive'});
logicalPart = newPart(ndi.v2.writer.kindSpec('statement', 'assertion', 'logical'), ...
    {'@row', 'entity', 'entity_session', 'variable.node', 'variable.name', 'notes'});
% the logical value cell's `logical` is declared a list (mustBeScalar
% false: a logical series), so the writer's template puts it on the list
% sheet `logical.logical`, one entry per position: here one entry
logicalValues = newSheet('logical.logical', {'@row', '@index', 'value'});
lengthPart = newPart(ndi.v2.writer.kindSpec('statement', 'assertion', 'length'), ...
    {'@row', 'entity', 'entity_session', 'variable.node', 'variable.name', ...
     'length.source_numeric', 'length.source_unit.node', 'length.source_unit.name'});
lengthConditions = newSheet('conditions', ...
    {'@row', '@index', 'variable.node', 'variable.name', 'term.node', 'term.name'});
valueBasis = haleyTerm('value basis');
target = haleyTerm('target');
mm = ndi.setup.V2.sourceUnit('mm');
for k = 1:height(S)
    id = S.local_identifier{k};
    if isfield(plateKind, S.kind{k})
        termAssertion(id, haleyTerm('material type'), haleyTerm(plateKind.(S.kind{k})), false);
    end
    switch S.kind{k}
        case 'cohort'
            organismAssertions(id, S.strain{k}, true);
        case 'patch'
            if hasBacteria && ~isempty(S.bacteria{k})
                organismAssertions(id, S.bacteria{k}, false);
                termAssertion(id, haleyTerm('culture type'), haleyTerm('bacterial patch'), false);
            end
            if hasDiameter
                targetAssertion(id, 'diameter', S.lawn_diameter_mm(k));
            end
        case 'assay_plate'
            if hasExclude && S.exclude(k)
                logicalAssertion(id, haleyTerm('inclusion in analysis'), dayReason(S.session{k}));
            end
            if hasFilmed && ~S.filmed(k)
                logicalAssertion(id, haleyTerm('video recording'), 'Prepared but not filmed: no video.');
            end
            if hasSpacing
                targetAssertion(id, 'spacing', S.lawn_spacing_mm(k));
            end
    end
end
relNodes = stage6Parts.keys;
for k = 1:numel(relNodes)
    e = stage6Parts(relNodes{k});
    R = addPart(R, e.label, e.part);
end
timeSets = timeParts.keys;
for k = 1:numel(timeSets)
    e = timeParts(timeSets{k});
    TR = addPart(TR, e.label, e.part);
    out.counts.time_references = out.counts.time_references + size(e.part.rows.cells, 1);
end
R = addPart(R, 'instance of', strainPart);
out.counts.instance_of = size(strainPart.rows.cells, 1);
nodes = termRows.keys;
for k = 1:numel(nodes)
    e = termRows(nodes{k});
    T = addPart(T, ['term: ' e.variable.name], e.part);
    out.counts.term = out.counts.term + size(e.part.rows.cells, 1);
end
logicalPart.sheets = logicalValues;
T = addPart(T, 'logical', logicalPart);
out.counts.logical = size(logicalPart.rows.cells, 1);
lengthPart.sheets = lengthConditions;
T = addPart(T, 'length', lengthPart);
out.counts.length = size(lengthPart.rows.cells, 1);

rows = struct();
rows.entities = finishParts(E);
rows.relations = finishParts(R);
rows.statements = finishParts(T);
if ~isempty(TR)
    rows.time_references = finishParts(TR);
end
out.parts = [partLegend('entities', E); partLegend('relations', R); partLegend('statements', T); ...
    partLegend('time_references', TR)];

    function s = scopeOf(id)
        % the owning session, for a subject keyed by its session; '' for one
        % keyed by the dataset (an organism)
        s = '';
        if ~datasetKeyed(id)
            s = sessionOf(id);
        end
    end

    function transcribeRelations()
        % stage 6 for every session in SESSIONS, as relationDocuments builds it
        local = containers.Map();     % placeholder id -> local_identifier
        counter = containers.Map({'RO:0002350', 'RO:0001025'}, {'member_of', 'contained_in'});
        for s = 1:height(sessions)
            % the subjects of this session only, as sessionDocuments' subjectIds
            % (a relation to a subject of another session is skipped there)
            ids = containers.Map();   % local_identifier -> placeholder id
            for i = find(strcmp(S.session, sessions.local_identifier{s}))'
                pid = did.ido.unique_id();
                ids(S.local_identifier{i}) = pid;
                local(pid) = S.local_identifier{i};
            end
            ses = table({did.ido.unique_id()}, sessions.local_identifier(s), ...
                'VariableNames', {'session_id', 'local_identifier'});
            built = ndi.setup.conv.haley.relationDocuments(ses, S, options.Recordings, ids, ...
                'Protocol', options.Protocol);
            out.skipped = [out.skipped, reshape(built.skipped, 1, [])];
            timeDocs = containers.Map();   % placeholder id -> a time's properties
            for d = 1:numel(built.documents)
                q = ndi.v2.props(built.documents{d});
                if strcmp(char(q.document_class.class_name), 'time_reference')
                    timeDocs(ndi.document.idOf(q)) = q;
                end
            end
            for d = 1:numel(built.documents)
                q = ndi.v2.props(built.documents{d});
                if ~strcmp(char(q.document_class.class_name), 'directed_relation')
                    continue;   % a time_reference: written with its relation
                end
                child = local(oneEdge(q, 'child_id'));
                parent = local(oneEdge(q, 'parent_id'));
                rel = ndi.v2.blockOf(q, 'directed_relation', 'relation');
                rel = struct('node', char(rel.node), 'name', char(rel.name));
                label = sprintf('%s %s %s', child, rel.name, parent);
                dist = ndi.v2.blockOf(q, 'directed_relation', 'distributive', false);
                if isempty(dist), dist = false; end
                relVals = {label, child, scopeOf(child), parent, scopeOf(parent), flag(logical(dist))};
                relCols = {'@row', 'child', 'child_session', 'parent', 'parent_session', 'distributive'};
                partKey = rel.node;
                partLabel = rel.name;
                tid = ndi.v2.edgeIds(q, 'time_reference_id');
                if ~isempty(tid)
                    if numel(tid) ~= 1 || ~isKey(timeDocs, tid{1})
                        error('ndi:setup:conv:haley:relationTime', ...
                            '%s: its time is not one of the documents relationDocuments built.', label);
                    end
                    relVals{end+1} = ['@time:' timeRow(timeDocs(tid{1}), label)]; %#ok<AGROW>
                    relCols{end+1} = 'time_reference_id'; %#ok<AGROW>
                    partKey = [rel.node '|time'];
                    partLabel = [rel.name ' (with a time)'];
                    out.counts.timed = out.counts.timed + 1;
                end
                if isKey(stage6Parts, partKey)
                    e = stage6Parts(partKey);
                else
                    e = struct('label', partLabel, 'part', newPart( ...
                        ndi.v2.writer.kindSpec('relation', rel), relCols));
                end
                e.part = addRow(e.part, relVals);
                stage6Parts(partKey) = e;
                if isKey(counter, rel.node)
                    c = counter(rel.node);
                    out.counts.(c) = out.counts.(c) + 1;
                end
            end
        end
    end

    function transcribeMetadata()
        % stage 2 (datasetMetadata, 'Studies' "exclude") and stage 3's
        % studies ('Studies' "only"), as import_V2 builds them, run with a
        % placeholder id and transcribed; then each session's included_in
        % its study (sessionList's `study_key`), as the session's record
        % states it (ndi.setup.V2 sessionRecord). Variables are prefixed `m`:
        % a nested function shares every name its parent uses.
        mIn = options.Metadata;
        mPh = did.ido.unique_id();
        mMeta = ndi.setup.V2.datasetMetadata(mIn, mPh, 'DatasetId', mPh, 'Studies', "exclude");
        mStudy = ndi.setup.V2.datasetMetadata(mIn, mPh, 'DatasetId', mPh, 'Studies', "only");
        mDocs = [reshape(mMeta.documents, 1, []), reshape(mStudy.documents, 1, [])];
        mFirstStudyDoc = numel(mMeta.documents) + 1;
        mKeyOf = containers.Map();     % placeholder id -> spec key
        for mMap = {mMeta.ids, mStudy.ids}
            mKs = mMap{1}.keys;
            for mi = 1:numel(mKs)
                mV = mMap{1}(mKs{mi});
                if ~isempty(mV)
                    mKeyOf(mV) = mKs{mi};
                end
            end
        end
        % Builder's choice: the writer requires a local_identifier on every
        % entity row ([every entity row has a local identifier]); a
        % dataset-level entity datasetMetadata builds without one takes its
        % spec key (the spec's "local key"), and the dataset entity, which
        % has none, 'DatasetLocalIdentifier' (default 'dataset')
        mDatasetLocal = options.DatasetLocalIdentifier;
        if isempty(mDatasetLocal)
            mDatasetLocal = 'dataset';
        end
        mLocal = containers.Map();     % placeholder id -> local_identifier of its row
        mWait = containers.Map();      % placeholder id -> why it is not a row
        mStudies = containers.Map();   % study key -> local_identifier
        mIsStudy = containers.Map();   % placeholder id of a study -> true
        mEntitySpecs = containers.Map();
        mStatementSpecs = containers.Map();
        mParts = containers.Map();     % part key -> struct kind, label, part, sheet
        mOrder = {};
        mGlobal = ndi.v2.fieldName('global_identifier');
        mStrainNode = ndi.v2.vocabTerm('entity_type', 'strain');
        mStudyNode = ndi.v2.vocabTerm('entity_type', 'study');
        mIncluded = ndi.v2.vocabTerm('relation', 'included_in');
        mIncluded = struct('node', char(mIncluded.node), 'name', char(mIncluded.name));
        mRelCols = {'@row', 'child', 'child_session', 'parent', 'parent_session', 'order', 'distributive'};

        % ---- the entities first: every edge names one by its local_identifier
        for mi = 1:numel(mDocs)
            mq = ndi.v2.props(mDocs{mi});
            if ~strcmp(char(mq.document_class.class_name), 'entity')
                continue;
            end
            mId = ndi.document.idOf(mq);
            mType = ndi.v2.blockOf(mq, 'entity', 'type', []);
            mType = struct('node', char(mType.node), 'name', char(mType.name));
            if ~isKey(mEntitySpecs, mType.node)
                mEntitySpecs(mType.node) = ndi.v2.writer.kindSpec('entity', mType);
            end
            mEs = mEntitySpecs(mType.node);
            mKey = keyText(mId);
            if ~mEs.datasetKeyed
                waitOn(mi, mId, sprintf(['%s %s: the writer keys a %s by its owning session ' ...
                    '(its `session` column), and this one is dataset-level: no session owns it'], ...
                    mType.name, mKey, mType.name));
                continue;
            end
            if ~isempty(ndi.v2.edgeIds(mq, 'time_reference_id'))
                error('ndi:setup:conv:haley:metadataShape', ...
                    '%s %s: a dataset-level entity with a time is not what stage 2 builds.', mType.name, mKey);
            end
            mLi = char(ndi.v2.blockOf(mq, 'entity', 'local_identifier', ''));
            if isempty(mLi)
                mLi = mKey;
            end
            mLocal(mId) = mLi;
            if strcmp(mType.node, char(mStrainNode.node))
                strainLocal(mKeyOf(mId)) = mLi;
            end
            if strcmp(mType.node, char(mStudyNode.node))
                mStudies(mKeyOf(mId)) = mLi;
                mIsStudy(mId) = true;
                out.counts.studies = out.counts.studies + 1;
            end
            if ~any(strcmp({mEs.lists.name}, mGlobal))
                error('ndi:setup:conv:haley:metadataColumn', ...
                    'The writer''s %s rows have no list sheet %s.', mType.name, mGlobal);
            end
            mE = partOf(['E|' mType.node], 'E', mType.name, mEs, ...
                {'@row', 'local_identifier', 'name', 'notes'}, mGlobal, {'@row', '@index', 'value'});
            mE.part = addRow(mE.part, {mLi, mLi, char(ndi.v2.blockOf(mq, 'entity', 'name', '')), ...
                char(ndi.v2.blockOf(mq, 'entity', 'notes', ''))});
            mG = ndi.v2.blockOf(mq, 'entity', mGlobal, {});
            if ischar(mG) || isstring(mG)
                mG = cellstr(mG);
            end
            for mj = 1:numel(mG)
                mE.sheet = addSheetRow(mE.sheet, {mLi, mj, char(mG{mj})});
            end
            mParts(['E|' mType.node]) = mE;
            out.counts.metadata_entities = out.counts.metadata_entities + 1;
        end

        % ---- then their relations and statements; a value document waits
        for mi = 1:numel(mDocs)
            mq = ndi.v2.props(mDocs{mi});
            mClass = char(mq.document_class.class_name);
            mId = ndi.document.idOf(mq);
            mChain = ndi.v2.classChain(mq);
            if strcmp(mClass, 'entity')
                continue;
            elseif strcmp(mClass, 'directed_relation')
                mChild = oneEdge(mq, 'child_id');
                mParent = oneEdge(mq, 'parent_id');
                mRel = ndi.v2.blockOf(mq, 'directed_relation', 'relation');
                mRel = struct('node', char(mRel.node), 'name', char(mRel.name));
                mLabel = sprintf('%s %s %s', endText(mChild), mRel.name, endText(mParent));
                if ~isKey(mLocal, mChild) || ~isKey(mLocal, mParent)
                    mWhy = 'an end is not a row';
                    for mEnd = {mChild, mParent}
                        if isKey(mWait, mEnd{1})
                            mWhy = ['it waits with ' endText(mEnd{1})];
                        end
                    end
                    waitOn(mi, mId, sprintf('relation %s: %s', mLabel, mWhy));
                    continue;
                end
                if ~isempty(ndi.v2.edgeIds(mq, 'time_reference_id')) || ...
                        ~isBlankList(ndi.v2.blockOf(mq, 'directed_relation', 'conditions', []))
                    error('ndi:setup:conv:haley:metadataShape', ...
                        '%s: a dataset-level relation with a time or conditions is not what stage 2 builds.', mLabel);
                end
                mOrd = ndi.v2.blockOf(mq, 'directed_relation', 'order', []);
                if ~(isnumeric(mOrd) && isscalar(mOrd) && mOrd >= 0)
                    mOrd = '';   % -1 (the blank): unordered
                end
                mDist = ndi.v2.blockOf(mq, 'directed_relation', 'distributive', false);
                if isempty(mDist), mDist = false; end
                mR = partOf(['R|' mRel.node], 'R', mRel.name, [], mRelCols, 'roles', ...
                    {'@row', '@index', 'node', 'name'}, mRel);
                mR.part = addRow(mR.part, {mLabel, mLocal(mChild), '', mLocal(mParent), '', ...
                    mOrd, flag(logical(mDist))});
                mRoles = ndi.v2.blockOf(mq, 'directed_relation', 'roles', []);
                if isstruct(mRoles)
                    for mj = 1:numel(mRoles)
                        mR.sheet = addSheetRow(mR.sheet, {mLabel, mj, char(mRoles(mj).node), ...
                            char(mRoles(mj).name)});
                    end
                end
                mParts(['R|' mRel.node]) = mR;
                out.counts.metadata_relations = out.counts.metadata_relations + 1;
                if isKey(mIsStudy, mChild)
                    out.counts.study_included_in = out.counts.study_included_in + 1;
                end
            elseif any(strcmp(mChain, 'statement'))
                mEnt = oneEdge(mq, 'entity_id');
                mVar = ndi.v2.blockOf(mq, 'statement', 'variable');
                mVar = struct('node', char(mVar.node), 'name', char(mVar.name));
                mLabel = sprintf('%s: %s', endText(mEnt), mVar.name);
                if isKey(mWait, mEnt)
                    waitOn(mi, mId, sprintf('statement %s: it waits with %s', mLabel, endText(mEnt)));
                    continue;
                end
                if ~isKey(mLocal, mEnt)
                    error('ndi:setup:conv:haley:metadataEdge', ...
                        '%s: its entity is not one of the documents datasetMetadata built.', mLabel);
                end
                if ~isempty(ndi.v2.edgeIds(mq, 'value_id')) || ...
                        ~isBlankList(ndi.v2.blockOf(mq, 'statement', 'conditions', []))
                    error('ndi:setup:conv:haley:metadataShape', ...
                        '%s: a statement with a value link or conditions is not what stage 2 builds.', mLabel);
                end
                mVk = setdiff(mChain, {mClass, 'statement', 'document', 'value', 'data', 'interaction', ...
                    'assertion', 'observation', 'manipulation', 'calculation'}, 'stable');
                if numel(mVk) ~= 1
                    error('ndi:setup:conv:haley:metadataShape', ...
                        '%s: expected one value kind, found %d (%s).', mLabel, numel(mVk), strjoin(mVk, ', '));
                end
                mSk = [mClass '|' mVk{1} '|' mVar.node];
                if ~isKey(mStatementSpecs, mSk)
                    mStatementSpecs(mSk) = ndi.v2.writer.kindSpec('statement', mClass, mVk{1}, ...
                        'Variable', mVar);
                end
                mSs = mStatementSpecs(mSk);
                mOwner = mSs.valueCellKind;
                if isempty(mOwner), mOwner = mVk{1}; end
                mCell = ndi.v2.blockOf(mq, mOwner, mSs.valueCell, []);
                if iscell(mCell)
                    mN = numel(mCell);
                    if mN == 1, mCell = mCell{1}; end
                else
                    mN = numel(mCell);
                end
                if mN > 1
                    waitOn(mi, mId, sprintf(['statement %s: its value has %d entries, and a ' ...
                        'writer row''s value cell holds one'], mLabel, mN));
                    continue;
                end
                [mPaths, mVals] = valueLeaves(mCell, mSs.valueCell);
                if isempty(mPaths)
                    error('ndi:setup:conv:haley:metadataShape', '%s: its value is empty.', mLabel);
                end
                [mPaths, mo] = sort(mPaths);
                mVals = mVals(mo);
                mMissing = setdiff(mPaths, {mSs.main.path});
                if ~isempty(mMissing)
                    error('ndi:setup:conv:haley:metadataColumn', ...
                        '%s: the writer''s row has no column %s.', mLabel, strjoin(mMissing, ', '));
                end
                mDist = ndi.v2.blockOf(mq, 'statement', 'distributive', false);
                if isempty(mDist), mDist = false; end
                mT = partOf(['T|' mSk '|' strjoin(mPaths, ',')], 'T', ...
                    sprintf('%s %s: %s', mClass, mVk{1}, mVar.name), mSs, ...
                    [{'@row', 'entity', 'entity_session'}, mPaths, {'distributive', 'notes', 'name'}], ...
                    '', {});
                mT.part = addRow(mT.part, [{mLabel, mLocal(mEnt), ''}, mVals, {flag(logical(mDist)), ...
                    char(ndi.v2.blockOf(mq, 'statement', 'notes', '')), ...
                    char(ndi.v2.blockOf(mq, 'statement', 'name', ''))}]);
                mParts(['T|' mSk '|' strjoin(mPaths, ',')]) = mT;
                out.counts.metadata_statements = out.counts.metadata_statements + 1;
            elseif any(strcmp(mChain, 'value'))
                % a chemical or a formulation (Haley decision #56): the
                % writer's standalone value is keyed by its value kind and
                % canonical value alone (VH-Lab/NDI-matlab#1506, builder's
                % choice), not by its product_id or ingredient_id, so two
                % chemicals that differ only by product (sodium chloride from
                % Fisher and sodium chloride) would be one document
                waitOn(mi, mId, sprintf(['%s %s: the writer keys a standalone value by its value ' ...
                    'kind and canonical value alone, not by its product_id or ingredient_id'], ...
                    mClass, keyText(mId)));
            else
                error('ndi:setup:conv:haley:metadataShape', ...
                    'datasetMetadata built a %s, which stage 2 does not transcribe.', mClass);
            end
        end

        % ---- each session included_in its study (stage 3) --------------------
        if ismember('study_key', sessions.Properties.VariableNames)
            for mi = 1:height(sessions)
                mSk = textOf(sessions, 'study_key', mi);
                if isempty(mSk)
                    continue;
                end
                mSes = sessions.local_identifier{mi};
                if ~isKey(mStudies, mSk)
                    out.skipped{end+1} = sprintf('%s: its study %s is not in the spec; not included in one', ...
                        mSes, mSk);
                    continue;
                end
                mR = partOf(['R|' mIncluded.node], 'R', mIncluded.name, [], mRelCols, 'roles', ...
                    {'@row', '@index', 'node', 'name'}, mIncluded);
                mR.part = addRow(mR.part, {sprintf('%s %s %s', mSes, mIncluded.name, mStudies(mSk)), ...
                    mSes, '', mStudies(mSk), '', '', ''});
                mParts(['R|' mIncluded.node]) = mR;
                out.counts.session_included_in = out.counts.session_included_in + 1;
            end
        end
        if isfield(mIn, 'seeding')
            out.waiting{end+1} = ['stage 2: the seeding suspensions (seedingSuspensions, ' ...
                'seedingDocuments) are not rows: they read the source tables, their solutions ' ...
                'are material entities, which the writer keys by an owning session, and their ' ...
                'plans are formulations (above)'];
        end

        for mi = 1:numel(mOrder)
            mx = mParts(mOrder{mi});
            if ~isempty(mx.sheet) && ~isempty(mx.sheet.cells)
                mx.part.sheets = mx.sheet;
            end
            switch mx.kind
                case 'E'
                    E = addPart(E, mx.label, mx.part);
                case 'R'
                    R = addPart(R, mx.label, mx.part);
                case 'T'
                    T = addPart(T, mx.label, mx.part);
            end
        end

        function mPartOut = partOf(key, kind, label, kspec, columns, sheetName, sheetColumns, relation)
            % the part KEY (made on first use): entity, relation or
            % statement rows, with its one list sheet (none when '')
            if isKey(mParts, key)
                mPartOut = mParts(key);
                return;
            end
            if isempty(kspec)
                kspec = ndi.v2.writer.kindSpec('relation', relation);
            end
            mSh = [];
            if ~isempty(sheetName)
                mSh = newSheet(sheetName, sheetColumns);
            end
            mPartOut = struct('kind', kind, 'label', label, 'part', newPart(kspec, columns), 'sheet', mSh);
            mOrder{end+1} = key;
        end

        function waitOn(index, docId, why)
            stage = 'stage 2';
            if index >= mFirstStudyDoc
                stage = 'stage 3';
            end
            mWait(docId) = why;
            out.waiting{end+1} = [stage ': ' why];
            out.counts.waiting_metadata = out.counts.waiting_metadata + 1;
        end

        function mTxt = keyText(docId)
            % the spec key datasetMetadata built DOCID from
            if ~isKey(mKeyOf, docId)
                error('ndi:setup:conv:haley:metadataKey', ...
                    'A document datasetMetadata built (%s) has no spec key.', docId);
            end
            mTxt = mKeyOf(docId);
            if strcmp(mTxt, '#dataset')
                mTxt = mDatasetLocal;
            end
        end

        function mTxt = endText(docId)
            if isKey(mLocal, docId)
                mTxt = mLocal(docId);
            elseif isKey(mKeyOf, docId)
                mTxt = keyText(docId);
            else
                mTxt = docId;
            end
        end
    end

    function rowLabel = timeRow(q, relationLabel)
        % the label of the time_references row for the builder's time Q
        % (made on first use): its `value` transcribed leaf by leaf, as the
        % builder wrote it. A time with anything else (a frame, an origin,
        % an origin relation, a repeat, a clock tolerance) is not what stage
        % 6 builds, and is an error here, not dropped.
        for tOther = {'frame_id', 'origin_id', 'clock_owner_id'}
            if ~isempty(ndi.v2.edgeIds(q, tOther{1}))
                error('ndi:setup:conv:haley:timeShape', ...
                    '%s: its time has a %s; stage 6 times are bare date-times.', relationLabel, tOther{1});
            end
        end
        for tOther = {'origin_relation', 'repeat', 'clock_tolerance'}
            tv = ndi.v2.blockOf(q, 'time_reference', tOther{1}, []);
            if ~isEmptyLeaf(tv)
                error('ndi:setup:conv:haley:timeShape', ...
                    '%s: its time has a %s; stage 6 times are bare date-times.', relationLabel, tOther{1});
            end
        end
        [tPaths, tValues] = leaves(ndi.v2.blockOf(q, 'time_reference', 'value', struct()), 'value');
        if isempty(tPaths)
            error('ndi:setup:conv:haley:timeShape', '%s: its time has no reading.', relationLabel);
        end
        [tPaths, tOrder] = sort(tPaths);
        tValues = tValues(tOrder);
        tMissing = setdiff(tPaths, timeColumns);
        if ~isempty(tMissing)
            error('ndi:setup:conv:haley:timeColumn', ...
                '%s: the writer''s time row has no column %s.', relationLabel, strjoin(tMissing, ', '));
        end
        tReading = jsonencode(struct('paths', {tPaths}, 'values', {tValues}));
        if isKey(timeRowOf, tReading)
            rowLabel = timeRowOf(tReading);   % the same reading: one time
            return;
        end
        rowLabel = sprintf('time %d', timeRowOf.Count + 1);
        tStart = find(strcmp(tPaths, 'value.start.datetime'), 1);
        if ~isempty(tStart)
            rowLabel = sprintf('%s: %s', rowLabel, tValues{tStart});
        end
        tSetKey = strjoin(tPaths, ',');
        if isKey(timeParts, tSetKey)
            te = timeParts(tSetKey);
        else
            te = struct('label', sprintf('times (%s)', tSetKey), ...
                'part', newPart(timeSpec, [{'@row'}, tPaths]));
        end
        te.part = addRow(te.part, [{rowLabel}, tValues]);
        timeParts(tSetKey) = te;
        timeRowOf(tReading) = rowLabel;
    end

    function organismAssertions(id, strainKey, distributive)
        if ~isKey(strains, strainKey)
            out.skipped{end+1} = sprintf('%s: strain %s is not in the spec; no species or strain', ...
                id, strainKey);
            return;
        end
        st = strains(strainKey);
        if isKey(strainLocal, strainKey) || isKey(options.StrainIds, strainKey)
            % the subject is an instance of its strain; the species is the
            % strain's (decision #112, T17), not repeated here. A strain
            % written by this call (stage 2) is named by its
            % local_identifier, so the writer finds its id; else by the id
            % 'StrainIds' gives
            if isKey(strainLocal, strainKey)
                strainEnd = {'', strainLocal(strainKey), ''};
            else
                strainEnd = {options.StrainIds(strainKey), '', ''};
            end
            strainPart = addRow(strainPart, [{[id ' instance of ' strainKey], id, scopeOf(id)}, ...
                strainEnd, {flag(distributive)}]);
        else
            out.skipped{end+1} = sprintf('%s: no strain entity for %s; no strain recorded', ...
                id, strainKey);
            if isfield(st, 'species') && isstruct(st.species) && isfield(st.species, 'node') ...
                    && ~isempty(st.species.node)
                termAssertion(id, haleyTerm('species'), ...
                    struct('node', char(st.species.node), 'name', char(st.species.name)), distributive);
            end
        end
        if isfield(st, 'biological_sex') && ~isempty(st.biological_sex)
            sx = st.biological_sex;
            termAssertion(id, struct('node', 'PATO:0000047', 'name', 'biological sex'), ...
                struct('node', char(sx.node), 'name', char(sx.name)), distributive);
        end
    end

    function termAssertion(id, variable, value, distributive)
        node = char(variable.node);
        if isKey(termRows, node)
            e = termRows(node);
        else
            e = struct('variable', struct('node', node, 'name', char(variable.name)), ...
                'part', newPart(ndi.v2.writer.kindSpec('statement', 'assertion', 'term', ...
                'Variable', struct('node', node, 'name', char(variable.name))), ...
                {'@row', 'entity', 'entity_session', 'term.node', 'term.name', 'distributive'}));
        end
        e.part = addRow(e.part, {[id ': ' char(variable.name)], id, scopeOf(id), ...
            char(value.node), char(value.name), flag(distributive)});
        termRows(node) = e;
    end

    function logicalAssertion(id, variable, notes)
        % a false logical assertion: the plate is NOT what VARIABLE names
        label = [id ': ' char(variable.name)];
        logicalPart = addRow(logicalPart, {label, id, scopeOf(id), ...
            char(variable.node), char(variable.name), char(notes)});
        logicalValues = addSheetRow(logicalValues, {label, 1, 'false'});
    end

    function targetAssertion(id, name, value)
        % a design value (mm), stated as the subject's target, not measured
        if isnan(value) || value <= 0
            return;
        end
        v = haleyTerm(name);
        label = [id ': target ' name];
        lengthPart = addRow(lengthPart, {label, id, scopeOf(id), char(v.node), char(v.name), ...
            value, char(mm.node), char(mm.name)});
        lengthConditions = addSheetRow(lengthConditions, {label, 1, char(valueBasis.node), ...
            char(valueBasis.name), char(target.node), char(target.name)});
    end
end

% ---------------------------------------------------------------------------

function P = parts()
P = struct('label', {}, 'part', {});
end

function P = addPart(P, label, p)
if isempty(p.rows.cells)
    return;
end
P(end+1) = struct('label', label, 'part', p);
end

function L = partLegend(field, P)
% the part labels ndi.v2.batch gives (FIELD, or FIELD{k} when there are
% several), with what each part holds
L = cell(numel(P), 2);
for k = 1:numel(P)
    if numel(P) > 1
        L{k, 1} = sprintf('%s{%d}', field, k);
    else
        L{k, 1} = field;
    end
    L{k, 2} = P(k).label;
end
end

function c = finishParts(P)
c = cell(1, numel(P));
for k = 1:numel(P)
    p = P(k).part;
    item = struct('rows', p.rows, 'spec', p.spec);
    if ~isempty(p.sheets)
        item.sheets = p.sheets;
    end
    c{k} = item;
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

function t = textOf(T, column, k)
t = '';
if ismember(column, T.Properties.VariableNames)
    v = T.(column)(k);
    if iscell(v), v = v{1}; end
    if ~ismissing(string(v))
        t = char(string(v));
    end
end
end

function f = flag(tf)
f = '';
if tf
    f = 'true';
end
end

function [paths, values] = leaves(v, prefix)
% the leaves of struct V as dotted PATHS under PREFIX and their cell
% VALUES (text as text, a logical as 'true' / 'false', a number as itself);
% empty leaves are left out
paths = {};
values = {};
if isstruct(v) && isscalar(v)
    f = fieldnames(v);
    for k = 1:numel(f)
        [p, x] = leaves(v.(f{k}), [prefix '.' f{k}]);
        paths = [paths, p]; %#ok<AGROW>
        values = [values, x]; %#ok<AGROW>
    end
    return;
end
if isEmptyLeaf(v)
    return;
end
if isstring(v), v = char(v); end
if islogical(v) && isscalar(v)
    x = 'false';
    if v, x = 'true'; end
elseif ischar(v) || (isnumeric(v) && isscalar(v))
    x = v;
else
    error('ndi:setup:conv:haley:timeShape', 'The time leaf %s is not one value.', prefix);
end
paths = {prefix};
values = {x};
end

function tf = isEmptyLeaf(v)
tf = isempty(v) || (isstruct(v) && isscalar(v) && isempty(fieldnames(v))) || ...
    ((ischar(v) || isstring(v)) && strlength(strtrim(string(v))) == 0);
end

function id = oneEdge(p, name)
% the one target of edge NAME of document properties P
ids = ndi.v2.edgeIds(p, name);
if numel(ids) ~= 1
    error('ndi:setup:conv:haley:edge', 'Expected one %s edge, found %d.', name, numel(ids));
end
id = ids{1};
end

function [paths, values] = valueLeaves(v, prefix)
% the leaves of a value cell entry V as dotted PATHS under PREFIX and their
% cell VALUES (text as text, a logical as 'true' / 'false', a number as
% itself); empty leaves are left out. A leaf that is not one value is an
% error, not dropped.
paths = {};
values = {};
if isstruct(v) && isscalar(v)
    f = fieldnames(v);
    for k = 1:numel(f)
        [p, x] = valueLeaves(v.(f{k}), [prefix '.' f{k}]);
        paths = [paths, p]; %#ok<AGROW>
        values = [values, x]; %#ok<AGROW>
    end
    return;
end
if isEmptyLeaf(v)
    return;
end
if isstring(v), v = char(v); end
if islogical(v) && isscalar(v)
    x = 'false';
    if v, x = 'true'; end
elseif ischar(v) || (isnumeric(v) && isscalar(v))
    x = v;
else
    error('ndi:setup:conv:haley:valueShape', 'The value leaf %s is not one value.', prefix);
end
paths = {prefix};
values = {x};
end

function tf = isBlankList(v)
% no entries: empty, or one entry with no fields
tf = isempty(v) || (isstruct(v) && isscalar(v) && isempty(fieldnames(v)));
end
