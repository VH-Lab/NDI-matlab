function C = rigClasses(formats, markers, options)
%RIGCLASSES The classes NDI reads a rig with, chosen in code from its epoch file formats and roles.
%
%   C = ndi.daq.rigClasses(FORMATS) takes FORMATS, a cell array of format
%   terms (each a struct with `node` and `name`), one per kind of file the
%   rig's epochs hold, in the order of the rig's file patterns, and returns
%   a struct with fields
%     system          the ndi.daq.system class ('' when no format names one)
%     reader          the ndi.daq.reader class ('' when none)
%     ndrReader       the NDR reader string, for an NDR reader ('' else)
%     readerFormat    the index into FORMATS of the format that chose it
%     probeMap        the epoch probe map class ('' when none)
%     probeMapFormat  the indexes of the file kinds read as the probe map
%                     (several only when the rig states roles: Decided by
%                     Jess Haley, 2026-12-28 [a file's role is what it
%                     holds], "a rig's probe map may be read from several
%                     probe-map kinds by one probe-map reader")
%     probeMapFile    the kind whose file the probe-map class opens (the
%                     navigator's probe-map pattern): of the kinds in a
%                     format that class reads, a channel grouping, NDI
%                     epoch probe map or stimulus trigger times kind first,
%                     else a VH-Lab reference list kind, as DID-matlab's
%                     rigNavigatorOf finds the navigator's kind
%                     (VH-Lab/DID-matlab PR #757); so stimtimes.txt on the
%                     VH-Lab visual stimulus rig, as v1 read it. [] when
%                     there is no probe map. Without roles it is
%                     probeMapFormat. Proposed (not decided): this order
%     metadataReaders struct array {class, format}: one per file kind read
%                     for stimulus parameters
%     unknown         indexes of formats ndi.daq.rigFormats has no row for
%     byRole          true when the classes were chosen from the file roles
%     unknownRoles    indexes of kinds whose stated role is none of the six
%     unread          indexes of kinds whose role asks for a class their
%                     format's row does not name (a recorded-signals kind
%                     with no reader, a probe-map kind with no probe map
%                     class, a stimulus-parameters kind with no metadata
%                     reader): reported, not guessed
%
%   A format matches a row by node only (did-schema
%   did_v2_go_forward_class_audit.md, Decided by Jess Haley, 2026-12-27
%   [formats are matched by node]); a term with no node, or a node with no
%   row, is in `unknown`, whatever its name.
%
%   C = ndi.daq.rigClasses(FORMATS, MARKERS, 'Roles', ROLES) also takes
%   ROLES, a cell array of the same size as FORMATS: each kind's "epoch file
%   role" (EMPTY:0000600), a {node, name} term, or [] where the kind states
%   none (Decided by Jess Haley, 2026-12-27 [rig file kinds state their
%   role]: "NDI chooses the reader and probe-map classes from the roles").
%   A role is matched by node only: recorded signals (EMPTY:0000601), probe
%   map (EMPTY:0000602), stimulus parameters (EMPTY:0000603), stimulus
%   events (EMPTY:0000604), clock synchronization (EMPTY:0000605), Other
%   (NCIT:C17649).
%
%   WHEN THE RIG STATES A ROLE (any kind; byRole true):
%     - the reader is that of the rig's recorded-signals kinds' format (two
%       naming different readers are an error), unless another kind's
%       format row names a reader that `addsTo` that reader (it reads the
%       recorded signals together with that kind's files), which then reads
%       the rig (two such are an error). Proposed (not decided): the
%       `addsTo` rule (ndi.daq.rigFormats);
%     - the probe map is read from the probe-map kinds, with their
%       formats' probe map class: several probe-map kinds share one class
%       (reference.txt and a channel grouping file, both read by the VH-Lab
%       probe map class); kinds whose classes differ are an error;
%     - a metadata reader reads each stimulus-parameters kind, with its
%       format's metadata reader class;
%     - a kind of any other role, or of no role, chooses no class.
%     The precedence column of ndi.daq.rigFormats is not read.
%
%   WHEN THE RIG STATES NO ROLE (a rig written before the roles, e.g. a
%   migrated corpus until VH-Lab/DID-matlab#741 re-runs), the classes are
%   chosen as before the roles: when several formats name a reader, the
%   highest precedence wins, and two at the same precedence are an error;
%   the probe map is read from the file kind of the chosen reader's format
%   when that row names a probe map, else from the one other kind whose row
%   does, a reference list kind only when no other kind does (the reference
%   list row has a probe map class since [a file's role is what it holds];
%   v1 read a VH-Lab rig's probe map from its channel grouping file); two
%   left are an error; every kind whose row names a metadata reader is
%   read by it. These rules are Proposed (not decided); they reproduce the
%   v1 classes of every rig in the B, Dab, 20211116 and Soph corpora.
%
%   C = ndi.daq.rigClasses(FORMATS, MARKERS) also takes MARKERS, the values
%   (terms) of the rig's "stimulus marker signal" (EMPTY:0000586)
%   assertions. A rig whose Intan RHD files are read and whose stimulus
%   presentations are marked by an "active-low pulse" (EMPTY:0000587) is read
%   by ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries through NDR's
%   'intan', with the ndi.daq.metadatareader.RayoLabStims metadata reader on
%   its probe-map file kind, as v1 read PRED's stimulus rig (did-schema
%   did_v2_go_forward_class_audit.md, Decided by Jess Haley, 2026-12-11
%   [stimulus marker signal terms]: "NDI chooses the reader from this
%   assertion and the rig's Intan RHD format"; [PRED rigs settled] (3)). The
%   metadata reader's file kind is Proposed (not decided): RayoLabStims reads
%   no file, and v1 named the probe-map pattern.
%
%   did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-11 [reader lookup in NDI code].
%
%   See also ndi.daq.rigFormats, ndi.daq.rigFileRoles.

arguments
    formats cell
    markers cell = {}
    options.Roles cell = {}
end

T = ndi.daq.rigFormats();
C = struct('system', '', 'reader', '', 'ndrReader', '', 'navigator', '', 'readerFormat', [], 'probeMap', '', ...
    'probeMapFormat', [], 'probeMapFile', [], 'metadataReaders', struct('class', {}, 'format', {}), 'unknown', [], ...
    'byRole', false, 'unknownRoles', [], 'unread', []);
rowOf = zeros(1, numel(formats));
for k = 1:numel(formats)
    node = termParts(formats{k});
    if ~isempty(node)
        t = find(strcmp(node, {T.node}), 1);
        if ~isempty(t)
            rowOf(k) = t;
        end
    end
    if rowOf(k) == 0
        C.unknown(end+1) = k;
    end
end

roles = options.Roles;
if ~isempty(roles) && numel(roles) ~= numel(formats)
    error('ndi:daq:rigClasses:sizes', '%d formats but %d roles.', numel(formats), numel(roles));
end
R = ndi.daq.rigFileRoles();
roleOf = repmat({''}, 1, numel(formats));
for k = 1:numel(roles)
    if isempty(roles{k})
        continue;
    end
    C.byRole = true;
    roleOf{k} = roleName(R, roles{k});
    if isempty(roleOf{k})
        C.unknownRoles(end+1) = k;
    end
end

if C.byRole
    C = byRole(C, T, rowOf, roleOf);
else
    C = byPrecedence(C, T, rowOf);
end

if strcmp(C.reader, 'ndi.daq.reader.mfdaq.intan') && isActiveLowPulse(markers)
    C.reader = 'ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries';
    C.ndrReader = 'intan';
    if ~isempty(C.probeMapFile)
        C.metadataReaders(end+1) = struct('class', 'ndi.daq.metadatareader.RayoLabStims', ...
            'format', C.probeMapFile);
    end
end
end

function tf = isActiveLowPulse(markers)
tf = false;
for k = 1:numel(markers)
    [node, name] = termParts(markers{k});
    if strcmp(node, 'EMPTY:0000587') || (isempty(node) && strcmp(name, 'active-low pulse'))
        tf = true;
        return;
    end
end
end

function C = byRole(C, T, rowOf, roleOf)
% the classes chosen from the kinds' stated roles ([rig file kinds state their role])
rec = find(strcmp(roleOf, 'recorded signals'));
for k = rec
    if rowOf(k) == 0
        continue;
    end
    r = T(rowOf(k));
    if isempty(r.reader)
        C.unread(end+1) = k;
        continue;
    end
    if isempty(C.reader)
        C = takeReader(C, r, k);
    elseif ~strcmp(r.reader, C.reader)
        error('ndi:daq:rigClasses:ambiguousReader', ...
            'The recorded-signals kinds %d and %d name the readers %s and %s.', ...
            C.readerFormat, k, C.reader, r.reader);
    end
end
if ~isempty(C.reader)
    base = C.reader;
    added = [];
    for k = find(rowOf)
        r = T(rowOf(k));
        if any(k == rec) || isempty(r.reader) || ~strcmp(r.addsTo, base)
            continue;
        end
        if ~isempty(added) && ~strcmp(T(rowOf(added)).reader, r.reader)
            error('ndi:daq:rigClasses:ambiguousReader', ...
                'Kinds %d and %d name the readers %s and %s, both reading the recorded signals of %s.', ...
                added, k, T(rowOf(added)).reader, r.reader, base);
        end
        if isempty(added)
            added = k;
        end
    end
    if ~isempty(added)
        C = takeReader(C, T(rowOf(added)), added);
    end
end

for k = find(strcmp(roleOf, 'probe map'))
    if rowOf(k) == 0
        continue;
    end
    if isempty(T(rowOf(k)).probeMap)
        C.unread(end+1) = k;
        continue;
    end
    % several probe-map kinds are read by one probe-map class ([a file's
    % role is what it holds]); kinds whose classes differ are an error
    if ~isempty(C.probeMap) && ~strcmp(C.probeMap, T(rowOf(k)).probeMap)
        error('ndi:daq:rigClasses:ambiguousProbeMap', ...
            'Kinds %d and %d both state the role probe map, read by %s and %s.', ...
            C.probeMapFormat(1), k, C.probeMap, T(rowOf(k)).probeMap);
    end
    C.probeMap = T(rowOf(k)).probeMap;
    C.probeMapFormat(end+1) = k;
end
C.probeMapFile = preferredProbeMapFile(T, rowOf, C.probeMapFormat, C.probeMap);

for k = find(strcmp(roleOf, 'stimulus parameters'))
    if rowOf(k) == 0
        continue;
    end
    if isempty(T(rowOf(k)).metadataReader)
        C.unread(end+1) = k;
        continue;
    end
    C.metadataReaders(end+1) = struct('class', T(rowOf(k)).metadataReader, 'format', k);
end
C.unread = sort(C.unread);
end

function C = byPrecedence(C, T, rowOf)
% the classes of a rig that states no role: the format precedence (fallback)
best = 0;
for k = find(rowOf)
    r = T(rowOf(k));
    if isempty(r.reader)
        continue;
    end
    if r.precedence > best
        best = r.precedence;
        C = takeReader(C, r, k);
    elseif r.precedence == best && ~strcmp(r.reader, C.reader)
        error('ndi:daq:rigClasses:ambiguousReader', ...
            'Formats %d and %d name the readers %s and %s at the same precedence.', ...
            C.readerFormat, k, C.reader, r.reader);
    end
end

if ~isempty(C.readerFormat) && ~isempty(T(rowOf(C.readerFormat)).probeMap)
    C.probeMap = T(rowOf(C.readerFormat)).probeMap;
    C.probeMapFormat = C.readerFormat;
else
    cand = [];
    for k = find(rowOf)
        if isempty(T(rowOf(k)).probeMap) || (~isempty(C.readerFormat) && k == C.readerFormat)
            continue;
        end
        cand(end+1) = k; %#ok<AGROW>
    end
    % a reference list kind is the probe map only when no other kind is
    % (v1 read a VH-Lab rig's probe map from its channel grouping file)
    others = cand(~arrayfun(@(k) strcmp(T(rowOf(k)).node, 'EMPTY:0000550'), cand));
    if ~isempty(others)
        cand = others;
    end
    if numel(cand) > 1
        error('ndi:daq:rigClasses:ambiguousProbeMap', ...
            'Formats %d and %d are both probe-map formats.', cand(1), cand(2));
    end
    if isscalar(cand)
        C.probeMap = T(rowOf(cand)).probeMap;
        C.probeMapFormat = cand;
    end
end
C.probeMapFile = C.probeMapFormat;

for k = find(rowOf)
    if ~isempty(T(rowOf(k)).metadataReader)
        C.metadataReaders(end+1) = struct('class', T(rowOf(k)).metadataReader, 'format', k);
    end
end
end

function k = preferredProbeMapFile(T, rowOf, kinds, probeMap)
% the kind whose file the probe-map class PROBEMAP opens (the navigator's
% probe-map pattern), [] when KINDS (the probe-map kinds) is empty. Among the
% kinds whose format the class reads (the probe-map kinds, and kinds of
% another role in a format the same class reads, such as stimtimes.txt,
% which v1's VH-Lab probe map class opened for the visual stimulus rig): the
% first in a channel grouping, NDI epoch probe map or stimulus trigger times
% format, else the first in the VH-Lab reference list format, else the first
% probe-map kind. The order is DID-matlab's rigNavigatorOf (VH-Lab/DID-matlab
% PR #757), which puts the navigator's id on that kind, so the navigator's
% id and its probe-map file stay on one kind, as v1 had them. Proposed (not
% decided).
k = [];
if isempty(kinds)
    return;
end
readable = find(rowOf > 0);
readable = readable(arrayfun(@(j) strcmp(T(rowOf(j)).probeMap, probeMap), readable));
nodes = arrayfun(@(j) T(rowOf(j)).node, readable, 'UniformOutput', false);
first = find(ismember(nodes, {'EMPTY:0000551', 'EMPTY:0000552', 'EMPTY:0000553'}), 1);
if isempty(first)
    first = find(strcmp(nodes, 'EMPTY:0000550'), 1);
end
if isempty(first)
    k = kinds(1);
else
    k = readable(first);
end
end

function C = takeReader(C, r, k)
C.reader = r.reader;
C.ndrReader = r.ndrReader;
C.system = r.system;
C.navigator = r.navigator;
C.readerFormat = k;
end

function name = roleName(R, t)
% the role's name in ndi.daq.rigFileRoles, matched by node only ('' when none)
name = '';
node = termParts(t);
if ~isempty(node)
    r = find(strcmp(node, {R.node}), 1);
    if ~isempty(r)
        name = R(r).name;
    end
end
end

function [node, name] = termParts(t)
node = '';
if isstruct(t)
    if isfield(t, 'node'); node = char(t.node); end
    name = '';
    if isfield(t, 'name'); name = char(t.name); end
else
    name = char(t);
end
end
