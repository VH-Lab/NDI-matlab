classdef TestSyncruleParameters < matlab.unittest.TestCase
%TESTSYNCRULEPARAMETERS ndi.vintage.syncruleParameters reads a v1 syncrule.
%
%   The V_eta rebuild from a `clock_alignment_configuration` and its tests
%   are gone with that class (did-schema did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-12-15 [configuration shape removed]). What is left is
%   the v1 read ndi.time.syncrule's constructor makes.

    methods (Test)

        function testTheV1ParametersAreReturnedUnchanged(testCase)
            params = struct('number_fullpath_matches', 2, 'syncfilename', 'sync.txt', ...
                'daqsystem1', 'intan1', 'daqsystem2', 'vhvis1');
            p = struct();
            p.document_class = struct('class_name', 'syncrule', 'class_version', '1.0.0', ...
                'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
            p.base = struct('id', 'rule_1', 'session_id', 'sess_1', 'name', '', ...
                'datestamp', '2026-01-01T00:00:00.000Z');
            p.syncrule = struct('ndi_syncrule_class', 'ndi.time.syncrule.filefind', ...
                'parameters', params);
            got = ndi.vintage.syncruleParameters(ndi.document(p), [], ...
                'ndi.time.syncrule.filefind');
            testCase.verifyEqual(got, params);
        end

    end
end
