classdef TestReadCache < matlab.unittest.TestCase
%TESTREADCACHE The v1-read cache: built once, hit after, rebuilt after a write.
%
%   Jess Haley, 2026-12-10 [v1 reads cache part_of parents and group
%   members] (did-schema docs/plans/did_v2_go_forward_class_audit.md): a
%   per-session, in-memory cache, rebuilt when documents are added or
%   removed, of each entity's `part_of` parent and each group's member
%   types, for NDI's v1-style reads such as ndi.vintage.organismOf
%   (ndi.vintage.readCache).
%
%   The cache tests use ndi.unittest.vintage.CachingSearchSession (an
%   evaluating session that holds the cache and counts its searches); the
%   write hook itself (ndi.database/add and remove) is tested on a real v1
%   session (ndi.session.dir).

    methods (TestMethodSetup)
        function needSchema(testCase)
            testCase.assumeTrue(~isempty(getenv('DID_SCHEMA_PATH')), ...
                'DID_SCHEMA_PATH is not set (ndi.v2.vocabQuery reads it)');
        end
    end

    methods (Test)

        function testPartOfIsBuiltOnceThenHit(testCase)
            S = ndi.unittest.vintage.CachingSearchSession(animalWithParts());
            [c, built] = ndi.vintage.readCache(S, 'part_of');
            testCase.verifyTrue(built, 'the first read did not build');
            n = S.Searches;
            testCase.verifyGreaterThan(n, 0, 'the build searched nothing');
            testCase.verifyEqual(sort(keys(c.parentsOf)), sort({'bnst_1', 'slice_1'}));
            rows = c.parentsOf('bnst_1');
            testCase.verifyEqual(rows(1, :), {'slice_1', 'po_bnst'});
            testCase.verifyEqual(c.typeOf('rat_1'), 'organism');
            testCase.verifyEqual(c.typeOf('slice_1'), 'tissue');

            [~, built] = ndi.vintage.readCache(S, 'part_of');
            testCase.verifyFalse(built, 'the second read rebuilt with nothing written');
            o = ndi.vintage.organismOf(S, {'bnst_1', 'slice_1', 'rat_1', 'patch_1'});
            testCase.verifyEqual(S.Searches, n, ...
                'organismOf searched although the cache held the answer');
            testCase.verifyEqual(o('bnst_1'), 'rat_1');
            testCase.verifyEqual(o('slice_1'), 'rat_1');
            testCase.verifyEqual(o('rat_1'), 'rat_1');
            testCase.verifyEqual(o('patch_1'), 'patch_1', 'an id with no part_of is unchanged');
        end

        function testAnAddedDocumentRebuilds(testCase)
            S = ndi.unittest.vintage.CachingSearchSession(animalWithParts());
            o = ndi.vintage.organismOf(S, {'t_new'});
            testCase.verifyEqual(o('t_new'), 't_new');
            S.add(tissue('t_new'));
            S.add(partOf('po_new', 't_new', 'rat_1'));
            [~, built] = ndi.vintage.readCache(S, 'part_of');
            testCase.verifyTrue(built, 'a document was added and the cache was not rebuilt');
            o = ndi.vintage.organismOf(S, {'t_new'});
            testCase.verifyEqual(o('t_new'), 'rat_1', 'the added part_of is not read');
            [~, built] = ndi.vintage.readCache(S, 'part_of');
            testCase.verifyFalse(built);
        end

        function testARemovedDocumentRebuilds(testCase)
            S = ndi.unittest.vintage.CachingSearchSession(animalWithParts());
            o = ndi.vintage.organismOf(S, {'slice_1'});
            testCase.verifyEqual(o('slice_1'), 'rat_1');
            S.remove('po_slice');
            [~, built] = ndi.vintage.readCache(S, 'part_of');
            testCase.verifyTrue(built, 'a document was removed and the cache was not rebuilt');
            o = ndi.vintage.organismOf(S, {'slice_1', 'bnst_1'});
            testCase.verifyEqual(o('slice_1'), 'slice_1', 'the removed part_of is still read');
            testCase.verifyEqual(o('bnst_1'), 'bnst_1');
        end

        function testGroupMembersAreCachedWithTheirTypes(testCase)
            S = ndi.unittest.vintage.CachingSearchSession([animalWithParts(), ...
                {organism('rat_2'), entityOf('group', 'cohort_1'), ...
                memberOf('mo_1', 'rat_1', 'cohort_1'), memberOf('mo_2', 'rat_2', 'cohort_1'), ...
                entityOf('group', 'g_mixed'), memberOf('mo_3', 'rat_1', 'g_mixed'), ...
                memberOf('mo_4', 'patch_1', 'g_mixed')}]);
            [m, built] = ndi.vintage.readCache(S, 'group_members');
            testCase.verifyTrue(built);
            testCase.verifyEqual(sort(keys(m)), sort({'cohort_1', 'g_mixed'}));
            g = m('cohort_1');
            testCase.verifyEqual(g.ids, {'rat_1', 'rat_2'});
            testCase.verifyEqual(g.types, {'organism', 'organism'});
            g = m('g_mixed');
            testCase.verifyEqual(g.types, {'organism', 'device'});
            n = S.Searches;
            [~, built] = ndi.vintage.readCache(S, 'group_members');
            testCase.verifyFalse(built);
            testCase.verifyEqual(S.Searches, n);
            S.remove('mo_2');
            [m, built] = ndi.vintage.readCache(S, 'group_members');
            testCase.verifyTrue(built, 'a membership was removed and the cache was not rebuilt');
            g = m('cohort_1');
            testCase.verifyEqual(g.ids, {'rat_1'});
        end

        function testASessionWithoutTheCacheReadsEveryTime(testCase)
            % a session that cannot hold the cache (a value-class fake) is
            % read every time, as before the cache
            E = ndi.unittest.vintage.evaluatingSession(animalWithParts());
            [~, b1] = ndi.vintage.readCache(E, 'part_of');
            [c, b2] = ndi.vintage.readCache(E, 'part_of');
            testCase.verifyTrue(b1 && b2);
            testCase.verifyTrue(isKey(c.parentsOf, 'bnst_1'));
        end

        function testARealSessionRebuildsAfterAddAndRemove(testCase)
            % the hook: ndi.database/add and ndi.database/remove, reached
            % through ndi.session/database_add and database_rm
            d = fullfile(tempname, 'cachesess');
            mkdir(d);
            testCase.addTeardown(@() rmdir(fileparts(d), 's'));
            S = ndi.session.dir('cachesess', d);
            [~, built] = ndi.vintage.readCache(S, 'part_of');
            testCase.verifyTrue(built, 'the first read did not build');
            [c, built] = ndi.vintage.readCache(S, 'part_of');
            testCase.verifyFalse(built, 'the second read rebuilt with nothing written');
            testCase.verifyEqual(c.parentsOf.Count, uint64(0), 'a v1 session has no part_of');

            sub = ndi.document('subject', 'base.session_id', S.id(), ...
                'subject.local_identifier', 'mouse@cache.example');
            S.database_add(sub);
            [~, built] = ndi.vintage.readCache(S, 'part_of');
            testCase.verifyTrue(built, 'database_add did not make the cache stale');
            [~, built] = ndi.vintage.readCache(S, 'part_of');
            testCase.verifyFalse(built);

            S.database_rm(sub.id());
            [~, built] = ndi.vintage.readCache(S, 'part_of');
            testCase.verifyTrue(built, 'database_rm did not make the cache stale');

            % a newly opened session object starts with no cache
            S2 = ndi.session.dir('cachesess', d);
            [~, built] = ndi.vintage.readCache(S2, 'part_of');
            testCase.verifyTrue(built, 'a new session object read another object''s cache');
            [~, built] = ndi.vintage.readCache(S, 'part_of');
            testCase.verifyFalse(built, 'reading through another object made this one stale');

            ndi.vintage.readCache(S, 'clear');
            [~, built] = ndi.vintage.readCache(S, 'part_of');
            testCase.verifyTrue(built, '''clear'' did not empty the cache');
        end
    end
end

% ===================== the documents =======================================

function docs = animalWithParts()
% rat_1 <- slice_1 <- bnst_1 (part_of), and a device with no part_of
docs = {organism('rat_1'), tissue('slice_1'), partOf('po_slice', 'slice_1', 'rat_1'), ...
    tissue('bnst_1'), partOf('po_bnst', 'bnst_1', 'slice_1'), device('patch_1')};
end

function t = ds()
t = '2026-01-01T00:00:00.000Z';
end

function p = entityOf(type, id)
p = ndi.migrate.internal.etaShape.entity(type, struct('local_identifier', [id '@lab.example']), ...
    'Id', id, 'SessionId', 'sess_1', 'Datestamp', ds());
end

function p = organism(id)
p = entityOf('organism', id);
end

function p = tissue(id)
p = entityOf('tissue', id);
end

function p = device(id)
p = ndi.migrate.internal.etaShape.entity('device', ...
    struct('local_identifier', [id ' | 1'], 'name', id), 'Id', id, 'SessionId', 'sess_1', 'Datestamp', ds());
end

function p = partOf(id, child, parent)
p = ndi.migrate.internal.etaShape.relation(child, parent, ndi.v2.vocabTerm('relation', 'part_of'), ...
    'Id', id, 'SessionId', 'sess_1', 'Datestamp', ds());
end

function p = memberOf(id, child, parent)
p = ndi.migrate.internal.etaShape.relation(child, parent, ndi.v2.vocabTerm('relation', 'member_of'), ...
    'Id', id, 'SessionId', 'sess_1', 'Datestamp', ds());
end
