classdef TestRigStatementWriters < matlab.unittest.TestCase
%TESTRIGSTATEMENTWRITERS A rig's acquisition setup is written as statements about its device.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-10 [DAQ setup is statements about the rig]: the rig's
%   `device` entity carries the v1 daqsystem id; assertions about it (its
%   recording file pattern, recording file format, stimulus-parameter file
%   pattern and format, probe-map pattern) carry the filenavigator, daqreader
%   and daqmetadatareader ids; a 'read by' relation names the software that
%   reads its files, one entity per program. Written only once the schema
%   retires the acquisition configuration classes (ndi.daq.rigIsStated); on
%   a schema that holds them (did-schema main today) the writers write
%   today's shape, which TestDaqSystemWriterV2 checks.
%
%   The terms are not approved (ndi.daq.rigTerm); the shape tests turn
%   TermRegistry off for that reason.

    properties
        Dir
    end

    methods (TestMethodSetup)
        function makeDir(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
        end
    end

    methods (Test)
        function testKeyFollowsTheSchema(testCase)
            % the key: retired in class_disposition_meta, or entity without
            % either configuration class; nothing else
            retired = struct('retired', struct('class_name', {'acquisition_configuration'}, ...
                'replaced_by', {{}}, 'decision', {''}));
            testCase.assumeTrue(~isempty(which('did2.schema.retiredIndex')), ...
                'did2.schema.retiredIndex (DID-matlab V2) is not on the path');
            holds = @(names) @(c) any(strcmp(c, names));
            c = struct('classDisposition', retired, ...
                'hasClass', holds({'entity', 'acquisition_configuration'}));
            testCase.verifyTrue(ndi.daq.rigIsStated(c), 'a retired configuration class is the new shape');
            c = struct('classDisposition', struct(), 'hasClass', holds({'entity'}));
            testCase.verifyTrue(ndi.daq.rigIsStated(c), 'a schema with no configuration class is the new shape');
            c = struct('classDisposition', struct(), ...
                'hasClass', holds({'entity', 'acquisition_configuration'}));
            testCase.verifyFalse(ndi.daq.rigIsStated(c), 'today''s schema keeps today''s shape');
            c = struct('classDisposition', struct(), 'hasClass', holds({'entity', 'acquisition_system'}));
            testCase.verifyFalse(ndi.daq.rigIsStated(c), 'the old class name keeps today''s shape');
            c = struct('classDisposition', struct(), 'hasClass', holds({}));
            testCase.verifyFalse(ndi.daq.rigIsStated(c), 'no v2 schema: today''s shape');
        end

        function testStatementsCarryTheV1Ids(testCase)
            testCase.needV2();
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
            dev = 'dev-sys-id'; sid = did.ido.unique_id();
            stim = struct('format', 'tsv', 'pattern', 'stims.tsv', 'id', 'md-id');
            args = {'RecordingFilePatterns', {'#.rhd', 'reference.txt'}, 'RecordingFilePatternId', 'nav-id', ...
                'EpochFileGrouping', 'folderMatch', ...
                'ProbeMapPatterns', {'(.*)epochprobemap.ndi'}, 'ProbeMapFormat', 'ndiProbeMap', ...
                'RecordingFileFormat', 'intanRHD', 'RecordingFileFormatId', 'rdr-id', ...
                'StimulusReaders', stim, ...
                'ReadingSoftware', struct('name', 'NDI-matlab', 'version', '2.0'), 'Validate', false};
            docs = ndi.daq.rigStatementDocuments(dev, sid, args{:});

            % DENOMINATOR FIRST: 6 assertions about the rig, a software
            % entity, its version, a relation
            testCase.assertNumElements(docs, 9);
            ids = cellfun(@(d) ndi.document.idOf(d), docs, 'UniformOutput', false);
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            retired = {'acquisition_configuration', 'acquisition_system', 'acquisition_reader', ...
                'epoch_file_pattern', 'epoch_parameter_reader'};
            testCase.verifyFalse(any(ismember(classes, retired)), strjoin(classes, ', '));
            % the v1 ids' successors, by the variable each states
            want = {'nav-id', 'recordingFilePattern'; 'rdr-id', 'recordingFileFormat'; ...
                'md-id', 'stimulusFileFormat'};
            for k = 1:size(want, 1)
                hit = strcmp(ids, want{k, 1});
                testCase.assertEqual(nnz(hit), 1, ['no statement carries ' want{k, 1}]);
                testCase.verifyEqual(classes{hit}, 'assertion');
                v = ndi.v2.blockOf(docs{hit}, 'statement', 'variable');
                testCase.verifyTrue(ndi.daq.rigTerm(want{k, 2}, 'matches', v), ...
                    [want{k, 1} ' does not state ' want{k, 2}]);
            end
            isA = strcmp(classes, 'assertion');
            about = cellfun(@(d) ndi.v2.edgeIds(d, 'entity_id'), docs(isA), 'UniformOutput', false);
            onDev = cellfun(@(e) isequal(e, {dev}), about);
            testCase.verifyEqual(nnz(onDev), 6, 'six assertions about the rig''s device');
            rel = docs(strcmp(classes, 'directed_relation'));
            testCase.assertNumElements(rel, 1);
            sw = docs(strcmp(classes, 'entity'));
            testCase.assertNumElements(sw, 1);
            testCase.verifyEqual(ndi.v2.edgeIds(rel{1}, 'child_id'), {dev});
            testCase.verifyEqual(ndi.v2.edgeIds(rel{1}, 'parent_id'), {ndi.document.idOf(sw{1})});

            % written again: the same ids (derived), and one software entity
            % for every rig read by the same program
            again = ndi.daq.rigStatementDocuments(dev, sid, args{:});
            testCase.verifyEqual(cellfun(@(d) ndi.document.idOf(d), again, 'UniformOutput', false), ids);
            other = ndi.daq.rigStatementDocuments('dev-other', sid, ...
                'ReadingSoftware', struct('name', 'NDI-matlab', 'version', '2.0'), 'Validate', false);
            otherSw = other(cellfun(@(d) strcmp(d.document_class.class_name, 'entity'), other));
            testCase.verifyEqual(ndi.document.idOf(otherSw{1}), ndi.document.idOf(sw{1}));
        end

        function testDaqSystemWritesTheRig(testCase)
            testCase.needV2();
            testCase.assumeTrue(ndi.daq.rigIsStated(), ...
                'the loaded schema still holds the acquisition configuration classes');
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
            S = ndi.setup.V2.createSession(testCase.Dir, 'd1');
            nav = ndi.file.navigator(S, {'#.rhd', '#.epochprobemap.ndi', 'stims.tsv'}, ...
                'ndi.epoch.epochprobemap_daqsystem', {'(.*)epochprobemap.ndi'});
            rdr = ndi.daq.reader.mfdaq.intan();
            md = ndi.daq.metadatareader('stims.tsv');
            sys = ndi.daq.system.mfdaq('intan1', nav, rdr, {md});
            docs = sys.newdocument();
            testCase.assertNotEmpty(docs);
            p = cellfun(@(d) d.document_properties, docs, 'UniformOutput', false);
            classes = cellfun(@(s) s.document_class.class_name, p, 'UniformOutput', false);
            ids = cellfun(@(d) d.id(), docs, 'UniformOutput', false);
            retired = {'acquisition_configuration', 'acquisition_system', 'acquisition_reader', ...
                'epoch_file_pattern', 'epoch_parameter_reader', 'daqsystem', 'filenavigator', ...
                'daqreader', 'daqmetadatareader'};
            testCase.verifyFalse(any(ismember(classes, retired)), strjoin(classes, ', '));
            % the v1 ids' successors
            devDoc = p{strcmp(ids, sys.id())};
            testCase.verifyEqual(devDoc.document_class.class_name, 'entity');
            testCase.verifyEqual(ndi.v2.vocabHandle('entity_type', ndi.v2.blockOf(devDoc, 'entity', 'type')), 'device');
            testCase.verifyEqual(char(ndi.v2.blockOf(devDoc, 'entity', 'name')), 'intan1');
            for c = {nav, rdr, md}
                hit = strcmp(ids, c{1}.id());
                testCase.assertEqual(nnz(hit), 1, ['no document carries the id of ' class(c{1})]);
                testCase.verifyEqual(classes{hit}, 'assertion');
                testCase.verifyEqual(ndi.v2.edgeIds(p{hit}, 'entity_id'), {sys.id()});
            end
            % no software entity is named by a MATLAB class
            isEnt = strcmp(classes, 'entity');
            names = cellfun(@(s) char(ndi.v2.blockOf(s, 'entity', 'name', '')), p(isEnt), 'UniformOutput', false);
            testCase.verifyFalse(any(startsWith(names, 'ndi.')), strjoin(names, ', '));
            testCase.verifyTrue(any(strcmp(names, 'NDI-matlab')), 'the reading program is NDI-matlab');
            % a component alone has no rig to state
            testCase.verifyError(@() rdr.newdocument(S), 'NDI:daq:rigIsStated:componentAlone');
        end
    end

    methods
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end
end
