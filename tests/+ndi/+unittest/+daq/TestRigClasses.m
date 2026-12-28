classdef TestRigClasses < matlab.unittest.TestCase
%TESTRIGCLASSES NDI chooses a rig's classes in code from its epoch file formats.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley: 2026-12-10 [DAQ setup is statements about the rig] ("NDI chooses
%   the reader class in code from the format and the reading software, and
%   stores no class name as data"); 2026-12-11 [reader lookup in NDI code],
%   [rig file questions settled] (3) (the format term "is the only thing that
%   tells NDI which file holds what"), revisited 2026-12-27 by [rig file
%   kinds state their role] (NDI chooses the reader and probe-map classes
%   from each kind's "epoch file role"); 2026-12-27 [formats are matched by
%   node] (a format is matched by node only).
%
%   Each case is a v1 rig of the B, Dab, 20211116 or Soph corpora, its file
%   kinds in v1's pattern order, with the format terms the decision lines
%   give them (their nodes are written out below, in `names`, not read from
%   ndi.daq.rigFormats); the expected classes are the ones v1 stored for
%   that rig. A case with no roles is a rig written before the roles (the
%   fallback); a case with roles states what each kind's file holds
%   (Decided by Jess Haley, 2026-12-28 [a file's role is what it holds]; the
%   roles DID-matlab's did2.convert.rigFileFormat gives, VH-Lab/DID-matlab
%   PR #757): reference.txt and a channel grouping file are probe map,
%   stimtimes.txt and verticalblanking.txt stimulus events, whichever v1
%   part reads them.

    methods (Test)
        function testTheIntanRig(testCase)
            C = ndi.daq.rigClasses(names('VH-Lab reference list format', 'Intan RHD format', ...
                'VH-Lab channel grouping format', 'linear clock mapping text format'));
            testCase.verifyEqual(C.system, 'ndi.daq.system.mfdaq');
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.intan');
            testCase.verifyEqual(C.readerFormat, 2);
            testCase.verifyEqual(C.probeMap, 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab');
            testCase.verifyEqual(C.probeMapFormat, 3, 'vhintan_channelgrouping.txt');
            testCase.verifyEmpty(C.metadataReaders);
            testCase.verifyEmpty(C.unknown);
        end

        function testTheSpike2Rig(testCase)
            C = ndi.daq.rigClasses([names('VH-Lab reference list format'), {spike2()}, ...
                names('VH-Lab channel grouping format')]);
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.cedspike2');
            testCase.verifyEqual(C.probeMapFormat, 3);
        end

        function testTheStimulusRigOutranksItsSpike2File(testCase)
            C = ndi.daq.rigClasses([names('VH-Lab reference list format', ...
                'VH-Lab stimulus trigger times format', 'VH-Lab vertical blanking times format', ...
                'NewStim stimulus record MAT layout'), {spike2()}]);
            testCase.verifyEqual(C.reader, 'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2');
            testCase.verifyEqual(C.probeMapFormat, 2, 'stimtimes.txt, v1''s probe-map pattern');
            testCase.verifyNumElements(C.metadataReaders, 1);
            testCase.verifyEqual(C.metadataReaders(1).class, 'ndi.daq.metadatareader.NewStimStims');
            testCase.verifyEqual(C.metadataReaders(1).format, 4, 'stims.mat');
        end

        function testAFormatWithNoRowIsReportedNotGuessed(testCase)
            % the Dabrowska .mat files have no decided format term
            C = ndi.daq.rigClasses({'a format nobody decided', struct('node', 'EMPTY:0000552', 'name', 'NDI epoch probe map format')});
            testCase.verifyEqual(C.reader, '');
            testCase.verifyEqual(C.unknown, 1);
            testCase.verifyEqual(C.probeMap, 'ndi.epoch.epochprobemap_daqsystem');
            testCase.verifyError(@() ndi.daq.rigFromFormats([], 'dab', ...
                {'a format nobody decided'}, {'(.+)\.mat'}), 'ndi:daq:rigFromFormats:noReader');
        end

        function testTwoReadersAtOnePrecedenceAreAnError(testCase)
            testCase.verifyError(@() ndi.daq.rigClasses([names('Intan RHD format'), {spike2()}]), ...
                'ndi:daq:rigClasses:ambiguousReader');
        end

        function testTheRigIsBuiltFromFormatsAndPatterns(testCase)
            f = [names('VH-Lab reference list format', 'VH-Lab stimulus trigger times format', ...
                'VH-Lab vertical blanking times format', 'NewStim stimulus record MAT layout'), {spike2()}];
            p = {'([^/]+)/reference\.txt', '([^/]+)/stimtimes\.txt', '([^/]+)/verticalblanking\.txt', ...
                '([^/]+)/stims\.mat', '([^/]+)/spike2data\.smr'};
            sys = ndi.daq.rigFromFormats([], 'vhvis_spike2', f, p);
            testCase.verifyClass(sys, ?ndi.daq.system.mfdaq);
            testCase.verifyEqual(sys.name, 'vhvis_spike2');
            testCase.verifyClass(sys.filenavigator, ?ndi.file.navigator.stems);
            testCase.verifyEqual(sys.filenavigator.fileparameters.filematch, p);
            testCase.verifyEqual(sys.filenavigator.probemap_pattern, '([^/]+)/stimtimes\.txt');
            testCase.verifyClass(sys.daqreader, ?ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2);
            testCase.verifyNumElements(sys.daqmetadatareader, 1);
            testCase.verifyClass(sys.daqmetadatareader{1}, ?ndi.daq.metadatareader.NewStimStims);
        end

        function testTheDabrowskaLayoutIsReadThroughNdr(testCase)
            % [image formats are the EDAM rows; Dab MAT layout] (2): the Dab
            % rig's (.+)\.mat files; v1 read them with NDR's 'dabrowska'
            C = ndi.daq.rigClasses({struct('node', 'EMPTY:0000556', 'name', 'Dabrowska lab MAT layout'), ...
                struct('node', 'EMPTY:0000552', 'name', 'NDI epoch probe map format')});
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.ndr');
            testCase.verifyEqual(C.ndrReader, 'dabrowska');
            testCase.verifyEqual(C.probeMapFormat, 2);
        end

        function testTheBuiltRigKeepsItsFormats(testCase)
            f = names('VH-Lab reference list format', 'Intan RHD format', 'VH-Lab channel grouping format');
            p = {'([^/]+)/reference\.txt', '([^/]+)/[^/]*\.rhd', '([^/]+)/vhintan_channelgrouping\.txt'};
            sys = ndi.daq.rigFromFormats([], 'vhintan', f, p);
            testCase.verifyEqual(sys.filenavigator.formats, f, ...
                'statedDocuments writes them as the device''s epoch file format assertions');
        end

        function testTheWriterStatesOneAssertionPerFileKind(testCase)
            % [rig output file format assertions], [epoch file format
            % variable], [terms owed by today's decisions] (1)
            testCase.assumeTrue(~isempty(which('did2.build.statement')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'assertion.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `assertion`');
            f = names('VH-Lab reference list format', 'Intan RHD format');
            p = {'([^/]+)/reference\.txt', '([^/]+)/[^/]*\.rhd'};
            docs = ndi.setup.V2.rigFileFormatAssertions('dev_1', f, p, 'session_1');
            testCase.verifyNumElements(docs, 2);
            for k = 1:2
                t = jsonencode(docs{k});
                testCase.verifyTrue(contains(t, '"epoch file format"'));
                testCase.verifyTrue(contains(t, '"Regular expression"'));
                testCase.verifyTrue(contains(t, ['"' f{k}.name '"']));
                testCase.verifyTrue(contains(t, strrep(p{k}, '\', '\\')));
                testCase.verifyTrue(contains(t, '"dev_1"'), 'about the rig device');
            end
            testCase.verifyError(@() ndi.setup.V2.rigFileFormatAssertions('dev_1', f(1), {'(a)(b)'}), ...
                'ndi:setup:V2:rigFileFormatAssertions:badPattern');
        end

        function testThePredStimulusRigIsChosenByItsMarker(testCase)
            % [stimulus marker signal terms], [PRED rigs settled] (2), (3):
            % the PRED rigs' Intan RHD files and NDI epoch probe map file;
            % the stimulus rig's active-low pulse marker chooses the Rayo
            % lab reader through NDR 'intan'
            f = {struct('node', 'EMPTY:0000549', 'name', 'Intan RHD format'), ...
                struct('node', 'EMPTY:0000552', 'name', 'NDI epoch probe map format')};
            C = ndi.daq.rigClasses(f);
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.intan', ...
                'with no marker: NDI''s Intan reader, as for the other rigs');
            testCase.verifyEqual(C.probeMap, 'ndi.epoch.epochprobemap_daqsystem');
            testCase.verifyEmpty(C.metadataReaders);
            m = {struct('node', 'EMPTY:0000587', 'name', 'active-low pulse')};
            C = ndi.daq.rigClasses(f, m);
            testCase.verifyEqual(C.reader, 'ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries');
            testCase.verifyEqual(C.ndrReader, 'intan');
            testCase.verifyEqual(C.probeMapFormat, 2);
            testCase.verifyNumElements(C.metadataReaders, 1);
            testCase.verifyEqual(C.metadataReaders(1).class, 'ndi.daq.metadatareader.RayoLabStims');
            sys = ndi.daq.rigFromFormats([], 'rayo_stim', f, ...
                {'([^/]+)_[0-9]{6}_[0-9]{6}\.rhd', '([^/]+)_[0-9]{6}_[0-9]{6}\._epochprobemap\.txt'}, m);
            testCase.verifyClass(sys.daqreader, ?ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries);
            testCase.verifyClass(sys.daqmetadatareader{1}, ?ndi.daq.metadatareader.RayoLabStims);
        end

        function testTheWriterStatesTheStimulusMarker(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.statement')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'assertion.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `assertion`');
            docs = ndi.setup.V2.rigStimulusMarkerAssertion('dev_1', 'session_1');
            testCase.verifyNumElements(docs, 1);
            t = jsonencode(docs{1});
            for want = {'"stimulus marker signal"', '"EMPTY:0000586"', '"active-low pulse"', ...
                    '"EMPTY:0000587"', '"digital input channel"', '"count":1', '"dev_1"'}
                testCase.verifyTrue(contains(t, want{1}), want{1});
            end
        end

        function testAStatedRigTakesTheIdsOfTheDocumentsThatStateIt(testCase)
            % [rig v1 ids go to their assertions], [rig v1 ids by own file;
            % syncgraph rebuilt] (1) (did-schema did_v2_go_forward_class_audit.md,
            % Jess Haley, 2026-12-11): the system takes the device's id, the
            % navigator its probe-map file kind's assertion id, the reader the
            % recorded-data kind's, a metadata reader its file kind's; the
            % navigator names the device its ingestion manifests point at
            % ([clock alignment edge names] (2))
            f = [names('VH-Lab reference list format', 'VH-Lab stimulus trigger times format', ...
                'VH-Lab vertical blanking times format', 'NewStim stimulus record MAT layout'), {spike2()}];
            p = {'([^/]+)/reference\.txt', '([^/]+)/stimtimes\.txt', '([^/]+)/verticalblanking\.txt', ...
                '([^/]+)/stims\.mat', '([^/]+)/spike2data\.smr'};
            ids = struct('system', 'dev_1', 'assertions', {{'a_ref', 'a_stimtimes', 'a_vb', 'a_stims', 'a_smr'}});
            sys = ndi.daq.rigFromFormats([], 'vhvis_spike2', f, p, {}, ids);
            testCase.verifyEqual(sys.id(), 'dev_1');
            testCase.verifyEqual(sys.filenavigator.id(), 'a_stimtimes');
            testCase.verifyEqual(sys.daqreader.id(), 'a_smr');
            testCase.verifyEqual(sys.daqmetadatareader{1}.id(), 'a_stims');
            testCase.verifyEqual(sys.filenavigator.acquisitionSystemId(), 'dev_1');
            % with the roles each file holds ([a file's role is what it
            % holds]): reference.txt is the probe-map kind, but the ids sit
            % where v1's parts put them (VH-Lab/DID-matlab PR #757: navigator
            % on stimtimes.txt, reader on spike2data.smr, metadata on
            % stims.mat), and the navigator still opens stimtimes.txt
            r = {role('probe map'), role('stimulus events'), role('stimulus events'), ...
                role('stimulus parameters'), role('recorded signals')};
            sys = ndi.daq.rigFromFormats([], 'vhvis_spike2', f, p, {}, ids, 'Roles', r);
            testCase.verifyClass(sys.daqreader, ?ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2);
            testCase.verifyEqual(sys.filenavigator.id(), 'a_stimtimes');
            testCase.verifyEqual(sys.filenavigator.probemap_pattern, p{2});
            testCase.verifyEqual(sys.daqreader.id(), 'a_smr');
            testCase.verifyEqual(sys.daqmetadatareader{1}.id(), 'a_stims');
        end

        function testARigBuiltWithoutIdsTakesNewOnes(testCase)
            % with no ids (a rig built in code before it is added), the objects
            % take new ids and the navigator names no device
            f = names('VH-Lab reference list format', 'Intan RHD format', 'VH-Lab channel grouping format');
            p = {'([^/]+)/reference\.txt', '([^/]+)/[^/]*\.rhd', '([^/]+)/vhintan_channelgrouping\.txt'};
            sys = ndi.daq.rigFromFormats([], 'vhintan', f, p);
            testCase.verifyNotEmpty(sys.id());
            testCase.verifyEqual(sys.filenavigator.acquisitionSystemId(), '');
        end

        function testTheHaleyImageFormatsAreReadThroughNdrImage(testCase)
            % [image formats are the EDAM rows; Dab MAT layout] (1): MPEG-4 and
            % TIFF are the EDAM rows; a stated Haley rig is read by NDR's 'video'
            % or 'tiffstack' through the bodies navigator (Proposed, not decided:
            % the navigator choice, see ndi.daq.rigFormats)
            C = ndi.daq.rigClasses({struct('node', 'EDAM:format_3997', 'name', 'MPEG-4')});
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.image.ndr');
            testCase.verifyEqual(C.ndrReader, 'video');
            testCase.verifyEqual(C.system, 'ndi.daq.system.image');
            testCase.verifyEqual(C.navigator, 'ndi.file.navigator.bodies');
            C = ndi.daq.rigClasses({struct('node', 'EDAM:format_3591', 'name', 'TIFF')});
            testCase.verifyEqual(C.ndrReader, 'tiffstack');
            C = ndi.daq.rigClasses({struct('node', 'EMPTY:0000549', 'name', 'Intan RHD format')});
            testCase.verifyEqual(C.navigator, '', 'a rig whose files are in the session folder uses stems');
        end

        % ---- [rig file kinds state their role] --------------------------

        function testRolesPickTheReader(testCase)
            % Intan RHD and Spike2 files on one rig: by precedence the two
            % readers tie (an error, testTwoReadersAtOnePrecedenceAreAnError);
            % the stated roles say which file holds the recorded signals
            f = [names('Intan RHD format'), {spike2()}];
            C = ndi.daq.rigClasses(f, {}, 'Roles', {role('recorded signals'), role('Other')});
            testCase.verifyTrue(C.byRole);
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.intan');
            testCase.verifyEqual(C.system, 'ndi.daq.system.mfdaq');
            testCase.verifyEqual(C.readerFormat, 1);
            C = ndi.daq.rigClasses(f, {}, 'Roles', {role('clock synchronization'), role('recorded signals')});
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.cedspike2');
            testCase.verifyEqual(C.readerFormat, 2);
            testCase.verifyError(@() ndi.daq.rigClasses(f, {}, ...
                'Roles', {role('recorded signals'), role('recorded signals')}), ...
                'ndi:daq:rigClasses:ambiguousReader');
        end

        function testRolesPickTheProbeMap(testCase)
            % a rig holding both probe list formats: with no roles that is an
            % error; the probe-map role says which file is read
            f = names('Intan RHD format', 'VH-Lab channel grouping format', 'NDI epoch probe map format');
            testCase.verifyError(@() ndi.daq.rigClasses(f), 'ndi:daq:rigClasses:ambiguousProbeMap');
            C = ndi.daq.rigClasses(f, {}, 'Roles', ...
                {role('recorded signals'), role('Other'), role('probe map')});
            testCase.verifyEqual(C.probeMap, 'ndi.epoch.epochprobemap_daqsystem');
            testCase.verifyEqual(C.probeMapFormat, 3);
            C = ndi.daq.rigClasses(f, {}, 'Roles', ...
                {role('recorded signals'), role('probe map'), role('Other')});
            testCase.verifyEqual(C.probeMap, 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab');
            testCase.verifyEqual(C.probeMapFormat, 2);
            testCase.verifyError(@() ndi.daq.rigClasses(f, {}, 'Roles', ...
                {role('recorded signals'), role('probe map'), role('probe map')}), ...
                'ndi:daq:rigClasses:ambiguousProbeMap', ...
                'two probe-map kinds whose classes differ are still an error');
            % [a file's role is what it holds]: reference.txt and a channel
            % grouping file are both probe map, read by one class: no error
            f = names('VH-Lab reference list format', 'Intan RHD format', 'VH-Lab channel grouping format');
            C = ndi.daq.rigClasses(f, {}, 'Roles', ...
                {role('probe map'), role('recorded signals'), role('probe map')});
            testCase.verifyEqual(C.probeMap, 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab');
            testCase.verifyEqual(C.probeMapFormat, [1 3]);
            testCase.verifyEqual(C.probeMapFile, 3, 'the channel grouping file is the one the class opens');
            testCase.verifyEmpty(C.unread);
            % reference.txt the only probe-map kind: it is the file
            C = ndi.daq.rigClasses(f(1:2), {}, 'Roles', {role('probe map'), role('recorded signals')});
            testCase.verifyEqual(C.probeMapFormat, 1);
            testCase.verifyEqual(C.probeMapFile, 1);
        end

        function testTheV1RigsWithRolesGetTheirV1Classes(testCase)
            % the corpus rigs, roles stated: the same classes v1 stored
            C = ndi.daq.rigClasses(names('VH-Lab reference list format', 'Intan RHD format', ...
                'VH-Lab channel grouping format', 'linear clock mapping text format'), {}, 'Roles', ...
                {role('probe map'), role('recorded signals'), role('probe map'), role('clock synchronization')});
            testCase.verifyTrue(C.byRole);
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.intan');
            testCase.verifyEqual(C.readerFormat, 2);
            testCase.verifyEqual(C.probeMap, 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab');
            testCase.verifyEqual(C.probeMapFormat, [1 3], 'reference.txt and the channel grouping file');
            testCase.verifyEqual(C.probeMapFile, 3, 'v1 read the channel grouping file');
            testCase.verifyEmpty(C.metadataReaders);
            testCase.verifyEmpty(C.unread);

            % the stimulus rig: its Spike2 file holds the recorded signals,
            % and the stimulus layout's reader adds the trigger times to it
            C = ndi.daq.rigClasses([names('VH-Lab reference list format', ...
                'VH-Lab stimulus trigger times format', 'VH-Lab vertical blanking times format', ...
                'NewStim stimulus record MAT layout'), {spike2()}], {}, 'Roles', ...
                {role('probe map'), role('stimulus events'), role('stimulus events'), ...
                role('stimulus parameters'), role('recorded signals')});
            testCase.verifyEqual(C.reader, 'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2');
            testCase.verifyEqual(C.readerFormat, 2);
            testCase.verifyEqual(C.system, 'ndi.daq.system.mfdaq');
            testCase.verifyEqual(C.probeMap, 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab');
            testCase.verifyEqual(C.probeMapFormat, 1, 'reference.txt is the probe-map kind');
            testCase.verifyEqual(C.probeMapFile, 2, ...
                'the class opens stimtimes.txt, as v1 did (a stimulus-events kind in a format it reads)');
            testCase.verifyEmpty(C.unread);
            testCase.verifyNumElements(C.metadataReaders, 1);
            testCase.verifyEqual(C.metadataReaders(1).class, 'ndi.daq.metadatareader.NewStimStims');
            testCase.verifyEqual(C.metadataReaders(1).format, 4);

            % the Dabrowska rig, through NDR
            C = ndi.daq.rigClasses(names('Dabrowska lab MAT layout', 'NDI epoch probe map format'), {}, ...
                'Roles', {role('recorded signals'), role('probe map')});
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.ndr');
            testCase.verifyEqual(C.ndrReader, 'dabrowska');
            testCase.verifyEqual(C.probeMapFormat, 2);

            % the PRED stimulus rig: roles, then its marker
            C = ndi.daq.rigClasses(names('Intan RHD format', 'NDI epoch probe map format'), ...
                {struct('node', 'EMPTY:0000587', 'name', 'active-low pulse')}, ...
                'Roles', {role('recorded signals'), role('probe map')});
            testCase.verifyEqual(C.reader, 'ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries');
            testCase.verifyEqual(C.metadataReaders(1).class, 'ndi.daq.metadatareader.RayoLabStims');
            testCase.verifyEqual(C.metadataReaders(1).format, 2);
        end

        function testWithRolesAFileReadsOnlyInItsRole(testCase)
            % the stimulus layout's row names a reader, but with roles stated
            % and no Spike2 recorded-signals kind there is nothing for it to
            % add to: the rig has no reader (precedence is not read)
            f = names('VH-Lab stimulus trigger times format', 'NewStim stimulus record MAT layout');
            C = ndi.daq.rigClasses(f, {}, 'Roles', {role('stimulus events'), role('Other')});
            testCase.verifyEqual(C.reader, '');
            testCase.verifyEmpty(C.metadataReaders, 'stims.mat is read only as stimulus parameters');
            C = ndi.daq.rigClasses(f);
            testCase.verifyEqual(C.reader, 'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2', ...
                'with no role, the precedence fallback still chooses it');
            testCase.verifyNumElements(C.metadataReaders, 1);
        end

        function testARoleItsFormatCannotFillIsReported(testCase)
            % probe map on an Intan RHD file (no probe map class), stimulus
            % parameters on a reference list (no metadata reader), recorded
            % signals on a channel grouping file (no reader)
            C = ndi.daq.rigClasses(names('Intan RHD format', 'VH-Lab reference list format', ...
                'VH-Lab channel grouping format'), {}, 'Roles', ...
                {role('probe map'), role('stimulus parameters'), role('recorded signals')});
            testCase.verifyEqual(C.reader, '');
            testCase.verifyEqual(C.probeMap, '');
            testCase.verifyEmpty(C.probeMapFormat);
            testCase.verifyEmpty(C.metadataReaders);
            testCase.verifyEqual(C.unread, [1 2 3]);
        end

        function testARoleIsMatchedByNode(testCase)
            f = names('Intan RHD format', 'NDI epoch probe map format');
            C = ndi.daq.rigClasses(f, {}, 'Roles', ...
                {struct('node', 'EMPTY:0000601', 'name', 'recorded data'), role('probe map')});
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.intan', 'its node, whatever its name');
            C = ndi.daq.rigClasses(f, {}, 'Roles', ...
                {struct('node', '', 'name', 'recorded signals'), role('probe map')});
            testCase.verifyTrue(C.byRole);
            testCase.verifyEqual(C.unknownRoles, 1, 'a role with no node is not matched by its name');
            testCase.verifyEqual(C.reader, '');
            testCase.verifyEqual(C.probeMapFormat, 2);
            C = ndi.daq.rigClasses(f, {}, 'Roles', ...
                {struct('node', 'EMPTY:9999999', 'name', 'recorded signals'), []});
            testCase.verifyEqual(C.unknownRoles, 1);
            testCase.verifyError(@() ndi.daq.rigClasses(f, {}, 'Roles', {role('probe map')}), ...
                'ndi:daq:rigClasses:sizes');
        end

        function testNoRoleFallsBack(testCase)
            % no role stated (absent, or [] on every kind): today's choice
            f = [names('VH-Lab reference list format', 'VH-Lab stimulus trigger times format', ...
                'VH-Lab vertical blanking times format', 'NewStim stimulus record MAT layout'), {spike2()}];
            for roles = {{}, {[], [], [], [], []}}
                C = ndi.daq.rigClasses(f, {}, 'Roles', roles{1});
                testCase.verifyFalse(C.byRole);
                testCase.verifyEqual(C.reader, 'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2');
                testCase.verifyEqual(C.readerFormat, 2);
                testCase.verifyEqual(C.probeMapFormat, 2);
                testCase.verifyEqual(C.metadataReaders(1).format, 4);
                testCase.verifyEmpty(C.unknownRoles);
                testCase.verifyEmpty(C.unread);
            end
            testCase.verifyError(@() ndi.daq.rigClasses([names('Intan RHD format'), {spike2()}], {}, ...
                'Roles', {[], []}), 'ndi:daq:rigClasses:ambiguousReader');
        end

        function testTheRigIsBuiltFromRoles(testCase)
            % rigFromFormats reads the roles: the classes, the reader's id
            % from the recorded-signals kind, and the navigator keeps them
            f = names('VH-Lab reference list format', 'Intan RHD format', 'Intan RHD format', ...
                'VH-Lab channel grouping format');
            p = {'([^/]+)/reference\.txt', '([^/]+)/a[^/]*\.rhd', '([^/]+)/b[^/]*\.rhd', ...
                '([^/]+)/vhintan_channelgrouping\.txt'};
            r = {role('Other'), role('Other'), role('recorded signals'), role('probe map')};
            ids = struct('system', 'dev_1', 'assertions', {{'a_ref', 'a_rhd1', 'a_rhd2', 'a_cg'}});
            sys = ndi.daq.rigFromFormats([], 'vhintan', f, p, {}, ids, 'Roles', r);
            testCase.verifyClass(sys.daqreader, ?ndi.daq.reader.mfdaq.intan);
            testCase.verifyEqual(sys.daqreader.id(), 'a_rhd2', ...
                'the reader takes the recorded-signals kind''s id, not the first Intan RHD kind''s');
            testCase.verifyEqual(sys.filenavigator.id(), 'a_cg');
            testCase.verifyEqual(sys.filenavigator.probemap_pattern, p{4});
            testCase.verifyEqual(sys.filenavigator.roles, r);
            % reference.txt states probe map beside the channel grouping
            % file ([a file's role is what it holds]): the navigator's id
            % and its probe-map file are still the channel grouping kind's
            % (by format, VH-Lab/DID-matlab PR #757's rigNavigatorOf)
            r2 = {role('probe map'), role('Other'), role('recorded signals'), role('probe map')};
            sys = ndi.daq.rigFromFormats([], 'vhintan', f, p, {}, ids, 'Roles', r2);
            testCase.verifyEqual(sys.daqreader.id(), 'a_rhd2');
            testCase.verifyEqual(sys.filenavigator.id(), 'a_cg', 'the channel grouping kind''s id, not reference.txt''s');
            testCase.verifyEqual(sys.filenavigator.probemap_pattern, p{4});
            testCase.verifyEqual(sys.filenavigator.roles, r2);
            % with no channel grouping kind, the reference list kind's
            sys = ndi.daq.rigFromFormats([], 'vhintan', f(1:3), p(1:3), {}, ...
                struct('system', 'dev_1', 'assertions', {{'a_ref', 'a_rhd1', 'a_rhd2'}}), ...
                'Roles', r2(1:3));
            testCase.verifyEqual(sys.filenavigator.id(), 'a_ref');
            testCase.verifyEqual(sys.filenavigator.probemap_pattern, p{1});
            sys = ndi.daq.rigFromFormats([], 'vhintan', f, p, {}, ids);
            testCase.verifyEqual(sys.daqreader.id(), 'a_rhd1', 'with no role: the first recorded-data kind');
            testCase.verifyEqual(sys.filenavigator.roles, {});
        end

        function testStatedRolesAreReadFromTheAssertions(testCase)
            % ndi.daq.rigFileFormats reads the role condition beside the
            % pattern condition; an assertion with no role is still a row
            testCase.assumeTrue(~isempty(which('did2.build.statement')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'assertion.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `assertion`');
            variable = ndi.setup.V2.registeredTerm('EMPTY:0000548', 'epoch file format');
            regex = ndi.setup.V2.registeredTerm('EDAM:data_1352', 'Regular expression');
            roleVar = ndi.setup.V2.registeredTerm('EMPTY:0000600', 'epoch file role');
            rhd = ndi.setup.V2.registeredTerm('EMPTY:0000549', 'Intan RHD format');
            pm = ndi.setup.V2.registeredTerm('EMPTY:0000552', 'NDI epoch probe map format');
            withRole = did2.build.statement('assertion', 'dev_1', variable, rhd, 'ValueKind', 'term', ...
                'Conditions', did2.build.list(did2.build.condition(regex, 'Text', '([^/]+)\.rhd'), ...
                did2.build.condition(roleVar, 'Term', ...
                ndi.setup.V2.registeredTerm('EMPTY:0000601', 'recorded signals'))), ...
                'SessionId', 'session_1');
            noRole = did2.build.statement('assertion', 'dev_1', variable, pm, 'ValueKind', 'term', ...
                'Conditions', did2.build.condition(regex, 'Text', '([^/]+)\.epochprobemap\.txt'), ...
                'SessionId', 'session_1');
            docs = cellfun(@(d) struct('document_properties', props(d)), {withRole, noRole}, ...
                'UniformOutput', false);
            S = struct('database_search', @(q) docs);
            rows = ndi.daq.rigFileFormats(S);
            fprintf('  DENOMINATOR: %d assertion(s) given; %d row(s) read\n', numel(docs), numel(rows));
            testCase.verifyNumElements(rows, 2);
            a = rows(strcmp({rows.assertion_id}, ndi.document.idOf(props(withRole))));
            b = rows(strcmp({rows.assertion_id}, ndi.document.idOf(props(noRole))));
            testCase.verifyNumElements(a, 1);
            testCase.verifyNumElements(b, 1);
            testCase.verifyEqual(a.device_id, 'dev_1');
            testCase.verifyEqual(a.pattern, '([^/]+)\.rhd');
            testCase.verifyEqual(a.role.node, 'EMPTY:0000601');
            testCase.verifyEqual(a.format.node, 'EMPTY:0000549');
            testCase.verifyEmpty(b.role);
            testCase.verifyEqual(b.pattern, '([^/]+)\.epochprobemap\.txt');
            rigs = ndi.daq.rigClasses({rows.format}, {}, 'Roles', {rows.role});
            testCase.verifyTrue(rigs.byRole);
            testCase.verifyEqual(rigs.reader, 'ndi.daq.reader.mfdaq.intan');
        end

        function testTheWriterStatesTheRoleBesideThePattern(testCase)
            % ndi.setup.V2.rigFileFormatAssertions 'Roles': a kind with a
            % role gets the "epoch file role" condition beside its pattern
            % condition, and ndi.daq.rigFileFormats reads it back; a kind
            % with [] states none; a role outside the closed list is refused
            testCase.assumeTrue(~isempty(which('did2.build.statement')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'assertion.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `assertion`');
            f = names('VH-Lab reference list format', 'Intan RHD format');
            p = {'([^/]+)/reference\.txt', '([^/]+)/[^/]*\.rhd'};
            docs = ndi.setup.V2.rigFileFormatAssertions('dev_1', f, p, 'session_1', ...
                'Roles', {[], role('recorded signals')});
            testCase.verifyNumElements(docs, 2);
            S = struct('database_search', @(q) cellfun(@(d) struct('document_properties', props(d)), ...
                docs, 'UniformOutput', false));
            rows = ndi.daq.rigFileFormats(S);
            fprintf('  DENOMINATOR: %d assertion(s) written; %d row(s) read\n', numel(docs), numel(rows));
            testCase.assertNumElements(rows, 2);
            a = rows(strcmp({rows.pattern}, p{1}));
            b = rows(strcmp({rows.pattern}, p{2}));
            testCase.assertNumElements(a, 1);
            testCase.assertNumElements(b, 1);
            testCase.verifyEmpty(a.role, 'a kind given no role states one');
            testCase.verifyEqual(b.role.node, 'EMPTY:0000601');
            t = jsonencode(props(docs{2}));
            testCase.verifyTrue(contains(t, '"epoch file role"'));
            testCase.verifyTrue(contains(t, '"Regular expression"'), 'the pattern condition is still there');
            testCase.verifyError(@() ndi.setup.V2.rigFileFormatAssertions('dev_1', f, p, 'session_1', ...
                'Roles', {[], struct('node', 'EMPTY:0000999', 'name', 'recorded data')}), ...
                'ndi:setup:V2:rigFileFormatAssertions:badRole');
            testCase.verifyError(@() ndi.setup.V2.rigFileFormatAssertions('dev_1', f, p, 'session_1', ...
                'Roles', {role('Other')}), 'ndi:setup:V2:rigFileFormatAssertions:sizes');
        end

        % ---- [formats are matched by node] ------------------------------

        function testAFormatIsMatchedByNodeWhenItsNameDiffers(testCase)
            C = ndi.daq.rigClasses({struct('node', 'EMPTY:0000549', 'name', 'Intan RHD2000 data file')});
            testCase.verifyEqual(C.reader, 'ndi.daq.reader.mfdaq.intan');
            testCase.verifyEmpty(C.unknown);
            C = ndi.daq.rigClasses({struct('node', 'EMPTY:0000585', 'name', 'stims.mat')});
            testCase.verifyEqual(C.metadataReaders(1).class, 'ndi.daq.metadatareader.NewStimStims');
        end

        function testAFormatIsNotMatchedByName(testCase)
            % a row's name with no node, or with another node, is not that row
            C = ndi.daq.rigClasses({struct('node', '', 'name', 'Intan RHD format'), ...
                struct('node', 'EMPTY:0000552', 'name', 'Intan RHD format'), 'Intan RHD format'});
            testCase.verifyEqual(C.reader, '');
            testCase.verifyEqual(C.unknown, [1 3]);
            testCase.verifyEqual(C.probeMap, 'ndi.epoch.epochprobemap_daqsystem', ...
                'format 2 is the NDI epoch probe map row, by its node');
        end

        function testTheNewStimRowHasItsNode(testCase)
            % empty-ontology EMPTY:0000585, "NewStim stimulus record MAT layout"
            T = ndi.daq.rigFormats();
            r = T(strcmp({T.name}, 'NewStim stimulus record MAT layout'));
            testCase.verifyNumElements(r, 1);
            testCase.verifyEqual(r.node, 'EMPTY:0000585');
            testCase.verifyEqual(r.metadataReader, 'ndi.daq.metadatareader.NewStimStims');
            fprintf('  DENOMINATOR: %d ndi.daq.rigFormats row(s)\n', numel(T));
            for t = 1:numel(T)
                testCase.verifyNotEmpty(T(t).node, sprintf('row %s has a node', T(t).name));
            end
            testCase.verifyEqual(numel(unique({T.node})), numel(T), 'no two rows share a node');
        end

        function testTheRolesAreTheBindingsClosedList(testCase)
            % did-schema condition_bindings, `epoch file role` (EMPTY:0000600)
            R = ndi.daq.rigFileRoles();
            testCase.verifyEqual({R.node}, {'EMPTY:0000601', 'EMPTY:0000602', 'EMPTY:0000603', ...
                'EMPTY:0000604', 'EMPTY:0000605', 'NCIT:C17649'});
            testCase.verifyEqual({R.name}, {'recorded signals', 'probe map', 'stimulus parameters', ...
                'stimulus events', 'clock synchronization', 'Other'});
        end

        function testAnAddedReaderExtendsTheReaderItAddsTo(testCase)
            T = ndi.daq.rigFormats();
            n = 0;
            for t = 1:numel(T)
                if isempty(T(t).addsTo)
                    continue;
                end
                n = n + 1;
                testCase.verifyTrue(any(strcmp(T(t).addsTo, superclasses(T(t).reader))), ...
                    sprintf('%s is a subclass of %s', T(t).reader, T(t).addsTo));
                testCase.verifyTrue(any(strcmp(T(t).addsTo, {T.reader})), ...
                    'it adds to a reader some row names');
            end
            fprintf('  DENOMINATOR: %d row(s) of %d with addsTo\n', n, numel(T));
            testCase.verifyEqual(n, 1);
        end

        function testAMetadataFileIsFoundOnItsFullPath(testCase)
            rx = ndi.daq.fullPathRegexp('([^/]+)/stims\.mat');
            testCase.verifyNotEmpty(regexpi('/data/s/t00001/stims.mat', rx, 'once'));
            testCase.verifyNotEmpty(regexpi('C:\data\s\t00001\stims.mat', rx, 'once'));
            testCase.verifyEmpty(regexpi('/data/s/t00001/xstims.mat', rx, 'once'));
        end
    end
end

function c = names(varargin)
% the decided format terms by name, with their nodes written out here
% (did_v2_go_forward_class_audit.md; empty-ontology `V2`), not read from
% ndi.daq.rigFormats: a format is matched by node ([formats are matched by node])
nodes = struct( ...
    'IntanRHDformat', 'EMPTY:0000549', ...
    'VHLabreferencelistformat', 'EMPTY:0000550', ...
    'VHLabchannelgroupingformat', 'EMPTY:0000551', ...
    'NDIepochprobemapformat', 'EMPTY:0000552', ...
    'VHLabstimulustriggertimesformat', 'EMPTY:0000553', ...
    'VHLabverticalblankingtimesformat', 'EMPTY:0000554', ...
    'linearclockmappingtextformat', 'EMPTY:0000555', ...
    'DabrowskalabMATlayout', 'EMPTY:0000556', ...
    'NewStimstimulusrecordMATlayout', 'EMPTY:0000585');
c = cellfun(@(n) struct('node', nodes.(regexprep(n, '[^A-Za-z]', '')), 'name', n), ...
    varargin, 'UniformOutput', false);
end

function t = role(name)
% an epoch file role term ([rig file kinds state their role]; did-schema
% condition_bindings `epoch file role`, written out here)
switch name
    case 'recorded signals', node = 'EMPTY:0000601';
    case 'probe map', node = 'EMPTY:0000602';
    case 'stimulus parameters', node = 'EMPTY:0000603';
    case 'stimulus events', node = 'EMPTY:0000604';
    case 'clock synchronization', node = 'EMPTY:0000605';
    case 'Other', node = 'NCIT:C17649';
end
t = struct('node', node, 'name', name);
end

function p = props(d)
% a built document's properties (a struct, or a did2.document's)
p = d;
if isa(d, 'did2.document')
    p = d.documentProperties;
end
end

function t = spike2()
% [Spike2 files are the openMINDS content type]: matched by node
t = struct('node', 'openminds:contentTypes/application_vnd.spike2.sonpy.son', 'name', 'Spike2');
end
