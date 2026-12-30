classdef TestCalculationTimes < matlab.unittest.TestCase
%TESTCALCULATIONTIMES ndi.migrate.local frames each migrated calculation by
%   the epoch(s) its inputs' data come from.
%
%   Decided by Jess Haley, 2026-12-27 [a calculation's time is its data's
%   extent] (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#741, built in DID-matlab #767 as the batch pass
%   did2.convert.resolveCalculationTimes): "a calculation's time is the
%   stretch of data it was computed from, framed by the epoch(s) its inputs
%   come from". #741: "Where the inputs' extent cannot be found, the
%   migration report lists the calculation."
%
%   ndi.migrate.local runs the pass in its second pass, at the place
%   DID-matlab's corpus harness (runCorpusDiscovery) runs it: after
%   resolveClockAlignment, before carryUnnamedEntities. These tests show it
%   runs there, on a session whose database already holds v2 documents (a
%   re-run: ndi.migrate.local reads them, pass 1 hands them on, and the second
%   pass runs over them), built the way DID-matlab's own test of the pass
%   (tests/+did2/+unittest/testCalculationTimes.m) builds them:
%     - calc_one, whose input is framed during epoch E1, takes that time;
%     - calc_two, whose inputs are framed during E1 and during E2, takes one
%       time framed by both epochs, sorted, with no reading;
%     - calc_none, with no input, keeps the session's time and is listed.
%   Every report check starts with the denominators; the first test also
%   reads the line ndi.migrate.local prints for the pass.
%
%   Tests run with Validate=false, as TestMigrateLocal's do, so they assert
%   the wiring and the transform, not the schema. The mksqlite gate lives in
%   TestClassSetup; if mksqlite is missing the whole file is skipped.
%
%   Run with:  runtests('ndi.unittest.migrate.TestCalculationTimes')

    properties
        SessionRoot   % char, absolute path to a per-test session tree
        TermRegistryWas
    end

    methods (TestClassSetup)
        function gateOnMksqlite(testCase)
            if isempty(which('mksqlite'))
                assumeFail(testCase, ...
                    'mksqlite is not on the MATLAB path; skipping ndi.migrate.local tests.');
            end
            if isempty(which('did2.convert.resolveCalculationTimes'))
                assumeFail(testCase, ...
                    'DID-matlab has no did2.convert.resolveCalculationTimes (before #767).');
            end
        end
        function termRegistryOff(testCase)
            % the fixtures' terms are built with did2.build directly, as
            % DID-matlab's testCalculationTimes builds them
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
        end
    end

    methods (TestMethodSetup)
        function makeFreshSession(testCase)
            testCase.SessionRoot = tempname();
            mkdir(testCase.SessionRoot);
            mkdir(fullfile(testCase.SessionRoot, '.ndi'));
        end
    end

    methods (TestMethodTeardown)
        function cleanupSession(testCase)
            try
                if isfolder(testCase.SessionRoot)
                    rmdir(testCase.SessionRoot, 's');
                end
            catch
            end
        end
    end

    methods (Test)

        function testCalculationsTakeTheirInputsEpochs(testCase)
            docs = [base(), {epochEntity(EP1(), 't00001'), epochEntity(EP2(), 't00002'), ...
                duringEpoch(EP1()), duringEpoch(EP2()), ...
                calc(IN1(), {}, idOf(duringEpoch(EP1()))), ...
                calc(IN2(), {}, idOf(duringEpoch(EP2()))), ...
                calc(CALC_ONE(), {IN1()}, idOf(sessionTimeDoc())), ...
                calc(CALC_TWO(), {IN2(), IN1()}, idOf(sessionTimeDoc())), ...
                calc(CALC_NONE(), {}, idOf(sessionTimeDoc()))}];
            writeV2Database(testCase, docs);

            sessionRoot = testCase.SessionRoot; %#ok<NASGU> read by evalc
            logText = evalc('result = ndi.migrate.local(sessionRoot, ''Validate'', false);');
            verifyTrue(testCase, result.alreadyMigrated, ...
                'the fixture database was not read as the session''s v2 database');
            verifyTrue(testCase, isfield(result.secondPass, 'calculationTimeFold'), ...
                'ndi.migrate.local carries no calculationTimeFold report');
            rep = result.secondPass.calculationTimeFold;
            verifyTrue(testCase, isstruct(rep) && ~isempty(rep), ...
                ['resolveCalculationTimes reported nothing: ' stepErrorText(result)]);

            % denominators first
            verifyTrue(testCase, rep.ran);
            verifyGreaterThanOrEqual(testCase, rep.documents_inspected, numel(docs));
            verifyEqual(testCase, rep.calculations_seen, 5);
            verifyEqual(testCase, rep.already_framed, 2, 'in_1 and in_2 are framed by their epochs');
            verifyEqual(testCase, rep.on_session_time, 3);

            % one epoch: the input's own time; several: one time framed by both
            verifyEqual(testCase, rep.reframed, 2);
            verifyEqual(testCase, rep.reframed_input_time, 1, 'calc_one takes in_1''s time');
            verifyEqual(testCase, rep.reframed_several_epochs, 1, 'calc_two is framed by both epochs');
            verifyEqual(testCase, rep.times_added, 1, 'one time for the two epochs');
            verifyTrue(testCase, ismember(CALC_ONE(), rep.reframed_ids));
            verifyTrue(testCase, ismember(CALC_TWO(), rep.reframed_ids));

            % no input: kept on the session's time and listed
            verifyEqual(testCase, rep.not_found, 1);
            verifyEqual(testCase, rep.not_found_no_input, 1);
            verifyEqual(testCase, rep.not_found_ids, {CALC_NONE()});

            % the log line, denominators first
            verifyTrue(testCase, contains(logText, ['[migrate step]   ' ...
                'resolveCalculationTimes calculation times: ']), logText);
            verifyTrue(testCase, contains(logText, ['5 calculation(s) seen, ' ...
                '2 already framed, 3 on the session''s time; re-framed by their ' ...
                'inputs'' extent 2 (inputs'' own time 1, during one epoch 0, ' ...
                'during several epochs 1']), logText);
            verifyTrue(testCase, contains(logText, 'not found 1 (no input 1, '), logText);
        end

        function testASessionWithNoCalculationRunsThePassOverNothing(testCase)
            % the pass runs and says what it inspected; nothing is on the
            % session's time, so nothing is re-framed or listed
            writeV2Database(testCase, [base(), {epochEntity(EP1(), 't00001'), ...
                duringEpoch(EP1())}]);
            result = ndi.migrate.local(testCase.SessionRoot, 'Validate', false);
            rep = result.secondPass.calculationTimeFold;
            verifyTrue(testCase, isstruct(rep) && ~isempty(rep), ...
                ['resolveCalculationTimes reported nothing: ' stepErrorText(result)]);
            verifyTrue(testCase, rep.ran);
            verifyGreaterThan(testCase, rep.documents_inspected, 0);
            verifyEqual(testCase, rep.calculations_seen, 0);
            verifyEqual(testCase, rep.on_session_time, 0);
            verifyEqual(testCase, rep.reframed, 0);
            verifyEqual(testCase, rep.not_found, 0);
        end

    end
