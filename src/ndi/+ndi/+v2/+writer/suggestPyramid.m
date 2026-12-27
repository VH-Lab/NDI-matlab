function [levels, reason] = suggestPyramid(sz, kinds, cls)
%SUGGESTPYRAMID The pyramid levels the writer suggests for a big data body.
%
%   [LEVELS, REASON] = ndi.v2.writer.suggestPyramid(SZ, KINDS, CLS) returns
%   the levels the writer's plan and preview suggest for a sampled body of
%   extent SZ (1 x D), whose dimensions are of KINDS (1 x D cellstr: 'time'
%   for a dimension with a regular covariate in seconds, 'space' for one in
%   a length or pixels, 'other' for anything else) and whose values are of
%   MATLAB class CLS. LEVELS is a struct array (factor, statistic) that
%   ndi.v2.writer.pyramidLevels takes as it is, so the person can pass it
%   back as their @data's `pyramid`; it is empty when the body is not big.
%   REASON says why, in a sentence ('' when nothing is suggested). It writes
%   nothing and decides nothing: nothing is added without the person.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-22 [the makers suggest pyramid levels for big data]: "The
%   writer's plan and preview suggest pyramid levels for a data body too
%   large to show at screen resolution in one read (about a million samples
%   per channel for a time series, or about 4,096 pixels on a side or a deep
%   stack for an image), with as many levels, at a fixed factor, as it takes
%   for the coarsest to fit a screen width (about 2,000 samples, or 1,024
%   pixels on a side). The person accepts or overrides; nothing is added
%   without them."
%
%   The rule (builder's choices, VH-Lab/NDI-matlab#1007):
%     time series  a 'time' dimension of at least 1,000,000 samples. Only
%                  that dimension is reduced, by a factor of 10 per level,
%                  until it has at most 2,000 samples. With several 'time'
%                  dimensions, the longest.
%     image        at least two 'space' dimensions, and either one of them
%                  of more than 4,096 positions, or more than 4,096 x 4,096
%                  positions in all (a deep stack). Each 'space' dimension
%                  of more than 1,024 positions is halved per level until it
%                  has at most 1,024; the others are not reduced. A body
%                  whose sides are already at most 1,024 gets no levels.
%     A time series is looked for first. 'other' dimensions (channels, body
%     parts, video frames counted as frames) are never reduced and never
%     make a body big.
%   The statistic suggested ([the default pyramid reductions], did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): the min/max envelope for
%   a time series, the median for an image of numbers (the lower of the two
%   middle values on an even block, so every value is one the block holds,
%   stored in the image's own type), the mode for a logical image (a mask).
%
%   See also ndi.v2.writer.pyramidLevels, ndi.v2.writer.plan.

levels = struct('factor', {}, 'statistic', {});
reason = '';
sz = double(sz(:)');
kinds = cellstr(kinds);
D = numel(sz);
if numel(kinds) ~= D
    return;
end
timeDims = find(strcmp(kinds, 'time'));
spaceDims = find(strcmp(kinds, 'space'));
TIME_BIG = 1e6;
TIME_SCREEN = 2000;
TIME_FACTOR = 10;
SIDE_BIG = 4096;
SIDE_SCREEN = 1024;
SPACE_FACTOR = 2;
if ~isempty(timeDims)
    [n, at] = max(sz(timeDims));
    d = timeDims(at);
    if n >= TIME_BIG
        k = 0;
        while ceil(n / TIME_FACTOR ^ k) > TIME_SCREEN
            k = k + 1;
            f = ones(1, D);
            f(d) = TIME_FACTOR ^ k;
            levels(end+1) = struct('factor', f, 'statistic', 'envelope'); %#ok<AGROW>
        end
        reason = sprintf(['%d samples along dimension %d (time): at least %d, too many to show ' ...
            'at screen resolution in one read; %s at a factor of %d, the coarsest of ' ...
            '%d samples (at most %d).'], n, d, TIME_BIG, levelCount(numel(levels)), TIME_FACTOR, ...
            ceil(n / TIME_FACTOR ^ numel(levels)), TIME_SCREEN);
        return;
    end
end
if numel(spaceDims) < 2
    return;
end
sides = sz(spaceDims);
deep = prod(sides) > SIDE_BIG ^ 2;
if ~(any(sides > SIDE_BIG) || deep)
    return;
end
steps = zeros(1, numel(spaceDims));   % halvings each side needs
for j = 1:numel(spaceDims)
    while ceil(sides(j) / SPACE_FACTOR ^ steps(j)) > SIDE_SCREEN
        steps(j) = steps(j) + 1;
    end
end
if max(steps) == 0
    return;   % a deep stack whose sides already fit a screen
end
stat = 'Median';
if strcmp(cls, 'logical')
    stat = 'Mode';
end
for k = 1:max(steps)
    f = ones(1, D);
    f(spaceDims) = SPACE_FACTOR .^ min(k, steps);
    levels(end+1) = struct('factor', f, 'statistic', stat); %#ok<AGROW>
end
what = 'more than 4096 on a side';
if ~any(sides > SIDE_BIG)
    what = sprintf('more than %d x %d in all (a deep stack)', SIDE_BIG, SIDE_BIG);
end
reason = sprintf(['%s positions along dimensions %s (space): %s, too large to show at screen ' ...
    'resolution in one read; %s at a factor of %d per side, the coarsest at most %d ' ...
    'on a side.'], mat2str(sides), mat2str(spaceDims), what, levelCount(numel(levels)), SPACE_FACTOR, SIDE_SCREEN);
end

function s = levelCount(n)
if n == 1
    s = '1 level';
else
    s = sprintf('%d levels', n);
end
end
