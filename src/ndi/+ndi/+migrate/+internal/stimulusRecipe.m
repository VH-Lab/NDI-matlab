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
%                          variable / unit a term struct or a name; form
%                          'quantity' (numeric scalar, in unit), 'matrix'
%                          (numeric array, in unit), 'count' (integer),
%                          'term' (a name) or 'text'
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
%     'blinkingstim'         term 'sparse noise' when `random` is 1, else
%                            'sequential grid flash'    (@blinkingstim verify)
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
%   a LABEL ({name}, no node), as the method plan's own grating example is.
%   Registered terms ARE used where one matches (T19):
%     NCIT:C64220 Random Seed     the `randState` variable (data_body AMENDMENT 4)
%     NCIT:C75765 Arbitrary Unit  the unit of every colour (AMENDMENT 4), with
%                                 a separate 'bit depth' count of 8 (NewStim
%                                 colours are 0..255)
%     om:hertz, om:second-Time, om:pixel, EMPTY:0000260 (frame)  units
%
%   EVERY v1 PARAMETER IS AN ENTRY. A field this function names is mapped by
%   the per-class table below; any other field is still written, its variable
%   the v1 field name as a label, its form read from its value (numeric
%   scalar -> quantity, numeric array -> matrix, logical -> count, char ->
%   text). `dispprefs` (NewStim's {name, value, ...} display preferences) is
%   expanded into one entry per pair. Two fields are not entries: `isblank`
%   (0 here; a blank is its own kind) and an empty value (absent is not 0).
%
%   ARRAYS (AMENDMENT 4: one matrix is ONE value). jsondecode reads a flat
%   JSON array as a column, so a vector is written as a 1 x n row, except
%   `randState`, which MATLAB's legacy rand('state') holds as a 35 x 1 column.
%   A flat palette of 3 numbers is one colour, 1 x 3; an n x 3 palette keeps
%   its shape.
%
%   Pure: no database, no schema. stimulusMethod turns a recipe into the
%   document. Two recipes are the same stimulus exactly when isequal says so.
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
        term = 'dense noise';
        rows = [gridRows(); {'values', 'colour palette', AU, 'palette'; ...
                              'dist', 'colour weights', '', 'row'; ...
                              'angle', 'grid rotation', 'degree', ''}];
    case 'blinkingstim'
        term = 'sequential grid flash';
        r = numberOf(parameters, 'random');
        if ~isempty(r) && r == 1
            term = 'sparse noise';
        end
        rows = [gridRows(); {'value', 'square colour', AU, 'row'; ...
                              'random', 'random order', '', 'count'; ...
                              'repeat', 'repetitions', '', 'count'; ...
                              'bgpause', 'background pause', bgpauseUnit(parameters), ''}];
    case 'shapemoviestim'
        term = 'shape movie';
        rows = {'rect', 'stimulus rectangle', PIXEL, 'row'; ...
                 'BG', 'background colour', AU, 'row'; ...
                 'scale', 'scale', '', ''; ...
                 'fps', 'frame rate', HERTZ, ''; ...
                 'N', 'frame count', '', 'count'; ...
                 'isi', 'inter-stimulus interval', SECOND, ''; ...
                 'angle', 'angle', 'degree', ''; ...
                 'disparity', 'disparity', '', ''};
    case 'periodicstim_bars'
        % Decided by Jess Haley, 2026-10-22 [flashed bar]: imageType 0 drawn
        % in a NARROW oriented rectangle (windowShape 2, short side <= 50 px)
        % is a "flashed bar"; light vs dark stays the flickerType parameter.
        % Anything else keeps "uniform luminance field" (the caller counts it).
        term = 'uniform luminance field';
        if isNarrowRectangle(parameters)
            term = FLASHED_BAR;   % EMPTY:0000366 (did-schema registry, dad8567)
        end
        rows = periodicRows();
    case 'hartleystim'
        % Decided by Jess Haley, 2026-10-22 [Hartley without enumeration]: a
        % hartleystim with no hartley_calc enumeration is one method, term
        % "Hartley stimulus", its raw v1 parameters as entries.
        term = 'Hartley stimulus';
        rows = cell(0, 4);
    case 'periodicstim_other'
        term = 'periodic visual stimulus';
        rows = periodicRows();
    case 'centersurroundstim'
        % VH-Lab/vhlab-NewStim-matlab @centersurroundstim (centersurroundstim.m
        % help, loadstim.m): a circular spot with an optional surround, drawn
        % in pixels; colours 0..255; lags and duration in seconds. Two
        % sentinels the writer reads (loadstim): surrradius < 0 is "no
        % surround" (hasSurround = surrradius >= 0), and lagoff / surrlagoff
        % <= 0 is "never" (the spot stays on to the end). A sentinel keeps
        % its v1 number but takes no unit and says so in its variable, as a
        % fractional pixSize does (centreSurroundSentinels below).
        term = 'centre-surround spot';
        rows = {'center', 'centre position', PIXEL, 'row'; ...
                'radius', 'centre radius', PIXEL, ''; ...
                'surrradius', 'surround radius', PIXEL, ''; ...
                'BG', 'background colour', AU, 'row'; ...
                'FGc', 'centre colour', AU, 'row'; ...
                'FGs', 'surround colour', AU, 'row'; ...
                'contrast', 'contrast', '', ''; ...
                'lagon', 'centre onset lag', SECOND, ''; ...
                'lagoff', 'centre offset lag', SECOND, ''; ...
                'surrlagon', 'surround onset lag', SECOND, ''; ...
                'surrlagoff', 'surround offset lag', SECOND, ''; ...
                'stimduration', 'stimulus duration', SECOND, ''};
        rows = centreSurroundSentinels(parameters, rows);
    case 'glidergridstim'
        % VH-Lab/vhlab-NewStim-matlab @glidergridstim (glidergridstim.m help):
        % a grid of squares coloured FG1 (grid value -1) or FG2 (grid value
        % 1) with a glider correlation; the grid rows a stochasticgridstim
        % shares (rect, BG, pixSize, N, fps, randState) take its variables.
        term = 'glider noise';
        rows = [gridRows(); {'FG1', 'colour 1 (grid value -1)', AU, 'row'; ...
                              'FG2', 'colour 2 (grid value 1)', AU, 'row'; ...
                              'correlator', 'glider correlator', '', 'count'; ...
                              'correlator_sign', 'correlator sign', '', ''; ...
                              'correlator_version', 'correlator version', '', 'count'; ...
                              'angle', 'grid rotation', 'degree', ''}];
    case 'polygonstim'
        % VH-Lab/vhlab-NewStim-matlab @polygonstim (polygonstim.m help,
        % loadstim.m drawpoly): a rectangle (shape 0) or polygon (shape 1) on
        % a background. `points` and `remove` are drawn in pixels whatever
        % `units` says; `offsetxy` and `offsettheta` are in degrees of visual
        % angle when units is 0 and in pixels when it is 1 (drawpoly).
        term = 'polygon';
        offsetUnit = PIXEL;
        u = numberOf(parameters, 'units');
        if ~isempty(u) && u == 0
            offsetUnit = 'degree';
        end
        rows = {'rect', 'stimulus rectangle', PIXEL, 'row'; ...
                'shape', 'polygon shape', '', 'count'; ...
                'points', 'polygon points', PIXEL, 'row'; ...
                'distance', 'viewing distance', CENTIMETRE, ''; ...
                'orientation', 'orientation', 'degree', ''; ...
                'units', 'offset units', '', 'count'; ...
                'offsetxy', 'offset', offsetUnit, 'row'; ...
                'offsettheta', 'orthogonal offset', offsetUnit, ''; ...
                'howlong', 'stimulus duration', SECOND, ''; ...
                'backdrop', 'backdrop colour', AU, 'row'; ...
                'background', 'background colour', AU, 'row'; ...
                'foreground', 'foreground colour', AU, 'row'; ...
                'contrast', 'contrast', '', ''; ...
                'remove', 'removed points', PIXEL, 'row'; ...
                'smooth', 'smoothing width', PIXEL, ''};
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
        rows = [periodicRows(); {'reps', 'repetitions', '', 'count'; ...
                                 'randState', 'Random Seed', '', 'column'}];
    case 'wavsound'
        % Decided by Jess Haley, 2026-11-30 [stimulus kinds extend to any
        % recipe]: NewStim @wavsound becomes a method, its settings as
        % entries and the sound file's name a `text` entry (T12).
        % @wavsound/wavsound.m: filename, background (the colour behind the
        % sound's blank screen, clut_bg in loadstim), dispprefs.
        term = 'sound stimulus';
        rows = {'filename', 'sound file name', '', 'text'; ...
                'background', 'background colour', AU, 'row'};
    case 'imageseq'
        % Decided by Jess Haley, 2026-11-30 [image and movie stimuli as one
        % method]: settings as entries, file names as `text` entries.
        % @imageseq/imageseq.m help and setparameters default_p.
        term = 'image sequence';
        rows = {'rect', 'stimulus rectangle', PIXEL, 'row'; ...
                'BG', 'background colour', AU, 'row'; ...
                'dirname', 'image directory name', '', 'text'; ...
                'fps', 'frame rate', HERTZ, ''; ...
                'number_of_images', 'image count', '', 'count'};
    case 'flashimageseqstim'
        % [image and movie stimuli as one method]; @flashimageseqstim help:
        % onsets, durations and repeat_interval in seconds, intensity 0..1
        % (a multiplier of the image)
        term = 'flashed image sequence';
        rows = {'repeat', 'repetitions', '', 'count'; ...
                'repeat_interval', 'pause between repetitions', SECOND, ''; ...
                'BG', 'background colour', AU, 'row'; ...
                'dirname', 'image directory name', '', 'text'; ...
                'onsets', 'image onset times', SECOND, 'row'; ...
                'durations', 'image durations', SECOND, 'row'; ...
                'rect', 'stimulus rectangle', PIXEL, 'row'; ...
                'intensity', 'intensity', '', ''};
    case 'imagebufferstim'
        % [image and movie stimuli as one method]; @imagebufferstim help:
        % angle in degrees, pause / blankpause in milliseconds, seed the
        % random permutation's seed, dir / prefix the image files' directory
        % and file-name stem; chromhigh / chromlow 0..255 RGB. A field the
        % help gives no unit for (distance, fixedDur) keeps its v1 name.
        term = 'buffered image sequence';
        rows = {'chromhigh', 'high colour', AU, 'row'; ...
                'chromlow', 'low colour', AU, 'row'; ...
                'rect', 'stimulus rectangle', PIXEL, 'row'; ...
                'angle', 'orientation', 'degree', ''; ...
                'contrast', 'contrast', '', ''; ...
                'background', 'background', '', ''; ...
                'backdrop', 'backdrop', '', ''; ...
                'loops', 'loop count', '', 'count'; ...
                'nCycles', 'cycle count', '', 'count'; ...
                'imgnumber', 'image count', '', 'count'; ...
                'buffer', 'buffer size (images)', '', 'count'; ...
                'pause', 'image duration', MILLISECOND, ''; ...
                'blankpause', 'blank duration between images', MILLISECOND, ''; ...
                'seed', SEED, '', 'count'; ...
                'dir', 'image directory name', '', 'text'; ...
                'prefix', 'image file name prefix', '', 'text'};
    case 'quicktimestim'
        % [image and movie stimuli as one method]; @quicktimestim help
        term = 'movie';
        rows = {'filename', 'movie file name', '', 'text'; ...
                'rect', 'stimulus rectangle', PIXEL, 'row'; ...
                'background', 'background colour', AU, 'row'};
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
        % order 0/1 (sequential / random).
        term = 'reverse-correlation grating';
        rows = {'reps', 'repetitions', '', 'count'; ...
                'order', 'random order', '', 'count'; ...
                'pausebetweenreps', 'pause between repetitions', SECOND, ''; ...
                'dur', 'flash duration', SECOND, ''; ...
                'orientations', 'orientations', 'degree', 'row'; ...
                'spatialfrequencies', 'spatial frequencies', 'cycles per degree', 'row'; ...
                'spatialphases', 'spatial phases', RADIAN, 'row'; ...
                'randState', 'Random Seed', '', 'column'; ...
                'test', 'test mode', '', 'count'};
        base = [];
        if isfield(parameters, 'baseps') && isstruct(parameters.baseps) ...
                && isscalar(parameters.baseps)
            base = parameters.baseps;
            parameters = rmfield(parameters, 'baseps');
        end
        entries = recipeEntries(parameters, rows);
        if ~isempty(base)
            entries = [entries, baseGratingEntries(base, entries)];
        end
        recipe = struct('term', term, 'parameters', entries);
        return;
    otherwise
        error('ndi:migrate:stimulusRecipe:kind', ...
            'stimulusRecipe: no recipe for stimulus kind ''%s''.', kind);
end

recipe = struct('term', term, 'parameters', recipeEntries(parameters, rows));
end

% ===================== a grating or a blank ===============================

function recipe = gratingOrBlank(parameters, kind)
%GRATINGORBLANK gratingRecipe's term and entries, then every parameter key
%   gratingRecipe does not read as one more entry. Decided by Jess Haley,
%   2026-10-27 [unread stimulus parameters are method parameters] ("Q6 yes",
%   did-schema V_eta_go_forward_class_audit.md): "a v1 stimulus_presentation
%   `parameters` key that no recipe reads becomes a `method` parameter entry,
%   with a label as its variable when no term fits ([non-grating stimuli as
%   methods])". The unread keys go through the same rows every other kind
%   uses: a grating is a periodicstim (imageType 1 or 2), so periodicstim's
%   rows (the variables periodicstim_other already writes); a blank's own
%   NewStim class is not read, so its keys take their v1 names as labels.
%   `randState` takes the registered Random Seed in both, as on every other
%   kind. The blank flag itself is the kind (term 'blank screen'), not an
%   entry, as before.
recipe = ndi.migrate.internal.gratingRecipe(parameters, kind);
entries = emptyEntries();
for k = 1:numel(recipe.parameters)
    g = recipe.parameters(k);
    entries(end+1) = entry(g.variable, g.unit, g.form, g.value); %#ok<AGROW>
end
skip = intersect(fieldnames(parameters), [gratingReads(), {'isblank', 'is_blank', 'blank'}]);
unread = parameters;
if ~isempty(skip)
    unread = rmfield(parameters, skip);
end
if strcmp(kind, 'grating')
    rows = [periodicRows(); seedRow()];
else
    rows = seedRow();
end
recipe.parameters = [entries, recipeEntries(unread, rows)];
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

% ===================== every parameter an entry ===========================

function entries = recipeEntries(parameters, rows)
%RECIPEENTRIES Every field of PARAMETERS as an entry: by ROWS where a row
%   names it, else its v1 name as a label (see EVERY v1 PARAMETER IS AN ENTRY
%   in the help above).
entries = emptyEntries();
names = fieldnames(parameters);
hasColour = false;
for i = 1:numel(names)
    f = names{i};
    v = parameters.(f);
    if strcmp(f, 'isblank') || isempty(v)
        continue;
    end
    if strcmp(f, 'dispprefs')
        entries = addDispprefs(entries, v);
        continue;
    end
    row = find(strcmp(rows(:, 1), f), 1);
    if isempty(row)
        entries = addAuto(entries, f, v);
        continue;
    end
    [variable, unit, shape] = rows{row, 2:4};
    if strcmp(f, 'randState')
        variable = SEED;
    end
    if isstruct(unit) && isequal(unit, AU)
        hasColour = true;
    end
    if strcmp(f, 'pixSize') && isnumeric(v) && any(v(:) < 1)
        % NewStim: a pixSize below 1 is a fraction of `rect`, not pixels
        variable = 'grid square size (fraction of the rectangle)';
        unit = '';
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
    entries = addTyped(entries, variable, unit, shape, v);
end
if hasColour
    entries(end+1) = entry('bit depth', '', 'count', 8);
end
end

% ===================== the base grating of an rcgratingstim ===============

function entries = baseGratingEntries(base, outer)
%BASEGRATINGENTRIES The base periodicstim's parameters (rcgratingstim
%   `baseps`, when v1 holds them as a struct) through periodicstim's rows,
%   each variable prefixed 'base grating ' so none repeats one of the
%   rcgratingstim's own (a method's parameters may not repeat a variable).
%   A term variable (Random Seed) becomes a label once prefixed. The bit
%   depth is not prefixed, and is dropped when the outer entries state it.
entries = recipeEntries(base, [periodicRows(); seedRow()]);
outerNames = arrayfun(@(e) variableName(e.variable), outer, 'UniformOutput', false);
keep = true(1, numel(entries));
for k = 1:numel(entries)
    name = variableName(entries(k).variable);
    if strcmp(name, 'bit depth')
        keep(k) = ~any(strcmp(outerNames, 'bit depth'));
        continue;
    end
    entries(k).variable = ['base grating ' name];
