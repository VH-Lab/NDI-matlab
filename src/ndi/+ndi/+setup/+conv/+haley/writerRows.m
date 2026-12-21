function [rows, out] = writerRows(sessions, S, options)
%WRITERROWS Stages 3, 4 and 7 (Haley) as rows of the v2 writer.
%
%   [ROWS, OUT] = ndi.setup.conv.haley.writerRows(SESSIONS, S) turns the
%   session table SESSIONS (ndi.setup.conv.haley.sessionList) and the
%   subject table S (ndi.setup.conv.haley.subjectList) into the rows of one
%   ndi.v2.batch call: the sessions, the subjects, the "participates in"
%   relation that places each subject in its session, and the stage 7
%   assertions about the subjects. ROWS is the ndi.v2.batch input (fields
%   `entities`, `relations`, `statements`: cell arrays of parts, each
%   `rows` (a sheet), `spec` and, for statements with conditions, `sheets`).
%   Nothing is written here.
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
%                  strain where 'StrainIds' names the strain's document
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
%   Not in this slice (VH-Lab/NDI-matlab#1463): the studies and the
%   sessions' isPartOf, the subjects' relations to each other (stage 6), the
%   acquisition, manipulations, observations, calculations, encounters,
%   density and the dataset metadata (stages 2, 5, 8-13).
%
%   Options:
%     'Strains'          the spec's `strains` entries (as assertionDocuments)
%     'StrainIds'        containers.Map, strain key -> the strain document's
%                        id (stage 2); a strain with none gets the species
%                        stated on the subject instead, as assertionDocuments
%     'IncludeSessions'  default true: write the session entities too.
%                        false when the sessions are already in the database
%                        (written another way): the subjects' relations then
%                        name them by local_identifier
%
%   OUT: counts (rows per kind), skipped (cellstr: a row not made, and why),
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
end

out = struct('counts', struct('sessions', 0, 'subjects', 0, 'participates_in', 0, ...
    'instance_of', 0, 'term', 0, 'logical', 0, 'length', 0), 'skipped', {{}}, 'parts', {cell(0, 2)});
known = sessions.local_identifier;
inSession = ismember(S.session, known);
for k = find(~inSession)'
    out.skipped{end+1} = sprintf('%s: its session %s is not among SESSIONS', ...
        S.local_identifier{k}, S.session{k});
end
S = S(inSession, :);

strains = containers.Map();
list = options.Strains;
if isstruct(list), list = num2cell(list); end
for k = 1:numel(list)
    strains(list{k}.key) = list{k};
end

E = parts();      % entity parts
R = parts();      % relation parts
T = parts();      % statement parts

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
    {'@row', 'child', 'child_session', 'parent_id', 'distributive'});
logicalPart = newPart(ndi.v2.writer.kindSpec('statement', 'assertion', 'logical'), ...
    {'@row', 'entity', 'entity_session', 'variable.node', 'variable.name', 'logical.logical', 'notes'});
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
R = addPart(R, 'instance of', strainPart);
out.counts.instance_of = size(strainPart.rows.cells, 1);
nodes = termRows.keys;
for k = 1:numel(nodes)
    e = termRows(nodes{k});
    T = addPart(T, ['term: ' e.variable.name], e.part);
    out.counts.term = out.counts.term + size(e.part.rows.cells, 1);
end
T = addPart(T, 'logical', logicalPart);
out.counts.logical = size(logicalPart.rows.cells, 1);
lengthPart.sheets = lengthConditions;
T = addPart(T, 'length', lengthPart);
out.counts.length = size(lengthPart.rows.cells, 1);

rows = struct();
rows.entities = finishParts(E);
rows.relations = finishParts(R);
rows.statements = finishParts(T);
out.parts = [partLegend('entities', E); partLegend('relations', R); partLegend('statements', T)];

    function s = scopeOf(id)
        % the owning session, for a subject keyed by its session; '' for one
        % keyed by the dataset (an organism)
        s = '';
        if ~datasetKeyed(id)
            s = sessionOf(id);
        end
    end

    function organismAssertions(id, strainKey, distributive)
        if ~isKey(strains, strainKey)
            out.skipped{end+1} = sprintf('%s: strain %s is not in the spec; no species or strain', ...
                id, strainKey);
            return;
        end
        st = strains(strainKey);
        if isKey(options.StrainIds, strainKey)
            % the subject is an instance of its strain; the species is the
            % strain's (decision #112, T17), not repeated here
            strainPart = addRow(strainPart, {[id ' instance of ' strainKey], id, scopeOf(id), ...
                options.StrainIds(strainKey), flag(distributive)});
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
        logicalPart = addRow(logicalPart, {[id ': ' char(variable.name)], id, scopeOf(id), ...
            char(variable.node), char(variable.name), 'false', char(notes)});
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