end

% ===================== fixtures ============================================

function writeV2Database(testCase, docs)
% the session's v2 database (did_v2.sqlite), holding DOCS, so that
% ndi.migrate.local reads it as an already-migrated session
ndiDir = fullfile(testCase.SessionRoot, '.ndi');
dst = ndi.database.implementations.database.did2sqlite.FILEIN(ndiDir);
list = cell(1, numel(docs));
for k = 1:numel(docs)
    d = docs{k};
    if ~isa(d, 'did2.document')
        d = did2.document(d);
    end
    list{k} = d;
end
db = did2.database.sqlitedb(dst);
db.add(list, 'Validate', false);
db.close();
verifyTrue(testCase, isfile(dst), 'the fixture database was not written');
end

function t = stepErrorText(result)
t = '';
if isfield(result, 'secondPassErrors') && isstruct(result.secondPassErrors) ...
        && isfield(result.secondPassErrors, 'steps')
    s = result.secondPassErrors.steps;
    if isstruct(s)
        t = strjoin(arrayfun(@(e) sprintf('%s: %s', e.step, e.message), s, ...
            'UniformOutput', false), '; ');
    end
end
end

function c = base()
c = {sessionEntity(), sessionTimeDoc()};
end

function id = SID()
id = 'aabb1122ccdd3344_5e55100000000001';
end

function t = TS()
t = '2024-06-01T12:00:00.000Z';
end

function id = EP1()
id = 'aabb1122ccdd3344_e90c000000000001';
end

function id = EP2()
id = 'aabb1122ccdd3344_e90c000000000002';
end

function id = IN1()
id = 'aabb1122ccdd3344_1a00000000000001';
end

function id = IN2()
id = 'aabb1122ccdd3344_1a00000000000002';
end

function id = CALC_ONE()
id = 'aabb1122ccdd3344_ca1c000000000001';
end

function id = CALC_TWO()
id = 'aabb1122ccdd3344_ca1c000000000002';
end

function id = CALC_NONE()
id = 'aabb1122ccdd3344_ca1c000000000003';
end

function id = ELEM()
id = 'aabb1122ccdd3344_e1e0000000000001';
end

function e = sessionEntity()
e = did2.build.document('entity', struct('type', struct('node', ...
    did2.build.vocabulary('entity_type', 'session'), 'name', 'session'), ...
    'local_identifier', 'session one'), ...
    'Id', SID(), 'SessionId', SID(), 'CreationTimestamp', TS(), 'Validate', false);
end

function e = epochEntity(id, lid)
% as did2.convert.epochMint mints it: type EMPTY:0000383 by node
t = did2.convert.registeredTerm(did2.build.vocabulary('entity_type', 'epoch'), ...
    'recording epoch');
e = did2.build.document('entity', struct('type', t, 'local_identifier', lid), ...
    'Id', id, 'SessionId', SID(), 'CreationTimestamp', TS(), 'Validate', false);
end

function t = sessionTimeDoc()
t = did2.convert.sessionTime(SID());
end

function t = duringEpoch(epochId)
t = did2.convert.epochDuringTime(epochId, SID());
end

function d = calc(id, inputs, timeId)
%CALC A calculation about element ELEM (value kind `time`, in a body), timed
%   by TIMEID, with its INPUTS (as DID-matlab's testCalculationTimes builds it)
args = {'ValueKind', 'time', 'DataBody', true, 'TimeReferenceIds', {timeId}, ...
    'SessionId', SID(), 'CreationTimestamp', TS(), 'Id', id, 'Validate', false};
if ~isempty(inputs)
    args = [args, {'InputIds', inputs}];
end
d = did2.build.statement('calculation', ELEM(), ...
    did2.convert.registeredTerm('GO:0001508', 'action potential'), [], args{:});
end

function id = idOf(d)
id = char(did2.document.idOf(d));
end
