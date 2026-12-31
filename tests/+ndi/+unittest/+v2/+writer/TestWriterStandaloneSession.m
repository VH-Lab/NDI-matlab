classdef TestWriterStandaloneSession < matlab.unittest.TestCase
%TESTWRITERSTANDALONESESSION A session may stand alone: the writer makes no dataset, and warns on a shared local_identifier.
%
%   Jess Haley, 2026-12-27, [a session may stand alone] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1505): a
%   session may exist with no dataset, its entities scoped by the session;
%   the writer never creates a dataset itself; the writer warns when a
%   local identifier it writes already exists in another dataset-less
%   session.
%
%   Planned against ndi.unittest.v2.writer.fakeContext as a session written
%   alone (CTX.datasetId '': no dataset record), with
%   CTX.standaloneHolders, the lookup ndi.v2.writer.context gives the plan,
%   replaced by a stand-in that names the holders. The lookup itself, on a
%   real database, is ndi.unittest.v2.writer.TestWriterStandaloneSessionDatabase.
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
            testCase.Ctx.datasetId = '';   % a session written alone
            testCase.Ctx.standaloneHolders = @(local) noHolders(local);
        end
    end

    methods (Test)
        function testTheWriterNeverCreatesADataset(testCase)
            [r, w] = testCase.plan(testCase.sessionParts('day_1', {'plate_1'}));
            testCase.assertEmpty(r.refusals);
            testCase.assertNotEmpty(w.adds, 'the denominator: the call writes documents');
            fprintf('a session written alone: %d document(s) written\n', numel(w.adds));
            for k = 1:numel(w.adds)
                b = w.adds{k};
                chain = classChainOf(b);
                testCase.verifyFalse(any(strcmp(chain, 'dataset')), 'no dataset document');
                if isfield(b, 'entity_type') && isstruct(b.entity_type)
                    testCase.verifyNotEqual(char(b.entity_type.node), 'NCIT:C47824', ...
                        'no Data Set entity: the session is its own scope');
                end
            end
            classes = cellfun(@(b) b.document_class.class_name, w.adds, 'UniformOutput', false);
            testCase.verifyEqual(sum(strcmp(classes, 'entity')), 2, 'the session and the plate only');
        end

        function testALocalIdentifierAnotherLoneSessionHoldsIsWarned(testCase)
            testCase.Ctx.standaloneHolders = @(local) holders(local, 'plate_1');
            [r, w] = testCase.plan(testCase.sessionParts('day_2', {'plate_1', 'plate_2'}));
            testCase.assertEmpty(r.refusals, 'a warning, never a refusal');
            testCase.verifyNotEmpty(w.adds, 'the rows are still written');
            H = r.held_elsewhere;
            testCase.verifyTrue(H.measured);
            testCase.verifyEqual(H.inspected, 3, 'the denominator: day_2, plate_1 and plate_2');
            testCase.verifyEqual(H.count, 1);
            testCase.verifyEqual(H.rows(1).local_identifier, 'plate_1');
            testCase.verifyEqual(H.rows(1).holders(1).session, otherSession());
            testCase.verifySubstring(H.rows(1).sentence, 'plate_1');
            testCase.verifySubstring(H.rows(1).sentence, 'day_1');
            testCase.verifySubstring(H.rows(1).sentence, 'sameAs');
        end

        function testTheRowsOwnEntityIsNotAHolder(testCase)
            [r, w] = testCase.plan(testCase.sessionParts('day_1', {'plate_1'}));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            isPlate = cellfun(@(b) isfield(b, 'local_identifier') && strcmp(b.local_identifier, 'plate_1'), w.adds);
            testCase.assertEqual(nnz(isPlate), 1);
            id = w.adds{isPlate}.id;
            % the stand-in names the plate itself: the row's own entity
            testCase.Ctx.standaloneHolders = @(local) holders(local, 'plate_1', id);
            main = testCase.sessionParts('day_1', {'plate_1'});
            main(2).sheets.columns{end+1} = 'notes';
            main(2).sheets.cells{1, end+1} = 'scratched lid';
            r = testCase.plan(main, 'Reason', 'a note');
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.new_version, 1);
            testCase.verifyEqual(r.held_elsewhere.inspected, 1, 'the new version is inspected');
            testCase.verifyEqual(r.held_elsewhere.count, 0, 'its own entity is not another holder');
        end

        function testAnUnchangedRowIsNotInspected(testCase)
            [r, w] = testCase.plan(testCase.sessionParts('day_1', {'plate_1'}));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            testCase.Ctx.standaloneHolders = @(local) holders(local, 'plate_1');
            r = testCase.plan(testCase.sessionParts('day_1', {'plate_1'}));
            testCase.verifyEqual(r.outcomes.unchanged, 2);
            testCase.verifyEqual(r.held_elsewhere.inspected, 0, 'a re-run writes nothing');
            testCase.verifyEqual(r.held_elsewhere.count, 0);
        end

        function testTheWarningIsAnEntryOfTheReportsWarnings(testCase)
            % writer spec 7.2: a `warnings` entry, with a code, a sentence
            % and what it names (the identifier and both sessions)
            testCase.Ctx.standaloneHolders = @(local) holders(local, 'plate_1');
            [r, w] = testCase.plan(testCase.sessionParts('day_2', {'plate_1', 'plate_2'}));
            testCase.assertEmpty(r.refusals, 'a warning, never a refusal');
            testCase.verifyNotEmpty(w.adds, 'the rows are still written');
            testCase.assertTrue(isfield(r, 'warnings'), 'the report has a warnings list');
            testCase.verifyEqual(r.held_elsewhere.inspected, 3, 'the denominator: day_2, plate_1 and plate_2');
            testCase.assertNumElements(r.warnings, 1, 'one other session holds plate_1');
            x = r.warnings(1);
            testCase.verifyEqual(x.code, 'local identifier in another dataset-less session');
            testCase.verifyEqual(x.part, r.held_elsewhere.rows(1).part);
            testCase.verifyEqual(x.row, r.held_elsewhere.rows(1).row);
            testCase.verifyEqual(x.sheet, 'main');
            testCase.verifyEqual(x.names.local_identifier, 'plate_1');
            testCase.verifyEqual(x.names.id, r.held_elsewhere.rows(1).id);
            testCase.verifyEqual(x.names.session, sessionIdOf(r, 'sessions'), 'the row''s own session');
            testCase.verifyEqual(x.names.session_local_identifier, 'day_2');
            testCase.verifyEqual(x.names.other_session, otherSession());
            testCase.verifyEqual(x.names.other_session_local_identifier, 'day_1');
            testCase.verifyEqual(x.names.other_ids, {'cccccccccccccccc_plate000000001'});
            testCase.verifyNotEqual(x.names.id, x.names.other_ids{1}, 'two entities: no id changes');
            testCase.verifySubstring(x.sentence, 'plate_1');
            testCase.verifySubstring(x.sentence, 'day_1');
            testCase.verifySubstring(x.sentence, 'day_2');
            testCase.verifySubstring(x.sentence, 'sameAs');
        end

        function testEachOtherLoneSessionIsItsOwnWarning(testCase)
            % "for each one found, adds an entry" (writer spec section 4)
            testCase.Ctx.standaloneHolders = @(local) twoHolders(local, 'plate_1');
            r = testCase.plan(testCase.sessionParts('day_3', {'plate_1'}));
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(r.held_elsewhere.count, 1, 'one row is held elsewhere');
            testCase.assertNumElements(r.warnings, 2, 'held in two other sessions: two entries');
            testCase.verifyEqual(sort({r.warnings.code}), ...
                repmat({'local identifier in another dataset-less session'}, 1, 2));
            others = arrayfun(@(x) x.names.other_session, r.warnings, 'UniformOutput', false);
            testCase.verifyEqual(sort(others), sort({otherSession(), thirdSession()}));
            locals = arrayfun(@(x) x.names.other_session_local_identifier, r.warnings, 'UniformOutput', false);
            testCase.verifyEqual(sort(locals), {'day_1', 'day_2'});
        end

        function testNoHolderNoWarning(testCase)
            r = testCase.plan(testCase.sessionParts('day_1', {'plate_1'}));
            testCase.assertEmpty(r.refusals);
            testCase.verifyTrue(r.held_elsewhere.measured);
            testCase.verifyGreaterThan(r.held_elsewhere.inspected, 0, 'the denominator');
            testCase.assertTrue(isfield(r, 'warnings'));
            testCase.verifyEmpty(r.warnings);
            testCase.verifyTrue(all(isfield(r.warnings, {'part', 'row', 'sheet', 'code', 'sentence', 'names'})), ...
                'an empty list still has every field');
        end

        function testWithoutTheLookupItIsNotMeasured(testCase)
            testCase.Ctx = rmfield(testCase.Ctx, 'standaloneHolders');
            r = testCase.plan(testCase.sessionParts('day_1', {'plate_1'}));
            testCase.assertEmpty(r.refusals);
            testCase.verifyFalse(r.held_elsewhere.measured, 'not measured, never "none"');
            testCase.verifyEqual(r.held_elsewhere.inspected, 0);
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end

        function p = sessionParts(~, session, plates)
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            mat = ndi.v2.writer.kindSpec('entity', 'material entity');
            plates = reshape(plates, [], 1);
            p = [part('sessions', ses, sheet('main', {'local_identifier'}, {session})), ...
                part('plates', mat, sheet('main', {'local_identifier', 'session'}, ...
                    [plates, repmat({session}, numel(plates), 1)]))];
        end
    end
