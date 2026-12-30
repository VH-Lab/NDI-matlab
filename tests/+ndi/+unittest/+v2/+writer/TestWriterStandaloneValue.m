classdef TestWriterStandaloneValue < matlab.unittest.TestCase
%TESTWRITERSTANDALONEVALUE The v2 writer's standalone value kind.
%
%   [The writer's further kinds] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27;
%   VH-Lab/NDI-matlab#1506) adds a standalone value kind: a value document
%   (its class is its value kind: `mass`, `score`, `label`, ...) that
%   statements and relations name by `value_id`. Builder's choice of key:
%   its value kind and canonical value (the value cell as built, without
%   the source_* fields that say how it was written), with its dimensions,
%   covariates and key_id documents in order.
%
%   Templates are read from the loaded did-schema class files
%   (ndi.v2.writer.kindSpec, DID_SCHEMA_PATH); rows are planned against
%   ndi.unittest.v2.writer.fakeContext. Filtered when did2.build or a v2
%   schema with `entity` and `mass` is missing.

    properties
        Store
        Ctx
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            c = did2.schema.cache.shared();
            testCase.assumeTrue(c.hasClass('mass'), 'the loaded schema has no mass');
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
        end
    end

    methods (Test)
        function testTheTemplateIsTheValueKindsClass(testCase)
            v = ndi.v2.writer.kindSpec('value', 'mass');
            testCase.verifyEqual(v.kind, 'value');
            testCase.verifyEqual(v.className, 'mass');
            testCase.verifyEqual(v.valueCell, 'mass', 'its value is the value cell, as a statement''s');
            testCase.verifyTrue(any(strcmp(v.chain, 'value')));
            cols = {v.main.path};
            testCase.verifyTrue(any(strcmp(cols, 'mass.source_numeric')));
            testCase.verifyFalse(any(strcmp(cols, 'entity_id')), 'a value is about no entity');
            testCase.verifyFalse(any(strcmp(cols, 'data_type')), 'data_type is derived');
            testCase.verifyError(@() ndi.v2.writer.kindSpec('value', 'observation'), ...
                'ndi:v2:writer:notAValueKind');
            testCase.verifyError(@() ndi.v2.writer.kindSpec('value', 'value'), ...
                'ndi:v2:writer:notAValueKind', 'the abstract value class is no value kind');
            testCase.verifyError(@() ndi.v2.writer.kindSpec('value', 'clock_alignment'), ...
                'ndi:v2:writer:ownKind');
        end

        function testAValueIsKeyedByItsKindAndCanonicalValue(testCase)
            v = ndi.v2.writer.kindSpec('value', 'mass');
            rows = sheet('main', {'mass.source_numeric', 'mass.source_unit.name'}, {24.1, 'gram'; 22.7, 'gram'});
            [r, w] = testCase.plan(part('values', v, rows));
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 2);
            testCase.verifyEqual(w.adds{1}.document_class.class_name, 'mass');
            testCase.verifyEqual(w.adds{1}.mass.grams, 24.1, 'AbsTol', 1e-12, 'its canonical number is derived');
            ids = {r.per_row.id};
            testCase.verifyNotEqual(ids{1}, ids{2});
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % a re-run finds both
            r = testCase.plan(part('values', v, rows));
            testCase.verifyEqual(r.outcomes.unchanged, 2);
            testCase.verifyEqual({r.per_row.id}, ids);
            % the same value twice in one call is one key
            r = testCase.plan(part('values', v, sheet('main', rows.columns, [rows.cells(1, :); rows.cells(1, :)])));
            testCase.verifyEqual(r.outcomes.refused, 2);
            % a changed number is another value, not a new version
            rows.cells{2, 1} = 23.0;
            r = testCase.plan(part('values', v, rows));
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyEqual(r.outcomes.new_version, 0);
            % a statement of the same value kind is not a standalone value
            testCase.seedMouse();
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
                struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
            [r, w] = testCase.plan(part('weights', obs, sheet('main', ...
                {'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
                {'mouse_0001', 24.1, 'gram', 'session_2026_12_01'})));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(part('values', v, rows));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'the statement is not found as a value');
        end

        function testTheSameValueWrittenTwoWaysIsOneDocument(testCase)
            % the key is the canonical value: 24.1 gram and 24100 milligram
            % differ only in how they were written (source_numeric,
            % source_unit), so they match one document
            v = ndi.v2.writer.kindSpec('value', 'mass');
            cols = {'mass.source_numeric', 'mass.source_unit.name'};
            [r, w] = testCase.plan(part('values', v, sheet('main', cols, {24.1, 'gram'})));
            testCase.assertEmpty(r.refusals);
            id = r.per_row(1).id;
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(part('values', v, sheet('main', cols, {24100, 'milligram'})), ...
                'Reason', 'written in milligrams');
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.per_row(1).id, id, 'the same document');
            testCase.verifyEqual(r.outcomes.create, 0, 'no second document');
            % in one call, the two are one key
            r = testCase.plan(part('values', v, sheet('main', cols, {24.1, 'gram'; 24100, 'milligram'})));
            testCase.verifyEqual(r.outcomes.refused, 2);
            % a different canonical value is another document
            r = testCase.plan(part('values', v, sheet('main', cols, {24.2, 'gram'})));
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyNotEqual(r.per_row(1).id, id);
        end

        function testDimensionsCovariatesAndKeysAreInTheKey(testCase)
            % a stored value that differs from the row only in its
            % dimensions, its covariates or its key_id documents is another
            % document: the row does not find it, and creates its own
            v = ndi.v2.writer.kindSpec('value', 'mass');
            rows = sheet('main', {'mass.source_numeric', 'mass.source_unit.name'}, {24.1, 'gram'});
            twinId = '0123456789abcdef_00000000000000aa';
            changes = {'none', 'dimensions', 'covariates', 'key_id'};
            for k = 1:numel(changes)
                [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
                [r, w] = testCase.plan(part('values', v, rows));
                testCase.assertEmpty(r.refusals);
                id = r.per_row(1).id;
                ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
                % the stored value, moved to another id and changed in one part
                twin = testCase.Store(id);
                twin.id = twinId;
                switch changes{k}
                    case 'dimensions'
                        twin.dimensions = struct('term', struct('node', 'EMPTY:0000999', 'name', 'row'), 'n', 3);
                    case 'covariates'
                        twin.covariates = struct('variable', struct('node', 'NCIT:C16612', 'name', 'Gene'), ...
                            'along', 1, 'key', 0);
                    case 'key_id'
                        twin.depends_on(end+1) = struct('name', 'key_id', ...
                            'document_id', 'fedcba9876543210_00000000000000bb');
                end
                remove(testCase.Store, id);
                testCase.Store(twinId) = twin;
                r = testCase.plan(part('values', v, rows));
                testCase.verifyEmpty(r.refusals, changes{k});
                if strcmp(changes{k}, 'none')
                    testCase.verifyEqual(r.per_row(1).id, twinId, ...
                        'the stored value is found at its id (the control)');
                    testCase.verifyEqual(r.outcomes.create, 0);
                else
                    testCase.verifyEqual(r.outcomes.create, 1, sprintf('different %s: a new document', changes{k}));
                    testCase.verifyNotEqual(r.per_row(1).id, twinId, changes{k});
                end
            end
        end

        function testAStatementNamesAValueOfTheSameCall(testCase)
            % value rows are planned before statements and relations, so a
            % value_id finds a value the call writes, whatever the part order
            testCase.seedMouse();
            v = ndi.v2.writer.kindSpec('value', 'mass');
            vals = sheet('main', {'mass.source_numeric', 'mass.source_unit.name'}, {24.1, 'gram'});
            r = testCase.plan(part('values', v, vals));
            testCase.assertEmpty(r.refusals);
            vid = r.per_row(1).id;
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
                struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
            testCase.assertTrue(any(strcmp({obs.main.path}, 'value_id')), 'a statement has its value_id column');
            bw = sheet('main', {'entity', 'frame', 'value_id'}, {'mouse_0001', 'session_2026_12_01', vid});
            [r, w] = testCase.plan([part('statements', obs, bw), part('values', v, vals)]);
            testCase.verifyEmpty(r.refusals, 'the statement finds the value the call writes');
            testCase.verifyEqual(r.outcomes.create, 2);
            isObs = cellfun(@(b) strcmp(b.document_class.class_name, 'observation'), w.adds);
            testCase.verifyEqual(edgeOf(w.adds{isObs}, 'value_id'), vid);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan([part('statements', obs, bw), part('values', v, vals)]);
            testCase.verifyEqual(r.outcomes.unchanged, 2);
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end

        function seedMouse(testCase)
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = testCase.plan([part('sessions', ses, sheet('main', {'local_identifier'}, {'session_2026_12_01'})), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'}))]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end
    end
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end

function id = edgeOf(b, name)
id = '';
for k = 1:numel(b.depends_on)
    if strcmp(b.depends_on(k).name, name)
        id = b.depends_on(k).document_id;
    end
end
end
