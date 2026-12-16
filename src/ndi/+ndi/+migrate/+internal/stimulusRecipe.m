function recipe = stimulusRecipe(parameters, kind)
%STIMULUSRECIPE The stimulus RECIPE one NewStim parameter set describes, for
%   EVERY stimulus kind the second pass recognises, as the term and parameter
%   entries of a V_eta `method` document.
%
%   RECIPE = ndi.migrate.internal.stimulusRecipe(PARAMETERS, KIND) maps ONE
%   stimulus_presentation `stimuli(i).parameters` struct, whose NewStim class
%   the caller recognised as KIND (stimulusPresentationToItem newStimKind), to
%
%       recipe.term        the stimulus kind: a term {node, name}, or a name
%                          (a label) when the term registry carries none
%       recipe.parameters  struct array {variable, unit, form, value}:
%                          variable a registered term struct {node, name}
%                          (never a bare name); unit a term struct or a
%                          name; form 'quantity' (numeric scalar, in unit),
%                          'matrix' (numeric array, in unit), 'count'
%                          (integer), 'term' (a term struct), 'logical'
%                          (true / false) or 'text'
%       recipe.carried     struct array {field, value}: the v1 keys the
%                          kind's decided table does not map to a registered
%                          term (see CARRIED below), each with its v1 value
%                          unchanged
%
%   THE DECISION. Decided by Jess Haley, 2026-10-21 [non-grating stimuli as
%   methods] (did-schema V_eta_method_plan.md, last line): "a visual stimulus
%   that is not a grating (sparse noise / reverse correlation, other noise,
%   disparity, flashed bars, shape movies) migrates the same way as a
%   grating: one `method` document per distinct stimulus, its term naming the
%   stimulus kind and every v1 parameter an entry, a parameter with no
%   ontology term taking a label as its variable. No new class."
%
%   KINDS
%     'grating', 'blank'     ndi.migrate.internal.gratingRecipe, then every key
%                            it does not read as an entry ([unread stimulus
%                            parameters are method parameters], see
%                            gratingOrBlank below)
%     'stochasticgridstim'   term 'dense noise'         (NewStim verifystochasticgridstim)
%     'blinkingstim'         term 'grid square flash'   (@blinkingstim verify;
%                            [stimulus kinds defined]: its order, random or
%                            sequential, is the `presentation order` parameter)
%     'shapemoviestim'       term 'shape movie'         (verifyshapemoviestim)
%     'periodicstim_bars'    term 'uniform luminance field' (periodicstim
%                            imageType 0: "field (single luminance across
%                            field)"; the bar is the window: windowShape, rect)
%     'periodicstim_other'   term 'periodic visual stimulus' (imageType not 0/1/2)
%     'centersurroundstim'   term 'centre-surround spot'   (verifycentersurroundstim)
%     'glidergridstim'       term 'glider noise'           (verifyglidergridstim)
%     'polygonstim'          term 'polygon'                (polygonstim verifylightbarstim)
%     'hartley_generator'    term 'Hartley stimulus'; the caller passes ONLY
%                            the generator keys the shared Hartley basis does
%                            not read, and uses the entries as the inline
%                            method parameters of the presentation's
%                            manipulation ([Hartley settings on the inline
%                            method], Jess Haley, 2026-10-30; see
%                            stimulusPresentationToItem)
%     'wavsound'             term 'sound stimulus'     (@wavsound WSparams)
%     'imageseq'             term 'image sequence'     (@imageseq ISparams)
%     'flashimageseqstim'    term 'flashed image sequence' (@flashimageseqstim)
%     'imagebufferstim'      term 'buffered image sequence' (@imagebufferstim)
%     'quicktimestim'        term 'movie'              (@quicktimestim QTSparams)
%     'combinemoviestim'     term 'combined movie'     (@combinemoviestim CMp)
%     'rcgratingstim'        term 'reverse-correlation grating' (@rcgratingstim
%                            RCGp): its own settings and the three lists, and
%                            the base grating's settings (`baseps`), each
%                            variable prefixed 'base grating ' so no variable
%                            repeats
%   (the last seven: [stimulus kinds extend to any recipe], [image and movie
%   stimuli as one method], [rcgrating follows Hartley without enumeration],
%   Jess Haley, 2026-11-30, did-schema did_v2_go_forward_class_audit.md;
%   every file name is a `text` entry)
%   Any other KIND is an error: the caller refuses it before asking.
%
%   TERMS. No stimulus-kind term is in the term registry
%   (did-schema V_eta_term_registry.json, 2026-10-21), so every KIND's term is
%   a LABEL ({name}, no node), as the method plan's own grating example is
%   (except the flashed bar, EMPTY:0000366). [one grating kind] and
%   [stimulus kinds defined] (Jess Haley, 2026-12-11) decide five of them as
%   new EMPTY terms: "grating", "grid square flash", "dense noise", "shape
%   movie" and "blank screen"; they are written by name until minted. The
%   other kind labels are not decided.
%   UNITS are registered terms {node, name} (om:degree included, since
%   VH-Lab/NDI-matlab#1399); "cycles per degree" is the one unit written by
%   name (staged in the registry with no node; [Hartley gratings and
%   spatial frequency units] makes it a new EMPTY unit).
%   THE SETTINGS are registered terms, by a fixed table per kind
%   ([stimulus parameters by a closed mapping] and the decision lines that
%   name STIMULUS_PARAMETER_TERMS.md, Jess Haley, 2026-12-04 and 2026-12-07,
%   did-schema did_v2_go_forward_class_audit.md; built in did-schema
%   c3f23aef and empty-ontology 98137676; this builds the NDI-matlab part
%   of Waltham-Data-Science/did-schema#89). Each variable, and each value
%   that is a term, is a {node, name} struct from
%   ndi.migrate.internal.stimulusSettingTerm:
%     - a NewStim number code is written as the value term of that code
%       ([stimulus parameter terms batch 2] V2): imageType (T24 spatial
%       waveform), blinkingstim `random` and rcgratingstim `order` (T38),
%       glidergridstim `correlator_sign` (T44), polygonstim `shape` (T65);
%       a code no decision names is carried;
%     - rcgratingstim `test` is a `logical` (T54);
%     - periodicstim `nSmoothPixels` is the fraction (n + 1) / 255 of one
%       spatial cycle in om:one, n kept as the source (T21); `barWidth` is
%       in om:one (T28);
%     - blinkingstim `bgpause` is T40, or with fps < 0 its two seconds are
%       T49 and T40;
%     - polygonstim `units` is no entry when an offset carries its unit;
%     - the colour depth written beside a colour is wikidata:Q690110 (T12).
%   STILL OPEN in #89, so CARRIED (below): animType (T25), flickerType
%   (T26), windowShape (T27: its alignment and central-region variables are
%   open), correlator_version (T45), `lineoffset` (T72), shapemoviestim
%   `disparity` (T73). `correlator` keeps its number under T43 (its six
%   value terms are open); the unit "fraction of the low-to-high color
%   range" is open, so periodicstim and imagebufferstim `background`, a
%   one-number `backdrop` and `barColor` keep their number with no unit
%   (their variables are registered).
%   DECIDED TO BE CARRIED ([stimulus parameter terms batch 1] T3, batch 2
%   V3 and V4, [a blank's angle carried with its grid keys], [B stimulus
%   labels mapped] U2, [animation and flicker values]): `fixedDur`, a
%   blank's grid keys and `angle`, `xposition` / `yposition`, the
%   sentinels, an rcgratingstim's base grating (`baseps`, whole), a Hartley
%   stimulus with no enumeration (every key), and every field no row names.
%
%   CARRIED. Decided by Jess Haley, 2026-12-04 [stimulus parameters by a
%   closed mapping] (did-schema did_v2_go_forward_class_audit.md): "a v1
%   field outside the table is not written as a variable but kept on the
%   stimulus as a carried v1 field and counted, so nothing is lost and no
%   unregistered name is written". The mechanism is [one-field carry in the
%   migration report] (Jess Haley, 2026-11-19, did-schema
%   did_v2_standing_wiring_plan.md): the caller
%   (ndi.migrate.internal.stimulusPresentationToItem, then
%   ndi.migrate.local) lists each recipe.carried key in the run's migration
%   report's carried fields, as the field 'stimuli.parameters.<key>' of the
%   method document (or, for a Hartley generator key, of the presentation's
%   manipulation), citing carry register row carry-201 (scope field, kind
%   needs_mapping). A key is carried when no row names it, when its row's
%   variable is still a label (an open row, a sentinel, a second Ordinal
%   Position), or when its value is one the row's decision does not cover
%   (a code no decision names, a yes/no setting that is not 0 or 1, a value
%   that is neither text nor numeric). A `dispprefs` pair other than
%   BGpretime / BGposttime is carried as 'dispprefs.<name>'; a `dispprefs`
%   that is not a {name, value, ...} list with distinct text names is
%   carried whole. ndi.migrate.internal.restoreCarriedFields puts them back.
%   Registered units:
%     NCIT:C75765 Arbitrary Unit  the unit of every colour (AMENDMENT 4), with
%                                 a separate colour depth count of 8 (NewStim
%                                 colours are 0..255)
%     om:hertz, om:second-Time, om:pixel, EMPTY:0000260 (frame), om:one  units
%
%   EVERY v1 PARAMETER IS AN ENTRY OR CARRIED. A field a row maps is an
%   entry, its variable a registered term; any other is carried (CARRIED
%   above). `dispprefs` (NewStim's {name, value, ...} display preferences)
%   is read pair by pair. Two fields are neither: `isblank` (0 here; a blank
%   is its own kind) and an empty value (absent is not 0).
%
%   ARRAYS (AMENDMENT 4: one matrix is ONE value). jsondecode reads a flat
%   JSON array as a column, so a vector is written as a 1 x n row, except
%   `randState`, which MATLAB's legacy rand('state') holds as a 35 x 1 column.
%   A flat palette of 3 numbers is one colour, 1 x 3; an n x 3 palette keeps
%   its shape.
%
%   Pure: no database, no schema. stimulusMethod turns a recipe into the
%   document. Two recipes are the same stimulus exactly when isequal says so
%   (the carried keys included, so two stimuli that differ only in a carried
%   key stay two methods, each with its own carried fields).
%
%   See also ndi.migrate.internal.gratingRecipe,
%   ndi.migrate.internal.stimulusMethod,
%   ndi.migrate.internal.stimulusPresentationToItem.

arguments
    parameters (1,1) struct
    kind (1,:) char
end

switch kind
    case {'grating', 'blank'}
        recipe = gratingOrBlank(parameters, kind);
        return;
    case 'stochasticgridstim'
        term = ndi.migrate.internal.stimulusKindTerm('dense noise');
        rows = [gridRows(); {'values', T('grid color set'), AU, 'palette'; ...
                              'dist', T('grid color weights'), '', 'row'; ...
                              'angle', T('grid rotation'), DEGREE, ''}];
    case 'blinkingstim'
        % Decided by Jess Haley, 2026-12-11 [stimulus kinds defined] (1):
        % "`blinkingstim` is one kind "grid square flash" ...; its order
        % stays the `presentation order` parameter, and "sparse noise" and
        % "sequential grid flash" are not minted as kinds" (it was 'sparse
        % noise' when `random` is 1, else 'sequential grid flash')
        term = ndi.migrate.internal.stimulusKindTerm('grid square flash');
        [bgVariable, bgUnit, bgShape] = bgpauseRow(parameters);
        rows = [gridRows(); {'value', T('flashed square color'), AU, 'row'; ...
                              'random', T('presentation order'), '', orderCodes(); ...
                              'repeat', T('repetition count'), '', 'count'; ...
                              'bgpause', bgVariable, bgUnit, bgShape}];
    case 'shapemoviestim'
        % `angle` is the swept bar's orientation ([B stimulus labels mapped]
        % U1); `disparity` is T73 "stereoscopic depth offset from screen
        % plane", in cm ([B line offset and depth offset terms], [offset
        % terms minted and color range unit]; only on this kind: B's 473
        % disparity values are all on shapemoviestims, the writer the line
        % names), a decided term PENDING its node, so carried until minted
        term = ndi.migrate.internal.stimulusKindTerm('shape movie');
        rows = {'rect', T('stimulus rectangle'), PIXEL, 'row'; ...
                 'BG', T('stimulus background color'), AU, 'row'; ...
                 'scale', T('virtual pixel scale'), '', ''; ...
                 'fps', T('frame rate'), HERTZ, ''; ...
                 'N', T('Number of Frames'), '', 'count'; ...
                 'isi', T('interstimulus interval'), SECOND, ''; ...
                 'angle', T('Orientation'), DEGREE, ''; ...
                 'disparity', T('stereoscopic depth offset from screen plane'), CENTIMETRE, ''};
    case 'periodicstim_bars'
        % Decided by Jess Haley, 2026-10-22 [flashed bar]: imageType 0 drawn
        % in a NARROW oriented rectangle (windowShape 2, short side <= 50 px)
        % is a "flashed bar"; light vs dark stays the flickerType parameter.
        % Anything else keeps "uniform luminance field" (the caller counts it).
        term = 'uniform luminance field';
        if isNarrowRectangle(parameters)
            term = FLASHED_BAR;   % EMPTY:0000366 (did-schema registry, dad8567)
        end
        rows = periodicRows(parameters);
    case 'hartleystim'
        % Decided by Jess Haley, 2026-10-22 [Hartley without enumeration]: a
        % hartleystim with no hartley_calc enumeration is one method, term
        % "Hartley stimulus", its raw v1 parameters as entries.
        term = 'Hartley stimulus';
        rows = cell(0, 4);
    case 'periodicstim_other'
        term = 'periodic visual stimulus';
        rows = periodicRows(parameters);
    case 'centersurroundstim'
        % VH-Lab/vhlab-NewStim-matlab @centersurroundstim (centersurroundstim.m
        % help, loadstim.m): a circular spot with an optional surround, drawn
        % in pixels; colours 0..255; lags and duration in seconds. Two
        % sentinels the writer reads (loadstim): surrradius < 0 is "no
        % surround" (hasSurround = surrradius >= 0), and lagoff / surrlagoff
        % <= 0 is "never" (the spot stays on to the end). A sentinel keeps
        % its v1 number but takes no unit and says so in its variable, as a
        % fractional pixSize does (centreSurroundSentinels below).
        % `FGs` is T59 "surround color" (EMPTY:0000590), defined as T58
        % "center color" is, the color at full contrast ([center-surround
        % and polygon rows]).
        term = 'centre-surround spot';
        rows = {'center', T('stimulus center position'), PIXEL, 'row'; ...
                'radius', T('center radius'), PIXEL, ''; ...
                'surrradius', T('surround radius'), PIXEL, ''; ...
                'BG', T('stimulus background color'), AU, 'row'; ...
                'FGc', T('center color'), AU, 'row'; ...
                'FGs', T('surround color'), AU, 'row'; ...
                'contrast', T('Contrast'), '', ''; ...
                'lagon', T('center onset lag'), SECOND, ''; ...
                'lagoff', T('center offset lag'), SECOND, ''; ...
                'surrlagon', T('surround onset lag'), SECOND, ''; ...
                'surrlagoff', T('surround offset lag'), SECOND, ''; ...
                'stimduration', T('Duration'), SECOND, ''};
        rows = centreSurroundSentinels(parameters, rows);
    case 'glidergridstim'
        % VH-Lab/vhlab-NewStim-matlab @glidergridstim (glidergridstim.m help):
        % a grid of squares coloured FG1 (grid value -1) or FG2 (grid value
        % 1) with a glider correlation; the grid rows a stochasticgridstim
        % shares (rect, BG, pixSize, N, fps, randState) take its variables.
        % `correlator` keeps its number: its six value terms are still open
        % in #89; `correlator_version` is carried (row T45 is open).
        term = 'glider noise';
        rows = [gridRows(); {'FG1', T('glider grid color for value -1'), AU, 'row'; ...
                              'FG2', T('glider grid color for value +1'), AU, 'row'; ...
                              'correlator', T('glider correlator'), '', 'count'; ...
                              'correlator_sign', T('glider correlator sign'), '', ...
                                  codes({-1, 'negative correlation'; 1, 'positive correlation'}); ...
                              'correlator_version', 'correlator version', '', 'count'; ...
                              'angle', T('grid rotation'), DEGREE, ''}];
    case 'polygonstim'
        % VH-Lab/vhlab-NewStim-matlab @polygonstim (polygonstim.m help,
        % loadstim.m drawpoly): a rectangle (shape 0) or polygon (shape 1) on
        % a background. `points` and `remove` are drawn in pixels whatever
        % `units` says; `offsetxy` and `offsettheta` are in degrees of visual
        % angle when units is 0 and in pixels when it is 1 (drawpoly).
        % [center-surround and polygon rows]: `units` is not its own entry
        % (T69 is not minted); the offsets' unit says it, units 0 for
        % degrees and 1 for pixels (see polygonUnitsCarried). `foreground`
        % is T64 "foreground color" (EMPTY:0000591), the color at full
        % contrast, as T58.
        term = 'polygon';
        offsetUnit = PIXEL;
        u = numberOf(parameters, 'units');
        if ~isempty(u) && u == 0
            offsetUnit = DEGREE;
        end
        rows = {'rect', T('stimulus rectangle'), PIXEL, 'row'; ...
                'shape', T('polygon figure type'), '', ...
                    codes({0, 'Rectangle'; 1, 'Polygon'}); ...
                'points', T('polygon figure points'), PIXEL, 'row'; ...
                'distance', T('viewing distance'), CENTIMETRE, ''; ...
                'orientation', T('Orientation'), DEGREE, ''; ...
                'units', 'offset units', '', 'count'; ...
                'offsetxy', T('figure offset'), offsetUnit, 'row'; ...
                'offsettheta', T('figure offset across orientation'), offsetUnit, ''; ...
                'howlong', T('Duration'), SECOND, ''; ...
                'backdrop', T('stimulus backdrop color'), AU, 'row'; ...
                'background', T('stimulus background color'), AU, 'row'; ...
                'foreground', T('foreground color'), AU, 'row'; ...
                'contrast', T('Contrast'), '', ''; ...
                'remove', T('removed figure points'), PIXEL, 'row'; ...
                'smooth', T('image smoothing width'), PIXEL, ''};
        if ~polygonUnitsCarried(parameters)
            parameters = rmfield(parameters, 'units');
        end
    case 'hartley_generator'
        % Decided by Jess Haley, 2026-10-30 [Hartley settings on the inline
        % method] (did-schema V_eta_go_forward_class_audit.md, G35): the
        % generator settings the shared basis does not read (randState, rect,
        % distance, chromhigh, reps, ...) are the presentation manipulation's
        % own inline method parameters. NewStim hartleystim shares
        % periodicstim's display keys (rect, distance, chromhigh, chromlow,
        % background, backdrop, windowShape), so they take the same
        % variables; `reps` is its repetition count.
        term = 'Hartley stimulus';
        rows = [periodicRows(parameters); {'reps', T('repetition count'), '', 'count'; ...
                                 'randState', 'Random Seed', '', 'column'}];
    case 'wavsound'
        % Decided by Jess Haley, 2026-11-30 [stimulus kinds extend to any
        % recipe]: NewStim @wavsound becomes a method, its settings as
        % entries and the sound file's name a `text` entry (T12).
        % @wavsound/wavsound.m: filename, background (the colour behind the
        % sound's blank screen, clut_bg in loadstim), dispprefs.
        term = 'sound stimulus';
        rows = {'filename', T('File name'), '', 'text'; ...
                'background', T('stimulus background color'), AU, 'row'};
    case 'imageseq'
        % Decided by Jess Haley, 2026-11-30 [image and movie stimuli as one
        % method]: settings as entries, file names as `text` entries.
        % @imageseq/imageseq.m help and setparameters default_p.
        term = 'image sequence';
        rows = {'rect', T('stimulus rectangle'), PIXEL, 'row'; ...
                'BG', T('stimulus background color'), AU, 'row'; ...
                'dirname', T('Directory name'), '', 'text'; ...
                'fps', T('frame rate'), HERTZ, ''; ...
                'number_of_images', T('image count'), '', 'count'};
    case 'flashimageseqstim'
        % [image and movie stimuli as one method]; @flashimageseqstim help:
        % onsets, durations and repeat_interval in seconds, intensity 0..1
        % (a multiplier of the image)
        term = 'flashed image sequence';
        rows = {'repeat', T('repetition count'), '', 'count'; ...
                'repeat_interval', T('pause between repetitions'), SECOND, ''; ...
                'BG', T('stimulus background color'), AU, 'row'; ...
                'dirname', T('Directory name'), '', 'text'; ...
                'onsets', T('onset time'), SECOND, 'row'; ...
                'durations', T('element duration'), SECOND, 'row'; ...
                'rect', T('stimulus rectangle'), PIXEL, 'row'; ...
                'intensity', T('image intensity factor'), '', ''};
    case 'imagebufferstim'
        % [image and movie stimuli as one method]; @imagebufferstim help:
        % angle in degrees, pause / blankpause in milliseconds, seed the
        % random permutation's seed, dir / prefix the image files' directory
        % and file-name stem; chromhigh / chromlow 0..255 RGB. A field the
        % help gives no unit for (distance, fixedDur) is carried.
        % `background` and a one-number `backdrop` take the unit "fraction of
        % the low-to-high color range" ([display region and color rows],
        % [offset terms minted and color range unit]), the number as
        % written; the unit is PENDING its node, so until it is minted they
        % are written with no unit, as before.
        term = 'buffered image sequence';
        rows = {'chromhigh', T('pattern high color'), AU, 'row'; ...
                'chromlow', T('pattern low color'), AU, 'row'; ...
                'rect', T('stimulus rectangle'), PIXEL, 'row'; ...
                'angle', T('Orientation'), DEGREE, ''; ...
                'contrast', T('Contrast'), '', ''; ...
                'background', T('stimulus background color'), FRACTION_RANGE, ''; ...
                'backdrop', T('stimulus backdrop color'), FRACTION_RANGE, ''; ...
                'loops', T('motion reversal count'), '', 'count'; ...
                'nCycles', T('temporal cycle count'), '', 'count'; ...
                'imgnumber', T('image count'), '', 'count'; ...
                'buffer', T('image buffer size'), '', 'count'; ...
                'pause', T('element duration'), MILLISECOND, ''; ...
                'blankpause', T('blank duration between images'), MILLISECOND, ''; ...
                'seed', SEED, '', 'count'; ...
                'dir', T('Directory name'), '', 'text'; ...
                'prefix', T('File name'), '', 'text'};
    case 'quicktimestim'
        % [image and movie stimuli as one method]; @quicktimestim help
        term = 'movie';
        rows = {'filename', T('File name'), '', 'text'; ...
                'rect', T('stimulus rectangle'), PIXEL, 'row'; ...
                'background', T('stimulus background color'), AU, 'row'};
    case 'combinemoviestim'
        % [image and movie stimuli as one method]; @combinemoviestim: CMp is
        % {script, dispprefs}; `script` (the stimscript whose movies it
        % combines) is written as whatever v1 holds, its v1 name the
        % variable (EVERY v1 PARAMETER IS AN ENTRY).
        term = 'combined movie';
        rows = cell(0, 4);
    case 'rcgratingstim'
        % Decided by Jess Haley, 2026-11-30 [rcgrating follows Hartley
        % without enumeration]: one method, the base grating's settings and
        % the three lists as entries. @rcgratingstim help and setparameters
        % default_p: dur and pausebetweenreps in seconds; orientations in
        % degrees; spatialphases in radians (default 0:pi/4:2*pi-pi/4);
        % order 0/1 (sequential / random). `dur` is how long each grating
        % is shown ([sequence timing and image rows]: T49 element
        % duration); `test` is a `logical` ([a yes/no setting is logical, a
        % version is a term]).
        term = 'reverse-correlation grating';
        % The base grating (`baseps`) has no row, so it is carried whole
        % under carry-201 ([stimulus parameter terms batch 2] V4).
        rows = {'reps', T('repetition count'), '', 'count'; ...
                'order', T('presentation order'), '', orderCodes(); ...
                'pausebetweenreps', T('pause between repetitions'), SECOND, ''; ...
                'dur', T('element duration'), SECOND, ''; ...
                'orientations', T('Orientation'), DEGREE, 'row'; ...
                'spatialfrequencies', T('Spatial Frequency'), ndi.migrate.internal.spatialFrequencyUnit('cycles per degree'), 'row'; ...
                'spatialphases', T('spatial phase'), RADIAN, 'row'; ...
                'randState', 'Random Seed', '', 'column'; ...
                'test', T('single-element test mode'), '', logicalSetting()};
    otherwise
        error('ndi:migrate:stimulusRecipe:kind', ...
            'stimulusRecipe: no recipe for stimulus kind ''%s''.', kind);
