classdef TestWriterOffsetStatistics < matlab.unittest.TestCase
%TESTWRITEROFFSETSTATISTICS A statistic in a unit with an offset is refused by the v2 writer.
%
%   VH-Lab/DID-matlab#779 (05063681) made did2.convert.toCanonical apply
%   canonical = factor * value + offset ([common units are registered],
%   Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md: kelvin is factor 1, offset
%   -273.15, to degree Celsius), and its 'Statistics' refuse an entry whose
%   unit converts with an offset (did2:convert:toCanonical:offsetStatistic):
%   a spread (a standard deviation, a standard error) takes the factor alone,
%   a level (a confidence limit) the offset too, and the entry does not say
%   which. ndi.v2.writer.plan converts each statistics entry through
%   ctx.toCanonical itself, which applies the offset, so it mirrors that
%   refusal: an entry given as source_numeric in kelvin is refused (code
%   'offset statistic', naming the entry's sheet and source_unit), unless
%   it gives its numeric in the canonical unit too, which is kept as given.
%   The value itself (here a mean, the cell's `aggregate`) converts with the
%   offset, as any value does.
%
%   TestClassSetup copies the loaded schema set and, in the COPY only, adds a
%   kelvin row (om:kelvin; canonical unit degree Celsius, factor 1, offset
%   -273.15) to the term registry unless the registry already holds it (as
%   DID-matlab's testToCanonicalOffset does). Plans against
%   ndi.unittest.v2.writer.fakeContext, its term check widened by the unit
%   and statistic terms the rows name. Filtered when did2.build, a v2 schema
%   whose temperature value template has `statistics`, DID-matlab's
%   toCanonical with offsets, or a degree Celsius registry row is missing.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment).

    properties
        Store
        Ctx
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.convert.toCanonical')), ...
                'did2.convert.toCanonical (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            spec = ndi.v2.writer.kindSpec('value', 'temperature');
            testCase.assumeTrue(any(strcmp({spec.lists.name}, 'temperature.statistics')), ...
                'the loaded temperature class declares no `statistics`');
        end

        function useSchemaWithKelvin(testCase)
            src = did2.schema.cache.shared().schemaPath;
            ix = did2.schema.termIndex();
            testCase.assumeTrue(isstruct(ix) && ix.present, 'the schema in use has no term registry');
            testCase.assumeTrue(isKey(ix.byNode, did2.schema.curieKey('om:degreeCelsius')), ...
                'the term registry in use has no degree Celsius row');
            tmp = tempname;
            mkdir(tmp);
            testCase.addTeardown(@() rmdir(tmp, 's'));
            did2.schema.cache.copySchemaSet(src, tmp);
            addKelvin(fullfile(tmp, 'term_registry_meta.json'), ix);
            did2.schema.cache.setSchemaPath(tmp);
            testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
            [~, ~, c] = did2.convert.toCanonical(310.15, struct('node', 'om:kelvin', 'name', 'kelvin'), ...
                'temperature', 'OnRefusal', 'empty');
            testCase.assumeTrue(isfield(c, 'offset') && ~isempty(c.offset) && c.offset ~= 0, ...
                'did2.convert.toCanonical applies no offset (DID-matlab#779 not on the path)');
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
            base = testCase.Ctx.terms;
            testCase.Ctx.terms = @(t) withTerms(base, t);
        end
    end

    methods (Test)
        function testAMeanInKelvinConvertsWithItsOffset(testCase)
            [r, w] = testCase.plan(part(meanInKelvin()));
            testCase.assertEmpty(r.refusals);
            testCase.assertNumElements(w.adds, 1);
            t = w.adds{1}.temperature;
            testCase.verifyEqual(t.celsius, 37, 'AbsTol', 1e-9, '310.15 K is 37 degrees Celsius');
            testCase.verifyEqual(t.source_numeric, 310.15);
            testCase.verifyEqual(t.source_unit.node, 'om:kelvin');
        end

        function testASpreadInKelvinIsRefused(testCase)
            % a standard deviation of 2 K is 2 degrees Celsius, never -271.15
            [r, w] = testCase.plan(part([meanInKelvin(), ...
                statistics({'v1', 1, 'STATO:0000237', 2, 'kelvin'})]));
            testCase.assertNotEmpty(r.refusals, 'a spread in kelvin is not converted with the offset');
            testCase.verifyEqual(r.refusals(1).code, 'offset statistic');
            testCase.verifyEqual(r.refusals(1).sheet, 'temperature.statistics');
            testCase.verifyEqual(r.refusals(1).column, 'source_unit');
            testCase.verifySubstring(r.refusals(1).sentence, 'offset');
            testCase.verifyEmpty(w.adds, 'a call with a refusal writes nothing');
        end

        function testALimitInKelvinIsRefusedToo(testCase)
            % a level would take the offset, but the entry does not say it is
            % one: did2.convert.toCanonical refuses every statistic in an
            % offset unit, and the writer does as it does
            [r, w] = testCase.plan(part([meanInKelvin(), ...
                statistics({'v1', 1, 'STATO:0000315', 308.15, 'kelvin'})]));
            testCase.assertNotEmpty(r.refusals);
            testCase.verifyEqual(r.refusals(1).code, 'offset statistic');
            testCase.verifyEmpty(w.adds);
        end

        function testAnEntryGivenInTheCanonicalUnitIsKept(testCase)
            % the remedy the refusal names: the numeric in degrees Celsius
            sd = sheet('temperature.statistics', {'@row', '@index', 'variable.node', 'numeric', 'unit.name'}, ...
                {'v1', 1, 'STATO:0000237', 2, 'degree Celsius'});
            [r, w] = testCase.plan(part([meanInKelvin(), sd]));
            testCase.assertEmpty(r.refusals);
            s = w.adds{1}.temperature.statistics;
            testCase.assertNumElements(s, 1);
            testCase.verifyEqual(s(1).numeric, 2);
            testCase.verifyEqual(s(1).unit.node, 'om:degreeCelsius');
            testCase.verifyEqual(w.adds{1}.temperature.celsius, 37, 'AbsTol', 1e-9);
        end

        function testASourceInKelvinWithItsCanonicalNumericIsKept(testCase)
            % both given: nothing to check the numeric against, so the
            % numeric and unit given are kept, as for a unit with no
            % conversion
            sd = sheet('temperature.statistics', {'@row', '@index', 'variable.node', ...
                'source_numeric', 'source_unit.name', 'numeric', 'unit.name'}, ...
                {'v1', 1, 'STATO:0000237', 2, 'kelvin', 2, 'degree Celsius'});
            [r, w] = testCase.plan(part([meanInKelvin(), sd]));
            testCase.assertEmpty(r.refusals);
            s = w.adds{1}.temperature.statistics;
            testCase.verifyEqual(s(1).numeric, 2, 'not 2 - 273.15');
            testCase.verifyEqual(s(1).source_numeric, 2);
        end

        function testACountBesideAKelvinValueIsKept(testCase)
            % CONTROL: a count is never converted
            n = sheet('temperature.statistics', {'@row', '@index', 'variable.node', 'count'}, ...
                {'v1', 1, 'STATO:0000088', 8});
            [r, w] = testCase.plan(part([meanInKelvin(), n]));
            testCase.assertEmpty(r.refusals);
            testCase.verifyEqual(w.adds{1}.temperature.statistics(1).count, 8);
        end

        function testASpreadInAFactorOnlyUnitStillConverts(testCase)
            % CONTROL: degree Celsius has no offset; the entry converts
            [r, w] = testCase.plan(part([meanInKelvin(), ...
                statistics({'v1', 1, 'STATO:0000237', 2, 'degree Celsius'})]));
            testCase.assertEmpty(r.refusals);
            s = w.adds{1}.temperature.statistics;
            testCase.verifyEqual(s(1).numeric, 2, 'AbsTol', 1e-12);
            testCase.verifyEqual(s(1).unit.node, 'om:degreeCelsius');
            testCase.verifyEqual(s(1).source_unit.node, 'om:degreeCelsius');
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end
    end
end

function s = meanInKelvin()
% a standalone mean temperature, 310.15 K
s = sheet('main', {'@row', 'temperature.source_numeric', 'temperature.source_unit.name', ...
    'temperature.aggregate.name'}, {'v1', 310.15, 'kelvin', 'Arithmetic Mean'});
end

function s = statistics(row)
% one statistics entry given as its source number and unit
s = sheet('temperature.statistics', {'@row', '@index', 'variable.node', 'source_numeric', ...
    'source_unit.name'}, row);
end

function p = part(sheets)
p = struct('label', 'temperatures', 'spec', ndi.v2.writer.kindSpec('value', 'temperature'), ...
    'sheets', sheets);
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function [ok, t, why] = withTerms(base, t)
% the fake registry, and the unit and statistic terms the rows name
% (did-schema main schemas/registry/did_v2_term_registry.json; kelvin as the
% schema copy registers it)
[ok, filled, why] = base(t);
if ok
    t = filled;
    return;
end
reg = {'om:kelvin', 'kelvin'; 'om:degreeCelsius', 'degree Celsius'; ...
    'STATO:0000237', 'standard deviation'; 'STATO:0000088', 'study group population size'; ...
    'STATO:0000315', 'lower confidence limit'; 'NCIT:C53319', 'Arithmetic Mean'};
node = strtrim(char(t.node));
name = strtrim(char(t.name));
if ~isempty(node)
    at = find(strcmp(reg(:, 1), node), 1);
else
    at = find(strcmp(reg(:, 2), name), 1);
end
if isempty(at) || (~isempty(node) && ~isempty(name) && ~strcmp(name, reg{at, 2}))
    return;
end
t = struct('node', reg{at, 1}, 'name', reg{at, 2});
ok = true;
why = '';
end

function addKelvin(file, ix)
% the kelvin row, in the registry copy FILE, unless the loaded registry IX
% already holds it (did-schema then registers it; its own row is used)
if isKey(ix.byNode, did2.schema.curieKey('om:kelvin'))
    return;
end
reg = jsondecode(fileread(file));
terms = reg.terms;
if isstruct(terms)
    terms = num2cell(reshape(terms, 1, []));
end
terms = reshape(terms, 1, []);
terms{end+1} = struct('name', 'kelvin', 'node', 'om:kelvin', ...
    'definition', 'added for TestWriterOffsetStatistics', 'status', 'decided', ...
    'obsolete', false, 'number_unit', false, ...
    'canonical_unit', struct('node', 'om:degreeCelsius', 'name', 'degree Celsius'), ...
    'factor', 1, 'offset', -273.15, 'equivalent', {{}}, 'synonyms', {{}});
reg.terms = terms;
fid = fopen(file, 'w');
if fid < 0
    error('TestWriterOffsetStatistics:write', 'cannot write %s', file);
end
fwrite(fid, unicode2native(jsonencode(reg), 'UTF-8'));
fclose(fid);
end
