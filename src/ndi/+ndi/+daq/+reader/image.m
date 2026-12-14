classdef image < ndi.daq.reader
    % ndi.daq.reader.image - abstract reader for image-series (frame) data
    %
    % ndi.daq.reader.image is the imaging counterpart of ndi.daq.reader.mfdaq.
    % It extends ndi.daq.reader DIRECTLY, as a sibling of mfdaq, NOT a subclass:
    % images are frames on a pixel grid, not (sample x channel) columns, and do
    % not fit the mfdaq 1-D sampled API. This class declares the frame API
    % surface (numframes, readframes, framesize, dimensionorder, datatype,
    % frametimes) and provides a generic ingest/read-ingested implementation.
    % Ingested frames are stored in compressed segment files of about 50 MB
    % (see INGEST_EPOCHFILES), so reading part of an epoch opens only part of it.
    %
    % Concrete readers (e.g. ndi.daq.reader.image.ndr, the thin bridge to
    % NDR-matlab) implement the live frame methods. Format reading lives in
    % NDR-matlab; NDI never hand-rolls per-format image readers.
    %
    % Clock model (the imageseries timestamp question):
    %   - The base epochclock is 'no_time' (inherited from ndi.daq.reader):
    %     a clockless slide scan / z-stack is one ordered epoch with no real
    %     time axis; frames are addressed by index.
    %   - A movie overrides epochclock to a real clock ('dev_local_time') and
    %     returns per-frame times from FRAMETIMES, in that clock's units. The
    %     element/probe then surface those times through the NDI epoch clock /
    %     syncgraph system, exactly as ndi.element.timeseries does for ephys.
    %
    % The frame API design is adapted from nansen.stack.ImageStack (VervaekeLab,
    % https://github.com/VervaekeLab/NANSEN); see ndr.reader.tiffstack.
    %
    % See also: ndi.daq.reader, ndi.daq.reader.mfdaq, ndi.daq.reader.image.ndr,
    %   ndi.daq.system.image

    properties (GetAccess=public, SetAccess=protected)
    end

    methods

        function obj = image(varargin)
            % ndi.daq.reader.image - create a new ndi.daq.reader.image object
            %
            %  OBJ = ndi.daq.reader.image()
            %
            %  ndi.daq.reader.image has abstract frame methods; it is meant to
            %  be overridden (see ndi.daq.reader.image.ndr).
            %
            obj = obj@ndi.daq.reader(varargin{:});
        end % ndi.daq.reader.image

        %% live frame API (abstract; concrete readers must override)

        function n = numframes(ndi_daqreader_image_obj, epochfiles)
            % NUMFRAMES - number of frames in an image epoch
            %
            % N = NUMFRAMES(NDI_DAQREADER_IMAGE_OBJ, EPOCHFILES)
            %
            % Abstract: concrete subclasses must override. Adapted from
            % nansen.stack.ImageStack NumTimepoints/NumPlanes.
            error('ndi:daq:reader:image:abstract','numframes must be overridden by a concrete ndi.daq.reader.image subclass.');
        end % numframes()

        function sz = framesize(ndi_daqreader_image_obj, epochfiles)
            % FRAMESIZE - [Y X C Z T] extent of an image epoch, without reading pixels
            %
            % SZ = FRAMESIZE(NDI_DAQREADER_IMAGE_OBJ, EPOCHFILES)
            %
            % Abstract. Adapted from nansen.stack.ImageStack/getFrameSetSize.
            error('ndi:daq:reader:image:abstract','framesize must be overridden by a concrete ndi.daq.reader.image subclass.');
        end % framesize()

        function order = dimensionorder(ndi_daqreader_image_obj, epochfiles)
            % DIMENSIONORDER - dimension order of the returned frames (default 'YXCZT')
            %
            % ORDER = DIMENSIONORDER(NDI_DAQREADER_IMAGE_OBJ, EPOCHFILES)
            %
            % Adapted from nansen.stack.ImageStack DataDimensionOrder.
            order = 'YXCZT';
        end % dimensionorder()

        function dt = datatype(ndi_daqreader_image_obj, epochfiles)
            % DATATYPE - underlying numeric class of the image data
            %
            % DT = DATATYPE(NDI_DAQREADER_IMAGE_OBJ, EPOCHFILES)
            %
            % Abstract. Adapted from nansen.stack.ImageStack DataType.
            error('ndi:daq:reader:image:abstract','datatype must be overridden by a concrete ndi.daq.reader.image subclass.');
        end % datatype()

        function t = frametimes(ndi_daqreader_image_obj, epochfiles, frameind)
            % FRAMETIMES - the time of each requested frame, in EPOCHCLOCK units
            %
            % T = FRAMETIMES(NDI_DAQREADER_IMAGE_OBJ, EPOCHFILES, FRAMEIND)
            %
            % Abstract. Adapted from nansen.stack.ImageStack/getFrameTimes.
            error('ndi:daq:reader:image:abstract','frametimes must be overridden by a concrete ndi.daq.reader.image subclass.');
        end % frametimes()

        function frames = readframes(ndi_daqreader_image_obj, epochfiles, frameind, options)
            % READFRAMES - read image frames from an epoch
            %
            % FRAMES = READFRAMES(NDI_DAQREADER_IMAGE_OBJ, EPOCHFILES, FRAMEIND)
            % FRAMES = READFRAMES(..., 'SelectC', C, 'SelectZ', Z)
            %
            % Returns an array in DIMENSIONORDER (default 'YXCZT') with the
            % timepoints FRAMEIND collapsed to the trailing dimension:
            % [Y X numel(C) numel(Z) numel(FRAMEIND)]. The name/value options
            % 'SelectC' / 'SelectZ' select a subset of the channel / plane axes
            % (default [] = all).
            %
            % Abstract. Adapted from nansen.stack.ImageStack/getFrameSet.
            arguments
                ndi_daqreader_image_obj
                epochfiles
                frameind = []
                options.SelectC (1,:) double = []
                options.SelectZ (1,:) double = []
            end
            error('ndi:daq:reader:image:abstract','readframes must be overridden by a concrete ndi.daq.reader.image subclass.');
        end % readframes()

        function channels = getchannelsepoch(ndi_daqreader_image_obj, epochfiles)
            % GETCHANNELSEPOCH - list channels available for an image epoch
            %
            % CHANNELS = GETCHANNELSEPOCH(NDI_DAQREADER_IMAGE_OBJ, EPOCHFILES)
            %
            % Default: a single 'image' channel named 'image1'. Concrete
            % readers may override.
            channels = vlt.data.emptystruct('name','type','time_channel');
            channels(1).name = 'image1';
            channels(1).type = 'image';
            channels(1).time_channel = [];
        end % getchannelsepoch()

        function m = metadata(ndi_daqreader_image_obj, epochfiles)
            % METADATA - standardized image-acquisition metadata for an epoch
            %
            % M = METADATA(NDI_DAQREADER_IMAGE_OBJ, EPOCHFILES)
            %
            % Returns a struct of standardized image-acquisition metadata for
            % the epoch: the raster-scan timing and geometry that let a caller
            % reconstruct when each line/pixel was sampled, separately from the
            % pixel data. ALL TIME FIELDS ARE IN SECONDS. The struct fields are:
            %
            %   israster        - logical; true if this epoch is a raster scan
            %                     with known line/frame timing
            %   frame_period    - time to acquire one frame (s)
            %   line_period     - time to acquire one scanned line/row (s)
            %   dwell_time      - per-pixel dwell time (s)
            %   lines_per_frame - number of scanned lines (rows) per frame
            %   pixels_per_line - number of pixels (columns) per line
            %   bidirectional   - logical; true if alternate lines are scanned
            %                     in the reverse direction
            %
            % The default returns the "empty" struct (israster=false, NaN
            % timing) from ndi.daq.reader.image.emptymetadata. Concrete readers
            % that can supply acquisition metadata (e.g. ndi.daq.reader.image.ndr
            % forwarding a raster reader) override this. Not every image epoch is
            % a raster scan, and not every raster scan preserves this timing, so
            % callers should check ISRASTER / for NaN fields.
            %
            % See also: ndi.daq.reader.image.emptymetadata,
            %   ndi.daq.reader.image.ndr/metadata, ndi.probe.image/linetimes
            m = ndi.daq.reader.image.emptymetadata();
        end % metadata()

        %% ingestion

        function d = ingest_epochfiles(ndi_daqreader_image_obj, epochfiles, epoch_id, options)
            % INGEST_EPOCHFILES - create a document with the ingested image data for an epoch
            %
            % D = INGEST_EPOCHFILES(NDI_DAQREADER_IMAGE_OBJ, EPOCHFILES, EPOCH_ID, ...)
            %
            % Creates an ndi.document of type 'daqreader_image_epochdata_ingested'
            % that stores the image frames plus a small queryable header
            % (dimension order/size, data type, number of frames, frame times,
            % clock type) and the epoch clock / t0_t1 of the base
            % daqreader_epochdata_ingested. The document D is NOT added to any
            % database.
            %
            % The frames are stored in SEGMENTS, each a run of consecutive frames
            % in its own file ('frames_seg.bin_1', 'frames_seg.bin_2', ...), so
            % that reading a few frames of a long epoch needs only the segments
            % that hold them (for a cloud dataset, only those are downloaded).
            % Every segment of an epoch holds the same number of frames, except
            % the last, which holds the remainder. That number is chosen so that
            % a segment is about SegmentBytes before compression (at least one
            % frame) and is recorded in the header as 'frames_per_segment'. Each
            % segment is compressed with the codec named in the header's
            % 'segment_codec'.
            %
            % This function takes name/value pairs that modify its behavior:
            % |---------------------------|-----------------------------------------------|
            % | Parameter (default)       | Description                                   |
            % |---------------------------|-----------------------------------------------|
            % | SegmentBytes (preference  | Target size of one segment in bytes, before   |
            % |   Ingestion.Image.        |   compression (50e6 unless the preference was |
            % |   Segment_Size)           |   changed). 0 writes no segments: all frames  |
            % |                           |   go in one flat file, 'frames.bin', the      |
            % |                           |   format used before segments existed.        |
            % | Codec (preference         | 'blosc-zstd' (lossless; Blosc with Zstd and   |
            % |   Ingestion.Image.        |   byte shuffle, through ndr.format.blosc) or  |
            % |   Segment_Codec)          |   'raw' (no compression). If 'blosc-zstd' is  |
            % |                           |   asked for but cannot be used on this        |
            % |                           |   computer, a warning is given and the        |
            % |                           |   segments are stored 'raw'.                  |
            % |---------------------------|-----------------------------------------------|
            %
            % See also: ndi.daq.reader.image/readframes_ingested,
            %   ndi.daq.reader.image.framesPerSegment, ndi.preferences
            %
            arguments
                ndi_daqreader_image_obj
                epochfiles
                epoch_id
                options.SegmentBytes (1,1) double {mustBeNonnegative} = ...
                    ndi.preferences.get('Ingestion.Image.Segment_Size')
                options.Codec (1,:) char {mustBeMember(options.Codec, {'raw','blosc-zstd'})} = ...
                    char(ndi.preferences.get('Ingestion.Image.Segment_Codec'))
            end
            sz = ndi_daqreader_image_obj.framesize(epochfiles);
            dorder = ndi_daqreader_image_obj.dimensionorder(epochfiles);
            dtype = ndi_daqreader_image_obj.datatype(epochfiles);
            n = ndi_daqreader_image_obj.numframes(epochfiles);
            ft = ndi_daqreader_image_obj.frametimes(epochfiles, 1:n);

            ec = ndi_daqreader_image_obj.epochclock(epochfiles);
            ec_ = {};
            for i=1:numel(ec)
                ec_{i} = ec{i}.ndi_clocktype2char();
            end
            daqreader_epochdata_ingested.epochtable.epochclock = ec_;
            daqreader_epochdata_ingested.epochtable.t0_t1 = ndi.fun.doc.t0_t1cell2array(...
                ndi_daqreader_image_obj.t0_t1(epochfiles));

            header.dimension_order = dorder;
            header.dimension_size = sz(:)';
            header.data_type = dtype;
            header.num_frames = n;
            % always store one time per frame as a 1xN row (NaN for clockless
            % epochs). The frametimes field is a matrix in the schema, so it
            % must be a 1-row vector; an empty [] (0x0) fails validation.
            ftrow = ft(:)';
            if isempty(ftrow)
                ftrow = nan(1, max(n,1));
            end
            header.frametimes = ftrow;
            if ~isempty(ec)
                header.clocktype = ec{1}.ndi_clocktype2char();
            else
                header.clocktype = 'no_time';
            end

            % standardized image-acquisition metadata (raster line/frame timing
            % etc., in seconds), so it rides along with the ingested frames and
            % can be read back by metadata_ingested.
            header.metadata = ndi_daqreader_image_obj.metadata(epochfiles);

            % how the frames are split into files
            segmented = options.SegmentBytes > 0;
            if segmented
                framesPerSegment = ndi.daq.reader.image.framesPerSegment(...
                    ndi.daq.reader.image.bytesPerFrame(sz, dtype), options.SegmentBytes);
                numSegments = ceil(n / framesPerSegment);
                codec = ndi.daq.reader.image.usableCodec(options.Codec, dtype);
            else
                framesPerSegment = 0;
                numSegments = 0;
                codec = 'raw';
            end
            header.frames_per_segment = framesPerSegment;
            header.num_segments = numSegments;
            header.segment_codec = codec;

            epochid_struct.epochid = epoch_id;

            d = ndi.document('daqreader_image_epochdata_ingested', ...
                'daqreader_image_epochdata_ingested', header, ...
                'daqreader_epochdata_ingested', daqreader_epochdata_ingested, ...
                'epochid', epochid_struct);
            d = d.set_dependency_value('daqreader_id', ndi_daqreader_image_obj.id());

            if ~segmented
                % one flat raw binary file (column-major, dtype)
                frames = ndi_daqreader_image_obj.readframes(epochfiles, 1:n);
                framesfile = ndi.daq.reader.image.writeSegment(frames, dtype, 'raw');
                d = d.add_file('frames.bin', framesfile);
                return;
            end

            % one file per segment; only one segment is in memory at a time
            for seg = 1:numSegments
                [f0, f1] = ndi.daq.reader.image.segmentFrames(seg, framesPerSegment, n);
                frames = ndi_daqreader_image_obj.readframes(epochfiles, f0:f1);
                segmentfile = ndi.daq.reader.image.writeSegment(frames, dtype, codec);
                d = d.add_file(ndi.daq.reader.image.segmentFileName(seg), segmentfile);
            end
        end % ingest_epochfiles()

        %% read-from-ingested-document API

        function header = ingested_header(ndi_daqreader_image_obj, epochfiles, S)
            % INGESTED_HEADER - return the image header struct from an ingested epoch document
            %
            % HEADER = INGESTED_HEADER(NDI_DAQREADER_IMAGE_OBJ, EPOCHFILES, S)
            %
            d = ndi_daqreader_image_obj.getingesteddocument(epochfiles, S);
            header = d.document_properties.daqreader_image_epochdata_ingested;
        end % ingested_header()

        function n = numframes_ingested(ndi_daqreader_image_obj, epochfiles, S)
            % NUMFRAMES_INGESTED - number of frames for an ingested image epoch
            header = ndi_daqreader_image_obj.ingested_header(epochfiles, S);
            n = header.num_frames;
        end % numframes_ingested()

        function sz = framesize_ingested(ndi_daqreader_image_obj, epochfiles, S)
            % FRAMESIZE_INGESTED - [Y X C Z T] extent for an ingested image epoch
            header = ndi_daqreader_image_obj.ingested_header(epochfiles, S);
            sz = header.dimension_size(:)';
        end % framesize_ingested()

        function order = dimensionorder_ingested(ndi_daqreader_image_obj, epochfiles, S)
            % DIMENSIONORDER_INGESTED - dimension order for an ingested image epoch
            header = ndi_daqreader_image_obj.ingested_header(epochfiles, S);
            order = header.dimension_order;
        end % dimensionorder_ingested()

        function dt = datatype_ingested(ndi_daqreader_image_obj, epochfiles, S)
            % DATATYPE_INGESTED - numeric class for an ingested image epoch
            header = ndi_daqreader_image_obj.ingested_header(epochfiles, S);
            dt = header.data_type;
        end % datatype_ingested()

        function t = frametimes_ingested(ndi_daqreader_image_obj, epochfiles, frameind, S)
            % FRAMETIMES_INGESTED - per-frame times for an ingested image epoch
            header = ndi_daqreader_image_obj.ingested_header(epochfiles, S);
            allt = header.frametimes(:);
            if isempty(allt) % clockless epoch: reconstruct NaN per frame
                allt = nan(header.num_frames,1);
            end
            if nargin<3 || isempty(frameind)
                t = allt;
            else
                t = allt(frameind);
            end
        end % frametimes_ingested()

        function frames = readframes_ingested(ndi_daqreader_image_obj, epochfiles, frameind, S, options)
            % READFRAMES_INGESTED - read frames for an ingested image epoch
            %
            % FRAMES = READFRAMES_INGESTED(NDI_DAQREADER_IMAGE_OBJ, EPOCHFILES, FRAMEIND, S)
            % FRAMES = READFRAMES_INGESTED(..., 'SelectC', C, 'SelectZ', Z)
            %
            % Reads the requested frames back from the binary files of the
            % ingested document and returns them in 'YXCZT' order with the
            % timepoints collapsed to the trailing dimension. The 'SelectC' /
            % 'SelectZ' options subset the channel / plane axes (default [] =
            % all) by post-selection.
            %
            % If the document stores its frames in segments (see
            % INGEST_EPOCHFILES), only the segments that hold a requested frame
            % are opened. Documents made before segments existed hold all of
            % their frames in one file, 'frames.bin', and are read as before.
            %
            arguments
                ndi_daqreader_image_obj
                epochfiles
                frameind = []
                S = []
                options.SelectC (1,:) double = []
                options.SelectZ (1,:) double = []
            end
            d = ndi_daqreader_image_obj.getingesteddocument(epochfiles, S);
            header = d.document_properties.daqreader_image_epochdata_ingested;
            sz = header.dimension_size(:)';
            n = header.num_frames;
            dtype = header.data_type;
            if nargin<3 || isempty(frameind)
                frameind = 1:n;
            end
            frameind = frameind(:)';
            if any(frameind < 1 | frameind > n | frameind ~= round(frameind))
                error('ndi:daq:reader:image:badframe', ...
                    ['Frame indexes must be integers from 1 to ' int2str(n) '.']);
            end

            if ~ndi.daq.reader.image.isSegmented(header)
                % the format before segments: every frame in 'frames.bin'
                raw = ndi.daq.reader.image.readDocumentFile(S, d, 'frames.bin', dtype, 'raw');
                allframes = ndi.daq.reader.image.shapeFrames(raw, sz, n);
                frames = allframes(:,:,:,:,frameind);
            else
                framesPerSegment = header.frames_per_segment;
                codec = 'raw';
                if isfield(header,'segment_codec') && ~isempty(header.segment_codec)
                    codec = char(header.segment_codec);
                end
                segmentOfFrame = ceil(frameind / framesPerSegment);
                segments = unique(segmentOfFrame);
                frames = [];
                for i = 1:numel(segments)
                    seg = segments(i);
                    [f0, f1] = ndi.daq.reader.image.segmentFrames(seg, framesPerSegment, n);
                    raw = ndi.daq.reader.image.readDocumentFile(S, d, ...
                        ndi.daq.reader.image.segmentFileName(seg), dtype, codec);
                    segframes = ndi.daq.reader.image.shapeFrames(raw, sz, f1 - f0 + 1);
                    if isempty(frames) % now the planes per frame are known
                        szf = size(segframes, 1:4);
                        frames = zeros([szf numel(frameind)], 'like', segframes);
                    end
                    here = find(segmentOfFrame == seg);
                    frames(:,:,:,:,here) = segframes(:,:,:,:,frameind(here) - f0 + 1); %#ok<AGROW> allocated in full above
                end
                if isempty(frames) % no frames were asked for
                    frames = ndi.daq.reader.image.shapeFrames(zeros(0, 1, dtype), sz, 0);
                end
            end
            if ~isempty(options.SelectC)
                frames = frames(:,:,options.SelectC,:,:);
            end
            if ~isempty(options.SelectZ)
                frames = frames(:,:,:,options.SelectZ,:);
            end
        end % readframes_ingested()

        function channels = getchannelsepoch_ingested(ndi_daqreader_image_obj, epochfiles, S)
            % GETCHANNELSEPOCH_INGESTED - list channels for an ingested image epoch
            channels = ndi_daqreader_image_obj.getchannelsepoch(epochfiles);
        end % getchannelsepoch_ingested()

        function m = metadata_ingested(ndi_daqreader_image_obj, epochfiles, S)
            % METADATA_INGESTED - image-acquisition metadata for an ingested image epoch
            %
            % M = METADATA_INGESTED(NDI_DAQREADER_IMAGE_OBJ, EPOCHFILES, S)
            %
            % Returns the standardized image-acquisition metadata (see
            % ndi.daq.reader.image/metadata) recorded in the ingested epoch
            % document header. Documents ingested before the metadata field
            % existed do not carry it; in that case the default "empty" struct
            % (ndi.daq.reader.image.emptymetadata) is returned.
            %
            % See also: ndi.daq.reader.image/metadata, ndi.daq.reader.image/ingest_epochfiles
            header = ndi_daqreader_image_obj.ingested_header(epochfiles, S);
            if isfield(header,'metadata') && isstruct(header.metadata)
                m = header.metadata;
            else
                m = ndi.daq.reader.image.emptymetadata();
            end
        end % metadata_ingested()

    end % methods

    methods (Static)

        function n = bytesPerFrame(dimensionSize, dataType)
            % BYTESPERFRAME - size in bytes of one frame (timepoint) of image data
            %
            % N = ndi.daq.reader.image.bytesPerFrame(DIMENSIONSIZE, DATATYPE)
            %
            % DIMENSIONSIZE is the [Y X C Z T] extent of the data and DATATYPE is
            % its numeric class (e.g. 'uint16'). One frame is one timepoint: all
            % of its channels and planes, Y*X*C*Z elements. Extents that are
            % missing or 0 count as 1.
            %
            arguments
                dimensionSize (1,:) double
                dataType (1,:) char
            end
            extent = ones(1,4);
            m = min(4, numel(dimensionSize));
            extent(1:m) = dimensionSize(1:m);
            extent(extent < 1) = 1;
            n = prod(extent) * ndi.daq.reader.image.bytesPerElement(dataType);
        end % bytesPerFrame()

        function n = bytesPerElement(dataType)
            % BYTESPERELEMENT - size in bytes of one element of a numeric class
            %
            % N = ndi.daq.reader.image.bytesPerElement(DATATYPE)
            %
            % DATATYPE is a MATLAB numeric class name such as 'uint16'; 'logical'
            % and 'char' are also accepted.
            %
            arguments
                dataType (1,:) char
            end
            switch lower(dataType)
                case {'uint8','int8','logical'}
                    n = 1;
                case {'uint16','int16','char'}
                    n = 2;
                case {'uint32','int32','single'}
                    n = 4;
                case {'uint64','int64','double'}
                    n = 8;
                otherwise
                    error('ndi:daq:reader:image:unknowndatatype', ...
                        ['Unknown image data type ''' dataType '''.']);
            end
        end % bytesPerElement()

        function n = framesPerSegment(bytesPerFrame, segmentBytes)
            % FRAMESPERSEGMENT - how many frames go in one ingested segment file
            %
            % N = ndi.daq.reader.image.framesPerSegment(BYTESPERFRAME, SEGMENTBYTES)
            %
            % The largest whole number of frames of BYTESPERFRAME bytes that fits
            % in SEGMENTBYTES bytes, and at least 1: a frame bigger than
            % SEGMENTBYTES gets a segment to itself.
            %
            % Example: 512 x 512 uint16 frames in 50 MB segments
            %    n = ndi.daq.reader.image.framesPerSegment(512*512*2, 50e6) % 95
            %
            arguments
                bytesPerFrame (1,1) double {mustBePositive}
                segmentBytes (1,1) double {mustBePositive}
            end
            n = max(1, floor(segmentBytes / bytesPerFrame));
        end % framesPerSegment()

        function [f0, f1] = segmentFrames(segment, framesPerSegment, numFrames)
            % SEGMENTFRAMES - the first and last frame held by an ingested segment
            %
            % [F0, F1] = ndi.daq.reader.image.segmentFrames(SEGMENT, FRAMESPERSEGMENT, NUMFRAMES)
            %
            % Segment number SEGMENT (from 1) of an epoch of NUMFRAMES frames
            % holds frames F0 through F1. Every segment holds FRAMESPERSEGMENT
            % frames except the last, which holds what is left.
            %
            arguments
                segment (1,1) double {mustBeInteger, mustBePositive}
                framesPerSegment (1,1) double {mustBeInteger, mustBePositive}
                numFrames (1,1) double {mustBeInteger, mustBeNonnegative}
            end
            f0 = (segment - 1) * framesPerSegment + 1;
            f1 = min(segment * framesPerSegment, numFrames);
            if f0 > numFrames
                error('ndi:daq:reader:image:nosuchsegment', ...
                    ['There is no segment ' int2str(segment) ' in an epoch of ' ...
                    int2str(numFrames) ' frames at ' int2str(framesPerSegment) ' frames per segment.']);
            end
        end % segmentFrames()

        function name = segmentFileName(segment)
            % SEGMENTFILENAME - the document file name of an ingested segment
            %
            % NAME = ndi.daq.reader.image.segmentFileName(SEGMENT)
            %
            % Returns 'frames_seg.bin_1' for segment 1, and so on.
            %
            arguments
                segment (1,1) double {mustBeInteger, mustBePositive}
            end
            name = ['frames_seg.bin_' int2str(segment)];
        end % segmentFileName()

        function b = isSegmented(header)
            % ISSEGMENTED - does an ingested image header describe segment files?
            %
            % B = ndi.daq.reader.image.isSegmented(HEADER)
            %
            % HEADER is the 'daqreader_image_epochdata_ingested' structure of an
            % ingested document. B is true if the frames are stored in segment
            % files, and false if they are all in one 'frames.bin' (documents
            % made before segments existed, or with 'SegmentBytes' 0).
            %
            arguments
                header (1,1) struct
            end
            b = isfield(header, 'frames_per_segment') && ...
                ~isempty(header.frames_per_segment) && ...
                header.frames_per_segment > 0;
        end % isSegmented()

        function codec = usableCodec(codec, dataType)
            % USABLECODEC - the codec that can actually be used to write segments
            %
            % CODEC = ndi.daq.reader.image.usableCodec(CODEC, DATATYPE)
            %
            % Returns CODEC if segments of class DATATYPE can be compressed with
            % it on this computer. If CODEC is 'blosc-zstd' and a trial
            % compression fails (for instance, NDR-matlab's Blosc support could
            % not be set up), a warning is given and 'raw' is returned, so an
            % ingestion is not stopped by a missing compressor.
            %
            arguments
                codec (1,:) char {mustBeMember(codec, {'raw','blosc-zstd'})}
                dataType (1,:) char
            end
            if strcmp(codec, 'raw')
                return;
            end
            try
                trial = zeros(16, 1, dataType);
                back = ndi.daq.reader.image.decodeSegment(...
                    ndi.daq.reader.image.encodeSegment(trial, codec), dataType, codec);
                assert(isequal(back(:), trial(:)));
            catch ME
                warning('ndi:daq:reader:image:codecUnavailable', ...
                    ['Image frames will be stored without compression because the ''' ...
                    codec ''' codec could not be used: ' ME.message]);
                codec = 'raw';
            end
        end % usableCodec()

        function bytes = encodeSegment(frames, codec)
            % ENCODESEGMENT - turn frames into the bytes of an ingested segment file
            %
            % BYTES = ndi.daq.reader.image.encodeSegment(FRAMES, CODEC)
            %
            % FRAMES is a numeric array. BYTES is a uint8 column: for CODEC
            % 'raw', the elements of FRAMES in column-major order in the
            % computer's byte order (little-endian on every platform MATLAB
            % runs on); for 'blosc-zstd', one Blosc container of those bytes.
            %
            arguments
                frames
                codec (1,:) char {mustBeMember(codec, {'raw','blosc-zstd'})}
            end
            if islogical(frames) || ischar(frames)
                error('ndi:daq:reader:image:notnumeric', 'FRAMES must be a numeric array.');
            end
            switch codec
                case 'raw'
                    bytes = typecast(frames(:), 'uint8');
                case 'blosc-zstd'
                    bytes = ndr.format.blosc.encode(frames, 'cname', 'zstd', 'shuffle', 1);
                    bytes = bytes(:);
            end
        end % encodeSegment()

        function data = decodeSegment(bytes, dataType, codec)
            % DECODESEGMENT - turn the bytes of an ingested segment file back into data
            %
            % DATA = ndi.daq.reader.image.decodeSegment(BYTES, DATATYPE, CODEC)
            %
            % The reverse of ndi.daq.reader.image.encodeSegment. DATA is a
            % column of class DATATYPE; shape it with
            % ndi.daq.reader.image.shapeFrames.
            %
            arguments
                bytes uint8
                dataType (1,:) char
                codec (1,:) char {mustBeMember(codec, {'raw','blosc-zstd'})}
            end
            bytes = bytes(:);
            if strcmp(codec, 'blosc-zstd')
                bytes = ndr.format.blosc.decode(bytes);
                bytes = bytes(:);
            end
            data = typecast(bytes, dataType);
        end % decodeSegment()

        function filename = writeSegment(frames, dataType, codec)
            % WRITESEGMENT - write frames to a new temporary segment file
            %
            % FILENAME = ndi.daq.reader.image.writeSegment(FRAMES, DATATYPE, CODEC)
            %
            % Writes FRAMES, as class DATATYPE, to a new temporary file with
            % CODEC ('raw' or 'blosc-zstd') and returns its full path.
            %
            arguments
                frames
                dataType (1,:) char
                codec (1,:) char {mustBeMember(codec, {'raw','blosc-zstd'})}
            end
            filename = ndi.file.temp_name();
            fid = fopen(filename, 'w', 'ieee-le');
            if fid<0
                error('ndi:daq:reader:image:writefail', ...
                    ['Could not open temp file ' filename ' for writing.']);
            end
            closer = onCleanup(@() fclose(fid));
            if strcmp(codec, 'raw')
                fwrite(fid, frames, dataType);
            else
                if ~isa(frames, dataType)
                    frames = cast(frames, dataType);
                end
                fwrite(fid, ndi.daq.reader.image.encodeSegment(frames, codec), 'uint8');
            end
        end % writeSegment()

        function data = readDocumentFile(S, d, name, dataType, codec)
            % READDOCUMENTFILE - read one binary file of an ingested image document
            %
            % DATA = ndi.daq.reader.image.readDocumentFile(S, D, NAME, DATATYPE, CODEC)
            %
            % Reads the whole file NAME of the ndi.document D in the session or
            % dataset S and returns its contents as a column of class DATATYPE,
            % undoing CODEC ('raw' or 'blosc-zstd').
            %
            binobj = S.database_openbinarydoc(d, name);
            fname = binobj.fullpathfilename;
            fid = fopen(fname, 'r', 'ieee-le');
            if fid<0
                S.database_closebinarydoc(binobj);
                error('ndi:daq:reader:image:readfail', ...
                    ['Could not open ingested frames file ' fname '.']);
            end
            try
                if strcmp(codec, 'raw')
                    data = fread(fid, Inf, ['*' dataType]);
                else
                    data = fread(fid, Inf, '*uint8');
                end
            catch ME
                fclose(fid);
                S.database_closebinarydoc(binobj);
                rethrow(ME);
            end
            fclose(fid);
            S.database_closebinarydoc(binobj);
            if ~strcmp(codec, 'raw')
                data = ndi.daq.reader.image.decodeSegment(data, dataType, codec);
            end
        end % readDocumentFile()

        function frames = shapeFrames(data, dimensionSize, numFrames)
            % SHAPEFRAMES - shape a column of pixel data into [Y X C Z T] frames
            %
            % FRAMES = ndi.daq.reader.image.shapeFrames(DATA, DIMENSIONSIZE, NUMFRAMES)
            %
            % DATA holds NUMFRAMES whole frames in column-major order and
            % DIMENSIONSIZE is the [Y X C Z T] extent of the epoch. FRAMES is
            % [Y X C P NUMFRAMES], where P, the number of planes in one frame,
            % is worked out from the amount of data.
            %
            arguments
                data
                dimensionSize (1,:) double
                numFrames (1,1) double {mustBeInteger, mustBeNonnegative}
            end
            extent = ones(1,3);
            m = min(3, numel(dimensionSize));
            extent(1:m) = dimensionSize(1:m);
            if numFrames == 0 || isempty(data)
                frames = reshape(data([]), [extent 1 0]);
                return;
            end
            planes = numel(data) / (prod(extent) * numFrames);
            if planes < 1 || planes ~= round(planes)
                error('ndi:daq:reader:image:badsize', ...
                    ['The stored image data (' int2str(numel(data)) ' elements) do not hold ' ...
                    int2str(numFrames) ' frames of size ' mat2str(extent) '.']);
            end
            frames = reshape(data, [extent planes numFrames]);
        end % shapeFrames()

        function m = emptymetadata()
            % EMPTYMETADATA - the standardized image-metadata struct with default (unknown) values
            %
            % M = ndi.daq.reader.image.emptymetadata()
            %
            % Returns the standardized image-acquisition metadata struct used by
            % ndi.daq.reader.image/metadata, with every field at its "unknown"
            % default: israster=false, bidirectional=false, and NaN for each
            % timing/geometry value. This mirrors ndr.reader.base.emptyimagemetadata
            % on the NDR side, so the NDI and NDR structs share the same fields.
            % ALL TIME FIELDS ARE IN SECONDS.
            %
            % See also: ndi.daq.reader.image/metadata
            m = struct('israster', false, ...
                'frame_period', NaN, ...
                'line_period', NaN, ...
                'dwell_time', NaN, ...
                'lines_per_frame', NaN, ...
                'pixels_per_line', NaN, ...
                'bidirectional', false);
        end % emptymetadata()
    end % methods (Static)

end % classdef
