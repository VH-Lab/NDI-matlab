classdef TestTiedRigExtent < matlab.unittest.TestCase
%TESTTIEDRIGEXTENT A derived element's epoch reads its rig's tied per-rig extent.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md [tied rig time
%   extent has a reader] (Jess Haley, 2026-11-30; Waltham-Data-Science/
%   did-schema#350): NDI reads the TIED per-rig time extent DID-matlab's
%   epochMint writes -- a relative_time_reference the epoch entity holds
%   (`time_reference_id`), its `referent_id` the rig's device entity ([a
%   rig's clock belongs to its device], Jess Haley, 2026-11-19) -- and is
%   tested on what epochMint itself produces.
%
%   THE FIXTURES ARE DID-MATLAB'S OWN OUTPUT. Each test builds v1 bodies in
%   the shape NDI's writers make them (the builders are copied from
%   DID-matlab tests/+did2/+unittest/testResolveEpochProbemap.m,
%   testTheTrainIsAnchoredToItsEpochWithItsOwnExtent, which names each
%   writer) and runs DID-matlab's pass 1 (did2.convert.v1_to_v2), the epoch
%   mint (did2.convert.epochMint) and the decomposition
%   (did2.convert.resolveEpochProbemap), as ndi.migrate.local does in that
%   order. The sorted unit's v1 element_epoch states TWO clocks
%   (dev_local_time and exp_global_time): the decomposition anchors the
%   unit's spike train on dev_local_time only, and epochMint puts every
%   clock on the epoch as its own extent. Before this reader the unit's
%   epoch table read dev_local_time alone (the control in
%   testTheTiedExtentReadsTheClocksAV1ReaderReads).
%
%   The v1 reading the migrated one must equal is ndi.vintage.addedEpoch
%   on the v1 element_epoch body itself.
%
%   Filtered (never passed) when DID-matlab V2's did2.convert or a v2 schema
%   is missing.

    properties (Constant)
        DevA = [2 579.85]
        ExpA = [738328.64514620253 738328.65185902779]
        DevB = [3 500.25]
        ExpB = [738328.64520000000 738328.65099999999]
    end

    methods (TestMethodSetup)
        function needDidMatlab(testCase)
            % the fixture's rigs are stated: each v1 daqsystem comes with
            % its navigator and reader, whose file kinds have decided format
            % terms, so the migration writes the rig as its device entity,
            % keeping the daqsystem's id ([DAQ setup is statements about the
            % rig], Jess Haley, 2026-12-10; [rig v1 ids go to their
            % assertions], 2026-12-11). Until 2026-12-15 the rigs were in the
            % configuration shape, on the configuration set (did-schema
            % 8f79be1d); that shape is gone ([configuration shape removed]).
            testCase.assumeTrue(~isempty(which('did2.convert.epochMint')), ...
                'did2.convert.epochMint (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.convert.resolveEpochProbemap')), ...
                'did2.convert.resolveEpochProbemap (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(getenv('DID_SCHEMA_PATH')), ...
                'DID_SCHEMA_PATH is not set (the decomposition validates against it)');
        end
    end

    methods (Test)

        function testTheTiedExtentReadsTheClocksAV1ReaderReads(testCase)
            P = ndi.unittest.vintage.TestTiedRigExtent;
            ee = elementEpochBody('ee_x', 'sess_x', 'el_neuron_x', 't00x', P.DevA, P.ExpA);
            out = migrate(oneRig('x', ee, true));
            % premise: epochMint tied the extent -- the epoch holds one
            % reference per clock, each onto the rig's device
            device = rigDeviceOf(out, 'daq_x');
            testCase.assertNotEmpty(device, 'premise: the rig names its device');
            [obs, epoch] = seriesDocs(testCase, out, 'ee_x');
            if did2.convert.timeModel()
                % THE TIME MODEL (did-schema #449): the epoch names no time;
                % its clocks are the times framed by it, owned by the rig's
                % device (T7), read through 'FramedBy'
                held = framedTimes(out, epoch);
                testCase.assertNumElements(held, 2, ...
                    'premise: one time per clock framed by the epoch, with a reading');
                for k = 1:numel(held)
                    testCase.assertEqual(edge(held{k}, 'clock_owner_id'), device, ...
                        'premise: the time is owned by the rig''s device');
                end
                want = v1Reading(ee);
                s = ndi.vintage.epochSeries({obs}, @(id) lookupIn(out.byId, id), ...
                    'FramedBy', framedBy(out));
                testCase.assertNumElements(s, 1);
                testCase.verifyEqual(s.clock_problem, '');
                testCase.verifyEqual(clockTypes(s.epoch_clock), clockTypes(want.clocks));
                for k = 1:numel(want.t0t1)
                    testCase.verifyEqual(s.t0_t1{k}, want.t0t1{k}, sprintf('t0_t1 of clock %d', k));
                end
                % CONTROL: without the framed times, its own clock alone
                s0 = ndi.vintage.epochSeries({obs}, @(id) lookupIn(out.byId, id));
                testCase.verifyEqual(clockTypes(s0.epoch_clock), {'dev_local_time'});
                return;
            end
            held = heldReferences(out, epoch);
            testCase.assertNumElements(held, 2, ...
                'premise: epochMint wrote one extent per clock onto the epoch');
            for k = 1:numel(held)
                testCase.assertEqual(edge(held{k}, 'referent_id'), device, ...
                    'premise: the extent is TIED (its referent is the rig''s device)');
            end
            testCase.assertTrue(isKey(out.byId, device), 'premise: the device is in the batch');

            want = v1Reading(ee);
            s = ndi.vintage.epochSeries({obs}, @(id) lookupIn(out.byId, id));
            testCase.assertNumElements(s, 1);
            testCase.verifyEqual(s.epoch_id, 't00x');
            testCase.verifyEqual(s.clock_problem, '');
            testCase.verifyEqual(clockTypes(s.epoch_clock), clockTypes(want.clocks), ...
                'the tied extent does not give the clocks the v1 element_epoch states');
            testCase.assertNumElements(s.t0_t1, numel(want.t0t1));
            for k = 1:numel(want.t0t1)
                testCase.verifyEqual(s.t0_t1{k}, want.t0t1{k}, 'AbsTol', 1e-9, ...
                    sprintf('t0_t1 of clock %d', k));
            end
            % the series' own clock keeps its own anchor's times exactly
            testCase.verifyEqual(s.t0_t1{1}, P.DevA);

            % CONTROL: the same series without the epoch's held extents (what
            % the reader saw before) reads dev_local_time alone, so the
            % assertions above can fail
            byId = out.byId;
            byId(epoch) = dropEdges(byId(epoch), 'time_reference_id');
            s0 = ndi.vintage.epochSeries({obs}, @(id) lookupIn(byId, id));
            testCase.verifyEqual(clockTypes(s0.epoch_clock), {'dev_local_time'});
            testCase.verifyNotEqual(clockTypes(s0.epoch_clock), clockTypes(want.clocks));
        end

        function testTheUntiedFormReadsExactlyAsBefore(testCase)
            % CONTROL, the shape 20211116 has: no epochprobemap names a rig,
            % so epochMint anchors the extent on the session ([untied epochs
            % keep the session anchor]). Read as before: the series' own
            % anchor, nothing else, with no problem -- for one clock (as
            % every 20211116 source states) and for two.
            P = ndi.unittest.vintage.TestTiedRigExtent;
            for clocks = {{}, P.ExpA}
                ee = elementEpochBody('ee_u', 'sess_u', 'el_neuron_u', 't00u', P.DevA, clocks{1});
                out = migrate(oneRig('u', ee, false));
                [obs, epoch] = seriesDocs(testCase, out, 'ee_u');
                if did2.convert.timeModel()
                    % THE TIME MODEL (did-schema #449): an untied epoch's
                    % times have no owner (T7), and the series reads the
                    % epoch's unowned times: the clocks v1 stated
                    held = framedTimes(out, epoch);
                    testCase.assertNotEmpty(held, 'premise: the untied epoch has its times');
                    for k = 1:numel(held)
                        testCase.assertEmpty(edge(held{k}, 'clock_owner_id'), ...
                            'premise: an untied time has no owner');
                    end
                    want = v1Reading(ee);
                    s = ndi.vintage.epochSeries({obs}, @(id) lookupIn(out.byId, id), ...
                        'FramedBy', framedBy(out));
                    testCase.assertNumElements(s, 1);
                    testCase.verifyEqual(s.clock_problem, '');
                    testCase.verifyEqual(clockTypes(s.epoch_clock), clockTypes(want.clocks));
                    testCase.verifyEqual(s.t0_t1, want.t0t1);
                    continue;
                end
                held = heldReferences(out, epoch);
                testCase.assertNotEmpty(held, 'premise: epochMint wrote the untied extent');
                sessionDoc = edge(out.byId(epoch), 'session_id');
                for k = 1:numel(held)
                    testCase.assertEqual(edge(held{k}, 'referent_id'), sessionDoc, ...
                        'premise: the extent is UNTIED (its referent is the session)');
                end
                s = ndi.vintage.epochSeries({obs}, @(id) lookupIn(out.byId, id));
                byId = out.byId;
                byId(epoch) = dropEdges(byId(epoch), 'time_reference_id');
                before = ndi.vintage.epochSeries({obs}, @(id) lookupIn(byId, id));
                testCase.assertNumElements(s, 1);
                testCase.verifyEqual(s.clock_problem, '');
                testCase.verifyEqual(clockTypes(s.epoch_clock), {'dev_local_time'});
                testCase.verifyEqual(s.t0_t1, {P.DevA});
                testCase.verifyEqual(clockTypes(s.epoch_clock), clockTypes(before.epoch_clock));
                testCase.verifyEqual(s.t0_t1, before.t0_t1, 'the untied form reads differently');
            end
        end

        function testATiedExtentWhoseDeviceIsMissingIsReportedNotRead(testCase)
            P = ndi.unittest.vintage.TestTiedRigExtent;
            ee = elementEpochBody('ee_m', 'sess_m', 'el_neuron_m', 't00m', P.DevA, P.ExpA);
            out = migrate(oneRig('m', ee, true));
            device = rigDeviceOf(out, 'daq_m');
            testCase.assertNotEmpty(device, 'premise: the rig names its device');
            [obs, ~] = seriesDocs(testCase, out, 'ee_m');
            byId = out.byId;
            remove(byId, device);   % the device entity is not in the database
            if did2.convert.timeModel()
                % THE TIME MODEL (did-schema #449): the times share their
                % owner's id whether or not the device is present (a missing
                % device is an orphan edge, which the integrity check
                % reports), so the series reads v1's clocks
                want = v1Reading(ee);
                s = ndi.vintage.epochSeries({obs}, @(id) lookupIn(byId, id), ...
                    'FramedBy', framedBy(out));
                testCase.assertNumElements(s, 1);
                testCase.verifyEqual(clockTypes(s.epoch_clock), clockTypes(want.clocks));
                testCase.verifyEqual(s.t0_t1, want.t0t1);
                return;
            end
            read = @() ndi.vintage.epochSeries({obs}, @(id) lookupIn(byId, id));
            testCase.verifyWarning(read, 'NDI:vintage:epochSeries:tiedExtentNotRead');
            w = warning('off', 'NDI:vintage:epochSeries:tiedExtentNotRead');
            testCase.addTeardown(@() warning(w));
            s = read();
            testCase.assertNumElements(s, 1);
            testCase.verifyNotEmpty(s.clock_problem, 'the missing device is not reported');
            testCase.verifyTrue(contains(s.clock_problem, device), ...
                'the report does not name the missing device');
            % not read wrong: its own clock, as stated, and no other
            testCase.verifyEqual(clockTypes(s.epoch_clock), {'dev_local_time'});
            testCase.verifyEqual(s.t0_t1, {P.DevA});
        end

        function testSeveralRigsReadTheRigTheUnitIsWiredTo(testCase)
            % One epoch, two rigs (B's vhspike2 and vhvis_spike2 share epochs,
            % [device clocks on one epoch]), a unit on each rig's probe, the
            % two rigs' extents different. Read through the session
            % (ndi.vintage.epochSeriesOf), each unit reads its own rig's.
            P = ndi.unittest.vintage.TestTiedRigExtent;
            out = migrate(twoRigs(P));
            S = ndi.unittest.vintage.evaluatingSession(out.structs);
            units = {'el_neuron_a', 'el_neuron_b'; 'ee_a', 'ee_b'};
            want = {P.DevA, P.ExpA; P.DevB, P.ExpB};
            for u = 1:2
                series = ndi.vintage.epochSeriesOf(S, units{1, u});
                testCase.assertNumElements(series, 1, units{1, u});
                testCase.verifyEqual(series.clock_problem, '', units{1, u});
                testCase.verifyEqual(clockTypes(series.epoch_clock), ...
                    {'dev_local_time', 'exp_global_time'}, units{1, u});
                testCase.verifyEqual(series.t0_t1{1}, want{u, 1}, units{1, u});
                testCase.verifyEqual(series.t0_t1{2}, want{u, 2}, 'AbsTol', 1e-9, units{1, u});
            end
            [obs, ~] = seriesDocs(testCase, out, 'ee_a');
            if did2.convert.timeModel()
                % THE TIME MODEL (did-schema #449): each rig's times name its
                % device (T7), so no wiring is needed; without the framed
                % times a series reads its own clock alone, and says nothing
                s = ndi.vintage.epochSeries({obs}, @(id) lookupIn(out.byId, id));
                testCase.verifyEqual(s.clock_problem, '');
                testCase.verifyEqual(clockTypes(s.epoch_clock), {'dev_local_time'});
                testCase.verifyEqual(s.t0_t1, {P.DevA});
                return;
            end
            % CONTROL: without the wiring the rig cannot be told, and that
            % is said, not guessed
            w = warning('off', 'NDI:vintage:epochSeries:tiedExtentNotRead');
            testCase.addTeardown(@() warning(w));
            s = ndi.vintage.epochSeries({obs}, @(id) lookupIn(out.byId, id));
            testCase.verifyNotEmpty(s.clock_problem);
            testCase.verifyEqual(clockTypes(s.epoch_clock), {'dev_local_time'});
            testCase.verifyEqual(s.t0_t1, {P.DevA});
        end

    end
end

% ===================== the pipeline =====================================

function out = migrate(v1)
% DID-matlab pass 1, epochMint, resolveEpochProbemap: ndi.migrate.local's
% order (testResolveEpochProbemap's decompose)
labels = {'el_neuron_x', 'single', 'el_neuron_u', 'single', 'el_neuron_m', 'single', ...
    'el_neuron_a', 'single', 'el_neuron_b', 'single'};
r = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2', ...
    'UnitQualityLabels', labels);
r = did2.convert.epochMint(r, 'Validate', false, 'TargetVersion', 'did_v2');
r = did2.convert.resolveEpochProbemap(r, 'Validate', true, 'TargetVersion', 'did_v2');
out = struct('result', r, 'structs', {{}}, ...
    'byId', containers.Map('KeyType', 'char', 'ValueType', 'any'));
for k = 1:numel(r.migrated)
    d = r.migrated{k};
    if ~isstruct(d); d = d.toStruct(); end
    out.structs{end+1} = d;
    out.byId(char(ndi.document.idOf(d))) = d;
end
end

function [obs, epoch] = seriesDocs(testCase, out, sourceId)
% the unit's spike-train observation (the v1 element_epoch's id, preserved)
% and the epoch entity its anchor is onto
testCase.assertTrue(isKey(out.byId, sourceId), ...
    sprintf('premise: the element_epoch %s was dissolved into a spike train', sourceId));
obs = out.byId(sourceId);
testCase.assertEqual(char(obs.document_class.class_name), 'observation', ...
    sprintf('premise: %s is the spike-train observation', sourceId));
anchor = out.byId(edge(obs, 'time_reference_id'));
epoch = edge(anchor, 'referent_id');
if isempty(epoch)
    epoch = edge(anchor, 'frame_id');   % the time model (did-schema #449)
end
testCase.assertTrue(isKey(out.byId, epoch), 'premise: the epoch entity is in the batch');
end

function held = framedTimes(out, epoch)
% the time model's times framed by the epoch that hold a reading
held = {};
for k = 1:numel(out.structs)
    d = out.structs{k};
    if ~strcmp(char(d.document_class.class_name), 'time_reference'); continue; end
    r = ndi.v2.timeClock(d);
    if r.reading && isequal(r.onto, {epoch}); held{end+1} = d; end %#ok<AGROW>
end
end

function f = framedBy(out)
% epochSeries' 'FramedBy': epoch id -> the times framed by it, from the batch
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(out.structs)
    d = out.structs{k};
    if ~strcmp(char(d.document_class.class_name), 'time_reference'); continue; end
    for e = edges(d, 'frame_id')
        if isKey(m, e{1}); m(e{1}) = [m(e{1}), {d}]; else; m(e{1}) = {d}; end
    end
end
f = @(ids) m;
end

function held = heldReferences(out, epoch)
% the time references the epoch entity holds (epochMint's extents)
held = {};
for id = edges(out.byId(epoch), 'time_reference_id')
    if isKey(out.byId, id{1}); held{end+1} = out.byId(id{1}); end %#ok<AGROW>
end
end

function id = rigDeviceOf(out, systemId)
% a stated rig is its device entity, which keeps the v1 daqsystem's id
id = '';
if isKey(out.byId, systemId) && strcmp(char(out.byId(systemId).document_class.class_name), 'entity')
    id = char(systemId);
end
end

function want = v1Reading(v1)
[~, c, t, found] = ndi.vintage.addedEpoch(struct('document_properties', v1));
assert(found, 'the v1 element_epoch fixture is not read by ndi.vintage.addedEpoch');
want = struct('clocks', {c}, 't0t1', {t});
end

function t = clockTypes(c)
t = cellfun(@(x) char(x.type), c, 'UniformOutput', false);
end

function p = lookupIn(m, id)
p = [];
if isKey(m, id); p = m(id); end
end

function v = edge(b, name)
v = '';
e = edges(b, name);
if ~isempty(e); v = e{1}; end
end

function v = edges(b, name)
v = {};
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
d = b.depends_on;
if isstruct(d); d = num2cell(d); end
for k = 1:numel(d)
    if ~strcmp(char(d{k}.name), name); continue; end
    if isfield(d{k}, 'document_id') && ~isempty(d{k}.document_id)
        v{end+1} = char(d{k}.document_id); %#ok<AGROW>
    elseif isfield(d{k}, 'value') && ~isempty(d{k}.value)
        v{end+1} = char(d{k}.value); %#ok<AGROW>
    end
end
end

function b = dropEdges(b, name)
d = b.depends_on;
if isstruct(d)
    b.depends_on = d(~strcmp({d.name}, name));
else
    b.depends_on = d(~cellfun(@(e) strcmp(char(e.name), name), d));
end
end

% ===================== v1 bodies, from NDI's writers =====================
% Copied from DID-matlab tests/+did2/+unittest/testResolveEpochProbemap.m
% (sessionBody, subjectBody, elementBody, derivedElementBody,
% elementEpochBody, ingestedRaw, daqsystemBody), which names each writer.

function v1 = oneRig(tag, ee, tied)
% a session, a subject, a probe, a unit sorted from it and the unit's
% element_epoch EE; TIED adds the rig (a daqsystem named vhspike2) and the
% ingested epoch whose probe map row names it
sid = ['sess_' tag];
v1 = {sessionBody(['sd_' tag], sid, 'ref'), subjectBody(['specimen_' tag], sid, 'L'), ...
    elementBody(['el_probe_' tag], sid, 'tet', '1', 'n-trode', 1, ['specimen_' tag]), ...
    derivedElementBody(['el_neuron_' tag], sid, 'n1', 'spikes', ['el_probe_' tag], ...
        ['specimen_' tag]), ee};
if tied
    v1 = [v1, {ingestedRaw(['ing_' tag], sid, char(ee.epochid.epochid), ...
        probemap({{'tet', '1', 'n-trode', 'vhspike2:ai1-4', 'L'}}), ['nav_daq_' tag]), ...
        daqsystemBody(['daq_' tag], sid, 'vhspike2')}, rigParts(['daq_' tag], sid)];
end
end

function v1 = twoRigs(P)
sid = 'sess_w';
v1 = [{sessionBody('sd_w', sid, 'ref'), subjectBody('specimen_w', sid, 'L'), ...
    elementBody('el_probe_a', sid, 'tetA', '1', 'n-trode', 1, 'specimen_w'), ...
    elementBody('el_probe_b', sid, 'tetB', '1', 'n-trode', 1, 'specimen_w'), ...
    derivedElementBody('el_neuron_a', sid, 'na', 'spikes', 'el_probe_a', 'specimen_w'), ...
    derivedElementBody('el_neuron_b', sid, 'nb', 'spikes', 'el_probe_b', 'specimen_w'), ...
    elementEpochBody('ee_a', sid, 'el_neuron_a', 't00w', P.DevA, P.ExpA), ...
    elementEpochBody('ee_b', sid, 'el_neuron_b', 't00w', P.DevB, P.ExpB), ...
    ingestedRaw('ing_a', sid, 't00w', ...
        probemap({{'tetA', '1', 'n-trode', 'vhspike2:ai1-4', 'L'}}), 'nav_daq_a'), ...
    ingestedRaw('ing_b', sid, 't00w', ...
        probemap({{'tetB', '1', 'n-trode', 'vhvis_spike2:ai1-4', 'L'}}), 'nav_daq_b'), ...
    daqsystemBody('daq_a', sid, 'vhspike2'), daqsystemBody('daq_b', sid, 'vhvis_spike2')}, ...
    rigParts('daq_a', sid), rigParts('daq_b', sid)];
end

function pm = probemap(rows)
% ndi.epoch.epochprobemap_daqsystem serialize(): a header, then one
% tab-separated row {name, reference, type, devicestring, subjectstring}
pm = sprintf('name\treference\ttype\tdevicestring\tsubjectstring\n');
for i = 1:numel(rows)
    r = rows{i};
    pm = [pm, sprintf('%s\t%s\t%s\t%s\t%s\n', r{1}, r{2}, r{3}, r{4}, r{5})]; %#ok<AGROW>
end
end

function v1 = sessionBody(docId, sessionId, reference)
v1 = struct();
v1.document_class = struct( ...
    'definition',         '$NDIDOCUMENTPATH/session.json', ...
    'validation',         '$NDISCHEMAPATH/session.json', ...
    'class_name',         'session', ...
    'property_list_name', 'session', ...
    'class_version',      1, ...
    'superclasses',       struct('definition', '$NDIDOCUMENTPATH/base.json'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-03-23T13:47:40.237Z');
v1.session = struct('reference', reference);
end

function v1 = subjectBody(docId, sessionId, localId)
v1 = struct();
v1.document_class = struct('class_name', 'subject', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.subject = struct('local_identifier', localId, 'description', '');
end

function el = elementBody(docId, sessionId, name, reference, typ, direct, subjectId)
el = struct();
el.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
el.depends_on = struct('name', {'subject_id'}, 'value', {subjectId});
el.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
el.element = struct('ndi_element_class', 'ndi.probe.timeseries.mfdaq', ...
    'name', name, 'reference', reference, 'type', typ, 'direct', direct);
end

function el = derivedElementBody(docId, sessionId, name, typ, underlyingId, subjectId)
el = struct();
el.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
el.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, ...
    'value', {underlyingId, subjectId});
el.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
el.element = struct('ndi_element_class', 'ndi.neuron', ...
    'name', name, 'reference', '1', 'type', typ, 'direct', 0);
end

function v1 = elementEpochBody(docId, sessionId, elementId, epochId, devT, expT)
% +ndi/element.m addepoch: epoch_clock a comma-separated list, t0_t1 2-by-N
% (columns = clocks), the samples attached as epoch_binary_data.vhsb. EXPT
% empty: dev_local_time only (every 20211116 element_epoch).
v1 = struct();
v1.document_class = struct('class_name', 'element_epoch', 'class_version', '1.0.0', ...
    'superclasses', [struct('class_name', 'base', 'class_version', '1.0.0'), ...
                     struct('class_name', 'epochid', 'class_version', '1.0.0')]);
v1.depends_on = struct('name', 'element_id', 'value', elementId);
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
if isempty(expT)
    v1.element_epoch = struct('epoch_clock', 'dev_local_time', 't0_t1', devT);
else
    v1.element_epoch = struct('epoch_clock', 'dev_local_time,exp_global_time', ...
        't0_t1', [devT(:), expT(:)]);
end
v1.epochid = struct('epochid', epochId);
v1.files = struct('file_list', {{'epoch_binary_data.vhsb'}}, ...
    'file_info', struct('name', 'epoch_binary_data.vhsb', 'locations', ...
        struct('delete_original', 0, 'uid', ['vhsb_' docId], ...
            'location', ['/data/' epochId '/' docId '.vhsb'], 'parameters', '', ...
            'location_type', 'file', 'ingest', 1)));
end

function v1 = ingestedRaw(docId, sessionId, epochId, probemapValue, navigatorId)
v1 = struct();
v1.document_class = struct( ...
    'definition',         '$NDIDOCUMENTPATH/ingestion/epochfiles_ingested.json', ...
    'validation',         '$NDISCHEMAPATH/ingestion/epochfiles_ingested_schema.json', ...
    'class_name',         'epochfiles_ingested', ...
    'property_list_name', 'epochfiles_ingested', ...
    'class_version',      1, ...
    'superclasses',       struct('definition', '$NDIDOCUMENTPATH/base.json'));
v1.depends_on = struct('name', 'filenavigator_id', 'value', navigatorId);
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-03-23T13:47:40.237Z');
v1.epochfiles_ingested = struct('epoch_id', epochId, ...
    'files', {{['epochid://' epochId]}}, 'epochprobemap', probemapValue);
end

function v1 = daqsystemBody(docId, sessionId, deviceName)
v1 = struct();
v1.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', deviceName, 'datestamp', '2024-05-01T00:00:00.000Z');
v1.daqsystem = struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq');
v1.depends_on = struct('name', {'filenavigator_id', 'daqreader_id'}, ...
    'id', {['nav_' docId], ['rdr_' docId]});
end

function c = rigParts(systemId, sessionId)
% the v1 navigator and reader a daqsystem names (daqsystemBody: nav_<id>,
% rdr_<id>), as NDI writes them for a Spike2 rig: every file kind has a
% decided format term, so the rig is stated (DID-matlab testStatedRigs,
% spike2Rig)
nav = struct('document_class', struct('class_name', 'filenavigator', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0')), ...
    'base', struct('id', ['nav_' systemId], 'session_id', sessionId, 'name', '', ...
        'datestamp', '2024-05-01T00:00:00.000Z'), ...
    'filenavigator', struct('ndi_filenavigator_class', 'ndi.file.navigator.epochdir', ...
        'fileparameters', '{ ''reference.txt'', ''.*\.smr\>'', ''vhspike2_channelgrouping.txt'' }', ...
        'epochprobemap_class', 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', ...
        'epochprobemap_fileparameters', '{ ''vhspike2_channelgrouping.txt'' }'));
rdr = struct('document_class', struct('class_name', 'daqreader', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0')), ...
    'base', struct('id', ['rdr_' systemId], 'session_id', sessionId, 'name', '', ...
        'datestamp', '2024-05-01T00:00:00.000Z'), ...
    'daqreader', struct('ndi_daqreader_class', 'ndi.daq.reader.mfdaq.cedspike2'));
c = {nav, rdr};
end
