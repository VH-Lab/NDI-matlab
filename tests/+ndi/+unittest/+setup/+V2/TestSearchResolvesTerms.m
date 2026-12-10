classdef TestSearchResolvesTerms < matlab.unittest.TestCase
%TESTSEARCHRESOLVESTERMS A search resolves a term through the term registry first.
%
%   [entity search resolves a term through the registry] (Jess Haley,
%   2026-11-30; VH-Lab/NDI-matlab#1332): ndi.entity.search and the v2 searches
%   that take a term resolve it through DID-schema's term registry (a node, an
%   `equivalent` node, a registered name or a `synonyms` entry), then search
%   for the registered node AND each of its equivalents, and say what the term
%   was matched as. An unregistered term is searched as given and says so.
%
%   The registry here is the test's own (did2.schema.termIndex of a struct,
%   put in use with ndi.v2.termRegistryIndex('-use', ...)): did-schema `main`
%   does not yet list carbogen's NCIm node as an equivalent of CHEBI:757169
%   (did-schema #406). Its rows:
%     CHEBI:757169 carbogen   equivalent NCIm:CL1445492, synonym '95% O2 / 5% CO2'
%     CHEBI:15379  dioxygen   (a control: another chemical)
%     CHEBI:16134  ammonia    (registered, held by no document)
%     ''           perfusing gas  (staged: no node), synonym 'bath gas'
%   'room air' and 'xenon' are not registered.
%
%   The session: W1 is asserted perfusing gas carbogen by its registered node;
%   W2 by {NCIm:CL1445492, carbogen}, the term v1 wrote (DID-matlab
%   bathTermCorrections) and a document written before the ChEBI node was
%   chosen still holds, its variable by the synonym 'bath gas'; W5 by the old
%   node under a name the registry does not list ('carbogen (v1 label)', a
%   fixture spelling), so only the equivalent can find it; W3 dioxygen; W4
%   'room air'.
%
%   [search reports the carried v1 it did not search] (Jess Haley,
%   2026-11-30): a search reads only v2 documents and its INFO says how many
%   documents carried whole as v1 (stamped did_v1) it did not read, by class.
%   The tests add v1 sorting_parameters and projectvar documents through
%   database_add, which stores a v1 document stamped did_v1
%   (TestV1WriteIntoV2Session).
%
%   A resolved term is searched as the whole row: the pattern given, the
%   registered node, each equivalent, the registered name and each synonym.
%
%   Needs DID-matlab's termIndex with byEquivalent and bySynonym (DID-matlab
%   branch claude/search-resolves-terms, which the No Cloud workflow picks by
%   name) and a v2 schema in DID_SCHEMA_PATH. Written without MATLAB.

    properties
        Dir
        PrevIndex
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
            % the fixture's terms are this test's registry's, not the schema's
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
        end
    end

    methods (TestMethodSetup)
        function useTheTestRegistry(testCase)
            testCase.PrevIndex = ndi.v2.termRegistryIndex('-use', did2.schema.termIndex(registry(true)));
            testCase.addTeardown(@() ndi.v2.termRegistryIndex('-use', testCase.PrevIndex));
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
        end
    end

    methods (Test)
        function testTheIndexHoldsEquivalentsAndSynonyms(testCase)
            % the premise: DID-matlab's termIndex indexes both lists
            ix = ndi.v2.termRegistryIndex();
            testCase.verifyTrue(ix.present);
            testCase.verifyTrue(isfield(ix, 'byEquivalent') && isfield(ix, 'bySynonym'), ...
                'did2.schema.termIndex has byEquivalent and bySynonym (DID-matlab)');
        end

        function testEachFormResolvesToTheRegisteredRow(testCase)
            forms = {'CHEBI:757169', 'node'; 'chebi:757169', 'node'; ...
                'NCIm:CL1445492', 'equivalent'; 'carbogen', 'name'; 'Carbogen', 'name'; ...
                '95% O2 / 5% CO2', 'synonym'};
            for k = 1:size(forms, 1)
                [p, R] = ndi.v2.resolveTerm(forms{k, 1});
                msg = sprintf('"%s"', forms{k, 1});
                testCase.verifyNumElements(R, 1, msg);
                testCase.verifyTrue(R.resolved, msg);
                testCase.verifyEqual(R.as, forms{k, 2}, msg);
                testCase.verifyEqual(R.node, 'CHEBI:757169', msg);
                testCase.verifyEqual(R.name, 'carbogen', msg);
                testCase.verifyTrue(all(ismember({forms{k, 1}, 'CHEBI:757169', 'NCIm:CL1445492', ...
                    'carbogen', '95% O2 / 5% CO2'}, p)), ...
                    [msg ': the given pattern and the whole row are searched']);
                testCase.verifySubstring(R.report, 'matched as CHEBI:757169 carbogen', msg);
            end
            % control: another registered chemical resolves to its own row only
            [p, R] = ndi.v2.resolveTerm('dioxygen');
            testCase.verifyEqual(R.node, 'CHEBI:15379');
            testCase.verifyFalse(any(ismember({'CHEBI:757169', 'NCIm:CL1445492', 'carbogen'}, p)));
            % a staged term (no node) is searched by its registered name
            [p, R] = ndi.v2.resolveTerm('bath gas');
            testCase.verifyEqual(R.as, 'synonym');
            testCase.verifyEqual(sort(p), sort({'bath gas', 'perfusing gas'}));
        end

        function testWhatIsNotATermOrNotRegisteredIsSearchedAsGiven(testCase)
            for g = {'room air', 'carb*', '>20'}
                [p, R] = ndi.v2.resolveTerm(g);
                testCase.verifyEqual(p, g, g{1});
                testCase.verifyFalse(R.resolved, g{1});
                testCase.verifySubstring(R.report, 'searched as given', g{1});
            end
            [~, R] = ndi.v2.resolveTerm('room air');
            testCase.verifySubstring(R.report, 'not in the term registry');
            % non-text patterns pass through with no report
            [p, R] = ndi.v2.resolveTerm({20, true});
            testCase.verifyEqual(p, {20, true});
            testCase.verifyEmpty(R);
            % no registry in use: nothing resolves
            ndi.v2.termRegistryIndex('-use', struct('present', false, 'count', 0));
            [p, R] = ndi.v2.resolveTerm('CHEBI:757169');
            testCase.verifyEqual(p, 'CHEBI:757169');
            testCase.verifyFalse(R.resolved);
            testCase.verifySubstring(R.report, 'no term registry');
        end

        function testNodeEquivalentNameAndSynonymFindTheSameEntities(testCase)
            [S, id] = testCase.session();
            for g = {'CHEBI:757169', 'NCIm:CL1445492', 'carbogen', '95% O2 / 5% CO2'}
                found = sort(idsOf(ndi.entity.search(S, {'perfusing gas', g{1}}, 'synonyms', false)));
                testCase.verifyEqual(found, sort({id.w1, id.w2, id.w5}), sprintf('by "%s"', g{1}));
                found = sort(idsOf(ndi.entity.search(S, {'assertion', ...
                    {'variable', 'bath gas', 'value', g{1}}}, 'synonyms', false)));
                testCase.verifyEqual(found, sort({id.w1, id.w2, id.w5}), ...
                    sprintf('by "%s", the variable by its synonym', g{1}));
            end
            % control: another chemical finds only its own entity
            testCase.verifyEqual(idsOf(ndi.entity.search(S, {'perfusing gas', 'CHEBI:15379'}, ...
                'synonyms', false)), {id.w3});
        end

        function testADocumentHoldingTheOldNodeIsFoundByTheNewOne(testCase)
            [S, id] = testCase.session();
            % the premise: W2's and W5's documents hold the old node, which
            % the new one does not match as a pattern, nor W5's name 'carbogen'
            for w = {id.w2, id.w5}
                e = ndi.entity.fromDocument(S, w{1});
                a = e.assertions({}, 'synonyms', false);
                testCase.verifyNumElements(a, 1);
                [~, v] = ndi.v2.statementValue(a{1}.document_properties());
                testCase.verifyEqual(char(v.node), 'NCIm:CL1445492');
                testCase.verifyFalse(ndi.v2.matchTerm(v, 'CHEBI:757169'), ...
                    'the new node alone does not match the old document');
            end
            testCase.verifyFalse(ndi.v2.matchTerm(struct('node', 'NCIm:CL1445492', ...
                'name', 'carbogen (v1 label)'), 'carbogen'));
            found = sort(idsOf(ndi.entity.search(S, {'perfusing gas', 'CHEBI:757169'}, 'synonyms', false)));
            testCase.verifyEqual(found, sort({id.w1, id.w2, id.w5}), ...
                'the new node finds the documents holding the old one');
            % control: a registry that states no equivalent (and no synonym)
            % does not join the nodes: W2 is still found by the registered
            % name, W5 is not. Both variable names are given, as the
            % control's registry no longer joins them either
            ndi.v2.termRegistryIndex('-use', did2.schema.termIndex(registry(false)));
            found = sort(idsOf(ndi.entity.search(S, {'assertion', {'variable', ...
                {'perfusing gas', 'bath gas'}, 'value', 'CHEBI:757169'}}, 'synonyms', false)));
            testCase.verifyEqual(found, sort({id.w1, id.w2}));
        end

        function testTheResultSaysWhatTheTermWasMatchedAs(testCase)
            [S, id] = testCase.session();
            [s, info] = ndi.entity.search(S, {'perfusing gas', 'NCIm:CL1445492'}, 'synonyms', false);
            % one output or two: the same entities
            testCase.verifyEqual(sort(idsOf(s)), sort(idsOf(ndi.entity.search(S, ...
                {'perfusing gas', 'NCIm:CL1445492'}, 'synonyms', false))));
            testCase.verifyEqual(sort(idsOf(s)), sort({id.w1, id.w2, id.w5}));
            k = find(strcmp({info.terms.condition}, 'assertion value'));
            testCase.verifyNumElements(k, 1);
            t = info.terms(k);
            testCase.verifyTrue(t.resolved);
            testCase.verifyEqual(t.as, 'equivalent');
            testCase.verifyEqual(t.node, 'CHEBI:757169');
            testCase.verifySubstring(t.report, 'matched as CHEBI:757169 carbogen');
            testCase.verifyTrue(any(contains(info.report, 'matched as CHEBI:757169 carbogen')));
            % the variable is reported too: a staged term, by its name
            k = find(strcmp({info.terms.condition}, 'assertion variable'));
            testCase.verifyEqual(info.terms(k).as, 'name');
            % a type is a term too, reported as 'type'
            [~, info] = ndi.entity.search(S, {'type', 'organism'}, 'synonyms', false);
            testCase.verifyEqual({info.terms.condition}, {'type'});
            testCase.verifyFalse(info.terms(1).resolved, '''organism'' is not in this registry');
        end

        function testAnUnregisteredTermIsSearchedAsGivenAndSaysSo(testCase)
            [S, id] = testCase.session();
            [s, info] = ndi.entity.search(S, {'perfusing gas', 'room air'}, 'synonyms', false);
            testCase.verifyEqual(idsOf(s), {id.w4});
            t = info.terms(strcmp({info.terms.condition}, 'assertion value'));
            testCase.verifyFalse(t.resolved);
            testCase.verifyEqual(t.searched, {'room air'});
            testCase.verifySubstring(t.report, 'not in the term registry');
        end

        function testATermMatchingNothingFindsNothing(testCase)
            [S, ~] = testCase.session();
            % unregistered and held by no document
            [s, info] = ndi.entity.search(S, {'perfusing gas', 'xenon'}, 'synonyms', false, 'strict', false);
            testCase.verifyEmpty(s);
            testCase.verifyFalse(info.terms(strcmp({info.terms.condition}, 'assertion value')).resolved);
            % registered and held by no document
            [s, info] = ndi.entity.search(S, {'perfusing gas', 'ammonia'}, 'synonyms', false, 'strict', false);
            testCase.verifyEmpty(s);
            testCase.verifyTrue(info.terms(strcmp({info.terms.condition}, 'assertion value')).resolved);
            % control: the same search with a held term finds something
            testCase.verifyNotEmpty(ndi.entity.search(S, {'perfusing gas', 'carbogen'}, 'synonyms', false));
        end

        function testStatementSearchResolvesTheVariable(testCase)
            [S, ~] = testCase.session();
            % four statements store 'perfusing gas', W2's its synonym 'bath gas'
            for g = {'perfusing gas', 'bath gas'}
                [s, info] = ndi.statement.search(S, 'Variable', g{1});
                testCase.verifyNumElements(s, 5, g{1});
                testCase.verifyEqual(info.read, 5, g{1});
                testCase.verifyTrue(info.terms(1).resolved, g{1});
                testCase.verifyEqual(info.terms(1).field, 'variable');
            end
            % control: a registry that lists no synonym does not join them;
            % 'bath gas' is then unregistered and finds only W2's statement
            ndi.v2.termRegistryIndex('-use', did2.schema.termIndex(registry(false)));
            [s, info] = ndi.statement.search(S, 'Variable', 'bath gas');
            testCase.verifyNumElements(s, 1);
            testCase.verifyFalse(info.terms(1).resolved);
        end

        function testSearchStatementsReportsItsTerms(testCase)
            [S, ~] = testCase.session();
            [docs, info] = ndi.v2.searchStatements(S, 'assertion', ...
                struct('variable', 'perfusing gas', 'value', 'NCIm:CL1445492'));
            testCase.verifyNumElements(docs, 3);
            testCase.verifyEqual({info.terms.field}, {'variable', 'value'});
            testCase.verifyEqual(info.terms(2).as, 'equivalent');
        end
    end

    methods (Test)
        function testASearchReportsTheCarriedV1ItDidNotSearch(testCase)
            [S, id] = testCase.session();
            nV2 = numel(S.database_search(ndi.query('document_class.schema_version', ...
                'exact_string', did2.schema.v2Stamp(), '')));
            testCase.assertGreaterThan(nV2, 0, 'the denominator: the session holds v2 documents');
            sid = S.id();
            v1 = { ...
                ndi.document('sorting_parameters', 'base.name', 'a', 'base.session_id', sid), ...
                ndi.document('sorting_parameters', 'base.name', 'b', 'base.session_id', sid), ...
                ndi.document('projectvar', 'base.name', 'c', 'base.session_id', sid)};
            for k = 1:numel(v1)
                S.database_add(v1{k});
            end
            % the premise: they are stored stamped did_v1
            carried = S.database_search(ndi.query('document_class.schema_version', ...
                'exact_string', 'did_v1', ''));
            testCase.assertNumElements(carried, 3);

            [s, info] = ndi.entity.search(S, {'perfusing gas', 'carbogen'}, 'synonyms', false);
            testCase.verifyEqual(sort(idsOf(s)), sort({id.w1, id.w2, id.w5}), ...
                'the v1 documents change nothing the search finds');
            testCase.verifyEqual(info.searched, nV2);
            testCase.verifyEqual(info.not_searched_total, 3);
            testCase.verifyEqual({info.not_searched.class}, {'sorting_parameters', 'projectvar'});
            testCase.verifyEqual([info.not_searched.count], [2 1]);
            plural = repmat('s', 1, nV2 ~= 1);   % carriedV1Census: '1 v2 document', 'N v2 documents'
            testCase.verifySubstring(info.coverage, sprintf('searched %d v2 document%s', nV2, plural));
            testCase.verifySubstring(info.coverage, ...
                'not searched: 2 carried v1 sorting_parameters, 1 carried v1 projectvar');
            testCase.verifyEqual(info.report{1}, info.coverage, 'the coverage line comes first');

            % ndi.statement.search reports the same
            [~, sinfo] = ndi.statement.search(S, 'Variable', 'perfusing gas');
            testCase.verifyEqual(sinfo.searched, nV2);
            testCase.verifyEqual(sinfo.not_searched_total, 3);
            testCase.verifyEqual(sinfo.coverage, info.coverage);
        end

        function testASessionWithNoCarriedV1ReportsZero(testCase)
            % control: none carried, so 0 -- said, not omitted
            [S, ~] = testCase.session();
            [~, info] = ndi.entity.search(S, {'perfusing gas', 'carbogen'}, 'synonyms', false);
            testCase.verifyGreaterThan(info.searched, 0);
            testCase.verifyEqual(info.not_searched_total, 0);
            testCase.verifyEmpty(info.not_searched);
            testCase.verifySubstring(info.coverage, ...
                'not searched: 0 carried v1 documents (none in this session)');
            [~, sinfo] = ndi.statement.search(S, 'Variable', 'perfusing gas');
            testCase.verifyEqual(sinfo.not_searched_total, 0);
            testCase.verifySubstring(sinfo.coverage, '0 carried v1 documents');
        end
    end

    methods
        function [S, id] = session(testCase)
            % W1..W5, each with one perfusing-gas assertion (class header)
            sid = ndi.ido.unique_id();
            id = struct();
            for n = {'w1', 'w2', 'w3', 'w4', 'w5'}
                id.(n{1}) = ndi.ido.unique_id();
            end
            % the documents carry a node of the test's own prefix (the binding
            % check refuses a bound variable with none, did-schema#89); the
            % registry row stays staged (no node), so a search still resolves
            % it by its registered name
            gas = did2.build.term('NDITEST:perfusing_gas', 'perfusing gas');
            docs = [organism(id.w1, 'worm_1', sid), organism(id.w2, 'worm_2', sid), ...
                organism(id.w3, 'worm_3', sid), organism(id.w4, 'worm_4', sid), ...
                organism(id.w5, 'worm_5', sid)];
            docs = [docs, { ...
                assertion(id.w1, gas, did2.build.term('CHEBI:757169', 'carbogen'), sid), ...
                assertion(id.w2, did2.build.term('NDITEST:perfusing_gas', 'bath gas'), ...
                    did2.build.term('NCIm:CL1445492', 'carbogen'), sid), ...
                assertion(id.w3, gas, did2.build.term('CHEBI:15379', 'dioxygen'), sid), ...
                assertion(id.w4, gas, did2.build.term('', 'room air'), sid), ...
                assertion(id.w5, gas, did2.build.term('NCIm:CL1445492', 'carbogen (v1 label)'), sid)}];
            folder = fullfile(testCase.Dir, 'session');
            mkdir(folder);
            S = ndi.setup.V2.createSession(folder, 'term resolution', 'SessionId', sid, ...
                'Documents', docs);
        end
    end
end

function r = registry(withLists)
% the test's term registry (class header); WITHLISTS false: no row states an
% equivalent or a synonym (a control)
arguments
    withLists (1,1) logical
end
eq = '["NCIm:CL1445492"]'; syn = '["95% O2 / 5% CO2"]'; gas = '["bath gas"]';
if ~withLists, eq = '[]'; syn = '[]'; gas = '[]'; end
r = jsondecode(['{"terms": [' ...
    '{"node": "CHEBI:757169", "name": "carbogen", "status": "decided", ' ...
    '"equivalent": ' eq ', "synonyms": ' syn '},' ...
    '{"node": "CHEBI:15379", "name": "dioxygen", "status": "decided", ' ...
    '"equivalent": [], "synonyms": []},' ...
    '{"node": "CHEBI:16134", "name": "ammonia", "status": "decided", ' ...
    '"equivalent": [], "synonyms": []},' ...
    '{"node": "", "name": "perfusing gas", "status": "staged", ' ...
    '"equivalent": [], "synonyms": ' gas '}]}']);
end

function docs = organism(docId, localId, sid)
% an organism subject
arguments
    docId {mustBeText}
    localId {mustBeText}
    sid {mustBeText}
end
docs = ndi.setup.V2.entityDocuments('subject', struct('local_identifier', localId, ...
    'type', did2.build.term('', 'organism')), struct(), 'SessionId', sid, 'Id', docId);
end

function d = assertion(entityId, variable, value, sid)
% VARIABLE of ENTITYID is the term VALUE
arguments
    entityId {mustBeText}
    variable struct
    value struct
    sid {mustBeText}
end
d = did2.build.statement('assertion', entityId, variable, value, 'SessionId', sid, ...
    'ValueKind', 'term');
end

function ids = idsOf(entities)
% the document ids of a cell array of entities, a row cellstr
arguments
    entities cell
end
ids = reshape(cellfun(@(x) x.document_id, entities, 'UniformOutput', false), 1, []);
end
