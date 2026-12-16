classdef TestLinkedSessions < matlab.unittest.TestCase
%TESTLINKEDSESSIONS Linked and ingested sessions in a v2 dataset.
%
%   V_eta_linked_session_plan.md (signed 2026-10-09): a session is in a
%   dataset when it is `included_in` the dataset or a study of it; an INGESTED
%   session's documents are in the dataset's database, a LINKED one's in its
%   own folder. How it is in the dataset is the method of ONE direct
%   session -> dataset `included_in` relation (did-schema
%   V_eta_go_forward_class_audit.md, Jess Haley 2026-10-29 [linked session
%   link on a direct dataset relation], [linked session link details],
%   [linked session pathname]): "database linking" with its Pathname, or
%   "database ingestion"; converting replaces it. No "software class" is
%   written, and every session opens with ndi.session.dir (Jess Haley
%   2026-12-16 [session membership stores no software class]). The
%   `linked_session` document is withdrawn ([linked_session withdrawn]) and
%   not read (Jess Haley 2026-10-31 [older linked_session reader deleted]). Writes
%   TestHaleyRecordings' synthetic concentration_0001 into a dataset once,
%   then each test works on its own copy of that dataset.

    properties
        Root
        Master      % the dataset the import wrote, every session ingested
        Result
        Linked      % the import's result with 'SessionFolders': sessions linked
        Path        % this test's copy of the dataset
        Dataset
    end

    methods (TestClassSetup)
        function fixture(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
            testCase.Root = tempname;
            testCase.addTeardown(@() rmdir(testCase.Root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(testCase.Root);
            testCase.Result = ndi.setup.conv.haley.import_V2(testCase.Root, ...
                'Stages', ["sessions", "subjects", "acquisition", "relations", "metadata", ...
                "assertions", "manipulations", "observations", "calculations", "dataset"], ...
                'Sessions', "concentration_0001", ...
                'OutputRoot', fullfile(testCase.Root, 'haley_V2'), 'Write', true, ...
                'Overwrite', true, 'ReadVideos', false, 'SessionFolders', false);
            testCase.Master = testCase.Result.dataset.path;
            % 'SessionFolders' (decision #71): each session written once, to its
            % folder, and linked from the dataset
            testCase.Linked = ndi.setup.conv.haley.import_V2(testCase.Root, ...
                'Stages', ["sessions", "subjects", "acquisition", "relations", "metadata", ...
                "assertions", "dataset"], ...
                'Sessions', "concentration_0001", ...
                'OutputRoot', fullfile(testCase.Root, 'haley_V2_linked'), 'Write', true, ...
                'Overwrite', true, 'ReadVideos', false, 'SessionFolders', true);
        end
    end

    methods (TestMethodSetup)
        function copyDataset(testCase)
            testCase.Path = fullfile(testCase.Root, ['ds_' char(ndi.ido.unique_id())]);
            copyfile(testCase.Master, testCase.Path);
            testCase.Dataset = ndi.dataset.dir(testCase.Path);
        end
    end

    methods (Test)
        function testIngestedSessionIsListedFromPartOf(testCase)
            [refs, ids] = testCase.Dataset.session_list();
            testCase.verifyEqual(refs, {'concentration_0001'});
            testCase.verifyEqual(numel(ids), 1);
            notes = testCase.Dataset.session_notes();
            testCase.verifyTrue(startsWith(notes{1}, 'DENOMINATOR:'), ...
                'The listing states its denominator first.');
            testCase.verifyTrue(contains(notes{1}, '1 ingested and 0 linked'), notes{1});
            S = testCase.Dataset.open_session(ids{1});
            testCase.verifyEqual(S.reference, 'concentration_0001');
        end

        function testIngestedToLinkedAndBack(testCase)
            [~, ids] = testCase.Dataset.session_list();
            sid = ids{1};
            before = testCase.sessionDocuments(sid);
            [docId, name] = ingestedFile(before);

            folder = fullfile(testCase.Root, ['linked_' char(ndi.ido.unique_id())]);
            testCase.Dataset.convertIngestedSessionToLinked(sid, folder, 'areYouSure', true);
            testCase.verifyTrue(isfile(fullfile(folder, '.ndi', ...
                ndi.database.implementations.database.did2sqlite.DEFAULTFILENAME())));

            % opened again from disk, the session is linked and in the folder
            ds = ndi.dataset.dir(testCase.Path);
            [refs, ids2] = ds.session_list();
            testCase.verifyEqual(refs, {'concentration_0001'});
            testCase.verifyEqual(ids2, {sid});
            notes = ds.session_notes();
            testCase.verifyTrue(contains(notes{1}, '0 ingested and 1 linked'), notes{1});
            S = ds.open_session(sid);
            testCase.verifyEqual(canonical(S.path), canonical(folder));
            % the link was REPLACED: one "database linking" relation, no
            % "database ingestion" one, no linked_session document
            [links, kinds] = linkRelations(ds, sid);
            testCase.verifyEqual(kinds, {'linked'}, 'one linking relation, nothing else');
            linkedId = links{1}.id();
            testCase.verifyEqual(canonical(ndi.v2.resolveLinkPath( ...
                ndi.v2.sessionLinkOf(links{1}).path, testCase.Path)), canonical(folder));
            testCase.verifyEmpty(ds.database_search(ndi.query('', 'isa', 'linked_session', '')));
            % every document is still reached through the dataset
            testCase.verifyEqual(sort(idsOf(testCase.sessionDocuments(sid, ds))), sort(idsOf(before)));
            if ~isempty(docId)
                testCase.verifyTrue(S.database_existbinarydoc(docId, name), ...
                    'An ingested file moves out with its document.');
            end

            ds.convertLinkedSessionToIngested(sid, 'areYouSure', true);
            ds = ndi.dataset.dir(testCase.Path);
            notes = ds.session_notes();
            testCase.verifyTrue(contains(notes{1}, '1 ingested and 0 linked'), notes{1});
            [links, kinds] = linkRelations(ds, sid);
            testCase.verifyEqual(kinds, {'ingested'}, ...
                'converting back replaces the linking relation with an ingestion one');
            testCase.verifyNotEqual(links{1}.id(), linkedId, 'a new relation, not an edited one');
            testCase.verifyEqual(sort(idsOf(testCase.sessionDocuments(sid, ds))), sort(idsOf(before)));
            if ~isempty(docId)
                testCase.verifyTrue(ds.database_existbinarydoc(docId, name), ...
                    'An ingested file comes back with its document.');
            end
        end

        function testAddAndUnlinkALinkedSession(testCase)
            folder = fullfile(testCase.Root, ['extra_' char(ndi.ido.unique_id())]);
            mkdir(folder);
            S2 = ndi.setup.V2.createSession(folder, 'extra');
            testCase.Dataset.add_linked_session(S2);
            [refs, ids] = testCase.Dataset.session_list();
            testCase.verifyEqual(sort(refs), sort({'concentration_0001', 'extra'}));
            % ONE direct relation to the dataset document records the link
            [links, kinds] = linkRelations(testCase.Dataset, S2.id());
            testCase.verifyEqual(kinds, {'linked'});
            link = ndi.v2.sessionLinkOf(links{1});
            testCase.verifyEqual(link.parent_id, datasetDocId(testCase.Dataset), ...
                'the link is on the session -> dataset relation');
            % [session membership stores no software class] (Jess Haley,
            % 2026-12-16) replaced the "software class" this test read here
            testCase.verifyEmpty(link.software_class, ...
                'the link stores no "software class" ([session membership stores no software class])');
            testCase.verifyEqual(link.path, ndi.v2.linkPath(folder, testCase.Path));
            testCase.verifyTrue(isAbsolutePath(link.path), ...
                'a folder outside the dataset''s is recorded absolute');
            testCase.verifyEmpty(testCase.Dataset.database_search( ...
                ndi.query('', 'isa', 'linked_session', '')), 'no linked_session is written');
            % its documents are found through the dataset
            if ndi.v2.sessionIsStated()
                % no document stores its session: the session's own entity,
                % in its folder, is found by its id
                found = testCase.Dataset.database_search(ndi.v2.idQuery('exact_string', S2.id(), ''));
            else
                found = testCase.Dataset.database_search(ndi.query('base.session_id', 'exact_string', S2.id(), ''));
            end
            testCase.verifyNotEmpty(found);
            % and the dataset opened again from disk still has it
            ds = ndi.dataset.dir(testCase.Path);
            [refs2, ~] = ds.session_list();
            testCase.verifyEqual(sort(refs2), sort(refs));

            ds.unlink_session(S2.id(), 'areYouSure', true);
            [refs3, ~] = ds.session_list();
            testCase.verifyEqual(refs3, {'concentration_0001'});
            testCase.verifyTrue(isfolder(fullfile(folder, '.ndi')), 'Unlinking leaves the folder.');
            testCase.verifyNotEmpty(ids);
        end

        function testASessionAlreadyInTheDatasetIsNotAddedTwice(testCase)
            % the linked import's session folder holds a session its dataset has
            ds = ndi.dataset.dir(testCase.Linked.dataset.path);
            S = ndi.session.dir(testCase.Linked.sessions.path{1});
            testCase.verifyError(@() ds.add_linked_session(S), ?MException);
        end

        function testTheImportLinksItsSessions(testCase)
            L = testCase.Linked;
            ds = ndi.dataset.dir(L.dataset.path);
            [refs, ids] = ds.session_list();
            testCase.verifyEqual(refs, {'concentration_0001'});
            notes = ds.session_notes();
            testCase.verifyTrue(contains(notes{1}, '0 ingested and 1 linked'), notes{1});
            % written once: the dataset's database holds no document of the
            % session but its part_of relation
            files = ndi.setup.V2.datasetDatabaseFiles(L.dataset.path);
            testCase.verifyNumElements(files, 2, 'the dataset''s database and the session folder''s');
            % the link is the session's direct relation to the dataset
            [links, kinds] = linkRelations(ds, ids{1});
            testCase.verifyEqual(kinds, {'linked'});
            link = ndi.v2.sessionLinkOf(links{1});
            testCase.verifyEqual(link.parent_id, datasetDocId(ds));
            testCase.verifyEqual(canonical(ndi.v2.resolveLinkPath(link.path, L.dataset.path)), ...
                canonical(L.sessions.path{1}));
            testCase.verifyEmpty(ds.database_search(ndi.query('', 'isa', 'linked_session', '')), ...
                'the import writes no linked_session');
            db = did2.database.sqlitedb(files{1});
            % the document's stored session (base.session_id or its
            % session_id edge): the documents table has no session_id
            % column since did-schema #414 ([session membership is its own
            % table]), so it is read as did2.database.sqlitedb reads it
            db.sessionMembers(ids{1});   % the session index brought up to date
            n = mksqlite(db.testHookDbId(), sprintf(['SELECT COUNT(*) AS n FROM documents ' ...
                'WHERE COALESCE((SELECT sm.session_id FROM session_membership sm ' ...
                'WHERE sm.document_id = documents.id AND sm.via = ''base.session_id'' LIMIT 1), ' ...
                '(SELECT e.document_id FROM depends_on e WHERE e.doc_id = documents.id ' ...
                'AND e.name = ''session_id'' LIMIT 1)) = ''%s'' ' ...
                'AND classname <> ''directed_relation'''], ids{1}));
            db.close();
            testCase.verifyEqual(double(n.n), 0, 'no session document is copied into the dataset');
            % opened through the dataset, the session reaches the dataset's documents
            S = ds.open_session(ids{1});
            testCase.verifyEqual(canonical(S.path), canonical(L.sessions.path{1}));
            testCase.verifyNotEmpty(S.database_search_with_dataset(ndi.v2.isaQuery('study')), ...
                'a linked session opened through its dataset finds the dataset''s studies');
            alone = ndi.session.dir(L.sessions.path{1});
            testCase.verifyEmpty(alone.database_search_with_dataset(ndi.v2.isaQuery('study')), ...
                'opened on its own, the folder holds only the session''s documents');
            % and the dataset passes its checks, over both databases
            v = ndi.setup.conv.haley.verifyDataset(L.dataset.path, 'Expected', L, 'Hashes', false);
            testCase.verifyEmpty(v.failed, evalc('disp(v.census.differences)'));
            testCase.verifyEqual(v.edges.dangling, 0);
        end

        function testAddAnIngestedSession(testCase)
            folder = fullfile(testCase.Root, ['ingest_' char(ndi.ido.unique_id())]);
            mkdir(folder);
            S2 = ndi.setup.V2.createSession(folder, 'ingested_extra');
            testCase.Dataset.add_ingested_session(S2);
            ds = ndi.dataset.dir(testCase.Path);
            [links, kinds] = linkRelations(ds, S2.id());
            testCase.verifyEqual(kinds, {'ingested'}, ...
                'an ingested session gets the direct relation, method "database ingestion"');
            link = ndi.v2.sessionLinkOf(links{1});
            testCase.verifyEqual(link.parent_id, datasetDocId(ds));
            testCase.verifyEmpty(link.software_class, ...
                'the link stores no "software class" ([session membership stores no software class])');
            testCase.verifyEmpty(link.path, 'an ingested session has no Pathname');
            [refs, ids] = ds.session_list();
            testCase.verifyEqual(sort(refs), sort({'concentration_0001', 'ingested_extra'}));
            notes = ds.session_notes();
            testCase.verifyTrue(contains(notes{1}, '2 ingested and 0 linked'), notes{1});
            S = ds.open_session(ids{strcmp(refs, 'ingested_extra')});
            testCase.verifyEqual(canonical(S.path), canonical(testCase.Path), ...
                'An ingested session opens from the dataset''s folder.');
        end

        function testALinkWrittenWithASoftwareClassStillReads(testCase)
            % Jess Haley 2026-12-16 [session membership stores no software
            % class] (did-schema did_v2_go_forward_class_audit.md): a link
            % written before that line holds "software class" (EMPTY:0000401);
            % it still reads, and the session opens with ndi.session.dir
            % whatever class the parameter names
            folder = fullfile(testCase.Root, ['old_' char(ndi.ido.unique_id())]);
            mkdir(folder);
            S2 = ndi.setup.V2.createSession(folder, 'old_link');
            testCase.Dataset.add_linked_session(S2);
            links = linkRelations(testCase.Dataset, S2.id());
            testCase.verifyNumElements(links, 1);
            link = ndi.v2.sessionLinkOf(links{1});
            testCase.verifyEmpty(link.software_class);
            % the same link as a writer before the line stored it, naming a
            % class that does not exist
            params = did2.build.list( ...
                did2.build.parameter(ndi.setup.V2.registeredTerm('EMPTY:0000401', ...
                'software class'), 'Text', 'ndi.session.notAClass'), ...
                did2.build.parameter(ndi.setup.V2.registeredTerm('NCIT:C47922', ...
                'Pathname'), 'Text', link.path));
            old = did2.build.directedRelation(link.child_id, link.parent_id, ...
                ndi.v2.vocabTerm('relation', 'included_in'), ...
                'Method', ndi.setup.V2.registeredTerm('EMPTY:0000400', 'database linking'), ...
                'MethodParameters', params, 'SessionId', testCase.Dataset.id());
            testCase.Dataset.database_rm(links{1});
            testCase.Dataset.database_add(ndi.document(old));
            ds = ndi.dataset.dir(testCase.Path);
            links = linkRelations(ds, S2.id());
            testCase.verifyNumElements(links, 1);
            testCase.verifyEqual(ndi.v2.sessionLinkOf(links{1}).software_class, ...
                'ndi.session.notAClass', 'the stored parameter still reads');
            [refs, ids] = ds.session_list();
            testCase.verifyTrue(ismember('old_link', refs), strjoin(refs, ', '));
            S = ds.open_session(ids{strcmp(refs, 'old_link')});
            testCase.verifyClass(S, 'ndi.session.dir', ...
                'opened with ndi.session.dir, not the class the old link names');
        end

        function testAFolderInsideTheDatasetIsRecordedRelative(testCase)
            % Jess Haley 2026-10-29 [linked session pathname]: relative to the
            % dataset's folder, with '/', when the session folder is inside it
            folder = fullfile(testCase.Path, 'sessions', 'inside');
            mkdir(folder);
            S2 = ndi.setup.V2.createSession(folder, 'inside');
            testCase.Dataset.add_linked_session(S2);
            links = linkRelations(testCase.Dataset, S2.id());
            testCase.verifyEqual(ndi.v2.sessionLinkOf(links{1}).path, 'sessions/inside');
            % the dataset moved as one folder still finds it
            moved = [testCase.Path '_moved'];
            movefile(testCase.Path, moved);
            testCase.Path = moved;
            ds = ndi.dataset.dir(moved);
            refs = ds.session_list();
            testCase.verifyTrue(ismember('inside', refs), strjoin(ds.session_notes(), newline));
        end

        function testAFolderThatMovedIsReported(testCase)
            [~, ids] = testCase.Dataset.session_list();
            folder = fullfile(testCase.Root, ['moving_' char(ndi.ido.unique_id())]);
            testCase.Dataset.convertIngestedSessionToLinked(ids{1}, folder, 'areYouSure', true);
            movefile(folder, [folder '_moved']);
            ds = ndi.dataset.dir(testCase.Path);
            refs = testCase.verifyWarning(@() ds.session_list(), 'ndi:dataset:sessionsLeftOut');
            testCase.verifyEmpty(refs);
            notes = ds.session_notes();
            testCase.verifyTrue(any(contains(notes, 'no such folder')), strjoin(notes, newline));
        end

        function testMakeSelfContained(testCase)
            dry = testCase.Dataset.makeSelfContained('DryRun', true);
            testCase.verifyGreaterThan(dry.documents, 0);
            testCase.verifyGreaterThan(dry.ingested, 0, ...
                'The fixture records its videos by location, so there is something to copy in.');
            done = testCase.Dataset.makeSelfContained();
            testCase.verifyEqual(done.ingested, dry.ingested);
            testCase.verifyEqual(done.withByLocation, dry.withByLocation);
            again = testCase.Dataset.makeSelfContained('DryRun', true);
            testCase.verifyEqual(again.ingested, 0, 'Nothing is left by location.');
            testCase.verifyEqual(again.documents, dry.documents, 'No document was lost.');
        end
    end

    methods
        function docs = sessionDocuments(testCase, sid, ds)
            arguments
                testCase (1,1) matlab.unittest.TestCase
                sid {mustBeText}
                ds = testCase.Dataset
            end
            found = ds.database_search(ndi.query('base.session_id', 'exact_string', sid, ''));
            docs = cellfun(@(d) d.document_properties, found, 'UniformOutput', false);
        end
    end
end

function [links, kinds] = linkRelations(ds, entityId)
% the relations of DS whose child is ENTITYID and whose method records how it
% is in the dataset (ndi.v2.sessionLinkOf), and their kinds
arguments
    ds
    entityId {mustBeText}
end
q = ndi.query('', 'isa', 'directed_relation', '') & ...
    ndi.query('', 'depends_on', 'child_id', entityId);
rels = ds.database_search(q);
links = {};
kinds = {};
for k = 1:numel(rels)
    kind = ndi.v2.sessionLinkOf(rels{k}).kind;
    if ~isempty(kind)
        links{end+1} = rels{k}; %#ok<AGROW>
        kinds{end+1} = kind; %#ok<AGROW>
    end
end
end

function id = datasetDocId(ds)
% the id of DS's one `dataset` entity document
arguments
    ds
end
d = ds.database_search(ndi.v2.isaQuery('dataset'));
d = d(cellfun(@(x) strcmp(ndi.v2.kindOf(x.document_properties), 'dataset'), d));
id = '';
if isscalar(d)
    id = d{1}.id();
end
end

function tf = isAbsolutePath(p)
arguments
    p {mustBeText}
end
tf = startsWith(p, '/') || startsWith(p, '\') || ~isempty(regexp(p, '^[A-Za-z]:', 'once'));
end

function ids = idsOf(docs)
arguments
    docs
end
ids = cellfun(@(d) ndi.document.idOf(d), docs, 'UniformOutput', false);
end

function p = canonical(p)
arguments
    p
end
p = char(java.io.File(p).getCanonicalPath());
end

function [docId, name] = ingestedFile(docs)
% a document of DOCS with an ingested file, and that file's name ('' if none)
arguments
    docs
end
docId = ''; name = '';
for i = 1:numel(docs)
    d = docs{i};
    if ~isfield(d, 'files') || ~isfield(d.files, 'file_info') || isempty(d.files.file_info)
        continue;
    end
    fi = d.files.file_info;
    if iscell(fi), fi = [fi{:}]; end
    for a = 1:numel(fi)
        L = fi(a).locations;
        if iscell(L), L = [L{:}]; end
        if any(arrayfun(@(x) isfield(x, 'ingest') && logical(x.ingest), L))
            docId = ndi.document.idOf(d);
            name = char(fi(a).name);
            return;
        end
    end
end
end
