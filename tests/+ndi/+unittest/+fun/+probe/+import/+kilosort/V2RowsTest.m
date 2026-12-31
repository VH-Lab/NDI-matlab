classdef V2RowsTest < matlab.unittest.TestCase
%V2ROWSTEST The Kilosort importer's v2 rows: the pipeline, the sorting run, the units.
%
%   ndi.fun.probe.import.kilosort.v2Rows (VH-Lab/NDI-matlab#1265) turns one
%   probe's curated Kilosort output into rows of the v2 writer. These cases
%   check the rows themselves, as ndi.unittest.setup.V2.TestHaleyWriterRows
%   checks the Haley import's:
%     - the pipeline is a `software` entity and Kilosort, Phy and the
%       importer are `member of` it with order 0, 1, 2 (did-schema
%       did_v2_go_forward_class_audit.md [pipeline is a software entity],
%       [pipeline order counts from 0], [pipeline steps use member of]);
%     - every statement names the pipeline as its one software_id;
%     - a 'good' unit is a cell, a 'mua' unit a Group with its own
%       participates in, each derived from the probe;
%     - the unit calculations name the run by '@run:<label>' until
%       ndi.fun.probe.import.kilosort.v2Write fills in its id;
%     - one spike train per epoch, framed by the epoch with its t0 and t1;
%     - every column a row gives is a column of its template (read from the
%       did-schema class files by ndi.v2.writer.kindSpec).
%
%   Filtered when did2.build or a v2 schema with `entity` is missing.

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
        function testThePipelineIsASoftwareEntityWithOrderedPrograms(testCase)
            [rows, out] = ndi.fun.probe.import.kilosort.v2Rows(fixture());
            testCase.verifyEqual(out.counts.programs, 3);
            testCase.verifyEqual(out.counts.pipelines, 1);
            sw = partWith(rows.entities, 'entity_type', 'IAO:0000010');
            testCase.assertNotEmpty(sw, 'a software part');
            testCase.verifyEqual(column(sw, 'local_identifier'), {'Kilosort@2.5'; 'Phy@2.0b5'; ...
                'ndi.fun.probe.import.kilosort.probe@abc123'; ...
                'Kilosort@2.5 > Phy@2.0b5 > ndi.fun.probe.import.kilosort.probe@abc123'});
            testCase.verifyEqual(column(sw, 'name'), {'Kilosort'; 'Phy'; ...
                'ndi.fun.probe.import.kilosort.probe'; 'Kilosort to Phy to the NDI Kilosort importer'});
            mem = partWith(rows.relations, 'relation', 'RO:0002350');
            testCase.assertNotEmpty(mem, 'a member of part');
            testCase.verifyEqual(column(mem, 'child'), column(sw, 'local_identifier', 1:3), ...
                'each program is a member, in the order they ran');
            testCase.verifyEqual(unique(column(mem, 'parent')), ...
                {'Kilosort@2.5 > Phy@2.0b5 > ndi.fun.probe.import.kilosort.probe@abc123'});
            testCase.verifyEqual(cell2mat(column(mem, 'order')), [0; 1; 2], ...
                '[pipeline order counts from 0]: Kilosort 0, Phy 1, the importer 2');
            ver = partWith(rows.statements, 'variable', 'IAO:0000129');
            testCase.verifyEqual(column(ver, 'entity'), column(sw, 'local_identifier', 1:3));
            testCase.verifyEqual(column(ver, 'text.text'), {'2.5'; '2.0b5'; 'abc123'});
        end

        function testAProgramWithNoVersionHasNoVersionAssertion(testCase)
            imp = fixture();
            imp.programs(2).version = '';
            rows = ndi.fun.probe.import.kilosort.v2Rows(imp);
            sw = partWith(rows.entities, 'entity_type', 'IAO:0000010');
            testCase.verifyEqual(column(sw, 'local_identifier', 2), {'Phy'});
            ver = partWith(rows.statements, 'variable', 'IAO:0000129');
            testCase.verifyEqual(column(ver, 'entity'), {'Kilosort@2.5'; ...
                'ndi.fun.probe.import.kilosort.probe@abc123'});
        end

        function testEveryStatementNamesThePipeline(testCase)
            rows = ndi.fun.probe.import.kilosort.v2Rows(fixture());
            pipeline = 'Kilosort@2.5 > Phy@2.0b5 > ndi.fun.probe.import.kilosort.probe@abc123';
            n = 0;
            for k = 1:numel(rows.statements)
                p = rows.statements{k};
                if strcmp(p.spec.fixed(strcmp({p.spec.fixed.path}, 'variable')).value.node, 'IAO:0000129')
                    continue;   % a program's version is about the program
                end
                testCase.verifyEqual(unique(column(p, 'software')), {pipeline}, ...
                    'one software_id, the pipeline ([pipeline is a software entity])');
                n = n + size(p.rows.cells, 1);
            end
            testCase.verifyEqual(n, 1 + 2 * 3 + 1 + 2 * 2, ...
                'the run, three calculations per unit, one waveform, two trains per unit');
        end

        function testTheSortingRunIsACalculationAboutTheProbe(testCase)
            [rows, out] = ndi.fun.probe.import.kilosort.v2Rows(fixture());
            run = partWith(rows.statements, 'variable', 'OBI:0000648');
            testCase.assertNotEmpty(run);
            testCase.verifyEqual(run.spec.className, 'calculation');
            testCase.verifyEqual(run.spec.valueKind, 'label');
            testCase.verifyEqual(column(run, '@row'), {out.run_label});
            testCase.verifyEqual(column(run, 'entity_id'), {'probe_id_1'});
            testCase.verifyEqual(column(run, 'method.term.node'), {'wikidata:Q2003571'});
            testCase.verifyEqual(column(run, '@location'), {'/data/kilosort/ctx_-_1/kilosort_output/spike_clusters.npy'});
            testCase.verifyEqual(column(run, '@hash_algorithm'), {'MD5'}, 'the writer computes the checksum');
            testCase.verifyEqual(column(run, 'input_id'), {'rec_1'}, '[sorter input]: the recordings');
            testCase.verifyEqual(run.sheets.name, 'input_id');
            testCase.verifyEqual(run.sheets.cells, {out.run_label, 2, 'rec_2'});
            testCase.verifyFalse(any(strcmp(run.rows.columns, 'frame')), ...
                'its time comes from its inputs');
        end

        function testARunWithNoRecordingsIsFramedByTheEpochs(testCase)
            imp = fixture();
            imp.recording_ids = {};
            [rows, out] = ndi.fun.probe.import.kilosort.v2Rows(imp);
            run = partWith(rows.statements, 'variable', 'OBI:0000648');
            testCase.verifyFalse(any(strcmp(run.rows.columns, 'input_id')));
            testCase.verifyEqual(column(run, 'frame'), {'epoch_a'});
            testCase.verifyEqual(column(run, 'frame_session'), {'ses_1'});
            testCase.verifyEqual(column(run, 'time_reference.origin_relation.node'), {'RO:0002092'});
            testCase.verifyEqual(run.sheets.name, 'frame_id');
            testCase.verifyEqual(run.sheets.cells, {out.run_label, 2, 'epoch_b', 'ses_1'});
        end

        function testUnitsAreCellsOrGroupsDerivedFromTheProbe(testCase)
            [rows, out] = ndi.fun.probe.import.kilosort.v2Rows(fixture());
            testCase.verifyEqual(out.counts.units, 2);
            cel = partWith(rows.entities, 'entity_type', 'CL:0000000');
            testCase.verifyEqual(column(cel, 'local_identifier'), {'ctx_1_3 | 1'});
            testCase.verifyEqual(column(cel, 'name'), {'ctx_1_3'});
            testCase.verifyEqual(column(cel, 'session'), {'ses_1'});
            grp = partWith(rows.entities, 'entity_type', 'NCIT:C43359');
            testCase.verifyEqual(column(grp, 'local_identifier'), {'ctx_1_7 | 1'});
            pin = partWith(rows.relations, 'relation', 'RO:0000056');
            testCase.verifyEqual(column(pin, 'child'), {'ctx_1_7 | 1'}, ...
                'only the group needs its own participates in');
            testCase.verifyEqual(column(pin, 'parent'), {'ses_1'});
            der = partWith(rows.relations, 'relation', 'prov:wasDerivedFrom');
            testCase.verifyEqual(column(der, 'child'), {'ctx_1_3 | 1'; 'ctx_1_7 | 1'});
            testCase.verifyEqual(unique(column(der, 'parent_id')), {'probe_id_1'});
        end

        function testUnitCalculationsNameTheRun(testCase)
            [rows, out] = ndi.fun.probe.import.kilosort.v2Rows(fixture());
            ref = ['@run:' out.run_label];
            idx = partWith(rows.statements, 'variable', 'AFO:AFR_0003339');
            testCase.verifyEqual(column(idx, 'label.label'), {'3'; '7'});
            testCase.verifyEqual(unique(column(idx, 'input_id')), {ref});
            qlab = partWithKind(rows.statements, 'EMPTY:0000446', 'label');
            testCase.verifyEqual(column(qlab, 'label.label'), {'good'; 'mua'});
            qnum = partWithKind(rows.statements, 'EMPTY:0000446', 'score');
            testCase.verifyEqual(cell2mat(column(qnum, 'score.score')), [1; 4]);
            wave = partWith(rows.statements, 'variable', 'EMPTY:0000447');
            testCase.verifyEqual(column(wave, 'entity'), {'ctx_1_3 | 1'}, 'only the unit with a waveform');
            testCase.verifyEqual(column(wave, 'method.term.node'), {'NCIT:C53319'});
            d = column(wave, '@data');
            testCase.verifyEqual(d{1}.values, [1 2; 3 4; 5 6]);
            testCase.verifyEqual(out.counts.unit_calculations, 7);
        end

        function testOneSpikeTrainPerEpoch(testCase)
            [rows, out] = ndi.fun.probe.import.kilosort.v2Rows(fixture());
            tr = partWith(rows.statements, 'variable', 'GO:0001508');
            testCase.verifyEqual(tr.spec.className, 'observation');
            testCase.verifyEqual(tr.spec.valueKind, 'time');
            testCase.verifyEqual(out.counts.spike_trains, 4);
            testCase.verifyEqual(column(tr, 'frame'), {'epoch_a'; 'epoch_b'; 'epoch_a'; 'epoch_b'});
            testCase.verifyEqual(cell2mat(column(tr, 'time_reference.value.start.seconds')), [0; 0; 0; 0]);
            testCase.verifyEqual(cell2mat(column(tr, 'time_reference.value.end.seconds')), [10; 20; 10; 20]);
            testCase.verifyEqual(unique(column(tr, 'instrument_id')), {'probe_id_1'});
            testCase.verifyEqual(unique(column(tr, '@file_name')), {'epoch_binary_data.vhsb'}, ...
                'the name ndi.element.timeseries/readtimeseries reads');
            testCase.verifyEqual(column(tr, '@file'), {'a3.vhsb'; 'b3.vhsb'; 'a7.vhsb'; 'b7.vhsb'});
        end

        function testEveryColumnIsATemplateColumn(testCase)
            rows = ndi.fun.probe.import.kilosort.v2Rows(fixture());
            items = [rows.entities, rows.relations, rows.statements];
            imp = fixture();
            imp.recording_ids = {};
            other = ndi.fun.probe.import.kilosort.v2Rows(imp);
            items = [items, other.statements];
            for k = 1:numel(items)
                spec = items{k}.spec;
                main = {spec.main.path};
                for c = items{k}.rows.columns
                    if startsWith(c{1}, '@')
                        continue;   % a control column
                    end
                    testCase.verifyTrue(any(strcmp(main, c{1})), ...
                        sprintf('%s is a column of the %s template', c{1}, spec.className));
                end
                if isfield(items{k}, 'sheets')
                    for s = 1:numel(items{k}.sheets)
                        sh = items{k}.sheets(s);
                        at = find(strcmp({spec.lists.name}, sh.name), 1);
                        testCase.assertNotEmpty(at, sprintf('%s is a list sheet of the template', sh.name));
                        cols = {spec.lists(at).columns.path};
                        for c = sh.columns
                            if startsWith(c{1}, '@'); continue; end
                            testCase.verifyTrue(any(strcmp(cols, c{1})), ...
                                sprintf('%s is a column of list sheet %s', c{1}, sh.name));
                        end
                    end
                end
            end
        end

        function testRefusals(testCase)
            imp = fixture();
            imp.programs = imp.programs([]);
            testCase.verifyError(@() ndi.fun.probe.import.kilosort.v2Rows(imp), ...
                'ndi:fun:probe:import:kilosort:v2Rows:noPrograms');
            imp = fixture();
            imp.units(1).train_files = {'a3.vhsb'};
            testCase.verifyError(@() ndi.fun.probe.import.kilosort.v2Rows(imp), ...
                'ndi:fun:probe:import:kilosort:v2Rows:trainCount');
            imp = fixture();
            imp.programs(3).name = 'Kilosort';
            imp.programs(3).version = '2.5';
            testCase.verifyError(@() ndi.fun.probe.import.kilosort.v2Rows(imp), ...
                'ndi:fun:probe:import:kilosort:v2Rows:repeatedProgram');
            imp = fixture();
            imp.session = '';
            testCase.verifyError(@() ndi.fun.probe.import.kilosort.v2Rows(imp), ...
                'ndi:fun:probe:import:kilosort:v2Rows:noSession');
        end
    end
end

function imp = fixture()
% one probe, two epochs, a good unit with a mean waveform and a mua unit
% without one; nothing is read from disk
imp = struct();
imp.session = 'ses_1';
imp.probe_id = 'probe_id_1';
imp.epochs = struct('local_identifier', {'epoch_a', 'epoch_b'}, 't0_t1', {[0 10], [0 20]});
imp.recording_ids = {'rec_1', 'rec_2'};
imp.run_file = '/data/kilosort/ctx_-_1/kilosort_output/spike_clusters.npy';
imp.kilosort_directory = 'kilosort/ctx_-_1';
imp.programs = struct('name', {'Kilosort', 'Phy', 'ndi.fun.probe.import.kilosort.probe'}, ...
    'version', {'2.5', '2.0b5', 'abc123'});
imp.pipeline_name = 'Kilosort to Phy to the NDI Kilosort importer';
imp.units = struct('cluster_id', {3, 7}, 'name', {'ctx_1_3', 'ctx_1_7'}, 'reference', {1, 1}, ...
    'label', {'good', 'mua'}, 'quality_number', {1, 4}, ...
    'mean_waveform', {[1 2; 3 4; 5 6], []}, 'waveform_times', {[-0.0001; 0; 0.0001], []}, ...
    'train_files', {{'a3.vhsb', 'b3.vhsb'}, {'a7.vhsb', 'b7.vhsb'}});
end

function p = partWith(items, what, node)
% the part whose spec fixes WHAT (entity_type, relation, variable) to NODE
p = [];
for k = 1:numel(items)
    spec = items{k}.spec;
    at = find(strcmp({spec.fixed.path}, what), 1);
    if ~isempty(at) && strcmp(spec.fixed(at).value.node, node)
        p = items{k};
        return;
    end
end
end

function p = partWithKind(items, node, kind)
% the statement part of variable NODE and value kind KIND
p = [];
for k = 1:numel(items)
    spec = items{k}.spec;
    at = find(strcmp({spec.fixed.path}, 'variable'), 1);
    if ~isempty(at) && strcmp(spec.fixed(at).value.node, node) && strcmp(spec.valueKind, kind)
        p = items{k};
        return;
    end
end
end

function v = column(p, name, which)
at = find(strcmp(p.rows.columns, name), 1);
assert(~isempty(at), 'no column %s', name);
v = p.rows.cells(:, at);
if nargin > 2
    v = v(which);
end
end
