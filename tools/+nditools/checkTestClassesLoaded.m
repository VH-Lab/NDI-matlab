function report = checkTestClassesLoaded(suite, testFolder)
% CHECKTESTCLASSESLOADED - did every test class under a folder load into the suite?
%
%   REPORT = nditools.checkTestClassesLoaded(SUITE, TESTFOLDER)
%
%   MATLAB's TestSuite.fromFolder / fromPackage DROP a test class that cannot
%   load, with only a warning ("... was excluded. Caused by: ..."), and the run
%   still passes. That hid ndi.unittest.test.lightsheet.TestBlobFixture and
%   ndi.unittest.cloud.bugreports.TestSignedUrlSetJobScaling on V2 (an
%   arguments block in a Test-block method; VH-Lab/NDI-matlab#1526) and
%   TestDatabaseHeldEpochs on #1525 (a misplaced `end`). This check does not
%   read the warning text: it compares the suite with the files.
%
%   Every .m file under TESTFOLDER (recursively) whose first code line is
%   `classdef` is named from its +package folders and loaded with
%   meta.class.fromName. A concrete matlab.unittest.TestCase subclass with at
%   least one Test method is EXPECTED in SUITE, and so is a classdef file
%   that does not load (it cannot be shown not to be a test class), so
%   numTestClasses counts every class that could have been dropped. Pass
%   SUITE as built, before any name, tag or partition filter. A class is a FAILURE when
%     - its classdef file cannot be loaded or is not found by name, or
%     - it is expected but has no element in SUITE, and
%       TestSuite.fromClass on it errors, warns, or returns tests
%       (that is, it loads alone but the suite dropped it).
%   An expected class that fromClass loads cleanly into zero tests (an empty
%   parameter list) is counted and listed, not failed.
%
%   The report is printed with its denominator first. REPORT has fields:
%     testFolder, numFiles, numClassdefFiles, numTestClasses (expected),
%     numLoaded (expected classes with an element in SUITE), numAbstract,
%     numNotTestCase, numNoTestMethods, zeroTestClasses (string),
%     failures (struct array: file, className, reason), ok (logical),
%     message (char: the failure list, '' when ok).
%
%   A runner calls this right after building its suite and, after the run,
%       assert(report.ok, 'NDI:test:testClassNotLoaded', '%s', report.message);
%   so a class that cannot load fails the job without hiding the other results.

    arguments
        suite matlab.unittest.Test
        testFolder {mustBeTextScalar}
    end

    testFolder = char(testFolder);
    listing = dir(fullfile(testFolder, '**', '*.m'));
    files = fullfile({listing.folder}, {listing.name});
    files = sort(files);

    report = struct( ...
        'testFolder',       testFolder, ...
        'numFiles',         numel(files), ...
        'numClassdefFiles', 0, ...
        'numTestClasses',   0, ...
        'numLoaded',        0, ...
        'numAbstract',      0, ...
        'numNotTestCase',   0, ...
        'numNoTestMethods', 0, ...
        'zeroTestClasses',  strings(0, 1), ...
        'failures',         struct('file', {}, 'className', {}, 'reason', {}), ...
        'ok',               true, ...
        'message',          '');

    inSuite = suiteClassNames(suite);

    for i = 1:numel(files)
        file = files{i};
        if ~startsWithClassdef(file)
            continue
        end
        report.numClassdefFiles = report.numClassdefFiles + 1;
        className = classNameFromPath(file);

        try
            mc = meta.class.fromName(className);
        catch ME
            % A classdef that does not load cannot be shown not to be a test
            % class, so it is counted among them: a broken class is never
            % outside the denominator.
            report.numTestClasses = report.numTestClasses + 1;
            report.failures(end+1) = failure(file, className, ...
                sprintf('the class does not load: %s', oneLine(ME.message)));
            continue
        end
        if isempty(mc)
            report.numTestClasses = report.numTestClasses + 1;
            report.failures(end+1) = failure(file, className, ...
                'no class of this name is found on the path');
            continue
        end
        if ~(mc < ?matlab.unittest.TestCase)
            report.numNotTestCase = report.numNotTestCase + 1;
            continue
        end
        if mc.Abstract
            report.numAbstract = report.numAbstract + 1;
            continue
        end
        if ~hasTestMethod(mc)
            report.numNoTestMethods = report.numNoTestMethods + 1;
            continue
        end

        report.numTestClasses = report.numTestClasses + 1;
        if any(inSuite == string(className))
            report.numLoaded = report.numLoaded + 1;
            continue
        end

        % Not in the suite: ask for it alone, to tell a class that cannot load
        % from one whose parameters are empty.
        [lastMsg, lastId] = lastwarn();
        lastwarn('');
        try
            alone = matlab.unittest.TestSuite.fromClass(mc);
            aloneError = '';
        catch ME
            alone = [];
            aloneError = oneLine(ME.message);
        end
        aloneWarning = lastwarn();
        lastwarn(lastMsg, lastId);

        if ~isempty(aloneError)
            report.failures(end+1) = failure(file, className, ...
                sprintf('excluded from the suite; alone it errors: %s', aloneError));
        elseif ~isempty(aloneWarning)
            report.failures(end+1) = failure(file, className, ...
                sprintf('excluded from the suite; alone it warns: %s', oneLine(aloneWarning)));
        elseif ~isempty(alone)
            report.failures(end+1) = failure(file, className, ...
                sprintf('loads alone (%d test(s)) but is missing from the suite', numel(alone)));
        else
            report.zeroTestClasses(end+1, 1) = string(className);
        end
    end

    report.ok = isempty(report.failures);
    lines = arrayfun(@(f) sprintf('  %s (%s): %s', f.className, f.file, f.reason), ...
        report.failures, 'UniformOutput', false);
    if ~report.ok
        report.message = sprintf(['%d test class file(s) under %s did not load ' ...
            'into the suite, so none of their tests ran:\n%s'], ...
            numel(report.failures), testFolder, strjoin(lines, newline));
    end

    fprintf(['TEST CLASS LOAD CHECK: %d .m file(s) under %s; %d classdef file(s); ' ...
        '%d test class(es) (concrete TestCase with Test methods, or a classdef ' ...
        'that does not load), %d of them in the suite ' ...
        '(%d suite element(s)); %d abstract, %d not TestCase, %d without Test methods; ' ...
        '%d with zero tests; %d FAILED to load.\n'], ...
        report.numFiles, testFolder, report.numClassdefFiles, ...
        report.numTestClasses, report.numLoaded, numel(suite), ...
        report.numAbstract, report.numNotTestCase, report.numNoTestMethods, ...
        numel(report.zeroTestClasses), numel(report.failures));
    for k = 1:numel(report.zeroTestClasses)
        fprintf('  zero tests (loads, empty parameters): %s\n', report.zeroTestClasses(k));
    end
    if ~report.ok
        fprintf('%s\n', report.message);
    end
end

% ---------------------------------------------------------------------

function names = suiteClassNames(suite)
% The class each suite element comes from.
    arguments
        suite matlab.unittest.Test
    end
    names = strings(numel(suite), 1);
    for k = 1:numel(suite)
        names(k) = string(suite(k).TestParentName);
    end
    names = unique(names);
end

function tf = startsWithClassdef(file)
% True when the first code line (after comments and blank lines) is classdef.
    arguments
        file {mustBeTextScalar}
    end
    tf = false;
    lines = splitlines(string(fileread(file)));
    inBlockComment = false;
    for k = 1:numel(lines)
        s = strtrim(lines(k));
        if s == "%{"
            inBlockComment = true;
            continue
        elseif s == "%}"
            inBlockComment = false;
            continue
        end
        if inBlockComment || s == "" || startsWith(s, "%")
            continue
        end
        tf = ~isempty(regexp(s, '^classdef\>', 'once'));
        return
    end
end

function name = classNameFromPath(file)
% .../+pkg/+sub/Name.m -> 'pkg.sub.Name' (every +folder above the file, up to
% the first folder that is not a package); .../@Name/Name.m -> 'Name'.
    arguments
        file {mustBeTextScalar}
    end
    [folder, base] = fileparts(char(file));
    parts = {};
    while true
        [parent, leaf] = fileparts(folder);
        if startsWith(leaf, '+')
            parts = [{leaf(2:end)}, parts]; %#ok<AGROW>
        elseif ~startsWith(leaf, '@')
            break
        end
        if strcmp(parent, folder)
            break
        end
        folder = parent;
    end
    name = strjoin([parts, {base}], '.');
end

function tf = hasTestMethod(mc)
% True when the class has at least one Test method (inherited ones count).
% A metaclass whose methods carry no Test attribute at all cannot answer, so
% the class is expected (and, if the suite has none of it, asked alone).
    arguments
        mc (1,1) meta.class
    end
    methodList = mc.MethodList;
    known = false;
    for k = 1:numel(methodList)
        if isprop(methodList(k), 'Test')
            known = true;
            if methodList(k).Test
                tf = true;
                return
            end
        end
    end
    tf = ~known;
end

function f = failure(file, className, reason)
    arguments
        file {mustBeTextScalar}
        className {mustBeTextScalar}
        reason {mustBeTextScalar}
    end
    f = struct('file', char(file), 'className', char(className), 'reason', char(reason));
end

function s = oneLine(text)
    arguments
        text {mustBeText}
    end
    s = strtrim(regexprep(char(strjoin(string(text), ' ')), '\s+', ' '));
end
