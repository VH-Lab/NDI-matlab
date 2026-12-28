function [sys, C] = rigFromFormats(session, name, formats, patterns, markers, ids, options)
%RIGFROMFORMATS Build a rig's NDI objects in code from its epoch file formats and patterns.
%
%   [SYS, C] = ndi.daq.rigFromFormats(SESSION, NAME, FORMATS, PATTERNS)
%   builds the ndi.daq.system SYS that reads the rig NAME in SESSION from
%   what v2 states about the rig: FORMATS, a cell array of format terms (a
%   struct with `node` and `name`, or a name), and PATTERNS, a cell array of
%   the same size holding each file kind's pattern (an I-Regexp matched
%   against the file's path relative to the session folder). These are the
%   `term` and the pattern condition of the rig device's "epoch file format"
%   assertions (did-schema did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-11 [rig output file format assertions], [epoch file
%   format variable]). C is the class choice of ndi.daq.rigClasses.
%
%   The classes come from NDI's lookup in code (ndi.daq.rigFormats;
%   [reader lookup in NDI code]); the navigator is
%   ndi.file.navigator.stems over all the patterns ([epochs are equal
%   stems]); the probe map is read from the probe-map format's file kind, and
%   each metadata reader from its format's file kind. Nothing is written to
%   the database; when the rig is added to a session, ndi.daq.system's
%   statedDocuments writes the formats and patterns as the rig device's epoch
%   file format assertions (ndi.setup.V2.rigFileFormatAssertions), with the
%   roles the navigator keeps (below), or, when it keeps none, the roles
%   ndi.daq.rigDerivedRoles gives the rig's kinds. The
%   objects take new identifiers, unless IDS says otherwise (below).
%
%   ndi.daq.rigFromFormats(..., MARKERS, IDS) gives the objects the ids of
%   the documents that state them (ndi.daq.statedRigs): IDS is a struct with
%   fields `system` (the rig device's id) and `assertions` (a cell of the
%   same size as FORMATS: each epoch file format assertion's id). Then
%   (did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11 [rig
%   v1 ids go to their assertions], [rig v1 ids by own file; syncgraph
%   rebuilt] (1)) the system takes the device's id, the navigator its
%   probe-map file kind's assertion id, the reader the id of the first kind
%   in a recorded-data format (Intan RHD, Spike2, Dabrowska MAT; else its own
%   format's kind), and each metadata reader its file kind's assertion id,
%   as DID-matlab's did2.convert.rigPlan places the v1 ids. A RayoLabStims
%   reader, which keeps no id ([PRED rigs settled] (1)), takes a new one.
%
%   ndi.daq.rigFromFormats(..., MARKERS) passes the rig's stimulus marker
%   signal values to ndi.daq.rigClasses ([stimulus marker signal terms]).
%
%   ndi.daq.rigFromFormats(..., 'Roles', ROLES) passes each file kind's
%   "epoch file role" term (a cell of the same size as FORMATS, [] where a
%   kind states none) to ndi.daq.rigClasses, which then chooses the classes
%   from the roles (Decided by Jess Haley, 2026-12-27 [rig file kinds state
%   their role]); with no role stated, as before. When the rig states roles,
%   the reader takes the id of its first recorded-signals kind (the
%   recorded-data kind above, now stated rather than listed by format), the
%   navigator the id of the one kind in a channel grouping, NDI epoch probe
%   map or stimulus trigger times format, else of the one reference list
%   kind (by format: a role does not single it out, [a file's role is what
%   it holds], Jess Haley, 2026-12-28; VH-Lab/DID-matlab PR #757); the
%   navigator keeps the roles beside the formats, and reads its probe map
%   from ndi.daq.rigClasses' probeMapFile.
%
%   It is an error when no format names a reader (C.reader is ''), e.g. a
%   format with no row in ndi.daq.rigFormats.
%
%   See also ndi.daq.rigClasses, ndi.daq.rigFormats, ndi.file.navigator.stems.

arguments
    session
    name {mustBeTextScalar}
    formats cell
    patterns cell
    markers cell = {}
    ids = struct()
    options.Roles cell = {}
end

if numel(formats) ~= numel(patterns)
    error('ndi:daq:rigFromFormats:sizes', '%d formats but %d patterns.', numel(formats), numel(patterns));
end
C = ndi.daq.rigClasses(formats, markers, 'Roles', options.Roles);
if isempty(C.reader)
    error('ndi:daq:rigFromFormats:noReader', ...
        'No format of rig %s names a reader in ndi.daq.rigFormats (unknown formats: %s).', ...
        char(name), mat2str(C.unknown));
end
probemapPattern = '';
if ~isempty(C.probeMapFile)
    % the one probe-map kind whose file the probe-map class opens
    % (ndi.daq.rigClasses' probeMapFile)
    probemapPattern = patterns{C.probeMapFile};
end
if strcmp(C.navigator, 'ndi.file.navigator.bodies')
    % the rig's epochs are its recording statements' data bodies
    % (ndi.daq.rigFormats' navigator column)
    pmClass = C.probeMap;
    if isempty(pmClass); pmClass = 'ndi.epoch.epochprobemap_daqsystem'; end
    nav = ndi.file.navigator.bodies(session, patterns, pmClass);
else
    nav = ndi.file.navigator.stems(session, patterns, C.probeMap, probemapPattern, formats, options.Roles);
end
if ~isempty(C.ndrReader)
    reader = feval(C.reader, C.ndrReader);
else
    reader = feval(C.reader);
end
mdrs = {};
for k = 1:numel(C.metadataReaders)
    mdrs{end+1} = feval(C.metadataReaders(k).class, ...
        ndi.daq.fullPathRegexp(patterns{C.metadataReaders(k).format})); %#ok<AGROW>
end
if isfield(ids, 'system') && ~isempty(ids.system)
    nav = nav.withDevice(ids.system);
end
if isfield(ids, 'assertions') && numel(ids.assertions) == numel(formats)
    a = ids.assertions;
    if C.byRole
        % the navigator's id is on the kind of its own probe-map file, found
        % by format, not by role (VH-Lab/DID-matlab PR #757, rigNavigatorOf)
        n = navigatorKind(formats);
    else
        n = C.probeMapFile;
    end
    if ~isempty(n) && ~isempty(a{n})
        nav = nav.withIdentifier(a{n});
    end
    if C.byRole
        k = recordedSignals(options.Roles);
    else
        k = recordedData(formats);
    end
    if isempty(k); k = C.readerFormat; end
    if ~isempty(k) && ~isempty(a{k})
        reader = reader.withIdentifier(a{k});
    end
    for j = 1:numel(mdrs)
        f = C.metadataReaders(j).format;
        if ~strcmp(C.metadataReaders(j).class, 'ndi.daq.metadatareader.RayoLabStims') ...
                && ~isempty(a{f})
            mdrs{j} = mdrs{j}.withIdentifier(a{f});
        end
    end
end
sys = feval(C.system, char(name), nav, reader, mdrs);
if isfield(ids, 'system') && ~isempty(ids.system)
    sys = sys.withIdentifier(ids.system);
end
end

function k = recordedData(formats)
% the first file kind in a recorded-data format ([] when none)
k = [];
rec = {'EMPTY:0000549', 'openminds:contentTypes/application_vnd.spike2.sonpy.son', 'EMPTY:0000556'};
for j = 1:numel(formats)
    f = formats{j};
    if isstruct(f) && isfield(f, 'node') && any(strcmp(char(f.node), rec))
        k = j;
        return;
    end
end
end

function k = navigatorKind(formats)
% the kind whose assertion holds the navigator's id, by format: the one kind
% in a channel grouping, NDI epoch probe map or stimulus trigger times format,
% else the one kind in the VH-Lab reference list format; [] when there is no
% single one. As DID-matlab's rigNavigatorOf (VH-Lab/DID-matlab PR #757):
% since [a file's role is what it holds] (Jess Haley, 2026-12-28) a rig may
% hold several probe-map kinds, and the visual stimulus rig's navigator id
% is on stimtimes.txt, whose role is stimulus events. Proposed (not
% decided): this order.
nodes = cell(1, numel(formats));
for j = 1:numel(formats)
    nodes{j} = '';
    f = formats{j};
    if isstruct(f) && isfield(f, 'node')
        nodes{j} = char(f.node);
    end
end
k = find(ismember(nodes, {'EMPTY:0000551', 'EMPTY:0000552', 'EMPTY:0000553'}));
if isempty(k)
    k = find(strcmp(nodes, 'EMPTY:0000550'));
end
if ~isscalar(k)
    k = [];
end
end

function k = recordedSignals(roles)
% the first file kind whose stated role is recorded signals ([] when none)
k = [];
for j = 1:numel(roles)
    r = roles{j};
    if isstruct(r) && isfield(r, 'node') && strcmp(char(r.node), 'EMPTY:0000601')
        k = j;
        return;
    end
end
end
