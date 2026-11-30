classdef TestReadsWithNoWiring < matlab.unittest.TestCase
%TESTREADSWITHNOWIRING A migrated session with no wiring relations reads its epoch table.
%
%   VH-Lab/NDI-matlab#1326. ndi.vintage.ingestedEpochs reads every wiring
%   relation (a directed_relation `connected to`, RO:0002170) timed by an
%   anchor onto the epochs it builds, and files their parents. With no
%   wiring relation the list of parents is {}, unique({}) is a 0x1 cell, and
%   a MATLAB for loop over a 0x1 cell runs once with an empty column, so
%   `p{1}` raised "Index exceeds array bounds" (readAhead), and epochtable
%   and getprobes failed on any migrated session with no wiring. First seen
%   on run 46337244351 (the end-to-end run of NDI-matlab #1317's branch,
%   while its fixture had no wired probe).
%
%   THE FIXTURE is a real migrated session folder: the Intan file NDI ships
%   with its probe map (the n-trode `ctx` on intan1:ai1), built as
%   ndi.unittest.migrate.TestReadTimeseriesEquivalence.buildIntanSession
%   builds it, read once with getprobes in v1 (which writes ctx's element,
%   so the migration writes ctx's recording observation and its wiring),
%   and migrated with ndi.migrate.local. That session is the CONTROL: it has
%   its wiring and must read as before (the intan1 epoch table, getprobes
%   listing ctx, ctx's epoch table). A copy of it with EVERY wiring relation
%   removed from its v2 database, and nothing else changed, is the session
%   with no wiring: its epoch is still found (its files, their bodies, the
%   recording observation and the epoch entity are all kept), so the read
%   goes through ndi.vintage.folderEpochs to ndi.vintage.ingestedEpochs with
%   no wiring relation, and the intan1 epoch table and getprobes must read
%   without an error.
%
%   Filtered (never passed) when mksqlite, DID-matlab's did2 converter or a
%   v2 schema set with `entity` is missing. run-tests.yml (No Cloud) runs it
%   with all three.

    properties
        SetupError = ''
        Wired = struct()     % the migrated session, as migrated
        NoWiring = struct()  % its copy with every wiring relation removed
        Removed = {}         % the ids of the wiring relations removed
    end

    methods (TestClassSetup)
        function buildMigrateCopy(testCase)
            testCase.assumeFalse(isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeFalse(isempty(which('did2.convert.v1_to_v2')), ...
                'did2.convert.v1_to_v2 (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.schema.cache')) && ...
                did2.schema.cache.shared().hasClass('entity'), ...
                'no v2 schema set (`entity`) where did2.schema.cache looks');
            P = ndi.unittest.vintage.TestReadsWithNoWiring;
            root = tempname;
            mkdir(root);
            testCase.addTeardown(@() P.removeDir(root));
            try
                % ---- the v1 session, its probe's element written, migrated
                wiredRoot = fullfile(root, 'wired');
                mkdir(wiredRoot);
                ndi.unittest.migrate.TestReadTimeseriesEquivalence.buildIntanSession(wiredRoot);
                S = ndi.session.dir(wiredRoot);
                assert(numel(S.getprobes()) == 1, 'expected the one v1 probe ctx');
                S.cache.clear();
                clear S
                result = ndi.migrate.local(wiredRoot, 'Validate', true, 'Backup', false);
                assert(isempty(result.quarantine), '%d document(s) quarantined', ...
                    numel(result.quarantine));
                S = ndi.session.dir(wiredRoot);
                sid = char(S.id());
                clear S
                % ---- the copy with no wiring (made before either is read)
                noWiringRoot = fullfile(root, 'no_wiring');
                testCase.Removed = P.copyWithoutWiring(wiredRoot, noWiringRoot, sid);
                % ---- each read, each reading kept with its error
                testCase.Wired = P.read(ndi.session.dir(wiredRoot));
                testCase.NoWiring = P.read(ndi.session.dir('no wiring', noWiringRoot, sid));
            catch ME
                testCase.SetupError = P.errorText(ME);
            end
        end
    end

    methods (Test)
        function testTheCopyHasNoWiringAndTheControlHasSome(testCase)
            % the fixture is what it claims: the control has wiring to
            % remove (the denominator), and the copy has none left
            testCase.ready();
            W = testCase.Wired;
            N = testCase.NoWiring;
            fprintf(['  wired: %d wiring relation(s) of %d directed_relation(s); ' ...
                'no_wiring: %d of %d (%d removed)\n'], numel(W.wiringIds), W.relationCount, ...
                numel(N.wiringIds), N.relationCount, numel(testCase.Removed));
            testCase.verifyNotEmpty(W.wiringIds, ...
                'the migrated session has no wiring relation (nothing to remove: nothing measured)');
            testCase.verifyEqual(sort(testCase.Removed), sort(W.wiringIds), ...
                'the copy did not remove exactly the control''s wiring relations');
            testCase.verifyEmpty(N.wiringIds, 'the copy still holds a wiring relation');
            testCase.verifyTrue(W.isV2 && N.isV2, 'a session is not on a v2 database');
        end

        function testWithNoWiringTheEpochTableReads(testCase)
            % #1326: the intan1 epoch table of the session with no wiring
            % reads without an error, and holds the epoch the control holds
            testCase.ready();
            N = testCase.NoWiring;
            fprintf('  no_wiring: intan1 epochtable %s (%d epoch(s))\n', ...
                okText(N.epochErr), N.epochCount);
            testCase.verifyEmpty(N.epochErr, ['the intan1 epochtable raised: ' N.epochErr]);
            testCase.verifyEqual(N.epochCount, testCase.Wired.epochCount, ...
                'removing the wiring changed the number of epochs in the intan1 epoch table');
        end

        function testWithNoWiringGetprobesReads(testCase)
            % #1326: getprobes on the session with no wiring reads without
            % an error (getprobes builds the epoch tables of the systems)
            testCase.ready();
            N = testCase.NoWiring;
            fprintf('  no_wiring: getprobes %s (%s)\n', okText(N.probesErr), ...
                strjoin(N.probeNames, ', '));
            testCase.verifyEmpty(N.probesErr, ['getprobes raised: ' N.probesErr]);
        end

        function testTheWiredSessionReadsAsBefore(testCase)
            % CONTROL: the session with its wiring reads its epoch table,
            % lists ctx and reads ctx's epoch table
            testCase.ready();
            W = testCase.Wired;
            fprintf(['  wired: intan1 epochtable %s (%d epoch(s)), getprobes %s (%s), ' ...
                'ctx epochtable %s (%d epoch(s))\n'], okText(W.epochErr), W.epochCount, ...
                okText(W.probesErr), strjoin(W.probeNames, ', '), okText(W.ctxErr), ...
                W.ctxEpochCount);
            testCase.verifyEmpty(W.epochErr, ['the intan1 epochtable raised: ' W.epochErr]);
            testCase.verifyGreaterThan(W.epochCount, 0, 'the intan1 epoch table is empty');
            testCase.verifyEmpty(W.probesErr, ['getprobes raised: ' W.probesErr]);
            testCase.verifyTrue(any(strcmp(W.probeNames, 'ctx')), 'getprobes did not list ctx');
            testCase.verifyEmpty(W.ctxErr, ['ctx''s epochtable raised: ' W.ctxErr]);
            testCase.verifyGreaterThan(W.ctxEpochCount, 0, 'ctx has no epoch');
        end
    end

    methods (Access = private)
        function ready(testCase)
            testCase.assertEmpty(testCase.SetupError, ...
                ['building, migrating or copying the fixture raised: ' testCase.SetupError]);
        end
    end

    methods (Static)
        function removed = copyWithoutWiring(srcRoot, dstRoot, sid)
            % a copy of the migrated session folder at SRCROOT under DSTROOT
            % (its files and its .ndi) with every wiring relation removed
            % from its v2 database; REMOVED are their ids
            mkdir(dstRoot);
            listing = dir(srcRoot);
            for k = 1:numel(listing)
                if listing(k).isdir || startsWith(listing(k).name, '.'); continue; end
                copyfile(fullfile(srcRoot, listing(k).name), fullfile(dstRoot, listing(k).name));
            end
            copyfile(fullfile(srcRoot, '.ndi'), fullfile(dstRoot, '.ndi'));
            for f = {'unique_reference.txt', 'reference.txt', '.migrate.lock'}
                p = fullfile(dstRoot, '.ndi', f{1});
                if isfile(p); delete(p); end
            end
            S = ndi.session.dir('no wiring', dstRoot, sid);
            removed = ndi.unittest.vintage.TestReadsWithNoWiring.wiringIds(S);
            clear S
            raw = did2.database.sqlitedb(ndi.unittest.vintage.TestStimulatorRowFromWiring.v2File(dstRoot));
            for k = 1:numel(removed)
                raw.remove(removed{k});
            end
            raw.close();
        end

        function [ids, n] = wiringIds(S)
            % the session's wiring relations (`connected to`, RO:0002170)
            % and the number of directed_relations inspected
            found = S.database_search(ndi.query('', 'isa', 'directed_relation', ''));
            n = numel(found);
            keep = cellfun(@(d) ndi.unittest.vintage.TestStimulatorRowFromWiring.isWiring(d), found);
            ids = reshape(cellfun(@(d) char(d.id()), found(keep), 'UniformOutput', false), 1, []);
        end

        function R = read(S)
            % the intan1 epoch table, getprobes and ctx's epoch table, each
            % kept with its error
            P = ndi.unittest.vintage.TestReadsWithNoWiring;
            S.cache.clear();
            R = struct('isV2', ndi.daq.reader.isv2database(S), 'wiringIds', {{}}, ...
                'relationCount', 0, 'epochErr', 'not read', 'epochCount', NaN, ...
                'probesErr', 'not read', 'probeNames', {{}}, ...
                'ctxErr', 'ctx not listed by getprobes', 'ctxEpochCount', NaN);
            [R.wiringIds, R.relationCount] = P.wiringIds(S);
            try
                dev = S.daqsystem_load('name', 'intan1');
                if iscell(dev); dev = dev{1}; end
                assert(~isempty(dev), 'the session has no intan1 system');
                R.epochCount = numel(dev.epochtable());
                R.epochErr = '';
            catch ME
                R.epochErr = P.errorText(ME);
            end
            probes = {};
            try
                probes = S.getprobes();
                if isempty(probes)
                    probes = {};
                elseif ~iscell(probes)
                    probes = {probes};
                end
                probes = reshape(probes, 1, []);
                R.probeNames = cellfun(@(o) char(o.name), probes, 'UniformOutput', false);
                R.probesErr = '';
            catch ME
                R.probesErr = P.errorText(ME);
            end
            for k = 1:numel(probes)
                if strcmp(char(probes{k}.name), 'ctx')
                    try
                        R.ctxEpochCount = numel(probes{k}.epochtable());
                        R.ctxErr = '';
                    catch ME
                        R.ctxErr = P.errorText(ME);
                    end
                    break;
                end
            end
        end

        function s = errorText(ME)
            s = sprintf('%s (%s)', ME.message, ME.identifier);
            if ~isempty(ME.stack)
                s = sprintf('%s at %s line %d', s, ME.stack(1).name, ME.stack(1).line);
            end
        end

        function removeDir(d)
            try
                if isfolder(d); rmdir(d, 's'); end
            catch
            end
        end
    end
end

function s = okText(err)
if isempty(err)
    s = 'ok';
else
    s = ['ERROR ' err];
end
end