end
entries = entries(keep);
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
%   its variable names the meaning.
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

function t = gridRows()
t = {'rect', 'stimulus rectangle', PIXEL, 'row'; ...
     'BG', 'background colour', AU, 'row'; ...
     'pixSize', 'grid square size', PIXEL, 'row'; ...
     'N', 'frame count', '', 'count'; ...
     'fps', 'frame rate', HERTZ, ''; ...
     'randState', 'Random Seed', '', 'column'};
end

function t = periodicRows()
% NewStim periodicstim (verifyperiodicstim.m); colours chromhigh / chromlow /
% background / backdrop are 0..255 RGB or a 0..1 fraction, so they keep their
% values and take no unit when scalar.
t = {'imageType', 'image type', '', 'count'; ...
     'animType', 'animation type', '', 'count'; ...
     'flickerType', 'flicker type', '', 'count'; ...
     'angle', 'orientation', 'degree', ''; ...
     'chromhigh', 'high colour', AU, 'row'; ...
     'chromlow', 'low colour', AU, 'row'; ...
     'sFrequency', 'spatial frequency', 'cycles per degree', ''; ...
     'sPhaseShift', 'spatial phase', RADIAN, ''; ...
     'distance', 'viewing distance', CENTIMETRE, ''; ...
     'tFrequency', 'temporal frequency', HERTZ, ''; ...
     'barWidth', 'bar width', '', ''; ...
     'rect', 'stimulus rectangle', PIXEL, 'row'; ...
     'nCycles', 'cycle count', '', 'count'; ...
     'contrast', 'contrast', '', ''; ...
     'background', 'background', '', ''; ...
     'backdrop', 'backdrop', '', ''; ...
     'barColor', 'bar colour', '', ''; ...
     'nSmoothPixels', 'smoothing width', PIXEL, ''; ...
     'fixedDur', 'fixed duration', FRAME, ''; ...   % display frames (NewStim loadstim: highVal(1:fixedDur))
     'windowShape', 'window shape', '', 'count'; ...
     'loops', 'loop count', '', 'count'; ...
     'lineoffset', 'line offset', PIXEL, ''; ...
     'linenumber', 'line number', '', 'count'; ...
     'stimnum', 'stimulus number', '', 'count'};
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

