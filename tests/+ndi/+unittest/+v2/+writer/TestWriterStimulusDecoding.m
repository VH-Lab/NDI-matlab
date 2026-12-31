classdef TestWriterStimulusDecoding < matlab.unittest.TestCase
%TESTWRITERSTIMULUSDECODING The stimulus decoding step writes the decided stimulus shapes after the epochs.
%
%   [The order of an import's steps] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27):
%   "entity and rig rows; then epochs (sync or from a table); then rows
%   naming epochs; then stimulus decoding; then matching rigs". The epochs
%   come from a table ([epochs from a table], the same day). The shapes
%   are the stimulus model's (did-schema docs/plans/did_v2_stimulus_model_plan.md):
%   one `method` per distinct stimulus, one `manipulation` of value kind
%   `item` on the animal, the stimulator its instrument, the trials' times
%   covariates along the presentation dimension; a standalone `item` when
%   no subject is given ([presentation with no subject]); the stimulator's
%   event observations, one per event channel ([presentation setup and
%   events placed] (b)). VH-Lab/NDI-matlab#1537.
%
%   ndi.v2.writer.decodeStimuli, called by ndi.v2.writer.runSession as its
%   'StimulusDecoding' step, against a did2.database.sqlitedb. Filtered
%   when did2.build or a v2 schema with `entity` and `item` is missing, or
%   mksqlite or the commit log is missing. The stimulus parameter sets are
%   the 20211116 grating and blank of
%   ndi.unittest.migrate.TestStimulusPresentationItem.

    properties
        Db
        Session   % day_1's id
        Mouse
        Stimulator
        Epoch     % t00001 of day_1
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'item.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` and `item`');
        end
    end

    methods (TestMethodSetup)
        function freshDatabase(testCase)
            % day_1 and day_2, mouse_0001, stimulator_1 in day_1; no epochs yet
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log (DID-matlab claude/v2-writer)');
            d = tempname;
            mkdir(d);
            testCase.Db = did2.database.sqlitedb(fullfile(d, 'stimulus.sqlite'));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() testCase.Db.close());
            p = entityParts();
            r = ndi.v2.writer.runSession(testCase.Db, p, 'By', 'tester');
            testCase.assertTrue(r.committed);
            ids = {r.steps(1).report.per_row.id};
            testCase.Session = ids{1};      % day_1, the first row
            testCase.Mouse = ids{3};
            testCase.Stimulator = ids{4};
        end
    end

    methods (Test)
        function testDecodingRunsAfterTheEpochsAndWritesTheDecidedShapes(testCase)
            rec = testCase.record();
            r = testCase.runImport(@(ep) onEpoch(ep, 't00001', rec));
            testCase.verifyEqual({r.steps.status}, {'committed', 'committed', 'nothing to do', ...
                'committed', 'nothing to do'}, 'decoding is its own commit, after the epochs');
            log = testCase.Db.commits();
            testCase.verifyEqual(log(end).call, 'ndi.v2.writer.decodeStimuli');
            D = r.steps(4).report;
            testCase.verifyEqual(D.epochs, 1, 'the denominator: the session''s epochs');
            testCase.verifyEqual(D.records, 1);
            testCase.verifyEqual(D.decoded, 1);
            testCase.verifyEqual(D.manipulations, 1);
            testCase.verifyEqual(D.standalone_items, 0);
            testCase.verifyEqual(D.methods, 3, 'two gratings and a blank: three distinct stimuli');
            testCase.verifyEmpty(D.not_decoded);
            testCase.verifyEmpty(D.columns_not_written, 'every field of the documents is a column');
            testCase.verifyTrue(D.committed);

            m = testCase.Db.get(D.per_record(1).id).toStruct();
            testCase.verifyEqual(m.document_class.class_name, 'manipulation');
            testCase.verifyEqual(m.variable.node, 'NCIT:C41210', 'the variable Stimulus');
            testCase.verifyEqual(m.method.term.node, 'OBI:0000807', 'presentation of stimulus');
            testCase.verifyEqual(edgesOf(m, 'entity_id'), {testCase.Mouse});
            testCase.verifyEqual(edgesOf(m, 'instrument_id'), {testCase.Stimulator}, 'the stimulator (T7)');
            testCase.verifyEqual(edgesOf(m, 'frame_id'), {testCase.Epoch}, 'anchored to its epoch');
            items = edgesOf(m, 'item_id');
            testCase.assertNumElements(items, 3);
            testCase.verifyEqual(double(m.item.item(:)'), [0 1 2 0 1 2], 'the 0-based playlist');
            % one time covering the run, the trials as offsets from its start
            testCase.verifyEqual(m.time_reference.value.start.seconds, 9.5);
            testCase.verifyEqual(m.time_reference.value.end.seconds, 21.5);
            testCase.verifyEqual(covariate(m, 'EMPTY:0000368'), rec.t.stimon(:)' - 9.5, 'AbsTol', 1e-12);
            testCase.verifyEqual(covariate(m, 'EMPTY:0000369'), rec.t.stimoff(:)' - 9.5, 'AbsTol', 1e-12);
            testCase.verifyEqual(covariate(m, 'EMPTY:0000579'), rec.t.stimopenclose(:, 1)' - 9.5, ...
                'AbsTol', 1e-12, 'a setup was recorded');
            testCase.verifyEqual(covariate(m, 'EMPTY:0000580'), rec.t.stimopenclose(:, 2)' - 9.5, ...
                'AbsTol', 1e-12);
            % the methods: the stimulus kinds by their terms
            names = cellfun(@(id) methodTermName(testCase.Db.get(id).toStruct()), items, ...
                'UniformOutput', false);
            testCase.verifyEqual(names, {'grating', 'grating', 'blank screen'});
            % each with its node: the writer fills a term given by its name
            % alone from the registry in use (ndi.v2.writer.termCheck)
            nodes = cellfun(@(id) methodTermNode(testCase.Db.get(id).toStruct()), items, ...
                'UniformOutput', false);
            testCase.verifyEqual(nodes, {'EMPTY:0000584', 'EMPTY:0000584', 'EMPTY:0000575'}, ...
                'grating and blank screen, by their registered nodes');
            % the frame events: the stimulator's observation ([presentation
            % setup and events placed] (b); did-schema #718's binding rows)
            testCase.verifyEmpty(D.events_not_written);
            ev = D.event_observations;
            testCase.assertNumElements(ev, 1, 'one event channel: one observation');
            testCase.verifyEqual(ev.channel, 1);
            testCase.verifyEqual(ev.events, 6);
            testCase.verifyEqual(ev.variable, 'display frame time');
            o = testCase.Db.get(ev.id).toStruct();
            testCase.verifyEqual(o.document_class.class_name, 'observation');
            testCase.verifyEqual(o.variable.node, 'EMPTY:0000581', 'display frame time, by its node');
            testCase.verifyEqual(edgesOf(o, 'entity_id'), {testCase.Stimulator}, 'about the stimulator');
            testCase.verifyEqual(edgesOf(o, 'frame_id'), {testCase.Epoch}, 'the presentation''s epoch');
            testCase.verifyEqual(o.time_reference.value.start.seconds, 9.5, 'the presentation''s time');
            testCase.verifyEqual(o.time_reference.value.end.seconds, 21.5);
            testCase.verifyTrue(logical(o.external));
            testCase.verifyEqual(char(o.data_type), 'float64');
            % its sampled_body: the event times as offsets from the time's
            % start, as the onsets are, with each event's trial
            pr = D.run.per_row(strcmp({D.run.per_row.id}, ev.id));
            testCase.assertNumElements(pr, 1);
            bid = pr.documents(~strcmp(pr.documents, ev.id));
            testCase.assertNumElements(bid, 1, 'one body');
            b = testCase.Db.get(bid{1}).toStruct();
            testCase.verifyEqual(b.document_class.class_name, 'sampled_body');
            testCase.verifyEqual(b.dimensions(1).term.node, 'om:Time');
            testCase.verifyEqual(double(b.dimensions(1).n), 6);
            cv = b.covariates;
            if iscell(cv), cv = [cv{:}]; end
            testCase.verifyEqual(cv(1).variable.node, 'OBI:0000807', 'each event''s trial');
            testCase.verifyEqual(double(cv(1).count(:)'), 0:5);
            fid = fopen(testCase.Db.filePath(bid{1}, 'body_data_0'), 'r', 'ieee-le');
            x = fread(fid, Inf, 'double');
            fclose(fid);
            testCase.verifyEqual(x(:)', rec.t.stimon(:)' - 9.5, 'AbsTol', 1e-12);
        end

        function testEventsOnAChannelThatIsNotAFrameOrARefreshAreReported(testCase)
            % a channel other than 1 (display frame) or 2 (display
            % refresh): the decomposition places no event, and the
            % presentation is still written
            rec = testCase.record();
            rec.t.stimevents = {rec.t.stimon, [], rec.t.stimon + 0.1};
            r = testCase.runImport(@(ep) onEpoch(ep, 't00001', rec));
            D = r.steps(4).report;
            testCase.verifyEqual(D.manipulations, 1);
            testCase.verifyEmpty(D.event_observations);
            testCase.assertNumElements(D.events_not_written, 1);
            testCase.verifySubstring(D.events_not_written.reason, 'not placed');
        end

        function testBothEventChannelsAreTwoObservations(testCase)
            rec = testCase.record();
            rec.t.stimevents = {rec.t.stimon, rec.t.stimon + 0.01};
            r = testCase.runImport(@(ep) onEpoch(ep, 't00001', rec));
            D = r.steps(4).report;
            testCase.verifyEmpty(D.refusals);
            testCase.assertNumElements(D.event_observations, 2);
            testCase.verifyEqual(sort([D.event_observations.channel]), [1 2]);
            nodes = cellfun(@(id) char(testCase.Db.get(id).toStruct().variable.node), ...
                {D.event_observations.id}, 'UniformOutput', false);
            testCase.verifyEqual(sort(nodes), {'EMPTY:0000581', 'EMPTY:0000582'});
        end

        function testARerunOfTheSameRecordsWritesNothingNew(testCase)
            rec = testCase.record();
            reader = @(ep) onEpoch(ep, 't00001', rec);
            r = testCase.runImport(reader);
            first = r.steps(4).report;
            again = ndi.v2.writer.decodeStimuli(testCase.Db, testCase.Session, 'Reader', reader, ...
                'By', 'tester');
            testCase.verifyEmpty(again.refusals);
            testCase.verifyEqual(again.run.outcomes.create, 0, 'found again by their keys');
            testCase.verifyEqual(again.per_record(1).id, first.per_record(1).id);
            testCase.verifyEqual({again.event_observations.id}, {first.event_observations.id}, ...
                'the event observation is found again too');
        end

        function testNoSubjectIsAStandaloneItem(testCase)
            rec = testCase.record();
            rec.subjects = {};
            r = testCase.runImport(@(ep) onEpoch(ep, 't00001', rec));
            D = r.steps(4).report;
            testCase.verifyEqual(D.manipulations, 0);
            testCase.verifyEqual(D.standalone_items, 1);
            b = testCase.Db.get(D.per_record(1).id).toStruct();
            testCase.verifyEqual(b.document_class.class_name, 'item', ...
                '[presentation with no subject]: what was shown, with no manipulation');
            testCase.verifyNumElements(edgesOf(b, 'item_id'), 3);
            testCase.verifyEqual(double(b.item.item(:)'), [0 1 2 0 1 2]);
            testCase.verifyEqual(covariate(b, 'EMPTY:0000368'), rec.t.stimon(:)', ...
                'an item has no time: its readings are kept');
            testCase.verifyEmpty(D.event_observations, 'no manipulation and time to place them on');
            testCase.assertNumElements(D.events_not_written, 1);
            testCase.verifySubstring(D.events_not_written.reason, 'not placed');
        end

        function testARecordThatCannotBeDecodedIsReportedAndNotWritten(testCase)
            good = testCase.record();
            bad = good;
            bad.data.stimid = [1 4 1 4 1 4];   % a stimulus the record does not list
            utc = good;
            utc.clocktype = 'utc';
            r = testCase.runImport(@(ep) onEpoch(ep, 't00001', [good, bad, utc]));
            testCase.verifyEqual(r.steps(4).status, 'committed', 'the records that decode commit');
            D = r.steps(4).report;
            testCase.verifyEqual(D.records, 3);
            testCase.verifyEqual(D.decoded, 1);
            testCase.verifyEqual(D.manipulations, 1);
            testCase.assertNumElements(D.not_decoded, 2);
            testCase.verifyEqual([D.not_decoded.index], [2 3]);
            testCase.verifySubstring(D.not_decoded(1).reason, 'carry-083');
            testCase.verifySubstring(D.not_decoded(2).reason, 'dev_local_time');
            testCase.verifyEqual(D.not_decoded(1).epoch_name, 't00001');
            testCase.verifyEqual({D.per_record.outcome}, {'decoded', 'not decoded', 'not decoded'});
        end

        function testASessionWithNoEpochsHasNothingToDecode(testCase)
            calls = containers.Map('KeyType', 'char', 'ValueType', 'double');
            calls('n') = 0;
            hook = @(w, s) ndi.v2.writer.decodeStimuli(w, s, 'Reader', @(ep) counted(calls), ...
                'By', 'tester');
            r = ndi.v2.writer.runSession(testCase.Db, entityParts(), 'Session', testCase.Session, ...
                'StimulusDecoding', hook, 'By', 'tester');
            testCase.verifyEqual(r.steps(4).status, 'nothing to do');
            testCase.verifyEqual(r.steps(4).report.epochs, 0);
            testCase.verifyEqual(calls('n'), 0, 'the reader is asked once per epoch');
            testCase.verifyError(@() ndi.v2.writer.decodeStimuli(testCase.Db, testCase.Session), ...
                'ndi:v2:writer:noReader');
        end
    end

    methods
        function r = runImport(testCase, reader)
            % the session's import with an epoch table and the decoding step
            hook = @(w, s) ndi.v2.writer.decodeStimuli(w, s, 'Reader', reader, 'By', 'tester');
            r = ndi.v2.writer.runSession(testCase.Db, [entityParts(), epochTable()], ...
                'Session', testCase.Session, 'StimulusDecoding', hook, 'By', 'tester');
            testCase.assertEqual(r.steps(2).status, 'committed', 'the epoch table');
            testCase.Epoch = r.steps(2).report.per_row(1).id;
        end

        function rec = record(testCase)
            % one presentation in t00001: two gratings and a blank, twice;
            % a setup 0.5 s before each onset and a shutdown 0.5 s after
            % each offset; one display frame event at each onset
            on = 10:2:20;
            off = on + 1;
            rec = struct();
            rec.data = struct('stimid', [1 2 3 1 2 3], ...
                'parameters', {{gratingParameters(0), gratingParameters(90), blankParameters()}});
            rec.t = struct('stimon', on, 'stimoff', off, 'stimopenclose', [on(:) - 0.5, off(:) + 0.5], ...
                'stimevents', {{on}});
            rec.clocktype = 'dev_local_time';
            rec.stimulator = testCase.Stimulator;
            rec.subjects = {testCase.Mouse};
            rec.rig = '';
        end
    end
end

function recs = onEpoch(ep, name, recs)
% the reader: these records in the epoch NAME, none elsewhere
if ~strcmp(ep.local_identifier, name)
    recs = struct([]);
end
end

function recs = counted(calls)
calls('n') = calls('n') + 1;
recs = struct([]);
end

function p = entityParts()
p = [part('sessions', ndi.v2.writer.kindSpec('entity', 'Session'), ...
        sheet('main', {'local_identifier', 'name'}, {'day_1', 'Day 1'; 'day_2', 'Day 2'})), ...
     part('mice', ndi.v2.writer.kindSpec('entity', 'organism'), ...
        sheet('main', {'local_identifier'}, {'mouse_0001'})), ...
     part('stimulators', ndi.v2.writer.kindSpec('entity', 'device'), ...
        sheet('main', {'local_identifier', 'session'}, {'stimulator_1', 'day_1'}))];
end

function p = epochTable()
p = part('epochs', ndi.v2.writer.kindSpec('entity', 'recording epoch'), ...
    sheet('main', {'local_identifier', 'session'}, {'t00001', 'day_1'}));
end

function p = gratingParameters(angle)
% the 24-key periodic grating of 20211116 (TestStimulusPresentationItem gratingStim)
p = struct( ...
    'imageType', 2, 'animType', 4, 'flickerType', 0, ...
    'angle', angle, ...
    'chromhigh', [255 255 255], 'chromlow', [0 0 0], ...
    'sFrequency', 0.04, 'sPhaseShift', 0, 'distance', 57, ...
    'tFrequency', 0.5, 'barWidth', 0.5, ...
    'rect', [0 0 800 600], 'nCycles', 1, 'contrast', 1, ...
    'background', 0.5, 'backdrop', 0.5, 'barColor', 1, ...
    'nSmoothPixels', 2, 'fixedDur', 0, 'windowShape', 0, 'loops', 0, ...
    'dispprefs', {{'BGposttime', 3}}, ...
    'phaseSteps', [], 'phaseSequence', []);
end

function p = blankParameters()
% the 11-key blank of 20211116 (TestStimulusPresentationItem blankStim)
p = struct( ...
    'BG', [127.5 127.5 127.5], 'dist', 1, 'values', [127.5 127.5 127.5], ...
    'rect', [0 0 1 1], 'angle', 0, 'pixSize', [1 1], 'N', 1, 'fps', 0.5, ...
    'randState', [0.8301061479240671 0.6704957765200832 0.08449867537860833], ...
    'dispprefs', {{'BGpretime', 0, 'BGposttime', 3}}, ...
    'isblank', 1);
end

function v = covariate(b, node)
% the numbers of the covariate whose variable is NODE
v = [];
c = b.covariates;
if iscell(c)
    c = [c{:}];
end
for k = 1:numel(c)
    if strcmp(char(c(k).variable.node), node)
        v = double(c(k).numeric(:)');
    end
end
end

function n = methodTermName(b)
n = '';
if isfield(b, 'term') && isstruct(b.term)
    n = char(b.term.name);
end
end

function n = methodTermNode(b)
n = '';
if isfield(b, 'term') && isstruct(b.term) && isfield(b.term, 'node')
    n = char(b.term.node);
end
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, rows)
p = struct('label', label, 'spec', spec, 'rows', rows, 'sheets', []);
end

function ids = edgesOf(b, name)
% every target of edge NAME of body B, in the order the body holds them
ids = {};
d = b.depends_on;
if iscell(d)
    d = [d{:}];
end
for k = 1:numel(d)
    if strcmp(char(d(k).name), name)
        ids{end+1} = char(d(k).document_id); %#ok<AGROW>
    end
end
end
