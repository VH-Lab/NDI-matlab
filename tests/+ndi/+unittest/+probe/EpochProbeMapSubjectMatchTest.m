classdef EpochProbeMapSubjectMatchTest < matlab.unittest.TestCase
    % EPOCHPROBEMAPSUBJECTMATCHTEST - ndi.probe/epochprobemapmatch must check the subject
    %
    % Two probes with the same name, reference, and type but different subjects
    % are different probes (see ndi.session/getprobes). Each must match only the
    % epochprobemap records that name its own subject, whether the record gives
    % the subject's local identifier or its document ID. See VH-Lab/NDI-matlab
    % issue 1012.

    properties
        Session
        TempDir
        SubjectIdA
        SubjectIdB
        ProbeA
        ProbeB
    end

    methods (TestMethodSetup)
        function setupSession(testCase)
            testCase.TempDir = tempname;
            mkdir(testCase.TempDir);
            testCase.Session = ndi.session.dir('test_session', testCase.TempDir);

            subjectA = ndi.subject('wildtype1@test', 'subject A');
            docA = subjectA.newdocument();
            subjectB = ndi.subject('otrcre1@test', 'subject B');
            docB = subjectB.newdocument();
            testCase.Session.database_add({docA, docB});
            testCase.SubjectIdA = docA.id();
            testCase.SubjectIdB = docB.id();

            testCase.ProbeA = ndi.probe.timeseries.mfdaq(testCase.Session, ...
                'cell1', 1, 'patch-Vm', 'wildtype1@test');
            testCase.ProbeB = ndi.probe.timeseries.mfdaq(testCase.Session, ...
                'cell1', 1, 'patch-Vm', 'otrcre1@test');
        end
    end

    methods (TestMethodTeardown)
        function teardownSession(testCase)
            if exist(testCase.TempDir, 'dir')
                rmdir(testCase.TempDir, 's');
            end
        end
    end

    methods (Test)
        function testProbesHaveDifferentSubjects(testCase)
            testCase.verifyEqual(testCase.ProbeA.subject_id, testCase.SubjectIdA);
            testCase.verifyEqual(testCase.ProbeB.subject_id, testCase.SubjectIdB);
        end

        function testMatchByLocalIdentifier(testCase)
            epm = [ ...
                ndi.epoch.epochprobemap_daqsystem('cell1', 1, 'patch-Vm', 'dev:ai1', 'wildtype1@test'); ...
                ndi.epoch.epochprobemap_daqsystem('cell1', 1, 'patch-Vm', 'dev:ai1', 'otrcre1@test')];
            testCase.verifyEqual(testCase.ProbeA.epochprobemapmatch(epm), [true false]);
            testCase.verifyEqual(testCase.ProbeB.epochprobemapmatch(epm), [false true]);
        end

        function testMatchBySubjectDocumentId(testCase)
            epm = [ ...
                ndi.epoch.epochprobemap_daqsystem('cell1', 1, 'patch-Vm', 'dev:ai1', testCase.SubjectIdA); ...
                ndi.epoch.epochprobemap_daqsystem('cell1', 1, 'patch-Vm', 'dev:ai1', testCase.SubjectIdB)];
            testCase.verifyEqual(testCase.ProbeA.epochprobemapmatch(epm), [true false]);
            testCase.verifyEqual(testCase.ProbeB.epochprobemapmatch(epm), [false true]);
        end

        function testNameReferenceTypeStillChecked(testCase)
            epm = [ ...
                ndi.epoch.epochprobemap_daqsystem('cell2', 1, 'patch-Vm', 'dev:ai1', 'wildtype1@test'); ...
                ndi.epoch.epochprobemap_daqsystem('cell1', 2, 'patch-Vm', 'dev:ai1', 'wildtype1@test'); ...
                ndi.epoch.epochprobemap_daqsystem('cell1', 1, 'patch-I', 'dev:ai1', 'wildtype1@test'); ...
                ndi.epoch.epochprobemap_daqsystem('cell1', 1, 'PATCH-VM', 'dev:ai1', 'wildtype1@test')];
            testCase.verifyEqual(testCase.ProbeA.epochprobemapmatch(epm), [false false false true]);
        end

        function testPrecomputedSubjectStrings(testCase)
            s = testCase.ProbeA.subjectmatchstrings();
            testCase.verifyTrue(any(strcmp(s, testCase.SubjectIdA)));
            testCase.verifyTrue(any(strcmp(s, 'wildtype1@test')));
            epm = ndi.epoch.epochprobemap_daqsystem('cell1', 1, 'patch-Vm', 'dev:ai1', 'otrcre1@test');
            testCase.verifyFalse(testCase.ProbeA.epochprobemapmatch(epm, s));
        end

        function testSubjectstringmatchEmptyMeansNoCheck(testCase)
            epm = ndi.epoch.epochprobemap_daqsystem('cell1', 1, 'patch-Vm', 'dev:ai1', 'otrcre1@test');
            testCase.verifyTrue(ndi.probe.subjectstringmatch(epm, {}));
            testCase.verifyFalse(ndi.probe.subjectstringmatch(epm, {'wildtype1@test'}));
        end

        function testEmptyRecordSubjectStillMatches(testCase)
            % a record that names no subject keeps the old name/reference/type behaviour
            epm = ndi.epoch.epochprobemap_daqsystem('cell1', 1, 'patch-Vm', 'dev:ai1', '');
            testCase.verifyTrue(testCase.ProbeA.epochprobemapmatch(epm));
            testCase.verifyTrue(testCase.ProbeB.epochprobemapmatch(epm));
        end

        function testCacheKeysDifferBySubject(testCase)
            [~, keyA] = testCase.ProbeA.getcache();
            [~, keyB] = testCase.ProbeB.getcache();
            testCase.verifyNotEmpty(keyA);
            testCase.verifyNotEqual(keyA, keyB, ...
                'Probes with different subjects must not share a cached epoch table.');
        end
    end
end
