function T = shiftPositions(T, shiftX, shiftY)
% SHIFTPOSITIONS - Shift the centres and outlines of a table of cells
%
% T = ndi.fun.table.shiftPositions(T, SHIFTX, SHIFTY)
%
% Subtracts SHIFTX from the variables 'x' and 'verticesX' of the table T and
% SHIFTY from 'y' and 'verticesY'. SHIFTX and SHIFTY are scalars or have one
% value per row. NaN shifts are treated as 0.

    arguments
        T table
        shiftX (:,1) double
        shiftY (:,1) double
    end

    n = height(T);
    if isscalar(shiftX), shiftX = repmat(shiftX, n, 1); end
    if isscalar(shiftY), shiftY = repmat(shiftY, n, 1); end
    shiftX(isnan(shiftX)) = 0;
    shiftY(isnan(shiftY)) = 0;
    T.x = T.x - shiftX;
    T.y = T.y - shiftY;
    for i = 1:n
        if ~isempty(T.verticesX{i})
            T.verticesX{i} = T.verticesX{i} - shiftX(i);
            T.verticesY{i} = T.verticesY{i} - shiftY(i);
        end
    end
end
