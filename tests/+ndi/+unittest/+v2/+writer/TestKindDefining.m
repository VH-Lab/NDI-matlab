classdef TestKindDefining < matlab.unittest.TestCase
%TESTKINDDEFINING ndi.v2.writer.kindDefining reads the kind rows in both spellings.
%
%   [Kind-defining statements] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27;
%   VH-Lab/NDI-matlab#1501): "the `subject_defining` flag becomes
%   `kind_defining`; each flagged row names the entity type whose kind it
%   states (organism: Species; device: Equipment Type; cell: cell type;
%   cell culture: culture type; material entity: material type) ...
%   Developmental Stage is unflagged". Waltham-Data-Science/did-schema#710
%   writes `kind_defining` and `kind_of`; a registry before it spells
%   `subject_defining` and names no type, and is read too.
%
%   The literal registries need nothing on the path. The last test reads
%   the registry DID_SCHEMA_PATH holds, whichever spelling it uses, and is
%   filtered when there is none.

    methods (Test)
        function testTheOldSpellingTakesTheDecisionsTypes(testCase)
            K = ndi.v2.writer.kindDefining(oldRegistry());
            testCase.verifyEqual(K.rows_read, 7, 'the denominator: every row read');
            testCase.verifyEqual(K.flagged, 6);
            testCase.verifyEqual(K.flag, 'subject_defining');
            testCase.verifyEqual(sort({K.kinds.handle}), sort({'organism', 'device', 'cell', 'culture', 'material'}));
            testCase.verifyFalse(any([K.kinds.kind_of_given]));
            testCase.verifyEqual(K.skipped, {'Developmental Stage'}, ...
                'a flagged row the decision unflags is listed, not read as a kind');
            testCase.verifyEmpty(K.unresolved);
            sp = K.kinds(strcmp({K.kinds.handle}, 'organism'));
            testCase.verifyEqual(sp.variable.node, 'NCIT:C45293');
            testCase.verifyEqual(sp.entity_type, 'COB:0000022');
        end

        function testTheNewSpellingReadsKindOf(testCase)
            reg = newRegistry();
            K = ndi.v2.writer.kindDefining(reg);
            testCase.verifyEqual(K.rows_read, 7);
            testCase.verifyEqual(K.flagged, 5, 'Developmental Stage is unflagged');
            testCase.verifyEqual(K.flag, 'kind_defining');
            testCase.verifyTrue(all([K.kinds.kind_of_given]));
            testCase.verifyEmpty(K.skipped);
            c = K.kinds(strcmp({K.kinds.handle}, 'culture'));
            testCase.verifyEqual(c.variable.name, 'culture type');
            testCase.verifyEqual(c.entity_type, 'OBI:0001876');
            % kind_of wins over the table: a row may name another type
            reg.subject_statement_bindings{1}.kind_of = 'cell';
            K = ndi.v2.writer.kindDefining(reg);
            sp = K.kinds(strcmp(cellfun(@(v) v.node, {K.kinds.variable}, 'UniformOutput', false), 'NCIT:C45293'));
            testCase.verifyEqual(sp.handle, 'cell');
            % a handle no entity_type_bindings row has is listed, not read
            reg.subject_statement_bindings{1}.kind_of = 'no_such_type';
            K = ndi.v2.writer.kindDefining(reg);
            testCase.verifyEqual(K.unresolved, {'Species -> no_such_type'});
            testCase.verifyNumElements(K.kinds, 4);
        end

        function testKindDefiningWinsOverTheOldFlagOnOneRow(testCase)
            % a row that has both: kind_defining is read, subject_defining not
            reg = newRegistry();
            reg.subject_statement_bindings{6}.subject_defining = true;   % Developmental Stage
            K = ndi.v2.writer.kindDefining(reg);
            testCase.verifyEqual(K.flagged, 5);
            % a registry with rows of each spelling says so
            reg = newRegistry();
            reg.subject_statement_bindings{1} = rmfield(reg.subject_statement_bindings{1}, {'kind_defining', 'kind_of'});
            reg.subject_statement_bindings{1}.subject_defining = true;
            K = ndi.v2.writer.kindDefining(reg);
            testCase.verifyEqual(K.flag, 'both');
            testCase.verifyNumElements(K.kinds, 5);
        end

        function testAStructArrayRegistryAndAnEmptyOne(testCase)
            % jsondecode gives a struct array when the rows share fields: a
            % missing flag is then [] and is not read as either spelling
            rows = [struct('variable', struct('node', 'NCIT:C45293', 'name', 'Species'), ...
                        'kind_defining', true, 'kind_of', 'organism', 'subject_defining', []), ...
                    struct('variable', struct('node', 'NCIT:C43531', 'name', 'Developmental Stage'), ...
                        'kind_defining', [], 'kind_of', [], 'subject_defining', [])];
            reg = struct('subject_statement_bindings', rows, 'entity_type_bindings', ...
                struct('type', 'organism', 'handle', 'organism', 'node', 'COB:0000022'));
            K = ndi.v2.writer.kindDefining(reg);
            testCase.verifyEqual([K.rows_read K.flagged numel(K.kinds)], [2 1 1]);
            K = ndi.v2.writer.kindDefining(struct());
            testCase.verifyEqual([K.rows_read K.flagged numel(K.kinds)], [0 0 0]);
            testCase.verifyEqual(K.flag, 'none');
        end

        function testTheSchemasRegistryNamesTheFiveKinds(testCase)
            schemaPath = getenv('DID_SCHEMA_PATH');
            f = ndi.v2.schemaFile(schemaPath, 'binding_registry_meta.json');
            testCase.assumeTrue(~isempty(schemaPath) && isfile(f), ...
                'DID_SCHEMA_PATH holds no binding_registry_meta.json');
            K = ndi.v2.writer.kindDefining(jsondecode(fileread(f)));
            testCase.verifyGreaterThan(K.rows_read, 0, 'the registry''s rows were read');
            testCase.verifyEqual(sort({K.kinds.handle}), sort({'organism', 'device', 'cell', 'culture', 'material'}), ...
                sprintf('read in the %s spelling', K.flag));
            testCase.verifyEmpty(K.unresolved, 'every type is an entity_type_bindings handle');
        end
    end
