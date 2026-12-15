classdef TestWritersFlatLayout < matlab.unittest.TestCase
    %TESTWRITERSFLATLAYOUT NDI's v2 writers (ndi.setup.V2) write FLAT documents
    %   (Waltham-Data-Science/did-schema#414; did-schema
    %   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
    %   2026-11-30 [flat document layout is the target]; 2026-12-01 [no nested
    %   v2; layout switch is temporary]).
    %
    %   The writers build through did2.build, which writes every v2 document
    %   flat. What NDI's writers add is reading back what they built: ids
    %   (did2.document.idOf) and class fields (ndi.v2.blockOf) to join
    %   documents. The tests build with ndi.setup.V2.entityDocuments,
    %   recordingDocuments and createSession on the loaded schema and check
    %   that
    %     - every document has no class block and its id at `id`, and
    %       validates;
    %     - the joins hold: an assertion's entity_id is its entity, an epoch is
    %       timed by its reference, the observation by its time, the body
    %       owned by the observation, and IDS names them;
    %     - documents round trip through ndi.setup.V2.writeDocuments (a did2
    %       SQLite file) and through createSession (an ndi.session).
    %   Until 2026-12-12 each writer also built on a nested schema set and the
    %   two were compared; that layout's code is removed.

    properties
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
            % the loaded schema (did-schema main); until 2026-12-15 these ran
            % on the configuration set, did-schema 8f79be1d, which is gone
            % (did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15
            % [configuration shape removed])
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
        end
    end

    methods (Test)

        function testEntityDocuments(testCase)
            [f, fEid] = testCase.entityDocs();
            testCase.assertGreaterThan(numel(f), 1, 'the entity and its assertions: the denominator');
            fprintf('entityDocuments: %d document(s)\n', numel(f));
            testCase.verifyFlat(f);
            testCase.verifyEqual(fEid, did2.document.idOf(f{1}));
            testCase.verifyEqual(ndi.v2.blockOf(f{1}, 'entity', 'local_identifier'), 'mouse 7@flat.lab');
            for k = 2:numel(f)
                testCase.verifyEqual(ndi.v2.edgeIds(f{k}, 'entity_id'), {fEid}, ...
                    sprintf('document %d names its entity', k));
            end
        end

        function testRecordingDocuments(testCase)
            [f, fIds] = testCase.recordingDocs();
            % the five documents a recording needs, and where membership is
            % stated the epoch's `included_in` relation to its session
            % (ndi.setup.V2.recordingDocuments, document 6)
            testCase.assertEqual(numel(f), 5 + double(ndi.v2.sessionIsStated()), ...
                'the documents a recording needs');
            testCase.verifyFlat(f);
            testCase.verifyJoins(f, fIds, 'flat');
        end

        function testFlatDocumentsRoundTripThroughWriteDocuments(testCase)
            [e, ~] = testCase.entityDocs();
            [r, ~] = testCase.recordingDocs();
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
                got = S.database_search(ndi.v2.idQuery('exact_string', id, ''));
                testCase.verifyNumElements(got, 1, sprintf('document %d (%s) is found by its id', ...
                    k, docs{k}.document_class.class_name));
            end
        end
    end

    methods (Access = private)

        function [docs, eid] = entityDocs(~)
            eid = char(ndi.ido.unique_id());
            docs = ndi.setup.V2.entityDocuments('subject', struct( ...
                'local_identifier', 'mouse 7@flat.lab', 'type', did2.build.term('', 'organism'), ...
                'species', did2.build.term('NCBITaxon:10090', 'Mus musculus')), struct(), ...
                'SessionId', char(ndi.ido.unique_id()), 'Id', eid);
        end

        function [docs, ids] = recordingDocs(testCase)
            [docs, ids] = ndi.setup.V2.recordingDocuments(char(ndi.ido.unique_id()), ...
                testCase.Recording, testCase.T0, 'Europe/Berlin', char(ndi.ido.unique_id()), ...
                'ValueKind', 'intensity', 'Variable', did2.build.term('NCIT:C184706', 'Fluorescence Intensity'), ...
                'Format', did2.build.term('EDAM:format_2333', 'Binary format'), 'Duration', 2);
        end

        function verifyFlat(testCase, docs)
            % no class block, the id at `id`, valid
            c = did2.schema.cache.shared();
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
            [absRef, ep, relEpoch, st, body] = docs{1:5};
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
    end
end

% ===================== helpers ==================================================

function deleteIfThere(file)
if isfile(file)
    delete(file);
end
end