% ===================== entries ============================================

function e = emptyEntries()
e = struct('variable', {}, 'unit', {}, 'form', {}, 'value', {}, ...
    'source_value', {}, 'source_unit', {});
end

function e = entry(variable, unit, form, value)
e = struct('variable', variable, 'unit', unit, 'form', form, 'value', value, ...
    'source_value', '', 'source_unit', []);
end

function entries = addTyped(entries, variable, unit, shape, v)
if ischar(v) || (isstring(v) && isscalar(v))
    entries(end+1) = entry(variable, '', 'text', char(v));
    return;
end
if islogical(v)
    v = double(v);
end
if ~isnumeric(v)
    entries = addAuto(entries, variableName(variable), v);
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

function entries = addAuto(entries, name, v)
% A field the table does not name: its v1 name is its variable (a label).
if ischar(v) || (isstring(v) && isscalar(v))
    entries(end+1) = entry(name, '', 'text', char(v));
elseif islogical(v)
    entries(end+1) = entry(name, '', 'count', double(v(1)));
elseif isnumeric(v) && isscalar(v)
    entries(end+1) = entry(name, '', 'quantity', double(v));
elseif isnumeric(v)
    entries(end+1) = entry(name, '', 'matrix', orient(double(v), 'row'));
else
    entries(end+1) = entry(name, '', 'text', jsonencode(v));
