classdef TestWriterDatasetRecord < matlab.unittest.TestCase
%TESTWRITERDATASETRECORD The dataset entity row written into a dataset is the dataset's own record.
%
%   ndi.setup.conv.haley import_V2_decisions.md #109 (c) (Jess Haley,
%   2026-10-20): "the dataset entity is the dataset folder's own record",
%   and "that entity's `base.id` IS the session id"; ndi.setup.V2.createDataset
%   refuses "A `dataset` entity with another id". The writer minted the
%   dataset entity row's id from its key (dataset + local_identifier), so
%   writing it into a dataset folder made a second dataset record (found by
%   VH-Lab/NDI-matlab#1552). Written into a dataset (CTX.datasetId, which
%   ndi.v2.writer.context sets for an ndi.dataset), a Data Set entity row
%   now takes the dataset's own id. Builder's choices (ndi.v2.writer.plan
%   ownDatasetRecord): a Data Set row is a reference dataset, minted as
%   before, when a stored Data Set entity other than the record holds its
%   local_identifier or when the record already holds another
%   local_identifier; a stored record that is not a Data Set entity is
%   refused ('record class'); two rows of one call cannot both be the
%   record ('duplicate'). Written anywhere else (a bare database: the
%   preview's default), the id is minted from the key, as before.
%
%   Planned against ndi.unittest.v2.writer.fakeContext, with the Data Set
%   type (NCIT:C47824, on session_less_kinds) among the dataset-keyed types.
%   Filtered when did2.build or a v2 schema with `entity` is missing.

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
            % a dataset-keyed Data Set, as ndi.v2.writer.datasetKeyedTypes
            % reads it from session_less_kinds
            testCase.Ctx.datasetKeyed = [reshape(testCase.Ctx.datasetKeyed, 1, []), {dataSetNode()}];
            inner = testCase.Ctx.findLocal;
            store = testCase.Store;
            testCase.Ctx.findLocal = @(local, sid) withDataSets(store, local, sid, inner);
            testCase.Ctx.datasetId = testCase.Ctx.scopeId;
        end
    end

    methods (Test)
        function testTheDatasetRowTakesTheDatasetsOwnId(testCase)
            [r, w] = testCase.plan(testCase.datasetPart({'haley'}));
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(r.per_row(1).id, testCase.Ctx.datasetId, ...
                'the dataset entity is the dataset''s own record (#109c)');
            testCase.verifyEqual(w.adds{1}.id, testCase.Ctx.datasetId);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(testCase.datasetPart({'haley'}));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'a re-run finds it again: no second record');
            testCase.verifyEqual(r.per_row(1).id, testCase.Ctx.datasetId);
        end

        function testOtherRowsNameTheRecord(testCase)
            sp = ndi.v2.writer.kindSpec('statement', 'assertion', 'term');
            s = sheet('main', {'entity', 'variable.name', 'term.node'}, {'haley', 'species', 'NCBITaxon:10090'});
            [r, w] = testCase.plan([testCase.datasetPart({'haley'}), part('statements', sp, s)]);
            testCase.assertEmpty(r.refusals);
            st = w.adds{cellfun(@(b) strcmp(b.document_class.class_name, 'assertion'), w.adds)};
            testCase.verifyEqual(edgeOf(st, 'entity_id'), testCase.Ctx.datasetId, ...
                'a row naming the dataset by local_identifier points at the record');
        end

        function testAStoredRecordGetsANewVersion(testCase)
            % createDataset's record, built by datasetMetadata with the
            % dataset's id and no local_identifier (Haley decision #115)
            id = testCase.Ctx.datasetId;
            testCase.Store(id) = entityBody(id, '', 'Haley dataset');
            % (a new version needs a reason, so the call gives one)
            [r, w] = testCase.plan(testCase.datasetPart({'haley'}), 'Reason', 'the writer''s metadata');
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(r.per_row(1).id, id);
            testCase.verifyEqual(r.outcomes.new_version, 1, 'the record gains its local_identifier');
            testCase.verifyEmpty(w.adds);
        end

        function testARecordOfAnotherClassIsRefused(testCase)
            id = testCase.Ctx.datasetId;
            b = entityBody(id, '', 'Haley dataset');
            b.document_class = struct('class_name', 'session', 'superclasses', struct('class_name', {'document'}));
            b = rmfield(b, 'entity_type');
            testCase.Store(id) = b;
            r = testCase.plan(testCase.datasetPart({'haley'}));
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'record class');
        end

        function testAReferenceDatasetIsMintedAsBefore(testCase)
            id = testCase.Ctx.datasetId;
            testCase.Store(id) = entityBody(id, 'haley', 'Haley dataset');
            % (the record's name changes: a new version, with a reason)
            [r, w] = testCase.plan(testCase.datasetPart({'haley'; 'annotation'}), 'Reason', 'renamed');
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(r.per_row(1).id, id);
            testCase.verifyEqual(r.outcomes.new_version, 1);
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyNotEqual(r.per_row(2).id, id, ...
                'a Data Set the record is not (a gene list''s annotation) is its own document');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(testCase.datasetPart({'annotation'}));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'found again by its local_identifier');
        end

        function testTwoRowsCannotBothBeTheRecord(testCase)
            r = testCase.plan(testCase.datasetPart({'haley'; 'annotation'}));
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'duplicate');
        end

        function testOutsideADatasetTheIdIsMinted(testCase)
            testCase.Ctx.datasetId = '';
            r = testCase.plan(testCase.datasetPart({'haley'}));
            testCase.assertEmpty(r.refusals);
            testCase.verifyNotEqual(r.per_row(1).id, testCase.Ctx.scopeId, ...
                'a bare database (the preview) mints the id from the key, as before');
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end

        function p = datasetPart(~, locals)
            spec = ndi.v2.writer.kindSpec('entity', struct('node', dataSetNode(), 'name', ''));
            names = cellfun(@(x) ['the ' x ' data set'], locals, 'UniformOutput', false);
            p = part('datasets', spec, sheet('main', {'local_identifier', 'name'}, [locals, names]));
        end
    end
end

function n = dataSetNode()
n = 'NCIT:C47824';
end

function out = withDataSets(store, local, sid, inner)
% the fake's findLocal, with the stored Data Set entities found by dataset
out = inner(local, sid);
if ~isempty(sid)
    return;
end
ks = keys(store);
for k = 1:numel(ks)
    b = store(ks{k});
    if strcmp(b.document_class.class_name, 'entity') && isfield(b, 'entity_type') ...
            && strcmp(b.entity_type.node, dataSetNode()) && isfield(b, 'local_identifier') ...
            && strcmp(b.local_identifier, local) && ~any(strcmp({out.id}, ks{k}))
        out(end+1).id = ks{k}; %#ok<AGROW>
    end
end
end

function b = entityBody(id, local, name)
b = struct('document_class', struct('class_name', 'entity', ...
    'superclasses', struct('class_name', {'document'})), ...
    'depends_on', struct('name', {}, 'document_id', {}), 'id', id, ...
    'document_creation_timestamp', '2026-12-21T09:00:00.000Z', 'version', 1, ...
    'entity_type', struct('node', dataSetNode(), 'name', 'Data Set'), 'name', name);
if ~isempty(local)
    b.local_identifier = local;
end
end

function id = edgeOf(b, name)
id = '';
for k = 1:numel(b.depends_on)
    if strcmp(b.depends_on(k).name, name)
        id = b.depends_on(k).document_id;
    end
end
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
