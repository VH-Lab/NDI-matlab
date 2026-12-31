classdef TestWriterWiringRows < matlab.unittest.TestCase
%TESTWRITERWIRINGROWS A template folder's wiring rows: rig setup groups, memberships and wirings.
%
%   ndi.v2.writer.wiringRows (VH-Lab/NDI-matlab#1536) makes the wiring
%   sheet into the rows migration writes (did2.convert.resolveEpochProbemap):
%   one standing epoch group per rig setup in a session ([one epoch group
%   per rig setup], Jess Haley, 2026-12-27), made with the setup's first
%   epoch ([a rig setup's group starts with its first epoch], Jess Haley,
%   2026-12-31); each epoch a `member of` it; each wiring a `connected to`
%   timed by its setup's group, one per setup when a rewiring splits it.
%   Plain code: these cases need no database and no schema. The database
%   cases are in TestWriterImportPipeline.

    methods (Test)
        function testOneSetupInTwoEpochsIsOneGroup(testCase)
            [s, r] = ndi.v2.writer.wiringRows(wiring({ ...
                'ctx_1', 'intan1:ai1-4', 'mouse_1', 't00001', 'day_1'; ...
                'ctx_1', 'intan1:ai1-4', 'mouse_1', 't00002', 'day_1'}));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.rows, 2, 'the denominator: rows read');
            testCase.verifyEqual([r.groups r.members r.wirings], [1 2 1], ...
                'one group, both epochs members, one wiring');
            testCase.verifyEqual(r.setups(1).epochs, {'t00001', 't00002'});
            g = s.groups.main.cells{1, 2};
            testCase.verifyEqual(s.members.main.cells(:, 4), {g; g});
            w = s.wirings.main;
            testCase.verifyEqual(cellAt(w, 1, 'child'), 'ctx_1');
            testCase.verifyEqual(cellAt(w, 1, 'parent'), 'intan1', 'the rig named before the ":"');
            testCase.verifyEqual(cellAt(w, 1, 'frame'), g, 'timed by its setup''s group');
            testCase.verifyEqual(cellAt(w, 1, 'time_reference.origin_relation.name'), 'happens during');
            c = s.wirings.conditions;
            testCase.verifyEqual(cellAt(c, 1, 'variable.node'), 'EMPTY:0000370', 'ai: analog input channel');
            testCase.verifyEqual(cellAt(c, 1, 'numeric'), '[1,2,3,4]');
        end

        function testASetupInOneEpochHasAGroupOfOne(testCase)
            % [a rig setup's group starts with its first epoch]
            [s, r] = ndi.v2.writer.wiringRows(wiring({'ctx_1', 'intan1:ai1', '', 't00001', 'day_1'}));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual([r.groups r.members r.wirings], [1 1 1]);
            testCase.verifyEqual(cellAt(s.wirings.main, 1, 'frame'), s.groups.main.cells{1, 2});
        end

        function testTheGroupIsKeyedByTheSetupNotItsEpochs(testCase)
            % a later import that adds an epoch of the same setup finds the
            % same group ("each new epoch adds one `member of`")
            [s1, ~] = ndi.v2.writer.wiringRows(wiring({'ctx_1', 'intan1:ai1-4', '', 't00001', 'day_1'}));
            [s2, ~] = ndi.v2.writer.wiringRows(wiring({'ctx_1', 'intan1:ai1-4', '', 't00007', 'day_1'}));
            testCase.verifyEqual(s2.groups.main.cells(:, 2:4), s1.groups.main.cells(:, 2:4));
            testCase.verifyEqual(s2.wirings.main.cells(:, 2:end), s1.wirings.main.cells(:, 2:end), ...
                'the same wiring, keyed by the same time');
            % another session's setup is another group
            [s3, ~] = ndi.v2.writer.wiringRows(wiring({'ctx_1', 'intan1:ai1-4', '', 't00001', 'day_2'}));
            testCase.verifyNotEqual(s3.groups.main.cells{1, 2}, s1.groups.main.cells{1, 2});
        end

        function testARewiringStartsANewGroup(testCase)
            % epoch 3 drops the stimulator: the rig's setup changes, so a
            % new group; ctx_1's wiring is one relation per setup
            [s, r] = ndi.v2.writer.wiringRows(wiring({ ...
                'ctx_1', 'intan1:ai1-4', '', 't00001', 'day_1'; ...
                'stim_1', 'intan1:mk1', '', 't00001', 'day_1'; ...
                'ctx_1', 'intan1:ai1-4', '', 't00002', 'day_1'; ...
                'stim_1', 'intan1:mk1', '', 't00002', 'day_1'; ...
                'ctx_1', 'intan1:ai1-4', '', 't00003', 'day_1'}));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.groups, 2);
            testCase.verifyEqual(r.setups(1).epochs, {'t00001', 't00002'});
            testCase.verifyEqual(r.setups(2).epochs, {'t00003'});
            testCase.verifyEqual(r.wirings, 3, 'ctx_1 twice (one per setup) and stim_1 once');
            frames = s.wirings.main.cells(strcmp(s.wirings.main.cells(:, 2), 'ctx_1'), 6);
            testCase.verifyEqual(sort(frames), sort({r.setups.group})');
        end

        function testRowsOfOneProbeAreOneWiring(testCase)
            % [probe in several rows is one wiring]: channels joined in row order
            [s, r] = ndi.v2.writer.wiringRows(wiring({ ...
                'stim_1', 'intan1:mk1', 'mouse_1', 't00001', 'day_1'; ...
                'stim_1', 'intan1:mk2;di1', 'mouse_1', 't00001', 'day_1'}));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.wirings, 1);
            c = s.wirings.conditions;
            testCase.verifyEqual(c.cells(:, 3)', {'EMPTY:0000377', 'EMPTY:0000372'});
            testCase.verifyEqual(c.cells(:, 4)', {'[1,2]', '[1]'});
            testCase.verifyEqual(c.cells(:, 2)', {1, 2}, '@index counts from 1');
            % rows that disagree on the subject are refused, every one named
            [s, r] = ndi.v2.writer.wiringRows(wiring({ ...
                'stim_1', 'intan1:mk1', 'mouse_1', 't00001', 'day_1'; ...
                'stim_1', 'intan1:mk2', 'mouse_2', 't00001', 'day_1'}));
            testCase.verifyEqual({r.refusals.code}, {'disagree', 'disagree'});
            testCase.verifyEqual([r.refusals.row], [1 2]);
            testCase.verifyEmpty(s.wirings.main.cells, 'all or nothing');
            % a channel given twice is refused
            [~, r] = ndi.v2.writer.wiringRows(wiring({ ...
                'stim_1', 'intan1:mk1', '', 't00001', 'day_1'; ...
                'stim_1', 'intan1:mk1', '', 't00001', 'day_1'}));
            testCase.verifyEqual(r.refusals(1).code, 'duplicate');
        end

        function testAllIsEveryEpochTheImportKnows(testCase)
            m = containers.Map('KeyType', 'char', 'ValueType', 'any');
            m('day_1') = {'t00001', 't00002'};
            [s, r] = ndi.v2.writer.wiringRows(wiring({'ctx_1', 'intan1:ai1', '', 'all', 'day_1'}), 'Epochs', m);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(s.members.main.cells(:, 2)', {'t00001', 't00002'});
            % with no epochs known, 'all' is refused, never guessed
            [~, r] = ndi.v2.writer.wiringRows(wiring({'ctx_1', 'intan1:ai1', '', 'all', 'day_1'}));
            testCase.verifyEqual(r.refusals(1).code, 'unresolved');
            testCase.verifyEqual(r.refusals(1).column, 'epoch');
        end

        function testBadRowsAreRefused(testCase)
            [~, r] = ndi.v2.writer.wiringRows(wiring({'ctx_1', 'intan1:dep1', '', 't00001', 'day_1'}));
            testCase.verifyEqual(r.refusals(1).code, 'wrong type', 'a derived read mode has no term');
            [~, r] = ndi.v2.writer.wiringRows(wiring({'ctx_1', 'intan1:ai', '', 't00001', 'day_1'}));
            testCase.verifyEqual(r.refusals(1).code, 'wrong type', 'a group with no numbers');
            [~, r] = ndi.v2.writer.wiringRows(wiring({'ctx_1', 'intan1:ai1', '', '', 'day_1'}));
            testCase.verifyEqual(r.refusals(1).column, 'epoch');
            old = struct('name', 'wiring', 'columns', {{'probe', 'channels', 'subject', 'epoch'}}, ...
                'cells', {{'ctx_1', 'intan1:ai1', '', 't00001'}});
            [~, r] = ndi.v2.writer.wiringRows(old);
            testCase.verifyEqual(r.refusals(1).code, 'missing column');
            testCase.verifyEqual(r.refusals(1).column, 'session');
            % a bare rig wires the probe with no channels
            [s, r] = ndi.v2.writer.wiringRows(wiring({'ctx_1', 'intan1', '', 't00001', 'day_1'}));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(cellAt(s.wirings.main, 1, 'parent'), 'intan1');
            testCase.verifyEmpty(s.wirings.conditions.cells);
        end

        function testTheSubjectIsListedNotWritten(testCase)
            [~, r] = ndi.v2.writer.wiringRows(wiring({'ctx_1', 'intan1:ai1', 'mouse_1', 't00001', 'day_1'}));
            testCase.verifyEqual(r.subjects, struct('row', 1, 'probe', 'ctx_1', 'subject', 'mouse_1'));
        end

        function testAnEmptySheetWritesNothing(testCase)
            [s, r] = ndi.v2.writer.wiringRows(wiring(cell(0, 5)));
            testCase.verifyEqual(r.rows, 0);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEmpty(s.wirings.main.cells);
        end
    end
end

function w = wiring(cells)
w = struct('name', 'wiring', 'columns', {{'probe', 'channels', 'subject', 'epoch', 'session'}}, ...
    'cells', {cells});
end

function v = cellAt(sh, r, name)
v = sh.cells{r, strcmp(sh.columns, name)};
end
