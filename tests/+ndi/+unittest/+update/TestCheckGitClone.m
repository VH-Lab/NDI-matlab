classdef TestCheckGitClone < matlab.unittest.TestCase
    % TestCheckGitClone - ndi.update.check and ndi.update.install on git
    % clones laid out the way ndi_install leaves them.
    %
    % Hermetic: each test builds bare repositories that stand in for GitHub,
    % plus ndi_install-style clones of them (including an NDIcalc
    % calculator repository next to NDI-matlab), in a temp folder, and points
    % check/install at the fake NDI-matlab clone with RepoRoot. No network.
    % The fake NDI-matlab has no ndi_install.m, so install can never run
    % the real installer.

    properties
        Root    % temp folder holding everything
        Seeds   % upstream working copies, used to push new commits
        Tools   % the "installed" clones (what ndi_install makes)
        Ndi     % the fake NDI-matlab clone
        Calc    % the fake NDIcalc clone next to it
    end

    properties (Constant)
        CalcName = "NDIcalc-test-matlab"
    end

    properties (Constant)
        % Keep commits independent of the user's git configuration.
        GitIdentity = "-c user.name=ndiTest -c user.email=ndi@example.com -c commit.gpgsign=false"
    end

    methods (TestClassSetup)
        function requireGit(testCase)
            [s, ~] = system('git --version');
            testCase.assumeEqual(s, 0, 'These tests need the git program.');
        end
    end

    methods (TestMethodSetup)
        function buildClones(testCase)
            testCase.Root = string(tempname);
            mkdir(testCase.Root);
            testCase.addTeardown(@() rmdir(testCase.Root, 's'));
            testCase.Seeds = fullfile(testCase.Root, "seed");
            testCase.Tools = fullfile(testCase.Root, "tools");
            remotes = fullfile(testCase.Root, "remotes");

            % "pinned" is a dependency that requirements.txt pins to its
            % tag v1.0.0, which is the commit its clone starts at.
            names = ["NDI-matlab", "depA", "vhlab_vhtools", "pinned", testCase.CalcName];
            for name = names
                seed = fullfile(testCase.Seeds, name);
                testCase.git(testCase.Root, "init -q -b main """ + seed + """");
                testCase.writeFile(fullfile(seed, "README.md"), "hello");
                testCase.writeFile(fullfile(seed, "other.m"), "x = 1;");
            end
            testCase.writeFile(fullfile(testCase.Seeds, "NDI-matlab", "requirements.txt"), ...
                strjoin([testCase.remoteUrl("depA"), testCase.remoteUrl("vhlab_vhtools"), ...
                testCase.remoteUrl("pinned") + "@v1.0.0"], newline));

            for name = names
                seed = fullfile(testCase.Seeds, name);
                bare = fullfile(remotes, name + ".git");
                testCase.commitAll(seed, "initial");
                if name == "pinned"
                    testCase.git(seed, "tag v1.0.0");
                end
                testCase.git(testCase.Root, "clone -q --bare """ + seed + """ """ + bare + """");
                testCase.git(seed, "remote add origin """ + bare + """");
                testCase.git(testCase.Root, "clone -q """ + bare + """ """ + ...
                    fullfile(testCase.Tools, name) + """");
            end
            testCase.Ndi = fullfile(testCase.Tools, "NDI-matlab");
            testCase.Calc = fullfile(testCase.Tools, testCase.CalcName);
        end
    end

    methods (Test)
        function testUpToDate(testCase)
            r = testCase.check();
            testCase.verifyEqual(r.InstallType, "git");
            testCase.verifyEqual(r.Status, "upToDate");
            testCase.verifyFalse(r.UpdateAvailable);
            testCase.verifyEqual(r.CommitsBehind, 0);
            testCase.verifyEqual(r.Branch, "main");
            testCase.verifyFalse(r.HasModifications);
            testCase.verifyEqual(r.CurrentVersion, r.LatestVersion);
            testCase.verifyEqual(testCase.depStatus(r, "depA"), "upToDate");
            testCase.verifyEqual(testCase.depStatus(r, "vhlab_vhtools"), "upToDate");
            testCase.verifyEqual(testCase.depStatus(r, "pinned"), "pinned");
        end

        function testBehindMain(testCase)
            testCase.pushUpstream("NDI-matlab", "README.md", "new upstream line");
            r = testCase.check();
            testCase.verifyEqual(r.Status, "updateAvailable");
            testCase.verifyTrue(r.UpdateAvailable);
            testCase.verifyEqual(r.CommitsBehind, 1);
            testCase.verifyNotEqual(r.CurrentVersion, r.LatestVersion);
            testCase.verifySubstring(r.Message, "1 commit(s)");
            testCase.verifySubstring(r.Message, "ndi.update.install()");
        end

        function testDependencyBehind(testCase)
            testCase.pushUpstream("depA", "README.md", "dependency change");
            r = testCase.check();
            testCase.verifyEqual(r.CommitsBehind, 0);
            testCase.verifyEqual(r.Status, "updateAvailable");
            testCase.verifyEqual(testCase.depStatus(r, "depA"), "behind");
            testCase.verifySubstring(r.Message, "depA");
        end

        function testDependenciesCanBeSkipped(testCase)
            testCase.pushUpstream("depA", "README.md", "dependency change");
            r = ndi.update.check(RepoRoot = testCase.Ndi, Verbose = false, ...
                IncludeDependencies = false, IncludePython = false);
            testCase.verifyEmpty(r.Dependencies);
            testCase.verifyEqual(r.Status, "upToDate");
        end

        function testPinnedIgnoresNewerUpstream(testCase)
            % The pin is honored: new commits upstream do not make a
            % dependency that is at its pinned version out of date.
            testCase.pushUpstream("pinned", "README.md", "newer than the pin");
            r = testCase.check();
            testCase.verifyEqual(testCase.depStatus(r, "pinned"), "pinned");
            testCase.verifyEqual(r.Status, "upToDate");
            d = r.Dependencies([r.Dependencies.Name] == "pinned");
            testCase.verifyEqual(d.LatestVersion, "v1.0.0");
            testCase.verifyEqual(d.CurrentVersion, "v1.0.0");
        end

        function testPinnedAtOtherVersionIsOffPin(testCase)
            % A clone that is not at the pinned version counts as an update.
            testCase.movePinnedOffPin();
            r = testCase.check();
            testCase.verifyEqual(testCase.depStatus(r, "pinned"), "offPin");
            testCase.verifyEqual(r.Status, "updateAvailable");
            testCase.verifyTrue(r.UpdateAvailable);
            d = r.Dependencies([r.Dependencies.Name] == "pinned");
            testCase.verifyEqual(d.LatestVersion, "v1.0.0");
            testCase.verifyNotEqual(d.CurrentVersion, "v1.0.0");
            testCase.verifySubstring(r.Message, "pinned");
        end

        function testPinnedVersionIsFetchedWhenUnknown(testCase)
            % requirements.txt moves the pin to a tag the clone has not
            % fetched yet: check fetches it and compares.
            seed = fullfile(testCase.Seeds, "pinned");
            testCase.pushUpstream("pinned", "README.md", "second release");
            testCase.git(seed, "tag v2.0.0");
            testCase.git(seed, "push -q origin v2.0.0");
            testCase.repin("v2.0.0");
            r = testCase.check();
            testCase.verifyEqual(testCase.depStatus(r, "pinned"), "offPin");
            d = r.Dependencies([r.Dependencies.Name] == "pinned");
            testCase.verifyEqual(d.LatestVersion, "v2.0.0");
            testCase.verifyEqual(d.CurrentVersion, "v1.0.0");
        end

        function testPinnedVersionThatDoesNotExistIsUnknown(testCase)
            testCase.repin("v9.9.9");
            r = testCase.check();
            testCase.verifyEqual(testCase.depStatus(r, "pinned"), "unknown");
            testCase.verifyEqual(r.Status, "upToDate");
        end

        function testMissingPinnedDependencyIsMissing(testCase)
            rmdir(fullfile(testCase.Tools, "pinned"), 's');
            r = testCase.check();
            testCase.verifyEqual(testCase.depStatus(r, "pinned"), "missing");
        end

        function testInstallMovesDependencyToPinnedVersion(testCase)
            testCase.movePinnedOffPin();
            readme = fullfile(testCase.Tools, "pinned", "README.md");
            testCase.verifySubstring(string(fileread(readme)), "newer than the pin");
            testCase.install(Packages = "pinned");
            testCase.verifyFalse(contains(string(fileread(readme)), "newer than the pin"));
            r = testCase.check();
            testCase.verifyEqual(testCase.depStatus(r, "pinned"), "pinned");
            testCase.verifyEqual(r.Status, "upToDate");
        end

        function testInstallToPinnedVersionKeepsEdits(testCase)
            % An edit to a tracked file needs consent, and is put back
            % after the move to the pinned version.
            testCase.movePinnedOffPin();
            mine = fullfile(testCase.Tools, "pinned", "other.m");
            testCase.writeFile(mine, "my edit");
            r = testCase.check();
            testCase.verifyEqual([r.Modifications.Name], "pinned");
            testCase.verifyError(@() testCase.install(Packages = "pinned"), ...
                'ndi:update:install:localModifications');
            testCase.verifyEqual(testCase.depStatus(testCase.check(), "pinned"), "offPin");
            testCase.install(Packages = "pinned", AllowModified = true);
            testCase.verifyEqual(testCase.depStatus(testCase.check(), "pinned"), "pinned");
            testCase.verifyEqual(strtrim(string(fileread(mine))), "my edit");
        end

        function testNewDependencyOnMainIsMissing(testCase)
            req = fullfile(testCase.Seeds, "NDI-matlab", "requirements.txt");
            txt = string(fileread(req)) + newline + testCase.remoteUrl("depNew");
            testCase.pushUpstream("NDI-matlab", "requirements.txt", txt, Append = false);
            r = testCase.check();
            testCase.verifyEqual(testCase.depStatus(r, "depNew"), "missing");
        end

        function testLocalCommitsAreAhead(testCase)
            testCase.writeFile(fullfile(testCase.Ndi, "local.m"), "x = 1;");
            testCase.commitAll(testCase.Ndi, "local work");
            r = testCase.check();
            testCase.verifyEqual(r.Status, "ahead");
            testCase.verifyFalse(r.UpdateAvailable);
            testCase.verifyEqual(r.CommitsAhead, 1);
            testCase.verifyTrue(r.HasModifications);
            testCase.verifyEqual(r.Modifications(1).CommitsAhead, 1);
        end

        function testModificationsAreListed(testCase)
            testCase.pushUpstream("NDI-matlab", "README.md", "new upstream line");
            testCase.writeFile(fullfile(testCase.Ndi, "README.md"), "my edit");
            testCase.writeFile(fullfile(testCase.Ndi, "mine.m"), "y = 2;");
            depA = fullfile(testCase.Tools, "depA");
            testCase.writeFile(fullfile(depA, "extra.m"), "z = 3;");
            testCase.commitAll(depA, "local dependency commit");

            r = testCase.check();
            testCase.verifyTrue(r.HasModifications);
            names = [r.Modifications.Name];
            testCase.verifyEqual(sort(names), sort(["NDI-matlab", "depA"]));

            ndiMods = r.Modifications(names == "NDI-matlab");
            testCase.verifyEqual(ndiMods.ChangedFiles, "README.md");
            % An untracked file the update does not touch is not listed.
            testCase.verifyEmpty(ndiMods.BlockingFiles);
            testCase.verifyEqual(ndiMods.CommitsAhead, 0);
            testCase.verifyEqual(r.Modifications(names == "depA").CommitsAhead, 1);
            testCase.verifySubstring(r.Message, "changed code in");

            txt = ndi.update.modificationSummary(r);
            testCase.verifySubstring(txt, "changed:    README.md");
            testCase.verifyFalse(contains(txt, "mine.m"));
            testCase.verifySubstring(txt, "1 local commit(s)");
        end

        function testInstallWithNoUpdateDoesNothing(testCase)
            r = testCase.install();
            testCase.verifyFalse(r.UpdateAvailable);
        end

        function testInstallRefusesModifiedCode(testCase)
            testCase.pushUpstream("NDI-matlab", "README.md", "new upstream line");
            testCase.writeFile(fullfile(testCase.Ndi, "README.md"), "my edit");
            testCase.verifyError(@() testCase.install(), ...
                'ndi:update:install:localModifications');
            % The user's edit is untouched.
            testCase.verifyEqual(strtrim(string(fileread(fullfile(testCase.Ndi, "README.md")))), ...
                "my edit");
        end

        function testInstallAllowModifiedGoesOn(testCase)
            % Past the modification guard, the next step needs ndi_install.m,
            % which the fake clone lacks.
            testCase.pushUpstream("NDI-matlab", "README.md", "new upstream line");
            testCase.writeFile(fullfile(testCase.Ndi, "local.m"), "x = 1;");
            testCase.commitAll(testCase.Ndi, "local work");
            testCase.verifyError(@() testCase.install(AllowModified = true), ...
                'ndi:update:install:noInstaller');
        end

        function testUntrackedFilesNeedNoConsent(testCase)
            % git stash and git pull leave untracked files alone, so they
            % are not "modifications": the update goes ahead without asking
            % (and, in this fake clone, stops only for want of ndi_install.m).
            testCase.pushUpstream("NDI-matlab", "README.md", "new upstream line");
            testCase.writeFile(fullfile(testCase.Ndi, "mine.m"), "y = 2;");
            testCase.writeFile(fullfile(testCase.Ndi, "scratch", "notes.m"), "z = 3;");
            r = testCase.check();
            testCase.verifyTrue(r.UpdateAvailable);
            testCase.verifyFalse(r.HasModifications);
            testCase.verifyEmpty(r.Modifications);
            testCase.verifyFalse(contains(r.Message, "changed code"));
            testCase.verifyError(@() testCase.install(), 'ndi:update:install:noInstaller');
        end

        function testUntrackedFileInTheWayStopsTheUpdate(testCase)
            % The update adds files where the user has untracked ones; git
            % would refuse to overwrite them and stop part-way, so install
            % stops before starting and names them -- even with
            % AllowModified, since no answer could make the pull work.
            testCase.pushUpstream("NDI-matlab", "newfile.m", "upstream", Append = false);
            testCase.pushUpstream("NDI-matlab", fullfile("sub", "added.m"), "upstream", Append = false);
            testCase.writeFile(fullfile(testCase.Ndi, "newfile.m"), "mine");
            testCase.writeFile(fullfile(testCase.Ndi, "sub", "added.m"), "mine too");
            testCase.writeFile(fullfile(testCase.Ndi, "harmless.m"), "left alone");
            r = testCase.check();
            testCase.verifyTrue(r.HasModifications);
            testCase.verifyEqual(sort(r.Modifications(1).BlockingFiles), ...
                sort(["newfile.m"; "sub/added.m"]));
            testCase.verifyEmpty(r.Modifications(1).ChangedFiles);
            txt = ndi.update.modificationSummary(r);
            testCase.verifySubstring(txt, "in the way: newfile.m");
            testCase.verifyFalse(contains(txt, "harmless.m"));
            testCase.verifyError(@() testCase.install(), ...
                'ndi:update:install:untrackedFilesInTheWay');
            testCase.verifyError(@() testCase.install(AllowModified = true), ...
                'ndi:update:install:untrackedFilesInTheWay');
            testCase.verifyEqual(strtrim(string(fileread(fullfile(testCase.Ndi, "newfile.m")))), ...
                "mine");
        end

        function testCalculatorUpToDate(testCase)
            r = testCase.check();
            testCase.verifyEqual(testCase.calcStatus(r), "upToDate");
            testCase.verifyFalse(r.CalculatorUpdateAvailable);
            testCase.verifyEqual(r.Calculators(1).Path, testCase.Calc);
            testCase.verifyEqual(r.Calculators(1).CurrentVersion, ...
                r.Calculators(1).LatestVersion);
        end

        function testCalculatorBehind(testCase)
            testCase.pushUpstream(testCase.CalcName, "README.md", "calculator change");
            r = testCase.check();
            testCase.verifyEqual(testCase.calcStatus(r), "behind");
            testCase.verifyEqual(r.Calculators(1).CommitsBehind, 1);
            testCase.verifyTrue(r.CalculatorUpdateAvailable);
            % Calculators do not make NDI-matlab itself out of date.
            testCase.verifyFalse(r.UpdateAvailable);
            testCase.verifyEqual(r.Status, "upToDate");
            testCase.verifySubstring(r.Message, testCase.CalcName);
        end

        function testCalculatorsCanBeSkipped(testCase)
            testCase.pushUpstream(testCase.CalcName, "README.md", "calculator change");
            r = ndi.update.check(RepoRoot = testCase.Ndi, Verbose = false, ...
                IncludePython = false, IncludeCalculators = false);
            testCase.verifyEmpty(r.Calculators);
            testCase.verifyFalse(r.CalculatorUpdateAvailable);
        end

        function testCalculatorInRequirementsIsListedOnce(testCase)
            % NDIcalc-vis-matlab is in requirements.txt: it is checked as a
            % dependency and not listed again under Calculators.
            req = fullfile(testCase.Seeds, "NDI-matlab", "requirements.txt");
            txt = string(fileread(req)) + newline + testCase.remoteUrl(testCase.CalcName);
            testCase.pushUpstream("NDI-matlab", "requirements.txt", txt, Append = false);
            r = testCase.check();
            testCase.verifyEqual(testCase.depStatus(r, testCase.CalcName), "upToDate");
            testCase.verifyEmpty(r.Calculators);
        end

        function testDependencyVersionsAreReported(testCase)
            testCase.pushUpstream("depA", "README.md", "dependency change");
            r = testCase.check();
            d = r.Dependencies([r.Dependencies.Name] == "depA");
            testCase.verifyNotEqual(d.CurrentVersion, "");
            testCase.verifyNotEqual(d.CurrentVersion, d.LatestVersion);
        end

        function testInstallPullsCalculator(testCase)
            testCase.pushUpstream(testCase.CalcName, "README.md", "calculator change");
            testCase.install();
            testCase.verifySubstring(string(fileread(fullfile(testCase.Calc, "README.md"))), ...
                "calculator change");
            testCase.verifyEqual(testCase.calcStatus(testCase.check()), "upToDate");
        end

        function testInstallKeepsCalculatorEdits(testCase)
            testCase.pushUpstream(testCase.CalcName, "added.m", "upstream", Append = false);
            readme = fullfile(testCase.Calc, "README.md");
            testCase.writeFile(readme, "my edit");
            r = testCase.check();
            testCase.verifyEqual([r.Modifications.Name], testCase.CalcName);
            % Without consent the edit is left as it is...
            testCase.verifyError(@() testCase.install(), ...
                'ndi:update:install:localModifications');
            testCase.verifyFalse(isfile(fullfile(testCase.Calc, "added.m")));
            % ...with it, the update comes in and the edit is put back.
            testCase.install(AllowModified = true);
            testCase.verifyTrue(isfile(fullfile(testCase.Calc, "added.m")));
            testCase.verifyEqual(strtrim(string(fileread(readme))), "my edit");
        end

        function testInstallPullsNdiMatlab(testCase)
            % ndi_install only visits requirements.txt, which does not list
            % NDI-matlab, so install pulls NDI-matlab itself. A stand-in
            % ndi_install.m that does nothing gets install past the
            % installer step.
            testCase.pushUpstream("NDI-matlab", "ndi_install.m", ...
                "function ndi_install(varargin)" + newline + "end", Append = false);
            testCase.git(testCase.Ndi, "pull -q");
            testCase.pushUpstream("NDI-matlab", "README.md", "new upstream line");
            oldPath = path;
            testCase.addTeardown(@() path(oldPath));
            testCase.addTeardown(@() clear('ndi_install'));
            testCase.install();
            testCase.verifySubstring(string(fileread(fullfile(testCase.Ndi, "README.md"))), ...
                "new upstream line");
            r = testCase.check();
            testCase.verifyEqual(r.CommitsBehind, 0);
        end

        function testInstallOnlyNamedPackages(testCase)
            % With Packages, only the named calculator is pulled; the
            % dependency that is also behind is left as it is.
            testCase.pushUpstream(testCase.CalcName, "README.md", "calculator change");
            testCase.pushUpstream("depA", "README.md", "dependency change");
            testCase.install(Packages = testCase.CalcName);
            r = testCase.check();
            testCase.verifyEqual(testCase.calcStatus(r), "upToDate");
            testCase.verifyEqual(testCase.depStatus(r, "depA"), "behind");
        end

        function testEditsInUnnamedPackagesNeedNoConsent(testCase)
            % Your edits in NDI-matlab are not touched when only a
            % calculator is updated, so no consent is needed for them.
            testCase.pushUpstream("NDI-matlab", "README.md", "new upstream line");
            testCase.writeFile(fullfile(testCase.Ndi, "README.md"), "my edit");
            testCase.pushUpstream(testCase.CalcName, "README.md", "calculator change");
            testCase.install(Packages = testCase.CalcName);
            testCase.verifyEqual(testCase.calcStatus(testCase.check()), "upToDate");
            testCase.verifyEqual(strtrim(string(fileread(fullfile(testCase.Ndi, "README.md")))), ...
                "my edit");
            r = testCase.check();
            testCase.verifyEqual(r.CommitsBehind, 1);
        end

        function testDependencyOnlyUpdateAllowsOtherBranch(testCase)
            % A developer on a feature branch of NDI-matlab can still update
            % a dependency: the branch check is for NDI-matlab itself. (The
            % fake clone has no ndi_install.m, so the run stops there.)
            testCase.pushUpstream("NDI-matlab", "README.md", "new upstream line");
            testCase.pushUpstream("depA", "README.md", "dependency change");
            testCase.git(testCase.Ndi, "checkout -q -b myFeature");
            testCase.verifyError(@() testCase.install(Packages = "depA"), ...
                'ndi:update:install:noInstaller');
            testCase.verifyError(@() testCase.install(Packages = ["NDI-matlab", "depA"]), ...
                'ndi:update:install:notOnMain');
        end

        function testUnknownPackageErrors(testCase)
            testCase.verifyError(@() testCase.install(Packages = "noSuchPackage"), ...
                'ndi:update:install:unknownPackage');
        end

        function testDependencyUrlIsReported(testCase)
            r = testCase.check();
            d = r.Dependencies([r.Dependencies.Name] == "depA");
            testCase.verifyEqual(d.Url, testCase.remoteUrl("depA"));
        end

        function testInstallRefusesOtherBranch(testCase)
            testCase.pushUpstream("NDI-matlab", "README.md", "new upstream line");
            testCase.git(testCase.Ndi, "checkout -q -b myFeature");
            r = testCase.check();
            testCase.verifyEqual(r.Branch, "myFeature");
            testCase.verifySubstring(r.Message, "git checkout main");
            testCase.verifyError(@() testCase.install(), 'ndi:update:install:notOnMain');
        end
    end

    methods (Access = private)
        function r = check(testCase)
            r = ndi.update.check(RepoRoot = testCase.Ndi, Verbose = false, ...
                IncludePython = false);
        end

        function r = install(testCase, options)
            arguments
                testCase
                options.AllowModified (1,1) logical = false
                options.Packages (1,:) string = string.empty(1, 0)
            end
            r = [];
            evalc(['r = ndi.update.install(RepoRoot = testCase.Ndi, Confirm = false, ' ...
                'AllowModified = options.AllowModified, IncludePython = false, ' ...
                'Packages = options.Packages);']);
        end

        function movePinnedOffPin(testCase)
            % Upstream moves past the pinned tag and the clone follows it,
            % as a plain 'git pull' in the dependency's folder would do.
            testCase.pushUpstream("pinned", "README.md", "newer than the pin");
            testCase.git(fullfile(testCase.Tools, "pinned"), "pull -q");
        end

        function repin(testCase, version)
            % Make main's requirements.txt pin "pinned" to VERSION, and
            % bring the NDI-matlab clone up to date with it.
            req = fullfile(testCase.Seeds, "NDI-matlab", "requirements.txt");
            txt = strrep(string(fileread(req)), "@v1.0.0", "@" + version);
            testCase.pushUpstream("NDI-matlab", "requirements.txt", txt, Append = false);
            testCase.git(testCase.Ndi, "pull -q");
        end

        function s = depStatus(testCase, r, name)
            match = [r.Dependencies.Name] == name;
            testCase.assertEqual(nnz(match), 1, "Expected one dependency named " + name);
            s = r.Dependencies(match).Status;
        end

        function s = calcStatus(testCase, r)
            testCase.assertNumElements(r.Calculators, 1);
            s = r.Calculators(1).Status;
        end

        function url = remoteUrl(testCase, name)
            p = strrep(fullfile(testCase.Root, "remotes", name + ".git"), "\", "/");
            if ~startsWith(p, "/")
                p = "/" + p;    % Windows drive letter: file:///C:/...
            end
            url = "file://" + p;
        end

        function pushUpstream(testCase, name, file, text, options)
            arguments
                testCase
                name (1,1) string
                file (1,1) string
                text (1,1) string
                options.Append (1,1) logical = true
            end
            seed = fullfile(testCase.Seeds, name);
            f = fullfile(seed, file);
            if options.Append
                text = string(fileread(f)) + newline + text;
            end
            testCase.writeFile(f, text);
            testCase.commitAll(seed, "upstream change");
            testCase.git(seed, "push -q origin main");
        end

        function commitAll(testCase, repo, message)
            testCase.git(repo, "add -A");
            testCase.git(repo, testCase.GitIdentity + " commit -q -m """ + message + """");
        end

        function git(testCase, repo, args)
            % Never waits for input (see runGit); on Linux and macOS each
            % command is also limited to 60 s when 'timeout' exists, so a
            % hang fails the test, naming the command, instead of the run.
            cmd = sprintf('git -c core.pager=cat -c core.editor=true -C "%s" %s', repo, args);
            if ispc
                cmd = ['set GIT_TERMINAL_PROMPT=0&& ' cmd ' < NUL'];
            else
                [hasTimeout, ~] = system('command -v timeout');
                if hasTimeout == 0
                    cmd = ['timeout 60 ' cmd];
                end
                cmd = ['GIT_TERMINAL_PROMPT=0 ' cmd ' < /dev/null'];
            end
            [s, out] = system(cmd);
            testCase.assertEqual(s, 0, "git " + args + " failed (status " + s + "): " + out);
        end

        function writeFile(~, f, text)
            folder = fileparts(f);
            if ~isfolder(folder)
                mkdir(folder);
            end
            fid = fopen(f, 'w');
            fwrite(fid, char(text));
            fclose(fid);
        end
    end
end
