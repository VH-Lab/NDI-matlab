classdef TestDevicesWithNoProbeTypeRow < matlab.unittest.TestCase
%TESTDEVICESWITHNOPROBETYPEROW A linked device whose type has no probetype row is counted.
%
%   Jess Haley, 2026-11-30 ("B. A", did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [devices with no probetype
%   row are counted]): a linked device (an element by its links) whose v1
%   type has no row in NDI's probetype2object.json, so that getelements /
%   ndi.vintage.rebuildableElements leaves it out with only a warning, is
%   counted in the migration report: how many, and which types (each with
%   its count), devices examined first (ndi.vintage.probeTypeCensus,
%   ndi.vintage.epochIndexBuild, ndi.migrate.local's RESULT.probeTypes). A
%   row is added to probetype2object.json only when a dataset has one.
%
%   Each device is linked by a recording observation made with it. The
%   control is a Cannula Device (NCIT:C50343, read back as
%   'intraoral-cannula', which probetype2object.json maps to
%   ndi.probe.timeseries.stimulator): it is not counted, and it is rebuilt.
%   'syringe-pump' (an "element type" assertion) has no row. The session
%   evaluates each query against the documents below
%   (ndi.unittest.vintage.evaluatingSession).

    methods (TestMethodSetup)
        function needSchema(testCase)
            testCase.assumeTrue(~isempty(getenv('DID_SCHEMA_PATH')), ...
                'DID_SCHEMA_PATH is not set (ndi.v2.vocabQuery reads it)');
        end
    end

    methods (Test)

        function testADeviceOfATypeWithNoRowIsCountedWithItsType(testCase)
            S = ndi.unittest.vintage.evaluatingSession([animal(), ...
                linkedDevice('cannula_1', cannulaKind()), ...
                linkedDevice('pump_1', typeAssertion('syringe-pump'))]);
            % message and id both cleared; the warning is left on, so a
            % census that raised it, shown or not, would be recorded here
            lastwarn('', '');
            R = ndi.vintage.probeTypeCensus(S);
            [~, id] = lastwarn();
            testCase.verifyNotEqual(id, 'NDI:vintage:elementClassNotRebuilt', ...
                'the census reports the count; it does not raise the read-time warning');
            testCase.verifyEqual(R.sessions_examined, 1);
            testCase.verifyEqual(R.elements_examined, 2, 'the denominator: both linked devices');
            testCase.verifyEqual(R.devices_examined, 2);
            testCase.verifyEqual(R.devices_no_probetype, 1, ...
                'the syringe pump, and not the cannula, has no probetype row');
            testCase.verifyEqual(R.left_out, 1);
            testCase.verifyEqual(numel(R.types), 1);
            testCase.verifyEqual(R.types(1).type, 'syringe-pump');
            testCase.verifyEqual(R.types(1).count, 1);
            testCase.verifyEqual(ndi.vintage.probeTypeCensus('text', R.types), 'syringe-pump (1)');
        end

        function testTheControlIsRebuiltAndTheReadStillWarns(testCase)
            % the control: the Cannula Device is a listed type, so it is
            % kept and its class rebuilt; the device with no row is left
            % out, with the read-time warning kept
            S = ndi.unittest.vintage.evaluatingSession([animal(), ...
                linkedDevice('cannula_1', cannulaKind()), ...
                linkedDevice('pump_1', typeAssertion('syringe-pump'))]);
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            docs = ndi.vintage.elementSubjectDocs(S);
            testCase.verifyEqual(sort(cellfun(@(d) char(d.id()), docs, 'UniformOutput', false)), ...
                {'cannula_1'; 'pump_1'}, 'both are elements by their links');
            f = ndi.vintage.elementFields(ndi.document(device('cannula_1')), S);
            testCase.verifyEqual(char(f.type), 'intraoral-cannula');
            testCase.verifyEqual(char(f.ndi_element_class), 'ndi.probe.timeseries.stimulator');
            [kept, left, report] = testCase.verifyWarning( ...
                @() ndi.vintage.rebuildableElements(S, docs), 'NDI:vintage:elementClassNotRebuilt');
            testCase.verifyEqual(cellfun(@(d) char(d.id()), kept, 'UniformOutput', false), ...
                {'cannula_1'}, 'the listed type is rebuilt and kept');
            testCase.verifyEqual(left, {'pump_1'});
            testCase.verifyEqual(report.devices_examined, 2);
            testCase.verifyEqual(report.devices_no_probetype, 1);
            % 'Warn', false: the same answer, and the warning not raised
            lastwarn('', '');
            [kept2, left2, report2] = ndi.vintage.rebuildableElements(S, docs, 'Warn', false);
            [~, id] = lastwarn();
            testCase.verifyNotEqual(id, 'NDI:vintage:elementClassNotRebuilt');
            testCase.verifyEqual(numel(kept2), numel(kept));
            testCase.verifyEqual(left2, left);
            testCase.verifyEqual(report2, report);
        end

        function testEachTypeCarriesItsCount(testCase)
            S = ndi.unittest.vintage.evaluatingSession([animal(), ...
                linkedDevice('pump_1', typeAssertion('syringe-pump')), ...
                linkedDevice('cannula_1', cannulaKind()), ...
                linkedDevice('pump_2', typeAssertion('syringe-pump')), ...
                linkedDevice('scale_1', typeAssertion('weighing-scale'))]);
            R = ndi.vintage.probeTypeCensus(S);
            testCase.verifyEqual(R.devices_examined, 4);
            testCase.verifyEqual(R.devices_no_probetype, 3);
            byType = containers.Map({R.types.type}, {R.types.count});
            testCase.verifyEqual(sort(byType.keys), {'syringe-pump', 'weighing-scale'});
            testCase.verifyEqual(byType('syringe-pump'), 2);
            testCase.verifyEqual(byType('weighing-scale'), 1);
        end

        function testASessionWithNoneReportsZero(testCase)
            % 0, not an omitted field: every count is there, and `types` is
            % an empty struct array with its fields
            S = ndi.unittest.vintage.evaluatingSession([animal(), ...
                linkedDevice('cannula_1', cannulaKind())]);
            R = ndi.vintage.probeTypeCensus(S);
            testCase.verifyEqual(R.devices_examined, 1, 'the denominator: the cannula');
            testCase.verifyEqual(R.devices_no_probetype, 0);
            testCase.verifyEqual(R.left_out, 0);
            testCase.verifyTrue(isstruct(R.types) && isempty(R.types));
            testCase.verifyTrue(all(isfield(R.types, {'type', 'count'})));
            testCase.verifyEqual(ndi.vintage.probeTypeCensus('text', R.types), 'none');
            % and with no element at all
            [kept, left, report] = ndi.vintage.rebuildableElements(S, cell(0, 1));
            testCase.verifyEmpty(kept);
            testCase.verifyEmpty(left);
            for f = {'elements_examined', 'devices_examined', 'left_out', 'devices_no_probetype'}
                testCase.verifyEqual(report.(f{1}), 0, f{1});
            end
            testCase.verifyTrue(all(isfield(report.types, {'type', 'count'})));
        end

        function testSessionsAddUp(testCase)
            % ndi.vintage.epochIndexBuild adds each session it opens
            a = struct('sessions_examined', 1, 'elements_examined', 3, 'devices_examined', 2, ...
                'left_out', 1, 'devices_no_probetype', 1, ...
                'types', struct('type', {'syringe-pump'}, 'count', {1}));
            b = struct('sessions_examined', 1, 'elements_examined', 2, 'devices_examined', 2, ...
                'left_out', 2, 'devices_no_probetype', 2, ...
                'types', struct('type', {'', 'syringe-pump'}, 'count', {1, 1}));
            R = ndi.vintage.probeTypeCensus('empty');
            testCase.verifyEqual(R.sessions_examined, 0);
            testCase.verifyEqual(R.devices_no_probetype, 0);
            R = ndi.vintage.probeTypeCensus('add', R, a);
            R = ndi.vintage.probeTypeCensus('add', R, b);
            testCase.verifyEqual(R.sessions_examined, 2);
            testCase.verifyEqual(R.elements_examined, 5);
            testCase.verifyEqual(R.devices_examined, 4);
            testCase.verifyEqual(R.devices_no_probetype, 3);
            testCase.verifyEqual(ndi.vintage.probeTypeCensus('text', R.types), ...
                'syringe-pump (2), (no type) (1)');
        end

        function testTheMigrationReportsIt(testCase)
            % ndi.migrate.local prints and returns the count, and the
            % epoch-table index build is where it is read
            code = fileread(which('ndi.migrate.local'));
            testCase.verifySubstring(code, 'result.probeTypes = probeTypeReport;');
            testCase.verifySubstring(code, 'devices with no probetype2object.json row');
            code = fileread(which('ndi.vintage.epochIndexBuild'));
            testCase.verifySubstring(code, 'ndi.vintage.probeTypeCensus(S)');
        end
    end
end

% ===================== the documents =======================================

function b = animal()
b = {ndi.migrate.internal.etaShape.entity('organism', ...
    struct('local_identifier', 'rat_1@lab.example'), 'Id', 'rat_1', ...
    'SessionId', 'sess_1', 'Datestamp', ds())};
end

function b = linkedDevice(id, kindOf)
% a device, the assertion giving its v1 type, and a recording made with it
b = {device(id), kindOf(id), ...
    ndi.migrate.internal.etaShape.statement('observation', 'voltage', 'rat_1', ...
        struct('node', '', 'name', 'voltage'), [], 'Id', ['rec_' id], ...
        'InstrumentId', id, 'SessionId', 'sess_1', 'Datestamp', ds())};
end

function p = device(id)
p = ndi.migrate.internal.etaShape.entity('device', ...
    struct('local_identifier', [id ' | 1'], 'name', id), 'Id', id, ...
    'SessionId', 'sess_1', 'Datestamp', ds());
end

function f = cannulaKind()
% the device kind DID-matlab writes for a v1 'intraoral-cannula'
% (did2.convert.elementDeviceKind)
f = @(id) ndi.migrate.internal.etaShape.statement('assertion', 'term', id, ...
    ndi.vintage.equipmentTypeVariable(), struct('node', 'NCIT:C50343', 'name', 'Cannula Device'), ...
    'Id', ['kind_' id], 'SessionId', 'sess_1', 'Datestamp', ds());
end

function f = typeAssertion(typeName)
% an "element type" assertion, as DID-matlab writes it for a type no device
% kind rebuilds
f = @(id) ndi.migrate.internal.etaShape.statement('assertion', 'term', id, ...
    struct('node', '', 'name', ndi.vintage.elementLabel('type')), ...
    struct('node', '', 'name', typeName), ...
    'Id', ['type_' id], 'SessionId', 'sess_1', 'Datestamp', ds());
end

function t = ds()
t = '2026-01-01T00:00:00.000Z';
end
