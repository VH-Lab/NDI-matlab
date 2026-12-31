classdef TestWriterImportPipeline < matlab.unittest.TestCase
%TESTWRITERIMPORTPIPELINE One session's import runs its steps in order, one commit each.
%
%   [The order of an import's steps] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27):
%   "one session's import runs: entity and rig rows; then epochs (sync or
%   from a table); then rows naming epochs; then stimulus decoding; then
%   matching rigs that record at once (clock alignments). Each step is its
%   own commit; a row naming an epoch that does not exist yet is refused."
%   [Epochs from a table] and [epoch sync commits without a preview] (the
%   same day). VH-Lab/NDI-matlab#1508.
%
%   ndi.v2.writer.sessionSteps puts parts in the steps;
%   ndi.v2.writer.runSession runs them against a did2.database.sqlitedb.
%   Filtered when did2.build or a v2 schema with `entity` is missing; the
%   database cases also when mksqlite or the commit log is missing.

    properties
        Db
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods (Test)
        function testPartsGoToTheDecidedSteps(testCase)
            p = testCase.sessionParts('t00001');
            p(end+1) = part('align', ndi.v2.writer.kindSpec('clock_alignment'), ...
                sheet('main', {'input_id', 'output_id'}, cell(0, 2)));
            [steps, where] = ndi.v2.writer.sessionSteps(p);
            testCase.verifyEqual({steps.name}, {'entities and rigs', 'epochs', 'rows naming epochs', ...
                'stimulus decoding', 'rig matching'}, 'every step, in the decided order');
            testCase.verifyEqual(where, {'entities and rigs', 'entities and rigs', 'epochs', ...
                'rows naming epochs', 'rig matching'});
            testCase.verifyEqual(steps(1).labels, {'sessions', 'mice'});
            testCase.verifyEqual([steps.rows], [3 1 1 0 0], 'rows per step: the denominator');
            testCase.verifyEmpty(steps(4).parts, 'no template decodes stimuli');
            % a part the rule does not see is given its step
            [~, where] = ndi.v2.writer.sessionSteps(p, 'Steps', {'mice', 'rows naming epochs'});
            testCase.verifyEqual(where{2}, 'rows naming epochs');
            testCase.verifyError(@() ndi.v2.writer.sessionSteps(p, 'Steps', {'mice', 'stimulus decoding'}), ...
                'ndi:v2:writer:badStep');
            testCase.verifyError(@() ndi.v2.writer.sessionSteps(p, 'Steps', {'rats', 'epochs'}), ...
                'ndi:v2:writer:badStep');
        end

        function testEachStepIsItsOwnCommitInOrder(testCase)
            db = testCase.openDb();
            r = ndi.v2.writer.runSession(db, testCase.sessionParts('t00001'), 'By', 'tester');
            testCase.verifyTrue(r.committed);
            testCase.verifyFalse(r.partial);
            testCase.verifyEqual({r.steps.status}, {'committed', 'committed', 'committed', ...
                'nothing to do', 'nothing to do'});
            log = db.commits();
            testCase.verifyNumElements(log, 3, 'one commit per step that has rows');
            testCase.verifyEqual({log.call}, {'ndi.v2.writer.runSession: entities and rigs', ...
                'ndi.v2.writer.runSession: epochs', 'ndi.v2.writer.runSession: rows naming epochs'});
            testCase.verifyEqual({r.steps(1:3).commit_id}, {log.commit_id});
            % the plate participates in the epoch the epochs step wrote
            plate = r.steps(3).report.per_row(1);
            testCase.verifyEqual(plate.outcome, 'create');
        end

        function testARowNamingAnEpochNotThereIsRefused(testCase)
            db = testCase.openDb();
            r = ndi.v2.writer.runSession(db, testCase.sessionParts('t00009'), 'By', 'tester');
            testCase.verifyFalse(r.committed);
            testCase.verifyTrue(r.partial, 'the steps before it stay committed');
            testCase.verifyEqual(r.stopped_at, 'rows naming epochs');
            testCase.verifyEqual({r.steps.status}, {'committed', 'committed', 'refused', 'not run', 'not run'});
            ref = r.steps(3).report.refusals;
            testCase.assertNotEmpty(ref);
            testCase.verifyEqual(ref(1).code, 'unresolved');
            testCase.verifyEqual(ref(1).column, 'epoch');
            testCase.verifyNumElements(db.commits(), 2, 'nothing of the refused step is written');
            % once the epochs step writes t00009, the same plate goes through
            p = testCase.sessionParts('t00009');
            p(3).rows.cells{1, 1} = 't00009';
            r = ndi.v2.writer.runSession(db, p, 'By', 'tester');
            testCase.verifyTrue(r.committed);
        end

        function testAPreviewPlansTheFirstStepOnly(testCase)
            db = testCase.openDb();
            r = ndi.v2.writer.runSession(db, testCase.sessionParts('t00001'), 'Preview', true);
            testCase.verifyEqual({r.steps.status}, {'previewed', 'not previewed', 'not previewed', ...
                'not previewed', 'not previewed'});
            testCase.verifyEqual(r.steps(1).report.outcomes.create, 3);
            testCase.verifyEqual(db.count(), 0, 'a preview writes nothing');
        end

        function testEpochSyncRunsOnceAndNeverBesideATable(testCase)
            db = testCase.openDb();
            p = testCase.sessionParts('t00001');
            r = ndi.v2.writer.runSession(db, p(1), 'By', 'tester');
            testCase.assertTrue(r.committed);
            sid = r.steps(1).report.per_row(1).id;   % day_1, the first row
            calls = containers.Map('KeyType', 'char', 'ValueType', 'double');
            calls('n') = 0;
            epo = p(3);
            sync = @(where, session) syncEpochs(where, session, epo, calls);
            r = ndi.v2.writer.runSession(db, p([1 2 4]), 'Session', sid, 'EpochSync', sync, 'By', 'tester');
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(calls('n'), 1);
            testCase.verifyEqual(r.steps(2).status, 'committed');
            testCase.verifyEqual(r.steps(3).status, 'committed', 'the plate finds the synced epoch');
            % the session now holds epochs: never re-synced
            r = ndi.v2.writer.runSession(db, p([1 2 4]), 'Session', sid, 'EpochSync', sync, 'By', 'tester');
            testCase.verifyEqual(r.steps(2).status, 'epochs already held');
            testCase.verifyEqual(calls('n'), 1, 'the sync was not called again');
            % a sync and an epoch table for one session is an error
            testCase.verifyError(@() ndi.v2.writer.runSession(db, p, 'Session', sid, 'EpochSync', sync), ...
                'ndi:v2:writer:twoEpochModes');
            % a hook without the session is an error
            testCase.verifyError(@() ndi.v2.writer.runSession(db, p([1 2 4]), 'EpochSync', sync), ...
                'ndi:v2:writer:noSession');
        end

        function testItRunsFromATemplateFolder(testCase)
            db = testCase.openDb();
            folder = fullfile(tempname, 'session_1');
            mkdir(folder);
            testCase.addTeardown(@() rmdir(fileparts(folder), 's'));
            p = testCase.sessionParts('t00001');
            items = arrayfun(@(q) struct('spec', q.spec, 'rows', q.rows), p, 'UniformOutput', false);
            ndi.v2.writer.writeFolder(folder, items);
            r = ndi.v2.writer.runSession(db, folder, 'By', 'tester');
            testCase.verifyEqual({r.steps.status}, {'committed', 'committed', 'committed', ...
                'nothing to do', 'nothing to do'});
            testCase.verifyEqual(sort(r.steps(1).labels), {'entities/Session', 'entities/organism'});
            testCase.verifyEqual(r.steps(2).labels, {'entities/recording epoch'});
            testCase.verifyEqual(sum([r.folder.tables.rows]), 5, 'every row of the folder, counted');
        end

        function testWiringRowsWriteOneGroupPerRigSetup(testCase)
            % VH-Lab/NDI-matlab#1536: the wiring rows are planned after the
            % epochs, as one rig setup group (made with its first epoch:
            % [a rig setup's group starts with its first epoch]), its
            % memberships and the wiring timed by it ([one epoch group per
            % rig setup])
            db = testCase.openDb();
            p = testCase.rigParts({'t00001', 't00002'});
            w = wiringSheet({'ctx_1', 'intan1:ai1-4', 'mouse_0001', 'all', 'day_1'});
            r = ndi.v2.writer.runSession(db, p, 'Wiring', w, 'By', 'tester');
            testCase.assertTrue(r.committed, 'the import commits');
            testCase.verifyEqual(r.steps(3).status, 'committed');
            testCase.verifyEqual(r.steps(3).labels, {'wiring/rig setups', 'wiring/rig setup members', ...
                'wiring/connected to'});
            testCase.verifyEqual([r.wiring.rows r.wiring.groups r.wiring.members r.wiring.wirings], [1 1 2 1]);
            testCase.verifyEqual(r.steps(3).report.outcomes.create, 4, 'a group, two members, a wiring');
            log = db.commits();
            testCase.verifyEqual(log(end).call, 'ndi.v2.writer.runSession: rows naming epochs');
            % the same rows again are found: nothing new
            r = ndi.v2.writer.runSession(db, p, 'Wiring', w, 'By', 'tester');
            testCase.verifyEqual(r.steps(3).report.outcomes.unchanged, 4, 'a re-run finds every row');
            % a new epoch of the same setup adds one `member of`
            p = testCase.rigParts({'t00001', 't00002', 't00003'});
            r = ndi.v2.writer.runSession(db, p, 'Wiring', w, 'By', 'tester');
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(r.steps(3).report.outcomes.create, 1, 'the new epoch''s membership only');
            testCase.verifyEqual(r.steps(3).report.outcomes.unchanged, 4);
        end

        function testAWiringNamingAnEpochNotThereIsRefused(testCase)
            db = testCase.openDb();
            p = testCase.rigParts({'t00001'});
            w = wiringSheet({'ctx_1', 'intan1:ai1-4', '', 't00009', 'day_1'});
            r = ndi.v2.writer.runSession(db, p, 'Wiring', w, 'By', 'tester');
            testCase.verifyFalse(r.committed);
            testCase.verifyEqual(r.stopped_at, 'rows naming epochs');
            testCase.verifyNumElements(db.commits(), 2, 'nothing of the refused step is written');
            % a malformed wiring row stops the import at the same step
            w = wiringSheet({'ctx_1', 'intan1:dep1', '', 't00001', 'day_1'});
            r = ndi.v2.writer.runSession(db, p, 'Wiring', w, 'By', 'tester');
            testCase.verifyEqual(r.stopped_at, 'rows naming epochs');
            testCase.verifyEqual(r.steps(3).report.refusals(1).code, 'wrong type');
        end

        function testWiringRowsRunFromATemplateFolder(testCase)
            db = testCase.openDb();
            folder = fullfile(tempname, 'session_1');
            mkdir(folder);
            testCase.addTeardown(@() rmdir(fileparts(folder), 's'));
            p = testCase.rigParts({'t00001', 't00002'});
            items = arrayfun(@(q) struct('spec', q.spec, 'rows', q.rows), p, 'UniformOutput', false);
            ndi.v2.writer.writeFolder(folder, items, 'Wiring', wiringSheet({ ...
                'ctx_1', 'intan1:ai1-4', '', 't00001', 'day_1'; ...
                'ctx_1', 'intan1:ai1-4', '', 't00002', 'day_1'}));
            r = ndi.v2.writer.runSession(db, folder, 'By', 'tester');
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(r.wiring.groups, 1, 'one setup in two epochs is one group');
            testCase.verifyEqual(r.steps(3).rows, 2, 'the wiring rows are the step''s denominator');
            testCase.verifyTrue(any(strcmp({r.steps(3).report.inputs.name}, 'wiring.csv')), ...
                'the step''s commit lists wiring.csv among its inputs');
            testCase.verifyError(@() ndi.v2.writer.runSession(db, folder, 'Wiring', ...
                wiringSheet({'ctx_1', 'intan1:ai1', '', 't00001', 'day_1'})), 'ndi:v2:writer:twoWirings');
        end
    end

    methods
        function p = rigParts(~, epochs)
            % a session and a mouse, the rig and a probe (device entities
            % of the session), and the epochs EPOCHS from a table
            p = [part('sessions', ndi.v2.writer.kindSpec('entity', 'Session'), ...
                    sheet('main', {'local_identifier', 'name'}, {'day_1', 'Day 1'})), ...
                 part('mice', ndi.v2.writer.kindSpec('entity', 'organism'), ...
                    sheet('main', {'local_identifier'}, {'mouse_0001'})), ...
                 part('devices', ndi.v2.writer.kindSpec('entity', 'device'), ...
                    sheet('main', {'local_identifier', 'session'}, {'intan1', 'day_1'; 'ctx_1', 'day_1'})), ...
                 part('epochs', ndi.v2.writer.kindSpec('entity', 'recording epoch'), ...
                    sheet('main', {'local_identifier', 'session'}, ...
                    [reshape(epochs, [], 1), repmat({'day_1'}, numel(epochs), 1)]))];
        end

        function db = openDb(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log (DID-matlab claude/v2-writer)');
            d = tempname;
            mkdir(d);
            db = did2.database.sqlitedb(fullfile(d, 'pipeline.sqlite'));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() db.close());
        end

        function p = sessionParts(~, plateEpoch)
            % a session and a mouse; an epoch t00001 from a table; a plate
            % that names the epoch PLATEEPOCH
            p = [part('sessions', ndi.v2.writer.kindSpec('entity', 'Session'), ...
                    sheet('main', {'local_identifier', 'name'}, {'day_1', 'Day 1'; 'day_2', 'Day 2'})), ...
                 part('mice', ndi.v2.writer.kindSpec('entity', 'organism'), ...
                    sheet('main', {'local_identifier'}, {'mouse_0001'})), ...
                 part('epochs', ndi.v2.writer.kindSpec('entity', 'recording epoch'), ...
                    sheet('main', {'local_identifier', 'session'}, {'t00001', 'day_1'})), ...
                 part('plates', ndi.v2.writer.kindSpec('entity', 'material entity'), ...
                    sheet('main', {'local_identifier', 'session', 'epoch'}, {'plate_1', 'day_1', plateEpoch}))];
        end
    end
end

function r = syncEpochs(where, session, epochPart, calls) %#ok<INUSD>
% a stand-in epoch sync: it writes the session's epochs and commits
% without a preview, as [epoch sync commits without a preview] allows
calls('n') = calls('n') + 1;
r = ndi.v2.writer.run(where, epochPart, 'By', 'tester', 'Call', 'epoch sync (test)');
end

function w = wiringSheet(cells)
w = struct('name', 'wiring', 'columns', {{'probe', 'channels', 'subject', 'epoch', 'session'}}, ...
    'cells', {cells});
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, rows)
p = struct('label', label, 'spec', spec, 'rows', rows, 'sheets', []);
end
