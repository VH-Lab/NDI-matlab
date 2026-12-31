classdef TestEpochSyncRows < matlab.unittest.TestCase
%TESTEPOCHSYNCROWS Epoch sync's rows: what a session's rigs hold on disk, placed and listed.
%
%   ndi.v2.writer.epochSyncRows turns a session's rigs (their file kinds and
%   the epochs on disk) into the rows of NDI's makers ([the makers are row
%   builders], Jess Haley, 2026-12-31; VH-Lab/NDI-matlab#1270, #1497):
%     - each file placed under its rig's one matching kind, with its format;
%       a file no kind matches, or several, listed and written nowhere ([a
%       file takes its rig file kind's format], [epoch sync commits without
%       a preview], Jess Haley, 2026-12-27);
%     - an epoch the database holds skipped ([epochs from a table]);
%     - each probe a device, each epoch its times and observations, each
%       wiring timed by its rig setup's group, the group made with the
%       setup's first epoch ([a rig setup's group starts with its first
%       epoch], Jess Haley, 2026-12-31), and the wiring's rig named by id.
%   No database: the tables migration reads are given, so only the
%   templates (a v2 schema) are needed.

    methods (TestClassSetup)
        function needSchema(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods (Test)
        function testTheDenominatorsComeFirst(testCase)
            [~, r] = testCase.rows(source(kinds2()));
            testCase.verifyEqual([r.rigs, r.epochs, r.files], [1, 4, 10], ...
                'every rig, epoch and file inspected');
            testCase.verifyEqual(r.held, 1);
            testCase.verifyEqual(r.placed, 3);
            testCase.verifyEmpty(r.refusals);
        end

        function testAFileNoKindMatchesIsListedAndNotWritten(testCase)
            [rows, r] = testCase.rows(source(kinds2()));
            testCase.verifyEqual({r.unplaced.file}, {'/root/.hidden.rhd', '/root/notes.txt', '/root/notes.txt'});
            obs = rows.statements{strcmp(classesOf(rows.statements), 'observation')};
            loc = obs.rows.cells(:, strcmp(obs.rows.columns, '@location'));
            testCase.verifyEqual(loc{1}, {'/root/a.rhd', '/root/a.epochprobemap.ndi'});
            testCase.verifyEqual(obs.rows.cells{1, strcmp(obs.rows.columns, '@format')}, {'F:rhd', 'F:map'}, ...
                'each file takes its kind''s format');
            testCase.verifyFalse(any(cellfun(@(c) any(strcmp(c, '/root/notes.txt')), loc)));
        end

        function testAFileTwoKindsMatchIsListedAndNotWritten(testCase)
            k = kinds2();
            k(3) = struct('pattern', '.*', 'format', struct('node', 'F:any', 'name', 'any'));
            [~, r] = testCase.rows(source(k));
            % the .rhd and probe-map files match two kinds and are not
            % placed; notes.txt now matches one (the catch-all), and is
            testCase.verifyEqual(r.placed, 2);
            two = ~cellfun(@isempty, strfind({r.unplaced.reason}, '2 file kinds'));
            testCase.verifyEqual({r.unplaced(two).file}, {'/root/a.rhd', '/root/a.epochprobemap.ndi', '/root/b.rhd'});
        end

        function testAnEpochWithNoPlacedFileIsNotWritten(testCase)
            [rows, r] = testCase.rows(source(kinds2()));
            what = {r.unwritten.what};
            testCase.verifyTrue(any(strcmp(what, 'epoch') & strcmp({r.unwritten.item}, 'e_two')));
            ep = rows.entities{strcmp(classesOf(rows.entities), 'recording epoch')};
            testCase.verifyEqual(ep.rows.cells(:, 2)', {'e_one', 'e_four'}, 'the held epoch and e_two are not written');
        end

        function testAProbeWithNoDeviceKindIsListed(testCase)
            [rows, r] = testCase.rows(source(kinds2()));
            odd = strcmp({r.unwritten.item}, 'odd | 1');
            testCase.verifyEqual(nnz(odd), 2, 'listed in each epoch');
            dev = rows.entities{strcmp(classesOf(rows.entities), 'device')};
            testCase.verifyEqual(dev.rows.cells(:, 2)', {'ctx | 1', 'led | 1'});
        end

        function testEachWiringIsTimedByItsSetupsGroupAndNamesItsRigById(testCase)
            [rows, r] = testCase.rows(source(kinds2()));
            testCase.verifyEqual(r.wiring.groups, 1, 'one rig setup, one group');
            testCase.verifyEqual(r.wiring.members, 2, 'each written epoch a member');
            w = rows.relations{strcmp(classesOf(rows.relations), 'connected to')};
            testCase.verifyTrue(any(strcmp(w.rows.columns, 'parent_id')));
            testCase.verifyFalse(any(strcmp(w.rows.columns, 'parent')), 'a rig has no local identifier');
            testCase.verifyEqual(unique(w.rows.cells(:, strcmp(w.rows.columns, 'parent_id')))', {'RIGID'});
            g = rows.entities{strcmp(classesOf(rows.entities), 'group')};
            testCase.verifyEqual(unique(w.rows.cells(:, strcmp(w.rows.columns, 'frame'))), g.rows.cells(:, 2));
        end

        function testADateClockThatIsNotExactIsListed(testCase)
            [~, r] = testCase.rows(source(kinds2()));
            c = strcmp({r.unwritten.what}, 'clock');
            testCase.verifyEqual({r.unwritten(c).epoch}, {'e_four'});
            testCase.verifySubstring(r.unwritten(c).reason, 'datenum_not_exact');
        end

        function testAnIngestedEpochGivesItsChannelGroupsAsData(testCase)
            % the native v2 ingest (VH-Lab/NDI-matlab#1270): an epoch's
            % `ingest` (ndi.v2.ingest.epochData's D) puts each ai group's
            % sampled_body in the @data of the recordings of the probes wired
            % in it; a di group gets its own owner, about the probe wired to
            % it; a marker channel is an observation of the rig's device
            % (nothing wires it), its channel a condition, its two codes a
            % second dimension, keyed to its times
            src = source(kinds2());
            src.rigs.epochs(1).ingest = ingestD();
            [rows, r] = testCase.rows(src);
            testCase.assertEmpty(r.refusals);
            er = r.epoch_rows;
            testCase.verifyEqual([er.channel_groups, er.event_channels, er.group_owners], [2, 1, 1], ...
                'every group and event channel given is counted');
            items = rows.statements;
            rec = items{strcmp(classesOf(items), 'observation') & strcmp(kindsOf(items), 'voltage')};
            testCase.verifyTrue(any(strcmp({rec.spec.main.path}, '@data')), 'the recording template takes @data');
            data = rec.rows.cells(:, strcmp(rec.rows.columns, '@data'));
            testCase.verifyNumElements(data{1}, 1, 'e_one''s recording holds its one ai group');
            testCase.verifyEmpty(data{2}, 'e_four is not ingested');
            ai = data{1}{1};
            testCase.verifyEqual(ai.files, {'/tmp/ai_seg_1.nbf.tgz', '/tmp/ai_seg_2.nbf.tgz'});
            testCase.verifyEqual(ai.datum_order, 'F');
            testCase.verifyEqual(ai.format.node, 'EMPTY:0000367');
            testCase.verifyEqual(ai.dimensions{1}.chunk, 1e6, '[segment length is the time chunk]');
            testCase.verifyEqual(ai.conditions{1}.term.node, 'EMPTY:0000370');
            testCase.verifyNumElements(ai.covariates, 5, ['time, channel number, offset, scale and ' ...
                'time channel; no Identifier where every name is standard']);
            testCase.verifyEqual(ai.covariates{4}.unit.node, 'om:volt', ...
                '[scale carries the reader''s unit]: volts');
            testCase.verifyEqual(ai.share, 'day_1|e_one|ai_group1_seg.nbf_#');
            di = items{strcmp(kindsOf(items), 'logical')};
            testCase.verifyEqual(di.spec.className, 'observation');
            testCase.verifyEqual(di.rows(1).cells{1, strcmp(di.rows(1).columns, 'entity')}, 'led | 1', ...
                'about the probe wired to di1');
            mk = items{strcmp(kindsOf(items), 'label')};
            main = mk.rows(strcmp({mk.rows.name}, 'main'));
            cond = mk.rows(strcmp({mk.rows.name}, 'conditions'));
            testCase.verifyEqual(main.cells{1, strcmp(main.columns, 'entity_id')}, 'RIGID');
            testCase.verifyEqual(cond.cells(1, 3:4), {'EMPTY:0000377', 1});
            m = main.cells{1, strcmp(main.columns, '@data')}{1};
            testCase.verifyNumElements(m.dimensions, 2, '[several marker numbers are a second dimension]');
            testCase.verifyEqual(m.key.key_kind, 'time');
            testCase.verifyEqual(m.key.files, {'/tmp/mk_times'});
            testCase.verifyEqual(m.data_type_given, 'float64');
        end
    end

    methods
        function [rows, r] = rows(~, src)
            [rows, r] = ndi.v2.writer.epochSyncRows(src, 'Held', {'e_held'}, ...
                'Kinds', {'n-trode', 'K:ntrode', 'Electrode'; 'stimulator', 'SNOMEDCT:36645008', 'Stimulator'}, ...
                'Handle', @handle, 'Match', @(rel, pat) ~isempty(regexp(rel, ['^(?:' pat ')$'], 'once')), ...
                'Hidden', @(rel) any(strncmp(strsplit(rel, '/'), '.', 1)), 'Iso', @iso, ...
                'Modality', @modality, 'Variable', @(n) struct('node', 'AFO:AFR_0001916', 'name', n), ...
                'Mode', @(t) [], 'StimulatorTerm', @(t) struct('node', 'SNOMEDCT:36645008', 'name', 'Stimulator'));
        end
    end
end

function k = kinds2()
k = struct('pattern', {'(.*)\.rhd', '(.*)\.epochprobemap\.ndi'}, ...
    'format', {struct('node', 'F:rhd', 'name', 'rhd'), struct('node', 'F:map', 'name', 'map')});
end

function src = source(kinds)
pm = struct('name', {'ctx', 'led', 'odd'}, 'reference', {1, 1, 1}, ...
    'type', {'n-trode', 'stimulator', 'mystery'}, ...
    'devicestring', {'intan1:ai1-2', 'intan1:di1', 'intan1:ai3'}, 'subjectstring', {'mouse', 'mouse', 'mouse'});
clk = struct('clock', {'dev_local_time', 'utc'}, 't0', {0, 5}, 't1', {10, 6});
e1 = struct('epoch', 'e_one', 'files', {{'/root/a.rhd', '/root/a.epochprobemap.ndi', '/root/.hidden.rhd', ...
    '/root/notes.txt'}}, 'clocks', clk, 'probemap', pm, 'ingested', false);
e2 = e1;
e2.epoch = 'e_two';
e2.files = {'/root/notes.txt'};
e3 = e1;
e3.epoch = 'e_held';
e4 = e1;
e4.epoch = 'e_four';
e4.files = {'/root/b.rhd'};
e4.clocks = struct('clock', 'utc', 't0', 99, 't1', 100);
rig = struct('id', 'RIGID', 'name', 'intan1', 'navigator_class', 'ndi.file.navigator', 'kinds', kinds, ...
    'epochs', [e1 e2 e3 e4]);
src = struct('session', 'day_1', 'root', '/root', 'rigs', rig);
end

function D = ingestD()
% an ingested epoch as ndi.v2.ingest.epochData describes it (no file is read)
blk = struct('term', struct('node', 'EMPTY:0000452', 'name', 'NDI ephys compression'), ...
    'parameters', struct('variable', struct('node', 'NCIT:C42645', 'name', 'Data Type'), 'text', 'uint16'));
g = struct('series', 'ai_group1_seg.nbf_#', 'prefix', 'ai', 'type', 'analog_in', 'group', 1, ...
    'numbers', [1 2], 'names', {{'ai1', 'ai2'}}, 'offsets', [0 0], 'scales', [0.195 0.195], ...
    'time_channels', [1 1], 'sample_rate', 20000, 'n', 1500000, 'chunk', 1e6, ...
    'files', {{'/tmp/ai_seg_1.nbf.tgz', '/tmp/ai_seg_2.nbf.tgz'}}, 'compression', blk, ...
    'per_volt', 1e-6, 'source_unit', struct('node', 'om:microvolt', 'name', 'microvolt'), ...
    'scale_gap', '', 'time_key', '');
g(2) = g(1);
g(2).series = 'di_group1_seg.nbf_#';
g(2).prefix = 'di';
g(2).type = 'digital_in';
g(2).numbers = 1;
g(2).names = {'di1'};
g(2).offsets = 0;
g(2).scales = 1;
g(2).time_channels = 1;
g(2).chunk = 1e7;
g(2).files = {'/tmp/di_seg_1.nbf.tgz'};
g(2).per_volt = NaN;
g(2).scale_gap = 'no unit';
times = struct('key', {}, 'number', {}, 'series', {}, 'group', {}, 'n', {}, 'chunk', {}, ...
    'files', {}, 'compression', {}, 'split', {});
ev = struct('type', 'marker', 'number', 1, 'name', 'mk1', 'times', [0.1; 0.2], ...
    'codes', [1 2; 3 4], 'entries', {{}}, 'times_file', '/tmp/mk_times', 'data_file', '/tmp/mk_codes');
D = struct('t0', 0, 'reader', struct('class', 'ndi.daq.reader.mfdaq.intan', 'ndr_reader_string', ''), ...
    'groups', g, 'times', times, 'events', ev, 'files', {{}}, 'why', '');
end

function k = kindsOf(items)
k = cellfun(@(it) char(it.spec.valueKind), items, 'UniformOutput', false);
end

function c = classesOf(items)
c = cellfun(@(it) lower(lastWord(it.spec)), items, 'UniformOutput', false);
end

function w = lastWord(spec)
% a template's entity type or relation name (as the registry names it), or
% its statement direction
w = char(spec.className);
for f = {'entity_type', 'relation'}
    at = strcmp({spec.fixed.path}, f{1});
    if any(at)
        w = char(spec.fixed(find(at, 1)).value.name);
        return;
    end
end
end

function [localId, problem] = handle(name, reference)
localId = sprintf('%s | %d', name, reference);
problem = '';
end

function [t, ok] = iso(x, zone)
ok = x ~= 99;   % 99 stands for a datenum that does not read back
t = sprintf('2020-01-01T00:00:%02dZ', round(x));
if isempty(zone)
    t = t(1:end-1);
end
end

function [entries, disposition] = modality(type)
none = struct('class', {}, 'mixin', {}, 'variable', {});
switch type
    case 'n-trode'
        entries = struct('class', 'observation', 'mixin', 'voltage', 'variable', 'voltage');
        disposition = 'recording';
    case 'stimulator'
        entries = none;
        disposition = 'stimulator';
    otherwise
        entries = none;
        disposition = 'unresolved';
end
end
