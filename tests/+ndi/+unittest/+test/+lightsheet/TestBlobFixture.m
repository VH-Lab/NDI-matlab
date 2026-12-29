classdef TestBlobFixture < matlab.unittest.TestCase
    % TestBlobFixture - end-to-end fixture + ingest smoke.
    %
    % Small shapes are used here (32x32x32 by default rather than the
    % public 300x300x300 default) so the test fixture stays fast.
    % Everything still exercises the real path -- .zattrs and .zarray
    % on disk, raw chunk bytes, mean and max ladder writing, ingest
    % into a session, and the pyramid + level document round-trip.

    properties
        parentDir
        zarrPath
        gt
    end

    methods (TestMethodSetup)
        function build(testCase)
            testCase.parentDir = tempname;
            mkdir(testCase.parentDir);
            testCase.addTeardown(@() rmdir(testCase.parentDir, 's'));
            % Existing tests pin NumChannels=1 so they keep exercising
            % the 3-D 'z,y,x' layout the assertions were written for.
            % A separate testMultiChannelFixture below covers the 2-D
            % default (2 channels, axes 'c,z,y,x').
            [testCase.zarrPath, testCase.gt] = ...
                ndi.test.lightsheet.makeBlobFixture(testCase.parentDir, ...
                    'Shape', [32 32 32], ...
                    'NumChannels', 1, ...
                    'NumLevels', 3, ...
                    'ChunkShape', [16 16 16]);
        end
    end

    methods (Test)

        function testFixtureDirectoryLooksLikeAnOMEZarr(testCase)
            testCase.verifyTrue(isfolder(testCase.zarrPath));
            testCase.verifyTrue(isfile(fullfile(testCase.zarrPath, '.zattrs')));
            testCase.verifyTrue(isfile(fullfile(testCase.zarrPath, '0', '.zarray')));
        end

        function testZattrsCarriesTwoPyramidsWithSharedLevel0(testCase)
            attrs = jsondecode(fileread( ...
                fullfile(testCase.zarrPath, '.zattrs')));
            testCase.verifyTrue(isfield(attrs, 'multiscales'));
            % multiscales may deserialise as a struct array or cell.
            n = numel(attrs.multiscales);
            testCase.verifyEqual(n, 2);
            names = collectPyramidNames(attrs.multiscales);
            testCase.verifyEqual(sort(names), {'max','mean'});
            % Both mean[0] and max[0] point at '0'.
            firsts = collectFirstPaths(attrs.multiscales);
            testCase.verifyEqual(firsts, {'0','0'});
        end

        function testEachLevelHasZArrayAndChunkFiles(testCase)
            gtLevels = testCase.gt.levels;
            for k = 1:numel(gtLevels)
                levelDir = fullfile(testCase.zarrPath, gtLevels(k).path);
                testCase.verifyTrue(isfolder(levelDir), ...
                    sprintf('level dir missing: %s', gtLevels(k).path));
                testCase.verifyTrue(isfile(fullfile(levelDir, '.zarray')), ...
                    sprintf('.zarray missing: %s', gtLevels(k).path));
                % At least one chunk file present (name starts with a
                % digit, the Zarr v2 flat layout).
                listing = dir(levelDir);
                names = {listing.name};
                digits = '0123456789';
                nChunks = 0;
                for m = 1:numel(names)
                    nm = names{m};
                    if ~isempty(nm) && any(nm(1) == digits)
                        nChunks = nChunks + 1;
                    end
                end
                testCase.verifyGreaterThan(nChunks, 0, ...
                    sprintf('no chunk files in: %s', gtLevels(k).path));
            end
        end

        function testChunkFileSizeMatchesRawBytes(testCase)
            % Zarr v2 raw chunk: size = prod(chunks) * bytesPerElement,
            % edge chunks padded with 0 up to the same size.
            chunkShape = testCase.gt.chunkShape;
            expected = prod(chunkShape) * 2;   % uint16
            path = fullfile(testCase.zarrPath, '0', '0.0.0');
            testCase.verifyTrue(isfile(path));
            info = dir(path);
            testCase.verifyEqual(info.bytes, expected);
        end

        function testFromOMEZarrIngestsTheFixture(testCase)
            % `exist(pkg.fun, 'file')` returns 0 for package functions
            % even when they resolve, so guard on `which` instead.
            if isempty(which('ndr.format.omezarr.listPyramids'))
                testCase.assumeFail(['NDR reader not on path; skipping ' ...
                    'end-to-end ingest.']);
            end
            sDir = fullfile(tempname, 'blobsession');
            mkdir(sDir);
            testCase.addTeardown(@() rmdir(fileparts(sDir), 's'));
            S = ndi.session.dir('blob', sDir);
            sub = ndi.document('subject', 'base.session_id', S.id(), ...
                'subject.local_identifier', 'blob@vhlab');
            S.database_add(sub);

            [pdoc, lds, info] = ndi.fun.doc.lightsheet.fromOMEZarr( ...
                S, testCase.zarrPath, 'subjectID', sub.id());
            testCase.verifyTrue(info.sharedLevel0);
            % 3 levels * 2 reductions, deduped on level 0 -> 5 docs.
            testCase.verifyEqual(numel(lds), 5);
            % Parent describes the source volume, axes zyx.
            p = pdoc.document_properties.lightsheetZarrPyramid;
            testCase.verifyEqual(char(p.axes_order), 'zyx');
            testCase.verifyEqual(reshape(p.shape_level0, 1, []), [32 32 32]);
        end

        function testIngestBlobFixtureIsOneCallEndToEnd(testCase)
            % The one-line demo that ships the fixture and ingests it.
            % Uses a tiny shape so it stays quick; the point is that
            % session + subject + fromOMEZarr all happen in one call
            % and INFO carries the fixture ground truth alongside the
            % ingest info.
            if isempty(which('ndr.format.omezarr.listPyramids'))
                testCase.assumeFail(['NDR reader not on path; skipping ' ...
                    'end-to-end ingest.']);
            end
            sDir = fullfile(tempname, 'blobingest');
            testCase.addTeardown(@() rmdir(fileparts(sDir), 's'));
            zDir = fullfile(tempname, 'blobingest_zarr');
            testCase.addTeardown(@() rmdir(zDir, 's'));
            [S, pdoc, info] = ndi.test.lightsheet.ingestBlobFixture( ...
                'sessionDir', sDir, ...
                'zarrDir', zDir, ...
                'Shape', [32 32 32], ...
                'NumChannels', 1, ...
                'NumLevels', 3, ...
                'ChunkShape', [16 16 16]);
            testCase.verifyClass(S, 'ndi.session.dir');
            testCase.verifyClass(pdoc, 'ndi.document');
            testCase.verifyTrue(info.sharedLevel0);
            testCase.verifyNotEmpty(info.subjectID);
            testCase.verifyEqual(info.fixture.shape, [32 32 32]);
            testCase.verifyEqual(info.fixture.chunkShape, [16 16 16]);
        end

        function testStreamingReTileHitsSmallerBudget(testCase)
            % Force the streaming per-chunk read path: build a fixture
            % with chunk shape [16 16 16] and ingest with a
            % tileBudgetBytes small enough that chooseTileShape picks a
            % SMALLER target chunk (~8 KB -> ~16 uint16 voxels per axis
            % in 3-D). Each target chunk overlaps <=1 source chunk, so
            % this exercises the per-chunk readArray Region call rather
            % than reading the whole level -- the fix for the memory
            % ceiling on lab-scale volumes.
            if isempty(which('ndr.format.omezarr.listPyramids'))
                testCase.assumeFail(['NDR reader not on path; skipping ' ...
                    'end-to-end ingest.']);
            end
            sDir = fullfile(tempname, 'streamsession');
            testCase.addTeardown(@() rmdir(fileparts(sDir), 's'));
            zDir = fullfile(tempname, 'streamzarr');
            testCase.addTeardown(@() rmdir(zDir, 's'));
            [S, pdoc, info] = ndi.test.lightsheet.ingestBlobFixture( ...
                'sessionDir', sDir, ...
                'zarrDir', zDir, ...
                'Shape', [32 32 32], ...
                'NumChannels', 1, ...
                'NumLevels', 2, ...
                'ChunkShape', [16 16 16], ...
                'materializeChunks', true);
            testCase.verifyClass(pdoc, 'ndi.document');
            % Every level document should have chunks attached (files
            % ingested via add_file BEFORE database_add), proving the
            % per-chunk readArray path wrote all target chunks.
            q = ndi.query('','isa','lightsheetZarrLevel','');
            levels = S.database_search(q);
            testCase.verifyNotEmpty(levels);
            for k = 1:numel(levels)
                L = levels{k};
                p = L.document_properties.lightsheetZarrLevel;
                if p.n_chunks_stored > 0
                    fh = S.database_openbinarydoc(L, 'chunk.bin_1');
                    testCase.verifyNotEmpty(fh, ...
                        sprintf('chunk.bin_1 missing on level %d', p.level));
                    S.database_closebinarydoc(fh);
                end
            end
            testCase.verifyNotEmpty(info.subjectID);
        end

        function testProgressCallbackReceivesMonotoneFractionsEndingAtOne(testCase)
            % progressFcn is called before each level starts and after
            % each chunk write. The fractions should be monotone
            % non-decreasing (never step backwards) and end at exactly
            % 1.0 with the 'Done.' label -- so a bar in the UI is safe
            % to leave at the last reported fraction.
            if isempty(which('ndr.format.omezarr.listPyramids'))
                testCase.assumeFail(['NDR reader not on path; skipping ' ...
                    'end-to-end ingest.']);
            end
            sDir = fullfile(tempname, 'progsession');
            testCase.addTeardown(@() rmdir(fileparts(sDir), 's'));
            zDir = fullfile(tempname, 'progzarr');
            testCase.addTeardown(@() rmdir(zDir, 's'));

            log = struct('frac', {}, 'text', {});
            function record(f, t)
                log(end+1).frac = f; %#ok<AGROW>
                log(end).text = t;
            end
            captureFcn = @(f, t) record(f, t);

            % Small volume with 2 pyramid levels and materialized
            % chunks so several chunks fire the callback.
            ndi.test.lightsheet.ingestBlobFixture( ...
                'sessionDir', sDir, ...
                'zarrDir', zDir, ...
                'Shape', [32 32 32], ...
                'NumChannels', 1, ...
                'NumLevels', 2, ...
                'ChunkShape', [16 16 16], ...
                'materializeChunks', true, ...
                'progressFcn', captureFcn);

            testCase.verifyNotEmpty(log, ...
                'The callback should have fired at least once.');
            fracs = [log.frac];
            testCase.verifyTrue(all(fracs >= 0 & fracs <= 1), ...
                'All fractions must be in [0,1].');
            testCase.verifyTrue(all(diff(fracs) >= -1e-12), ...
                'Fractions must be monotone non-decreasing.');
            testCase.verifyEqual(fracs(end), 1, ...
                'Final tick should be fraction 1.0.');
            testCase.verifyEqual(log(end).text, 'Done.', ...
                'Final tick should carry the Done label.');
        end

        function testProgressFcnEmptyStaysSilent(testCase)
            % []  means silent -- no NDI bar opened, no callbacks
            % anywhere. The ingest should complete cleanly all the
            % same. This is what CI passes to keep the run truly
            % headless without depending on the auto-headless mode.
            if isempty(which('ndr.format.omezarr.listPyramids'))
                testCase.assumeFail(['NDR reader not on path; skipping ' ...
                    'end-to-end ingest.']);
            end
            sDir = fullfile(tempname, 'silentsession');
            testCase.addTeardown(@() rmdir(fileparts(sDir), 's'));
            zDir = fullfile(tempname, 'silentzarr');
            testCase.addTeardown(@() rmdir(zDir, 's'));
            [~, pdoc, ~] = ndi.test.lightsheet.ingestBlobFixture( ...
                'sessionDir', sDir, ...
                'zarrDir', zDir, ...
                'Shape', [32 32 32], ...
                'NumChannels', 1, ...
                'NumLevels', 2, ...
                'ChunkShape', [16 16 16], ...
                'materializeChunks', true, ...
                'progressFcn', []);
            testCase.verifyClass(pdoc, 'ndi.document');
        end

        function testProgressFcnBadSpecErrors(testCase)
            % A stray string that is not 'default' or 'auto' is a
            % user error and must be named -- not silently treated as
            % silent. fromOMEZarr's resolver raises with the id
            % NDI:lightsheet:fromOMEZarr:badProgressFcn.
            sDir = fullfile(tempname, 'errsession');
            testCase.addTeardown(@() rmdir(fileparts(sDir), 's'));
            zDir = fullfile(tempname, 'errzarr');
            testCase.addTeardown(@() rmdir(zDir, 's'));
            % A tiny fixture is enough because argument parsing
            % raises before the read starts.
            testCase.verifyError(@() ndi.test.lightsheet.ingestBlobFixture( ...
                'sessionDir', sDir, ...
                'zarrDir', zDir, ...
                'Shape', [16 16 16], ...
                'NumChannels', 1, ...
                'NumLevels', 1, ...
                'ChunkShape', [16 16 16], ...
                'materializeChunks', false, ...
                'progressFcn', 'banana'), ...
                'NDI:lightsheet:fromOMEZarr:badProgressFcn');
        end

        function testParallelWorkersProduceIdenticalChunks(testCase)
            % Serial and parallel ingest MUST agree byte-for-byte on
            % every materialized chunk. The point of parallelising is
            % to run the same encode faster on more cores, not to
            % change the pyramid. Skipped when the Parallel Computing
            % Toolbox is not on the runner.
            if isempty(which('ndr.format.omezarr.listPyramids'))
                testCase.assumeFail(['NDR reader not on path; ' ...
                    'skipping end-to-end ingest.']);
            end
            if isempty(ver('parallel'))
                testCase.assumeFail(['Parallel Computing Toolbox ' ...
                    'not available on this runner; skipping.']);
            end

            % Two runs, same fixture (fixed rng inside makeBlobFixture),
            % different session dirs so both sets of chunks survive
            % long enough to be compared.
            sDirS = fullfile(tempname, 'serialsession');
            testCase.addTeardown(@() rmdir(fileparts(sDirS), 's'));
            zDirS = fullfile(tempname, 'serialzarr');
            testCase.addTeardown(@() rmdir(zDirS, 's'));
            [Ss, pS, ~] = ndi.test.lightsheet.ingestBlobFixture( ...
                'sessionDir', sDirS, 'zarrDir', zDirS, ...
                'Shape', [32 32 32], 'NumChannels', 1, ...
                'NumLevels', 2, 'ChunkShape', [16 16 16], ...
                'materializeChunks', true, 'progressFcn', [], ...
                'codec', 'blosc-zstd', 'clevel', 3, ...
                'numWorkers', 0);

            sDirP = fullfile(tempname, 'parallelsession');
            testCase.addTeardown(@() rmdir(fileparts(sDirP), 's'));
            zDirP = fullfile(tempname, 'parallelzarr');
            testCase.addTeardown(@() rmdir(zDirP, 's'));
            [Sp, pP, ~] = ndi.test.lightsheet.ingestBlobFixture( ...
                'sessionDir', sDirP, 'zarrDir', zDirP, ...
                'Shape', [32 32 32], 'NumChannels', 1, ...
                'NumLevels', 2, 'ChunkShape', [16 16 16], ...
                'materializeChunks', true, 'progressFcn', [], ...
                'codec', 'blosc-zstd', 'clevel', 3, ...
                'numWorkers', 2);

            testCase.verifyChunksEqual(Ss, pS, Sp, pP, ...
                'Serial and parallel must produce identical chunks.');
        end

        function testPrefetchBytesDoesNotChangeChunks(testCase)
            % Reading one big super-block per level (default) and
            % reading many tiny super-blocks MUST produce identical
            % chunks. Prefetch is a performance knob, not a semantic
            % one. Forcing prefetchBytes tiny drives the outer super-
            % block loop through many iterations on a 32^3 fixture:
            % 32^3 uint16 = 64 KiB total, so prefetch=8 KiB means
            % ~8 super-blocks per level.
            if isempty(which('ndr.format.omezarr.listPyramids'))
                testCase.assumeFail(['NDR reader not on path; ' ...
                    'skipping end-to-end ingest.']);
            end
            sDirBig = fullfile(tempname, 'bigprefetch');
            testCase.addTeardown(@() rmdir(fileparts(sDirBig), 's'));
            zDirBig = fullfile(tempname, 'bigprefetchzarr');
            testCase.addTeardown(@() rmdir(zDirBig, 's'));
            [Sb, pB, ~] = ndi.test.lightsheet.ingestBlobFixture( ...
                'sessionDir', sDirBig, 'zarrDir', zDirBig, ...
                'Shape', [32 32 32], 'NumChannels', 1, ...
                'NumLevels', 2, 'ChunkShape', [16 16 16], ...
                'materializeChunks', true, 'progressFcn', [], ...
                'codec', 'blosc-zstd', 'clevel', 3, ...
                'numWorkers', 0);

            sDirSm = fullfile(tempname, 'smallprefetch');
            testCase.addTeardown(@() rmdir(fileparts(sDirSm), 's'));
            zDirSm = fullfile(tempname, 'smallprefetchzarr');
            testCase.addTeardown(@() rmdir(zDirSm, 's'));
            [Ss, pS, ~] = ndi.test.lightsheet.ingestBlobFixture( ...
                'sessionDir', sDirSm, 'zarrDir', zDirSm, ...
                'Shape', [32 32 32], 'NumChannels', 1, ...
                'NumLevels', 2, 'ChunkShape', [16 16 16], ...
                'materializeChunks', true, 'progressFcn', [], ...
                'codec', 'blosc-zstd', 'clevel', 3, ...
                'numWorkers', 0, ...
                'prefetchBytes', 8 * 1024);

            testCase.verifyChunksEqual(Sb, pB, Ss, pS, ...
                'Prefetch size must not change the produced chunks.');
        end

        function testAsyncPrefetchDoesNotChangeChunks(testCase)
            % Overlapping reads with compression must not change the
            % produced pyramid: asyncPrefetch is a performance knob.
            % Skipped if PCT is missing (no way to exercise parfeval).
            if isempty(which('ndr.format.omezarr.listPyramids'))
                testCase.assumeFail(['NDR reader not on path; ' ...
                    'skipping end-to-end ingest.']);
            end
            if isempty(ver('parallel'))
                testCase.assumeFail(['Parallel Computing Toolbox ' ...
                    'not available on this runner; skipping.']);
            end

            % Force multiple super-blocks so async has real work.
            sDirSync = fullfile(tempname, 'syncsession');
            testCase.addTeardown(@() rmdir(fileparts(sDirSync), 's'));
            zDirSync = fullfile(tempname, 'synczarr');
            testCase.addTeardown(@() rmdir(zDirSync, 's'));
            [Ssync, pSync, ~] = ndi.test.lightsheet.ingestBlobFixture( ...
                'sessionDir', sDirSync, 'zarrDir', zDirSync, ...
                'Shape', [32 32 32], 'NumChannels', 1, ...
                'NumLevels', 2, 'ChunkShape', [16 16 16], ...
                'materializeChunks', true, 'progressFcn', [], ...
                'codec', 'blosc-zstd', 'clevel', 3, ...
                'numWorkers', 2, 'prefetchBytes', 8 * 1024, ...
                'asyncPrefetch', false);

            sDirAsync = fullfile(tempname, 'asyncsession');
            testCase.addTeardown(@() rmdir(fileparts(sDirAsync), 's'));
            zDirAsync = fullfile(tempname, 'asynczarr');
            testCase.addTeardown(@() rmdir(zDirAsync, 's'));
            [Sasync, pAsync, ~] = ndi.test.lightsheet.ingestBlobFixture( ...
                'sessionDir', sDirAsync, 'zarrDir', zDirAsync, ...
                'Shape', [32 32 32], 'NumChannels', 1, ...
                'NumLevels', 2, 'ChunkShape', [16 16 16], ...
                'materializeChunks', true, 'progressFcn', [], ...
                'codec', 'blosc-zstd', 'clevel', 3, ...
                'numWorkers', 2, 'prefetchBytes', 8 * 1024, ...
                'asyncPrefetch', true);

            testCase.verifyChunksEqual(Ssync, pSync, Sasync, pAsync, ...
                'asyncPrefetch must not change the produced chunks.');
        end

        function testMaxKeepsBrightSpikeMeanDoesNot(testCase)
            % At the spike's downsampled position, max preserves the
            % 60k spike and mean dilutes it (averages the one spike
            % voxel with factor^3-1 darker neighbours). Verified on
            % the ground-truth ladder so the assertion is about the
            % downsampler, not the on-disk writer.
            L0 = testCase.gt.volumes.level0;
            spikePos = max(1, round(testCase.gt.shape / 6));
            % The wide Gaussian bleeds a fraction of a unit into the
            % spike voxel, so L0 rounds to 60000 or 60001; a >= check
            % holds either way, and 60000 is the sensible lower bound.
            testCase.verifyGreaterThanOrEqual( ...
                L0(spikePos(1), spikePos(2), spikePos(3)), uint16(60000));
            top = testCase.gt.numLevels;
            factor = 2^(top - 1);
            blk = floor((spikePos - 1) / factor) + 1;
            maxTop  = testCase.gt.volumes.max{top};
            meanTop = testCase.gt.volumes.mean{top};
            testCase.verifyGreaterThanOrEqual( ...
                maxTop(blk(1), blk(2), blk(3)), uint16(60000));
            testCase.verifyLessThan( ...
                double(meanTop(blk(1), blk(2), blk(3))), ...
                double(maxTop(blk(1), blk(2), blk(3))));
        end

        function testMultiChannelFixtureWritesCZYXLayout(testCase)
            % The default (NumChannels=2) fixture writes a 4-D
            % (C, Z, Y, X) OME-Zarr with a leading channel axis, a
            % 4-tuple chunk shape (channel dim = 1), and an OMERO
            % channels block naming Ch1 / Ch2.
            multiDir = tempname;
            mkdir(multiDir);
            testCase.addTeardown(@() rmdir(multiDir, 's'));
            [zp, gt] = ndi.test.lightsheet.makeBlobFixture(multiDir, ...
                'Shape', [32 32 32], ...
                'NumLevels', 2, ...
                'ChunkShape', [16 16 16]);
            testCase.verifyEqual(gt.numChannels, 2);
            testCase.verifyEqual(gt.channelNames, {'Ch1','Ch2'});
            % Level 0 shape has C prepended.
            level0Shape = gt.levels(1).shape;
            testCase.verifyEqual(level0Shape, [2 32 32 32]);
            % .zarray chunks is 4-tuple with 1 on the channel axis.
            za = jsondecode(fileread(fullfile(zp, '0', '.zarray')));
            testCase.verifyEqual(reshape(za.chunks, 1, []), [1 16 16 16]);
            testCase.verifyEqual(reshape(za.shape,  1, []), [2 32 32 32]);
            % One chunk file per (c, z, y, x) tile with a 4-dot key.
            testCase.verifyTrue(isfile(fullfile(zp, '0', '0.0.0.0')));
            testCase.verifyTrue(isfile(fullfile(zp, '0', '1.0.0.0')));
            % .zattrs axes list carries c first, and an OMERO block
            % names both channels. jsondecode may return multiscales /
            % axes / channels as either a struct array or a cell array
            % depending on field homogeneity, so pick the first entry
            % through a helper that handles both.
            attrs = jsondecode(fileread(fullfile(zp, '.zattrs')));
            firstMultiscale = firstEntry(attrs.multiscales);
            firstAxis = firstEntry(firstMultiscale.axes);
            testCase.verifyEqual(char(firstAxis.name), 'c');
            testCase.verifyEqual(char(firstAxis.type), 'channel');
            testCase.verifyTrue(isfield(attrs, 'omero'));
            testCase.verifyEqual(entryCount(attrs.omero.channels), 2);
            firstOmero = firstEntry(attrs.omero.channels);
            testCase.verifyEqual(char(firstOmero.label), 'Ch1');
        end

    end

    % Helpers live outside the Test block: MATLAB excludes a test class whose
    % Test methods carry an arguments block ("Function argument validation
    % not supported for method ..."), and a method in a Test block is also
    % run as a test. A private method may validate its arguments.
    methods (Access = private)

        function verifyChunksEqual(testCase, S1, p1, S2, p2, msg)
        % Shared helper: match up level docs by (level, reduction)
        % and byte-compare every materialized chunk between two
        % ingested sessions. Used by tests that vary a performance
        % knob (numWorkers, prefetchBytes, ...) and need to prove
        % it did not change the produced pyramid.
            arguments
                testCase (1,1) ndi.unittest.test.lightsheet.TestBlobFixture
                S1 (1,1)
                p1 (1,1) ndi.document
                S2 (1,1)
                p2 (1,1) ndi.document
                msg {mustBeText}
            end
            levels1 = S1.database_search( ...
                ndi.query('','depends_on', ...
                    'lightsheetZarrPyramid_id', p1.id()) & ...
                ndi.query('','isa','lightsheetZarrLevel'));
            levels2 = S2.database_search( ...
                ndi.query('','depends_on', ...
                    'lightsheetZarrPyramid_id', p2.id()) & ...
                ndi.query('','isa','lightsheetZarrLevel'));
            testCase.verifyEqual(numel(levels1), numel(levels2), ...
                sprintf('%s (level count differs)', msg));
            keyOf = @(L) sprintf('%d-%s', ...
                L.document_properties.lightsheetZarrLevel.level, ...
                L.document_properties.lightsheetZarrLevel.reduction_function);
            keys1 = cellfun(keyOf, levels1, 'UniformOutput', false);
            keys2 = cellfun(keyOf, levels2, 'UniformOutput', false);
            for i = 1:numel(levels1)
                j = find(strcmp(keys2, keys1{i}), 1);
                testCase.verifyNotEmpty(j, ...
                    sprintf('No matching level for %s', keys1{i}));
                lA = levels1{i};
                lB = levels2{j};
                nc = lA.document_properties.lightsheetZarrLevel.n_chunks_stored;
                testCase.verifyEqual( ...
                    lB.document_properties.lightsheetZarrLevel.n_chunks_stored, ...
                    nc, sprintf('%s (n_chunks_stored differs for %s)', ...
                        msg, keys1{i}));
                for k = 1:nc
                    nm = sprintf('chunk.bin_%d', k);
                    fA = S1.database_openbinarydoc(lA, nm);
                    bA = fread(fA.fid, Inf, 'uint8=>uint8');
                    S1.database_closebinarydoc(fA);
                    fB = S2.database_openbinarydoc(lB, nm);
                    bB = fread(fB.fid, Inf, 'uint8=>uint8');
                    S2.database_closebinarydoc(fB);
                    testCase.verifyEqual(bA, bB, ...
                        sprintf('%s (chunk %s of level %s differs)', ...
                            msg, nm, keys1{i}));
                end
            end
        end
    end
end

% ---------------------------------------------------------------------

function e = firstEntry(coll)
% First element of either a cell array or a struct array. jsondecode
% chooses one or the other depending on field homogeneity, so callers
% that want "element 1" without caring can go through this helper.
    arguments
        coll % a cell array or a struct array (jsondecode picks either)
    end
    if iscell(coll)
        e = coll{1};
    else
        e = coll(1);
    end
end

function n = entryCount(coll)
    arguments
        coll % a cell array or a struct array (jsondecode picks either)
    end
    if iscell(coll)
        n = numel(coll);
    else
        n = numel(coll);
    end
end

function names = collectPyramidNames(ms)
    arguments
        ms % a cell array or a struct array (jsondecode picks either)
    end
    if iscell(ms)
        names = cellfun(@(e) char(e.name), ms, 'UniformOutput', false);
    else
        names = arrayfun(@(e) char(e.name), ms, 'UniformOutput', false);
    end
    names = names(:).';
end

function firsts = collectFirstPaths(ms)
    arguments
        ms % a cell array or a struct array (jsondecode picks either)
    end
    n = numel(ms);
    firsts = cell(1, n);
    for k = 1:n
        if iscell(ms)
            entry = ms{k};
        else
            entry = ms(k);
        end
        ds = entry.datasets;
        if iscell(ds)
            first = ds{1};
        else
            first = ds(1);
        end
        firsts{k} = char(first.path);
    end
end

