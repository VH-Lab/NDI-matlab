function [inputs, preferredOri] = wang2026NormalizationInputs(T, options)
% WANG2026NORMALIZATIONINPUTS - the four inputs of the normalization model for each of Shen Wang's stimuli
%
% [INPUTS, PREFERREDORI] = ndi.setup.conv.vhlab.wang2026NormalizationInputs(T, ...)
%
% Describes each visual stimulus of a paired run of Wang et al. (2026) by
% the four inputs of the normalization model that the paper fits (see
% ndi.calc.vis.vis_opto_normalization in NDIcalc-vis-matlab):
%   vis_pref_contrast - contrast of the grating at the preferred orientation
%   vis_orth_contrast - contrast of the grating at the orthogonal orientation
%   opto_pref_drive   - optogenetic drive to the preferred orientation columns
%                       (the mask's PreferredC)
%   opto_orth_drive   - optogenetic drive to the orthogonal columns (OrthoC)
%
% T is a table with one row per stimulus and the variables isBlank, baseOri,
% baseContrast, orthoOri, orthoContrast, preferredC, orthoC and oriRange, as
% returned by ndi.setup.conv.vhlab.wang2026Responses (the rows of one neuron
% and epoch). INPUTS is a height(T) x 4 matrix with the inputs in the order
% above; a row is NaN if the stimulus has none of the forms below.
%
% The preferred orientation PREFERREDORI is the BaseOri of the plaids (the
% stimuli with a second grating); a grating counts as preferred if its
% orientation is PREFERREDORI (mod 180) and as orthogonal if it is 90 degrees
% from it. Then:
%   - the blank is [0 0 0 0];
%   - a grating or plaid adds its contrasts to vis_pref_contrast and
%     vis_orth_contrast (a grating at any other orientation makes the row NaN);
%   - the mask gives opto_pref_drive and opto_orth_drive (no light, 'Black',
%     is 0 and 0);
%   - masks whose orientation range (OriRange) is not OptoOriRange make the
%     row NaN: each run showed its masks at two ranges, and the paper used
%     30 degrees.
% With these rules the stimuli of each of Shen's runs map to distinct inputs,
% and the three conditions that the paper fits (see
% vis.normalization.conditions in NDIcalc-vis-matlab) are exactly the rows
% of the paper's table_3_1.xls.
%
% This function also takes name/value pairs:
% |------------------------|----------------------------------------------------|
% | OptoOriRange (30)      | The orientation range (degrees) of the masks used  |
% |------------------------|----------------------------------------------------|
%
% See also: ndi.setup.conv.vhlab.wang2026Responses,
%   ndi.setup.conv.vhlab.wang2026ResponseDocuments

    arguments
        T table
        options.OptoOriRange (1,1) double = 30
    end

    n = height(T);
    inputs = nan(n, 4);
    isBlank = logical(T.isBlank);
    plaid = ~isnan(T.orthoOri) & ~isBlank;
    preferredOri = unique(mod(T.baseOri(plaid), 360));
    if numel(preferredOri) ~= 1
        preferredOri = NaN;
        return; % no plaids (or several base orientations): not a cross-orientation run
    end

    for k = 1:n
        if isBlank(k)
            inputs(k, :) = 0;
            continue;
        end
        range = T.oriRange(k);
        if ~(range == 0 || range == options.OptoOriRange)
            continue;
        end
        cp = 0;
        co = 0;
        ok = true;
        gratings = [T.baseOri(k) T.baseContrast(k); T.orthoOri(k) T.orthoContrast(k)];
        for g = 1:2
            if isnan(gratings(g, 1))
                continue;
            end
            d = abs(mod(gratings(g, 1) - preferredOri + 90, 180) - 90);
            if d < 1e-6
                cp = cp + gratings(g, 2);
            elseif abs(d - 90) < 1e-6
                co = co + gratings(g, 2);
            else
                ok = false;
            end
        end
        lp = T.preferredC(k);
        lo = T.orthoC(k);
        if ok && ~isnan(lp) && ~isnan(lo)
            inputs(k, :) = [cp co lp lo];
        end
    end
end
