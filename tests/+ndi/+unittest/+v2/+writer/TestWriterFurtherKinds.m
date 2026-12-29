classdef TestWriterFurtherKinds < matlab.unittest.TestCase
%TESTWRITERFURTHERKINDS The v2 writer's further kinds: undirected relation, method, coordinate system, clock alignment.
%
%   [The writer's further kinds] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27;
%   VH-Lab/NDI-matlab#1506): the v2 writer gains undirected relation,
%   standalone method, coordinate_system and clock_alignment kinds, each
%   keyed as the issue says:
%     undirected_relation  its relation and the unordered pair of ends
%     method               name + term + canonical parameters + parent
%     coordinate_system    referent_id + reference_point
%     clock_alignment      input + output + device alignment
%   Each case writes rows, re-runs them (unchanged), changes a key part (a
%   second document) and a content part (a new version), and names a
%   document of the kind from a row of the same call by its id, whatever
%   order the parts are given in.
%
%   Templates are read from the loaded did-schema class files
%   (ndi.v2.writer.kindSpec, DID_SCHEMA_PATH); rows are planned against
%   ndi.unittest.v2.writer.fakeContext. Filtered when did2.build or a v2
%   schema with these classes is missing.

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
            c = did2.schema.cache.shared();
            for k = {'undirected_relation', 'method', 'coordinate_system', 'clock_alignment'}
                testCase.assumeTrue(c.hasClass(k{1}), sprintf('the loaded schema has no %s', k{1}));
            end
        end
    end

    methods (TestMethodSetup)
        function freshStore(testCase)
            [testCase.Ctx, testCase.Store] = ndi.unittest.v2.writer.fakeContext();
        end
    end

    methods (Test)
        function testAnUndirectedRelationIsKeyedByItsUnorderedPair(testCase)
            testCase.seedMiceAndSession();
            pw = ndi.v2.writer.kindSpec('undirected_relation', 'paired with');
            testCase.verifyEqual(pw.kind, 'undirected_relation');
            testCase.verifyEqual(pw.className, 'undirected_relation');
            cols = {pw.main.path};
            for c = {'relatum_id', 'relatum', 'relatum_session'}
                testCase.verifyTrue(any(strcmp(cols, c{1})), sprintf('the template has %s', c{1}));
            end
            testCase.verifyFalse(any(strcmp(cols, 'relation.node')), 'the template fixes the relation');
            testCase.verifyTrue(any(strcmp({pw.lists.name}, 'relatum_id')), ...
                'the second end goes on the relatum_id list sheet');
            rows = sheet('main', {'@row', 'relatum'}, {'p1', 'mouse_0001'});
            second = sheet('relatum_id', {'@row', '@index', 'relatum'}, {'p1', 1, 'mouse_0002'});
            [r, w] = testCase.plan(part('pairs', pw, [rows second]));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.assertNumElements(w.adds, 1);
            b = w.adds{1};
            testCase.verifyEqual(b.document_class.class_name, 'undirected_relation');
            testCase.verifyEqual(b.relation.node, 'EMPTY:0000380');
            testCase.verifyEqual(sort(edgesOf(b, 'relatum_id')), ...
                sort({testCase.idOfLocal('mouse_0001'), testCase.idOfLocal('mouse_0002')}));
            id = r.per_row(1).id;
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w] = testCase.plan(part('pairs', pw, [rows second]));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'a re-run finds the pair');
            testCase.verifyEmpty(w.adds);
            % the ends in the other order are the same relation: order is meaningless
            rows.cells{1, 2} = 'mouse_0002';
            second.cells{1, 3} = 'mouse_0001';
            r = testCase.plan(part('pairs', pw, [rows second]));
            testCase.verifyEqual(r.outcomes.unchanged, 1, 'the unordered pair is the key');
            testCase.verifyEqual(r.per_row(1).id, id);
            % another relation on the same pair is another document
            same = ndi.v2.writer.kindSpec('undirected_relation', 'sameAs');
            r = testCase.plan(part('same', same, [rows second]));
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyNotEqual(r.per_row(1).id, id);
            % the pair twice in one call, in either order, is one key
            two = sheet('main', {'@row', 'relatum'}, {'p1', 'mouse_0001'; 'p2', 'mouse_0002'});
            twoMore = sheet('relatum_id', {'@row', '@index', 'relatum'}, {'p1', 1, 'mouse_0002'; 'p2', 1, 'mouse_0001'});
            r = testCase.plan(part('pairs', pw, [two twoMore]));
            testCase.verifyEqual(r.outcomes.refused, 2);
            testCase.verifyEqual(unique({r.refusals.code}), {'duplicate'});
            % one end, or the same end twice, is not a pair
            r = testCase.plan(part('pairs', pw, sheet('main', {'relatum'}, {'mouse_0001'})));
            testCase.verifyEqual(r.outcomes.refused, 1);
            testCase.verifyEqual(r.refusals(1).code, 'not a pair');
            self = sheet('relatum_id', {'@row', '@index', 'relatum'}, {'p1', 1, 'mouse_0001'});
            r = testCase.plan(part('pairs', pw, [sheet('main', {'@row', 'relatum'}, {'p1', 'mouse_0001'}) self]));
            testCase.verifyEqual(r.outcomes.refused, 1);
            testCase.verifyEqual(r.refusals(1).code, 'not a pair');
        end

        function testAMethodIsKeyedByNameTermParametersAndParent(testCase)
            testCase.seedMiceAndSession();
            ms = ndi.v2.writer.kindSpec('method');
            testCase.verifyEqual(ms.className, 'method');
            cols = {ms.main.path};
            for c = {'name', 'term.node', 'term.name', 'parent_id', 'software_id'}
                testCase.verifyTrue(any(strcmp(cols, c{1})), sprintf('the template has %s', c{1}));
            end
            testCase.verifyTrue(any(strcmp({ms.lists.name}, 'parameters')), 'parameters go on a list sheet');
            rows = sheet('main', {'@row', 'name', 'term.name'}, ...
                {'m1', 'default', 'Spike sorting'; 'm2', 'default', 'Spike sorting'});
            pars = sheet('parameters', {'@row', '@index', 'variable.name', 'count'}, ...
                {'m1', 1, 'fasting', 3; 'm2', 1, 'fasting', 4});
            [r, w] = testCase.plan(part('methods', ms, [rows pars]));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 2, 'another parameter: another method');
            testCase.verifyNotEqual(r.per_row(1).id, r.per_row(2).id);
            testCase.assertNumElements(w.adds, 2);
            testCase.verifyEqual(w.adds{1}.document_class.class_name, 'method');
            testCase.verifyEqual(w.adds{1}.term.node, 'wikidata:Q2003571');
            ids = {r.per_row.id};
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w] = testCase.plan(part('methods', ms, [rows pars]));
            testCase.verifyEqual(r.outcomes.unchanged, 2, 'a re-run finds both');
            testCase.verifyEqual({r.per_row.id}, ids);
            testCase.verifyEmpty(w.adds);
            % the parameters' order is not part of the key
            one = sheet('main', {'@row', 'name', 'term.name'}, {'m1', 'default', 'Spike sorting'});
            ab = sheet('parameters', {'@row', '@index', 'variable.name', 'count'}, ...
                {'m1', 1, 'fasting', 3; 'm1', 2, 'Body Weight', 1});
            ba = sheet('parameters', {'@row', '@index', 'variable.name', 'count'}, ...
                {'m1', 1, 'Body Weight', 1; 'm1', 2, 'fasting', 3});
            r1 = testCase.plan(part('methods', ms, [one ab]));
            r2 = testCase.plan(part('methods', ms, [one ba]));
            testCase.verifyEqual(r2.per_row(1).id, r1.per_row(1).id, 'one key in either order');
            % the same settings under another name are another method (one
            % method document per position of a repeated step: writer spec
            % section 4, [order is never part of a relation key])
            onePar = sheet('parameters', {'@row', '@index', 'variable.name', 'count'}, {'m1', 1, 'fasting', 3});
            other = sheet('main', {'@row', 'name', 'term.name'}, {'m1', 'second pass', 'Spike sorting'});
            r = testCase.plan(part('methods', ms, [other onePar]));
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyFalse(any(strcmp(r.per_row(1).id, ids)));
            % a variant names its parent: another key
            variant = sheet('main', {'@row', 'name', 'term.name', 'parent_id'}, {'m1', 'default', 'Spike sorting', ids{1}});
            r = testCase.plan(part('methods', ms, [variant onePar]));
            testCase.verifyEqual(r.outcomes.create, 1, 'the parent is part of the key');
            % the same method twice in one call is refused, both rows named
            r = testCase.plan(part('methods', ms, [sheet('main', {'@row', 'name'}, {'a', 'x'; 'b', 'x'})]));
            testCase.verifyEqual(r.outcomes.refused, 2);
            testCase.verifyEqual(unique({r.refusals.code}), {'duplicate'});
        end

        function testAStatementNamesAMethodOfTheSameCall(testCase)
            % a method row is planned before the statements, whatever the
            % part order, so a statement's method_id finds it
            testCase.seedMiceAndSession();
            ms = ndi.v2.writer.kindSpec('method');
            m = sheet('main', {'name', 'term.name'}, {'default', 'Spike sorting'});
            r = testCase.plan(part('methods', ms, m));
            testCase.assertEmpty(r.refusals);
            mid = r.per_row(1).id;
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
                struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
            bw = sheet('main', {'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame', 'method_id'}, ...
                {'mouse_0001', 24.1, 'gram', 'session_2026_12_01', mid});
            [r, w] = testCase.plan([part('statements', obs, bw), part('methods', ms, m)]);
            testCase.verifyEmpty(r.refusals, 'the statement finds the method the call writes');
            testCase.verifyEqual(r.outcomes.create, 2);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan([part('statements', obs, bw), part('methods', ms, m)]);
            testCase.verifyEqual(r.outcomes.unchanged, 2);
        end

        function testACoordinateSystemIsKeyedByReferentAndReferencePoint(testCase)
            testCase.seedMiceAndSession();
            cs = ndi.v2.writer.kindSpec('coordinate_system');
            testCase.verifyEqual(cs.className, 'coordinate_system');
            cols = {cs.main.path};
            for c = {'referent_id', 'reference_point.node', 'reference_point.name'}
                testCase.verifyTrue(any(strcmp(cols, c{1})), sprintf('the template has %s', c{1}));
            end
            % its referent may be any document (an image, a probe, a
            % subject: coordinate_system.json `referent_id` refers to
            % `document`), so it is named by id, and it is required
            testCase.verifyTrue(cs.main(strcmp(cols, 'referent_id')).required, 'referent_id is required');
            mouse1 = testCase.idOfLocal('mouse_0001');
            mouse2 = testCase.idOfLocal('mouse_0002');
            r = testCase.plan(part('frames', cs, sheet('main', {'reference_point.name'}, {'Cannot Be Determined'})));
            testCase.verifyEqual(r.outcomes.refused, 1, 'a coordinate system without its referent is refused');
            testCase.verifyTrue(any(strcmp({cs.lists.name}, 'axes')), 'axes go on a list sheet');
            rows = sheet('main', {'@row', 'referent_id', 'reference_point.name'}, ...
                {'c1', mouse1, 'Cannot Be Determined'});
            ax = sheet('axes', {'@row', '@index', 'axis.name', 'positive_direction.name'}, ...
                {'c1', 1, 'x-axis', 'image right'; 'c1', 2, 'y-axis', 'image down'});
            [r, w] = testCase.plan(part('frames', cs, [rows ax]));
            testCase.verifyEmpty(r.refusals);
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.assertNumElements(w.adds, 1);
            b = w.adds{1};
            testCase.verifyEqual(b.document_class.class_name, 'coordinate_system');
            testCase.verifyEqual(edgeOf(b, 'referent_id'), testCase.idOfLocal('mouse_0001'));
            testCase.verifyEqual(b.reference_point.node, 'NCIT:C179711');
            testCase.verifyNumElements(b.axes, 2);
            id = r.per_row(1).id;
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            r = testCase.plan(part('frames', cs, [rows ax]));
            testCase.verifyEqual(r.outcomes.unchanged, 1);
            % its axes are content: a changed direction is a new version
            ax.cells{2, 4} = 'image right';
            r = testCase.plan(part('frames', cs, [rows ax]), 'Reason', 'y runs the other way');
            testCase.verifyEqual(r.outcomes.new_version, 1);
            testCase.verifyEqual(r.per_row(1).id, id);
            % another reference point on the same referent is another system
            ax.cells{2, 4} = 'image down';
            rows.cells{1, 3} = 'image upper-left corner';
            r = testCase.plan(part('frames', cs, [rows ax]));
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyNotEqual(r.per_row(1).id, id);
            % another referent is another system
            rows.cells(1, 2:3) = {mouse2, 'Cannot Be Determined'};
            r = testCase.plan(part('frames', cs, [rows ax]));
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyNotEqual(r.per_row(1).id, id);
        end

        function testAStatementNamesACoordinateSystemOfTheSameCall(testCase)
            testCase.seedMiceAndSession();
            cs = ndi.v2.writer.kindSpec('coordinate_system');
            frames = [sheet('main', {'@row', 'referent_id', 'reference_point.name'}, ...
                {'c1', testCase.idOfLocal('mouse_0001'), 'Cannot Be Determined'}), ...
                sheet('axes', {'@row', '@index', 'axis.name', 'positive_direction.name'}, {'c1', 1, 'x-axis', 'image right'})];
            r = testCase.plan(part('frames', cs, frames));
            testCase.assertEmpty(r.refusals);
            cid = r.per_row(1).id;
            obs = ndi.v2.writer.kindSpec('statement', 'observation', 'mass', 'Variable', ...
                struct('node', 'NCIT:C81328', 'name', 'Body Weight'));
            bw = sheet('main', {'entity', 'mass.source_numeric', 'mass.source_unit.name', 'frame', 'coordinate_system_id'}, ...
                {'mouse_0001', 24.1, 'gram', 'session_2026_12_01', cid});
            [r, w] = testCase.plan([part('statements', obs, bw), part('frames', cs, frames)]);
            testCase.verifyEmpty(r.refusals, 'the statement finds the coordinate system the call writes');
            testCase.verifyEqual(r.outcomes.create, 2);
            testCase.assertNumElements(w.adds, 2);
            testCase.verifyEqual(edgeOf(w.adds{1}, 'coordinate_system_id'), cid, ...
                'the statement (its part first) names the system');
            testCase.verifyEqual(w.adds{2}.document_class.class_name, 'coordinate_system');
        end

        function testAClockAlignmentIsKeyedByItsTimesAndDeviceAlignment(testCase)
            % two rigs' devices, the "temporally aligned with" relation
            % between them, two times, and the alignment that maps one time
            % onto the other, in one call; the alignment is planned last,
            % so it finds the times and the relation of the same call
            testCase.seedMiceAndSession();
            ca = ndi.v2.writer.kindSpec('clock_alignment');
            testCase.verifyEqual(ca.className, 'clock_alignment');
            testCase.verifyEqual(ca.valueCell, 'polynomial');
            cols = {ca.main.path};
            for c = {'input_id', 'output_id', 'device_alignment_id', 'polynomial.degree'}
                testCase.verifyTrue(any(strcmp(cols, c{1})), sprintf('the template has %s', c{1}));
            end
            testCase.verifyFalse(any(strcmp(cols, 'relation.node')), 'its one relation is fixed');
            testCase.verifyTrue(any(strcmp({ca.lists.name}, 'polynomial.coefficients')));
            dev = ndi.v2.writer.kindSpec('entity', 'device');
            devices = sheet('main', {'local_identifier', 'session'}, ...
                {'rig_intan', 'session_2026_12_01'; 'rig_spike2', 'session_2026_12_01'});
            tr = ndi.v2.writer.kindSpec('time_reference');
            times = sheet('main', {'frame', 'origin_relation.name', 'value.start.seconds'}, ...
                {'session_2026_12_01', 'happens during', 0; 'session_2026_12_01', 'happens during', 5});
            al = ndi.v2.writer.kindSpec('relation', 'temporally aligned with');
            rel = sheet('main', {'child', 'child_session', 'parent', 'parent_session'}, ...
                {'rig_intan', 'session_2026_12_01', 'rig_spike2', 'session_2026_12_01'});
            base = [part('devices', dev, devices), part('times', tr, times), part('aligned', al, rel)];
            r = testCase.plan(base);
            testCase.assertEmpty(r.refusals);
            tIn = r.per_row(3).id;
            tOut = r.per_row(4).id;
            dAl = r.per_row(5).id;
            rows = sheet('main', {'@row', 'input_id', 'output_id', 'device_alignment_id', 'polynomial.degree'}, ...
                {'a1', tIn, tOut, dAl, 1});
            coef = sheet('polynomial.coefficients', {'@row', '@index', 'variable.name', 'numeric', 'power'}, ...
                {'a1', 1, 'intercept', 0.5, 0; 'a1', 2, 'slope', 1.0001, 1});
            [r, w] = testCase.plan([part('alignments', ca, [rows coef]), base]);
            testCase.verifyEmpty(r.refusals, 'the alignment finds the times and the relation the call writes');
            testCase.verifyEqual(r.outcomes.create, 6);
            b = w.adds{1};
            testCase.verifyEqual(b.document_class.class_name, 'clock_alignment', ...
                'its part is first, and writes come in row order');
            testCase.verifyEqual(b.relation.node, 'EMPTY:0000440', 'the one relation its binding allows');
            testCase.verifyEqual(edgeOf(b, 'input_id'), tIn);
            testCase.verifyEqual(edgeOf(b, 'output_id'), tOut);
            testCase.verifyEqual(edgeOf(b, 'device_alignment_id'), dAl);
            testCase.verifyNumElements(b.polynomial.coefficients, 2);
            id = r.per_row(1).id;
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
            [r, w] = testCase.plan([part('alignments', ca, [rows coef]), base]);
            testCase.verifyEqual(r.outcomes.unchanged, 6);
            testCase.verifyEmpty(w.adds);
            % its polynomial is content: a refit is a new version
            coef.cells{2, 4} = 1.0002;
            r = testCase.plan(part('alignments', ca, [rows coef]), 'Reason', 'refit');
            testCase.verifyEqual(r.outcomes.new_version, 1);
            testCase.verifyEqual(r.per_row(1).id, id);
            % the other direction is another alignment
            rows.cells(1, 2:3) = {tOut, tIn};
            r = testCase.plan(part('alignments', ca, [rows coef]));
            testCase.verifyEqual(r.outcomes.create, 1);
            testCase.verifyNotEqual(r.per_row(1).id, id);
        end
    end

    methods
        function [r, w] = plan(testCase, parts, varargin)
            o = struct(varargin{:});
            [r, w] = ndi.v2.writer.plan(parts, testCase.Ctx, o);
        end

        function seedMiceAndSession(testCase)
            ses = ndi.v2.writer.kindSpec('entity', 'Session');
            org = ndi.v2.writer.kindSpec('entity', 'organism');
            [r, w] = testCase.plan([part('sessions', ses, sheet('main', {'local_identifier'}, {'session_2026_12_01'})), ...
                part('mice', org, sheet('main', {'local_identifier'}, {'mouse_0001'; 'mouse_0002'}))]);
            testCase.assertEmpty(r.refusals);
            ndi.unittest.v2.writer.fakeApply(testCase.Store, w);
        end

        function id = idOfLocal(testCase, local)
            id = '';
            ks = keys(testCase.Store);
            for k = 1:numel(ks)
                b = testCase.Store(ks{k});
                if isfield(b, 'local_identifier') && strcmp(b.local_identifier, local)
                    id = ks{k};
                end
            end
        end
    end
end

function s = sheet(name, cols, cells)
s = struct('name', name, 'columns', {cols}, 'cells', {cells});
end

function p = part(label, spec, sheets)
p = struct('label', label, 'spec', spec, 'sheets', sheets);
end

function id = edgeOf(b, name)
id = '';
for k = 1:numel(b.depends_on)
    if strcmp(b.depends_on(k).name, name)
        id = b.depends_on(k).document_id;
    end
end
end

function ids = edgesOf(b, name)
ids = {};
d = b.depends_on;
if iscell(d)
    d = [d{:}];
end
for k = 1:numel(d)
    if strcmp(char(d(k).name), name)
        ids{end+1} = char(d(k).document_id); %#ok<AGROW>
    end
end
end
