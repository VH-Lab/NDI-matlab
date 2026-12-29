classdef CheckTestClassesLoadedTest < matlab.unittest.TestCase
    % CHECKTESTCLASSESLOADEDTEST - nditools.checkTestClassesLoaded catches a dropped class
    %
    % MATLAB's TestSuite.fromFolder drops a test class that cannot load with
    % only a warning, and the run passes (VH-Lab/NDI-matlab#1526: an
    % arguments block in a Test method hid TestBlobFixture and
    % TestSignedUrlSetJobScaling). These tests build a throwaway package with
    % one good test class, one that cannot load for that same reason, an
    % abstract test class, a plain class and a function file, and check what
    % the runners' load check reports for it.
    %
    % Authored without a local MATLAB runtime; needs MATLAB to validate/run.

    properties
        Folder char = ''
        Package char = ''
    end

    methods (TestMethodSetup)
        function buildPackage(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            import matlab.unittest.fixtures.PathFixture
            fx = testCase.applyFixture(TemporaryFolderFixture);
            testCase.Folder = fx.Folder;
            % A fresh package name per test: MATLAB caches class definitions.
            testCase.Package = ['ndiLoadCheck' char(randi([97 122], 1, 10))];
            pkgDir = fullfile(testCase.Folder, ['+' testCase.Package]);
            mkdir(pkgDir);

            writeLines(fullfile(pkgDir, 'GoodTest.m'), { ...
                'classdef GoodTest < matlab.unittest.TestCase'
                '    methods (Test)'
                '        function testOne(testCase)'
                '            testCase.verifyTrue(true);'
                '        end'
                '    end'
                'end'});
            writeLines(fullfile(pkgDir, 'BadTest.m'), { ...
                '% A Test method with an arguments block: MATLAB excludes the class.'
                'classdef BadTest < matlab.unittest.TestCase'
                '    methods (Test)'
                '        function testOne(testCase)'
                '            arguments'
                '                testCase (1,1) matlab.unittest.TestCase'
                '            end'
                '            testCase.verifyTrue(true);'
                '        end'
                '    end'
                'end'});
            writeLines(fullfile(pkgDir, 'AbstractBaseTest.m'), { ...
                'classdef (Abstract) AbstractBaseTest < matlab.unittest.TestCase'
                '    methods (Test)'
                '        function testInherited(testCase)'
                '            testCase.verifyTrue(true);'
                '        end'
                '    end'
                'end'});
            writeLines(fullfile(pkgDir, 'PlainHelper.m'), { ...
                'classdef PlainHelper'
                '    properties'
                '        Value = 1'
                '    end'
                'end'});
            writeLines(fullfile(pkgDir, 'helperFunction.m'), { ...
                'function y = helperFunction(x)'
                '    y = x;'
                'end'});

            testCase.applyFixture(PathFixture(testCase.Folder));
        end
    end

    methods (Test)

        function testExcludedClassIsAFailure(testCase)
            suite = matlab.unittest.TestSuite.fromFolder(testCase.Folder, ...
                'IncludingSubfolders', true);
            report = nditools.checkTestClassesLoaded(suite, testCase.Folder);

            testCase.verifyEqual(report.numFiles, 5);
            testCase.verifyEqual(report.numClassdefFiles, 4);
            testCase.verifyEqual(report.numTestClasses, 2, ...
                'GoodTest and BadTest are concrete test classes.');
            testCase.verifyEqual(report.numLoaded, 1, 'Only GoodTest loads.');
            testCase.verifyEqual(report.numAbstract, 1);
            testCase.verifyEqual(report.numNotTestCase, 1);
            testCase.verifyFalse(report.ok);
            testCase.verifyNumElements(report.failures, 1);
            testCase.verifyEqual(report.failures(1).className, ...
                [testCase.Package '.BadTest']);
            testCase.verifySubstring(report.message, 'BadTest');
        end

        function testAllLoadedIsOk(testCase)
            delete(fullfile(testCase.Folder, ['+' testCase.Package], 'BadTest.m'));
            suite = matlab.unittest.TestSuite.fromFolder(testCase.Folder, ...
                'IncludingSubfolders', true);
            report = nditools.checkTestClassesLoaded(suite, testCase.Folder);

            testCase.verifyTrue(report.ok);
            testCase.verifyEmpty(report.failures);
            testCase.verifyEqual(report.message, '');
            testCase.verifyEqual(report.numTestClasses, 1);
            testCase.verifyEqual(report.numLoaded, 1);
        end

        function testClassMissingFromTheSuiteIsAFailure(testCase)
            % A class that loads alone but is not in the suite passed in (a
            % suite built from the wrong folder, or filtered too early) is
            % also a failure: its tests do not run.
            delete(fullfile(testCase.Folder, ['+' testCase.Package], 'BadTest.m'));
            suite = matlab.unittest.TestSuite.fromFolder(testCase.Folder, ...
                'IncludingSubfolders', true);
            report = nditools.checkTestClassesLoaded(suite([]), testCase.Folder);

            testCase.verifyFalse(report.ok);
            testCase.verifyNumElements(report.failures, 1);
            testCase.verifyEqual(report.failures(1).className, ...
                [testCase.Package '.GoodTest']);
            testCase.verifySubstring(report.failures(1).reason, 'missing from the suite');
        end

    end
end

% ---------------------------------------------------------------------

function writeLines(file, lines)
    arguments
        file {mustBeTextScalar}
        lines cell
    end
    fid = fopen(file, 'w');
    assert(fid > 0, 'Could not open %s for writing.', file);
    closer = onCleanup(@() fclose(fid));
    fprintf(fid, '%s\n', lines{:});
end
