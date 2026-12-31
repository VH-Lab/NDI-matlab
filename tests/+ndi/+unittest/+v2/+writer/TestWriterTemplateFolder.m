classdef TestWriterTemplateFolder < matlab.unittest.TestCase
%TESTWRITERTEMPLATEFOLDER The v2 writer reads and writes a template folder on disk.
%
%   [The template folder on disk] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27):
%   "one CSV per template under `entities/`, `statements/` and
%   `relations/`; `<table>.<list>.csv` for a list sheet ...; one
%   `wiring.csv`; array side files under `data/`; converted files in a
%   separate `derived/` folder beside it, never inside the lab's files".
%   [A re-import matches migrated identifiers] (the same day): "the preview
%   reports matched and new counts per template; zero matches is refused; a
%   partial match is shown, not refused". VH-Lab/NDI-matlab#1509.
%
%   ndi.v2.writer.writeFolder writes templates (headers only) or filled-in
%   rows; ndi.v2.writer.readFolder reads them back as the parts a write
%   call takes, planned here against ndi.unittest.v2.writer.fakeContext;
%   ndi.v2.writer.reimportMatches counts matched and new rows per template
%   and refuses an entity template of a re-import over a migrated dataset
%   that matches nothing. Filtered when did2.build or a v2 schema with
%   `entity` is missing.

    properties
        Store
        Ctx
        Root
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
            testCase.Root = tempname;
            mkdir(testCase.Root);
            root = testCase.Root;
            testCase.addTeardown(@() rmdir(root, 's'));
        end
    end

    methods (Test)
        function testTemplatesAreWrittenInTheDecidedLayout(testCase)
            folder = fullfile(testCase.Root, 'templates');
            lab = fullfile(testCase.Root, 'lab');
            mkdir(lab);
            specs = {ndi.v2.writer.kindSpec('entity', 'organism'), ...
                ndi.v2.writer.kindSpec('entity', 'Session'), ...
                testCase.bodyWeight(), ...
                ndi.v2.writer.kindSpec('relation', 'member of'), ...
                ndi.v2.writer.kindSpec('time_reference')};
            files = ndi.v2.writer.writeFolder(folder, specs, 'LabFolder', lab);
            expect = {'entities/organism.csv', 'entities/Session.csv', ...
                'statements/observation__mass__Body Weight.csv', ...
                'statements/observation__mass__Body Weight.conditions.csv', ...
                'relations/member of.csv', 'times/time_reference.csv', 'wiring.csv'};
            for k = 1:numel(expect)
                f = fullfile(folder, expect{k});
                testCase.verifyTrue(isfile(f), sprintf('%s is written', expect{k}));
                testCase.verifyTrue(any(strcmp(files, f)), sprintf('%s is listed', expect{k}));
            end
            testCase.verifyTrue(isfolder(fullfile(folder, 'data')), 'data/ for side files');
            testCase.verifyTrue(isfolder(fullfile(testCase.Root, 'derived')), 'derived/ beside the folder');
            inLab = dir(lab);
            testCase.verifyEmpty(setdiff({inLab.name}, {'.', '..'}), 'nothing in the lab''s files');
            nSheets = sum(cellfun(@(x) 1 + numel(x.lists), specs));
            testCase.verifyNumElements(files, nSheets + 1, 'every sheet of every template, and wiring.csv');
            h = ndi.v2.writer.csvSheet('read', fullfile(folder, 'entities', 'organism.csv'), 'main');
            testCase.verifyEqual(h.columns, {specs{1}.main.path}, 'the header is the template''s columns');
            testCase.verifySize(h.cells, [0 numel(specs{1}.main)]);
            w = ndi.v2.writer.csvSheet('read', fullfile(folder, 'wiring.csv'), 'wiring');
            testCase.verifyEqual(w.columns, {'probe', 'channels', 'subject', 'epoch', 'session'});
            % read back: one part per table, each with its template
            [parts, info] = ndi.v2.writer.readFolder(folder);
            testCase.verifyNumElements(parts, 5);
            labels = {parts.label};
            testCase.verifyEqual(sort(labels), sort({'entities/organism', 'entities/Session', ...
                'statements/observation__mass__Body Weight', 'relations/member of', 'times/time_reference'}));
            bw = parts(strcmp(labels, 'statements/observation__mass__Body Weight'));
            testCase.verifyEqual(bw.spec.className, 'observation');
            testCase.verifyEqual(bw.spec.valueKind, 'mass');
            v = bw.spec.fixed(strcmp({bw.spec.fixed.path}, 'variable')).value;
            testCase.verifyEqual(v.name, 'Body Weight');
            mo = parts(strcmp(labels, 'relations/member of'));
            testCase.verifyEqual(mo.spec.fixed(strcmp({mo.spec.fixed.path}, 'relation')).value.node, 'RO:0002350');
            testCase.verifyEqual([info.tables.rows], zeros(1, 5), 'the denominator: rows per table');
            testCase.verifyNotEmpty(info.wiring);
            testCase.verifyEqual(sort(info.inputs), sort(files), 'every CSV read is an input');
        end

        function testFilledRowsRoundTripAndPlan(testCase)
            folder = fullfile(testCase.Root, 'import');
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            obs = testCase.bodyWeight();
            bw = sheet('main', {'@row', 'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame'}, ...
                {'w1', 'mouse_0001', 24.1, 'gram', 'session_2026_12_01'; ...
                 'w2', 'mouse_0002', 22700, 'milligram', 'session_2026_12_01'});
            cond = sheet('conditions', {'@row', '@index', 'variable.name', 'logical'}, ...
                {'w1', 1, 'fasting', true; 'w2', 1, 'fasting', 'yes'});
            items = {struct('spec', ses, 'rows', sheet('main', {'local_identifier', 'name'}, {'session_2026_12_01', 'Dec 1'})), ...
                struct('spec', org, 'rows', sheet('main', {'local_identifier'}, {'mouse_0001'; 'mouse_0002'})), ...
                struct('spec', obs, 'rows', bw, 'sheets', cond)};
            ndi.v2.writer.writeFolder(folder, items);
            % local identifiers stay text: '0001' is never a number
            [parts, info] = ndi.v2.writer.readFolder(folder);
            testCase.verifyEqual([info.tables.rows], [1 2 2], 'Session, organism, Body Weight rows');
            pp = planParts(parts);
            [r, w] = testCase.plan(pp);
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 5, 'the same rows as given in memory');
            b = w.adds{end};
            testCase.verifyEqual(b.mass.grams, 22.7, 'AbsTol', 1e-12);
            testCase.verifyEqual(b.conditions.variable.node, 'ZECO:0000114');
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(planParts(ndi.v2.writer.readFolder(folder)));
            testCase.verifyEqual(r.outcomes.unchanged, 5, 'a re-run of the folder writes nothing');
            testCase.verifyTrue(all(cellfun(@isfile, info.inputs)));
            testCase.verifyNumElements(info.inputs, 5, 'three tables, a list sheet and wiring.csv');
        end

        function testAnArrayGoesToASideFileUnderData(testCase)
            folder = fullfile(testCase.Root, 'arrays');
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
                struct('node', 'NCIT:C81328', 'name', 'Body Weight'), 'Data', true);
            value = struct('values', magic(3), 'unit', 'gram');
            rows = sheet('main', {'@row', 'entity', '@data'}, {'w1', 'mouse_0001', value});
            ndi.v2.writer.writeFolder(folder, {struct('spec', obs, 'rows', rows)});
            main = ndi.v2.writer.csvSheet('read', fullfile(folder, 'statements', ...
                'observation__mass__Body Weight.csv'), 'main');
            cell3 = main.cells{1, strcmp(main.columns, '@data')};
            testCase.verifyTrue(startsWith(cell3, 'data/') && endsWith(cell3, '.mat'), ...
                'the cell names its side file under data/');
            [parts, info] = ndi.v2.writer.readFolder(folder);
            testCase.verifyTrue(any(strcmp({parts(1).spec.main.path}, '@data')), ...
                'a header with @data is read with the @data column');
            got = parts(1).rows.cells{1, strcmp(parts(1).rows.columns, '@data')};
            testCase.verifyEqual(got, value, 'the side file gives the array back');
            testCase.verifyTrue(any(endsWith(info.inputs, '.mat')), 'the side file is an input');
            % a side file outside data/ is refused
            main.cells{1, strcmp(main.columns, '@data')} = 'elsewhere/x.mat';
            ndi.v2.writer.csvSheet('write', fullfile(folder, 'statements', 'observation__mass__Body Weight.csv'), main);
            testCase.verifyError(@() ndi.v2.writer.readFolder(folder), 'ndi:v2:writer:badSideFile');
        end

        function testWhatIsNotTheLayoutIsRefused(testCase)
            folder = fullfile(testCase.Root, 'bad');
            ndi.v2.writer.writeFolder(folder, {ndi.v2.writer.kindSpec('entity', 'organism')});
            mkdir(fullfile(folder, 'sheets'));
            testCase.verifyError(@() ndi.v2.writer.readFolder(folder), 'ndi:v2:writer:badFolder', ...
                'a folder the layout does not have');
            rmdir(fullfile(folder, 'sheets'));
            ndi.v2.writer.csvSheet('write', fullfile(folder, 'entities', 'mouse.conditions.csv'), ...
                sheet('x', {'@row'}, cell(0, 1)));
            testCase.verifyError(@() ndi.v2.writer.readFolder(folder), 'ndi:v2:writer:badFolder', ...
                'a list sheet with no table');
            delete(fullfile(folder, 'entities', 'mouse.conditions.csv'));
            % the template folder is never inside the lab's files
            lab = fullfile(testCase.Root, 'lab');
            mkdir(lab);
            testCase.verifyError(@() ndi.v2.writer.writeFolder(fullfile(lab, 'templates'), ...
                {ndi.v2.writer.kindSpec('entity', 'organism')}, 'LabFolder', lab), 'ndi:v2:writer:insideLabFiles');
            testCase.verifyError(@() ndi.v2.writer.derivedFolder(fullfile(lab, 'templates'), 'LabFolder', lab), ...
                'ndi:v2:writer:insideLabFiles');
        end

        function testAReimportCountsMatchesAndRefusesNone(testCase)
            % mice stored as a migration wrote them; a re-import whose
            % identifiers are the migrated ones matches; one whose
            % identifiers are not is refused, on a migrated dataset only
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = testCase.plan(part('entities/organism', org, ...
                sheet('main', {'local_identifier'}, {'mouse_0001'; 'mouse_0002'})));
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            ctx = testCase.Ctx;
            ctx.holdsMigration = @() true;
            obs = testCase.bodyWeight();
            weights = sheet('main', {'entity', 'mass.source_numeric', 'mass.source_unit.name'}, {'mouse_0001', 24.1, 'gram'});
            % the migrated identifiers, partly: matched 1, new 1, not refused
            parts = [part('entities/organism', org, sheet('main', {'local_identifier'}, {'mouse_0001'; 'mouse_0009'})), ...
                part('statements/bw', obs, weights)];
            r = testCase.plan(parts);
            [m, ref] = ndi.v2.writer.reimportMatches(r, parts, true, ctx);
            testCase.verifyEqual({m.part}, {'entities/organism', 'statements/bw'});
            testCase.verifyEqual([m(1).rows m(1).matched m(1).new m(1).refused], [2 1 1 0]);
            testCase.verifyEqual([m(2).rows m(2).matched m(2).new], [1 0 1], ...
                'a statement template new to the dataset: shown, not refused');
            testCase.verifyEmpty(ref, 'a partial match is shown, not refused');
            % other identifiers: zero matches, refused
            parts(1) = part('entities/organism', org, sheet('main', {'local_identifier'}, {'M1'; 'M2'}));
            r = testCase.plan(parts(1));
            [m, ref] = ndi.v2.writer.reimportMatches(r, parts(1), true, ctx);
            testCase.verifyEqual([m.matched m.new], [0 2]);
            testCase.assertNumElements(ref, 1);
            testCase.verifyEqual(ref(1).code, 'no match');
            testCase.verifyEqual(ref(1).part, 'entities/organism');
            % not a re-import, or not a migrated dataset: counts only
            [~, ref] = ndi.v2.writer.reimportMatches(r, parts(1), false, ctx);
            testCase.verifyEmpty(ref);
            ctx.holdsMigration = @() false;
            [~, ref] = ndi.v2.writer.reimportMatches(r, parts(1), true, ctx);
            testCase.verifyEmpty(ref);
            % a database that cannot be asked is refused, never passed
            [~, ref] = ndi.v2.writer.reimportMatches(r, parts(1), true, rmfield(ctx, 'holdsMigration'));
            testCase.verifyEqual(ref(1).code, 'not measured');
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end

        function s = bodyWeight(~)
            s = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
                struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
        end
    end
end

function pp = planParts(parts)
% the parts readFolder returns, as ndi.v2.writer.plan takes them (run does
% this with ndi.v2.writer.readInput)
pp = struct('label', {}, 'spec', {}, 'sheets', {});
for k = 1:numel(parts)
    pp(end+1) = struct('label', parts(k).label, 'spec', parts(k).spec, ...
        'sheets', ndi.v2.writer.readInput(parts(k).rows, parts(k).sheets, parts(k).spec)); %#ok<AGROW>
end
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end
