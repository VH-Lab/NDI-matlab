classdef TestDaqSystemWriterV2 < matlab.unittest.TestCase
%TESTDAQSYSTEMWRITERV2 ndi.daq.system writes its v1 document into a v1 database, its stated rig into a v2 one.
%
%   A v1 database keeps the v1 `daqsystem` document of a daq system. A v2
%   database gets the stated rig (ndi.daq.system/statedDocuments: the rig's
%   `device` entity, keeping the system's id, and its "epoch file format"
%   assertions; did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-10 [DAQ setup is statements about the rig]), and the system
%   loads again from it.
%
%   This file also tested the `acquisition_configuration` record a v2 database
%   got: the configuration shape, which is gone with that half of its test
%   (did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15
%   [configuration shape removed]); the load-again half is
%   testAV2DatabaseGetsTheStatedRigAndLoadsIt.
%
%   Filtered (never passed) when did2.build or a v2 schema with `entity` is
%   missing.

    properties
        Dir
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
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
        function testAV1DatabaseKeepsTheV1DaqSystem(testCase)
            S = ndi.session.dir('ref1', testCase.Dir);
            testCase.assertFalse(S.writesV2(), 'a new folder was given a v2 database');
            nav = ndi.file.navigator(S, {'#.rhd', '#.epochprobemap.ndi'}, ...
                'ndi.epoch.epochprobemap_daqsystem', {'(.*)epochprobemap.ndi'});
            dev = ndi.daq.system.mfdaq('intan1', nav, ndi.daq.reader.mfdaq.intan());
            S.daqsystem_add(dev);
            d = S.database_search(ndi.v2.idQuery('exact_string', dev.id(), ''));
            testCase.assertNumElements(d, 1);
            testCase.verifyEqual(d{1}.document_properties.document_class.class_name, 'daqsystem');
        end

        function testAV2DatabaseGetsTheStatedRigAndLoadsIt(testCase)
            S = ndi.setup.V2.createSession(testCase.Dir, 'd1');
            testCase.assertTrue(S.writesV2(), 'createSession did not make a v2 session');
            nav = ndi.file.navigator(S, {'#.rhd', '#.epochprobemap.ndi'}, ...
                'ndi.epoch.epochprobemap_daqsystem', {'(.*)epochprobemap.ndi'});
            dev = ndi.daq.system.mfdaq('intan1', nav, ndi.daq.reader.mfdaq.intan());
            S.daqsystem_add(dev);

            % DENOMINATOR FIRST: the system's id is its rig's device
            d = S.database_search(ndi.v2.idQuery('exact_string', dev.id(), ''));
            testCase.assertNumElements(d, 1, 'the system''s id is stored once');
            p = d{1}.document_properties;
            testCase.verifyEqual(p.document_class.class_name, 'entity');
            testCase.verifyEqual(ndi.v2.vocabHandle('entity_type', ndi.v2.blockOf(p, 'entity', 'type')), 'device');
            testCase.verifyEqual(char(ndi.v2.blockOf(p, 'entity', 'name')), 'intan1');
            for c = {'daqsystem', 'filenavigator', 'daqreader', 'acquisition_configuration'}
                testCase.verifyEmpty(S.database_search(ndi.query('', 'isa', c{1}, '')), ...
                    sprintf('a %s document was written into a v2 database', c{1}));
            end

            % and it loads again, by name and among all systems
            S2 = ndi.session.dir(S.getpath());
            got = S2.daqsystem_load('name', 'intan1');
            testCase.assertTrue(isa(got, 'ndi.daq.system'), 'the stated rig does not load');
            testCase.verifyEqual(got.id(), dev.id());
            testCase.verifyEqual(got.name, 'intan1');
            % [rig v1 ids go to their assertions] (Jess Haley, 2026-12-11):
            % the navigator's id is its probe-map file kind's, the reader's
            % the recorded-data kind's, and both load again under them
            testCase.verifyEqual(got.filenavigator.id(), nav.id());
            testCase.verifyEqual(got.daqreader.id(), dev.daqreader.id());
            all_ = S2.daqsystem_load('name', '(.*)');
            testCase.verifyTrue(isa(all_, 'ndi.daq.system'), 'one system, loaded alone');
        end

        % ---- [rig file kinds state their role] (Jess Haley, 2026-12-27) ----

        function testAFreshV1StyleRigStatesTheDerivedRoles(testCase)
            % a rig NDI writes from v1-style parts, no role known: each
            % kind's role is the one DID-matlab's migration gives it
            % (ndi.daq.rigDerivedRoles; VH-Lab/DID-matlab PR #757): what its
            % file holds ([a file's role is what it holds], 2026-12-28): the
            % RHD files recorded signals, the epoch probe map file probe map
            S = ndi.setup.V2.createSession(testCase.Dir, 'd1');
            nav = ndi.file.navigator(S, {'#.rhd', '#.epochprobemap.ndi'}, ...
                'ndi.epoch.epochprobemap_daqsystem', {'(.*)epochprobemap.ndi'});
            dev = ndi.daq.system.mfdaq('intan1', nav, ndi.daq.reader.mfdaq.intan());
            S.daqsystem_add(dev);
            rows = ndi.daq.rigFileFormats(S);
            fprintf('  DENOMINATOR: 2 file kinds written; %d epoch file format assertion(s) read\n', ...
                numel(rows));
            testCase.assertNumElements(rows, 2);
            testCase.verifyEqual(roleOfFormat(rows, 'EMPTY:0000549'), 'EMPTY:0000601', ...
                'the Intan RHD kind (the reader''s) is not recorded signals');
            testCase.verifyEqual(roleOfFormat(rows, 'EMPTY:0000552'), 'EMPTY:0000602', ...
                'the epoch probe map kind (the navigator''s) is not probe map');
        end

        function testAFreshRigBuiltFromFormatsStatesTheDerivedRoles(testCase)
            % the VH-Lab visual stimulus rig built in code from its formats,
            % no role known. Each kind states what its file holds ([a file's
            % role is what it holds], Jess Haley, 2026-12-28; PR #757 head
            % cc171ef1): reference.txt probe map, stimtimes.txt stimulus
            % events though v1's navigator reads it
            S = ndi.setup.V2.createSession(testCase.Dir, 'd1');
            [f, p] = stimulusRig();
            sys = ndi.daq.rigFromFormats(S, 'vhvis_spike2', f, p);
            testCase.verifyTrue(all(cellfun(@isempty, sys.filenavigator.roles)), ...
                'the fixture was meant to state no role');
            S.daqsystem_add(sys);
            rows = ndi.daq.rigFileFormats(S);
            fprintf('  DENOMINATOR: %d file kinds written; %d epoch file format assertion(s) read\n', ...
                numel(f), numel(rows));
            testCase.assertNumElements(rows, numel(f));
            want = {'EMPTY:0000602', 'EMPTY:0000604', 'EMPTY:0000604', 'EMPTY:0000603', 'EMPTY:0000601'};
            for k = 1:numel(p)
                testCase.verifyEqual(roleOfPattern(rows, p{k}), want{k}, ...
                    sprintf('file kind %s does not state its derived role', p{k}));
            end
            % read by role, it is the rig v1 stored: its probe map is still
            % read from stimtimes.txt (ndi.daq.rigClasses' probeMapFile), and
            % the navigator's id is on that kind
            got = ndi.session.dir(S.getpath()).daqsystem_load('name', 'vhvis_spike2');
            testCase.assertTrue(isa(got, 'ndi.daq.system'), 'the stated rig does not load');
            testCase.verifyClass(got.daqreader, ?ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2);
            testCase.verifyEqual(got.filenavigator.probemap_pattern, p{2});
            testCase.verifyEqual(got.filenavigator.id(), ...
                rows(strcmp({rows.pattern}, p{2})).assertion_id, ...
                'the navigator''s id is not on the stimtimes.txt kind');
            testCase.verifyNumElements(got.daqmetadatareader, 1);
        end

        function testARigWrittenThenRewrittenKeepsItsRoles(testCase)
            % a rig whose roles are stated keeps them when it is written
            % again: statedDocuments passes the roles its navigator holds,
            % never re-derives them. reference.txt and the clock alignment
            % file are stated Other here, where derivation would give probe
            % map and clock synchronization, so a re-derived role would show.
            mkdir(fullfile(testCase.Dir, 'first'));
            mkdir(fullfile(testCase.Dir, 'second'));
            S = ndi.setup.V2.createSession(fullfile(testCase.Dir, 'first'), 'd1');
            f = { ...
                struct('node', 'EMPTY:0000550', 'name', 'VH-Lab reference list format'), ...
                struct('node', 'EMPTY:0000549', 'name', 'Intan RHD format'), ...
                struct('node', 'EMPTY:0000551', 'name', 'VH-Lab channel grouping format'), ...
                struct('node', 'EMPTY:0000555', 'name', 'linear clock mapping text format')};
            p = {'([^/]+)/reference\.txt', '([^/]+)/[^/]*\.rhd', ...
                '([^/]+)/vhintan_channelgrouping\.txt', '([^/]+)/vhintan_intan2spike2time\.txt'};
            r = {role('NCIT:C17649', 'Other'), role('EMPTY:0000601', 'recorded signals'), ...
                role('EMPTY:0000602', 'probe map'), role('NCIT:C17649', 'Other')};
            sys = ndi.daq.rigFromFormats(S, 'vhintan', f, p, {}, struct(), 'Roles', r);
            S.daqsystem_add(sys);
            rows = ndi.daq.rigFileFormats(S);
            testCase.assertNumElements(rows, 4);
            for k = 1:4
                testCase.verifyEqual(roleOfPattern(rows, p{k}), r{k}.node, ...
                    sprintf('first write: kind %s lost its role', p{k}));
            end
            % read back, and written again into another session
            got = ndi.session.dir(S.getpath()).daqsystem_load('name', 'vhintan');
            testCase.assertTrue(isa(got, 'ndi.daq.system'), 'the stated rig does not load');
            testCase.verifyEqual(cellfun(@(x) x.node, got.filenavigator.roles, 'UniformOutput', false), ...
                cellfun(@(x) x.node, r, 'UniformOutput', false), 'the loaded rig does not hold its roles');
            S2 = ndi.setup.V2.createSession(fullfile(testCase.Dir, 'second'), 'd2');
            S2.daqsystem_add(got);
            rows2 = ndi.daq.rigFileFormats(S2);
            fprintf('  DENOMINATOR: 4 file kinds; %d assertion(s) after the first write, %d after the rewrite\n', ...
                numel(rows), numel(rows2));
            testCase.assertNumElements(rows2, 4);
            for k = 1:4
                testCase.verifyEqual(roleOfPattern(rows2, p{k}), r{k}.node, ...
                    sprintf('rewrite: kind %s did not keep its role', p{k}));
            end
        end
    end

end

function [f, p] = stimulusRig()
% the VH-Lab visual stimulus rig of the corpora (ndi.unittest.daq.TestRigClasses)
f = { ...
    struct('node', 'EMPTY:0000550', 'name', 'VH-Lab reference list format'), ...
    struct('node', 'EMPTY:0000553', 'name', 'VH-Lab stimulus trigger times format'), ...
    struct('node', 'EMPTY:0000554', 'name', 'VH-Lab vertical blanking times format'), ...
    struct('node', 'EMPTY:0000585', 'name', 'NewStim stimulus record MAT layout'), ...
    struct('node', 'openminds:contentTypes/application_vnd.spike2.sonpy.son', 'name', 'Spike2')};
p = {'([^/]+)/reference\.txt', '([^/]+)/stimtimes\.txt', '([^/]+)/verticalblanking\.txt', ...
    '([^/]+)/stims\.mat', '([^/]+)/spike2data\.smr'};
end

function t = role(node, name)
t = struct('node', node, 'name', name);
end

function node = roleOfPattern(rows, pattern)
% the role node of the one assertion whose pattern is PATTERN ('' when none states one)
node = roleOf(rows(strcmp({rows.pattern}, pattern)));
end

function node = roleOfFormat(rows, formatNode)
f = arrayfun(@(x) char(x.format.node), rows, 'UniformOutput', false);
node = roleOf(rows(strcmp(f, formatNode)));
end

function node = roleOf(hit)
node = sprintf('<%d assertions>', numel(hit));
if isscalar(hit)
    node = '';
    if isstruct(hit.role) && isfield(hit.role, 'node')
        node = char(hit.role.node);
    end
end
end
