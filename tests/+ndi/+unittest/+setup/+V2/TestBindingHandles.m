classdef TestBindingHandles < matlab.unittest.TestCase
%TESTBINDINGHANDLES NDI reads the binding registry's `handle` column, and rows without it as before.
%
%   Decided by Jess Haley, 2026-12-27 [one consistency batch] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; the 2026-12-27 v2 schema
%   review's D1; Waltham-Data-Science/did-schema#670, VH-Lab/NDI-matlab#1503):
%   did-schema gives each `entity_type_bindings` and `relation_bindings` row a
%   `handle`, the name code uses for it ('group', 'member_of'). Code changes
%   first (did-schema CLAUDE.md section 3, "a name that code compares"), so
%   NDI reads a row by its node, else by its handle, else by its stored name:
%   ndi.v2.vocabNodes (and so vocabHandle / vocabIs / vocabTerm),
%   ndi.v2.bindingRowHandle, ndi.v2.entityTypesFor and ndi.v2.relationPasses.
%
%   Each test writes a scratch binding_registry_meta.json, so it needs no
%   schema copy and CI never filters it. The same registry without the
%   column is read too, to show a row without it reads as it did.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   CI is the first run.

    properties
        Dir
    end

    methods (TestMethodSetup)
        function scratch(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
        end
    end

    methods (Test)
        function testAHandleNamesARowWhoseNameNDIDoesNotKnow(testCase)
            % "Data Set" with no node: by name alone NDI does not know it;
            % with the handle column it is `dataset`
            without = registry(testCase, 'without', {}, ...
                {struct('type', 'Data Set', 'node', '')});
            with = registry(testCase, 'with', {}, ...
                {struct('type', 'Data Set', 'node', '', 'handle', 'dataset')});
            testCase.verifyEqual(ndi.v2.vocabHandle('entity_type', 'Data Set', without), 'Data Set', ...
                'without the column a label NDI does not know passes through, as before');
            testCase.verifyEqual(ndi.v2.vocabHandle('entity_type', 'Data Set', with), 'dataset');
            testCase.verifyTrue(ndi.v2.vocabIs('entity_type', 'Data Set', 'dataset', with));
            % and a writer stores the row's own name for the handle
            t = ndi.v2.vocabTerm('entity_type', 'dataset', with);
            testCase.verifyEqual(t.name, 'Data Set');
        end

        function testAHandleAddsANodeTheTableLacks(testCase)
            % a row whose node NDI's table does not hold, named by its
            % handle: a document carrying that node reads as the handle
            p = registry(testCase, 'newnode', ...
                {struct('relation', struct('node', 'EMPTY:9999901', 'name', 'member of'), ...
                    'handle', 'member_of', 'passes', 'distributive')}, ...
                {struct('type', 'Group', 'node', 'EMPTY:9999902', 'handle', 'group')});
            testCase.verifyEqual(ndi.v2.vocabHandle('relation', ...
                struct('node', 'EMPTY:9999901', 'name', 'anything'), p), 'member_of');
            testCase.verifyEqual(ndi.v2.vocabHandle('entity_type', ...
                struct('node', 'EMPTY:9999902', 'name', 'anything'), p), 'group');
            % the nodes NDI's table holds still read
            testCase.verifyEqual(ndi.v2.vocabHandle('relation', ...
                struct('node', 'RO:0002350', 'name', 'member_of'), p), 'member_of');
            testCase.verifyEqual(ndi.v2.vocabHandle('entity_type', ...
                struct('node', 'NCIT:C43359', 'name', 'Group'), p), 'group');
            % the writer stores the schema's row: its node and its name
            testCase.verifyEqual(ndi.v2.vocabTerm('relation', 'member_of', p), ...
                struct('node', 'EMPTY:9999901', 'name', 'member of'));
        end

        function testTheNodeDecidesOverTheHandle(testCase)
            % a known node with a handle that disagrees: code matches by node
            row = struct('relation', struct('node', 'BFO:0000050', 'name', 'part of'), ...
                'handle', 'member_of', 'passes', 'assertions');
            p = registry(testCase, 'nodewins', {row}, {});
            testCase.verifyEqual(ndi.v2.bindingRowHandle('relation', row, p), 'part_of');
            testCase.verifyEqual(ndi.v2.vocabHandle('relation', 'part of', p), 'part_of');
            erow = struct('type', 'Organism', 'node', 'COB:0000022', 'handle', 'group');
            p2 = registry(testCase, 'nodewins2', {}, {erow});
            testCase.verifyEqual(ndi.v2.bindingRowHandle('entity_type', erow, p2), 'organism');
        end

        function testBindingRowHandleOrder(testCase)
            p = registry(testCase, 'order', {}, {});
            % 1. by node
            testCase.verifyEqual(ndi.v2.bindingRowHandle('entity_type', ...
                struct('type', 'Data Set', 'node', 'NCIT:C47824'), p), 'dataset');
            % 2. else by handle, a retired one read as the one that replaced it
            testCase.verifyEqual(ndi.v2.bindingRowHandle('entity_type', ...
                struct('type', 'Colony', 'node', '', 'handle', 'colony'), p), 'colony');
            testCase.verifyEqual(ndi.v2.bindingRowHandle('relation', ...
                struct('relation', struct('node', '', 'name', 'x'), 'handle', 'aliquot_of'), p), ...
                'sample_of');
            % 3. else by the stored name, as vocabHandle reads it
            testCase.verifyEqual(ndi.v2.bindingRowHandle('entity_type', ...
                struct('type', 'Colony', 'node', ''), p), 'Colony');
            testCase.verifyEqual(ndi.v2.bindingRowHandle('relation', ...
                struct('relation', struct('node', '', 'name', 'member_of')), p), 'member_of');
            % an empty handle is no handle
            testCase.verifyEqual(ndi.v2.bindingRowHandle('entity_type', ...
                struct('type', 'Colony', 'node', '', 'handle', ''), p), 'Colony');
        end

        function testEntityTypesForReadsTheHandle(testCase)
            types = {'organism', 'strain', 'session'};
            rows = cellfun(@(t) struct('type', t, 'requires', {{'name'}}), types, ...
                'UniformOutput', false);
            % a new physical kind stored under its label: named by its
            % handle when the row has one, by the label when it has not
            withRows = [rows, {struct('type', 'Colony', 'handle', 'colony', 'requires', {{'name'}})}];
            withoutRows = [rows, {struct('type', 'Colony', 'requires', {{'name'}})}];
            with = registry(testCase, 'etwith', {}, withRows);
            without = registry(testCase, 'etwithout', {}, withoutRows);
            testCase.verifyEqual(ndi.v2.entityTypesFor('subject', with), {'organism', 'colony'});
            testCase.verifyEqual(ndi.v2.entityTypesFor('subject', without), {'organism', 'Colony'}, ...
                'a row without the column reads as before');
            % a merged class stored under its label, with its handle
            relabelled = registry(testCase, 'etlabel', {}, ...
                {struct('type', 'Organism', 'node', 'COB:0000022', 'handle', 'organism'), ...
                 struct('type', 'Session', 'node', '', 'handle', 'session')});
            testCase.verifyEqual(ndi.v2.entityTypesFor('session', relabelled), {'session'});
            testCase.verifyEqual(ndi.v2.entityTypesFor('subject', relabelled), {'organism'});
        end

        function testRelationPassesReadsTheHandle(testCase)
            rows = {struct('relation', struct('node', 'EMPTY:9999903', 'name', 'Thing Of'), ...
                        'handle', 'thing_of', 'passes', 'assertions'), ...
                    struct('relation', struct('node', 'RO:0002350', 'name', 'member of'), ...
                        'handle', 'member_of', 'passes', 'distributive')};
            P = ndi.v2.relationPasses(registry(testCase, 'passes', rows, {}));
            testCase.verifyEqual(P.names, {'thing_of', 'member_of'});
            testCase.verifyEqual(P.assertions, {'thing_of'});
            testCase.verifyEqual(P.distributive, {'member_of'});
            % without the column the unknown relation is named by its label
            rows{1} = rmfield(rows{1}, 'handle');
            rows{2} = rmfield(rows{2}, 'handle');
            P = ndi.v2.relationPasses(registry(testCase, 'passesold', rows, {}));
            testCase.verifyEqual(P.names, {'Thing Of', 'member_of'});
        end
    end
end

function p = registry(testCase, sub, relationRows, entityRows)
% a scratch schema folder holding only binding_registry_meta.json, with
% RELATIONROWS as relation_bindings and ENTITYROWS as entity_type_bindings
% (cell arrays of structs; an empty one leaves that list out)
p = fullfile(testCase.Dir, sub);
mkdir(p);
reg = struct();
if ~isempty(relationRows)
    reg.relation_bindings = relationRows;
end
if ~isempty(entityRows)
    reg.entity_type_bindings = entityRows;
end
fid = fopen(fullfile(p, 'binding_registry_meta.json'), 'w');
fwrite(fid, jsonencode(reg));
fclose(fid);
end