end

[entries, carried] = recipeEntries(parameters, rows);
recipe = struct('term', term, 'parameters', entries, 'carried', carried);
end

% ===================== a grating or a blank ===============================

function recipe = gratingOrBlank(parameters, kind)
%GRATINGORBLANK gratingRecipe's term and entries, then every parameter key
%   gratingRecipe does not read as one more entry. Decided by Jess Haley,
%   2026-10-27 [unread stimulus parameters are method parameters] ("Q6 yes",
%   did-schema V_eta_go_forward_class_audit.md): "a v1 stimulus_presentation
%   `parameters` key that no recipe reads becomes a `method` parameter entry,
%   with a label as its variable when no term fits ([non-grating stimuli as
%   methods])"; since [stimulus parameters by a closed mapping] (Jess
%   Haley, 2026-12-04) a key no row maps to a registered term is carried
%   instead (carry-201). The unread keys go through the same rows every other kind
%   uses: a grating is a periodicstim (imageType 1 or 2), so periodicstim's
%   rows (the variables periodicstim_other already writes). A blank keeps
%   only what was shown, its background colour (`BG`), screen area (`rect`)
%   and frame rate (`fps`), through the grid class's rows; the grid-only
%   keys it inherited (`N`, `dist`, `pixSize`, `values`) and its `angle`
%   are carried ([stimulus parameter terms batch 1] (T3), [a
%   blank's angle carried with its grid keys], Jess Haley, 2026-12-04 and
%   2026-12-07). `randState` takes the registered Random Seed in both, as
%   on every other kind. The blank flag itself is the kind (term 'blank
%   screen'), not an entry, as before.
recipe = ndi.migrate.internal.gratingRecipe(parameters, kind);
entries = emptyEntries();
for k = 1:numel(recipe.parameters)
    g = recipe.parameters(k);
    entries(end+1) = entry(g.variable, g.unit, g.form, g.value); %#ok<AGROW>
end
% A blank: gratingRecipe reads none of its keys (its term is 'blank
% screen', with no parameters), so only the blank flag is skipped; before
% #89 the grating keys were skipped here too, and a blank's `angle` (119
% blanks in 20211116 and Soph) was written nowhere
read = {'isblank', 'is_blank', 'blank'};
if strcmp(kind, 'grating')
    read = [gratingReads(), read];
end
skip = intersect(fieldnames(parameters), read);
unread = parameters;
if ~isempty(skip)
    unread = rmfield(parameters, skip);
end
if strcmp(kind, 'grating')
    rows = [periodicRows(parameters); seedRow()];
else
    g = gridRows();
    rows = [g(ismember(g(:, 1), {'rect', 'BG', 'fps'}), :); seedRow()];
end
[more, carried] = recipeEntries(unread, rows);
recipe.parameters = [entries, more];
recipe.carried = carried;
end

function names = gratingReads()
% The keys ndi.migrate.internal.gratingRecipe reads (orientation, spatial
% frequency, temporal frequency, contrast, waveform), every spelling; the
% same list stimulusPresentationToItem's unplacedPresentationFields holds.
names = {'angle', 'orientation', 'sFrequency', 'spatial_frequency', 'sf', ...
    'tFrequency', 'temporal_frequency', 'tf', 'contrast', 'imageType'};
end

function t = seedRow()
t = {'randState', 'Random Seed', '', 'column'};
end

% ===================== every parameter an entry, or carried ===============

function [entries, carried] = recipeEntries(parameters, rows)
%RECIPEENTRIES Every field of PARAMETERS as an entry whose variable is a
%   registered term, by ROWS where a row maps it; every other field, and
%   every value a row's decision does not cover, CARRIED (see CARRIED in
%   the help above): CARRIED is a struct array {field, value}, FIELD the v1
%   key (a `dispprefs` pair as 'dispprefs.<name>') and VALUE the v1 value,
%   unchanged. Carry register row carry-201.
entries = emptyEntries();
carried = emptyCarried();
names = fieldnames(parameters);
hasColour = false;
for i = 1:numel(names)
    f = names{i};
    v = parameters.(f);
    if strcmp(f, 'isblank') || isempty(v)
        continue;
    end
    if strcmp(f, 'dispprefs')
        [entries, carried] = addDispprefs(entries, carried, v);
        continue;
    end
    row = find(strcmp(rows(:, 1), f), 1);
    if isempty(row)
        % carry-201: a field the kind's decided table does not map
        carried = carry(carried, f, v);
        continue;
    end
    [variable, unit, shape] = rows{row, 2:4};
    if strcmp(f, 'backdrop') && numel(v) > 1 && isstruct(unit) ...
            && strcmp(unit.name, 'fraction of the low-to-high color range')
        % [display region and color rows]: the fraction unit is a
        % one-number periodicstim / imagebufferstim backdrop's; an [r g b]
        % one keeps no unit, as before
        unit = '';
    end
    if strcmp(f, 'randState')
        variable = SEED;
    end
    if strcmp(f, 'pixSize') && isnumeric(v) && any(v(:) < 1)
        % NewStim: a pixSize below 1 is a fraction of `rect`, not pixels. A
        % sentinel, carried ([stimulus parameter terms batch 2] V3; carry-201)
        carried = carry(carried, f, v);
        continue;
    end
    if ~isTerm(variable)
        % a row still open in #89, a sentinel or a second Ordinal Position:
        % its variable is a label, so the field is carried (carry-201)
        carried = carry(carried, f, v);
        continue;
    end
    if strcmp(f, 'sPhaseShift') && isnumeric(v) && isscalar(v)
        % [spatial phase in degrees] (did-schema V_eta_method_plan.md, relayed
        % as decided 2026-10-22): T14's canonical angle unit is the degree;
        % the v1 radians are the source
        e = entry(variable, DEGREE, 'quantity', double(v) * 180 / pi);
        % [numeric shape details] (1): the source's number as a number
        e.source_value = double(v);
        e.source_unit = RADIAN;
        entries(end+1) = e; %#ok<AGROW>
        continue;
    end
    if isstruct(shape)
        [entries, ok] = addSetting(entries, variable, unit, shape, v);
    else
        [entries, ok] = addTyped(entries, variable, unit, shape, v);
    end
    if ~ok
        carried = carry(carried, f, v);   % carry-201: a value no decision covers
    elseif isstruct(unit) && isequal(unit, AU)
        hasColour = true;
    end
end
if hasColour
    % row T12 "color depth" ([frame rate and color depth from Wikidata])
    entries(end+1) = entry(T('color depth'), '', 'count', 8);
end
end

function [entries, ok] = addSetting(entries, variable, unit, s, v)
%ADDSETTING A row whose shape is a struct: a value that is not written as
%   the number v1 holds (see codes, logicalSetting, profileFraction and
%   bgpauseRow below). OK is false for a value the decision does not cover:
%   the caller carries it (carry-201), so nothing is lost and no meaning is
%   guessed.
ok = false;
isNumber = (isnumeric(v) || islogical(v)) && isscalar(v);
switch s.kind
    case 'code'
        % [stimulus parameter terms batch 2] V2: a number code is written
        % as the registered value term of that code (a decided value term
        % still pending its node is not written: the field is carried)
        if isNumber
            k = find(s.codes == double(v), 1);
            if ~isempty(k) && isTerm(T(s.terms{k}))
                entries(end+1) = entry(variable, '', 'term', T(s.terms{k}));
                ok = true;
            end
        end
    case 'aperture'
        % [aperture shape split three ways] (Jess Haley, 2026-12-07) and
        % [aperture alignment definitions] (2026-12-11): periodicstim
        % `windowShape` is three values, the aperture's shape, its alignment
        % and whether its central region is removed; written only when the
        % code has a decided row and every term of it has its node
        if isNumber
            k = find(s.codes == double(v), 1);
            if ~isempty(k)
                shape = T(s.shapes{k});
                align = T('aperture alignment');
                alignValue = T(s.alignments{k});
                removed = T('central region removed');
                if all(cellfun(@isTerm, {shape, align, alignValue, removed}))
                    entries(end+1) = entry(variable, '', 'term', shape);
                    entries(end+1) = entry(align, '', 'term', alignValue);
                    entries(end+1) = entry(removed, '', 'logical', s.removed(k));
                    ok = true;
                end
            end
        end
    case 'logical'
        % [a yes/no setting is logical, a version is a term]
        if isNumber && any(double(v) == [0 1])
            entries(end+1) = entry(variable, '', 'logical', logical(v));
            ok = true;
        end
    case 'fraction255'
        % [distance, phase, smoothing and background time rows] (T21):
        % periodicstim smooths its 255-entry profile table of one spatial
        % cycle with a window of nSmoothPixels + 1 entries, so the width is
        % (nSmoothPixels + 1) / 255 of the cycle, in om:one ([fraction value
        % kind]); the written value is kept as the source
        if isNumber
            e = entry(variable, T('one'), 'quantity', (double(v) + 1) / 255);
            e.source_value = double(v);
            entries(end+1) = e;
            ok = true;
        end
    case 'bgpauseSeconds'
        % [grid noise and flashed-grid rows], [sequence timing and image
        % rows]: with fps < 0, @blinkingstim's bgpause(1) is how long each
        % frame is shown (T49 element duration) and bgpause(2) the pause
        % between frames (T40), both in seconds
        v = double(v(:)');
        entries(end+1) = entry(T('element duration'), SECOND, 'quantity', v(1));
        entries(end+1) = entry(T('inter-flash background duration'), SECOND, 'quantity', v(2));
        ok = true;
end
end

% ===================== tables =============================================

function tf = isNarrowRectangle(p)
%ISNARROWRECTANGLE windowShape 2 (NewStim "oriented rectangle") and a `rect`
%   [x1 y1 x2 y2] whose short side is at most 50 px.
tf = false;
ws = numberOf(p, 'windowShape');
if isempty(ws) || ws ~= 2
    return;
end
if ~isfield(p, 'rect') || ~isnumeric(p.rect) || numel(p.rect) ~= 4
    return;
end
r = double(p.rect(:)');
tf = min(abs(r(3) - r(1)), abs(r(4) - r(2))) <= 50;
end

function rows = centreSurroundSentinels(p, rows)
%CENTRESURROUNDSENTINELS The writer's sentinels (@centersurroundstim
%   loadstim.m): surrradius < 0 draws no surround; lagoff / surrlagoff <= 0
%   never turns that part off. The v1 number is kept; it takes no unit and
%   its variable names the meaning. A sentinel is carried (carry-201)
%   ([stimulus parameter terms batch 2] V3); a real value takes the row's
%   registered term.
sentinels = {'surrradius', @(v) v < 0, 'surround radius (below 0: no surround)'; ...
             'lagoff', @(v) v <= 0, 'centre offset lag (0 or below: never)'; ...
             'surrlagoff', @(v) v <= 0, 'surround offset lag (0 or below: never)'};
for k = 1:size(sentinels, 1)
    v = numberOf(p, sentinels{k, 1});
    if ~isempty(v) && isscalar(p.(sentinels{k, 1})) && sentinels{k, 2}(v)
        r = strcmp(rows(:, 1), sentinels{k, 1});
        rows(r, 2:3) = {sentinels{k, 3}, ''};
    end
end
end

function tf = polygonUnitsCarried(p)
%POLYGONUNITSCARRIED True when polygonstim's `units` must stay an entry.
%   [center-surround and polygon rows] (Jess Haley, 2026-12-07): "the
%   recipe stops writing `units` as its own entry, and the v1 rebuild sets
%   `units` to 0 for degrees and 1 for pixels from the offsets' unit". That
%   holds only when an offset is written with the unit `units` chose: units
%   0 or 1 and a numeric `offsetxy` or `offsettheta`. Otherwise (no offset
%   to carry the unit, or a `units` NewStim does not define) `units` keeps
%   its v1 value, carried (carry-201), so it is never lost.
tf = false;
if ~isfield(p, 'units') || isempty(p.units)
    return;   % nothing to drop
end
u = p.units;
tf = true;
if ~((isnumeric(u) || islogical(u)) && isscalar(u) && any(double(u) == [0 1]))
    return;
end
for f = {'offsetxy', 'offsettheta'}
    if isfield(p, f{1}) && isnumeric(p.(f{1})) && ~isempty(p.(f{1}))
        tf = false;
        return;
    end
end
end

function rows = ordinalPositionOnce(p, rows)
%ORDINALPOSITIONONCE B's `linenumber` and `stimnum` both map to Ordinal
%   Position NCIT:C46126 ([B stimulus labels mapped] U3). A method's
%   parameters may not repeat a variable, and no decision says which of the
%   two a stimulus holding both would keep, so in that case `stimnum` keeps
%   a label and is carried (no corpus stimulus holds both: B has `linenumber` on
%   17,260 stimuli and `stimnum` on 26,208, never together).
has = @(f) isfield(p, f) && ~isempty(p.(f));
if has('linenumber') && has('stimnum')
    rows(strcmp(rows(:, 1), 'stimnum'), 2) = {'stimulus number'};
end
end

function t = gridRows()
t = {'rect', T('stimulus rectangle'), PIXEL, 'row'; ...
     'BG', T('stimulus background color'), AU, 'row'; ...
     'pixSize', T('grid square size'), PIXEL, 'row'; ...
     'N', T('Number of Frames'), '', 'count'; ...
     'fps', T('frame rate'), HERTZ, ''; ...
     'randState', 'Random Seed', '', 'column'};
end

function t = periodicRows(p)
% NewStim periodicstim (verifyperiodicstim.m); colours chromhigh / chromlow
% are 0..255 RGB, so they take the arbitrary unit; `background`, a one-number
% `backdrop` and `barColor` are a 0..1 fraction from chromlow to chromhigh,
% in the unit "fraction of the low-to-high color range" ([display region
% and color rows]). DECIDED AND PENDING THEIR NODES (stimulusSettingTerm
% '-pending'), so CARRIED until minted (a variable or value term with no
% node is never written): animType (T25, [animation and flicker values],
% [animation and flicker definitions]; code 5 waits under [corpora
% first]), flickerType (T26), windowShape split three ways ([aperture shape
% split three ways], [aperture alignment definitions]: shape, alignment,
% central region removed; codes 4, 5, 8 and -1 have no minted value),
% lineoffset (T72, [offset terms minted and color range unit]), and the
% fraction unit (written with no unit until minted). `fixedDur` is carried
% in every case ([animation and flicker values]).
t = {'imageType', T('spatial waveform'), '', codes( ...
        {0, 'Uniform'; 1, 'square wave'; 2, 'sine wave'; 3, 'triangle wave'; ...
         4, 'inverse sawtooth wave'; 5, 'sawtooth wave'; 6, 'bar pattern profile'; ...
         7, 'edge profile'; 8, 'bump profile'}); ...
     'animType', T('animation type'), '', codes( ...
        {0, 'Uniform'; 1, 'square wave'; 2, 'sine wave'; 3, 'sawtooth wave'; ...
         4, 'drifting motion'}); ...
     'flickerType', T('flicker type'), '', codes( ...
        {0, 'pattern-background flicker'; 1, 'reversed pattern-background flicker'; ...
         2, 'counterphase flicker'}); ...
     'angle', T('Orientation'), DEGREE, ''; ...
     'chromhigh', T('pattern high color'), AU, 'row'; ...
     'chromlow', T('pattern low color'), AU, 'row'; ...
     'sFrequency', T('Spatial Frequency'), ndi.migrate.internal.spatialFrequencyUnit('cycles per degree'), ''; ...
     'sPhaseShift', T('spatial phase'), RADIAN, ''; ...
     'distance', T('viewing distance'), CENTIMETRE, ''; ...
     'tFrequency', T('Temporal Frequency'), HERTZ, ''; ...
     'barWidth', T('bar width'), T('one'), ''; ...
     'rect', T('stimulus rectangle'), PIXEL, 'row'; ...
     'nCycles', T('temporal cycle count'), '', 'count'; ...
     'contrast', T('Contrast'), '', ''; ...
     'background', T('stimulus background color'), FRACTION_RANGE, ''; ...
     'backdrop', T('stimulus backdrop color'), FRACTION_RANGE, ''; ...
     'barColor', T('bar color'), FRACTION_RANGE, ''; ...
     'nSmoothPixels', T('profile smoothing width'), '', profileFraction(); ...
     'fixedDur', 'fixed duration', FRAME, ''; ...   % display frames (NewStim loadstim: highVal(1:fixedDur))
     'windowShape', T('stimulus aperture shape'), '', apertureCodes(); ...
     'loops', T('motion reversal count'), '', 'count'; ...
     'lineoffset', T('line stimulus offset from receptive field center'), PIXEL, ''; ...
     'linenumber', T('Ordinal Position'), '', 'count'; ...
     'stimnum', T('Ordinal Position'), '', 'count'};
t = ordinalPositionOnce(p, t);
end

function s = codes(map)
%CODES A number-code row: MAP is {code, registered term name; ...}. A code
%   not in MAP is carried (carry-201).
s = struct('kind', 'code', 'codes', [map{:, 1}], 'terms', {map(:, 2)'});
end

function s = apertureCodes()
% [aperture shape split three ways]: code -> {shape, alignment, central
% region removed}, for the codes whose terms are decided and minted or
% pending: 0 rectangle, screen-aligned; 1 oval, screen-aligned; 2 rectangle,
% orientation-aligned; 3 oval, orientation-aligned; 6 / 7 the same with the
% central region removed ([aperture alignment definitions] renames
% "grating-aligned" "orientation-aligned"). Codes 4 and 5 (orthogonal to
% orientation, minted only when used), 8 (Gaussian window, no decided
% definition) and -1 are carried.
s = struct('kind', 'aperture', 'codes', [0 1 2 3 6 7], ...
    'shapes', {{'Rectangle', 'Oval', 'Rectangle', 'Oval', 'Rectangle', 'Oval'}}, ...
    'alignments', {{'screen-aligned', 'screen-aligned', 'orientation-aligned', ...
        'orientation-aligned', 'orientation-aligned', 'orientation-aligned'}}, ...
    'removed', logical([0 0 0 0 1 1]));
end

function s = orderCodes()
% T38 "presentation order": @blinkingstim `random` and @rcgratingstim
% `order`, 0 sequential and 1 random ([glider, order, figure and bar profile
% values])
s = codes({0, 'sequential order'; 1, 'Random'});
end

function s = logicalSetting()
s = struct('kind', 'logical');
end

function s = profileFraction()
s = struct('kind', 'fraction255');
end

function [variable, unit, shape] = bgpauseRow(p)
%BGPAUSEROW The row for @blinkingstim `bgpause` ([grid noise and
%   flashed-grid rows], [sequence timing and image rows]): with fps > 0 it
%   is the number of frames between flashes (T40 inter-flash background
%   duration); with fps < 0 it is 1 x 2, [how long each frame is shown,
%   the pause between frames] in seconds (T49 element duration, T40). Any
%   other case (fps 0 or absent, or fps < 0 with a bgpause that is not two
%   numbers) is not covered by a decision: a label, so the field is carried.
variable = 'background pause';
unit = bgpauseUnit(p);
shape = '';
fps = numberOf(p, 'fps');
if isempty(fps)
    return;
end
v = [];
if isfield(p, 'bgpause') && isnumeric(p.bgpause)
    v = p.bgpause;
end
if fps > 0
    variable = T('inter-flash background duration');
elseif fps < 0 && numel(v) == 2
    variable = T('inter-flash background duration');
    shape = struct('kind', 'bgpauseSeconds');
end
end

function u = bgpauseUnit(p)
% @blinkingstim: bgpause is in frames, or in seconds when fps < 0.
u = FRAME;
fps = numberOf(p, 'fps');
if ~isempty(fps) && fps < 0
    u = SECOND;
end
end

% ===================== registered terms ===================================

function t = T(name)
% A stimulus setting's registered term (ndi.migrate.internal.stimulusSettingTerm)
t = ndi.migrate.internal.stimulusSettingTerm(name);
end
function t = FLASHED_BAR
t = struct('node', 'EMPTY:0000366', 'name', 'flashed bar');
end
function t = CENTIMETRE
t = struct('node', 'om:centimetre', 'name', 'centimetre');
end
function t = DEGREE
t = struct('node', 'om:degree', 'name', 'degree');
end
function t = RADIAN
% NewStim periodicstim: "in radians where 2*pi is 1 cycle" (om:radian,
% did-schema term registry; recorded there as proposed)
t = struct('node', 'om:radian', 'name', 'radian');
end
function t = AU
t = struct('node', 'NCIT:C75765', 'name', 'Arbitrary Unit');
end
function t = SEED
t = struct('node', 'NCIT:C64220', 'name', 'Random Seed');
end
function t = HERTZ
t = struct('node', 'om:hertz', 'name', 'hertz');
end
function t = SECOND
t = struct('node', 'om:second-Time', 'name', 'second');
end
function t = MILLISECOND
t = struct('node', 'om:millisecond-Time', 'name', 'millisecond');
end
function t = PIXEL
t = struct('node', 'om:pixel', 'name', 'pixel');
end
function t = FRAME
t = struct('node', 'EMPTY:0000260', 'name', 'frame');
end
function t = FRACTION_RANGE
% "fraction of the low-to-high color range" ([display region and color
% rows]; parent NCIT:C25709, [offset terms minted and color range unit]),
% PENDING its node: see addTyped
t = T('fraction of the low-to-high color range');
end

% ===================== entries ============================================

function e = emptyEntries()
e = struct('variable', {}, 'unit', {}, 'form', {}, 'value', {}, ...
    'source_value', {}, 'source_unit', {});
end

function e = entry(variable, unit, form, value)
e = struct('variable', variable, 'unit', unit, 'form', form, 'value', value, ...
    'source_value', '', 'source_unit', []);
end

function c = emptyCarried()
c = struct('field', {}, 'value', {});
end

function c = carry(c, field, v)
% carry-201: the v1 key FIELD and its value V, unchanged
c(end+1) = struct('field', field, 'value', {v});
end

function tf = isTerm(variable)
% a registered term: a {node, name} struct with a node (a bare name is a label)
tf = isstruct(variable) && isscalar(variable) && isfield(variable, 'node') ...
    && ~isempty(variable.node);
end

function [entries, ok] = addTyped(entries, variable, unit, shape, v)
%ADDTYPED One entry from the value's form; OK false (nothing written) for a
%   value that is neither text nor numeric, which the caller carries.
ok = true;
if isstruct(unit) && ~isTerm(unit)
    % a decided unit still pending its node (the fraction of the
    % low-to-high color range): the number is written with no unit, as
    % before the decision, until the unit is minted
    unit = '';
end
if ischar(v) || (isstring(v) && isscalar(v))
    entries(end+1) = entry(variable, '', 'text', char(v));
    return;
end
if islogical(v)
    v = double(v);
end
if ~isnumeric(v)
    ok = false;
    return;
end
v = double(v);
if strcmp(shape, 'count') && isscalar(v) && v == floor(v)
    entries(end+1) = entry(variable, '', 'count', v);
elseif isscalar(v)
    entries(end+1) = entry(variable, unit, 'quantity', v);
else
    entries(end+1) = entry(variable, unit, 'matrix', orient(v, shape));
end
end

function [entries, carried] = addDispprefs(entries, carried, v)
% NewStim display preferences: a {name, value, name, value, ...} list
% (jsondecode gives a cell). BGpretime and BGposttime are rows T22 and T23
% ([distance, phase, smoothing and background time rows]); any other pair
% is carried as the field 'dispprefs.<name>' (carry-201). A list that is
% not such a list (a struct, an odd count, a name that is not text or that
% repeats) is carried whole as 'dispprefs', so it comes back as it was.
if ~iscell(v) || mod(numel(v), 2) ~= 0
    carried = carry(carried, 'dispprefs', v);
    return;
end
flat = v(:)';
names = flat(1:2:end);
values = flat(2:2:end);
isName = cellfun(@(n) ischar(n) || (isstring(n) && isscalar(n)), names);
if ~all(isName) || numel(unique(cellfun(@char, names, 'UniformOutput', false))) ~= numel(names)
    carried = carry(carried, 'dispprefs', v);
    return;
end
for k = 1:numel(names)
    name = char(names{k});
    value = values{k};
    ok = false;
    if ~isempty(value)
        switch name
            case 'BGpretime'
                [entries, ok] = addTyped(entries, T('background duration before stimulus'), ...
                    SECOND, '', value);
            case 'BGposttime'
                [entries, ok] = addTyped(entries, T('background duration after stimulus'), ...
                    SECOND, '', value);
        end
    end
    if ~ok
        carried = carry(carried, ['dispprefs.' name], value);
    end
end
end

function m = orient(v, shape)
if ~isvector(v)
    m = v;                       % a real matrix keeps its shape
elseif strcmp(shape, 'column')
    m = v(:);
else
    m = v(:)';                   % a vector (and a one-colour palette): 1 x n
end
end

function v = numberOf(s, name)
v = [];
if isfield(s, name) && isnumeric(s.(name)) && ~isempty(s.(name))
    v = double(s.(name)(1));
end
end
