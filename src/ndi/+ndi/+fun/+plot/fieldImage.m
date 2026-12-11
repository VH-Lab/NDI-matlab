function h = fieldImage(ax, im, options)
% FIELDIMAGE - Show a reference image of an imaging field in gray, in true color
%
% H = ndi.fun.plot.fieldImage(AX, IM, ...)
%
% Shows the matrix IM in the axes AX as a gray image, with the pixel grid as
% the coordinates (x is the column, y is the row, y increases downward), and
% holds the axes so that symbols can be drawn on top. The image is drawn in
% true color, so the color map of the axes stays free for a color bar.
%
% This function takes name/value pairs that modify its behavior:
% |-----------------------|----------------------------------------------------|
% | 'ImageRange' ([1 99.5])| The percentiles of IM shown as black and white.   |
% | 'Offset' ([0 0])      | Draw the image shifted: the pixel at column c and  |
% |                       | row r is drawn at x = c - Offset(1) and            |
% |                       | y = r - Offset(2).                                 |
% |-----------------------|----------------------------------------------------|

    arguments
        ax (1,1)
        im (:,:) double
        options.ImageRange (1,2) double = [1 99.5]
        options.Offset (1,2) double = [0 0]
    end

    v = sort(im(~isnan(im)));
    lo = v(max(1, round(options.ImageRange(1)/100 * numel(v))));
    hi = v(max(1, round(options.ImageRange(2)/100 * numel(v))));
    if hi <= lo
        hi = lo + 1;
    end
    scaled = min(max((im - lo) / (hi - lo), 0), 1);
    h = image(ax, 'XData', [1 size(im,2)] - options.Offset(1), 'YData', [1 size(im,1)] - options.Offset(2), ...
        'CData', repmat(scaled, 1, 1, 3));
    axis(ax, 'image');
    set(ax, 'YDir', 'reverse', 'XTick', [], 'YTick', []);
    hold(ax, 'on');
end
