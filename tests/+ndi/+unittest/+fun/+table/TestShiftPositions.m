classdef TestShiftPositions < matlab.unittest.TestCase
% TestShiftPositions Unit tests for ndi.fun.table.shiftPositions

    methods (Test)

        function testScalarShift(testCase)
            T = table([10; 20], [5; 6], {[9; 11]; []}, {[4; 6]; []}, ...
                'VariableNames', {'x', 'y', 'verticesX', 'verticesY'});
            T = ndi.fun.table.shiftPositions(T, 2, -1);
            testCase.verifyEqual(T.x, [8; 18]);
            testCase.verifyEqual(T.y, [6; 7]);
            testCase.verifyEqual(T.verticesX{1}, [7; 9]);
            testCase.verifyEqual(T.verticesY{1}, [5; 7]);
            testCase.verifyEmpty(T.verticesX{2});
        end

        function testPerRowShiftAndNaN(testCase)
            T = table([10; 20], [5; 6], {[]; []}, {[]; []}, ...
                'VariableNames', {'x', 'y', 'verticesX', 'verticesY'});
            T = ndi.fun.table.shiftPositions(T, [1; NaN], [NaN; 2]);
            testCase.verifyEqual(T.x, [9; 20]);
            testCase.verifyEqual(T.y, [5; 4]);
        end

    end
end
