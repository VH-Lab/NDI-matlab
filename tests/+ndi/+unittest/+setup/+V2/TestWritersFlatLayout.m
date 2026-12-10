classdef TestWritersFlatLayout < matlab.unittest.TestCase
    %TESTWRITERSFLATLAYOUT NDI's v2 writers (ndi.setup.V2) write FLAT documents
    %   when the loaded did-schema says `"layout": "flat"`, and today's nested
    %   documents when it does not (step 7 of the flat-layout plan,
    %   Waltham-Data-Science/did-schema#414; did-schema
    %   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
    %   2026-11-30 [flat document layout is the target]; 2026-12-01 [no nested
    %   v2; layout switch is temporary]).
    %
    %   The writers build through did2.build, which writes the layout the
    %   schema says (VH-Lab/DID-matlab, same branch name). What NDI's writers
    %   add is reading back what they built: ids (did2.document.idOf) and
    %   class fields (ndi.v2.blockOf) to join documents. did-schema `main` is
    %   nested, so the fixture copies the loaded schema set and adds the key
    %   to the copy (the mechanism of TestFlatLayoutReadBoth, NDI-matlab
    %   #1351). The tests build with ndi.setup.V2.entityDocuments,
    %   recordingDocuments and createSession on both layouts and check that
    %     - every flat document has no class block and its id at `id`;
    %     - it has the fields of the nested one, its blocks merged;
    %     - the joins are the same on both: an assertion's entity_id is its
    %       entity, an epoch is timed by its reference, the observation by
    %       both times, the body owned by the observation, and IDS names them;
    %     - each validates on its own schema;
    %     - flat documents round trip through ndi.setup.V2.writeDocuments
    %       (a did2 SQLite file) and through createSession (an ndi.session).

    properties
        Src = ''          % the loaded schema set (did-schema main: nested)
        NestedIsFlat = true
        Tmp = ''          % its copy with "layout": "flat"
        Recording = ''    % a small file recordingDocuments records by location
        T0
    end

    methods (TestClassSetup)
        function fixture(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
            nested = did2.schema.cache.shared();
            testCase.assumeTrue(ismethod(nested, 'isFlat') && ...
                any(strcmp(methods('did2.document'), 'idOf')), ...
                'DID-matlab has no isFlat / idOf (VH-Lab/DID-matlab#576)');
            testCase.Src = nested.schemaPath;
            testCase.NestedIsFlat = nested.isFlat();
            % the premise is a NESTED loaded schema beside a flat copy of it;
            % on a flat did-schema the writers' flat output is what every other
            % test of the suite reads (did-schema #414)
            testCase.assumeFalse(testCase.NestedIsFlat, ...
                'the loaded schema is flat: there is no nested schema to compare with');
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.Recording = fullfile(d, 't00001.bin');
            fid = fopen(testCase.Recording, 'w');
            fwrite(fid, uint8(1:64));
            fclose(fid);
            testCase.T0 = datetime(2026, 3, 1, 9, 30, 0);

            tmp = tempname;
            mkdir(tmp);
            testCase.addTeardown(@() rmdir(tmp, 's'));
            did2.schema.cache.copySchemaSet(testCase.Src, tmp);
            setFlat(fullfile(tmp, 'did_schema_meta.json'));
            src = testCase.Src;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
            testCase.Tmp = tmp;
        end
    end

    methods (Test)

        function testTheCopyIsFlatAndTheLoadedSchemaIsNot(testCase)
            testCase.verifyFalse(testCase.NestedIsFlat, ...
                'the loaded schema (did-schema main) has no "layout" key: nested');
            testCase.onSchema(testCase.Tmp);
            testCase.verifyTrue(ndi.v2.isFlat(), 'the copy says "layout": "flat"');
        end

        function testEntityDocumentsOnBothLayouts(testCase)
            [n, nEid] = testCase.entityOn(testCase.Src);
            [f, fEid] = testCase.entityOn(testCase.Tmp);
            testCase.verifyEqual(numel(f), numel(n), 'the same documents on both layouts');
            testCase.assertGreaterThan(numel(f), 1, 'the entity and its assertions: the denominator');
            fprintf('entityDocuments: %d document(s) per layout\n', numel(f));
            testCase.onSchema(testCase.Tmp);
            testCase.verifyFlat(f);
            testCase.verifyEqual(fEid, did2.document.idOf(f{1}));
            testCase.verifyEqual(ndi.v2.blockOf(f{1}, 'entity', 'local_identifier'), 'mouse 7@flat.lab');
            for k = 2:numel(f)
                testCase.verifyEqual(ndi.v2.edgeIds(f{k}, 'entity_id'), {fEid}, ...
                    sprintf('flat document %d names its entity', k));
            end
            testCase.onSchema(testCase.Src);
            for k = 2:numel(n)
                testCase.verifyEqual(ndi.v2.edgeIds(n{k}, 'entity_id'), {nEid}, ...
                    sprintf('nested document %d names its entity', k));
            end
            testCase.verifySameShape(n, f);
        end

        function testRecordingDocumentsOnBothLayouts(testCase)
            [n, nIds] = testCase.recordingOn(testCase.Src);
            [f, fIds] = testCase.recordingOn(testCase.Tmp);
            testCase.assertEqual(numel(f), 5, 'the five documents a recording needs');
            testCase.verifyEqual(numel(n), 5);
            testCase.onSchema(testCase.Tmp);
            testCase.verifyFlat(f);
            testCase.verifyJoins(f, fIds, 'flat');
            testCase.onSchema(testCase.Src);
            testCase.verifyJoins(n, nIds, 'nested');
            testCase.verifySameShape(n, f);
        end

        function testFlatDocumentsRoundTripThroughWriteDocuments(testCase)
            testCase.onSchema(testCase.Tmp);
            [e, ~] = testCase.entityOn(testCase.Tmp);
            [r, ~] = testCase.recordingOn(testCase.Tmp);
            docs = [e, r];
            dbFile = [tempname '.sqlite'];
            testCase.addTeardown(@() deleteIfThere(dbFile));
            stats = ndi.setup.V2.writeDocuments(dbFile, docs, 'Progress', false);
            testCase.verifyEqual(stats.documents, numel(docs));
            db = did2.database.sqlitedb(dbFile);
            closer = onCleanup(@() db.close());
            ids = cellfun(@(d) did2.document.idOf(d), docs, 'UniformOutput', false);
            testCase.verifyEqual(sort(reshape(db.allIds(), 1, [])), sort(ids));
            c = did2.schema.cache.shared();
            for k = 1:numel(docs)
                got = db.get(ids{k});
                testCase.verifyEqual(got.toJSON('SchemaCache', c), ...
                    did2.document(docs{k}).toJSON('SchemaCache', c), ...
                    sprintf('%s: stored and read back', docs{k}.document_class.class_name));
            end
            clear closer
        end

        function testCreateSessionWritesAFlatSession(testCase)
            testCase.onSchema(testCase.Tmp);
            sid = char(ndi.ido.unique_id());
            folder = tempname;
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
            subj = ndi.setup.V2.entityDocuments('subject', struct('local_identifier', 'mouse 9@flat.lab', ...
                'type', did2.build.term('', 'organism')), struct(), 'SessionId', sid);
            [S, docs] = ndi.setup.V2.createSession(folder, 'flat day', 'SessionId', sid, ...
                'Documents', subj);
            testCase.verifyEqual(S.id(), sid);
            testCase.verifyFlat(docs);
            testCase.verifyEqual(did2.document.idOf(docs{1}), sid, ...
                'the session document''s id is the session id');
            for k = 1:numel(docs)
                id = did2.document.idOf(docs{k});
                got = S.database_search(ndi.query('base.id', 'exact_string', id, ''));
                testCase.verifyNumElements(got, 1, sprintf('document %d (%s) is found by its id', ...
                    k, docs{k}.document_class.class_name));
            end
        end
    end

    methods (Access = private)

        function onSchema(testCase, path)
            % the shared schema cache on PATH (the class teardown puts the
            % loaded set back)
            did2.schema.cache.setSchemaPath(path);
            testCase.assertEqual(ndi.v2.isFlat(), strcmp(path, testCase.Tmp));
        end

        function [docs, eid] = entityOn(testCase, path)
            testCase.onSchema(path);
            eid = char(ndi.ido.unique_id());
            docs = ndi.setup.V2.entityDocuments('subject', struct( ...
                'local_identifier', 'mouse 7@flat.lab', 'type', did2.build.term('', 'organism'), ...
                'species', did2.build.term('NCBITaxon:10090', 'Mus musculus')), struct(), ...
                'SessionId', char(ndi.ido.unique_id()), 'Id', eid);
        end

        function [docs, ids] = recordingOn(testCase, path)
            testCase.onSchema(path);
            [docs, ids] = ndi.setup.V2.recordingDocuments(char(ndi.ido.unique_id()), ...
                testCase.Recording, testCase.T0, 'Europe/Berlin', char(ndi.ido.unique_id()), ...
                'ValueKind', 'intensity', 'Variable', did2.build.term('', 'fluorescence intensity'), ...
                'Format', did2.build.term('EDAM:format_2333', 'Binary format'), 'Duration', 2);
        end

        function verifyFlat(testCase, docs)
            % on the flat schema: no class block, the id at `id`, valid
            c = did2.schema.cache.shared();
            testCase.assertTrue(c.isFlat());
            for k = 1:numel(docs)
                d = docs{k};
                what = sprintf('document %d (%s)', k, d.document_class.class_name);
                testCase.verifyTrue(ndi.v2.isFlatDocument(d), [what ' is flat']);
                testCase.verifyFalse(isfield(d, 'base'), what);
                testCase.verifyNotEmpty(did2.document.idOf(d), what);
                c.validateDocument(d);   % no error
            end
        end

        function verifyJoins(testCase, docs, ids, layout)
            [absRef, ep, relEpoch, st, body] = docs{:};
            id = @(d) did2.document.idOf(d);
            testCase.verifyEqual(ids.time_reference_id, id(absRef), layout);
            testCase.verifyEqual(ids.epoch_id, id(ep), layout);
            testCase.verifyEqual(ids.epoch_time_reference_id, id(relEpoch), layout);
            testCase.verifyEqual(ids.statement_id, id(st), layout);
            testCase.verifyEqual(ids.body_id, id(body), layout);
            if did2.convert.timeModel()
                % the time model: the epoch names no time; its UTC time and its
                % clock time name it as their frame, and the recording names
                % only the epoch's own time ([times are linked from the time,
                % not the epoch])
                testCase.verifyEmpty(ndi.v2.edgeIds(ep, 'time_reference_id'), layout);
                testCase.verifyEqual(ndi.v2.edgeIds(absRef, 'frame_id'), {id(ep)}, layout);
                testCase.verifyEqual(ndi.v2.edgeIds(relEpoch, 'frame_id'), {id(ep)}, layout);
                testCase.verifyEqual(ndi.v2.edgeIds(st, 'time_reference_id'), {id(relEpoch)}, layout);
            else
                testCase.verifyEqual(ndi.v2.edgeIds(ep, 'time_reference_id'), {id(absRef)}, layout);
                testCase.verifyEqual(sort(ndi.v2.edgeIds(st, 'time_reference_id')), ...
                    sort({id(relEpoch), id(absRef)}), layout);
            end
            testCase.verifyEqual(ndi.v2.edgeIds(body, 'owner_id'), {id(st)}, layout);
            testCase.verifyEqual(ndi.v2.kindOf(ep), 'epoch', layout);
        end

        function verifySameShape(testCase, nested, flat)
            % the flat documents hold the nested ones' fields with the blocks
            % merged (ids and timestamps differ: the writers mint them)
            for k = 1:numel(flat)
                n = flatten(nested{k});
                f = flat{k};
                what = sprintf('document %d (%s)', k, f.document_class.class_name);
                testCase.verifyEqual(sort(fieldnames(f)), sort(fieldnames(n)), what);
                testCase.verifyEqual(f.document_class, n.document_class, what);
                testCase.verifyEqual(sort({f.depends_on.name}), sort({n.depends_on.name}), what);
            end
        end
    end
end

% ===================== helpers ==================================================

function f = flatten(s)
% a nested v2 document as the flat layout holds it: the envelope kept, every
% block's fields merged into the top level
envelope = {'document_class', 'depends_on', 'file', 'files'};
f = struct();
names = fieldnames(s);
for k = 1:numel(names)
    if any(strcmp(names{k}, envelope))
        f.(names{k}) = s.(names{k});
    end
end
for k = 1:numel(names)
    b = names{k};
    if any(strcmp(b, envelope))
        continue;
    end
    blk = s.(b);
    fns = fieldnames(blk);
    for j = 1:numel(fns)
        if isfield(f, fns{j})
            error('TestWritersFlatLayout:collision', ...
                '"%s" is held by two blocks (the second is %s).', fns{j}, b);
        end
        f.(fns{j}) = blk.(fns{j});
    end
end
end

function setFlat(file)
% add "layout": "flat" as the first key of did_schema_meta.json (a text
% insertion: a jsondecode/jsonencode round trip would rewrite the file)
if ~isfile(file)
    error('TestWritersFlatLayout:anchor', ...
        'the copied schema set has no did_schema_meta.json (%s)', file);
end
txt = fileread(file);
if contains(txt, '"layout"')
    error('TestWritersFlatLayout:anchor', '%s already has a "layout" key', file);
end
[s, e] = regexp(txt, '^\s*\{', 'once');
if isempty(s)
    error('TestWritersFlatLayout:anchor', '%s does not start with {', file);
end
txt = [txt(1:e) newline '    "layout": "flat",' txt(e+1:end)];
fid = fopen(file, 'w');
if fid < 0
    error('TestWritersFlatLayout:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end

function deleteIfThere(file)
if isfile(file)
    delete(file);
end
end
