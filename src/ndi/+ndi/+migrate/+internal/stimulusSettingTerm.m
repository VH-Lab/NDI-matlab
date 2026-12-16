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
%   PENDING = ndi.migrate.internal.stimulusSettingTerm('-pending') returns
%   the terms DECIDED AFTER THE TABLE ABOVE, an n x 3 cell {name, node,
%   decision}: terms the team decided (name, and the definition in the
%   decision line) that did-schema has since registered as
%   EMPTY:0000559-0000571, their nodes now filled in here. T
%   = stimulusSettingTerm(NAME) returns such a term as {node, name} with
%   the node from this table, or else the node the term registry in use
%   holds for its name (ndi.migrate.internal.registryNode), '' where it holds
%   none (did-schema main before the terms are registered). A recipe writes a
%   setting only when its variable (and its value term) has a node, so a
%   row whose node is '' is still CARRIED (carry-201, [stimulus parameters
%   by a closed mapping]): filling its node in here (and moving the row to
%   the table above) is what turns the decided mapping on. The rows:
%     [animation and flicker values] (2026-12-07) and [animation and flicker
%       definitions] (2026-12-11): T25 "animation type" and its value
%       "drifting motion" (code 4), T26 "flicker type" and its values
%       "pattern-background flicker" (0), "reversed pattern-background
%       flicker" (1), "counterphase flicker" (2). "fixed on-duration flash"
%       (code 5) waits under [corpora first], so code 5 stays carried.
%     [aperture shape split three ways] (2026-12-07) and [aperture alignment
%       definitions] (2026-12-11): "aperture alignment" with "screen-aligned"
%       and "orientation-aligned" ("grating-aligned", renamed), and the
%       logical "central region removed". "orthogonal to orientation" is
%       minted only when used (no corpus stimulus has code 4 or 5) and
%       "Gaussian window" has no decided definition, so codes 4, 5 and 8
%       stay carried.
%     [B line offset and depth offset terms] (2026-12-04) and [offset terms
%       minted and color range unit] (2026-12-11): T72 "line stimulus offset
%       from receptive field center", T73 "stereoscopic depth offset from
%       screen plane", and the unit "fraction of the low-to-high color
%       range" ([display region and color rows], 2026-12-07).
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
%   The rows still open in #89 are not here: T45 and its value and the six
%   glider values. T25, T26, T27's alignment and
%   central-region variables, T72, T73 and the unit "fraction of the
%   low-to-high color range" are decided and PENDING (above).

persistent rows pending
if isempty(pending)
    % {name, node, decision}: see PENDING in the help. Nodes filled in
    % from did-schema's term registry (main and claude/flat-switch-complete
    % register EMPTY:0000559-0000571 under these names)
    pending = {
        'animation type',                       'EMPTY:0000559', 'animation and flicker definitions';
        'drifting motion',                      'EMPTY:0000560', 'animation and flicker definitions';
        'flicker type',                         'EMPTY:0000561', 'animation and flicker definitions';
        'pattern-background flicker',           'EMPTY:0000562', 'animation and flicker values';
        'reversed pattern-background flicker',  'EMPTY:0000563', 'animation and flicker values';
        'counterphase flicker',                 'EMPTY:0000564', 'animation and flicker definitions';
        'aperture alignment',                   'EMPTY:0000565', 'aperture alignment definitions';
        'screen-aligned',                       'EMPTY:0000566', 'aperture alignment definitions';
        'orientation-aligned',                  'EMPTY:0000567', 'aperture alignment definitions';
        'central region removed',               'EMPTY:0000568', 'aperture alignment definitions';
        'line stimulus offset from receptive field center', 'EMPTY:0000569', 'offset terms minted and color range unit';
        'stereoscopic depth offset from screen plane',      'EMPTY:0000570', 'offset terms minted and color range unit';
        'fraction of the low-to-high color range',          'EMPTY:0000571', 'offset terms minted and color range unit'};
end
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
        'stimulus aperture shape',              'EMPTY:0000503';   % T27, [aperture shape split three ways]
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
        'surround color',                       'EMPTY:0000590';   % T59 (empty-ontology #66)
        'center onset lag',                     'EMPTY:0000532';
        'center offset lag',                    'EMPTY:0000533';
        'surround onset lag',                   'EMPTY:0000534';
        'surround offset lag',                  'EMPTY:0000535';
        'polygon figure type',                  'EMPTY:0000536';
        'polygon figure points',                'EMPTY:0000537';
        'figure offset',                        'EMPTY:0000538';
        'figure offset across orientation',     'EMPTY:0000539';
        'removed figure points',                'EMPTY:0000540';
        'foreground color',                     'EMPTY:0000591';   % T64 (empty-ontology #66)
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
        'Oval',                                 'NCIT:C48345';   % [aperture shape split three ways]
        'Polygon',                              'NCIT:C73492';
        % ---- unit ([fraction value kind]: a part of a whole, in om:one)
        'one',                                  'om:one'};
end
if nargin == 0
    t = rows;
    return;
end
if strcmp(name, '-pending')
    t = pending;
    for k = 1:size(t, 1)
        if isempty(t{k, 2})
            t{k, 2} = ndi.migrate.internal.registryNode(t{k, 1});
        end
    end
    return;
end
k = find(strcmp(rows(:, 1), name), 1);
if ~isempty(k)
    t = struct('node', rows{k, 2}, 'name', rows{k, 1});
    return;
end
k = find(strcmp(pending(:, 1), name), 1);
if isempty(k)
    error('ndi:migrate:stimulusSettingTerm:unknown', ...
        'stimulusSettingTerm: no registered stimulus setting term ''%s''.', name);
end
node = pending{k, 2};
if isempty(node)
    % the node the term registry in use holds for it ('' where it holds
    % none, e.g. did-schema main before EMPTY:0000559-0000571)
    node = ndi.migrate.internal.registryNode(pending{k, 1});
end
t = struct('node', node, 'name', pending{k, 1});
end
