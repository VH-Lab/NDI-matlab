classdef TestMethodPipeline < matlab.unittest.TestCase
%TESTMETHODPIPELINE ndi.v2.methodOf and ndi.v2.methodQuery follow a `method_id`
%   that names a PIPELINE.
%
%   [multi-step methods are pipelines] (Decided by Jess Haley, 2026-12-01,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md): "an
%   interaction's `method_id` may name the pipeline", an `entity` of type
%   Group whose member methods are `member of` it, ordered from 0
%   (VH-Lab/DID-matlab#568 writes one for spike-extraction settings with a
%   filter, and spikewaves / spike_clusters name it by `method_id`).
%
%   The documents are BUILT HERE and answered by a fake session
%   (ndi.unittest.vintage.FakeSearchSession).
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    methods (Test)

        function testMethodOfReadsThePipelineSteps(testCase)
            S = session([pipelineDocs(chebyStep()), {calculation('c1', 'v1_extraction')}]);
            m = ndi.v2.methodOf(S, calculation('c1', 'v1_extraction'), 'interaction');
            testCase.verifyEqual(m.id, 'v1_extraction');
            testCase.verifyEqual(m.name, 'default');
            testCase.verifyEmpty(m.term, 'a pipeline has no one term');
            testCase.assertNumElements(m.steps, 2);
            testCase.verifyEqual(m.steps{1}.id, 'm_filter');
            testCase.verifyEqual(ndi.v2.termName(m.steps{1}.term), 'Chebyshev type I filter');
            testCase.verifyNumElements(m.steps{1}.parameters, 4);
            testCase.verifyEqual(m.steps{2}.id, 'm_settings');
            testCase.verifyEqual(m.steps{2}.name, 'default');
            testCase.verifyEmpty(m.steps{2}.term, 'the settings method has no term');
        end

        function testAMethodDocumentStillReadsAsBefore(testCase)
            S = session({settingsMethod('m_one'), calculation('c2', 'm_one')});
            m = ndi.v2.methodOf(S, calculation('c2', 'm_one'), 'interaction');
            testCase.verifyEqual(m.id, 'm_one');
            testCase.verifyEqual(m.name, 'default');
            testCase.verifyEmpty(m.steps);
            testCase.verifyNumElements(m.parameters, 8);
        end

        function testAGroupWithNoStepsIsNoMethod(testCase)
            S = session({group('g_plain', 'just a group'), calculation('c3', 'g_plain')});
            m = ndi.v2.methodOf(S, calculation('c3', 'g_plain'), 'interaction');
            testCase.verifyEqual(m.id, '');
            testCase.verifyEmpty(m.steps);
        end

        function testAMethodFilterMatchesThePipelineByAStep(testCase)
            S = session([pipelineDocs(chebyStep()), {calculation('c1', 'v1_extraction')}]);
            [~, isMatch, info] = ndi.v2.methodQuery(@(q) S.database_search(q), ...
                'Chebyshev type I filter');
            testCase.verifyEqual(info.pipelines, 1);
            testCase.verifyTrue(isMatch(calculation('c1', 'v1_extraction')));
            testCase.verifyFalse(isMatch(calculation('c9', 'elsewhere')));
        end

    end
end

% ===================== the documents ========================================

function c = pipelineDocs(filterStep)
c = {group('v1_extraction', 'default'), filterStep, settingsMethod('m_settings'), ...
    memberOf('r0', 'm_filter', 'v1_extraction', 0), ...
    memberOf('r1', 'm_settings', 'v1_extraction', 1)};
end

function p = calculation(id, methodId)
% a calculation naming its method by `method_id` (no inline method)
p = base(id, 'calculation', {'statement', 'interaction'}, ...
    struct('name', 'method_id', 'value', methodId));
p.statement = struct('variable', struct('node', '', 'name', 'spike waveforms'));
p = ndi.unittest.fixtures.flatBody(p);   % the loaded schema's layout (did-schema #414)
end

function p = base(id, className, superNames, deps)
p = struct();
sup = struct('class_name', [{'base'}, superNames], 'class_version', '1.0.0');
p.document_class = struct('class_name', className, 'class_version', '1.0.0', ...
    'superclasses', sup, 'schema_version', 'did_v2');
p.depends_on = [struct('name', 'session_id', 'value', 'sess_1'), deps];
p.base = struct('id', id, 'creation_timestamp', '2026-01-01T00:00:00.000Z');
end

function p = group(id, name)
p = base(id, 'entity', {}, struct('name', {}, 'value', {}));
p.entity = struct('type', struct('node', 'NCIT:C43359', 'name', 'Group'), ...
    'local_identifier', '', 'name', name);
p = ndi.unittest.fixtures.flatBody(p);   % the loaded schema's layout (did-schema #414)
end

