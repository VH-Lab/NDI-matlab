classdef TestValueCellReadBoth < matlab.unittest.TestCase
%TESTVALUECELLREADBOTH NDI reads a statement's value cell and its data-body flag in either schema.
%
%   The NDI half of the kind cells (did-schema #414), after DID-matlab #593
%   (siblings first). did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley: 2026-12-02 [a quantity cell is named for its
%   kind] (a statement's cell is a field named for its value kind, `voltage`,
%   `term`, not the role field `value`); 2026-12-01 [data_body flag is
%   external]; 2026-12-03 [external is declared on value, not in the kind
%   cell] (the flag `external` is beside the cell, at the top level of a flat
%   document); 2026-11-30 [flat document layout is the target].
%
%   did-schema `main` has neither, so the class setup builds the same
%   documents twice with did2.build: on the loaded schema (nested, cells
%   named `value`, flag `data_body`) and on a COPY of it with `"layout":
%   "flat"` in did_schema_meta.json, each value kind's own `value` renamed
%   for the kind and `value`'s `data_body` renamed `external` (text edits;
%   the mechanism of DID-matlab's flatLayoutSchema 'KindCells'). When the
%   loaded schema is already flat with kind cells (did-schema #469), it is
%   used as the second schema and no copy is made.
%
%   The tests check that ndi.v2.valueCellName, ndi.v2.valueCell,
%   ndi.v2.isExternal and ndi.v2.statementValue read the same value from
%   both, and that the value term query of ndi.v2.searchStatements asks the
%   cell's path on each schema. The denominator (documents and kinds) is
%   printed first.
%
%   Filtered (never passed) without did2.build, DID-matlab's valueCellField
%   (VH-Lab/DID-matlab#593) or a v2 DID_SCHEMA_PATH.

    properties
        Src = ''          % the loaded schema set
        Kc = ''           % the kind-cell schema set (a copy, or Src when it is one)
        Kinds = {}        % the value kinds renamed in the copy
        Nested = struct() % name -> document built on Src
        Flat = struct()   % name -> document built on Kc
    end

    methods (TestClassSetup)
        function fixture(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
            loaded = did2.schema.cache.shared();
            testCase.assumeTrue(ismethod(loaded, 'valueCellField'), ...
                'DID-matlab has no valueCellField (VH-Lab/DID-matlab#593)');
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
            testCase.Src = loaded.schemaPath;
            src = testCase.Src;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
            if loaded.isFlat() && ~strcmp(loaded.valueCellField('voltage'), 'value')
                testCase.Kc = testCase.Src;   % already the kind-cell schema
            else
                tmp = tempname;
                mkdir(tmp);
                testCase.addTeardown(@() rmdir(tmp, 's'));
                did2.schema.cache.copySchemaSet(testCase.Src, tmp);
                setFlat(fullfile(tmp, 'did_schema_meta.json'));
                testCase.Kinds = nameCellsForKinds(tmp);
                testCase.Kc = tmp;
            end
            sid = char(did.ido.unique_id());
            ids = struct('subject', char(did.ido.unique_id()), 'time', char(did.ido.unique_id()));
            did2.schema.cache.setSchemaPath(testCase.Src);
            testCase.Nested = buildAll(sid, ids);
            did2.schema.cache.setSchemaPath(testCase.Kc);
            testCase.Flat = buildAll(sid, ids);
            fprintf(['TestValueCellReadBoth: %d document(s) on each schema (%s); ' ...
                '%d value kind(s) renamed in the copy\n'], numel(fieldnames(testCase.Flat)), ...
                strjoin(fieldnames(testCase.Flat), ', '), numel(testCase.Kinds));
        end
    end

    methods (Test)

        function testTheSchemasNameTheCellAsExpected(testCase)
            testCase.onSchema(testCase.Src);
            testCase.verifyEqual(ndi.v2.valueCellName('voltage'), ...
                char(did2.schema.cache.shared().valueCellField('voltage')));
            testCase.onSchema(testCase.Kc);
            testCase.verifyEqual(ndi.v2.valueCellName('voltage'), 'voltage');
            testCase.verifyEqual(ndi.v2.valueCellName('term'), 'term');
            testCase.verifyEqual(ndi.v2.valueCellName('formulation'), 'formulation');
            testCase.verifyEqual(ndi.v2.valueCellName('not_a_class'), 'value', ...
                'a name the schema does not hold reads as today');
        end

        function testTheKindCellDocumentsHaveNoValueField(testCase)
            testCase.onSchema(testCase.Kc);
            f = testCase.Flat;
            testCase.verifyTrue(isfield(f.voltage, 'voltage') && ~isfield(f.voltage, 'value'));
            testCase.verifyTrue(isfield(f.term, 'term') && ~isfield(f.term, 'value'));
            testCase.verifyTrue(isfield(f.external, 'external') && ~isfield(f.external, 'data_body'));
            testCase.verifyFalse(isfield(f.voltage, 'base'), 'flat: no base block');
        end

        function testValueCellReadsBothSchemas(testCase)
            names = fieldnames(testCase.Flat);
            for k = 1:numel(names)
                n = names{k};
                kind = kindOf(n);
                testCase.onSchema(testCase.Src);
                nv = ndi.v2.valueCell(testCase.Nested.(n), kind);
                testCase.onSchema(testCase.Kc);
                fv = ndi.v2.valueCell(testCase.Flat.(n), kind);
                testCase.verifyEqual(fv, nv, [n ': the same cell on both schemas']);
                if ~strcmp(n, 'external')
                    testCase.verifyNotEmpty(fv, [n ': a cell is read']);
                end
            end
        end

        function testIsExternalReadsBothFlags(testCase)
            testCase.onSchema(testCase.Src);
            testCase.verifyTrue(ndi.v2.isExternal(testCase.Nested.external), 'nested data_body');
            testCase.verifyFalse(ndi.v2.isExternal(testCase.Nested.voltage));
            testCase.onSchema(testCase.Kc);
            testCase.verifyTrue(ndi.v2.isExternal(testCase.Flat.external), 'flat external');
            testCase.verifyFalse(ndi.v2.isExternal(testCase.Flat.voltage));
        end

        function testStatementValueIsTheSameOnBothSchemas(testCase)
            names = fieldnames(testCase.Flat);
            for k = 1:numel(names)
                n = names{k};
                testCase.onSchema(testCase.Src);
                [nk, nv, nt, nu] = ndi.v2.statementValue(testCase.Nested.(n));
                testCase.onSchema(testCase.Kc);
                [fk, fv, ft, fu] = ndi.v2.statementValue(testCase.Flat.(n));
                testCase.verifyEqual({fk, fv, ft, fu}, {nk, nv, nt, nu}, n);
            end
            testCase.onSchema(testCase.Kc);
            [k1, v1, ~, u1] = ndi.v2.statementValue(testCase.Flat.voltage);
            testCase.verifyEqual({k1, v1, u1}, {'number', 0.02, 'volts'});
            [k2, v2] = ndi.v2.statementValue(testCase.Flat.term);
            testCase.verifyEqual(k2, 'term');
            testCase.verifyEqual(char(v2.node), 'NCBITaxon:10090');
            testCase.verifyEqual(ndi.v2.statementValue(testCase.Flat.external), 'none', ...
                'a value in data bodies has no single value');
        end

        function testTheValueTermQueryAsksTheCellsPath(testCase)
            testCase.onSchema(testCase.Src);
            ss = flatTerms(ndi.v2.termQuery({'term', ndi.v2.valueCellName('term')}, 'Mus musculus').searchstructure);
            want = ['term.' char(did2.schema.cache.shared().valueCellField('term')) '.name'];
            if did2.schema.cache.shared().isFlat()
                want = [char(did2.schema.cache.shared().valueCellField('term')) '.name'];
            end
            testCase.verifyTrue(any(strcmp({ss.field}, want)), sprintf('loaded schema: %s', want));
            testCase.onSchema(testCase.Kc);
            ss = flatTerms(ndi.v2.termQuery({'term', ndi.v2.valueCellName('term')}, 'Mus musculus').searchstructure);
            testCase.verifyTrue(any(strcmp({ss.field}, 'term.name')), 'kind-cell schema: term.name');
            testCase.verifyFalse(any(strcmp({ss.field}, 'value.name')), 'no role-field path');
            testCase.verifyTrue(any(strcmp({ss.operation}, 'isa') & strcmp({ss.param1}, 'term')), ...
                'the flat path is asked of the class `term`');
        end
    end

    methods
        function onSchema(testCase, p)
            % switch the shared schema cache to P for this test, then back
            did2.schema.cache.setSchemaPath(p);
            src = testCase.Src;
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
        end
    end
end

function docs = buildAll(sid, ids)
% the same documents on the shared schema: a voltage reading, a term
% assertion, and an intensity observation whose value is in data bodies
common = {'SessionId', sid, 'CreationTimestamp', '2026-12-03T12:00:00.000Z', 'Validate', false};
docs = struct();
docs.voltage = did2.build.statement('observation', ids.subject, 'voltage', ...
    did2.build.valueCell('voltage', 0.02), 'TimeReferenceIds', {ids.time}, ...
    'ValueKind', 'voltage', common{:});
docs.term = did2.build.statement('assertion', ids.subject, did2.build.term('NCIT:C45293', 'Species'), ...
    did2.build.term('NCBITaxon:10090', 'Mus musculus'), 'ValueKind', 'term', common{:});
docs.external = did2.build.statement('observation', ids.subject, 'fluorescence intensity', [], ...
    'DataBody', true, 'TimeReferenceIds', {ids.time}, 'ValueKind', 'intensity', common{:});
end

function k = kindOf(name)
switch name
    case 'external', k = 'intensity';
    otherwise, k = name;
end
end

function out = flatTerms(ss)
% the leaves of a query's search structure (its `or` branches opened)
out = struct('field', {}, 'operation', {}, 'param1', {});
for k = 1:numel(ss)
    if strcmp(ss(k).operation, 'or')
        out = [out, flatTerms(ss(k).param1), flatTerms(ss(k).param2)]; %#ok<AGROW>
    else
        out(end+1) = struct('field', char(ss(k).field), 'operation', char(ss(k).operation), ...
            'param1', toChar(ss(k).param1)); %#ok<AGROW>
    end
end
end

function c = toChar(x)
if ischar(x) || isstring(x)
    c = char(x);
else
    c = '';
end
end

function setFlat(file)
% add "layout": "flat" as the first key of did_schema_meta.json (a text insertion)
txt = fileread(file);
if contains(txt, '"layout"')
    error('TestValueCellReadBoth:anchor', '%s already has a "layout" key', file);
end
[s, e] = regexp(txt, '^\s*\{', 'once');
if isempty(s)
    error('TestValueCellReadBoth:anchor', '%s does not start with {', file);
end
writeText(file, [txt(1:e) newline '    "layout": "flat",' txt(e+1:end)]);
end

function kinds = nameCellsForKinds(root)
% rename each value kind's own `value` to its class name, and `value`'s
% `data_body` to `external` (DID-matlab flatLayoutSchema 'KindCells')
kinds = {};
files = dir(fullfile(root, '**', '*.json'));
for k = 1:numel(files)
    file = fullfile(files(k).folder, files(k).name);
    txt = fileread(file);
    if ~contains(txt, '"document_class"')
        continue;
    end
    s = jsondecode(txt);
    if ~isfield(s, 'document_class') || ~isfield(s.document_class, 'superclasses') ...
            || isempty(s.document_class.superclasses)
        continue;
    end
    sc = s.document_class.superclasses;
    if iscell(sc); sc = [sc{:}]; end
    name = char(s.document_class.class_name);
    if strcmp(name, 'value')
        writeText(file, renameOnce(txt, 'data_body', 'external', file));
        continue;
    end
    if ~any(strcmp({sc.class_name}, 'value'))
        continue;
    end
    if ~contains(txt, sprintf('\n            "name": "value",'))
        continue;   % a kind with no cell of its own
    end
    writeText(file, renameOnce(txt, 'value', name, file));
    kinds{end+1} = name; %#ok<AGROW>
end
if isempty(kinds)
    error('TestValueCellReadBoth:anchor', 'no value kind found under %s', root);
end
end

function txt = renameOnce(txt, from, to, file)
anchor = sprintf('\n            "name": "%s",', from);
at = strfind(txt, anchor);
if numel(at) ~= 1
    error('TestValueCellReadBoth:anchor', '%s: %d top-level `%s` fields', file, numel(at), from);
end
txt = strrep(txt, anchor, sprintf('\n            "name": "%s",', to));
end

function writeText(file, txt)
fid = fopen(file, 'w');
if fid < 0
    error('TestValueCellReadBoth:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
