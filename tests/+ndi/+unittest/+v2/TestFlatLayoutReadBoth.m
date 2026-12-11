classdef TestFlatLayoutReadBoth < matlab.unittest.TestCase
%TESTFLATLAYOUTREADBOTH NDI reads flat v2 documents on a flat schema, and is unchanged on a nested one.
%
%   Step 4 of the flat-layout plan (Waltham-Data-Science/did-schema#414),
%   after DID-matlab's step 3 (VH-Lab/DID-matlab#576). did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley:
%   2026-11-30 [flat document layout is the target]; 2026-12-01 [no nested
%   v2; layout switch is temporary], [shared-name query allowed];
%   2026-12-02 [queries rewritten to flat paths by hand], [base.id read
%   through the switch window], [layout key is flat or absent].
%
%   did-schema `main` has no "layout" key, so the class setup copies the
%   loaded schema set and, in the COPY only, adds `"layout": "flat"` to
%   did_schema_meta.json (a text insertion), as DID-matlab's
%   testBuildFlatLayoutReadBoth does. Documents are built with today's
%   (nested) builders on the loaded schema, then flattened here (blocks
%   merged into the top level, `base.id` -> `id`), because the writers
%   change only in step 7. A did_v1 `subject` document (stamped did_v1 by
%   ndi.database.internal.stampV1Write) is stored beside them.
%
%   The tests check that
%     - ndi.v2.isFlat reads the key, and the loaded schema reads nested;
%     - on the NESTED schema every rewritten query (the class-qualified
%       forms of ndi.v2.blockQuery, fieldQuery, termQuery, vocabQuery and
%       ndi.v2.classFieldQuery) is exactly today's query;
%     - on the FLAT schema they ask the flat path with `isa <class>`, keep a
%       did_v1 class's path nested, and ask no pre-2026-10-08 block name;
%     - ndi.v2.blockOf, hasBlock, blockStruct and ndi.document/id read
%       either shape, and a flat field of another class is not read;
%     - in one did2 database on the flat schema, the rewritten queries find
%       the flat documents and the did_v1 document, and the nested string
%       they replace also finds the flat document while the switch window
%       is open ([class-prefixed reads through the switch window], Jess
%       Haley, 2026-12-03; DID-matlab #599);
%     - ndi.vintage.docsById reads flat entities by key, as their
%       top-level fields, with no whole-document search.
%
%   Filtered (never passed) without did2.build, DID-matlab's isFlat
%   (VH-Lab/DID-matlab#576), a v2 DID_SCHEMA_PATH, or (for the database
%   test) mksqlite.

    properties
        Src = ''          % the loaded schema set (did-schema main: nested)
        Tmp = ''          % its copy with "layout": "flat"
        NestedIsFlat = true
        Sid = ''
        Entities = {}     % nested entity bodies, built on the loaded schema
        V1 = struct()     % a did_v1 subject body
    end

    methods (TestClassSetup)
        function fixture(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
            % a nested schema set, whichever the run loaded (on a flat run, the
            % did-schema main set at DID_NESTED_SCHEMA_PATH): the premise is a
            % nested schema beside a flat copy of it (did-schema #414)
            nested = ndi.unittest.flat.useNestedSchema(testCase);
            testCase.assumeTrue(ismethod(nested, 'isFlat') && ...
                any(strcmp(methods('did2.document'), 'idOf')), ...
                'DID-matlab has no isFlat / idOf (VH-Lab/DID-matlab#576)');
            testCase.Src = nested.schemaPath;
            testCase.NestedIsFlat = nested.isFlat();
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
            testCase.Sid = char(did.ido.unique_id());
            testCase.Entities = {
                did2.build.document('entity', struct('type', did2.build.term('', 'organism'), ...
                    'local_identifier', 'mouse 7@flat.lab'), 'SessionId', testCase.Sid), ...
                did2.build.document('entity', struct('type', did2.build.term('', 'organism'), ...
                    'local_identifier', 'mouse 8@flat.lab'), 'SessionId', testCase.Sid)};
            v1 = ndi.document('subject', 'subject.local_identifier', 'mouse 9@flat.lab', ...
                'base.session_id', testCase.Sid);
            testCase.V1 = v1.document_properties;

            tmp = tempname;
            mkdir(tmp);
            testCase.addTeardown(@() rmdir(tmp, 's'));
            did2.schema.cache.copySchemaSet(testCase.Src, tmp);
            setFlat(fullfile(tmp, 'did_schema_meta.json'));
            testCase.Tmp = tmp;
            did2.schema.cache.setSchemaPath(tmp);
            src = testCase.Src;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
        end
    end

    methods (Test)

        % ---- the switch ----------------------------------------------------

        function testTheCopyIsFlatAndTheLoadedSchemaIsNot(testCase)
            testCase.verifyFalse(testCase.NestedIsFlat, ...
                'the loaded schema (did-schema main) has no "layout" key: nested');
            testCase.verifyTrue(ndi.v2.isFlat(), 'the copy says "layout": "flat"');
        end

        % ---- queries on the nested schema: unchanged ------------------------

        function testTheRewrittenQueriesAreTodaysOnTheNestedSchema(testCase)
            testCase.onSchema(testCase.Src);
            testCase.assertFalse(ndi.v2.isFlat());
            pairs = testCase.queryPairs();
            fprintf('nested schema: %d rewritten query forms compared with today''s\n', size(pairs, 1));
            testCase.assertGreaterThan(size(pairs, 1), 0, 'the denominator');
            for k = 1:size(pairs, 1)
                testCase.verifyEqual(pairs{k, 2}().searchstructure, pairs{k, 3}().searchstructure, ...
                    sprintf('%s: the class-qualified form is not today''s query', pairs{k, 1}));
            end
        end

        function testTheNestedSchemaReadsTheIdAndBlocksAsBefore(testCase)
            testCase.onSchema(testCase.Src);
            n = testCase.Entities{1};
            f = flatten(n);
            testCase.verifyFalse(ndi.v2.isFlatDocument(f), ...
                'on a nested schema no document is read flat');
            testCase.verifyEqual(ndi.v2.blockOf(n, 'entity', 'local_identifier'), 'mouse 7@flat.lab');
            testCase.verifyEmpty(ndi.v2.blockOf(f, 'entity', 'local_identifier'), ...
                'a flat-shaped struct is not read flat on a nested schema');
            testCase.verifyTrue(ndi.v2.hasBlock(n, 'entity'));
            testCase.verifyEqual(ndi.v2.blockStruct(n, 'entity'), n.entity);
            testCase.verifyEqual(ndi.document(n).id(), ndi.document.idOf(n));
            testCase.verifyEqual(ndi.v2.layoutPath('entity', 'local_identifier'), 'entity.local_identifier');
        end

        % ---- queries on the flat schema --------------------------------------

        function testAClassFieldQueryAsksTheFlatPathOfItsClass(testCase)
            q = ndi.v2.classFieldQuery('entity', 'local_identifier', 'exact_string', 'x', '');
            ss = flatTerms(q.searchstructure);
            testCase.verifyTrue(hasTerm(ss, '', 'isa', 'entity'), 'isa entity');
            testCase.verifyTrue(hasTerm(ss, 'local_identifier', 'exact_string', 'x'));
            testCase.verifyFalse(any(strcmp({ss.field}, 'entity.local_identifier')), ...
                'no nested v2 path ([no nested v2; layout switch is temporary])');
            % a did_v1 class is stored nested on either layout
            q1 = ndi.v2.classFieldQuery('subject', 'local_identifier', 'exact_string', 'x', '');
            testCase.verifyEqual({q1.searchstructure.field}, {'subject.local_identifier'});
            testCase.verifyEqual(ndi.v2.layoutPath('entity', 'type.node'), 'type.node');
            testCase.verifyEqual(ndi.v2.layoutPath('subject', 'local_identifier'), 'subject.local_identifier');
        end

        function testTheHelpersAskNoNestedV2PathOnTheFlatSchema(testCase)
            pairs = testCase.queryPairs();
            fprintf('flat schema: %d rewritten query forms checked for nested v2 paths\n', size(pairs, 1));
            for k = 1:size(pairs, 1)
                % the nested path of the pair's V_eta class, or of a name
                % that class's block had before 2026-10-08, is not asked for
                ss = flatTerms(pairs{k, 2}().searchstructure);
                fields = {ss.field};
                blocks = ndi.v2.vetaAliases(pairs{k, 4});
                bad = fields(cellfun(@(x) any(startsWith(x, strcat(blocks, '.'))), fields));
                testCase.verifyEmpty(bad, sprintf('%s asks a nested v2 path: %s', ...
                    pairs{k, 1}, strjoin(bad, ', ')));
                testCase.verifyTrue(hasTerm(ss, '', 'isa', pairs{k, 4}), ...
                    sprintf('%s: no isa %s', pairs{k, 1}, pairs{k, 4}));
            end
            % the old (pre-2026-10-08) block name is not asked for
            ss = flatTerms(ndi.v2.fieldQuery({'statement', 'variable.name'}, 'exact_string', 'v').searchstructure);
            testCase.verifyEqual(sort(unique({ss.field})), sort({'', 'variable.name'}));
            % a v1 class and the entity it merged into: the v1 path kept, the entity flat
            ss = flatTerms(ndi.v2.blockQuery({'subject', 'local_identifier'}, 'exact_string', 'v', '').searchstructure);
            testCase.verifyTrue(any(strcmp({ss.field}, 'subject.local_identifier')), 'the did_v1 subject');
            testCase.verifyTrue(any(strcmp({ss.field}, 'local_identifier')), 'the flat entity');
            testCase.verifyTrue(hasTerm(ss, '', 'isa', 'entity'));
            % a method document's term, and an interaction's inline method term
            ss = flatTerms(ndi.v2.termQuery({'method', 'term'}, 'x').searchstructure);
            testCase.verifyTrue(any(strcmp({ss.field}, 'term.name')) && hasTerm(ss, '', 'isa', 'method'));
            ss = flatTerms(ndi.v2.termQuery({'interaction', 'method.term'}, 'x').searchstructure);
            testCase.verifyTrue(any(strcmp({ss.field}, 'method.term.name')) && hasTerm(ss, '', 'isa', 'interaction'));
        end

        % ---- reads on the flat schema ----------------------------------------

        function testTheReadersReadAFlatDocument(testCase)
            n = testCase.Entities{1};
            f = flatten(n);
            testCase.verifyTrue(ndi.v2.isFlatDocument(f));
            testCase.verifyTrue(ndi.v2.isFlatDocument(ndi.document(f)));
            testCase.verifyEqual(ndi.v2.blockOf(f, 'entity', 'local_identifier'), 'mouse 7@flat.lab');
            testCase.verifyEqual(ndi.v2.blockOf(f, 'entity', 'type'), n.entity.type);
            testCase.verifyEqual(ndi.v2.blockOf(f, 'statement', 'local_identifier', 'none'), 'none', ...
                'a field is read for its own class only');
            testCase.verifyTrue(ndi.v2.hasBlock(f, 'entity'));
            testCase.verifyTrue(ndi.v2.hasBlock(f, 'base'), 'base is in every chain');
            testCase.verifyFalse(ndi.v2.hasBlock(f, 'directed_relation'));
            testCase.verifyEqual(ndi.v2.blockStruct(f, 'entity'), f);
            testCase.verifyEmpty(ndi.v2.blockStruct(f, 'directed_relation'));
            testCase.verifyEqual(ndi.document(f).id(), ndi.document.idOf(n), 'ndi.document/id reads `id`');
            testCase.verifyEqual(did2.document.idOf(f), ndi.document.idOf(n));
            % a did_v1 document is read as stored
            v1 = testCase.V1;
            testCase.verifyFalse(ndi.v2.isFlatDocument(v1));
            testCase.verifyEqual(ndi.v2.blockOf(v1, 'subject', 'local_identifier'), 'mouse 9@flat.lab');
            testCase.verifyEqual(ndi.document(v1).id(), ndi.document.idOf(v1));
            testCase.verifyTrue(ndi.v2.hasBlock(v1, 'subject'));
        end

        % ---- one database: flat v2 beside did_v1 ----------------------------

        function testTheRewrittenQueriesFindBothShapesInOneDatabase(testCase)
            testCase.assumeFalse(isempty(which('mksqlite')), 'mksqlite is not on the path');
            file = [tempname '.sqlite'];
            db = did2.database.sqlitedb(file);
            testCase.addTeardown(@() deleteDb(db, file));
            flat = cellfun(@flatten, testCase.Entities, 'UniformOutput', false);
            v1 = ndi.database.internal.stampV1Write(did2.document(testCase.V1));
            report = db.add([cellfun(@(s) did2.document(s), flat, 'UniformOutput', false), {v1}]);
            fprintf('one flat database: %d documents (%d validated flat, %d did_v1)\n', ...
                report.documents, report.validated, report.v1_not_validated);
            testCase.assertEqual(report.documents, 3);
            testCase.verifyEqual(report.validated, 2, 'the flat entities validate on the flat schema');
            testCase.verifyEqual(report.v1_not_validated, 1);
            ids = cellfun(@(s) s.id, flat, 'UniformOutput', false);
            v1Id = ndi.document.idOf(testCase.V1);
            D = 'ndi.database.implementations.database.did2sqlite';
            find_ = @(q) sort(db.searchIds(feval([D '.toDid2Query'], q)));

            testCase.verifyEqual(find_(ndi.v2.classFieldQuery('entity', 'local_identifier', ...
                'exact_string', 'mouse 7@flat.lab', '')), ids(1));
            % [class-prefixed reads through the switch window] (Jess Haley,
            % 2026-12-03, did-schema #414; DID-matlab #599): during the switch
            % window the nested string also reads a flat document's top-level
            % field when the class is in its chain, as base.id does
            testCase.verifyEqual(find_(ndi.query('entity.local_identifier', 'exact_string', ...
                'mouse 7@flat.lab', '')), ids(1), ...
                'the nested string reads the flat entity through the switch window');
            testCase.verifyEqual(find_(ndi.v2.blockQuery({'subject', 'local_identifier'}, ...
                'exact_string', 'mouse 9@flat.lab', '')), {v1Id}, 'the did_v1 subject, by its v1 path');
            testCase.verifyEqual(find_(ndi.v2.blockQuery({'subject', 'local_identifier'}, ...
                'exact_string', 'mouse 8@flat.lab', '')), ids(2), 'the flat entity, by its flat path');
            testCase.verifyEqual(find_(ndi.query('', 'isa', 'entity', '') & ...
                ndi.v2.vocabQuery({'entity', 'type'}, 'entity_type', 'organism')), sort(ids));
            % [base.id read through the switch window]: base.id finds both shapes
            testCase.verifyEqual(find_(ndi.query('base.id', 'exact_string', ids{2}, '')), ids(2));
            testCase.verifyEqual(find_(ndi.query('base.id', 'exact_string', v1Id, '')), {v1Id});
        end

        function testDocsByIdReadsFlatEntitiesByKey(testCase)
            % ndi.vintage.docsById 'RawBlocks' reads a flat entity by key as
            % its top-level fields; it does not fall through to a whole-
            % document search of an `or` of base.id tests, which put Dab's
            % v2 getelements over [read speed margin] (Jess Haley,
            % 2026-11-06; NDI-matlab run 48839090281: elements v2 2.1 s
            % against v1 0.6 s, limit 1.7 s)
            testCase.assumeFalse(isempty(which('mksqlite')), 'mksqlite is not on the path');
            file = [tempname '.sqlite'];
            db = did2.database.sqlitedb(file);
            testCase.addTeardown(@() deleteDb(db, file));
            testCase.assumeTrue(ismethod(db, 'jsonById'), 'DID-matlab has no jsonById');
            flat = cellfun(@flatten, testCase.Entities, 'UniformOutput', false);
            db.add(cellfun(@(s) did2.document(s), flat, 'UniformOutput', false));
            ids = cellfun(@(s) s.id, flat, 'UniformOutput', false);
            S = ndi.unittest.v2.JsonReadStub(db);
            m = ndi.vintage.docsById(S, ids, 'RawBlocks', {'base', 'depends_on', 'entity'}, ...
                'LightClass', 'entity');
            fprintf('docsById on the flat schema: %d entit(ies) asked, %d whole-document search(es)\n', ...
                numel(ids), S.Searches);
            testCase.assertEqual(numel(ids), 2, 'the denominator');
            testCase.verifyEqual(S.Searches, 0, ...
                'flat entities are read by key, with no whole-document search');
            want = {'mouse 7@flat.lab', 'mouse 8@flat.lab'};
            for k = 1:numel(ids)
                d = m(ids{k});
                testCase.assertNotEmpty(d, sprintf('entity %s was not read', ids{k}));
                testCase.verifyTrue(ndi.v2.isFlatDocument(d), 'read in its flat shape');
                testCase.verifyEqual(d.id(), ids{k});
                % ndi.v2.blockOf reads document properties (a struct)
                p = d.document_properties;
                testCase.verifyEqual(ndi.v2.blockOf(p, 'entity', 'local_identifier'), want{k});
                testCase.verifyEqual(ndi.v2.blockOf(p, 'entity', 'type'), ...
                    testCase.Entities{k}.entity.type);
                testCase.verifyTrue(isfield(d.document_properties, 'depends_on'));
            end
        end
    end

    methods (Access = private)
        function onSchema(testCase, p)
            % switch the shared schema cache to P for this test, then back
            did2.schema.cache.setSchemaPath(p);
            tmp = testCase.Tmp;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(tmp));
        end

        function pairs = queryPairs(~)
            % {name, the rewritten (class-qualified) form, today's string
            % form, the V_eta class whose block the nested form names}
            pairs = {
                'classFieldQuery entity.local_identifier', ...
                    @() ndi.v2.classFieldQuery('entity', 'local_identifier', 'exact_string', 'x', ''), ...
                    @() ndi.query('entity.local_identifier', 'exact_string', 'x', ''), 'entity'
                'classFieldQuery data_body.notes', ...
                    @() ndi.v2.classFieldQuery('data_body', 'notes', 'contains_string', 'k', ''), ...
                    @() ndi.query('data_body.notes', 'contains_string', 'k', ''), 'data_body'
                'blockQuery subject.local_identifier', ...
                    @() ndi.v2.blockQuery({'subject', 'local_identifier'}, 'exact_string', 'x', ''), ...
                    @() ndi.v2.blockQuery('subject.local_identifier', 'exact_string', 'x', ''), 'entity'
                'fieldQuery statement.variable.name', ...
                    @() ndi.v2.fieldQuery({'statement', 'variable.name'}, 'exact_string', 'v'), ...
                    @() ndi.v2.fieldQuery('statement.variable.name', 'exact_string', 'v'), 'statement'
                'fieldQuery interaction.method.term.node', ...
                    @() ndi.v2.fieldQuery({'interaction', 'method.term.node'}, 'exact_string', 'OBI:0000070'), ...
                    @() ndi.v2.fieldQuery('interaction.method.term.node', 'exact_string', 'OBI:0000070'), 'interaction'
                'termQuery statement.variable', ...
                    @() ndi.v2.termQuery({'statement', 'variable'}, {'mass', 'UBERON:0000955'}), ...
                    @() ndi.v2.termQuery('statement.variable', {'mass', 'UBERON:0000955'}), 'statement'
                'termQuery method.term', ...
                    @() ndi.v2.termQuery({'method', 'term'}, 'x'), ...
                    @() ndi.v2.termQuery('method.term', 'x'), 'method'
                'termQuery interaction.method.term', ...
                    @() ndi.v2.termQuery({'interaction', 'method.term'}, 'x'), ...
                    @() ndi.v2.termQuery('interaction.method.term', 'x'), 'interaction'
                'vocabQuery entity.type', ...
                    @() ndi.v2.vocabQuery({'entity', 'type'}, 'entity_type', {'organism', 'cell'}), ...
                    @() ndi.v2.vocabQuery('entity.type', 'entity_type', {'organism', 'cell'}), 'entity'
                'vocabQuery directed_relation.relation', ...
                    @() ndi.v2.vocabQuery({'directed_relation', 'relation'}, 'relation', 'part_of'), ...
                    @() ndi.v2.vocabQuery('directed_relation.relation', 'relation', 'part_of'), 'directed_relation'
                };
        end
    end
end

function f = flatten(s)
% a nested v2 document as the flat layout holds it: the envelope kept, every
% block's fields merged into the top level (as DID-matlab's
% testBuildFlatLayoutReadBoth flattens it). A name two blocks hold is an
% error.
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
            error('TestFlatLayoutReadBoth:collision', ...
                '"%s" is held by two blocks (the second is %s).', fns{j}, b);
        end
        f.(fns{j}) = blk.(fns{j});
    end
end
end

function out = flatTerms(ss)
% every term of a search structure, the operands of each `or` included
out = struct('field', {}, 'operation', {}, 'param1', {}, 'param2', {});
for k = 1:numel(ss)
    t = ss(k);
    if strcmp(t.operation, 'or')
        out = [out, flatTerms(t.param1), flatTerms(t.param2)]; %#ok<AGROW>
    else
        out(end+1) = struct('field', t.field, 'operation', t.operation, ...
            'param1', {t.param1}, 'param2', {t.param2}); %#ok<AGROW>
    end
end
end

function tf = hasTerm(ss, field, op, param1)
tf = false;
for k = 1:numel(ss)
    if strcmp(ss(k).field, field) && strcmp(ss(k).operation, op) ...
            && (ischar(ss(k).param1) || isstring(ss(k).param1)) && strcmp(char(ss(k).param1), param1)
        tf = true;
        return;
    end
end
end

function deleteDb(db, file)
try
    db.close();
catch
end
if isfile(file)
    delete(file);
end
end

function setFlat(file)
% add "layout": "flat" as the first key of did_schema_meta.json (a text
% insertion, as DID-matlab's testBuildFlatLayoutReadBoth makes it)
if ~isfile(file)
    error('TestFlatLayoutReadBoth:anchor', ...
        'the copied schema set has no did_schema_meta.json (%s)', file);
end
txt = fileread(file);
if contains(txt, '"layout"')
    error('TestFlatLayoutReadBoth:anchor', '%s already has a "layout" key', file);
end
[s, e] = regexp(txt, '^\s*\{', 'once');
if isempty(s)
    error('TestFlatLayoutReadBoth:anchor', '%s does not start with {', file);
end
txt = [txt(1:e) newline '    "layout": "flat",' txt(e+1:end)];
fid = fopen(file, 'w');
if fid < 0
    error('TestFlatLayoutReadBoth:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
