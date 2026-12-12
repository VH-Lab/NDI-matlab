function recipe = gratingRecipe(parameters, kind)
%GRATINGRECIPE The stimulus RECIPE one NewStim parameter set describes, as the
%   term and parameter entries of a V_eta `method` document.
%
%   RECIPE = ndi.migrate.internal.gratingRecipe(PARAMETERS, KIND) maps ONE
%   stimulus_presentation `stimuli(i).parameters` struct to
%
%       recipe.term        the stimulus kind, a name: 'grating' or 'blank
%                          screen' (labels until the term registry carries
%                          them; see THE KIND TERM below)
%       recipe.parameters  struct array {variable, unit, form, value}:
%                          variable a registered term {node, name}; form
%                          'quantity' (value numeric, in unit) or 'term'
%                          (value a registered term)
%
%   KIND is the NewStim class the caller recognised (stimulusPresentationToItem
%   newStimKind): 'grating' or 'blank'. Every other kind is
%   ndi.migrate.internal.stimulusRecipe's, which calls this for these two.
%
%   THE SHAPE IS did-schema #88's (V_eta_method_plan.md, signed 2026-10-21):
%   "Stimuli given as a recipe are `method` documents ... term 'drifting
%   sinusoidal grating', parameters orientation / spatial frequency /
%   temporal frequency / contrast / waveform ... A blank is its own `method`
%   document." `visual_grating` (the class this replaced) is deleted, and so
%   is gratingValueFromParameters, which mapped onto it.
%
%   WHAT IS READ, AND ONLY WHAT IS PRESENT IS WRITTEN. An absent NewStim field
%   is left out of the list rather than written as 0 (the old value filled
%   absent fields with 0, which reads as a measurement):
%       angle       -> Orientation NCIT:C165680         unit om:degree
%       sFrequency  -> Spatial Frequency NCIT:C75389    unit cycles per degree
%       tFrequency  -> Temporal Frequency NCIT:C25515   unit om:hertz
%       contrast    -> Contrast NCIT:C70754             (no unit)
%       imageType   -> spatial waveform EMPTY:0000502   2 sine wave
%                      (wikidata:Q207527), 1 square wave (wikidata:Q1136640)
%   The variables and values are the registered terms of [stimulus parameter
%   terms batch 1] (T1) and [waveform values from Wikidata] (Jess Haley,
%   2026-12-04 and 2026-12-07, did-schema did_v2_go_forward_class_audit.md;
%   ndi.migrate.internal.stimulusSettingTerm; Waltham-Data-Science/did-schema#89).
%   UNITS. degree and hertz are written with their registered nodes
%   (om:degree, om:hertz; the T19 term registry: a name registered with a
%   node, given without it, is not the registered term; VH-Lab/NDI-matlab#1399).
%   "cycles per degree" is written by name: it is staged in the registry with
%   no node yet, and [Hartley gratings and spatial frequency units] (Jess
%   Haley, 2026-12-11) makes it a new EMPTY unit, still to be minted.
%   imageType 2 = sine, 1 = square is the reading the grating guard already
%   uses; NDI's own Briggs reader writes `imageType = 2; % assume sinewave`
%   (+ndi/+setup/+daq/+metadatareader/BriggsStims.m:115).
%
%   THE KIND TERM. Decided by Jess Haley, 2026-12-11 [one grating kind]
%   (did-schema did_v2_go_forward_class_audit.md; Waltham-Data-Science/did-schema#89):
%   "a NewStim grating's `method.term` is one general term "grating" ...
%   and its motion and waveform are stated only by the parameters already
%   written (`animation type`, `spatial waveform`)". So every grating is
%   'grating', whatever its imageType (it was 'drifting sinusoidal
%   grating', 'drifting square-wave grating' or 'drifting grating'). The
%   term is a new EMPTY term still to be minted, so it is written by name.
%
%   A BLANK IS A BLANK WHATEVER ITS CLASS (Jess Haley, 2026-10-21): term
%   'blank screen', no parameters -- the plan's own example.
%
%   Pure: no database, no schema. stimulusMethod turns a recipe into the
%   document. Two recipes are the same stimulus exactly when isequal says so,
%   which is the dedup the caller does.
%
%   See also ndi.migrate.internal.stimulusMethod,
%   ndi.migrate.internal.stimulusPresentationToItem.

arguments
    parameters (1,1) struct
    kind (1,:) char = 'grating'
end

entries = struct('variable', {}, 'unit', {}, 'form', {}, 'value', {});
if strcmp(kind, 'blank')
    recipe = struct('term', ndi.migrate.internal.stimulusKindTerm('blank screen'), 'parameters', entries);
    return;
end

entries = addNumber(entries, parameters, {'angle', 'orientation'}, ...
    T('Orientation'), DEGREE);
entries = addNumber(entries, parameters, {'sFrequency', 'spatial_frequency', 'sf'}, ...
    T('Spatial Frequency'), ndi.migrate.internal.spatialFrequencyUnit('cycles per degree'));
entries = addNumber(entries, parameters, {'tFrequency', 'temporal_frequency', 'tf'}, ...
    T('Temporal Frequency'), HERTZ);
entries = addNumber(entries, parameters, {'contrast'}, T('Contrast'), '');

% [one grating kind]: one term; the waveform is the parameter below
term = ndi.migrate.internal.stimulusKindTerm('grating');
[t, have] = getNum(parameters, {'imageType'});
if have && t == 2
    entries(end+1) = struct('variable', T('spatial waveform'), 'unit', '', ...
        'form', 'term', 'value', T('sine wave'));
elseif have && t == 1
    entries(end+1) = struct('variable', T('spatial waveform'), 'unit', '', ...
        'form', 'term', 'value', T('square wave'));
end
recipe = struct('term', term, 'parameters', entries);
end

% ===================== helpers ============================================

function t = T(name)
t = ndi.migrate.internal.stimulusSettingTerm(name);
end

function t = DEGREE
t = struct('node', 'om:degree', 'name', 'degree');
end

function t = HERTZ
t = struct('node', 'om:hertz', 'name', 'hertz');
end

function entries = addNumber(entries, s, names, variable, unit)
[v, have] = getNum(s, names);
if have
    entries(end+1) = struct('variable', variable, 'unit', unit, ...
        'form', 'quantity', 'value', v);
end
end

function [v, present] = getNum(s, names)
v = 0;
present = false;
for i = 1:numel(names)
    if isfield(s, names{i}) && isnumeric(s.(names{i})) && ~isempty(s.(names{i}))
        v = double(s.(names{i})(1));
        present = true;
        return;
    end
end
end
