classdef TestWriterMakers < matlab.unittest.TestCase
%TESTWRITERMAKERS NDI's v2 probe and epoch makers, written by the v2 writer.
%
%   ndi.v2.writer.probeParts and ndi.v2.writer.epochParts give a new probe
%   and a new recording epoch as the rows of one ndi.v2.batch call ([the
%   makers are row builders], Jess Haley, 2026-12-31; [ingest writes v2
%   directly], 2026-11-17; VH-Lab/NDI-matlab#1264), named by
%   ndi.v2.writer.nameEntities and ndi.v2.writer.nameTimes. Written into a
%   did2.database.sqlitedb, they are the shape migration writes:
%     - the probe, a device entity with its "Equipment Type" assertion;
%     - the epoch, its time "during the epoch" under the id migration gives
%       it (did2.convert.epochDuringTime), and its device-clock time;
%     - one recording observation per probe, timed by "during the epoch",
%       whose files are one opaque_body each, by location, SHARED by the
%       epoch's observations ([epoch files as data bodies], Jess Haley,
%       2026-10-21: "shared by the electrodes recorded in it");
%   and a re-run changes nothing.
%
%   Filtered when mksqlite, did2.build, the commit log, a v2 schema with
%   `entity`, or did2.convert.recordingModality (DID-matlab #780) is missing.

    properties
        Db
        Dir
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log (DID-matlab claude/v2-writer)');
            testCase.assumeTrue(~isempty(which('did2.convert.recordingModality')), ...
                'did2.convert.recordingModality is not on the path (DID-matlab #780)');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods (TestMethodSetup)
        function openDb(testCase)
            d = tempname;
            mkdir(d);
            testCase.Dir = d;
            testCase.Db = did2.database.sqlitedb(fullfile(d, 'makers.sqlite'));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() testCase.Db.close());
        end
    end

    methods (Test)
        function testAProbeIsADeviceWithItsKind(testCase)
            db = testCase.Db;
            testCase.seed();
            rows = ndi.v2.writer.probeParts(testCase.probes());
            r = ndi.v2.batch(db, rows, 'By', 'tester');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            dev = r.per_row(strcmp({r.per_row.part}, 'entities'));
            testCase.verifyNumElements(dev, 2);
            b = db.get(dev(1).id).toStruct();
            testCase.verifyEqual(char(b.local_identifier), 'ctx | 1');
            testCase.verifyEqual(char(b.name), 'ctx');
            kind = r.per_row(strcmp({r.per_row.part}, 'statements'));
            k = db.get(kind(1).id).toStruct();
            testCase.verifyEqual(edgeIds(k, 'entity_id'), {dev(1).id}, 'the kind is about the probe');
            testCase.verifyEqual(char(k.variable.node), 'NCIT:C178920');
            % the same probe again changes nothing
            n = numel(db.commits());
            r = ndi.v2.batch(db, rows, 'By', 'tester');
            testCase.verifyEqual(r.outcomes.unchanged, numel(r.per_row));
            testCase.verifyNumElements(db.commits(), n);
        end

        function testAnEpochIsWrittenAsMigrationWritesIt(testCase)
            db = testCase.Db;
            rig = testCase.seed();
            ndi.v2.batch(db, ndi.v2.writer.probeParts(testCase.probes()), 'By', 'tester');
            files = testCase.epochFiles();
            [rows, rep] = ndi.v2.writer.epochParts(testCase.epoch(rig, files));
            testCase.verifyEmpty(rep.refusals);
            testCase.verifyEqual(rep.recordings, 2);
            rows = ndi.v2.writer.nameTimes(db, ndi.v2.writer.nameEntities(db, rows));
            r = ndi.v2.batch(db, rows, 'By', 'tester');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            ep = r.per_row(strcmp({r.per_row.part}, 'entities'));
            epochId = ep(1).id;
            % "during the epoch" has migration's id
            during = did2.convert.epochDuringTime(epochId, '');
            duringId = char(did2.document.idOf(during));
            testCase.verifyFalse(isempty(db.get(duringId)), 'the epoch''s time with no reading');
            % one observation per probe, timed by it, holding the files
            obs = r.per_row(startsWith({r.per_row.part}, 'statements'));
            testCase.verifyNumElements(obs, 2);
            for k = 1:numel(obs)
                o = db.get(obs(k).id).toStruct();
                testCase.verifyEqual(edgeIds(o, 'time_reference_id'), {duringId});
                testCase.verifyEqual(edgeIds(o, 'acquisition_system_id'), {rig});
                testCase.verifyTrue(logical(o.external));
            end
            bodies = db.allIds();
            % one opaque_body per file, shared by both observations
            located = {};
            for k = 1:numel(bodies)
                b = db.get(bodies{k}).toStruct();
                if strcmp(b.document_class.class_name, 'opaque_body')
                    located{end+1} = bodies{k}; %#ok<AGROW>
                end
            end
            testCase.verifyNumElements(located, numel(files), 'one body per file');
            for k = 1:numel(located)
                b = db.get(located{k}).toStruct();
                testCase.verifyEqual(sort(edgeIds(b, 'owner_id')), sort({obs.id}), ...
                    'every observation of the epoch owns it');
                L = b.files.file_info(1).locations(1);
                testCase.verifyFalse(logical(L.ingest), 'recorded where it is');
            end
            % the same epoch again changes nothing
            n = numel(db.commits());
            rows = ndi.v2.writer.epochParts(testCase.epoch(rig, files));
            rows = ndi.v2.writer.nameTimes(db, ndi.v2.writer.nameEntities(db, rows));
            r = ndi.v2.batch(db, rows, 'By', 'tester');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.unchanged, numel(r.per_row));
            testCase.verifyNumElements(db.commits(), n);
        end

        function testAListedFileThatIsNotThereIsRefused(testCase)
            db = testCase.Db;
            rig = testCase.seed();
            ndi.v2.batch(db, ndi.v2.writer.probeParts(testCase.probes()), 'By', 'tester');
            files = testCase.epochFiles();
            files{end+1} = fullfile(testCase.Dir, 'absent.rhd');
            rows = ndi.v2.writer.epochParts(testCase.epoch(rig, files));
            rows = ndi.v2.writer.nameTimes(db, ndi.v2.writer.nameEntities(db, rows));
            n = db.count();
            r = ndi.v2.batch(db, rows, 'By', 'tester');
            testCase.verifyFalse(r.committed);
            testCase.verifyTrue(any(strcmp({r.refusals.code}, 'missing file')));
            testCase.verifyEqual(db.count(), n, 'nothing is committed');
        end
    end

    methods
        function rig = seed(testCase)
            % a session, a mouse and the session's rig device
            db = testCase.Db;
            r = ndi.v2.batch(db, struct('entities', {{ ...
                item(ndi.v2.writer.kindSpec('entity', 'Session'), {'local_identifier'}, {'day_1'}), ...
                item(ndi.v2.writer.kindSpec('entity', 'organism'), {'local_identifier'}, {'mouse_0001'}), ...
                item(ndi.v2.writer.kindSpec('entity', 'device'), {'local_identifier', 'session'}, ...
                    {'rig_1', 'day_1'})}}), 'By', 'tester');
            testCase.assertEmpty(r.refusals);
            rig = r.per_row(strcmp({r.per_row.part}, 'entities{3}')).id;
        end

        function p = probes(~)
            p = struct('session', {'day_1', 'day_1'}, 'name', {'ctx', 'hpc'}, 'reference', {1, 1}, ...
                'type', {'n-trode', 'n-trode'});
        end

        function f = epochFiles(testCase)
            f = {fullfile(testCase.Dir, 't00001.rhd'), fullfile(testCase.Dir, 't00001.epochprobemap')};
            for k = 1:numel(f)
                fid = fopen(f{k}, 'w');
                fwrite(fid, sprintf('file %d', k), 'char');
                fclose(fid);
            end
        end

        function e = epoch(~, rig, files)
            e = struct('session', 'day_1', 'epoch', 't00001', 'rig_id', rig, ...
                'times', struct('clock', 'dev_local_time', 't0', 0, 't1', 12.5), ...
                'files', struct('path', files, 'format', repmat({'TIFF'}, size(files))), ...
                'probes', struct('probe', {'ctx | 1', 'hpc | 1'}, 'type', {'n-trode', 'n-trode'}, ...
                    'subject', {'mouse_0001', 'mouse_0001'}));
        end
    end
end

function it = item(spec, cols, cells)
it = struct('spec', spec, 'rows', struct('name', 'main', 'columns', {cols}, 'cells', {cells}), ...
    'sheets', []);
end

function ids = edgeIds(b, name)
ids = {};
d = b.depends_on;
if iscell(d), d = [d{:}]; end
for k = 1:numel(d)
    if strcmp(char(d(k).name), name)
        if isfield(d(k), 'document_id')
            ids{end+1} = char(d(k).document_id); %#ok<AGROW>
        else
            ids{end+1} = char(d(k).value); %#ok<AGROW>
        end
    end
end
end
