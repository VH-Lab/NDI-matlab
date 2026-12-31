classdef TestWriterRigMatching < matlab.unittest.TestCase
%TESTWRITERRIGMATCHING Rig matching proposes clock_alignment rows for a preview and commits none.
%
%   ndi.v2.writer.rigMatchRows and ndi.v2.writer.rigMatching
%   (VH-Lab/NDI-matlab#1538): the last step of [the order of an import's
%   steps], "matching rigs that record at once (clock alignments)", built
%   from the rigs' "temporally aligned with" relations ([clock alignment
%   setup is statements about the rigs], [rig clock alignment shape],
%   [clock alignment terms]). It proposes rows and never commits on its own
%   ([matched clock alignments are previewed], Jess Haley, 2026-12-31).
%   The rigMatchRows cases are plain code; the runSession case needs
%   did2.build, a v2 schema, mksqlite and the commit log.

    properties
        Dir
    end

    methods (TestMethodSetup)
        function makeFiles(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
            writeText(fullfile(testCase.Dir, 'vhintan_intan2spike2time.txt'), sprintf('0.25 1.0001\n'));
            writeText(fullfile(testCase.Dir, 'shared.smr'), 'x');
        end
    end

    methods (Test)
        function testASyncFilePairIsProposed(testCase)
            [s, r] = ndi.v2.writer.rigMatchRows(testCase.epochs(), syncRelation());
            testCase.verifyEqual([r.relations r.sync_file r.pairs r.matched r.proposed], [1 1 4 2 1], ...
                'the denominators: relations, epoch pairs examined, pairs matched');
            testCase.verifyEqual(s.main.columns, {'@row', 'input_id', 'output_id', 'device_alignment_id', ...
                'polynomial.degree'});
            testCase.verifyEqual(s.main.cells(1, 2:5), {'time_intan_t1', 'time_spike2_t1', 'rel_1', 1}, ...
                'the child epoch''s time onto the parent''s, under the relation');
            c = s.coefficients;
            testCase.verifyEqual(c.cells(:, 3)', {'intercept', 'slope'});
            testCase.verifyEqual([c.cells{:, 4}], [0.25 1.0001], 'the shift, then the scale');
            testCase.verifyEqual([c.cells{:, 5}], [0 1], 'each coefficient names its power');
            % the second matched pair has no synchronization file: no row
            testCase.verifyEqual(r.not_proposed(1).reason, 'no synchronization file');
            testCase.verifyEqual(r.not_proposed(1).child_epoch, 't2');
        end

        function testNoEpochTimeNoRow(testCase)
            e = testCase.epochs();
            e(3).time_id = '';
            [s, r] = ndi.v2.writer.rigMatchRows(e, syncRelation());
            testCase.verifyEmpty(s.main.cells, 'a time is never made up');
            testCase.verifyEqual(r.not_proposed(1).reason, 'no epoch time');
        end

        function testAnUnreadableFileNoRow(testCase)
            [s, r] = ndi.v2.writer.rigMatchRows(testCase.epochs(), syncRelation(), ...
                'ReadMapping', @(f) error('cannot read'));
            testCase.verifyEmpty(s.main.cells);
            testCase.verifyEqual(r.not_proposed(1).reason, 'unreadable synchronization file');
            rel = syncRelation();
            rel.sync_pattern = '';
            [~, r] = ndi.v2.writer.rigMatchRows(testCase.epochs(), rel);
            testCase.verifyEqual(r.not_proposed(1).reason, 'no sync file kind stated');
        end

        function testASharedFilePairIsReportedNotProposed(testCase)
            rel = syncRelation();
            rel.technique = 'EMPTY:0000557';
            rel.min_matches = 1;
            [s, r] = ndi.v2.writer.rigMatchRows(testCase.epochs(), rel);
            testCase.verifyEqual(r.shared_file, 1);
            testCase.verifyEmpty(s.main.cells, 'the relation states the alignment: no clock_alignment');
            testCase.verifyNumElements(r.matched_by_relation, 2);
            % its default is two shared files
            rel.min_matches = [];
            [~, r] = ndi.v2.writer.rigMatchRows(testCase.epochs(), rel);
            testCase.verifyEqual(r.matched, 0);
        end

        function testAnotherTechniqueIsSkipped(testCase)
            rel = syncRelation();
            rel.technique = 'EMPTY:9999999';
            [s, r] = ndi.v2.writer.rigMatchRows(testCase.epochs(), rel);
            testCase.verifyEmpty(s.main.cells);
            testCase.verifyEqual(r.skipped, struct('id', 'rel_1', 'technique', 'EMPTY:9999999'));
            testCase.verifyEqual(r.pairs, 0);
        end

        function testSeveralParentsAreEachProposedAndFlagged(testCase)
            e = testCase.epochs();
            e(4).files = e(3).files;   % spike2 t2 shares intan t1's file too
            e(4).time_id = 'time_spike2_t2';
            [s, r] = ndi.v2.writer.rigMatchRows(e, syncRelation());
            testCase.verifyEqual(size(s.main.cells, 1), 2, 'each pair proposed, for the person to choose');
            testCase.verifyEqual(r.several_parents, {'rel_1|t1'});
        end

        function testRunSessionPreviewsAndCommitsNothing(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), 'did2.build is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log');
            db = did2.database.sqlitedb(fullfile(testCase.Dir, 'rig.sqlite'));
            testCase.addTeardown(@() db.close());
            base = rigSetup();
            r = ndi.v2.writer.runSession(db, base, 'By', 'tester');
            testCase.assertTrue(r.committed);
            ids = {r.steps(1).report.per_row.id};   % session, 2 devices, 2 times, the relation
            sid = ids{1};
            e = struct('device', ids([2 3]), 'epoch', {'t1', 't1'}, 'time_id', ids([4 5]), ...
                'files', {{fullfile(testCase.Dir, 'vhintan_intan2spike2time.txt'), ...
                fullfile(testCase.Dir, 'shared.smr')}, {fullfile(testCase.Dir, 'shared.smr')}});
            rel = struct('id', ids{6}, 'child', ids{2}, 'parent', ids{3}, 'technique', 'EMPTY:0000558', ...
                'min_matches', 1, 'sync_pattern', 'vhintan_intan2spike2time\.txt');
            match = @(where, session) ndi.v2.writer.rigMatching([], 'RigEpochs', e, 'Relations', rel);
            n0 = numel(db.commits());
            r = ndi.v2.writer.runSession(db, base, 'Session', sid, 'RigMatching', match, 'By', 'tester');
            testCase.verifyEqual(r.steps(5).status, 'proposed');
            testCase.verifyFalse(r.rig_matching.committed);
            testCase.verifyEqual(r.rig_matching.proposal.report.proposed, 1);
            testCase.verifyEmpty(r.rig_matching.preview.refusals, 'the proposed row plans');
            testCase.verifyEqual(r.rig_matching.preview.outcomes.create, 1);
            testCase.verifyEmpty(db.search(did2.query('', 'isa', 'clock_alignment')), ...
                'rig matching commits nothing on its own');
            testCase.verifyLessThanOrEqual(numel(db.commits()) - n0, 1, ...
                'no commit for rig matching (the unchanged first step at most)');
            % the person commits the previewed rows by giving them
            given = r.rig_matching.proposal.parts;
            r = ndi.v2.writer.runSession(db, [base, given], 'By', 'tester');
            testCase.verifyEqual(r.steps(5).status, 'committed');
            testCase.verifyNumElements(db.search(did2.query('', 'isa', 'clock_alignment')), 1);
        end
    end

    methods
        function e = epochs(testCase)
            d = testCase.Dir;
            sync = fullfile(d, 'vhintan_intan2spike2time.txt');
            shared = fullfile(d, 'shared.smr');
            e = struct('device', {'dev_intan', 'dev_intan', 'dev_spike2', 'dev_spike2'}, ...
                'epoch', {'t1', 't2', 't1', 't2'}, ...
                'time_id', {'time_intan_t1', 'time_intan_t2', 'time_spike2_t1', ''}, ...
                'files', {{fullfile(d, 'a.rhd'), sync, shared}, {fullfile(d, 'b.rhd')}, ...
                {shared}, {fullfile(d, 'b.rhd')}});
        end
    end
end

function rel = syncRelation()
rel = struct('id', 'rel_1', 'child', 'dev_intan', 'parent', 'dev_spike2', 'technique', 'EMPTY:0000558', ...
    'min_matches', 1, 'sync_pattern', 'vhintan_intan2spike2time\.txt');
end

function p = rigSetup()
% a session, two rigs, a time on each and their alignment relation
s = 'session_2026_12_01';
p = [part('sessions', ndi.v2.writer.kindSpec('entity', 'Session'), ...
        sheet('main', {'local_identifier', 'name'}, {s, 'Day 1'})), ...
     part('devices', ndi.v2.writer.kindSpec('entity', 'device'), ...
        sheet('main', {'local_identifier', 'session'}, {'rig_intan', s; 'rig_spike2', s})), ...
     part('times', ndi.v2.writer.kindSpec('time_reference'), ...
        sheet('main', {'frame', 'origin_relation.name', 'value.start.seconds'}, ...
        {s, 'happens during', 0; s, 'happens during', 5})), ...
     part('aligned', ndi.v2.writer.kindSpec('relation', 'temporally aligned with'), ...
        sheet('main', {'child', 'child_session', 'parent', 'parent_session'}, ...
        {'rig_intan', s, 'rig_spike2', s}))];
end

function writeText(f, t)
fid = fopen(f, 'w');
fwrite(fid, t);
fclose(fid);
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, rows)
p = struct('label', label, 'spec', spec, 'rows', rows, 'sheets', []);
end
