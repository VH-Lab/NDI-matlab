function v = wang2026StimulusValues(visualParameters, projectorParameters, baseAngle, isBlank)
% WANG2026STIMULUSVALUES - the stimulus columns of Shen Wang's response tables
%
% V = ndi.setup.conv.vhlab.wang2026StimulusValues(VISUALPARAMETERS, ...
%     PROJECTORPARAMETERS, BASEANGLE, ISBLANK)
%
% Returns a structure with the values of columns 1-7 of the tables of Shen Wang's
% original analysis (tNNNNNtable.mat; the 'stimvalues' that his
% crosssuppressionCV sheetlet saved when it made the stimuli): BaseOri,
% BaseContrast, OrthoOri, OrthoContrast, PreferredC, OrthoC and OriRange.
%
% VISUALPARAMETERS are the parameters of a visual stimulus (a periodicstim;
% a plaid has the second grating's parameters in the field 'ps_add', see
% ndi.daq.metadatareader.NewStimStims.nestedStimulusParameters) and
% PROJECTORPARAMETERS those of the projector stimulus shown with it (its mask's
% image name gives image_PreferredC, image_OrthoC and image_OriRange). BASEANGLE
% is the base direction of the run (the sheetlet's p.angle, the visual angle of
% the stimuli whose mask has PreferredC 0; not the mask names' 'Center', which
% is an orientation in the mask's coordinates). ISBLANK is true for the blank stimulus.
%
% The sheetlet made these kinds of stimuli (crosssuppressionCVsheetlet_process.m):
%   - a grating with a mask (at BASEANGLE or BASEANGLE + 90): BaseOri and
%     BaseContrast are the grating's, OrthoOri and OrthoContrast NaN;
%   - a mask with a grey screen (contrast 0): BaseOri to OrthoContrast NaN;
%   - a grating or plaid with a black projector image ('blank.bmp'; Shen's
%     'Black'): BaseOri = BASEANGLE and OrthoOri = BASEANGLE + 90, with the
%     contrast of each (0 if that grating is absent); PreferredC, OrthoC and
%     OriRange are 0;
%   - the blank: all 0 (row 1 of Shen's tables, spontaneous activity).
%
% Example:
%   vp = struct('angle', 90, 'contrast', 0.5, 'ps_add', struct('angle', 180, 'contrast', 0.25));
%   pp = struct('imageFile', 'blank.bmp');
%   v = ndi.setup.conv.vhlab.wang2026StimulusValues(vp, pp, 90, false);
%   % v.BaseOri = 90, v.BaseContrast = 0.5, v.OrthoOri = 180, v.OrthoContrast = 0.25
%
% See also: ndi.setup.conv.vhlab.wang2026Responses

    arguments
        visualParameters (1,1) struct
        projectorParameters (1,1) struct
        baseAngle (1,1) double
        isBlank (1,1) logical
    end

    v = struct('BaseOri', NaN, 'BaseContrast', NaN, 'OrthoOri', NaN, 'OrthoContrast', NaN, ...
        'PreferredC', 0, 'OrthoC', 0, 'OriRange', 0);
    if isBlank
        v.BaseOri = 0; v.BaseContrast = 0; v.OrthoOri = 0; v.OrthoContrast = 0;
        return;
    end

    angle = number(visualParameters, 'angle');
    contrast = number(visualParameters, 'contrast');
    hasMask = isfield(projectorParameters, 'image_PreferredC');

    if hasMask
        v.PreferredC = number(projectorParameters, 'image_PreferredC');
        v.OrthoC = number(projectorParameters, 'image_OrthoC');
        v.OriRange = number(projectorParameters, 'image_OriRange');
        if contrast > 0
            v.BaseOri = angle;
            v.BaseContrast = contrast;
        end
        return;
    end

    % visual stimulation only
    v.BaseOri = baseAngle;
    v.OrthoOri = baseAngle + 90;
    if isfield(visualParameters, 'ps_add') && isstruct(visualParameters.ps_add)
        v.BaseOri = angle;
        v.BaseContrast = contrast;
        v.OrthoOri = number(visualParameters.ps_add, 'angle');
        v.OrthoContrast = number(visualParameters.ps_add, 'contrast');
    elseif mod(angle - baseAngle, 360) == 0
        v.BaseContrast = contrast;
        v.OrthoContrast = 0;
    else
        v.BaseContrast = 0;
        v.OrthoContrast = contrast;
    end
end

function x = number(p, name)
    if isfield(p, name) && isnumeric(p.(name)) && isscalar(p.(name))
        x = double(p.(name));
    else
        x = NaN;
    end
end
