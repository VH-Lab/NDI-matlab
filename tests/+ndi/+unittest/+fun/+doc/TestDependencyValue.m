classdef TestDependencyValue < matlab.unittest.TestCase
% TestDependencyValue Unit tests for ndi.fun.doc.dependencyValue

    methods (Test)

        function testFoundAndMissing(testCase)
            % anything with a 'document_properties' field works, as an ndi.document does
            doc.document_properties.depends_on = struct('name', {'element_id', 'subject_id'}, ...
                'value', {'abc', 'def'});
            testCase.verifyEqual(ndi.fun.doc.dependencyValue(doc, 'subject_id'), 'def');
            testCase.verifyEqual(ndi.fun.doc.dependencyValue(doc, 'not_there'), '');
        end

        function testNoDependencies(testCase)
            doc.document_properties.base = struct('id', 'x');
            testCase.verifyEqual(ndi.fun.doc.dependencyValue(doc, 'element_id'), '');
        end

    end
end
