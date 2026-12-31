classdef TestSharedTermNames < matlab.unittest.TestCase
%TESTSHAREDTERMNAMES Two registered terms may share a name; no name lookup picks one.
%
%   [one name per term, per value list] (Jess Haley, 2026-12-31, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1577): two
%   registry terms may share a name when no one value list holds both. The
%   first is 'software': IAO:0000010 (an entity type, in entity.type's list)
%   and credit:software (a contributor role, in directed_relation.roles'
%   list). DID-matlab's did2.schema.termIndex keeps one row per name in
%   byName (the later one; VH-Lab/DID-matlab#785), so NDI's name lookups read
%   every row of a name through ndi.v2.termsNamed, and:
%     ndi.v2.resolveTerm           a search resolves a shared name to every
%                                  match, each with its node
%     ndi.setup.V2.registeredTerm  leaves a shared name unfilled (name only)
%     ndi.setup.V2.sourceUnit      leaves a shared label unfilled
%     ndi.migrate.internal.registryNode  gives no node for a shared name
%     ndi.v2.writer.termCheck      (the writer's CTX.terms) refuses a
%                                  name-only shared name: "names several
%                                  terms; give the node"
%     ndi.v2.writer.kindSpec       refuses a shared name as a fixed Variable
%   and a software entity's entity.type, written by name, is still
%   IAO:0000010: DID-matlab matches it inside entity.type's own list.
%
%   The registry is the test's own: the index cases build one with
%   did2.schema.termIndex(REGISTRY) (two 'software' rows, a role and a
%   species); the cases that read the shared cache run on a copy of the
%   loaded schema whose term registry adds credit:software 'software' (when
%   the loaded registry does not hold it yet). The index cases need only
%   DID-matlab's termIndex; the rest are filtered when did2.build or a v2
%   schema with `entity` is missing.
%
%   UNVERIFIED in MATLAB: written without MATLAB (none in the authoring
%   environment); the index and writer-check cases were run in Octave.

    properties
        Ix
    end

    methods (TestClassSetup)
        function needTermIndex(testCase)
            testCase.assumeTrue(~isempty(which('did2.schema.termIndex')), ...
                'did2.schema.termIndex (DID-matlab V2) is not on the path');
        end
    end

    methods (TestMethodSetup)
        function ownIndex(testCase)
            testCase.Ix = did2.schema.termIndex(struct('terms', {sharedRows()}));
        end
    end

    methods (Test)
        function testEveryRowOfASharedNameIsFound(testCase)
            [rows, text] = ndi.v2.termsNamed('software', testCase.Ix);
            testCase.verifyEqual(numel(rows), 2, 'both software rows, not the later one only');
            testCase.verifyEqual(sort(cellfun(@(r) r.node, rows, 'UniformOutput', false)), ...
                sort({'IAO:0000010', 'credit:software'}));
            testCase.verifyTrue(contains(text, 'IAO:0000010 software') && ...
                contains(text, 'credit:software software'), text);
            testCase.verifyEqual(numel(ndi.v2.termsNamed('Soft_ware', testCase.Ix)), 2, ...
                'spacing and case ignored, as did2.schema.termNameKey');
            testCase.verifyEqual(numel(ndi.v2.termsNamed('conceptualization', testCase.Ix)), 1);
            testCase.verifyEmpty(ndi.v2.termsNamed('no such term', testCase.Ix));
            testCase.verifyEmpty(ndi.v2.termsNamed('software', struct('present', false, 'count', 0)), ...
                'no registry in use: nothing');
        end

        function testAByNameOfSeveralRowsIsReadOnce(testCase)
            % VH-Lab/DID-matlab#785 may keep every row of a name in byName (a
            % struct array or a cell): each row is still found once
            ix = testCase.Ix;
            both = {ix.byNode(did2.schema.curieKey('IAO:0000010')), ...
                ix.byNode(did2.schema.curieKey('credit:software'))};
            asCellIx = ix;
            asCellIx.byName = containers.Map('KeyType', 'char', 'ValueType', 'any');
            asCellIx.byName('software') = both;
            testCase.verifyEqual(numel(ndi.v2.termsNamed('software', asCellIx)), 2);
            asArrayIx = ix;
            asArrayIx.byName = containers.Map('KeyType', 'char', 'ValueType', 'any');
            asArrayIx.byName('software') = [both{:}];
            testCase.verifyEqual(numel(ndi.v2.termsNamed('software', asArrayIx)), 2);
        end

        function testASearchReportsEveryMatchWithItsNode(testCase)
            [p, R] = ndi.v2.resolveTerm({'software'}, testCase.Ix, 'Field', 'type');
            testCase.verifyTrue(R.resolved);
            testCase.verifyEqual(R.as, 'name');
            testCase.verifyEmpty(R.node, 'no one node is the match');
            testCase.verifyEqual(sort({R.matches.node}), sort({'IAO:0000010', 'credit:software'}));
            testCase.verifyTrue(all(ismember({'software', 'IAO:0000010', 'credit:software'}, p)), ...
                'the search searches every match');
            testCase.verifyTrue(contains(R.report, 'matched 2 registered terms') && ...
                contains(R.report, 'IAO:0000010') && contains(R.report, 'credit:software'), R.report);
            [~, R] = ndi.v2.resolveTerm({'conceptualization'}, testCase.Ix);
            testCase.verifyEqual(R.node, 'credit:conceptualization', 'a name one row holds resolves as before');
            testCase.verifyEqual({R.matches.node}, {'credit:conceptualization'});
            [~, R] = ndi.v2.resolveTerm({'credit:software'}, testCase.Ix);
            testCase.verifyEqual(R.as, 'node');
            testCase.verifyEqual(R.node, 'credit:software', 'a node is never ambiguous');
        end

        function testTheWriterRefusesANameOnlySharedName(testCase)
            [ok, t, why] = ndi.v2.writer.termCheck(testCase.Ix, struct('node', '', 'name', 'software'));
            testCase.verifyFalse(ok, 'no node is picked for a shared name');
            testCase.verifyEmpty(t.node, 'the term is left as given');
            testCase.verifyTrue(contains(why, 'names several terms; give the node'), why);
            testCase.verifyTrue(contains(why, 'IAO:0000010') && contains(why, 'credit:software'), why);
            [ok, t] = ndi.v2.writer.termCheck(testCase.Ix, struct('node', 'credit:software', 'name', ''));
            testCase.verifyTrue(ok);
            testCase.verifyEqual(t, struct('node', 'credit:software', 'name', 'software'), 'a node fills its name');
            [ok, t] = ndi.v2.writer.termCheck(testCase.Ix, struct('node', 'IAO:0000010', 'name', 'software'));
            testCase.verifyTrue(ok, 'node and name: registered');
            testCase.verifyEqual(t.node, 'IAO:0000010');
            [ok, t] = ndi.v2.writer.termCheck(testCase.Ix, struct('node', '', 'name', 'Mus musculus'));
            testCase.verifyTrue(ok);
            testCase.verifyEqual(t.node, 'NCBITaxon:10090', 'a name one row holds is filled as before');
        end

        function testRegistryLookupsLeaveASharedNameUnfilled(testCase)
            testCase.useSharedSchema();
            [t, m] = ndi.setup.V2.registeredTerm('', 'software');
            testCase.verifyEmpty(termNode(t), 'registeredTerm picks no node for a shared name');
            testCase.verifyEqual(char(termName(t)), 'software');
            testCase.verifyEqual(sort({m.node}), sort({'IAO:0000010', 'credit:software'}), ...
                'MATCHES names every row');
            [t, m] = ndi.setup.V2.registeredTerm('credit:software');
            testCase.verifyEqual(char(termNode(t)), 'credit:software');
            testCase.verifyEqual(numel(m), 1);
            testCase.verifyEmpty(termNode(ndi.setup.V2.sourceUnit('software')), ...
                'sourceUnit leaves a shared label unfilled');
            testCase.verifyEmpty(ndi.migrate.internal.registryNode('software'), ...
                'registryNode: a shared name has no one node');
            testCase.verifyEqual(ndi.migrate.internal.registryNode('version number'), 'IAO:0000129', ...
                'a name one row holds keeps its node');
        end

        function testAFixedVariableOfASharedNameIsRefused(testCase)
            testCase.useSharedSchema();
            testCase.verifyError(@() ndi.v2.writer.kindSpec('statement', 'assertion', 'term', ...
                'Variable', 'software'), 'ndi:v2:writer:sharedTermName');
        end

        function testASoftwareEntityTypeByNameIsTheEntityType(testCase)
            testCase.useSharedSchema();
            [docs, swId] = ndi.migrate.internal.softwareEntity('Kilosort', '2.5', '', ...
                'aaaaaaaaaaaaaaaa_session000000001', '2026-12-31T00:00:00.000Z');
            testCase.assertNotEmpty(swId);
            b = docs{1};
            if isa(b, 'did2.document')
                b = b.toStruct();
            end
            typeField = ndi.v2.flatFieldName('entity', 'type');
            testCase.verifyEqual(char(b.(typeField).node), 'IAO:0000010', ...
                'entity.type matched inside its own list, not credit:software');
            testCase.verifyEqual(char(b.(typeField).name), 'software');
        end
    end

    methods
        function useSharedSchema(testCase)
            % a copy of the loaded schema whose term registry also registers
            % credit:software as 'software', in use until the test ends
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            loaded = did2.schema.cache.shared();
            src = loaded.schemaPath;
            tmp = tempname;
            mkdir(tmp);
            testCase.addTeardown(@() rmdir(tmp, 's'));
            did2.schema.cache.copySchemaSet(src, tmp);
            file = did2.schema.cache.registryFileIn(tmp, 'term_registry_meta.json');
            testCase.assumeTrue(isfile(file), 'the loaded schema has no term registry');
            reg = jsondecode(fileread(file));
            terms = reg.terms;
            if isstruct(terms)
                terms = num2cell(terms);
            end
            nodes = cellfun(@(t) char(t.node), terms, 'UniformOutput', false);
            if ~any(strcmp(nodes, 'credit:software'))
                terms{end+1} = struct('name', 'software', 'node', 'credit:software', ...
                    'definition', 'Programming, software development; designing computer programs.', ...
                    'status', 'decided', 'obsolete', false, 'number_unit', false, ...
                    'canonical_unit', false, 'factor', false, 'equivalent', {{}}, 'synonyms', {{}});
            end
            reg.terms = terms;
            fid = fopen(file, 'w');
            testCase.assertGreaterThan(fid, 0, file);
            fwrite(fid, jsonencode(reg));
            fclose(fid);
            did2.schema.cache.setSchemaPath(tmp);
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
            testCase.assertEqual(numel(ndi.v2.termsNamed('software', did2.schema.termIndex())), 2, ...
                'the copied registry holds two software terms');
        end
    end
end

function rows = sharedRows()
% the test's registry: two terms named software, a role and a species
rows = {struct('node', 'IAO:0000010', 'name', 'software', 'status', 'decided'), ...
    struct('node', 'credit:software', 'name', 'software', 'status', 'decided'), ...
    struct('node', 'credit:conceptualization', 'name', 'conceptualization', 'status', 'decided'), ...
    struct('node', 'NCBITaxon:10090', 'name', 'Mus musculus', 'status', 'decided')};
end

function n = termNode(t)
n = '';
if isstruct(t) && isfield(t, 'node')
    n = char(t.node);
end
end

function n = termName(t)
n = '';
if isstruct(t) && isfield(t, 'name')
    n = char(t.name);
end
end
