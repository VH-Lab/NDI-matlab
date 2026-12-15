classdef vanHooser2012ExperimentTableTest < matlab.unittest.TestCase
    % VANHOOSER2012EXPERIMENTTABLETEST - tests of the typed part of
    % ndi.setup.conv.vhlab.vanHooser2012ExperimentTable and of
    % ndi.setup.conv.vhlab.studyExperimentTable
    %
    %   The part of the table that is read from the experiment directories
    %   needs the original data and vhlab-library-matlab, so it is not
    %   tested here.

    methods (Test)

        function testTypedTable(testCase)
            [T, epochT] = ndi.setup.conv.vhlab.vanHooser2012ExperimentTable();
            testCase.verifyEqual(height(T), 19);
            testCase.verifyEqual(numel(unique(T.experimentDate)), 19);
            testCase.verifyEqual(sum(T.rearing == "light"), 7);
            testCase.verifyEqual(sum(T.rearing == "dark"), 12);
            testCase.verifyTrue(all(T.readStatus == "not read"));
            testCase.verifyFalse(any(T.eyesOpenEstimated)); % only set when the experiments are read
            testCase.verifyEmpty(epochT);
            testCase.verifyEqual(epochT.Properties.VariableNames, {'experimentDate', 'epochid', 'epochType'});
        end

        function testTrainingIsConsistent(testCase)
            T = ndi.setup.conv.vhlab.vanHooser2012ExperimentTable();
            for i = 1:height(T)
                directions = str2double(split(strtrim(T.trainingDirection(i))));
                directions = directions(~isnan(directions));
                switch T.trainingMode(i)
                    case "none"
                        testCase.verifyEqual(T.trainingType(i), "none");
                        testCase.verifyEmpty(directions);
                        testCase.verifyEqual(T.trainingHours(i), 0);
                    case "unidirectional"
                        testCase.verifyEqual(T.trainingType(i), "motion");
                        testCase.verifyNumElements(directions, 1);
                        testCase.verifyGreaterThan(T.trainingHours(i), 0);
                    case "bidirectional"
                        testCase.verifyEqual(T.trainingType(i), "motion");
                        testCase.verifyNumElements(directions, 2);
                        testCase.verifyEqual(mod(directions(2) - directions(1), 360), 180);
                        testCase.verifyGreaterThan(T.trainingHours(i), 0);
                    otherwise
                        testCase.verifyFail("Unknown training mode " + T.trainingMode(i));
                end
            end
            % all light-reared animals of this study were trained in one direction
            testCase.verifyTrue(all(T.trainingMode(T.rearing == "light") == "unidirectional"));
        end

        function testInventedSubjectIdentifiers(testCase)
            T = ndi.setup.conv.vhlab.vanHooser2012ExperimentTable();
            testCase.verifyEqual(T.subjectIdentifier(T.experimentDate == "2008-09-02"), ...
                "f728approx@fitzpatricklab.org");
            testCase.verifyEqual(T.subjectIdentifier(T.experimentDate == "2009-03-04"), ...
                "f754approx@fitzpatricklab.org");
            % the others are read from the experiments
            testCase.verifyEqual(sum(T.subjectIdentifier == ""), 17);
        end

        function testExperimentsOption(testCase)
            T = ndi.setup.conv.vhlab.vanHooser2012ExperimentTable('', 'Experiments', ["2008-06-18" "2009-03-18"]);
            testCase.verifyEqual(sort(T.experimentDate), ["2008-06-18"; "2009-03-18"]);
            testCase.verifyError(@() ndi.setup.conv.vhlab.vanHooser2012ExperimentTable('', ...
                'Experiments', "1999-01-01"), ...
                'ndi:setup:conv:vhlab:vanHooser2012ExperimentTable:UnknownExperiment');
        end

        function testMissingDirectories(testCase)
            parentDir = tempname();
            mkdir(parentDir);
            testCase.addTeardown(@() rmdir(parentDir, 's'));
            [T, epochT] = ndi.setup.conv.vhlab.vanHooser2012ExperimentTable(parentDir);
            testCase.verifyTrue(all(T.readStatus == "missing"));
            testCase.verifyEmpty(epochT);
        end

        function testStudyExperimentTable(testCase)
            [T, epochT] = ndi.setup.conv.vhlab.studyExperimentTable("Li2008", '', "2006-11-30");
            testCase.verifyEqual(T.experimentDate, "2006-11-30");
            testCase.verifyTrue(all(epochT.experimentDate == "2006-11-30"));
            testCase.verifyNotEmpty(epochT);
            allT = ndi.setup.conv.vhlab.studyExperimentTable("Li2008");
            testCase.verifyEqual(height(allT), 12);
            testCase.verifyError(@() ndi.setup.conv.vhlab.studyExperimentTable("Li2008", '', "1999-01-01"), ...
                'ndi:setup:conv:vhlab:studyExperimentTable:UnknownExperiment');
            T2012 = ndi.setup.conv.vhlab.studyExperimentTable("VanHooser2012");
            testCase.verifyEqual(height(T2012), 19);
        end
    end
end
