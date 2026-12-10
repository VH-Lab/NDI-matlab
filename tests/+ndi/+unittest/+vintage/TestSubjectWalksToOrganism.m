classdef TestSubjectWalksToOrganism < matlab.unittest.TestCase
%TESTSUBJECTWALKSTOORGANISM v1-style reads answer with the organism a region part is part of.
%
%   Decided by Jess Haley, 2026-11-30 [v1 reads walk part_of to the
%   organism] (did-schema docs/plans/did_v2_go_forward_class_audit.md):
%   NDI's v1-style reads (ndi.vintage.elementFields, prefetchElementFields,
%   the subject documents behind getsubjects, the epoch probe map's subject
%   string) walk `part_of` upward from a statement's subject to the first
%   entity of type organism and answer with it; getsubjects leaves out
%   region parts (v1 had none), and, by [v1 subjects leave out every
%   organism part] (Jess Haley, 2026-11-30), every non-organism entity
%   part_of an organism, kind or no kind (a slice). v2 reads still see the region part. Dab run
%   45846030908 had 400 element and probe subjects, 1,579 probe-map subject
%   strings and 166 extra subjects differing from v1.
%
%   getsubjects no longer walks: by [getsubjects is organisms and cultures]
%   (Jess Haley, 2026-12-10) it is the entities of type organism or culture,
%   by one search (testGetsubjectsIsTheOrganismsAndCultures). The walk
%   (ndi.vintage.organismOf) reads the session's v1-read cache
%   ([v1 reads cache part_of parents and group members]; TestReadCache).
%
%   The session evaluates each query against the documents below
%   (ndi.unittest.vintage.evaluatingSession).

    methods (TestMethodSetup)
        function needSchema(testCase)
            testCase.assumeTrue(~isempty(getenv('DID_SCHEMA_PATH')), ...
                'DID_SCHEMA_PATH is not set (ndi.v2.vocabQuery reads it)');
        end
    end

    methods (Test)

        function testARegionPartWalksToItsAnimal(testCase)
            S = session();
            o = ndi.vintage.organismOf(S, {'bnst_1'});
            testCase.verifyEqual(o('bnst_1'), 'rat_1');
        end

        function testASlicesRegionPartWalksThroughTheSlice(testCase)
            % animal -> slice -> region ([slice region chain]): two steps
            S = session();
            [o, chain] = ndi.vintage.organismOf(S, {'slice_bnst_1'});
            testCase.verifyEqual(o('slice_bnst_1'), 'rat_1');
            testCase.verifyTrue(all(ismember({'slice_bnst_1', 'slice_1', 'rat_1', ...
                'po_slice_bnst', 'po_slice'}, chain('slice_bnst_1'))), ...
                'the chain does not name what the answer was read from');
        end

        function testAnOrganismIsReturnedUnchanged(testCase)
            S = session();
            o = ndi.vintage.organismOf(S, {'rat_1'});
            testCase.verifyEqual(o('rat_1'), 'rat_1');
        end

        function testTheWalkStopsAtTheFirstOrganism(testCase)
            % an organism part_of another organism (a pup recorded inside
            % its dam, say) is answered as itself: the walk stops there
            S = session({organism('dam_1'), ...
                partOf('po_pup', 'pup_1', 'dam_1'), organism('pup_1'), ...
                tissue('pup_part'), partOf('po_pup_part', 'pup_part', 'pup_1')});
            o = ndi.vintage.organismOf(S, {'pup_part', 'pup_1'});
            testCase.verifyEqual(o('pup_part'), 'pup_1');
            testCase.verifyEqual(o('pup_1'), 'pup_1');
        end

        function testNoOrganismOnTheWayIsUnchanged(testCase)
            % a tissue part of a culture (no organism above it), and a
            % tissue with no part_of, answer as themselves
            S = session({entityOf('culture', 'dish_1'), tissue('t_dish'), ...
                partOf('po_dish', 't_dish', 'dish_1'), tissue('t_alone')});
            o = ndi.vintage.organismOf(S, {'t_dish', 't_alone'});
            testCase.verifyEqual(o('t_dish'), 't_dish');
            testCase.verifyEqual(o('t_alone'), 't_alone');
        end

        function testTheElementReadsTheAnimal(testCase)
            % the probe's recording is about the region part; its v1-style
            % subject is the animal, one at a time and batched. The v2 read
            % (the statement) still names the part.
            S = session();
            f = ndi.vintage.elementFields(ndi.document(device('patch_1')), S);
            testCase.verifyEqual(char(f.subject_id), 'rat_1');
            testCase.verifyTrue(logical(f.direct));
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            d = ndi.document(device('patch_1'));
            ndi.vintage.prefetchElementFields(S, {d}, false);
            b = ndi.vintage.elementFields(d, S);
            testCase.verifyEqual(char(b.subject_id), 'rat_1', 'the batched read does not walk');
            obs = S.database_search(ndi.query('base.id', 'exact_string', 'rec_part', ''));
            testCase.verifyEqual(ndi.v2.edgeIds(ndi.v2.props(obs{1}), 'entity_id'), {'bnst_1'}, ...
                'the statement no longer names the region part');
        end

        function testAnElementRecordingTheAnimalIsUnchanged(testCase)
            % the control: a recording about the animal reads the animal
            S = session({device('patch_2'), recording('rec_animal', 'rat_1', 'patch_2')});
            f = ndi.vintage.elementFields(ndi.document(device('patch_2')), S);
            testCase.verifyEqual(char(f.subject_id), 'rat_1');
        end

        function testGetsubjectsIsTheOrganismsAndCultures(testCase)
            % CHANGED 2026-12-10 for [getsubjects is organisms and cultures]
            % (Jess Haley, did-schema
            % docs/plans/did_v2_go_forward_class_audit.md), which amends how
            % [v1 subjects leave out every organism part] is built: this
            % test and testGetsubjectsLeavesOutASliceWithNoKind expected the
            % part_of walk's answer, which kept every non-organism entity
            % whose walk reached no organism (a tissue with a kind and no
            % part_of, a tissue part_of a culture). getsubjects is now the
            % entities of type organism or culture, by one search, walking
            % no edge, so those tissues are left out too.
            %
            % Returned: the organisms (one with no part_of, one part_of
            % another organism) and the culture. Left out: a tissue part_of
            % an organism, a slice and its region part, a tissue with a kind
            % and no part_of, a tissue part_of a culture, a cell, a group of
            % organisms (a cohort) and a device.
            searches = containers.Map('KeyType', 'char', 'ValueType', 'double');
            searches('n') = 0;
            held = {organism('rat_9'), ...
                tissue('slice_9'), partOf('po_slice_9', 'slice_9', 'rat_9'), ...
                tissue('slice_9_bnst'), partOf('po_slice_9_bnst', 'slice_9_bnst', 'slice_9'), ...
                tissue('t_kind_only'), kindOf('k_kind_only', 't_kind_only'), ...
                organism('dam_1'), organism('pup_1'), partOf('po_pup', 'pup_1', 'dam_1'), ...
                entityOf('culture', 'dish_1'), tissue('t_dish'), ...
                partOf('po_dish', 't_dish', 'dish_1'), ...
                entityOf('cell', 'cell_1'), partOf('po_cell', 'cell_1', 'slice_9'), ...
                entityOf('group', 'cohort_1'), memberOf('mo_rat', 'rat_9', 'cohort_1'), ...
                memberOf('mo_dam', 'dam_1', 'cohort_1'), device('patch_9')};
            E = ndi.unittest.vintage.evaluatingSession(held);
            S = ndi.unittest.vintage.FakeSearchSession(@(q) counted(q, E, searches));
            docs = ndi.vintage.subjectDocs(S);
            ids = sort(cellfun(@(d) char(d.id()), docs, 'UniformOutput', false));
            testCase.verifyEqual(ids, sort({'rat_9', 'dam_1', 'pup_1', 'dish_1'}), ...
                'getsubjects is not the organisms and the culture');
            testCase.verifyEqual(searches('n'), 1, ...
                'getsubjects on v2 is one search and walks no edge');
            % v2 reads still see every subject type
            e = S.database_search(ndi.query('', 'isa', 'subject'));
            eIds = cellfun(@(d) char(d.id()), e, 'UniformOutput', false);
            testCase.verifyTrue(all(ismember({'slice_9', 'cell_1', 'cohort_1', 't_dish'}, eIds)), ...
                '`isa subject` (every subject type) no longer finds the parts, the cell and the group');
        end

        function testACulturedSubjectIsReturned(testCase)
            % [getsubjects is organisms and cultures]: a v2 session whose
            % subject is a cell culture returns the culture, matched by its
            % node (OBI:0001876) or by the name it is stored with ("cell
            % culture", or `culture` before the rename); its cells and a
            % group of them are not returned
            c = entityOf('culture', 'hela_dish');
            typeField = ndi.v2.blockOf(c, 'entity', 'type', []);   % either layout (entity_type flat)
            S = ndi.unittest.vintage.evaluatingSession({c, ...
                entityOf('cell', 'hela_cell_1'), partOf('po_hc', 'hela_cell_1', 'hela_dish'), ...
                entityOf('group', 'hela_cells'), memberOf('mo_hc', 'hela_cell_1', 'hela_cells')});
            docs = ndi.vintage.subjectDocs(S);
            testCase.verifyEqual(cellfun(@(d) char(d.id()), docs, 'UniformOutput', false), ...
                {'hela_dish'}, sprintf('the culture (stored type node "%s", name "%s") is not the one subject', ...
                char(typeField.node), char(typeField.name)));
            % stored by the older name only
            for name = {'culture', 'cell culture'}
                old = c;
                old.entity.type = struct('node', '', 'name', name{1});
                S = ndi.unittest.vintage.evaluatingSession({old});
                docs = ndi.vintage.subjectDocs(S);
                testCase.verifyNumElements(docs, 1, sprintf( ...
                    'a culture stored with only the name "%s" is not returned', name{1}));
            end
        end
    end
end

% ===================== the documents =======================================

function S = session(extra)
% an animal with a BNST part (statements about it: a recording made with
% patch_1), and a slice of it with its own BNST part
if nargin < 1; extra = {}; end
docs = {organism('rat_1'), tissue('bnst_1'), kindOf('k_bnst_1', 'bnst_1'), ...
    partOf('po_bnst', 'bnst_1', 'rat_1'), ...
    tissue('slice_1'), partOf('po_slice', 'slice_1', 'rat_1'), ...
    tissue('slice_bnst_1'), kindOf('k_slice_bnst', 'slice_bnst_1'), ...
    partOf('po_slice_bnst', 'slice_bnst_1', 'slice_1'), ...
    device('patch_1'), recording('rec_part', 'bnst_1', 'patch_1'), extra{:}};
S = ndi.unittest.vintage.evaluatingSession(docs);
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

function d = counted(q, E, searches)
% E's answer to Q, counting the search
searches('n') = searches('n') + 1;
d = E.database_search(q);
end

function p = kindOf(id, partId)
% a region part's kind (ndi.migrate.internal.regionPartBodies)
E = ndi.migrate.internal.etaShape;
p = E.statement('assertion', 'term', partId, E.anatomicalStructureVariable(), ...
    struct('node', 'UBERON:0001880', 'name', 'bed nucleus of stria terminalis'), ...
    'Id', id, 'SessionId', 'sess_1', 'Datestamp', ds());
end

function p = recording(id, entityId, instrumentId)
p = ndi.migrate.internal.etaShape.statement('observation', 'voltage', entityId, ...
    struct('node', '', 'name', 'voltage'), [], 'Id', id, 'InstrumentId', instrumentId, ...
    'SessionId', 'sess_1', 'Datestamp', ds());
end
