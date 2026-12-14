classdef imageSegmentTest < matlab.unittest.TestCase
    % IMAGESEGMENTTEST - the arithmetic and encoding of ingested image segments
    %
    %   Tests the static helpers of ndi.daq.reader.image that decide how the
    %   frames of an image epoch are split into segment files and how one
    %   segment is written and read back. None of these tests needs a session,
    %   a database or NDR-matlab's image readers. The 'blosc-zstd' tests are
    %   skipped (via assumeTrue) where NDR-matlab's Blosc support cannot be used.

    methods (Test)

        function testBytesPerFrame(testCase)
            testCase.verifyEqual(ndi.daq.reader.image.bytesPerFrame([512 512 1 1 600], 'uint16'), 512*512*2);
            testCase.verifyEqual(ndi.daq.reader.image.bytesPerFrame([10 8 3 4 6], 'uint8'), 10*8*3*4);
            testCase.verifyEqual(ndi.daq.reader.image.bytesPerFrame([10 8 2 1 6], 'double'), 10*8*2*8);
            % missing or zero extents count as 1
            testCase.verifyEqual(ndi.daq.reader.image.bytesPerFrame([10 8], 'single'), 10*8*4);
            testCase.verifyEqual(ndi.daq.reader.image.bytesPerFrame([10 8 0 0 0], 'int16'), 10*8*2);
        end

        function testBytesPerElement(testCase)
            types = {'uint8','int8','uint16','int16','uint32','int32','single','uint64','int64','double'};
            sizes = [1 1 2 2 4 4 4 8 8 8];
            for i = 1:numel(types)
                testCase.verifyEqual(ndi.daq.reader.image.bytesPerElement(types{i}), sizes(i), types{i});
            end
            testCase.verifyError(@() ndi.daq.reader.image.bytesPerElement('notatype'), ...
                'ndi:daq:reader:image:unknowndatatype');
        end

        function testFramesPerSegment(testCase)
            % 512 x 512 uint16 frames in 50 MB segments
            testCase.verifyEqual(ndi.daq.reader.image.framesPerSegment(512*512*2, 50e6), 95);
            % an exact fit
            testCase.verifyEqual(ndi.daq.reader.image.framesPerSegment(100, 500), 5);
            % a frame larger than the target gets a segment to itself
            testCase.verifyEqual(ndi.daq.reader.image.framesPerSegment(8e9, 50e6), 1);
        end

        function testSegmentFrames(testCase)
            [f0, f1] = ndi.daq.reader.image.segmentFrames(1, 4, 10);
            testCase.verifyEqual([f0 f1], [1 4]);
            [f0, f1] = ndi.daq.reader.image.segmentFrames(2, 4, 10);
            testCase.verifyEqual([f0 f1], [5 8]);
            [f0, f1] = ndi.daq.reader.image.segmentFrames(3, 4, 10); % the last holds the remainder
            testCase.verifyEqual([f0 f1], [9 10]);
            [f0, f1] = ndi.daq.reader.image.segmentFrames(1, 95, 10); % one short segment
            testCase.verifyEqual([f0 f1], [1 10]);
            testCase.verifyError(@() ndi.daq.reader.image.segmentFrames(4, 4, 10), ...
                'ndi:daq:reader:image:nosuchsegment');
        end

        function testEverySegmentCoversEveryFrameOnce(testCase)
            numFrames = 23;
            for framesPerSegment = [1 2 5 23 40]
                seen = zeros(1, numFrames);
                for seg = 1:ceil(numFrames/framesPerSegment)
                    [f0, f1] = ndi.daq.reader.image.segmentFrames(seg, framesPerSegment, numFrames);
                    seen(f0:f1) = seen(f0:f1) + 1;
                    % agrees with the rule the reader uses to find a frame
                    testCase.verifyEqual(ceil((f0:f1)/framesPerSegment), repmat(seg, 1, f1-f0+1));
                end
                testCase.verifyEqual(seen, ones(1, numFrames), ...
                    sprintf('%d frames per segment', framesPerSegment));
            end
        end

        function testSegmentFileName(testCase)
            testCase.verifyEqual(ndi.daq.reader.image.segmentFileName(1), 'frames_seg.bin_1');
            testCase.verifyEqual(ndi.daq.reader.image.segmentFileName(12), 'frames_seg.bin_12');
        end

        function testIsSegmented(testCase)
            % a header from before segments existed has no such field
            testCase.verifyFalse(ndi.daq.reader.image.isSegmented(struct('num_frames', 6)));
            testCase.verifyFalse(ndi.daq.reader.image.isSegmented(struct('frames_per_segment', 0)));
            testCase.verifyFalse(ndi.daq.reader.image.isSegmented(struct('frames_per_segment', [])));
            testCase.verifyTrue(ndi.daq.reader.image.isSegmented(struct('frames_per_segment', 95)));
        end

        function testShapeFrames(testCase)
            truth = reshape(uint16(1:(5*4*2*3*6)), [5 4 2 3 6]); % Y X C Z T
            out = ndi.daq.reader.image.shapeFrames(truth(:), [5 4 2 3 6], 6);
            testCase.verifyEqual(out, truth);
            % one plane per frame
            truth1 = reshape(uint16(1:(5*4*1*1*6)), [5 4 1 1 6]);
            out1 = ndi.daq.reader.image.shapeFrames(truth1(:), [5 4 1 1 6], 6);
            testCase.verifyEqual(out1, truth1);
            % no frames
            out0 = ndi.daq.reader.image.shapeFrames(zeros(0,1,'uint16'), [5 4 1 1 6], 0);
            testCase.verifyEqual(size(out0), [5 4 1 1 0]);
            testCase.verifyClass(out0, 'uint16');
            % data that are not a whole number of frames
            testCase.verifyError(@() ndi.daq.reader.image.shapeFrames(uint16(1:7)', [5 4 1 1 6], 2), ...
                'ndi:daq:reader:image:badsize');
        end

        function testRawRoundTrip(testCase)
            types = {'uint8','uint16','int16','single','double'};
            for i = 1:numel(types)
                frames = cast(reshape(mod((1:(5*4*2*3))*37, 250), [5 4 2 1 3]), types{i});
                bytes = ndi.daq.reader.image.encodeSegment(frames, 'raw');
                testCase.verifyClass(bytes, 'uint8');
                testCase.verifyEqual(numel(bytes), numel(frames) * ndi.daq.reader.image.bytesPerElement(types{i}));
                back = ndi.daq.reader.image.decodeSegment(bytes, types{i}, 'raw');
                testCase.verifyEqual(ndi.daq.reader.image.shapeFrames(back, [5 4 2 1 3], 3), frames, types{i});
            end
        end

        function testRawFileRoundTrip(testCase)
            frames = reshape(uint16(1:(5*4*3)) * 11, [5 4 1 1 3]);
            filename = ndi.daq.reader.image.writeSegment(frames, 'uint16', 'raw');
            cleaner = onCleanup(@() delete(filename));
            info = dir(filename);
            testCase.verifyEqual(info.bytes, numel(frames) * 2, ...
                'A raw segment file should be exactly the pixel bytes.');
            fid = fopen(filename, 'r', 'ieee-le');
            back = fread(fid, Inf, '*uint16');
            fclose(fid);
            testCase.verifyEqual(ndi.daq.reader.image.shapeFrames(back, [5 4 1 1 3], 3), frames);
        end

        function testUsableCodecRaw(testCase)
            testCase.verifyEqual(ndi.daq.reader.image.usableCodec('raw', 'uint16'), 'raw');
        end

        function testBloscRoundTrip(testCase)
            testCase.assumeTrue(ndi.unittest.daq.imageSegmentTest.bloscAvailable(), ...
                'NDR-matlab Blosc support is not available; skipping the blosc-zstd segment test.');
            testCase.verifyEqual(ndi.daq.reader.image.usableCodec('blosc-zstd', 'uint16'), 'blosc-zstd');
            % smooth data, so that it compresses
            [x, y, t] = ndgrid(1:64, 1:48, 1:5);
            frames = reshape(uint16(1000 + 3*x + 2*y + 10*t), [64 48 1 1 5]);
            bytes = ndi.daq.reader.image.encodeSegment(frames, 'blosc-zstd');
            testCase.verifyClass(bytes, 'uint8');
            testCase.verifyLessThan(numel(bytes), numel(frames) * 2, ...
                'Smooth data should come out smaller than its raw bytes.');
            back = ndi.daq.reader.image.decodeSegment(bytes, 'uint16', 'blosc-zstd');
            testCase.verifyEqual(ndi.daq.reader.image.shapeFrames(back, [64 48 1 1 5], 5), frames, ...
                'blosc-zstd must be lossless.');

            filename = ndi.daq.reader.image.writeSegment(frames, 'uint16', 'blosc-zstd');
            cleaner = onCleanup(@() delete(filename));
            fid = fopen(filename, 'r', 'ieee-le');
            filebytes = fread(fid, Inf, '*uint8');
            fclose(fid);
            back2 = ndi.daq.reader.image.decodeSegment(filebytes, 'uint16', 'blosc-zstd');
            testCase.verifyEqual(ndi.daq.reader.image.shapeFrames(back2, [64 48 1 1 5], 5), frames);
        end

    end % methods (Test)

    methods (Static)

        function tf = bloscAvailable()
            % BLOSCAVAILABLE - can NDR-matlab's Blosc encode and decode here?
            tf = false;
            if isempty(which('ndr.format.blosc.encode')), return; end
            try
                x = uint16(1:32)';
                y = typecast(ndr.format.blosc.decode(ndr.format.blosc.encode(x)), 'uint16');
                tf = isequal(x, y(:));
            catch
                tf = false;
            end
        end

    end % methods (Static)

end % classdef
