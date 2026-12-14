classdef imageSegmentIngestTest < matlab.unittest.TestCase
    % IMAGESEGMENTINGESTTEST - ingest image epochs in segments and read them back
    %
    %   Builds a session with one movie epoch (as ndi.unittest.daq.imageTiffstackTest
    %   does), ingests it with the image-ingestion preferences set so that the
    %   epoch is split into several small segments, and checks the ingested
    %   document (segment count, file names, codec) and that every way of
    %   asking for frames returns the pixels that were written. It is run for
    %   uncompressed segments, for 'blosc-zstd' segments, and with segments
    %   turned off (one flat 'frames.bin', the format before segments, which
    %   must stay readable).
    %
    %   Skipped (via assumeTrue) when NDR-matlab's 'tiffstack' reader is not on
    %   the path; the 'blosc-zstd' case is also skipped where NDR-matlab's Blosc
    %   support cannot be used.

    properties (TestParameter)
        % framesPerSegment 0 means "not segmented"
        layout = struct( ...
            'rawSegments',     struct('codec', 'raw',        'framesPerSegment', 4), ...
            'bloscSegments',   struct('codec', 'blosc-zstd', 'framesPerSegment', 4), ...
            'oneFramePerFile', struct('codec', 'raw',        'framesPerSegment', 1), ...
            'oneBigSegment',   struct('codec', 'raw',        'framesPerSegment', 1000), ...
            'notSegmented',    struct('codec', 'raw',        'framesPerSegment', 0));
    end

    methods (Test)

        function testIngestAndRead(testCase, layout)
            import ndi.unittest.daq.imageTiffstackTest
            import ndi.unittest.daq.imageSegmentTest

            testCase.assumeTrue(imageTiffstackTest.tiffstackAvailable(), ...
                'NDR-matlab ''tiffstack'' reader is not available; skipping.');
            if strcmp(layout.codec, 'blosc-zstd')
                testCase.assumeTrue(imageSegmentTest.bloscAvailable(), ...
                    'NDR-matlab Blosc support is not available; skipping.');
            end

            Y = 10; X = 8; T = 10;
            bytesPerFrame = Y * X * 2; % uint16

            % ---- set the ingestion preferences, and put them back after ----
            oldSize = ndi.preferences.get('Ingestion.Image.Segment_Size');
            oldCodec = ndi.preferences.get('Ingestion.Image.Segment_Codec');
            restorer = onCleanup(@() ndi.unittest.daq.imageSegmentIngestTest.restore(oldSize, oldCodec));
            ndi.preferences.set('Ingestion.Image.Segment_Size', layout.framesPerSegment * bytesPerFrame);
            ndi.preferences.set('Ingestion.Image.Segment_Codec', layout.codec);

            % ---- one movie epoch -------------------------------------------
            dirname = tempname();
            mkdir(dirname);
            cleaner = onCleanup(@() imageTiffstackTest.removeDir(dirname));

            truth = imageTiffstackTest.makeStack(Y, X, T, 500);
            imageTiffstackTest.writeMultipageTiff(fullfile(dirname, 'movieB.tif'), truth);
            times = (0:T-1)' * 0.05 + 100;
            imageTiffstackTest.writeAscii(fullfile(dirname, 'movieB_frametimes.txt'), times);
            imageTiffstackTest.writeProbeMap(fullfile(dirname, 'movieB.epochprobemap.ndi'));

            E = ndi.session.dir('imgseg', dirname);
            E.database_clear('yes');
            subject = ndi.subject('mouse1@nosuchlab.org', '');
            E.database_add(subject.newdocument());
            nav = ndi.file.navigator(E, {'#.tif', '#.epochprobemap.ndi'}, ...
                'ndi.epoch.epochprobemap_daqsystem', {'(.*)\.epochprobemap.ndi'});
            reader = ndi.daq.reader.image.ndr('tiffstack');
            dev = ndi.daq.system.image('image1', nav, reader);
            E.daqsystem_add(dev);
            E.cache.clear();

            et = dev.epochtable();
            testCase.assertEqual(numel(et), 1, 'Expected 1 epoch.');
            epoch = et(1).epoch_id;

            % ---- ingest ----------------------------------------------------
            [b, ~] = dev.ingest('ShowProgress', false);
            testCase.verifyEqual(b, 1, 'ingest() did not report success.');
            E.cache.clear();

            % ---- the ingested document -------------------------------------
            docs = E.database_search(ndi.query('', 'isa', 'daqreader_image_epochdata_ingested'));
            testCase.assertEqual(numel(docs), 1, 'Expected one ingested image document.');
            header = docs{1}.document_properties.daqreader_image_epochdata_ingested;
            names = sort({docs{1}.document_properties.files.file_info.name});
            testCase.verifyEqual(header.num_frames, T);

            if layout.framesPerSegment == 0
                testCase.verifyFalse(ndi.daq.reader.image.isSegmented(header), ...
                    'Segment size 0 should store the frames unsegmented.');
                testCase.verifyEqual(header.num_segments, 0);
                testCase.verifyEqual(names, {'frames.bin'});
            else
                expectedSegments = ceil(T / layout.framesPerSegment);
                testCase.verifyTrue(ndi.daq.reader.image.isSegmented(header));
                testCase.verifyEqual(header.frames_per_segment, layout.framesPerSegment);
                testCase.verifyEqual(header.num_segments, expectedSegments);
                testCase.verifyEqual(char(header.segment_codec), layout.codec);
                expectedNames = arrayfun(@(s) ndi.daq.reader.image.segmentFileName(s), ...
                    1:expectedSegments, 'UniformOutput', false);
                testCase.verifyEqual(names, sort(expectedNames), ...
                    'The document should hold one file per segment and no frames.bin.');
            end

            % ---- read back: everything, single frames, across segments ------
            testCase.verifyEqual(dev.readframes(epoch), truth, 'All frames did not round-trip.');
            for f = 1:T
                testCase.verifyEqual(dev.readframes(epoch, f), truth(:,:,:,:,f), ...
                    sprintf('Frame %d did not round-trip.', f));
            end
            pick = [9 2 5 4 10 2]; % out of order, repeated, spanning segments
            testCase.verifyEqual(dev.readframes(epoch, pick), truth(:,:,:,:,pick), ...
                'Frames asked for out of order did not round-trip.');
            testCase.verifyEqual(dev.readframes(epoch, 3:8), truth(:,:,:,:,3:8), ...
                'A run of frames across segment edges did not round-trip.');

            ft = dev.frametimes(epoch);
            testCase.verifyEqual(ft(:), times, 'Frame times mismatch (ingested).');

            % ---- a time-windowed read through the probe ---------------------
            p = E.getprobes('name', 'camera');
            testCase.assertNotEmpty(p, 'Expected an imaging probe.');
            if iscell(p), p = p{1}; end
            [imgs, tt] = p.readframes(epoch, times(4), times(7));
            testCase.verifyEqual(tt(:), times(4:7), 'Time-windowed read returned wrong times.');
            testCase.verifyEqual(imgs, truth(:,:,:,:,4:7), 'Time-windowed read returned wrong frames.');
        end

    end % methods (Test)

    methods (Static)

        function restore(oldSize, oldCodec)
            % RESTORE - put the image-ingestion preferences back
            ndi.preferences.set('Ingestion.Image.Segment_Size', oldSize);
            ndi.preferences.set('Ingestion.Image.Segment_Codec', oldCodec);
        end

    end % methods (Static)

end % classdef
