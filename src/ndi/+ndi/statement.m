classdef statement
    % ndi.statement - something stated about a subject
    %
    % A v2 dataset is a set of statements about subjects: a worm's speed
    % (calculated), a plate's temperature (manipulated), a recording
    % (observed), a patch's strain (asserted). An ndi.statement is a read-only
    % view of one statement document, with the session or dataset it was
    % read from. It comes back as the right child:
    %
    %   ndi.statement
    %   |-- ndi.assertion        (species, strain, exclusion: no time or method)
    %   `-- ndi.interaction      (time, method, instrument)
    %       |-- ndi.observation
    %       |-- ndi.manipulation  (formulation, for a dose)
    %       `-- ndi.calculation   (inputs, software)
    %
    % READ THROUGH THE DATASET. A statement's software, formulation,
    % strain and instruments are stored with the dataset, and an
    % ndi.session searches only its own documents, so a statement read
    % through a session cannot reach them (software() and formulation()
    % come back empty). Read through the ndi.dataset, which reaches every
    % document; find things in a session first if that is quicker, then
    % re-read them through the dataset with fromDocument:
    %
    %   ds = ndi.dataset.dir(datasetPath);
    %   w = ndi.entity.search(ds, {'LocalIdentifier', 'concentration_worm0012'});
    %   st = w{1}.statements('Variable', 'midpoint speed');
    %   v = st{1}.value();          % an ndi.value
    %   speed = double(v);          % metres per second, by video frame
    %   v.axes()                    % what each dimension indexes
    %   v.covariates()              % what is known along them
    %
    % ndi.statement Methods:
    %   kind, document, document_properties, document_id
    %   subject        - the ndi.entity the statement is about
    %   variable       - the variable, an ndi.term; variable_name, its name
    %   value          - an ndi.value (decoded from its body when stored there)
    %   raw_value      - the inline value exactly as stored
    %   composite      - the value's composite class, e.g. 'velocity'
    %   axes           - table of the value's dimensions
    %   covariates     - table of the value's covariates
    %   conditions     - table of the conditions it holds under
    %   notes          - text
    %   bodies         - the data-body documents holding the value
    %   about, via     - the subject it was asked for, and how it holds of it
    %   isOpen         - passed as context through a stay with no end yet
    %   summary        - a table, one row per statement (ndi.summary for a cell)
    %   fromDocument, search - (static) make statements
    %   template, create, preview, retract - (static) write statements with
    %                        the v2 batch writer ([v2 writer design];
    %                        ndi.v2.writer.run)
    %
    % See also ndi.entity, ndi.value, ndi.interaction.

    properties (SetAccess = protected, GetAccess = public, Hidden)
        statement_document_ = []   % the ndi.document this statement reads
        container_ = []            % the ndi.session or ndi.dataset it was read from
        about_ = ''                % the subject it was asked for (ndi.entity/statements)
        via_ = ''                  % how it holds of that subject ('own', 'member_of', ...)
        open_ = false              % reached through an open stay (see isOpen)
    end

    methods
        function obj = statement(container, doc)
            % STATEMENT - a statement for DOC, read from CONTAINER
            %
            % Use ndi.statement.fromDocument, which returns the right child.
            arguments
                container = []
                doc = []
            end
            if nargin == 0
                return;
            end
            obj.container_ = container;
            obj.statement_document_ = doc;
        end

        function id = about(obj)
            % ABOUT - the document id of the subject this statement was asked for
            %
            % A statement read through ndi.entity/statements is about the
            % subject it was asked for, which may not be its own subject (a
            % cohort's strain, read for one of its worms). '' when the
            % statement was not read for a subject; its own subject's id is
            % then what it is about (see VIA).
            id = obj.about_;
            if isempty(id)
                ids = ndi.v2.edgeIds(obj.document_properties(), 'entity_id');
                if ~isempty(ids), id = ids{1}; end
            end
        end

        function v = via(obj)
            % VIA - how the statement holds of the subject it was asked for
            %
            % 'own' (stated about it), 'member_of' (stated about a group it
            % belongs to, distributively), 'part_of', 'sample_of', ... (an
            % assertion about a whole it is part or a sample of), or a path
            % such as 'member_of > part_of'.
            v = obj.via_;
            if isempty(v), v = 'own'; end
        end

        function tf = isOpen(obj)
            % ISOPEN - was the statement passed through an open stay?
            %
            % True when the statement was read as context (ndi.entity/
            % statements with 'context', true) through a stay in a container
            % that has a start and no end yet. Such a stay holds from its
            % start up to the time it is read, so what it passes may stop
            % holding once its end is written ([an open stay passes
            % context], Jess Haley, 2026-12-27; did-schema
            % did_v2_go_forward_class_audit.md). False otherwise.
            tf = obj.open_;
        end

        function T = summary(obj)
            % SUMMARY - one table row per statement
            %
            % T = SUMMARY(S) for a statement or an array of one class; for a
            % cell array of statements of any kind use ndi.summary. Columns:
            %   subject     the subject it is about (see ABOUT)
            %   kind        assertion, observation, manipulation, calculation
            %   class       the document class, e.g. 'temperature_manipulation'
            %   variable, variable_node, method, method_node, value,
            %   value_node  each term's name and its ontology node ('' when it
            %               has none yet, or the value is not a term); a value
            %               of several numbers is '(array)', one kept in a data
            %               body '(data body)'
            %   unit
            %   start, end  its time, the first of several references, shown
            %               in the zone it was recorded in when every row
            %               shares one (else UTC); NaT when it has none or it
            %               cannot be resolved
            %   timezone    the zone each time was recorded in
            %   stated_on   the subject it was stated about
            %   via         how it holds of SUBJECT (see VIA)
            %   id          the statement document's id
            T = ndi.statement.summaryOf(num2cell(obj));
        end

        function obj = withContext(obj, aboutId, via, open)
            % WITHCONTEXT - (internal) the same statement, read for subject ABOUTID by VIA
            %
            % OPEN (default false): reached through an open stay (isOpen).
            arguments
                obj
                aboutId char
                via char
                open (1,1) logical = false
            end
            obj.about_ = char(aboutId);
            obj.via_ = char(via);
            obj.open_ = open;
        end

        function d = document(obj)
            % DOCUMENT - the statement's ndi.document
            d = obj.statement_document_;
        end

        function p = document_properties(obj)
            % DOCUMENT_PROPERTIES - the statement document's properties (a struct)
            p = ndi.v2.props(obj.statement_document_);
        end

        function id = document_id(obj)
            % DOCUMENT_ID - the statement document's base.id
            p = obj.document_properties();
            id = did2.document.idOf(p);
        end

        function k = kind(obj)
            % KIND - the statement's document class, e.g. 'velocity_calculation'
            p = obj.document_properties();
            k = char(p.document_class.class_name);
        end

        function s = subject(obj)
            % SUBJECT - the entity this statement is about ([] when not found):
            % an ndi.entity (a statement may
            % be about any entity since 2026-10-08). The same as ENTITY.
            s = obj.entity();
        end

        function s = entity(obj)
            % ENTITY - the entity this statement is about ([] when not found)
            s = [];
            ids = ndi.v2.edgeIds(obj.document_properties(), 'entity_id');
            if isempty(ids), return; end
            d = ndi.v2.getDocument(obj.container_, ids{1});
            if ~isempty(d)
                s = ndi.entity.fromDocument(obj.container_, d);
            end
        end

        function t = variable(obj)
            % VARIABLE - the statement's variable, an ndi.term (t.node, t.name,
            % t.definition(), ...); an empty ndi.term when it has none
            t = ndi.term.fromStored(ndi.v2.blockOf(obj.document_properties(), 'statement', 'variable', []));
        end

        function n = variable_name(obj)
            % VARIABLE_NAME - the variable's name (its node when it has no name)
            n = ndi.v2.termName(obj.variable());
        end

        function c = composite(obj)
            % COMPOSITE - the class that holds the value, e.g. 'velocity', 'term'
            %
            % The class in the statement's chain whose own superclass is
            % data_type ('' when there is none).
            c = '';
            p = obj.document_properties();
            chain = ndi.v2.classChain(p);
            for i = 1:numel(chain)
                if any(strcmp(ndi.v2.directParents(chain{i}), 'value'))
                    c = chain{i};
                    return;
                end
            end
        end

        function v = raw_value(obj)
            % RAW_VALUE - the inline value exactly as stored ([] when in a body)
            v = [];
            c = obj.composite();
            if ~isempty(c)
                % `value`, or the cell named for its kind (either layout)
                v = ndi.v2.valueCell(obj.document_properties(), c, []);
            end
        end

        function v = value(obj)
            % VALUE - the statement's value, an ndi.value
            %
            % Inline, or read from the statement's data body: a sampled body
            % is decoded into an array (its datum type, byte order and keys);
            % an opaque body (a video, an image file) gives its file paths.
            p = obj.document_properties();
            c = obj.composite();
            % value.data_type since 2026-10-08, value.datum_type before
            dt = char(ndi.v2.blockOf(p, 'value', 'data_type', ndi.v2.blockOf(p, 'value', 'datum_type', '')));
            ids = ndi.v2.edgeIds(p, 'value_id');
            if isempty(c) && ~isempty(ids)
                % the value is a document of its own (a shared item, a model fit)
                d = ndi.v2.getDocument(obj.container_, ids{1});
                if isempty(d)
                    error('ndi:statement:noValue', 'Statement %s names value %s, which is not in this %s.', ...
                        obj.document_id(), ids{1}, class(obj.container_));
                end
                q = ndi.v2.props(d);
                k = char(q.document_class.class_name);
                v = ndi.value(k, ndi.v2.valueCell(q, k, []), ...
                    'Dimensions', ndi.v2.blockOf(q, 'data', 'dimensions', []), ...
                    'Covariates', ndi.v2.blockOf(q, 'data', 'covariates', []));
                return;
            end
            if ~ndi.v2.isExternal(p)   % `external`, or `data_body` (did-schema main)
                v = ndi.value(c, obj.raw_value(), ...
                    'Dimensions', ndi.v2.blockOf(p, 'data', 'dimensions', []), ...
                    'Covariates', ndi.v2.blockOf(p, 'data', 'covariates', []), ...
                    'DatumType', dt);
                return;
            end
            b = obj.bodies();
            if isempty(b)
                error('ndi:statement:noBody', ['Statement %s keeps its value in a data body, ' ...
                    'and no body pointing at it was found in this %s.'], obj.document_id(), ...
                    class(obj.container_));
            end
            bp = ndi.v2.props(b{1});
            % the dimensions are the statement's; a body that states its own
            % is the fallback. Covariates: the statement's and the body's.
            dims = ndi.v2.blockOf(p, 'data', 'dimensions', []);
            if isempty(dims), dims = ndi.v2.blockOf(bp, 'data', 'dimensions', []); end
            covs = [ndi.v2.entries(ndi.v2.blockOf(p, 'data', 'covariates', [])), ...
                ndi.v2.entries(ndi.v2.blockOf(bp, 'data', 'covariates', []))];
            axesArgs = {'Dimensions', dims, 'Covariates', covs};
            if any(strcmp(ndi.v2.classChain(bp), 'sampled_body'))
                vals = ndi.v2.readBody(obj.container_, b{1}, dt, dims);
                v = ndi.value(c, obj.raw_value(), 'Data', vals, axesArgs{:}, 'DatumType', dt);
            else
                files = {};
                for i = 1:numel(b)
                    q = ndi.v2.props(b{i});
                    fi = [];
                    if isfield(q, 'files') && isfield(q.files, 'file_info'), fi = q.files.file_info; end
                    for j = 1:numel(fi)
                        [tf, f] = obj.container_.database_existbinarydoc(did2.document.idOf(q), char(fi(j).name));
                        if tf, files{end+1} = f; end %#ok<AGROW>
                    end
                end
                v = ndi.value(c, obj.raw_value(), 'Files', files, axesArgs{:}, 'DatumType', dt);
            end
        end

        function b = bodies(obj)
            % BODIES - the data-body documents holding this statement's value (a cell array)
            b = obj.container_.database_search(ndi.query('', 'isa', 'data_body', '') & ...
                ndi.query('', 'depends_on', 'owner_id', obj.document_id()));
        end

        function T = axes(obj)
            % AXES - table of the value's dimensions: dimension, term, n,
            % unit, coordinates, covariates (see ndi.v2.axesTable)
            p = obj.document_properties();
            T = ndi.v2.axesTable(ndi.v2.blockOf(p, 'data', 'dimensions', []), ...
                ndi.v2.blockOf(p, 'data', 'covariates', []));
        end

        function T = covariates(obj)
            % COVARIATES - table of the value's covariates: variable, along,
            % form, unit, values (see ndi.v2.covariatesTable)
            p = obj.document_properties();
            T = ndi.v2.covariatesTable(ndi.v2.blockOf(p, 'data', 'covariates', []), ...
                ndi.v2.blockOf(p, 'data', 'dimensions', []));
        end

        function T = conditions(obj)
            % CONDITIONS - table of the conditions the statement holds under
            %
            % One row per condition: variable, value (a number in `unit`, a
            % count, a term's name, or text), unit, source_value (the number
            % as the source wrote it, "" otherwise), source_unit (the unit's
            % name where the schema stores it as a term).
            c = ndi.v2.blockOf(obj.document_properties(), 'statement', 'conditions', []);
            c = ndi.v2.entries(c);
            variable = strings(0, 1); value = cell(0, 1); unit = strings(0, 1);
            source_value = strings(0, 1); source_unit = strings(0, 1);
            for i = 1:numel(c)
                x = c{i};
                variable(end+1, 1) = string(ndi.v2.termName(fieldOr(x, 'variable', ''))); %#ok<AGROW>
                unit(end+1, 1) = string(ndi.v2.termName(fieldOr(x, 'unit', ''))); %#ok<AGROW>
                source_unit(end+1, 1) = string(ndi.v2.termName(fieldOr(x, 'source_unit', ''))); %#ok<AGROW>
                [v, sv] = ndi.v2.entryValue(x);
                value{end+1, 1} = v; %#ok<AGROW>
                source_value(end+1, 1) = sv; %#ok<AGROW>
            end
            T = table(variable, value, unit, source_value, source_unit);
        end

        function tf = distributive(obj)
            % DISTRIBUTIVE - true when the statement, made about a group,
            % holds of each of the group's members (subject_statement.distributive)
            d = ndi.v2.blockOf(obj.document_properties(), 'statement', 'distributive', false);
            tf = ~isempty(d) && logical(d(1));
        end

        function n = notes(obj)
            % NOTES - the statement's notes ('' when none)
            n = char(ndi.v2.blockOf(obj.document_properties(), 'interaction', 'notes', ''));
        end
    end

    methods (Static)
        % ---- writing ([v2 writer design], Jess Haley, 2026-12-18) ----
        % Treatments and measurements are statements written through the
        % statement template (a treatment is a manipulation, a measurement
        % an observation, or an assertion when it has no time).

        function [T, info] = template(direction, valueKind, varargin)
            % TEMPLATE - an empty table of statement rows of one direction and value kind
            %
            % [T, INFO] = ndi.statement.template(DIRECTION, VALUEKIND, 'Variable', V)
            % DIRECTION: 'assertion', 'observation', 'manipulation',
            % 'calculation' or a named calculator; VALUEKIND: 'mass',
            % 'term', 'dose', ... 'Variable' fixes the variable (then not a
            % column) and narrows a term value to the binding's closed
            % list. The value's canonical number (mass.grams) may be left
            % blank: it is derived from source_numeric and source_unit. A
            % row attaches a file with @file and @format (copied into the
            % database), or @location and @format (recorded where it is). See
            % ndi.v2.writer.template.
            if nargin < 2
                valueKind = '';
            end
            [T, info] = ndi.v2.writer.template(ndi.v2.writer.kindSpec('statement', direction, valueKind, varargin{:}));
        end

        function report = create(where, rows, varargin)
            % CREATE - write statement rows: create, or a new version where content changed
            %
            % REPORT = ndi.statement.create(WHERE, T, ...) writes one
            % statement per row, keyed by entity + variable + method + time
            % + conditions + the value's identifying edges ([a statement
            % key includes its conditions and value links], Jess Haley,
            % 2026-12-20); a calculation's key adds its inputs (input_id, a
            % set unless the class orders them) and its method's
            % parameters ([a calculation key includes its inputs and
            % parameters], Jess Haley, 2026-12-27). Options as
            % ndi.entity.create, with 'Direction',
            % 'ValueKind', 'Variable' for rows not made by a template.
            report = ndi.v2.writer.call('statement', 'create', where, rows, varargin{:});
        end

        function report = preview(where, rows, varargin)
            % PREVIEW - what CREATE would do, with nothing written (a dry run)
            report = ndi.v2.writer.call('statement', 'preview', where, rows, varargin{:});
        end

        function report = retract(where, rows, varargin)
            % RETRACT - withdraw statements, with a reason; they are not deleted
            report = ndi.v2.writer.call('statement', 'retract', where, rows, varargin{:});
        end

        function T = summaryOf(statements)
            % SUMMARYOF - the summary table of a cell array of statements (see SUMMARY)
            arguments
                statements cell
            end
            n = numel(statements);
            subject = strings(n, 1); kind = strings(n, 1); class = strings(n, 1);
            variable = strings(n, 1); method = strings(n, 1); value = strings(n, 1);
            variable_node = strings(n, 1); method_node = strings(n, 1); value_node = strings(n, 1);
            unit = strings(n, 1); stated_on = strings(n, 1); via = strings(n, 1); id = strings(n, 1);
            timezone = strings(n, 1);
            start = NaT(n, 1, 'TimeZone', 'UTC'); stop = NaT(n, 1, 'TimeZone', 'UTC');
            columns = {'subject', 'kind', 'class', 'variable', 'variable_node', 'method', 'method_node', ...
                'value', 'value_node', 'unit', 'start', 'end', 'timezone', 'stated_on', 'via', 'id'};
            if n == 0
                T = table(subject, kind, class, variable, variable_node, method, method_node, value, ...
                    value_node, unit, start, stop, timezone, stated_on, via, id, 'VariableNames', columns);
                return;
            end
            container = statements{1}.container_;
            cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            refs = cell(n, 1); own = cell(n, 1);
            for i = 1:n
                st = statements{i};
                p = st.document_properties();
                chain = ndi.v2.classChain(p);
                kinds = {'assertion', 'observation', 'manipulation', 'calculation'};
                k = find(ismember(kinds, chain), 1);
                if ~isempty(k), kind(i) = string(kinds{k}); else, kind(i) = "statement"; end
                class(i) = string(p.document_class.class_name);
                vr = ndi.v2.blockOf(p, 'statement', 'variable', '');
                variable(i) = string(ndi.v2.termName(vr)); variable_node(i) = string(nodeOf(vr));
                mr = ndi.v2.methodOf(st.container_, p, 'interaction');   % inline, or by method_id
                method(i) = string(ndi.v2.termName(mr.term)); method_node(i) = string(nodeOf(mr.term));
                [vk, vv, vt, vu] = ndi.v2.statementValue(p);
                if strcmp(vk, 'term'), value_node(i) = string(nodeOf(vv)); end
                if strcmp(vk, 'none') && ndi.v2.isExternal(p)
                    vt = '(data body)';
                elseif strcmp(vk, 'none')
                    c = st.composite();
                    if ~isempty(c) && numel(ndi.v2.valueCell(p, c, [])) > 1
                        vt = '(array)';          % several values inline, e.g. one per encounter
                    end
                end
                value(i) = string(vt); unit(i) = string(vu);
                o = ndi.v2.edgeIds(p, 'entity_id');
                if isempty(o), o = {''}; end
                own{i} = o{1};
                via(i) = string(st.via());
                id(i) = string(did2.document.idOf(p));
                refs{i} = ndi.v2.edgeIds(p, 'time_reference_id');
            end
            allRefs = unique([refs{:}]);
            if ~isempty(allRefs)
                times = ndi.v2.timesOf(container, allRefs, cache);
                for i = 1:n
                    for r = 1:numel(refs{i})
                        if ~isKey(times, refs{i}{r}), continue; end
                        t = times(refs{i}{r});
                        if ~isnat(t.start)
                            start(i) = t.start; stop(i) = t.end;
                            timezone(i) = string(t.timezone);
                            break;
                        end
                    end
                end
            end
            aboutIds = cellfun(@(s) s.about(), statements, 'UniformOutput', false);
            ids = unique([reshape(aboutIds, 1, []), reshape(own, 1, [])]);
            ids = ids(~cellfun(@isempty, ids));
            names = containers.Map('KeyType', 'char', 'ValueType', 'char');
            if ~isempty(ids)
                ents = ndi.entity.fetchMany(container, ids);
                for e = 1:numel(ents), names(ents{e}.document_id) = char(ents{e}.name); end
            end
            nameOf = @(x) string(ifKey(names, x));
            for i = 1:n
                subject(i) = nameOf(aboutIds{i});
                stated_on(i) = nameOf(own{i});
            end
            zones = unique(timezone(timezone ~= ""));
            if isscalar(zones)
                try
                    start.TimeZone = char(zones); stop.TimeZone = char(zones);
                catch
                end
            end
            T = table(subject, kind, class, variable, variable_node, method, method_node, value, ...
                value_node, unit, start, stop, timezone, stated_on, via, id, 'VariableNames', columns);
        end

        function obj = fromDocument(container, doc)
            % FROMDOCUMENT - the right statement object for a statement document
            %
            % OBJ = ndi.statement.fromDocument(CONTAINER, DOC): an
            % ndi.observation, ndi.manipulation, ndi.calculation or
            % ndi.assertion by the document's class chain (never a list of
            % leaf classes, so a new leaf needs no code), else an
            % ndi.statement. DOC may be an ndi.document or an id.
            arguments
                container
                doc
            end
            if ischar(doc) || isstring(doc)
                d = ndi.v2.getDocument(container, char(doc));
                if isempty(d)
                    error('ndi:statement:notFound', 'No document %s in this %s.', char(doc), class(container));
                end
                doc = d;
            end
            chain = ndi.v2.classChain(ndi.v2.props(doc));
            if any(strcmp(chain, 'observation'))
                obj = ndi.observation(container, doc);
            elseif any(strcmp(chain, 'manipulation'))
                obj = ndi.manipulation(container, doc);
            elseif any(strcmp(chain, 'calculation'))
                obj = ndi.calculation(container, doc);
            elseif any(strcmp(chain, 'assertion'))
                obj = ndi.assertion(container, doc);
            else
                obj = ndi.statement(container, doc);
            end
        end

        function [s, info] = search(container, options)
            % SEARCH - the statements in a session or dataset
            %
            % S = ndi.statement.search(CONTAINER, ...) returns a cell array.
            % [S, INFO] = ... also returns what was read and kept (below).
            % Filters:
            %   'Subject'   an ndi.entity (or an entity document id)
            %   'Variable'  the variable's name, e.g. 'midpoint speed', or its node
            %   'Class'     'observation', 'manipulation', 'calculation',
            %               'assertion', 'interaction', or a document class
            %               (e.g. 'velocity_calculation')
            %   'Method'    the method's name, e.g. 'tracking by WormLab', or its node:
            %               the inline method, or the shared `method` document
            %               the statement names by `method_id` (did-schema #88)
            % A name is matched ignoring case, a node by its CURIE key
            % (ndi.v2.termQuery). The variable and the method are first
            % resolved through DID-schema's term registry
            % (ndi.v2.resolveTerm; [entity search resolves a term through
            % the registry], Jess Haley, 2026-11-30; NDI-matlab#1332): a
            % registered node, an `equivalent` node, a registered name or a
            % `synonyms` entry is searched as given AND as the registered
            % node AND each of its equivalents (and the row's name and
            % synonyms), so a statement still holding
            % an old node is found; an unregistered one is searched as
            % given. When nothing matches, the variable and
            % method are widened by the registered terms that go by them, a
            % label or a synonym (ndi.v2.synonymNodes; tenet T19): 'meter'
            % finds metre.
            %
            % By what was asserted of the subject's CONTAINERS (V_eta tenet
            % T17, "an assertion about a container stays on the container":
            % a plate's exclusion is not its worms', so an analysis asks the
            % containers, in one call):
            %   'ContainerAssertion'     a description of a container, as
            %       ndi.entity.search takes one, e.g. {'inclusion in
            %       analysis', false}: keep only statements whose subject was
            %       contained_in such a container while the statement held
            %   'NotContainerAssertion'  the same description: drop those
            %       statements (keep the rest), e.g. every worm's tracks
            %       except those on plates excluded from analysis
            % The containers are what ndi.entity.search(CONTAINER, DESC,
            % 'inherited', false, 'strict', false) finds; the subject's own
            % stays, a distributive stay of a group it is member_of, and
            % nested containers count, each only while it overlaps the
            % statement's time (ndi.v2.containersDuring). Undecidable means
            % not in (T17): a statement or stay whose times cannot be compared
            % reaches no container, so it is dropped by 'ContainerAssertion'
            % and kept by 'NotContainerAssertion', and INFO counts it.
            %
            % INFO (the denominator first): read (statements the other
            % filters found), containers (containers matching the
            % description; NaN when none was given), kept, dropped,
            % undecided (statements with a stay or time that could not be
            % compared), open (statements one of whose containers was
            % reached through an open stay, one with a start and no end
            % yet, counted up to the time of the search: [an open stay
            % passes context], Jess Haley, 2026-12-27; NaN when no
            % container filter was given), terms (what the variable and
            % method were matched as: ndi.v2.resolveTerm's struct array, e.g. a report
            % '"NCIm:CL1445492" matched as CHEBI:757169 carbogen (its
            % equivalent); ...'). With INFO asked for, also what was not
            % searched ([search reports the carried v1 it did not search],
            % Jess Haley, 2026-11-30; ndi.v2.carriedV1Census, one query):
            % searched (v2 documents; NaN not measured), not_searched
            % (struct array: class, count of documents carried whole as v1),
            % not_searched_total, coverage (the line, e.g. 'searched 12 v2
            % documents; not searched: 0 carried v1 documents (none in this
            % session)'), matched (the statements returned) and counts
            % ('4 v2 matched, 0 carried v1 not searched'; [search counts by
            % layout built in NDI search], Jess Haley, 2026-12-02;
            % ndi.v2.matchedCounts).
            arguments
                container
                options.Subject = []
                options.Variable (1,:) char = ''
                options.Class (1,:) char = ''
                options.Method (1,:) char = ''
                options.ContainerAssertion cell = {}
                options.NotContainerAssertion cell = {}
            end
            if ~isempty(options.ContainerAssertion) && ~isempty(options.NotContainerAssertion)
                error('ndi:statement:search:twoContainerFilters', ...
                    'Give ''ContainerAssertion'' or ''NotContainerAssertion'', not both.');
            end
            cls = 'statement';
            if ~isempty(options.Class)
                cls = ndi.v2.vetaName(options.Class);   % 'subject_observation' still works
            end
            q = ndi.v2.isaQuery(cls);
            if ~isempty(options.Subject)
                sid = options.Subject;
                if isa(sid, 'ndi.entity'), sid = sid.document_id; end   % any entity (2026-10-08)
                q = q & ndi.v2.entityQuery(char(sid));
            end
            [vars, Rv] = resolved(options.Variable, 'variable');
            [meths, Rm] = resolved(options.Method, 'method');
            docs = byTerms(container, q, vars, meths);
            if isempty(docs) && ~(isempty(options.Variable) && isempty(options.Method))
                v = unique([vars, widened(options.Variable)], 'stable');
                m = unique([meths, widened(options.Method)], 'stable');
                if numel(v) + numel(m) > numel(vars) + numel(meths)
                    docs = byTerms(container, q, v, m);
                end
            end
            info = struct('read', numel(docs), 'containers', NaN, 'kept', numel(docs), ...
                'dropped', 0, 'undecided', 0, 'open', NaN, 'terms', {[Rv, Rm]});
            if nargout > 1
                C1 = ndi.v2.carriedV1Census(container);
                info.searched = C1.searched;
                info.not_searched = C1.not_searched;
                info.not_searched_total = C1.not_searched_total;
                info.coverage = C1.report;
            end
            desc = options.ContainerAssertion;
            if isempty(desc), desc = options.NotContainerAssertion; end
            if ~isempty(desc)
                found = ndi.entity.search(container, desc, 'inherited', false, 'strict', false);
                C = cellfun(@(e) e.document_id, found, 'UniformOutput', false);
                info.containers = numel(C);
                [held, undecided, viaOpen] = ndi.v2.containersDuring(container, docs);
                inOne = cellfun(@(h) any(ismember(h, C)), held);
                if isempty(options.NotContainerAssertion)
                    keep = inOne;
                else
                    keep = ~inOne;
                end
                docs = docs(keep);
                info.open = sum(viaOpen);
                info.kept = sum(keep);
                info.dropped = info.read - info.kept;
                info.undecided = sum(undecided);
            end
            s = cell(1, numel(docs));
            for i = 1:numel(docs)
                s{i} = ndi.statement.fromDocument(container, docs{i});
            end
            if nargout > 1
                % [search counts by layout built in NDI search] (Jess
                % Haley, 2026-12-02, did-schema #414)
                info.matched = numel(s);
                info.counts = ndi.v2.matchedCounts(info.matched, C1);
            end
        end
    end
end

function docs = byTerms(container, q, variables, methods)
% the documents matching Q whose variable is one of VARIABLES and whose method
% is one of METHODS (each a cell of names or nodes; {''} or {} for any). The
% method is the inline `interaction.method.term` or the term of the `method`
% document the `method_id` edge names (did-schema #88; ndi.v2.methodQuery).
arguments
    container
    q
    variables cell
    methods cell
end
variables = variables(~cellfun(@isempty, variables));
methods = methods(~cellfun(@isempty, methods));
if ~isempty(variables)
    q = q & ndi.v2.termQuery({'statement', 'variable'}, variables);
end
byMethod = [];
if ~isempty(methods)
    [m, byMethod] = ndi.v2.methodQuery(@(x) container.database_search(x), methods);
    if ~isempty(m), q = q & m; end
end
docs = container.database_search(q);
if ~isempty(byMethod)
    docs = docs(cellfun(@(d) byMethod(ndi.v2.props(d)), docs));
end
end

function [c, R] = resolved(name, field)
% NAME resolved through the term registry (ndi.v2.resolveTerm): a cell of the
% patterns to search ({} for ''), and what NAME was matched as
arguments
    name (1,:) char
    field (1,:) char
end
[c, R] = ndi.v2.resolveTerm({});
if isempty(name), return; end
[c, R] = ndi.v2.resolveTerm({name}, [], 'Field', field);
c = reshape(c, 1, []);
end

function c = widened(name)
% NAME and the nodes of the registered terms that go by it ({} for '')
arguments
    name (1,:) char
end
c = {};
if isempty(name), return; end
c = [{name}, setdiff(ndi.v2.synonymNodes(name), {name}, 'stable')];
end

function v = fieldOr(s, name, default)
arguments
    s
    name {mustBeText}
    default
end
v = default;
if isstruct(s) && isfield(s, name) && ~isempty(s(1).(name))
    v = s(1).(name);
end
end

function v = ifKey(m, k)
arguments
    m
    k
end
v = '';
if ~isempty(k) && isKey(m, k), v = m(k); end
end

function n = nodeOf(t)
% a term's node ('' when none)
arguments
    t
end
n = '';
if iscell(t) && ~isempty(t), t = t{1}; end
if isstruct(t) && ~isempty(t) && isfield(t, 'node') && ~isempty(t(1).node), n = char(t(1).node); end
end
