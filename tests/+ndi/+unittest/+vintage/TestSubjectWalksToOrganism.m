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

        function testGetsubjectsLeavesOutRegionParts(testCase)
            % the region parts (a tissue with an anatomical-structure kind
            % and a part_of) are left out; the animal stays. The control: a
            % tissue with a kind and no part_of is a subject as before.
            % INVERTED 2026-11-30 for [v1 subjects leave out every organism
            % part] (Jess Haley, 2026-11-30, did-schema
            % docs/plans/did_v2_go_forward_class_audit.md), which refines
            % [v1 reads walk part_of to the organism]: #1308's control "a
            % tissue with only the part_of is kept" (t_part_only, and the
            % slice slice_1, both part_of rat_1 with no kind) asserted the
            % old rule; both are now left out, being parts of an organism.
            S = session({tissue('t_kind_only'), kindOf('k_kind_only', 't_kind_only'), ...
                tissue('t_part_only'), partOf('po_part_only', 't_part_only', 'rat_1')});
            docs = ndi.vintage.subjectDocs(S);
            ids = sort(cellfun(@(d) char(d.id()), docs, 'UniformOutput', false));
            testCase.verifyEqual(ids, sort({'rat_1', 't_kind_only'}));
        end

        function testGetsubjectsLeavesOutASliceWithNoKind(testCase)
            % [v1 subjects leave out every organism part] (Jess Haley,
            % 2026-11-30): the Dabrowska map's slice has no kind assertion
            % and is part_of the animal; it is left out, and so is the
            % region part of the slice (part_of the animal through the
            % slice). The controls: an organism with no part_of is kept; an
            % entity part_of nothing is kept; an organism part_of another
            % organism is kept (only non-organisms are left out); a tissue
            % part_of a culture (no organism above it) is kept
            % ([part_of walk with several or no organisms]: unchanged).
            S = ndi.unittest.vintage.evaluatingSession({organism('rat_9'), ...
                tissue('slice_9'), partOf('po_slice_9', 'slice_9', 'rat_9'), ...
                tissue('slice_9_bnst'), partOf('po_slice_9_bnst', 'slice_9_bnst', 'slice_9'), ...
                organism('rat_alone'), tissue('t_alone'), ...
                organism('dam_1'), organism('pup_1'), partOf('po_pup', 'pup_1', 'dam_1'), ...
                entityOf('culture', 'dish_1'), tissue('t_dish'), ...
                partOf('po_dish', 't_dish', 'dish_1')});
            docs = ndi.vintage.subjectDocs(S);
            ids = sort(cellfun(@(d) char(d.id()), docs, 'UniformOutput', false));
            testCase.verifyFalse(any(ismember({'slice_9', 'slice_9_bnst'}, ids)), ...
                'a slice (no kind, part_of an organism) is still a v1 subject');
            testCase.verifyEqual(ids, sort({'rat_9', 'rat_alone', 't_alone', ...
                'dam_1', 'pup_1', 'dish_1', 't_dish'}));
            % v2 reads still see the slice
            e = S.database_search(ndi.query('base.id', 'exact_string', 'slice_9', ''));
            testCase.verifyNumElements(e, 1);
        end

        function testGetsubjectsLeavesOutOnlyEpochGroups(testCase)
            % THE TIME MODEL ([one epoch group per distinct epoch set], Jess
            % Haley, 2026-12-02; DID-matlab #484): a standing Group entity
            % whose members (member_of) are all recording epochs is not a v1
            % subject and is left out. Pins the answer read through the
            % member_of query (VH-Lab/NDI-matlab#1385). The controls: a
            % cohort of animals is kept; a group with an epoch and an animal
            % is kept; a group an epoch is only part_of (no member_of) is
            % kept; the animals are kept, and the epochs are no subjects.
            S = ndi.unittest.vintage.evaluatingSession({organism('rat_g'), organism('rat_h'), ...
                entityOf('epoch', 'ep_1'), entityOf('epoch', 'ep_2'), ...
                entityOf('group', 'g_epochs'), memberOf('mo_1', 'ep_1', 'g_epochs'), ...
                memberOf('mo_2', 'ep_2', 'g_epochs'), ...
                entityOf('group', 'g_cohort'), memberOf('mo_3', 'rat_g', 'g_cohort'), ...
                memberOf('mo_4', 'rat_h', 'g_cohort'), ...
                entityOf('group', 'g_mixed'), memberOf('mo_5', 'ep_1', 'g_mixed'), ...
                memberOf('mo_6', 'rat_g', 'g_mixed'), ...
                entityOf('group', 'g_part'), partOf('po_g', 'ep_2', 'g_part')});
            docs = ndi.vintage.subjectDocs(S);
            ids = sort(cellfun(@(d) char(d.id()), docs, 'UniformOutput', false));
            testCase.verifyEqual(ids, sort({'rat_g', 'rat_h', 'g_cohort', 'g_mixed', 'g_part'}));
            % v2 reads still see the epoch group
            e = S.database_search(ndi.query('base.id', 'exact_string', 'g_epochs', ''));
            testCase.verifyNumElements(e, 1);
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