function p = memberOf(id, childId, parentId, order)
p = base(id, 'directed_relation', {'relation'}, ...
    [struct('name', 'child_id', 'value', childId), struct('name', 'parent_id', 'value', parentId)]);
p.directed_relation = struct('relation', struct('node', 'RO:0002350', 'name', 'member of'), ...
    'order', order);
p = ndi.unittest.fixtures.flatBody(p);   % the loaded schema's layout (did-schema #414)
end

function p = methodDoc(id, name, term, params)
p = base(id, 'method', {}, struct('name', {}, 'value', {}));
p.method = struct('name', name, 'term', term, 'parameters', {params});
p = ndi.unittest.fixtures.flatBody(p);   % the loaded schema's layout (did-schema #414)
end

function p = settingsMethod(id)
% the detection settings in the decided terms, no filter entries
p = methodDoc(id, 'default', struct('node', '', 'name', ''), ...
    {entry('detection refractory period', 0.001), ...
    entry(struct('node', 'EMPTY:0000281', 'name', 'analysis window start'), -0.00045), ...
    entry(struct('node', 'EMPTY:0000282', 'name', 'analysis window end'), 0.001), ...
    entry('peak search window duration', 0.0005), ...
    entry('processing segment duration', 30), ...
    entry('threshold crossing direction', -1), ...
    entry('Overlap', 0.5), ...
    entry('standard-deviation threshold', -4)});
end

function p = chebyStep()
% jSpikeFilterStep's filter method for cheby1high, 300 Hz, order 4, 0.8 dB
band = struct('variable', struct('node', 'EMPTY:0000389', 'name', 'filter band'), ...
    'term', struct('node', 'wikidata:Q262754', 'name', 'high-pass filter'));
order = struct('variable', struct('node', 'EMPTY:0000394', 'name', 'filter order'), 'count', 4);
p = methodDoc('m_filter', '', struct('node', 'EMPTY:0000387', 'name', 'Chebyshev type I filter'), ...
    {band, ...
    entry(struct('node', 'EMPTY:0000390', 'name', 'passband low edge'), 300), ...
    order, ...
    entry(struct('node', 'EMPTY:0000395', 'name', 'passband ripple'), 0.8)});
end

function e = entry(variable, value)
% one method.parameters entry, in the flat numeric shape (ndi.v2.entryValue)
if ischar(variable)
    variable = struct('node', '', 'name', variable);
end
e = struct('variable', variable, 'numeric', value, ...
    'source_numeric', sprintf('%.15g', value));
end

% ---- the fake session (as TestElementClassAsText)

function S = session(docs)
held = cellfun(@(p) ndi.document(p), docs, 'UniformOutput', false);
S = ndi.unittest.vintage.FakeSearchSession(@(q) answer(q, held));
end

function d = answer(q, held)
ss = q.searchstructure;
pick = cellfun(@(x) matches(x.document_properties, ss), held);
d = held(pick);
end

function tf = matches(p, ss)
% ss is a search-structure array (ANDed). isa, depends_on and or are
% evaluated here; every other operation by did.datastructures.fieldsearch
tf = true;
for k = 1:numel(ss)
    e = ss(k);
    op = char(e.operation);
    neg = startsWith(op, '~');
    b = op(1 + neg:end);
    switch b
        case 'or'
            r = matches(p, e.param1) || matches(p, e.param2);
        case 'isa'
            r = isaDoc(p, char(e.param1));
        case 'depends_on'
            r = dependsOn(p, char(e.param1), e.param2);
        otherwise
            if strcmp(char(e.field), 'base.id') && ~isfield(p, 'base') && isfield(p, 'id')
                e.field = 'id';   % a flat document's id, as did2's query layer reads `base.id`
            end
            r = logical(did.datastructures.fieldsearch(p, e));
            neg = false;   % fieldsearch applies '~' itself
    end
    if neg
        r = ~r;
    end
    if ~r
        tf = false;
        return;
    end
end
end

function tf = isaDoc(p, cls)
tf = false;
if ~isfield(p, 'document_class'); return; end
dc = p.document_class;
if strcmp(char(dc.class_name), cls)
    tf = true;
    return;
end
if isfield(dc, 'superclasses')
    for k = 1:numel(dc.superclasses)
        if strcmp(char(dc.superclasses(k).class_name), cls)
            tf = true;
            return;
        end
    end
end
end

function tf = dependsOn(p, name, value)
tf = false;
if ~isfield(p, 'depends_on'); return; end
want = cellstr(value);
for k = 1:numel(p.depends_on)
    dep = p.depends_on(k);
    if ~isempty(name) && ~strcmp(name, '*') && ~strcmp(char(dep.name), name)
        continue;
    end
    v = '';
    if isfield(dep, 'value'); v = char(dep.value); end
    if isfield(dep, 'document_id'); v = char(dep.document_id); end
    if any(strcmp(v, want))
        tf = true;
        return;
    end
end
end
