classdef TestSpikeExtractionPipeline < matlab.unittest.TestCase
%TESTSPIKEEXTRACTIONPIPELINE ndi.app.spikeextractor finds and reads extraction
%   settings migrated as a PIPELINE (VH-Lab/DID-matlab#568).
%
%   [multi-step methods are pipelines], [spike extractor filter is a
%   method] (Decided by Jess Haley, 2026-12-01) and [the pipeline carries
%   the v1 id] (Decided by Jess Haley, 2026-12-02), did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; DID-matlab
%   +migrators_j/private/jMethodSteps.m, jMethodPipeline.m and
%   jSpikeFilterStep.m: settings that name a filter become an `entity` of
%   type Group that keeps the v1 id, a filter `method` (EMPTY:0000387
%   Chebyshev type I; high-pass; passband low edge, order, ripple) and the
%   detection settings `method` (no term, the v1 name in method.name, a
%   minted id), each `member of` the group with `order` 0 and 1. Since
%   [the pipeline records what v1 NDI ran] (Decided by Jess Haley,
%   2026-12-02) the filter step is there whenever filter_type names a
%   filter, even with do_filter 0 (v1 NDI's makefilterstruct reads
%   filter_type and ignores do_filter), and do_filter is kept as written.
%   Settings with no filter step stay one `method`: v1 NDI filtered nothing.
%   Where #568 writes do_filter is not yet built; it is read here from a
%   'do filter' entry on the settings method or on the filter step.
%
%   The documents are BUILT HERE and answered by a fake session
%   (ndi.unittest.vintage.FakeSearchSession), so the test does not depend
%   on which DID-matlab or term registry is on the path.
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    methods (Test)

        function testThePipelineIsFoundAsItsGroup(testCase)
            se = ndi.app.spikeextractor(session(pipelineDocs(chebyStep())));
            d = se.find_appdoc('extraction_parameters', 'default');
            testCase.assertNumElements(d, 1, 'one preset, found once');
            % the v1 id, which spikewaves / spike_clusters name by method_id
            testCase.verifyEqual(d{1}.id(), 'v1_extraction');
            verifySettings(testCase, se, se.extraction_parameters(d{1}), settings());
            testCase.verifyNotEmpty(se.makefilterstruct(d{1}, 30000));
        end

        function testTheSettingsMethodReadsThePipeline(testCase)
            docs = pipelineDocs(chebyStep());
            se = ndi.app.spikeextractor(session(docs));
            p = se.extraction_parameters(ndi.document(docs{3}));   % the settings method
            verifySettings(testCase, se, p, settings());
        end

        function testNoFilterIsOneMethod(testCase)
            % no filter step: v1 NDI filtered nothing (filter_type 'none')
            want = settings();
            want.do_filter = 0;
            want.filter_type = 'none';
            se = ndi.app.spikeextractor(session({settingsMethod('v1_extraction')}));
            d = se.find_appdoc('extraction_parameters', 'default');
            testCase.assertNumElements(d, 1);
            testCase.verifyEqual(d{1}.id(), 'v1_extraction');
            verifySettings(testCase, se, se.extraction_parameters(d{1}), want);
            testCase.verifyEmpty(se.makefilterstruct(d{1}, 30000), ...
                'no filter step: no filter, as v1 NDI ran none');
        end

        function testDoFilterZeroWithAFilterStepStillFilters(testCase)
            % [the pipeline records what v1 NDI ran]: do_filter 0 with
            % filter_type cheby1high; v1 NDI filtered. do_filter is read as
            % written, on the settings method or on the filter step
            want = settings();
            want.do_filter = 0;
            ref = chebyStep();
            withDo = settingsMethod('m_settings');
            withDo.method.parameters{end+1} = entry('do filter', 0);
            onSettings = pipelineDocs(ref);
            onSettings{3} = withDo;
            onStep = pipelineDocs(ref);
            onStep{2}.method.parameters{end+1} = entry('do filter', 0);
            for c = {onSettings, onStep}
                se = ndi.app.spikeextractor(session(c{1}));
                d = se.find_appdoc('extraction_parameters', 'default');
                testCase.assertNumElements(d, 1);
                p = se.extraction_parameters(d{1});
                verifySettings(testCase, se, p, want);
                % the same filter v1 NDI built: cheby1(4, 0.8, 300/(0.5*fs), 'high')
                fs = 30000;
                fsr = se.makefilterstruct(d{1}, fs);
                [b, a] = cheby1(4, 0.8, 300/(0.5*fs), 'high');
                testCase.verifyEqual(fsr.b, b, 'AbsTol', 1e-12);
                testCase.verifyEqual(fsr.a, a, 'AbsTol', 1e-12);
            end
        end

        function testAnUnknownFilterStepIsNotGuessed(testCase)
            step = chebyStep();
            step.method.term = struct('node', 'EMPTY:9999999', 'name', 'some other filter');
            se = ndi.app.spikeextractor(session(pipelineDocs(step)));
            testCase.verifyEmpty(se.find_appdoc('extraction_parameters', 'default'));
        end

    end
end

% ===================== helpers =============================================

function verifySettings(testCase, se, p, want)
for f = fieldnames(want)'
    testCase.assertTrue(isfield(p, f{1}), sprintf('%s not rebuilt', f{1}));
    if ischar(want.(f{1}))
        testCase.verifyEqual(char(p.(f{1})), want.(f{1}), f{1});
    else
        testCase.verifyEqual(double(p.(f{1})), want.(f{1}), 'AbsTol', 1e-12, f{1});
    end
end
testCase.verifyTrue(se.isvalid_appdoc_struct('extraction_parameters', p), ...
    'the rebuilt set is a valid extraction parameter set');
end

function s = settings()
% spike_extraction_parameters.json's defaults (as TestSpikeParametersMigrated)
s = struct( ...
    'center_range_time',   0.0005, ...
    'overlap',             0.5, ...
    'read_time',           30, ...
    'refractory_time',     0.001, ...
    'spike_start_time',    -0.00045, ...
    'spike_end_time',      0.001, ...
    'do_filter',           1, ...
    'filter_type',         'cheby1high', ...
    'filter_low',          0, ...
    'filter_high',         300, ...
    'filter_order',        4, ...
    'filter_ripple',       0.8, ...
    'threshold_method',    'standard_deviation', ...
    'threshold_parameter', -4, ...
    'threshold_sign',      -1);
end

% ---- the documents #568 writes

function c = pipelineDocs(filterStep)
c = {group('v1_extraction', 'default'), filterStep, settingsMethod('m_settings'), ...
    memberOf('r0', 'm_filter', 'v1_extraction', 0), ...
    memberOf('r1', 'm_settings', 'v1_extraction', 1)};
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
end

function p = memberOf(id, childId, parentId, order)
p = base(id, 'directed_relation', {'relation'}, ...
    [struct('name', 'child_id', 'value', childId), struct('name', 'parent_id', 'value', parentId)]);
p.directed_relation = struct('relation', struct('node', 'RO:0002350', 'name', 'member of'), ...
    'order', order);
end

function p = methodDoc(id, name, term, params)
p = base(id, 'method', {}, struct('name', {}, 'value', {}));
p.method = struct('name', name, 'term', term, 'parameters', {params});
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
