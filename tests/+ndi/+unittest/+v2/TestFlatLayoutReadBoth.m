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
%   Every v2 document is flat. The documents are built on the loaded
%   schema (did-schema `main`, flat). A did_v1 `subject` document (stamped
%   did_v1 by ndi.database.internal.stampV1Write) is stored beside them.
%   Until 2026-12-12 the class also compared each query and read on a nested
%   schema set; that layout's code is removed ([no nested v2; layout switch
%   is temporary]).
%
%   The tests check that
%     - the rewritten queries (the class-qualified forms of
%       ndi.v2.blockQuery, fieldQuery, termQuery, vocabQuery and
%       ndi.v2.classFieldQuery) ask the flat path with `isa <class>`, keep a
%       did_v1 class's path nested, and ask no pre-2026-10-08 block name;
%     - ndi.v2.blockOf, hasBlock, blockStruct and ndi.document/id read a
%       flat document, and a flat field of another class is not read;
%     - in one did2 database, the rewritten queries find the flat documents
%       and the did_v1 document, and the nested string they replace no
%       longer finds the flat document: the switch-window reads ([class-
%       prefixed reads through the switch window], [base.id read through
%       the switch window], Jess Haley) were removed with the switch
%       (did-schema#556); `id` finds a flat document, `base.id` a did_v1
%       one, and ndi.v2.idQuery either;
%     - ndi.vintage.docsById reads flat entities by key, as their
%       top-level fields, with no whole-document search.
%
%   Filtered (never passed) without did2.build, a v2 DID_SCHEMA_PATH, or
%   (for the database test) mksqlite.

    properties
        Src = ''          % the loaded schema set
        Sid = ''
        Entities = {}     % flat entity bodies, built on the loaded schema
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
            loaded = did2.schema.cache.shared();
            testCase.Src = loaded.schemaPath;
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
        end
    end

    methods (Test)

        % ---- the switch ----------------------------------------------------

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
            % an entity's type: its flat name (`entity_type` where the
            % schema declares it, [timestamps, entity_type and text_kind]), no block
            testCase.verifyEqual(ndi.v2.layoutPath('entity', 'type.node'), ...
                [ndi.v2.flatFieldName('entity', 'type') '.node']);
            testCase.verifyFalse(startsWith(ndi.v2.layoutPath('entity', 'type.node'), 'entity.'));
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
            testCase.verifyEqual(ndi.v2.blockOf(f, 'entity', 'type'), did2.document.entityTypeOf(n));
            testCase.verifyEqual(ndi.v2.blockOf(f, 'statement', 'local_identifier', 'none'), 'none', ...
                'a field is read for its own class only');
            testCase.verifyTrue(ndi.v2.hasBlock(f, 'entity'));
            testCase.verifyTrue(ndi.v2.hasBlock(f, ndi.v2.rootClassName()), ...
                'the root class (`base`, or `document` on did-schema main) is in every chain');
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
            % 2026-12-03): "it is removed with the switch (step 10), after
            % which only the flat path ... is read" (did-schema#556)
            testCase.verifyEmpty(find_(ndi.query('entity.local_identifier', 'exact_string', ...
                'mouse 7@flat.lab', '')), ...
                'the nested string no longer reads the flat entity');
            testCase.verifyEqual(find_(ndi.v2.blockQuery({'subject', 'local_identifier'}, ...
                'exact_string', 'mouse 9@flat.lab', '')), {v1Id}, 'the did_v1 subject, by its v1 path');
            testCase.verifyEqual(find_(ndi.v2.blockQuery({'subject', 'local_identifier'}, ...
                'exact_string', 'mouse 8@flat.lab', '')), ids(2), 'the flat entity, by its flat path');
            testCase.verifyEqual(find_(ndi.query('', 'isa', 'entity', '') & ...
                ndi.v2.vocabQuery({'entity', 'type'}, 'entity_type', 'organism')), sort(ids));
            % [base.id read through the switch window] was removed with the
            % switch (did-schema#556): each shape by its own id path, and
            % ndi.v2.idQuery (`id` or `base.id`) finds either
            testCase.verifyEqual(find_(ndi.query('id', 'exact_string', ids{2}, '')), ids(2));
            testCase.verifyEmpty(find_(ndi.query('base.id', 'exact_string', ids{2}, '')));
            testCase.verifyEqual(find_(ndi.query('base.id', 'exact_string', v1Id, '')), {v1Id});
            testCase.verifyEmpty(find_(ndi.query('id', 'exact_string', v1Id, '')));
            testCase.verifyEqual(find_(ndi.v2.idQuery('exact_string', ids{2})), ids(2));
            testCase.verifyEqual(find_(ndi.v2.idQuery('exact_string', v1Id)), {v1Id});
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
                    did2.document.entityTypeOf(testCase.Entities{k}));
                testCase.verifyTrue(isfield(d.document_properties, 'depends_on'));
            end
        end
    end

    methods (Access = private)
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
% S as the flat layout holds it: a document already flat (built on the
% loaded schema) as it is; otherwise the envelope kept and every block's
% fields merged into the top level. A name two blocks hold is an error.
if isstruct(s) && ~isfield(s, 'base') && isfield(s, 'id')
    f = s;
    return;
end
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

