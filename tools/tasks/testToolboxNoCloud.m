function testToolboxNoCloud(varargin)
%testToolboxNoCloud Run the NDI test suite excluding the cloud package.
%
%   This mirrors matbox.tasks.testToolbox but filters out tests that
%   live in tests/+ndi/+unittest/+cloud so the cloud-specific tests can
%   be run in a separate workflow.

    import matlab.unittest.TestSuite
    import matlab.unittest.TestRunner
    import matlab.unittest.plugins.CodeCoveragePlugin
    import matlab.unittest.plugins.XMLPlugin
    import matlab.unittest.plugins.codecoverage.CoberturaFormat
    import matlab.unittest.selectors.HasTag

    options = parseOptions(varargin{:});

    projectRootDir = nditools.projectdir();
    nditools.installRequirements(fullfile(projectRootDir, 'tests'))

    testFolder = fullfile(projectRootDir, "tests");
    codeFolder = fullfile(projectRootDir, "src");
    oldpath = addpath(genpath(testFolder), genpath(codeFolder));
    finalize = onCleanup(@()(path(oldpath))); %#ok<NASGU>

    outputDirectory = fullfile(projectRootDir, "docs", "reports");
    if ~isfolder(outputDirectory)
        mkdir(outputDirectory)
    end

    % Discover tests by folder (not by package namespace) so tests that
    % share the ndi.unittest.* namespace from other repos on the MATLAB
    % path (e.g. ndi-ontology-matlab) are not picked up here.
    suite = TestSuite.fromFolder(testFolder, "IncludingSubfolders", true);

    % fromFolder drops a class that cannot load with only a warning
    % (VH-Lab/NDI-matlab#1526). Check the whole folder, cloud classes
    % included, before any filter; fail after the run.
    loadReport = nditools.checkTestClassesLoaded(suite, testFolder);

    suite = excludeCloudTests(suite);

    if isenv('GITHUB_ACTIONS') && strcmp(getenv('GITHUB_ACTIONS'), 'true')
        suite = suite.selectIf(~HasTag("Graphical"));
    end

    runner = TestRunner.withTextOutput("Verbosity", options.Verbosity);

    codecoverageFileName = fullfile(outputDirectory, "codecoverage.xml");
    mfileListing = dir(fullfile(codeFolder, '**', '*.m'));
    codecoverageFileList = fullfile({mfileListing.folder}, {mfileListing.name});

    runner.addPlugin(XMLPlugin.producingJUnitFormat(fullfile(outputDirectory, 'test-results.xml')));
    runner.addPlugin(CodeCoveragePlugin.forFile(codecoverageFileList, ...
        'Producing', CoberturaFormat(codecoverageFileName)));

    results = runner.run(suite);

    createTestResultBadge(results, projectRootDir)
    displayTestResultSummary(results)

    % Guard against a silently-empty suite. assertSuccess() on an empty
    % TestResult array does NOT fail, so a build where test discovery found
    % nothing would otherwise report success (and publish a green badge). Fail
    % explicitly instead. createTestResultBadge above has already written a
    % non-green "no tests" badge for this case.
    assert(numel(results) > 0, 'NDI:test:noTestsDiscovered', ...
        'Test discovery found no tests to run; failing rather than reporting success.');

    assert(loadReport.ok, 'NDI:test:testClassNotLoaded', '%s', loadReport.message);

    results.assertSuccess();
end

function suite = excludeCloudTests(suite)
    if isempty(suite)
        return
    end
    names = string({suite.Name});
    keep = ~startsWith(names, "ndi.unittest.cloud.");
    suite = suite(keep);
end

function options = parseOptions(varargin)
    p = inputParser();
    p.addParameter("Verbosity", "Terse");
    p.KeepUnmatched = true;
    p.parse(varargin{:});
    options = p.Results;
end

function createTestResultBadge(results, projectRootDir)
    numTests = numel(results);
    numPassedTests = sum([results.Passed]);
    numFailedTests = sum([results.Failed]);

    % Decision logic (including the zero-tests -> non-green guard) is factored
    % into nditools.testBadgeColorMessage so it can be unit-tested.
    [color, message] = nditools.testBadgeColorMessage(...
        numTests, numPassedTests, numFailedTests);
    % The badge is cosmetic: never let a failure to draw it (e.g. pybadges
    % failing to import on a new Python) fail the test run. Test results
    % alone decide pass/fail.
    try
        matbox.utility.createBadgeSvg("tests", message, color, projectRootDir)
    catch ME
        warning('NDI:test:badgeCreationFailed', ...
            'Could not create the tests badge (%s): %s', ME.identifier, ME.message);
    end
end

function displayTestResultSummary(testResults)
    fprintf(['Test result summary:\n', ...
        '   %d Passed, %d Failed, %d Incomplete.\n', ...
        '   %.04f seconds testing time.\n'], ...
        sum([testResults.Passed]), ...
        sum([testResults.Failed]), ...
        sum([testResults.Incomplete]), ...
        sum([testResults.Duration]))
end
