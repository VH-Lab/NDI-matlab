classdef TestSyncgraphWriterV2 < matlab.unittest.TestCase
%TESTSYNCGRAPHWRITERV2 the syncgraph writes its v1 documents, into a v1 or a v2 database.
%
%   A v1 database keeps the v1 `syncgraph` and `syncrule` documents, and
%   they read back through ndi.session.dir. A v2 database gets the same v1
%   documents (ndi.time.syncgraph/newdocument; writing the rules as device
%   relations, [clock alignment setup is statements about the rigs], is not
%   built in NDI), and they read back the same way.
%
%   This file also tested the `clock_alignment_policy` and
%   `clock_alignment_configuration` records a v2 database got: the
%   configuration shape, which is gone with those halves of its tests
%   (did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15
%   [configuration shape removed]). The read-back and rule-removal halves
%   stay, in testAV2DatabaseRulesReadBack.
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
        function testAV1DatabaseKeepsTheV1Syncgraph(testCase)
            S = ndi.session.dir('ref1', testCase.Dir);
            testCase.assertFalse(S.writesV2(), 'a new folder was given a v2 database');
            r = ndi.time.syncrule.filematch(struct('number_fullpath_matches', 2));
            S = S.syncgraph_addrule(r);

            g = S.database_search(ndi.query('', 'isa', 'syncgraph', ''));
            testCase.assertNumElements(g, 1, 'a v1 database holds one v1 syncgraph document');
            testCase.verifyEqual(g{1}.document_properties.document_class.class_name, 'syncgraph');
            testCase.verifyEqual(g{1}.id(), S.syncgraph.id());
            testCase.verifyEqual(g{1}.dependency_value('syncrule_id_1'), r.id());
            d = S.database_search(ndi.v2.idQuery('exact_string', r.id(), ''));
            testCase.assertNumElements(d, 1);
            testCase.verifyEqual(d{1}.document_properties.document_class.class_name, 'syncrule');
            testCase.verifyEmpty(S.database_search(ndi.query('', 'isa', 'entity', '')), ...
                'a v1 database got v2 entities');

            S2 = ndi.session.dir(S.getpath());
            testCase.verifyEqual(S2.syncgraph.id(), S.syncgraph.id());
            testCase.assertNumElements(S2.syncgraph.rules, 1);
            testCase.verifyEqual(S2.syncgraph.rules{1}.id(), r.id());
        end

        function testAV2DatabaseRulesReadBack(testCase)
            % a v2 session: its rules are stored as their v1 documents and
            % read back as the same rules, with their parameters; removing a
            % rule removes its document
            S = ndi.setup.V2.createSession(testCase.Dir, 'd1');
            testCase.assertTrue(S.writesV2(), 'createSession did not make a v2 session');
            rules = { ...
                ndi.time.syncrule.filematch(struct('number_fullpath_matches', 2)), ...
                ndi.time.syncrule.filefind(struct('number_fullpath_matches', 1, ...
                    'syncfilename', 'sync.txt', 'daqsystem1', 'intan1', 'daqsystem2', 'intan2')), ...
                ndi.time.syncrule.commonTriggersOverlappingEpochs(struct( ...
                    'daqsystem1_name', 'intan1', 'daqsystem2_name', 'intan2', ...
                    'daqsystem_ch1', 'dep1', 'daqsystem_ch2', 'dep2', ...
                    'epochclocktype', 'dev_local_time', 'minEmbeddedFileOverlap', 1, ...
                    'errorOnFailure', true))};
            for k = 1:numel(rules)
                S = S.syncgraph_addrule(rules{k});
            end

            % DENOMINATOR FIRST: the syncgraph and its rules are stored
            g = S.database_search(ndi.query('', 'isa', 'syncgraph', ''));
            testCase.assertNumElements(g, 1, 'a v2 database holds one syncgraph document');
            testCase.verifyEqual(g{1}.id(), S.syncgraph.id());
            for k = 1:numel(rules)
                d = S.database_search(ndi.v2.idQuery('exact_string', rules{k}.id(), ''));
                testCase.assertNumElements(d, 1, sprintf('rule %d', k));
                testCase.verifyEqual(d{1}.document_properties.document_class.class_name, 'syncrule');
            end
            testCase.verifyEmpty(S.database_search(ndi.query('', 'isa', 'clock_alignment_policy', '')), ...
                'no configuration-shape record');

            % it reads back as the same rules
            S2 = ndi.session.dir(S.getpath());
            testCase.verifyEqual(S2.syncgraph.id(), S.syncgraph.id());
            testCase.assertNumElements(S2.syncgraph.rules, numel(rules));
            for k = 1:numel(rules)
                got = S2.syncgraph.rules{k};
                testCase.verifyClass(got, class(rules{k}));
                testCase.verifyEqual(got.id(), rules{k}.id());
                want = rules{k}.parameters;
                fns = fieldnames(want);
                testCase.verifyEqual(sort(fieldnames(got.parameters)), sort(fns), ...
                    sprintf('rule %d parameters', k));
                for f = 1:numel(fns)
                    a = want.(fns{f});
                    b = got.parameters.(fns{f});
                    if isnumeric(a) || islogical(a)
                        testCase.verifyEqual(double(b), double(a), ...
                            sprintf('rule %d parameter %s', k, fns{f}));
                    else
                        testCase.verifyEqual(char(b), char(a), ...
                            sprintf('rule %d parameter %s', k, fns{f}));
                    end
                end
            end

            % removing a rule removes its document
            S2 = S2.syncgraph_rmrule(2);
            testCase.verifyEmpty(S2.database_search(ndi.v2.idQuery('exact_string', rules{2}.id(), '')), ...
                'the removed rule is still stored');
            S3 = ndi.session.dir(S2.getpath());
            testCase.assertNumElements(S3.syncgraph.rules, 2);
            testCase.verifyEqual(cellfun(@(r) r.id(), S3.syncgraph.rules, 'UniformOutput', false), ...
                {rules{1}.id(), rules{3}.id()});
        end
    end

end
