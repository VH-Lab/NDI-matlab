classdef SubjectMatchTest < matlab.unittest.TestCase
    % SubjectMatchTest - a probe-map row matches a probe only when it names the probe's subject
    %
    % VH-Lab/NDI-matlab#1322 (the v1 side is VH-Lab/NDI-matlab#1012):
    % ndi.session/getprobes makes one probe per name, reference, type and
    % subject, but ndi.probe/epochprobemapmatch matched rows on name,
    % reference and type only, so two subjects' probes with the same name,
    % reference and type claimed each other's epochs.
    %
    % The two-subject session has four epochs of one acquisition system
    % ('mockdev'), each with a probe map naming the probe 'stim' 1 'event':
    %   e1, e2   one row, subject ratA@test, channel dep1
    %   e3       one row, subject ratB@test, channel dep1
    %   e4       two rows: ratA@test on dep1 and ratB@test on dep2
    % The one-subject session (the control) has three epochs, each one
    % row naming ratA@test on dep1.

    properties
        Dirs = {}
    end

    methods (TestMethodTeardown)
        function removeDirs(testCase)
            for k = 1:numel(testCase.Dirs)
                if isfolder(testCase.Dirs{k})
                    rmdir(testCase.Dirs{k}, 's');
                end
            end
            testCase.Dirs = {};
        end
    end

    methods (Test)
        function testTwoSubjectsEachGetOnlyTheirOwnEpochs(testCase)
            [S, sid] = testCase.twoSubjectSession();
            [pA, pB] = testCase.probesBySubject(S, sid);

            % the collision this fixes: the same name, reference and type
            testCase.verifyEqual(pA.name, pB.name);
            testCase.verifyEqual(pA.reference, pB.reference);
            testCase.verifyEqual(pA.type, pB.type);

            testCase.verifyEqual(sort(testCase.epochFiles(S, pA.epochtable())), {'e1','e2','e4'});
            testCase.verifyEqual(sort(testCase.epochFiles(S, pB.epochtable())), {'e3','e4'});
            % read again in the other order: the cached tables stay apart
            testCase.verifyEqual(sort(testCase.epochFiles(S, pB.epochtable())), {'e3','e4'});
            testCase.verifyEqual(sort(testCase.epochFiles(S, pA.epochtable())), {'e1','e2','e4'});
            [~, kA] = getcache(pA);
            [~, kB] = getcache(pB);
            testCase.verifyNotEqual(kA, kB);
        end

        function testTwoSubjectsGetchanneldevinfo(testCase)
            [S, sid] = testCase.twoSubjectSession();
            [pA, pB] = testCase.probesBySubject(S, sid);
            % every epoch of each probe: its own channel only
            for P = {pA, pB}
                p = P{1};
                et = p.epochtable();
                files = testCase.epochFiles(S, et);
                for n = 1:numel(et)
                    [~, ~, devepoch, ~, channellist] = p.getchanneldevinfo(n);
                    testCase.verifyEqual(devepoch, {et(n).underlying_epochs(1).epoch_id}, ...
                        sprintf('%s epoch %s', p.subject_id, files{n}));
                    if strcmp(p.subject_id, sid.ratA)
                        testCase.verifyEqual(channellist, 1, files{n});
                    else
                        testCase.verifyEqual(channellist, (strcmp(files{n},'e4')+1), files{n});
                    end
                end
            end
            % e4 holds both subjects' rows: each probe gets one channel
            nA = find(strcmp(testCase.epochFiles(S, pA.epochtable()), 'e4'));
            nB = find(strcmp(testCase.epochFiles(S, pB.epochtable()), 'e4'));
            [~, ~, ~, ~, clA] = pA.getchanneldevinfo(nA);
            [~, ~, ~, ~, clB] = pB.getchanneldevinfo(nB);
            testCase.verifyEqual(clA, 1);
            testCase.verifyEqual(clB, 2);
        end

        function testBuildMultipleEpochTablesAgrees(testCase)
            [S, sid] = testCase.twoSubjectSession();
            [pA, pB] = testCase.probesBySubject(S, sid);
            fA = sort(testCase.epochFiles(S, pA.epochtable()));
            fB = sort(testCase.epochFiles(S, pB.epochtable()));
            S.cache.clear();
            et = ndi.probe.buildmultipleepochtables({pA, pB});
            testCase.verifyEqual(sort(testCase.epochFiles(S, et{1})), fA);
            testCase.verifyEqual(sort(testCase.epochFiles(S, et{2})), fB);
            testCase.verifyEqual(fA, {'e1','e2','e4'});
            testCase.verifyEqual(fB, {'e3','e4'});
        end

        function testOneSubjectUnchanged(testCase)
            % control: one subject, every epoch and channel as before
            rows = {{'ratA@test', 'dep1'}};
            [S, sid] = testCase.makeSession({'e1','e2','e3'}, {rows, rows, rows}, {'ratA@test'});
            P = S.getprobes();
            testCase.verifyNumElements(P, 1);
            p = P{1};
            testCase.verifyEqual(char(p.subject_id), sid.ratA);
            et = p.epochtable();
            testCase.verifyEqual(sort(testCase.epochFiles(S, et)), {'e1','e2','e3'});
            for n = 1:numel(et)
                [~, ~, ~, ~, channellist] = p.getchanneldevinfo(n);
                testCase.verifyEqual(channellist, 1);
            end
        end

        function testRowMatchRules(testCase)
            [S, sid] = testCase.twoSubjectSession();
            [pA, ~] = testCase.probesBySubject(S, sid);
            row = @(name, subj) ndi.epoch.epochprobemap_daqsystem(name, 1, 'event', 'mockdev:dep1', subj);
            % an empty subjectstring still matches, as before
            testCase.verifyTrue(logical(pA.epochprobemapmatch(row('stim', ''))));
            % the probe's subject, by local identifier or by document ID
            testCase.verifyTrue(logical(pA.epochprobemapmatch(row('stim', 'ratA@test'))));
            testCase.verifyTrue(logical(pA.epochprobemapmatch(row('stim', sid.ratA))));
            % another known subject: no match
            testCase.verifyFalse(logical(pA.epochprobemapmatch(row('stim', 'ratB@test'))));
            testCase.verifyFalse(logical(pA.epochprobemapmatch(row('stim', sid.ratB))));
            % control: the name still decides, whatever the subject
            testCase.verifyFalse(logical(pA.epochprobemapmatch(row('other', 'ratA@test'))));
            testCase.verifyFalse(logical(pA.epochprobemapmatch(row('other', ''))));
            % several rows at once, in order
            rows = [row('stim','ratA@test') row('stim','ratB@test') row('stim','') row('other','ratA@test')];
            testCase.verifyEqual(logical(pA.epochprobemapmatch(rows)), [true false true false]);
            % the subject read is returned for reuse
            [~, ids] = pA.epochprobemapmatch(row('stim', 'ratB@test'));
            testCase.verifyEqual(ids, {sid.ratA, 'ratA@test'});
        end
    end

    methods
        function [S, sid] = twoSubjectSession(testCase)
            A1 = {{'ratA@test', 'dep1'}};
            B1 = {{'ratB@test', 'dep1'}};
            AB = {{'ratA@test', 'dep1'}, {'ratB@test', 'dep2'}};
            [S, sid] = testCase.makeSession({'e1','e2','e3','e4'}, {A1, A1, B1, AB}, ...
                {'ratA@test', 'ratB@test'});
        end

        function [S, sid] = makeSession(testCase, epochs, rows, subjects)
            d = tempname;
            mkdir(d);
            testCase.Dirs{end+1} = d;
            S = ndi.session.dir('test_session', d);
            for k = 1:numel(epochs)
                fclose(fopen(fullfile(d, [epochs{k} '.bin']), 'w'));
                fid = fopen(fullfile(d, [epochs{k} '.epochprobemap.ndi']), 'wt');
                fprintf(fid, 'name\treference\ttype\tdevicestring\tsubjectstring\n');
                for r = 1:numel(rows{k})
                    fprintf(fid, 'stim\t1\tevent\tmockdev:%s\t%s\n', rows{k}{r}{2}, rows{k}{r}{1});
                end
                fclose(fid);
            end
            fn = ndi.file.navigator(S, {'#.bin', '#.epochprobemap.ndi'}, ...
                'ndi.epoch.epochprobemap_daqsystem', {'#.epochprobemap.ndi'});
            dev = ndi.daq.system.mfdaq('mockdev', fn, ndi.unittest.probe.MockDAQReader());
            S.daqsystem_add(dev);
            sid = struct();
            for k = 1:numel(subjects)
                subj = ndi.subject(subjects{k}, 'test subject');
                S.database_add(subj.newdocument(S)); % the session's vintage
                sid.(strtok(subjects{k}, '@')) = char(subj.id());
            end
        end

        function [pA, pB] = probesBySubject(testCase, S, sid)
            P = S.getprobes();
            testCase.assertNumElements(P, 2, 'one probe per subject');
            subj = cellfun(@(p) char(p.subject_id), P, 'UniformOutput', false);
            iA = find(strcmp(subj, sid.ratA));
            iB = find(strcmp(subj, sid.ratB));
            testCase.assertNumElements(iA, 1);
            testCase.assertNumElements(iB, 1);
            pA = P{iA};
            pB = P{iB};
        end

        function files = epochFiles(~, S, et)
            % the file stem ('e1') of each probe epoch's underlying device epoch
            dev = S.daqsystem_load('name', 'mockdev');
            if iscell(dev), dev = dev{1}; end
            files = cell(1, numel(et));
            for n = 1:numel(et)
                f = dev.filenavigator.getepochfiles(et(n).underlying_epochs(1).epoch_id);
                [~, stem] = fileparts(f{1});
                files{n} = strtok(stem, '.'); % 'e1.bin' or 'e1.epochprobemap.ndi'
            end
        end
    end
end
