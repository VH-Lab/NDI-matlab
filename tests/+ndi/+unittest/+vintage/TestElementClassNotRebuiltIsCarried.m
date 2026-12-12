classdef TestElementClassNotRebuiltIsCarried < matlab.unittest.TestCase
%TESTELEMENTCLASSNOTREBUILTISCARRIED An element whose class does not rebuild is read as v1.
%
%   Decided by Jess Haley, 2026-12-11 [element class not rebuilt is carried]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md, amending [ndi
%   element class not kept]): "an element whose class does not rebuild is
%   carried whole as v1 and reported by id as needing a mapping; the
%   migrator never writes the 'software class' (EMPTY:0000401) assertion on
%   an element (T22)". DID-matlab's +migrators_j/element.m carries such an
%   element under carry-063 instead of writing the assertion.
%
%   So NDI's fallback to that assertion (ndi.vintage.objectClass,
%   ndi.vintage.elementFields, ndi.vintage.isElementClassVariable) is not
%   needed for newly migrated data: the carried element keeps its v1
%   `element.ndi_element_class`, which the v1 path of
%   ndi.vintage.objectClass reads with no session and no search. The
%   fallback stays for databases migrated before this decision
%   (TestElementClassByNode, TestElementClassAsText).
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    methods (Test)

        function testTheCarriedElementReadsItsClassWithNoAssertion(testCase)
            % n-trode rebuilds as ndi.probe.timeseries.mfdaq
            % (probetype2object.json); this element's class is
            % ndi.probe.timeseries, so it does not rebuild and is carried.
            % Passing [] for the session proves no assertion is searched for.
            v1 = ndi.unittest.vintage.TestElementClassNotRebuiltIsCarried.v1Element( ...
                'el_odd', 'n-trode', 'ndi.probe.timeseries');
            testCase.verifyEqual(char(ndi.vintage.objectClass(v1, [])), ...
                'ndi.probe.timeseries', ...
                'the carried v1 element names its own class');
        end

        function testTheRebuiltClassDiffersSoTheElementIsCarried(testCase)
            % the control: the class the v2 rebuild gives this type is not
            % the element's, which is why the migrator carries it
            testCase.verifyEqual(ndi.vintage.elementClassOfKind('probe', 'n-trode'), ...
                'ndi.probe.timeseries.mfdaq');
            testCase.verifyNotEqual(ndi.vintage.elementClassOfKind('probe', 'n-trode'), ...
                'ndi.probe.timeseries');
        end

    end

    methods (Static, Access = private)

        function d = v1Element(id, type, ndiClass)
            % A v1 `element` document as ndi.element/newdocument writes it,
            % built from a struct so the test needs no schema on the path
            % (the pattern of TestVintageMap.doc).
            dc = struct();
            dc.class_name = 'element';
            dc.class_version = '1.0.0';
            dc.superclasses = struct('class_name', {}, 'class_version', {});
            dc.schema_version = '';
            s = struct();
            s.document_class = dc;
            s.base = struct('id', id, 'session_id', 'test_sess', ...
                'name', '', 'datestamp', '2024-01-01T00:00:00.000Z');
            s.depends_on = struct('name', {}, 'value', {});
            s.element = struct('ndi_element_class', ndiClass, 'name', 'p', ...
                'reference', 1, 'type', type, 'direct', 1);
            d = ndi.document(s);
        end

    end

end
