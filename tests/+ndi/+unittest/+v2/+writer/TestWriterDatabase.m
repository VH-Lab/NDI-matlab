classdef TestWriterDatabase < matlab.unittest.TestCase
%TESTWRITERDATABASE The v2 batch writer against a real did2 database.
%
%   ndi.entity.create / preview / retract, ndi.relation.create and
%   ndi.v2.batch write into a did2.database.sqlitedb (a WHERE the writer
%   accepts as it accepts a dataset or session) with one commitBatch, and
%   every commit is in the database's commit log ([every write records its
%   provenance], Jess Haley, 2026-12-21; DID-matlab claude/v2-writer).
%   Builds part of Jess Haley's [v2 writer design] (2026-12-18).
%
%   A staged term (spec section 10) goes on the database's staged-term list
%   in the commit that writes it, is submitted by ndi.v2.suggestTerms, keeps
%   a release refused, and ndi.v2.resolveStagedTerms writes its documents
%   again with the registered node. A staged binding a row uses records
%   that row's document as its user, holds a release while open, and
%   ndi.v2.resolveStagedBindings resolves it once the binding registry
%   admits it ([adding a value to a fixed list is a widening]).
%
%   Filtered when mksqlite, did2.build, the commit log (DID-matlab
%   claude/v2-writer) or a v2 schema with `entity` is missing; the staged-term
%   case also when the database keeps no staged-term list (DID-matlab
%   claude/writer-staged-terms).

    properties
        Db
        File
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log (DID-matlab claude/v2-writer)');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods
        function f = threeInputs(testCase)
            % the files of one import: its rows, a mapping table and the
            % reshaping configuration
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
            f = {fullfile(d, 'mice.csv'), fullfile(d, 'probe_map.tsv'), fullfile(d, 'reshape.json')};
            writeBytes(f{1}, sprintf('local_identifier\nmouse_0001\nmouse_0002\n'));
            writeBytes(f{2}, sprintf('probe\tchannel\nshank1\t1\n'));
            writeBytes(f{3}, '{"lab": "example", "sheet": "mice"}');
        end
    end

    methods (TestMethodSetup)
        function openDb(testCase)
            d = tempname;
            mkdir(d);
            testCase.File = fullfile(d, 'writer.sqlite');
            testCase.Db = did2.database.sqlitedb(testCase.File);
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() testCase.Db.close());
        end
    end

    methods (Test)
        function testEntitiesAreWrittenOnceAndVersionedWithTheirCommit(testCase)
            db = testCase.Db;
            mice = struct('at_row', {'m1', 'm2', 'm3'}, ...
                'local_identifier', {'mouse_0001', 'mouse_0002', 'mouse_0003'}, ...
                'name', {'Mouse 1', 'Mouse 2', 'Mouse 3'}, 'notes', {'', 'ear tag lost on day 3', ''});
            r = ndi.entity.preview(db, mice, 'Type', 'organism');
            testCase.verifyEqual(r.outcomes.create, 3);
            testCase.verifyFalse(r.committed);
            testCase.verifyEqual(db.count(), 0, 'a preview writes nothing');
            r = ndi.entity.create(db, mice, 'Type', 'organism', 'By', 'tester');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(db.count(), 3);
            log = db.commits();
            testCase.verifyNumElements(log, 1);
            testCase.verifyEqual(log(1).software, 'NDI-matlab');
            testCase.verifyEqual(log(1).call, 'ndi.entity.create');
            testCase.verifyEqual(log(1).by, 'tester');
            testCase.verifyEqual(log(1).versions, 3);
            testCase.verifyEqual(log(1).commit_id, r.commit_id);
            % a re-run writes nothing, and records no commit
            r = ndi.entity.create(db, mice, 'Type', 'organism');
            testCase.verifyEqual(r.outcomes.unchanged, 3);
            testCase.verifyNumElements(db.commits(), 1);
            % a changed note is a new version of the same id, with its commit
            mice(2).notes = 'ear tag replaced';
            r = ndi.entity.create(db, mice, 'Type', 'organism', 'Reason', 'corrected note');
            testCase.verifyEqual(r.outcomes.new_version, 1);
            id = r.per_row(2).id;
            testCase.verifyEqual(db.currentVersion(id), 2);
            h = db.history(id);
            testCase.verifyEqual({h.commit_id}, {db.commits().commit_id});
            testCase.verifyEqual(db.get(id).get('notes'), 'ear tag replaced');
        end

        function testTheWriterSettingIsWhoWrites(testCase)
            % [the writer's name is a setting] (did-schema
            % did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27):
            % Writer.By (ndi.preferences), a name or an ORCID iD, empty
            % until it is filled in; a write records it unless the call
            % names another (By). The setting is restored afterwards.
            prior = ndi.preferences.get('Writer.By');
            testCase.addTeardown(@() ndi.preferences.set('Writer.By', prior));
            db = testCase.Db;
            items = ndi.preferences.list();
            item = items(strcmp({items.Category}, 'Writer') & strcmp({items.Name}, 'By'));
            testCase.verifyNumElements(item, 1);
            testCase.verifyEqual(string(item.DefaultValue), "", 'empty until it is filled in');
            % the default: no one is recorded
            ndi.preferences.reset('Writer.By');
            ctx = ndi.v2.writer.context(db);
            testCase.verifyEmpty(ctx.by);
            r = ndi.entity.create(db, struct('local_identifier', 'mouse_0011'), 'Type', 'organism');
            testCase.verifyTrue(r.committed);
            testCase.verifyEmpty(commitOf(db, r).by);
            % set: every write records it, in the commit log, and in a new
            % version's `by` (did2.database.sqlitedb stamps version_by on an
            % update or retraction only; a version 1 has the commit's)
            orcid = '0000-0002-1825-0097';
            ndi.preferences.set('Writer.By', string(orcid));
            ctx = ndi.v2.writer.context(db);
            testCase.verifyEqual(ctx.by, orcid);
            mouse = struct('local_identifier', 'mouse_0012', 'notes', '');
            r = ndi.entity.create(db, mouse, 'Type', 'organism');
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(commitOf(db, r).by, orcid);
            id = r.per_row(1).id;
            mouse.notes = 'ear tag lost';
            r = ndi.entity.create(db, mouse, 'Type', 'organism', 'Reason', 'note');
            testCase.verifyEqual(r.outcomes.new_version, 1);
            testCase.verifyEqual(commitOf(db, r).by, orcid);
            h = db.history(id);
            testCase.verifyEqual(h(end).version, 2);
            testCase.verifyEqual(h(end).by, orcid);
            % a call's By wins over the setting, in the commit and the version
            r = ndi.entity.create(db, struct('local_identifier', 'mouse_0013'), 'Type', 'organism', ...
                'By', 'tester');
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(commitOf(db, r).by, 'tester');
            mouse.notes = 'ear tag replaced';
            r = ndi.entity.create(db, mouse, 'Type', 'organism', 'Reason', 'note', 'By', 'tester');
            testCase.verifyEqual(r.outcomes.new_version, 1);
            testCase.verifyEqual(commitOf(db, r).by, 'tester');
            h = db.history(id);
            testCase.verifyEqual(h(end).version, 3);
            testCase.verifyEqual(h(end).by, 'tester');
        end

        function testTheInputFileIsInTheCommitLog(testCase)
            f = [tempname '.csv'];
            fid = fopen(f, 'w'); fprintf(fid, 'local_identifier\nmouse_0009\n'); fclose(fid);
            testCase.addTeardown(@() delete(f));
            r = ndi.entity.create(testCase.Db, struct('local_identifier', 'mouse_0009'), ...
                'Type', 'organism', 'InputFile', f);
            testCase.verifyTrue(r.committed);
            log = testCase.Db.commits();
            [~, n, e] = fileparts(f);
            testCase.verifyEqual(log(1).input_name, [n e]);
            testCase.verifyEqual(log(1).input_sha256, ndi.v2.writer.sha256hex(f, true));
            % the one-file form is read back as a list of one (VH-Lab/NDI-matlab
            % #1499); its path is in the log only where the log keeps an input
            % list (VH-Lab/DID-matlab#753)
            in = ndi.v2.writer.commitInputs(log(1));
            testCase.verifyNumElements(in, 1);
            testCase.verifyEqual(in.name, [n e]);
            testCase.verifyEqual(in.sha256, ndi.v2.writer.sha256hex(f, true));
            if ismember('inputPath', methods(testCase.Db))
                testCase.verifyEqual(in.path, f);
            else
                testCase.verifyEqual(in.path, '', 'the one-file columns hold no path');
                testCase.verifyEmpty(log(1).notes, 'nothing is written into notes');
            end
            testCase.verifyEqual(r.inputs.path, f, 'the report lists the original path');
            testCase.verifyEqual(r.inputs.sha256, in.sha256);
        end

        function testACommitListsEveryInputFile(testCase)
            % [files belong to the data they hold], [mapping tables travel
            % with the dataset] (Jess Haley, 2026-12-27; VH-Lab/NDI-matlab
            % #1499): the commit's provenance lists every file the rows were
            % made from, each with its name, SHA-256 and original path. The
            % list waits on the commit log keeping one (VH-Lab/DID-matlab
            % #753); until then a write with more than one input is refused
            db = testCase.Db;
            f = testCase.threeInputs();
            mice = struct('local_identifier', {'mouse_0001', 'mouse_0002'});
            r = ndi.entity.preview(db, mice, 'Type', 'organism', 'InputFile', f{1}, ...
                'Inputs', f(2:3));
            testCase.verifyEqual({r.inputs.name}, {'mice.csv', 'probe_map.tsv', 'reshape.json'}, ...
                'a preview lists them');
            testCase.verifyEqual({r.inputs.path}, f);
            testCase.verifyEqual({r.inputs.sha256}, cellfun(@(x) ndi.v2.writer.sha256hex(x, true), f, ...
                'UniformOutput', false));
            testCase.verifyEmpty(db.commits(), 'a preview commits nothing');
            r = ndi.entity.create(db, mice, 'Type', 'organism', 'InputFile', f{1}, 'Inputs', f(2:3));
            if ~ismember('inputPath', methods(db))
                testCase.verifyFalse(r.committed);
                testCase.verifyEqual(r.refusals(1).code, 'no input store');
                testCase.verifySubstring(r.refusals(1).sentence, 'VH-Lab/DID-matlab#753');
                testCase.verifySubstring(r.refusals(1).value, 'probe_map.tsv');
                testCase.verifyEqual(db.count(), 0, 'nothing is committed');
                testCase.verifyEmpty(db.commits());
                return;
            end
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            c = commitOf(db, r);
            in = ndi.v2.writer.commitInputs(c);
            testCase.verifyEqual({in.name}, {'mice.csv', 'probe_map.tsv', 'reshape.json'});
            testCase.verifyEqual({in.path}, f);
            testCase.verifyEqual({in.sha256}, {r.inputs.sha256});
            testCase.verifyEqual(c.input_name, 'mice.csv', 'the first input fills the one-file columns');
            testCase.verifyEqual(c.input_sha256, in(1).sha256);
            % one more organism from the same inputs, given as a struct list
            % with the hashes the script recorded: checked against the bytes
            given = struct('path', f, 'sha256', {in.sha256});
            r = ndi.entity.create(db, struct('local_identifier', 'mouse_0003'), 'Type', 'organism', ...
                'Inputs', given);
            testCase.verifyTrue(r.committed);
            again = ndi.v2.writer.commitInputs(commitOf(db, r));
            testCase.verifyEqual({again.sha256}, {in.sha256});
        end

        function testARerunWithTheSameInputsCommitsNothing(testCase)
            % a write whose rows and inputs are unchanged writes no version,
            % so no commit row ([every write records its provenance]: one
            % row per write that wrote), and is not refused for its inputs
            db = testCase.Db;
            f = testCase.threeInputs();
            first = f;
            if ~ismember('inputPath', methods(db))
                first = f(1);   % one input: what today's commit log records
            end
            mice = struct('local_identifier', {'mouse_0001', 'mouse_0002'});
            r = ndi.entity.create(db, mice, 'Type', 'organism', 'Inputs', first);
            testCase.assertTrue(r.committed);
            n = numel(db.commits());
            r = ndi.entity.create(db, mice, 'Type', 'organism', 'Inputs', first);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.unchanged, 2);
            testCase.verifyEmpty(r.commit_id, 'no commit');
            testCase.verifyNumElements(db.commits(), n);
            % all three inputs, nothing to write: nothing to record either
            r = ndi.entity.create(db, mice, 'Type', 'organism', 'Inputs', f);
            testCase.verifyEmpty(r.refusals, 'a call that writes nothing is not refused for its inputs');
            testCase.verifyEqual(r.outcomes.unchanged, 2);
            testCase.verifyNumElements(db.commits(), n);
            testCase.verifyEqual(numel(r.inputs), 3, 'the inputs are still listed in the report');
        end

        function testAMappingTableTheDatabaseKeeps(testCase)
            % [mapping tables travel with the dataset] (Jess Haley,
            % 2026-12-27): "the database keeps a copy of each, stored by its
            % SHA-256 beside the commit log (not as a v2 document)". An
            % input with copy true is kept by a database with an input store
            % (did2.database.sqlitedb.inputPath, VH-Lab/DID-matlab#753), and
            % refuses the commit on one without: a copy asked for is never
            % dropped
            db = testCase.Db;
            f = testCase.threeInputs();
            inputs = struct('path', f, 'copy', {false, true, true});
            r = ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism', ...
                'Inputs', inputs);
            if ismember('inputPath', methods(db))
                testCase.verifyEmpty(r.refusals);
                testCase.verifyTrue(r.committed);
                for k = 2:3
                    kept = db.inputPath(ndi.v2.writer.sha256hex(f{k}, true));
                    testCase.verifyEqual(ndi.v2.writer.sha256hex(kept, true), ...
                        ndi.v2.writer.sha256hex(f{k}, true), 'the copy is the file''s bytes');
                end
                testCase.verifyEqual(db.count(), 1, 'the copies are not v2 documents');
            else
                testCase.verifyFalse(r.committed);
                testCase.verifyEqual(r.refusals(1).code, 'no input store');
                testCase.verifySubstring(r.refusals(1).value, 'probe_map.tsv');
                testCase.verifySubstring(r.refusals(1).value, 'reshape.json');
                testCase.verifyEqual(db.count(), 0, 'nothing is committed');
                testCase.verifyEmpty(db.commits());
            end
        end

        function testAByLocationFileIsNotCopiedAndResolvesToItsPath(testCase)
            % [a file row can leave the file in place] (Jess Haley,
            % 2026-12-27, VH-Lab/NDI-matlab#1499): an @location row's body
            % records the file where it is; the database reads it there and
            % keeps no copy
            db = testCase.Db;
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
            f = fullfile(d, 'recording.bin');
            writeBytes(f, 'a raw recording');
            opts = {'Direction', 'assertion', 'ValueKind', 'term'};
            row = struct('entity', 'mouse_0001', 'variable', struct('name', 'Species'), ...
                'at_location', f, 'at_format', 'TIFF');
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            sid = r.per_row(1).id;
            docs = r.per_row(1).documents;
            bid = docs{~strcmp(docs, sid)};
            b = db.get(bid).toStruct();
            testCase.verifyEqual(b.document_class.class_name, 'opaque_body');
            L = b.files.file_info(1).locations(1);
            testCase.verifyFalse(logical(L.ingest), 'recorded by location');
            testCase.verifyEqual(db.filePath(bid, 'body_data_0'), f, 'it resolves to its path');
            testCase.verifyFalse(isfile(fullfile(db.fileDir, L.uid)), 'no copy in the database');
            testCase.verifyTrue(~isfolder(db.fileDir) || isempty(dir(fullfile(db.fileDir, '*_*'))), ...
                'the file store holds nothing');
            % a re-run with the same file in the same place commits nothing
            n = numel(db.commits());
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyNumElements(db.commits(), n);
            % the file moved: a new version of the same body, read at its
            % new place
            g = fullfile(d, 'moved.bin');
            movefile(f, g);
            row.at_location = g;
            r = ndi.statement.create(db, row, opts{:}, 'Reason', 'recording moved');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(r.per_row(1).documents, {bid});
            testCase.verifyEqual(db.currentVersion(bid), 2);
            testCase.verifyEqual(db.filePath(bid, 'body_data_0'), g);
        end

        function testABodyKeepsItsDescriptiveFieldsAndTheValueItsDataType(testCase)
            % the fields the current import writes on a recording's body
            % (did-schema data_body.json) and the value's data_type
            % (value.json), through did2.build and the database: found by
            % VH-Lab/NDI-matlab#1555, part of VH-Lab/NDI-matlab#1463
            db = testCase.Db;
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
            f = fullfile(d, 'recording.tif');
            writeBytes(f, 'sixteen-bit pixels');
            info = dir(f);
            opts = {'Direction', 'assertion', 'ValueKind', 'term'};
            row = struct('entity', 'mouse_0001', 'variable', struct('name', 'Species'), ...
                'at_location', f, 'at_format', 'TIFF', 'data_type', 'uint16', ...
                'at_file_name', 'recording.tif', 'at_size_bytes', info.bytes, ...
                'at_file_modification_timestamp', '2026-12-01T10:00:00Z', ...
                'at_notes', 'The recording, where the lab keeps it.', 'at_hash_algorithm', 'MD5');
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            sid = r.per_row(1).id;
            docs = r.per_row(1).documents;
            b = db.get(docs{~strcmp(docs, sid)}).toStruct();
            s = db.get(sid).toStruct();
            testCase.verifyEqual(char(s.data_type), 'uint16');
            testCase.verifyEqual(char(b.file_name), 'recording.tif');
            testCase.verifyEqual(double(b.size_bytes), double(info.bytes));
            testCase.verifySubstring(char(b.file_modification_timestamp), '2026-12-01T10:00:00');
            testCase.verifyEqual(char(b.notes), 'The recording, where the lab keeps it.');
            testCase.verifyEqual(char(b.hash_algorithm), 'MD5');
            testCase.verifyEqual(char(b.content_hash), lower(ndi.fun.file.MD5(f)));
            % a re-run commits nothing
            n = numel(db.commits());
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyNumElements(db.commits(), n);
        end

        function testARelationAndARetractionWithItsDependents(testCase)
            db = testCase.Db;
            ndi.entity.create(db, struct('local_identifier', {'mouse_0001', 'mouse_0002'}), 'Type', 'organism');
            r = ndi.entity.relate(db, 'mouse_0001', 'alternative for', 'mouse_0002', 'order', 1);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            r = ndi.entity.retract(db, struct('local_identifier', 'mouse_0002'), 'Type', 'organism', ...
                'Reason', 'wrong animal');
            testCase.verifyEqual(r.refusals(1).code, 'has dependents');
            testCase.verifyFalse(r.committed);
            r = ndi.entity.retract(db, struct('local_identifier', 'mouse_0002'), 'Type', 'organism', ...
                'Reason', 'wrong animal', 'KeepDependents', true);
            testCase.verifyTrue(r.committed);
            testCase.verifyTrue(db.get(r.per_row(1).id).get('retracted'));
        end

        function testRetractingAnEntityRetractsItsParticipation(testCase)
            % [retracting an entity retracts the relations that place it]
            % (Jess Haley, 2026-12-26, VH-Lab/NDI-matlab#1451): one commit
            % retracts the participation and the organism, with no
            % KeepDependents
            db = testCase.Db;
            rows = struct();
            rows.entities = {struct('rows', struct('local_identifier', 'session_2026_12_01'), ...
                                    'spec', ndi.v2.writer.kindSpec('entity', 'Session')), ...
                             struct('rows', struct('local_identifier', 'mouse_0001'), ...
                                    'spec', ndi.v2.writer.kindSpec('entity', 'organism'))};
            rows.relations = struct('rows', struct('child', 'mouse_0001', 'parent', 'session_2026_12_01'), ...
                'spec', ndi.v2.writer.kindSpec('relation', 'participates in'));
            r = ndi.v2.batch(db, rows);
            testCase.assertTrue(r.committed);
            pin = r.per_row(strcmp({r.per_row.class}, 'directed_relation')).id;
            r = ndi.entity.preview(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism', ...
                'Mode', 'retract', 'Reason', 'wrong animal');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.per_row(1).dependents, {pin});
            testCase.verifyEqual(r.per_row(1).documents{1}, pin, 'the participation first');
            r = ndi.entity.retract(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism', ...
                'Reason', 'wrong animal');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            testCase.verifyTrue(logical(db.get(pin).get('retracted')));
            testCase.verifyTrue(logical(db.get(r.per_row(1).id).get('retracted')));
            log = db.commits();
            testCase.verifyNumElements(log, 2, 'the batch, then one commit for the retraction');
            testCase.verifyEqual(log(strcmp({log.commit_id}, r.commit_id)).versions, 2, ...
                'one commit retracts both');
        end

        function testARowAttachesAFileAsABodyItOwnsAndRetractsWithIt(testCase)
            % [a row attaches a file with an @file column] (Jess Haley,
            % 2026-12-21): the row's statement gets an opaque_body it owns,
            % written in the same commit with the file ingested into the
            % database; a missing file refuses the commit; ids are stable on
            % a re-run, and changed bytes are a new version of the same body
            db = testCase.Db;
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
            f = fullfile(d, 'image.tif');
            writeBytes(f, 'first image');
            opts = {'Direction', 'assertion', 'ValueKind', 'term'};
            row = struct('entity', 'mouse_0001', 'variable', struct('name', 'Species'), ...
                'at_file', fullfile(d, 'no_such_file.tif'), 'at_format', 'TIFF');
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEqual(r.refusals(1).code, 'missing file');
            testCase.verifyTrue(contains(r.refusals(1).sentence, 'no_such_file.tif'));
            testCase.verifyFalse(r.committed);
            testCase.verifyEqual(db.count(), 1, 'a missing file commits nothing');
            row.at_file = f;
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(db.count(), 3, 'the statement and its body, in one commit');
            sid = r.per_row(1).id;
            docs = r.per_row(1).documents;
            testCase.verifyNumElements(docs, 2);
            bid = docs{~strcmp(docs, sid)};
            testCase.verifyTrue(logical(db.get(sid).get('external')));
            b = db.get(bid).toStruct();
            testCase.verifyEqual(b.document_class.class_name, 'opaque_body');
            dep = b.depends_on;
            if iscell(dep), dep = [dep{:}]; end
            own = dep(strcmp({dep.name}, 'owner_id'));
            testCase.verifyEqual(char(own(1).document_id), sid, 'the body points up at its statement');
            p = db.filePath(bid, 'body_data_0');
            testCase.verifyEqual(readBytes(p), 'first image', 'the file is in the database');
            testCase.verifyNotEqual(p, f, 'ingested: a copy in the database''s file store');
            % a re-run with the same file: unchanged, no commit
            n = numel(db.commits());
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyEqual(r.per_row(1).id, sid, 'the same statement id');
            testCase.verifyNumElements(db.commits(), n);
            % changed bytes: a new version of the same body
            writeBytes(f, 'second image');
            r = ndi.statement.create(db, row, opts{:}, 'Reason', 'image re-exported');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(r.per_row(1).documents, {bid}, 'only the body is written again');
            testCase.verifyEqual(db.currentVersion(bid), 2);
            testCase.verifyEqual(db.currentVersion(sid), 1, 'the statement is unchanged');
            testCase.verifyEqual(readBytes(db.filePath(bid, 'body_data_0')), 'second image');
            % retracting the statement retracts the body it owns, in one
            % commit, as new versions ([retracting a statement retracts the
            % bodies it owns], Jess Haley, 2026-12-22)
            n = numel(db.commits());
            r = ndi.statement.preview(db, row, opts{:}, 'Mode', 'retract', 'Reason', 'wrong image');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.per_row(1).documents, {bid, sid}, 'the preview lists the body first');
            testCase.verifyFalse(r.committed);
            r = ndi.statement.retract(db, row, opts{:}, 'Reason', 'wrong image');
            testCase.verifyEmpty(r.refusals, 'no KeepDependents is needed');
            testCase.verifyTrue(r.committed);
            testCase.verifyNumElements(db.commits(), n + 1, 'one commit');
            testCase.verifyEqual(db.currentVersion(bid), 3, 'the body: a new version, retracted');
            testCase.verifyEqual(db.currentVersion(sid), 2, 'the statement: a new version, retracted');
            testCase.verifyTrue(logical(db.get(bid).get('retracted')));
            testCase.verifyTrue(logical(db.get(sid).get('retracted')));
        end

        function testAStagedTermIsListedSubmittedAndResolved(testCase)
            % writer spec section 10 ([v2 writer design], Jess Haley,
            % 2026-12-18: "terms not in the registry may be staged (label +
            % definition) and submitted with `suggestTerms`, and a release
            % refuses staged terms")
            db = testCase.Db;
            testCase.assumeTrue(ismember('stagedTerms', methods(db)), ...
                'the database keeps no staged-term list (DID-matlab claude/writer-staged-terms)');
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            row = struct('entity', 'mouse_0001', 'variable', struct('name', 'Species'), ...
                'term', struct('name', 'my odd mouse'));
            opts = {'Direction', 'assertion', 'ValueKind', 'term'};
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEqual(r.refusals(1).code, 'not in registry');
            testCase.verifyFalse(r.committed);
            staged = struct('label', 'my odd mouse', 'definition', 'a mouse we cannot name yet', ...
                'ontology', 'NCBITaxon', 'node', '');
            r = ndi.statement.create(db, row, opts{:}, 'StagedTerms', staged, 'By', 'tester');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            id = r.per_row(1).id;
            testCase.verifyEqual(db.get(id).get('term'), struct('node', '', 'name', 'my odd mouse'), ...
                'a staged term is written as {node: "", name: <label>}');
            % the database's staged-term list: label, definition, who and when
            l = db.stagedTerms();
            testCase.verifyEqual(l.listed, 1);
            testCase.verifyEqual({l.terms.label, l.terms.definition, l.terms.ontology, l.terms.staged_by}, ...
                {'my odd mouse', 'a mouse we cannot name yet', 'NCBITaxon', 'tester'});
            testCase.verifyEqual(l.terms.commit_id, r.commit_id);
            % the submission
            sub = ndi.v2.suggestTerms(db);
            testCase.verifyEqual(sub.listed, 1, 'denominators first');
            testCase.verifyGreaterThanOrEqual(sub.scanned, 2);
            testCase.verifyNumElements(sub.terms, 1);
            t = sub.terms(1);
            testCase.verifyEqual({t.label, t.definition, t.ontology}, ...
                {'my odd mouse', 'a mouse we cannot name yet', 'NCBITaxon'});
            testCase.verifyTrue(t.listed);
            testCase.verifyFalse(t.unsupported, 'NCBITaxon is an ontology NDI can look up');
            testCase.verifyEqual(t.documents, 1);
            testCase.verifyEqual(t.fields, {'term'});
            testCase.verifyEqual(t.example.id, id);
            testCase.verifyEqual(t.example.class, 'assertion');
            % a release refuses staged terms
            testCase.verifyError(@() db.createRelease('v1'), 'did2:database:stagedTerms');
            % resolving: refusals first, then a preview, then the write
            r = ndi.v2.resolveStagedTerms(db, struct('label', {'nobody staged this', 'my odd mouse'}, ...
                'node', {'NCBITaxon:10090', 'EMPTY:9999999'}));
            testCase.verifyEqual({r.refusals.code}, {'not staged', 'not in registry'});
            testCase.verifyFalse(r.committed);
            map = struct('label', 'my odd mouse', 'node', 'NCBITaxon:10090');
            r = ndi.v2.resolveStagedTerms(db, map, 'Preview', true);
            testCase.verifyEqual([r.labels r.documents], [1 1]);
            testCase.verifyFalse(r.committed);
            testCase.verifyEqual(db.currentVersion(id), 1, 'a preview writes nothing');
            r = ndi.v2.resolveStagedTerms(db, map, 'By', 'tester');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(r.per_term(1).name, 'Mus musculus', 'the name as registered');
            testCase.verifyEqual(db.currentVersion(id), 2);
            testCase.verifyEqual(db.get(id).get('term'), struct('node', 'NCBITaxon:10090', 'name', 'Mus musculus'));
            h = db.history(id);
            testCase.verifyEqual(h(end).commit_id, r.commit_id);
            testCase.verifyEqual(h(end).reason, 'staged term my odd mouse registered as NCBITaxon:10090');
            testCase.verifyEqual(h(end).by, 'tester');
            l = db.stagedTerms();
            testCase.verifyEqual([l.open l.resolved], [0 1]);
            testCase.verifyEqual(l.terms.resolved_node, 'NCBITaxon:10090');
            testCase.verifyEmpty(ndi.v2.suggestTerms(db).terms, 'nothing left to submit');
            rel = db.createRelease('v1');
            testCase.verifyGreaterThanOrEqual(rel.documents, 2);
        end

        function testAStagedOntologyIsLookedUpUnderItsSpelling(testCase)
            % [lookups for every prefix did-schema knows] (Jess Haley,
            % 2026-12-26): the real context spells a staged ontology the
            % way did-schema's CURIE_lookups_meta.json does (on
            % DID_SCHEMA_PATH) before it looks it up and before
            % markUnsupported checks it. `taxon` is a did-schema synonym of
            % NCBITaxon; `cellosaurus` is written as RRID.
            ix = ndi.v2.curiePrefixes(getenv('DID_SCHEMA_PATH'));
            testCase.assumeTrue(isKey(ix.names, 'taxon') && isKey(ix.names, 'cellosaurus'), ...
                'the schema on DID_SCHEMA_PATH has no taxon or cellosaurus synonym');
            ctx = ndi.v2.writer.context(testCase.Db);
            testCase.verifyEqual(ctx.ontologySpelling('taxon'), 'NCBITaxon');
            testCase.verifyEqual(ctx.ontologySpelling('cellosaurus'), 'RRID');
            testCase.verifyEqual(ctx.ontologySpelling('ZZZ'), 'ZZZ', 'an unknown prefix as written');
            r = ctx.ontologyLookup('taxon', 'house mouse');
            testCase.verifyEqual(r.query, 'NCBITaxon:house mouse', ...
                'ndi.ontology.lookup is asked under the spelling');
            p = ctx.ontologyPrefixes();
            testCase.verifyGreaterThan(p.spellingNames, 0, 'denominator: did-schema''s names were read');
            testCase.assumeTrue(iscell(p.lookup), ['ndi-ontology-matlab''s list was not read: ' p.lookupMessage]);
            names = {'taxon', 'cellosaurus', 'ZZZ', 'placeholder'};
            t = ndi.v2.writer.markUnsupported( ...
                struct('label', names, 'ontology', names, 'unsupported', false), p);
            testCase.verifyFalse(t(1).unsupported, 'taxon has a lookup (as NCBITaxon)');
            testCase.verifyFalse(t(2).unsupported, 'cellosaurus has a lookup (as RRID)');
            testCase.verifyTrue(t(3).unsupported, 'an unknown prefix is unsupported');
            testCase.verifyTrue(t(4).unsupported, 'placeholder stays unsupported');
        end

        function testAStagedVariableAndItsBindingAreListedAndPassLater(testCase)
            % [any field can take a suggested term], [a staged variable stages
            % its binding], [a listed staged term passes], [an unused staged
            % term is not submitted] (Jess Haley, 2026-12-21)
            db = testCase.Db;
            testCase.assumeTrue(ismember('stagedBindings', methods(db)), ...
                'the database keeps no staged-binding list (DID-matlab claude/writer-staged-terms)');
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            row = struct('entity', 'mouse_0001', 'variable', struct('name', 'tail length'), ...
                'mass', struct('source_numeric', 3, 'source_unit', struct('name', 'gram')));
            opts = {'Direction', 'assertion', 'ValueKind', 'mass'};
            t = struct('label', 'tail length', 'definition', 'how long the tail is');
            b = struct('variable', 'tail length', 'value_kind', 'mass', 'units', 'gram');
            r = ndi.statement.create(db, row, opts{:}, 'StagedTerms', t);
            testCase.verifyEqual(r.refusals(1).code, 'binding needed');
            r = ndi.statement.create(db, row, opts{:}, 'StagedTerms', t, 'StagedBindings', b, 'By', 'tester');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            id = r.per_row(1).id;
            testCase.verifyEqual(db.get(id).get('variable'), struct('node', '', 'name', 'tail length'));
            l = db.stagedBindings();
            testCase.verifyEqual(l.listed, 1);
            testCase.verifyEqual({l.bindings.kind, l.bindings.value_kind, l.bindings.staged_by}, ...
                {'staged variable', 'mass', 'tester'});
            testCase.verifyEqual(l.bindings.class, {'assertion'});
            testCase.verifyEqual(l.bindings.units{1}.node, 'om:gram');
            % a later call passes on the lists alone
            row.mass.source_numeric = 4;
            r = ndi.statement.create(db, row, opts{:}, 'Reason', 'remeasured');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.new_version, 1);
            row.mass.source_unit.name = 'milligram';
            r = ndi.statement.preview(db, row, opts{:}, 'Reason', 'x');
            testCase.verifyEqual(r.refusals(1).code, 'unit not in binding', 'the stored binding checks it');
            % the submission: the term and its binding
            sub = ndi.v2.suggestTerms(db);
            testCase.verifyEqual({sub.terms.label}, {'tail length'});
            testCase.verifyEqual(sub.bindings(1).documents, 1);
            testCase.verifyEqual(sub.bindings(1).kind, 'staged variable');
            % an unused staged term is listed, not submitted
            r = ndi.statement.retract(db, struct('id', id), opts{:}, 'Reason', 'wrong measure');
            testCase.verifyTrue(r.committed);
            sub = ndi.v2.suggestTerms(db);
            testCase.verifyEmpty(sub.terms);
            testCase.verifyEqual(sub.unused, {'tail length'});
            testCase.verifyEqual(db.stagedTerms().listed, 1, 'it stays on the list');
        end

        function testAStagedRelationNameIsAListedWidening(testCase)
            % [adding a value to a fixed list is a widening] (Jess Haley,
            % 2026-12-21): a relation's name takes a staged value, the
            % widening is listed and submitted, and a release waits for it
            db = testCase.Db;
            testCase.assumeTrue(ismember('stagedBindings', methods(db)), ...
                'the database keeps no staged-binding list (DID-matlab claude/writer-staged-terms)');
            ndi.entity.create(db, struct('local_identifier', {'mouse_0001', 'mouse_0002'}), 'Type', 'organism');
            row = struct('child', 'mouse_0001', 'parent', 'mouse_0002', 'relation', struct('name', 'grafted onto'));
            r = ndi.relation.create(db, row);
            testCase.verifyEqual(r.refusals(1).code, 'not in closed list');
            testCase.verifyNotEmpty(r.refusals(1).hint, 'a binding refusal carries its hint');
            r = ndi.relation.create(db, row, 'StagedTerms', ...
                struct('label', 'grafted onto', 'definition', 'a tissue grafted onto another'), 'By', 'tester');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            b = db.stagedBindings().bindings;
            testCase.verifyEqual({b.field}, {'relation'});
            testCase.verifyEqual(b.values{1}.name, 'grafted onto');
            sub = ndi.v2.suggestTerms(db);
            testCase.verifyEqual(sub.bindings(1).field, 'relation');
            testCase.verifyEqual(sub.bindings(1).documents, 1);
            testCase.verifyError(@() db.createRelease('v1'), 'did2:database:stagedTerms');
            % the relation is recorded as the widening's user, and the
            % registry does not admit a value still staged
            testCase.assumeTrue(ismember('stagedBindingsInUse', methods(db)), ...
                'the database records no staged-binding users (DID-matlab before staged-bindings-hold-a-release)');
            u = db.stagedBindingsInUse();
            testCase.verifyEqual([u.open u.users], [1 1], 'denominators first');
            testCase.verifyEqual(u.bindings(1).key, 'field:relation');
            testCase.verifyEqual(u.bindings(1).ids, {r.per_row(1).id});
            p = ndi.v2.resolveStagedBindings(db, 'Preview', true);
            testCase.verifyEqual([p.listed p.open p.admitted], [1 1 0]);
            testCase.verifyTrue(contains(p.per_binding(1).why, 'still a staged term'), p.per_binding(1).why);
        end

        function testAStagedBindingTheRegistryAdmitsIsResolved(testCase)
            % [adding a value to a fixed list is a widening] (Jess Haley,
            % 2026-12-21: "a release waits for it like any staged term"): a
            % staged binding in use holds a release until it is resolved;
            % ndi.v2.resolveStagedBindings resolves those the loaded binding
            % registry admits. Staged here through commitBatch, with values
            % the did-schema registry holds (`part of` is a relation_bindings
            % row; Species is bound for assertions; Developmental Stage for
            % observations and calculations, not assertions).
            db = testCase.Db;
            testCase.assumeTrue(ismember('stagedBindingsInUse', methods(db)), ...
                'the database records no staged-binding users (DID-matlab before staged-bindings-hold-a-release)');
            r = ndi.entity.create(db, struct('local_identifier', {'mouse_0001', 'mouse_0002', 'mouse_0003'}), ...
                'Type', 'organism');
            testCase.verifyTrue(r.committed);
            ids = {r.per_row.id};
            none = struct('node', '', 'name', '');
            b = struct('variable', {none, struct('node', 'NCIT:C45293', 'name', 'Species'), ...
                    struct('node', 'NCIT:C43531', 'name', 'Developmental Stage')}, ...
                'field', {'relation', '', ''}, 'kind', 'widening', 'value_kind', {'', 'term', 'term'}, ...
                'class', {{}, {'assertion'}, {'assertion'}}, 'units', {{}}, 'ontologies', {{}}, ...
                'values', {{struct('node', 'BFO:0000050', 'name', 'part of')}, {}, {}}, ...
                'documents', {ids(1), ids(2), ids(3)});
            c = db.commitBatch({}, [], [], 'StagedBindings', b);
            testCase.verifyTrue(c.committed);
            testCase.verifyEqual(numel(db.stagedBindingsInUse().bindings), 3);
            testCase.verifyError(@() db.createRelease('v1'), 'did2:database:stagedBindings');
            p = ndi.v2.resolveStagedBindings(db, 'Preview', true);
            testCase.verifyEqual([p.listed p.open p.admitted], [3 3 2], 'denominators first');
            testCase.verifyEqual([p.per_binding.admitted], [true true false]);
            testCase.verifyTrue(contains(p.per_binding(3).why, 'assertion'), p.per_binding(3).why);
            testCase.verifyFalse(p.committed);
            testCase.verifyEqual(db.stagedBindings().open, 3, 'a preview writes nothing');
            p = ndi.v2.resolveStagedBindings(db, 'By', 'tester');
            testCase.verifyEmpty(p.refusals);
            testCase.verifyTrue(p.committed);
            l = db.stagedBindings();
            testCase.verifyEqual([l.listed l.open l.resolved], [3 1 2]);
            u = db.stagedBindingsInUse();
            testCase.verifyEqual({u.bindings.key}, {'NCIT:C43531'}, 'the one the registry does not admit');
            testCase.verifyError(@() db.createRelease('v1'), 'did2:database:stagedBindings');
            % its only user retracted: it no longer holds the release
            db.retract(ids{3}, 'BasedOn', db.currentVersion(ids{3}), 'Reason', 'withdrawn', 'Validate', false);
            rel = db.createRelease('v1');
            testCase.verifyEqual(rel.documents, db.count());
        end

        function testAnArrayValueAndItsPyramidLevelsAreOneCommit(testCase)
            % [pyramids are a data-body option] (Jess Haley, 2026-12-21) and
            % the pyramid decisions of 2026-12-22 and 2026-12-26: a row's
            % @data array is the full-resolution sampled_body, and each level
            % is a redundant sampled_body of the same statement, its
            % reduction in its conditions, checked against the registry's
            % condition_bindings (did2.schema.conditionBindingProblems)
            testCase.assumeTrue(~isempty(which('did2.schema.conditionBindingProblems')), ...
                'did2.schema.conditionBindingProblems (DID-matlab #736) is not on the path');
            db = testCase.Db;
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            t = (0:9999)' / 1000;
            v = sin(2 * pi * 5 * t);
            time = struct('node', 'om:Time', 'name', 'time');
            dims = did2.build.dimension(time, numel(v));
            covs = did2.build.covariate(time, 0, 'Origin', 0, 'Spacing', 0.001, ...
                'Unit', struct('node', 'om:second-Time', 'name', 'second'));
            levels = struct('factor', {10, 10, 10}, 'statistic', {'mean', 'envelope', 'decimation'}, ...
                'filter', {[], [], struct('type', 'Butterworth filter', 'order', 4, 'cutoff', 40)});
            opts = {'Direction', 'assertion', 'ValueKind', 'term'};
            row = struct('entity', 'mouse_0001', 'variable', struct('name', 'Species'), ...
                'at_data', ndi.v2.writer.sampledData(v, dims, 'Covariates', covs, 'Pyramid', levels));
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(db.count(), 6, 'the mouse, the statement, its full body and 3 levels');
            sid = r.per_row(1).id;
            bodies = r.per_row(1).documents(~strcmp(r.per_row(1).documents, sid));
            testCase.verifyNumElements(bodies, 4);
            testCase.verifyTrue(logical(db.get(sid).get('external')));
            testCase.verifyEqual(char(db.get(sid).get('data_type')), 'float64');
            nRedundant = 0;
            for k = 1:numel(bodies)
                b = db.get(bodies{k}).toStruct();
                testCase.verifyEqual(b.document_class.class_name, 'sampled_body');
                dep = b.depends_on;
                if iscell(dep), dep = [dep{:}]; end
                own = dep(strcmp({dep.name}, 'owner_id'));
                testCase.verifyEqual(char(own(1).document_id), sid, 'every body is the statement''s');
                if isfield(b, 'redundant') && logical(b.redundant)
                    nRedundant = nRedundant + 1;
                else
                    fid = fopen(db.filePath(bodies{k}, 'body_data_0'), 'r', 'ieee-le');
                    x = fread(fid, Inf, 'double');
                    fclose(fid);
                    testCase.verifyEqual(x, v, 'the full body holds the array, ingested');
                end
            end
            testCase.verifyEqual(nRedundant, 3, 'each level is redundant');
            % a re-run with the same data: unchanged, no commit
            n = numel(db.commits());
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyNumElements(db.commits(), n);
            % a decimated level without its filter commits nothing
            row.at_data.pyramid = struct('factor', 10, 'statistic', 'decimation');
            r = ndi.statement.create(db, row, opts{:}, 'Reason', 'no filter');
            testCase.verifyEqual(r.refusals(1).code, 'missing filter');
            testCase.verifyFalse(r.committed);
            testCase.verifyNumElements(db.commits(), n);
        end

        function testAFillValueIsWrittenOnTheArraysBody(testCase)
            % did-schema sampled_body.json `fill_value` through
            % did2.build.sampledBody 'FillValue' and the database: the
            % nearest-patch maps of VH-Lab/NDI-matlab#1562 (fill value 255),
            % part of VH-Lab/NDI-matlab#1463
            db = testCase.Db;
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            % (a map's values along one axis here: the shape of the array
            % test above, so only the fill value is new)
            v = uint8([0 1 255 2 255 3])';
            time = struct('node', 'om:Time', 'name', 'time');
            d = ndi.v2.writer.sampledData(v, did2.build.dimension(time, numel(v)), ...
                'Covariates', did2.build.covariate(time, 0, 'Origin', 0, 'Spacing', 0.001, ...
                    'Unit', struct('node', 'om:second-Time', 'name', 'second')), ...
                'Pyramid', 'none');
            opts = {'Direction', 'assertion', 'ValueKind', 'term'};
            row = struct('entity', 'mouse_0001', 'variable', struct('name', 'Species'), ...
                'at_data', d, 'at_fill_value', '255');
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            sid = r.per_row(1).id;
            docs = r.per_row(1).documents;
            testCase.verifyNumElements(docs, 2, 'the statement and its body');
            b = db.get(docs{~strcmp(docs, sid)}).toStruct();
            testCase.verifyEqual(b.document_class.class_name, 'sampled_body');
            testCase.verifyEqual(char(b.fill_value), '255');
            testCase.verifyEqual(char(db.get(sid).get('data_type')), 'uint8');
            % a re-run commits nothing
            n = numel(db.commits());
            r = ndi.statement.create(db, row, opts{:});
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyNumElements(db.commits(), n);
            % a fill value the array's type cannot hold commits nothing
            row.at_fill_value = '65535';
            r = ndi.statement.create(db, row, opts{:}, 'Reason', 'wrong fill value');
            testCase.verifyEqual(r.refusals(1).code, 'bad fill value');
            testCase.verifyFalse(r.committed);
            testCase.verifyNumElements(db.commits(), n);
        end

        function testABatchWritesSeveralKindsInOneCommit(testCase)
            db = testCase.Db;
            rows = struct();
            rows.entities = {struct('rows', struct('local_identifier', 'session_2026_12_01'), ...
                                    'spec', ndi.v2.writer.kindSpec('entity', 'Session')), ...
                             struct('rows', struct('local_identifier', 'mouse_0001'), ...
                                    'spec', ndi.v2.writer.kindSpec('entity', 'organism'))};
            rows.relations = struct('rows', struct('child', 'mouse_0001', 'parent', 'session_2026_12_01'), ...
                'spec', ndi.v2.writer.kindSpec('relation', 'participates in'));
            r = ndi.v2.batch(db, rows, 'Preview', true);
            testCase.verifyEqual(r.outcomes.create, 3);
            testCase.verifyEqual(db.count(), 0);
            r = ndi.v2.batch(db, rows);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(db.count(), 3);
            log = db.commits();
            testCase.verifyEqual(log(1).versions, 3, 'one commit for the whole batch');
            r = ndi.v2.batch(db, rows);
            testCase.verifyEqual(r.outcomes.unchanged, 3);
        end

        function testTheFurtherKindsAreBuiltAndFoundAgain(testCase)
            % [the writer's further kinds] (Jess Haley, 2026-12-27;
            % VH-Lab/NDI-matlab#1506): an undirected relation and a method,
            % built by did2.build and written in one commit, are found
            % again by their keys in the database
            db = testCase.Db;
            r = ndi.entity.create(db, struct('local_identifier', {'mouse_0001', 'mouse_0002'}), 'Type', 'organism');
            testCase.assertEmpty(r.refusals);
            pairs = struct('name', 'main', 'columns', {{'@row', 'relatum'}}, 'cells', {{'p1', 'mouse_0001'}});
            second = struct('name', 'relatum_id', 'columns', {{'@row', '@index', 'relatum'}}, ...
                'cells', {{'p1', 1, 'mouse_0002'}});
            methods_ = struct('name', 'main', 'columns', {{'name', 'term.node', 'term.name'}}, ...
                'cells', {{'default', 'wikidata:Q2003571', 'Spike sorting'}});
            rows = struct();
            rows.undirected_relations = struct('rows', pairs, 'sheets', second, ...
                'spec', ndi.v2.writer.kindSpec('undirected_relation', 'paired with'));
            rows.methods = struct('rows', methods_, 'spec', ndi.v2.writer.kindSpec('method'));
            r = ndi.v2.batch(db, rows);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            testCase.verifyEqual(r.outcomes.create, 2);
            ids = {r.per_row.id};
            testCase.verifyEqual(db.get(ids{1}).get('relation').node, 'EMPTY:0000380');
            r = ndi.v2.batch(db, rows);
            testCase.verifyEqual(r.outcomes.unchanged, 2, 'each is found again by its key');
            testCase.verifyEqual({r.per_row.id}, ids);
        end

        function testDataGivenAsFilesIsOneSharedChunkedBody(testCase)
            % ndi.v2.writer.sampledData 'Files' (VH-Lab/NDI-matlab#1270, the
            % native v2 ingest): bytes written before the call are the
            % members of one sampled_body, in order; a Share makes it one
            % body whoever gives it, its owner_id repeating ([ingest
            % observation per probe]); a Key writes the standalone value it
            % keys to, with that value's own body ([uneven time is a keyed
            % time value])
            db = testCase.Db;
            ndi.entity.create(db, struct('local_identifier', {'mouse_0001', 'mouse_0002'}), ...
                'Type', 'organism');
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
            f = {fullfile(d, 'member0'), fullfile(d, 'member1'), fullfile(d, 'key0')};
            writeBytes(f{1}, 'abc');
            writeBytes(f{2}, 'def');
            fid = fopen(f{3}, 'w', 'ieee-le');
            fwrite(fid, [0; 0.5; 1; 2; 4; 8], 'double');
            fclose(fid);
            time = struct('node', 'om:Time', 'name', 'time');
            key = ndi.v2.writer.sampledData([], did2.build.dimension(time, 6), 'Files', f(3), ...
                'ByteOrder', 'little', 'DataType', 'float64', 'Share', 'the shared key');
            body = ndi.v2.writer.sampledData([], did2.build.dimension(time, 6, 'Chunk', 3), ...
                'Files', f(1:2), 'Covariates', did2.build.covariate(time, 0, 'Key', 0), ...
                'DataType', 'uint8', 'Share', 'the shared body', 'Key', key);
            opts = {'Direction', 'assertion', 'ValueKind', 'term'};
            rows = struct('entity', {'mouse_0001', 'mouse_0002'}, ...
                'variable', struct('name', 'Species'), 'at_data', {body, body});
            r = ndi.statement.create(db, rows, opts{:}, 'By', 'tester');
            testCase.assertEmpty(r.refusals);
            testCase.verifyTrue(r.committed);
            sids = {r.per_row.id};
            testCase.verifyNumElements(sids, 2);
            docs = unique([r.per_row.documents]);
            bodies = {};
            values = {};
            for k = 1:numel(docs)
                c = db.get(docs{k}).toStruct().document_class.class_name;
                if strcmp(c, 'sampled_body'); bodies{end+1} = docs{k}; end %#ok<AGROW>
                if strcmp(c, 'time'); values{end+1} = docs{k}; end %#ok<AGROW>
            end
            testCase.verifyNumElements(bodies, 2, 'the shared body and the key''s body');
            testCase.assertNumElements(values, 1, 'one keyed time value');
            shared = {};
            for k = 1:numel(bodies)
                b = db.get(bodies{k}).toStruct();
                dep = b.depends_on;
                if iscell(dep), dep = [dep{:}]; end
                own = {dep(strcmp({dep.name}, 'owner_id')).document_id};
                if numel(own) == 2
                    shared = b;
                    testCase.verifyEqual(sort(own), sort(sids), 'both statements own it');
                    testCase.verifyEqual({dep(strcmp({dep.name}, 'key_id')).document_id}, values);
                    testCase.verifyEqual(readBytes(db.filePath(bodies{k}, 'body_data_0')), 'abc');
                    testCase.verifyEqual(readBytes(db.filePath(bodies{k}, 'body_data_1')), 'def');
                else
                    testCase.verifyEqual(own, values, 'the key''s body is the value''s');
                    fid = fopen(db.filePath(bodies{k}, 'body_data_0'), 'r', 'ieee-le');
                    x = fread(fid, Inf, 'double');
                    fclose(fid);
                    testCase.verifyEqual(x, [0; 0.5; 1; 2; 4; 8]);
                end
            end
            testCase.verifyNotEmpty(shared, 'no body has both owners');
            testCase.verifyTrue(logical(db.get(values{1}).get('external')));
            testCase.verifyEqual(char(db.get(values{1}).get('data_type')), 'float64');
            testCase.verifyEqual(char(db.get(sids{1}).get('data_type')), 'uint8');
            testCase.verifyFalse(isfile(f{1}), 'the commit moves the files in');
        end

        function testDataFilesAndAnArrayAreNotTakenWithFile(testCase)
            % files-form @data goes with @location only (a recording keeps its
            % source files by location); an array of values is the value itself
            db = testCase.Db;
            ndi.entity.create(db, struct('local_identifier', 'mouse_0001'), 'Type', 'organism');
            time = struct('node', 'om:Time', 'name', 'time');
            row = struct('entity', 'mouse_0001', 'variable', struct('name', 'Species'), ...
                'at_data', {{ndi.v2.writer.sampledData((1:3)', did2.build.dimension(time, 3)), ...
                             ndi.v2.writer.sampledData((1:3)', did2.build.dimension(time, 3))}});
            r = ndi.statement.create(db, row, 'Direction', 'assertion', 'ValueKind', 'term');
            testCase.verifyFalse(r.committed);
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'bad data', 'two arrays of values');
        end
    end
end

function writeBytes(f, text)
fid = fopen(f, 'w');
fwrite(fid, text, 'char');
fclose(fid);
end

function t = readBytes(f)
fid = fopen(f, 'r');
t = char(fread(fid, Inf, 'char')');
fclose(fid);
end

function c = commitOf(db, r)
% the commit log row of the call that returned R
log = db.commits();
c = log(strcmp({log.commit_id}, r.commit_id));
end
