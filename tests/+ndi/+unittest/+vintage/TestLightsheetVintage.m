classdef TestLightsheetVintage < matlab.unittest.TestCase
%TESTLIGHTSHEETVINTAGE The lightsheet readers' vintage layer, without a database.
%
%   NDI's lightsheet readers (ndi.fun.doc.lightsheet.levelTable / chooseLevel,
%   makePyramid's chunk reads, ndi.gui.app.LightsheetManager) read a
%   pyramid and its levels by v1 names. A MIGRATED pyramid is an intensity
%   `observation` and its levels `sampled_body` documents, with every value
%   moved: shape/voxel size into `dimensions` and `covariates`, the reduction into a condition, the
%   dtype onto the pyramid, the chunk series renamed and renumbered from 0.
%   ndi.vintage.lightsheetLevel / lightsheetLevels / lightsheetPyramid read
%   both back by v1 name; these tests hold that, one fact at a time, on
%   documents built by hand (ndi.unittest.vintage.LightsheetFixtures).
%
%   The other half is the series numbering every file walker shares
%   (ndi.vintage.seriesMemberBase), tested through
%   ndi.database.fun.extract_docs_files against a fake session.
%
%   See also: ndi.unittest.vintage.TestLightsheetMigratedSession,
%             ndi.unittest.vintage.TestLightsheetMigrated.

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

        % ===================== v1 is read exactly as before ============

        function testAV1LevelIsItsOwnBlockUntouched(testCase)
            F = ndi.unittest.vintage.LightsheetFixtures;
            s = F.v1Level('lvl_1', 'pyr_ls_1', 1, 'mean', {});
            d = ndi.document(s);
            [p, vintage] = ndi.vintage.lightsheetLevel(d);
            testCase.verifyEqual(vintage, 'v1');
            testCase.verifyEqual(p, d.document_properties.lightsheetZarrLevel, ...
                'a v1 level must be read as its own block, nothing recomputed');
            [recs, v] = ndi.vintage.lightsheetLevels({d}, []);
            testCase.verifyEqual(v, {'v1'});
            testCase.verifyEqual(recs{1}.level, 1, 'a v1 level keeps its own index');
        end

        function testAV1ChunkIsChunkBinFromOne(testCase)
            F = ndi.unittest.vintage.LightsheetFixtures;
            d = ndi.document(F.v1Level('lvl_0', 'pyr_ls_1', 0, 'none', {}));
            testCase.verifyEqual(ndi.vintage.seriesMemberBase(d), 1);
            testCase.verifyEqual(ndi.vintage.lightsheetChunkName(d, 1), 'chunk.bin_1');
            testCase.verifyEqual(ndi.vintage.lightsheetChunkName(d, 7), 'chunk.bin_7');
        end

        % ===================== a migrated level ========================

        function testAMigratedLevelZeroReadsBackByV1Name(testCase)
            F = ndi.unittest.vintage.LightsheetFixtures;
            pyr = ndi.document(F.pyramid('pyr_ls_1', 'sw_1'));
            d = ndi.document(F.level('lvl_0', 'pyr_ls_1', 1, '', {}));
            [p, vintage] = ndi.vintage.lightsheetLevel(d, pyr);
            testCase.verifyEqual(vintage, 'V_eta');
            testCase.verifyEqual(p.axes_order, 'tczyx');
            testCase.verifyEqual(p.shape, [1 2 400 2048 2048]);
            testCase.verifyEqual(p.chunks, [1 1 64 256 256]);
            testCase.verifyEqual(p.chunk_grid, [1 2 7 8 8]);
            testCase.verifyEqual(p.voxel_size, [1 1 2 0.5 0.5], 'AbsTol', 1e-12, ...
                'voxel size in the SOURCE unit (micrometre), as v1, not the canonical meter');
            testCase.verifyEqual(p.translation, [0 0 10 0 0], 'AbsTol', 1e-12);
            testCase.verifyEqual(p.voxel_size_units, 'micrometer');
            testCase.verifyEqual(p.dtype, '<u2', 'the pyramid''s source_data_type');
            testCase.verifyEqual(p.reduction_function, 'none');
            testCase.verifyFalse(p.redundant);
            testCase.verifyEqual(p.codec, 'raw');
            testCase.verifyEqual(p.chunk_order, 'C');
            testCase.verifyEqual(p.byte_order, 'little');
            testCase.verifyEqual(p.fill_value, 0);
            testCase.verifyEqual(p.chunk_index_origin, 0);
        end

        function testAReducedLevelReadsItsReductionFromItsCondition(testCase)
            F = ndi.unittest.vintage.LightsheetFixtures;
            dMax = ndi.document(F.level('lvl_max1', 'pyr_ls_1', 2, 'max', {}));
            dMean = ndi.document(F.level('lvl_mean1', 'pyr_ls_1', 2, 'mean', {}));
            dMin = ndi.document(F.level('lvl_min1', 'pyr_ls_1', 2, 'minimum', {}));
            pMax = ndi.vintage.lightsheetLevel(dMax);
            testCase.verifyEqual(pMax.reduction_function, 'max', 'NCIT:C25564');
            testCase.verifyTrue(pMax.redundant);
            testCase.verifyEqual(pMax.codec, 'blosc');
            testCase.verifyEqual(pMax.shape, [1 2 200 1024 1024]);
            testCase.verifyEqual(pMax.voxel_size, [1 1 4 1 1], 'AbsTol', 1e-12);
            pMean = ndi.vintage.lightsheetLevel(dMean);
            testCase.verifyEqual(pMean.reduction_function, 'mean', 'NCIT:C53319');
            pMin = ndi.vintage.lightsheetLevel(dMin);
            testCase.verifyEqual(pMin.reduction_function, 'min', ...
                'a name-only statistic is read by its name');
            testCase.verifyEqual(pMax.dtype, '', 'no pyramid given, no dtype');
        end

        function testTheStatisticConditionIsReadByItsNode(testCase)
            % the level condition's variable is STATO:0000039 "statistic"
            % (Decided by Jess Haley, 2026-12-02; VH-Lab/DID-matlab#568); a
            % level migrated before names it 'summary statistic' (the
            % fixture's shape, read in the test above)
            F = ndi.unittest.vintage.LightsheetFixtures;
            s = F.level('lvl_max2', 'pyr_ls_1', 2, 'max', {});
            c = ndi.v2.blockOf(s, 'data_body', 'conditions'); c.variable = struct('node', 'STATO:0000039', 'name', 'statistic');
            s = ndi.v2.setBlockField(s, 'data_body', 'conditions', c);   % either layout
            testCase.verifyEqual(ndi.vintage.lightsheetLevel(ndi.document(s)).reduction_function, ...
                'max', 'by node and name');
            c = ndi.v2.blockOf(s, 'data_body', 'conditions'); c.variable = struct('node', 'STATO:0000039', 'name', '');
            s = ndi.v2.setBlockField(s, 'data_body', 'conditions', c);   % either layout
            testCase.verifyEqual(ndi.vintage.lightsheetLevel(ndi.document(s)).reduction_function, ...
                'max', 'by node alone');
            c = ndi.v2.blockOf(s, 'data_body', 'conditions'); c.variable = struct('node', 'NCIT:C25393', 'name', 'Description');
            s = ndi.v2.setBlockField(s, 'data_body', 'conditions', c);   % either layout
            testCase.verifyEqual(ndi.vintage.lightsheetLevel(ndi.document(s)).reduction_function, ...
                'none', 'another variable is not the statistic');
        end

        function testAReducedLevelReadsEitherMaximumTerm(testCase)
            % [one term for maximum] (Decided by Jess Haley, 2026-12-27;
            % the read-both step of VH-Lab/NDI-matlab#1502): maximum moves
            % from NCIT:C25564 'Maximum' to STATO:0000151 'maximum observed
            % value'. A level labelled with either term reads the same
            % (this fixture carries NCIT:C25564, as levels migrated before
            % the writers switched do).
            F = ndi.unittest.vintage.LightsheetFixtures;
            s = F.level('lvl_max3', 'pyr_ls_1', 2, 'max', {});
            c = ndi.v2.blockOf(s, 'data_body', 'conditions');
            c.variable = struct('node', 'STATO:0000039', 'name', 'statistic');
            s = ndi.v2.setBlockField(s, 'data_body', 'conditions', c);   % either layout
            testCase.verifyEqual(c.term.node, 'NCIT:C25564', 'the fixture is NCIT, as migrated before the writer switch');
            ref = ndi.vintage.lightsheetLevel(ndi.document(s));
            testCase.verifyEqual(ref.reduction_function, 'max');
            terms = {'STATO:0000151', 'maximum observed value', 'by node and name'; ...
                'STATO:0000151', '', 'by node alone'; ...
                'stato:0000151', 'maximum observed value', 'the prefix in another case'; ...
                '', 'maximum observed value', 'by name alone'};
            for k = 1:size(terms, 1)
                c.term = struct('node', terms{k, 1}, 'name', terms{k, 2});
                s2 = ndi.v2.setBlockField(s, 'data_body', 'conditions', c);
                p = ndi.vintage.lightsheetLevel(ndi.document(s2));
                testCase.verifyEqual(p, ref, ['STATO:0000151 reads as NCIT:C25564 does, ' terms{k, 3}]);
            end
        end

        function testAReducedLevelWhoseMinimumIsSTATO0000150Reads(testCase)
            % [one term for maximum]: minimum is STATO:0000150 'minimum
            % observed value', read as v1's 'min'
            F = ndi.unittest.vintage.LightsheetFixtures;
            s = F.level('lvl_min3', 'pyr_ls_1', 2, 'minimum', {});
            ref = ndi.vintage.lightsheetLevel(ndi.document(s));
            testCase.verifyEqual(ref.reduction_function, 'min', 'the name-only minimum');
            c = ndi.v2.blockOf(s, 'data_body', 'conditions');
            c.variable = struct('node', 'STATO:0000039', 'name', 'statistic');
            terms = {'STATO:0000150', 'minimum observed value', 'by node and name'; ...
                'STATO:0000150', '', 'by node alone'; ...
                '', 'minimum observed value', 'by name alone'};
            for k = 1:size(terms, 1)
                c.term = struct('node', terms{k, 1}, 'name', terms{k, 2});
                s2 = ndi.v2.setBlockField(s, 'data_body', 'conditions', c);
                p = ndi.vintage.lightsheetLevel(ndi.document(s2));
                testCase.verifyEqual(p.reduction_function, 'min', terms{k, 3});
                testCase.verifyEqual(p, ref, terms{k, 3});
            end
        end

        function testALevelWithACompressionBlockReadsItsCodecAndParams(testCase)
            % [compression block and empty levels] (1) (Decided by Jess
            % Haley, 2026-10-26, did-schema V_eta_go_forward_class_audit.md;
            % did-schema #137): once did-schema declares `compression` as a
            % {term, parameters} block, a migrated level holds the codec as
            % the term (Blosc) and its codec_params as the parameters. Read
            % back by v1 name: codec 'blosc-zstd', codec_params as v1's JSON.
            F = ndi.unittest.vintage.LightsheetFixtures;
            s = F.level('lvl_max1', 'pyr_ls_1', 2, 'max', {});
            s = ndi.v2.setBlockField(s, 'data_body', 'compression', struct( ...
                'term', struct('node', '', 'name', 'Blosc'), ...
                'parameters', {{ ...
                    struct('variable', struct('node', '', 'name', 'inner compressor'), 'text', 'zstd'), ...
                    struct('variable', struct('node', '', 'name', 'compression level'), 'count', 5), ...
                    struct('variable', struct('node', '', 'name', 'shuffle'), 'count', 1), ...
                    struct('variable', struct('node', '', 'name', 'block size'), 'count', 0)}}));   % either layout
            p = ndi.vintage.lightsheetLevel(ndi.document(s));
            testCase.verifyEqual(p.codec, 'blosc-zstd');
            testCase.verifyEqual(p.codec_params, ...
                '{"cname":"zstd","clevel":5,"shuffle":1,"blocksize":0}', ...
                'makePyramid.m codecParamsJSON, read back');
            % the char shape is read as before, with no codec_params
            pChar = ndi.vintage.lightsheetLevel(ndi.document( ...
                F.level('lvl_max2', 'pyr_ls_1', 2, 'max', {})));
            testCase.verifyEqual(pChar.codec, 'blosc');
            testCase.verifyFalse(isfield(pChar, 'codec_params'));
        end

        function testLevelIndicesAreDerivedFromTheSet(testCase)
            % The migration drops `level`; level 0 is the non-redundant body
            % and each reduction's ladder is ranked finest-first.
            F = ndi.unittest.vintage.LightsheetFixtures;
            pyr = ndi.document(F.pyramid('pyr_ls_1', 'sw_1'));
            docs = {ndi.document(F.level('mean2', 'pyr_ls_1', 4, 'mean', {})), ...
                    ndi.document(F.level('max1', 'pyr_ls_1', 2, 'max', {})), ...
                    ndi.document(F.level('l0', 'pyr_ls_1', 1, '', {})), ...
                    ndi.document(F.level('mean1', 'pyr_ls_1', 2, 'mean', {})), ...
                    ndi.document(F.level('max2', 'pyr_ls_1', 4, 'max', {}))};
            recs = ndi.vintage.lightsheetLevels(docs, pyr);
            levels = cellfun(@(r) r.level, recs);
            testCase.verifyEqual(levels, [2 1 0 1 2]);
            red = cellfun(@(r) r.reduction_function, recs, 'UniformOutput', false);
            testCase.verifyEqual(red, {'mean', 'max', 'none', 'mean', 'max'});
        end

        function testAMigratedChunkIsBodyDataFromZero(testCase)
            F = ndi.unittest.vintage.LightsheetFixtures;
            d = ndi.document(F.level('lvl_0', 'pyr_ls_1', 1, '', {}));
            testCase.verifyEqual(ndi.vintage.seriesMemberBase(d), 0);
            testCase.verifyEqual(ndi.vintage.lightsheetChunkName(d, 1), 'body_data_0', ...
                'chunk.bin_1 of the v1 level is body_data_0 of the migrated one');
            testCase.verifyEqual(ndi.vintage.lightsheetChunkName(d, 7), 'body_data_6');
        end

        function testStoredChunksAreCountedFromTheBodysMembers(testCase)
            F = ndi.unittest.vintage.LightsheetFixtures;
            p1 = F.tempFile(testCase.Dir, 'uid_a', uint8(1:4));
            p2 = F.tempFile(testCase.Dir, 'uid_b', uint8(5:8));
            d = ndi.document(F.level('lvl_0', 'pyr_ls_1', 1, '', {p1, p2}));
            p = ndi.vintage.lightsheetLevel(d);
            testCase.verifyEqual(p.n_chunks_stored, 2);
            s = F.level('lvl_0', 'pyr_ls_1', 1, '', {p1, p2});
            s.files.series_info = struct('name', 'body_data', 'count', 112, ...
                'n_present', 112, 'source_root', '');
            p = ndi.vintage.lightsheetLevel(ndi.document(s));
            testCase.verifyEqual(p.n_chunks_stored, 112, 'the series record''s count wins');
        end

        % ===================== a migrated pyramid ======================

        function testAMigratedPyramidFrameComesFromLevelZeroWithoutASession(testCase)
            F = ndi.unittest.vintage.LightsheetFixtures;
            pyr = ndi.document(F.pyramid('pyr_ls_1', 'sw_1'));
            docs = {ndi.document(F.level('max1', 'pyr_ls_1', 2, 'max', {})), ...
                    ndi.document(F.level('l0', 'pyr_ls_1', 1, '', {}))};
            recs = ndi.vintage.lightsheetLevels(docs, pyr);
            [p, vintage] = ndi.vintage.lightsheetPyramid(pyr, [], recs);
            testCase.verifyEqual(vintage, 'V_eta');
            testCase.verifyEqual(p.axes_order, 'tczyx');
            testCase.verifyEqual(p.shape_level0, [1 2 400 2048 2048]);
            testCase.verifyEqual(p.voxel_size_level0, [1 1 2 0.5 0.5], 'AbsTol', 1e-12);
            testCase.verifyEqual(p.translation_level0, [0 0 10 0 0], 'AbsTol', 1e-12);
            testCase.verifyEqual(p.dtype, '<u2');
            testCase.verifyEqual(p.byte_order, 'little');
            testCase.verifyEqual(p.n_channels, 2);
        end

        function testAnAxisWithNoScaleReadsAsVoxelOneTranslationZero(testCase)
            % Jess 2026-10-15: the migrator writes a space/time axis the
            % source gave no scale as regular, origin 0, spacing 1, no unit
            % (DID-matlab jLightsheetKeys). It reads as v1's 1 and 0, with no
            % unit; an axis with stored positions (`numeric`), or with no
            % covariate at all (a bare dimension), reads the same.
            names = {'time', 'channel', 'z', 'y', 'x'};
            n = [1 2 400 2048 2048];
            dims = cell(1, 5);
            for a = 1:5
                dims{a} = struct('term', struct('name', names{a}), 'n', n(a));
            end
            regular = @(name, along) struct('variable', struct('name', name), ...
                'along', along, 'origin', 0, 'spacing', 1);
            k = {regular('time', 0), ...
                struct('variable', struct('name', 'channel'), 'along', 1, ...
                    'numeric', [0 1], 'source_numeric', [0 1]), ...
                regular('z', 2), regular('y', 3), regular('x', 4)};
            f = ndi.vintage.lightsheetKeys(dims, k);
            testCase.verifyEqual(f.axes_order, 'tczyx');
            testCase.verifyEqual(f.shape, [1 2 400 2048 2048]);
            testCase.verifyEqual(f.voxel_size, [1 1 1 1 1]);
            testCase.verifyEqual(f.translation, [0 0 0 0 0]);
            testCase.verifyEqual(f.units, {'', '', '', '', ''});
            testCase.verifyEqual(f.voxel_size_units, '');
            testCase.verifyEqual(f.channel_names, '');
            old = k;
            for a = [1 3 4 5]
                old{a} = struct('variable', k{a}.variable, 'along', a - 1, ...
                    'numeric', 0:(n(a) - 1), 'source_numeric', 0:(n(a) - 1));
            end
            g = ndi.vintage.lightsheetKeys(dims, old);
            testCase.verifyEqual(g.voxel_size, f.voxel_size);
            testCase.verifyEqual(g.translation, f.translation);
            b = ndi.vintage.lightsheetKeys(dims, {});
            testCase.verifyEqual(b.voxel_size, f.voxel_size, 'bare dimensions');
            testCase.verifyEqual(b.translation, f.translation);
            testCase.verifyEqual(b.axes_order, 'tczyx');
        end

        function testAMigratedPyramidsLabelIsItsNotes(testCase)
            % Jess 2026-10-15: the label stays on the observation's notes.
            % pyramid_type is read from the store body's description
            % ([pyramid type kept as text], 2026-10-25); with no session there
            % is no store body, so it reads ''.
            F = ndi.unittest.vintage.LightsheetFixtures;
            s = F.pyramid('pyr_ls_1', 'sw_1');
            p = ndi.vintage.lightsheetPyramid(ndi.document(s));
            testCase.verifyEqual(p.label, 'brain 7 cleared');
            testCase.verifyEqual(p.pyramid_type, '');
            if ndi.v2.isFlatDocument(s)   % the notes field goes, in either layout
                s = rmfield(s, 'notes');
            else
                s.statement = rmfield(ndi.v2.blockStruct(s, 'statement'), 'notes');
            end
            p = ndi.vintage.lightsheetPyramid(ndi.document(s));
            testCase.verifyEqual(p.label, '', 'no notes, no label');
        end

        function testAMigratedPyramidsLabelIsItsName(testCase)
            % did-schema [statements have a display name] (Jess Haley,
            % 2026-12-16, did-schema#597): the v1 label migrates into the
            % observation's `name`, which the reader reads first; the notes
            % (the shape migrated before, the fixture's) are read only when
            % there is no name.
            F = ndi.unittest.vintage.LightsheetFixtures;
            s = F.pyramid('pyr_ls_1', 'sw_1');
            if ndi.v2.isFlatDocument(s)
                s = rmfield(s, 'notes');
                s.name = 'brain 7 cleared';
            else
                st = rmfield(ndi.v2.blockStruct(s, 'statement'), 'notes');
                st.name = 'brain 7 cleared';
                s.statement = st;
            end
            p = ndi.vintage.lightsheetPyramid(ndi.document(s));
            testCase.verifyEqual(p.label, 'brain 7 cleared', 'the name is the label');
            if ndi.v2.isFlatDocument(s)
                s.notes = 'something else';
            else
                s.statement.notes = 'something else';
            end
            p = ndi.vintage.lightsheetPyramid(ndi.document(s));
            testCase.verifyEqual(p.label, 'brain 7 cleared', 'the name wins over notes');
        end

        function testTheNgffNameAndTypeAreReadFromTheStoresZattrs(testCase)
            % [notes are not storage covers every notes field] (did-schema,
            % Jess Haley, 2026-12-15): pyramid_name and pyramid_type are the
            % store's own .zattrs multiscales[0].name / .type, at the location
            % the store body records; INVERTED: they were parsed out of the
            % store body's notes ([pyramid type kept as text], 2026-10-25)
            F = ndi.unittest.vintage.LightsheetFixtures;
            pyr = ndi.document(F.pyramid('pyr_ls_1', 'sw_1'));
            where = F.zarrStore(testCase.Dir, 'brain7.ome.zarr', 'brain 7', 'gaussian');
            store = ndi.document(F.store('fref_store_1', 'pyr_ls_1', where));
            S = ndi.unittest.vintage.FakeSearchSession(@(q) {store});
            p = ndi.vintage.lightsheetPyramid(pyr, S);
            testCase.verifyEqual(p.pyramid_name, 'brain 7');
            testCase.verifyEqual(p.pyramid_type, 'gaussian', 'verbatim source text');
            testCase.verifyEqual(p.axes_order, 'tczyx', 'the store body''s axes are still read');
        end

        function testTheStoreBodysNotesAreNotParsed(testCase)
            % [notes are not storage covers every notes field]: notes that
            % still hold the old 'NGFF multiscales name "..."' text are not
            % read; with no readable .zattrs both stay ''
            F = ndi.unittest.vintage.LightsheetFixtures;
            pyr = ndi.document(F.pyramid('pyr_ls_1', 'sw_1'));
            old = ['OME-Zarr store, not held in the database; ' ...
                'NGFF multiscales name "mean"; NGFF multiscales type "mean"; ' ...
                'recorded by location, not ingested'];
            cases = {'', fullfile(testCase.Dir, 'no_such_store.ome.zarr')};
            bad = fullfile(testCase.Dir, 'bad.ome.zarr');
            mkdir(bad);
            fid = fopen(fullfile(bad, '.zattrs'), 'w');
            fwrite(fid, 'not json');
            fclose(fid);
            cases{end+1} = bad;
            noMs = fullfile(testCase.Dir, 'nomultiscales.ome.zarr');
            mkdir(noMs);
            fid = fopen(fullfile(noMs, '.zattrs'), 'w');
            fwrite(fid, '{"omero": {}}');
            fclose(fid);
            cases{end+1} = noMs;
            for k = 1:numel(cases)
                store = ndi.document(F.store('fref_store_1', 'pyr_ls_1', cases{k}, old));
                S = ndi.unittest.vintage.FakeSearchSession(@(q) {store});
                p = ndi.vintage.lightsheetPyramid(pyr, S);
                testCase.verifyEqual(p.pyramid_name, '', sprintf('case %d', k));
                testCase.verifyEqual(p.pyramid_type, '', sprintf('case %d', k));
            end
        end

        function testTheStoreAxesGiveChannelNamesAndUnits(testCase)
            F = ndi.unittest.vintage.LightsheetFixtures;
            [d, c] = F.axesOf(1, false);
            k = ndi.vintage.lightsheetKeys(d, c);
            testCase.verifyEqual(k.axes_order, 'tczyx');
            testCase.verifyEqual(k.channel_names, 'GCaMP6s,tdTomato');
            testCase.verifyEqual(k.units, {'second', '', 'micrometer', 'micrometer', 'micrometer'});
            testCase.verifyEmpty(k.chunks, 'a store body''s dimensions carry no chunk');
            % struct-array lists (what a JSON round trip of uniform entries
            % makes) read the same as cells; the covariates' order does not
            % matter (each is found by `along`)
            [d, c] = F.axesOf(1, true);
            arr = [d{:}];
            names = unique([fieldnames(c{1}); fieldnames(c{2}); fieldnames(c{3})]);
            carr = repmat(cell2struct(cell(numel(names), 1), names, 1), 1, 5);
            for a = 1:5
                fn = fieldnames(c{a});
                for j = 1:numel(fn)
                    carr(6 - a).(fn{j}) = c{a}.(fn{j});
                end
            end
            k2 = ndi.vintage.lightsheetKeys(arr, carr);
            testCase.verifyEqual(k2.shape, [1 2 400 2048 2048]);
            testCase.verifyEqual(k2.chunks, [1 1 64 256 256]);
            testCase.verifyEqual(k2.voxel_size, [1 1 2 0.5 0.5], 'AbsTol', 1e-12);
        end

        % ===================== series member numbering =================

        function testSeriesMemberBaseFollowsTheVintage(testCase)
            testCase.verifyEqual(ndi.vintage.seriesMemberBase( ...
                struct('document_class', struct('class_name', 'x'))), 1, ...
                'no schema_version: v1');
            testCase.verifyEqual(ndi.vintage.seriesMemberBase( ...
                struct('document_class', struct('schema_version', ''))), 1);
            testCase.verifyEqual(ndi.vintage.seriesMemberBase( ...
                struct('document_class', struct('schema_version', 'did_v2'))), 0);
            testCase.verifyEqual(ndi.vintage.seriesMemberBase(42), 1, ...
                'not a document: the v1 default');
        end

        function testExtractDocsFilesTakesAVEtaSeriesFromMemberZero(testCase)
            % A migrated level: manifest `body_data`, two members body_data_0
            % and body_data_1. The walker used to ask for body_data_1 and
            % body_data_2 -- missing member 0 and asking for one past the end.
            F = ndi.unittest.vintage.LightsheetFixtures;
            s = F.level('lvl_0', 'pyr_ls_1', 1, '', {});
            manifest = F.tempFile(testCase.Dir, 'uid_manifest', uint8(0));
            files = containers.Map( ...
                {'body_data', 'body_data_0', 'body_data_1'}, ...
                {manifest, F.tempFile(testCase.Dir, 'uid_m0', uint8(1)), ...
                 F.tempFile(testCase.Dir, 'uid_m1', uint8(2))});
            s.files = struct('file_list', {{'body_data'}}, 'file_series', {{'body_data'}}, ...
                'file_info', struct('name', 'body_data', ...
                    'locations', F.byLocation(manifest)), ...
                'series_info', struct('name', 'body_data', 'count', 2, ...
                    'n_present', 2, 'source_root', ''));
            docs = ndi.database.fun.extract_docs_files( ...
                ndi.unittest.vintage.TestLightsheetVintage.fakeSession(ndi.document(s), files));
            si = docs{1}.document_properties.files.series_info;
            testCase.verifyEqual([si.ingest_locations.index], [0 1], ...
                'members 0 and 1, numbered as their names are');
            testCase.verifyEqual({si.ingest_locations.uid}, {'uid_m0', 'uid_m1'});
        end

        function testExtractDocsFilesStillTakesAV1SeriesFromMemberOne(testCase)
            F = ndi.unittest.vintage.LightsheetFixtures;
            s = F.v1Level('lvl_0', 'pyr_ls_1', 0, 'none', {});
            manifest = F.tempFile(testCase.Dir, 'uid_manifest', uint8(0));
            files = containers.Map( ...
                {'chunk.bin', 'chunk.bin_1', 'chunk.bin_2'}, ...
                {manifest, F.tempFile(testCase.Dir, 'uid_c1', uint8(1)), ...
                 F.tempFile(testCase.Dir, 'uid_c2', uint8(2))});
            s.files = struct('file_list', {{'chunk.bin'}}, 'file_series', {{'chunk.bin'}}, ...
                'file_info', struct('name', 'chunk.bin', ...
                    'locations', F.byLocation(manifest)), ...
                'series_info', struct('name', 'chunk.bin', 'count', 2, ...
                    'n_present', 2, 'source_root', ''));
            docs = ndi.database.fun.extract_docs_files( ...
                ndi.unittest.vintage.TestLightsheetVintage.fakeSession(ndi.document(s), files));
            si = docs{1}.document_properties.files.series_info;
            testCase.verifyEqual([si.ingest_locations.index], [1 2]);
            testCase.verifyEqual({si.ingest_locations.uid}, {'uid_c1', 'uid_c2'});
        end

        % ===================== the routing stays in place ==============

        function testTheReadersRouteThroughTheVintageLayer(testCase)
            % STRUCTURAL, and said so: these lines are what a migrated
            % pyramid needs and nothing else here would notice them being
            % reverted to a direct `.lightsheetZarrLevel` read.
            % TestLightsheetMigratedSession is the behavioural check.
            root = ndi.unittest.vintage.TestLightsheetVintage.repoRoot();
            src = @(p) fileread(fullfile(root, p));
            lt = src(fullfile('src', 'ndi', '+ndi', '+fun', '+doc', '+lightsheet', 'levelTable.m'));
            testCase.verifySubstring(lt, 'ndi.vintage.lightsheetLevelDocs(session, parentDoc)');
            testCase.verifySubstring(lt, 'ndi.vintage.lightsheetLevels(docs, parentDoc)');
            mp = src(fullfile('src', 'ndi', '+ndi', '+fun', '+doc', '+lightsheet', 'makePyramid.m'));
            testCase.verifySubstring(mp, 'ndi.vintage.lightsheetChunkName(from, i)');
            testCase.verifySubstring(mp, 'ndi.vintage.lightsheetLevel(from)');
            for p = {fullfile('src', 'ndi', '+ndi', '+database', '+fun', 'extract_docs_files.m'), ...
                     fullfile('src', 'ndi', '+ndi', '+database', '+internal', 'list_binary_files.m')}
                testCase.verifySubstring(src(p{1}), 'ndi.vintage.seriesMemberBase(', p{1});
            end
        end

    end

    methods (Static)

        function s = fakeSession(doc, files)
            arguments
                doc
                files containers.Map
            end
            s = ndi.unittest.vintage.FakeFileSession({doc}, files);
        end

        function root = repoRoot()
            here = fileparts(mfilename('fullpath'));  % tests/+ndi/+unittest/+vintage
            root = fileparts(fileparts(fileparts(fileparts(here))));
        end

    end
end
