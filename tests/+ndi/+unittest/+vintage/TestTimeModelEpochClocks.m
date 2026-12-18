classdef TestTimeModelEpochClocks < matlab.unittest.TestCase
%TESTTIMEMODELEPOCHCLOCKS A migrated epoch's clocks, read from the time model's times.
%
%   The time model's counterpart of the removed TestEpochClockOrder (did-schema #449,
%   #306). An epoch names no time ([times are linked from the time, not the
%   epoch]) and a recording names one, the epoch's "during" time ([an
%   interaction has one time]), so NDI reads an epoch's clocks from the
%   times framed by it:
%     WHOSE  T7 [every epoch clock time names its system's device] (Jess
%            Haley, 2026-12-03): the times whose clock_owner_id is the
%            reader's system's device;
%     ORDER  T6 [an epoch's main clock is its seconds clock] (Jess Haley,
%            2026-12-03): dev_local_time first, then the fixed order
%            (ndi.v2.epochClockOrder), whatever order the database holds;
%     VALUES a date clock's t0_t1 is v1's datenum, read back from the ISO
%            text DID-matlab writes ([a datenum is written to microseconds],
%            VH-Lab/DID-matlab#567).
%     APPROX an approx_ clock, written as the bare clock with clock_tolerance
%            5 s (did2.convert.epochTime), reads back with its prefix, as
%            DID-matlab's round trip rebuilds it ([epoch date clocks fixed in
%            the time-model pass]: "NDI's readers return v1's epoch table
%            exactly"; did-schema #306).
%
%   THE FIXTURE is one v2 session written with ndi.setup.V2.createSession in
%   the shapes DID-matlab writes (did2.convert.epochTime,
%   did2.convert.epochDuringTime): two rigs recording one epoch. The reader's
%   rig owns a dev_local_time and an exp_global_time time, written
%   exp_global_time first; the other rig owns a dev_local_time time with other
%   numbers. Its recording names the epoch's during time. Two more epochs
%   of the reader's rig, epoch_b and epoch_c, hold a dev_local_time time and
%   an approx_exp_global_time and an approx_utc time respectively.
%
%   Filtered (never passed) unless the schema declares the time model
%   (did2.convert.timeModel) and did2.convert.epochTime is present.

    properties
        Dir
        Session
    end

    properties (Constant)
        ReaderId = 'reader_test'
        DevT = [0 79.951065917968748]
        ExpT = [738328.64514620253 738328.64607156208]
        OtherT = [0 12.5]
    end

    methods (TestClassSetup)
        function writeSession(testCase)
            % the fixture's rigs are stated: each is its device entity, and
            % its reader's id is the id of the "epoch file format" assertion
            % about that device ([DAQ setup is statements about the rig],
            % Jess Haley, 2026-12-10; [rig v1 ids by own file; syncgraph
            % rebuilt] (1); ndi.vintage.readerSystems). Until 2026-12-15 they
            % were acquisition configurations on the configuration set
            % (did-schema 8f79be1d); that shape is gone ([configuration shape
            % removed]).
            testCase.assumeTrue(~isempty(which('did2.convert.epochTime')) ...
                && ~isempty(which('did2.convert.timeModel')), ...
                'did2.convert.epochTime (DID-matlab V2, #580) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'term_registry_meta.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with a term registry');
            testCase.assumeTrue(did2.convert.timeModel(), ...
                'the schema does not declare the time model (did-schema #449)');

            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
            sid = char(ndi.ido.unique_id());
            T = @(node) ndi.setup.V2.registeredTerm(node);
            S = {'SessionId', sid, 'Validate', false};
            P = ndi.unittest.vintage.TestTimeModelEpochClocks;

            % the two rigs: their devices, and the format assertions their
            % readers' ids went to
            rig = ndi.setup.V2.entityDocuments('device', struct('name', 'dab1'), struct(), 'SessionId', sid);
            sys = rig{1};
            otherRig = ndi.setup.V2.entityDocuments('device', struct('name', 'other1'), struct(), 'SessionId', sid);
            other = otherRig{1};
            dabMat = {struct('node', 'EMPTY:0000556', 'name', 'Dabrowska lab MAT layout')};
            sysFormat = ndi.setup.V2.rigFileFormatAssertions(ndi.document.idOf(sys), dabMat, ...
                {'.*\.mat'}, sid, 'Ids', {P.ReaderId});
            otherFormat = ndi.setup.V2.rigFileFormatAssertions(ndi.document.idOf(other), dabMat, ...
                {'.*\.mat'}, sid, 'Ids', {'reader_other'});

            epochType = did2.convert.registeredTerm( ...
                did2.build.vocabulary('entity_type', 'epoch'), 'recording epoch');
            epoch = did2.build.document('entity', ...
                struct(ndi.v2.flatFieldName('entity', 'type'), epochType, 'local_identifier', 'epoch_a'), ...   % entity_type flat
                'SessionId', sid, 'Validate', false);
            eid = ndi.document.idOf(epoch);
            dev = ndi.document.idOf(rig{1});
            exp = did2.convert.epochTime(eid, 'exp_global_time', P.ExpT(1), P.ExpT(2), ...
                'Owner', dev, 'SessionId', sid);
            loc = did2.convert.epochTime(eid, 'dev_local_time', P.DevT(1), P.DevT(2), ...
                'Owner', dev, 'SessionId', sid);
            oth = did2.convert.epochTime(eid, 'dev_local_time', P.OtherT(1), P.OtherT(2), ...
                'Owner', ndi.document.idOf(otherRig{1}), 'SessionId', sid);
            during = did2.convert.epochDuringTime(eid, sid);

            bytes = fullfile(testCase.Dir, 'segment.bin');
            fid = fopen(bytes, 'w');
            fwrite(fid, zeros(1, 8), 'double');
            fclose(fid);
            obs = did2.build.statement('observation', 'subject_test', T('PATO:0000008'), [], ...
                'DataBody', true, 'AcquisitionSystemId', ndi.document.idOf(sys), ...
                'TimeReferenceIds', {ndi.document.idOf(during)}, S{:}, 'ValueKind', 'velocity');
            body = did2.build.opaqueBody(ndi.document.idOf(obs), T('EDAM:format_2333'), ...
                'Fields', struct(ndi.v2.fieldName('filename'), 'ai_group1_seg.nbf_#'), S{:});
            body = ndi.setup.V2.attachFile(body, 'body_data_0', bytes);

            docs = [{sys, other}, sysFormat, otherFormat, {epoch, during, oth, exp, loc}, {obs, body}];
            % the epoch's session, as the writers state it where membership is
            % stated (ndi.setup.V2.epochSessionLink; nothing otherwise)
            docs = [docs, ndi.setup.V2.epochSessionLink(epoch, sid)];
            % the approx_ epochs: v1's approx_<clock>, written as the clock
            % with clock_tolerance 5 s
            approx = {'epoch_b', 'approx_exp_global_time'; 'epoch_c', 'approx_utc'};
            for k = 1:size(approx, 1)
                ep = did2.build.document('entity', ...
                    struct(ndi.v2.flatFieldName('entity', 'type'), epochType, ...
                    'local_identifier', approx{k, 1}), 'SessionId', sid, 'Validate', false);
                epId = ndi.document.idOf(ep);
                dt = did2.convert.epochTime(epId, approx{k, 2}, P.ExpT(1), P.ExpT(2), ...
                    'Owner', dev, 'SessionId', sid);
                lt = did2.convert.epochTime(epId, 'dev_local_time', P.DevT(1), P.DevT(2), ...
                    'Owner', dev, 'SessionId', sid);
                dur = did2.convert.epochDuringTime(epId, sid);
                o = did2.build.statement('observation', 'subject_test', T('PATO:0000008'), [], ...
                    'DataBody', true, 'AcquisitionSystemId', ndi.document.idOf(sys), ...
                    'TimeReferenceIds', {ndi.document.idOf(dur)}, S{:}, 'ValueKind', 'velocity');
                b = did2.build.opaqueBody(ndi.document.idOf(o), T('EDAM:format_2333'), ...
                    'Fields', struct(ndi.v2.fieldName('filename'), 'ai_group1_seg.nbf_#'), S{:});
                b = ndi.setup.V2.attachFile(b, 'body_data_0', bytes);
                docs = [docs, {ep, dur, dt, lt, o, b}, ndi.setup.V2.epochSessionLink(ep, sid)]; %#ok<AGROW>
            end
            sessionDir = fullfile(testCase.Dir, 'session');
            mkdir(sessionDir);
            testCase.Session = ndi.setup.V2.createSession(sessionDir, 'time model epoch clocks', ...
                'SessionId', sid, 'Documents', docs, 'Validate', false);
        end
    end

    methods (Test)
        function testOneEpochReadsItsRigsClocksInTheFixedOrder(testCase)
            P = ndi.unittest.vintage.TestTimeModelEpochClocks;
            A = ndi.vintage.ingestedArchive(testCase.Session, P.ReaderId, 'epoch_a', ...
                'Channels', false);
            testCase.verifyEqual(A.epochclock, {'dev_local_time', 'exp_global_time'}, A.clock_problem);
            testCase.verifyEqual(A.t0_t1, {P.DevT, P.ExpT});
        end

        function testClocksOnlyReadsTheSame(testCase)
            P = ndi.unittest.vintage.TestTimeModelEpochClocks;
            for useIndex = [false true true]
                M = ndi.vintage.ingestedArchives(testCase.Session, P.ReaderId, ...
                    {'epoch_a'}, 'ClocksOnly', true, 'UseIndex', useIndex);
                what = sprintf(' (UseIndex %d)', useIndex);
                testCase.assertTrue(isKey(M, 'epoch_a'), ['epoch_a not read' what]);
                A = M('epoch_a');
                testCase.verifyEqual(A.epochclock, {'dev_local_time', 'exp_global_time'}, ...
                    ['epoch_a' what]);
                testCase.verifyEqual(A.t0_t1, {P.DevT, P.ExpT}, ['epoch_a' what]);
            end
        end

        function testAnApproxClockReadsBackWithItsPrefix(testCase)
            % one case per approx_ clock the migration writes (an
            % approx_dev_global_time is not migrated: [dev_global_time unit
            % is measured]); epoch_a above is the exact case, unchanged
            P = ndi.unittest.vintage.TestTimeModelEpochClocks;
            cases = {'epoch_b', 'approx_exp_global_time'; 'epoch_c', 'approx_utc'};
            for k = 1:size(cases, 1)
                A = ndi.vintage.ingestedArchive(testCase.Session, P.ReaderId, cases{k, 1}, ...
                    'Channels', false);
                testCase.verifyEqual(A.epochclock, {'dev_local_time', cases{k, 2}}, ...
                    [cases{k, 1} ': ' A.clock_problem]);
                testCase.verifyEqual(A.t0_t1, {P.DevT, P.ExpT}, cases{k, 1});
            end
            for useIndex = [false true]
                M = ndi.vintage.ingestedArchives(testCase.Session, P.ReaderId, ...
                    cases(:, 1)', 'ClocksOnly', true, 'UseIndex', useIndex);
                for k = 1:size(cases, 1)
                    what = sprintf('%s (UseIndex %d)', cases{k, 1}, useIndex);
                    testCase.assertTrue(isKey(M, cases{k, 1}), [what ' not read']);
                    A = M(cases{k, 1});
                    testCase.verifyEqual(A.epochclock, {'dev_local_time', cases{k, 2}}, what);
                    testCase.verifyEqual(A.t0_t1, {P.DevT, P.ExpT}, what);
                end
            end
        end
    end
end
