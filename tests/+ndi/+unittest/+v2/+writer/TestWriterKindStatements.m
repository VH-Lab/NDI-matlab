classdef TestWriterKindStatements < matlab.unittest.TestCase
%TESTWRITERKINDSTATEMENTS The v2 writer warns, never refuses, on an entity of a kind-defined type with no kind statement.
%
%   [Kind-defining statements] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27;
%   VH-Lab/NDI-matlab#1501): "the writer and the corpus checks warn, never
%   refuse, on an entity of such a type with no kind statement".
%
%   The report's kind_statements (ndi.v2.writer.plan) gives its denominator
%   (inspected: the entity rows the call creates or versions; kind_defined:
%   those of a kind-defined type) before its count, finds a kind statement
%   in the call or in the store, and is "not measured", never "none", when
%   there is nothing to read. In the fake context (ndi.unittest.v2.writer.
%   fakeContext) species states an organism's kind.
%
%   Rows are planned against ndi.unittest.v2.writer.fakeContext on the
%   loaded did-schema class files. Filtered when did2.build or a v2 schema
%   with `entity` is missing.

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
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
        end
    end

    methods (Test)
        function testAnOrganismWithNoSpeciesIsWarnedNotRefused(testCase)
            % two mice and a session; only mouse_0001's species is stated,
            % in the same call
            [r, w] = testCase.plan([sessionPart(), micePart({'mouse_0001'; 'mouse_0002'}), ...
                speciesPart({'mouse_0001'})]);
            testCase.verifyEmpty(r.refusals, 'a missing kind statement refuses nothing');
            K = r.kind_statements;
            testCase.verifyTrue(K.measured);
            testCase.verifyEqual(K.kinds, 2, 'the fake registry''s two kind rows');
            testCase.verifyEqual(K.flag, 'kind_defining');
            testCase.verifyEqual(K.inspected, 3, 'the denominator: the session and the two mice');
            testCase.verifyEqual(K.kind_defined, 2, 'the mice: a session is not a kind-defined type');
            testCase.verifyEqual(K.count, 1);
            testCase.assertNumElements(K.entities, 1);
            testCase.verifyEqual(K.entities(1).label, 'mouse_0002');
            testCase.verifyEqual(K.entities(1).part, 'mice');
            testCase.verifyEqual(K.entities(1).row, 2);
            testCase.verifyEqual(K.entities(1).entity_type, 'COB:0000022');
            testCase.verifyEqual(K.entities(1).variable.node, 'NCBITaxon:1');
            testCase.verifyEqual(K.entities(1).id, r.per_row(3).id);
            testCase.verifyEqual(r.outcomes.create, 4, 'every row is written all the same');
            isEntity = cellfun(@(b) strcmp(b.document_class.class_name, 'entity'), w.adds);
            testCase.verifyEqual(nnz(isEntity), 3);
        end

        function testAStoredKindStatementCountsAndARetractedOneDoesNot(testCase)
            [r, w] = testCase.plan([sessionPart(), micePart({'mouse_0001'})]);
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(r.kind_statements.count, 1, 'no species yet');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w] = testCase.plan(speciesPart({'mouse_0001'}));
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual([r.kind_statements.inspected r.kind_statements.count], [0 0], ...
                'a call that writes no entity inspects none');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % a new version of the mouse: its species is in the store
            [r, w] = testCase.plan(micePart({'mouse_0001'}, 'a note'), 'Reason', 'noted');
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.new_version, 1);
            K = r.kind_statements;
            testCase.verifyEqual([K.inspected K.kind_defined K.count], [1 1 0]);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            % an unchanged mouse is not written, so not inspected
            r = testCase.plan(micePart({'mouse_0001'}, 'a note'));
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            testCase.verifyEqual(r.kind_statements.inspected, 0);
            % the species retracted: the next version is warned
            [r, w] = testCase.plan(speciesPart({'mouse_0001'}), 'Mode', 'retract', 'Reason', 'wrong animal');
            testCase.assertEmpty(r.refusals);
            testCase.verifyFalse(r.kind_statements.measured, 'a retraction writes no entity');
            testCase.verifyNotEmpty(r.kind_statements.why);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(micePart({'mouse_0001'}, 'another note'), 'Reason', 'noted again');
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.new_version, 1);
            testCase.verifyEqual([r.kind_statements.inspected r.kind_statements.count], [1 1]);
        end

        function testNotMeasuredWithoutKindRows(testCase)
            parts = [sessionPart(), micePart({'mouse_0001'})];
            testCase.Ctx = rmfield(testCase.Ctx, 'kindDefining');
            r = testCase.plan(parts);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyFalse(r.kind_statements.measured, 'not measured, never "none"');
            testCase.verifyNotEmpty(r.kind_statements.why);
            testCase.verifyEqual(r.kind_statements.inspected, 0);
            % a registry that flags nothing: not measured either
            reg = struct('subject_statement_bindings', {{struct('variable', ...
                struct('node', 'NCBITaxon:1', 'name', 'species'), 'kind_defining', false)}});
            testCase.Ctx.kindDefining = ndi.v2.writer.kindDefining(reg);
            r = testCase.plan(parts);
            testCase.verifyFalse(r.kind_statements.measured);
            testCase.verifyTrue(contains(r.kind_statements.why, '1 rows read, 0 flagged'), ...
                r.kind_statements.why);
        end

        function testTheOldSpellingIsReadToo(testCase)
            % a registry before did-schema#710: subject_defining and no
            % kind_of; Species takes organism from the decision's table
            reg = struct();
            reg.subject_statement_bindings = {struct('variable', ...
                struct('node', 'NCIT:C45293', 'name', 'Species'), 'subject_defining', true)};
            reg.entity_type_bindings = {struct('type', 'organism', 'handle', 'organism', 'node', 'COB:0000022')};
            testCase.Ctx.kindDefining = ndi.v2.writer.kindDefining(reg);
            r = testCase.plan([sessionPart(), micePart({'mouse_0001'}), speciesPart({'mouse_0001'})]);
            testCase.verifyEmpty(r.refusals);
            K = r.kind_statements;
            testCase.verifyTrue(K.measured);
            testCase.verifyEqual(K.flag, 'subject_defining');
            testCase.verifyEqual(K.kind_defined, 1);
            testCase.verifyEqual(K.count, 1, ...
                'the fake''s species (NCBITaxon:1) is not Species (NCIT:C45293)');
            testCase.verifyEqual(K.entities(1).variable.node, 'NCIT:C45293');
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end
    end
end

function p = sessionPart()
ses = ndi.v2.writer.kindSpec('entity', 'Session');
p = part('sessions', ses, sheet('main', {'local_identifier'}, {'session_2026_12_01'}));
end

function p = micePart(ids, note)
org = ndi.v2.writer.kindSpec('entity', 'organism');
if nargin < 2
    p = part('mice', org, sheet('main', {'local_identifier'}, ids));
else
    p = part('mice', org, sheet('main', {'local_identifier', 'notes'}, [ids, repmat({note}, numel(ids), 1)]));
end
end

function p = speciesPart(ids)
sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
cells = [ids, repmat({'species', 'NCBITaxon:10090', 'Mus musculus'}, numel(ids), 1)];
p = part('species', sp, sheet('main', {'entity', 'variable.name', 'term.node', 'term.name'}, cells));
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
