function t = stimulusSettingTerm(name)
%STIMULUSSETTINGTERM The registered term a stimulus recipe writes for NAME.
%
%   T = ndi.migrate.internal.stimulusSettingTerm(NAME) returns the {node, name}
%   struct of the registered term whose name is NAME, for the variables and
%   value terms of the stimulus recipes (ndi.migrate.internal.stimulusRecipe,
%   gratingRecipe, hartleyBasisGratings). NAME is the term's name exactly as
%   did-schema's term registry holds it. An unknown NAME is an error
%   (ndi:migrate:stimulusSettingTerm:unknown): a recipe never writes a node
%   this table does not hold.
%
%   NAMES = ndi.migrate.internal.stimulusSettingTerm() returns the table, an
%   n x 2 cell {name, node}.
%
%   THE DECISIONS. did-schema did_v2_go_forward_class_audit.md, the decision
%   lines that name STIMULUS_PARAMETER_TERMS.md (Jess Haley, 2026-12-04 and
%   2026-12-07; built in did-schema c3f23aef and empty-ontology 98137676):
%   [stimulus parameters by a closed mapping], [stimulus parameter terms
%   batch 1], [B stimulus labels mapped], [frame rate and color depth from
%   Wikidata], [waveform values from Wikidata], [display region and color
%   rows], [distance, phase, smoothing and background time rows], [grating
%   and bar setting rows], [grid noise and flashed-grid rows], [sequence
%   timing and image rows], [center-surround and polygon rows], [glider,
%   order, figure and bar profile values], [a yes/no setting is logical, a
%   version is a term]. Builds Waltham-Data-Science/did-schema#89.
%
%   Every row is checked against the registry by
%   ndi.unittest.migrate.TestStimulusRecipe (testEveryStimulusSettingTermIsRegistered).
%   The rows still open in #89 are not here: T25 animation type and T26
%   flicker type and their values, T27's alignment and central-region
%   variables, T45 and its value, T59, T64, T72, T73, the six glider
%   values, and the unit "fraction of the low-to-high color range".

persistent rows
if isempty(rows)
    rows = {
        % ---- registered before this batch ([stimulus parameter terms batch 1], [B stimulus labels mapped])
        'Orientation',                          'NCIT:C165680';
        'Spatial Frequency',                    'NCIT:C75389';
        'Temporal Frequency',                   'NCIT:C25515';
        'Contrast',                             'NCIT:C70754';
        'Duration',                             'NCIT:C25330';
        'File name',                            'EDAM:data_1050';
        'onset time',                           'EMPTY:0000368';
        'Directory name',                       'EDAM:data_1049';
        'Number of Frames',                     'NCIT:C69267';
        'Ordinal Position',                     'NCIT:C46126';
        % ---- Wikidata settings ([frame rate and color depth from Wikidata], [sequence timing and image rows])
        'frame rate',                           'wikidata:Q119565';
        'color depth',                          'wikidata:Q690110';
        'interstimulus interval',               'wikidata:Q16944465';
        % ---- new EMPTY settings (empty-ontology 98137676)
        'stimulus rectangle',                   'EMPTY:0000491';
        'stimulus background color',            'EMPTY:0000492';
        'stimulus backdrop color',              'EMPTY:0000493';
        'pattern high color',                   'EMPTY:0000494';
        'pattern low color',                    'EMPTY:0000495';
        'viewing distance',                     'EMPTY:0000496';
        'spatial phase',                        'EMPTY:0000497';
        'profile smoothing width',              'EMPTY:0000498';
        'image smoothing width',                'EMPTY:0000499';
        'background duration before stimulus',  'EMPTY:0000500';
        'background duration after stimulus',   'EMPTY:0000501';
        'spatial waveform',                     'EMPTY:0000502';
        'bar width',                            'EMPTY:0000504';
        'bar color',                            'EMPTY:0000505';
        'temporal cycle count',                 'EMPTY:0000506';
        'motion reversal count',                'EMPTY:0000507';
        'grid square size',                     'EMPTY:0000508';
        'grid color set',                       'EMPTY:0000509';
        'grid color weights',                   'EMPTY:0000510';
        'grid rotation',                        'EMPTY:0000511';
        'flashed square color',                 'EMPTY:0000512';
        'presentation order',                   'EMPTY:0000513';
        'repetition count',                     'EMPTY:0000514';
        'inter-flash background duration',      'EMPTY:0000515';
        'glider grid color for value -1',       'EMPTY:0000516';
        'glider grid color for value +1',       'EMPTY:0000517';
        'glider correlator',                    'EMPTY:0000518';
        'glider correlator sign',               'EMPTY:0000519';
        'pause between repetitions',            'EMPTY:0000520';
        'virtual pixel scale',                  'EMPTY:0000521';
        'element duration',                     'EMPTY:0000522';
        'blank duration between images',        'EMPTY:0000523';
        'image count',                          'EMPTY:0000524';
        'image buffer size',                    'EMPTY:0000525';
        'image intensity factor',               'EMPTY:0000526';
        'single-element test mode',             'EMPTY:0000527';
        'stimulus center position',             'EMPTY:0000528';
        'center radius',                        'EMPTY:0000529';
        'surround radius',                      'EMPTY:0000530';
        'center color',                         'EMPTY:0000531';
        'center onset lag',                     'EMPTY:0000532';
        'center offset lag',                    'EMPTY:0000533';
        'surround onset lag',                   'EMPTY:0000534';
        'surround offset lag',                  'EMPTY:0000535';
        'polygon figure type',                  'EMPTY:0000536';
        'polygon figure points',                'EMPTY:0000537';
        'figure offset',                        'EMPTY:0000538';
        'figure offset across orientation',     'EMPTY:0000539';
        'removed figure points',                'EMPTY:0000540';
        % ---- value terms ([waveform values from Wikidata], [glider, order, figure and bar profile values])
        'Uniform',                              'NCIT:C73944';
        'square wave',                          'wikidata:Q1136640';
        'sine wave',                            'wikidata:Q207527';
        'triangle wave',                        'wikidata:Q1257456';
        'sawtooth wave',                        'wikidata:Q1742397';
        'inverse sawtooth wave',                'wikidata:Q141351330';
        'bar pattern profile',                  'EMPTY:0000545';
        'edge profile',                         'EMPTY:0000546';
        'bump profile',                         'EMPTY:0000547';
        'negative correlation',                 'EMPTY:0000542';
        'positive correlation',                 'EMPTY:0000543';
        'Random',                               'NCIT:C60702';
        'sequential order',                     'EMPTY:0000544';
        'Rectangle',                            'NCIT:C48347';
        'Polygon',                              'NCIT:C73492';
        % ---- unit ([fraction value kind]: a part of a whole, in om:one)
        'one',                                  'om:one'};
end
if nargin == 0
    t = rows;
    return;
end
k = find(strcmp(rows(:, 1), name), 1);
if isempty(k)
    error('ndi:migrate:stimulusSettingTerm:unknown', ...
        'stimulusSettingTerm: no registered stimulus setting term ''%s''.', name);
end
t = struct('node', rows{k, 2}, 'name', rows{k, 1});
end
