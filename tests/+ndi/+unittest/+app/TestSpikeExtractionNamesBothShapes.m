classdef TestSpikeExtractionNamesBothShapes < matlab.unittest.TestCase
%TESTSPIKEEXTRACTIONNAMESBOTHSHAPES ndi.app.spikeextractor/extraction_parameters
%   rebuilds the v1 settings from a migrated `method` in the names written
%   before VH-Lab/DID-matlab#568 AND in the decided terms #568 writes.
%
%   Decided by Jess Haley, 2026-12-01 (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): [spike extractor settings
%   terms], [fixture terms F2 and F13-F16] F2 and [spike waveform window is
%   start and end] rename the extraction settings DID-matlab's
%   jSpikeExtractionSettings writes:
%
%     v1 field            before #568                    since #568
%     refractory_time     'refractory period'            'detection refractory period'
%     spike_start_time    'waveform window start'        'analysis window start'
%     spike_end_time      'waveform window duration'     'analysis window end'
%                         (start + duration)             (the end, as v1 has it)
%     center_range_time   'center range time'            'peak search window duration'
%     read_time           'read time'                    'processing segment duration'
%     threshold_sign      'threshold sign'               'threshold crossing direction'
%     threshold_*         'standard-deviation threshold' (unchanged)
%                         'absolute voltage threshold'   'Threshold' (NCIT:C48228)
%
%   A database migrated before #568 is not migrated again for this, so both
%   are read. The `method` documents are BUILT HERE in each shape (no
%   converter and no schema), so the test does not depend on which
%   DID-matlab or term registry is on the path.
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    methods (Test)

        function testTheNamesWrittenBefore568(testCase)
            p = rebuilt(oldShape());
            verifySettings(testCase, p, settings());
        end

        function testTheDecidedTerms(testCase)
            p = rebuilt(newShape(entry('standard-deviation threshold', -4)));
            verifySettings(testCase, p, settings());
        end

        function testTheAbsoluteThresholdIsNcitThreshold(testCase)
            want = settings();
            want.threshold_method = 'absolute';
            want.threshold_parameter = -5e-05;
            p = rebuilt(newShape(entry(struct('node', 'NCIT:C48228', 'name', 'Threshold'), -5e-05)));
            verifySettings(testCase, p, want);
            % by its node alone, with no label
            p = rebuilt(newShape(entry(struct('node', 'NCIT:C48228', 'name', ''), -5e-05)));
            verifySettings(testCase, p, want);
            % and the name written before #568
            p = rebuilt(oldShape('absolute voltage threshold', -5e-05));
            verifySettings(testCase, p, want);
        end

        function testTheEndIsTakenAsWritten(testCase)
            % the decided window is start and end: the end is v1's own
            % number, not a sum
            p = rebuilt(newShape(entry('standard-deviation threshold', -4)));
            testCase.verifyEqual(double(p.spike_end_time), 0.001);
            testCase.verifyFalse(isfield(p, 'waveform_window_duration'));
            testCase.verifyFalse(isfield(p, 'analysis_window_end'));
            testCase.verifyFalse(isfield(p, 'detection_refractory_period'));
        end

        function testAV1BlockIsReturnedAsStored(testCase)
            v1 = struct('spike_extraction_parameters', settings());
            se = ndi.app.spikeextractor();
            testCase.verifyEqual(se.extraction_parameters(v1), settings());
        end

    end
end

% ===================== helpers =============================================

function p = rebuilt(doc)
se = ndi.app.spikeextractor();
p = se.extraction_parameters(doc);
end

function verifySettings(testCase, p, want)
for f = fieldnames(want)'
    testCase.assertTrue(isfield(p, f{1}), sprintf('%s not rebuilt', f{1}));
    if ischar(want.(f{1}))
        testCase.verifyEqual(char(p.(f{1})), want.(f{1}), f{1});
    else
        testCase.verifyEqual(double(p.(f{1})), want.(f{1}), 'AbsTol', 1e-12, f{1});
    end
end
se = ndi.app.spikeextractor();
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

function e = entry(variable, value)
% one method.parameters entry, in the flat numeric shape (ndi.v2.entryValue)
if ischar(variable)
    variable = struct('node', '', 'name', variable);
end
if ischar(value)
    e = struct('variable', variable, 'text', value);
else
    e = struct('variable', variable, 'numeric', value, ...
        'source_numeric', sprintf('%.15g', value));
end
end

function c = filterEntries()
% the filter settings, name-only `filter.*` entries in both shapes
c = {entry('filter.do filter', 1), entry('filter.filter type', 'cheby1high'), ...
    entry('filter.filter low', 0), entry('filter.filter high', 300), ...
    entry('filter.filter order', 4), entry('filter.filter ripple', 0.8)};
end

function d = methodDoc(params)
d = struct();
d.document_class = struct('class_name', 'method', 'class_version', '1.0.0', ...
    'schema_version', 'did_v2');
d.base = struct('id', 'm1', 'session_id', 's1');
d.method = struct('name', 'default', ...
    'term', struct('node', '', 'name', 'spike extraction'), ...
    'parameters', {params});
end

function d = oldShape(thresholdName, thresholdValue)
% the names DID-matlab wrote before #568
if nargin < 1
    thresholdName = 'standard-deviation threshold';
    thresholdValue = -4;
end
d = methodDoc([{entry('refractory period', 0.001), ...
    entry('waveform window start', -0.00045), ...
    entry('waveform window duration', 0.00145), ...
    entry('center range time', 0.0005), ...
    entry('read time', 30), ...
    entry('threshold sign', -1), ...
    entry('overlap', 0.5), ...
    entry(thresholdName, thresholdValue)}, filterEntries()]);
end

function d = newShape(thresholdEntry)
% the decided terms #568 writes (the EMPTY terms staged, so name only here;
% the registered ones with their node)
d = methodDoc([{entry('detection refractory period', 0.001), ...
    entry(struct('node', 'EMPTY:0000281', 'name', 'analysis window start'), -0.00045), ...
    entry(struct('node', 'EMPTY:0000282', 'name', 'analysis window end'), 0.001), ...
    entry('peak search window duration', 0.0005), ...
    entry('processing segment duration', 30), ...
    entry('threshold crossing direction', -1), ...
    entry('Overlap', 0.5), ...
    thresholdEntry}, filterEntries()]);
end
