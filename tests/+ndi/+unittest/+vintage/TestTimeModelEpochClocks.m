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
%
%   THE FIXTURE is one v2 session written with ndi.setup.V2.createSession in
%   the shapes DID-matlab writes (did2.convert.epochTime,
%   did2.convert.epochDuringTime): two rigs recording one epoch. The reader's
%   rig owns a dev_local_time and an exp_global_time time, written
%   exp_global_time first; the other rig owns a dev_local_time time with other
%   numbers. Its recording names the epoch's during time.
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
            % the fixture's rigs are in the configuration shape (written as
            % acquisition configurations, or v1 daqsystems whose file kinds
            % have no decided format term, so they are not stated), which
            % did-schema retires on the flat-switch branch ([DAQ setup is
            % statements about the rig], [clock alignment setup is statements
            % about the rigs], Jess Haley, 2026-12-10); tested on a schema
            % that keeps it, as the other configuration-shape fixtures are
            % (NDI 08b7778dd, DID-matlab 5283210a)
            ndi.unittest.flat.useConfigurationSchema(testCase);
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

            % the two rigs and their devices
            sysId = char(ndi.ido.unique_id());
            rig = ndi.setup.V2.rigDevice('dab1', sysId, sid);
            sys = did2.build.document(ndi.vintage.acquisitionConfigurationClass(), struct('name', 'dab1'), ...
                'Edges', struct('reader_id', P.ReaderId, ...
                'epoch_file_pattern_id', 'pattern_test', 'device_id', ndi.document.idOf(rig{1})), ...
                'Id', sysId, S{:});
            otherId = char(ndi.ido.unique_id());
            otherRig = ndi.setup.V2.rigDevice('other1', otherId, sid);
            other = did2.build.document(ndi.vintage.acquisitionConfigurationClass(), struct('name', 'other1'), ...
                'Edges', struct('reader_id', 'reader_other', ...
                'epoch_file_pattern_id', 'pattern_other', 'device_id', ndi.document.idOf(otherRig{1})), ...
                'Id', otherId, S{:});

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

            docs = [{sys, rig{1}, other, otherRig{1}, epoch, during, oth, exp, loc}, {obs, body}];
            % the epoch's session, as the writers state it where membership is
            % stated (ndi.setup.V2.epochSessionLink; nothing otherwise)
            docs = [docs, ndi.setup.V2.epochSessionLink(epoch, sid)];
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
    end
end
