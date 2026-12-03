classdef (Abstract) interaction < ndi.statement
    % ndi.interaction - a statement about something done to, with or about a subject
    %
    % The shared parent of ndi.observation, ndi.manipulation and
    % ndi.calculation: each happened at a time, by a method, possibly with an
    % instrument. It is abstract: ndi.statement.fromDocument always returns
    % one of the three.
    %
    % ndi.interaction Methods (beyond ndi.statement):
    %   time              - when: a struct array, one per time reference
    %   method            - the method, an ndi.term; method_name, its name
    %   method_parameters - table of the method's parameters
    %
    % The method is one block, `interaction.method: {term, parameters}`, or a
    % standalone `method` document named by the `method_id` edge (did-schema
    % #88, V_eta_method_plan.md); both read the same (ndi.v2.methodOf).
    %   instrument        - the instrument subject(s) (a cell array of ndi.entity)
    %   software          - the software entity (a cell array of ndi.entity)
    %
    % See also ndi.statement, ndi.v2.timeOf.

    methods
        function obj = interaction(container, doc)
            arguments
                container = []
                doc = []
            end
            obj = obj@ndi.statement(container, doc);
        end

        function t = time(obj)
            % TIME - when the statement holds, one struct per time reference
            %
            % T = TIME(OBJ) is a struct array (see ndi.v2.timeOf): kind,
            % start, end (datetime, UTC, NaT when it cannot be resolved),
            % offsets, relation, clock, referent_id, approximate, tolerance,
            % resolved_by. Empty when the statement has no time reference.
            % The time model (did-schema #449; [shared time for a moment in
            % its own right]) also allows an INLINE time, the interaction's
            % own `time_reference` block with its frame_id, origin_id and
            % clock_owner_id edges on the interaction: it is read as a
            % time_reference document would be.
            t = [];
            p = obj.document_properties();
            ids = ndi.v2.edgeIds(p, 'time_reference_id');
            for i = 1:numel(ids)
                d = ndi.v2.getDocument(obj.container_, ids{i});
                if isempty(d), continue; end
                r = ndi.v2.timeOf(obj.container_, d);
                if isempty(t), t = r; else, t(end+1) = r; end %#ok<AGROW>
            end
            inline = ndi.v2.blockOf(p, 'interaction', 'time_reference', []);
            if isempty(ids) && isstruct(inline) && ~isempty(inline)
                d = struct('document_class', struct('class_name', 'time_reference'), ...
                    'time_reference', inline(1), 'depends_on', inlineEdges(p));
                t = ndi.v2.timeOf(obj.container_, d);
            end
        end

        function m = method(obj)
            % METHOD - the method, an ndi.term; an empty ndi.term when none
            m = ndi.v2.methodOf(obj.container_, obj.document_properties(), 'interaction');
            m = ndi.term.fromStored(m.term);
        end

        function n = method_name(obj)
            % METHOD_NAME - the method's name ('' when none)
            n = ndi.v2.termName(obj.method());
        end

        function T = method_parameters(obj)
            % METHOD_PARAMETERS - table: variable, value, unit, source_unit
            %
            % One row per parameter of the statement's method (inline, or on
            % the `method` document its `method_id` names). VALUE is the
            % number in `unit` (the canonical unit), a count, a term's name,
            % or text; SOURCE_VALUE is the number as the source wrote it, in
            % SOURCE_UNIT ("" for any other form).
            m = ndi.v2.methodOf(obj.container_, obj.document_properties(), 'interaction');
            m = ndi.v2.entries(m.parameters);
            variable = strings(0, 1); value = cell(0, 1); unit = strings(0, 1);
            source_value = strings(0, 1); source_unit = strings(0, 1);
            for i = 1:numel(m)
                x = m{i};
                variable(end+1, 1) = string(ndi.v2.termName(fieldOf(x, 'variable'))); %#ok<AGROW>
                unit(end+1, 1) = string(ndi.v2.termName(fieldOf(x, 'unit'))); %#ok<AGROW>
                source_unit(end+1, 1) = string(ndi.v2.termName(fieldOf(x, 'source_unit'))); %#ok<AGROW>
                [v, sv] = ndi.v2.entryValue(x);
                value{end+1, 1} = v; %#ok<AGROW>
                source_value(end+1, 1) = sv; %#ok<AGROW>
            end
            T = table(variable, value, unit, source_value, source_unit);
        end

        function s = instrument(obj)
            % INSTRUMENT - the instrument subject(s), a cell array of ndi.entity
            s = obj.entitiesAt('instrument_id');
        end

        function s = software(obj)
            % SOFTWARE - the software entity(s), a cell array of ndi.entity
            s = obj.entitiesAt('software_id');
        end
    end

    methods (Access = protected)
        function e = entitiesAt(obj, edge)
            arguments
                obj (1,1) ndi.interaction
                edge {mustBeText}
            end
            e = {};
            ids = ndi.v2.edgeIds(obj.document_properties(), edge);
            for i = 1:numel(ids)
                d = ndi.v2.getDocument(obj.container_, ids{i});
                if ~isempty(d)
                    e{end+1} = ndi.entity.fromDocument(obj.container_, d); %#ok<AGROW>
                end
            end
        end
    end
end

function v = fieldOf(s, name)
arguments
    s
    name {mustBeText}
end
v = [];
if isstruct(s) && isfield(s, name), v = s.(name); end
end

function e = inlineEdges(p)
% the interaction's edges an inline time names: frame_id, origin_id,
% clock_owner_id
e = struct('name', {}, 'value', {});
for n = {'frame_id', 'origin_id', 'clock_owner_id'}
    for id = ndi.v2.edgeIds(p, n{1})
        e(end+1) = struct('name', n{1}, 'value', id{1}); %#ok<AGROW>
    end
end
end
