function h = roiOutlines(ax, verticesX, verticesY, options)
% ROIOUTLINES - Draw the outlines of cells on an image
%
% H = ndi.fun.plot.roiOutlines(AX, VERTICESX, VERTICESY, ...)
%
% Draws, in the axes AX, the closed outline of each cell. VERTICESX and
% VERTICESY are cell arrays with the coordinates of the outline of each cell
% (empty entries are skipped). H holds the handles of the lines.
%
% This function takes name/value pairs that modify its behavior:
% |-----------------------|----------------------------------------------------|
% | 'Color' ([0 0.6 1])   | The color of the outlines.                         |
% | 'LineWidth' (0.5)     | The width of the lines.                            |
% |-----------------------|----------------------------------------------------|

    arguments
        ax (1,1)
        verticesX cell
        verticesY cell
        options.Color (1,3) double = [0 0.6 1]
        options.LineWidth (1,1) double {mustBePositive} = 0.5
    end

    wasHeld = ishold(ax);
    hold(ax, 'on');
    h = gobjects(0,1);
    for i = 1:numel(verticesX)
        if isempty(verticesX{i})
            continue;
        end
        vx = verticesX{i}(:); vy = verticesY{i}(:);
        h(end+1,1) = plot(ax, vx([1:end 1]), vy([1:end 1]), '-', ...
            'Color', options.Color, 'LineWidth', options.LineWidth); %#ok<AGROW>
    end
    if ~wasHeld
        hold(ax, 'off');
    end
end
