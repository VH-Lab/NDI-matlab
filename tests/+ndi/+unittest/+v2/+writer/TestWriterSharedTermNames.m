classdef TestWriterSharedTermNames < matlab.unittest.TestCase
%TESTWRITERSHAREDTERMNAMES The writer never writes a node it picked for a name two terms share.
%
%   [one name per term, per value list] (Jess Haley, 2026-12-31, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1577): two
%   registered terms may share a name when no one value list holds both
%   ('software': IAO:0000010, an entity type, and credit:software, a
%   contributor role). A term column with no fixed list that is given the
%   shared name alone is refused, "shared name", naming every match and
%   asking for the node (ndi.v2.writer.termCheck, the writer's CTX.terms);
%   given its node it is checked as any other term. A method's `term` is such
%   a column: by its name alone it gets its registered node, or is refused
%   when the name is shared.
%
%   The context is ndi.unittest.v2.writer.fakeContext with its CTX.terms
%   wrapped: a name or node the test's own registry holds (two software
%   rows, built with did2.schema.termIndex) is checked by
%   ndi.v2.writer.termCheck over that registry, and every other term by the
%   fake's own check, so the fake's cases are unchanged.
%
%   Filtered when did2.build, did2.schema.termIndex or a v2 schema with
%   `entity` is missing. UNVERIFIED in MATLAB: written without MATLAB.

    properties
        Store
        Ctx
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.schema.termIndex')), ...
                'did2.schema.termIndex (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
            fakeTerms = testCase.Ctx.terms;
            ix = did2.schema.termIndex(struct('terms', {sharedRows()}));
            testCase.Ctx.terms = @(t) sharedOrFake(fakeTerms, ix, t);
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = ndi.v2.writer.plan([part('sessions', ses, sheet('main', {'local_identifier'}, ...
                {'session_2026_12_01'})), part('mice', org, sheet('main', {'local_identifier'}, ...
                {'mouse_0001'}))], testCase.Ctx, struct());
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end
    end

    methods (Test)
        function testANameOnlySharedNameIsRefused(testCase)
            ts = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.name'}, {'mouse_0001', 'species', 'software'});
            [r, w] = ndi.v2.writer.plan(part('statements', ts, rows), testCase.Ctx, struct());
            testCase.assertNotEmpty(r.refusals);
            f = r.refusals(1);
            testCase.verifyEqual(f.code, 'shared name');
            testCase.verifyTrue(contains(f.sentence, 'names several terms; give the node'), f.sentence);
            testCase.verifyTrue(contains(f.sentence, 'IAO:0000010') && contains(f.sentence, 'credit:software'), ...
                'every match is named, with its node');
            testCase.verifyEmpty(w.adds, 'nothing is written');
        end

        function testAMethodTermIsFilledByNameAndASharedNameIsRefused(testCase)
            % a method's `term` given by its name alone (as the stimulus
            % decoding step's planned methods are: "grating", "blank
            % screen") gets its node from the registry when one term has
            % the name, and is refused, naming every match, when several do
            ms = ndi.v2.writer.kindSpec('method');
            [r, w] = ndi.v2.writer.plan(part('methods', ms, sheet('main', {'name', 'term.name'}, ...
                {'default', 'Spike sorting'})), testCase.Ctx, struct());
            testCase.assertEmpty(r.refusals);
            testCase.assertNumElements(w.adds, 1);
            testCase.verifyEqual(w.adds{1}.term.node, 'wikidata:Q2003571', 'the node, filled from the name');
            [r, w] = ndi.v2.writer.plan(part('methods', ms, sheet('main', {'name', 'term.name'}, ...
                {'default', 'software'})), testCase.Ctx, struct());
            testCase.assertNumElements(r.refusals, 1);
            testCase.verifyEqual(r.refusals(1).code, 'shared name');
            testCase.verifyEqual(r.refusals(1).column, 'term');
            testCase.verifyTrue(contains(r.refusals(1).sentence, 'IAO:0000010') && ...
                contains(r.refusals(1).sentence, 'credit:software'), 'every match is named');
            testCase.verifyEmpty(w.adds, 'no node is picked for it, and nothing is written');
        end

        function testASharedNameGivenItsNodeIsNotRefusedAsShared(testCase)
            ts = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            rows = sheet('main', {'entity', 'variable.name', 'term.node', 'term.name'}, ...
                {'mouse_0001', 'species', 'credit:software', 'software'});
            r = ndi.v2.writer.plan(part('statements', ts, rows), testCase.Ctx, struct());
            testCase.verifyFalse(any(strcmp({r.refusals.code}, 'shared name')), ...
                'a node says which term: it is checked as any other (here, outside species'' ontologies)');
        end
    end
end

function [ok, t, why] = sharedOrFake(fakeTerms, ix, t)
% the test registry's check for a term it holds (by name or node), the fake's
% for every other
node = strtrim(char(t.node));
held = ~isempty(ndi.v2.termsNamed(strtrim(char(t.name)), ix)) || ...
    (~isempty(node) && isKey(ix.byNode, did2.schema.curieKey(node)));
if held
    [ok, t, why] = ndi.v2.writer.termCheck(ix, t);
else
    [ok, t, why] = fakeTerms(t);
end
end

function rows = sharedRows()
rows = {struct('node', 'IAO:0000010', 'name', 'software', 'status', 'decided'), ...
    struct('node', 'credit:software', 'name', 'software', 'status', 'decided')};
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
