function T = wang2026OriSpecificityResponses(S, options)
% WANG2026ORISPECIFICITYRESPONSES - firing rates of the orientation-specificity experiments of Wang et al. (2026)
%
% T = ndi.setup.conv.vhlab.wang2026OriSpecificityResponses(S, ...)
%
% Counts the spikes of each neuron of the ndi.session S as Shen Wang's
% powercurvessheetlet3_process.m did (vhlab-ssncontext-matlab/legacy/
% Shen_packages), for each epoch with visual and projector stimulus
% presentations. In these runs the screen was grey and the projector shone a
% mask made from the orientation map; the window runs from the light onset to
% the light offset, as Shen's time correction placed them
% (ndi.setup.conv.vhlab.wang2026ShenLightTimes), for every stimulus, the blank
% included. These are ndi.setup.conv.vhlab.wang2026Responses with LightAnchor
% "projector", LightOnsetSkip 0 and BlankEnd "light". The blank is the last
% stimulus of the script (NewStim's blank).
%
% The mask's parameters are in the name of its image, e.g.
% 'Center_90_Contrast_100_OriRange_15_EllipseMask_1.bmp'.
%
% T is a table with one row per neuron, epoch and stimulus:
%   neuron           - the neuron's element string
%   epoch            - the stimulus epoch id
%   stimid           - the stimulus number
%   isBlank          - true for the blank
%   maskOrientation  - the orientation the mask lights (its 'Center'; degrees,
%                      in the map's coordinates; 0 for the blank)
%   maskIntensity    - the mask's intensity ('Contrast', % of the maximum; 0 for the blank)
%   maskRange        - the range of orientations it lights ('OriRange'; 0 for the blank)
%   maskWidth        - the width of its elliptical zones ('EllipseMask'; 0 for the blank)
%   imageFile        - the projector's image file
%   nTrials          - the number of presentations
%   meanRate, semRate - mean firing rate (spikes/s) and its standard error
%   trialRates       - the firing rate of each presentation, in presentation order
%   visualParameters - all parameters of the visual stimulus
%   neuronEpoch      - the neuron's epoch id for this stimulus epoch
%
% This function also takes name/value pairs:
% |---------------------------|--------------------------------------------------|
% | Neurons ({})              | Cell array of ndi.element objects (default: all  |
% |                           |   elements of type 'spikes')                     |
% | Epochs ({})               | Stimulus epoch ids to use (default: all with     |
% |                           |   projector presentations)                       |
% |---------------------------|--------------------------------------------------|
%
% Example:
%   S = ndi.session.dir('/data/shen/2017-07-07');
%   T = ndi.setup.conv.vhlab.wang2026OriSpecificityResponses(S, 'Epochs', {'t00007'});
%
% See also: ndi.setup.conv.vhlab.wang2026OriSpecificityTable,
%   ndi.setup.conv.vhlab.wang2026OrientationSpecificity,
%   ndi.setup.conv.vhlab.wang2026Responses

    arguments
        S (1,1) ndi.session
        options.Neurons cell = {}
        options.Epochs = {}
    end

    R = ndi.setup.conv.vhlab.wang2026Responses(S, 'Window', "light", 'Neurons', options.Neurons, ...
        'Epochs', options.Epochs, 'BlankEnd', "light", 'LightOnsetSkip', 0, 'VisualOnlyEnd', "light", ...
        'LightAnchor', "projector");
    T = R(:, {'neuron', 'epoch', 'stimid', 'isBlank', 'imageFile', 'nTrials', 'meanRate', 'semRate', ...
        'trialRates', 'visualParameters', 'neuronEpoch'});
    n = height(T);
    T.maskOrientation = zeros(n, 1);
    T.maskIntensity = zeros(n, 1);
    T.maskRange = zeros(n, 1);
    T.maskWidth = zeros(n, 1);
    for i = 1:n
        if T.isBlank(i)
            continue;
        end
        q = ndi.daq.metadatareader.NewStimStims.imageNameParameters(char(T.imageFile(i)));
        T.maskOrientation(i) = field(q, 'image_Center');
        T.maskIntensity(i) = field(q, 'image_Contrast');
        T.maskRange(i) = field(q, 'image_OriRange');
        T.maskWidth(i) = field(q, 'image_EllipseMask');
    end
    T = T(:, {'neuron', 'epoch', 'stimid', 'isBlank', 'maskOrientation', 'maskIntensity', 'maskRange', ...
        'maskWidth', 'imageFile', 'nTrials', 'meanRate', 'semRate', 'trialRates', 'visualParameters', 'neuronEpoch'});
end

function x = field(q, name)
    if isfield(q, name)
        x = q.(name);
    else
        x = NaN;
    end
end
