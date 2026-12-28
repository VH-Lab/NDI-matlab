classdef TestEnsembleMembers < matlab.unittest.TestCase
%TESTENSEMBLEMEMBERS ndi.vintage.ensembleMembers: a migrated ensemble's roster
%   for one epoch, in column order, from the epoch-scoped member_of edges the
%   dissolved map became (Decided by Jess Haley, 2026-10-22 [ensemble
%   retired]); the edge shape is ndi.migrate.internal.ensembleMembership's.
%   [The epoch of a relation is its time's frame] (Jess Haley, 2026-12-27):
%   the second pass writes the epoch as the frame of the edge's own time
%   (`frame_id`), not `epoch_id`; the reader reads both shapes, since
%   corpora migrated before carry `epoch_id` until they are migrated again.

    methods (Test)
        function testTheRosterComesBackInColumnOrderForItsEpoch(testCase)
            rels = {rel('nrn_b', 1, 'ep_a'), rel('nrn_a', 0, 'ep_a'), rel('nrn_c', 0, 'ep_b')};
            ids = ndi.vintage.ensembleMembers(rels, @(id) epochEntityById(id), 't00001');
            testCase.verifyEqual(ids, {'nrn_a', 'nrn_b'});
            ids = ndi.vintage.ensembleMembers(rels, @(id) epochEntityById(id), 't00002');
            testCase.verifyEqual(ids, {'nrn_c'});
        end

        function testTheOntologyLabelNameIsAlsoMemberOf(testCase)
            r = rel('nrn_a', 0, 'ep_a');
            r.directed_relation.relation = struct('node', '', 'name', 'member of');
            testCase.verifyEqual(ndi.vintage.ensembleMembers({r}, @(id) epochEntityById(id), 't00001'), {'nrn_a'});
        end

        function testAnEpochFramedRosterIsRead(testCase)
            % the new shape: the epoch is the frame of the edge's time
            rels = {framedRel('nrn_b', 1, 'ep_a'), framedRel('nrn_a', 0, 'ep_a'), framedRel('nrn_c', 0, 'ep_b')};
            ids = ndi.vintage.ensembleMembers(rels, @(id) epochEntityById(id), 't00001');
            testCase.verifyEqual(ids, {'nrn_a', 'nrn_b'});
            ids = ndi.vintage.ensembleMembers(rels, @(id) epochEntityById(id), 't00002');
            testCase.verifyEqual(ids, {'nrn_c'});
        end

        function testBothShapesAreReadTogether(testCase)
            % an old epoch_id edge and a new framed edge of one epoch: one roster
            rels = {rel('nrn_b', 1, 'ep_a'), framedRel('nrn_a', 0, 'ep_a')};
            ids = ndi.vintage.ensembleMembers(rels, @(id) epochEntityById(id), 't00001');
            testCase.verifyEqual(ids, {'nrn_a', 'nrn_b'});
        end

        function testTheFrameIsReadBeforeEpochId(testCase)
            % an edge with both reads its time's frame
            r = framedRel('nrn_a', 0, 'ep_b');
            r.depends_on(end+1) = struct('name', 'epoch_id', 'value', 'ep_a');
            testCase.verifyEqual(ndi.v2.relationEpoch(r), 'ep_b');
            testCase.verifyEmpty(ndi.vintage.ensembleMembers({r}, @(id) epochEntityById(id), 't00001'));
            testCase.verifyEqual(ndi.vintage.ensembleMembers({r}, @(id) epochEntityById(id), 't00002'), {'nrn_a'});
        end

        function testTheSecondPassWritesWhatTheReaderReads(testCase)
            % ndi.migrate.internal.ensembleMembership's own edges, epoch
            % framed, are read back by this reader for their epoch
            testCase.assumeTrue(~isempty(which('did2.convert.mintId')), ...
                'did2.convert (DID-matlab V2) is not on the path');
            structs = {ensembleMap('ens_1', 't00001', {'nrn_1', 'nrn_2'}), ...
                subject('ens_1'), subject('nrn_1'), subject('nrn_2')};
            [~, minted] = ndi.migrate.internal.ensembleMembership(structs, ...
                'EpochDocumentIdFor', @(e, sid) ['epochdoc_' e]);
            testCase.assertNotEmpty(minted, 'the pass minted the member_of edges');
            for k = 1:numel(minted)
                names = {minted{k}.depends_on.name};
                testCase.verifyTrue(any(strcmp(names, 'frame_id')), 'the epoch is the frame');
                testCase.verifyFalse(any(strcmp(names, 'epoch_id')), 'no epoch_id');
            end
            docById = @(id) epochIfKnown(id, 'epochdoc_t00001', 't00001');
            ids = ndi.vintage.ensembleMembers(minted, docById, 't00001');
            testCase.verifyEqual(ids, {'nrn_1', 'nrn_2'}, 'the roster, in column order');
            testCase.verifyEmpty(ndi.vintage.ensembleMembers(minted, docById, 't00002'), ...
                'and only for its epoch');
        end

        function testAnotherRelationIsNotAMember(testCase)
            r = rel('nrn_a', 0, 'ep_a');
            r.directed_relation.relation = struct('node', 'RO:0001000', 'name', 'derived_from');
            testCase.verifyEmpty(ndi.vintage.ensembleMembers({r}, @(id) epochEntityById(id), 't00001'));
        end
    end
end

function r = rel(child, order, epochDoc)
r = struct();
r.document_class = struct('class_name', 'directed_relation');
r.base = struct('id', ['r_' child]);
r.depends_on = [struct('name', 'child_id', 'value', child), ...
    struct('name', 'parent_id', 'value', 'ens_1'), ...
    struct('name', 'epoch_id', 'value', epochDoc)];
r.directed_relation = struct('relation', struct('node', 'RO:0002350', 'name', 'member_of'), ...
    'order', order);
end

function r = framedRel(child, order, epochDoc)
% the shape [the epoch of a relation is its time's frame] writes: the epoch
% frames the edge's own inline time, "happens during" it, no reading
r = struct();
r.document_class = struct('class_name', 'directed_relation');
r.base = struct('id', ['r_' child]);
r.depends_on = [struct('name', 'child_id', 'value', child), ...
    struct('name', 'parent_id', 'value', 'ens_1'), ...
    struct('name', 'frame_id', 'value', epochDoc)];
r.directed_relation = struct('relation', struct('node', 'RO:0002350', 'name', 'member_of'), ...
    'order', order, 'time_reference', struct('origin_relation', ...
    struct('node', 'RO:0002092', 'name', 'happens during')));
end

function b = ensembleMap(ensembleId, epochId, neuronIds)
% a did_v1 `ensemble` map document as pass 1 hands it on (the fixture of
% ndi.unittest.migrate.TestEnsembleMembership, mapBody)
b = struct();
b.document_class = struct('definition', '$NDIDOCUMENTPATH/ensemble/ensemble.json', ...
    'validation', '$NDISCHEMAPATH/ensemble/ensemble_schema.json', ...
    'class_name', 'ensemble', 'property_list_name', 'ensemble', 'class_version', 1, ...
    'superclasses', struct('definition', {'$NDIDOCUMENTPATH/base.json', ...
        '$NDIDOCUMENTPATH/epochid.json', '$NDIDOCUMENTPATH/app.json'}), ...
    'schema_version', 'did_v1');
deps = [struct('name', 'element_id', 'value', ensembleId), ...
    struct('name', 'element_epoch_id', 'value', ['aepoch_' epochId])];
for k = 1:numel(neuronIds)
    deps(end+1) = struct('name', sprintf('neuron_id_%d', k), 'value', neuronIds{k}); %#ok<AGROW>
end
b.depends_on = deps;
b.base = baseBlock(['map_' ensembleId '_' epochId]);
b.epochid = struct('epochid', epochId);
b.app = struct('name', 'ndi.element.ensemble', 'version', '1.0', 'url', '', ...
    'os', '', 'os_version', '', 'interpreter', '', 'interpreter_version', '');
b.files = struct('file_list', {{'neuron_names.txt'}});
b.ensemble = struct('ensemble_name', 'V1', 'value_type', 'spiketimes', ...
    'value_description', '', 'num_neurons', numel(neuronIds), ...
    'clocktype', 'dev_local_time');
end

function b = subject(id)
% a migrated neuron or ensemble: an `entity`, id preserved (the fixture of
% ndi.unittest.migrate.TestEnsembleMembership, subjectBody)
b = struct();
b.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
    'schema_version', 'did_v2');
b.depends_on = struct('name', {}, 'value', {});
b.base = baseBlock(id);
b.entity = struct('type', struct('node', '', 'name', 'device'), 'local_identifier', id);
end

function x = baseBlock(id)
x = struct('id', id, 'session_id', 'sess_1', 'name', 'n', ...
    'datestamp', '2024-01-01T00:00:00.000Z');
end

function p = epochIfKnown(id, epochDocId, localId)
p = [];
if strcmp(id, epochDocId)
    p = struct('entity', struct('local_identifier', localId));
end
end

function p = epochEntityById(id)
p = [];
switch id
    case 'ep_a'
        p = struct('entity', struct('local_identifier', 't00001'));
    case 'ep_b'
        p = struct('entity', struct('local_identifier', 't00002'));
end
end
