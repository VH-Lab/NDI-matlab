classdef TestSecondPassWritesFlat < matlab.unittest.TestCase
%TESTSECONDPASSWRITESFLAT The second pass writes its bodies flat, with no nested body in memory.
%
%   Waltham-Data-Science/did-schema#569; did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-15 [no nested v2 governs stored documents]: in-memory working
%   shapes may stay nested "until a cleanup issue rewrites them flat:
%   ... NDI-matlab's second pass (ndi.v2.setBlockField, ndi.v2.layoutBody)".
%
%   The tests check that
%     - ndi.migrate.internal.etaShape's writers (entity, statement, relation)
%       return a flat body: a top-level `id` and creation timestamp, no
%       `base` and no class block, each field under the name the loaded
%       schema gives it (`entity_type`, the kind's cell);
%     - ndi.v2.setBlockField writes a flat document's field at its top
%       level, and refuses a body with class blocks
%       ('ndi:v2:setBlockField:notFlat') rather than writing into a block;
%     - no source file holds ndi.v2.layoutBody any more (it is the test
%       fixture ndi.unittest.fixtures.flatBody).
%
%   Filtered (never passed) without did2.build or a v2 DID_SCHEMA_PATH.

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
        function testAnEntityIsWrittenFlat(testCase)
            S = ndi.migrate.internal.etaShape;
            b = S.entity('organism', struct('local_identifier', 'mouse 7@lab', ...
                'name', 'mouse 7'), 'Datestamp', '2026-12-16T00:00:00.000Z');
            testCase.verifyTrue(ndi.v2.isFlatDocument(b), 'the entity is a flat document');
            testCase.verifyFalse(isfield(b, 'base'), 'no base block');
            testCase.verifyFalse(isfield(b, 'entity'), 'no entity block');
            testCase.verifyNotEmpty(b.id);
            stamp = ndi.v2.flatFieldName('base', 'creation_timestamp');
            testCase.verifyEqual(b.(stamp), '2026-12-16T00:00:00.000Z');
            typeName = ndi.v2.flatFieldName('entity', 'type');
            testCase.verifyTrue(isfield(b, typeName), ['the type is written ' typeName]);
            testCase.verifyEqual(S.entityType(b), 'organism');
            testCase.verifyEqual(b.local_identifier, 'mouse 7@lab');
            testCase.verifyEqual(b.name, 'mouse 7');
        end

        function testAStatementsCellIsNamedForItsKind(testCase)
            S = ndi.migrate.internal.etaShape;
            v = S.term('NCBITaxon:10090', 'Mus musculus');
            b = S.statement('assertion', 'term', 'entity_1', S.term('NCIT:C45293', 'Species'), v);
            testCase.verifyTrue(ndi.v2.isFlatDocument(b));
            for blk = {'base', 'statement', 'assertion', 'term'}
                testCase.verifyFalse(isfield(b, blk{1}) && isstruct(b.(blk{1})) ...
                    && isfield(b.(blk{1}), 'value'), ['no `' blk{1} '` block holding a value']);
            end
            cellName = ndi.v2.valueCellName('term');
            testCase.verifyTrue(isfield(b, cellName), ['the cell is `' cellName '`']);
            testCase.verifyEqual(S.termValue(b), v);
            testCase.verifyEqual(S.variable(b), S.term('NCIT:C45293', 'Species'));
            testCase.verifyEqual(S.aboutId(b), 'entity_1');
        end

        function testARelationIsWrittenFlat(testCase)
            S = ndi.migrate.internal.etaShape;
            b = S.relation('child_1', 'parent_1', 'part_of', 'Order', 2);
            testCase.verifyTrue(ndi.v2.isFlatDocument(b));
            testCase.verifyFalse(isfield(b, 'directed_relation'), 'no directed_relation block');
            testCase.verifyEqual(b.order, 2);
            [c, p] = S.relationEnds(b);
            testCase.verifyEqual({c, p}, {'child_1', 'parent_1'});
        end

        function testSetBlockFieldWritesAFlatDocumentAtItsTopLevel(testCase)
            flat = struct('document_class', struct('class_name', 'entity'), ...
                'depends_on', struct('name', {}, 'value', {}), 'id', 'e1');
            out = ndi.v2.setBlockField(flat, 'entity', 'local_identifier', 'x');
            testCase.verifyEqual(out.local_identifier, 'x');
            testCase.verifyFalse(isfield(out, 'entity'), 'no entity block is made');
        end

        function testSetBlockFieldRefusesANestedBody(testCase)
            % [no nested v2 governs stored documents] (Jess Haley,
            % 2026-12-15; did-schema#569): a body with class blocks is not
            % written into, in either of its blocks
            nested = struct('document_class', struct('class_name', 'entity'), ...
                'depends_on', struct('name', {}, 'value', {}), ...
                'base', struct('id', 'e1', 'creation_timestamp', '2026-12-16T00:00:00.000Z'), ...
                'entity', struct('local_identifier', 'old'));
            testCase.verifyError(@() ndi.v2.setBlockField(nested, 'entity', ...
                'local_identifier', 'x'), 'ndi:v2:setBlockField:notFlat');
            testCase.verifyError(@() ndi.v2.setBlockField(nested, 'statement', ...
                'notes', 'x'), 'ndi:v2:setBlockField:notFlat', ...
                'a block the body does not hold yet is not made either');
            % a body with a top-level `id` beside a `base` block is not flat
            mixed = nested;
            mixed.id = 'e1';
            testCase.verifyError(@() ndi.v2.setBlockField(mixed, 'entity', ...
                'local_identifier', 'x'), 'ndi:v2:setBlockField:notFlat');
            % a struct with no envelope is not a document
            testCase.verifyError(@() ndi.v2.setBlockField(struct('id', 'e1'), ...
                'entity', 'local_identifier', 'x'), 'ndi:v2:setBlockField:notFlat');
        end

        function testNoSourceFileHoldsLayoutBody(testCase)
            testCase.verifyEmpty(which('ndi.v2.layoutBody'), ...
                'ndi.v2.layoutBody is gone from the source: the second pass writes flat');
            testCase.verifyNotEmpty(which('ndi.unittest.fixtures.flatBody'), ...
                'the test fixture that writes a hand-built body flat');
        end
    end
end
