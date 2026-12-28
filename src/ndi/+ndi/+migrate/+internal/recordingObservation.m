classdef recordingObservation
%RECORDINGOBSERVATION What a recording observation is: one definition for the
%   attribution step and the readers.
%
%   R = ndi.migrate.internal.recordingObservation;
%     R.kinds()                 the value kinds of a recording observation
%     R.isRecordingKind(S)      S (a document struct) is an `observation` of
%                               one of those kinds
%     R.hasSpikeTimesVariable(S) S is an `observation` of value kind `time`
%                               whose variable is GO:0001508 "action
%                               potential": a unit's spike train OR a
%                               probe's own spike-time recording
%     R.isUnitEntity(E)         E (an entity struct) is a sorted unit: its
%                               type is cell (CL:0000000) or Group
%                               (NCIT:C43359), by node
%     R.unitIds(STRUCTS)        the ids of the sorted units among STRUCTS (a
%                               containers.Map id -> true)
%     R.unitIdsInSession(S, IDS) the same for the documents IDS of session S
%                               (one search: by id, or R.unitQuery())
%     R.isSpikeTimes(S, UNITS)  S is a sorted unit's spike-time observation:
%                               the variable above AND its subject
%                               (`entity_id`) is one of UNITS
%     R.isStimulatorEvents(S)   S is an `observation` of value kind `time`
%                               whose variable is a stimulator event
%                               channel's ("display frame time"
%                               EMPTY:0000581, "display refresh time"
%                               EMPTY:0000582): about the stimulator
%     R.is(S, UNITS)            S is a recording observation: a recording
%                               kind, not a unit's spike times, and not a
%                               stimulator's events
%     R.query()                 an ndi.query for the observations of a
%                               recording kind (a superset of R.is: a search
%                               cannot leave out the spike times)
%     R.spikeVariableQuery()    an ndi.query for the observations with the
%                               spike-time variable (a superset of the units'
%                               spike times: the caller reads their subjects)
%
%   THE DECISIONS.
%     [recording attribution only for recordings] (Decided by Jess Haley,
%       2026-11-26, did-schema docs/plans/did_v2_go_forward_class_audit.md):
%       ndi.migrate.internal.recordingAttribution re-attributes only
%       recording observations; a probe's location (a `term` observation)
%       stays about the probe.
%     [probe subject read from recordings only] (Decided by Jess Haley,
%       2026-11-30, same document): when an element has no subject of its
%       own, ndi.vintage.elementFields (and ndi.vintage.prefetchElementFields)
%       reads the subject only from recording observations made with it,
%       the same set recordingAttribution uses. A sorted unit's spike-time
%       observation naming the probe as instrument does not count: it is
%       about the unit, not the animal (20211116's never-ingested n-trode
%       read its unit as its subject, end-to-end run 45846030741).
%     [spike times share one variable, the subject decides] (Jess Haley,
%       2026-11-30, same document): a sorted neuron's spike train and a
%       probe's own spike-time recording (the v1 probe-map `spikes` row)
%       both take the variable GO:0001508 "action potential"; they differ
%       by subject (the neuron vs the animal) and method. So a `time`
%       observation of GO:0001508 is a unit's train only when its subject
%       is a sorted unit; otherwise it is a recording. The variable alone
%       no longer tells them apart.
%
%     [presentation setup and events placed] (b) (Decided by Jess Haley,
%       2026-12-11, same document): "`stimevents` become observations about
%       the stimulator (the presentation's `instrument_id` device entity),
%       one per event channel", written by ndi.migrate.local's
%       resolveStimulatorEvents with the variables "display frame time" and
%       "display refresh time" ([terms owed by today's decisions] (4), (5)).
%       They are of value kind `time`, a recording kind, and name no
%       instrument, so without this they read as a recording ABOUT a probe:
%       on a direct stimulator recordingAttribution moved them onto the
%       animal (V_eta end-to-end run of NDI-matlab #1518 at a6ef3966,
%       testPresentationTimesAreReadFromTheFileInTheStore: entity the
%       subject, not the stimulator). The decision names what they are
%       about, so they are not recordings. Recognised by the two variable
%       nodes: Proposed (not decided).
%
%   THE KINDS are DID-matlab's: the `kinds` its isRecordingObservation reads
%   in did2.convert.epochMint and did2.convert.resolveEpochProbemap, the
%   mixins +migrators_j/private/jRecordingModality.m and localModality emit
%   (TestRecordingAttribution pins the list against both files).
%
%   THE SPIKE TIMES are DID-matlab's did2.convert.isSpikeTimesObservation:
%   an `observation` of value kind `time` whose variable is GO:0001508
%   "action potential" by node ([spike trains as epoch bodies], [spike train
%   variable], Jess Haley, 2026-10-21) AND whose subject is a sorted unit
%   ([spike times share one variable, the subject decides]).
%   jRecordingModality gives a `spikes` element the `time` kind, so the kind
%   alone does not tell a unit's train from a recording, and since the
%   probe-map `spikes` row writes GO:0001508 too, neither does the variable.
%   TestProbeSubjectFromRecordings checks the two definitions agree.
%
%   A SORTED UNIT is the entity DID-matlab's +migrators_j/element.m writes
%   for a v1 `spikes` element: type cell (a single unit) or Group (a
%   multi-unit), by the sorting run's label ([element types batch 1] ..
%   [element types batch 4], [sorter labels map]); the same two types
%   did2.convert.resolveEpochProbemap reads as a unit (unitTypeById).
%   UNITS is the set of their ids, so a subject whose entity is not in it
%   (an animal, a device, an id with no document) is not a unit.
%
%   See also ndi.migrate.internal.recordingAttribution,
%   ndi.vintage.elementFields, ndi.vintage.prefetchElementFields,
%   ndi.migrate.internal.epochSeriesBodies.

    methods (Static)
        function k = kinds()
            k = {'voltage', 'current', 'time', 'acceleration', 'temperature', 'intensity'};
        end

        function n = spikeTimesVariableNode()
            n = 'GO:0001508';
        end

        function tf = isRecordingKind(s)
            S = ndi.migrate.internal.etaShape;
            tf = strcmp(S.direction(s), 'observation') ...
                && any(strcmp(S.valueKind(s), ndi.migrate.internal.recordingObservation.kinds()));
        end

        function nodes = unitEntityTypeNodes()
            % the entity types of a sorted unit, by node: cell, Group
            nodes = {'CL:0000000', 'NCIT:C43359'};
        end

        function tf = hasSpikeTimesVariable(s)
            S = ndi.migrate.internal.etaShape;
            tf = false;
            if ~strcmp(S.direction(s), 'observation') || ~strcmp(S.valueKind(s), 'time')
                return;
            end
            v = S.variable(s);
            tf = isstruct(v) && isfield(v, 'node') && strcmpi(strtrim(char(v.node)), ...
                ndi.migrate.internal.recordingObservation.spikeTimesVariableNode());
        end

        function n = stimulatorEventVariableNodes()
            % "display frame time", "display refresh time"
            n = {'EMPTY:0000581', 'EMPTY:0000582'};
        end

        function tf = isStimulatorEvents(s)
            S = ndi.migrate.internal.etaShape;
            tf = false;
            if ~strcmp(S.direction(s), 'observation') || ~strcmp(S.valueKind(s), 'time')
                return;
            end
            v = S.variable(s);
            tf = isstruct(v) && isfield(v, 'node') && any(strcmpi(strtrim(char(v.node)), ...
                ndi.migrate.internal.recordingObservation.stimulatorEventVariableNodes()));
        end

        function tf = isUnitEntity(e)
            % an `entity` whose type is a sorted unit's, by node (a type
            % written with no node: by its registered name, cell or Group)
            tf = false;
            if ~isstruct(e) || ~isscalar(e) || ~strcmp(ndi.migrate.internal.etaShape.className(e), 'entity')
                return;
            end
            t = ndi.v2.blockOf(e, 'entity', 'type', []);   % either layout
            if isempty(t)
                return;
            end
            node = '';
            name = '';
            if isstruct(t) && isscalar(t)
                if isfield(t, 'node') && ~isempty(t.node); node = strtrim(char(t.node)); end
                if isfield(t, 'name') && ~isempty(t.name); name = strtrim(char(t.name)); end
            elseif ischar(t) || isstring(t)
                name = strtrim(char(t));
            end
            if ~isempty(node)
                tf = any(strcmpi(node, ndi.migrate.internal.recordingObservation.unitEntityTypeNodes()));
            else
                tf = any(strcmpi(name, {'cell', 'Group'}));
            end
        end

        function m = unitIds(structs)
            % the ids of the sorted units among STRUCTS (document structs)
            m = containers.Map('KeyType', 'char', 'ValueType', 'logical');
            for k = 1:numel(structs)
                e = structs{k};
                if ndi.migrate.internal.recordingObservation.isUnitEntity(e) ...
                        && ~isempty(ndi.document.idOf(e))
                    m(char(ndi.document.idOf(e))) = true;
                end
            end
        end

        function m = unitIdsInSession(S, ids)
            % the ids among IDS whose document in session S is a sorted
            % unit, in one search: up to 200 ids by id
            % (ndi.vintage.docsById), more as the session's entities of a
            % unit type (unitQuery)
            m = containers.Map('KeyType', 'char', 'ValueType', 'logical');
            ids = reshape(cellstr(ids), 1, []);
            ids = unique(ids(~cellfun(@isempty, ids)));
            if isempty(ids) || isempty(S)
                return;
            end
            want = containers.Map(ids, num2cell(true(1, numel(ids))));
            R = ndi.migrate.internal.recordingObservation;
            if numel(ids) <= 200
                byId = ndi.vintage.docsById(S, ids);
                found = values(byId);
                found = found(~cellfun(@isempty, found));
            else
                found = S.database_search(R.unitQuery());
            end
            for k = 1:numel(found)
                p = ndi.v2.props(found{k});
                if R.isUnitEntity(p) && ~isempty(ndi.document.idOf(p))
                    id = char(ndi.document.idOf(p));
                    if isKey(want, id)
                        m(id) = true;
                    end
                end
            end
        end

        function q = unitQuery()
            % the entities of a sorted unit's type (cell or Group), by node
            % or, written with no node, by name
            q = ndi.v2.classFieldQuery('entity', 'type.node', 'exact_string', 'CL:0000000', '') | ...
                ndi.v2.classFieldQuery('entity', 'type.node', 'exact_string', 'NCIT:C43359', '') | ...
                ndi.v2.classFieldQuery('entity', 'type.name', 'exact_string', 'cell', '') | ...
                ndi.v2.classFieldQuery('entity', 'type.name', 'exact_string', 'Group', '');
            q = ndi.query('', 'isa', 'entity', '') & q;
        end

        function tf = isSpikeTimes(s, units)
            % a sorted unit's spike-time observation: the spike-time
            % variable and a subject in UNITS (containers.Map id -> true)
            arguments
                s
                units containers.Map
            end
            tf = false;
            if ~ndi.migrate.internal.recordingObservation.hasSpikeTimesVariable(s)
                return;
            end
            about = ndi.migrate.internal.etaShape.aboutId(s);
            tf = ~isempty(about) && isKey(units, char(about));
        end

        function tf = is(s, units)
            arguments
                s
                units containers.Map
            end
            R = ndi.migrate.internal.recordingObservation;
            tf = R.isRecordingKind(s) && ~R.isSpikeTimes(s, units) ...
                && ~R.isStimulatorEvents(s);
        end

        function q = query()
            k = ndi.migrate.internal.recordingObservation.kinds();
            qs = cellfun(@(x) ndi.v2.statementQuery('observation', x), k, 'UniformOutput', false);
            q = ndi.v2.anyOf(qs);
        end

        function q = spikeVariableQuery()
            % the observations with the spike-time variable: the units'
            % spike times AND the probes' spike-time recordings (the
            % caller tells them apart by subject, unitIdsInSession)
            q = ndi.v2.statementQuery('observation', 'time') & ...
                ndi.v2.classFieldQuery('statement', 'variable.node', 'exact_string', ...
                    ndi.migrate.internal.recordingObservation.spikeTimesVariableNode(), '');
        end
    end
end
