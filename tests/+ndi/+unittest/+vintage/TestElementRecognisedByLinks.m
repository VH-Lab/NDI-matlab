classdef TestElementRecognisedByLinks < matlab.unittest.TestCase
%TESTELEMENTRECOGNISEDBYLINKS v2 elements are found by their links, not by a label.
%
%   Decided by Jess Haley, 2026-11-10 [element recognised by its links]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md): an entity is
%   an element when data can be read through it. A `device` that any
%   statement names as its `instrument_id` or a wiring relation (`connected
%   to`, RO:0002170) names is a probe; a `cell` or `Group` with a
%   `derived_from` relation onto such a probe is a sorted unit; a device
%   named by neither is not a probe.
%   Decided by Jess Haley, 2026-11-30 [any instrument is a link]: ANY
%   statement naming the device as `instrument_id` links it -- a recording
%   observation, any other observation, a manipulation or a calculation,
%   whether or not its time is on an epoch. There is no epoch condition
%   (it replaces the one of [instrument of an epoch interaction is a link],
%   2026-11-26, and the separate recording-observation rule). Each test of
%   it has a control in the same session: a device no statement and no
%   wiring names is still not an element.
%   Decided by Jess Haley, 2026-11-30 [a carried v1 document naming a
%   device is a link]: a document carried whole as v1 (stamped 'did_v1')
%   that names a device, by any of its v1 edges, links it too (a carried
%   v1 stimulus_presentation names its stimulator by `stimulus_element_id`,
%   NDI-matlab origin/main +ndi/+app/+stimulus/decoder.m). Controls: a
%   device named by nothing, and a device a v2 document names by an edge
%   that is not an instrument (an observation ABOUT it), are not elements.
%   [ensemble has members]: a Group with `member_of` relations into it is an
%   ensemble (ndi.element.ensemble, type `ensemble`); one with none is one
%   multi-unit (ndi.neuron, type `spikes`). [ndi element class not kept]:
%   the class is rebuilt from the entity type and device kind
%   (probetype2object.json for a probe).
%
%   None of these documents carries an "ndi element class" assertion: they
%   are the shape DID-matlab writes once it stops writing it, and the shape
%   of new v2 data. The session is ndi.unittest.vintage.FakeSearchSession,
%   answering each search from the documents below.
%
%   The risk the team discussed is pinned by
%   testAnImportedDeviceWithNoRecordingIsNotAProbe: a device an import
%   wrote with no recording (the Haley import's instruments) must not
%   become a probe.

    methods (TestMethodSetup)
        function needSchema(testCase)
            testCase.assumeTrue(~isempty(getenv('DID_SCHEMA_PATH')), ...
                'DID_SCHEMA_PATH is not set (ndi.v2.vocabQuery reads it)');
        end
    end

    methods (Test)

        function testADeviceWithARecordingIsAProbe(testCase)
            S = session({device('probe_rec'), observation('obs_1', 'specimen_1', 'probe_rec')});
            testCase.verifyEqual(ndi.vintage.elementLinkKind(device('probe_rec'), S), 'probe');
            testCase.verifyTrue(ndi.vintage.isEtaElement(ndi.document(device('probe_rec')), S));
        end

        function testADeviceWithAWiringRelationIsAProbe(testCase)
            S = session({device('probe_wired'), relation('rel_w', 'probe_wired', 'sys_1', 'RO:0002170', 'connected to')});
            testCase.verifyEqual(ndi.vintage.elementLinkKind(device('probe_wired'), S), 'probe');
        end

        function testADeviceNamedByAManipulationOutsideAnyEpochIsAProbe(testCase)
            % [any instrument is a link]: the syringe case, a session-level
            % manipulation (here with no time reference: the link test never
            % reads one, so it is on no epoch) whose
            % instrument is the syringe. The control, idle_1, is a device
            % no statement and no wiring names, in the same session.
            S = session({device('syringe_1'), device('idle_1'), ...
                statement('man_1', 'manipulation', 'mouse_1', 'syringe_1', '')});
            testCase.verifyEqual(ndi.vintage.elementLinkKind(device('syringe_1'), S), 'probe');
            testCase.verifyTrue(ndi.vintage.isEtaElement(ndi.document(device('syringe_1')), S));
            testCase.verifyEqual(ndi.vintage.elementLinkKind(device('idle_1'), S), '', ...
                'control: a device named by nothing is not an element');
            testCase.verifyFalse(ndi.vintage.isEtaElement(ndi.document(device('idle_1')), S));
            testCase.verifyEqual(ndi.vintage.elementSubjectIds(S, 'probe'), {'syringe_1'});
            % and in a call's scope (the session-wide answer), with the
            % manipulation as the evidence the derived index depends on
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            L = ndi.vintage.linkedElements(S);
            testCase.verifyEqual(L.ids, {'syringe_1'});
            testCase.verifyEqual(L.evidence('syringe_1'), {'man_1'});
            testCase.verifyFalse(isKey(L.kind, 'idle_1'), ...
                'control: a device named by nothing is not an element');
        end

        function testADeviceNamedByACalculationIsAProbe(testCase)
            % [any instrument is a link]: a calculation naming the device as
            % its instrument links it, its time on an absolute (not an
            % epoch) time reference. Control: idle_1, named by nothing.
            S = session({device('calc_dev'), device('idle_1'), ...
                statement('calc_1', 'calculation', 'specimen_1', 'calc_dev', 'utc_ref_1')});
            testCase.verifyEqual(ndi.vintage.elementLinkKind(device('calc_dev'), S), 'probe');
            testCase.verifyEqual(ndi.vintage.elementLinkKind(device('idle_1'), S), '', ...
                'control: a device named by nothing is not an element');
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            L = ndi.vintage.linkedElements(S);
            testCase.verifyEqual(L.ids, {'calc_dev'});
            testCase.verifyEqual(L.evidence('calc_dev'), {'calc_1'});
        end

        function testEveryStatementDirectionLinksAndOrderIsKept(testCase)
            % [any instrument is a link]: one rule for all statements. A
            % device named by an observation not on an epoch, a manipulation
            % and a calculation keeps all three as its evidence, in the
            % database's order; the control device is named by none.
            S = session({device('multi_dev'), device('idle_1'), ...
                statement('m_a', 'manipulation', 'mouse_1', 'multi_dev', ''), ...
                observation('o_b', 'mouse_1', 'multi_dev'), ...
                statement('c_c', 'calculation', 'mouse_1', 'multi_dev', 'utc_ref_1')});
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            L = ndi.vintage.linkedElements(S);
            testCase.verifyEqual(L.ids, {'multi_dev'});
            testCase.verifyEqual(L.evidence('multi_dev'), {'m_a', 'o_b', 'c_c'});
            testCase.verifyFalse(isKey(L.kind, 'idle_1'), ...
                'control: a device named by nothing is not an element');
        end

        function testADeviceNamedByACarriedV1DocumentIsAProbe(testCase)
            % [a carried v1 document naming a device is a link]: the
            % 20211116 shape, a stimulus_presentation carried whole as v1
            % naming its stimulator by `stimulus_element_id` (the v1
            % writer's edge), and no statement or wiring naming it. Control:
            % idle_1, named by nothing, in the same session.
            S = session({device('stim_1'), device('idle_1'), ...
                carriedV1('pres_1', 'stimulus_presentation', 'stimulus_element_id', 'stim_1')});
            testCase.verifyEqual(ndi.vintage.elementLinkKind(device('stim_1'), S), 'probe');
            testCase.verifyTrue(ndi.vintage.isEtaElement(ndi.document(device('stim_1')), S));
            testCase.verifyEqual(ndi.vintage.elementLinkKind(device('idle_1'), S), '', ...
                'control: a device named by nothing is not an element');
            testCase.verifyFalse(ndi.vintage.isEtaElement(ndi.document(device('idle_1')), S));
            testCase.verifyEqual(ndi.vintage.elementSubjectIds(S, 'probe'), {'stim_1'});
            % in a call's scope, with the carried document as the evidence
            % the derived index depends on
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            L = ndi.vintage.linkedElements(S);
            testCase.verifyEqual(L.ids, {'stim_1'});
            testCase.verifyEqual(L.evidence('stim_1'), {'pres_1'});
            testCase.verifyFalse(isKey(L.kind, 'idle_1'), ...
                'control: a device named by nothing is not an element');
        end

        function testAnyEdgeOfACarriedV1DocumentLinks(testCase)
            % the rule reads every v1 edge, not one name: a carried v1
            % stimulus_response_scalar names its stimulator by
            % `stimulator_id` (20211116 carries 273 of them). Control: the
            % same device-shaped edge on a v2 document that is not an
            % instrument edge (an observation ABOUT the device, `entity_id`)
            % does not link: only a carried v1 document links by any edge.
            S = session({device('stim_2'), device('about_1'), ...
                carriedV1('resp_1', 'stimulus_response_scalar', 'stimulator_id', 'stim_2'), ...
                observation('obs_about', 'about_1', '')});
            testCase.verifyEqual(ndi.vintage.elementLinkKind(device('stim_2'), S), 'probe');
            testCase.verifyEqual(ndi.vintage.elementLinkKind(device('about_1'), S), '', ...
                'control: a v2 observation about a device does not make it an element');
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            L = ndi.vintage.linkedElements(S);
            testCase.verifyEqual(L.ids, {'stim_2'});
            testCase.verifyFalse(isKey(L.kind, 'about_1'), ...
                'control: a v2 observation about a device does not make it an element');
        end

        function testAnImportedDeviceWithNoRecordingIsNotAProbe(testCase)
            % the Haley shape: an instrument entity, no observation made
            % with it in the session and no wiring
            cam = device('camera_1');
            S = session({cam, observation('obs_other', 'plate_1', '')});
            testCase.verifyEqual(ndi.vintage.elementLinkKind(cam, S), '');
            testCase.verifyFalse(ndi.vintage.isEtaElement(ndi.document(cam), S));
            testCase.verifyEmpty(ndi.vintage.elementSubjectIds(S));
            testCase.verifyEmpty(ndi.vintage.elementSubjectIds(S, 'probe'));
            % and in a call's scope (the session-wide answer)
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            L = ndi.vintage.linkedElements(S);
            testCase.verifyEmpty(L.ids);
            testCase.verifyFalse(ndi.vintage.isEtaElement(ndi.document(cam), S));
        end

        function testAUnitOnAnUnrecordedDeviceIsNotAnElement(testCase)
            S = session({device('dev_idle'), cellEntity('unit_x'), ...
                relation('rel_d', 'unit_x', 'dev_idle', 'prov:wasDerivedFrom', 'derived from')});
            testCase.verifyEqual(ndi.vintage.elementLinkKind(cellEntity('unit_x'), S), '');
        end

        function testACellDerivedFromAProbeIsAUnit(testCase)
            S = unitSession();
            testCase.verifyEqual(ndi.vintage.elementLinkKind(cellEntity('unit_c'), S), 'unit');
            testCase.verifyEqual(ndi.vintage.elementClassOfKind('unit', 'spikes'), 'ndi.neuron');
        end

        function testAGroupWithMembersIsAnEnsemble(testCase)
            S = unitSession();
            testCase.verifyEqual(ndi.vintage.elementLinkKind(groupEntity('ens_g'), S), 'ensemble');
            testCase.verifyEqual(ndi.vintage.elementClassOfKind('ensemble', 'ensemble'), ...
                'ndi.element.ensemble');
        end

        function testAGroupWithNoMembersIsAMultiUnit(testCase)
            S = unitSession();
            testCase.verifyEqual(ndi.vintage.elementLinkKind(groupEntity('mua_g'), S), 'unit');
        end

        function testTheSessionWideAnswerAgrees(testCase)
            S = unitSession();
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            L = ndi.vintage.linkedElements(S);
            testCase.verifyEqual(sort(L.ids), sort({'probe_u', 'unit_c', 'ens_g', 'mua_g'}));
            testCase.verifyEqual(L.kind('probe_u'), 'probe');
            testCase.verifyEqual(L.kind('unit_c'), 'unit');
            testCase.verifyEqual(L.kind('ens_g'), 'ensemble');
            testCase.verifyEqual(L.kind('mua_g'), 'unit');
            testCase.verifyFalse(isKey(L.kind, 'neuron_m1'), ...
                'a member neuron with no derived_from onto a probe is not a unit here');
            testCase.verifyEqual(ndi.vintage.elementLinkKind(groupEntity('ens_g'), S), 'ensemble');
        end

        function testTheEvidenceKeepsItsOrder(testCase)
            % each probe's evidence (the derived index's dependencies) is its
            % recording observations in the database's order, then its wiring
            % relations, whatever other device's rows come between them
            S = session({device('probe_e'), device('probe_f'), ...
                observation('obs_a', 'specimen_1', 'probe_e'), ...
                observation('obs_c', 'specimen_1', 'probe_f'), ...
                observation('obs_b', 'specimen_1', 'probe_e'), ...
                relation('rel_w', 'probe_e', 'sys_1', 'RO:0002170', 'connected to')});
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            L = ndi.vintage.linkedElements(S);
            testCase.verifyEqual(sort(L.ids), {'probe_e', 'probe_f'});
            testCase.verifyEqual(L.evidence('probe_e'), {'obs_a', 'obs_b', 'rel_w'});
            testCase.verifyEqual(L.evidence('probe_f'), {'obs_c'});
        end

        function testElementSubjectIdsFindsTheLinkedElements(testCase)
            S = unitSession();
            testCase.verifyEqual(sort(ndi.vintage.elementSubjectIds(S)), ...
                sort({'probe_u', 'unit_c', 'ens_g', 'mua_g'}));
            testCase.verifyEqual(ndi.vintage.elementSubjectIds(S, 'probe'), {'probe_u'});
        end

        function testTheAssertionWinsWhileWritten(testCase)
            % Decided by Jess Haley, 2026-11-10 [assertion wins while
            % written]: while the "ndi element class" assertion is present
            % it wins over the class rebuilt from the links (DID-matlab's
            % round trip runs before NDI's second pass writes member_of)
            S = unitSession({classAssertion('ens_g', 'ndi.neuron'), ...
                classAssertion('mua_g', 'ndi.element.ensemble'), ...
                classAssertion('probe_u', 'ndi.element.timeseries')});
            f = ndi.vintage.elementFields(ndi.document(groupEntity('ens_g')), S);
            testCase.verifyEqual(f.ndi_element_class, 'ndi.neuron', ...
                'the assertion, not the members');
            f = ndi.vintage.elementFields(ndi.document(groupEntity('mua_g')), S);
            testCase.verifyEqual(f.ndi_element_class, 'ndi.element.ensemble', ...
                'the assertion, although no member_of is written yet');
            % absent: the links (unit_c has no assertion here)
            f = ndi.vintage.elementFields(ndi.document(cellEntity('unit_c')), S);
            testCase.verifyEqual(f.ndi_element_class, 'ndi.neuron');
            % a filtered list goes by the assertion too: probe_u's says it
            % is no probe
            testCase.verifyEmpty(ndi.vintage.elementSubjectIds(S, 'probe'));
            testCase.verifyEqual(ndi.vintage.elementSubjectIds(S, 'neuron'), ...
                {'ens_g', 'unit_c'}, 'the assertion''s class first, then the links');
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            testCase.verifyEqual(ndi.vintage.objectClass(ndi.document(groupEntity('ens_g')), S), ...
                'ndi.neuron');
        end

        function testTheProbeClassComesFromTheProbeTypeTable(testCase)
            testCase.verifyEqual(ndi.vintage.elementClassOfKind('probe', 'n-trode'), ...
                'ndi.probe.timeseries.mfdaq');
            testCase.verifyEqual(ndi.vintage.elementClassOfKind('probe', 'stimulator'), ...
                'ndi.probe.timeseries.stimulator');
            testCase.verifyEqual(ndi.vintage.elementClassOfKind('probe', 'two-photon-imaging'), ...
                'ndi.probe.image');
            testCase.verifyEqual(ndi.vintage.elementClassOfKind('probe', 'not-a-type'), '', ...
                'a type with no row cannot be rebuilt');
            testCase.verifyEqual(ndi.vintage.elementClassOfKind('probe', ''), '');
            testCase.verifyEqual(ndi.vintage.elementClassOfKind('', 'n-trode'), '');
        end

        function testElementFieldsRebuildsTheGroupTypeAndClass(testCase)
            S = unitSession();
            f = ndi.vintage.elementFields(ndi.document(groupEntity('ens_g')), S);
            testCase.verifyEqual(f.type, 'ensemble');
            testCase.verifyEqual(f.ndi_element_class, 'ndi.element.ensemble');
            f = ndi.vintage.elementFields(ndi.document(groupEntity('mua_g')), S);
            testCase.verifyEqual(f.type, 'spikes');
            testCase.verifyEqual(f.ndi_element_class, 'ndi.neuron');
            f = ndi.vintage.elementFields(ndi.document(cellEntity('unit_c')), S);
            testCase.verifyEqual(f.type, 'spikes');
            testCase.verifyEqual(f.ndi_element_class, 'ndi.neuron');
        end

    end
end

% ===================== the documents =======================================

function S = unitSession(extra)
if nargin < 1; extra = {}; end
% a probe (recorded), a single unit (cell), an ensemble (Group with two
% member neurons) and a multi-unit (Group, no members), all derived_from it
docs = {device('probe_u'), observation('obs_u', 'specimen_1', 'probe_u'), ...
    cellEntity('unit_c'), groupEntity('ens_g'), groupEntity('mua_g'), cellEntity('neuron_m1'), ...
    relation('d1', 'unit_c', 'probe_u', 'prov:wasDerivedFrom', 'derived from'), ...
    relation('d2', 'ens_g', 'probe_u', 'prov:wasDerivedFrom', 'derived from'), ...
    relation('d3', 'mua_g', 'probe_u', 'prov:wasDerivedFrom', 'derived from'), ...
    relation('m1', 'neuron_m1', 'ens_g', 'RO:0002350', 'member of'), ...
    relation('m2', 'unit_c', 'ens_g', 'RO:0002350', 'member of'), extra{:}};
S = session(docs);
end

function S = session(docs)
docs = cellfun(@(p) ndi.document(p), docs, 'UniformOutput', false);
S = ndi.unittest.vintage.FakeSearchSession(@(q) answer(q, docs));
end

function d = answer(q, docs)
% answers by the values a query carries (as the other vintage tests do):
% the class assertions (none), observations, relations of one term, and
% documents by id
vals = queryValues(q.searchstructure);
held = docs;
docs = cellfun(@(x) x.document_properties, held, 'UniformOutput', false);
ids = cellfun(@(x) ndi.document.idOf(x), docs, 'UniformOutput', false);
named = vals(ismember(vals, ids));
d = {};
if any(strcmp(vals, 'did_v1'))
    % the documents carried whole as v1 (ndi.vintage.carriedV1Query), by any
    % edge to one of the named ids (ndi.vintage.edgeIn('*', ...))
    pick = cellfun(@(x) strcmp(x.document_class.schema_version, 'did_v1'), docs);
    if ~isempty(named)
        pick = pick & cellfun(@(x) any(ismember({x.depends_on.value}, named)), docs);
    end
    d = held(pick);
    return;
end
if any(strcmp(vals, 'ndi element class'))
    % the class assertions held (about the named entity, when one is named)
    pick = cellfun(@(x) strcmp(x.document_class.class_name, 'assertion'), docs);
    if ~isempty(named)
        pick = pick & cellfun(@(x) any(ismember({x.depends_on.value}, named)), docs);
    end
    part = containsParam(q.searchstructure);   % term.value.name contains_string
    if ~isempty(part)
        pick = pick & cellfun(@(x) isfield(x, 'term') && contains(x.term.value.name, part), docs);
    end
    d = held(pick);
    return;
end
if any(ismember(vals, {'assertion', 'element type', 'Equipment Type'}))
    return;   % no other assertion is stored
end
relNodes = {'RO:0002170', 'RO:0001000', 'prov:wasDerivedFrom', 'RO:0002350'};
if any(strcmp(vals, 'interaction')) && any(strcmp(vals, 'instrument_id'))
    % any statement made with an instrument ([any instrument is a link]):
    % every interaction direction, as `isa interaction` finds them
    pick = cellfun(@(x) any(strcmp(x.document_class.class_name, ...
        {'observation', 'manipulation', 'calculation'})), docs);
elseif any(strcmp(vals, 'observation')) && any(strcmp(vals, 'instrument_id')) || ...
        (any(strcmp(vals, 'observation')) && ~any(strcmp(vals, 'directed_relation')))
    pick = cellfun(@(x) strcmp(x.document_class.class_name, 'observation'), docs);
elseif any(strcmp(vals, 'directed_relation'))
    want = vals(ismember(vals, relNodes));
    pick = cellfun(@(x) strcmp(x.document_class.class_name, 'directed_relation') && ...
        any(strcmp(x.directed_relation.relation.node, want)), docs);
elseif any(strcmp(vals, 'entity')) && any(strcmp(vals, 'COB:0001300'))
    % the device, cell and Group entities (ndi.vintage.linkedElements)
    d = held(cellfun(@(x) strcmp(x.document_class.class_name, 'entity') && ...
        any(strcmp(x.entity.type.node, {'COB:0001300', 'CL:0000000', 'NCIT:C43359'})), docs));
    return;
else
    d = held(ismember(ids, named));
    return;
end
if ~isempty(named)
    % limited by an edge to one of the named ids
    pick = pick & cellfun(@(x) any(ismember({x.depends_on.value}, named)), docs);
end
d = held(pick);
end

function v = containsParam(ss)
% the text of a contains_string search term, nested queries included
v = '';
for k = 1:numel(ss)
    if strcmp(ss(k).operation, 'contains_string')
        v = char(ss(k).param1);
        return;
    end
    for f = {'param1', 'param2'}
        x = ss(k).(f{1});
        if isstruct(x) && isfield(x, 'operation')
            v = containsParam(x);
            if ~isempty(v); return; end
        end
    end
end
end

function vals = queryValues(ss)
vals = {};
for k = 1:numel(ss)
    for f = {'param1', 'param2'}
        v = ss(k).(f{1});
        if ischar(v) || (isstring(v) && isscalar(v))
            vals{end+1} = char(v); %#ok<AGROW>
        elseif iscell(v)
            vals = [vals, cellfun(@char, v(cellfun(@(x) ischar(x) || isstring(x), v)), ...
                'UniformOutput', false)]; %#ok<AGROW>
        elseif isstruct(v) && isfield(v, 'param1')
            vals = [vals, queryValues(v)]; %#ok<AGROW>
        end
    end
end
end

function p = base(id, className, deps)
p = struct();
p.document_class = struct('class_name', className, 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
    'schema_version', 'did_v2');
p.depends_on = [struct('name', 'session_id', 'value', 'sess_1'), deps];
p.base = struct('id', id, 'creation_timestamp', '2026-01-01T00:00:00.000Z');
end

function p = entity(id, node, name)
p = base(id, 'entity', struct('name', {}, 'value', {}));
p.entity = struct('type', struct('node', node, 'name', name), ...
    'local_identifier', [id ' | 1'], 'name', id);
end

function p = device(id)
p = entity(id, 'COB:0001300', 'device');
end

function p = cellEntity(id)
p = entity(id, 'CL:0000000', 'cell');
end

function p = groupEntity(id)
p = entity(id, 'NCIT:C43359', 'Group');
end

function p = observation(id, specimen, instrument)
deps = struct('name', 'entity_id', 'value', specimen);
if ~isempty(instrument)
    deps(end+1) = struct('name', 'instrument_id', 'value', instrument);
end
p = base(id, 'observation', deps);
end

function p = statement(id, className, specimen, instrument, timeRef)
% an interaction of CLASSNAME ('manipulation', 'calculation') about
% SPECIMEN made with INSTRUMENT; TIMEREF, when given, a time reference that
% is not an epoch (the reader never follows it)
deps = struct('name', 'entity_id', 'value', specimen);
deps(end+1) = struct('name', 'instrument_id', 'value', instrument);
if ~isempty(timeRef)
    deps(end+1) = struct('name', 'time_reference_id', 'value', timeRef);
end
p = base(id, className, deps);
end

function p = carriedV1(id, className, edgeName, target)
% a document carried whole as v1: its v1 class and v1 edge, stamped
% 'did_v1' as ndi.migrate.local stores it
p = base(id, className, struct('name', edgeName, 'value', target));
p.document_class.schema_version = 'did_v1';
p.depends_on = p.depends_on(2:end);   % a v1 document has no session_id edge
p.base.session_id = 'sess_1';
end

function p = classAssertion(entityId, cls)
% the "ndi element class" term assertion DID-matlab's migrator writes
p = base(['a_' entityId], 'assertion', struct('name', 'entity_id', 'value', entityId));
p.statement = struct('variable', struct('node', '', 'name', 'ndi element class'));
p.term = struct('value', struct('node', '', 'name', cls));
end

function p = relation(id, child, parent, node, name)
p = base(id, 'directed_relation', struct('name', {'child_id', 'parent_id'}, ...
    'value', {child, parent}));
p.directed_relation = struct('relation', struct('node', node, 'name', name));
end
