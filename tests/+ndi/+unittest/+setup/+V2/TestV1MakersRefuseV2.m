classdef TestV1MakersRefuseV2 < matlab.unittest.TestCase
%TESTV1MAKERSREFUSEV2 The frozen v1 makers refuse a v2 session, naming the v2 call.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-18 [v2 writer design]: "the v1 makers are frozen, refuse
%   to write into a v2 dataset once the writer lands (naming the
%   replacement call)". Part of the build tracked in VH-Lab/NDI-matlab#1451.
%
%   ndi.setup.NDIMaker.tableDocMaker, imageDocMaker and stimulusDocMaker
%   (given their session when made) and treatmentMaker/addTreatmentsFromTable
%   error with NDI:NDIMaker:v2Session on a session whose database is v2, the
%   message naming ndi.statement.create; on a v1 session they are made and
%   run as before. treatmentMaker refuses with doAdd false too. sessionMaker
%   with Overwrite refuses to erase an existing v2 session
%   (NDI:NDIMaker:v2SessionOverwrite), before erasing anything; a v1 session
%   with Overwrite is erased and recreated as before. subjectMaker already
%   writes v2 into a v2 session (TestMakersGivenSessionV2) and is not
%   refused.
%
%   Filtered (never passed) when DID-matlab's did2 database is missing.

    properties
        Dir
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(exist('did2.database.sqlitedb', 'class') == 8, ...
                'did2.database.sqlitedb (DID-matlab V2) is not on the path');
        end
    end

    methods (TestMethodSetup)
        function makeDir(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
        end
    end

    methods (Test)
        function testTableDocMakerRefusesAV2Session(testCase)
            S = testCase.v2Session();
            testCase.verifyRefused(@() ndi.setup.NDIMaker.tableDocMaker(S, 'dabrowska'), 'tableDocMaker');
        end

        function testImageDocMakerRefusesAV2Session(testCase)
            S = testCase.v2Session();
            testCase.verifyRefused(@() ndi.setup.NDIMaker.imageDocMaker(S), 'imageDocMaker');
        end

        function testStimulusDocMakerRefusesAV2Session(testCase)
            S = testCase.v2Session();
            testCase.verifyRefused(@() ndi.setup.NDIMaker.stimulusDocMaker(S, 'dabrowska'), 'stimulusDocMaker');
        end

        function testTreatmentMakerRefusesAV2Session(testCase)
            S = testCase.v2Session();
            T = testCase.emptyTreatmentTable();
            maker = ndi.setup.NDIMaker.treatmentMaker();
            testCase.verifyRefused(@() maker.addTreatmentsFromTable(S, T), 'treatmentMaker');
            % building the v1 documents without adding them is refused too
            testCase.verifyRefused(@() maker.addTreatmentsFromTable(S, T, 'doAdd', false), 'treatmentMaker');
        end

        function testSessionMakerOverwriteRefusesAV2Session(testCase)
            S = testCase.v2Session();
            sid = char(S.id());
            [~, folder] = fileparts(S.getpath());
            T = table({'ref2'}, {folder}, 'VariableNames', {'SessionRef', 'SessionPath'});
            try
                ndi.setup.NDIMaker.sessionMaker(testCase.Dir, T, 'Overwrite', true);
                testCase.verifyFail('sessionMaker with Overwrite erased a v2 session without an error');
            catch ME
                testCase.verifyEqual(ME.identifier, 'NDI:NDIMaker:v2SessionOverwrite', ME.message);
                testCase.verifySubstring(ME.message, 'removed deliberately');
                testCase.verifySubstring(ME.message, sid);
            end
            % nothing was erased: the folder still opens as the same v2 session
            again = ndi.session.dir(S.getpath());
            testCase.verifyTrue(again.writesV2(), 'the v2 database was replaced');
            testCase.verifyEqual(char(again.id()), sid);
            % without Overwrite the v2 session is opened, as before
            sm = ndi.setup.NDIMaker.sessionMaker(testCase.Dir, T);
            testCase.verifyEqual(char(sm.sessions{1}.id()), sid);
        end

        function testSessionMakerOverwriteStillRecreatesAV1Session(testCase)
            S = testCase.v1Session();
            sid = char(S.id());
            [~, folder] = fileparts(S.getpath());
            T = table({'ref1'}, {folder}, 'VariableNames', {'SessionRef', 'SessionPath'});
            sm = ndi.setup.NDIMaker.sessionMaker(testCase.Dir, T, 'Overwrite', true);
            testCase.assertNumElements(sm.sessions, 1);
            testCase.verifyFalse(sm.sessions{1}.writesV2());
            testCase.verifyNotEqual(char(sm.sessions{1}.id()), sid, ...
                'Overwrite did not erase and recreate the v1 session');
        end

        function testTheMakersStillTakeAV1Session(testCase)
            S = testCase.v1Session();
            testCase.verifyClass(ndi.setup.NDIMaker.tableDocMaker(S, 'dabrowska'), ...
                'ndi.setup.NDIMaker.tableDocMaker');
            testCase.verifyClass(ndi.setup.NDIMaker.imageDocMaker(S), 'ndi.setup.NDIMaker.imageDocMaker');
            testCase.verifyClass(ndi.setup.NDIMaker.stimulusDocMaker(S, 'dabrowska'), ...
                'ndi.setup.NDIMaker.stimulusDocMaker');
            [docs, report] = ndi.setup.NDIMaker.treatmentMaker().addTreatmentsFromTable(S, ...
                testCase.emptyTreatmentTable());
            testCase.verifyEmpty(docs);
            testCase.verifyEmpty(report.success);
        end
    end

    methods
        function verifyRefused(testCase, f, maker)
            try
                f();
                testCase.verifyFail(sprintf('%s wrote into a v2 session without an error', maker));
            catch ME
                testCase.verifyEqual(ME.identifier, 'NDI:NDIMaker:v2Session', ME.message);
                testCase.verifySubstring(ME.message, ['ndi.setup.NDIMaker.' maker]);
                testCase.verifySubstring(ME.message, 'ndi.statement.create', ...
                    'the refusal does not name the v2 call to use');
            end
        end

        function T = emptyTreatmentTable(~)
            T = table(cell(0, 1), cell(0, 1), 'VariableNames', {'subjectIdentifier', 'sessionPath'});
        end

        function S = v1Session(testCase)
            d = fullfile(testCase.Dir, ['v1_' ndi.ido.unique_id()]);
            mkdir(d);
            S = ndi.session.dir('ref1', d);
            testCase.assertFalse(S.writesV2(), 'a new folder was given a v2 database');
        end

        function S = v2Session(testCase)
            % a v2 session as TestMakersGivenSessionV2 opens one
            d = fullfile(testCase.Dir, ['v2_' ndi.ido.unique_id()]);
            ndiDir = fullfile(d, '.ndi');
            mkdir(ndiDir);
            sid = ndi.ido.unique_id();
            db = did2.database.sqlitedb(fullfile(ndiDir, ...
                ndi.database.implementations.database.did2sqlite.DEFAULTFILENAME()));
            db.close();
            vlt.file.str2text(fullfile(ndiDir, 'unique_reference.txt'), sid);
            vlt.file.str2text(fullfile(ndiDir, 'reference.txt'), 'ref2');
            S = ndi.session.dir(d);
            testCase.assertTrue(S.writesV2(), 'the session does not report its v2 database');
        end
    end
end