end
end

function entries = addDispprefs(entries, v)
% NewStim display preferences: a {name, value, name, value, ...} list
% (jsondecode gives a cell, or a struct when written as one).
pairs = {};
if iscell(v)
    flat = v(:)';
    for k = 1:2:numel(flat) - 1
        pairs(end+1, :) = flat(k:k+1); %#ok<AGROW>
    end
elseif isstruct(v) && isscalar(v)
    fn = fieldnames(v);
    for k = 1:numel(fn)
        pairs(end+1, :) = {fn{k}, v.(fn{k})}; %#ok<AGROW>
    end
end
for k = 1:size(pairs, 1)
    name = char(pairs{k, 1});
    value = pairs{k, 2};
    if isempty(value) && ~ischar(value)
        continue;
    end
    switch name
        case 'BGpretime'
            entries = addTyped(entries, 'background duration before stimulus', ...
                SECOND, '', value);
        case 'BGposttime'
            entries = addTyped(entries, 'background duration after stimulus', ...
                SECOND, '', value);
        otherwise
            entries = addAuto(entries, ['display preference ' name], value);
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

function n = variableName(variable)
if isstruct(variable)
    n = variable.name;
else
    n = variable;
end
end

function v = numberOf(s, name)
v = [];
if isfield(s, name) && isnumeric(s.(name)) && ~isempty(s.(name))
    v = double(s.(name)(1));
end
end