end

function reg = oldRegistry()
% the five kind rows and Developmental Stage as did-schema main held them
% before #710 (subject_defining, no kind_of), and one unflagged row
reg = struct();
reg.subject_statement_bindings = { ...
    row('NCIT:C45293', 'Species', 'subject_defining', true), ...
    row('NCIT:C178920', 'Equipment Type', 'subject_defining', true), ...
    row('EFO:0000324', 'cell type', 'subject_defining', true), ...
    row('EMPTY:0000354', 'material type', 'subject_defining', true), ...
    row('EMPTY:0000357', 'culture type', 'subject_defining', true), ...
    row('NCIT:C43531', 'Developmental Stage', 'subject_defining', true), ...
    row('NCIT:C81328', 'Body Weight', 'subject_defining', false)};
reg.entity_type_bindings = types();
end

function reg = newRegistry()
% the same rows as did-schema#710 writes them
reg = struct();
reg.subject_statement_bindings = { ...
    row('NCIT:C45293', 'Species', 'kind_defining', true, 'kind_of', 'organism'), ...
    row('NCIT:C178920', 'Equipment Type', 'kind_defining', true, 'kind_of', 'device'), ...
    row('EFO:0000324', 'cell type', 'kind_defining', true, 'kind_of', 'cell'), ...
    row('EMPTY:0000354', 'material type', 'kind_defining', true, 'kind_of', 'material'), ...
    row('EMPTY:0000357', 'culture type', 'kind_defining', true, 'kind_of', 'culture'), ...
    row('NCIT:C43531', 'Developmental Stage', 'kind_defining', false), ...
    row('NCIT:C81328', 'Body Weight', 'kind_defining', false)};
reg.entity_type_bindings = types();
end

function r = row(node, name, varargin)
r = struct('variable', struct('node', node, 'name', name), 'class', 'assertion', 'value_kind', 'term');
for k = 1:2:numel(varargin)
    r.(varargin{k}) = varargin{k + 1};
end
end

function t = types()
t = { ...
    struct('type', 'organism', 'handle', 'organism', 'node', 'COB:0000022'), ...
    struct('type', 'cell culture', 'handle', 'culture', 'node', 'OBI:0001876'), ...
    struct('type', 'cell', 'handle', 'cell', 'node', 'CL:0000000'), ...
    struct('type', 'device', 'handle', 'device', 'node', 'COB:0001300'), ...
    struct('type', 'material entity', 'handle', 'material', 'node', 'BFO:0000040')};
end