end

function s = otherSession()
s = 'bbbbbbbbbbbbbbbb_session00000001';
end

function s = thirdSession()
s = 'dddddddddddddddd_session00000002';
end

function id = sessionIdOf(r, part)
% the id of the one row of PART in the report's per_row
at = strcmp({r.per_row.part}, part);
id = r.per_row(find(at, 1)).id;
end

function h = twoHolders(local, held)
% the stand-in lookup: LOCAL is held in the lone sessions day_1 and day_2
% when it is HELD
h = noHolders();
if strcmp(local, held)
    h = struct('id', {'cccccccccccccccc_plate000000001', 'eeeeeeeeeeeeeeee_plate000000002'}, ...
        'session', {otherSession(), thirdSession()}, 'local_identifier', {'day_1', 'day_2'});
end
end

function h = noHolders(~)
h = struct('id', {}, 'session', {}, 'local_identifier', {});
end

function h = holders(local, held, id)
% the stand-in lookup: LOCAL is held by one entity (ID, default a made-up
% one) of the lone session day_1 when it is HELD
if nargin < 3
    id = 'cccccccccccccccc_plate000000001';
end
h = noHolders();
if strcmp(local, held)
    h = struct('id', id, 'session', otherSession(), 'local_identifier', 'day_1');
end
end

function c = classChainOf(b)
c = {b.document_class.class_name};
if isfield(b.document_class, 'superclasses') && ~isempty(b.document_class.superclasses)
    c = [c, {b.document_class.superclasses.class_name}];
end
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
