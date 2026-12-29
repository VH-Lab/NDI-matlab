function testCloudApi(varargin)
    import matlab.unittest.TestSuite
    import matlab.unittest.TestRunner
    import matlab.unittest.plugins.XMLPlugin

    projectRootDir = nditools.projectdir();
    nditools.installRequirements(fullfile(projectRootDir, 'tests'))

    suite = TestSuite.fromPackage('ndi.unittest.cloud', ...
        'IncludingSubpackages', true);
    % fromPackage drops a class that cannot load with only a warning
    % (VH-Lab/NDI-matlab#1526); fail after the run if one did.
    loadReport = nditools.checkTestClassesLoaded(suite, ...
        fullfile(projectRootDir, 'tests', '+ndi', '+unittest', '+cloud'));

    runner = TestRunner.withTextOutput('OutputDetail', 'Detailed');
    % The workflows that call this (test-cloud-api.yml,
    % test-cloud-api-crossplatform.yml) publish
    % docs/reports/test-results.xml; write it, as testCloudApiPart and
    % testToolboxNoCloud do (#1026).
    outputDirectory = fullfile(projectRootDir, "docs", "reports");
    if ~isfolder(outputDirectory)
        mkdir(outputDirectory)
    end
    runner.addPlugin(XMLPlugin.producingJUnitFormat(fullfile(outputDirectory, 'test-results.xml')));
    results = runner.run(suite);
    display(results)
    assert(loadReport.ok, 'NDI:test:testClassNotLoaded', '%s', loadReport.message);
    results.assertSuccess()
end
