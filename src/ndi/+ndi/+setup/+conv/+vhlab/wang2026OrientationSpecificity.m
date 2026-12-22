function [si, details] = wang2026OrientationSpecificity(tuningCurve, options)
% WANG2026ORIENTATIONSPECIFICITY - Shen Wang's orientation specificity of the response to oriented light masks
%
% [SI, DETAILS] = ndi.setup.conv.vhlab.wang2026OrientationSpecificity(TUNINGCURVE, ...)
%
% Computes the specificity index of Wang et al. (2026), Fig. 2C-D, as Shen
% Wang's powercurvessheetlet3_process.m did: 1 - the circular variance of the
% responses to masks at each orientation, at the two highest mask
% intensities, the smallest orientation range and the widest mask, minus the
% mean response to the blank. The circular variance is that of
% vlt.neuro.vision.oridir.index.compute_circularvariance, which rounds it to
% two decimals.
%
% TUNINGCURVE is the 'stimulus_tuningcurve' field of a tuning curve document
% over 'mask_orientation', 'mask_intensity', 'mask_range' and 'mask_width'
% (ndi.setup.conv.vhlab.importWang2026Experiment makes them), in which the
% blank is the point with all four at 0.
%
% Shen's code pooled the trials of the two intensities into a matrix with
% (number of intensities) x (number of blank trials) columns, of which only
% the last two blocks were filled, and averaged across all of them. With more
% than two intensities this divides each response by more than its number of
% trials. Averaging "shen" (the default) reproduces this, and so the values
% of his ori_spec_table_2.mat files and the paper; "trials" takes the plain
% mean of the pooled trials.
%
% DETAILS is a structure with the orientations, the responses used (after
% the blank is subtracted), the intensities, range and width used, the blank
% response, and the circular variance.
%
% This function also takes name/value pairs:
% |---------------------------|--------------------------------------------------|
% | Averaging ("shen")        | "shen" or "trials"; see above                    |
% |---------------------------|--------------------------------------------------|
%
% See also: ndi.setup.conv.vhlab.wang2026OriSpecificityResponses,
%   ndi.setup.conv.vhlab.wang2026OriSpecificityTable

    arguments
        tuningCurve (1,1) struct
        options.Averaging (1,1) string {mustBeMember(options.Averaging, ["shen", "trials"])} = "shen"
    end

    x = tuningCurve.independent_variable_value;
    trials = tuningCurve.individual_responses_real; % trials x points, padded with NaN
    if size(trials, 2) == size(x, 1)
        trials = trials'; % points x trials
    end
    isBlank = all(x == 0, 2);
    blankRates = trials(isBlank, :);
    blankRates = blankRates(~isnan(blankRates));
    nBlank = numel(blankRates);
    background = mean(blankRates);

    masks = x(~isBlank, :);
    intensities = sort(unique(masks(:, 2)));
    nIntensities = numel(intensities);
    used = intensities(max(1, nIntensities - 1):nIntensities);
    range = min(masks(:, 3));
    width = max(masks(:, 4));
    orientations = sort(unique(masks(:, 1)));

    response = nan(numel(orientations), 1);
    for k = 1:numel(orientations)
        here = find(~isBlank & x(:, 1) == orientations(k) & ismember(x(:, 2), used) & ...
            x(:, 3) == range & x(:, 4) == width);
        r = trials(here, :);
        r = r(~isnan(r));
        if options.Averaging == "shen"
            response(k) = sum(r) / (max(2, nIntensities) * nBlank);
        else
            response(k) = mean(r);
        end
    end
    rates = response - background;
    angles = orientations / 360 * 2 * pi;
    cv = 1 - abs((rates' * exp(2i * angles)) / sum(abs(rates)));
    cv = round(100 * cv) / 100;
    si = 1 - cv;

    details = struct('orientations', orientations, 'responses', rates, 'intensities', used, ...
        'range', range, 'width', width, 'blankResponse', background, 'circularVariance', cv, ...
        'averaging', options.Averaging);
end
