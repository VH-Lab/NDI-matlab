classdef TestStimulusLogOwner < matlab.unittest.TestCase
%TESTSTIMULUSLOGOWNER A stimulus system's events are read from their presentation as from the v1 archive.
%
%   Decided by Jess Haley, 2026-11-19 [stimulus log owned by its
%   presentation] (did-schema docs/plans/did_v2_standing_wiring_plan.md): an
%   epoch's stimulus-system archive files, the event file
%   `evmktx_group1_seg.nbf_1` and `channel_list.bin` (read by
%   ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2), become a data body
%   of that epoch's stimulus-presentation manipulation. The archive document
%   then goes. NDI reads them first ("siblings first"). Where the epoch has
%   no presentation, the archive is carried as v1, a needs_mapping carry
%   (carry-222): Decided by Jess Haley, 2026-12-26 [an unmatched stimulus
%   log is carried as v1] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md), which replaces [stimulus
%   log fallback is a manipulation] (2026-11-25: a manipulation of the
%   epoch's subject owned the log, the stimulator its instrument and
%   NCIT:C41210 "Stimulus" its variable).
%
%   THE FIXTURE is one v2 session (ndi.setup.V2.createSession), two epochs
%   recorded by two systems: an Intan-like system (its own reader) with a
%   recording observation naming its clock reference, and the stimulus
%   system (reader vhlabvisspike2), whose clock reference for the same epoch
%   states another extent and is named by nothing, as DID-matlab writes it
%   when the log moves to a presentation.
%     epoch_s1   the log's two files are opaque bodies of a presentation
%                manipulation (no acquisition system named), their notes
%                opening with ndi.vintage.ingestedStimulusLogKey
%     epoch_s10  the epoch has no presentation, so its log is the v1
%                `daqreader_mfdaq_epochdata_ingested` archive, carried as v1
%                ([an unmatched stimulus log is carried as v1]; DID-matlab
%                resolveEpochProbemap, carry-222) and written through
%                ndi.session/database_add, as a kept v1 document is stored
%                (stamped did_v1); the reader reads it the v1 way
%                (ndi.daq.reader/getingestedarchive, vintage 'v1'). Until
%                that decision this epoch's log was owned by a fallback
%                manipulation of the subject (NCIT:C41210)
%   The epoch ids are chosen so one is a prefix of the other.
%
%   WHAT "THE SAME EVENTS AS THE V1 ARCHIVE" MEANS HERE. With the v1
%   archive, ndi.daq.reader.mfdaq/readevents_epochsamples_ingested copies
%   the archive's attached `evmktx_group1_seg.nbf_1` out of the document
%   (ndi.database.fun.copydocfile2temp) and expands it with
%   ndi.compress.expand_eventmarktext, then keeps the events in [t0 t1]. So
%   the v1 read of an epoch is that expansion of the file the archive
%   attached; these tests compare the reader's v2 read with it, channel by
%   channel, and the channel list with the one NDI's writer wrote.
%
%   Filtered (never passed) when did2.build, did2.convert, a v2 schema with a
%   term registry, or NDI-compress is missing.

    properties
        Dir
        Session
        Files
        ReaderDoc
    end

    properties (Constant)
        IntanReaderId = 'reader_intan_test'
        StimT = [0 9.5]       % the stimulus system's extent of epoch_s1
        IntanT = [0 10.25]    % the Intan system's extent of the same epoch
        Types = {'event', 'marker'}
        Numbers = [1 2]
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
            testCase.assumeTrue(~isempty(which('did2.build.timeReference')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.convert.registeredTerm')), ...
                'did2.convert (DID-matlab V2) is not on the path');
            testCase.assumeFalse(isempty(which('ndi.compress.compress_eventmarktext')), ...
                'NDI-compress is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'term_registry_meta.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with a term registry');

            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
            P = ndi.unittest.vintage.TestStimulusLogOwner;
            % the stimulus reader: its id is the v1 daqreader document's
            testCase.ReaderDoc = ndi.document('daqreader');
            readerId = char(testCase.ReaderDoc.id());
            sid = char(ndi.ido.unique_id());
            T = @(node) ndi.setup.V2.registeredTerm(node);
            S = {'SessionId', sid, 'Validate', false};

            % each rig's device, named by the rig's name, and the format
            % assertion its reader's id went to
            stimRig = ndi.setup.V2.entityDocuments('device', struct('name', 'vhvis_spike2'), struct(), 'SessionId', sid);
            intanRig = ndi.setup.V2.entityDocuments('device', struct('name', 'vhintan'), struct(), 'SessionId', sid);
            stimSys = stimRig{1};
            intanSys = intanRig{1};
            stimFormat = ndi.setup.V2.rigFileFormatAssertions(ndi.document.idOf(stimSys), ...
                {struct('node', 'openminds:contentTypes/application_vnd.spike2.sonpy.son', ...
                'name', 'application/vnd.spike2.sonpy.son')}, {'.*\.smr'}, sid, 'Ids', {readerId});
            intanFormat = ndi.setup.V2.rigFileFormatAssertions(ndi.document.idOf(intanSys), ...
                {struct('node', 'EMPTY:0000549', 'name', 'Intan RHD format')}, {'.*\.rhd'}, sid, ...
                'Ids', {P.IntanReaderId});
            epochType = did2.convert.registeredTerm( ...
                did2.build.vocabulary('entity_type', 'epoch'), 'recording epoch');

            % the files NDI's ingest writes for a stimulus epoch
            testCase.Files = struct();
            [testCase.Files.ev1, testCase.Files.cl] = P.writeLog(testCase.Dir, 's1', 0);
            [testCase.Files.ev10, ~] = P.writeLog(testCase.Dir, 's10', 100);
            bytes = fullfile(testCase.Dir, 'segment.bin');
            fid = fopen(bytes, 'w');
            fwrite(fid, zeros(1, 8), 'double');
            fclose(fid);

            docs = [{stimSys, intanSys}, stimFormat, intanFormat];
            for e = {'epoch_s1', 'epoch_s10'}
                lid = e{1};
                epoch = did2.build.document('entity', ...
                    struct(ndi.v2.flatFieldName('entity', 'type'), epochType, 'local_identifier', lid), S{:});   % entity_type flat
                % THE TIME MODEL (did-schema #449): the epoch's during
                % time and one time per (clock, system), each owned by
                % its system's device (T7 [every epoch clock time names
                % its system's device]); a statement names one time, the
                % during time ([an interaction has one time])
                during = did2.convert.epochDuringTime(ndi.document.idOf(epoch), sid);
                stimClock = did2.convert.epochTime(ndi.document.idOf(epoch), 'dev_local_time', ...
                    P.StimT(1), P.StimT(2), 'Owner', ndi.document.idOf(stimRig{1}), 'SessionId', sid);
                intanClock = did2.convert.epochTime(ndi.document.idOf(epoch), 'dev_local_time', ...
                    P.IntanT(1), P.IntanT(2), 'Owner', ndi.document.idOf(intanRig{1}), 'SessionId', sid);
                named = @(clock) {ndi.document.idOf(during)};
                % the Intan system's recording, naming its own clock
                rec = did2.build.statement('observation', 'subject_test', T('PATO:0000008'), [], ...
                    'DataBody', true, 'AcquisitionSystemId', ndi.document.idOf(intanSys), ...
                    'TimeReferenceIds', named(intanClock), S{:}, ...
                    'ValueKind', 'velocity');
                ai = did2.build.opaqueBody(ndi.document.idOf(rec), T('EDAM:format_2333'), ...
                    'Fields', struct(ndi.v2.fieldName('filename'), 'ai_group1_seg.nbf_#'), S{:});
                ai = ndi.setup.V2.attachFile(ai, 'body_data_0', bytes);
                % intanClock is written first, so a read that took the first
                % reference onto the epoch would take the Intan extent
                docs = [docs, {epoch, during, intanClock, stimClock, rec, ai}]; %#ok<AGROW>
                % the epoch's session, as the writers state it where membership
                % is stated (ndi.setup.V2.epochSessionLink; nothing otherwise)
                docs = [docs, ndi.setup.V2.epochSessionLink(epoch, sid)]; %#ok<AGROW>
                if strcmp(lid, 'epoch_s1')
                    % the presentation: a manipulation timed onto the epoch,
                    % naming no acquisition system
                    owner = did2.build.statement('manipulation', 'subject_test', ...
                        T('PATO:0000008'), [], 'DataBody', true, ...
                        'TimeReferenceIds', {ndi.document.idOf(during)}, S{:}, 'ValueKind', 'velocity');
                    docs = [docs, {owner, ...
                        P.logBody(owner, lid, readerId, 'evmktx_group1_seg.nbf_#', testCase.Files.ev1, T, S), ...
                        P.logBody(owner, lid, readerId, 'channel_list.bin', testCase.Files.cl, T, S)}]; %#ok<AGROW>
                end
                % epoch_s10 has no presentation: no v2 document owns its log
                % ([an unmatched stimulus log is carried as v1]); its v1
                % archive is added below
            end
            sessionDir = fullfile(testCase.Dir, 'session');
            mkdir(sessionDir);
            testCase.Session = ndi.setup.V2.createSession(sessionDir, 'stimulus log owner', ...
                'SessionId', sid, 'Documents', docs, 'Validate', false);
            % the carried v1 archive of epoch_s10, as the migration keeps it
            % (carry-222)
            testCase.Session.database_add(P.v1Archive(readerId, 'epoch_s10', sid, ...
                testCase.Files.ev10, testCase.Files.cl, P.StimT));
        end
    end

    methods (Test)
        function testTheLogIsFoundOnItsPresentation(testCase)
            A = ndi.vintage.ingestedArchive(testCase.Session, testCase.readerId(), 'epoch_s1');
            testCase.verifyEqual(sort(A.bodies.keys), ...
                sort({'channel_list.bin', 'evmktx_group1_seg.nbf_#'}), ...
                'the presentation''s log bodies are not the archive''s series');
            want = ndi.file.type.mfdaq_epoch_channel(testCase.Files.cl).channel_information;
            testCase.verifyTrue(isequaln(A.channels, want), ...
                'the channel list read from the presentation is not the one the ingest wrote');
        end

        function testTheEventsAreTheV1Archives(testCase)
            % ndi.daq.reader.mfdaq/readevents_epochsamples_ingested, as the
            % stimulus system reads its events, against the v1 read: the
            % archive's attached event file, expanded
            P = ndi.unittest.vintage.TestStimulusLogOwner;
            reader = ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2(testCase.Session, ...
                testCase.ReaderDoc);
            testCase.assertEqual(char(reader.id()), testCase.readerId());
            for e = {{'epoch_s1', testCase.Files.ev1}, {'epoch_s10', testCase.Files.ev10}}
                lid = e{1}{1};
                [ct, cn, Tv1, Dv1] = P.expandFile(e{1}{2});
                for k = 1:numel(P.Types)
                    i = find(strcmp(ct, P.Types{k}) & cn == P.Numbers(k));
                    testCase.assertNumElements(i, 1, 'the v1 file does not hold the channel');
                    [t, d] = reader.readevents_epochsamples_ingested(P.Types(k), P.Numbers(k), ...
                        {['epochid://' lid]}, -Inf, Inf, testCase.Session);
                    testCase.verifyEqual(t, Tv1{i}, sprintf('%s %s %d: the times differ', ...
                        lid, P.Types{k}, P.Numbers(k)));
                    testCase.verifyEqual(d(:), Dv1{i}(:), sprintf('%s %s %d: the data differ', ...
                        lid, P.Types{k}, P.Numbers(k)));
                end
            end
        end

        function testTheClockIsTheStimulusSystems(testCase)
            % no recording names the stimulus system's clock on epoch_s1; the
            % Intan system's reference, written first, is not read.
            % UPDATED 2026-12-26 ([an unmatched stimulus log is carried as
            % v1]): epoch_s10 has no v2 log, so only epoch_s1 is read from
            % v2 bodies; epoch_s10's clock is its v1 archive's epoch table
            P = ndi.unittest.vintage.TestStimulusLogOwner;
            A = ndi.vintage.ingestedArchive(testCase.Session, testCase.readerId(), 'epoch_s1', ...
                'Channels', false);
            testCase.verifyEqual(A.epochclock, {'dev_local_time'}, ['epoch_s1: ' A.clock_problem]);
            testCase.verifyEqual(A.t0_t1, {P.StimT}, 'epoch_s1: the extent is not the stimulus system''s');
            V1 = testCase.stimulusReader().getingestedarchive({'epochid://epoch_s10'}, testCase.Session);
            testCase.assertEqual(V1.vintage, 'v1', 'epoch_s10 is not read from its v1 archive');
            et = V1.doc.document_properties.daqreader_epochdata_ingested.epochtable;
            testCase.verifyEqual(cellstr(et.epochclock), {'dev_local_time'});
            % and the Intan system still reads its own
            A = ndi.vintage.ingestedArchive(testCase.Session, P.IntanReaderId, 'epoch_s1', ...
                'Channels', false);
            testCase.verifyEqual(A.t0_t1, {P.IntanT});
            testCase.verifyFalse(isKey(A.bodies, 'evmktx_group1_seg.nbf_#'), ...
                'the Intan reader read the stimulus system''s log');
        end

        function testTheEpochsAreNotConfused(testCase)
            % epoch_s1 is a prefix of epoch_s10: each reads its own event file
            A = ndi.vintage.ingestedArchive(testCase.Session, testCase.readerId(), 'epoch_s1');
            got = testCase.bytesOf(A, 'evmktx_group1_seg.nbf_1');
            testCase.verifyEqual(got, testCase.bytesOfFile(testCase.Files.ev1));
            % epoch_s10's log is its carried v1 archive's attached file
            B = testCase.stimulusReader().getingestedarchive({'epochid://epoch_s10'}, testCase.Session);
            testCase.assertEqual(B.vintage, 'v1');
            [tname, ~] = ndi.database.fun.copydocfile2temp(B.doc, testCase.Session, ...
                'evmktx_group1_seg.nbf_1', '.nbf.tgz');
            got = testCase.bytesOfFile(tname);
            delete(tname);
            testCase.verifyEqual(got, testCase.bytesOfFile(testCase.Files.ev10));
        end

        function testAnUnmatchedLogIsTheCarriedV1Archive(testCase)
            % INVERTED 2026-12-26: [an unmatched stimulus log is carried as
            % v1] (Decided by Jess Haley, 2026-12-26, did-schema
            % did_v2_go_forward_class_audit.md), replacing [stimulus log
            % fallback is a manipulation] (2026-11-25). This test asserted
            % that epoch_s10's log was owned by a manipulation of the subject,
            % the stimulator its instrument and NCIT:C41210 its variable. Now
            % no v2 body holds it, no such manipulation is written, and the
            % reader finds the v1 archive carried whole (carry-222)
            M = ndi.vintage.ingestedStimulusLogBodies(testCase.Session, ...
                testCase.readerId(), {'epoch_s10'});
            testCase.verifyFalse(isKey(M, 'epoch_s10'), ...
                'a v2 body holds the log of an epoch with no presentation');
            A = testCase.stimulusReader().getingestedarchive({'epochid://epoch_s10'}, testCase.Session);
            testCase.assertEqual(A.vintage, 'v1');
            p = A.doc.document_properties;
            testCase.verifyEqual(char(p.document_class.class_name), 'daqreader_mfdaq_epochdata_ingested');
            testCase.verifyEqual(char(p.epochid.epochid), 'epoch_s10');
            hits = testCase.Session.database_search(ndi.v2.isaQuery('manipulation'));
            for k = 1:numel(hits)
                v = ndi.v2.blockOf(ndi.v2.props(hits{k}), 'statement', 'variable');
                testCase.verifyFalse(isstruct(v) && isfield(v, 'node') && strcmp(char(v.node), 'NCIT:C41210'), ...
                    'a fallback manipulation of the subject was written');
            end
        end

        function testAnotherReaderReadsNoLog(testCase)
            testCase.verifyError(@() ndi.vintage.ingestedArchive(testCase.Session, ...
                'reader_nobody', 'epoch_s1'), 'NDI:daq:reader:ingestedNoRecording');
        end

        function testBatchedReadsTheSame(testCase)
            % ndi.vintage.ingestedArchives, as the epoch table reads it:
            % documents, then clocks only without and with the derived index
            % UPDATED 2026-12-26: epoch_s10's log is a carried v1 archive
            % ([an unmatched stimulus log is carried as v1]), which the
            % batched v2 read does not cover; epoch_s1 is read
            ids = {'epoch_s1'};
            for mode = {{false, false}, {true, false}, {true, true}, {true, true}}
                clocksOnly = mode{1}{1};
                useIndex = mode{1}{2};
                M = ndi.vintage.ingestedArchives(testCase.Session, testCase.readerId(), ids, ...
                    'ClocksOnly', clocksOnly, 'UseIndex', useIndex);
                what = sprintf(' (ClocksOnly %d, UseIndex %d)', clocksOnly, useIndex);
                for k = 1:numel(ids)
                    testCase.assertTrue(isKey(M, ids{k}), ['not read at once: ' ids{k} what]);
                    A = ndi.vintage.ingestedArchive(testCase.Session, testCase.readerId(), ids{k}, ...
                        'Channels', false);
                    B = M(ids{k});
                    testCase.verifyEqual(B.epochclock, A.epochclock, [ids{k} what]);
                    testCase.verifyEqual(B.t0_t1, A.t0_t1, [ids{k} what]);
                    if ~clocksOnly
                        testCase.verifyEqual(sort(B.bodies.keys), sort(A.bodies.keys), [ids{k} what]);
                    end
                end
            end
        end
    end

    methods (Access = private)
        function id = readerId(testCase)
            id = char(testCase.ReaderDoc.id());
        end

        function reader = stimulusReader(testCase)
            reader = ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2(testCase.Session, ...
                testCase.ReaderDoc);
        end

        function b = bytesOf(testCase, A, filename)
            [tname, ~] = ndi.vintage.ingestedArchiveFile(testCase.Session, A, filename, '.nbf.tgz');
            b = testCase.bytesOfFile(tname);
            delete(tname);
        end
    end

    methods (Static, Access = private)
        function b = bytesOfFile(f)
            fid = fopen(f, 'r');
            b = fread(fid, Inf, 'uint8=>uint8');
            fclose(fid);
        end

        function [evFile, clFile] = writeLog(dir, tag, shift)
            % the event file and channel list NDI's mfdaq ingest writes
            % (ndi.daq.reader.mfdaq/ingest_epochfiles) for an event and a
            % marker channel; SHIFT makes each epoch's events its own
            P = ndi.unittest.vintage.TestStimulusLogOwner;
            T = {shift + [0.5; 1.25; 3.0], shift + [0.75; 2.5]};
            D = {ones(3, 1), [7; 2]};
            stem = fullfile(dir, ['ev_' tag]);
            ndi.compress.compress_eventmarktext(P.Types, P.Numbers, T, D, stem);
            evFile = [stem '.nbf.tgz'];
            ch = struct('name', {'e1', 'mk2'}, 'type', P.Types, 'time_channel', {NaN, NaN}, ...
                'sample_rate', {NaN, NaN}, 'offset', {0, 0}, 'scale', {1, 1});
            clFile = fullfile(dir, ['cl_' tag '.bin']);
            [ok, msg] = ndi.file.type.mfdaq_epoch_channel(ch).writeToFile(clFile);
            assert(logical(ok), msg);
        end

        function body = logBody(owner, lid, readerId, series, file, T, S)
            % one of the log's files as DID-matlab's resolveEpochProbemap
            % writes it when the log moves: an opaque_body of its owner,
            % its notes opening with the key
            notes = [ndi.vintage.ingestedStimulusLogKey(lid, readerId) ...
                ' The ingested recording of epoch ' lid ': v1 attached file series ' ...
                series ', carried as attached (1 member(s)).'];
            body = did2.build.opaqueBody(ndi.document.idOf(owner), T('EDAM:format_2333'), ...
                'Fields', struct(ndi.v2.fieldName('filename'), series), 'Notes', notes, S{:});
            body = ndi.setup.V2.attachFile(body, 'body_data_0', file);
        end

        function d = v1Archive(readerId, lid, sid, evFile, clFile, t0t1)
            % the v1 archive NDI's mfdaq ingest writes for a stimulus epoch
            % (ndi.daq.reader.mfdaq/ingest_epochfiles_plan and
            % ingest_attach_segments): its event file and channel list
            % attached, its epoch table, its reader; the migration keeps it
            % whole when the epoch has no presentation (carry-222)
            params = struct('sample_analog_segment', 1e6, 'sample_digital_segment', 1e7);
            et = struct('epochclock', {{'dev_local_time'}}, ...
                't0_t1', ndi.fun.doc.t0_t1cell2array({t0t1}));
            d = ndi.document('daqreader_mfdaq_epochdata_ingested', ...
                'daqreader_mfdaq_epochdata_ingested', struct('parameters', params), ...
                'daqreader_epochdata_ingested', struct('epochtable', et), ...
                'epochid', struct('epochid', lid), 'base.session_id', sid);
            d = d.set_dependency_value('daqreader_id', readerId);
            % 'delete_original', 0: did.document/add_file deletes a local
            % original once database_add ingests it (its default for a file
            % location), and the fixture's other reads (epoch_s1's channel
            % list, the v1 expansion of this event file) need these files
            d = d.add_file('channel_list.bin', clFile, 'delete_original', 0);
            d = d.add_file('evmktx_group1_seg.nbf_1', evFile, 'delete_original', 0);
        end

        function [ct, cn, Tv, Dv] = expandFile(file)
            % the v1 read: the attached file, expanded as
            % readevents_epochsamples_ingested expands it
            stem = tempname();
            copyfile(file, [stem '.nbf.tgz']);
            c = onCleanup(@() delete([stem '.nbf.tgz']));
            [ct, cn, Tv, Dv] = ndi.compress.expand_eventmarktext(stem);
        end
    end
end
